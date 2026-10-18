if EUI_CLIENT_BLOCKED then return end
-- Hunter Swing States (audit 2026-10-07: A3 / D6 / C41 / C44, FIX_LIST decision 3). Ellesmere's own
-- Swing Timer draws the swing rows; our three separate swing bars, their style kit and their 20 Hz
-- clock are retired. The Swing States engine (settings, the ST_Apply post-hook, the labels, the job
-- and MELEE READY for every class) is in SwingCursor.lua (Core, G-09, F1.11). What a hunter adds:
--   Main Hand row: BOTH CD while a weave cools both attacks (MELEE READY also while shooting);
--   Ranged row:    CAST / RETRY around Auto Shot, AUTO SHOT READY after a weave;
--   and the Auto Shot clip marker on Ellesmere's public ERB_CastBar (Aimed, Multi-Shot, Sniper Shot),
--   the Combined Bar over both rows while melee and Auto Shot both cool (Swing Layout, G-NEW-6), the
--   cursor rings' Both values, the one-time migrations of the old swing settings and of the Swing
--   Layout, and the hunter option rows.
-- They plug into the engine through NS.EllesmereHunterSwingStates. Off (the default): nothing runs.
-- Hunter only (F1.4, AGENTS.md P8): other classes load nothing here.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS or not NS.GetCursorSwingClock or not NS.EllesmereSwingTimersSettings then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local WHITE,EMPTY={1,1,1},{}
local function Plain(value)
    return not (issecretvalue and issecretvalue(value)) and type(value)=='number' and value==value
end
local ERBSettings=NS.EllesmereSwingTimerSettings
-- The cached read (RP-2): the clip marker paints on every player cast event and swing edge.
local function Settings() return (NS.EllesmereSwingStateSettings or NS.EllesmereSwingTimersSettings)() end
local HS={}
NS.EllesmereHunterSwingStates=HS

-- Old keys: our refinements once lived in Ellesmere's own swingTimer table, and briefly in
-- FHKEllesmereDB.hunterSwing. Copied once per profile (F4.RF-BF2); Ellesmere's table stays as it is.
local CARRY={'hunterMode','showMeleeReady','showRetry','fhkActiveRowOnly','fhkClipMarker'}
-- One Swing Layout for the bar and the cursor rings (G-NEW-6 3.4). Once per profile (the profile marker
-- swingLayoutReconciled is the gate, a stamp no Reset clears, NS.EllesmereProfileStamps; the character flag swingLayoutMigrated is this character's version
-- record), and never over a Combined Bar already chosen: with the rings on in a Both layout, the rings
-- as seen win. swingCursor.mode is never written, and merged never is.
function HS.MigrateLayout()
    local db=FHKEllesmereDB
    if type(db)~='table' then return end
    if not db.swingLayoutReconciled then
        local s=NS.EllesmereSwingTimersSettings()
        local cur=type(db.swingCursor)=='table' and db.swingCursor or nil
        local mode=cur and (cur.mode=='both' and 'combined' or cur.mode)
        -- LT-056 (F4.RR-12, RT-02): rings that are off count too while the profile has no Swing Layout of its own
        -- (rawget: the default sits behind __index), so a saved Separate is not read as Combined later.
        local rings=cur and (cur.enabled==true or rawget(s,'hunterMode')==nil)
        if s.hunterMode~='merged' and rings and (mode=='combined' or mode=='separate') and s.hunterMode~=mode then
            s.hunterMode=mode
        end
        db.swingLayoutReconciled=true
    end
    if not db.swingLayoutMigrated then db.swingLayoutMigrated=true end
end
-- The legacy copy (once per profile). RT-01 (readiness F1-B2 SET): the swingTimers table is the shared
-- profile's, so a key is carried only while the profile has no value of its own (rawget: the defaults sit
-- behind __index), and the Swing Layout reconcile runs after it. A never-migrated alt logging in no longer
-- overwrites a Swing Layout the player chose, nor undoes the reconcile.
-- XV-F-01 (F4.RF-BF2): the copy is stamped on the profile (swingTimersCopied, a version flag no Reset clears:
-- NS.EllesmereProfileStamps);
-- the old character flag swingTimersMigrated is still read (and written as this character's record), so a character
-- that copied before never runs again. Every timer write, like the CARRY keys, lands only while the profile has no
-- value of its own (rawget), so a profile migrated before the stamp existed is never rewritten by a new character.
-- F4.RF-MIG: both run on the migration runner (Bootstrap.lua 2b) at login, the copy first. The copy is a character
-- migration (its gate was always the character flag): it returns false (no stamp) until Ellesmere's swing timer table
-- or the old hunterSwing table is there; the reconcile is a profile migration. Both keep their old markers.
local function Fill(t,k,v) if rawget(t,k)==nil then t[k]=v end end
local function MigrateLegacy(db)
    if type(db)~='table' or rawget(db,'swingTimersMigrated') then return end
    local old=type(rawget(db,'hunterSwing'))=='table' and rawget(db,'hunterSwing') or nil
    local erb=ERBSettings()
    if not old and not erb then return false end
    rawset(db,'swingTimersMigrated',true)
    if db.swingTimersCopied then return end
    db.swingTimersCopied=true
    local src=old or erb
    local s=NS.EllesmereSwingTimersSettings()
    local used=false
    for _,k in ipairs(CARRY) do if src[k]~=nil then used=true;Fill(s,k,src[k]) end end
    for _,k in ipairs({'fhkLatencyZone','fhkSparkColors'}) do if src[k]~=nil then used=true end end
    local on=old and old.enabled==true or (not old and used and erb and erb.enabled==true)
    if on then Fill(s.timers.melee,'enabled',true);Fill(s.timers.ranged,'enabled',true) end
    if src.fhkLatencyZone==true then Fill(s.timers.ranged,'latency',true) end
    if src.fhkSparkColors==true then
        local own=type(src.fhkSpark)=='table' and src.fhkSpark or {}
        local d=NS.Colours or {}
        local function C(c,f) if type(c)=='table' and type(c[1])=='number' then return {r=c[1],g=c[2],b=c[3],a=1} end return {r=f[1],g=f[2],b=f[3],a=1} end
        Fill(s.timers.ranged,'sparkColour',C(own.ranged,d.shoot or {.25,.84,.66}))
        Fill(s.timers.melee,'sparkColour',C(own.main,d.melee or {199/255,135/255,1}))
        Fill(s.timers.off,'sparkColour',C(own.off,{.96,.945,.925}))
    end
    if old then
        for _,kind in ipairs({'melee','ranged'}) do
            local t=s.timers[kind]
            for _,k in ipairs({'height','opacity','borderSize','textSize','textOutline'}) do if old[k]~=nil then Fill(t,k,old[k]) end end
            if type(old.width)=='number' and old.width>0 then Fill(t,'width',old.width) end
        end
    end
    NS.EllesmereSwingTimersSettings()
end
NS.RegisterMigration{id='swing.legacyCopy',scope='char',login=true,run=MigrateLegacy}
-- Every hunter keeps its own reconcile record (swingLayoutMigrated, read by nothing), as when each login ran the body.
NS.RegisterMigration{id='swing.layoutRecord',scope='char',login=true,run=function(db) rawset(db,'swingLayoutMigrated',true) end}
NS.RegisterMigration{id='swing.layoutReconcile',scope='profile',login=true,run=function() HS.MigrateLayout() end}
-- Each swing sync (login, a profile switch, an Ellesmere apply) runs what is still pending: the copy waits for
-- Ellesmere's swing timer table.
function HS.Migrate() NS.RunMigrations() end
NS.MigrateEllesmereSwingTimers=HS.Migrate

------------------------------------------------------------------------------
-- The hunter states
------------------------------------------------------------------------------
local RealMeleeSwing=NS.EllesmereRealMeleeSwing
-- Target range through the shared 0.1 s sample (Companion) when it is loaded.
local function TargetRange()
    local get=NS.GetEllesmereRangeSample or NS.GetUnitRange
    return get and get('target')
end
local function RangedActionable()
    local range=TargetRange()
    local s=range and range.state
    return s==nil or s=='shoot' or s=='unknown'
end
local function Quiet() return NS.Colours and NS.Colours.quiet or {.25,.26,.29} end
local function Busy(finish,now) return Plain(finish) and finish>now end
-- Main Hand row while melee cools: BOTH CD (a melee swing during a weave also restarted the bow).
-- Raptor Strike Queue is retired (audit A2 / D3): Ellesmere paints a queued Raptor Strike on its own Main Hand row
-- (9.4 to 9.5.5@588483b9: Highlight Queued Attacks; later main: Attack State); a link row in the section opens it.
function HS.MeleeBusy(s,now,bright)
    local _,_,rEnd=NS.GetCursorSwingClock('ranged')
    if s.hunterMode~='separate' and Busy(rEnd,now) then return 'BOTH CD',bright.blocked or Quiet() end
end
-- Ranged row: CAST while Auto Shot aims, RETRY for the half second after it fails quietly, and
-- AUTO SHOT READY when the bow frees first after a weave (only with Auto Shot off: on, it fires).
function HS.RangedState(s,now,shooting,swinging,bright)
    if s.showRetry and NS.GetAutoShotCue then
        local cue,_,_,cueEnd=NS.GetAutoShotCue()
        if (cue=='cast' or cue=='retry') and Busy(cueEnd,now) then return cue=='retry' and 'RETRY' or 'CAST',bright[cue] or WHITE end
    end
    local _,_,rEnd=NS.GetCursorSwingClock('ranged')
    if Busy(rEnd,now) or shooting or s.fhkActiveRowOnly then return nil end
    local _,mDuration,mEnd=NS.GetCursorSwingClock('melee')
    if Busy(mEnd,now) and (swinging or RealMeleeSwing(mDuration)) then
        return 'AUTO SHOT READY',RangedActionable() and bright.ranged or Quiet()
    end
end

-- The cursor rings' Both values for a hunter (G-NEW-6 3.4; SwingCursor.lua RingMode): Both - Separate is
-- hunterMode 'separate', Both - Combined is 'combined' or 'merged'.
function HS.RingBoth() return Settings().hunterMode=='separate' and 'separate' or 'combined' end
-- Choosing a Both value on the rings writes Swing Layout; Combined keeps a Combined Bar. Returns the
-- Both value the rings now draw.
function HS.SetRingBoth(v)
    local s=NS.EllesmereSwingTimersSettings()
    if v=='separate' then s.hunterMode='separate' elseif s.hunterMode~='merged' then s.hunterMode='combined' end
    NS.SyncEllesmereSwingTimers()
    return HS.RingBoth()
end
HS.RING_MODE_TIP='Which swing clocks get a ring. Combined shares one area; Separate always draws both rings. For a hunter the two Both choices follow Swing Layout under Swing Timers: Separate draws two rings, Both CD Label and Combined Bar share one area.'

------------------------------------------------------------------------------
-- Combined Bar (G-NEW-6, reading A): while a real melee swing and Auto Shot both cool, one bar of ours
-- covers Ellesmere's swing rows and counts to the first free attack, then the rows show again.
-- Swing Layout 'merged' only: any other layout reaches the first line of PaintMerged and returns.
-- Our frame is a child of Ellesmere's public ERB_SwingTimerFrame (Tier A); the engine's ST_Apply
-- post-hook (TIER_C.md C6) and the shared clocks drive it; nothing of Ellesmere's is written or hidden.
------------------------------------------------------------------------------
-- Ellesmere's Movement Guide (swingTimer.moveGuide: 'off', 'segments' or 'windup'; upstream main past
-- 9.5.5@588483b9) is on: a plain saved-key read (TIER_C.md section 6 R11). Absent or not a string (588483b9 and
-- older, a damaged value): off, and the Combined Bar draws as before.
function HS.GuideOn(cfg)
    if cfg==nil and ERBSettings then cfg=ERBSettings() end
    local v=type(cfg)=='table' and cfg.moveGuide
    return type(v)=='string' and not (issecretvalue and issecretvalue(v)) and v~='off'
