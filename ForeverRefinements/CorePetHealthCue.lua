if EUI_CLIENT_BLOCKED then return end
-- Pet Health Cue engine (Core; P8: the hunter and the warlock use it). H-57 (hunter, scopes/H-57-pet-health-cue.md, ROADMAP
-- F4.H6) and WLK-NEW-5 (warlock, scopes/WLK-NEW-5-demon-health-cue.md, ROADMAP F8.WLK5) moved the engine here from
-- HunterPetHealthCue.lua; the hunter's Mend Pet parts stay there, the warlock's Health Funnel parts are in ClassWarlock.lua.
-- State on the element: a pulsing edge (Low Color) around Ellesmere's pet health bar while the pet is at or below the
-- threshold, a flat notch (Far Color) on the bar's inner end while it is beyond the class's range spell (the hunter's Mend
-- Pet; the warlock has none), and an optional Center Mark near the screen centre (filled: low; hollow: low and far; hollow
-- grey: far only, with Out of Mend Range = Always). Nothing while the class's heal is under way, while away, or when unknown.
--   Two routes. Plain (L): UnitHealth / UnitHealthMax are public numbers and Lua compares them. Engine (E):
--   either is secret, so Lua never reads, compares or does arithmetic on it: UnitHealthPercent('pet', true,
--   stepCurve) is evaluated by the client and its result goes straight into SetAlpha on the low layers (a
--   second, inverted curve drives "far, not low"). Branching is on Lua booleans (far) only.
--   The pulse is an animation on an outer frame; the secret alpha sits on the inner layer (H57R-4).
--   The pet frame part is parented to Ellesmere's pet frame (public EllesmereUIUnitFrames_Pet, widget
--   getters only), so it inherits its alpha and visibility (H57R-1, H57R-3). Layout only out of combat.
-- It is a check in the warning lane engine (Warnings.lua): the same pet events and the same 0.25 s range
-- job. Off (the mode None): no frame, no event, no job; the check returns at once. Tier A only.
-- The class seam (C.Register, called once by HunterPetHealthCue.lua or ClassWarlock.lua; any other class never registers,
-- so nothing here is created, subscribed or defined for it). The class table has six members and some wording:
--   Class()  the class gate, tested before Known()      Known()  the class's heal is learned
--   Quiet()  true or nil: its heal is under way (or unknown), hide; false: show
--   Away()   travel, death, vehicle                    Range()  true / false / nil for the range spell; absent: no range part
--   Name()   the heal's spell name (diagnostics)       Engine() optional: false switches the secret (engine) route off
--   Wording and rows: title, thresholdLabel, masterTip, thresholdTip, resetTip, far (true: Far Color and Out of Mend Range)
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
local W=NS and NS.EllesmereWarnings
if not EUI or not W or not W.RegisterFeature or not W.kit then return end -- F8.RR-01 (F1 SAFE RS-04): no kit, no cue
do -- the two pet classes only: any other class loads nothing from here
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' and class~='WARLOCK' then return end
end
local K=W.kit
local Read,Number,PetAlive=K.Read,K.Number,K.PetAlive
local C={};NS.PetHealthCue=C
local cls -- the registered class table (nil until a class registers)

local KEY='petHealthCue'            -- profile key (Profiles.lua PROFILE_KEYS)
local MARK_KEY='FHKEllesmerePetHealthMark' -- Unlock Mode element
local MODES={none='None',frame='Pet Frame',mark='Center Mark',both='Both'}
local MODE_ORDER={'none','frame','mark','both'}
local RANGES={low='Only When Low',always='Always',never='Never'}
local RANGE_ORDER={'low','always','never'}
-- Defaults: off for every player (mode None). Under the off master, the look options take their
-- look defaults (lead verification H57R-7): range Only When Low (DESIGN_DECISIONS.md:85), pulse on.
-- Edge Size is in physical pixels (G-NEW-32 VC-3, open question 4): 3 keeps the weight the earlier 2 UI units drew.
local DEFAULTS={mode='none',range='low',pulse=true,size=12,markAlpha=1,alpha=1,edge=3}
local LIMITS={size={8,24},markAlpha={0,1},alpha={0,1},edge={1,4}}
local MARK_SPOT={point='CENTER',relPoint='CENTER',x=0,y=-82} -- between the centre cast bar and the range block
local TOKENS={low='petLowCue',far='petFarCue'} -- Bootstrap Colours tokens, saved in hunterColors
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}

