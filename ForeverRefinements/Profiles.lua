if EUI_CLIENT_BLOCKED then return end
-- Companion settings ride with the Ellesmere profile (audit F01/F41).
-- Gameplay and appearance keys live on EllesmereUIDB.profiles[name].fhkEllesmere
-- and are read through a metatable on FHKEllesmereDB, so switch, copy, rename,
-- delete and export follow Ellesmere natively. Per-character keys (binding
-- ownership, version flags) stay in FHKEllesmereDB itself. Restore snapshots live
-- in the profile's own store (compliance review 3 M2), so they follow it too.
-- Plugin rules: no Ellesmere function is hooked. Profile changes are read through
-- Ellesmere's public calls and callbacks (GetActiveProfileData / GetActiveProfileName,
-- RegisterDarkModeRefresh, RegisterOnHide) and reconciled on login.
local addon = ...
local EUI, NS = _G.EllesmereUI, _G.FHKEllesmereNS
if not EUI or not NS then return end

local STORE_KEY = 'fhkEllesmere'
-- Keys that describe how the UI looks and behaves. Everything else stays per character.
local PROFILE_KEYS = {}
for _, key in ipairs({
    -- range, corpse and marker cues
    'indicators', 'attackPulses', 'attackCueSize', 'showRangeUnits', 'nameplateRangeText', 'nameplateRangeTextInRange', 'nameplateRangeTextOthers', 'rangeNameColors',
    'targetRangeGlow', 'nonTargetRange', 'lootCues', 'skinCues', 'cueFades', 'cueOutAlpha', 'nameplateOpacity', 'nameplateGlows',
    'rarityLevelColours',
    -- colours and bars
    'damageTrails', 'healthBarColors', 'resourceBarColors', 'healthTextColors', 'resourceTextColors',
    'petHappinessColors', 'petMoodIcon', 'petMoodStyle', 'petMoodStrip', 'petMoodHideHappy', 'resourceBarZones', 'darkHealthLine', 'fleeTick', 'petAggroPlates', 'totOnYou', 'extraCombatIcons', 'petCombatIcon', 'petCombatSize', 'petCombatX', 'petCombatY', 'lootInHealthText',
    -- frame and nameplate looks (parity agent K, 2026-10-07)
    'plateLootIcon', 'lootHealthIcon', 'percentFirstText',
    -- Execute Mark look and glow (parity agent R, 2026-10-07)
    'executeMark',
    'vividCueText', 'vividBarFills', 'pixelIconEdges', 'pixelBarSeparators',
    -- Stop Attacking Mark (H-RET-1A, F4.H3rA): hunterCues.stopMark, .stopMarkPulse and .stopMarkSize are look and behaviour
    -- settings per profile (the shared hunterCues table), its Held Color is hunterColors.ccHeld; no per-character or account key.
    -- warnings, XP, press feedback, swing cursor and swing timing. hunterColors also holds the range
    -- bracket colors (rangeMelee, rangeDeadZone, rangeShoot, rangeFar, rangeOut, rangeUnknown; agent S,
    -- 2026-10-07; the warrior band's rangeCharge and rangeTooClose, WAR-NEW-1): look settings, so per profile with the rest of the table. summonBar is the retired
    -- Pets And Summons bar (2026-10-07): kept so its saved values stay with the profile, never read;
    -- petSummonGlow is the Pet Missing glow on Ellesmere's action buttons that replaced it.
    'warnings', 'xpText', 'actionPress', 'swingCursor', 'reduceMotion', 'keyboardKeyLabels', 'aspectAdvisor', 'summonBar', 'petSummonGlow', 'petElements', 'petFood', 'hunterCues', 'hunterAuras', 'levelingQoL', 'autoTrain', 'hunterColors', 'cdmLabels', 'swingTimers', 'weaveTiming',
    -- Combined Swing (G-NEW-6): the Combined Bar look, and the profile marker that the one-time Swing
    -- Layout reconcile ran for this profile; swingTimersCopied: the profile marker that the one-time legacy swing copy ran
    -- for this profile (F4.RF-BF2, XV-F-01). Both are migration stamps (NS.EllesmereProfileStamps): no Reset clears them.
    'combinedSwing', 'swingLayoutReconciled', 'swingTimersCopied',
    -- hawkSinceCast (the Summon Hawk Timer, retired by F4.H1r) is no longer a key: a saved table stays unread.
    -- Pet Health Cue (H-57, F4.H6): a look and behaviour setting (the Center Mark spot included)
    'petHealthCue',
    -- quick wins (agent F, 2026-10-06)
    'pvpTimer', 'nameplateClassIcons', 'audioBroker', 'fleeMark', 'darkLine', 'petCombatOpacity', 'rangePreset',
    -- Element Opacity (G-NEW-5, F4.G5): a look setting
    'elementOpacity',
    -- Dim in Combat (G-NEW-23, F4.G23): a look and behaviour setting
    'combatDim',
    -- Resurrection helpers (G-NEW-3, F4.G3): behaviour settings
    'resurrection',
    -- Target Quest Mark (G-NEW-10, F4.G10): a look and behaviour setting
    'targetQuestMarker',
    -- Hostile Player Alert (G-NEW-24, F4.G24): a look and behaviour setting (the alert color is in hunterColors)
    'hostileAlert',
    -- Enemy Abilities (G-NEW-43 Part A, F4.G43): a look and behaviour setting (no colour, no character key)
    'enemyAbilities',
    -- Danger Mob Alert (G-NEW-39, F4.G39): a look and behaviour setting (the alert color is in hunterColors)
    'dangerAlert',
    -- Quest Tracker Objective Colors (G-NEW-28, F4.G28): a look setting (the three colors are in hunterColors)
    'questObjectiveColors',
    -- Quest Log Text Polish (G-NEW-29, F4.G29): a look setting (enabled, difficulty, markWidth; the four colors are in hunterColors)
    'questLogColors',
    -- Profession Cap Cue (G-NEW-11, F4.G11): behaviour settings (the cue color is in hunterColors)
    'professionCap',
    -- Weapon Skill Cue (G-NEW-21, F8.G21): behaviour settings (the cue color is in hunterColors)
    'weaponSkillCue',
    -- Reputation Follows (G-NEW-40, F4.G40): enabled, mode, returnToChoice are behaviour, per profile. The faction the
    -- player picked and the one we set last are per character (NS.EllesmereCharacterKeys).
    'repFollow',
    -- Beast Training guard (G-NEW-16, F4.G16): a behaviour setting
    'beastTraining',
    -- Shared Cooldown Split (G-NEW-17, F4.G17): a look and behaviour setting (the divider color is in hunterColors)
    'cdmSplit',
    -- Next Shot Advisor (G-NEW-22, F7.G22, hunter): look and behaviour settings (the highlight tint is in hunterColors),
    -- including Amendment A part A-1 (F7.G22A): melee, guard, procs, expected, margin, barHeight
    -- and Amendment B part B-1 (F7.G22B): queue, queueScale, queueAlpha, grow, auto (the Auto Shot Color is in hunterColors)
    'nextShot',
    -- Totems Left Behind (SHA-NEW-1, F8.SHA1, shaman) and Drain Soul Mark (WLK-NEW-3, F8.WLK3, warlock): look and
    -- behaviour settings (their colors are in hunterColors)
    'totemsBehind', 'drainSoulMark',
    -- Banked Cat Energy (DRU-NEW-1, F8.DRU1, druid): look and behaviour settings (its two colors are in hunterColors)
    'furorBank',
    -- class kits (2026-10-06); classStockSoulstone stays per character (Weapon Enchants retired by F4.CUT-1)
    'classBuffs', 'classStock', 'behindIndicator', 'classCues', 'energyTick', 'totOnPet', 'rankNotifier', 'ammoBuy', 'restock', 'vendorRestock', 'ufTextVariants',
    -- center HUD position
    'point', 'relPoint', 'x', 'y',
}) do PROFILE_KEYS[key] = true end
-- Retired with their features (audit 2026-10-07, Batch 1 strip): alignPowerText, statusIconBadge,
-- combatIconStyle, combatBlockSize, combatBlock, chromeVisibility, autoGearMode. Values already
-- saved stay in the profile store, unread; the restore snapshots (chromeVisibilityBefore) remain.
-- Batch 2b P4 (swing, 2026-10-07): swingHeaderView (the per-character Swing Timer header choice) is
-- retired with our swing bars; a saved value stays on the character, unread.
-- SC-16 (2026-10-12): rarityMarkers, rarityIcons, rarityMarkerStyle, rarityIconSize, rarityIconPosition,
-- raritySkulls, rarityQuestCount and aggroPlates were read by no file (the features that used them are
-- gone); they leave the profile keys and the Nameplates Reset. Values already saved stay in the profile
-- store, unread.
NS.EllesmereProfileKeys = PROFILE_KEYS
-- Migration stamps on the profile (F4.RF-BF2). A stamp is a version flag, not look or tuning (player ruling 2026-10-17,
-- via the lead): no Reset may clear it, or an old character's settings would be copied over a profile just reset. So
-- these profile keys are in no Reset list (Validate.lua SC-6 exempts them). damageTrails.quickApplied is the same kind of
-- stamp inside a profile table: the Resets clear only damageTrails.unitframes and .nameplates, never the table.
NS.EllesmereProfileStamps = {
    swingTimersCopied = 'the one-time legacy swing copy ran for this profile (SwingIntegration.lua MigrateLegacy)',
    -- G-NEW-6 GN6O-1 amended (lead, 2026-10-17, P4 / G34R-9): the Swing Layout reconcile stamp survives Resets too.
    swingLayoutReconciled = 'the one-time Swing Layout reconcile ran for this profile (SwingIntegration.lua MigrateLayout)',
    -- F4.RF-FEAT03 (R10): weaveTiming holds the plant migration stamps (plantMigrated, plantSecondsBefore), the fold stamp
    -- (rbamFolded, resetRangedOnMeleeBefore) and the dormant values of the retired estimates; Restart Bow After Melee is the
    -- one choice in it and a Reset keeps it (a behaviour choice, G34R-9). No Reset list names the key.
    weaveTiming = 'Restart Bow After Melee, the plant and fold migration stamps and the dormant retired estimates (WeaveTiming.lua)',
}
-- Per character on purpose (CLAUDE.md: classify every key). Read by the tests.
NS.EllesmereCharacterKeys = {
    questBar = 'owns this character\'s key bindings on bar 8',
    questBarKeys = 'binding ownership',
    talentPlan = 'this character\'s talent picks',
    classStockSoulstone = 'this character\'s soulstone timer',
    reviewedProfileApplied = 'one-time owner preset flag',
    reviewedProfileBefore = 'owner preset restore point',
    advancedOptions = 'options window preference',
    hunterSetBefore = 'recommended-set undo points per profile store id (character-owned; every class, G-NEW-20)',
    previewScenario = 'options window preference',
    swingTimersMigrated = 'one-time migration flag (this character\'s record of the legacy swing copy, still read so it never runs again; the profile marker swingTimersCopied is the gate, F4.RF-BF2)',
    swingLayoutMigrated = 'one-time migration flag (G-NEW-6 Swing Layout reconcile; the profile marker swingLayoutReconciled is the gate)',
    hunterAuraPicked = 'options window preference (the aura the Hunter Auras picker shows)',
    hunterAuraCopyFrom = 'options window preference (Apply All Settings From)',
    framePreviewUnit = 'options window preference (the unit the Unit Frames > Frame Cues header shows; G8)',
    previewHintDismissed = 'options window preference (the header hint "Click elements to scroll to and highlight their options" went with the first preview click on this character; G-NEW-7)',
    -- Matrix #23 (agent O, 2026-10-07): the rest of what lives on FHKEllesmereDB itself.
    repFollowChoice = 'the faction this character picked for the reputation bar (Reputation Follows returns to it, G-NEW-40)',
    repFollowLastSet = 'the faction Reputation Follows set last, so a reload cannot mistake it for the player\'s choice (G-NEW-40, BWR-15)',
    rankNotifierIgnore = 'spells this character chose to stop hearing about (New Spell Alerts)',
    rankNotifierCosts = 'trainer prices this character has seen, by spell id, in copper (Next Training Cost; a reputation discount differs per character; a Reset keeps them)',
    restockCharacter = 'this character\'s vendor restock state (rawset, Restock.lua)',
    resourceTextSeeded = 'one-time owner preset flag (resource text seeded once per character)',
    nativeSwingVersion = 'one-time migration flag (Ellesmere swing timer setup)',
    hunterSwing = 'legacy swing settings from before 1.9, read once by the swing timer migration',
    probe = 'this character\'s last /fhkprobe answers (HunterTalents.lua), for the developers',
    -- Restore snapshots: the FHKEllesmereDB key is a proxy keyed by profile name; the snapshots
    -- themselves live in each profile's own store (_snapshots), so they follow copy, rename and delete.
    themePresets = 'restore snapshots per profile name (proxy into each profile\'s _snapshots)',
    classHUD = 'restore snapshots per profile name (proxy into each profile\'s _snapshots)',
    chromeVisibilityBefore = 'restore snapshots per profile name (proxy into each profile\'s _snapshots)',
    combatLayout = 'restore snapshots per profile name (proxy into each profile\'s _snapshots)',
    storeOwners = 'which profile owns each companion store id (copy detection, Reconcile)',
    cvarLedger = 'restore records of server-character CVars (AccountStore.lua; the account-wide ones are in ForeverCompanionAccountDB, NS.EllesmereAccountKeys)',
    profileMigrated = 'one-time migration flag (settings moved onto the Ellesmere profile)',
    -- F4.RF-MIG: the runner's character stamps (each profile store keeps its own in store._migrations, internal like
    -- _storeId). Version flags: no Reset clears them.
    _migrations = 'one-time migration stamps of this character (id -> true or its record; Bootstrap.lua 2b)',
    _preProfile = 'this character\'s values the profile migration replaced (kept for recovery)',
    nextShotLearned = 'what this character learned (Next Shot Advisor: the average fight length, G-NEW-22)',
    -- LT-013 (F1.RR-07): two more keys kept raw on FHKEllesmereDB.
    refinementVersion = 'one-time migration flag (Companion.lua neutral fill repair, once per character)',
    lastBlockedAction = 'this character\'s last blocked action (CoreProbe.lua), for /fhkprobe blocked',
    -- SC6C-7 (F4.SC-06): four keys kept raw (rawset) on FHKEllesmereDB, classified here so a refactor through the
    -- profile metatable cannot move them silently.
    quickDamageTrailApplied = 'one-time migration flag (DamageTrail.lua: the 0.28 s flash duration became 0.18 s; this character\'s record, still read; the profile stamp damageTrails.quickApplied is the gate, F4.RF-BF2)',
    damageTrailDurationBefore = 'restore point of that migration (DamageTrail.lua: the durations it replaced)',
    fleeLearned = 'what this character learned (Flee Mark: creatures seen fleeing, by name; UnitRefinements.lua)',
    restockSeen = 'what this character learned (Auto-Buy Ammo: the best tier bought or carried per ammo type; AmmoBuy.lua)',
}
-- Shared idle gate (audit F35): sweeps run at full rate only while something
-- live can change (combat, a target or focus, visible nameplates, unlock mode).
local function Yes(v) return not (issecretvalue and issecretvalue(v)) and v == true end
local function Unlocked()
    if type(EUI.IsUnlockModeActive) ~= 'function' then return false end
    local ok, on = pcall(EUI.IsUnlockModeActive, EUI)
    return ok and on == true
