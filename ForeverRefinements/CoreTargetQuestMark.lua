if EUI_CLIENT_BLOCKED then return end
-- Target Quest Mark (core: every class; G-NEW-10, scopes/G-NEW-10-target-quest-mark.md revision 1,
-- ROADMAP F4.G10). Unit Frames > Frame Cues > TARGET QUEST MARK, Off by default.
-- A "!" (and, by choice, the objective progress "2/6") on Ellesmere's target frame while your target is
-- a mob you still need for a quest. Styles: Off / Quest Marker / Quest Marker and Count / Count Only
-- (player decision 2026-10-10). Count Only shows the glyph when the game gives no readable count, so a
-- quest mob is never left unmarked (implementer decision, CHANGELOG).
-- Detection is ours, for "target" only, and fails closed: a missing, erroring, secret or unreadable value
-- means no mark (never a guess).
--   Route 2 (default, T.route='tooltip'): one C_TooltipInfo.GetUnit("target") read per check. Open when a
--   QuestObjective line (Enum.TooltipDataLineType 8) with completed == false follows a QuestTitle line (17)
--   whose readable quest id C_QuestLog.IsOnQuest confirms. Built from the documented data shape
--   (TooltipInfoDocumentation.lua:1181-1196, TooltipInfoSharedDocumentation.lua:42, :51); the line fields
--   are undocumented, so each is secret-checked. An unreadable quest id gives no mark, unlike Ellesmere's
--   plate scan, which fails open (QMR-14).
--   Route 1 (code switch T.route='questBoss', only on probe P9-2 evidence): UnitIsQuestBoss("target"); the
--   count still comes from the tooltip read when it is readable.
-- Open world only, like Ellesmere's plate mark, unless Ellesmere's nameplate "Show In Instances"
-- (classificationShowInInstances, default false) is on: the one Nameplates setting read, through the
-- public EllesmereUI.GetActiveProfileData, its default when the profile or module is absent (TQR-1).
-- Tier A only: our own frame, parented to the named global EllesmereUIUnitFrames_Target (looked up lazily:
-- on enable, on PLAYER_ENTERING_WORLD and before each check) and built out of combat through the kit's
-- combat queue. It never takes the mouse (TQR-2) and never touches the secure frame's size, place,
-- attributes or visibility; in combat only our own font strings are shown, hidden and painted.
-- Off: no event, no driver job, no frame. On: PLAYER_TARGET_CHANGED and PLAYER_ENTERING_WORLD;
-- QUEST_LOG_UPDATE only while a target exists, at most one check per 0.5 s (one kit driver job while a
-- check waits). The dev kit reads NS.TargetQuestMarkState().
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local T={}
NS.TargetQuestMark=T
T.route='tooltip' -- code switch: 'tooltip' (route 2) or 'questBoss' (route 1, after probe P9-2)
local KEY='targetQuestMarker'
local TOKEN='targetQuest'
local HOST='EllesmereUIUnitFrames_Target'
local STYLES={off='Off',marker='Quest Marker',markerCount='Quest Marker and Count',count='Count Only'}
local STYLE_ORDER={'off','marker','markerCount','count'}
local ANCHORS={TOPRIGHT='Top Right',TOPLEFT='Top Left',RIGHT='Right',LEFT='Left'}
local ANCHOR_ORDER={'TOPRIGHT','TOPLEFT','RIGHT','LEFT'}
-- Glyph point, the target frame's point, the outward nudge, the side the count goes on.
local PLACE={TOPRIGHT={'BOTTOMLEFT','TOPRIGHT',2,'right'},TOPLEFT={'BOTTOMRIGHT','TOPLEFT',-2,'left'},
    RIGHT={'LEFT','RIGHT',4,'right'},LEFT={'RIGHT','LEFT',-4,'left'}}
