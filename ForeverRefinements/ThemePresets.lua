if EUI_CLIENT_BLOCKED then return end
-- The retired colour presets' one way back, and the theme refinement rows (Core).
-- Audit A5 (2026-10-07) retired the Colored and Dark presets (Ellesmere's own Global Settings > Colors does
-- what they did); F4.CUT-1 (audit-2026-10-17/F4_CUT_LIST.md C30, approved by the player 2026-10-17) retires
-- Afterglow, a preset of Ellesmere's own colour settings (CHARTER B4: personal configuration), with its class
-- trim. A profile that still carries one of them keeps its colours (they are Ellesmere settings now) and gets a
-- one-time Restore Original Look, which puts back the backup taken before the first preset (P1: migration
-- snapshots are kept). Nothing is applied by itself; no preset can be applied any more.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS or not EUI.IS_FOREVER then return end

local driver=CreateFrame('Frame')
local pending
local SyncEvents
local function Copy(v)
    if type(v)~='table' then return v end
    local out={};for k,x in pairs(v) do out[k]=Copy(x) end;return out
end
local function ProfileName()
    if NS.EllesmereActiveProfileName then return NS.EllesmereActiveProfileName() end -- public route (Profiles.lua)
    return EllesmereUIDB and EllesmereUIDB.activeProfile or 'Default'
end
-- The profile's preset record (read only: nothing creates one any more).
local function State()
    local name=ProfileName()
    return FHKEllesmereDB and FHKEllesmereDB.themePresets and FHKEllesmereDB.themePresets[name]
end
local RB_FIELDS={primary={'darkTheme','customColored','bgR','bgG','bgB','bgA'},
    secondary={'darkTheme','classColored','resourceColored','bgR','bgG','bgB','bgA','barBgR','barBgG','barBgB','barBgA'}}
local RAID_FIELDS={'healthColorMode','party_healthColorMode','partyTargetHealthColorMode',
    '_darkPrevHealthColorMode','_darkPrevPartyHealthColorMode','_darkPrevPartyTargetHealthColorMode'}
-- The backup still covers what the retired Colored preset wrote (XP colours, cast colours,
-- reaction fills), so Restore Original Look stays an exact roundtrip for a profile that used it.
local XP_FIELDS={'colorMode','customColor','restedColor'}
local function XPProfile()
    local ab=NS.EUIModule('EllesmereUIActionBars')
    local p=ab and ab.EAB and ab.EAB.db and ab.EAB.db.profile
    return p and p.bars and p.bars.XPBar,ab
end
local function CaptureXP()
    local p=XPProfile()
    if not p then return end
    local saved={}
    for _,key in ipairs(XP_FIELDS) do saved[key]=Copy(p[key]) end
    return saved
end
local function ResourceProfile()
    local ns=NS.EUIModule('EllesmereUIResourceBars')
    return ns and ns.ERB and ns.ERB.db and ns.ERB.db.profile,ns
end
-- Reaction fills (who a unit is) live in the unit-frame and nameplate profiles.
local function UnitFrameProfile()
    local uf=NS.EUIModule('EllesmereUIUnitFrames')
    return uf and uf.db and uf.db.profile,uf
end
-- The player and enemy cast colours the retired Colored preset wrote: captured for the backup only.
local function CapturePlayerCast()
    local ufp=UnitFrameProfile()
    local p=ufp and ufp.player
    if not p then return nil end
    return {fill=Copy(p.castbarFillColor),class=p.castbarClassColored}
end
local UF_CAST_UNITS={'target','focus','boss'}
local UF_CAST={castbarFillColor='tan',castbarInterruptReadyColor='gold',castbarInterruptMidCastColor='gold',
    castbarUninterruptibleColor='slate',castbarImportantGlowColor='danger'}
local NP_CAST={castBar='tan',interruptReady='gold',interruptMidCastColor='gold',castBarUninterruptible='slate',
    castBarImportant='danger',importantCastGlowColor='danger',interruptedFlashColor='flash'}
local function PlateProfile()
    local np=_G.EllesmereNameplates_NS
    return np and np.db and np.db.profile,np
end
local PLATE_REACTION={'hostile','neutral','tapped'}
local function CaptureCastStates()
    local saved={uf={},np={}}
    local ufp=UnitFrameProfile()
    for _,unit in ipairs(UF_CAST_UNITS) do
        local p=ufp and ufp[unit]
        -- rawget (review T8): AceDB defaults must stay defaults after a Restore.
        if p then saved.uf[unit]={};for key in pairs(UF_CAST) do saved.uf[unit][key]=Copy(rawget(p,key)) end end
    end
    local npp=PlateProfile()
    if npp then for key in pairs(NP_CAST) do saved.np[key]=Copy(rawget(npp,key)) end end
    return saved
