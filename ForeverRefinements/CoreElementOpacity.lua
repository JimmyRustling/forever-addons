if EUI_CLIENT_BLOCKED then return end
-- Element Opacity (G-NEW-5, scopes/G-NEW-5-global-element-opacity.md revision 3) and Dim in Combat
-- (G-NEW-23, scopes/G-NEW-23-dim-in-combat.md, review R23-01..R23-16): two sections over one shared
-- alpha core (core: every class), so each frame keeps one alpha writer of ours.
-- Element Opacity: one opacity for Ellesmere's unit frames, resource bars and action bars, multiplied
-- over Ellesmere's own fades (out of combat, mouseover, range).
--   Unit Frames:   EllesmereUIUnitFrames_Hider, the parent of every unit frame (nobody else writes
--                  its alpha): a plain SetAlpha(factor), no hook (Tier B).
--   Resource Bars: EllesmereUIResourceBarsFrame (Ellesmere writes exactly 1 on every visibility pass)
--                  and Action Bars: EABBar_<key> (Ellesmere's fader writes, never reads back).
-- Dim in Combat: a lower opacity, only in combat, for chosen non-combat elements: the XP and
-- reputation bar holders, the micro menu and bag bar (Blizzard's frames, which Ellesmere fades, and
-- Ellesmere's named holders, which carry the end caps), the minimap, the quest tracker and its
-- background, the pet bar; each member may have its own opacity. Companion's own elements (Action
-- History, Pet XP Bar) register in NS.CombatDimMembers from their own files and multiply
-- NS.CombatDimFactor(key) in their own paint.
-- The core: one SetAlpha post-hook per frame through NS.EUIHook under one feature key that is on
-- while either section is on (Tier B on Ellesmere's frames, A on Blizzard's); it repaints
-- base * Element Opacity factor * Dim factor. One base record per frame, seeded from a public
-- Ellesmere write, or from a public GetAlpha() when the frame is first hooked in an on-period (no
-- factor of ours is on it then); a secret or missing value is unknown and that frame is left alone
-- until Ellesmere's next public write. Turning one section off repaints with the other's factor;
-- the bases are restored and dropped only when both are off.
-- The combat flag comes from PLAYER_REGEN_DISABLED / ENABLED (R23-11); InCombatLockdown() is read
-- only when the watch starts and on PLAYER_ENTERING_WORLD; PLAYER_DEAD ends combat for us.
-- SetAlpha only (not protected): never Show, Hide, SetParent, SetPoint or EnableMouse.
-- Not covered (v1): 3D portraits (a model ignores parent alpha), detached pieces parented to UIParent
-- (aura bars, class power, cast, GCD, totem and swing bars), the cooldown manager, nameplates, chat,
-- raid frames, minimap blips (engine drawn), the XP text on Blizzard's bar when Ellesmere's XP bar is
-- off, the aspect bar (Mouseover: its secure snippet owns the alpha; Alert: hidden while correct),
-- player buffs (state read in a fight; no single frame).
-- Off: no events, no Unlock Mode listener, no hooks installed (lazy), no writes; a hook installed
-- earlier in the session returns at once (the EUIHook feature guard).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local O,D={},{}
NS.ElementOpacity=O
NS.CombatDim=D
local KEY,DIM_KEY='elementOpacity','combatDim'
local CORE='elementAlpha' -- the shared core: its hook feature key and its events
local LISTENER='FHKEllesmere_ElementOpacity'
local MIN_ALPHA,MAX_ALPHA=.4,1
local DEFAULT_ELEMENTS={unitFrames=true,resourceBars=true,actionBars=true}
local DEFAULTS={enabled=false,alpha=.8,elements=DEFAULT_ELEMENTS,combatFull=false}
-- Dim in Combat: 20..90 (0 would leave invisible frames that still take clicks, and EnableMouse is
-- protected in combat). Per-member defaults follow UI_OPTIMISATION_PASS B.5: the minimap at 60, the
-- rest at the shared Combat Opacity (30).
local DIM_MIN,DIM_MAX=.2,.9
local DIM_ELEMENTS={xpBars=true,microMenu=true,bagBar=true,minimap=false,questTracker=true,petBar=false}
local DIM_COMPANION={actionHistory=true,petXP=true}
local DIM_ALPHA_BY={minimap=.6}
local DIM_DEFAULTS={enabled=false,alpha=.3,elements=DIM_ELEMENTS,companion=DIM_COMPANION}
local HIDER='EllesmereUIUnitFrames_Hider'
-- Hooked frames: {name, Element Opacity element, Dim member}. The 12 action bars are
-- EllesmereUIActionBars.lua:250-272 keys, frames "EABBar_"..key at :2884 (9.3.9 and 9.4); the data
-- bar holders EUI_ActionBars_DataBars.lua:297; the micro menu and bag bar holders
-- EUI_ActionBars_ExtraBars.lua:596 (their Blizzard frames sit on UIParent, :707, so the two never
-- multiply each other); the quest tracker background EllesmereUIQuestTracker_Visibility.lua:256.
local FRAMES={
    {'EllesmereUIResourceBarsFrame','resourceBars'},
    {'EABBar_MainBar','actionBars'},{'EABBar_Bar2','actionBars'},{'EABBar_Bar3','actionBars'},{'EABBar_Bar4','actionBars'},
    {'EABBar_Bar5','actionBars'},{'EABBar_Bar6','actionBars'},{'EABBar_Bar7','actionBars'},{'EABBar_Bar8','actionBars'},
    {'EABBar_Bar9','actionBars'},{'EABBar_Bar10','actionBars'},{'EABBar_StanceBar','actionBars'},{'EABBar_PetBar','actionBars','petBar'},
    {'EllesmereEAB_XPBar',false,'xpBars'},{'EllesmereEAB_RepBar',false,'xpBars'},
    {'MicroMenuContainer',false,'microMenu'},{'EllesmereEAB_MicroBar',false,'microMenu'},
    {'BagsBar',false,'bagBar'},{'EllesmereEAB_BagBar',false,'bagBar'},
    {'Minimap',false,'minimap'},
    {'ObjectiveTrackerFrame',false,'questTracker'},{'EllesmereUIQTBackground',false,'questTracker'},
}
local function Settings() return NS.Settings(KEY,DEFAULTS) end
local function DimSettings() return NS.Settings(DIM_KEY,DIM_DEFAULTS) end
NS.EllesmereElementOpacitySettings=Settings
NS.EllesmereCombatDimSettings=DimSettings
-- A chosen member: the saved one when it is a boolean, else its default (nothing is written).
local function Chosen(s,list,defaults,c)
    local t=rawget(s,list)
    if type(t)=='table' then
        local v=t[c]
        if type(v)=='boolean' and not NS.IsSecret(v) then return v end
    end
    return defaults[c]==true
end
local function Member(s,c) return Chosen(s,'elements',DEFAULT_ELEMENTS,c) end
local function DimMember(d,m)
    if DIM_COMPANION[m]~=nil then return Chosen(d,'companion',DIM_COMPANION,m) end
    return Chosen(d,'elements',DIM_ELEMENTS,m)
end
local function Clamp(a,lo,hi) if a<lo then return lo elseif a>hi then return hi end return a end
local function Alpha(s) return Clamp(NS.SafeNumber(s.alpha,DEFAULTS.alpha),MIN_ALPHA,MAX_ALPHA) end
O.Alpha=function() return Alpha(Settings()) end
-- A member's combat opacity: its own (alphaBy), else its default, else the shared Combat Opacity.
local function DimAlpha(d,m)
    local by=rawget(d,'alphaBy')
    local a=NS.SafeNumber(type(by)=='table' and by[m] or nil) or (m and DIM_ALPHA_BY[m]) or NS.SafeNumber(d.alpha,DIM_DEFAULTS.alpha)
    return Clamp(a,DIM_MIN,DIM_MAX)
end

local coreOn,eoActive,dimActive=false,false,false
local listening,watching=false,false
local unlocked,inCombat=false,false
local base=setmetatable({},{__mode='k'})     -- hooked frame -> Ellesmere's last public alpha (nil: unknown)
local seeded=setmetatable({},{__mode='k'})   -- hooked frame -> true once its base was taken in this on-period
local row=setmetatable({},{__mode='k'})      -- hooked frame -> its FRAMES entry
local painting=setmetatable({},{__mode='k'}) -- hooked frame -> true while we write it (recursion guard)
local compLast={}                            -- Companion member -> the factor its paint last got
local hiderPainted                           -- the Hider, once we wrote it while Element Opacity was on

local function Factor(s,c)
    if not c or s.enabled~=true or not Member(s,c) or unlocked or (s.combatFull==true and inCombat) then return 1 end
    return Alpha(s)
end
local function DimFactor(d,m)
    if not m or d.enabled~=true or not inCombat or unlocked or not DimMember(d,m) then return 1 end
    return DimAlpha(d,m)
end
local function FrameFactor(frame,s,d)
    local r=row[frame]
    if not r then return 1 end
    return Factor(s,r[2])*DimFactor(d,r[3])
end
-- Companion paints multiply this (one call, no allocation; 1 while Dim in Combat is off).
function NS.CombatDimFactor(m)
    if not dimActive or DIM_COMPANION[m]==nil then return 1 end
    return DimFactor(DimSettings(),m)
end
local function Paint(frame,a)
    painting[frame]=true
    frame:SetAlpha(a)
    painting[frame]=nil
end
-- Post-hook on the frame's SetAlpha (runs only while the core is on): keep the base live and
-- multiply. A secret or non-number argument makes the base unknown and the writer's value stays.
local function PostAlpha(frame,v)
    if painting[frame] then return end
    local n=NS.SafeNumber(v)
    if n==nil then base[frame]=nil;return end
    base[frame]=n;seeded[frame]=true
    local f=FrameFactor(frame,Settings(),DimSettings())
    if f~=1 then Paint(frame,n*f) end
end
local function Seed(frame)
    local a
    if type(frame.GetAlpha)=='function' then a=frame:GetAlpha() end
    base[frame]=NS.SafeNumber(a)
end
local function Lookup(name)
    local f=rawget(_G,name)
    if type(f)=='table' and type(f.SetAlpha)=='function' then return f end
end
-- Companion members repaint only when their factor changes.
local function Companion()
    local list=NS.CombatDimMembers
    if type(list)~='table' then return end
    for k,m in pairs(list) do
        local f=NS.CombatDimFactor(k)
        if f~=(compLast[k] or 1) then
            compLast[k]=f
            if type(m)=='table' and type(m.repaint)=='function' then m.repaint() end
        end
    end
end
-- Every apply: look the frames up by name (a frame built later is found here), hook and seed a new
-- one that a section on chooses, and repaint the rest from their base.
local function Apply()
    if not coreOn then return end
    local s,d=Settings(),DimSettings()
    local eoOn,dimOn=s.enabled==true,d.enabled==true
    local hider=Lookup(HIDER)
    if eoOn then
        if hider then hider:SetAlpha(Factor(s,'unitFrames'));hiderPainted=hider end
    elseif hiderPainted then
        local h=hiderPainted;hiderPainted=nil;h:SetAlpha(1)
    end
    for i=1,#FRAMES do
        local r=FRAMES[i]
        local f=Lookup(r[1])
        if f then
            if not seeded[f] and ((eoOn and r[2] and Member(s,r[2])) or (dimOn and r[3] and DimMember(d,r[3]))) then
                row[f]=r
                NS.EUIHook(f,'SetAlpha',PostAlpha,CORE)
                Seed(f);seeded[f]=true
            end
            if seeded[f] then
                row[f]=r
                local b=base[f]
                if b~=nil then Paint(f,b*FrameFactor(f,s,d)) end
            end
        end
    end
    Companion()
end
O.Apply=Apply
D.Apply=Apply
-- Both sections off (and Reset): the Hider back to 1; a hooked frame back to its base when known,
-- else untouched; Companion paints back to 1.
local function Restore()
    if hiderPainted then local h=hiderPainted;hiderPainted=nil;h:SetAlpha(1) end
    for f in pairs(seeded) do
        local b=base[f]
        if b~=nil then Paint(f,b) end
        seeded[f]=nil;base[f]=nil
    end
    Companion()
end
local function OnWorld()
    if watching then inCombat=NS.InCombat() end
    Apply()
end
local function OnCombat(event) inCombat=event=='PLAYER_REGEN_DISABLED';Apply() end
local function OnDead() inCombat=false;Apply() end
local function OnUnlock(on) unlocked=on==true;if coreOn then Apply() end end
local function Sync()
    local s,d=Settings(),DimSettings()
    local eoOn,dimOn=s.enabled==true,d.enabled==true
    eoActive,dimActive=eoOn,dimOn
    if eoOn or dimOn then
        NS.EUIFeature(CORE,true)
        if not coreOn then
            -- A new on-period re-seeds: a base kept across off and on would be stale.
            for f in pairs(seeded) do seeded[f]=nil;base[f]=nil end
        end
        coreOn=true
        NS.On('PLAYER_ENTERING_WORLD',CORE,OnWorld)
        if dimOn or s.combatFull==true then
            if not watching then
                watching=true;inCombat=NS.InCombat()
                NS.On('PLAYER_REGEN_DISABLED',CORE,OnCombat);NS.On('PLAYER_REGEN_ENABLED',CORE,OnCombat)
                NS.On('PLAYER_DEAD',CORE,OnDead)
            end
        elseif watching then
            watching,inCombat=false,false
            NS.Off('PLAYER_REGEN_DISABLED',CORE);NS.Off('PLAYER_REGEN_ENABLED',CORE);NS.Off('PLAYER_DEAD',CORE)
        end
        if not listening and type(EUI.RegisterUnlockModeListener)=='function' then
            listening=true;unlocked=false
            pcall(EUI.RegisterUnlockModeListener,EUI,LISTENER,OnUnlock) -- calls back at once while unlocked
        end
        Apply()
    elseif coreOn then
        coreOn=false
        NS.EUIFeature(CORE,false)
        NS.OffAll(CORE)
        if listening and type(EUI.UnregisterUnlockModeListener)=='function' then
            pcall(EUI.UnregisterUnlockModeListener,EUI,LISTENER)
        end
        listening,watching,unlocked,inCombat=false,false,false,false
        Restore()
    end
end
NS.SyncEllesmereElementOpacity=Sync -- one sync for both sections (Profiles.lua resyncs it on a profile switch)
NS.SyncEllesmereCombatDim=Sync
O.Active=function() return eoActive end
O.Base=function(frame) return base[frame] end
D.Active=function() return dimActive end
D.InCombat=function() return inCombat end
D.Factor=function(frame) return DimFactor(DimSettings(),row[frame] and row[frame][3]) end
-- One member chosen or not: written into the profile's own list, never into the defaults table,
-- and repainted at once while on.
local function SetIn(s,list,c,v)
    local t=rawget(s,list)
    if type(t)~='table' then t={};s[list]=t end
    t[c]=v==true
    if coreOn then Apply() end
end
local function SetElement(c,v)
    if DEFAULT_ELEMENTS[c]==nil then return end
    SetIn(Settings(),'elements',c,v)
end
O.Element=function(c) return Member(Settings(),c) end
O.SetElement=SetElement
local function SetDimMember(m,v)
    if DIM_ELEMENTS[m]~=nil then SetIn(DimSettings(),'elements',m,v)
    elseif DIM_COMPANION[m]~=nil then SetIn(DimSettings(),'companion',m,v) end
end
local function SetDimAlpha(m,v)
    local n=NS.SafeNumber(v)
    if n==nil then return end
    n=Clamp(n/100,DIM_MIN,DIM_MAX)
    local d=DimSettings()
    if m==nil then d.alpha=n
    else
        local by=rawget(d,'alphaBy')
        if type(by)~='table' then by={};d.alphaBy=by end
        by[m]=n
    end
    if coreOn then Apply() end
end
D.Member=function(m) return DimMember(DimSettings(),m) end
D.SetMember=SetDimMember
D.Alpha=function(m) return DimAlpha(DimSettings(),m) end
D.SetAlpha=SetDimAlpha

-- General > Style > ELEMENT OPACITY (scope section 5). No header preview: the live elements behind
-- the panel are the preview (N1). The search pre-build runs these rows and reads no settings.
local TIP={
    enable='Makes Ellesmere\'s unit frames, resource bars and action bars see-through by one amount. Their own fades still work on top.',
    alpha='How solid the chosen elements are. Ellesmere\'s own fades, such as Fade Out of Combat and range fades, get lighter with it.',
    elements='Unit Frames leaves out 3D portraits, player aura bars and the class power bar. Resource Bars leaves out the cast, GCD, totem and swing bars.',
    combat='Elements go back to full opacity while you are in combat.',
    reset='Puts this section\'s settings back. Whether it is on stays.',
    dim='Makes the chosen elements see-through while you are in combat. They come back when combat ends.',
    dimAlpha='How solid the chosen elements are in combat, unless the element\'s cog sets its own. Ellesmere\'s own fades still apply on top.',
    dimEll='The minimap\'s blips keep their own opacity.',
    dimComp='Forever Refinements\' own elements; the cog gives each its own opacity.',
}
local ITEMS={{key='unitFrames',label='Unit Frames'},{key='resourceBars',label='Resource Bars'},{key='actionBars',label='Action Bars'}}
local DIM_ITEMS={{key='xpBars',label='XP & Reputation Bars'},{key='microMenu',label='Micro Menu'},{key='bagBar',label='Bag Bar'},
    {key='minimap',label='Minimap'},{key='questTracker',label='Quest Tracker'},{key='petBar',label='Pet Bar'}}
-- The section Resets keep their switches (AGENTS P4, F4.R360-RESETS).
local function Reset()
    local s=Settings()
    local on,full=s.enabled,s.combatFull
    for k in pairs(s) do s[k]=nil end
    s.enabled,s.combatFull=on,full
    Sync()
end
O.Reset=Reset
local function DimReset()
    local d=DimSettings()
    local on=d.enabled
    for k in pairs(d) do d[k]=nil end
    d.enabled=on
    Sync()
end
D.Reset=DimReset
local function ResetButton(text,title,message,fn,keeps)
    local function Go()
        local ok,err=pcall(fn)
        if not ok and type(geterrorhandler)=='function' then pcall(geterrorhandler(),err) end
        if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI) end
    end
    -- F4.RR-22 (RU-04, N34): a compact solo row, never paired and never full width; the kit keeps it last.
    return {type='button',text=text,tooltip=TIP.reset,solo=true,sectionReset=true,resetKeeps=keeps,
        onClick=function()
            if type(EUI.ShowConfirmPopup)=='function' and pcall(EUI.ShowConfirmPopup,EUI,{title=title,
                message=message,confirmText='Reset',cancelText='Cancel',onConfirm=Go}) then
                return
            end
            Go()
        end}
