if EUI_CLIENT_BLOCKED then return end
-- Quest Tracker Objective Colors and Quest Log Text Polish (core: every class). Part 1, G-NEW-28 (scopes/G-NEW-28-
-- quest-tracker-objective-colors.md with the review QT28R-1..12 and the lead verification 2026-10-13; ROADMAP
-- F4.G28): Quests > Quest Tracker > OBJECTIVE COLORS, off by default. Part 2, G-NEW-29, at the end of this file.
-- Ellesmere 9.4.1 styles the tracker's objective lines for font only, so they keep Blizzard's .8 / .6 greys
-- whatever their progress. This colours each quest objective line by its state:
--   Not Started (white): a numbered objective at 0/n or without a count ("Speak to ...", a progress-bar
--     objective, whose bar shows the progress), the "Waypoint" and "ClickComplete" lines, and "QuestComplete"
--     (Ready for turn-in: the next action, s10 Q5);
--   In Progress (pale gold #F2D27A, QT28R-1): a numbered objective whose count's first number is above 0;
--   Done (white 53 %): a numbered objective in Blizzard's Complete style or its completing animation states.
--   "Failed", "Money" and any other key stay Blizzard's (Failed keeps the only red).
-- Blizzard hooks only (Tier A; no Ellesmere function, no `_` read, no event while off):
--   H1 QuestObjectiveTracker:AddBlock post-hook (NS.EUIHook, key questObjColors). It only marks the block in a
--      weak set and arms one next-frame job on the shared driver (QT28R-4); the colour writes run there, out of
--      Blizzard's layout call chain (Ellesmere found that in-layout work spreads taint, _Skin.lua:1270-1305).
--   H2 HookScript OnEnter / OnLeave on each quest block's HeaderButton (once per block, weak set): Blizzard's
--      hover swaps a line to its highlight style, so the block is repainted after it.
--   W1 SetTextColor on the quest objective lines' Text (Blizzard regions).
-- Only QuestObjectiveTracker: its lines come from their own pool (QuestObjectiveLineTemplate); the campaign,
-- scenario and widget trackers are never touched. No field is written on any Blizzard table (our flags live in
-- weak tables), Blizzard's colorStyle is only read, and a tracker update is never forced.
-- Install (QT28R-3): at the first enable when Blizzard_ObjectiveTracker is loaded, else on its ADDON_LOADED
-- (one hub listener, only while on). Off: no event, no driver job, no hook installed until the first enable;
-- after that the hooks return at once, and every line we coloured goes back to its own Blizzard style.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local Q={}
NS.QuestObjectiveColors=Q
local KEY='questObjectiveColors'
local FEATURE='questObjColors'
local JOB='fhk.qtObjFlush'
local LOAD='qtObj.load'
local TRACKER_ADDON='Blizzard_ObjectiveTracker'
local DEFAULTS={enabled=false}
local ORDER={'pending','progress','done'}
local TOKENS={pending='questObjPending',progress='questObjProgress',done='questObjDone'}
local LABELS={pending='Not Started',progress='In Progress',done='Done'}
local FALLBACK={pending={1,1,1},progress={242/255,210/255,122/255},done={.55,.55,.55}}
-- Blizzard's own line greys (Blizzard_ObjectiveTrackerShared.lua: Normal .8, Complete .6) for the preview.
local BLIZZ_NORMAL,BLIZZ_COMPLETE={.8,.8,.8},{.6,.6,.6}
local find=string.find
Q.KEY,Q.FEATURE,Q.JOB,Q.TOKENS=KEY,FEATURE,JOB,TOKENS

-- Settings: the profile key questObjectiveColors (Profiles.lua PROFILE_KEYS). Missing reads as the defaults
-- and nothing is written until a setter runs.
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[KEY])~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS)
end
Q.Settings=Settings
-- The three colors: the saved swatch (hunterColors, per profile), else the Bootstrap.lua token.
local shipped={}
for which,token in pairs(TOKENS) do
    local c=NS.Colours and NS.Colours[token]
    local f=FALLBACK[which]
    shipped[which]=type(c)=='table' and {c[1],c[2],c[3]} or {f[1],f[2],f[3]}
end
local function Token(which)
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKENS[which]]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return shipped[which]
end
Q.Token=Token

-- One classify for the live tracker and the header preview (N4). key: Blizzard's objectiveKey; text: the
-- line's plain text (numbered objectives only); done: the line is in the Complete style or a completing
-- state. Returns 'pending', 'progress', 'done' or nil (leave the line to Blizzard).
local function Classify(key,text,done)
    if type(key)=='number' then
        if done then return 'done' end
        if type(text)~='string' then return nil end
        -- A count whose first number is above 0 (no captures, no allocation); 0/n or no count: not started.
        if find(text,'%d+/%d+') and not find(text,'%f[%d]0/%d') then return 'progress' end
        return 'pending'
    end
    if key=='QuestComplete' or key=='Waypoint' or key=='ClickComplete' then return 'pending' end
    return nil
end
Q.Classify=Classify

local on=false
local tracker            -- Blizzard's QuestObjectiveTracker once found
local COMPLETE           -- OBJECTIVE_TRACKER_COLOR.Complete (read only)
local S1,S2,S3,S4        -- ObjectiveTrackerAnimLineState Completing, Completed, Fading, Faded
local dirty=setmetatable({},{__mode='k'})    -- block -> true until the next flush
local painted=setmetatable({},{__mode='k'})  -- line Text -> true while it carries a colour of ours
local headers=setmetatable({},{__mode='k'})  -- block HeaderButton -> its block (hooked once)
local armed=false
local function DoneState(st) return st~=nil and (st==S1 or st==S2 or st==S3 or st==S4) end
-- Ellesmere's Quest Tracker profile through the public EllesmereUI.GetActiveProfileData() (QT28-04: never _EQT_DB):
-- the header preview's colours and the C56 stand-down below (TIER_C.md section 6 R20).
local function QTProfile()
    local data=NS.SafeRead(EUI.GetActiveProfileData)
    local addons=type(data)=='table' and data.addons
    local m=type(addons)=='table' and addons.EllesmereUIQuestTracker
    local qt=type(m)=='table' and m.questTracker
    return type(qt)=='table' and qt or nil
end
-- C56 (F4.CUT-1, cut list LINK ROW, approved by the player 2026-10-17; strip rule P2; it is UR5-4's item 2 and
-- supersedes that scope's interim stand-down while Ellesmere's painter was live): from the Ellesmere release that carries
-- PR #2542 its Quest Tracker colours objective lines by progress and dims finished ones ("Color Objectives by Progress",
-- "Dim Completed Objectives"). Its defaults merge objProgressColor into every profile (EllesmereUI.Lite.NewDB), so a
-- boolean there, with the Quest Tracker loaded, means the option exists: ours stands down for good and the section
-- becomes one link row to it. Absent (9.5.5@588483b9 and older), a secret or a non-boolean value, or the module not
-- loaded: today's behaviour. A plain saved-key read through the public EllesmereUI.GetActiveProfileData() (TIER_C.md
-- section 6 R20); read at a sync, an options build and a preview build, never per frame.
local function EllesmereHosts()
    local addons=_G.C_AddOns
    if not (type(addons)=='table' and NS.SafeTrue(addons.IsAddOnLoaded,'EllesmereUIQuestTracker')) then return false end
    local qt=QTProfile()
    if not qt then return false end
    local v=qt.objProgressColor
    if NS.IsSecret and NS.IsSecret(v) then return false end
    return type(v)=='boolean'