end
local function RestoreCastStates(saved)
    if type(saved)~='table' then return end
    local ufp=UnitFrameProfile()
    for unit,fields in pairs(saved.uf or {}) do
        local p=ufp and ufp[unit]
        if p then for key in pairs(UF_CAST) do p[key]=Copy(fields[key]) end end
    end
    local npp=PlateProfile()
    if npp and saved.np then for key in pairs(NP_CAST) do npp[key]=Copy(saved.np[key]) end end
end
local function NativeColors()
    return EUI.GetCustomColorsDB and EUI.GetCustomColorsDB()
end
local function Replace(target,source)
    if type(target)~='table' then return end
    for key in pairs(target) do target[key]=nil end
    for key,value in pairs(source or {}) do target[key]=Copy(value) end
end
-- Ellesmere's Dark Mode providers, read and set through its public calls (no internal list).
local DARK_IDS={'unitFrames','resourceBars','raidFrames'}
local function OnlyIds(set) return function(p) return type(p)=='table' and p.id~=nil and set[p.id]==true end end
local function DarkStates()
    local out={}
    if type(EUI.IsDarkModeAllOn)~='function' then return out end
    for _,id in ipairs(DARK_IDS) do
        local ok,on=pcall(EUI.IsDarkModeAllOn,OnlyIds({[id]=true}))
        if ok and not (issecretvalue and issecretvalue(on)) then out[id]=on==true end
    end
    return out
end
-- Sets each listed provider on or off: one public call per state, so one palette refresh each.
local function SetDark(states)
    if type(EUI.SetDarkModeAll)~='function' then return end
    local on,off={},{}
    for _,id in ipairs(DARK_IDS) do if states[id] then on[id]=true else off[id]=true end end
    if next(on) then pcall(EUI.SetDarkModeAll,true,OnlyIds(on)) end
    if next(off) then pcall(EUI.SetDarkModeAll,false,OnlyIds(off)) end
end
local function Capture()
    local data=EUI.GetActiveProfileData and EUI.GetActiveProfileData()
    local saved={colors=Copy(NativeColors()),dark=Copy(EUI.GetDarkModeDB()),
        accent=Copy(data and data.euiAccent),panel=EllesmereUIDB and EllesmereUIDB.activeTheme,
        flags=DarkStates(),resources={},xp=CaptureXP()}
    local ufp=UnitFrameProfile()
    if ufp then saved.enemyColors=Copy(ufp.enemyColors);saved.playerCast=CapturePlayerCast() end
    local npp=PlateProfile()
    saved.casts=CaptureCastStates()
    if npp then
        saved.plate={}
        for _,key in ipairs(PLATE_REACTION) do saved.plate[key]=Copy(rawget(npp,key)) end
    end
    local raid=NS.EUIModule('EllesmereUIRaidFrames')
    if raid and raid.db and raid.db.profile then
        saved.raid={}
        for _,key in ipairs(RAID_FIELDS) do saved.raid[key]=Copy(raid.db.profile[key]) end
    end
    local p=ResourceProfile()
    for kind,fields in pairs(RB_FIELDS) do
        if p and p[kind] then
            local values={};saved.resources[kind]=values
            for _,key in ipairs(fields) do values[key]=Copy(p[kind][key]) end
        end
    end
    return saved
end
local function Restore(saved)
    Replace(NativeColors(),saved.colors)
    Replace(EUI.GetDarkModeDB(),saved.dark)
    local data=EUI.GetActiveProfileData and EUI.GetActiveProfileData()
    if data then data.euiAccent=Copy(saved.accent) end
    local xp=XPProfile()
    if xp and saved.xp then
        for _,key in ipairs(XP_FIELDS) do xp[key]=Copy(saved.xp[key]) end
    end
    -- A toggle registered after the backup was taken was off then (review T4).
    if type(saved.flags)=='table' then SetDark(saved.flags) end
    local raid=NS.EUIModule('EllesmereUIRaidFrames')
    if saved.raid and raid and raid.db and raid.db.profile then
        for _,key in ipairs(RAID_FIELDS) do raid.db.profile[key]=Copy(saved.raid[key]) end
        if raid.ReloadFrames then raid.ReloadFrames() end
        if raid.ReloadPartyFrames then raid.ReloadPartyFrames() end
    end
    local p=ResourceProfile()
    for kind,fields in pairs(RB_FIELDS) do
        if p and p[kind] and saved.resources[kind] then
            for _,key in ipairs(fields) do p[kind][key]=Copy(saved.resources[kind][key]) end
        end
    end
    local ufp,uf=UnitFrameProfile()
    if ufp and ufp.player and saved.playerCast then
        ufp.player.castbarFillColor=Copy(saved.playerCast.fill);ufp.player.castbarClassColored=saved.playerCast.class
    end
    if ufp and saved.enemyColors~=nil then
        ufp.enemyColors=Copy(saved.enemyColors)
        if uf.ApplyEnemyColors then uf.ApplyEnemyColors() end
    end
    local npp=PlateProfile()
    RestoreCastStates(saved.casts)
    if npp and saved.plate then
        for _,key in ipairs(PLATE_REACTION) do npp[key]=Copy(saved.plate[key]) end
    end
    if EUI.SetActiveTheme then EUI.SetActiveTheme(saved.panel or EUI.DEFAULT_THEME) end