local function Validate(t)
    for k,r in pairs(LIMITS) do
        local v=rawget(t,k)
        if v~=nil and (NS.IsSecret(v) or type(v)~='number' or v~=v or v<r[1] or v>r[2]) then t[k]=nil end
    end
    if rawget(t,'mode')~=nil and not MODES[t.mode] then t.mode=nil end
    if rawget(t,'range')~=nil and not RANGES[t.range] then t.range=nil end
    if rawget(t,'pulse')~=nil and type(t.pulse)~='boolean' then t.pulse=nil end
    -- The glow starts as our own style, None (as AspectBar/HunterAuras): seeded once, so Match Action Bars (a nil
    -- Match) can still be chosen and kept (stress: a default Match=false re-applied on every read undid it).
    if rawget(t,'lowGlowType')==nil then t.lowGlowMatch=false;t.lowGlowType=0 end
    local p=rawget(t,'point')
    if p~=nil and not (POINTS[p] and POINTS[rawget(t,'relPoint')] and NS.SafeNumber(rawget(t,'x')) and NS.SafeNumber(rawget(t,'y'))) then
        t.point,t.relPoint,t.x,t.y=nil,nil,nil,nil
    end
end
local function Settings() return NS.Settings(KEY,DEFAULTS,Validate) end
C.Settings,C.DEFAULTS=Settings,DEFAULTS
local function Mode() return Settings().mode end
local function On() return Mode()~='none' end
local function FramePart() local m=Mode();return m=='frame' or m=='both' end
local function MarkPart() local m=Mode();return m=='mark' or m=='both' end
C.On=On
local shipped={}
for k,token in pairs(TOKENS) do
    local c=type(NS.Colours)=='table' and NS.Colours[token]
    shipped[k]=type(c)=='table' and {c[1],c[2],c[3]} or (k=='low' and {1,.82,0} or {.62,.66,.70})
end
local function Colour(k)
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKENS[k]]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return shipped[k]
end
C.Colour=Colour
local function Threshold()
    local w=NS.EllesmereWarningSettings()
    local t=w and w.petLow
    return Number(t) and math.max(5,math.min(90,t)) or 40
end

-------------------------------------------------------------------------------
-- Frames (made on first use, never while off).
-------------------------------------------------------------------------------
local FLAT='Interface\\Buttons\\WHITE8X8'
local function Tex(parent,layer) local t=parent:CreateTexture(nil,layer or 'OVERLAY');t:SetTexture(FLAT);return t end
local function Paint(t,c,a) if t.SetColorTexture then t:SetColorTexture(c[1],c[2],c[3],a or 1) else t:SetVertexColor(c[1],c[2],c[3],a or 1) end end
-- n physical pixels in f's units (style guide 5c; G-NEW-32 G32R-2): n * PP.perfect / f's effective scale. Without
-- Ellesmere's PP (a standalone test world): n UI units, the earlier drawing.
local function Px(f,n)
    local pp=EUI.PP
    local p=type(pp)=='table' and NS.SafeNumber(pp.perfect)
    local es=p and NS.SafeNumber(Read(f.GetEffectiveScale,f))
    if p and p>0 and es and es>0 then return n*p/es end
    return n
end
local function PPBorder()
    local pp=EUI.PP
    if type(pp)=='table' and type(pp.CreateBorder)=='function' and type(pp.SetBorderSize)=='function' and type(pp.SetBorderColor)=='function' then return pp end
end
-- A ring of n physical pixels inside our own frame f (DESIGN_DECISIONS.md:77, G-NEW-32 VC-3/VC-4): Ellesmere's
-- PP.CreateBorder on f, sized and coloured with PP.SetBorderSize / SetBorderColor on that same frame (G32R-1: Tier A,
-- no `_frame` read). Without it: four textures, as before. Made on first use, never while the cue is off.
local function Ring(f,n)
    local pp=PPBorder()
    if pp then
        if not f.ring then f.ring=pp.CreateBorder(f,0,0,0,1,n,'OVERLAY',7) or true else pp.SetBorderSize(f,n) end
        return
    end
    if not f.edges then f.edges={Tex(f),Tex(f),Tex(f),Tex(f)} end
    local e,t=Px(f,n),f.edges
    t[1]:ClearAllPoints();t[1]:SetPoint('TOPLEFT',f,'TOPLEFT',0,0);t[1]:SetPoint('TOPRIGHT',f,'TOPRIGHT',0,0);t[1]:SetHeight(e)
    t[2]:ClearAllPoints();t[2]:SetPoint('BOTTOMLEFT',f,'BOTTOMLEFT',0,0);t[2]:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',0,0);t[2]:SetHeight(e)
    t[3]:ClearAllPoints();t[3]:SetPoint('TOPLEFT',f,'TOPLEFT',0,0);t[3]:SetPoint('BOTTOMLEFT',f,'BOTTOMLEFT',0,0);t[3]:SetWidth(e)
    t[4]:ClearAllPoints();t[4]:SetPoint('TOPRIGHT',f,'TOPRIGHT',0,0);t[4]:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',0,0);t[4]:SetWidth(e)