local DEFAULTS={style='off',size=20,anchor='TOPRIGHT',x=0,y=0,opacity=1}
local SIZE_MIN,SIZE_MAX,OFF_MIN,OFF_MAX=8,40,-50,50
local MAX_LINES=40      -- tooltip lines read at most
local DEBOUNCE=.5       -- QUEST_LOG_UPDATE: at most one check per 0.5 s
local SAMPLE_COUNT='2/6'
local FONT='Fonts\\FRIZQT__.TTF'
local INSTANCE_TYPES={party=true,raid=true,pvp=true,arena=true}
local HOST_TIP="This option requires Ellesmere's target frame."
local WHY='Target Quest Mark'
local LT=type(Enum)=='table' and type(Enum.TooltipDataLineType)=='table' and Enum.TooltipDataLineType or nil
local LINE_OBJECTIVE=LT and NS.SafeNumber(LT.QuestObjective) or 8
local LINE_TITLE=LT and NS.SafeNumber(LT.QuestTitle) or 17
T.STYLES,T.ANCHORS,T.DEFAULTS=STYLES,ANCHORS,DEFAULTS

-- Settings: the profile key targetQuestMarker (Profiles.lua PROFILE_KEYS). Missing reads as the defaults
-- and nothing is written until a setter runs.
local function Range(t,k,lo,hi,whole)
    local v=rawget(t,k)
    if v~=nil and (NS.IsSecret(v) or type(v)~='number' or v~=v or v<lo or v>hi or (whole and v%1~=0)) then t[k]=nil end
end
local function Validate(t)
    local v=rawget(t,'style');if v~=nil and not STYLES[v] then t.style=nil end
    v=rawget(t,'anchor');if v~=nil and not ANCHORS[v] then t.anchor=nil end
    Range(t,'size',SIZE_MIN,SIZE_MAX,true);Range(t,'x',OFF_MIN,OFF_MAX,true);Range(t,'y',OFF_MIN,OFF_MAX,true)
    Range(t,'opacity',0,1,false)
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[KEY])~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS,Validate)
end
T.Settings=Settings
-- The mark color: the saved swatch (hunterColors, per profile), else the Bootstrap token.
local shipped
do
    local c=NS.Colours and NS.Colours[TOKEN]
    shipped=type(c)=='table' and {c[1],c[2],c[3]} or {1,.82,0}
end
local function Token()
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKEN]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return shipped
end
T.Token=Token
-- Ellesmere's target frame, read live (spawned late, and only with its own target frame in use).
local function Host()
    local f=rawget(_G,HOST)
    if type(f)=='table' and type(f.GetFrameLevel)=='function' then return f end
    return nil
end
T.Host=Host

-- RP-05 (readiness F1-B6 PERF): each font string remembers what was last set on it (font, text, color,
-- anchor), so a check that changes nothing sets nothing; a setter or a new font string applies in full.
local function SetFontOnce(fs,path,size,flags)
    if fs.tqmPath==path and fs.tqmSize==size and fs.tqmFlags==flags then return end
    fs.tqmPath,fs.tqmSize,fs.tqmFlags=path,size,flags
    fs:SetFont(path,size,flags)
end
local function SetTextOnce(fs,text,r,g,b,a)
    if fs.tqmText~=text then fs.tqmText=text;fs:SetText(text) end
    if fs.tqmR~=r or fs.tqmG~=g or fs.tqmB~=b or fs.tqmA~=a then fs.tqmR,fs.tqmG,fs.tqmB,fs.tqmA=r,g,b,a;fs:SetTextColor(r,g,b,a) end
end
local function AnchorOnce(fs,p,rel,rp,x,y)
    if fs.tqmP==p and fs.tqmRel==rel and fs.tqmRp==rp and fs.tqmX==x and fs.tqmY==y then return end
    fs.tqmP,fs.tqmRel,fs.tqmRp,fs.tqmX,fs.tqmY=p,rel,rp,x,y
    fs:ClearAllPoints();fs:SetPoint(p,rel,rp,x,y)
