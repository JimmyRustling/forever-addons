if EUI_CLIENT_BLOCKED then return end
-- Account-wide store (framework; G-NEW-15, ROADMAP F2.STORE, scopes/G-NEW-15-account-wide-store.md).
-- A restore ledger for values that act on the whole install or the whole account: machine and
-- server-account CVars and two Ellesmere account keys (Window Scale, Module Outline) live in
-- ForeverCompanionAccountDB; server-character CVars in FHKEllesmereDB.cvarLedger. An entry keeps the
-- value from before the first write and one layer per writer (the value read back after its write).
-- A release writes the value beneath only while the live value is still the top layer's; any other
-- change (the player, Ellesmere, another addon) is adopted: the entry goes and nothing is written.
-- Public API: FHKEllesmereNS.AccountStore = {Register, SetCVar, SetEllesmere, Release, Adopt, Owner,
-- Entries, Settings}. Writer ids are opaque strings: the store never branches on one (B2).
-- Tier C (TIER_C.md section 5, lead ruling G15R-6): the panelScale and moduleFonts writes, each with
-- its own off switch (NS.EUIFeature 'storePanelScale' / 'storeModuleFonts'; on unless switched off).
-- Cost: two one-shot hub events (ADDON_LOADED, PLAYER_LOGIN), then nothing: no event, driver job or
-- timer; work only inside API calls and one bounded login pass when the ledger has entries.
local addon = ...
local EUI, NS = _G.EllesmereUI, _G.FHKEllesmereNS
if not EUI or not NS then return end

local VERSION = 1
local HUB = 'accountStore'
local TABLES = {'migrations', 'writers', 'ledger', 'settings'}
local db, readOnly          -- ForeverCompanionAccountDB after ADDON_LOADED; a newer schema = read only
local session = {}          -- writer id -> its folder (false for none), registered this session
local anyPending = false    -- a profile-bound layer waits for its profile

-- The third storage class (P4; scope 5.3), next to PROFILE_KEYS and NS.EllesmereCharacterKeys.
NS.EllesmereAccountKeys = {
    version = 'schema of the account store (a newer one than the code knows: read only)',
    migrations = 'one-time account steps that ran (the account stamps of the migration runner, id -> true or its record; F4.RF-MIG)',
    writers = 'each writer id and its addon folder, for the orphan pass at login',
    ledger = 'restore records of machine and server-account CVars and of Ellesmere account keys',
    settings = 'account-class feature settings, one table per feature',
    damaged = 'set when a damaged account table was replaced (dev kit)',
}

local function Secret(v) return NS.IsSecret(v) end
local function Now() return type(time) == 'function' and time() or 0 end
local function Report(err)
    local h = type(geterrorhandler) == 'function' and geterrorhandler()
    if type(h) == 'function' then pcall(h, err) end
end
local function Prebuild() return type(EUI.IsSearchPrebuild) == 'function' and EUI.IsSearchPrebuild() == true end

-- Targets (scope s3, Q6): CVars, and an allow-list of Ellesmere keys. Each spec reads, checks and writes.
local function CVarRead(name)
    local api = _G.C_CVar
    if type(api) ~= 'table' or type(api.GetCVarInfo) ~= 'function' then return nil, 'unsupported' end
    local ok, v, _, acct, char, locked, secure, ro = pcall(api.GetCVarInfo, name)
    if not ok or v == nil then return nil, 'absent' end
    if Secret(v) or Secret(acct) or Secret(char) or Secret(locked) or Secret(secure) or Secret(ro) then return nil, 'secret' end
    if secure == true or locked == true or ro == true then return nil, 'protected' end
    return v, nil, (char == true and 'character') or (acct == true and 'account') or 'machine'
end
local CVAR = {kind = 'cvar', read = CVarRead,
    check = function(v)
        if Secret(v) then return nil end
        if type(v) == 'boolean' then return v and '1' or '0' end
        if type(v) == 'number' then return tostring(v) end
        return type(v) == 'string' and v or nil
    end,
    put = function(name, v)
        local api = _G.C_CVar
        if type(api) ~= 'table' or type(api.SetCVar) ~= 'function' then return false end
        local ok, res = pcall(api.SetCVar, name, v)
        if not ok then Report(res) end
        return ok and res ~= false
    end}