end
Q.EllesmereHosts=EllesmereHosts
-- The line's alpha as it is now: never cancel a dim another painter set (UR5-4: pass alpha through).
local function Alpha(fs)
    if type(fs.GetTextColor)~='function' then return 1 end
    local _,_,_,a=fs:GetTextColor()
    return NS.SafeNumber(a,1)
end
-- A line back to its own Blizzard style (the colorStyle Blizzard keeps on the font string).
local function Restore(fs)
    if not painted[fs] then return end
    painted[fs]=nil
    local st=fs.colorStyle
    if type(st)=='table' then
        local r,g,b=NS.SafeNumber(st.r),NS.SafeNumber(st.g),NS.SafeNumber(st.b)
        if r and g and b then fs:SetTextColor(r,g,b,Alpha(fs)) end
    end
end
local function PaintLine(line)
    if type(line)~='table' then return end
    local fs=line.Text
    if type(fs)~='table' or type(fs.SetTextColor)~='function' then return end
    local key=line.objectiveKey
    local done=COMPLETE~=nil and fs.colorStyle==COMPLETE or DoneState(line.state)
    local text
    if type(key)=='number' and not done then
        if type(fs.GetText)~='function' then return end
        text=fs:GetText()
        -- A secret text: the line is left to Blizzard (unknown, never a guess).
        if NS.IsSecret(text) then Restore(fs);return end
    end
    local which=Classify(key,text,done)
    if not which then Restore(fs);return end
    local c=Token(which)
    fs:SetTextColor(c[1],c[2],c[3],Alpha(fs))
    painted[fs]=true
end
local function PaintBlock(block)
    if type(block)~='table' or block.parentModule~=tracker then return end
    local used=block.usedLines
    if type(used)~='table' then return end
    for _,line in pairs(used) do PaintLine(line) end
end
Q.PaintBlock=PaintBlock
-- H2: after Blizzard's hover swap, the block's lines get their state colours back (inline: hover is not
-- part of a layout pass).
local function OnHover(button)
    if not on then return end
    local block=headers[button]
    if block then PaintBlock(block) end
end
local function HookHeader(block)
    local b=block.HeaderButton
    if type(b)~='table' or headers[b] or type(b.HookScript)~='function' then return end
    headers[b]=block
    b:HookScript('OnEnter',OnHover)
    b:HookScript('OnLeave',OnHover)
end
-- The flush (next frame, on the shared driver): every dirty block once, then the job removes itself.
local function FlushBody()
    for block in pairs(dirty) do
        dirty[block]=nil
        if on and type(block)=='table' and block.parentModule==tracker then
            PaintBlock(block)
            HookHeader(block)
        end
    end
end
local function Flush()
    NS.Driver(JOB,nil)
    armed=false
    local ok,err=pcall(FlushBody)
    if not ok and type(geterrorhandler)=='function' then pcall(geterrorhandler(),err) end
end
Q.Flush=Flush -- the tests' allocation bound calls it directly
local function Arm()
    if armed then return end
    armed=true
    NS.Driver(JOB,Flush)
end
-- H1: Blizzard laid a quest block out; mark it and wait for the next frame.
local function OnAddBlock(_,block)
    if type(block)~='table' then return end
    dirty[block]=true
    Arm()
end
Q.OnAddBlock=OnAddBlock
-- Every quest block on show now (a toggle, a color change or a profile switch): marked, painted next frame.
local function MarkAll()
    if not on or not tracker then return end
    local used=tracker.usedBlocks
    if type(used)~='table' then return end
    local any=false
    for _,blocks in pairs(used) do
        if type(blocks)=='table' then for _,b in pairs(blocks) do if type(b)=='table' then dirty[b]=true;any=true end end end
    end
    if any then Arm() end
end
Q.MarkAll=MarkAll
local function Install()
    if tracker then return true end
    local t=rawget(_G,'QuestObjectiveTracker')
    if type(t)~='table' or type(t.AddBlock)~='function' then return false end
    tracker=t
    local colors=rawget(_G,'OBJECTIVE_TRACKER_COLOR')
    COMPLETE=type(colors)=='table' and type(colors.Complete)=='table' and colors.Complete or nil
    local S=rawget(_G,'ObjectiveTrackerAnimLineState')
    if type(S)=='table' then S1,S2,S3,S4=S.Completing,S.Completed,S.Fading,S.Faded end
    NS.EUIHook(t,'AddBlock',OnAddBlock,FEATURE)
    return true
end
local function OnLoaded(_,name)
    if name~=TRACKER_ADDON then return end
    NS.Off('ADDON_LOADED',LOAD)
    if on and Install() then MarkAll() end
end
local function Sync()
    if Settings().enabled==true and not EllesmereHosts() then
        on=true
        NS.EUIFeature(FEATURE,true)
        if Install() then
            NS.Off('ADDON_LOADED',LOAD)
            MarkAll()
        else
            NS.On('ADDON_LOADED',LOAD,OnLoaded)
        end
    elseif on then
        on=false
        NS.EUIFeature(FEATURE,false)
        NS.Off('ADDON_LOADED',LOAD)
        NS.Driver(JOB,nil);armed=false
        for b in pairs(dirty) do dirty[b]=nil end
        for fs in pairs(painted) do Restore(fs) end
    end
end
NS.SyncEllesmereQuestObjectiveColors=Sync
Q.Sync=Sync
-- The dev kit's read (diagnostic, not hot: a fresh table per call).
function NS.QuestObjectiveColorsState()
    local n=0
    for _ in pairs(painted) do n=n+1 end
    return {on=on,hosted=EllesmereHosts(),installed=tracker~=nil,hooked=tracker~=nil and NS.EUIHooked(tracker,'AddBlock',FEATURE) or false,
        waitingForTracker=not tracker and on,flushPending=NS.DriverHas(JOB),painted=n}
end

-- Header preview (N1-N7): one mock tracker block as Ellesmere draws it. Ellesmere's colours come from the public
-- EllesmereUI.GetActiveProfileData() only (QT28-04: never _EQT_DB), with Ellesmere's defaults as the fallback.
local QT_TITLE={1,.910,.471}  -- Ellesmere Title Color default #FFE878
local QT_BG={.035,.035,.035,.75}
local function Accent()
    local r,g,b=NS.SafeRead(EUI.GetAccentColor)
    r,g,b=NS.SafeNumber(r),NS.SafeNumber(g),NS.SafeNumber(b)
    if r and g and b then return r,g,b end
    return .047,.824,.624
end
local function ClassRGB()
    local ok,_,c=pcall(UnitClass,'player')
    local colors=rawget(_G,'RAID_CLASS_COLORS')
    local cc=ok and type(c)=='string' and type(colors)=='table' and colors[c]
    if type(cc)=='table' and NS.SafeNumber(cc.r) then return cc.r,cc.g,cc.b end
    return 1,1,1
