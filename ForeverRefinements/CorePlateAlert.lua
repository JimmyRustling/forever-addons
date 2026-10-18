if EUI_CLIENT_BLOCKED then return end
-- CorePlateAlert (core: the shared engine of Hostile Player Alert and Danger Mob Alert; F4.G39, 2026-10-17, a
-- behaviour-preserving extraction of what CoreHostileAlert.lua held since G-NEW-24 / F4.G24; Danger Mob Alert is
-- scopes/G-NEW-39-danger-mob-alert.md s5 "Engine extraction").
-- What it holds: the screen line (top and bottom edges, no gradient), the pool of plate pulses (two pulses and gone, or
-- one static flash with Reduce Motion), the one quiet window every loud alert shares (a sound and a screen line
-- at most every QUIET s, whoever raised it), the bounded seen tables (SEEN_CAP entries, one per alert), the one-frame
-- deferral of a plate pulse (Ellesmere fills its plate in the same NAME_PLATE_UNIT_ADDED), the shared silence reads
-- (instance, sanctuary, resting, flight, own death) and the enemy-plates-hidden read the masters' tooltips use.
-- A client (P.Client) is one alert: it keeps its own pending plates, its own driver job and its own pulses.
-- Tier A only: our own frames, Blizzard reads, NS.PlateAnchorFrame (CorePlateAnchor.lua) for the bar a pulse rides, the
-- public EllesmereUI.GetActiveProfileData (TIER_C section 6, R27). No hook, no wrapper, no `_` read.
-- Off: loading builds nothing, registers nothing, runs nothing. P.Build makes the frames when a client turns on (the
-- kit's combat queue calls it out of combat); P.Stop puts one client back to nothing.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local P={}
NS.PlateAlert=P
local IsSecret=NS.IsSecret
local QUIET=10       -- s after a loud alert in which later arrivals get only their plate pulse (RV24-1)
local SEEN_CAP=64    -- one alert remembers this many mobs or players at most (RV24-7)
local PRUNE_EVERY=5  -- s between two prunes of a full table
local POOL=8         -- plate pulses at once at most, across clients
local STEP=.2        -- one fade in or out: two pulses take 0.8 s
local STATIC=.6      -- Reduce Motion: one static flash
local LINE=4         -- screen line thickness
P.QUIET,P.SEEN_CAP,P.POOL=QUIET,SEEN_CAP,POOL

-- A saved number outside its range, or not a plain number, is dropped (the setting then reads its default).
function P.Range(t,k,lo,hi)
    local v=rawget(t,k)
    if v~=nil and (IsSecret(v) or type(v)~='number' or v~=v or v<lo or v>hi) then t[k]=nil end
end

-- Enemy plates are hidden: Ellesmere's Hide Enemy Nameplates out of Combat (the nameplate profile key
-- hideEnemyPlatesOOC, read raw and counted only as a plain true; TIER_C section 6, R27), or the client's enemy plates off.
function P.PlatesHidden()
    local data=NS.SafeRead(EUI.GetActiveProfileData)
    local addons=type(data)=='table' and data.addons
    local np=type(addons)=='table' and addons.EllesmereUINameplates
    if type(np)=='table' and np.hideEnemyPlatesOOC==true then return true end
    local C=_G.C_CVar
    return type(C)=='table' and NS.SafeRead(C.GetCVarBool,'nameplateShowEnemies')==false
end

-- True when every named client function exists (a client missing a documented read never alerts).
function P.HasAll(names)
    for i=1,#names do if type(_G[names[i]])~='function' then return false end end
    return true
end

-- Instance and sanctuary, cached by the clients on the zone events. An unknown instance or sanctuary read counts as not
-- allowed; the zone PvP type is only a second sanctuary check, so an unknown type (nil) after a plain "not a sanctuary"
-- allows (RS-B9-02).
function P.ZoneAllowed()
    local inside=NS.SafeRead(_G.IsInInstance)
    if inside~=false then return false end
    local sanctuary=NS.SafeRead(_G.UnitIsPVPSanctuary,'player')
    if sanctuary~=false then return false end
    local Z=_G.C_PvP
    local kind=type(Z)=='table' and NS.SafeRead(Z.GetZonePVPInfo) or nil
    return kind~='sanctuary'
