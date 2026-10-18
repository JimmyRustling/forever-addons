if EUI_CLIENT_BLOCKED then return end
-- Damage flash: the lost-health segment shows in red and drains quickly towards
-- the new value; the real fill and health text stay immediate (player request).
-- Readable values use a timed drain. Restricted (secret) values, the normal case
-- in combat, use an invisible helper bar that eases natively toward the secret
-- value; a red texture between the bar background and fill is anchored to it.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local driver=CreateFrame('Frame')
local tracked=setmetatable({}, {__mode='k'})
local active={}
local function Plain(v)
    return not (issecretvalue and issecretvalue(v)) and type(v)=='number' and v==v and math.abs(v)<math.huge
end
-- Snap the real fill at once? A choice the player made wins; unset follows Ellesmere (off).
local function Instant(cfg)
    return cfg.instantHealth==true
end
NS.EllesmereDamageTrailInstant=Instant
-- Damage Flash starts off for everyone (options review 3 M2; F1.2). An older version stored
-- enabled=true for everyone: unchosen, that value goes back to the default.
local function On(s)
    return s.enabled==true
end
NS.EllesmereDamageTrailOn=function(kind) return On(NS.EllesmereDamageTrailSettings(kind)) end
-- The 0.28 s default moved to 0.18 s once. RF-XCUT-02 (F4.RF-BF2): damageTrails is profile data, so the move is
-- stamped on the profile (quickApplied, a version flag: no Reset clears it, the Resets clear only .unitframes and
-- .nameplates and the look reset only a kind's table); the old character flag still skips it;
-- a table this version already validated (redFlash, which came after the move) is never rewritten, so an alt's
-- first login keeps a 0.28 s the player chose. F4.RF-MIG: a profile migration on the runner (Bootstrap.lua 2b), which
-- runs it on every store before any read; the restore point and the record stay on the character, as before.
NS.RegisterMigration{id='damageTrails.quickDuration',scope='profile',run=function(data)
    if type(data.damageTrails)~='table' then data.damageTrails={} end
    local all=data.damageTrails
    if rawget(all,'quickApplied') then return end
    local char=FHKEllesmereDB
    if type(char)=='table' and not rawget(char,'quickDamageTrailApplied') then
        local before={}
        for _,key in ipairs({'unitframes','nameplates'}) do
            local s=all[key]
            if type(s)=='table' and s.duration==.28 and s.redFlash==nil then before[key]=s.duration;s.duration=.18 end
        end
        rawset(char,'damageTrailDurationBefore',before)
        rawset(char,'quickDamageTrailApplied',true)
    end
    all.quickApplied=true
end}
-- Validated once per stored table (review 3 S2): a profile switch or import brings a new table.
local validated={}
function NS.EllesmereDamageTrailSettings(kind)
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    if type(FHKEllesmereDB.damageTrails)~='table' then FHKEllesmereDB.damageTrails={} end
    local all=FHKEllesmereDB.damageTrails
    local cached=all[kind]
    if cached~=nil and validated[kind]==cached then return cached end
    -- colour nil is the damage red; a picked colour is stored.
    if type(all[kind])~='table' then all[kind]={duration=.18,opacity=.85} end
    local s=all[kind]
    if s.enabled==true and s.enabledChosen~=true then s.enabled=nil end
    -- Instant Health has no stored default (suite review SF-7): it cancels Ellesmere's own
    -- Smooth Bars, so unset it follows Ellesmere. Earlier versions stored true for everyone;
    -- that unchosen value is dropped.
    if s.instantHealth==true and s.instantChosen~=true then s.instantHealth=nil end
    -- Damaged saved values fall back to their defaults (a hand edit, an old version).
    if type(s.enabled)~='boolean' and s.enabled~=nil then s.enabled=nil end
    if s.instantHealth~=nil and type(s.instantHealth)~='boolean' then s.instantHealth=nil end
    if not Plain(s.duration) then s.duration=.18 else s.duration=math.max(.1,math.min(.6,s.duration)) end
    if s.opacity~=nil and not Plain(s.opacity) then s.opacity=.85 elseif s.opacity then s.opacity=math.max(.1,math.min(1,s.opacity)) end
    local c=s.colour
    if c~=nil and not (type(c)=='table' and Plain(c.r) and Plain(c.g) and Plain(c.b)) then s.colour=nil end
    -- The faint accent default (40%) read as no feedback at all: move the old
    -- default once to the clearer red flash. Picked values are kept.
    if s.redFlash==nil then
        if s.opacity==.4 then s.opacity=.85 end
        s.redFlash=true
    end
    validated[kind]=s
    return s
end
-- True while either copy (unit frames, nameplates) is on: the unit sweep's gate.
NS.EllesmereDamageTrailWanted=function()
    return On(NS.EllesmereDamageTrailSettings('unitframes')) or On(NS.EllesmereDamageTrailSettings('nameplates'))
end
local DAMAGE=(NS.Colours and NS.Colours.damage) or {.86,.18,.16}
local function TrailColour(cfg)
    local c=cfg.colour
    if c then return c.r,c.g,c.b end
    return DAMAGE[1],DAMAGE[2],DAMAGE[3]
end
local EASE=Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
local IMMEDIATE=Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
local function HideNative(state)
    if state.native then state.native:Hide() end
    state.snap=true
end
-- Secret-safe path: never compares or subtracts the value; only hands it to
-- native setters that accept restricted values.
local function Native(bar,state,cfg,value)
    if not EASE or (bar.GetOrientation and bar:GetOrientation()=='VERTICAL') then return false end
    local h=state.helper
    if not h then
        h=CreateFrame('StatusBar',nil,bar);h:SetAllPoints(bar);h:EnableMouse(false)
        h:SetStatusBarTexture('Interface\\Buttons\\WHITE8X8')
        local fill=h:GetStatusBarTexture();if fill and fill.SetAlpha then fill:SetAlpha(0) end
        state.helper=h
        -- BORDER: above the bar background, under the real (ARTWORK) fill.
        state.native=bar:CreateTexture(nil,'BORDER')
    end
    local reverse=bar.GetReverseFill and bar:GetReverseFill() and true or false
    if state.reverse~=reverse then
        state.reverse=reverse;h:SetReverseFill(reverse)
        local t,fill=state.native,h:GetStatusBarTexture()
        t:ClearAllPoints()
        if reverse then
            t:SetPoint('TOPRIGHT',bar,'TOPRIGHT',0,0);t:SetPoint('BOTTOMLEFT',fill,'BOTTOMLEFT',0,0)
        else
            t:SetPoint('TOPLEFT',bar,'TOPLEFT',0,0);t:SetPoint('BOTTOMRIGHT',fill,'BOTTOMRIGHT',0,0)
        end
    end
    h:SetMinMaxValues(bar:GetMinMaxValues())
    local r,g,b=TrailColour(cfg)
    state.native:SetColorTexture(r,g,b,cfg.opacity or .85)
    if state.snap then h:SetValue(value,IMMEDIATE or 0);state.snap=nil
    else h:SetValue(value,EASE) end
    state.native:Show()
    return true
end
local function Clear(bar,state)
    active[bar]=nil;state.value,state.minimum,state.maximum,state.from,state.guid=nil,nil,nil,nil,nil
    if state.texture then state.texture:Hide() end
    HideNative(state)
    if not next(active) then driver:SetScript('OnUpdate',nil) end
end
local function Geometry(bar,state,t)
    local current,old=state.value,state.from
    local span=state.maximum-state.minimum
    local lo=(current-state.minimum)/span
    local hi=(old-state.minimum)/span
    -- Fast ease towards the current health. A rapid second hit extends the
    -- same texture rather than allocating another animation/frame.
    hi=lo+(hi-lo)*(1-t)*(1-t)
    local reverse=bar.GetReverseFill and bar:GetReverseFill()
    local vertical=bar.GetOrientation and bar:GetOrientation()=='VERTICAL'
    local size=vertical and bar:GetHeight() or bar:GetWidth()
    local start=reverse and (1-hi)*size or lo*size
    local length=math.max(0,(hi-lo)*size)
    local tex=state.texture
    tex:ClearAllPoints()
    if vertical then
        tex:SetPoint('BOTTOMLEFT',bar,'BOTTOMLEFT',0,start)
        tex:SetPoint('BOTTOMRIGHT',bar,'BOTTOMRIGHT',0,start);tex:SetHeight(length)
    else
        tex:SetPoint('TOPLEFT',bar,'TOPLEFT',start,0)
        tex:SetPoint('BOTTOMLEFT',bar,'BOTTOMLEFT',start,0);tex:SetWidth(length)
    end
    -- Full strength while it drains; a short fade only at the very end.
    tex:SetAlpha(state.opacity*(t<.7 and 1 or (1-t)/.3));tex:Show()
end
local function Animate(_,dt)
    for bar,state in pairs(active) do
        state.elapsed=state.elapsed+dt
        local t=math.min(1,state.elapsed/state.duration)
        if t>=1 or not bar:IsShown() then
            if state.texture then state.texture:Hide() end
            active[bar]=nil
        else Geometry(bar,state,t) end
    end
    if not next(active) then driver:SetScript('OnUpdate',nil) end
end
local function Changed(bar,value)
    local state=tracked[bar]
    if not state then return end
    -- Your own bar's warning colour follows the value at once (suite review SF-18).
    if NS.RepaintEllesmereOwnBar then NS.RepaintEllesmereOwnBar(bar) end
    local cfg=NS.EllesmereDamageTrailSettings(state.kind)
    -- A bar hooked while the flash was on costs one cached read once it is off (review 3 M3).
    if not On(cfg) then
        if state.value~=nil or active[bar] or state.native and state.native:IsShown() then Clear(bar,state) end
        return
    end
    -- Finish native interpolation without inspecting health, including secret values.
    if Instant(cfg) and bar.SetToTargetValue then bar:SetToTargetValue() end
    local guid=state.unit and UnitGUID and UnitGUID(state.unit)
    if issecretvalue and issecretvalue(guid) then guid=nil end
    if state.guid and guid and state.guid~=guid then Clear(bar,state) end
    state.guid=guid or state.guid
    local minimum,maximum=bar:GetMinMaxValues()
    if NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() then Clear(bar,state);return end
    -- Restricted values cannot be compared or subtracted here: hand them to the
    -- native eased helper instead of dropping the feedback.
    if not Plain(value) or not Plain(minimum) or not Plain(maximum) then
        active[bar]=nil;if state.texture then state.texture:Hide() end
        state.value,state.minimum,state.maximum,state.from=nil,nil,nil,nil
        if not next(active) then driver:SetScript('OnUpdate',nil) end
        if not Native(bar,state,cfg,value) then HideNative(state) end
        return
    end
    if state.native and state.native:IsShown() then HideNative(state) end
    if maximum<=minimum then Clear(bar,state);return end
    value=math.max(minimum,math.min(maximum,value))
    local previous=state.value
    if state.minimum~=minimum or state.maximum~=maximum then
        Clear(bar,state);state.guid=guid;previous=nil
    end
    state.minimum,state.maximum=minimum,maximum
    if previous and value<previous then
        if not state.texture then
            state.texture=bar:CreateTexture(nil,'OVERLAY',nil,1)
            if EUI.PP and EUI.PP.DisablePixelSnap then EUI.PP.DisablePixelSnap(state.texture) end
        end
        local r,g,b=TrailColour(cfg)
        state.texture:SetColorTexture(r,g,b,1)
        local edge=previous
        if active[bar] then
            local progress=math.min(1,state.elapsed/state.duration)
            edge=previous+((state.from or previous)-previous)*(1-progress)*(1-progress)
        end
        state.from=math.max(previous,edge)
        state.value,state.elapsed,state.duration,state.opacity=value,0,math.max(.1,cfg.duration or .18),cfg.opacity or .4
        active[bar]=state
        Geometry(bar,state,0);driver:SetScript('OnUpdate',Animate)
    else
        state.value=value
        if previous and value>previous then
            active[bar]=nil;if state.texture then state.texture:Hide() end
            if not next(active) then driver:SetScript('OnUpdate',nil) end
        end
    end
end
-- A load screen, a target swap or a plate changing hands ends the flashes of those bars. Through the kit's
-- hub (key 'damageTrail') and only while a flash is on (P360-07, P9): the first bar hooked while on
-- subscribes; a flash switched off (ClearEllesmereDamageTrails), or off by a profile switch (the next
-- event), unsubscribes.
local KEY='damageTrail'
local EVENTS={'PLAYER_TARGET_CHANGED','NAME_PLATE_UNIT_ADDED','NAME_PLATE_UNIT_REMOVED','PLAYER_ENTERING_WORLD'}
local listening=false
local Listen
local function OnEvent(event,unit)
    for bar,state in pairs(tracked) do
        if event=='PLAYER_ENTERING_WORLD' or event=='PLAYER_TARGET_CHANGED' and (state.unit=='target' or state.unit=='targettarget') or state.unit==unit then Clear(bar,state) end
    end
    if not next(active) then driver:SetScript('OnUpdate',nil) end
    if not NS.EllesmereDamageTrailWanted() then Listen(false) end
end
function Listen(on)
    if on==listening or type(NS.On)~='function' or type(NS.OffAll)~='function' then return end
    listening=on
    if on then for i=1,#EVENTS do NS.On(EVENTS[i],KEY,OnEvent) end else NS.OffAll(KEY) end
end
function NS.AttachEllesmereDamageTrail(bar,unit,kind)
    if not bar or not bar.GetValue or not bar.GetMinMaxValues or not bar.SetValue then return end
    local state=tracked[bar]
    -- Hooked only while this copy of the flash is on (review 3 M3); listening from then on.
    if not state or not listening then
        local on=On(NS.EllesmereDamageTrailSettings(kind))
        if not state and not on then return end
        if on then Listen(true) end
    end
    if not state then
        state={unit=unit,kind=kind};tracked[bar]=state
        hooksecurefunc(bar,'SetValue',Changed)
        if bar.HookScript then bar:HookScript('OnHide',function() Clear(bar,state) end) end
    elseif state.unit~=unit then Clear(bar,state);state.unit=unit end
    if state.value==nil then Changed(bar,bar:GetValue()) end
end
function NS.ClearEllesmereDamageTrails()
    for bar,state in pairs(tracked) do Clear(bar,state) end
    driver:SetScript('OnUpdate',nil)
    if listening and not NS.EllesmereDamageTrailWanted() then Listen(false) end
end
-- Eye preview (coverage matrix base 8): a sample hit replays on this page's bars (player and
-- target frames, or the nameplates you can see) once a second while the eye is on.
local previewKind
local function PreviewOnce(kind)
    for bar,state in pairs(tracked) do
        if state.kind==kind and bar:IsShown() then
            local v=bar:GetValue()
            local lo,hi=bar:GetMinMaxValues()
            if Plain(v) and Plain(lo) and Plain(hi) and hi>lo then
                local cfg=NS.EllesmereDamageTrailSettings(kind)
                if not state.texture then
                    state.texture=bar:CreateTexture(nil,'OVERLAY',nil,1)
                    if EUI.PP and EUI.PP.DisablePixelSnap then EUI.PP.DisablePixelSnap(state.texture) end
                end
                local r,g,b=TrailColour(cfg)
                state.texture:SetColorTexture(r,g,b,1)
                local span=hi-lo
                state.minimum,state.maximum=lo,hi
                -- A full bar shows the lost segment over its last third.
                state.value=math.max(lo,math.min(v,hi-span*.3));state.from=math.min(hi,state.value+span*.3)
                state.elapsed,state.duration,state.opacity=0,math.max(.1,cfg.duration or .18)*2,cfg.opacity or .85
                active[bar]=state
                Geometry(bar,state,0);driver:SetScript('OnUpdate',Animate)
            end
        end
    end
