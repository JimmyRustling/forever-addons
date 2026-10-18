if EUI_CLIENT_BLOCKED then return end
-- Learned-talent checks for talent-driven Hunter features.
-- Ranks are read when talents change (never per frame): first from the talent window's own API,
-- matched by the talent's localized name, else from "is the talent's spell known". A rank that
-- cannot be read is nil, and callers keep their talent-free default instead of guessing.
-- Hunter only (F1.4, AGENTS.md P8): other classes load nothing here, so NS.HunterTalents is nil for
-- them (every reader outside the hunter files checks it). /fhkprobe moved to CoreProbe.lua.
local _, NS = ...
do
    local ok, _, class = pcall(UnitClass, 'player')
    if ok and type(class) == 'string' and class ~= 'HUNTER' then return end
end
local Talents = {}
NS.HunterTalents = Talents
-- F4.BUG-MELEEPROBE (B7R-02): the melee-spell range probes (RG-03, Wing Clip / Raptor Strike) are gone: Raptor
-- Strike answered "in range" at every distance on Forever. Melee is read from the swing-range API and the item ladder.

-- Forever Hunter talents that change what we show (spell IDs: ForeverDB talent calculator,
-- client build 1.60.1.70205). Features read these through Has/Rank; see FOREVER_HUNTER_COVERAGE_PLAN.md section 0.
Talents.list = {
    loneWolf = 415370,            -- +20 % damage without a pet: no missing-pet nagging
    focusedFire = 1223755,        -- +2 % damage while the pet is out
    summonHawk = 1293241,         -- hawk slots and timers
    sniperShot = 1310687,         -- next 3 shots +10 yd: widen the range indicator
    rapidKilling = 415405,        -- kill -> next Shot +20 %: proc cue
    exposePrey = 1310532,         -- Hunter's Mark attacks can enable Mongoose Bite
    improvedTracking = 24293,     -- +1 % damage per rank (5 ranks) to the tracked creature type: tracking cue
    deadlyAspects = 19552,        -- Hawk / Beast attack-speed procs
    trueshotAura = 1299346,       -- party aura: missing-aura reminder
    bestialWrath = 19574,
    intimidation = 19577,
    hawkEye = 19498,              -- longer ranged range
    improvedStings = 1310661,
    carefulAim = 1223984,
    rapidRecuperation = 1223987,
    scatterShot = 19503,
    predatorsEdge = 1310627,
    counterattack = 19306,
    resourcefulness = 440529,
    survivalistsDiscipline = 1310496,
    striderKick = 1317257,
    laceratingStrikes = 1310533,
}

local ranks, methods, listeners = {}, {}, {}
-- Hawk Eye (19498, 3 ranks; coverage/CLASS_MECHANICS.md:217, NEEDS H-07 "+2/4/6"): yards per rank on
-- the shot maximum (F4.H4, scopes/H-NEW-5-hawk-eye-range-correction.md s3). Probe P4 confirms it.
Talents.HAWK_EYE_YARDS = 2
local rangeBonus = 0
local queued = false
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Read(fn, ...)
    if type(fn) ~= 'function' then return end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if ok and Plain(a) then return a, b, c, d, e, f end
end
local function SpellName(id)
    local name = C_Spell and Read(C_Spell.GetSpellName, id)
    return type(name) == 'string' and name or nil
end
-- F4.SC-09: the kit's answers. Any rank known: true; else this rank's true, false or nil (unknown: a reader
-- raised or was secret). Passive talents are not in the spellbook (review AP5): the kit asks the IsPlayerSpell and
-- IsSpellKnown globals too, where the client has them.
local function Known(id)
    if NS.SpellKnown(id) then return true end
    return NS.SpellRankKnown(id)
end

-- name -> {rank, maxRank} from whichever talent API the client offers.
local function TalentWindow()
    local byName, any = {}, false
    local count = _G.GetNumTalents
    local info = C_SpecializationInfo and C_SpecializationInfo.GetTalentInfo
    for tab = 1, 5 do
        local n = Read(count, tab)
        if type(n) ~= 'number' or n <= 0 then break end
        for i = 1, n do
            local name, rank, maxRank
            local t = info and Read(info, {specializationIndex = tab, talentIndex = i, tier = 1, column = 1})
            if type(t) == 'table' then name, rank, maxRank = t.name, t.rank, t.maxRank end
            if Plain(name) and type(name) == 'string' and Plain(rank) and type(rank) == 'number' then
                byName[name] = {rank = rank, maxRank = maxRank}
                any = true
            end
        end
    end
    return any and byName or nil
end