end
-- Header Color and Line Color: Class, Custom or Accent (Ellesmere's default), as Ellesmere resolves them.
local function Pick(qt,prefix)
    if qt then
        if qt[prefix..'ShowClassColor']==true then return ClassRGB() end
        if qt[prefix..'UseAccent']==false then
            local r,g,b=NS.SafeNumber(qt[prefix..'R']),NS.SafeNumber(qt[prefix..'G']),NS.SafeNumber(qt[prefix..'B'])
            return r or 1,g or 1,b or 1
        end
    end
    return Accent()
end
local function TitleRGB(qt)
    local r,g,b=qt and NS.SafeNumber(qt.titleR),qt and NS.SafeNumber(qt.titleG),qt and NS.SafeNumber(qt.titleB)
    if r and g and b then return r,g,b end
    return QT_TITLE[1],QT_TITLE[2],QT_TITLE[3]
end
local PREVIEW_MAP={qtObjective={'OBJECTIVE COLORS','State Colors','Enable Objective Colors'}}
local SAMPLE={{'0/8 Murloc Fin',false},{nil,false},{'6/6 Crawler Leg',true}}
local visits=0
local progressText='5/12 Bluegill Murloc slain'
local box,owner
local function FontPath()
    local p=NS.SafeRead(EUI.GetFontPath,'extras')
    if type(p)=='string' and p~='' then return p end
    return type(EUI.EXPRESSWAY)=='string' and EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF'
end
local function Repaint()
    if type(box)~='table' or not box.lines then return 0 end
    local qt=QTProfile()
    local path=FontPath()
    box.head:SetFont(path,13,'');box.head:SetTextColor(Pick(qt,'header'))
    if box.rule.SetColorTexture then local r,g,b=Pick(qt,'line');box.rule:SetColorTexture(r,g,b,1) end
    box.title:SetFont(path,12,'');box.title:SetTextColor(TitleRGB(qt))
    local live=Settings().enabled==true
    if owner and NS.PreviewPaintBegin then NS.PreviewPaintBegin(owner,box:GetParent()) end
    for i,fs in ipairs(box.lines) do
        local text=SAMPLE[i][1] or progressText
        fs:SetFont(path,10,'')
        fs:SetText(text)
        local c
        if live then c=Token(Classify(i,text,SAMPLE[i][2]) or 'pending')
        else c=SAMPLE[i][2] and BLIZZ_COMPLETE or BLIZZ_NORMAL end
        fs:SetTextColor(c[1],c[2],c[3])
        if owner and NS.PreviewHit then NS.PreviewHit(owner,fs,'qtObjective',i) end
    end
    if owner and NS.PreviewPaintEnd then NS.PreviewPaintEnd(owner) end
    return box.height or 0
end
Q.RepaintPreview=Repaint
function NS.BuildEllesmereQuestObjectivePreview(parent,width)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    -- C56: while Ellesmere hosts the objective colours, the page is one link row and draws no header (N1).
    if EllesmereHosts() then if box then box:Hide() end;return 0 end
    -- N7: the sample count changes per tab visit (1..11 of 12: always in progress).
    visits=visits%11+1
    progressText=visits..'/12 Bluegill Murloc slain'
    if not box or box:GetParent()~=parent then
        box=CreateFrame('Frame',nil,parent)
        if box.EnableMouse then box:EnableMouse(false) end
        local bg=box:CreateTexture(nil,'BACKGROUND')
        bg:SetAllPoints(box)
        if bg.SetColorTexture then bg:SetColorTexture(QT_BG[1],QT_BG[2],QT_BG[3],QT_BG[4]) end
        box.head=box:CreateFontString(nil,'OVERLAY');box.head:SetPoint('TOPLEFT',box,'TOPLEFT',8,-8);box.head:SetText('Quests')
        box.rule=box:CreateTexture(nil,'ARTWORK');box.rule:SetPoint('TOPLEFT',box,'TOPLEFT',8,-26);box.rule:SetSize(220,1)
        box.title=box:CreateFontString(nil,'OVERLAY');box.title:SetPoint('TOPLEFT',box,'TOPLEFT',8,-34);box.title:SetText('Bluegill Murlocs')
        box.lines={}
        for i=1,#SAMPLE do
            local fs=box:CreateFontString(nil,'OVERLAY')
            fs:SetPoint('TOPLEFT',box,'TOPLEFT',18,-52-(i-1)*15)
            if fs.SetJustifyH then fs:SetJustifyH('LEFT') end
            box.lines[i]=fs
        end
        box.height=110
    end
    box:ClearAllPoints();box:SetPoint('TOP',parent,'TOP',0,-12);box:SetSize(236,box.height-24)
    owner=NS.PreviewOwner and NS.PreviewOwner('questObjColors','block',PREVIEW_MAP) or nil
    if type(EUI.RegisterWidgetRefresh)=='function' then pcall(EUI.RegisterWidgetRefresh,function() pcall(Repaint) end) end
    return Repaint()
end

-- Reset Objective Colors: the three colors back to their defaults; Enable Objective Colors stays on or off (AGENTS P4,
-- F4.R360-RESETS).
function Q.Reset()
    local s=Settings(true)
    for k in pairs(s) do if k~='enabled' then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then for _,token in pairs(TOKENS) do saved[token]=nil end end
    Sync()
    Repaint()
end

-- Options: Quests > Quest Tracker > OBJECTIVE COLORS (RefinementOptions.lua). Building reads and
-- writes no settings; the search pre-build runs the same rows.
local TIP={
    enable='Colors each quest objective by its progress: not started, under way, or done.',
    colors='Not Started: no progress yet, or a step to take (Ready for turn-in included). In Progress: at least one counted. Done: finished.',
    link='Title, completed, focused, header and line colors are Ellesmere Quest Tracker settings.',
    hosted='Objective colors by progress, and dimming finished objectives, are Ellesmere Quest Tracker settings (Color Objectives by Progress, Dim Completed Objectives). This opens them.',
    reset='Restores the three objective colors to their defaults. Enable Objective Colors stays on or off.',
}
function NS.AddEllesmereQuestObjectiveColorsOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    -- C56: Ellesmere's own option is the home: the section is one link row to it (the existing link row, retargeted).
    if EllesmereHosts() then
        local link=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Ellesmere Quest Tracker Colors','EllesmereUIQuestTracker','Quest Tracker','COLORS',
            'Color Objectives by Progress',TIP.hosted)
        if link then Row(link,blank) end
        return
    end
    local function Off() return Settings().enabled~=true end
    local master={type='toggle',text='Enable Objective Colors',tooltip=TIP.enable,
        getValue=function() return Settings().enabled==true end,
        setValue=function(v) Settings(true).enabled=v==true;Sync();Repaint() end}
    local swatches={}
    for i,which in ipairs(ORDER) do
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKENS[which],LABELS[which])
            or {tooltip=LABELS[which],hasAlpha=false}
        local set=sw.setValue
        sw.getValue=function() local c=Token(which);return c[1],c[2],c[3],1 end
        sw.setValue=function(...)
            if set then set(...) end
            MarkAll();Repaint()
        end
        sw.disabled=Off;sw.disabledTooltip='Objective Colors'
        swatches[i]=sw
    end
    Row(master,{type='multiSwatch',text='State Colors',tooltip=TIP.colors,swatches=swatches,disabled=Off,disabledTooltip='Objective Colors'})
    local link=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Ellesmere Quest Tracker Colors','EllesmereUIQuestTracker','Quest Tracker','COLORS',nil,TIP.link)
    if link then Row(link,blank) end
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Objective Colors',Q.Reset,TIP.reset,{'Enable Objective Colors'})
        or {type='button',text='Reset Objective Colors',tooltip=TIP.reset,onClick=Q.Reset}
    reset.solo=true
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','qtObj.boot',function()
    NS.Off('PLAYER_LOGIN','qtObj.boot')
    Sync()
    if NS.RegisterEllesmerePagePreview then NS.RegisterEllesmerePagePreview('questtracker','Quest Tracker',NS.BuildEllesmereQuestObjectivePreview) end
end)