end
local CS_TOP={firstReadyEdge=false,showTime=false,alpha=1,plantPhase=false}
local function CSValidate(t)
    for _,k in ipairs({'firstReadyEdge','showTime','plantPhase'}) do local v=rawget(t,k);if v~=nil and type(v)~='boolean' then t[k]=nil end end
    local a=rawget(t,'alpha');if a~=nil and not (Plain(a) and a>=0 and a<=1) then t.alpha=nil end
end
-- FHKEllesmereDB.combinedSwing (per profile; outside swingTimers, so the Swing States Reset keeps it).
local function CombinedSettings()
    if NS.Settings then return NS.Settings('combinedSwing',CS_TOP,CSValidate) end
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local t=FHKEllesmereDB.combinedSwing
    if type(t)~='table' then t={};FHKEllesmereDB.combinedSwing=t end
    if getmetatable(t)==nil then setmetatable(t,{__index=CS_TOP}) end
    for k,d in pairs(CS_TOP) do local v=rawget(t,k);if v~=nil and type(v)~=type(d) then t[k]=nil end end
    CSValidate(t)
    return t
end
NS.EllesmereCombinedSwingSettings=CombinedSettings
local WHITE8='Interface\\Buttons\\WHITE8x8'
local SPARK='Interface\\AddOns\\EllesmereUI\\media\\cast_spark.tga' -- the spark Ellesmere's swing rows use
local function Num(v,d) if Plain(v) then return v end return d end
local function MergedColour() return NS.Colours and NS.Colours.mergedSwing or Quiet() end
local function BarTexture(cfg)
    if type(EUI.ResolveTexturePath)~='function' then return WHITE8 end
    local ok,path=pcall(EUI.ResolveTexturePath,NS.EUIGlobal and NS.EUIGlobal('_ERB_BarTextures','table'),cfg.texture,WHITE8)
    return ok and type(path)=='string' and path or WHITE8
end
local DIR=Enum and Enum.StatusBarTimerDirection
local INTERP=Enum and Enum.StatusBarInterpolation
local function CanDraw() return DIR and INTERP and C_DurationUtil and type(C_DurationUtil.CreateDuration)=='function' end
local mb,styled,placedOn,lvl
local mergedFrom,hold,holdStart,armS,armE,edgeAt
local bothEnd,bothLast -- the Combined Bar both segment: its end while showing, and the last end (Plant waits for it; fix 8)
local bR,bG,bB,bA,bSize
local function BuildBar(shell)
    if mb then return mb end
    local f=CreateFrame('Frame',nil,shell);f:EnableMouse(false);f:Hide()
    f.under=f:CreateTexture(nil,'BACKGROUND');f.under:SetAllPoints(f)
    f.clip=CreateFrame('Frame',nil,f)
    if f.clip.SetClipsChildren then f.clip:SetClipsChildren(true) end
    f.fill=CreateFrame('StatusBar',nil,f.clip);f.fill:SetAllPoints(f.clip);f.fill:SetMinMaxValues(0,1);f.fill:SetValue(0)
    f.dur=C_DurationUtil.CreateDuration()
    f.spark=f.fill:CreateTexture(nil,'OVERLAY',nil,1);f.spark:SetTexture(SPARK);f.spark:SetBlendMode('ADD');f.spark:Hide()
    f.border=CreateFrame('Frame',nil,f);f.border:SetAllPoints(f)
    f.textFrame=CreateFrame('Frame',nil,f);f.textFrame:SetAllPoints(f)
    f.text=f.textFrame:CreateFontString(nil,'OVERLAY');f.time=f.textFrame:CreateFontString(nil,'OVERLAY')
    mb=f
    return f
end
-- The border: Ellesmere's border keys through its public ApplyBorderStyle (Tier A), re-applied only on
-- a change. size differs from Ellesmere's Border Size only for First Ready Edge's own 1 px edge.
local function Border(f,cfg,r,g,b,a,size)
    if bR==r and bG==g and bB==b and bA==a and bSize==size then return end
    bR,bG,bB,bA,bSize=r,g,b,a,size
    if type(EUI.ApplyBorderStyle)~='function' then return end
    local own=Num(cfg.borderSize,0)
    local tex=size==own and cfg.borderTexture or 'solid'
    local px=size==own and type(EUI.BorderPx)=='function' and EUI.BorderPx(cfg.borderSizePx,size,tex) or nil
    pcall(EUI.ApplyBorderStyle,f.border,size,r,g,b,a,tex,cfg.borderTextureOffset,cfg.borderTextureOffsetY,
        cfg.borderTextureShiftX,cfg.borderTextureShiftY,'resourcebars',size,nil,px)