-- Forever talents are a Traits tree (API audit 2026-10-06: the Classic talent-tab API is missing,
-- so every talent read as rank 1 by its known spell). name -> {rank, maxRank} from the active
-- config; nil when the client has no Traits config (other flavours, or before login).
local function Traits()
    local CT, T = C_ClassTalents, C_Traits
    if not (CT and T) then return nil end
    local config = Read(CT.GetActiveConfigID)
    if type(config) ~= 'number' then return nil end
    local info = Read(T.GetConfigInfo, config)
    if type(info) ~= 'table' or type(info.treeIDs) ~= 'table' then return nil end
    local byName, any = {}, false
    for _, tree in ipairs(info.treeIDs) do
        local nodes = Read(T.GetTreeNodes, tree)
        for _, nodeID in ipairs(type(nodes) == 'table' and nodes or {}) do
            local node = Read(T.GetNodeInfo, config, nodeID)
            if type(node) == 'table' and type(node.entryIDs) == 'table' then
                local active = type(node.activeEntry) == 'table' and node.activeEntry.entryID
                for _, entryID in ipairs(node.entryIDs) do
                    local entry = Read(T.GetEntryInfo, config, entryID)
                    local def = type(entry) == 'table' and entry.definitionID and Read(T.GetDefinitionInfo, entry.definitionID)
                    local name = type(def) == 'table' and type(def.spellID) == 'number' and SpellName(def.spellID)
                    if name then
                        -- A choice node ranks only its chosen entry.
                        local rank = (active == nil or active == entryID) and node.activeRank or 0
                        if type(rank) == 'number' and Plain(rank) then
                            byName[name] = {rank = rank, maxRank = entry.maxRanks, source = 'talent tree'}
                            any = true
                        end
                    end
                end
            end
        end
    end
    return any and byName or nil
end

-- F4.BUG-TALENTLOOP: listeners read Rank(), which refreshed while every rank was unknown, so Rank -> Refresh ->
-- listener -> Rank never ended. While the listeners run, a nested refresh returns at once (readers get the cached
-- answer, unknown stays nil), and a lazy refresh from Rank() that reads nothing new tells no listener.
local notifying = false
local function Update(lazy)
    queued = false
    if notifying then return end
    local window = Traits() or TalentWindow()
    for key, id in pairs(Talents.list) do
        local name, rank, method = SpellName(id), nil, nil
        local row = window and name and window[name]
        if row then rank, method = row.rank, row.source or 'talent window'
        else
            -- A known talent spell proves at least one rank; an unreadable answer stays nil.
            local known = Known(id)
            if known == true then rank, method = 1, 'spell known'
            elseif known == false then rank, method = 0, 'spell not known' end
        end
        ranks[key], methods[key] = rank, method
    end
    -- Cached before the listeners run, so they read the new value. Only a Traits-tree rank 0-3 counts.
    local hawk = methods.hawkEye == 'talent tree' and ranks.hawkEye
    rangeBonus = (type(hawk) == 'number' and hawk >= 0 and hawk <= 3 and hawk == math.floor(hawk))
        and hawk * Talents.HAWK_EYE_YARDS or 0
    if lazy and next(ranks) == nil then return end
    notifying = true
    for _, fn in ipairs(listeners) do pcall(fn) end
    notifying = false
end
local Arm
local function Refresh() Arm(); Update(false) end
local function Queue()
    if queued then return end
    queued = true
    if C_Timer and C_Timer.After then C_Timer.After(0, Refresh) else Refresh() end
end
-- F4.RF-P2 (RF-CLASS-01): the talent events and the Traits walk wait for the first reader. A hunter with every
-- talent-gated feature off registers nothing and walks nothing; the first Rank, Has, Method, TreeRank, RangeBonus or
-- Refresh arms the same seven events as before (SPELLS_CHANGED stays: no probe evidence yet that TRAIT_CONFIG_UPDATED
-- fires on a Forever talent learn, ROADMAP probe 2). The first Rank also queues the one refresh the login event
-- used to queue. Once armed the events stay: no consumer says when it turns off.
local driver
function Arm()
    if driver or select(2, UnitClass('player')) ~= 'HUNTER' then return end
    driver = CreateFrame('Frame')
    for _, event in ipairs({'PLAYER_LOGIN', 'SPELLS_CHANGED', 'CHARACTER_POINTS_CHANGED', 'PLAYER_TALENT_UPDATE', 'TRAIT_CONFIG_UPDATED',
        'ACTIVE_TALENT_GROUP_CHANGED', 'PLAYER_LEVEL_UP'}) do
        pcall(driver.RegisterEvent, driver, event)
    end
    driver:SetScript('OnEvent', Queue)
end

-- Rank learned (0 = not learned), or nil when the client would not say.
function Talents.Rank(key)
    local first = not driver
    if first then Arm() end
    if ranks[key] == nil and not queued and next(ranks) == nil then Update(true) end
    if first and driver and C_Timer and C_Timer.After then Queue() end
    return ranks[key]
end
function Talents.Has(key) return (Talents.Rank(key) or 0) > 0 end
function Talents.Method(key)
    if not driver then Talents.Rank(key) end
    return methods[key]
end
-- The rank only when the Traits tree gave it; nil from the talent window or a known spell, which
-- prove a rank but not which one (H-NEW-5 s3: a distance is never guessed).
function Talents.TreeRank(key)
    local rank = Talents.Rank(key)
    if methods[key] == 'talent tree' then return rank end
end
-- Hawk Eye's yards (0 when its tree rank is unknown). RangeBackend decides whether the client's own
-- Auto Shot range already counts it.
function Talents.RangeBonus()
    if next(ranks) == nil then Talents.Rank('hawkEye') end
    return rangeBonus
end
-- Called (protected) after every talent change, once per burst of events.
function Talents.OnChange(fn) if type(fn) == 'function' then listeners[#listeners + 1] = fn end end
Talents.Refresh = Refresh

SLASH_FHKTALENTS1 = '/fhktalents'
SlashCmdList.FHKTALENTS = function()
    Refresh()
    local keys = {}
    for key in pairs(Talents.list) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local rank = ranks[key]
        print(('FHK talents: %s (%d) = %s via %s'):format(key, Talents.list[key],
            rank == nil and 'unknown' or tostring(rank), methods[key] or 'no readable source'))
    end
end