end
function NS.EllesmereBusy()
    if Yes(InCombatLockdown()) or Unlocked() then return true end
    if Yes(UnitExists('target')) or Yes(UnitExists('focus')) then return true end
    local np = _G.EllesmereNameplates_NS
    return np and type(np.plates) == 'table' and next(np.plates) ~= nil or false
end
-- Two always-on drivers ask every frame (performance review M1): answer once per frame.
local intervalAt, intervalValue
local function Interval()
    local now = GetTime and GetTime()
    if now ~= nil and now == intervalAt then return intervalValue end
    intervalAt, intervalValue = now, NS.EllesmereBusy() and .15 or 1
    return intervalValue
end
NS.EllesmereSweepInterval = Interval
-- One shared reduced-motion preference (audit F46): animated features read this.
function NS.EllesmereReduceMotion() return type(FHKEllesmereDB) == 'table' and FHKEllesmereDB.reduceMotion == true end

local function Copy(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = Copy(x) end
    return out
end

-- Ellesmere's profile list and the active profile, through its public calls when it has them.
local function ProfilesTable()
    if type(EUI.GetProfileList) == 'function' then
        local ok, _, profiles = pcall(EUI.GetProfileList)
        if ok and type(profiles) == 'table' then return profiles end
    end
    local root = _G.EllesmereUIDB
    return root and type(root.profiles) == 'table' and root.profiles or nil
end
local function ActiveName()
    if type(EUI.GetActiveProfileName) == 'function' then
        local ok, name = pcall(EUI.GetActiveProfileName)
        if ok and type(name) == 'string' then return name end
    end
    local root = _G.EllesmereUIDB
    return root and root.activeProfile or 'Default'
end
local function ActiveProfileTable()
    if type(EUI.GetActiveProfileData) == 'function' then
        local profile = EUI.GetActiveProfileData()
        if type(profile) == 'table' then return profile end
    end
    local profiles = ProfilesTable()
    local profile = profiles and profiles[ActiveName()]
    return type(profile) == 'table' and profile or nil
end
NS.EllesmereActiveProfileName = ActiveName

local fallback, lastStore, loadedName
-- The resolved store (performance review S3): the proxy below is read hundreds of times per
-- sweep. A new profile table or a new store table behind it takes the full lookup again.
local cProfile, cStore
local function ForgetStore() cStore = nil end
local SNAP = '_snapshots'
-- Migration stamps (F4.RF-MIG, the runner in Bootstrap.lua 2b): store._migrations[id] on each profile store (internal,
-- like _storeId and _snapshots: no profile key, in no Reset list) and FHKEllesmereDB._migrations for the character.
local MIGRATIONS = '_migrations'
-- The profile migrations run once on every store that becomes active (after Attach): the first one at ADDON_LOADED,
-- then a switch, an import, Reset ALL or a first visit, before any setting is read from it. The settings revision is
-- bumped first, so a body that reads through a settings accessor reads this store.
local attached, migratedStore
local function Migrated(store)
    if attached and store ~= migratedStore then
        migratedStore = store
        if NS.BumpEllesmereSettingsRevision then NS.BumpEllesmereSettingsRevision() end
        if NS.RunMigrations then NS.RunMigrations('profile', store) end
    end
    return store
end
-- The active profile's companion table. A profile seen for the first time
-- starts as a copy of the last one, so switching never drops you to defaults.
local function Store()
    if cStore then
        local profile = ActiveProfileTable()
        if profile ~= nil and profile == cProfile and profile[STORE_KEY] == cStore then return cStore end
    end
    local profile = ActiveProfileTable()
    if not profile then fallback = fallback or {}; return Migrated(fallback) end
    local store = profile[STORE_KEY]
    if type(store) ~= 'table' then
        store = Copy(lastStore or fallback or {})
        -- A new profile is a new store (suite review SC-1): no id and no restore points.
        store._storeId = nil; store[SNAP] = nil
        profile[STORE_KEY] = store
    end
    lastStore = store
    cProfile, cStore = profile, store
    return Migrated(store)
end
NS.EllesmereProfileStore = Store

-- Restore snapshots (theme backups, class HUD, menu visibility, combat layout) are kept per
-- profile name. They live in that profile's store under _snapshots, so Ellesmere's own copy,
-- rename and delete carry them with no hook. FHKEllesmereDB.<key> stays a table keyed by
-- profile name for every caller: a proxy that reads and writes the named profile's store.
local NAME_KEYED = {'themePresets', 'classHUD', 'chromeVisibilityBefore', 'combatLayout'}
local function NamedStore(name, create)
    if name == ActiveName() then
        if create or ActiveProfileTable() then return Store() end
        return fallback
    end
    local profiles = ProfilesTable()
    local profile = profiles and profiles[name]
    local store = type(profile) == 'table' and profile[STORE_KEY]
    return type(store) == 'table' and store or nil
end
local snapshotProxies = {}
local function SnapshotProxy(key)
    if snapshotProxies[key] then return snapshotProxies[key] end
    local proxyTable = setmetatable({}, {
        __index = function(_, name)
            if type(name) ~= 'string' then return nil end
            local store = NamedStore(name)
            local snaps = store and store[SNAP]
            return type(snaps) == 'table' and snaps[key] or nil
        end,
        __newindex = function(_, name, value)
            if type(name) ~= 'string' then return end
            local store = NamedStore(name, value ~= nil)
            if type(store) ~= 'table' then return end
            local snaps = store[SNAP]
            if type(snaps) ~= 'table' then
                if value == nil then return end
                snaps = {}; store[SNAP] = snaps
            end
            snaps[key] = value
            if next(snaps) == nil then store[SNAP] = nil end
        end,
    })
    snapshotProxies[key] = proxyTable
    return proxyTable
end
-- Every profile's snapshot of one kind, for one-off migrations: fn(name, snapshot).
function NS.EachEllesmereProfileSnapshot(key, fn)
    local profiles = ProfilesTable()
    for name, profile in pairs(profiles or {}) do
        local store = type(profile) == 'table' and profile[STORE_KEY]
        local snaps = type(store) == 'table' and store[SNAP]
        if type(snaps) == 'table' and snaps[key] ~= nil then fn(name, snaps[key]) end
    end
end
-- Kept for callers written before snapshots moved into the store: nothing to stamp now.
function NS.EllesmereStampSnapshot() end

local function NewId() return ('%08x%04x'):format(math.random(0, 0x7fffffff), math.random(0, 0xffff)) end
-- Runtime identity distinguishes a rename from copy-then-delete before the panel closes (RT-01).
local knownStores = {}
-- Copies and imports (SC-1, compliance review 3 M2). Ellesmere copies a profile, and an import
-- starts from a copy of the current profile, so a copied store keeps the source's _storeId. The
-- store this character last saw under that id is the original (a rename keeps it); every other
-- store with the id is a copy: it gets its own id and starts without restore points, so an old
-- snapshot never writes itself into another profile.
local function Reconcile()
    local db = _G.FHKEllesmereDB
    local profiles = ProfilesTable()
    if type(db) ~= 'table' or type(profiles) ~= 'table' then return end
    local owners = rawget(db, 'storeOwners')
    if type(owners) ~= 'table' then owners = {}; rawset(db, 'storeOwners', owners) end
    local byId, names = {}, {}
    for name, profile in pairs(profiles) do
        local store = type(profile) == 'table' and profile[STORE_KEY]
        if type(store) == 'table' then
            if type(store._storeId) ~= 'string' then store._storeId = NewId() end
            local list = byId[store._storeId] or {}; byId[store._storeId] = list
            list[#list + 1] = name
            names[#names + 1] = name
        end
    end
    local live = {}
    for id, list in pairs(byId) do
        table.sort(list)
        local original = list[1]
        for _, name in ipairs(list) do if owners[id] == name then original = name end end
        if knownStores[id] then
            original = nil
            for _, name in ipairs(list) do if profiles[name][STORE_KEY] == knownStores[id] then original = name end end
        end
        local kept = original and profiles[original][STORE_KEY]
        for _, name in ipairs(list) do
            local store = profiles[name][STORE_KEY]
            -- Two names on one table is not a copy (nothing to separate).
            if name ~= original and store ~= kept then
                store._storeId = NewId(); store[SNAP] = nil
                owners[store._storeId] = name; live[store._storeId] = true; knownStores[store._storeId] = store
                if store == cStore then ForgetStore() end
            end
        end
        owners[id] = original; live[id] = original ~= nil and true or nil
        knownStores[id] = kept
    end
    for id in pairs(owners) do if not live[id] then owners[id] = nil end end
    for id in pairs(knownStores) do if not live[id] then knownStores[id] = nil end end
    -- Recommended-set Undo belongs to this character and the exact store Turn On changed (RT-01).
    -- Names can be reused by delete/copy/import, so never use a name alone as proof of ownership.
    -- The shipped legacy flat point is adopted once by the settled active store (H-42 migration).
    local points = rawget(db, 'hunterSetBefore')
    if type(points) == 'table' then
        local _, first = next(points)
        if type(first) == 'boolean' then
            local name = ActiveName()
            local profile = profiles[name]
            local store = type(profile) == 'table' and profile[STORE_KEY]
            points = type(store) == 'table' and type(store._storeId) == 'string'
                and {[name] = {storeId = store._storeId, values = points}} or nil
        end
        -- If Ellesmere has no settled active store yet, keep the flat legacy point for a later try.
        if points then
            local kept = {}
            for _, point in pairs(points) do
                if type(point) == 'table' and type(point.storeId) == 'string' and type(point.values) == 'table' then
                    local name = owners[point.storeId]
                    if name then kept[name] = point end -- follows a rename; copies got another id above
                end
            end
            rawset(db, 'hunterSetBefore', next(kept) and kept or nil)
        end
    end
    -- The owner preset's restore point names its profile: follow a rename, drop a delete.
    local before = rawget(db, 'reviewedProfileBefore')
    if type(before) == 'table' and type(before.name) == 'string' and profiles[before.name] == nil then
        local moved
        if type(before.storeId) == 'string' then moved = owners[before.storeId] end
        if moved then before.name = moved else rawset(db, 'reviewedProfileBefore', nil) end
    end
end
NS.ReconcileEllesmereProfiles = Reconcile
NS.ValidateEllesmereSnapshots = Reconcile
-- Companion-owned identity, for character-owned snapshots outside this storage module.
function NS.EllesmereProfileStoreId() return Store()._storeId end
-- Whether any Ellesmere profile still carries a store with this id (a deleted profile's id is gone).
function NS.EllesmereProfileStoreExists(id)
    if type(id) ~= 'string' then return false end
    for _, profile in pairs(ProfilesTable() or {}) do
        local store = type(profile) == 'table' and profile[STORE_KEY]
        if type(store) == 'table' and store._storeId == id then return true end
    end
    return false
end

local proxy = {
    __index = function(_, key) if PROFILE_KEYS[key] then return Store()[key] end end,
    __newindex = function(t, key, value)
        if PROFILE_KEYS[key] then Store()[key] = value else rawset(t, key, value) end
    end,
}

-- F4.CUT-1 (audit-2026-10-17/F4_CUT_LIST.md, approved by the player 2026-10-17): the saved settings of the features
-- the cut list removed are dropped, from the active profile store and from the character, at load and on every profile
-- switch (idempotent: once a store is clean nothing is left to drop, so no version flag). The restore snapshots stay
-- (P1: themePresets keeps the backup the one-time Restore Original Look needs).
local RETIRED_KEYS = {'levelScreenshot', 'weaponEnchants', 'weaponEnchantsLearned', 'chatQuiet'}
NS.EllesmereRetiredKeys = RETIRED_KEYS
local function DropRetired(db)
    local store = Store()
    for _, key in ipairs(RETIRED_KEYS) do
        store[key] = nil
        if type(db) == 'table' then rawset(db, key, nil) end
    end
end

-- First load: move this character's existing settings onto the active profile
-- (unless that profile already carries companion settings from another
-- character, which win). Replaced values are kept under _preProfile.
local function Attach(db)
    if getmetatable(db) == proxy then return end
    ForgetStore()
    local store = Store()
    local moved
    for key in pairs(PROFILE_KEYS) do
        local value = rawget(db, key)
        if value ~= nil then
            if store[key] == nil then store[key] = value
            else
                db._preProfile = db._preProfile or {}
                db._preProfile[key] = value
            end
            rawset(db, key, nil); moved = true
        end
    end
    if moved then db.profileMigrated = 1 end
    setmetatable(db, proxy)
    DropRetired(db)
    loadedName = ActiveName()
    -- Snapshots saved per character before 1.9.5 move into their profile's store. One stamped
    -- with another store (SC-1: Reset ALL or an import replaced it) is dropped.
    local stamps = rawget(db, 'snapshotStores')
    for _, key in ipairs(NAME_KEYED) do
        local old = rawget(db, key)
        local target = SnapshotProxy(key)
        if type(old) == 'table' and old ~= target then
            for name, value in pairs(old) do
                local store = type(name) == 'string' and NamedStore(name, name == loadedName)
                local stamp = type(stamps) == 'table' and type(stamps[key]) == 'table' and stamps[key][name]
                local valid = type(store) == 'table' and (not stamp or stamp == store._storeId)
                if valid and target[name] == nil then target[name] = value end
            end
        end
        rawset(db, key, target)
    end
    rawset(db, 'snapshotStores', nil)
    Reconcile()
    -- A settings table read before the profile store was attached (the kit's NS.Settings cache) may
    -- be one that just moved aside: every cached setting is read again from the store (F1.1).
    if NS.BumpEllesmereSettingsRevision then NS.BumpEllesmereSettingsRevision() end
    -- F4.RF-MIG: the character's migrations, then the attached store's (Store() runs them on a store it has not run).
    attached = true
    if NS.RunMigrations then NS.RunMigrations('char', db) end
    ForgetStore(); Store()
end
NS.AttachEllesmereProfile = Attach
-- The runner's hosts once attached (before, nothing runs: the keys are still moving onto the profile).
if NS.MigrationHosts then
    NS.MigrationHosts.profile = function() return attached and Store() or nil end
    NS.MigrationHosts.char = function() local db = _G.FHKEllesmereDB; return attached and type(db) == 'table' and db or nil end
end

-- Re-sync live features after the active profile changes.
local function Resync()
    ForgetStore()
    DropRetired(type(FHKEllesmereDB) == 'table' and FHKEllesmereDB or nil)
    if NS.BumpEllesmereSettingsRevision then NS.BumpEllesmereSettingsRevision() end
    for _, name in ipairs({'SyncEllesmereAspects', 'SyncEllesmerePetSummonGlow', 'SyncEllesmerePetHealthCue', 'SyncEllesmerePetElements', 'SyncEllesmerePetFood', 'SyncEllesmereHunterCues', 'SyncEllesmereHunterAuras','SyncEllesmereLeveling', 'SyncEllesmereAutoTrain', 'SyncEllesmereClassBuffs', 'SyncEllesmereClassStock', 'SyncEllesmereClassCues', 'SyncEllesmereRankNotifier', 'SyncEllesmereAmmoBuy', 'SyncEllesmereRestock', 'ApplyEllesmereHunterColours', 'SyncEllesmereCdmLabels', 'SyncEllesmereWarnings', 'SyncEllesmerePressFeedback', 'SyncEllesmereCueFades', 'SyncEllesmereNameplateOpacity',
        'ApplyEllesmereIndicators', 'RefreshEllesmereRarity',
        'SyncEllesmereUnitRefinements', 'SyncEllesmereVividTheme', 'SyncEllesmereCueText',
        'ApplySwingCursor', 'PaintEllesmereResourceBars', 'AnchorEllesmereHUD',
        -- Review R3-2: features that register events only while on must re-sync too. Validate.js
        -- checks this list against every Sync function in the addon.
        'SyncEllesmereXPText', 'SyncEllesmereSwingTimers', 'SyncEllesmereResourceSweep',
        'SyncEllesmerePvpTimer', 'SyncEllesmereNameplateClassIcons', 'SyncEllesmereAudioBroker',
        'SyncEllesmereIndicatorVisibility', 'SyncEllesmereWeaveTiming',
        'SyncEllesmereElementOpacity', 'SyncEllesmereResurrection', 'SyncEllesmereTargetQuestMark', 'SyncEllesmereProfessionCap', 'SyncEllesmereWeaponSkillCue', 'SyncEllesmereRepFollow', 'SyncEllesmereBeastTraining', 'SyncEllesmereSharedCooldownSplit', 'SyncEllesmereNextShot', 'SyncEllesmereHostileAlert', 'SyncEllesmereEnemyAbilities', 'SyncEllesmereDangerAlert', 'SyncEllesmereQuestObjectiveColors', 'SyncEllesmereQuestLogColors'}) do
        if type(NS[name]) == 'function' then pcall(NS[name]) end
    end
    if EUI.RefreshPage then pcall(EUI.RefreshPage, EUI) end
end
NS.SyncEllesmereProfileFeatures = Resync
-- A switch in combat (Ellesmere's profile keybind works in combat): settings follow at once,
-- the ~35 feature syncs (some touch secure buttons) wait for combat to end (suite review SC-7).
local resyncAfterCombat = false
local function ResyncWhenSafe()
    local ok, combat = pcall(InCombatLockdown)
    if ok and combat == true and NS.EllesmereProfileDriver then
        resyncAfterCombat = true; NS.EllesmereProfileDriver:RegisterEvent('PLAYER_REGEN_ENABLED')
    else Resync() end
end
-- Run on Ellesmere's public profile / dark-mode refresh callback and when the panel closes.
-- A new name or a new store behind the same name (an import, Reset ALL) resyncs the features.
local seenStore
local function CheckSwitch()
    local name = ActiveName()
    local profile = ActiveProfileTable()
    local store = profile and profile[STORE_KEY]
    if loadedName and name ~= loadedName then
        loadedName = name
        ForgetStore(); seenStore = Store()
        ResyncWhenSafe()
    elseif seenStore and store ~= nil and store ~= seenStore then
        ForgetStore(); seenStore = Store()
        ResyncWhenSafe()
    else
        seenStore = seenStore or (store ~= nil and store) or nil
    end
end
NS.CheckEllesmereProfileSwitch = CheckSwitch

-- A native module Reset (9.3.4) also resets the companion settings shown on that
-- module's pages (audit F02); on 9.3.5+ each Forever Refinements sidebar row's Reset
-- clears the lists of the Ellesmere modules it mirrors. Entries are whole keys or {key, subkey}.
-- A row's Reset covers every setting its pages show (stress test, 2026-10-07), including shared
-- Hunter Colors tokens and settings of another module's key that a section moved onto the row.
-- LT-033 (F4.SC-11, ResetInventoryTests.lua): and only those. Settings a class row shows (a class kit,
-- the Hunter or Warlock pages) are that class row's, never a shared row's. Entry fields:
--   {key, except = {...}}  the table but the listed keys (shown on another shared row);
--   shared = true          the key or {key, subkey} but what the player's class row claims (CLASS_RESET_KEYS):
--                          one table, two rows (the warnings table: the lanes here, the hunter warnings there);
--                          own = {...} lists keys of that table this row shows too, cleared whatever the class claims;
--   onlyFor = {CLASS = true} or notFor = 'CLASS': this row shows the setting for those classes only.
local RESET_KEYS = {
    _EUIGlobal = {'vividCueText','vividBarFills','pixelIconEdges','pixelBarSeparators','reduceMotion','audioBroker','elementOpacity','combatDim',
        {'levelingQoL', 'mirrorSkin'}, {'hunterColors', 'mirrorBreath'}, {'hunterColors', 'mirrorFatigue'}, {'hunterColors', 'mirrorFeign'}},
    -- The range cue rows sit on the Hunter row for the hunter (HUNTER RANGE CUES); the On Pet edge only for pet classes.
    -- RT-B12-04: the other classes' Range Text (nameplateRangeTextOthers) is this row's for them only; the hunter's Range
    -- Text and Only In Range are the Hunter row's alone (no other class's row shows them).
    EllesmereUINameplates = {{'showRangeUnits', shared = true}, {'nameplateRangeTextOthers', notFor = 'HUNTER'}, {'rangeNameColors', shared = true},
        {'targetRangeGlow', shared = true}, {'nonTargetRange', shared = true}, {'rangePreset', shared = true},
        'lootCues', 'skinCues', 'plateLootIcon', 'cueFades', 'cueOutAlpha', 'nameplateOpacity', 'nameplateGlows', 'rarityLevelColours',
        'petAggroPlates', 'nameplateClassIcons', 'enemyAbilities', 'hostileAlert', 'dangerAlert', 'extraCombatIcons', {'indicators', 'plate'},
        {'hunterColors', 'rarityElite'}, {'hunterColors', 'rarityRare'}, {'hunterColors', 'aggroPet', onlyFor = {HUNTER = true, WARLOCK = true}},
        {'hunterColors', 'hostileAlert'}, {'hunterColors', 'dangerAlert'}},
    -- LT-033: the pet, aura, aspect, buff and enchant sections live on the class rows (Hunter, Warlock, Class Kit),
    -- and Extra Combat Icons on Nameplates; they left this list.
    EllesmereUIUnitFrames = {'pvpTimer', 'fleeMark', 'executeMark', {'hunterColors', 'executeMark'}, 'drainSoulMark', {'hunterColors', 'drainSoulMark'}, 'darkLine', 'ufTextVariants', 'summonBar', 'totOnPet', 'healthBarColors', 'healthTextColors', 'resourceTextColors',
        'darkHealthLine', 'fleeTick', 'totOnYou', 'lootInHealthText', 'lootHealthIcon', 'percentFirstText', {'indicators', 'frame', shared = true, own = {enabled = true}}, {'damageTrails', 'unitframes'}, {'damageTrails', 'nameplates'},
        {'levelingQoL', 'rangeFade'}, {'levelingQoL', 'rangeAlpha'}, 'targetQuestMarker', {'hunterColors', 'targetQuest'},
        {'hunterColors', 'healthMid'}, {'hunterColors', 'healthLow'}, {'hunterColors', 'healthCritical'}, {'hunterColors', 'aggroYou'}, {'hunterColors', 'aggroPet'}},
    -- LT-033: Behind Indicator and Energy Tick live on the Rogue and Druid Class Kit; the shoot, melee and retry
    -- colors on Warnings > CUE COLORS (Hunter > HUNTER COLORS for the hunter); the hunter's range text, Range Cue
    -- Preset and attack labels on HUNTER RANGE CUES (shared: the class row claims them).
    -- F4.RF-FEAT03 (R10): weaveTiming (Restart Bow After Melee, the migration stamps, the dormant estimates) is not here:
    -- the toggle is a behaviour choice a Reset keeps, and the stamps survive every Reset. It stays in PROFILE_KEYS.
    EllesmereUIResourceBars = {'resourceBarZones', 'resourceBarColors', 'attackPulses', 'attackCueSize',
        {'indicators', 'range', shared = true, own = {enabled = true}}, {'indicators', 'attacks', shared = true}, 'swingCursor', 'swingTimers', 'point', 'relPoint', 'x', 'y',
        'combinedSwing', {'hunterColors', 'mergedSwing'}, {'hunterColors', 'sniperShot'},
        -- Range bracket colors (agent S, 2026-10-07): the Show In <bracket> swatches on Range.
        {'hunterColors', 'rangeMelee'}, {'hunterColors', 'rangeDeadZone'}, {'hunterColors', 'rangeShoot'},
        {'hunterColors', 'rangeFar'}, {'hunterColors', 'rangeOut'}, {'hunterColors', 'rangeUnknown'},
        -- Show Plant Time's two (H-NEW-9 s5.3); its switch is in swingCursor.
        {'hunterColors', 'plantStill'}, {'hunterColors', 'plantMoving'},
        -- Show Plant Phase's color (H-NEW-9 Amendment A); its switch is in combinedSwing.
        {'hunterColors', 'plantPhase'},
        -- The warrior Charge band's two (WAR-NEW-1, WAR1R-3); its master chargeBand is in {'indicators', 'range'}.
        {'hunterColors', 'rangeCharge'}, {'hunterColors', 'rangeTooClose'}},
    -- BANKED CAT ENERGY (DRU-NEW-1) is reset by the Druid row (CLASS_RESET_KEYS.DRUID) and its own section Reset, not here (LT-033).
    EllesmereUIActionBars = {'xpText', 'actionPress', 'keyboardKeyLabels'},
    -- OBJECTIVE COLORS (G-NEW-28, QT28R-5): the master and its three colors.
    EllesmereUIQuestTracker = {'questObjectiveColors', {'hunterColors', 'questObjPending'}, {'hunterColors', 'questObjProgress'}, {'hunterColors', 'questObjDone'}},
    -- QUEST LOG COLORS (G-NEW-29) on the Quests row (its second folder): the master, mode, mark width and its four
    -- colors; never the shared questObj* colors (OBJECTIVE COLORS owns them).
    EllesmereUIBlizzardSkin = {'questLogColors', {'hunterColors', 'questLogTitle'}, {'hunterColors', 'questLogTurnIn'}, {'hunterColors', 'questLogZone'}, {'hunterColors', 'questLogSection'}},
    -- SHARED COOLDOWNS (G17R-6): cdmSplit and its divider color.
    EllesmereUICooldownManager = {'cdmLabels', 'cdmSplit', {'hunterColors', 'splitDivider'}},
    -- LT-033: the warnings table but what the class row shows (the hunter and warlock warnings, the Class Cues lane
    -- and sound choices); Leveling QoL but Target Range Fade (Unit Frames) and Mirror Bars (General); of Class
    -- Supplies only the Warn Below counts VENDOR RESTOCK shows, and of those only the current class's (kit: F8.BUG4,
    -- the class row's KIT_SHARE rule; every class on the profile shares classStock.lows). Hunter Cues, Class Cues,
    -- Totems Left Behind, Beast Training and Next Shot are class row settings and left this list.
    EllesmereUIQoL = {{'warnings', shared = true}, {'levelingQoL', except = {rangeFade = true, rangeAlpha = true, mirrorSkin = true}},
        'autoTrain', {'classStock', 'lows', kit = true}, 'rankNotifier', 'ammoBuy', 'restock', 'vendorRestock',
        'resurrection', 'professionCap', 'weaponSkillCue', 'repFollow', {'petFood', 'choice'},
        -- LT-005 (F4.RR-13): only the colors this row's pages show, never the whole hunterColors table. WARNING
        -- LANES, LOOT WINDOW, PROFESSIONS, WEAPON SKILL and RESURRECTION; CUE COLORS is here for every class but
        -- the hunter, whose HUNTER COLORS section lives on the Hunter row (notFor: skipped for that class).
        {'hunterColors', 'alert'}, {'hunterColors', 'caution'}, {'hunterColors', 'lootWindowBackground'}, {'hunterColors', 'lootWindowBorder'},
        -- LOOT HIGHLIGHTS (G-NEW-38): the four tag colors; the settings are in levelingQoL.lootHighlights above.
        {'hunterColors', 'lootTagBag'}, {'hunterColors', 'lootTagRecipe'}, {'hunterColors', 'lootTagConsumable'}, {'hunterColors', 'lootTagTrade'},
        {'hunterColors', 'professionCue'}, {'hunterColors', 'weaponSkillCue'}, {'hunterColors', 'resurrectCue'},
        {'hunterColors', 'shoot', notFor = 'HUNTER'}, {'hunterColors', 'melee', notFor = 'HUNTER'},
        {'hunterColors', 'cast', notFor = 'HUNTER'}, {'hunterColors', 'retry', notFor = 'HUNTER'}},
}
NS.EllesmereResetKeys = RESET_KEYS
-- The class row's footer Reset (patch 2, agent J): only settings no other class or row shares.
-- Each class row's footer Reset (patch 2, agent J): the settings of the sections that row hosts
-- (RefinementOptions CLASS_ROWS). Entries are whole keys, {table, key} or {table, subtable, key} for
-- one key of a shared table, or {table, except = {...}} for a table shared with another row (the warning lanes
-- stay with Warnings > WARNING LANES).
local LANE_KEYS = {combatTextSize = true, critical = true, criticalX = true, criticalY = true, dangerSound = true, errorRaise = true,
    errorX = true, errorY = true, textCustom = true, textOutline = true, textSize = true, warnSound = true,
    -- Hide Error Types (G-NEW-30): a WARNING LANES setting; the Hunter class reset leaves it alone.
    errorHide = true}
local PET_KEYS = {'petSummonGlow', 'petElements', 'petHappinessColors', 'petMoodIcon', 'petMoodStyle', 'petMoodStrip',
    'petMoodHideHappy', 'petCombatIcon', 'petCombatSize', 'petCombatX', 'petCombatY', 'petCombatOpacity'}
-- The Class Cues lane cues keep their Lane and Sound choices in warnings.overrides (agent R), keyed by the class whose
-- row Reset clears that choice (F8.BUG2, F8.BUG3). onlyFor: every class row claims every lane choice, so the Warnings
-- row leaves them (they are class row settings), and only the owner's row clears its own.
local CLASS_LANES = {classCueSnD = 'ROGUE', classCueVenom = 'ROGUE', classCueJudgement = 'PALADIN', classCueTotems = 'SHAMAN'}
local LANE_CLAIMS = {}
for _, k in ipairs({'classCueSnD', 'classCueVenom', 'classCueJudgement', 'classCueTotems'}) do
    LANE_CLAIMS[#LANE_CLAIMS + 1] = {'warnings', 'overrides', k, onlyFor = {[CLASS_LANES[k]] = true}}
end
local KIT_KEYS = {'classBuffs', 'classStock', 'classCues', 'behindIndicator', 'energyTick'}
for _, e in ipairs(LANE_CLAIMS) do KIT_KEYS[#KIT_KEYS + 1] = e end
-- F8.BUG2: each kit table is one profile table every class on the profile shares. A class row's Reset clears in it
-- only what that class's pages show, as Reset Class Cues does (F8.BUG1). KIT_SHARE[key](class) returns false when
-- the class's pages do not show the table (it stays whole), else Mine(k, parent): true (clear), 'part' (a sub-table:
-- ask again for each of its keys with parent = k) or false (another class's key: it stays). The data is read at Reset
-- time from the modules' own tables; a module that did not load returns nil and the table clears whole, as before.
local function Has(set, class) return set == nil or set[class] == true end
local function All() return true end
-- ClassStock.lua options: the warlock's Low Soul Shards Below, Soulstone Timer, Soul Bag Full Warning and their two
-- colors; the mage's Low Food And Water Below. Items and Warn Below counts follow ClassStock KITS.
local STOCK_OWNER = {shardLow = {WARLOCK = true}, soulTimer = {WARLOCK = true}, bagWarn = {WARLOCK = true}, conjuredLow = {MAGE = true}}
local STOCK_COLOR_OWNER = {full = {WARLOCK = true}, timer = {WARLOCK = true}}
local function CueTable(set)
    return function(class)
        local C = NS.ClassCues
        if type(C) ~= 'table' or type(C.CLASS) ~= 'table' or type(C.CLASS[set]) ~= 'table' then return nil end
        return C.CLASS[set][class] == true and All or false
    end
end
local KIT_SHARE = {
    behindIndicator = CueTable('behind'),
    energyTick = CueTable('tick'),
    classCues = function(class)
        local C = NS.ClassCues
        local spec = type(C) == 'table' and type(C.SPEC) == 'table' and C.SPEC.classCues
        if type(C) ~= 'table' or type(C.CUE_OWNER) ~= 'table' or type(C.CLASS) ~= 'table' or type(C.CLASS.cues) ~= 'table'
            or type(spec) ~= 'table' or type(spec.DEFAULTS) ~= 'table' then return nil end
        if C.CLASS.cues[class] ~= true then return false end
        local O, D = C.CUE_OWNER, spec.DEFAULTS
        -- What Reset Class Cues knows: this session's defaults (a class file adds its own keys, the paladin's undead
        -- glow keys, only for that class), the glow styles, the colors and the position.
        return function(k, parent)
            if parent == 'colors' then return Has(O[k], class) end
            if parent then return true end
            if k == 'colors' then return 'part' end
            if k == 'position' then return true end
            if D[k] == nil and not (type(k) == 'string' and k:find('Glow%u')) then return false end
            return Has(O[k], class)
        end
    end,
    classBuffs = function(class)
        local B = NS.ClassBuffs
        if type(B) ~= 'table' or type(B.GROUPS) ~= 'table' or type(B.KeyOwner) ~= 'function' then return nil end
        if not B.GROUPS[class] then return false end
        return function(k, parent)
            if parent then return true end
            return Has(B.KeyOwner(k), class)
        end
    end,
    classStock = function(class)
        local S = NS.ClassStock
        if type(S) ~= 'table' or type(S.KITS) ~= 'table' or type(S.ITEM_DEFAULTS) ~= 'table' then return nil end
        local kit = S.KITS[class]
        if type(kit) ~= 'table' then return false end
        return function(k, parent)
            if parent == 'items' or parent == 'lows' then
                if S.ITEM_DEFAULTS[k] == nil then return true end -- not a supply any more
                for _, e in ipairs(kit) do if e.key == k then return true end end
                return false
            end
            if parent == 'colors' then return Has(STOCK_COLOR_OWNER[k], class) end
            if parent then return true end
            if k == 'items' or k == 'lows' or k == 'colors' then return 'part' end
            return Has(STOCK_OWNER[k], class)
        end
    end,
}
-- Clears the keys of a kit table that Mine gives the class (bounded: kit tables are two deep at most).
local function ClearMine(t, Mine, parent)
    local drop = {}
    for k, v in pairs(t) do
        local m = Mine(k, parent)
        if m == 'part' and parent == nil and type(v) == 'table' then ClearMine(v, Mine, k)
        elseif m == true or m == 'part' then drop[#drop + 1] = k end
    end
    for _, k in ipairs(drop) do t[k] = nil end
end
local function List(...)
    local out = {}
    for _, part in ipairs({...}) do for _, k in ipairs(part) do out[#out + 1] = k end end
    return out
end
local CLASS_RESET_KEYS = {
    HUNTER = List({'hunterAuras', 'aspectAdvisor', 'hunterCues', 'petFood', 'petHealthCue', 'rangePreset', 'beastTraining', 'nextShot',
        -- LT-005 (F4.RR-13): the colors this row's tabs show (HUNTER COLORS, PET HAPPINESS AND COMBAT, PET HEALTH,
        -- NEXT SHOT, CENTER ICON; the aspect edges follow shoot, melee and happy), not the whole table.
        {'hunterColors', 'shoot'}, {'hunterColors', 'melee'}, {'hunterColors', 'cast'}, {'hunterColors', 'retry'},
        {'hunterColors', 'happy'}, {'hunterColors', 'content'}, {'hunterColors', 'unhappy'},
        {'hunterColors', 'petLowCue'}, {'hunterColors', 'petFarCue'}, {'hunterColors', 'nextShot'}, {'hunterColors', 'nextShotAuto'},
        {'hunterColors', 'ccHeld'}, -- H-RET-1A: HUNTER CUES' Held Color
        -- keepIn (F8.BUG3): the other classes' Class Cues lane choices in warnings.overrides stay.
        {'warnings', except = LANE_KEYS, keepIn = {overrides = CLASS_LANES}},
        -- HUNTER RANGE CUES rows (Companion AddEllesmereRangeCueRows): only those keys of shared tables.
        'nameplateRangeText', 'nameplateRangeTextInRange', 'showRangeUnits', 'rangeNameColors', 'targetRangeGlow', 'nonTargetRange',
        {'indicators', 'range', 'text'}, {'indicators', 'frame', 'enabled'}, {'indicators', 'frame', 'targettarget'}, {'indicators', 'attacks', 'labels'},
        -- LT-033: Range Cue Preset turns the range indicator on or off; for the hunter no other row shows it.
        {'indicators', 'range', 'enabled'}},
        PET_KEYS, LANE_CLAIMS),
    -- PET CUES' lane and sound cogs keep their choices in warnings.overrides.
    -- Class Kit > CLASS CUES (Forever Proc Glow) and Pet > PET WARNINGS (agent M, 2026-10-07).
    -- LT-033: only the PET WARNINGS and PET CUES lane and sound choices; Unspent Talent Warning's stay with Warnings.
    -- F1.B11-RT-2: of the shared hunterCues table only PET CUES' Pet Idle Cue and its delay (CorePetCues.lua); the
    -- Mend Pet threshold warnings.petLow is the hunter's (Pet Health Cue) since H-57 Amendment A.
    WARLOCK = List({'classBuffs', 'classStock', 'classCues', {'hunterCues', 'petIdle'}, {'hunterCues', 'petIdleDelay'},
        {'warnings', 'overrides', 'petHealth'}, {'warnings', 'overrides', 'petPassive'}, {'warnings', 'overrides', 'petStatus'},
        {'warnings', 'overrides', 'petIdle'},
        {'warnings', 'petHealth'}, {'warnings', 'petStatus'}, {'warnings', 'petStatusOOC'}, {'warnings', 'noPet'},
        {'warnings', 'petPassive'}, {'warnings', 'petPassiveOOC'},
        -- Demon Health Cue (WLK-NEW-5): PET HEALTH's profile table, its low color and the Health Funnel point (warnings.petLow).
        'petHealthCue', {'hunterColors', 'petLowCue'}, {'warnings', 'petLow'}}, PET_KEYS, LANE_CLAIMS),
}
for _, class in ipairs({'WARRIOR', 'PALADIN', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'DRUID'}) do CLASS_RESET_KEYS[class] = KIT_KEYS end
-- Shaman Class Kit > CLASS CUES also hosts Totems Left Behind (F8.SHA1): its own key, lane and sound, color.
CLASS_RESET_KEYS.SHAMAN = List(KIT_KEYS, {'totemsBehind', {'warnings', 'overrides', 'classCueTotems'}, {'hunterColors', 'totemsBehind'}})
-- Druid Class Kit > BANKED CAT ENERGY (F8.DRU1): its own key and its two colors.
CLASS_RESET_KEYS.DRUID = List(KIT_KEYS, {'furorBank', {'hunterColors', 'furorBank'}, {'hunterColors', 'furorBankFull'}})
NS.EllesmereClassResetKeys = CLASS_RESET_KEYS
function NS.ResetEllesmereClassRow()
    local ok, _, class = pcall(UnitClass, 'player')
    local list = ok and CLASS_RESET_KEYS[class]
    if not list then return false end
    local store = Store()
    for _, key in ipairs(list) do
        if type(key) == 'table' and type(key.onlyFor) == 'table' and not key.onlyFor[class] then
            -- another kit class's lane choice (F8.BUG2)
        elseif type(key) == 'table' and key.except then
            local t = store[key[1]]
            if type(t) == 'table' then
                local drop = {}
                for k, v in pairs(t) do
                    local keep = key.keepIn and key.keepIn[k]
                    if key.except[k] then
                        -- another row's key
                    elseif type(keep) == 'table' and type(v) == 'table' then
                        -- a sub-table: only the keys no other class owns (keep[k2] names the owner class)
                        local sub = {}
                        for k2 in pairs(v) do if keep[k2] == nil or keep[k2] == class then sub[#sub + 1] = k2 end end
                        for _, k2 in ipairs(sub) do v[k2] = nil end
                    else drop[#drop + 1] = k end
                end
                for _, k in ipairs(drop) do t[k] = nil end
            end
        elseif type(key) == 'table' and key[3] == nil then
            local t = store[key[1]]
            if type(t) == 'table' then t[key[2]] = nil end
        elseif type(key) == 'table' then
            local t = store[key[1]]
            t = type(t) == 'table' and t[key[2]] or nil
            if type(t) == 'table' then t[key[3]] = nil end
        else
            local Mine = KIT_SHARE[key] and KIT_SHARE[key](class)
            if Mine == false then
                -- a kit table this class's pages do not show (F8.BUG2)
            elseif Mine then
                local t = store[key]
                if type(t) == 'table' then ClearMine(t, Mine) else store[key] = nil end
            else store[key] = nil end
        end
    end
    if NS.SyncEllesmereProfileFeatures then NS.SyncEllesmereProfileFeatures() end
    return true
end
-- Values a row shows that are not in the profile store (per character, or another addon's):
-- their owner adds a reset with NS.OnEllesmereRowReset(folder, fn); it runs after the keys.
local RESET_HOOKS = {}
function NS.OnEllesmereRowReset(folder, fn)
    if type(folder) ~= 'string' or type(fn) ~= 'function' then return end
    local list = RESET_HOOKS[folder] or {}; RESET_HOOKS[folder] = list
    list[#list + 1] = fn
end
-- LT-033: what the player's class row claims of a path ({key}, {key, sub} or {key, sub, sub2}): 'all', 'part'
-- (some keys under it) or nil, read from CLASS_RESET_KEYS (whole keys, {t, k}, {t, k, k2}, {t, except = {...}}).
local function Claim(list, path)
    local part = false
    for _, e in ipairs(list or {}) do
        if type(e) == 'string' then
            if e == path[1] then return 'all' end
        elseif type(e) == 'table' then
            local n, same = #e, true
            for i = 1, math.min(n, #path) do if e[i] ~= path[i] then same = false; break end end
            if same then
                if type(e.except) == 'table' then
                    if #path == 1 then part = true elseif not e.except[path[2]] then return 'all' end
                elseif #path >= n then return 'all'
                else part = true end
            end
        end
    end
    return part and 'part' or nil
end
NS.EllesmereResetClaim = Claim -- tests
-- Clears a shared table's keys the class row does not claim (bounded: class entries are at most three deep).
local function ClearUnclaimed(t, list, path)
    local drop = {}
    for k, v in pairs(t) do
        path[#path + 1] = k
        local c = Claim(list, path)
        if c == 'part' and type(v) == 'table' then ClearUnclaimed(v, list, path)
        elseif c == nil then drop[#drop + 1] = k end
        path[#path] = nil
    end
    for _, k in ipairs(drop) do t[k] = nil end
end
function NS.ResetEllesmereCompanionFor(folder)
    local list = RESET_KEYS[folder]
    if not list then return false end
    local store = Store()
    local ok, _, class = pcall(UnitClass, 'player')
    if not ok then class = nil end
    local claims = class and CLASS_RESET_KEYS[class] or nil
    for _, entry in ipairs(list) do
        if type(entry) ~= 'table' then store[entry] = nil
        elseif (entry.notFor ~= nil and entry.notFor == class) or (type(entry.onlyFor) == 'table' and not entry.onlyFor[class]) then
            -- that class shows this setting on another row, or this row does not show it (LT-005, LT-033)
        else
            -- the table holding the entry's last key: the store for {key}, store[key] for {key, sub}
            local t = #entry > 1 and store[entry[1]] or store
            local last = entry[#entry]
            if type(t) == 'table' then
                local c = entry.shared and Claim(claims, #entry > 1 and {entry[1], last} or {last}) or nil
                if entry.kit then
                    -- only the current class's keys of a kit table every class shares (F8.BUG4, KIT_SHARE)
                    local Mine = KIT_SHARE[entry[1]] and KIT_SHARE[entry[1]](class)
                    local sub = t[last]
                    if Mine == nil then t[last] = nil
                    elseif Mine and type(sub) == 'table' then ClearMine(sub, Mine, last) end
                elseif type(entry.except) == 'table' then
                    local sub = t[last]
                    if type(sub) == 'table' then
                        local drop = {}
                        for k in pairs(sub) do if not entry.except[k] then drop[#drop + 1] = k end end
                        for _, k in ipairs(drop) do sub[k] = nil end
                    end
                elseif c == 'part' then
                    local sub = t[last]
                    if type(sub) == 'table' then
                        ClearUnclaimed(sub, claims, #entry > 1 and {entry[1], last} or {last})
                        -- own: keys this row shows as well as the class row (the Range Indicator and Range Bar masters)
                        if type(entry.own) == 'table' then for k in pairs(entry.own) do sub[k] = nil end end
                    end
                elseif c == nil then t[last] = nil end
            end
        end
    end
    for _, fn in ipairs(RESET_HOOKS[folder] or {}) do
        local ok, err = pcall(fn)
        if not ok and type(geterrorhandler) == 'function' then pcall(geterrorhandler(), err) end
    end
    return true
end

local registered
local function Register()
    if registered then return end
    registered = true
    if EUI.RegisterDarkModeRefresh then EUI.RegisterDarkModeRefresh(CheckSwitch) end
    -- Profile copy, rename, delete and import happen in the options panel: reconcile when it closes.
    if type(EUI.RegisterOnHide) == 'function' then EUI:RegisterOnHide(function() Reconcile(); CheckSwitch() end) end
end

local driver = CreateFrame('Frame')
NS.EllesmereProfileDriver = driver
driver:RegisterEvent('ADDON_LOADED'); driver:RegisterEvent('PLAYER_LOGIN'); driver:RegisterEvent('PLAYER_LOGOUT')
driver:SetScript('OnEvent', function(_, event, name)
    if event == 'PLAYER_REGEN_ENABLED' then
        driver:UnregisterEvent('PLAYER_REGEN_ENABLED')
        if resyncAfterCombat then resyncAfterCombat = false; Resync() end
    elseif event == 'ADDON_LOADED' then
        if name ~= addon then return end
        if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
        Attach(FHKEllesmereDB); Register()
    elseif event == 'PLAYER_LOGIN' then
        -- F4.RF-MIG: the migrations that wait for login (live state), and any not ready at ADDON_LOADED.
        Reconcile(); if NS.RunMigrations then NS.RunMigrations() end; CheckSwitch()
    elseif event == 'PLAYER_LOGOUT' then
        Reconcile() -- settle copy/delete/import ownership before saved variables are written
        -- Ellesmere had no profile table yet: keep the settings with the character.
        if fallback and not ActiveProfileTable() and type(FHKEllesmereDB) == 'table' then
            setmetatable(FHKEllesmereDB, nil)
            for key, value in pairs(fallback) do
                -- The fallback's migration stamps are profile stamps: never over the character's own.
                if key ~= SNAP and key ~= MIGRATIONS then rawset(FHKEllesmereDB, key, value) end
            end
        end
    end
end)