end
local function PaintRing(f,c)
    if f.ring then EUI.PP.SetBorderColor(f,c[1],c[2],c[3],1)
    elseif f.edges then for _,t in ipairs(f.edges) do Paint(t,c) end end
end
-- The edge of e pixels around a health bar, live and in the header mock alike: f sits e pixels outside the bar, the
-- ring's own width, so the ring hugs the bar (G32R-2); ring is f or a frame filling it (the live low layer).
local function Around(f,bar,e,ring)
    local o=Px(f,e)
    f:ClearAllPoints()
    if bar then f:SetPoint('TOPLEFT',bar,'TOPLEFT',-o,o);f:SetPoint('BOTTOMRIGHT',bar,'BOTTOMRIGHT',o,-o) end
    Ring(ring or f,e)
end
local BLACK={0,0,0}
local function Pulse(f)
    if not f.CreateAnimationGroup then return nil end
    local g=f:CreateAnimationGroup()
    local a=g:CreateAnimation('Alpha')
    a:SetFromAlpha(1);a:SetToAlpha(.3);a:SetDuration(.5)
    if a.SetSmoothing then a:SetSmoothing('IN_OUT') end
    g:SetLooping('BOUNCE')
    return g
end
-- A flat block with a black outline (DESIGN_DECISIONS.md:73-78): the fill covers the block and a 1 px black ring sits
-- over it, as the CDM racial icons. Hollow: a 3 px black ring with a 1 px coloured ring 1 px inside it (black, colour,
-- black), all in physical pixels (G32R-3); LayBlock re-lays the inset after a scale change.
local function LayBlock(f)
    local i=f.colourFrame
    if not i then return end
    local p=Px(f,1)
    i:ClearAllPoints();i:SetPoint('TOPLEFT',f,'TOPLEFT',p,-p);i:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',-p,p)
    Ring(f.blackFrame,3);Ring(i,1)
end
local function Block(parent,hollow)
    local f=CreateFrame('Frame',nil,parent)
    if f.EnableMouse then f:EnableMouse(false) end
    f:SetAllPoints(parent)
    if hollow then
        local o=CreateFrame('Frame',nil,f);o:SetAllPoints(f)
        local i=CreateFrame('Frame',nil,f)
        local lvl=NS.SafeNumber(Read(o.GetFrameLevel,o))
        if lvl and i.SetFrameLevel then i:SetFrameLevel(lvl+2) end -- above the black ring's container
        f.blackFrame,f.colourFrame=o,i
        LayBlock(f);PaintRing(o,BLACK)
    else
        f.fill=Tex(f,'ARTWORK');f.fill:SetAllPoints(f)
        Ring(f,1);PaintRing(f,BLACK)
    end
    f:SetAlpha(0)
    return f
end
local function PaintBlock(f,c)
    if f.fill then Paint(f.fill,c) else PaintRing(f.colourFrame,c) end
end

local bar -- the pet frame part: {host, base, pulse, low, notch, anim}
local mark -- the Center Mark: {base, pulse, fill, hollow, grey, anim}
local function Arm(anim,on)
    if not anim or anim.fhkOn==on then return end
    anim.fhkOn=on
    if on then anim:Play() else anim:Stop() end
end
-- LT-089 (F4.LT-089, MI-3): the pulse plays only while its layer can be seen: our frame shown on screen (Ellesmere's
-- pet frame shown, for the bar) and the cue's own opacity above 0. A hide pauses it (OnHide), a show checks again
-- (OnShow), an opacity change re-syncs. On the engine route the low layer's alpha is secret, so Lua cannot tell a
-- healthy pet's 0 from a low pet's 1 there (scope H-57 B.0); that case keeps the client-side pulse.
local function Drawn(f,a)
    if a==0 then return false end
    return type(f.IsVisible)~='function' or f:IsVisible()~=false
end
local function StopBar()
    if not bar then return end
    bar.low:SetAlpha(0);bar.notch:SetAlpha(0);Arm(bar.anim,false)
    if bar.glowOn then bar.glowOn=nil;NS.ApplyEllesmereGlow(bar.low,Settings(),'lowGlow',1,1,false,'bar') end
end
local function StopMark()
    if not mark then return end
    mark.fill:SetAlpha(0);mark.hollow:SetAlpha(0);mark.grey:SetAlpha(0);Arm(mark.anim,false)