end
T.SetFontOnce=SetFontOnce
-- The one style function for the live mark and the header sample (N4). countText nil: no count.
function T.Style(glyph,count,host,s,show,countText)
    if type(glyph)~='table' then return end
    s=s or Settings()
    local style=s.style
    if not show or style=='off' or type(host)~='table' then
        glyph:Hide();if count then count:Hide() end
        return
    end
    local wantCount=countText~=nil and count~=nil and (style=='markerCount' or style=='count')
    local wantGlyph=style~='count' or not wantCount
    local size,a=s.size,s.opacity
    local c=Token()
    local P=PLACE[s.anchor] or PLACE.TOPRIGHT
    local path=NS.SafeRead(EUI.GetFontPath,'unitFrames')
    path=type(path)=='string' and path or FONT
    if wantGlyph then
        SetFontOnce(glyph,path,size,size>=16 and 'THICKOUTLINE' or 'OUTLINE')
        SetTextOnce(glyph,'!',c[1],c[2],c[3],a)
        AnchorOnce(glyph,P[1],host,P[2],P[3]+s.x,s.y);glyph:Show()
    else glyph:Hide() end
    if count then
        if wantCount then
            SetFontOnce(count,path,math.max(8,math.floor(size*.6+.5)),'OUTLINE')
            SetTextOnce(count,countText,c[1],c[2],c[3],a)
            if not wantGlyph then AnchorOnce(count,P[1],host,P[2],P[3]+s.x,s.y)
            elseif P[4]=='right' then AnchorOnce(count,'LEFT',glyph,'RIGHT',1,0)
            else AnchorOnce(count,'RIGHT',glyph,'LEFT',-1,0) end
            count:Show()
        else count:Hide() end
    end
end

-- Open world, or Ellesmere's nameplate Show In Instances. An unreadable instance state: no mark.
local function ShowInInstances()
    local data=NS.SafeRead(EUI.GetActiveProfileData)
    local addons=type(data)=='table' and data.addons
    local np=type(addons)=='table' and addons.EllesmereUINameplates
    return type(np)=='table' and np.classificationShowInInstances==true
end
local function InstanceAllowed()
    local inside,kind=NS.SafeRead(_G.IsInInstance)
    if inside==nil then return false end
    if inside~=true then return true end
    if type(kind)=='string' and not INSTANCE_TYPES[kind] then return true end
    return ShowInInstances()
end
-- Route 2: verdict ('open', 'none', 'unknown'), reason, fulfilled, required.
local function Scan()
    local C=_G.C_TooltipInfo
    local api=type(C)=='table' and C.GetUnit or nil
    if type(api)~='function' then return 'unknown','noApi' end
    local data=NS.SafeRead(api,'target')
    if type(data)~='table' then return 'unknown','noData' end
    local lines=data.lines
    if NS.IsSecret(lines) or type(lines)~='table' then return 'unknown','noLines' end
    local Q=_G.C_QuestLog
    local isOn=type(Q)=='table' and Q.IsOnQuest or nil
    local mine,secret,noId,done=false,false,false,false
    for i=1,MAX_LINES do
        local ln=lines[i]
        if ln==nil then break end
        if type(ln)=='table' and not NS.IsSecret(ln) then
            local kind=NS.SafeNumber(ln.type)
            if kind==nil and ln.type~=nil then secret=true end
            if kind==LINE_TITLE then
                local id=NS.SafeNumber(ln.id)
                if id==nil then noId=true;mine=false
                else mine=NS.SafeTrue(isOn,id) end
            elseif kind==LINE_OBJECTIVE and mine then
                local c=ln.completed
                if NS.IsSecret(c) or type(c)~='boolean' then secret=true
                elseif c==false then return 'open','open',NS.SafeNumber(ln.numFulfilled),NS.SafeNumber(ln.numRequired)
                else done=true end
            end
        end
    end
    if secret then return 'unknown','secret' end
    if noId then return 'none','questIdUnknown' end
    if done then return 'none','complete' end
    return 'none','notQuest'
end
T.Scan=Scan
local function Detect(s)
    if T.route~='questBoss' then return Scan() end
    local fn=_G.UnitIsQuestBoss
    if type(fn)~='function' then return 'unknown','noApi' end
    local v=NS.SafeRead(fn,'target')
    if v==nil then return 'unknown','questBossUnknown' end
    if v~=true then return 'none','notQuestBoss' end
    if s.style=='markerCount' or s.style=='count' then
        local verdict,_,f,r=Scan()
        if verdict=='open' then return 'open','questBoss',f,r end
    end
    return 'open','questBoss'
end

-- Live state (read by the dev kit through NS.TargetQuestMarkState).
local S={verdict='none',reason='off',ful=nil,req=nil,checks=0,retried=false,questLog=false}
local frame,glyph,count
local function CountText()
    local f,r=S.ful,S.req
    if f and r and r>1 and f>=0 and f<=r and f%1==0 and r%1==0 then return f..'/'..r end
    return nil
end
local function Paint()
    if not glyph then return end
    T.Style(glyph,count,frame,Settings(),S.verdict=='open',CountText())
