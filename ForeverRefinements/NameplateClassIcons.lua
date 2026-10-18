if EUI_CLIENT_BLOCKED then return end
-- NameplateClassIcons (forum quick win, player 2026-10-06). Owned by agent F (AGENT_BRIEF_POLISH.md).
-- Class Icons On Nameplates: a class icon on enemy (and, as an option, friendly) player nameplates,
-- a colour-blind assist for world PvP. Ellesmere colours plates by class but has no class icon
-- there (its nameplate classIcon is the elite/rare classification); nameplate addons that do this
-- (BetterBlizzPlates, Plater) replace Ellesmere Nameplates.
-- Forever API (wow-ui-source, branch forever): C_NamePlate.GetNamePlateForUnit (public, returns the
-- Blizzard nameplate base frame), NAME_PLATE_UNIT_ADDED / NAME_PLATE_UNIT_REMOVED, UNIT_NAME_UPDATE,
-- UNIT_FACTION; UnitClass is SecretWhenUnitIdentityRestricted (likely in battlegrounds and
-- instances), UnitIsPlayer and UnitCanAttack carry no secret flag. Any secret or unreadable value
-- hides the icon. Art: Blizzard's 'classicon-<class>' atlas (GetClassAtlas in SharedConstants.lua),
-- as Companion.lua already uses. Ellesmere's own class-icon sets are licensed for Ellesmere only
-- (JiberishUI), so they are not used here.
-- Plugin rules: icons are our own frames, parented to the Blizzard nameplate base frame (never to
-- Ellesmere's plate internals) and drawn above it. Pooled per plate; event driven, no OnUpdate.
-- They sit beside what the player sees, not the base frame's invisible edge (F4.BUG-CLASSICON): the frame
-- NS.PlateAnchorFrame gives (CorePlateAnchor.lua), placed again one frame after a plate is added or turns
-- hostile, and when that frame hides (a plate switching mode).
-- Off: no events, no frames, no driver job.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local C={}
NS.NameplateClassIcons=C
local SIDES={left='Left Of The Plate',right='Right Of The Plate',top='Above The Plate',bottom='Below The Plate',center='On The Plate'}
local SIDE_ORDER={'left','right','top','bottom','center'}
-- icon point, anchor point, and the outward gap direction
local ANCHORS={left={'RIGHT','LEFT',-1,0},right={'LEFT','RIGHT',1,0},top={'BOTTOM','TOP',0,1},bottom={'TOP','BOTTOM',0,-1},center={'CENTER','CENTER',0,0}}
local DEFAULTS={enabled=false,hostile=true,friendly=false,hideInInstances=false,size=20,side='left',x=-2,y=0,opacity=1,
    -- Blizzard's class icon art is round with its own rim: no border and no crop to start.
    borderSize=0,iconZoom=0,borderMode='custom',borderStyle='solid'}
local LIMITS={size={8,64},x={-100,100},y={-100,100},opacity={.1,1},borderSize={0,4},iconZoom={0,.3}}
-- Classes the atlas covers (Blizzard's CLASS_ICON_TCOORDS keys).
local CLASSES={WARRIOR=true,PALADIN=true,HUNTER=true,ROGUE=true,PRIEST=true,DEATHKNIGHT=true,SHAMAN=true,MAGE=true,
    WARLOCK=true,MONK=true,DRUID=true,DEMONHUNTER=true,EVOKER=true}
local BORDER_MODES={custom='Custom',class='Class'}
local BORDER_MODE_ORDER={'custom','class'}
local SAMPLE={'WARRIOR','MAGE','ROGUE','PRIEST','HUNTER','DRUID','WARLOCK','PALADIN','SHAMAN'}
C.DEFAULTS,C.SIDES=DEFAULTS,SIDES
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b=pcall(fn,...)
    if ok then return a,b end
end
local function Colour(c) return type(c)=='table' and Number(c[1]) and Number(c[2]) and Number(c[3]) and c or nil end
function NS.EllesmereNameplateClassIconSettings()
    FHKEllesmereDB=FHKEllesmereDB or {}
    local s=FHKEllesmereDB.nameplateClassIcons
    if type(s)~='table' then s={};FHKEllesmereDB.nameplateClassIcons=s end
    for k,v in pairs(DEFAULTS) do
        local x=s[k]
        if type(v)=='boolean' then if type(x)~='boolean' then s[k]=v end
        elseif LIMITS[k] then if not Number(x) or x<LIMITS[k][1] or x>LIMITS[k][2] then s[k]=v end
        elseif k=='side' then if not SIDES[x] then s[k]=v end
        elseif k=='borderMode' then if not BORDER_MODES[x] then s[k]=v end
        elseif k=='borderStyle' then if type(x)~='string' or x=='' then s[k]=v end end
    end
    if s.borderColor~=nil and not Colour(s.borderColor) then s.borderColor=nil end
    return s
end
local function CustomBorder(s) local c=Colour(s and s.borderColor) or {0,0,0};return c[1],c[2],c[3] end
-- Border color for one icon: Custom (the swatch, black to start) or the class's own color
-- (Ellesmere's class colors, custom ones included; else WoW's).
local function BorderColor(s,class)
    if s.borderMode=='class' and type(class)=='string' then
        local c=Read(EUI.GetClassColor,class)
        if type(c)~='table' or not Number(c.r) then local raid=rawget(_G,'RAID_CLASS_COLORS');c=type(raid)=='table' and raid[class] end
        if type(c)=='table' and Number(c.r) and Number(c.g) and Number(c.b) then return c.r,c.g,c.b end
    end
    return CustomBorder(s)
end
C.BorderColor=BorderColor

-- The class to draw for a nameplate unit, or nil (not shown). Pure reads, all guarded.
function C.ClassFor(unit,s)
    s=s or NS.EllesmereNameplateClassIconSettings()
    local player=Read(_G.UnitIsPlayer,unit)
    if not Plain(player) or player~=true then return nil end
    -- Your own personal plate never gets one (UnitIsUnit may be secret: then it is not you).
    local me=Read(_G.UnitIsUnit,unit,'player')
    if Plain(me) and me==true then return nil end
    local hostile=Read(_G.UnitCanAttack,'player',unit)
    if not Plain(hostile) or type(hostile)~='boolean' then return nil end
    if hostile and not s.hostile then return nil end
    if not hostile and not s.friendly then return nil end
    local _,class=Read(_G.UnitClass,unit)
    if not Plain(class) or type(class)~='string' or not CLASSES[class] then return nil end
    return class
end
local function InstanceHidden(s)
    if not s.hideInInstances then return false end
    local inside,kind=Read(_G.IsInInstance)
    return Plain(inside) and inside==true and Plain(kind) and kind~='none'
end

local active={}   -- unit -> icon frame
local pool={}     -- released icon frames
local driver
local previewing=false
local function PlateFor(unit)
    local get=C_NamePlate and C_NamePlate.GetNamePlateForUnit
    local plate=Read(get,unit)
    if type(plate)=='table' and Plain(plate) then return plate end
end
-- Beside the frame the player sees (CorePlateAnchor.lua), as a fully anchored rect: TOP and BOTTOM points with the
-- width set, the form Ellesmere uses for its own plate marks, since a single point plus a size can render displaced
-- in the plate tree (EUI_Nameplates_Layout.lua:1585-1591, EllesmereUINameplatesFriendly.lua:1293-1297 in 9.5.5).
-- The place is the old one: the icon's centre half its size out from the anchor point, plus the X/Y nudges.
local function Place(icon,s)
    local base=icon:GetParent()
    local anchor,host
    if NS.PlateAnchorFrame then anchor,host=NS.PlateAnchorFrame(icon.unit,base) end
    anchor=anchor or base
    if host==base then host=nil end
    icon.anchor,icon.host=anchor,host
    if host and NS.WatchPlateAnchor then NS.WatchPlateAnchor(host) end
    local a,half=ANCHORS[s.side],s.size/2
    local x,y=s.x+a[3]*half,s.y+a[4]*half
    icon:ClearAllPoints()
    icon:SetPoint('TOP',anchor,a[2],x,y+half)
    icon:SetPoint('BOTTOM',anchor,a[2],x,y-half)
end
local function Style(icon,s)
    icon:SetSize(s.size,s.size)
    Place(icon,s)
    icon:SetAlpha(s.opacity)
    -- Border: Ellesmere's border styles through its public calls (guarded), else the pixel border.
    local f=NS.EUIField(icon.border,'_frame')
    if f then
        if s.borderSize<=0 then f:Hide()
        else
            f:Show()
            local r,g,b=BorderColor(s,icon.class)
            if not (type(EUI.ApplyBorderStyle)=='function' and pcall(EUI.ApplyBorderStyle,f,s.borderSize,r,g,b,1,s.borderStyle)) then
                if EUI.PP and type(EUI.PP.SetBorderSize)=='function' then pcall(EUI.PP.SetBorderSize,f,s.borderSize) end
                if icon.border.SetColor then pcall(icon.border.SetColor,icon.border,r,g,b,1) end
            end
        end
    end
    if icon.styleZoom~=s.iconZoom then icon.styleZoom=s.iconZoom;local z=s.iconZoom;icon.icon:SetTexCoord(z,1-z,z,1-z) end
end
local function Acquire(plate)
    local icon=table.remove(pool)
    if not icon then
        icon=CreateFrame('Frame',nil,plate)
        icon:EnableMouse(false)
        icon.icon=icon:CreateTexture(nil,'ARTWORK')
        icon.icon:SetAllPoints(icon)
        icon.border=EUI.MakeBorder and Read(EUI.MakeBorder,icon,0,0,0,1) or nil
        C.created=(C.created or 0)+1
    else
        icon:SetParent(plate)
    end
    -- Above the plate and whatever Ellesmere draws on it (its plate sits at base level + 1).
    icon:SetFrameLevel((Read(plate.GetFrameLevel,plate) or 0)+20)
    return icon
end
local function Release(unit)
    local icon=active[unit]
    if not icon then return end
    active[unit]=nil
    icon:Hide();icon:ClearAllPoints()
    icon.unit,icon.anchor,icon.host=nil,nil,nil
    pool[#pool+1]=icon
end
C.Release=Release
-- Shows, moves or hides the icon of one nameplate unit.
local function Paint(unit,index)
    local s=NS.EllesmereNameplateClassIconSettings()
    if not (s.enabled or previewing) or type(unit)~='string' then return Release(unit) end
    local plate=PlateFor(unit)
    local class
    if plate and previewing then class=SAMPLE[((index or 1)-1)%#SAMPLE+1]
    elseif plate and not InstanceHidden(s) then class=C.ClassFor(unit,s) end
    if not class then return Release(unit) end
    local icon=active[unit]
    if icon and icon:GetParent()~=plate then Release(unit);icon=nil end
    if not icon then icon=Acquire(plate);active[unit]=icon end
    if icon.class~=class then
        icon.icon:SetAtlas('classicon-'..class:lower())
        -- The style kit caches its zoom: apply it again over the new atlas.
        icon.class=class;icon.styleZoom=nil
    end
    icon.unit=unit
    Style(icon,s)
    icon:Show()
end
C.Paint=Paint
-- Placed again on the next frame: Ellesmere fills or swaps its plate in the same event (NAME_PLATE_UNIT_ADDED, a
-- duel's faction change) or right after an anchor hides; one driver job that ends itself.
local SETTLE='classIcons.settle'
local settle={} -- unit -> true
local function SettleTick()
    NS.Driver(SETTLE,nil)
    local s=NS.EllesmereNameplateClassIconSettings()
    for unit in pairs(settle) do
        settle[unit]=nil
        local icon=active[unit]
        if icon then Place(icon,s) end
    end
end
local function Settle(unit)
    if not active[unit] or not NS.Driver then return end
    settle[unit]=true
    NS.Driver(SETTLE,SettleTick)
end
-- A watched anchor hid (Ellesmere released its plate, or the plate switched mode): its icons look again.
local function HostHidden(host)
    for unit,icon in pairs(active) do if icon.host==host then Settle(unit) end end
end
-- Every visible nameplate unit (nameplate1..40), for a fresh start, an option change or the preview.
local function RefreshAll()
    for unit in pairs(active) do if not PlateFor(unit) then Release(unit) end end
    local n=0
    for i=1,40 do
        local unit='nameplate'..i
        if PlateFor(unit) then n=n+1;Paint(unit,n) else Release(unit) end
    end
end
C.RefreshAll=RefreshAll
C.Active=function() return active end
C.Pool=function() return pool end
-- The eye shows sample classes on the nameplates you can see now (any unit), to judge size and
-- place; it stays until the eye, the toggle or the options panel ends it.
function C.ShowPreview() previewing=true;RefreshAll();return true end
function C.HidePreview()
    if not previewing then return end
    previewing=false;RefreshAll()
end
function C.Previewing() return previewing end
local function OnEvent(_,event,unit)
    if event=='NAME_PLATE_UNIT_ADDED' then Paint(unit);Settle(unit)
    elseif event=='NAME_PLATE_UNIT_REMOVED' then Release(unit)
    elseif event=='UNIT_NAME_UPDATE' or event=='UNIT_FACTION' then
        if type(unit)=='string' and unit:find('^nameplate%d') then
            Paint(unit)
            if event=='UNIT_FACTION' then Settle(unit) end
        end
    else RefreshAll() end
end
C.OnEvent=OnEvent
function NS.SyncEllesmereNameplateClassIcons()
    local s=NS.EllesmereNameplateClassIconSettings()
    driver=driver or CreateFrame('Frame')
    if s.enabled then
        for _,e in ipairs({'NAME_PLATE_UNIT_ADDED','NAME_PLATE_UNIT_REMOVED','UNIT_NAME_UPDATE','UNIT_FACTION','PLAYER_ENTERING_WORLD'}) do
            driver:RegisterEvent(e)
        end
        driver:SetScript('OnEvent',OnEvent)
        if NS.OnPlateAnchorHidden then NS.OnPlateAnchorHidden(SETTLE,HostHidden) end
    else
        driver:UnregisterAllEvents();driver:SetScript('OnEvent',nil)
        if NS.OnPlateAnchorHidden then NS.OnPlateAnchorHidden(SETTLE,nil) end
        if NS.Driver then NS.Driver(SETTLE,nil) end
        for unit in pairs(settle) do settle[unit]=nil end
        previewing=false
        -- Off costs nothing: release what is shown, no nameplate sweep.
        for unit in pairs(active) do Release(unit) end
        return
    end
    RefreshAll()
end

-- Ellesmere's row patterns (brief): size slider, position dropdown with its move popup, border
-- slider with its swatch and a cog for coloring mode and style, zoom and opacity sliders.
function NS.AddEllesmereNameplateClassIconOptions(Row)
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='Class Icons On Nameplates'},{type='label',text='Class Icon Position'})
        Row({type='label',text='Enemy Players'},{type='label',text='Friendly Players'})
        Row({type='label',text='Class Icon Size'},{type='label',text='Hide In Instances'})
        Row({type='label',text='Class Icon Border'},{type='label',text='Class Icon Zoom'})
        Row({type='label',text='Class Icon Opacity'},{type='label',text='Reset Class Icons'})
        return
    end
    -- Live view (bug A1): every get and set reads the table the active profile holds now, so a
    -- profile switch or reset after the page was built never writes to an old table.
    -- The kit's live view (Bootstrap); a plain one where the kit is not loaded (test worlds).
    local s=NS.EllesmereLiveSettings and NS.EllesmereLiveSettings(NS.EllesmereNameplateClassIconSettings)
        or setmetatable({},{__index=function(_,k) return NS.EllesmereNameplateClassIconSettings()[k] end,__newindex=function(_,k,v) NS.EllesmereNameplateClassIconSettings()[k]=v end})
    local function Off() return not s.enabled end
    local WHY='Class Icons On Nameplates'
    local function Set(k,v) s[k]=v;NS.EllesmereNameplateClassIconSettings();NS.SyncEllesmereNameplateClassIcons() end
    local main={type='toggle',text='Class Icons On Nameplates',
        tooltip='A class icon beside player nameplates, so a class reads without its color. Hidden when the game keeps the class secret (often in battlegrounds and instances).',
        getValue=function() return s.enabled end,
        -- The other rows hide while Class Icons are off (Ellesmere's section gate, D6).
        setValue=(NS.EllesmereSectionToggle or function(fn) return fn end)(function(v) Set('enabled',v) end)}
    main.preview={tip='Preview class icons on the nameplates you can see',show=C.ShowPreview,hide=C.HidePreview,disabled=Off,disabledTooltip=WHY}
    local side={type='dropdown',text='Class Icon Position',values=SIDES,order=SIDE_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='Where the icon sits on the nameplate. The move icon nudges it from there.',
        getValue=function() return s.side end,setValue=function(v) Set('side',v) end}
    side.move={title='Class Icon Position',rows={
        {type='slider',label='X Offset',min=-100,max=100,step=1,tooltip='Moves the icon left or right from its position, in pixels.',get=function() return s.x end,set=function(v) Set('x',v) end},
        {type='slider',label='Y Offset',min=-100,max=100,step=1,tooltip='Moves the icon up or down from its position, in pixels.',get=function() return s.y end,set=function(v) Set('y',v) end}}}
    -- AGENTS P4 (F4.R360-RESETS): the switches (the master, Enemy Players, Friendly Players, Hide In Instances) and the
    -- icon offsets (its move cog) stay; side, size, opacity, border and zoom come back.
    local KEEP={enabled=true,hostile=true,friendly=true,hideInInstances=true,x=true,y=true}
    local function Reset()
        local live=NS.EllesmereNameplateClassIconSettings()
        for k in pairs(live) do if not KEEP[k] then live[k]=nil end end
        NS.EllesmereNameplateClassIconSettings();NS.SyncEllesmereNameplateClassIcons()
        if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI,true) end
    end
    local tip='Restores the class icon side, size, opacity, border and zoom. Class Icons On Nameplates, the players shown, Hide In Instances and the icon offsets stay.'
    local keeps={'Class Icons On Nameplates','Enemy Players','Friendly Players','Hide In Instances'}
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Class Icons',Reset,tip,keeps)
        or {type='button',text='Reset Class Icons',tooltip=tip,onClick=Reset,resetKeeps=keeps}
    -- N34 (SC6C-2): the confirmed Reset sits alone on the section's last row, never beside a setting.
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    reset.solo=true
    if not s.enabled then Row(main,blank);Row(reset,blank);return end
    Row(main,side)
    Row({type='toggle',text='Enemy Players',disabled=Off,disabledTooltip=WHY,
        tooltip='Icons on the nameplates of players you can attack.',
        getValue=function() return s.hostile end,setValue=function(v) Set('hostile',v) end},
        {type='toggle',text='Friendly Players',disabled=Off,disabledTooltip=WHY,
        tooltip='Icons on the nameplates of players you cannot attack.',
        getValue=function() return s.friendly end,setValue=function(v) Set('friendly',v) end})
    Row({type='slider',text='Class Icon Size',min=8,max=64,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='Icon width and height in pixels.',
        getValue=function() return s.size end,setValue=function(v) Set('size',v) end},
        {type='toggle',text='Hide In Instances',disabled=Off,disabledTooltip=WHY,
        tooltip='No icons inside dungeons, raids, battlegrounds and arenas.',
        getValue=function() return s.hideInInstances end,setValue=function(v) Set('hideInInstances',v) end})
    local border={type='slider',text='Class Icon Border',min=0,max=4,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='Border thickness in pixels; 0 hides the border. The swatch sets its Custom color; the cog sets Class coloring and the Ellesmere border style.',
        getValue=function() return s.borderSize end,setValue=function(v) Set('borderSize',v) end}
    border.swatches={{tooltip='Class Icon Border Color',hasAlpha=false,disabled=function() return Off() or s.borderMode~='custom' end,disabledTooltip=WHY,
        getValue=function() local r,g,b=CustomBorder(s);return r,g,b,1 end,
        setValue=function(r,g,b) if Number(r) and Number(g) and Number(b) then s.borderColor={r,g,b};RefreshAll() end end}}
    local cogRows={{type='dropdown',label='Border Coloring',values=BORDER_MODES,order=BORDER_MODE_ORDER,
        tooltip='Custom: the border takes the swatch color. Class: it takes the player\'s class color.',
        get=function() return s.borderMode end,set=function(v) Set('borderMode',v) end}}
    if type(EUI.GetBorderTextureDropdown)=='function' then
        local values,order=Read(EUI.GetBorderTextureDropdown)
        if type(values)=='table' and type(order)=='table' and #order>0 then
            cogRows[#cogRows+1]={type='dropdown',label='Border Style',values=values,order=order,tooltip='The border texture, from Ellesmere\'s border styles.',
                get=function() return s.borderStyle end,set=function(v) Set('borderStyle',v) end}
        end
    end
    -- The cog needs a border to color (stress test: naming only the master left it locked).
    border.cog={title='Class Icon Border',disabled=function() return Off() or s.borderSize<=0 end,
        disabledTooltip=function() return Off() and WHY or 'This option requires Class Icon Border above 0' end,rows=cogRows}
    Row(border,{type='slider',text='Class Icon Zoom',min=0,max=30,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='Crops the icon edge, in percent.',
        getValue=function() return math.floor(s.iconZoom*100+.5) end,
        setValue=function(v) if Number(v) then Set('iconZoom',v/100) end end})
    Row({type='slider',text='Class Icon Opacity',min=10,max=100,step=5,disabled=Off,disabledTooltip=WHY,
        tooltip='Opacity of the icon and its border.',
        getValue=function() return math.floor(s.opacity*100+.5) end,
        setValue=function(v) if Number(v) then Set('opacity',v/100) end end},blank)
    Row(reset,blank)
end
-- Live page preview (brief: next round): three sample class icons as configured.
function NS.BuildEllesmereNameplateClassIconPreview(parent,width)
    if type(parent)~='table' or not parent.CreateTexture then return 0 end
    local s=NS.EllesmereNameplateClassIconSettings()
    for i,class in ipairs({'WARRIOR','MAGE','ROGUE'}) do
        local t=parent:CreateTexture(nil,'ARTWORK')
        t:SetSize(s.size,s.size);t:SetAtlas('classicon-'..class:lower())
        local z=s.iconZoom;t:SetTexCoord(z,1-z,z,1-z);t:SetAlpha(s.opacity)
        t:SetPoint('TOP',parent,'TOP',(i-2)*(s.size+8),-8)
    end
    return s.size+16
end
local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereNameplateClassIcons() end)