end
-- Ellesmere's look, read on each ST_Apply (its options call it): texture, background (opaque here),
-- border, corners, text size, spark and fill direction. Our colour: token mergedSwing times Merged Opacity.
local function Style(f,cfg,s,cs,main,ranged)
    styled,armS,armE,bR=true,nil,nil,nil
    lvl=math.max(main:GetFrameLevel() or 0,ranged:GetFrameLevel() or 0)+8
    f:SetFrameLevel(lvl);f.clip:SetFrameLevel(lvl+1);f.textFrame:SetFrameLevel(lvl+2)
    f.border:SetFrameLevel(cfg.borderBehind and lvl-1 or lvl+2)
    f.under:SetColorTexture(Num(cfg.bgR,0),Num(cfg.bgG,0),Num(cfg.bgB,0),1)
    local bs=Num(cfg.borderSize,0)
    local inset=bs>0 and EUI.PP and Num(EUI.PP.mult,0) or 0
    f.clip:ClearAllPoints();f.clip:SetPoint('TOPLEFT',f,'TOPLEFT',inset,-inset);f.clip:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',-inset,inset)
    f.fill:SetStatusBarTexture(BarTexture(cfg))
    local c=MergedColour()
    f.fill:SetStatusBarColor(c[1],c[2],c[3],Num(cs.alpha,1))
    local tex=f.fill.GetStatusBarTexture and f.fill:GetStatusBarTexture()
    f.spark:ClearAllPoints();f.spark:SetWidth(8)
    if tex then f.spark:SetPoint('TOP',tex,'TOPRIGHT',0,0);f.spark:SetPoint('BOTTOM',tex,'BOTTOMRIGHT',0,0) end
    f.spark:SetShown(cfg.showSpark==true)
    local radius=Num(cfg.cornerRadius,0)
    if type(EUI.RoundCorners)=='function' then
        if radius>0 then pcall(EUI.RoundCorners,f,radius,{roots={f.clip},textures={f.under},border=f.border,clip=f.clip,style=cfg.borderTexture or 'solid'})
        else pcall(EUI.RoundCorners,f,0) end
    end
    local size=Num(cfg.textSize,11)
    for _,fs in ipairs({f.text,f.time}) do
        if NS.ApplyEllesmereIndicatorText then NS.ApplyEllesmereIndicatorText(fs,size,s.textOutline,'resourceBars')
        else fs:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE') end
    end
    f.text:ClearAllPoints()
    if s.textAlign=='left' then f.text:SetPoint('LEFT',f,'LEFT',4+s.textX,s.textY)
    elseif s.textAlign=='right' then f.text:SetPoint('RIGHT',f,'RIGHT',-4+s.textX,s.textY)
    else f.text:SetPoint('CENTER',f,'CENTER',s.textX,s.textY) end
    f.text:SetAlpha(s.textAlpha)
    f.time:ClearAllPoints();f.time:SetPoint('RIGHT',f,'RIGHT',-4,0)
end
-- The fill, armed on the engine's timer (no Lua per frame); re-armed only when the span changed.
local function Arm(f,start,finish,deplete)
    if armS==start and armE==finish then return true end
    local d=Plain(start) and Plain(finish) and finish-start
    if not d or d<=0 or d>=math.huge then return false end
    armS,armE=start,finish
    f.dur:SetTimeFromStart(start,d)
    f.fill:SetTimerDuration(f.dur,INTERP.Immediate,deplete and DIR.RemainingTime or DIR.ElapsedTime)
    return true
end
-- The split lands on the edge: one timer per new edge (GN6S-15), with one function, beside the 0.1 s job.
local function EdgeFire()
    if edgeAt and GetTime()>=edgeAt then edgeAt=nil;if NS.RefreshEllesmereSwingStates then NS.RefreshEllesmereSwingStates() end end
end
local function ScheduleEdge(finish,now)
    if edgeAt==finish then return end
    edgeAt=finish
    if C_Timer and type(C_Timer.After)=='function' then C_Timer.After(math.max(0,finish-now),EdgeFire) end
end
-- LT-092 (F3.1e / F3.2a): the Combined Bar for the dev kit's shot watch list (read only; nil until first made).
function HS.MergedFrame() return mb end
local function HideBar()
    mergedFrom,hold,holdStart,armS,armE,edgeAt,bothEnd=nil,nil,nil,nil,nil,nil,nil
    if mb and mb:IsShown() then mb:Hide() end
end
HS.HideMerged=HideBar
-- Called by the engine on every update (a clock notify, the 0.1 s job, a sync): returns merged (our
-- row labels hide) and shown (the bar shows: keep the job). Merged: both clocks cool with a real melee
-- swing (0.5 s or more: an Auto Shot's 0.1 s touch never merges); the bar covers the stack from the
-- merge to min(melee end, Auto Shot end). At a melee-first split with no Ranged echo seen this session,
-- or a ranged-first split while Ellesmere's Main Hand row was restarted by a touch (main ends before
-- melee), the bar holds the part still cooling on its own row (scope 3.3).
local function PaintMergedBar(s,now,main,ranged,unlocked)
    if s.hunterMode~='merged' then if mb then HideBar() end;return false,false end
    local cfg=ERBSettings()
    -- UR5-3 (CUT-F1, F4_CUT_LIST H16; scopes/UR5-3-combined-bar-movement-guide.md): the bar steps aside while
    -- Ellesmere's Movement Guide is on, so its stand-still band and GO zone on the Ranged row stay in view.
    if HS.GuideOn(cfg) then if mb then HideBar() end;return false,false end
    local shell=main and main.GetParent and main:GetParent()
    if unlocked or not shell or not ranged or not cfg or not CanDraw() or not main:IsShown() or not ranged:IsShown() then HideBar();return false,false end
    local mStart,mDur,mEnd=NS.GetCursorSwingClock('melee')
    local rStart,_,rEnd=NS.GetCursorSwingClock('ranged')
    local mBusy=Busy(mEnd,now) and RealMeleeSwing(mDur)
    local rBusy=Busy(rEnd,now)
    local host,start,finish,merged
    if mBusy and rBusy then
        hold=nil
        mergedFrom=mergedFrom or now
        start,finish,host,merged=mergedFrom,math.min(mEnd,rEnd),shell,true
        bothEnd,bothLast=finish,finish
    else
        if mergedFrom then
            mergedFrom=nil
            if rBusy and not (NS.SwingRangedEchoSeen and NS.SwingRangedEchoSeen()) then hold,holdStart='ranged',rStart
            elseif mBusy then
                local _,_,mainEnd=NS.GetCursorSwingClock('main')
                if Plain(mainEnd) and mainEnd<mEnd then hold,holdStart='melee',mStart end
            end
        end
        if hold=='ranged' and rBusy and rStart==holdStart then start,finish,host=rStart,rEnd,ranged
        elseif hold=='melee' and mBusy and mStart==holdStart then start,finish,host=mStart,mEnd,main
        else HideBar();return false,false end
    end
    if not merged then bothEnd=nil end
    local f=BuildBar(shell)
    local cs=CombinedSettings()
    if not styled then Style(f,cfg,s,cs,main,ranged) end
    if placedOn~=host then f:ClearAllPoints();f:SetAllPoints(host);placedOn=host end
    if not Arm(f,start,finish,cfg.depleteFill) then HideBar();return false,false end
    -- The edge: First Ready Edge colours the border by the attack that frees first (a tie: Auto Shot;
    -- melee first out of reach: neutral); otherwise, and on a held row, Ellesmere's border colour.
    local own=Num(cfg.borderSize,0)
    if merged and cs.firstReadyEdge then
        local C=NS.Colours or EMPTY
        local c=rEnd<=mEnd and C.shoot or (NS.EllesmereMeleeActionable==nil or NS.EllesmereMeleeActionable(now)) and C.melee or C.neutral
        c=c or WHITE
        Border(f,cfg,c[1],c[2],c[3],1,own>0 and own or 1)
    else Border(f,cfg,Num(cfg.borderR,0),Num(cfg.borderG,0),Num(cfg.borderB,0),Num(cfg.borderA,1),own) end
    local text,colour
    if merged then text,colour=HS.MeleeBusy(s,now,NS.EllesmereSwingColors or EMPTY) end
    if text then
        local custom=s.textColourMode=='custom' and s.textColour
        if custom then f.text:SetTextColor(custom.r,custom.g,custom.b,1) else colour=colour or WHITE;f.text:SetTextColor(colour[1],colour[2],colour[3],1) end
        f.text:SetText(text);f.text:Show()
    else f.text:Hide() end
    local rem=finish-now
    if cs.showTime and rem>=.05 then f.time:SetFormattedText('%.1f',rem);f.time:Show() else f.time:Hide() end
    if not f:IsShown() then f:Show() end
    ScheduleEdge(finish,now)
    return merged==true,true