end
-- After a restore: Ellesmere repaints what the backup put back (its own public refresh calls), then our text and fills.
local function Refresh()
    local _,uf=UnitFrameProfile()
    if uf and uf.ReloadFrames then uf.ReloadFrames() end
    -- Plates repaint on every restore (review T7).
    local _,np=PlateProfile()
    if np and np.RefreshAllSettings then pcall(np.RefreshAllSettings) end
    if EUI.RefreshDarkMode then EUI.RefreshDarkMode() end
    if EUI.RefreshAccent then EUI.RefreshAccent() end
    local _,rb=ResourceProfile()
    if rb and rb.ERB and rb.ERB.ApplyAll then rb.ERB:ApplyAll() end -- F4.RF-BF9 (RF-COUPLE-10): ERB may be gone
    if NS.SyncEllesmereCueText then NS.SyncEllesmereCueText() end
    if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
    if NS.PaintEllesmereResourceBars then NS.PaintEllesmereResourceBars() end
    local _,ab=XPProfile()
    if ab and ab.ApplyDataBarLayout then ab.ApplyDataBarLayout('XPBar') end
    if NS.SyncEllesmereXPBar then NS.SyncEllesmereXPBar() end
end
-- Readable Colored Fills follow a profile that still carries the retired Colored preset.
function NS.EllesmereVividFillEnabled()
    return NS.GetEllesmereThemePreset()=='coloured' and not (FHKEllesmereDB and FHKEllesmereDB.vividBarFills==false)
end
-- Login and profile switches: only our own text treatment follows the preset (no palette writes).
function NS.SyncEllesmereVividTheme()
    if NS.InstallEllesmereCueFontHook then NS.InstallEllesmereCueFontHook() end
    if NS.SyncEllesmereCueText then NS.SyncEllesmereCueText() end
end
function NS.GetEllesmereThemePreset()
    local s=State();return s and s.active or 'current'
end
local RETIRED={coloured='Colored',dark='Dark',afterglow='Afterglow'}
-- Only 'current' (Restore Original Look) is left: it puts back the backup the first preset took, once.
function NS.ApplyEllesmereThemePreset(key)
    if RETIRED[key] then return false,RETIRED[key]..' is retired: use Ellesmere\'s Global Settings > Colors (Dark Mode, class and power colors).' end
    if key~='current' then return false,'Unknown preset.' end
    if not EUI.IS_FOREVER then return false,'These presets are for WoW Forever.' end
    if not EUI.GetDarkModeDB or not NativeColors() or not EUI.SetAccentColor then return false,'Native colour controls are unavailable.' end
    if EUI.IsColorEditingLocked and EUI.IsColorEditingLocked() then return false,'Select the palette source profile in Global Settings -> Colors.' end
    if InCombatLockdown() then
        pending={key=key,profile=ProfileName()};SyncEvents();return false,'Theme queued until combat ends.'
    end
    local s=State()
    pending=nil;SyncEvents()
    if not (s and s.backup) then return true end
    local before=Capture()
    local ok=pcall(Restore,s.backup)
    if not ok then
        local restored=pcall(Restore,before);pcall(Refresh)
        if restored then return false,'The original look could not be restored. The previous palette was put back.' end
        return false,'Native theme controls failed. Try /fhktheme restore again after fixing the addon error.'
    end
    s.active,s.backup,s.applied=nil,nil,nil
    Refresh()
    if EUI.Conditions_Recheck then EUI.Conditions_Recheck() end
    if EUI.RefreshPage then EUI:RefreshPage() end
    return true
