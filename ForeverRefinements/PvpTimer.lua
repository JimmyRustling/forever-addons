if EUI_CLIENT_BLOCKED then return end
-- PvpTimer (forum quick win, player 2026-10-06). Owned by agent F (AGENT_BRIEF_POLISH.md).
-- PvP Flag Timer: the time left on your PvP flag ("4:32"). Ellesmere's Faction Indicator shows that
-- you are flagged but has no countdown, and Blizzard's own countdown (PlayerPVPTimerText on the
-- Forever player frame) goes with the frames Ellesmere replaces. This is our own small text
-- element, moved in Unlock Mode, never drawn into Ellesmere's indicator.
-- Forever API (wow-ui-source, branch forever): GetPVPTimer() -> ms left and IsPVPTimerRunning()
-- -> bool (PlayerScriptDocumentation.lua, no secret flags); Blizzard's PlayerFrame.lua drives its
-- timer text with the same pair on PLAYER_ENTERING_WORLD and PVP_TIMER_UPDATE. UnitIsPVP is
-- SecretWhenUnitIdentityRestricted: any secret or unreadable value hides the element.
-- Event driven (PVP_TIMER_UPDATE, PLAYER_FLAGS_CHANGED, UNIT_FACTION, PLAYER_PVP_FLAG_CHANGED,
-- PLAYER_ENTERING_WORLD); a 1 s C_Timer ticker runs only while a countdown is running. Off: no
-- events, no ticker, and no frame until it is first turned on.
-- Full controls (brief: Full control standard): text size, outline, shadow, coloring mode
-- (Custom / Class / Faction / Time Left) with its swatch, text X / Y offsets, background color and
-- opacity, border size, color and Ellesmere border style (EllesmereUI.GetBorderTextureDropdown /
-- ApplyBorderStyle, public, guarded), overall opacity, visibility, Unlock Mode move, eye, Reset.
-- Plugin rules: no Ellesmere function is hooked or replaced. The default spot reads the public
-- player frame EllesmereUIUnitFrames_Player (Blizzard's PlayerFrame without Ellesmere).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local P={}
NS.PvpTimer=P
local FORMATS={mss='4:32',short='5m / 32s',seconds='272'}
local FORMAT_ORDER={'mss','short','seconds'}
local VISIBILITY={always='Always',combat='In Combat',noCombat='Out Of Combat'}
local VISIBILITY_ORDER={'always','combat','noCombat'}
local OUTLINES={['']='None',OUTLINE='Outline',THICKOUTLINE='Thick Outline'}
local OUTLINE_ORDER={'','OUTLINE','THICKOUTLINE'}
-- The dropdown never uses '' as a key (Ellesmere's widget can drop it): 'NONE' stands for no outline.
local OUTLINE_MENU={NONE='None',OUTLINE='Outline',THICKOUTLINE='Thick Outline'}
local OUTLINE_MENU_ORDER={'NONE','OUTLINE','THICKOUTLINE'}
local COLORING={custom='Custom',class='Class',faction='Faction',timeLeft='Time Left'}
local COLORING_ORDER={'custom','class','faction','timeLeft'}
local DEFAULTS={enabled=false,format='mss',flagged=false,label=false,visibility='always',fontSize=14,outline='OUTLINE',
    shadow=true,colorMode='custom',textX=0,textY=0,opacity=1,bgOpacity=0,borderSize=0,borderStyle='solid'}
local LIMITS={fontSize={8,32},textX={-50,50},textY={-50,50},opacity={.1,1},bgOpacity={0,1},borderSize={0,4}}
local POINTS={TOPLEFT=true,TOP=true,TOPRIGHT=true,LEFT=true,CENTER=true,RIGHT=true,BOTTOMLEFT=true,BOTTOM=true,BOTTOMRIGHT=true}
P.FORMATS,P.DEFAULTS,P.COLORING=FORMATS,DEFAULTS,COLORING
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b=pcall(fn,...)
    if ok then return a,b end
end
local function Colour(c) return type(c)=='table' and Number(c[1]) and Number(c[2]) and Number(c[3]) and c or nil end
local function ValidPosition(p)
    return type(p)=='table' and type(p.point)=='string' and POINTS[p.point] and type(p.relPoint)=='string' and POINTS[p.relPoint]
        and Number(p.x) and Number(p.y)
end
function NS.EllesmerePvpTimerSettings()
    FHKEllesmereDB=FHKEllesmereDB or {}
    local s=FHKEllesmereDB.pvpTimer
    if type(s)~='table' then s={};FHKEllesmereDB.pvpTimer=s end
    for k,v in pairs(DEFAULTS) do
        local x=s[k]
        if type(v)=='boolean' then if type(x)~='boolean' then s[k]=v end
        elseif LIMITS[k] then if not Number(x) or x<LIMITS[k][1] or x>LIMITS[k][2] then s[k]=v end
        elseif k=='format' then if not FORMATS[x] then s[k]=v end
        elseif k=='visibility' then if not VISIBILITY[x] then s[k]=v end
        elseif k=='outline' then if not OUTLINES[x] then s[k]=v end
        elseif k=='colorMode' then if not COLORING[x] then s[k]=v end
        elseif k=='borderStyle' then if type(x)~='string' or x=='' then s[k]=v end end
    end
    for _,k in ipairs({'color','bgColor','borderColor'}) do if s[k]~=nil and not Colour(s[k]) then s[k]=nil end end
    if s.position~=nil and not ValidPosition(s.position) then s.position=nil end
    return s
end
-- Custom text color: the player's own, else our palette's caution token (WoW gold).
local function CustomColor(s)
    local c=Colour(s and s.color) or Colour(NS.Colours and NS.Colours.caution) or {1,.82,0}
    return c[1],c[2],c[3]
end
local function PlainColor(c) c=Colour(c) or {0,0,0};return c[1],c[2],c[3] end
local function RGB(t)
    if type(t)=='table' and Number(t.r) and Number(t.g) and Number(t.b) then return t.r,t.g,t.b end
end
-- The text color for the coloring mode. Class: Ellesmere's class color (custom colors and its
-- darken setting included), else WoW's. Faction: WoW's Horde red / Alliance blue. Time Left: the
-- caution token, then the danger token in the last minute. Unreadable: the custom color.
function P.TextColor(s,sec)
    s=s or NS.EllesmerePvpTimerSettings()
    local mode=s.colorMode
    if mode=='class' then
        local _,class=Read(_G.UnitClass,'player')
        if Plain(class) and type(class)=='string' then
            local r,g,b=RGB(Read(EUI.GetClassColor,class))
            if not r then local c=rawget(_G,'RAID_CLASS_COLORS');r,g,b=RGB(type(c)=='table' and c[class]) end
            if r then return r,g,b end
        end
    elseif mode=='faction' then
        local faction=Read(_G.UnitFactionGroup,'player')
        if faction=='Horde' then return .90,.05,.07 elseif faction=='Alliance' then return .29,.33,.91 end
    elseif mode=='timeLeft' and Number(sec) then
        local c=sec<=60 and NS.Colours and NS.Colours.danger or NS.Colours and NS.Colours.caution
        if Colour(c) then return c[1],c[2],c[3] end
    end
    return CustomColor(s)
end

-- Seconds left as text. mss: 4:32. short: 5m above a minute (rounded up), then 32s. seconds: 272.
function P.Format(sec,mode)
    if not Number(sec) then return '' end
    sec=math.max(0,math.ceil(sec-.001))
    if mode=='seconds' then return tostring(sec) end
    if mode=='short' then
        if sec>=60 then return math.ceil(sec/60)..'m' end
        return sec..'s'
    end
    return string.format('%d:%02d',math.floor(sec/60),sec%60)
end
-- What the game says now: 'timer', seconds left; 'flagged' (on without a countdown: /pvp, a
-- PvP zone, free-for-all); or nil. Unreadable or secret values give nil, so the element hides.
function P.State()
    local running=Read(_G.IsPVPTimerRunning)
    if not Plain(running) then return nil end
    if running==true then
        local ms=Read(_G.GetPVPTimer)
        if Number(ms) and ms>0 then return 'timer',ms/1000 end
        return nil
    end
    for _,fn in ipairs({_G.UnitIsPVP,_G.UnitIsPVPFreeForAll}) do
        local v=Read(fn,'player')
        if not Plain(v) then return nil end
        if v==true then return 'flagged' end
    end
    return nil
end
-- The text for a state; nil hides the element.
function P.Text(kind,sec,s)
    s=s or NS.EllesmerePvpTimerSettings()
    local prefix=s.label and 'PvP ' or ''
    if kind=='timer' then return prefix..P.Format(sec,s.format) end
    if kind=='flagged' and s.flagged then return prefix..'Flagged' end
    return nil
end

-- Border Size, color and style: Ellesmere's own border styles through its public calls when
-- present, else the plain pixel border. 0 hides it.
local function Border(border,px,r,g,b,style)
    local f=NS.EUIField(border,'_frame')
    if not f then return end
    if px<=0 then f:Hide();return end
    f:Show()
    if type(EUI.ApplyBorderStyle)=='function' and pcall(EUI.ApplyBorderStyle,f,px,r,g,b,1,style) then return end
    local PP=EUI.PP
    if PP and type(PP.SetBorderSize)=='function' then pcall(PP.SetBorderSize,f,px) end
    if border.SetColor then pcall(border.SetColor,border,r,g,b,1) end
end
P.Border=Border
-- Ellesmere's border style list (Solid, its textures, shared media), or nil when not offered.
local function BorderStyles()
    if type(EUI.GetBorderTextureDropdown)~='function' then return nil end
    local values,order=Read(EUI.GetBorderTextureDropdown)
    if type(values)=='table' and type(order)=='table' and #order>0 then return values,order end
end
P.BorderStyles=BorderStyles

local frame,driver,ticker
local endAt,kind=nil,nil
local previewing=false
local function Now() return Read(_G.GetTime) or 0 end
local function InCombat()
    return Read(_G.InCombatLockdown)==true or Read(_G.UnitAffectingCombat,'player')==true
end
local function Visible(s)
    if s.visibility=='combat' then return InCombat() end
    if s.visibility=='noCombat' then return not InCombat() end
    return true
end
local function Shown(f) return type(f)=='table' and type(f.IsShown)=='function' and Read(f.IsShown,f)==true end
-- Default spot: just above the right end of Ellesmere's player frame, else Blizzard's, else the
-- screen. A spot moved in Unlock Mode wins.
local function Position()
    if not frame then return end
    local p=NS.EllesmerePvpTimerSettings().position
    frame:ClearAllPoints()
    if ValidPosition(p) then frame:SetPoint(p.point,UIParent,p.relPoint,p.x,p.y);return end
    local host=rawget(_G,'EllesmereUIUnitFrames_Player')
    if not Shown(host) then host=Shown(rawget(_G,'PlayerFrame')) and rawget(_G,'PlayerFrame') or nil end
    if host then frame:SetPoint('BOTTOMRIGHT',host,'TOPRIGHT',0,4)
    else frame:SetPoint('CENTER',UIParent,'CENTER',-240,-140) end
end
P.Position=Position
-- One painter for the live element and the options header sample (F4.RF-BF7, RF-FEAT-08): font, shadow, text offset,
-- size, background, border and opacity on any frame built like the element (bg, text, border).
local function Style(f,s)
    local path=Read(EUI.GetFontPath,'unitFrames')
    local fs=f.text
    fs:SetFont(type(path)=='string' and path or 'Fonts\\FRIZQT__.TTF',s.fontSize,s.outline)
    if s.shadow then fs:SetShadowColor(0,0,0,1);fs:SetShadowOffset(1,-1) else fs:SetShadowOffset(0,0) end
    fs:ClearAllPoints();fs:SetPoint('CENTER',f,'CENTER',s.textX,s.textY)
    -- Width from the widest text this format and label can show, so the box never jumps.
    local sample=(s.label and 'PvP ' or '')..(s.flagged and 'Flagged' or (s.format=='seconds' and '300' or '0:00'))
    fs:SetText(sample)
    local w=Read(fs.GetStringWidth,fs)
    if not Number(w) or w<=0 then w=s.fontSize*#sample*.6 end
    f:SetSize(math.floor(w+10.5),s.fontSize+8)
    local br,bg,bb=PlainColor(s.bgColor)
    f.bg:SetColorTexture(br,bg,bb,s.bgOpacity)
    f.bg:SetShown(s.bgOpacity>0)
    local r,g,b=PlainColor(s.borderColor)
    Border(f.border,s.borderSize,r,g,b,s.borderStyle)
    f:SetAlpha(s.opacity)
end
local function Layout()
    if not frame then return end
    Style(frame,NS.EllesmerePvpTimerSettings())
    Position()
end
P.Layout=Layout
local function Build()
    if frame then return end
    frame=CreateFrame('Frame','FHKEllesmerePvpTimer',UIParent)
    frame:SetFrameStrata('MEDIUM')
    frame:EnableMouse(false)
    frame.bg=frame:CreateTexture(nil,'BACKGROUND')
    frame.bg:SetAllPoints(frame)
    frame.text=frame:CreateFontString(nil,'OVERLAY')
    -- Ellesmere's pixel border, hidden at 0 (the default).
    frame.border=EUI.MakeBorder and Read(EUI.MakeBorder,frame,0,0,0,1) or nil
    frame:Hide()
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmerePvpTimer',label='PvP Flag Timer',group='Unit Frames',order=645,noResize=true,
            getFrame=function() return frame end,getSize=function() return frame:GetWidth(),frame:GetHeight() end,
            isHidden=function() return not NS.EllesmerePvpTimerSettings().enabled end,
            savePos=function(_,point,relPoint,x,y)
                local p={point=point,relPoint=relPoint,x=x,y=y}
                if ValidPosition(p) then NS.EllesmerePvpTimerSettings().position=p;Position() end
            end,
            loadPos=function() return NS.EllesmerePvpTimerSettings().position end,
            clearPos=function() NS.EllesmerePvpTimerSettings().position=nil;Position() end,applyPos=Position})},'ForeverRefinements')
    end
    Layout()