end
-- Read at alert time (RV24-2): not resting (an inn or a capital), not on a flight, not dead or a ghost. An unknown read
-- is not free.
function P.PlayerFree()
    local v=_G.IsResting()
    if IsSecret(v) or v~=false then return false end
    v=_G.UnitOnTaxi('player')
    if IsSecret(v) or v~=false then return false end
    v=_G.UnitIsDeadOrGhost('player')
    return not IsSecret(v) and v==false
end

-- The quiet window every loud alert shares: true (and the window restarts) when at least QUIET s passed since the last
-- loud alert of any client; false means the arrival gets its plate pulse only.
local lastLoud
function P.Loud(now)
    if lastLoud and now-lastLoud<QUIET then return false end
    lastLoud=now
    return true
end
function P.ClearLoud() lastLoud=nil end
function P.LastLoud() return lastLoud end

-- A seen table: id -> time, never more than SEEN_CAP. A full table drops what is older than `keep` (at most every
-- PRUNE_EVERY s), then, if still full, its oldest entry.
function P.NewSeen() return {t={},n=0,pruned=nil} end
function P.Remember(S,id,now,keep)
    local t=S.t
    if t[id]==nil then
        if S.n>=SEEN_CAP then
            if not S.pruned or now-S.pruned>=PRUNE_EVERY then
                S.pruned=now
                for g,at in pairs(t) do if now-at>=keep then t[g]=nil;S.n=S.n-1 end end
            end
            if S.n>=SEEN_CAP then
                local oldest,when
                for g,at in pairs(t) do if not when or at<when then oldest,when=g,at end end
                if oldest then t[oldest]=nil;S.n=S.n-1 end
            end
        end
        S.n=S.n+1
    end
    t[id]=now
end
function P.Forget(S)
    for g in pairs(S.t) do S.t[g]=nil end
    S.n,S.pruned=0,nil
end