-- eui:panelScale: EllesmereUIDB.panelScale, the options window scale, read at its next open.
local PANEL = {kind = 'eui', scope = 'account', switch = 'storePanelScale',
    read = function()
        local root = _G.EllesmereUIDB
        if type(root) ~= 'table' or type(EUI.SnapPanelScale) ~= 'function' then return nil, 'unsupported' end
        local v = root.panelScale
        if Secret(v) then return nil, 'secret' end
        return v
    end,
    check = function(v)
        local lo, hi = EUI.PANEL_SCALE_MIN, EUI.PANEL_SCALE_MAX
        if type(v) ~= 'number' or Secret(v) or v ~= v or type(lo) ~= 'number' or type(hi) ~= 'number' then return nil end
        if v < lo or v > hi or type(EUI.SnapPanelScale) ~= 'function' then return nil end
        return EUI.SnapPanelScale(v)
    end,
    put = function(_, v) _G.EllesmereUIDB.panelScale = v; return true end}

-- eui:moduleOutline:<folder>: the Module Outline of one Fonts-page module, in the live fonts store
-- (per Ellesmere profile, scope 2.3): an entry made on demand, pruned when font and outline are global.
local OUTLINES = {__global = true, none = true, outline = true, thick = true}
local OUTLINE_FOLDERS = {EllesmereUIUnitFrames = true} -- one line per Fonts-page module folder added
local function FontEntry(folder)
    if type(EUI.GetFontsDB) ~= 'function' then return nil, nil, nil, 'unsupported' end
    local fonts = EUI.GetFontsDB()
    if type(fonts) ~= 'table' then return nil, nil, nil, 'unsupported' end
    local list = fonts.moduleFonts
    if list ~= nil and type(list) ~= 'table' then return nil, nil, nil, 'unsupported' end
    for i = 1, list and #list or 0 do
        local e = list[i]
        if type(e) == 'table' and e.folder == folder then return fonts, e, i end
    end
    return fonts
end
local function Display(folder)
    local roster = EUI.ADDON_ROSTER
    for i = 1, type(roster) == 'table' and #roster or 0 do
        local r = roster[i]
        if type(r) == 'table' and r.folder == folder and type(r.display) == 'string' then return r.display end
    end
    return folder