-------------------------------------------------------------------------------------------------------------------
-- Part 2: Quest Log Text Polish (G-NEW-29, scopes/G-NEW-29-quest-log-text-polish.md with the review QL29R-1..14 and
-- the lead verification 2026-10-13; ROADMAP F4.G29). Quests > Quest Log > QUEST LOG COLORS, off by default.
-- The world map's quest log keeps Blizzard's difficulty colour on every quest name (the Fair band is Blizzard's
-- yellow 1, .82, 0), and Ellesmere 9.4.1 paints the details headers gold and every details objective white. This
-- colours the quest log text by state:
--   quest names: Quest (white) with the difficulty on a thin edge mark in Blizzard's own band colour (Edge Mark; the
--     mark follows the map's "Quest Difficulty" filter, showQuestDifficultyColor: off, no mark, QL29R-4), or
--     Blizzard's colour kept on the name (Title Color). A finished quest reads Ready to Turn In (#FFE878), no mark.
--     The tag text follows its name; the yellow hover glow is desaturated;
--   objective lines (list and details): G-NEW-28's three tokens and rule, from the text alone (QL29R-10); a details
--     line that Blizzard ended with "(Complete)" is Done;
--   zone headers (Zone Headers) and the details headers (the quest's name: Quest; Description, Objectives and
--     Rewards: Detail Headers).
-- Blizzard hooks only (Tier A; no Ellesmere function, no `_` read, no event):
--   H1 QuestLogQuests_Update post-hook (NS.EUIHook, key questLogColors): one walk of the active title, objective and
--      zone header pools, inline, with SetTextColor writes only. The frame work (W2 mark create and update, W3, the
--      H2 HookScript and the H4 installs on zone header strings) runs on one next-frame job on the shared driver
--      (fhk.qlSetup, RS-B10-01): H1 runs inside QuestMapFrame_UpdateAll just before the map's pin refresh, and
--      Ellesmere found in-pass texture work spreading taint (_Skin.lua:1270-1305), as the tracker part (QT28R-4);
--   H2 HookScript OnEnter / OnLeave on each pooled quest title button (once, weak set): Blizzard's hover recolours
--      the name and that quest's objective lines (QuestMapFrame.lua:2211, :2323), so both are repainted (QL29R-1);
--   H3 QuestInfo_Display post-hook: on the map (the parent chain reaches QuestMapFrame within 8 steps) it paints the
--      details with SetTextColor writes only; the H4 install on a details string met for the first time runs on the
--      same next-frame job (RS-B10-1b); for any other frame (the NPC quest dialog) it only hands the shared strings
--      their own colours back;
--   H4 SetTextColor post-hook on the strings we keep (zone header text, the three details headers, the details
--      objective lines; once per string, as met): a later write by Blizzard or Ellesmere is recorded and answered at
--      once, so the load order against Ellesmere's skin does not matter (QL29R-2). Outside the map (the NPC quest
--      dialog shares the QuestInfo strings) it only records the colour and lets the string go.
--   W1 SetTextColor on those strings and on the visible Rewards label (RewardsFrame.Label, QL29R-7; no hook: nobody
--      else colours it); W2 one texture of ours per title button (the edge mark, anchored to the name only, never to
--      the POI button, QL29R-11); W3 SetDesaturated on the title button's HighlightTexture.
-- Never SetText, SetFont, Show, Hide or SetPoint on Blizzard regions, no Blizzard table field written (the instance
-- hooks aside), never a forced list update. Off: no hook until the first enable, then each returns at once, and no
-- driver job (a pending one is dropped); every string goes back to the colour Blizzard or Ellesmere last asked for, the marks hide and the glow is restored.
-------------------------------------------------------------------------------------------------------------------
do
local L={}
NS.QuestLogColors=L
local LKEY='questLogColors'
local LFEATURE='questLogColors'
local LDEFAULTS={enabled=false,difficulty='edge',markWidth=2}
local MODES={edge='Edge Mark',title='Title Color'}
local MODE_ORDER={'edge','title'}
local LTOKENS={title='questLogTitle',turnIn='questLogTurnIn',zone='questLogZone',section='questLogSection'}
local LLABELS={title='Quest',turnIn='Ready to Turn In',zone='Zone Headers',section='Detail Headers'}
local LFALLBACK={title={1,1,1},turnIn={1,232/255,120/255},zone={.55,.55,.55},section={.55,.55,.55}}
local MARK_X=-27     -- the mark's right edge, from the name's left (x 31 on QuestLogTitleTemplate): 4 px into the row
local HOPS=8         -- the map-only check walks at most 8 parents, as Ellesmere's own does
local WHY='Quest Log Colors'
L.KEY,L.FEATURE,L.TOKENS=LKEY,LFEATURE,LTOKENS

-- Settings: the profile key questLogColors (Profiles.lua PROFILE_KEYS); a wrong mode or width reads as the default.
local function Validate(t)
    if rawget(t,'difficulty')~=nil and not MODES[rawget(t,'difficulty')] then t.difficulty=nil end
    local w=rawget(t,'markWidth')
    if w~=nil and not (NS.SafeNumber(w) and w>=1 and w<=3) then t.markWidth=nil end
end
local function LSettings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[LKEY])~='table' then return LDEFAULTS end
    end
    return NS.Settings(LKEY,LDEFAULTS,Validate)
end
L.Settings=LSettings
local function Mode() local m=LSettings().difficulty;return MODES[m] and m or 'edge' end
local function MarkWidth()
    local w=NS.SafeNumber(LSettings().markWidth)
    if not w then return 2 end
    w=math.floor(w+.5)
    if w<1 then return 1 elseif w>3 then return 3 end
    return w
end
L.Mode,L.MarkWidth=Mode,MarkWidth
local lshipped={}
for which,token in pairs(LTOKENS) do
    local c=NS.Colours and NS.Colours[token]
    local f=LFALLBACK[which]
    lshipped[which]=type(c)=='table' and {c[1],c[2],c[3]} or {f[1],f[2],f[3]}
end
local function LToken(which)
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[LTOKENS[which]]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return lshipped[which]
end
L.Token=LToken