end
-- The Swing Timer header sample (G-NEW-6 5.2): with Combined Bar chosen, the merged bar over the sample
-- rows in Ellesmere's texture and background, BOTH CD, and the edge (Auto Shot frees first) and time if on.
local function PaintHeaderMergedBar(box,s,cfg,w,h,bright)
    local f=box.fhkMerged
    if s.hunterMode~='merged' or HS.GuideOn(cfg) then if f then f:Hide() end;return end
    if not f then
        f=CreateFrame('Frame',nil,box.rowsHost);f:EnableMouse(false)
        f.under=f:CreateTexture(nil,'BACKGROUND');f.under:SetAllPoints(f)
        f.fill=f:CreateTexture(nil,'ARTWORK');f.fill:SetPoint('TOPLEFT',f,'TOPLEFT',0,0);f.fill:SetPoint('BOTTOMLEFT',f,'BOTTOMLEFT',0,0)
        f.edge=CreateFrame('Frame',nil,f);f.edge:SetAllPoints(f)
        f.text=f:CreateFontString(nil,'OVERLAY');f.time=f:CreateFontString(nil,'OVERLAY')
        box.fhkMerged=f
    end
    local cs=CombinedSettings()
    local row=box.rows and box.rows[1]
    f:SetFrameLevel((row and row.GetFrameLevel and row:GetFrameLevel() or 0)+8)
    f:ClearAllPoints();f:SetPoint('TOPLEFT',box,'TOPLEFT',0,0);f:SetSize(w,h)
    f.under:SetColorTexture(Num(cfg.bgR,0),Num(cfg.bgG,0),Num(cfg.bgB,0),1)
    local c=MergedColour()
    f.fill:SetTexture(BarTexture(cfg));f.fill:SetVertexColor(c[1],c[2],c[3],Num(cs.alpha,1));f.fill:SetWidth(w*.62)
    local size=Num(cfg.textSize,11)
    for _,fs in ipairs({f.text,f.time}) do
        if NS.ApplyEllesmereIndicatorText then NS.ApplyEllesmereIndicatorText(fs,size,s.textOutline,'resourceBars')
        else fs:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE') end
    end
    f.text:ClearAllPoints();f.text:SetPoint('CENTER',f,'CENTER',0,0)
    local own=s.textColourMode=='custom' and s.textColour
    local tc=bright and bright.blocked or Quiet()
    if own then f.text:SetTextColor(own.r,own.g,own.b,1) else f.text:SetTextColor(tc[1],tc[2],tc[3],1) end
    f.text:SetText('BOTH CD')
    f.time:ClearAllPoints();f.time:SetPoint('RIGHT',f,'RIGHT',-4,0);f.time:SetText(cs.showTime and '1.4' or '')
    if type(EUI.ApplyBorderStyle)=='function' then
        local e=NS.Colours and NS.Colours.shoot or WHITE
        pcall(EUI.ApplyBorderStyle,f.edge,cs.firstReadyEdge and 1 or 0,e[1],e[2],e[3],1,'solid')
    end
    f:Show()
end

------------------------------------------------------------------------------
-- Show Plant Phase (H-NEW-9 Amendment A, F7.H9-A; player report PR-1, 2026-10-17). One bar of ours laid exactly over
-- Ellesmere's Ranged row while Auto Shot is on, in two phases: Move (the swing counting down, Ellesmere's Ranged color and
-- fill direction), then Plant (the plantPhase token, filling through the final plant seconds until the shot fires).
-- Strip rule: while Ellesmere's Movement Guide is on (HS.GuideOn, R11) Ellesmere draws the phases on its own row, so
-- ours keeps only the first-shot windup, which it does not draw. Our frame (Tier A); nothing of Ellesmere's written.
-- Off (the default) or Hunter Swing States off: no frame, no event, no movement edge, no timer.
------------------------------------------------------------------------------
local pb,pbStyled,pbHost,pbPlace,pbBase,pbS,pbE,pbPhase,pbLevel,pbEdge,pbIgnoreAlpha,plantMove
local PLANT_GOLD={1,.82,0}
local function PlantColour() return NS.Colours and NS.Colours.plantPhase or PLANT_GOLD end
-- /fhkplantdebug (player, 2026-10-18: "we need a debug ... to capture what is firing"): while on, each plant check prints
-- why the bar shows or hides, once per change of reason. Off: one upvalue test per check.
local pTrace,pWhy=false,nil
local function S(v) if v==nil then return "nil" end if type(v)=='boolean' then return tostring(v) end return Plain(v) and tostring(v) or "secret" end
local function PT(why) if pTrace and why~=pWhy then pWhy=why;print("|cffd4a017FHK plant|r "..why) end end
-- F7.H9-A fix 7 (player report 2026-10-18): Move ends at swing end MINUS the plant seconds, not at swing end.
-- First-shot windup starts on Auto Shot start (or its spell 75 cast-start event). Moving empties Plant; each stop inside
-- the plant window restarts the full fill. A completed fill holds until the actual shot, never inventing a shot event.
-- Only plain events and durations are kept; failed-quiet retry cues cannot hide a windup the player needs to finish.
-- Approach after Shot Window 0.3.1 by jonlipin (MIT): our own code, nothing copied.
-- Off: PlantTrack(nil) clears all of it; nothing is read or kept.
local pAuto,pAutoAt,pShot,pSwingAt,pDur=false,nil,nil,nil,nil
local pMoving,pStopAt=false,nil
local function ReadAuto()
    local fn=C_Spell and C_Spell.IsAutoRepeatSpell
    if type(fn)~='function' then return false end
    local ok,on=pcall(fn,75)
    return ok and not (issecretvalue and issecretvalue(on)) and on==true
end
local function PlantTrack(event,now,kind,dur,echo)
    if event==nil then pAuto,pAutoAt,pShot,pSwingAt,pDur,pMoving,pStopAt=false,nil,nil,nil,nil,false,nil;bothLast=nil;return end
    if event=='PLAYER_STARTED_MOVING' then pMoving=true
    elseif event=='PLAYER_STOPPED_MOVING' then pMoving,pStopAt=false,now
    elseif event=='START_AUTOREPEAT_SPELL' or event=='UNIT_SPELLCAST_START' then
        if not pAuto or (pShot and not pSwingAt) then
            pAuto,pAutoAt,pShot=true,now,nil
            if pSwingAt and pDur and pSwingAt+pDur<=now then pSwingAt=nil end
        end
    elseif event=='STOP_AUTOREPEAT_SPELL' then pAuto,pAutoAt,pShot=false,nil,nil
    elseif event=='PLAYER_ENTERING_WORLD' then pAuto,pAutoAt,pShot,pSwingAt,pDur=ReadAuto(),now,nil,nil,nil
    elseif event=='PLAYER_SWING' then
        if kind=='ranged' and not echo and Plain(dur) and dur>0 then pSwingAt,pDur,pShot=now,dur,now end
    elseif event=='UNIT_ATTACK_SPEED' then
        local rs,rd
        if NS.GetCursorSwingClock then rs,rd=NS.GetCursorSwingClock('ranged') end
        if pSwingAt and Plain(rs) and Plain(rd) and rd>0 then pSwingAt,pDur=rs,rd end
    elseif event=='UNIT_SPELLCAST_SUCCEEDED' then
        if pAuto and not (pSwingAt and now-pSwingAt<.3) then
            -- The shot fired without a plain PLAYER_SWING: a new swing of the last known length, or none known yet.
            pShot=now
            pSwingAt=pDur and now or nil
        end
    end
end
-- The swing end and its length (nil when unknown), for the debug and the dev kit.
function HS.PlantPredicted() return pSwingAt and pDur and pSwingAt+pDur or nil,pDur end
-- The phase now: phase, fill start, fill end, the time shown, the next edge; nil hides our bar. guide: Movement Guide on.
function HS.PlantPhase(now,guide)
    if not pAuto or not Plain(now) then if pTrace then PT("hidden: Auto Shot not on (no START_AUTOREPEAT_SPELL)") end;return nil end
    local swingEnd=pSwingAt and pDur and pSwingAt+pDur
    if guide and pShot then if pTrace then PT("hidden: Movement Guide draws the shots after the first") end;return nil end
    local secs=NS.GetPlantSeconds and NS.GetPlantSeconds(now) or .5
    local plantStart=swingEnd and math.max(pSwingAt,swingEnd-secs)
    -- The player's clarified flow: show the complete ranged cycle with its final plant zone marked. A stationary
    -- player enters Plant at the boundary; moving in that zone keeps the ranged bar until the next stop.
    if plantStart and (now<plantStart or pMoving) then
        return 'move',pSwingAt,swingEnd,swingEnd,now<plantStart and plantStart or nil
    end
    -- A shot fired but its swing time is not known (secret, no earlier shot): nothing to wait on, so no Plant until the next press.
    if pShot and not swingEnd then if pTrace then PT("hidden: shot fired, swing time unknown") end;return nil end
    -- Fix 8 (player, 2026-10-18): the Combined Bar both segment blocks Plant; its fill starts when that segment ends.
    if bothEnd and bothEnd>now then return nil end
    if pMoving then return 'plant' end -- moving: the bar is empty
    local from=math.max(plantStart or 0,pAutoAt or 0,pStopAt or 0,bothLast or 0)
    return 'plant',from,from+secs,from+secs
