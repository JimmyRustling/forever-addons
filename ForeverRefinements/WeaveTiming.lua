if EUI_CLIENT_BLOCKED then return end
-- Restart Bow After Melee (F4.RF-FEAT03, refactor ruling R10). Hunter only (F1.4, AGENTS.md P8): a melee swing restarts
-- the Auto Shot clock, which the Combined Bar, the cursor rings and the swing states follow (CoreSwingClocks.lua). The
-- plant advice model moved out of this addon (no public code showed it); the Aim Window, Melee Lockout and Fixed Lockout
-- estimates had no reader and are retired. Their saved keys stay in FHKEllesmereDB.weaveTiming, unread and unrenamed
-- (SET-06): lockout, lockoutMode, lockoutSeconds, aim, aimSeconds are reserved names and a new feature takes a new one.
local _, NS = ...
do
    local ok, _, class = pcall(UnitClass, 'player')
    if ok and type(class) == 'string' and class ~= 'HUNTER' then return end
end
if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
local Timing = {}
NS.WeaveTiming = Timing

-- A melee swing restarts the Auto Shot clock on Forever (a game fact; P-SW2 confirms the Ranged echo).
local settings = {resetRangedOnMelee = true}

local function SavedTable()
    return type(FHKEllesmereDB) == 'table' and type(FHKEllesmereDB.weaveTiming) == 'table' and
        FHKEllesmereDB.weaveTiming or nil
end

-- RF-FEAT-03 fold, once per profile. Until now the flag read `enabled and resetRangedOnMelee`, so a hunter who had
-- turned the old slash switch `enabled` off had Restart Bow After Melee off in effect. The Companion has no `enabled`
-- any more: such a profile gets the flag false (restore point resetRangedOnMeleeBefore), then every profile table is
-- stamped rbamFolded. Stamps survive every Reset and are never cleared; no other key is touched.
local function Fold(saved)
    if saved.rbamFolded then return end
    if saved.enabled == false and saved.resetRangedOnMelee ~= false then
        saved.resetRangedOnMelee = false
        saved.resetRangedOnMeleeBefore = true
    end
    saved.rbamFolded = true
end

-- F4.RF-MIG id 'weaveTiming.plantSeconds' (H-NEW-8, the saved Plant Time 0 moved to 0.5) is retired by F4.RF-FEAT03 (R10):
-- the plant value and that move belong to the personal layer's one-time adoption now. Shipped ids are permanent (SET-04),
-- so it stays registered and does nothing (INTEGRATE-F4B).
NS.RegisterMigration{id = 'weaveTiming.plantSeconds', scope = 'profile', run = function() end}

local function Load()
    NS.RunMigrations('profile')
    local saved = SavedTable()
    if saved then Fold(saved) end
    settings.resetRangedOnMelee = not (saved and saved.resetRangedOnMelee == false)
end

local function Save()
    if type(FHKEllesmereDB) ~= 'table' then return end
    local saved = FHKEllesmereDB.weaveTiming
    if type(saved) ~= 'table' then
        saved = {rbamFolded = true}
        FHKEllesmereDB.weaveTiming = saved
    end
    saved.resetRangedOnMelee = settings.resetRangedOnMelee
end

function Timing.RangedResetsOnMelee() return settings.resetRangedOnMelee end
function Timing.GetSettings() return settings end

-- The public Tier A pair (the Resource Bars row and an outside caller both use it). The setter returns true when it ran;
-- these exist only for a hunter (this file returns early for every other class), so callers test for nil.
function NS.GetRestartBowAfterMelee() return settings.resetRangedOnMelee end
function NS.SetRestartBowAfterMelee(on)
    if type(on) ~= 'boolean' then return nil end
    settings.resetRangedOnMelee = on
    Save()
    FHKEllesmereDB.swingCursor = FHKEllesmereDB.swingCursor or {}
    FHKEllesmereDB.swingCursor.resetOnMelee = on
    if NS.SyncEllesmereHunterSwing then NS.SyncEllesmereHunterSwing() end
    return true
end

-- A profile switch or a sidebar Reset hands out another weaveTiming table: read it again.
function NS.SyncEllesmereWeaveTiming() Load() end

-- Saved settings arrive with ADDON_LOADED: read them again at login, once (the kit's event hub,
-- audit 2026-10-07 C31; no private event frame).
if NS.On then
    NS.On('PLAYER_LOGIN', 'weaveTiming', function() NS.Off('PLAYER_LOGIN', 'weaveTiming'); Load() end)
end
Load()

-- Resource Bars > Swing Timer > HUNTER TIMING COMPATIBILITY (the row is appended in RefinementOptions.lua).
-- One toggle and a blank half; a section of toggles only has no Reset (N34).
local EUI = _G.EllesmereUI or {}
function NS.AddEllesmereTimingOptions(Row)
    Row({type='toggle',text='Restart Bow After Melee',
        tooltip='A melee swing restarts the Auto Shot clock. The swing states, the Combined Bar and the cursor rings follow it.',
        getValue=function() return Timing.RangedResetsOnMelee() end,
        setValue=function(v) NS.SetRestartBowAfterMelee(v) end},
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
end