end
local function PetFrame()
    local f=rawget(_G,'EllesmereUIUnitFrames_Pet')
    if (type(f)=='table' or type(f)=='userdata') and not NS.IsSecret(f) and type(f.SetPoint)=='function' then
        local h=f.Health
        if (type(h)=='table' or type(h)=='userdata') and type(h.GetWidth)=='function' then return f,h end
    end
end
local function BuildBar(host)
    local base=CreateFrame('Frame',nil,host)
    if base.EnableMouse then base:EnableMouse(false) end
    local pulse=CreateFrame('Frame',nil,base);pulse:SetAllPoints(base)
    -- The low ring is made on the first layout (Around); the notch is a flat block with a 1 px black ring (VC-4).
    local low=CreateFrame('Frame',nil,pulse);low:SetAllPoints(pulse);low:SetAlpha(0)
    local notch=CreateFrame('Frame',nil,base);notch:SetAlpha(0)
    notch.fill=Tex(notch,'ARTWORK');notch.fill:SetAllPoints(notch)
    Ring(notch,1);PaintRing(notch,BLACK)
    bar={host=host,base=base,pulse=pulse,low=low,notch=notch,anim=Pulse(pulse)}
    -- SC6C-6 (F4.SC-06): while the cue's frame is hidden (Ellesmere's pet frame hidden, or ours) the Low Glow is
    -- released, so Ellesmere's glow driver holds no job for it; the next show checks again and restarts it if wanted.
    -- Known cost (not fixable in Lua): on the secret route the frame stays shown with the engine's alpha (0 while the
    -- pet is healthy), so a chosen glow animates there all fight. The default glow is None.
    local own=bar
    base:SetScript('OnHide',function()
        if bar~=own then return end
        Arm(own.anim,false) -- LT-089: no pulse while hidden
        if own.glowOn then own.glowOn=nil;NS.ApplyEllesmereGlow(own.low,Settings(),'lowGlow',1,1,false,'bar') end
    end)
    base:SetScript('OnShow',function() if bar==own and On() and C.Check then C.Check() end end)
    return bar
end
local function LayoutBar()
    local s=Settings()
    local f,h=PetFrame()
    if not (f and FramePart()) then StopBar();if bar then bar.base:Hide() end;return end
    if not bar or bar.host~=f then
        StopBar();if bar then bar.base:Hide() end
        BuildBar(f)
    end
    local b=bar.base
    local lvl=h.GetFrameLevel and NS.SafeNumber(Read(h.GetFrameLevel,h))
    if lvl and b.SetFrameLevel then b:SetFrameLevel(lvl+4) end
    Around(b,h,s.edge,bar.low)
    -- The notch faces the screen centre (DESIGN_DECISIONS.md:60-61): the bar's inner end.
    local fx,ux=Read(f.GetCenter,f),Read(UIParent.GetCenter,UIParent)
    local side=(Number(fx) and Number(ux) and fx>ux) and 'LEFT' or 'RIGHT'
    local n=bar.notch
    local bh=NS.SafeNumber(Read(h.GetHeight,h),12)
    n:ClearAllPoints();n:SetPoint(side,h,side,0,0);n:SetSize(6,math.max(4,bh))
    b:SetAlpha(s.alpha);b:Show()
end
local function MarkSpot()
    local s=Settings()
    if rawget(s,'point') then return s.point,s.relPoint,s.x,s.y end
    return MARK_SPOT.point,MARK_SPOT.relPoint,MARK_SPOT.x,MARK_SPOT.y
end
local function PlaceMark()
    if not mark then return end
    local p,rp,x,y=MarkSpot()
    mark.base:ClearAllPoints();mark.base:SetPoint(p,UIParent,rp,x,y)
end
local function LayoutMark()
    local s=Settings()
    if not MarkPart() then StopMark();if mark then mark.base:Hide() end;return end
    if not mark then
        local base=CreateFrame('Frame',nil,UIParent)
        if base.EnableMouse then base:EnableMouse(false) end
        if base.SetFrameStrata then base:SetFrameStrata('MEDIUM') end
        local pulse=CreateFrame('Frame',nil,base);pulse:SetAllPoints(base)
        mark={base=base,pulse=pulse,fill=Block(pulse,false),hollow=Block(pulse,true),grey=Block(base,true),anim=Pulse(pulse)}
        local own=mark -- LT-089: as the bar, the pulse pauses while hidden and the next show checks again
        base:SetScript('OnHide',function() if mark==own then Arm(own.anim,false) end end)
        base:SetScript('OnShow',function() if mark==own and On() and C.Check then C.Check() end end)
    end
    mark.base:SetSize(s.size,s.size);PlaceMark();LayBlock(mark.hollow);LayBlock(mark.grey)
    mark.base:SetAlpha(s.markAlpha);mark.base:Show()