end
T.Paint=Paint
-- Our frame on Ellesmere's target frame: made, parented and anchored out of combat only (the combat queue).
local function Build()
    local host=Host()
    if not host or Settings().style=='off' then return end
    if not frame then
        frame=CreateFrame('Frame',nil,host)
        frame:EnableMouse(false)
        frame:SetAllPoints(host)
        if frame.SetFrameLevel then frame:SetFrameLevel(host:GetFrameLevel()+10) end
        glyph=frame:CreateFontString(nil,'OVERLAY')
        count=frame:CreateFontString(nil,'OVERLAY')
        glyph:Hide();count:Hide()
    elseif frame:GetParent()~=host then
        frame:SetParent(host);frame:ClearAllPoints();frame:SetAllPoints(host)
    end
    Paint()
end
local function QueueBuild() NS.AfterCombat('tqm.build',Build) end
local function RepaintPreview() if NS.RepaintEllesmereFramePreview then NS.RepaintEllesmereFramePreview() end end
local Check
local function Deferred() NS.Driver('tqm.check',nil);Check() end
local function Arm() if not NS.DriverHas('tqm.check') then NS.Driver('tqm.check',Deferred,DEBOUNCE) end end
Check=function()
    local s=Settings()
    S.checks=S.checks+1
    S.ful,S.req=nil,nil
    if s.style=='off' then S.verdict,S.reason='none','off'
    elseif not NS.SafeTrue(_G.UnitExists,'target') then S.verdict,S.reason='none','noTarget'
    elseif not InstanceAllowed() then S.verdict,S.reason='none','instance'
    else
        local verdict,reason,f,r=Detect(s)
        S.verdict,S.reason,S.ful,S.req=verdict,reason,f,r
        -- GetUnit may return nothing right after a target change: one retry on the next debounced tick.
        if reason=='noData' and not S.retried then S.retried=true;Arm() end
    end
    if not frame and s.style~='off' and Host() then QueueBuild() end
    Paint()
end
T.Check=Check
local function OnQuestLog() Arm() end
local function OnTarget()
    S.retried=false
    NS.Driver('tqm.check',nil)
    if NS.SafeTrue(_G.UnitExists,'target') then
        NS.On('QUEST_LOG_UPDATE','tqm',OnQuestLog);S.questLog=true
    else
        NS.Off('QUEST_LOG_UPDATE','tqm');S.questLog=false
    end
    Check()
end
local function OnWorld() QueueBuild();OnTarget() end
function NS.SyncEllesmereTargetQuestMark()
    local s=Settings()
    if s.style~='off' then
        NS.On('PLAYER_TARGET_CHANGED','tqm',OnTarget)
        NS.On('PLAYER_ENTERING_WORLD','tqm',OnWorld)
        QueueBuild()
        OnTarget()
    else
        NS.OffAll('tqm');NS.Driver('tqm.check',nil);NS.CancelAfterCombat('tqm.build')
        S.verdict,S.reason,S.ful,S.req,S.retried,S.questLog='none','off',nil,nil,false,false
        if glyph then glyph:Hide();count:Hide() end
    end
    RepaintPreview()
end
-- The dev kit's read: what the feature sees and shows now. A fresh table per call (diagnostic, not hot).
function NS.TargetQuestMarkState()
    local s=Settings()
    return {style=s.style,on=s.style~='off',route=T.route,host=Host()~=nil,built=frame~=nil,
        buildPending=NS.AfterCombatPending('tqm.build'),verdict=S.verdict,reason=S.reason,
        fulfilled=S.ful,required=S.req,countText=CountText(),checks=S.checks,questLogListening=S.questLog,
        checkPending=NS.DriverHas('tqm.check'),
        glyphShown=glyph~=nil and glyph:IsShown()==true,countShown=count~=nil and count:IsShown()==true}
end
-- The Frame Cues header sample (UnitRefinements.lua): drawn only while the header shows Target.
function NS.PaintEllesmereTargetQuestMarkSample(g,c,host,targetShown)
    if type(g)~='table' then return end
    T.Style(g,c,host,Settings(),targetShown==true,SAMPLE_COUNT)