end
local function HidePlant()
    pbS,pbE,pbPhase,pbEdge=nil,nil,nil,nil
    if pb and pb:IsShown() then pb:Hide() end
end
local function PlantEdgeFire()
    if pbEdge and GetTime()>=pbEdge then pbEdge=nil;if NS.RefreshEllesmereSwingStates then NS.RefreshEllesmereSwingStates() end end
end
-- The bar itself is the StatusBar, so its underlay, fill and the due texture keep their draw layers on one level.
local function BuildPlant(shell)
    if pb then return pb end
    local f=CreateFrame('StatusBar',nil,shell);f:EnableMouse(false);f:Hide();f:SetMinMaxValues(0,1);f:SetValue(0)
    f.under=f:CreateTexture(nil,'BACKGROUND');f.under:SetAllPoints(f)
    f.zone=f:CreateTexture(nil,'OVERLAY',nil,1);f.zone:Hide()
    f.solid=f:CreateTexture(nil,'ARTWORK',nil,1);f.solid:SetAllPoints(f);f.solid:Hide()
    f.dur=C_DurationUtil.CreateDuration()
    f.border=CreateFrame('Frame',nil,f);f.border:SetAllPoints(f)
    f.textFrame=CreateFrame('Frame',nil,f);f.textFrame:SetAllPoints(f)
    f.text=f.textFrame:CreateFontString(nil,'OVERLAY');f.time=f.textFrame:CreateFontString(nil,'OVERLAY')
    pb=f
    return f
end
local function PaintPlantZone(f,cfg,phase,now)
    if phase~='move' then if f.zone:IsShown() then f.zone:Hide() end;return end
    local _,duration=HS.PlantPredicted()
    if not duration then f.zone:Hide();return end
    local secs=NS.GetPlantSeconds and NS.GetPlantSeconds(now) or .5
    local width=Num(cfg.width,220)*math.min(1,secs/duration)
    local right=cfg.depleteFill~=true
    if f.zoneWidth~=width or f.zoneRight~=right then
        f.zoneWidth,f.zoneRight=width,right
        f.zone:ClearAllPoints()
        f.zone:SetPoint(right and 'TOPRIGHT' or 'TOPLEFT',f,right and 'TOPRIGHT' or 'TOPLEFT',0,0)
        f.zone:SetPoint(right and 'BOTTOMRIGHT' or 'BOTTOMLEFT',f,right and 'BOTTOMRIGHT' or 'BOTTOMLEFT',0,0)
        f.zone:SetWidth(width)
    end
    local c=PlantColour()
    if f.zoneR~=c[1] or f.zoneG~=c[2] or f.zoneB~=c[3] then
        f.zoneR,f.zoneG,f.zoneB=c[1],c[2],c[3]
        f.zone:SetColorTexture(c[1],c[2],c[3],1)
    end
    if not f.zone:IsShown() then f.zone:Show() end
end
-- Ellesmere's look, read on each ST_Apply: texture, background (opaque here), border, text size.
local function PlantStyle(f,cfg,s,row)
    pbStyled,pbS,pbE,pbPhase,pbLevel,pbPlace=true,nil,nil,nil,nil,nil
    pbBase=row.GetFrameLevel and row:GetFrameLevel() or 0
    f.under:SetColorTexture(Num(cfg.bgR,0),Num(cfg.bgG,0),Num(cfg.bgB,0),1)
    local tex=BarTexture(cfg)
    f:SetStatusBarTexture(tex);f.solid:SetTexture(tex)
    if type(EUI.ApplyBorderStyle)=='function' then
        pcall(EUI.ApplyBorderStyle,f.border,Num(cfg.borderSize,0),Num(cfg.borderR,0),Num(cfg.borderG,0),Num(cfg.borderB,0),Num(cfg.borderA,1),cfg.borderTexture or 'solid')
    end
    local size=Num(cfg.textSize,11)
    for _,fs in ipairs({f.text,f.time}) do
        if NS.ApplyEllesmereIndicatorText then NS.ApplyEllesmereIndicatorText(fs,size,s.textOutline,'resourceBars')
        else fs:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE') end
    end
    f.text:ClearAllPoints();f.text:SetPoint('CENTER',f,'CENTER',0,0);f.text:SetTextColor(1,1,1,1);f.text:SetText('Plant')
    f.time:ClearAllPoints();f.time:SetPoint('RIGHT',f,'RIGHT',-4,0);f.time:SetTextColor(1,1,1,1)
end
-- Where the bar sits. Ellesmere shows its Ranged row only once the slot can swing, and in combat the speed read is secret,
-- so on the first shot of a session the row can still be hidden (not laid out: no size, stale points; F7.H9-A fix 1,
-- player report 2026-10-18). Then the bar takes the row's slot itself: one row under the Main Hand row (or the shell top),
-- Ellesmere's width, height and spacing, so it is where the row appears at the first swing. Nothing of Ellesmere's is
-- shown, hidden or moved; our own frame only, no position of our own (P7).
local function PlantPlace(f,cfg,ranged,main,hidden)
    local key=not hidden and 'row' or (main and main:IsShown() and 'main' or 'top')
    if pbPlace==key and pbHost==ranged then return end
    pbPlace,pbHost=key,ranged
    f:ClearAllPoints()
    if key=='row' then f:SetAllPoints(ranged);return end
    f:SetSize(Num(cfg.width,220),Num(cfg.height,12))
    if key=='main' then f:SetPoint('TOPLEFT',main,'BOTTOMLEFT',0,-Num(cfg.rowSpacing,0))
    else f:SetPoint('TOPLEFT',ranged:GetParent(),'TOPLEFT',0,0) end
end
-- Returns true while its time text needs the engine's 0.1 s job (Ellesmere's Show Time on, a fill running).
local function PaintPlant(s,now,ranged,unlocked,main)
    if CombinedSettings().plantPhase~=true then if pTrace then PT("hidden: Show Plant Phase off") end;if pb then HidePlant() end;return false end
    local cfg=ERBSettings()
    local shell=ranged and ranged.GetParent and ranged:GetParent()
    if unlocked or not shell or not cfg or not CanDraw() then
        if pTrace then PT("hidden: "..(unlocked and "unlock mode" or not ranged and "Ellesmere Ranged row not found" or not shell and "no swing shell" or not cfg and "no Resource Bars settings" or "cannot draw")) end
        HidePlant();return false
    end
    local phase,start,finish,shot,edge=HS.PlantPhase(now,HS.GuideOn(cfg))
    if not phase then HidePlant();return false end
    if pTrace then PT("shown: "..phase..(ranged:IsShown() and " over the Ranged row" or " in the hidden Ranged slot")) end
    local f=BuildPlant(shell)
    if not pbStyled or pbHost~=ranged then PlantStyle(f,cfg,s,ranged) end
    PlantPlace(f,cfg,ranged,main,not ranged:IsShown())
    PaintPlantZone(f,cfg,bothEnd and bothEnd>now and 'both' or phase,now) -- no zone inside the both segment
    -- Ellesmere hides its idle shell with alpha 0 (SharedHelpers SetElementVisibility, 9.5.5@588483b9:78), not Hide.
    -- Before the first swing Plant is active while the shell is idle. With Always visibility, only our Plant ignores
    -- that inherited alpha; other visibility modes still follow the shell. No Ellesmere frame or setting is changed.
    local ignoreAlpha=phase=='plant' and cfg.hideWhenIdle==true and (cfg.visibility==nil or cfg.visibility=='always')
    if pbIgnoreAlpha~=ignoreAlpha then pbIgnoreAlpha=ignoreAlpha;f:SetIgnoreParentAlpha(ignoreAlpha) end
    -- Move: under the Combined Bar (row + 8) and over Ellesmere's row (its border and text sit at row + 5); the plant
    -- over the Combined Bar, so the plant reads during a weave too.
    local level=pbBase+(phase=='move' and 6 or 11)
    if pbLevel~=level then pbLevel=level;f:SetFrameLevel(level);f.border:SetFrameLevel(level+1);f.textFrame:SetFrameLevel(level+1) end
    local timed=start~=nil
    if timed and (pbS~=start or pbE~=finish or pbPhase~=phase) then
        pbS,pbE=start,finish
        f.dur:SetTimeFromStart(start,finish-start)
        f:SetTimerDuration(f.dur,INTERP.Immediate,phase=='move' and cfg.depleteFill==true and DIR.RemainingTime or DIR.ElapsedTime)
    elseif not timed and pbS~=false then pbS,pbE=false,nil;f:SetValue(0) end -- plant while moving: empty
    -- Moving in the plant phase: the fill is hidden by its alpha, so an engine timer that keeps driving the bar after
    -- SetValue(0) still shows empty (readiness F1-B22 RS-1 / RU-1).
    local key=phase..(timed and "" or "-empty")
    if pbPhase~=key then
        pbPhase=key
        local r,g,b
        if phase=='move' then r,g,b=Num(cfg.rR,.267),Num(cfg.rG,.729),Num(cfg.rB,.898)
        else local c=PlantColour();r,g,b=c[1],c[2],c[3] end
        f:SetStatusBarColor(r,g,b,timed and 1 or 0)
        f.text:SetShown(phase~='move')
    end
    local clock=timed and (phase=='plant' and now<finish or phase=='move' and cfg.showTime==true)
    local rem=clock and shot-now
    if rem and rem>=.05 then f.time:SetFormattedText('%.1f',rem);f.time:Show() elseif f.time:IsShown() then f.time:Hide() end
    if not f:IsShown() then f:Show() end
    if edge and edge>now and pbEdge~=edge then
        pbEdge=edge
        if C_Timer and type(C_Timer.After)=='function' then C_Timer.After(edge-now,PlantEdgeFire) end
    end
    return clock and true or false