-- Frames. Built out of combat (the kit's combat queue) when a client turns on.
local screen
local pool,free,active={}, {}, {} -- every plate pulse, the idle ones, unit -> the one playing
local function Fade(group,order,from,to,duration)
    local a=group:CreateAnimation('Alpha')
    a:SetOrder(order);a:SetDuration(duration);a:SetFromAlpha(from);a:SetToAlpha(to)
    return a
end
local function Sides(frame,count,layer)
    frame.sides={}
    for i=1,count do frame.sides[i]=frame:CreateTexture(nil,layer or 'OVERLAY',nil,7) end
    return frame
end
local function Colour(frame,c)
    for _,t in ipairs(frame.sides) do t:SetColorTexture(c[1],c[2],c[3],1) end
end
P.Sides,P.Colour=Sides,Colour
-- Two pulses (in, out, in, out), or one static flash with Reduce Motion; hidden when done.
local function Animate(frame,onDone)
    local g=frame:CreateAnimationGroup()
    g.steps={Fade(g,1,0,1,STEP),Fade(g,2,1,0,STEP),Fade(g,3,0,1,STEP),Fade(g,4,1,0,STEP)}
    local st=frame:CreateAnimationGroup()
    st.steps={Fade(st,1,1,1,STATIC)}
    local function Done() frame:Hide();if onDone then onDone(frame) end end
    g:SetScript('OnFinished',Done);st:SetScript('OnFinished',Done)
    frame.pulse,frame.static=g,st
end
-- One pulse of `frame` in colour c (a {r,g,b} table) at `alpha`.
local function Play(frame,alpha,c)
    frame.pulse:Stop();frame.static:Stop()
    Colour(frame,c)
    if NS.EllesmereReduceMotion and NS.EllesmereReduceMotion() then
        local st=frame.static.steps[1];st:SetFromAlpha(alpha);st:SetToAlpha(alpha)
        frame:SetAlpha(alpha);frame:Show();frame.static:Play()
    else
        local p=frame.pulse.steps
        p[1]:SetToAlpha(alpha);p[2]:SetFromAlpha(alpha);p[3]:SetToAlpha(alpha);p[4]:SetFromAlpha(alpha)
        frame:SetAlpha(0);frame:Show();frame.pulse:Play()
    end
end
P.Play=Play
-- The screen line: top and bottom edges only, `thick` thick, crisp (RV24-4).
local function PlaceScreen(frame,host,thick)
    local top,bottom=frame.sides[1],frame.sides[2]
    top:ClearAllPoints();top:SetPoint('TOPLEFT',host,'TOPLEFT',0,0);top:SetPoint('TOPRIGHT',host,'TOPRIGHT',0,0);top:SetHeight(thick)
    bottom:ClearAllPoints();bottom:SetPoint('BOTTOMLEFT',host,'BOTTOMLEFT',0,0);bottom:SetPoint('BOTTOMRIGHT',host,'BOTTOMRIGHT',0,0);bottom:SetHeight(thick)
end
-- A 2 px edge just outside a health bar (the pet edge's shape, UnitRefinements PaintAggro).
local function PlaceEdge(frame,bar)
    local scale=NS.SafeNumber(bar.GetEffectiveScale and bar:GetEffectiveScale())
    if not scale or scale<=0 then scale=1 end
    local w=2*((EUI.PP and NS.SafeNumber(EUI.PP.perfect)) or 1)/scale
    frame:ClearAllPoints();frame:SetPoint('TOPLEFT',bar,'TOPLEFT',-w,w);frame:SetPoint('BOTTOMRIGHT',bar,'BOTTOMRIGHT',w,-w)
    local t,b,l,r=frame.sides[1],frame.sides[2],frame.sides[3],frame.sides[4]
    t:ClearAllPoints();t:SetPoint('TOPLEFT');t:SetPoint('TOPRIGHT');t:SetHeight(w)
    b:ClearAllPoints();b:SetPoint('BOTTOMLEFT');b:SetPoint('BOTTOMRIGHT');b:SetHeight(w)
    l:ClearAllPoints();l:SetPoint('TOPLEFT');l:SetPoint('BOTTOMLEFT');l:SetWidth(w)
    r:ClearAllPoints();r:SetPoint('TOPRIGHT');r:SetPoint('BOTTOMRIGHT');r:SetWidth(w)
end
local function Release(frame)
    for unit,f in pairs(active) do if f==frame then active[unit]=nil end end
    frame:Hide()
    for i=1,#free do if free[i]==frame then return end end
    free[#free+1]=frame
end
function P.Build()
    if screen then return end
    local parent=_G.UIParent
    screen=Sides(CreateFrame('Frame',nil,parent),2,'ARTWORK')
    screen:EnableMouse(false);screen:SetAllPoints(parent)
    if screen.SetFrameStrata then screen:SetFrameStrata('HIGH') end
    PlaceScreen(screen,screen,LINE)
    Animate(screen);screen:Hide()
    for i=1,POOL do
        local f=Sides(CreateFrame('Frame',nil,parent),4)
        f:EnableMouse(false);Animate(f,Release);f:Hide()
        pool[i]=f;free[#free+1]=f
    end
end
function P.Built() return screen~=nil end
function P.Pool() return pool,free,active end
-- The screen line, if the frames exist yet.
function P.Screen(alpha,c) if screen then Play(screen,alpha,c) end end
function P.ScreenShown() return screen~=nil and screen:IsShown()==true end

-- A client: one alert's pending plates, driver job and plate pulses. spec: key (the driver job is key..'.plates'),
-- ok(unit,ident) (true while the plate still shows what was seen, checked when the pulse is due), alpha() and colour()
-- (read when the pulse plays).
function P.Client(spec)
    return {key=spec.key,job=spec.key..'.plates',ok=spec.ok,alpha=spec.alpha,colour=spec.colour,pending={},pulses=0}
end
local function PulsePlate(c,unit,ident)
    local anchor=NS.PlateAnchorFrame
    if not anchor then return end
    local bar,_,kind=anchor(unit)
    if kind~='bar' or type(bar)~='table' or not bar.GetFrameLevel then return end
    -- The plate may have been recycled for another unit since the event.
    if not c.ok(unit,ident) then return end
    local f=active[unit]
    if not f then
        f=table.remove(free)
        if not f then return end
        active[unit]=f
    end
    f.client=c
    f:SetParent(bar);f:SetFrameLevel(bar:GetFrameLevel()+6)
    PlaceEdge(f,bar)
    Play(f,c.alpha(),c.colour())
    c.pulses=c.pulses+1
end
local function Flush(c)
    NS.Driver(c.job,nil)
    for unit,ident in pairs(c.pending) do c.pending[unit]=nil;PulsePlate(c,unit,ident) end
end
-- A plate pulse for this unit one frame from now (Ellesmere fills its plate in the same NAME_PLATE_UNIT_ADDED, RV24-8).
function P.Queue(c,unit,ident)
    c.pending[unit]=ident
    local run=c.run
    if not run then run=function() Flush(c) end;c.run=run end
    NS.Driver(c.job,run)
end
-- NAME_PLATE_UNIT_REMOVED: a waiting pulse is dropped, a playing one stops.
function P.Remove(c,unit)
    c.pending[unit]=nil
    local f=active[unit]
    if f and f.client==c then f.pulse:Stop();f.static:Stop();Release(f) end
end
function P.Waiting(c) return NS.DriverHas(c.job) end
function P.Playing(c)
    local n=0
    for _,f in pairs(active) do if f.client==c then n=n+1 end end
    return n
end
-- A client off: its waiting plates, its job and its pulses go; the screen line stops.
function P.Stop(c)
    NS.Driver(c.job,nil)
    for unit in pairs(c.pending) do c.pending[unit]=nil end
    if screen then screen.pulse:Stop();screen.static:Stop();screen:Hide() end
    for _,f in ipairs(pool) do
        if f.client==c then f.pulse:Stop();f.static:Stop();Release(f) end
    end
end

-- The Nameplates > Display header sample (Companion.lua): `on` while the master's eye is on. A plate edge on the sample
-- bar and the screen line on the header's top and bottom, static (the eye is untimed, N8), at colour c and `alpha`;
-- returns the shown plate edge and screen line (nil when not drawn). `cache` is the client's weak table, holder -> frames.
function P.PaintSample(cache,on,holder,bar,pulse,alpha,c)
    local p=type(holder)=='table' and cache[holder] or nil
    if not on or type(holder)~='table' or not holder.CreateTexture or type(bar)~='table' then
        if p then p.plate:Hide();p.screen:Hide() end
        return nil,nil
    end
    if not p then
        p={plate=Sides(CreateFrame('Frame',nil,bar),4),screen=Sides(CreateFrame('Frame',nil,holder),2,'ARTWORK')}
        p.plate:EnableMouse(false);p.screen:EnableMouse(false)
        p.screen:SetAllPoints(holder);PlaceScreen(p.screen,p.screen,2)
        cache[holder]=p
    end
    local plateOn,screenOn=pulse~='screen',pulse~='plate'
    if plateOn then
        p.plate:SetParent(bar);p.plate:SetFrameLevel(bar:GetFrameLevel()+6);PlaceEdge(p.plate,bar)
        Colour(p.plate,c);p.plate:SetAlpha(alpha);p.plate:Show()
    else p.plate:Hide() end
    if screenOn then Colour(p.screen,c);p.screen:SetAlpha(alpha);p.screen:Show() else p.screen:Hide() end
    return plateOn and p.plate or nil,screenOn and p.screen or nil
end