end
-- One keyed timer replays it (the core's NS.After, F4.RF-CORESVC): a later eye replaces the earlier one, off cancels.
local PREVIEW='damageTrail.preview'
local function Again()
    if not previewKind then return end
    PreviewOnce(previewKind)
    NS.After(PREVIEW,1,Again)
end
function NS.PreviewEllesmereDamageTrail(kind,on)
    previewKind=on and kind or nil
    if not on then
        NS.After(PREVIEW,nil)
        for bar,state in pairs(tracked) do if state.kind==kind then Clear(bar,state) end end
        return false
    end
    if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
    Again()
    return true
end
-- The unit-frame and nameplate copies are one family (matrix U08): Ellesmere's "Apply to" link
-- copies this page's flash to the other page.
local FAMILY={'unitframes','nameplates'}
local FAMILY_LABELS={unitframes='Unit Frames',nameplates='Nameplates'}
local SHARED={'enabled','enabledChosen','duration','opacity','instantHealth','instantChosen'}
local function SameFlash()
    local a,b=NS.EllesmereDamageTrailSettings('unitframes'),NS.EllesmereDamageTrailSettings('nameplates')
    for _,k in ipairs(SHARED) do if a[k]~=b[k] then return false end end
    local ca,cb=a.colour,b.colour
    if (ca==nil)~=(cb==nil) then return false end
    return ca==nil or (ca.r==cb.r and ca.g==cb.g and ca.b==cb.b)
end
local function CopyFlash(from,to)
    if from==to then return end
    local a,b=NS.EllesmereDamageTrailSettings(from),NS.EllesmereDamageTrailSettings(to)
    for _,k in ipairs(SHARED) do b[k]=a[k] end
    b.colour=a.colour and {r=a.colour.r,g=a.colour.g,b=a.colour.b} or nil
end
NS.CopyEllesmereDamageTrail=CopyFlash
NS.EllesmereDamageTrailSynced=SameFlash
-- One section owns both elements (audit A40, 2026-10-07): Unit Frames > Frame Cues > COLOR AND TEXT
-- REFINEMENTS builds the unit frame rows, then the nameplate rows under their own names, each with its
-- own toggle, color, cog, eye and Reset; NAMEPLATE CUES links there.
function NS.AddEllesmereDamageTrailOptions(Row,kind)
    -- Read live on every get/set (patch 2 A1): a profile switch or import brings a new table.
    local function S() return NS.EllesmereDamageTrailSettings(kind) end
    local NAME=kind=='nameplates' and 'Nameplate Damage Flash' or 'Damage Flash'
    local prebuild=EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() or false
    local function Sync() if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end end
    -- Ellesmere's row tools (review C10): duration and opacity in the cog, the colour as a
    -- swatch; they grey out with the reason while the flash cannot show (review C9).
    local function Calm() return NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() or false end
    local off=function() return not On(S()) or Calm() end
    local why=function() return not On(S()) and NAME or 'This option is paused while Reduce Motion is on' end
    local function Section(fn) return NS.EllesmereSectionToggle and NS.EllesmereSectionToggle(fn) or fn end
    local flash={type='toggle',text=NAME,tooltip=(kind=='nameplates' and 'On the nameplates: ' or '')..'Lost health shows in red and drains quickly; the real health fill and text update at once. The swatch sets its color; the cog its duration and opacity.',
        getValue=function() return On(S()) end,setValue=Section(function(v)
            local s=S();s.enabled=v==true;s.enabledChosen=true;NS.ClearEllesmereDamageTrails()
            Sync()
        end)}
    flash.swatches={{tooltip=NAME..' Color',hasAlpha=false,disabled=off,disabledTooltip=why,
        getValue=function() local r,g,b=TrailColour(S());return r,g,b,1 end,
        setValue=function(r,g,b) if Plain(r) and Plain(g) and Plain(b) then S().colour={r=r,g=g,b=b} end end}}
    flash.cog={title=NAME,disabled=off,disabledTooltip=why,rows={
        {type='slider',label='Duration',min=.1,max=.6,step=.02,tooltip='Readable values only; in combat the game eases the flash at its own speed.',
            get=function() return S().duration end,set=function(v) if Plain(v) then S().duration=math.max(.1,math.min(.6,v)) end end},
        {type='slider',label='Opacity',min=10,max=100,step=1,tooltip='How strongly the lost-health segment shows, in percent.',
            get=function() return math.floor((S().opacity or .85)*100+.5) end,set=function(v) if Plain(v) then S().opacity=math.max(.1,math.min(1,v/100)) end end}}}
    flash.preview={tip=kind=='nameplates' and 'Preview a hit on the nameplates you can see' or 'Preview a hit on your unit frames',
        duration=4,disabled=off,disabledTooltip=why,
        show=function() NS.PreviewEllesmereDamageTrail(kind,true) end,hide=function() NS.PreviewEllesmereDamageTrail(kind,false) end}
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    -- RU-B12-01: the flash row pairs like any row; its sync icon goes on whichever half it lands in (the row kit's
    -- decorate), and the section's one Reset (COLOR AND TEXT REFINEMENTS) restores its look.
    if not prebuild and type(EUI.BuildSyncIcon)=='function' then
        flash.decorate=function(region)
            EUI.BuildSyncIcon({region=region,
                tooltip='Apply this Damage Flash (on, color, duration, opacity, Instant Health Feedback) to '..(kind=='nameplates' and 'the unit frames' or 'the nameplates'),
                isSynced=SameFlash,
                onClick=function()
                    for _,other in ipairs(FAMILY) do CopyFlash(kind,other) end
                    NS.ClearEllesmereDamageTrails();Sync()
                    if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI,true) end
                end,
                multiApply={elementKeys=FAMILY,elementLabels=FAMILY_LABELS,getCurrentKey=function() return kind end,
                    onApply=function(checked)
                        for _,other in ipairs(checked or {}) do if FAMILY_LABELS[other] then CopyFlash(kind,other) end end
                        NS.ClearEllesmereDamageTrails();Sync()
                        if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI,true) end
                    end}})
        end
    end
    Row(flash,blank)
    -- Instant Health Feedback depends on the flash: hidden while it is off (D6).
    if prebuild or On(S()) then
        Row({type='toggle',text=kind=='nameplates' and 'Nameplate Instant Health Feedback' or 'Instant Health Feedback',disabled=off,disabledTooltip=why,
            tooltip='Health text and the real fill update immediately; only the lost-health segment drains. On, it overrides Ellesmere Smooth Bars.',
            getValue=function() return Instant(S()) end,setValue=function(v) local s=S();s.instantHealth=v==true;s.instantChosen=true;NS.ClearEllesmereDamageTrails() end},
            blank)
    end
    -- Its look reset: color, duration and opacity back; the flash and Instant Health Feedback stay on or off, and the
    -- other element's flash keeps its own.
    return function()
        local s=S()
        for k in pairs(s) do
            if k~='enabled' and k~='enabledChosen' and k~='instantHealth' and k~='instantChosen' then s[k]=nil end
        end
        s.duration,s.opacity,s.redFlash=.18,.85,true
        NS.ClearEllesmereDamageTrails()
    end
end