end
-- LT-092 pattern: the plant bar for the dev kit's watch list (read only; nil until first made).
function HS.PlantFrame() return pb end
function HS.PaintMerged(s,now,main,ranged,unlocked)
    local merged,shown=PaintMergedBar(s,now,main,ranged,unlocked)
    local timed=PaintPlant(s,now,ranged,unlocked,main)
    return merged,shown or timed
end
HS.HideMerged=function() HideBar();HidePlant() end
local function PlantMove(event,kind,dur,echo)
    -- The plain events the state runs on (fix 5): Auto Shot start and stop, the ranged PLAYER_SWING with its duration, the
    -- player's spell 75 shots and the quiet failure (the retry cue) (the clocks pass these on only after their own Plain check). Each
    -- repaints in that same event; the plant edge timer covers the rest.
    if event=='START_AUTOREPEAT_SPELL' or event=='STOP_AUTOREPEAT_SPELL' or event=='PLAYER_ENTERING_WORLD'
        or event=='PLAYER_SWING' or event=='UNIT_SPELLCAST_SUCCEEDED' or event=='UNIT_SPELLCAST_FAILED_QUIET'
        or event=='UNIT_SPELLCAST_START' or event=='UNIT_ATTACK_SPEED'
        or event=='PLAYER_STARTED_MOVING' or event=='PLAYER_STOPPED_MOVING' then
        PlantTrack(event,GetTime(),kind,dur,echo)
        if NS.RefreshEllesmereSwingStates then NS.RefreshEllesmereSwingStates() end
    end
end
local function SyncPlant(s)
    pbStyled=false
    local want=s.overlay==true and CombinedSettings().plantPhase==true and NS.SwingStatesActive~=nil and NS.SwingStatesActive()
    want=want==true
    if want~=(plantMove==true) then
        plantMove=want
        PlantTrack(nil)
        if want then
            -- Switched on mid-fight: Auto Shot already on (C_Spell.IsAutoRepeatSpell, plain-guarded) shows Plant now.
            PlantTrack('PLAYER_ENTERING_WORLD',GetTime())
            -- A ranged swing the clocks already hold (plain, still running): seeds the swing.
            local rs,rd
            if NS.GetCursorSwingClock then rs,rd=NS.GetCursorSwingClock('ranged') end
            if Plain(rs) and Plain(rd) and rs+rd>GetTime() then PlantTrack('PLAYER_SWING',rs,'ranged',rd) end
        end
        if NS.UseSwingClocks then NS.UseSwingClocks('swingPlant',want and PlantMove or nil,want or nil) end
        if want and NS.GetPlayerMovement then
            -- Seed from the clocks' plain flag (unknown or secret reads as standing).
            local m,at=NS.GetPlayerMovement()
            pMoving=m==true
            if Plain(at) then pStopAt=at end
        end
        if want and NS.RefreshEllesmereSwingStates then NS.RefreshEllesmereSwingStates() end
    end
    if not want then HidePlant() end
end
-- The header: the Ranged sample shows the plant phase half full, reading Plant, while Show Plant Phase is on.
local function PaintHeaderPlant(box,s,cfg)
    local f=box.fhkPlant
    local row=box.rows and box.rows[2]
    if CombinedSettings().plantPhase~=true or not row then if f then f:Hide() end;return end
    if not f then
        f=CreateFrame('Frame',nil,box.rowsHost);f:EnableMouse(false)
        f.under=f:CreateTexture(nil,'BACKGROUND');f.under:SetAllPoints(f)
        f.fill=f:CreateTexture(nil,'ARTWORK');f.fill:SetPoint('TOPLEFT',f,'TOPLEFT',0,0);f.fill:SetPoint('BOTTOMLEFT',f,'BOTTOMLEFT',0,0)
        f.text=f:CreateFontString(nil,'OVERLAY')
        box.fhkPlant=f
    end
    f:SetFrameLevel((row.GetFrameLevel and row:GetFrameLevel() or 0)+11)
    f:ClearAllPoints();f:SetAllPoints(row)
    f.under:SetColorTexture(Num(cfg.bgR,0),Num(cfg.bgG,0),Num(cfg.bgB,0),1)
    local c=PlantColour()
    f.fill:SetTexture(BarTexture(cfg));f.fill:SetVertexColor(c[1],c[2],c[3],1)
    local w=row.GetWidth and row:GetWidth()
    f.fill:SetWidth(Plain(w) and w>0 and w/2 or 1) -- half full, reading 0.3 (fix 6: the 0.5 s stand-still timer)
    if not f.time then f.time=f:CreateFontString(nil,'OVERLAY') end
    if NS.ApplyEllesmereIndicatorText then NS.ApplyEllesmereIndicatorText(f.text,Num(cfg.textSize,11),s.textOutline,'resourceBars')
    else f.text:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',Num(cfg.textSize,11),'OUTLINE') end
    f.text:ClearAllPoints();f.text:SetPoint('CENTER',f,'CENTER',0,0);f.text:SetTextColor(1,1,1,1);f.text:SetText('Plant')
    if NS.ApplyEllesmereIndicatorText then NS.ApplyEllesmereIndicatorText(f.time,Num(cfg.textSize,11),s.textOutline,'resourceBars')
    else f.time:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',Num(cfg.textSize,11),'OUTLINE') end
    f.time:ClearAllPoints();f.time:SetPoint('RIGHT',f,'RIGHT',-4,0);f.time:SetTextColor(1,1,1,1);f.time:SetText('0.3')
    f:Show()
end
function HS.PaintHeaderMerged(box,s,cfg,w,h,bright)
    PaintHeaderMergedBar(box,s,cfg,w,h,bright)
    PaintHeaderPlant(box,s,cfg)
end

------------------------------------------------------------------------------
-- Clip marker on Ellesmere's public cast bar
------------------------------------------------------------------------------
-- While Aimed Shot, Multi-Shot or Sniper Shot casts, a tick marks when the next Auto Shot is due (the shared ranged clock).
-- It claims nothing about what the cast does to that shot (F1.P70425-PI1; 70425 notes; probe P70425-2 settles it).
-- Sniper Shot (1310687, a 4 s cast; audit D2) joins them. Its other ranks match by name (ClippingCast).
local CLIPPERS={[19434]=true,[2643]=true,[1310687]=true}
local clip,clipHost
local function ClippingCast(id,name)
    if Plain(id) and CLIPPERS[id] then return true end
    if not (C_Spell and type(C_Spell.GetSpellName)=='function' and type(name)=='string' and not (issecretvalue and issecretvalue(name))) then return false end
    for base in pairs(CLIPPERS) do
        local ok,spell=pcall(C_Spell.GetSpellName,base)
        if ok and not (issecretvalue and issecretvalue(spell)) and spell==name then return true end
    end
    return false