end
local OUTLINE = {kind = 'eui', scope = 'profile', switch = 'storeModuleFonts', reload = true,
    read = function(folder)
        local _, e, _, why = FontEntry(folder)
        if why then return nil, why end
        local v = e and e.outline or '__global'
        if Secret(v) then return nil, 'secret' end
        return v
    end,
    check = function(v) return type(v) == 'string' and OUTLINES[v] and v or nil end,
    put = function(folder, v)
        local fonts, e, i = FontEntry(folder)
        if not fonts then return false end
        if v == '__global' then
            if e then
                e.outline = '__global'
                if (e.font or '__global') == '__global' then table.remove(fonts.moduleFonts, i) end
            end
        elseif e then e.outline = v
        else
            fonts.moduleFonts = fonts.moduleFonts or {}
            fonts.moduleFonts[#fonts.moduleFonts + 1] = {folder = folder, display = Display(folder), font = '__global', outline = v}
        end
        if type(EUI.InvalidateFontCache) == 'function' then EUI.InvalidateFontCache() end
        return true
    end}

-- A target names its spec and argument; CVar names are case-insensitive, so their targets are lower case.
local function Norm(target)
    if type(target) ~= 'string' then return nil end
    local name = target:match('^cvar:(.+)$')
    return name and ('cvar:' .. name:lower()) or target
end
local function Spec(target)
    if target == 'eui:panelScale' then return PANEL end
    local name = target:match('^cvar:(.+)$')
    if name then return CVAR, name end
    local folder = target:match('^eui:moduleOutline:(.+)$')
    if folder and OUTLINE_FOLDERS[folder] then return OUTLINE, folder end
end

-- Ledger tables. A profile-bound entry is keyed '<target>@<Companion store id>'.
local function CharLedger(create)
    local cdb = _G.FHKEllesmereDB
    if type(cdb) ~= 'table' then return nil end
    local t = rawget(cdb, 'cvarLedger')
    if type(t) ~= 'table' then
        if not create then return nil end
        t = {}; rawset(cdb, 'cvarLedger', t)
    end
    return t
end
local function Find(spec, target, sid)
    if spec.scope == 'profile' then
        if not sid then return nil end
        local key = target .. '@' .. sid
        return key, db.ledger[key]
    end
    local ch = spec.kind == 'cvar' and CharLedger()
    if ch and ch[target] then return target, ch[target] end
    return target, db.ledger[target]
end
local function Keep(key, entry)
    if entry.scope == 'character' then CharLedger(true)[key] = entry else db.ledger[key] = entry end
end
local function Drop(key, entry)
    if entry.scope == 'character' then
        local ch = CharLedger()
        if ch then ch[key] = nil; if next(ch) == nil then rawset(_G.FHKEllesmereDB, 'cvarLedger', nil) end end
    else db.ledger[key] = nil end
end
local function TargetOf(key) return key:match('^(.-)@') or key end
local function LayerOf(entry, w)
    for i = 1, #entry.layers do if entry.layers[i].w == w then return i end end
end
local function SetLayer(entry, w, v)
    local i = LayerOf(entry, w)
    if i then table.remove(entry.layers, i) end
    entry.layers[#entry.layers + 1] = {w = w, v = v, at = Now()}
end
local function CurrentStoreId()
    local id = NS.EllesmereProfileStoreId and NS.EllesmereProfileStoreId()
    return type(id) == 'string' and id or nil
end
-- The store id of the active profile; Reconcile first when it has none yet (G15R-2): nil refuses.
local function ProfileId()
    local id = CurrentStoreId()
    if not id and NS.ReconcileEllesmereProfiles then NS.ReconcileEllesmereProfiles(); id = CurrentStoreId() end
    return id
end
local function ProfileGone(id)
    return type(NS.EllesmereProfileStoreExists) == 'function' and not NS.EllesmereProfileStoreExists(id)
end

-- Release one writer's layer (scope 5.4): adopt a change, write the value beneath, or drop a lower layer.
local function Act(key, entry, w)
    local i = LayerOf(entry, w)
    if not i then return true, 'none' end
    local spec, arg = Spec(TargetOf(key))
    if not spec then return false, 'not-allowed' end
    local cur, why = spec.read(arg)
    if why == 'absent' then Drop(key, entry); return true, 'dropped' end
    if why then return false, why end
    local layers = entry.layers
    if cur ~= layers[#layers].v then Drop(key, entry); return true, 'adopted' end
    if i < #layers then table.remove(layers, i); return true, 'released' end
    local beneath, known
    if #layers > 1 then beneath, known = layers[#layers - 1].v, true
    else beneath, known = entry.before, entry.beforeKnown == true end
    -- No earlier value recorded: never write a guess.
    if not known then Drop(key, entry); return true, 'dropped' end
    if beneath ~= cur and not spec.put(arg, beneath) then return false, 'failed' end
    table.remove(layers)
    if #layers == 0 then Drop(key, entry) end
    return true, 'restored'
end

-- Pending layers (G15R-2): a release made while another profile was active, acted on once it is again.
local function PendingWriter(entry)
    for i = 1, #entry.layers do if entry.layers[i].pending then return entry.layers[i].w end end
end
local function SweepPending()
    if not anyPending or not db then return end
    anyPending = false
    local sid = CurrentStoreId()
    for key, entry in pairs(db.ledger) do
        if entry.profile ~= nil and PendingWriter(entry) then
            if entry.profile == sid then
                for _ = 1, #entry.layers do -- bounded: each pass removes a layer or stops
                    local w = PendingWriter(entry)
                    if not w then break end
                    if not Act(key, entry, w) then anyPending = true; break end
                    if db.ledger[key] ~= entry then break end
                end
            elseif ProfileGone(entry.profile) then Drop(key, entry)
            else anyPending = true end
        end
    end
end

-- The checks every call shares (scope 5.4 Write step 1); returns spec, arg, target or nil, reason.
local function Gate(writer, target)
    if not db then return nil, 'not-ready' end
    if readOnly then return nil, 'newer-store' end
    if type(writer) ~= 'string' or writer == '' then return nil, 'bad-writer' end
    if Prebuild() then return nil, 'search-prebuild' end
    target = Norm(target)
    if not target then return nil, 'not-allowed' end
    local spec, arg = Spec(target)
    if not spec then return nil, 'not-allowed' end
    if spec.switch and not NS.EUIFeatureOn(spec.switch) then return nil, 'target-off' end
    return spec, arg, target
end
-- In combat every call waits, one pending operation per writer and target (G15R-5).
local function Queue(writer, target, fn, ...)
    local a, b, c = ...
    NS.AfterCombat('fcs.' .. writer .. '.' .. target, function() fn(writer, target, a, b, c) end)
    return true, 'queued'
end

local Write, Release, Adopt
function Write(writer, target, value)
    local spec, arg, norm = Gate(writer, target)
    if not spec then return false, arg end
    target = norm
    value = spec.check(value)
    if value == nil then return false, 'bad-value' end
    if NS.InCombat() then return Queue(writer, target, Write, value) end
    SweepPending()
    local cur, bad, scope = spec.read(arg)
    if bad then return false, bad end
    local sid
    if spec.scope == 'profile' then sid = ProfileId(); if not sid then return false, 'no-profile-id' end end
    local key, entry = Find(spec, target, sid)
    -- G15R-1: a value changed since the top layer is adopted first; the new entry's before is it.
    if entry and cur ~= entry.layers[#entry.layers].v then Drop(key, entry); entry = nil end
    local created = not entry
    if created then
        entry = {kind = spec.kind, scope = scope or spec.scope, profile = sid, before = cur,
            beforeNil = cur == nil or nil, beforeKnown = true, layers = {}}
        key = sid and (target .. '@' .. sid) or target
    end
    local now = cur
    if cur ~= value then
        if not spec.put(arg, value) then return false, 'failed' end -- a new entry is never kept
        local back, bwhy = spec.read(arg)
        now = bwhy and value or back
    end
    SetLayer(entry, writer, now)
    if created then Keep(key, entry) end
    return true, nil, spec.reload == true
end

function Release(writer, target)
    if target == nil then
        if not db then return false, 'not-ready' end
        if readOnly then return false, 'newer-store' end
        local targets, list = {}, {}
        local function Collect(t)
            for key, entry in pairs(t) do
                local target = TargetOf(key)
                if LayerOf(entry, writer) and not targets[target] then targets[target] = true; list[#list + 1] = target end
            end
        end
        Collect(db.ledger)
        local ch = CharLedger()
        if ch then Collect(ch) end
        for _, target in ipairs(list) do Release(writer, target) end
        return true, list[1] and 'released' or 'none'
    end
    local spec, arg, norm = Gate(writer, target)
    if not spec then return false, arg end
    target = norm
    if NS.InCombat() then return Queue(writer, target, Release) end
    SweepPending()
    if spec.scope ~= 'profile' then
        local key, entry = Find(spec, target)
        if not entry then return true, 'none' end
        return Act(key, entry, writer)
    end
    local sid, ok, result = CurrentStoreId(), true, 'none'
    local prefix = target .. '@'
    for key, entry in pairs(db.ledger) do
        local i = key:sub(1, #prefix) == prefix and LayerOf(entry, writer)
        if i then
            if entry.profile == sid then ok, result = Act(key, entry, writer)
            elseif ProfileGone(entry.profile) then Drop(key, entry); if result == 'none' then result = 'dropped' end
            else entry.layers[i].pending = true; anyPending = true; result = 'pending' end
        end
    end
    return ok, result
end

-- Migration only (scope 5.4 Adopt, G15R-4): record a value a writer set before the store existed.
-- written is what it set, before what it saw first. Applies only when no entry exists; a later
-- adoption fills in a before only where none is recorded, never replaces one.
function Adopt(writer, target, written, before, beforeKnown)
    local spec, arg, norm = Gate(writer, target)
    if not spec then return false, arg end
    target = norm
    written = spec.check(written)
    if written == nil then return false, 'bad-value' end
    if before ~= nil then before = spec.check(before); if before == nil then beforeKnown = false end end
    if NS.InCombat() then return Queue(writer, target, Adopt, written, before, beforeKnown) end
    SweepPending()
    local cur, bad, scope = spec.read(arg)
    if bad then return false, bad end
    local sid
    if spec.scope == 'profile' then sid = ProfileId(); if not sid then return false, 'no-profile-id' end end
    -- A before equal to the written value was captured after another character's or profile's write.
    local known = beforeKnown == true and before ~= written
    local key, entry = Find(spec, target, sid)
    if entry then
        if entry.beforeKnown ~= true and known then
            entry.before, entry.beforeNil, entry.beforeKnown = before, before == nil or nil, true
            return true, 'filled'
        end
        return true, 'exists'
    end
    if cur ~= written then return false, 'not-current' end
    entry = {kind = spec.kind, scope = scope or spec.scope, profile = sid, before = known and before or nil,
        beforeNil = known and before == nil or nil, beforeKnown = known, layers = {{w = writer, v = cur, at = Now()}}}
    Keep(sid and (target .. '@' .. sid) or target, entry)
    return true, known and 'adopted' or 'adopted-unknown'
end

local function Register(writer, folder)
    if type(writer) ~= 'string' or writer == '' then return false end
    if folder ~= nil and (type(folder) ~= 'string' or folder == '') then return false end
    session[writer] = folder or false
    if db and not readOnly then
        local rec = db.writers[writer]
        if type(rec) ~= 'table' then rec = {}; db.writers[writer] = rec end
        rec.folder, rec.seen = folder, Now()
    end
    return true
end

-- Owner(target): the top writer and whether an earlier value is known (the active profile's entry).
local function Owner(target)
    target = Norm(target)
    local spec = db and target and Spec(target)
    if not spec then return nil end
    local _, entry = Find(spec, target, spec.scope == 'profile' and CurrentStoreId() or nil)
    if not entry then return nil end
    return entry.layers[#entry.layers].w, entry.beforeKnown == true
end

-- Entries(writer): copies for the dev kit and tests; every entry when writer is nil.
local function Entries(writer)
    local out = {}
    if not db then return out end
    local function Copy(t)
        for key, entry in pairs(t) do
            local i = writer == nil and #entry.layers or LayerOf(entry, writer)
            if i then
                local layers = {}
                for n, l in ipairs(entry.layers) do layers[n] = {w = l.w, v = l.v, pending = l.pending} end
                out[#out + 1] = {target = TargetOf(key), key = key, kind = entry.kind, scope = entry.scope, profile = entry.profile,
                    before = entry.before, beforeKnown = entry.beforeKnown == true, value = entry.layers[i].v,
                    top = entry.layers[#entry.layers].w, pending = entry.layers[i].pending == true, layers = layers}
            end
        end
    end
    Copy(db.ledger)
    local ch = CharLedger()
    if ch then Copy(ch) end
    return out
end

-- Settings(feature): the account-class settings table of one feature (nil until loaded or when read only).
local function Settings(feature)
    if not db or readOnly or type(feature) ~= 'string' or feature == '' then return nil end
    local t = db.settings[feature]
    if type(t) ~= 'table' then t = {}; db.settings[feature] = t end
    return t
end

NS.AccountStore = {
    Register = Register,
    SetCVar = function(writer, name, value)
        if type(name) ~= 'string' or name == '' then return false, 'not-allowed' end
        return Write(writer, 'cvar:' .. name, value)
    end,
    SetEllesmere = function(writer, target, value)
        if type(target) ~= 'string' or not target:match('^eui:') then return false, 'not-allowed' end
        return Write(writer, target, value)
    end,
    Release = Release, Adopt = Adopt, Owner = Owner, Entries = Entries, Settings = Settings,
}

-- Version 1 at ADDON_LOADED; a damaged table is replaced; a newer schema leaves the store read only.
local function Sane(t)
    for key, entry in pairs(t) do
        if type(entry) ~= 'table' or type(entry.layers) ~= 'table' or #entry.layers == 0 then t[key] = nil
        else
            for i = 1, #entry.layers do if entry.layers[i].pending then anyPending = true end end
        end
    end
end
local function Init()
    local t = _G.ForeverCompanionAccountDB
    if type(t) ~= 'table' then
        local damaged = t ~= nil
        t = {version = VERSION}
        if damaged then t.damaged = true end
        _G.ForeverCompanionAccountDB = t
    end
    db = t
    if type(t.version) == 'number' and t.version > VERSION then readOnly = true; return end
    t.version = VERSION
    for _, k in ipairs(TABLES) do if type(t[k]) ~= 'table' then t[k] = {} end end
    Sane(t.ledger)
    local ch = CharLedger()
    if ch then Sane(ch); if next(ch) == nil then rawset(_G.FHKEllesmereDB, 'cvarLedger', nil) end end
    for w, folder in pairs(session) do Register(w, folder or nil) end
    -- F4.RF-MIG: the account migrations (stamps in migrations[id]); a newer store returned above, so none run on it.
    if NS.RunMigrations then NS.RunMigrations('account') end
end
-- The runner's account host (Bootstrap.lua 2b): none before Init and none on a newer, read-only store.
if NS.MigrationHosts then NS.MigrationHosts.account = function() if db and not readOnly then return db end end end

-- Orphans (scope 5.6): a writer that did not register this session and whose folder is not loaded.
local function AddOnCall(fn, folder)
    local api = _G.C_AddOns
    if type(api) ~= 'table' or type(api[fn]) ~= 'function' then return nil end
    local ok, v = pcall(api[fn], folder)
    if not ok or Secret(v) then return nil end
    return v
end
local function LoginPass()
    if not db or readOnly then return end
    local ch = CharLedger()
    if next(db.ledger) == nil and not (ch and next(ch)) then return end
    if NS.InCombat() then NS.AfterCombat('fcs.login', LoginPass); return end
    if NS.ReconcileEllesmereProfiles then NS.ReconcileEllesmereProfiles() end
    SweepPending()
    local none = type(Enum) == 'table' and type(Enum.AddOnEnableState) == 'table' and Enum.AddOnEnableState.None or 0
    local sid = CurrentStoreId()
    for w, rec in pairs(db.writers) do
        local folder = type(rec) == 'table' and rec.folder
        if session[w] == nil and type(folder) == 'string' and AddOnCall('IsAddOnLoaded', folder) ~= true then
            -- Account and machine entries: only when the folder is gone or off for every character.
            local gone = AddOnCall('DoesAddOnExist', folder) == false or AddOnCall('GetAddOnEnableState', folder) == none
            for key, entry in pairs(db.ledger) do
                local i = gone and LayerOf(entry, w)
                if i then
                    if entry.profile == nil or entry.profile == sid then Act(key, entry, w)
                    elseif ProfileGone(entry.profile) then Drop(key, entry)
                    else entry.layers[i].pending = true; anyPending = true end
                end
            end
            -- Character entries: not loaded for this character is enough.
            ch = CharLedger()
            if ch then for key, entry in pairs(ch) do if LayerOf(entry, w) then Act(key, entry, w) end end end
        end
    end
end

NS.EUIFeature('storePanelScale', true)
NS.EUIFeature('storeModuleFonts', true)
NS.On('ADDON_LOADED', HUB, function(_, name)
    if name ~= addon then return end
    NS.Off('ADDON_LOADED', HUB)
    Init()
end)
NS.On('PLAYER_LOGIN', HUB, function()
    NS.Off('PLAYER_LOGIN', HUB)
    LoginPass()
end)