end
function NS.AddEllesmereElementOpacityOptions(Row)
    local function Off() return Settings().enabled~=true end
    Row({type='toggle',text='Enable Element Opacity',tooltip=TIP.enable,
            getValue=function() return Settings().enabled==true end,
            setValue=function(v) Settings().enabled=v==true;Sync() end},
        {type='slider',text='Opacity',min=40,max=100,step=1,tooltip=TIP.alpha,disabled=Off,disabledTooltip='Element Opacity',
            getValue=function() return math.floor(Alpha(Settings())*100+.5) end,
            setValue=function(v)
                local n=NS.SafeNumber(v)
                if n==nil then return end
                Settings().alpha=Clamp(n/100,MIN_ALPHA,MAX_ALPHA)
                if coreOn then Apply() end
            end})
    -- Elements: a checkbox dropdown (N17), drawn by the options kit (RefinementOptions.lua).
    Row({type='checkboxDropdown',text='Elements',tooltip=TIP.elements,items=ITEMS,disabled=Off,disabledTooltip='Element Opacity',
            getItem=function(c) return Member(Settings(),c) end,setItem=SetElement},
        {type='toggle',text='Full in Combat',tooltip=TIP.combat,disabled=Off,disabledTooltip='Element Opacity',
            getValue=function() return Settings().combatFull==true end,
            setValue=function(v) Settings().combatFull=v==true;Sync() end})
    Row(ResetButton('Reset Element Opacity','Reset Element Opacity','Restore the Element Opacity settings to their defaults?',Reset,{'Enable Element Opacity','Full in Combat'}),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
end
-- General > Style > DIM IN COMBAT (G-NEW-23 scope section 5; P6 exception GN23R-1: a cross-module
-- combat multiplier has no single Ellesmere page). No header preview (N1, as GN5R-2). Each element
-- list carries a cog with one opacity per member (R23-03). Companion members are those registered
-- in NS.CombatDimMembers (a member absent for a class is not listed).
-- LT-055 (RU-B9-09): labels without ' %' (N22, N25); a member's slider greys with the reason while it is not
-- chosen in the list (N32), and while Dim in Combat is off.
local function PerMember(items,list)
    local rows={}
    for i,it in ipairs(items) do
        local m=it.key
        local why='This option applies when '..it.label..' is ticked in '..list..'.'
        rows[i]={type='slider',label=it.label,min=20,max=90,step=1,
            disabled=function() local d=DimSettings();return d.enabled~=true or not DimMember(d,m) end,
            disabledTooltip=function() if DimSettings().enabled~=true then return 'Dim in Combat' end return why end,
            get=function() return math.floor(DimAlpha(DimSettings(),m)*100+.5) end,
            set=function(v) SetDimAlpha(m,v) end}
    end
    return rows
end
local function CompanionItems()
    local list,items=NS.CombatDimMembers,{}
    if type(list)~='table' then return items end
    for k,m in pairs(list) do
        if DIM_COMPANION[k]~=nil and type(m)=='table' and type(m.label)=='string'
            and (type(m.available)~='function' or m.available()==true) then
            items[#items+1]={key=k,label=m.label,order=tonumber(m.order) or 99}
        end
    end
    table.sort(items,function(a,b) return a.order<b.order end)
    return items
end
function NS.AddEllesmereCombatDimOptions(Row)
    local function Off() return DimSettings().enabled~=true end
    local get=function(m) return DimMember(DimSettings(),m) end
    Row({type='toggle',text='Dim in Combat',tooltip=TIP.dim,
            getValue=function() return DimSettings().enabled==true end,
            setValue=function(v) DimSettings().enabled=v==true;Sync() end},
        {type='slider',text='Combat Opacity',min=20,max=90,step=1,tooltip=TIP.dimAlpha,disabled=Off,disabledTooltip='Dim in Combat',
            getValue=function() return math.floor(DimAlpha(DimSettings(),nil)*100+.5) end,
            setValue=function(v) SetDimAlpha(nil,v) end})
    local ell={type='checkboxDropdown',text='Ellesmere Elements',tooltip=TIP.dimEll,items=DIM_ITEMS,disabled=Off,disabledTooltip='Dim in Combat',
        getItem=get,setItem=SetDimMember,cog={title='Ellesmere Elements',rows=PerMember(DIM_ITEMS,'Ellesmere Elements')}}
    local items=CompanionItems()
    local comp
    if #items>0 then
        comp={type='checkboxDropdown',text='Refinements Elements',tooltip=TIP.dimComp,items=items,disabled=Off,disabledTooltip='Dim in Combat',
            getItem=get,setItem=SetDimMember,cog={title='Refinements Elements',rows=PerMember(items,'Refinements Elements')}}
    end
    Row(ell,comp or (EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}))
    Row(ResetButton('Reset Dim in Combat','Reset Dim in Combat','Restore the Dim in Combat settings to their defaults?',DimReset,{'Dim in Combat'}),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
end

-- Login: one sync, then the event is gone (nothing stays registered while both sections are off).
NS.On('PLAYER_LOGIN','elementOpacity.boot',function()
    NS.Off('PLAYER_LOGIN','elementOpacity.boot')
    Sync()
end)