end
local function ApplyColours()
    local low,far=Colour('low'),Colour('far')
    if bar then PaintRing(bar.low,low);Paint(bar.notch.fill,far) end
    if mark then PaintBlock(mark.fill,low);PaintBlock(mark.hollow,low);PaintBlock(mark.grey,far) end
end
local function Layout()
    LayoutBar();LayoutMark();ApplyColours()
end
local function HideAll()
    StopBar();StopMark()
end

-------------------------------------------------------------------------------
-- The check (Warnings.lua lane engine key 'petCue'): pet events, the 0.25 s range job.
-------------------------------------------------------------------------------
-- One step curve pair {lowCurve, highCurve}, made once and re-pointed when the threshold changes
-- (readiness F1-B5 PERF RP-03): bounded for any saved threshold, fractional ones included, and nothing
-- is made on a health event. LuaCurveObject ClearPoints / AddPoint are documented (LuaCurveObjectAPI).
-- Each curve spans the whole input, 0 to 1, with both sides of the threshold pinned (player report
-- 2026-10-11: the edge pulsed on a pet at 100 %). The old pair stopped at the threshold, so every healthy
-- percent was read past the last point, which the docs leave undefined; Ellesmere's own health curves end
-- on a point at 1 (EUI_UnitFrames_Visibility.lua:121-122, EUI_Nameplates_Overlays.lua:162-165, 9.3.9).
local pair,pairT,pairOK
local function Curves(t)
    if pairT==t then return pairOK and pair or false end
    pairT,pairOK=t,false
    local CU,E=_G.C_CurveUtil,_G.Enum
    local step=type(E)=='table' and type(E.LuaCurveType)=='table' and E.LuaCurveType.Step
    if type(CU)~='table' or type(CU.CreateCurve)~='function' or not step then return false end
    local at=t/100;local edge=at+.0001 -- our own numbers: at or below the threshold is low
    local ok=pcall(function()
        if pair and not pair[1].ClearPoints then pair=nil end -- no re-pointing on this build: a new pair
        if not pair then
            local a,b=CU.CreateCurve(),CU.CreateCurve();a:SetType(step);b:SetType(step)
            pair={a,b}
        end
        local a,b=pair[1],pair[2]
        if a.ClearPoints then a:ClearPoints();b:ClearPoints() end
        a:AddPoint(0,1);a:AddPoint(at,1);a:AddPoint(edge,0);a:AddPoint(1,0)
        b:AddPoint(0,0);b:AddPoint(at,0);b:AddPoint(edge,1);b:AddPoint(1,1)
    end)
    if not ok then pair=nil;return false end
    pairOK=true
    return pair
end
-- An engine result that may be secret: usable only to pass to a setter.
local function Engine(curve)
    local fn=_G.UnitHealthPercent
    if type(fn)~='function' then return nil,false end
    local ok,v=pcall(fn,'pet',true,curve)
    if ok and (NS.IsSecret(v) or Number(v)) then return v,true end
    return nil,false