end
P.Frame=function() return frame end
local function StopTicker() if ticker then ticker:Cancel();ticker=nil end end
P.Ticking=function() return ticker~=nil end
local Evaluate
-- Paints from the cached end time; no API call per tick (Time Left coloring reads only the clock).
local function Paint()
    if not frame then return end
    local s=NS.EllesmerePvpTimerSettings()
    local text,left
    if previewing then left=272;text=P.Text('timer',left,s) or ''
    elseif s.enabled and Visible(s) then
        if kind=='timer' then
            left=(endAt or 0)-Now()
            -- The flag ran out between events: ask the game again.
            if left<=0 then return Evaluate() end
            text=P.Text('timer',left,s)
        else text=P.Text(kind,nil,s) end
    end
    if text then
        frame.text:SetText(text)
        local r,g,b=P.TextColor(s,left)
        frame.text:SetTextColor(r,g,b,1)
        frame:Show()
    else frame:Hide() end
end
P.Paint=Paint
-- Reads the game's state, then starts or stops the 1 s ticker.
Evaluate=function()
    local s=NS.EllesmerePvpTimerSettings()
    local sec
    if s.enabled then kind,sec=P.State() else kind=nil end
    if kind=='timer' then
        endAt=Now()+sec
        if not ticker and C_Timer and C_Timer.NewTicker then ticker=C_Timer.NewTicker(1,Paint) end
    else
        endAt=nil;StopTicker()
    end
    -- Built once it is on, so Unlock Mode can place it before the first flag.
    if s.enabled and not frame then Build() end
    Paint()