end
function NS.PaintEllesmereClipMarker()
    local s=Settings()
    local bar=_G.ERB_CastBar
    local show=false
    if s.fhkClipMarker and bar and UnitCastingInfo then
        local ok,name,_,_,startMS,endMS,_,_,_,spellID=pcall(UnitCastingInfo,'player')
        local _,_,finish=NS.GetCursorSwingClock('ranged')
        if ok and Plain(startMS) and Plain(endMS) and ClippingCast(spellID,name) and Plain(finish) and endMS>startMS then
            local frac=(finish-startMS/1000)/((endMS-startMS)/1000)
            local width=bar.GetWidth and bar:GetWidth()
            if frac>0 and frac<1 and Plain(width) and width>0 then
                if clipHost~=bar then
                    if clip then clip:Hide() end
                    clip=CreateFrame('Frame',nil,bar);clip:SetAllPoints(bar);clip:EnableMouse(false)
                    if bar.GetFrameLevel then clip:SetFrameLevel((bar:GetFrameLevel() or 0)+10) end
                    clip.tick=clip:CreateTexture(nil,'OVERLAY',nil,7);clip.tick:SetColorTexture(1,1,1,1)
                    clipHost=bar
                end
                local tk=clip.tick
                tk:ClearAllPoints()
                tk:SetPoint('TOP',clip,'TOPLEFT',width*frac,0);tk:SetPoint('BOTTOM',clip,'BOTTOMLEFT',width*frac,0)
                tk:SetWidth(EUI.PP and EUI.PP.FromPixels and EUI.PP.FromPixels(2) or 2)
                local own=s.clipColour
                local c=NS.Colours and NS.Colours.shoot or {.25,.84,.66}
                if own then tk:SetVertexColor(own.r,own.g,own.b,1) else tk:SetVertexColor(c[1],c[2],c[3],1) end
                clip:Show();tk:Show();show=true
            end
        end
    end
    if not show and clip then clip:Hide() end
end
local CAST_EVENTS={'UNIT_SPELLCAST_START','UNIT_SPELLCAST_DELAYED','UNIT_SPELLCAST_STOP','UNIT_SPELLCAST_FAILED',
    'UNIT_SPELLCAST_FAILED_QUIET','UNIT_SPELLCAST_SUCCEEDED','UNIT_SPELLCAST_INTERRUPTED'}
local clipOn
local function PaintClip() NS.PaintEllesmereClipMarker() end
local function SyncClip(on)
    if on==clipOn then return end
    clipOn=on
    if NS.On then
        for _,e in ipairs(CAST_EVENTS) do if on then NS.On(e,'swingClip',PaintClip,'player') else NS.Off(e,'swingClip') end end
    end
    if NS.UseSwingClocks then NS.UseSwingClocks('swingClip',on and PaintClip or nil) end
end
-- Called by the engine's sync (SwingCursor.lua) after the rows. Ellesmere applied its look (or a
-- setting changed): the Combined Bar restyles on its next paint. A Swing Layout change redraws the
-- cursor rings (their Both follows it).
local ringLayout
function HS.Sync(s)
    styled=false
    SyncPlant(s)
    SyncClip(s.fhkClipMarker==true)
    NS.PaintEllesmereClipMarker()
    local layout=HS.RingBoth()
    if layout~=ringLayout then
        local first=ringLayout==nil
        ringLayout=layout
        if not first and NS.ApplySwingCursor then NS.ApplySwingCursor() end
    end
end

-- /fhkswingdebug: print the state on each row (player report: MELEE READY around Auto Shot).
-- The raw event log of /fhkplantdebug: the player's Auto Shot, cast and movement events, each with the time since Auto Shot
-- started, the ranged swing clock and whether the player moves (to see the first-shot windup on Forever). On the shared
-- hub under one key while the trace is on; nothing registered while off.
local pLogAt
local P_EVENTS={'START_AUTOREPEAT_SPELL','STOP_AUTOREPEAT_SPELL','CURRENT_SPELL_CAST_CHANGED','PLAYER_STARTED_MOVING',
    'PLAYER_STOPPED_MOVING','PLAYER_ENTER_COMBAT','PLAYER_LEAVE_COMBAT','PLAYER_SWING'}
local P_UNIT={'UNIT_SPELLCAST_SENT','UNIT_SPELLCAST_START','UNIT_SPELLCAST_STOP','UNIT_SPELLCAST_SUCCEEDED','UNIT_SPELLCAST_FAILED',
    'UNIT_SPELLCAST_FAILED_QUIET','UNIT_SPELLCAST_INTERRUPTED','UNIT_SPELLCAST_DELAYED'}
local function PLogEvent(event,a1,a2,a3,a4)
    local now=GetTime()
    if event=='START_AUTOREPEAT_SPELL' then pLogAt=now end
    local spell
    if event:find('^UNIT_SPELLCAST') then spell=(event=='UNIT_SPELLCAST_SENT') and a4 or a3 end
    local swing=event=='PLAYER_SWING' and ('duration='..S(a1)..' type='..S(a2)) or '-'
    local id=spell~=nil and (Plain(spell) and tostring(spell) or 'secret') or '-'
    local rS,_,rE=NS.GetCursorSwingClock and NS.GetCursorSwingClock('ranged')
    local mv=NS.GetPlayerMovement and NS.GetPlayerMovement()
    local function T(v) return Plain(v) and string.format('%.2f',v-now) or tostring(v) end
    local nx,es=HS.PlantPredicted()
    print(string.format('|cff88ccffFHK ev|r +%s %s spell=%s moving=%s rangedSwing=%s..%s next=%s swingDur=%s swing=%s',
        pLogAt and string.format('%.2f',now-pLogAt) or '?',event,id,S(mv),T(rS),T(rE),T(nx),es and string.format('%.2f',es) or 'none',swing))
end
local function PLogSet(on)
    if not NS.On then return end
    if on then
        for _,e in ipairs(P_EVENTS) do NS.On(e,'plantDebug',PLogEvent) end
        for _,e in ipairs(P_UNIT) do NS.On(e,'plantDebug',PLogEvent,'player') end
    elseif NS.OffAll then NS.OffAll('plantDebug') end
end
SLASH_FHKPLANTDEBUG1='/fhkplantdebug'
SlashCmdList.FHKPLANTDEBUG=function()
    pTrace=not pTrace;pWhy=nil;PLogSet(pTrace)
    local auto,melee=nil,nil;if NS.GetAttackState then auto,melee=NS.GetAttackState() end
    print(string.format('FHK plant debug %s: Show Plant Phase=%s, Hunter Swing States=%s, Auto Shot=%s, start=%s, plant=%s, cue=%s',
        pTrace and 'ON (each change of reason prints; type again to stop)' or 'off',S(CombinedSettings().plantPhase),
        S(NS.SwingStatesActive and NS.SwingStatesActive()),S(auto),S(NS.GetAutoRepeatStart and NS.GetAutoRepeatStart()),
        S(NS.GetPlantSeconds and NS.GetPlantSeconds(GetTime())),S(NS.GetAutoShotCue and NS.GetAutoShotCue())))
    local nx,es=HS.PlantPredicted()
    print(string.format('FHK plant debug state: Auto Shot=%s, last shot=%s, swing end=%s, swing duration=%s, now=%s',S(pAuto),S(pShot),S(nx),S(es),S(GetTime())))
    if pTrace and NS.RefreshEllesmereSwingStates then NS.RefreshEllesmereSwingStates() end
end
SLASH_FHKSWINGDEBUG1='/fhkswingdebug'
SlashCmdList.FHKSWINGDEBUG=function()
    local now=GetTime()
    local mt,_,rt=NS.EllesmereSwingStates(now)
    print(string.format('FHK swing states: main=%s ranged=%s reach=%s native=%s overlay=%s',tostring(mt),tostring(rt),
        S(NS.EllesmereMeleeActionable(now)),S(NS.EllesmereNativeSwingOn()),S(NS.SwingStatesActive and NS.SwingStatesActive())))
end