end
local state={route=nil,low=nil,far=nil,armed=false} -- tests and diagnostics; no table per check
C.state=state
local function Check()
    local s=Settings()
    if s.mode=='none' then return end
    if not cls then return end
    if not (cls.Class() and PetAlive() and cls.Known()) or cls.Away() then state.armed=false;state.route=nil;HideAll();return end
    local range=s.range
    local far=false
    if cls.Range and range~='never' then far=cls.Range()==false end -- nil (unknown) is never far
    local t=Threshold()
    local hp,max
    do local ok,a=pcall(UnitHealth,'pet');if ok then hp=a end end
    do local ok,a=pcall(UnitHealthMax,'pet');if ok then max=a end end
    local secret=NS.IsSecret(hp) or NS.IsSecret(max)
    local low,lowV,highV
    if not secret then
        if not (Number(hp) and Number(max) and max>0 and hp>0) then state.armed=false;state.route=nil;HideAll();return end
        low=hp/max*100<=t
        -- Nothing to show: no aura read (the cheap path on every health tick).
        if not low and not (far and range=='always') then state.armed=true;state.route='L';state.low,state.far=false,far;HideAll();return end
    else
        local c=(not cls.Engine or cls.Engine()~=false) and Curves(t) -- the class may switch the secret route off (a probe answer)
        local ok1,ok2
        if c then lowV,ok1=Engine(c[1]);highV,ok2=Engine(c[2]) end
        if not (ok1 and ok2) then state.armed=false;state.route=nil;HideAll();return end -- unknown on both routes
    end
    if cls.Quiet()~=false then state.armed=false;state.route=secret and 'E' or 'L';HideAll();return end -- under way or unknown
    state.armed=true;state.route=secret and 'E' or 'L';state.low,state.far=low,far
    local calm=s.pulse==false or (NS.EllesmereReduceMotion and NS.EllesmereReduceMotion())
    -- Branch on Lua booleans; engine values go straight to SetAlpha (never compared, never multiplied).
    if bar and FramePart() then
        if secret then bar.low:SetAlpha(lowV) else bar.low:SetAlpha(low and 1 or 0) end
        if far and range=='always' then bar.notch:SetAlpha(1)
        elseif far then if secret then bar.notch:SetAlpha(lowV) else bar.notch:SetAlpha(low and 1 or 0) end
        else bar.notch:SetAlpha(0) end
        Arm(bar.anim,not calm and (secret or low) and Drawn(bar.base,s.alpha))
        local glow=secret or low
        if bar.glowOn~=glow then
            bar.glowOn=glow or nil
            local c=Colour('low')
            NS.ApplyEllesmereGlow(bar.low,s,'lowGlow',bar.base:GetWidth(),bar.base:GetHeight(),glow,'bar',{r=c[1],g=c[2],b=c[3]})
        end
    end
    if mark and MarkPart() then
        if far then
            mark.fill:SetAlpha(0)
            if secret then mark.hollow:SetAlpha(lowV) else mark.hollow:SetAlpha(low and 1 or 0) end
            if range=='always' then if secret then mark.grey:SetAlpha(highV) else mark.grey:SetAlpha(low and 0 or 1) end
            else mark.grey:SetAlpha(0) end
        else
            mark.hollow:SetAlpha(0);mark.grey:SetAlpha(0)
            if secret then mark.fill:SetAlpha(lowV) else mark.fill:SetAlpha(low and 1 or 0) end
        end
        Arm(mark.anim,not calm and (secret or low) and Drawn(mark.base,s.markAlpha))
    end
end
C.Check=Check

-------------------------------------------------------------------------------
-- Sync, Unlock Mode, Reset.
-------------------------------------------------------------------------------
local registered=false
local function Register()
    if registered or not (EUI.MakeUnlockElement and EUI.RegisterUnlockElements) then return end
    registered=true
    EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key=MARK_KEY,label='Pet Health Mark',group='Unit Frames',order=645,noResize=true,
        getFrame=function() if MarkPart() then LayoutMark();ApplyColours() end;return mark and mark.base end,
        getSize=function() local s=Settings();return s.size,s.size end,
        isHidden=function() return not MarkPart() end,
        savePos=function(_,point,relPoint,x,y)
            if not (POINTS[point] and POINTS[relPoint] and NS.SafeNumber(x) and NS.SafeNumber(y)) then return end
            local s=Settings();s.point,s.relPoint,s.x,s.y=point,relPoint,x,y;PlaceMark()
        end,
        loadPos=function() local p,rp,x,y=MarkSpot();return {point=p,relPoint=rp,x=x,y=y} end,
        clearPos=function() local s=Settings();s.point,s.relPoint,s.x,s.y=nil,nil,nil,nil;PlaceMark() end,
        applyPos=PlaceMark})},'ForeverRefinements')
end
C.Registered=function() return registered end
local function LayoutNow()
    if not On() then return end
    Layout()
    if MarkPart() then Register() end
    Check()
end
-- Every setter, profile switch (Profiles.lua) and login. Off hides what exists and creates nothing.
local function SyncCue()
    -- Release deselected effects immediately, including while anchoring waits for combat to end.
    if not FramePart() then StopBar();if bar then bar.base:Hide() end end
    if not MarkPart() then StopMark();if mark then mark.base:Hide() end end
    if not On() then
        HideAll()
        if bar then bar.base:Hide() end
        if mark then mark.base:Hide() end
        NS.CancelAfterCombat(KEY)
        return
    end
    NS.AfterCombat(KEY,LayoutNow) -- anchoring to the pet frame only out of combat
    if NS.InCombat() then ApplyColours();Check() end
end
-- Mode and range change the events and the range job: the warning engine re-subscribes.
local function SyncAll() NS.SyncEllesmereWarnings();SyncCue() end
-- H-57 Amendment A (F4.H6a): with the Mend Pet Warning retired, PET HEALTH owns the Mend Pet threshold
-- (warnings.petLow; the warlock's Health Funnel At), so its Reset restores it too.
function C.Reset()
    local w=NS.EllesmereWarningSettings()
    if type(w)=='table' then w.petLow=nil end
    local s=Settings()
    for k in pairs(DEFAULTS) do if k~='mode' then s[k]=nil end end
    for k in pairs(s) do if k:find('^lowGlow') then s[k]=nil end end
    s.lowGlowMatch,s.lowGlowType=false,0 -- the glow returns to our own style, None
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKENS.low]=nil;saved[TOKENS.far]=nil end
    if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
    SyncAll()