end
P.Evaluate=Evaluate
-- The eye's preview (sample 4:32) stays until the eye, the toggle or the options panel ends it.
function P.ShowPreview()
    previewing=true
    Build();Layout();Paint()
    return true
end
function P.HidePreview()
    if not previewing then return end
    previewing=false;Paint()
end
function P.Previewing() return previewing end
-- Live page preview (brief: next round): the timer as configured, sample 4:32, on the header. Returns the height and
-- a repaint the header calls on every refresh (F4.RF-BF7, RF-FEAT-08, P5 / N1): one sample frame, painted by Style
-- as the element is; the repaint returns the new height.
function NS.BuildEllesmerePvpTimerPreview(parent,width)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    local f=CreateFrame('Frame',nil,parent)
    f.bg=f:CreateTexture(nil,'BACKGROUND')
    f.bg:SetAllPoints(f)
    f.text=f:CreateFontString(nil,'OVERLAY')
    f.border=EUI.MakeBorder and Read(EUI.MakeBorder,f,0,0,0,1) or nil
    local function Repaint()
        local s=NS.EllesmerePvpTimerSettings()
        Style(f,s)
        f.text:SetText(P.Text('timer',272,s) or '');f.text:SetTextColor(P.TextColor(s,272))
        f:ClearAllPoints();f:SetPoint('CENTER',parent,'TOP',0,-(s.fontSize+16)/2)
        return s.fontSize+16
    end
    return Repaint(),Repaint