end
local function Locked() return EUI.IsColorEditingLocked and EUI.IsColorEditingLocked() or false end
local function Say(ok,message) if not ok and message then print('FHK: '..message) end end
function NS.AddEllesmereThemeOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    -- A profile still on a retired preset (Colored, Dark or Afterglow): one way back, shown only then.
    local retired=RETIRED[NS.GetEllesmereThemePreset()]
    if retired then
        Row({type='button',text='Restore Original Look',
            tooltip='This profile still uses the retired '..retired..' preset; its colors are now Ellesmere settings you can change under Global Settings > Colors. This puts back the colors you had before the first Forever theme preset, once.',
            onClick=function() Say(NS.ApplyEllesmereThemePreset('current')) end,disabled=Locked,disabledTooltip='Select The Palette Source Profile'},blank)
    end
    -- The retired presets: Ellesmere's own Dark Mode and colors (a link row; the global page is no addon, so the
    -- row is built here rather than by NS.EllesmereNativeLink).
    Row({type='link',text='Dark Mode And Colors',module=EUI.GLOBAL_KEY or '_EUIGlobal',page='Colors',section='DARK MODE',highlight='Dark Mode',
        tooltip='Dark Mode for each module, its darkening, fill and background, and the class and power colors are Ellesmere\'s Global Settings > Colors. This opens them.',solo=true},blank)
    NS.EllesmereThemeDetailOptions(Row)
end
-- Shared by legacy/plugin pages and the native Style extension. Callbacks read
-- the active profile live because native extension descriptors are copied once.
-- Called from AddEllesmereThemeOptions (the Style section), so not a builder of its own.
function NS.EllesmereThemeDetailOptions(Row)
    Row({id='strongOutlines',type='toggle',text='Strong Theme Outlines',tooltip='Keeps native fonts and sizes, with stronger black outlines on world cues and finer outlines on small bar labels.',
        getValue=function() return not (FHKEllesmereDB and FHKEllesmereDB.vividCueText==false) end,
        setValue=function(v)
            if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end;FHKEllesmereDB.vividCueText=v
            if NS.SyncEllesmereCueText then NS.SyncEllesmereCueText() end
        end},
        {id='readableFills',type='toggle',text='Readable Colored Fills',tooltip='Your health starts in your class color, then warns gold, orange and red. Resources keep their own hue and brighten as they fill. Enemy bars keep their reaction colors.',
        getValue=function() return not (FHKEllesmereDB and FHKEllesmereDB.vividBarFills==false) end,
        -- Only a profile still on the retired Colored preset paints these fills (audit A5).
        disabled=function() return NS.GetEllesmereThemePreset()~='coloured' end,disabledTooltip='Only With The Retired Colored Preset',
        setValue=function(v)
            if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end;FHKEllesmereDB.vividBarFills=v
            if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
            if NS.PaintEllesmereResourceBars then NS.PaintEllesmereResourceBars() end
        end})
    Row({id='pixelEdges',type='toggle',text='Pixel Icon Edges',tooltip='Adds black pixel borders to square cue icons and a thin black edge around transparent status symbols. Native art, tint and positioning stay in place.',
        getValue=function() return not (FHKEllesmereDB and FHKEllesmereDB.pixelIconEdges==false) end,
        setValue=function(v)
            if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end;FHKEllesmereDB.pixelIconEdges=v
            if NS.SyncEllesmereCueText then NS.SyncEllesmereCueText() end
            if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
            if NS.ApplyAttackCueSize then NS.ApplyAttackCueSize() end
        end},{id='powerSeparator',type='toggle',text='Health / Power Separator',tooltip='A black physical-pixel line between health and power on custom unit frames. Follows power-bar visibility and preserves native layout.',
        getValue=function() return not (FHKEllesmereDB and FHKEllesmereDB.pixelBarSeparators==false) end,
        setValue=function(v)
            if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end;FHKEllesmereDB.pixelBarSeparators=v
            if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
        end})
end
-- One event at most: combat end, while a Restore Original Look waits (nothing otherwise).
SyncEvents=function()
    if pending then driver:RegisterEvent('PLAYER_REGEN_ENABLED') else driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
end
driver:RegisterEvent('PLAYER_LOGIN')
driver:SetScript('OnEvent',function(_,event)
    if event=='PLAYER_LOGIN' then driver:UnregisterEvent('PLAYER_LOGIN');NS.SyncEllesmereVividTheme() end
    if event=='PLAYER_REGEN_ENABLED' and pending then
        local todo=pending;pending=nil
        if todo.profile==ProfileName() then NS.ApplyEllesmereThemePreset(todo.key) end
    end
    SyncEvents()
end)
-- /fhktheme through the core's slash service (F4.RF-CORESVC, EVT-07).
NS.Slash('FHKTHEME',{'/fhktheme'},function(input)
    local key=tostring(input or ''):lower():match('^%s*(%S*)')
    if key=='restore' then key='current' end
    if key=='' or key=='status' then print('FHK theme: '..NS.GetEllesmereThemePreset());return end
    local ok,message=NS.ApplyEllesmereThemePreset(key)
    print('FHK: '..(ok and 'Original look restored.' or message))
end)