end
function C.Frames() return bar,mark end

local feature={
    checks={petCue=Check},
    Events=function(_,Add)
        if not On() or not (cls and cls.Class()) then return false end
        Add(W.PET_EVENTS)
        return true -- death, travel and vehicles hide it (the away policy)
    end,
    PetPoll=function() return On() and cls~=nil and cls.Range~=nil and Settings().range~='never' end,
    -- Ellesmere may build its pet frame after our login sync: lay out again on a world load or a new pet.
    AfterEvent=function(event,unit)
        if (event=='PLAYER_ENTERING_WORLD' or event=='UNIT_PET' and unit=='player') and FramePart() and not (bar and bar.host==PetFrame()) then
            NS.AfterCombat(KEY,LayoutNow)
        end
    end,
}

-------------------------------------------------------------------------------
-- Header mock (s5 Preview): the low state on the Pet header's mock health bar and a sample Center
-- Mark beside it, through PetElements.lua's provider slots. Made once per header box; the eye is untimed.
-------------------------------------------------------------------------------
local previewOn=false
local mock
local function PaintMock(box,health)
    local s=Settings()
    if not mock or mock.box~=box then
        local edge=CreateFrame('Frame',nil,box)
        if edge.EnableMouse then edge:EnableMouse(false) end
        local m=CreateFrame('Frame',nil,box)
        if m.EnableMouse then m:EnableMouse(false) end
        mock={box=box,edge=edge,mark=m,fill=Block(m,false),hits={m,edge}}
    end
    local lvl=box.GetFrameLevel and NS.SafeNumber(box:GetFrameLevel())
    -- Above the header's "Disabled" overlay (box level +10, PetElements): the cue works without Pet Elements.
    if lvl and mock.edge.SetFrameLevel then mock.edge:SetFrameLevel(lvl+12);mock.mark:SetFrameLevel(lvl+12) end
    local show=previewOn and On()
    local edge=mock.edge
    Around(edge,health,s.edge);PaintRing(edge,Colour('low'));edge:SetAlpha(s.alpha) -- the live edge's helper (N4)
    if show and FramePart() and health then edge:Show() else edge:Hide() end
    local m=mock.mark
    m:SetSize(s.size,s.size);PaintBlock(mock.fill,Colour('low'));mock.fill:SetAlpha(1);m:SetAlpha(s.markAlpha)
    if show and MarkPart() then m:Show() else m:Hide() end
    return m,s.size,s.size,mock.hits
end
C.PaintMock=PaintMock
C.Mock=function() return mock end
function C.SetPreview(on) previewOn=on==true;if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end end