end
-- Reset Target Quest Mark: the size, opacity and color back to the defaults. The style (Off is the feature off) and the
-- mark's position (anchor and offsets) stay (AGENTS P4, F4.R360-RESETS).
local RESET_KEEPS={style=true,anchor=true,x=true,y=true}
function T.Reset()
    local s=Settings(true)
    for k in pairs(DEFAULTS) do if not RESET_KEEPS[k] then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereTargetQuestMark()
end

-- Options: Unit Frames > Frame Cues > TARGET QUEST MARK (RefinementOptions.lua). The search pre-build runs
-- the real rows without the swatch and cogs. Building reads and writes no settings.
function NS.AddEllesmereTargetQuestMarkOptions(Row)
    local prebuild=EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Put(k,v) Settings(true)[k]=v;NS.SyncEllesmereTargetQuestMark() end
    local function NoHost() return Host()==nil end
    local function Off() return NoHost() or Settings().style=='off' end
    local function Why() if NoHost() then return HOST_TIP end return WHY end
    local function Num(v,lo,hi) v=NS.SafeNumber(v);if v and v>=lo and v<=hi then return v end end
    local POS_TIP='Which corner of the target frame the mark sits on, and how far it moves from there, in pixels.'
    local master={type='dropdown',text='Target Quest Mark',values=STYLES,order=STYLE_ORDER,
        tooltip="Marks your target's frame when it is a mob you still need for a quest. In dungeons it follows Ellesmere's nameplate Show In Instances.",
        disabled=NoHost,disabledTooltip=HOST_TIP,rawTooltip=true,
        getValue=function() return Settings().style end,setValue=function(v) if STYLES[v] then Put('style',v) end end}
    local size={type='slider',text='Size',min=SIZE_MIN,max=SIZE_MAX,step=1,tooltip='Height of the mark, in pixels.',
        disabled=Off,disabledTooltip=Why,rawTooltip=NoHost,
        getValue=function() return Settings().size end,
        setValue=function(v) v=Num(v,SIZE_MIN,SIZE_MAX);if v then Put('size',math.floor(v+.5)) end end}
    if not prebuild then
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,'Target Quest Mark Color')
        if sw then
            local set=sw.setValue
            sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
            sw.setValue=function(...) set(...);Paint();RepaintPreview() end
            sw.disabled=Off;sw.disabledTooltip=Why;sw.rawTooltip=NoHost
            master.swatches={sw}
        end
        master.cog={title='Target Quest Mark',disabled=Off,disabledTooltip=Why,rawTooltip=NoHost,rows={
            {type='slider',label='Opacity',min=0,max=100,step=1,tooltip='How see-through the mark is.',
                get=function() return math.floor(Settings().opacity*100+.5) end,
                set=function(v) v=Num(v,0,100);if v then Put('opacity',math.floor(v+.5)/100) end end}}}
        size.move={title='Marker Position',disabled=Off,disabledTooltip=Why,rawTooltip=NoHost,rows={
            {type='dropdown',label='Anchor',values=ANCHORS,order=ANCHOR_ORDER,tooltip=POS_TIP,
                get=function() return Settings().anchor end,set=function(v) if ANCHORS[v] then Put('anchor',v) end end},
            {type='slider',label='X Offset',min=OFF_MIN,max=OFF_MAX,step=1,tooltip=POS_TIP,
                get=function() return Settings().x end,set=function(v) v=Num(v,OFF_MIN,OFF_MAX);if v then Put('x',math.floor(v+.5)) end end},
            {type='slider',label='Y Offset',min=OFF_MIN,max=OFF_MAX,step=1,tooltip=POS_TIP,
                get=function() return Settings().y end,set=function(v) v=Num(v,OFF_MIN,OFF_MAX);if v then Put('y',math.floor(v+.5)) end end}}}
    end
    Row(master,size)
    local tip='Restores the Target Quest Mark size, opacity and color to their defaults. The style you picked and the mark position stay.'
    Row(NS.EllesmereSectionReset and NS.EllesmereSectionReset('Target Quest Mark',T.Reset,tip,{'Target Quest Mark'})
        or {type='button',text='Reset Target Quest Mark',tooltip=tip,onClick=T.Reset},blank)
end

NS.On('PLAYER_LOGIN','tqm.boot',function()
    NS.Off('PLAYER_LOGIN','tqm.boot')
    NS.SyncEllesmereTargetQuestMark()
end)