------------------------------------------------------------------------------
-- The hunter rows of SWING TIMERS (the engine lays them out): ctx carries its live settings, Set, Dep,
-- Toggle and Swatch.
------------------------------------------------------------------------------
local LAYOUTS={separate='Separate',combined='Both CD Label',merged='Combined Bar'}
function HS.OptionRows(ctx)
    local s,Set,Dep,Toggle,Swatch=ctx.s,ctx.Set,ctx.Dep,ctx.Toggle,ctx.Swatch
    local r={}
    r.clip={type='toggle',text='Auto Shot Clip Marker',
        tooltip='While Aimed Shot, Multi-Shot or Sniper Shot casts, a tick on the Ellesmere cast bar marks when the next Auto Shot is due. The swatch is its color.',
        getValue=function() return s.fhkClipMarker==true end,setValue=function(v) Set('fhkClipMarker',v==true) end}
    r.clip.swatches={Swatch('clipColour','Clip Marker Color',function() return s.fhkClipMarker~=true end,'Auto Shot Clip Marker',
        function() return NS.Colours and NS.Colours.shoot end)}
    -- Swing Layout (G-NEW-6; was Show Both On Cooldown): hunterMode keeps its old values ('combined' shows
    -- BOTH CD, 'separate' does not) and adds 'merged', the Combined Bar. The cursor rings' Both follows it.
    r.both=Dep({type='dropdown',text='Swing Layout',values=LAYOUTS,order={'separate','combined','merged'},
        tooltip='How the swing rows read while a weave cools both attacks. Separate: each row keeps its own state. Both CD Label: the Main Hand row reads BOTH CD while a melee swing during a weave has also restarted the bow. Combined Bar: one bar over the rows while melee and Auto Shot both cool, counting to the first free attack, then the rows split again. Combined Bar needs the Ellesmere Swing Timer with Main Hand and Ranged tracked, and Combine Hands with two weapons; it steps aside while the Ellesmere Movement Guide is on, so the stand-still band shows. The cursor rings\' Both follows this setting.',
        getValue=function() return s.hunterMode end,setValue=function(v) if LAYOUTS[v] then Set('hunterMode',v) end end})
    r.retry=Toggle('Auto Shot Cast / Retry','showRetry','The Ranged row reads CAST while Auto Shot aims and RETRY for the half second after it fails quietly.')
    r.weave=Toggle('Weave Ready States','fhkActiveRowOnly','MELEE READY while shooting and AUTO SHOT READY while meleeing. Off shows only the attack you are using.',true)
    -- Raptor Strike Queue is retired (audit A2): Ellesmere names a queued Raptor Strike on its melee row. UR5-1 (UR4-1, a
    -- bug fix): the row it highlights is Attack State where Ellesmere's profile carries attackState (upstream main past
    -- 9.5.5@588483b9; TIER_C.md section 6 R21), else Highlight Queued Attacks (9.4 to 9.5.5@588483b9).
    local erb=ERBSettings and ERBSettings()
    local state=type(erb)=='table' and type(erb.attackState)=='string'
    r.queue=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Raptor Strike Queue','EllesmereUIResourceBars','Swing Timer','DISPLAY',
        state and 'Attack State' or 'Highlight Queued Attacks',
        state and 'A queued Raptor Strike is shown on the Ellesmere melee swing row: Attack State (Queued Only or Full), with its color, under Display on the Resource Bars Swing Timer page. This opens it.'
            or 'A queued Raptor Strike is shown on the Ellesmere melee swing row: Highlight Queued Attacks, with its color, under Display on the Resource Bars Swing Timer page. This opens it.')
    return r
end
-- The header's two samples: {text, color, Ellesmere color key prefix}.
-- With Combined Bar the rows carry no sample text: the merged sample covers them (PaintHeaderMerged).
function HS.HeaderSamples(s,bright,QuietFn)
    local merged=s.hunterMode=='merged' and not HS.GuideOn() -- Movement Guide on: the rows show (UR5-3)
    return {{not merged and (s.hunterMode~='separate' and 'BOTH CD' or (s.showMeleeReady and 'MELEE READY')) or nil,
            s.hunterMode~='separate' and (bright.blocked or QuietFn()) or bright.melee,'mh'},
        {not merged and (s.showRetry and 'CAST' or (not s.fhkActiveRowOnly and 'AUTO SHOT READY')) or nil,s.showRetry and bright.cast or bright.ranged,'r'}}
end

-- COMBINED BAR (Resource Bars > Swing Timer, hunters; G-NEW-6 5.1). Its rows grey (N29) while Hunter
-- Swing States is off or Swing Layout is not Combined Bar, with that reason.
function NS.AddEllesmereCombinedSwingOptions(Row)
    local cs=NS.EllesmereLiveSettings and NS.EllesmereLiveSettings(CombinedSettings)
        or setmetatable({},{__index=function(_,k) return CombinedSettings()[k] end,__newindex=function(_,k,v) CombinedSettings()[k]=v end})
    local blank=NS.EllesmereKitBlank and NS.EllesmereKitBlank() or {type='label',text=''}
    local function Off() local s=Settings();return s.overlay~=true or s.hunterMode~='merged' end
    local function Why() return Settings().overlay~=true and 'Hunter Swing States' or 'This option requires Swing Layout set to Combined Bar' end
    local function Grey(c) c.disabled=Off;c.disabledTooltip=Why;return c end
    local function Sync() NS.SyncEllesmereSwingTimers() end
    local edge=Grey({type='toggle',text='First Ready Edge',
        tooltip='The Combined Bar\'s border takes the color of the attack that frees first: Melee or Shooting (a tie: Shooting; melee out of reach: gray). Off: the Ellesmere border color.',
        getValue=function() return cs.firstReadyEdge==true end,setValue=function(v) cs.firstReadyEdge=v==true;Sync() end})
    local time=Grey({type='toggle',text='Show Merged Time',tooltip='The Combined Bar shows the time until the first attack frees, on its right.',
        getValue=function() return cs.showTime==true end,setValue=function(v) cs.showTime=v==true;Sync() end})
    local alpha=Grey({type='slider',text='Merged Opacity',min=0,max=100,step=5,
        tooltip='How opaque the Combined Bar\'s fill is. Its background stays solid, so the rows under it never show through. The swatch is its color.',
        getValue=function() return math.floor(Num(cs.alpha,1)*100+.5) end,
        setValue=function(v) if Plain(v) and v>=0 and v<=100 then cs.alpha=v/100;Sync() end end})
    local swatch=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch('mergedSwing','Merged Color')
    if swatch then swatch.disabled=Off;swatch.disabledTooltip=Why;alpha.swatches={swatch} end
    -- Show Plant Phase (H-NEW-9 Amendment A): on the Ranged row in every Swing Layout, so it greys only with Hunter Swing States.
    local function NoStates() return Settings().overlay~=true end
    local plant={type='toggle',text='Show Plant Phase',
        tooltip='The Ranged swing bar marks its final half second plus latency in the plant color. Stand still in that zone and Plant takes over the bar until the shot fires. Moving cancels Plant; stopping starts its full timer again. The first shot starts with Plant. The swatch colors Plant and its zone.',
        disabled=NoStates,disabledTooltip='Hunter Swing States',
        getValue=function() return cs.plantPhase==true end,setValue=function(v) cs.plantPhase=v==true;Sync() end}
    local plantSwatch=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch('plantPhase','Plant Phase Color')
    if plantSwatch then
        plantSwatch.disabled=function() return NoStates() or cs.plantPhase~=true end
        plantSwatch.disabledTooltip=function() return NoStates() and 'Hunter Swing States' or 'Show Plant Phase' end
        plant.swatches={plantSwatch}
    end
    Row(edge,time)
    Row(alpha,plant)
    if NS.EllesmereSectionReset then
        -- F4.RR-22 (RU-05, N34): the Reset alone on the last row, never beside Merged Opacity.
        -- AGENTS P4 (F4.R360-RESETS): First Ready Edge, Show Merged Time and Show Plant Phase are switches: they stay.
        local reset=NS.EllesmereSectionReset('Combined Bar',function()
            local old=FHKEllesmereDB.combinedSwing
            FHKEllesmereDB.combinedSwing=nil
            if type(old)=='table' then FHKEllesmereDB.combinedSwing={firstReadyEdge=old.firstReadyEdge,showTime=old.showTime,plantPhase=old.plantPhase} end
            if NS.InvalidateSettings then NS.InvalidateSettings('combinedSwing') end
            local hc=FHKEllesmereDB.hunterColors
            if type(hc)=='table' then hc.mergedSwing,hc.plantPhase=nil,nil end
            if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
            Sync()
        end,'Restores Merged Opacity to 100, and Merged Color and Plant Phase Color to the Forever palette. First Ready Edge, Show Merged Time, Show Plant Phase and Swing Layout stay as they are.',
            {'First Ready Edge','Show Merged Time','Show Plant Phase'})
        reset.solo=true
        Row(reset,blank)
    end
end