-------------------------------------------------------------------------------
-- Options: Hunter > Pet > PET HEALTH (RefinementOptions.lua).
-------------------------------------------------------------------------------
-- The class's rows (wording from its table). The hunter's section: the master with a Low and a Far Color, the Mend Pet
-- Threshold cog and Out of Mend Range, then the glow and pulse, then the mark size, then the Reset. The warlock has no range
-- part, so its section is the master with a Low Color and Pulse When Low, the glow beside the mark size, then the Reset.
local function AddOptions(Row)
    local WHY=cls.title
    local WHY_MARK='This option requires '..WHY..' set to Center Mark or Both.'
    local WHY_FRAME='This option requires '..WHY..' set to Pet Frame or Both.'
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Off() return not On() end
    local function NoMark() return not MarkPart() end
    local function NoFrame() return not FramePart() end
    local function Refresh() if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end end
    local function Put(k,v) Settings()[k]=v;SyncCue() end
    local function Pct(label,k,tip)
        return {type='slider',label=label,min=0,max=100,step=1,tooltip=tip,get=function() return math.floor(Settings()[k]*100+.5) end,
            set=function(v) v=NS.SafeNumber(v);if v and v>=0 and v<=100 then Put(k,v/100) end end}
    end
    local master={type='dropdown',text=cls.title,values=MODES,order=MODE_ORDER,tooltip=cls.masterTip,
        getValue=function() return Mode() end,
        setValue=function(v) if MODES[v] then Settings().mode=v;SyncAll();Refresh() end end}
    master.preview={tip='Preview the cue on the pet frame in the header',disabled=Off,disabledTooltip=WHY,
        show=function() C.SetPreview(true) end,hide=function() C.SetPreview(false) end}
    local swatches={}
    for _,p in ipairs(cls.far and {{'low','Low Color'},{'far','Far Color'}} or {{'low','Low Color'}}) do
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKENS[p[1]],p[2])
        if sw then
            local set,k=sw.setValue,p[1]
            sw.getValue=function() local c=Colour(k);return c[1],c[2],c[3],1 end
            sw.setValue=function(...) set(...);ApplyColours();Check();Refresh() end
            sw.disabled,sw.disabledTooltip=Off,WHY
            swatches[#swatches+1]=sw
        end
    end
    if #swatches>0 then master.swatches=swatches end
    master.cog={title=cls.title,disabled=Off,disabledTooltip=WHY,rows={
        {type='slider',label=cls.thresholdLabel,min=5,max=90,step=5,
            tooltip=cls.thresholdTip,
            get=function() return Threshold() end,
            set=function(v) v=NS.SafeNumber(v);if v and v>=5 and v<=90 then NS.EllesmereWarningSettings().petLow=v;W.Flush() end end},
        {type='slider',label='Edge Size',min=1,max=4,step=1,tooltip='The thickness of the edge around the pet health bar, in pixels.',
            get=function() return Settings().edge end,set=function(v) v=NS.SafeNumber(v);if v and v>=1 and v<=4 then Put('edge',math.floor(v+.5)) end end},
        Pct('Cue Opacity','alpha','The opacity of the edge and notch on the pet frame. The pet frame\'s own opacity applies on top.')}}
    local range=cls.far and {type='dropdown',text='Out of Mend Range',values=RANGES,order=RANGE_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='Only When Low shows the out-of-range state only while your pet needs Mend Pet. Always shows it whenever your pet is beyond Mend Pet range (20 yards).',
        getValue=function() return Settings().range end,
        setValue=function(v) if RANGES[v] then Settings().range=v;SyncAll() end end}
    local glow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Low',Settings,function() if bar then bar.glowOn=nil end;Check() end,
        {prefix='lowGlow',host='bar',disabled=function() return Off() or NoFrame() end,why=function() return Off() and WHY or WHY_FRAME end,
            tooltip='A glow on the pet frame cue while your pet is low.'})
    local pulse={type='toggle',text='Pulse When Low',disabled=Off,disabledTooltip=WHY,
        tooltip='The low cue pulses. Reduce Motion keeps it steady.',
        getValue=function() return Settings().pulse~=false end,setValue=function(v) Put('pulse',v==true) end}
    if range then Row(master,range);Row(glow or blank,pulse) end
    local size={type='slider',text='Center Mark Size',min=8,max=24,step=1,disabled=function() return Off() or NoMark() end,
        disabledTooltip=function() return Off() and WHY or WHY_MARK end,
        tooltip='The size of the center mark, in pixels. Move it in Unlock Mode (Pet Health Mark).',
        getValue=function() return Settings().size end,
        setValue=function(v) v=NS.SafeNumber(v);if v and v>=8 and v<=24 then Put('size',math.floor(v+.5)) end end}
    size.cog={title='Center Mark',disabled=size.disabled,disabledTooltip=size.disabledTooltip,
        rows={Pct('Center Mark Opacity','markAlpha','The opacity of the center mark.')}}
    -- Native move footer (EllesmereUI_Widgets_CogPopup.lua:1002-1027, 9.3.9): the mover owns positioning.
    size.move={title='Center Mark Position',disabled=size.disabled,disabledTooltip=size.disabledTooltip,
        rows={},footer={unlockKey=MARK_KEY}}
    if range then
        size.solo=true
        Row(size,blank)
    else
        Row(master,pulse);Row(glow or blank,size)
    end
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Pet Health',C.Reset,cls.resetTip,{cls.title})
    if reset then reset.solo=true end
    Row(reset or blank,blank)
end

-------------------------------------------------------------------------------
-- The class seam: one registration per character (hunter or warlock).
-------------------------------------------------------------------------------
function C.Register(class)
    if cls or type(class)~='table' then return end
    cls=class
    NS.SyncEllesmerePetHealthCue=SyncCue
    NS.AddEllesmerePetHealthCueOptions=AddOptions
    W.RegisterFeature(feature)
    if NS.SetEllesmerePetPreviewPart then NS.SetEllesmerePetPreviewPart('petHealthCue',{'PET HEALTH',cls.title},PaintMock) end
    NS.On('PLAYER_LOGIN','petHealthCue.boot',function() NS.Off('PLAYER_LOGIN','petHealthCue.boot');SyncCue() end)
end
C.Class=function() return cls end
-- The name of the class's heal (diagnostics and tests; the tooltips carry their own wording).
function C.HealName() return cls and type(cls.Name)=='function' and cls.Name() or nil end
