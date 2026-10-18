if EUI_CLIENT_BLOCKED then return end
-- Action bar presets: what is left in the published plugin.
-- The hunter keyboard layout, the native pet action bar and idle wing bars write Ellesmere's bar
-- settings to one player's taste, so they left the published plugin (audit 2026-10-07, C4; F1.2:
-- no owner-only rows remain). The public addon owns a separate namespace.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local visibilityFields={'barVisibility','visibilityModes','visibilityMatch','alwaysHidden','mouseoverEnabled',
    'mouseoverAlpha','_savedBarAlpha','combatHideEnabled','combatShowEnabled'}
local function Copy(v)
    if type(v)~='table' then return v end
    local result={};for k,value in pairs(v) do result[k]=Copy(value) end;return result
end
local function ActionBars()
    local ns=NS.EUIModule('EllesmereUIActionBars')
    return ns,ns and ns.EAB and ns.EAB.db and ns.EAB.db.profile
end
-- Menu And Bags Visibility: retired (audit A4, 2026-10-07). It was a preset over Ellesmere's own
-- Micro Menu and Bag Bar Visibility (Action Bars > Menu, Bags & Rep Bars > MICRO MENU & BAGS),
-- and so was its older combat-only form. Nothing here writes those settings any more; whatever
-- they hold now is the player's Ellesmere setting. The restore point it captured (per profile, in
-- chromeVisibilityBefore, or per bar in fhkCombatHideBefore) can be put back once, from the link
-- section's Restore button; the snapshot is then released.
local CHROME={'MicroBar','BagBar'}
local function ChromeProfileName()
    return EllesmereUIDB and EllesmereUIDB.activeProfile or 'Default'
end
local function ChromeSnapshot(p)
    local db=FHKEllesmereDB
    local restores=type(db)=='table' and rawget(db,'chromeVisibilityBefore')
    local before=restores and restores[ChromeProfileName()]
    if type(before)=='table' then return before,restores end
    for _,key in ipairs(CHROME) do
        local s=p and p.bars and p.bars[key]
        if type(s)=='table' and type(s.fhkCombatHideBefore)=='table' then return nil,restores,true end
    end
end
function NS.EllesmereChromeRestoreAvailable()
    local _,p=ActionBars()
    local before,_,legacy=ChromeSnapshot(p)
    return before~=nil or legacy==true
end
function NS.RestoreEllesmereChromeVisibility()
    if InCombatLockdown() then print('FHK: leave combat to restore the menu and bag bar visibility.');return false end
    local ns,p=ActionBars()
    local applyAll=NS.EUIField(ns,'_eabApplyAll')
    if not p or not p.bars or type(applyAll)~='function' then return false end
    local before,restores=ChromeSnapshot(p)
    for _,key in ipairs(CHROME) do
        local s=p.bars[key]
        local saved=type(s)=='table' and (before and before[key] or s.fhkCombatHideBefore)
        if type(saved)=='table' then
            for _,field in ipairs(visibilityFields) do s[field]=Copy(saved[field]) end
        end
        if type(s)=='table' then s.fhkCombatHideBefore=nil end
    end
    p.fhkChromeCombatWanted=nil
    if restores and before then restores[ChromeProfileName()]=nil end
    applyAll()
    print('FHK: menu and bag bar visibility restored to before Menu And Bags Visibility. Change it in Ellesmere\'s Action Bars > Menu, Bags & Rep Bars.')
    return true
end