end
local UNIT_EVENTS={'PVP_TIMER_UPDATE','PLAYER_FLAGS_CHANGED','UNIT_FACTION'}
function NS.SyncEllesmerePvpTimer()
    local s=NS.EllesmerePvpTimerSettings()
    driver=driver or CreateFrame('Frame')
    driver:UnregisterAllEvents()
    if s.enabled then
        for _,e in ipairs(UNIT_EVENTS) do
            if driver.RegisterUnitEvent then driver:RegisterUnitEvent(e,'player') else driver:RegisterEvent(e) end
        end
        driver:RegisterEvent('PLAYER_PVP_FLAG_CHANGED')
        driver:RegisterEvent('PLAYER_ENTERING_WORLD')
        if s.visibility~='always' then
            driver:RegisterEvent('PLAYER_REGEN_DISABLED');driver:RegisterEvent('PLAYER_REGEN_ENABLED')
        end
        driver:SetScript('OnEvent',function(_,event)
            if event=='PLAYER_REGEN_DISABLED' or event=='PLAYER_REGEN_ENABLED' then Paint() else Evaluate() end
        end)
        if frame then Layout() end
    else
        driver:SetScript('OnEvent',nil)
        previewing=false
    end
    Evaluate()
end

-- Ellesmere's row patterns (brief: "Ellesmere row patterns to copy"): sliders carry the color they
-- affect, the text has a coloring-mode dropdown with its swatch and a text cog, and the text
-- offsets live in the move popup.
function NS.AddEllesmerePvpTimerOptions(Row)
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='PvP Flag Timer'},{type='label',text='PvP Timer Format'})
        Row({type='label',text='PvP Text Coloring'},{type='label',text='PvP Text Size'})
        Row({type='label',text='Show When Flagged'},{type='label',text='PvP Label'})
        Row({type='label',text='PvP Timer Background'},{type='label',text='PvP Timer Border'})
        Row({type='label',text='PvP Timer Visibility'},{type='label',text='PvP Timer Opacity'})
        Row({type='label',text='Reset PvP Timer'},{type='label',text=''})
        return
    end
    -- Live view (bug A1): every get and set reads the table the active profile holds now, so a
    -- profile switch or reset after the page was built never writes to an old table.
    -- The kit's live view (Bootstrap); a plain one where the kit is not loaded (test worlds).
    local s=NS.EllesmereLiveSettings and NS.EllesmereLiveSettings(NS.EllesmerePvpTimerSettings)
        or setmetatable({},{__index=function(_,k) return NS.EllesmerePvpTimerSettings()[k] end,__newindex=function(_,k,v) NS.EllesmerePvpTimerSettings()[k]=v end})
    local function Off() return not s.enabled end
    local WHY='PvP Flag Timer'
    local function Set(k,v) s[k]=v;NS.EllesmerePvpTimerSettings();NS.SyncEllesmerePvpTimer() end
    local function Restyle() if frame then Layout() end;Paint() end
    local function Swatch(key,tip,get,disabled)
        return {tooltip=tip,hasAlpha=false,disabled=disabled or Off,disabledTooltip=WHY,
            getValue=function() local r,g,b=get(s[key]);return r,g,b,1 end,
            setValue=function(r,g,b) if Number(r) and Number(g) and Number(b) then s[key]={r,g,b};Restyle() end end}
    end
    local function Percent(text,key,min,tip,swatch)
        local row={type='slider',text=text,min=min,max=100,step=5,disabled=Off,disabledTooltip=WHY,tooltip=tip,
            getValue=function() return math.floor(s[key]*100+.5) end,
            setValue=function(v) if Number(v) then Set(key,v/100) end end}
        if swatch then row.swatches={swatch} end
        return row
    end
    local main={type='toggle',text='PvP Flag Timer',
        tooltip="The time left on your PvP flag, as a small text near your player frame. Ellesmere's Faction Indicator shows that you are flagged; this adds the countdown. Move it in Unlock Mode: PvP Flag Timer.",
        getValue=function() return s.enabled end,setValue=function(v) Set('enabled',v) end}
    main.preview={tip='Preview the PvP timer',show=P.ShowPreview,hide=P.HidePreview,disabled=Off,disabledTooltip=WHY}
    Row(main,{type='dropdown',text='PvP Timer Format',values=FORMATS,order=FORMAT_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='4:32: minutes and seconds. 5m / 32s: whole minutes, then seconds in the last minute. 272: seconds only.',
        getValue=function() return s.format end,setValue=function(v) Set('format',v) end})
    -- Coloring mode + Custom swatch + text cog; the text offsets in the move popup.
    local coloring={type='dropdown',text='PvP Text Coloring',values=COLORING,order=COLORING_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='Custom: the swatch color. Class: your class color. Faction: Horde red or Alliance blue. Time Left: gold, then red in the last minute.',
        getValue=function() return s.colorMode end,setValue=function(v) Set('colorMode',v) end}
    coloring.swatches={Swatch('color','PvP Text Custom Color',function() return CustomColor(s) end,
        function() return Off() or s.colorMode~='custom' end)}
    coloring.cog={title='PvP Timer Text',disabled=Off,disabledTooltip=WHY,rows={
        {type='dropdown',label='Outline',values=OUTLINE_MENU,order=OUTLINE_MENU_ORDER,tooltip='Outline around the timer text.',get=function() return (s.outline==nil or s.outline=='') and 'NONE' or s.outline end,set=function(v) Set('outline',v=='NONE' and '' or v) end},
        {type='toggle',label='Text Shadow',tooltip='A drop shadow behind the timer text.',get=function() return s.shadow end,set=function(v) Set('shadow',v) end}}}
    coloring.move={title='PvP Timer Text Position',disabled=Off,disabledTooltip=WHY,rows={
        {type='slider',label='Text X Offset',min=-50,max=50,step=1,tooltip='Moves the text left or right inside the timer box, in pixels.',get=function() return s.textX end,set=function(v) Set('textX',v) end},
        {type='slider',label='Text Y Offset',min=-50,max=50,step=1,tooltip='Moves the text up or down inside the timer box, in pixels.',get=function() return s.textY end,set=function(v) Set('textY',v) end}}}
    Row(coloring,{type='slider',text='PvP Text Size',min=8,max=32,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='Font size of the timer text, in points.',
        getValue=function() return s.fontSize end,setValue=function(v) Set('fontSize',v) end})
    Row({type='toggle',text='Show When Flagged',disabled=Off,disabledTooltip=WHY,
        tooltip='Also shows Flagged while you are flagged with no countdown: PvP turned on by hand, a PvP zone or free-for-all. Off: the text shows only while the countdown runs.',
        getValue=function() return s.flagged end,setValue=function(v) Set('flagged',v) end},
        {type='toggle',text='PvP Label',disabled=Off,disabledTooltip=WHY,
        tooltip='Puts PvP before the time (PvP 4:32).',
        getValue=function() return s.label end,setValue=function(v) Set('label',v) end})
    -- Background: swatch + opacity. Border: swatch + thickness (0 = none) + style cog.
    local border={type='slider',text='PvP Timer Border',min=0,max=4,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='Border thickness in pixels; 0 hides the border. The swatch sets its color, the cog its Ellesmere border style.',
        getValue=function() return s.borderSize end,setValue=function(v) Set('borderSize',v) end}
    border.swatches={Swatch('borderColor','PvP Timer Border Color',PlainColor)}
    local styles,styleOrder=BorderStyles()
    if styles then
        border.cog={title='PvP Timer Border',disabled=function() return Off() or s.borderSize<=0 end,
            disabledTooltip=function() return Off() and WHY or 'This option requires PvP Timer Border above 0' end,rows={
            {type='dropdown',label='Border Style',values=styles,order=styleOrder,tooltip='The border texture, from Ellesmere\'s border styles.',get=function() return s.borderStyle end,
                set=function(v) Set('borderStyle',v) end}}}
    end
    Row(Percent('PvP Timer Background','bgOpacity',0,'Opacity of the box behind the text; 0 hides it. The swatch sets its color.',
        Swatch('bgColor','PvP Timer Background Color',PlainColor)),border)
    Row({type='dropdown',text='PvP Timer Visibility',values=VISIBILITY,order=VISIBILITY_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='When the timer may show: always, only in combat or only out of combat.',
        getValue=function() return s.visibility end,setValue=function(v) Set('visibility',v) end},
        Percent('PvP Timer Opacity','opacity',10,'Opacity of the whole timer: text, background and border.'))
    -- AGENTS P4 (F4.R360-RESETS): the switches (PvP Flag Timer, Show When Flagged, PvP Label) and the Unlock Mode
    -- position stay.
    local KEEP={'enabled','flagged','label','position'}
    local keeps={'PvP Flag Timer','Show When Flagged','PvP Label'}
    local function Reset()
        local live=NS.EllesmerePvpTimerSettings()
        local kept={}
        for _,k in ipairs(KEEP) do kept[k]=live[k] end
        for k in pairs(live) do live[k]=nil end
        for k,v in pairs(kept) do live[k]=v end
        NS.EllesmerePvpTimerSettings();NS.SyncEllesmerePvpTimer()
    end
    local tip='Restores the PvP Flag Timer look, format and colors. PvP Flag Timer, Show When Flagged, PvP Label and the position stay as they are.'
    Row(NS.EllesmereSectionReset and NS.EllesmereSectionReset('PvP Timer',Reset,tip,keeps)
        or {type='button',text='Reset PvP Timer',tooltip=tip,onClick=Reset,resetKeeps=keeps},
        {type='label',text=''})
end
local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmerePvpTimer() end)