-- One rule for the log and the header preview (N4).
-- QL29R-10: quest log lines carry no objective key, so they share the tracker's rule for a numbered objective (a
-- sentinel key); done comes from Blizzard's "(Complete)" suffix in the details.
local function ClassifyText(text,done) return Classify(0,text,done) end
L.ClassifyText=ClassifyText
-- A quest name: Ready to Turn In when finished, Quest in Edge Mark, nil (Blizzard's band colour) in Title Color.
local function TitleColour(complete,mode)
    if complete then return LToken('turnIn') end
    if mode=='edge' then return LToken('title') end
    return nil
end
L.TitleColour=TitleColour
-- The map's "Quest Difficulty" filter, read as Blizzard reads it (Camelot QuestUtilsOverrides.lua:12).
local function FilterOn()
    local C=rawget(_G,'C_CVar')
    local f=type(C)=='table' and C.GetCVarBool
    return type(f)=='function' and f('showQuestDifficultyColor')==true
end
L.FilterOn=FilterOn
-- Blizzard's band colour for a quest (GetDifficultyColor over QuestDifficultyColors), or nil: no mark.
local function BandRGB(questID)
    local P=rawget(_G,'C_PlayerInfo')
    local diff=type(P)=='table' and P.GetContentDifficultyQuestForPlayer
    local colour=rawget(_G,'GetDifficultyColor')
    if type(questID)~='number' or type(diff)~='function' or type(colour)~='function' then return nil end
    local d=diff(questID)
    if d==nil or NS.IsSecret(d) then return nil end
    local c=colour(d)
    if type(c)~='table' then return nil end
    local r,g,b=NS.SafeNumber(c.r),NS.SafeNumber(c.g),NS.SafeNumber(c.b)
    if r and g and b then return r,g,b end
    return nil
end

local lon=false
local linstalled=false
local writing=false                             -- our own SetTextColor is running (H4 ignores it)
local SUFFIX                                    -- ' (Complete)', from Blizzard's COMPLETE at install
local painted=setmetatable({},{__mode='k'})     -- string -> true while it carries our colour
local recR=setmetatable({},{__mode='k'})        -- string -> the colour Blizzard or Ellesmere last asked for
local recG=setmetatable({},{__mode='k'})
local recB=setmetatable({},{__mode='k'})
local role=setmetatable({},{__mode='k'})        -- H4 string -> 'zone', 'section', 'dtitle' or 'dobj'
local hovered=setmetatable({},{__mode='k'})     -- title button -> true once OnEnter / OnLeave are hooked
local marks=setmetatable({},{__mode='k'})       -- title button -> its edge mark (our texture)
local glows=setmetatable({},{__mode='k'})       -- HighlightTexture -> true while we desaturate it
local function Settable(fs) return type(fs)=='table' and type(fs.SetTextColor)=='function' end
local function Record(fs,r,g,b)
    r,g,b=NS.SafeNumber(r),NS.SafeNumber(g),NS.SafeNumber(b)
    if r and g and b then recR[fs],recG[fs],recB[fs]=r,g,b end
end
local function Write(fs,c)
    writing=true
    fs:SetTextColor(c[1],c[2],c[3])
    writing=false
    painted[fs]=true
end
-- fresh: Blizzard has just written this string's own colour (a list update or its hover), so it is recorded first.
local function Paint(fs,c,fresh)
    if (fresh or not painted[fs]) and type(fs.GetTextColor)=='function' then Record(fs,fs:GetTextColor()) end
    Write(fs,c)
end
local function Restore(fs)
    if not painted[fs] then return end
    painted[fs]=nil
    local r=recR[fs]
    if r then writing=true;fs:SetTextColor(r,recG[fs],recB[fs]);writing=false end
end
-- A string left to Blizzard: after its own fresh write nothing is needed, else the recorded colour goes back.
local function Leave(fs,fresh) if fresh then painted[fs]=nil else Restore(fs) end end
local function UnderMap(region)
    local qm=rawget(_G,'QuestMapFrame')
    if qm==nil then return false end
    local p=region
    for _=1,HOPS do
        if p==qm then return true end
        if type(p)~='table' or type(p.GetParent)~='function' then return false end
        p=p:GetParent()
    end
    return p==qm
end
local function Finished(text)
    local n,m=#text,SUFFIX and #SUFFIX or 0
    return m>0 and n>=m and find(text,SUFFIX,n-m+1,true)~=nil
end
-- An objective string: its state colour (returned), or Blizzard's for a secret or missing text (unknown, never a guess).
local function PaintText(fs,details,fresh)
    if type(fs.GetText)~='function' then return nil end
    local text=fs:GetText()
    if NS.IsSecret(text) or type(text)~='string' then Leave(fs,fresh);return nil end
    local c=Token(ClassifyText(text,details and Finished(text)) or 'pending')
    Paint(fs,c,fresh)
    return c
end
local function PaintObjective(line,fresh)
    if type(line)~='table' or not Settable(line.Text) then return end
    local c=PaintText(line.Text,false,fresh)
    local dash=line.Dash
    if Settable(dash) then
        -- Blizzard never colours the dash (it keeps ObjectiveFont's), so its own colour is recorded once (QL29R-11d).
        if c then Paint(dash,c,false) else Restore(dash) end
    end
end
-- W2: the edge mark, made once per title button, anchored top and bottom to the name (QL29R-11b, c).
local function Mark(button,r,g,b)
    local m=marks[button]
    if r==nil then if m then m:Hide() end return end
    if not m then
        local text=button.Text
        if type(button.CreateTexture)~='function' or type(text)~='table' then return end
        m=button:CreateTexture(nil,'ARTWORK')
        m:SetPoint('TOPRIGHT',text,'TOPLEFT',MARK_X,0)
        m:SetPoint('BOTTOMRIGHT',text,'BOTTOMLEFT',MARK_X,0)
        marks[button]=m
    end
    m:SetWidth(MarkWidth())
    m:SetColorTexture(r,g,b,1)
    m:Show()
end
local OnTitleHover
local function Done(qid)
    local QL=rawget(_G,'C_QuestLog')
    return type(qid)=='number' and type(QL)=='table' and type(QL.IsComplete)=='function' and QL.IsComplete(qid)==true
end
-- The title button's frame work (W2 mark, W3 glow, H2 hooks). Never inside H1 (RS-B10-01): the next-frame job runs it.
local function SetupTitle(button,done,mode,filter)
    if mode=='edge' and not done and filter then Mark(button,BandRGB(button.questID)) else Mark(button,nil) end
    local hl=button.HighlightTexture
    if type(hl)=='table' and not glows[hl] and type(hl.SetDesaturated)=='function' then hl:SetDesaturated(true);glows[hl]=true end
    if not hovered[button] and type(button.HookScript)=='function' then
        hovered[button]=true
        button:HookScript('OnEnter',OnTitleHover)
        button:HookScript('OnLeave',OnTitleHover)
    end
end
-- colourOnly: SetTextColor writes only (H1 and H2); else the frame work too (a refresh, outside Blizzard's pass).
local function PaintTitle(button,fresh,mode,filter,colourOnly)
    local fs=button.Text
    if not Settable(fs) then return end
    local done=Done(button.questID)
    local c=TitleColour(done,mode)
    local tag=button.TagText
    if c then
        Paint(fs,c,fresh)
        if Settable(tag) then Paint(tag,c,fresh) end
    else
        Leave(fs,fresh)
        if Settable(tag) then Leave(tag,fresh) end
    end
    if not colourOnly then SetupTitle(button,done,mode,filter) end
end
local OnColor
local hooked=setmetatable({},{__mode='k'})      -- H4 string -> true once its SetTextColor post-hook is on
local listDue,detailsDue=false,false            -- what the next-frame job has to set up (H1, H3)
-- H4 once per string we keep (lazy: the feature is on whenever a string is met).
local function Keep(fs,what)
    role[fs]=what
    if not hooked[fs] then hooked[fs]=true;NS.EUIHook(fs,'SetTextColor',OnColor,LFEATURE) end
end
-- H3 meets a details string (colourOnly): its role at once (a table write, so ReleaseDetails can hand it back), the
-- H4 install on the next frame (RS-B10-1b); a refresh keeps it at once.
local function Meet(fs,what,colourOnly)
    if not colourOnly then Keep(fs,what);return end
    role[fs]=what
    if not hooked[fs] then detailsDue=true end
end
local function ZoneText(button)
    if type(button)~='table' then return nil end
    local fs=button.ButtonText or button.Text
    return Settable(fs) and fs or nil
end
local function PaintZone(button,colourOnly)
    local fs=ZoneText(button)
    if not fs then return end
    if not colourOnly then Keep(fs,'zone') end
    Paint(fs,LToken('zone'),false)
end
-- H1 (fresh and colourOnly: Blizzard has just rebuilt every active row; the frame work waits for the next frame) and
-- a refresh of what is on show (not fresh, everything at once).
local function ListBody(fresh,colourOnly)
    local qs=rawget(_G,'QuestScrollFrame')
    if type(qs)~='table' then return end
    local mode,filter=Mode(),FilterOn()
    local pool=qs.titleFramePool
    if type(pool)=='table' and type(pool.EnumerateActive)=='function' then
        for button in pool:EnumerateActive() do if type(button)=='table' then PaintTitle(button,fresh,mode,filter,colourOnly) end end
    end
    pool=qs.objectiveFramePool
    if type(pool)=='table' and type(pool.EnumerateActive)=='function' then
        for line in pool:EnumerateActive() do PaintObjective(line,fresh) end
    end
    pool=qs.headerFramePool
    if type(pool)=='table' and type(pool.EnumerateActive)=='function' then
        for button in pool:EnumerateActive() do PaintZone(button,colourOnly) end
    end
end
local function Near(a,b) return a~=nil and b~=nil and a-b<.01 and b-a<.01 end
-- A colour written over ours while no H4 listened: recorded now and answered.
local function Answer(fs,c)
    if c==nil or not painted[fs] or type(fs.GetTextColor)~='function' then return end
    local r,g,b=fs:GetTextColor()
    r,g,b=NS.SafeNumber(r),NS.SafeNumber(g),NS.SafeNumber(b)
    if r and g and b and not (Near(r,c[1]) and Near(g,c[2]) and Near(b,c[3])) then Record(fs,r,g,b);Write(fs,c) end
end
-- The next-frame job after H1 (RS-B10-01, as the tracker's QT28R-4): each active title button's mark, glow and hooks,
-- and H4 on a zone header string met for the first time. A colour written over ours since H1 (Ellesmere's own list
-- hook runs after ours when it hooked later) had no H4 to answer it: it is recorded now and answered.
local function SetupBody()
    local qs=rawget(_G,'QuestScrollFrame')
    if type(qs)~='table' then return end
    local mode,filter=Mode(),FilterOn()
    local pool=qs.titleFramePool
    if type(pool)=='table' and type(pool.EnumerateActive)=='function' then
        for button in pool:EnumerateActive() do
            if type(button)=='table' and Settable(button.Text) then SetupTitle(button,Done(button.questID),mode,filter) end
        end
    end
    pool=qs.headerFramePool
    if type(pool)=='table' and type(pool.EnumerateActive)=='function' then
        for button in pool:EnumerateActive() do
            local fs=ZoneText(button)
            if fs and not hooked[fs] then Keep(fs,'zone');Answer(fs,LToken('zone')) end
        end
    end
end
local function Detail(fs,what,c,colourOnly)
    if not Settable(fs) then return end
    Meet(fs,what,colourOnly)
    if UnderMap(fs) then Paint(fs,c,false) end
end
local function RewardsLabel()
    local qm=rawget(_G,'QuestMapFrame')
    local d=type(qm)=='table' and qm.DetailsFrame
    local box=type(d)=='table' and d.RewardsFrameContainer
    local rf=type(box)=='table' and box.RewardsFrame
    local label=type(rf)=='table' and rf.Label
    return Settable(label) and label or nil
end
-- H3 (colourOnly: SetTextColor writes only, a new string's H4 waits for the next frame, RS-B10-1b) and a refresh: the
-- details strings that sit on the map.
local function DetailsBody(colourOnly)
    local t,s=LToken('title'),LToken('section')
    Detail(rawget(_G,'QuestInfoTitleHeader'),'dtitle',t,colourOnly)
    Detail(rawget(_G,'QuestInfoDescriptionHeader'),'section',s,colourOnly)
    Detail(rawget(_G,'QuestInfoObjectivesHeader'),'section',s,colourOnly)
    local label=RewardsLabel()
    if label then Paint(label,s,false) end
    local of=rawget(_G,'QuestInfoObjectivesFrame')
    local list=type(of)=='table' and of.Objectives
    if type(list)~='table' then return end
    for i=1,#list do
        local fs=list[i]
        if Settable(fs) then
            Meet(fs,'dobj',colourOnly)
            if UnderMap(fs) then PaintText(fs,true,false) end
        end
    end
end
-- The colour a details string should carry now (nil: a secret or missing text, unknown).
local function Expected(fs,what)
    if what~='dobj' then return LToken(what=='dtitle' and 'title' or 'section') end
    if type(fs.GetText)~='function' then return nil end
    local text=fs:GetText()
    if NS.IsSecret(text) or type(text)~='string' then return nil end
    return Token(ClassifyText(text,Finished(text)) or 'pending')
end
local function AdoptDetail(fs)
    if not Settable(fs) or hooked[fs] then return end
    local what=role[fs]
    if what==nil then return end
    Keep(fs,what)
    if UnderMap(fs) then Answer(fs,Expected(fs,what)) end
end
-- The next-frame job after H3 (RS-B10-1b): H4 on each details string H3 met for the first time. A colour written
-- over ours since H3 (Ellesmere's next-frame re-assert, or its own H3 when it hooked later) had no H4 to answer it:
-- it is recorded now and answered.
local function SetupDetails()
    AdoptDetail(rawget(_G,'QuestInfoTitleHeader'))
    AdoptDetail(rawget(_G,'QuestInfoDescriptionHeader'))
    AdoptDetail(rawget(_G,'QuestInfoObjectivesHeader'))
    local of=rawget(_G,'QuestInfoObjectivesFrame')
    local list=type(of)=='table' and of.Objectives
    if type(list)~='table' then return end
    for i=1,#list do AdoptDetail(list[i]) end
end
-- H2: after Blizzard's hover recolour, the name and that quest's objective lines (QL29R-1).
local function HoverBody(button)
    PaintTitle(button,true,Mode(),FilterOn(),true)
    local qs=rawget(_G,'QuestScrollFrame')
    local pool=type(qs)=='table' and qs.objectiveFramePool
    local qid=button.questID
    if qid==nil or type(pool)~='table' or type(pool.EnumerateActive)~='function' then return end
    for line in pool:EnumerateActive() do
        if type(line)=='table' and line.questID==qid then PaintObjective(line,true) end
    end
end
-- H4: someone else set the colour; outside the map it is only recorded.
local function ColorBody(fs,r,g,b)
    local what=role[fs]
    if what==nil then return end
    Record(fs,r,g,b)
    if not UnderMap(fs) then painted[fs]=nil;return end
    if what=='dobj' then PaintText(fs,true,false)
    else Write(fs,LToken(what=='zone' and 'zone' or what=='dtitle' and 'title' or 'section')) end
end
-- H3 for the NPC dialog (QL29R-12): Blizzard recolours the shared strings before it moves them there, while H4 still
-- sees them on the map, so each one now off the map gets the colour it was last asked for back. A string whose H4
-- still waits for the next frame (RS-B10-1b) has no record of that write: it keeps what Blizzard just gave it.
local function ReleaseDetails()
    for fs,what in pairs(role) do
        if what~='zone' and painted[fs] and not UnderMap(fs) then
            if hooked[fs] then Restore(fs) else painted[fs]=nil end
        end
    end
end
local function RefreshBody() ListBody(false);DetailsBody() end
-- pcall only here, at the hook boundary.
local function Guarded(fn,a,b,c,d)
    local ok,err=pcall(fn,a,b,c,d)
    if not ok then
        writing=false
        if type(geterrorhandler)=='function' then pcall(geterrorhandler(),err) end
    end
end
local LJOB='fhk.qlSetup'
local larmed=false
local function SetupAll(list,details)
    if list then SetupBody() end
    if details then SetupDetails() end
end
local function Setup()
    NS.Driver(LJOB,nil)
    larmed=false
    local list,details=listDue,detailsDue
    listDue,detailsDue=false,false
    if lon then Guarded(SetupAll,list,details) end
end
L.Setup,L.JOB=Setup,LJOB
local function Arm() if not larmed then larmed=true;NS.Driver(LJOB,Setup) end end
-- H1: colour writes only, inline (Blizzard reads nothing back); the frame work waits for one next-frame job.
local function OnListUpdate()
    if not lon then return end
    Guarded(ListBody,true,true)
    listDue=true
    Arm()
end
-- H3: colour writes only, inline; the H4 install on a new details string waits for the same job (RS-B10-1b).
local function OnDisplay(_,parentFrame)
    if not lon then return end
    if UnderMap(parentFrame) then
        Guarded(DetailsBody,true)
        if detailsDue then Arm() end
    else Guarded(ReleaseDetails) end
end
OnTitleHover=function(button) if lon and type(button)=='table' then Guarded(HoverBody,button) end end
OnColor=function(fs,r,g,b) if lon and not writing then Guarded(ColorBody,fs,r,g,b) end end
local function Refresh() if lon then Guarded(RefreshBody) end end
L.Refresh=Refresh
L.OnListUpdate,L.OnDisplay=OnListUpdate,OnDisplay -- the tests' allocation bound calls them directly
local function LInstall()
    if linstalled then return true end
    if type(rawget(_G,'QuestLogQuests_Update'))~='function' or type(rawget(_G,'QuestInfo_Display'))~='function' then return false end
    linstalled=true
    local word=rawget(_G,'COMPLETE')
    SUFFIX=type(word)=='string' and not NS.IsSecret(word) and word~='' and ' ('..word..')' or nil
    NS.EUIHook(nil,'QuestLogQuests_Update',OnListUpdate,LFEATURE)
    NS.EUIHook(nil,'QuestInfo_Display',OnDisplay,LFEATURE)
    return true
end
local function LSync()
    if LSettings().enabled==true then
        lon=true
        NS.EUIFeature(LFEATURE,true)
        if LInstall() then Refresh() end
    elseif lon then
        lon=false
        NS.EUIFeature(LFEATURE,false)
        NS.Driver(LJOB,nil);larmed=false;listDue,detailsDue=false,false
        for fs in pairs(painted) do Restore(fs) end
        for _,m in pairs(marks) do m:Hide() end
        for hl in pairs(glows) do
            glows[hl]=nil
            if type(hl.SetDesaturated)=='function' then hl:SetDesaturated(false) end
        end
    end
end
NS.SyncEllesmereQuestLogColors=LSync
L.Sync=LSync
-- The dev kit's read (diagnostic, not hot: a fresh table per call).
function NS.QuestLogColorsState()
    local n,m=0,0
    for _ in pairs(painted) do n=n+1 end
    for _,t in pairs(marks) do if t:IsShown() then m=m+1 end end
    return {on=lon,installed=linstalled,listHooked=NS.EUIHooked(nil,'QuestLogQuests_Update',LFEATURE),
        displayHooked=NS.EUIHooked(nil,'QuestInfo_Display',LFEATURE),painted=n,marks=m,mode=Mode(),filter=FilterOn()}
end

-- Header preview (N1-N7): one composed quest log as Ellesmere draws it, painted by the same rules. Master off shows
-- today's look: Blizzard's band colours, Ellesmere's white zone header and gold details header, a white details line.
local LOG_MAP={qlZone={'QUEST LOG COLORS','Header Colors','Enable Quest Log Colors'},
    qlTitle={'QUEST LOG COLORS','Title Colors','Enable Quest Log Colors'},
    qlMark={'QUEST LOG COLORS','Edge Mark Width','Difficulty Shown As','Enable Quest Log Colors'},
    qlObjective={'QUEST LOG COLORS','Objective Colors','Enable Quest Log Colors'},
    qlSection={'QUEST LOG COLORS','Header Colors','Enable Quest Log Colors'}}
-- Generic samples, no guide content: {name, Blizzard band, finished, objective (nil: the counted one)}.
local LOG_SAMPLE={{'[12] Sample Bounty','difficult',false},{'[9] Old Supplies','standard',false,'Speak to the Farmer'},
    {'[14] Lost Ledger','difficult',true,'Ready for turn-in'}}
local BAND={difficult={1,.82,0},standard={.25,.75,.25}} -- QuestDifficultyColors (Constants.lua:198-199) if missing
local DETAIL_LINE='6/6 Crawler Leg (Complete)'
local logVisits=0
local logCount='3/8 Gnoll Paw'
local lbox,lowner
local function BandOf(key)
    local t=rawget(_G,'QuestDifficultyColors')
    local c=type(t)=='table' and t[key]
    if type(c)=='table' and NS.SafeNumber(c.r) and NS.SafeNumber(c.g) and NS.SafeNumber(c.b) then return c.r,c.g,c.b end
    local f=BAND[key]
    return f[1],f[2],f[3]
end
-- Blizzard's list objective colour is a database colour (no value in the FrameXML source): its live value, else grey.
local function BlizzObjective()
    local c=rawget(_G,'QUEST_OBJECTIVE_FONT_COLOR')
    if type(c)=='table' and type(c.GetRGB)=='function' then
        local ok,r,g,b=pcall(c.GetRGB,c)
        if ok and NS.SafeNumber(r) and NS.SafeNumber(g) and NS.SafeNumber(b) then return r,g,b end
    end
    return .8,.8,.8
end
local function Hit(part,key,i) if lowner and NS.PreviewHit then NS.PreviewHit(lowner,part,key,i) end end
local function LRepaint()
    if type(lbox)~='table' or not lbox.rows then return 0 end
    local path=FontPath()
    local live=LSettings().enabled==true
    local mode,filter,width=Mode(),FilterOn(),MarkWidth()
    if lowner and NS.PreviewPaintBegin then NS.PreviewPaintBegin(lowner,lbox:GetParent()) end
    lbox.zone:SetFont(path,12,'')
    local c=live and LToken('zone') or {1,1,1}
    lbox.zone:SetTextColor(c[1],c[2],c[3])
    Hit(lbox.zone,'qlZone',1)
    for i,row in ipairs(lbox.rows) do
        local s=LOG_SAMPLE[i]
        local text=s[4] or logCount
        row.title:SetFont(path,11,'');row.obj:SetFont(path,10,'')
        row.obj:SetText(text)
        local r,g,b=BandOf(s[2])
        c=live and TitleColour(s[3],mode)
        if c then row.title:SetTextColor(c[1],c[2],c[3]) else row.title:SetTextColor(r,g,b) end
        if live and mode=='edge' and not s[3] and filter then
            row.mark:SetWidth(width);row.mark:SetColorTexture(r,g,b,1);row.mark:Show()
        else row.mark:Hide() end
        if live then c=Token(ClassifyText(text,false) or 'pending');row.obj:SetTextColor(c[1],c[2],c[3])
        else row.obj:SetTextColor(BlizzObjective()) end
        Hit(row.title,'qlTitle',i);Hit(row.mark,'qlMark',i);Hit(row.obj,'qlObjective',i)
    end
    lbox.dhead:SetFont(path,12,'');lbox.dline:SetFont(path,10,'')
    c=live and LToken('section') or {1,.82,0}
    lbox.dhead:SetTextColor(c[1],c[2],c[3])
    c=live and Token(ClassifyText(DETAIL_LINE,true) or 'pending') or {1,1,1}
    lbox.dline:SetTextColor(c[1],c[2],c[3])
    Hit(lbox.dhead,'qlSection',1);Hit(lbox.dline,'qlObjective',#lbox.rows+1)
    if lowner and NS.PreviewPaintEnd then NS.PreviewPaintEnd(lowner) end
    return lbox.height or 0
end
L.RepaintPreview=LRepaint
function NS.BuildEllesmereQuestLogPreview(parent,width)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    -- N7: the sample count changes per tab visit (1..7 of 8: always in progress).
    logVisits=logVisits%7+1
    logCount=logVisits..'/8 Gnoll Paw'
    if not lbox or lbox:GetParent()~=parent then
        lbox=CreateFrame('Frame',nil,parent)
        if lbox.EnableMouse then lbox:EnableMouse(false) end
        local bg=lbox:CreateTexture(nil,'BACKGROUND')
        bg:SetAllPoints(lbox)
        if bg.SetColorTexture then bg:SetColorTexture(QT_BG[1],QT_BG[2],QT_BG[3],QT_BG[4]) end
        -- Ellesmere's zone header plate (white 5 %, EllesmereUIBlizzardSkin_WindowPacks.lua:6453), as a constant.
        local plate=lbox:CreateTexture(nil,'ARTWORK')
        plate:SetPoint('TOPLEFT',lbox,'TOPLEFT',8,-8);plate:SetSize(220,18)
        if plate.SetColorTexture then plate:SetColorTexture(1,1,1,.05) end
        lbox.zone=lbox:CreateFontString(nil,'OVERLAY');lbox.zone:SetPoint('TOPLEFT',lbox,'TOPLEFT',14,-11);lbox.zone:SetText('Westfall')
        lbox.rows={}
        for i,s in ipairs(LOG_SAMPLE) do
            local y=-32-(i-1)*30
            local row={}
            row.title=lbox:CreateFontString(nil,'OVERLAY');row.title:SetPoint('TOPLEFT',lbox,'TOPLEFT',18,y);row.title:SetText(s[1])
            row.mark=lbox:CreateTexture(nil,'ARTWORK')
            row.mark:SetPoint('TOPRIGHT',row.title,'TOPLEFT',-4,0);row.mark:SetPoint('BOTTOMRIGHT',row.title,'BOTTOMLEFT',-4,0)
            row.obj=lbox:CreateFontString(nil,'OVERLAY');row.obj:SetPoint('TOPLEFT',lbox,'TOPLEFT',26,y-14)
            if row.obj.SetJustifyH then row.obj:SetJustifyH('LEFT') end
            lbox.rows[i]=row
        end
        lbox.dhead=lbox:CreateFontString(nil,'OVERLAY');lbox.dhead:SetPoint('TOPLEFT',lbox,'TOPLEFT',8,-128);lbox.dhead:SetText('Objectives')
        lbox.dline=lbox:CreateFontString(nil,'OVERLAY');lbox.dline:SetPoint('TOPLEFT',lbox,'TOPLEFT',14,-146);lbox.dline:SetText(DETAIL_LINE)
        lbox.height=190
    end
    lbox:ClearAllPoints();lbox:SetPoint('TOP',parent,'TOP',0,-12);lbox:SetSize(236,lbox.height-24)
    lowner=NS.PreviewOwner and NS.PreviewOwner('questLogColors','block',LOG_MAP) or nil
    if type(EUI.RegisterWidgetRefresh)=='function' then pcall(EUI.RegisterWidgetRefresh,function() pcall(LRepaint) end) end
    return LRepaint()
end

-- Reset Quest Log Colors: the mode, the mark width and the four colors back to their defaults; Enable Quest Log Colors
-- stays on or off (AGENTS P4, F4.R360-RESETS). The shared objective colors stay: Reset Objective Colors owns them.
function L.Reset()
    local s=LSettings(true)
    for k in pairs(s) do if k~='enabled' then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then for _,token in pairs(LTOKENS) do saved[token]=nil end end
    LSync()
    LRepaint()
end

-- Options: Quests > Quest Log > QUEST LOG COLORS (RefinementOptions.lua). Building reads and writes no settings;
-- the search pre-build runs the same rows.
local LTIP={
    enable='Colors quest log text by state, and shows quest difficulty without the yellow.',
    mode='Edge Mark: white quest names, with a thin mark in the difficulty color beside each one (it follows the map\'s Quest Difficulty filter). Title Color: quest names keep their difficulty color.',
    titles='Quest: the quest names. Ready to Turn In: finished quests.',
    headers='Zone Headers: the zone names in the list. Detail Headers: the headings of an open quest.',
    width='How wide the difficulty mark is, in pixels.',
    link='Objective lines use the quest tracker\'s Objective Colors, so a quest reads the same in both.',
    reset='Restores the difficulty display, the edge mark width and the quest log colors to their defaults. Enable Quest Log Colors stays on or off.',
}
function NS.AddEllesmereQuestLogColorsOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Off() return LSettings().enabled~=true end
    local function Changed() Refresh();LRepaint() end
    local master={type='toggle',text='Enable Quest Log Colors',tooltip=LTIP.enable,
        getValue=function() return LSettings().enabled==true end,
        setValue=function(v) LSettings(true).enabled=v==true;LSync();LRepaint() end}
    local mode={type='dropdown',text='Difficulty Shown As',values=MODES,order=MODE_ORDER,tooltip=LTIP.mode,
        disabled=Off,disabledTooltip=WHY,getValue=Mode,
        setValue=function(v) if MODES[v] then LSettings(true).difficulty=v;Changed() end end}
    local function Swatches(a,b)
        local list={}
        for i,which in ipairs({a,b}) do
            local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(LTOKENS[which],LLABELS[which])
                or {tooltip=LLABELS[which],hasAlpha=false}
            local set=sw.setValue
            sw.getValue=function() local c=LToken(which);return c[1],c[2],c[3],1 end
            sw.setValue=function(...)
                if set then set(...) end
                Changed()
            end
            sw.disabled=Off;sw.disabledTooltip=WHY
            list[i]=sw
        end
        return list
    end
    local titles={type='multiSwatch',text='Title Colors',tooltip=LTIP.titles,swatches=Swatches('title','turnIn'),disabled=Off,disabledTooltip=WHY}
    -- N28: in Title Color mode the names keep Blizzard's colour, so the Quest swatch greys (Ready to Turn In stays).
    titles.swatches[1].disabled=function() return Off() or Mode()=='title' end
    titles.swatches[1].disabledTooltip=function() return Off() and WHY or 'Difficulty Shown As: Title Color' end
    local headers={type='multiSwatch',text='Header Colors',tooltip=LTIP.headers,swatches=Swatches('zone','section'),disabled=Off,disabledTooltip=WHY}
    local width={type='slider',text='Edge Mark Width',min=1,max=3,step=1,tooltip=LTIP.width,
        disabled=function() return Off() or Mode()~='edge' end,
        disabledTooltip=function() return Off() and WHY or 'Difficulty Shown As: Edge Mark' end,
        getValue=MarkWidth,
        setValue=function(v)
            v=NS.SafeNumber(v)
            if not v then return end
            v=math.floor(v+.5)
            if v>=1 and v<=3 then LSettings(true).markWidth=v;Changed() end
        end}
    local link={type='button',text='Objective Colors',tooltip=LTIP.link,
        onClick=function()
            -- C56: while Ellesmere hosts the objective colours, the button opens Ellesmere's option instead of ours.
            if EllesmereHosts() and EUI.NavigateToElementSettings then
                EUI:NavigateToElementSettings('EllesmereUIQuestTracker','Quest Tracker','COLORS',nil,'Color Objectives by Progress')
            elseif NS.OpenEllesmereCompanionSection then NS.OpenEllesmereCompanionSection({module='questtracker',page='Quest Tracker',section='OBJECTIVE COLORS'}) end
        end}
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Quest Log Colors',L.Reset,LTIP.reset,{'Enable Quest Log Colors'})
        or {type='button',text='Reset Quest Log Colors',tooltip=LTIP.reset,onClick=L.Reset}
    reset.solo=true
    Row(master,mode)
    Row(titles,headers)
    Row(width,link)
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','qtLog.boot',function()
    NS.Off('PLAYER_LOGIN','qtLog.boot')
    LSync()
    if NS.RegisterEllesmerePagePreview then NS.RegisterEllesmerePagePreview('questtracker','Quest Log',NS.BuildEllesmereQuestLogPreview) end
end)
end
