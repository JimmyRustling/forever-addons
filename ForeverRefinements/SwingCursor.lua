if EUI_CLIENT_BLOCKED then return end
-- Cursor Swing Rings: Auto Shot and melee rings around Ellesmere's cursor / GCD ring.
-- Options live in our own plugin section (Resource Bars > Swing Timer), built by
-- NS.AddEllesmereSwingCursorOptions. Plugin rules (PLUGINS_API.md): nothing here wraps or
-- hooks an Ellesmere function; we anchor to its public cursor frames and read its cursor
-- settings (through the kit's NS.EUIGlobal) at most once a second. Off: no event, no tick (C26);
-- on, the shared swing clocks (CoreSwingClocks) wake the rings and Ellesmere's shared mouse ticks them.
local EUI, FHK = _G.EllesmereUI, _G.FHKEllesmereNS
if not EUI or not FHK or not FHK.GetCursorSwingClock then return end
local root, rings, retryIcon, subscribed, swingFollow
local textures = {thin=true, light=true, normal=true, heavy=true, thick=true}
-- Ring nesting (player: the cursor circles took too much screen). Each ring's inner
-- edge sits RING_GAP units outside the ring it surrounds, instead of fixed 8 and 6
-- unit steps that made the stack 88 units wide and let the two swing rings touch.
-- Inner edges are the measured 50%-alpha band of Ellesmere's ring art (radius = 1).
local RING_INNER = {thin=.906, light=.859, normal=.813, heavy=.766, thick=.688}
-- 1.5 units is about 2 px at UI scale 0.8 on the player's 2560x1440 16-inch panel.
-- Auto Shot, the ring a hunter watches most, sits innermost of the two swing
-- rings; melee, the rare one, goes outside it (player: the stack read large,
-- with an empty band between the GCD and the Auto Shot ring).
local RING_GAP = 1.5
local function PublicNumber(v)
    return not (issecretvalue and issecretvalue(v)) and type(v)=='number' and v==v and v>-math.huge and v<math.huge
end
local MODES = {ranged=true, melee=true, combined=true, separate=true}
-- Saved on/off keys and the value a damaged entry falls back to; OPTIONAL keys read ~=false.
local FLAGS = {enabled=false, matchGCD=true, combatOnly=false, readinessColors=true, showMeleeReady=true,
    showRangedReady=false, avoidCast=true, showPlant=false}
local OPTIONAL = {'avoidGCD', 'showRetry', 'resetOnMelee'}
-- Hunters start on the Auto Shot ring; every other class on the melee ring (options review
-- 2026-10-06: a melee cursor swing ring for melee classes).
local DEFAULT_MODE = select(2, UnitClass('player')) == 'HUNTER' and 'ranged' or 'melee'
local function Unlocked()
    if FHK.EllesmereUnlockActive then return FHK.EllesmereUnlockActive() end
    if type(EUI.IsUnlockModeActive) == 'function' then local ok, v = pcall(EUI.IsUnlockModeActive, EUI); return ok and v == true end
    return false
end
-- The ring layout drawn. For a hunter the two Both values follow Swing Layout (swingTimers.hunterMode;
-- G-NEW-6 3.4, SwingIntegration.lua); every other class draws cfg.mode as saved.
local function RingMode(cfg)
    local m = cfg.mode
    local h = FHK.EllesmereHunterSwingStates
    if (m == 'combined' or m == 'separate') and h and h.RingBoth then return h.RingBoth() end
    return m
end
-- Show Plant Time (H-NEW-9, F7.H9): client 70425 holds Auto Shot until you have stood still 0.5 s plus latency
-- (FHK.GetPlantSeconds, CoreSwingClocks). The Auto Shot ring marks that last stretch, holds full while moving holds
-- the shot, and sweeps the plant once from a stop. The classes it serves: the hunter now; the wand classes (Shoot
-- 5019: PRIEST, MAGE, WARLOCK) join once probe P70425-1's wand half confirms the same rule (scope s10 item 3).
local PLANT_CLASSES = {HUNTER=true}
FHK.SwingPlantClasses = PLANT_CLASSES -- read on each Apply and option draw (the wand tests switch a class on here)
local PLANT_DUE = 1 -- the Due hold waits at most 1 s for the shot (the kit's 0.1-0.56 s lag; scope s5.1 state 4)
local function PlantClass() return PLANT_CLASSES[select(2, UnitClass('player'))] == true end
local function PlantWanted(cfg)
    return cfg.enabled == true and cfg.showPlant == true and PlantClass() and RingMode(cfg) ~= 'melee'
end
local function PlantColour(key, fallback)
    local c = FHK.Colours and FHK.Colours[key]
    return type(c) == 'table' and c or fallback
end
local STILL, MOVING = {.85, 1, .95}, {1, .82, 0}

------------------------------------------------------------------------------
-- Shared attack state, read by the rings and by the Swing States below (moved here from
-- SwingIntegration.lua in F1.4; the rings and MELEE READY serve every class).
------------------------------------------------------------------------------
do
local NS = FHK
local hunter = select(2, UnitClass('player')) == 'HUNTER'
local function Plain(value)
    return not (issecretvalue and issecretvalue(value)) and type(value)=='number' and value==value
end
-- Target range through the shared 0.1 s sample (Companion) when it is loaded.
local function TargetRange()
    local get=NS.GetEllesmereRangeSample or NS.GetUnitRange
    return get and get('target')
end
-- Melee readiness only earns its colour when melee is an option (player review: a full violet
-- MELEE READY at 30-35 yd was the loudest thing on screen). Actionable = in melee, or in the
-- deadzone (one step in). A momentary unknown read keeps the last real answer for the same
-- target; only a target never read counts as yes.
local nearAt,nearValue,knownValue,knownGuid
local function MeleeActionable(now)
    local guid=UnitGUID and UnitGUID('target')
    if issecretvalue and issecretvalue(guid) then guid=nil end
    if guid~=knownGuid then knownGuid,knownValue,nearAt=guid,nil,nil end
    if nearAt and now-nearAt<.2 then return nearValue end
    local range=TargetRange()
    local s=range and range.state
    if s==nil or s=='unknown' or not hunter and s=='distance' then
        if knownValue==nil then nearValue=true else nearValue=knownValue end
    else
        nearValue=s=='melee' or s=='close'
        knownValue=nearValue
    end
    nearAt=now
    return nearValue
end
NS.EllesmereMeleeActionable=MeleeActionable
-- Which attacks are switched on: the clocks' start / stop event state (C44: no IsCurrentSpell
-- polling), else the attack squares' event state.
local function AttacksOn()
    local ranged,melee
    if NS.GetAttackState then ranged,melee=NS.GetAttackState()
    elseif NS.EllesmereAttackState then ranged,melee=NS.EllesmereAttackState() end
    return ranged==true,melee==true
end
NS.EllesmereAttacksOn=AttacksOn
-- Each Auto Shot touches the melee clock for about 0.1 s (player trace): a real melee swing
-- lasts the weapon speed.
local function RealMeleeSwing(duration) return Plain(duration) and duration>=.5 end
NS.EllesmereRealMeleeSwing=RealMeleeSwing
-- Ellesmere's swing timer draws the swing rows (no fallback bars anywhere).
NS.EllesmereNativeSwingOwnsBars=true
end

-- Ellesmere's cursor settings (its private _ECL_AceDB global) through the kit's one funnel (C10).
local function CursorProfile()
    local db = FHK.EUIGlobal and FHK.EUIGlobal('_ECL_AceDB', 'table')
    return db and type(db.profile) == 'table' and db.profile or nil
end
-- F4.RF-P1 (RF-FEAT-01; ENGINEERING_STANDARD PERF-04): the ring tick (20 a second while a ring cools) asked for the
-- settings each time, and each time the whole table was checked again and a key list built (1.9 us and 96 B a tick).
-- The table checked last is answered as it is until it is no longer the saved one (a profile switch, an import or the
-- Reset puts another table there) or Apply runs (every option setter and Profiles' Resync call it).
local checked
local RING_COLOUR_KEYS = {'rangedColour', 'meleeColour'}
local function Settings()
    local saved = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB.swingCursor
    if saved ~= nil and saved == checked then return saved end
    checked = nil
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    FHKEllesmereDB.swingCursor = FHKEllesmereDB.swingCursor or {
        enabled=false, mode=DEFAULT_MODE, matchGCD=true, radius=27, ringTex='light', alpha=80, combatOnly=false,
        readinessColors=true, showMeleeReady=true, showRangedReady=false, combinedRings='two',
    }
    if type(FHKEllesmereDB.swingCursor)~='table' then FHKEllesmereDB.swingCursor = nil; return Settings() end
    local cfg = FHKEllesmereDB.swingCursor
    if cfg.mode == 'both' then cfg.mode = 'combined' end
    -- Damaged saved values (a hand edit, an old version) fall back to their defaults.
    if not MODES[cfg.mode] then cfg.mode = DEFAULT_MODE end
    for key, default in pairs(FLAGS) do
        if cfg[key] ~= nil and type(cfg[key]) ~= 'boolean' then cfg[key] = default end
    end
    for _, key in ipairs(OPTIONAL) do if type(cfg[key]) ~= 'boolean' then cfg[key] = nil end end
    if cfg.radius ~= nil and not PublicNumber(cfg.radius) then cfg.radius = 27 end
    if cfg.alpha ~= nil and not PublicNumber(cfg.alpha) then cfg.alpha = 80 end
    if cfg.ringTex ~= nil and not textures[cfg.ringTex] then cfg.ringTex = 'light' end
    -- Ring Scale % (used while Match GCD Appearance is off) and Ring Coloring (agent N, gap #17).
    if cfg.scale ~= nil and not (PublicNumber(cfg.scale) and cfg.scale >= 50 and cfg.scale <= 200) then cfg.scale = nil end
    if cfg.colourMode ~= nil and cfg.colourMode ~= 'custom' and cfg.colourMode ~= 'class' then cfg.colourMode = nil end
    for _, key in ipairs(RING_COLOUR_KEYS) do
        local c = cfg[key]
        if c ~= nil and not (type(c) == 'table' and PublicNumber(c.r) and PublicNumber(c.g) and PublicNumber(c.b)) then cfg[key] = nil end
    end
    if cfg.combinedRings ~= 'one' and cfg.combinedRings ~= 'two' then cfg.combinedRings = nil end
    if cfg.readinessColors == nil then cfg.readinessColors = true end
    if cfg.showMeleeReady == nil then cfg.showMeleeReady = true end
    if cfg.showRangedReady == nil then cfg.showRangedReady = false end
    if cfg.avoidCast == nil then cfg.avoidCast = true end
    cfg.combinedRings = cfg.combinedRings or 'two'
    checked = cfg
    return cfg
end
local anchor, lastX, lastY
local function Position(x, y, force)
    if not root or not root:IsShown() then return end
    local cursor = _G.EllesmereUICursorFrame
    local profile = CursorProfile()
    local gcd = profile and profile.gcd
    local native = cursor and cursor:IsShown() and cursor or
        (gcd and gcd.enabled and gcd.attached ~= false and _G.ECL_GCDRoot and _G.ECL_GCDRoot:IsShown() and _G.ECL_GCDRoot)
    if native then
        if anchor ~= native then
            root:ClearAllPoints(); root:SetPoint('CENTER', native, 'CENTER', 0, 0); anchor = native
        end
        -- Preserve its centre if the native reticle is hidden during camera look.
        if native.GetCenter then lastX, lastY = native:GetCenter() end
        return
    end
    -- Mouselook freezes the cursor sample; a ring that appears during it still takes that
    -- frozen point once (review S4) instead of where the last swing ended.
    local looking=IsMouselooking and IsMouselooking()
    if not force and not (issecretvalue and issecretvalue(looking)) and looking==true then return end
    -- Offsets are in the anchor's coordinate system, not the ring's own scale.
    local scale = UIParent:GetEffectiveScale()
    if not PublicNumber(x) or not PublicNumber(y) or not PublicNumber(scale) or scale<=0 then return end
    x, y = x / scale, y / scale
    if anchor ~= UIParent or lastX ~= x or lastY ~= y then
        root:ClearAllPoints(); root:SetPoint('CENTER', UIParent, 'BOTTOMLEFT', x, y)
        anchor, lastX, lastY = UIParent, x, y
    end
end
local function StopSwingFollow()
    if swingFollow then EUI.Mouse.UnsubscribeFrame('fhkSwingCursorFollow');swingFollow=nil end
end
local function SyncSwingFollow(x,y)
    if not root or not root:IsShown() then StopSwingFollow();return end
    local mouse=EUI.Mouse
    if mouse and mouse.Get and mouse.SubscribeFrame and mouse.UnsubscribeFrame then
        root:SetScript('OnUpdate',nil)
        if not swingFollow then
            local mx,my=mouse.Get()
            Position(mx,my,true)
            mouse.SubscribeFrame('fhkSwingCursorFollow',Position,true)
            swingFollow=true
        else
            -- State ticks already carry the shared sample. Re-anchor on visibility
            -- changes even at rest, without querying the cursor again each tick.
            if not PublicNumber(x) or not PublicNumber(y) then x,y=mouse.rawX,mouse.rawY end
            Position(x,y)
        end
    else Position(GetCursorPosition()) end
end
local function Create()
    root = CreateFrame('Frame', 'FHKEllesmereSwingCursor', UIParent)
    root:SetSize(64, 64); root:SetFrameStrata('TOOLTIP'); root:SetFrameLevel(9990); root:EnableMouse(false)
    rings = {}
    for _, kind in ipairs({'ranged', 'melee'}) do
        local cd = CreateFrame('Cooldown', nil, root, 'CooldownFrameTemplate')
        -- The template anchors to all of the 64-unit root, so SetSize alone never
        -- resized the sweep (player: the rings stayed large through every pass).
        cd:ClearAllPoints(); cd:SetPoint('CENTER'); cd:SetFrameLevel(root:GetFrameLevel() + 1)
        cd:SetHideCountdownNumbers(true); cd:SetDrawEdge(false); cd:SetDrawBling(false); cd:SetReverse(true)
        cd:EnableMouse(false); cd:Hide()
        cd.ready = root:CreateTexture(nil, 'OVERLAY')
        cd.ready:SetPoint('CENTER'); cd.ready:Hide()
        -- Dark mode backing: a black ring under the thin coloured sweep.
        cd.track = root:CreateTexture(nil, 'ARTWORK')
        cd.track:SetPoint('CENTER'); cd.track:Hide()
        rings[kind] = cd
    end
    root:Hide()
    root:SetAlpha(0)
    root._fhkHideAfterFade=true
    retryIcon=root:CreateTexture(nil,'OVERLAY')
    retryIcon:SetSize(16,16); retryIcon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\icons\\undo.png')
    retryIcon:Hide()
    root:SetScript('OnShow',SyncSwingFollow)
    root:SetScript('OnHide',StopSwingFollow)
end
local function Active(start, duration, finish, now)
    return type(start) == 'number' and type(duration) == 'number' and type(finish) == 'number' and
        (not issecretvalue or not (issecretvalue(start) or issecretvalue(duration) or issecretvalue(finish))) and
        duration > 0 and finish > now
end
-- The plant arc: a second sweep of the ring art over `fraction` of the Auto Shot ring from `at` (both fractions of
-- the ring), held still (Pause). The ring fills clockwise from 12 o'clock (SetReverse(true)); a plain (not reversed)
-- sweep paused at 1 - fraction draws the remaining part, the stretch just before 12 o'clock, and SetRotation turns it
-- back (counter-clockwise) by 1 - at - fraction of a turn so it starts at `at`. Made on first use; the sweep,
-- rotation, colour and texture are set only when they change (the tick allocates nothing).
local TURN = 2 * math.pi
local function MakeArc(owner, parent)
    local arc = CreateFrame('Cooldown', nil, parent, 'CooldownFrameTemplate')
    local level = owner:GetFrameLevel()
    arc:ClearAllPoints(); arc:SetPoint('CENTER'); arc:SetFrameLevel((type(level) == 'number' and level or 0) + 1)
    arc:SetHideCountdownNumbers(true); arc:SetDrawEdge(false); arc:SetDrawBling(false); arc:SetReverse(false)
    arc:EnableMouse(false); arc:Hide()
    owner.arc = arc
    return arc
end
local function PaintArc(owner, parent, on, c, fraction, size, path, alpha, at)
    local arc = owner.arc
    if not on then
        if arc and arc:IsShown() then arc:Hide() end
        return
    end
    arc = arc or MakeArc(owner, parent)
    if arc.size ~= size then arc:SetSize(size, size); arc.size = size end
    if arc.texture ~= path then arc:SetSwipeTexture(path); arc.texture = path end
    if arc.r ~= c[1] or arc.g ~= c[2] or arc.b ~= c[3] or arc.a ~= alpha then
        arc:SetSwipeColor(c[1], c[2], c[3], alpha); arc.r, arc.g, arc.b, arc.a = c[1], c[2], c[3], alpha
    end
    if arc.fraction ~= fraction or not arc:IsShown() then
        arc.fraction = fraction
        arc:SetCooldown(GetTime() - (1 - fraction) * 100, 100); arc:Pause()
    end
    local turn = (1 - (at or 1 - fraction) - fraction) * TURN
    if arc.turn ~= turn then arc:SetRotation(turn); arc.turn = turn end
    arc:Show()
end
-- Reused every tick (20 per second): Refresh allocates nothing.
local KINDS = {'ranged', 'melee'}
local starts, durations, finishes, busy = {}, {}, {}, {}
-- Ring geometry from our settings and Ellesmere's cursor settings (its saved GCD and cast
-- ring tables, read only). Worked out on Apply and at most once a second on ticks, so the
-- 20 Hz state tick never walks Ellesmere's tables.
local geom, geomAt, forceGeom = {}, nil, true
local function Geometry(cfg, now)
    if not forceGeom and geomAt and now - geomAt < 1 then return geom end
    forceGeom, geomAt = false, now
    local profile = CursorProfile()
    local gcd = profile and profile.gcd or {}
    local scale = cfg.matchGCD and (gcd.scale or 100) / 100 or (cfg.scale or 100) / 100
    local texture = cfg.matchGCD and gcd.ringTex or cfg.ringTex
    texture = textures[texture] and texture or 'light'
    local inner = RING_INNER[texture]
    local function Outside(edge) return (edge + RING_GAP) / inner end
    local radius = cfg.radius or 27
    if cfg.avoidGCD ~= false and gcd.enabled and gcd.attached ~= false then
        local nativeScale = (gcd.scale or 100) / 100
        radius = math.max(radius, Outside((gcd.radius or 30) * nativeScale / scale))
    end
    local cast = profile and profile.castCircle
    if cfg.avoidCast ~= false and cast and cast.enabled and cast.attached ~= false then
        radius = math.max(radius, Outside((cast.radius or 30) * (cast.scale or 100) / 100 / scale))
    end
    geom.scale, geom.texture, geom.radius = scale, texture, radius
    geom.outer = Outside(radius) -- melee ring around Auto Shot
    geom.alpha = (cfg.matchGCD and gcd.alpha or cfg.alpha or 80) / 100
    return geom
end
local previewAt
local plantOn = false -- Show Plant Time wanted now (PlantWanted, set on Apply)
local plantPreview = false -- the Show Plant Time eye: the header sample shows the Held state
local customRGB = {ranged = {}, melee = {}}
local classRGB
local function ClassRGB()
    if classRGB then return classRGB end
    local _, class = UnitClass('player')
    local colors = rawget(_G, 'RAID_CLASS_COLORS')
    local cc = type(colors) == 'table' and type(class) == 'string' and colors[class]
    classRGB = type(cc) == 'table' and type(cc.r) == 'number' and {cc.r, cc.g, cc.b} or {1, 1, 1}
    return classRGB
end
local function Unsubscribe()
    if subscribed and EUI.Mouse then EUI.Mouse.UnsubscribeTick('fhkSwingCursorState') end
    subscribed = nil
end
local function Refresh(x,y)
    local cfg = Settings()
    if not cfg.enabled then if root then root:Hide() end;StopSwingFollow();return end
    if not root then Create() end
    -- The preview eye shows both rings for five seconds, in and out of combat.
    local previewing = previewAt ~= nil and GetTime() < previewAt + 5
    if Unlocked() or not previewing and cfg.combatOnly and not UnitAffectingCombat('player') then root:Hide();StopSwingFollow();return end
    local now, shown = GetTime(), false
    local g = Geometry(cfg, now)
    -- Scale and the retry anchor change rarely: set them only on change (review S7, 20 ticks a second).
    if root._fhkScale ~= g.scale then root:SetScale(g.scale); root._fhkScale = g.scale end
    local texture, radius, outer, alpha = g.texture, g.radius, g.outer, g.alpha
    for _, kind in ipairs(KINDS) do
        starts[kind], durations[kind], finishes[kind] = FHK.GetCursorSwingClock(kind)
        busy[kind] = Active(starts[kind], durations[kind], finishes[kind], now)
    end
    if previewing then
        starts.ranged, durations.ranged, finishes.ranged = previewAt, 5, previewAt + 5
        starts.melee, durations.melee, finishes.melee = previewAt, 4, previewAt + 4
        busy.ranged, busy.melee = true, now < previewAt + 4
    end
    local mode = RingMode(cfg)
    local combined = mode == 'combined'
    local palette = FHK.EllesmerePalette or {}
    -- Cooling rings keep their weapon colour, also when both cool: a grey swing
    -- ring read like the white GCD ring beside it (player). Two sweeping rings
    -- already say both are cooling; the bars keep their BOTH CD label.
    local green, brown = palette.shoot or {.25,.84,.66}, palette.melee or {.78,.61,.43}
    -- Like the bars: rings show while cooling; melee counts with auto attack on or a real swing.
    local shooting, swinging = true, true
    if FHK.EllesmereAttacksOn then shooting, swinging = FHK.EllesmereAttacksOn() end
    if previewing then shooting, swinging = true, true end
    -- Show Plant Time (H-NEW-9 s5.1): only with Auto Shot (or Shoot) on, never during the master eye's sample.
    local plant = plantOn and shooting and not previewing
    local moving, stopAt, plantSeconds = false, nil, 0
    if plant then
        if FHK.GetPlayerMovement then moving, stopAt = FHK.GetPlayerMovement() end
        if not PublicNumber(stopAt) then stopAt = nil end
        plantSeconds = FHK.GetPlantSeconds and FHK.GetPlantSeconds(now) or .5
    end
    local cue, cueStart, cueDuration, cueEnd
    if FHK.GetAutoShotCue then cue,cueStart,cueDuration,cueEnd=FHK.GetAutoShotCue() end
    -- While you move with the shot on, the plant hold wins over the retry sweep (a quiet failure then is the plant).
    local showCue=cfg.showRetry ~= false and (cue=='retry' or cue=='cast') and not (plant and moving) and
        (combined or mode=='separate' or mode=='ranged') and Active(cueStart,cueDuration,cueEnd,now)
    if showCue then
        starts.ranged,durations.ranged,finishes.ranged=cueStart,cueDuration,cueEnd
        busy.ranged=true
    end
    local retryColour = palette.retry or {198/255,1,61/255} -- retry: acid lime, its own colour
    retryIcon:SetVertexColor(retryColour[1],retryColour[2],retryColour[3],alpha)
    if retryIcon._fhkOuter ~= outer then retryIcon:ClearAllPoints(); retryIcon:SetPoint('TOP',root,'CENTER',0,-outer-6); retryIcon._fhkOuter = outer end
    retryIcon:SetShown(showCue and cue=='retry' or false)
    -- Melee ready lights only when melee is actionable, like the swing bar's
    -- MELEE READY (player screenshot: a violet ring at 20-25 yards).
    local meleeReach = not FHK.EllesmereMeleeActionable or FHK.EllesmereMeleeActionable(now)
    if previewing then meleeReach = true end
    -- The plant state of the Auto Shot ring: cool (an arc on the running clock: while moving, its last plant time in the
    -- Moving color; after a stop in this cycle, the plant time from the stop in the Still color; standing all cycle,
    -- none), held (moving, the clock over or none yet), plant (one sweep from the stop), due (full until the shot lands,
    -- at most PLANT_DUE after the later of the clock's end and the plant's end). The ring never claims when the shot
    -- comes: stops a second or more before the end still slipped it 0.3-0.45 s (scope review SR-H9-1); P-H9-1 settles
    -- it. Nil: today's ring.
    local plantState
    if plant then
        if busy.ranged then
            plantState = not showCue and PublicNumber(durations.ranged) and durations.ranged > .5 and PublicNumber(starts.ranged) and
                (moving or stopAt and stopAt >= starts.ranged) and 'cool' or nil
        elseif moving then plantState = 'held'
        elseif stopAt and now < stopAt + plantSeconds then plantState = 'plant'
        else
            local from = math.max(PublicNumber(finishes.ranged) and finishes.ranged or 0, stopAt and stopAt + plantSeconds or 0)
            if from > 0 and now < from + PLANT_DUE then plantState = 'due' end
        end
    end
    -- Each Auto Shot touches the shared melee clock for about 0.1 s (review S2): like the bars,
    -- the melee clock only counts with auto attack on or a real swing.
    busy.melee = busy.melee and (swinging or FHK.EllesmereRealMeleeSwing and FHK.EllesmereRealMeleeSwing(durations.melee)) and true or false
    for kind, cd in pairs(rings) do
        local wanted = combined or mode == 'separate' or mode == kind
        local ready = wanted and not busy[kind] and
            (kind == 'melee' and cfg.showMeleeReady and (busy.ranged or swinging) and meleeReach or
             kind == 'ranged' and cfg.showRangedReady and busy.melee)
        local start, duration = starts[kind], durations[kind]
        -- Melee cooling counts only with auto attack on (the bars' rule).
        local cooling = wanted and busy[kind] and (kind ~= 'melee' or meleeReach and (swinging or
            FHK.EllesmereRealMeleeSwing and FHK.EllesmereRealMeleeSwing(durations.melee)))
        local single = combined and cfg.combinedRings == 'one'
        local clock = kind
        if single then
            ready = false
            if kind == 'melee' then cooling = false
            elseif busy.ranged then cooling = true
            -- One ring on the melee clock wears the melee colour, with the melee gating (review S3).
            elseif busy.melee and meleeReach then cooling = true; clock = 'melee'; start, duration = starts.melee, durations.melee end
        end
        -- Show Plant Time: only on the ring that shows the Auto Shot clock (One Ring included).
        local ps = wanted and kind == 'ranged' and clock == 'ranged' and plantState or nil
        if ps == 'held' or ps == 'due' then ready, cooling = true, false
        elseif ps == 'plant' then ready, cooling, start, duration = false, true, stopAt, plantSeconds end
        if cooling or ready then
            cd.fading=nil
            local twoRings = combined and not single or mode == 'separate'
            local size = (twoRings and kind == 'melee' and outer or radius) * 2
            cd:SetSize(size, size)
            local c = FHK.EllesmereSwingColors and FHK.EllesmereSwingColors[clock] or {1, 1, 1}
            if cfg.readinessColors then
                -- Melee-ready brown only when melee is an option (review S3: it showed at 20-35 yd).
                if single and busy.ranged and not busy.melee and cfg.showMeleeReady and meleeReach then c = brown
                else c = clock == 'melee' and ready and brown or clock == 'ranged' and green or c end
            end
            if kind=='ranged' and showCue then c=cue=='retry' and retryColour or
                (FHK.EllesmereSwingColors and FHK.EllesmereSwingColors.cast or {1,.435,.694}) end
            -- Ring Coloring: Custom (a color per ring) or Class Color; the Auto Shot cast / retry cue keeps its own.
            if not (kind=='ranged' and showCue) then
                if cfg.colourMode == 'custom' then c = customRGB[clock] or c
                elseif cfg.colourMode == 'class' then c = ClassRGB() end
            end
            if ps == 'held' then c = PlantColour('plantMoving', MOVING)
            elseif ps == 'plant' or ps == 'due' then c = PlantColour('plantStill', STILL) end
            -- Dark mode: a black outline ring, with the state colour as a thin sweep on it.
            local dark = FHK.EllesmereDarkMode and FHK.EllesmereDarkMode()
            local path = 'Interface\\AddOns\\EllesmereUIQoL\\Media\\ring_' .. (dark and 'thin' or texture) .. '.tga'
            if dark then
                local track = 'Interface\\AddOns\\EllesmereUIQoL\\Media\\ring_heavy.tga'
                if cd.trackTexture ~= track then cd.track:SetTexture(track); cd.trackTexture = track end
                cd.track:SetSize(size, size); cd.track:SetVertexColor(0, 0, 0, .85 * alpha); cd.track:Show()
            else cd.track:Hide() end
            -- Resetting swipe textures continuously can interrupt client drawing.
            if cd.texture ~= path then cd:SetSwipeTexture(path); cd.ready:SetTexture(path); cd.texture = path end
            cd:SetSwipeColor(c[1], c[2], c[3], alpha)
            cd.ready:SetSize(size, size); cd.ready:SetVertexColor(c[1],c[2],c[3],alpha)
            cd.ready:SetShown(ready)
            if cooling and (cd.start ~= start or cd.duration ~= duration or not cd:IsShown() or not root:IsShown()) then
                cd.start, cd.duration = start, duration; cd:SetCooldown(start, duration)
            end
            cd:SetShown(cooling); shown = true
            -- Off (no plant state, no arc made): one test per tick.
            if ps == 'cool' and cooling then
                local span, at = math.min(1, plantSeconds / duration), nil
                if not moving then
                    at = math.min(1, math.max(0, (stopAt - start) / duration))
                    span = math.min(span, 1 - at)
                end
                if span > 0 then
                    PaintArc(cd, root, true, moving and PlantColour('plantMoving', MOVING) or PlantColour('plantStill', STILL),
                        span, size, path, alpha, at)
                else PaintArc(cd, root, false) end
            elseif cd.arc then PaintArc(cd, root, false) end
        elseif not busy.ranged and not busy.melee and root._fhkCursorCooling then
            -- Hold the terminal ring during the shared smooth fade-out.
            cd:Hide(); cd.ready:SetShown(cd.start~=nil or cd.fading==true)
            cd.fading=cd.ready:IsShown()
            if not cd.fading then cd.track:Hide() end
            cd.start,cd.duration=nil,nil
            if cd.arc then cd.arc:Hide() end
        else cd:Hide(); cd.ready:Hide(); cd.track:Hide(); cd.start,cd.duration,cd.fading=nil,nil,nil;if cd.arc then cd.arc:Hide() end end
    end
    if shown then root._fhkCursorCooling=true end
    if FHK.FadeEllesmere then FHK.FadeEllesmere(root,shown)
    else root:SetShown(shown) end
    SyncSwingFollow(x,y)
    -- Nothing running and the rings faded out: the state tick sleeps until the next swing,
    -- cast or attack event wakes it (Apply).
    if not shown and not root:IsShown() and not busy.ranged and not busy.melee then Unsubscribe() end
end
-- Off: nothing registered (C26). On: the shared swing clocks call Wake after each swing, cast or
-- attack event (they listen only while a consumer does), and combat start / end re-check Combat Only.
-- Show Plant Time also takes the movement edges from the clocks' one tracker (H-NEW-9 s6), only while it is wanted.
local Wake
local listening, listenMove
local function Listen(on, move)
    move = on and move == true or false
    if on == listening and move == listenMove then return end
    local was = listening
    listening, listenMove = on, move
    if FHK.UseSwingClocks then FHK.UseSwingClocks('swingRings', on and Wake or nil, move) end
    if FHK.On and on ~= was then
        for _, event in ipairs({'PLAYER_REGEN_ENABLED', 'PLAYER_REGEN_DISABLED'}) do
            if on then FHK.On(event, 'swingRings', Wake) else FHK.Off(event, 'swingRings') end
        end
    end
end
local COLOUR_KEYS = {ranged='rangedColour', melee='meleeColour'}
local function Apply()
    checked = nil -- a setter changed the table in place: check it again
    local cfg, mouse = Settings(), EUI.Mouse
    forceGeom = true
    plantOn = PlantWanted(cfg)
    Listen(cfg.enabled == true, plantOn)
    -- Custom ring colors, read once per change (the tick allocates nothing).
    local palette = FHK.EllesmerePalette or {}
    for clock, key in pairs(COLOUR_KEYS) do
        local c, t = cfg[key], customRGB[clock]
        local d = clock == 'ranged' and (palette.shoot or {.25,.84,.66}) or (palette.melee or {.78,.61,.43})
        if type(c) == 'table' then t[1], t[2], t[3] = c.r, c.g, c.b else t[1], t[2], t[3] = d[1], d[2], d[3] end
    end
    if cfg.enabled and mouse and not subscribed then
        mouse.SubscribeTick('fhkSwingCursorState', .05, Refresh)
        subscribed = true
    elseif not cfg.enabled and mouse and subscribed then
        mouse.UnsubscribeTick('fhkSwingCursorState')
        subscribed = nil
    end
    Refresh()
end
-- A movement edge wakes the rings only while Auto Shot (or Shoot) is on: nothing to draw otherwise.
Wake = function(event)
    if (event == 'PLAYER_STARTED_MOVING' or event == 'PLAYER_STOPPED_MOVING') and not (FHK.GetAttackState and FHK.GetAttackState() == true) then return end
    Apply()
end
FHK.ApplySwingCursor = Apply
-- Options: Forever Refinements > Resource Bars > Swing Timer > CURSOR SWING RINGS.
-- Attack squares and Restart Bow After Melee have their own sections on the same tab
-- (Auto Attack Indicators, Hunter Timing Compatibility), so they are not repeated here.
-- Preview eye: both rings around the cursor for five seconds (Auto Shot over five seconds,
-- melee over four), then the normal fade. hide ends it early.
function FHK.PreviewEllesmereSwingRings(on)
    previewAt = on and GetTime() or nil
    Apply()
end
-- Live header preview (G11; Resource Bars > Swing Timer header, view Cursor Swing Rings): the
-- rings as configured (Mode, Combined Layout, radius and the GCD / cast ring clearance, texture,
-- opacity, scale, Ring Coloring, Show Melee Ready Ring, dark mode) on a sample weave that loops:
-- Auto Shot cooling, melee ready (or cooling). Built only while that header shows; nothing runs
-- in combat for it. Off: dimmed, as the swing bar previews are.
local SAMPLE_RING = {ranged = {.6, 3}, melee = {.35, 2.6}}
local ringPreview
local function SampleColour(cfg, clock, ready)
    local palette = FHK.EllesmerePalette or {}
    local c = FHK.EllesmereSwingColors and FHK.EllesmereSwingColors[clock] or {1, 1, 1}
    if cfg.readinessColors then
        if clock == 'melee' and ready then c = palette.melee or {.78,.61,.43}
        elseif clock == 'ranged' then c = palette.shoot or {.25,.84,.66} end
    end
    if cfg.colourMode == 'custom' then
        local saved = cfg[clock == 'ranged' and 'rangedColour' or 'meleeColour']
        if type(saved) == 'table' and PublicNumber(saved.r) then c = {saved.r, saved.g, saved.b} end
    elseif cfg.colourMode == 'class' then c = ClassRGB() end
    return c
end
local function RestartSample(cd)
    -- Only while the header shows: a closed panel leaves it stopped; the next repaint restarts it.
    if not cd:IsVisible() then cd.start = nil; return end
    local d = SAMPLE_RING[cd.kind][2]
    cd.start, cd.duration = GetTime(), d
    cd:SetCooldown(cd.start, d)
end
function FHK.RepaintEllesmereSwingRingsPreview()
    local f = ringPreview
    if not f or not f:GetParent() then return 0 end
    local cfg = Settings()
    forceGeom = true
    local now = GetTime()
    local g = Geometry(cfg, now)
    local mode = RingMode(cfg)
    local combined = mode == 'combined'
    local single = combined and cfg.combinedRings == 'one'
    local twoRings = combined and not single or mode == 'separate'
    local dark = FHK.EllesmereDarkMode and FHK.EllesmereDarkMode()
    local path = 'Interface\\AddOns\\EllesmereUIQoL\\Media\\ring_' .. (dark and 'thin' or g.texture) .. '.tga'
    local biggest = 0
    for kind, cd in pairs(f.rings) do
        local wanted = combined or mode == 'separate' or mode == kind
        if single and kind == 'melee' then wanted = false end
        -- The weave sample: melee reads ready while Auto Shot cools, when that ring would show it.
        local ready = kind == 'melee' and twoRings and cfg.showMeleeReady == true
        -- Show Plant Time on the Auto Shot sample: the arc from a sample stop in the Still color; with its eye, the Held state.
        local plantSample = kind == 'ranged' and cfg.showPlant == true and PlantClass()
        local held = plantSample and plantPreview
        if held then ready = true end
        if wanted then
            local size = (twoRings and kind == 'melee' and g.outer or g.radius) * 2
            biggest = math.max(biggest, size)
            local c = held and PlantColour('plantMoving', MOVING) or SampleColour(cfg, kind, ready)
            if kind == 'ranged' then
                -- The sample stop sits at 40 % of the sample swing: the plant time from it, in the Still color.
                PaintArc(cd, f, plantSample and not held, PlantColour('plantStill', STILL),
                    math.min(.6, (FHK.GetPlantSeconds and FHK.GetPlantSeconds() or .5) / SAMPLE_RING.ranged[2]), size, path, g.alpha, .4)
            end
            cd:SetSize(size, size)
            cd:SetSwipeTexture(path); cd.ready:SetTexture(path)
            cd:SetSwipeColor(c[1], c[2], c[3], g.alpha)
            cd.ready:SetSize(size, size); cd.ready:SetVertexColor(c[1], c[2], c[3], g.alpha)
            if dark then
                cd.track:SetTexture('Interface\\AddOns\\EllesmereUIQoL\\Media\\ring_heavy.tga')
                cd.track:SetSize(size, size); cd.track:SetVertexColor(0, 0, 0, .85 * g.alpha); cd.track:Show()
            else cd.track:Hide() end
            cd.ready:SetShown(ready)
            if ready then cd:Hide()
            else
                if not cd.start then
                    local s = SAMPLE_RING[kind]
                    cd.start, cd.duration = now - s[1] * s[2], s[2]
                    cd:SetCooldown(cd.start, cd.duration)
                end
                cd:Show()
            end
        else cd:Hide(); cd.ready:Hide(); cd.track:Hide();if cd.arc then cd.arc:Hide() end end
    end
    f:SetScale(g.scale)
    f:SetAlpha(cfg.enabled and 1 or .35)
    biggest = math.max(biggest, 2)
    f:SetSize(biggest, biggest)
    f.size = biggest * g.scale
    return f.size
end
function FHK.BuildEllesmereSwingRingsPreview(parent)
    if type(parent) ~= 'table' then return nil end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return nil end
    local f = CreateFrame('Frame', nil, parent)
    f:SetPoint('CENTER', parent, 'CENTER', 0, 0); f:EnableMouse(false)
    f.rings = {}
    for _, kind in ipairs({'ranged', 'melee'}) do
        local cd = CreateFrame('Cooldown', nil, f, 'CooldownFrameTemplate')
        cd:ClearAllPoints(); cd:SetPoint('CENTER'); cd:EnableMouse(false)
        cd:SetHideCountdownNumbers(true); cd:SetDrawEdge(false); cd:SetDrawBling(false); cd:SetReverse(true)
        cd.ready = f:CreateTexture(nil, 'OVERLAY'); cd.ready:SetPoint('CENTER'); cd.ready:Hide()
        cd.track = f:CreateTexture(nil, 'ARTWORK'); cd.track:SetPoint('CENTER'); cd.track:Hide()
        cd.kind = kind
        -- The sample swing loops while the header shows.
        cd:SetScript('OnCooldownDone', RestartSample)
        if kind == 'ranged' then MakeArc(cd, f) end -- the plant arc sample (H-NEW-9): made with the header, never on repaint
        f.rings[kind] = cd
    end
    ringPreview = f
    FHK.RepaintEllesmereSwingRingsPreview()
    return f
end
-- Show Plant Time (H-NEW-9 s5.3): the toggle beside Ring Scale % (it filled that blank half, N15), its two colors as
-- one multiSwatch (N20) and an untimed eye that shows the Held state in the header (N8).
local NO_RING = 'This option needs a Mode with an Auto Shot ring'
local function PlantRow(cfg, off, OFF, noRanged, Apply)
    if not PlantClass() then return nil end -- RU-B13-3: a hunter-only row; the wand classes get it when they join PLANT_CLASSES
    local function Grey() return off() or noRanged() end
    local function Why() if off() then return OFF end return NO_RING end
    local row = {type='toggle', text='Show Plant Time',
        tooltip='Marks the last half second of the Auto Shot ring, when you must stand still. While you move it changes color and the ring waits full until you stop.',
        getValue=function() return cfg.showPlant == true end,
        setValue=function(v) cfg.showPlant = v == true; if not v then plantPreview = false end; Apply() end,
        disabled=Grey, disabledTooltip=Why}
    row.preview = {tip='Preview the ring held by moving in the header', disabled=function() return Grey() or cfg.showPlant ~= true end,
        disabledTooltip=function() return Grey() and Why() or 'Show Plant Time' end,
        show=function() plantPreview = true; Apply() end, hide=function() plantPreview = false; Apply() end}
    local swatches = {}
    for _, t in ipairs({{'plantStill', 'Plant Still Color'}, {'plantMoving', 'Plant Moving Color'}}) do
        local w = FHK.EllesmereColorSwatch and FHK.EllesmereColorSwatch(t[1], t[2])
        if w then
            local set = w.setValue
            w.setValue = function(...) set(...); Apply() end
            w.disabled, w.disabledTooltip = Grey, Why
            swatches[#swatches + 1] = w
        end
    end
    if #swatches > 0 then row.swatches = swatches end
    return row
end
function FHK.AddEllesmereSwingCursorOptions(Row)
    -- An option change also repaints the Swing Timer header while it previews the rings (G11).
    local Apply = function()
        FHK.ApplySwingCursor()
        if FHK.RepaintEllesmereSwingHeader then FHK.RepaintEllesmereSwingHeader() end
    end
    -- Rows read the live table on every call (tracker A1: a profile switch hands out a new one).
    -- The kit's live view; a plain one when this file runs without Bootstrap (validation worlds).
    local cfg = FHK.EllesmereLiveSettings and FHK.EllesmereLiveSettings(Settings)
        or setmetatable({}, {__index=function(_,k) return Settings()[k] end, __newindex=function(_,k,v) Settings()[k]=v end})
    local off = function() return not cfg.enabled end
    local OFF = 'Cursor Swing Rings'
    local function Needs(c, test, why)
        c.disabled = function() return off() or (test and test() or false) end
        c.disabledTooltip = function() return off() and OFF or why end
        return c
    end
    local blank = FHK.EllesmereKitBlank and FHK.EllesmereKitBlank() or {type='label', text=''}
    -- The master hides the rows below it while off (Kit v2 dependsOn, Ellesmere's section gate);
    -- they keep their disabled state for older cores.
    local master = {type='toggle', text='Cursor Swing Rings', tooltip='Swing rings around the cursor for Auto Shot and melee, next to Ellesmere\'s GCD ring.',
        getValue=function() return cfg.enabled end,
        setValue=function(v) cfg.enabled = v; if not v then previewAt = nil end; Apply() end}
    master.preview = {tip='Show both swing rings around the cursor for five seconds', duration=5, disabled=off, disabledTooltip=OFF,
        show=function() FHK.PreviewEllesmereSwingRings(true) end, hide=function() FHK.PreviewEllesmereSwingRings(false) end}
    -- A hunter's two Both values read and write Swing Layout (G-NEW-6 3.4): FHK.EllesmereHunterSwingStates
    -- (SwingIntegration.lua) carries the mapping and the tooltip; cfg.mode changes only between Auto
    -- Shot, Melee and Both, so another class on the same profile keeps its own Both value.
    local mode = Needs({type='dropdown', text='Mode', values={ranged='Auto Shot',melee='Melee',combined='Both - Combined',separate='Both - Separate'},
        tooltip='Which swing clocks get a ring. Combined shares one area; Separate always draws both rings.',
        order={'combined','melee','ranged','separate'}, getValue=function() return RingMode(cfg) end,
        setValue=function(v)
            local h = FHK.EllesmereHunterSwingStates
            if (v == 'combined' or v == 'separate') and h and h.SetRingBoth then
                local both = h.SetRingBoth(v)
                if cfg.mode ~= 'combined' and cfg.mode ~= 'separate' then cfg.mode = both end
            else cfg.mode = v end
            Apply()
        end})
    do local h = FHK.EllesmereHunterSwingStates; if h and h.RING_MODE_TIP then mode.tooltip = h.RING_MODE_TIP end end
    local RawRow = Row
    Row = function(l, r, adv)
        for _, c in ipairs({l, r}) do if type(c) == 'table' and c ~= master and c.dependsOn == nil then c.dependsOn = OFF end end
        return RawRow(l, r, adv)
    end
    Row(master, mode)
    Row(Needs({type='toggle', text='Match GCD Appearance', getValue=function() return cfg.matchGCD end,
            tooltip='Use the GCD ring texture, scale and opacity. Radius stays independent.',
            setValue=function(v) cfg.matchGCD=v; Apply() end}),
        Needs({type='toggle', text='Combat Only', tooltip='Shows the swing rings only while you are in combat.',
            getValue=function() return cfg.combatOnly end, setValue=function(v) cfg.combatOnly=v; Apply() end}))
    -- Ring Coloring (Ellesmere's dropdown + swatches pattern): Swing State (the readiness colors:
    -- Shooting while Auto Shot cools, Melee when melee is ready), Swing Colors (each ring keeps its
    -- swing color), Custom (a swatch per ring) or Class Color. The Auto Shot cast and retry cues
    -- keep their own colors. Saved keys: readinessColors (as before) and colourMode.
    local custom = function() return cfg.colourMode ~= 'custom' end
    local CUSTOM = 'This option requires Ring Coloring set to Custom'
    local function RingSwatch(key, tip, fallback)
        return {tooltip=tip, hasAlpha=false,
            disabled=function() return off() or custom() end, disabledTooltip=function() return off() and OFF or CUSTOM end,
            getValue=function()
                local c = cfg[key]
                if type(c) == 'table' then return c.r, c.g, c.b, 1 end
                local p = FHK.EllesmerePalette or {}
                local d = p[fallback] or {1, 1, 1}
                return d[1], d[2], d[3], 1
            end,
            setValue=function(r, g, b)
                if type(r) ~= 'number' or type(g) ~= 'number' or type(b) ~= 'number' then return end
                cfg[key] = {r=r, g=g, b=b}; Apply()
            end}
    end
    local colouring = Needs({type='dropdown', text='Ring Coloring',
        values={state='Swing State', swing='Swing Colors', custom='Custom', class='Class Color'}, order={'state','swing','custom','class'},
        tooltip='Swing State: Auto Shot cools in the Shooting color and a ready melee ring shows in the Melee color (the Hunter colors). Swing Colors: each ring keeps its swing color. Custom: the swatches, Auto Shot ring first. Class Color: your class color. The Auto Shot cast and retry cues keep their own colors.',
        getValue=function()
            if cfg.colourMode == 'custom' or cfg.colourMode == 'class' then return cfg.colourMode end
            return cfg.readinessColors and 'state' or 'swing'
        end,
        setValue=function(v)
            if v == 'custom' or v == 'class' then cfg.colourMode = v
            elseif v == 'state' or v == 'swing' then cfg.colourMode = nil; cfg.readinessColors = v == 'state' end
            Apply()
        end})
    colouring.swatches = {RingSwatch('rangedColour', 'Custom Auto Shot Ring Color', 'shoot'), RingSwatch('meleeColour', 'Custom Melee Ring Color', 'melee')}
    Row(Needs({type='slider', text='Radius', min=12,max=100,step=1,getValue=function() return cfg.radius or 27 end,
            tooltip='Smallest swing ring radius. Swing rings sit just outside an attached GCD or cast ring; the melee ring sits just outside Auto Shot.',
            setValue=function(v) cfg.radius=v; Apply() end}), colouring)
    local noMelee = function() return cfg.mode == 'ranged' end
    local noRanged = function() return cfg.mode == 'melee' end
    Row(Needs({type='toggle',text='Show Melee Ready Ring',getValue=function() return cfg.showMeleeReady end,
            tooltip='Keeps a full melee circle visible when melee is ready and Auto Shot is still cooling.',
            setValue=function(v) cfg.showMeleeReady=v; Apply() end}, noMelee, 'This option needs a Mode with a melee ring'),
        Needs({type='toggle',text='Show Auto Shot Ready',getValue=function() return cfg.showRangedReady end,
            tooltip='Keeps a full Auto Shot circle visible when Auto Shot is ready and melee is still cooling.',
            setValue=function(v) cfg.showRangedReady=v; Apply() end}, noRanged, 'This option needs a Mode with an Auto Shot ring'))
    Row(Needs({type='toggle',text='Keep Clear of GCD',getValue=function() return cfg.avoidGCD ~= false end,
            tooltip='Keeps the swing rings just outside an attached GCD ring, whatever the Radius.',
            setValue=function(v) cfg.avoidGCD=v; Apply() end}),
        Needs({type='toggle',text='Keep Clear of Cast Ring',getValue=function() return cfg.avoidCast ~= false end,
            tooltip='Keeps the swing rings just outside an attached cast ring, accounting for both scales.',
            setValue=function(v) cfg.avoidCast=v; Apply() end}))
    Row(Needs({type='toggle',text='Show Auto Shot Retry',getValue=function() return cfg.showRetry ~= false end,
            tooltip='Shows the short retry cycle and undo glyph when an active Auto Shot fails quietly.',
            setValue=function(v) cfg.showRetry=v; Apply() end}, noRanged, 'This option needs a Mode with an Auto Shot ring'),
        Needs({type='dropdown',text='Combined Layout',values={one='One Ring',two='Two Rings'},order={'one','two'},
            tooltip='Two Rings: Auto Shot inside, melee outside. One Ring: one sweep for whichever clock is running.',
            getValue=function() return cfg.combinedRings end,setValue=function(v) cfg.combinedRings=v; Apply() end},
            function() return RingMode(cfg) ~= 'combined' end, 'This option requires Mode set to Both - Combined'))
    local matched = function() return cfg.matchGCD end
    local MATCHED = 'This option follows the GCD ring while Match GCD Appearance is on'
    Row(Needs({type='dropdown', text='Ring Texture', values={thin='Thin',light='Light',normal='Normal',heavy='Heavy',thick='Thick'},
            tooltip='Thickness of the swing rings.',
            order={'thin','light','normal','heavy','thick'}, getValue=function() return cfg.ringTex end,
            setValue=function(v) cfg.ringTex=v; Apply() end}, matched, MATCHED),
        Needs({type='slider',text='Ring Opacity %',min=10,max=100,step=1,tooltip='Opacity of the swing rings.',
            getValue=function() return cfg.alpha end, setValue=function(v) cfg.alpha=v; Apply() end}, matched, MATCHED))
    -- RU-B13-3: a class outside PLANT_CLASSES has no plant row. Ring Scale % then waits for the kit's blank half, and the
    -- Reset is solo (the kit would pair the two singles: an N34 pairing).
    local plant = PlantRow(cfg, off, OFF, noRanged, Apply)
    local note = {type='label',text='Rings sit around Ellesmere\'s cursor and GCD ring'}
    Row(Needs({type='slider',text='Ring Scale %',min=50,max=200,step=5,tooltip='Scales the swing rings, radius and thickness together.',
            getValue=function() return cfg.scale or 100 end, setValue=function(v) if type(v)=='number' then cfg.scale=v; Apply() end end}, matched, MATCHED),
        plant or blank)
    if FHK.EllesmereSectionReset then
        -- AGENTS P4 (F4.R360-RESETS): every switch stays (the rings, Combat Only, the ready rings, Keep Clear of GCD and
        -- Cast Ring, Show Auto Shot Retry, Show Plant Time); Match GCD Appearance is a look switch and comes back.
        local SWITCHES = {'enabled', 'combatOnly', 'showMeleeReady', 'showRangedReady', 'avoidGCD', 'avoidCast', 'showRetry', 'showPlant'}
        local reset = FHK.EllesmereSectionReset('Swing Rings', function()
                local live = Settings()
                local kept = {}
                for _, k in ipairs(SWITCHES) do kept[k] = rawget(live, k) end
                FHKEllesmereDB.swingCursor = nil
                local fresh = Settings()
                for k in pairs(live) do live[k] = nil end
                for k, v in pairs(fresh) do live[k] = v end
                for k, v in pairs(kept) do live[k] = v end
                FHKEllesmereDB.swingCursor = live
                previewAt, plantPreview = nil, false
                -- The two plant colors (H-NEW-9 s5.3) go back to the Forever palette with the rings.
                local hc = FHKEllesmereDB.hunterColors
                if type(hc) == 'table' then hc.plantStill, hc.plantMoving = nil, nil end
                if FHK.ApplyEllesmereHunterColours then FHK.ApplyEllesmereHunterColours() end
                Apply()
            end, 'Restores the Cursor Swing Rings look, mode, radius and ring colors to their defaults, the plant colors included. Every ring switch stays on or off, and the shared Hunter colors (Shooting, Melee, Retry) are kept: they are set in Hunter Colors.',
            {'Cursor Swing Rings', 'Combat Only', 'Show Melee Ready Ring', 'Show Auto Shot Ready', 'Keep Clear of GCD', 'Keep Clear of Cast Ring', 'Show Auto Shot Retry', 'Show Plant Time'})
        if plant then Row(reset, note) else reset.solo = true; Row(reset, blank) end
    end
end


------------------------------------------------------------------------------
-- Resource Bars > Swing Timer (moved here from SwingIntegration.lua in F1.4: every class has this
-- page). Since F1.11 (G-09) the Swing States engine is here too; SwingIntegration.lua adds the hunter's.
------------------------------------------------------------------------------
------------------------------------------------------------------------------
-- Swing States on Ellesmere's own swing rows (G-09, F1.11: moved here from SwingIntegration.lua so
-- every class has MELEE READY again; the hunter-only states stay there). Core: MELEE READY on the
-- Main Hand row while melee is free and auto attack is on (the melee color in reach, quiet out of it).
-- The hunter's states (BOTH CD, CAST / RETRY, AUTO SHOT READY, the clip marker, the swing settings
-- migration) plug in from SwingIntegration.lua through FHK.EllesmereHunterSwingStates.
-- How: a post-hook of the Resource Bars ns.ST_Apply (the kit's NS.EUIHook; TIER_C.md C6) finds the
-- rows of the public ERB_SwingTimerFrame; the shared clocks (CoreSwingClocks) call back on their
-- events (NS.UseSwingClocks); one kit driver job runs only while a state shows or a clock edge is due.
-- Ellesmere's Swing Timer off: nothing shows, and the section links to its Enable Swing Timer row.
-- Off (the default, overlay=false): no hook body runs, no event, no job, for every class.
------------------------------------------------------------------------------
do
local NS = FHK
local hunter = select(2, UnitClass('player')) == 'HUNTER'
local QUIET,WHITE,EMPTY,WHITE_RGB={.25,.26,.29},{1,1,1},{},{r=1,g=1,b=1}
local NEUTRAL={.62,.66,.70}
local KINDS={'melee','off','ranged'}
local function Plain(value)
    return not (issecretvalue and issecretvalue(value)) and type(value)=='number' and value==value
end
local function Unlocked()
    if NS.EllesmereUnlockActive then return NS.EllesmereUnlockActive() end
    if type(EUI.IsUnlockModeActive)=='function' then local ok,v=pcall(EUI.IsUnlockModeActive,EUI);return ok and v==true end
    return false
end
local function HS() local h=NS.EllesmereHunterSwingStates;return hunter and type(h)=='table' and h or nil end
-- Ellesmere's Swing Timer settings (the Resource Bars module through the kit's one accessor). Read
-- on syncs, by the one-time migration and the header, never per frame.
local function ERBSettings()
    local mod=NS.EUIModule and NS.EUIModule('EllesmereUIResourceBars')
    local db=type(mod)=='table' and type(mod.ERB)=='table' and mod.ERB.db
    local cfg=type(db)=='table' and type(db.profile)=='table' and db.profile.swingTimer
    return type(cfg)=='table' and cfg or nil
end
NS.EllesmereSwingTimerSettings=ERBSettings
local function NativeOn() local cfg=ERBSettings();return cfg~=nil and cfg.enabled==true end
NS.EllesmereNativeSwingOn=NativeOn

-- Settings (FHKEllesmereDB.swingTimers, per Ellesmere profile). overlay is the master (off). The
-- state toggles keep their old keys and defaults.
local TOP={overlay=false,hunterMode='combined',showMeleeReady=true,showRetry=true,fhkActiveRowOnly=false,fhkClipMarker=false,
    textAlign='center',textX=0,textY=0,textSize=10,textOutline='default',textColourMode='state',textAlpha=1}
local CHOICES={hunterMode={combined=true,separate=true,merged=true},textAlign={left=true,center=true,right=true},
    textOutline={default=true,none=true,outline=true,thick=true},textColourMode={state=true,custom=true}}
local LIMITS={textX={-200,200},textY={-40,40},textSize={6,24},textAlpha={.1,1}}
-- Keys of the retired bars. timers stays: the one-time migration (SwingIntegration.lua) writes into
-- it, and a player who had a melee or ranged bar on keeps the states (overlay on, once).
local RETIRED={'layout','spacing','groupPosition','picked','copyFrom'}
local function Validate(s)
    for k,set in pairs(CHOICES) do local v=rawget(s,k);if v~=nil and not set[v] then s[k]=nil end end
    for k,l in pairs(LIMITS) do local v=rawget(s,k);if v~=nil and (v~=v or v<l[1] or v>l[2]) then s[k]=nil end end
    for _,k in ipairs({'textColour','clipColour'}) do
        local c=rawget(s,k)
        if c~=nil and not (type(c)=='table' and type(c.r)=='number' and type(c.g)=='number' and type(c.b)=='number') then s[k]=nil end
    end
    for _,k in ipairs(RETIRED) do s[k]=nil end
    if type(rawget(s,'timers'))~='table' then s.timers={} end
    for _,kind in ipairs(KINDS) do if type(s.timers[kind])~='table' then s.timers[kind]={} end end
    -- The retired timers were hunter bars: only a hunter carries their on state over to Swing States
    -- (F1 readiness RT-01; for other classes Swing States stays off until turned on, P4).
    if hunter and rawget(s,'overlay')==nil and (s.timers.melee.enabled==true or s.timers.ranged.enabled==true) then s.overlay=true end
end
local dirty
local function Settings()
    if dirty then dirty=false;if NS.InvalidateSettings then NS.InvalidateSettings('swingTimers') end end
    if NS.Settings then return NS.Settings('swingTimers',TOP,Validate) end
    -- A world without the Bootstrap kit (some test worlds): the same preparation on every read.
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.swingTimers
    if type(s)~='table' then s={};FHKEllesmereDB.swingTimers=s end
    if getmetatable(s)==nil then setmetatable(s,{__index=TOP}) end
    for k,d in pairs(TOP) do local v=rawget(s,k);if v~=nil and type(v)~=type(d) then s[k]=nil end end
    Validate(s)
    return s
end
function NS.EllesmereSwingTimersSettings() dirty=true;return Settings() end
-- The read that does not invalidate (readiness PERF RP-2, F1R-04): paint paths on cast events and swing
-- edges use it; the dirtying accessor above stays for setters and the migration.
NS.EllesmereSwingStateSettings=Settings
NS.EllesmereSwingStateDefaults=TOP
-- G-NEW-33 2.1 (G33R-1): the home that draws a hunter's Auto Shot clock now, by its row label, else nil: Hunter
-- Swing States with the Ellesmere Swing Timer and its Ranged row on, else Cursor Swing Rings in any layout but
-- Melee (the rings' own table; a missing or damaged mode is the hunter's Auto Shot default). Next Shot's Show
-- Auto Shot stands down for it. Settings reads only: no event, no job.
NS.EllesmereAutoShotHome=function()
    if not hunter then return nil end
    local cfg=ERBSettings()
    if Settings().overlay==true and cfg and cfg.enabled==true and cfg.showR~=false then return 'Hunter Swing States' end
    local rings=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.swingCursor
    if type(rings)=='table' and rings.enabled==true and rings.mode~='melee' then return 'Cursor Swing Rings' end
    return nil
end

-- The states. Main Hand row: MELEE READY while melee is free and auto attack is on (a hunter also
-- while shooting, for weaving); while melee cools, a hunter's BOTH CD (SwingIntegration.lua).
local MeleeActionable,AttacksOn,RealMeleeSwing=NS.EllesmereMeleeActionable,NS.EllesmereAttacksOn,NS.EllesmereRealMeleeSwing
local function Quiet() return NS.Colours and NS.Colours.quiet or QUIET end
local function Busy(finish,now) return Plain(finish) and finish>now end
local READY_GRACE=.3
-- F10.UPM-SWING (UR4-5 items 1-2; scopes/F10.UPM-SWING-attack-state-stand-down.md): Ellesmere's Attack State
-- (Off / Queued Only / Full, swingTimer.attackState; upstream main past 9.5.5@588483b9, TIER_C.md section 6 R21), a
-- plain saved-key read of the table the sync caches (erbCfg). Absent (588483b9 and older): nil, nothing stands down.
local erbCfg
local function AttackState()
    local v=erbCfg and erbCfg.attackState
    if type(v)~='string' or NS.IsSecret and NS.IsSecret(v) then return nil end
    return v
end
NS.EllesmereSwingAttackState=AttackState
-- Ellesmere's queued-attack tag ("MH - Raptor Strike", "MH - Heroic Strike") shows on its Main Hand row while an
-- on-next-swing attack of EllesmereUI.FOREVER_NEXT_SWING is queued and Attack State is not Off. Read as Ellesmere
-- reads it: the public C_Spell.IsCurrentSpell by the spell's name (names resolved once per session). Only called
-- while our Main Hand label would show (the 0.1 s job already runs then).
local classFile=select(2,UnitClass('player'))
local queueNames
local function QueuedTag()
    local st=AttackState()
    if not st or st=='off' then return false end
    local cur=C_Spell and C_Spell.IsCurrentSpell
    if type(cur)~='function' then return false end
    if not queueNames then
        queueNames={}
        local all=EUI.FOREVER_NEXT_SWING
        local ids=type(all)=='table' and type(classFile)=='string' and all[classFile]
        local name=C_Spell.GetSpellName
        if type(ids)=='table' and type(name)=='function' then
            for i=1,#ids do
                local n=name(ids[i])
                if type(n)=='string' and not (NS.IsSecret and NS.IsSecret(n)) then queueNames[#queueNames+1]=n end
            end
        end
    end
    for i=1,#queueNames do
        local on=cur(queueNames[i])
        if not (NS.IsSecret and NS.IsSecret(on)) and on==true then return true end -- secret: unknown, not queued
    end
    return false
end
NS.EllesmereSwingQueuedTag=QueuedTag
local function MeleeState(s,now,shooting,swinging,bright)
    local _,mDuration,mEnd=NS.GetCursorSwingClock('melee')
    if Busy(mEnd,now) and (swinging or RealMeleeSwing(mDuration)) then
        local h=HS()
        if h and h.MeleeBusy then return h.MeleeBusy(s,now,bright) end
        return nil
    end
    -- LT-057 (F4.RR-20, RU-04): in steady melee the next PLAYER_SWING lands a latency after the clock ends, so
    -- for other classes MELEE READY waits READY_GRACE past the end: no violet blink between swings.
    if not hunter and Plain(mEnd) and now<mEnd+READY_GRACE then return nil end
    -- Attack State Full fills the Main Hand row in Ellesmere's Waiting color while auto attack is on and no swing
    -- runs: MELEE READY's own state, so it stands down. The hunter's weave case stays (shooting with auto attack
    -- off: Ellesmere's Waiting needs auto attack on).
    if swinging and AttackState()=='full' then return nil end
    if s.showMeleeReady and (swinging or hunter and shooting and not s.fhkActiveRowOnly) then
        return 'MELEE READY',MeleeActionable(now) and bright.melee or Quiet()
    end
end
-- Both rows' states now: mainText, mainColour, rangedText, rangedColour (tests, /fhkswingdebug).
function NS.EllesmereSwingStates(now)
    local s=Settings()
    now=now or GetTime()
    local shooting,swinging=AttacksOn()
    local bright=NS.EllesmereSwingColors or EMPTY
    local mt,mc=MeleeState(s,now,shooting,swinging,bright)
    local h,rt,rc=HS(),nil,nil
    if h and h.RangedState then rt,rc=h.RangedState(s,now,shooting,swinging,bright) end
    return mt,mc,rt,rc
end
-- The next clock edge that can change a state (a swing or cue ending), or nil.
local function NextEdge(now)
    local edge
    local _,_,mEnd=NS.GetCursorSwingClock('melee')
    if Busy(mEnd,now) then edge=mEnd
    elseif not hunter and Plain(mEnd) and mEnd+READY_GRACE>now then edge=mEnd+READY_GRACE end -- LT-057
    if hunter then
        local _,_,rEnd=NS.GetCursorSwingClock('ranged')
        if Busy(rEnd,now) and (not edge or rEnd<edge) then edge=rEnd end
        if NS.GetAutoShotCue then
            local _,_,_,cueEnd=NS.GetAutoShotCue()
            if Busy(cueEnd,now) and (not edge or cueEnd<edge) then edge=cueEnd end
        end
    end
    return edge
end

-- The labels on Ellesmere's rows (one child frame of ours per row; nothing of Ellesmere's written).
local SWING=Enum and Enum.PlayerSwingType or EMPTY
local MAIN,RANGED=SWING.MainHand or 0,SWING.Ranged or 2
local rows,labels={},setmetatable({},{__mode='k'})
-- Ellesmere builds its rows once, as unnamed children of the public shell; each knows its slot
-- through its private _def (read through the kit's one funnel for '_' fields).
local function FindRows()
    if rows[MAIN] and (rows[RANGED] or not hunter) then return end
    local shell=_G.ERB_SwingTimerFrame
    if type(shell)~='table' or type(shell.GetChildren)~='function' or not NS.EUIField then return end
    for i=1,select('#',shell:GetChildren()) do
        local def=NS.EUIField((select(i,shell:GetChildren())),'_def')
        local kind=type(def)=='table' and def.type
        if (kind==MAIN or kind==RANGED) and not rows[kind] then rows[kind]=(select(i,shell:GetChildren())) end
    end
end
local styleRev=0
local function Label(row)
    local o=labels[row]
    if o then return o end
    o=CreateFrame('Frame',nil,row);o:SetAllPoints(row);o:EnableMouse(false)
    o:SetFrameLevel((row.GetFrameLevel and row:GetFrameLevel() or 0)+10)
    o.text=o:CreateFontString(nil,'OVERLAY')
    o:Hide()
    labels[row]=o
    return o
end
local function StyleLabel(o,s)
    if o.fhkStyle==styleRev then return end
    o.fhkStyle=styleRev
    local fs=o.text
    if NS.ApplyEllesmereIndicatorText then NS.ApplyEllesmereIndicatorText(fs,s.textSize,s.textOutline,'resourceBars')
    else fs:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',s.textSize,'OUTLINE') end
    fs:ClearAllPoints()
    if s.textAlign=='left' then fs:SetPoint('LEFT',o,'LEFT',4+s.textX,s.textY)
    elseif s.textAlign=='right' then fs:SetPoint('RIGHT',o,'RIGHT',-4+s.textX,s.textY)
    else fs:SetPoint('CENTER',o,'CENTER',s.textX,s.textY) end
    fs:SetAlpha(s.textAlpha)
    o.fhkR=nil
end
local function PaintLabel(o,s,text,colour)
    StyleLabel(o,s)
    if not text then if o:IsShown() then o:Hide() end;return false end
    local r,g,b
    local c=s.textColourMode=='custom' and (s.textColour or WHITE_RGB)
    if c then r,g,b=c.r,c.g,c.b else colour=colour or WHITE;r,g,b=colour[1],colour[2],colour[3] end
    if o.fhkR~=r or o.fhkG~=g or o.fhkB~=b then o.text:SetTextColor(r,g,b,1);o.fhkR,o.fhkG,o.fhkB=r,g,b end
    if o.text:GetText()~=text then o.text:SetText(text) end
    if not o:IsShown() then o:Show() end
    return true
end
local function Neutral() return NS.Colours and NS.Colours.neutral or NEUTRAL end
-- The slate cover for an out-of-reach MELEE READY (made on first use, under the label text).
local function Cover(o,on)
    local t=o.cover
    if not on then if t and t:IsShown() then t:Hide() end;return end
    if not t then t=o:CreateTexture(nil,'BACKGROUND');t:SetAllPoints(o);o.cover=t end
    local q=Quiet()
    if o.coverC~=q or o.coverR~=q[1] or o.coverG~=q[2] or o.coverB~=q[3] then
        t:SetColorTexture(q[1],q[2],q[3],.92);o.coverC,o.coverR,o.coverG,o.coverB=q,q[1],q[2],q[3]
    end
    if not t:IsShown() then t:Show() end
end
NS.EllesmereSwingReadyCover=function(row) local o=row and labels[row];return o and o.cover and o.cover:IsShown() or false end
local active,jobOn,shown,edge -- active: overlay on and Ellesmere's Swing Timer on
local Update
local function Tick() if shown or (edge and GetTime()>=edge) then Update() end end
local function Job(on)
    if on==jobOn or not NS.Driver then return end
    jobOn=on
    NS.Driver('swingOverlay',on and Tick or nil,on and .1 or nil)
end
function Update()
    if not active then return end
    local s=Settings()
    local now=GetTime()
    FindRows()
    local unlocked=Unlocked()
    -- A hunter's Combined Bar (G-NEW-6, SwingIntegration.lua): while it covers both rows our row labels
    -- hide; bar keeps the job running while it shows (its time, its edge colour).
    local h=HS()
    local merged,bar=false,false
    if h and h.PaintMerged then merged,bar=h.PaintMerged(s,now,rows[MAIN],rows[RANGED],unlocked) end
    local mt,mc,rt,rc
    if not unlocked and not merged then mt,mc,rt,rc=NS.EllesmereSwingStates(now) end
    -- B3-10 / UL-3: out of reach the MELEE READY label was already slate, but Ellesmere's row under it stays
    -- full in its melee violet when the swing is ready (batch-3 shots 224100, 225109, 225637), so the row
    -- still read as "melee is on". Out of reach our label frame covers the row in the quiet slate and the
    -- text turns neutral grey (DESIGN_DECISIONS: MELEE READY grey out of reach, violet in reach). In reach
    -- nothing covers Ellesmere's violet. Our own frame only; nothing of Ellesmere's is written.
    -- F10.UPM-SWING (UR4-5 item 2): while Ellesmere names a queued attack on its Main Hand row ("MH - Raptor Strike"),
    -- our centred label there (MELEE READY, a hunter's BOTH CD) and its cover step aside: the queued color and name are
    -- the state that matters then. The job keeps running so the label returns when the queue clears.
    local stepped=false
    if mt and QueuedTag() then mt,mc,stepped=nil,nil,true end
    local quietReady=mt=='MELEE READY' and mc==Quiet()
    local mainLabel=rows[MAIN] and Label(rows[MAIN])
    local a=mainLabel and PaintLabel(mainLabel,s,mt,quietReady and Neutral() or mc)
    if mainLabel then Cover(mainLabel,quietReady and a) end
    local b=hunter and rows[RANGED] and PaintLabel(Label(rows[RANGED]),s,rt,rc)
    shown=(a or b or bar or stepped) and true or false
    edge=NextEdge(now)
    -- One job (0.1 s) while a state shows (reach can change its colour) or a clock edge is due.
    Job(shown or edge~=nil)
end
NS.RefreshEllesmereSwingStates=function() Update() end
local function HideAll()
    for _,o in pairs(labels) do o:Hide() end
    local h=HS()
    if h and h.HideMerged then h.HideMerged() end
    shown,edge=false,nil
    Job(false)
end
local function OnClocks() Update() end

-- Sync: Ellesmere applied its swing timer again (an option, a profile, Unlock Mode): rows, on / off.
local PostApply
function NS.SyncEllesmereSwingTimers()
    local h=HS()
    if h and h.Migrate then h.Migrate() end
    erbCfg=ERBSettings() -- Attack State, read per update from this table (an ST_Apply or a profile switch syncs again)
    local s=Settings()
    local want=s.overlay==true
    if NS.EUIFeature then NS.EUIFeature('swingOverlay',want) end
    if want and NS.EUIHook then
        local mod=NS.EUIModule and NS.EUIModule('EllesmereUIResourceBars')
        if type(mod)=='table' then NS.EUIHook(mod,'ST_Apply',PostApply,'swingOverlay') end
    end
    local on=want and NativeOn()
    if on~=(active==true) then
        active=on
        if NS.UseSwingClocks then NS.UseSwingClocks('swingOverlay',on and OnClocks or nil) end
    end
    styleRev=styleRev+1
    if active then Update() else HideAll() end
    if h and h.Sync then h.Sync(s) end
    if NS.RepaintEllesmereSwingHeader then NS.RepaintEllesmereSwingHeader() end -- the options header (below)
end
PostApply=function() NS.SyncEllesmereSwingTimers() end
NS.SwingStatesActive=function() return active==true end
-- Older names, still called by other files (Hunter Timing, Companion colour refresh).
NS.SyncEllesmereHunterSwing=NS.SyncEllesmereSwingTimers
NS.RefreshEllesmereSwingColours=function() NS.SyncEllesmereSwingTimers() end
if NS.On then
    NS.On('PLAYER_LOGIN','swingStates',function()
        NS.Off('PLAYER_LOGIN','swingStates')
        NS.SyncEllesmereSwingTimers()
    end)
end

-- Options: Forever Refinements > Resource Bars > Swing Timer > SWING TIMERS. A hunter's master is
-- Hunter Swing States with the hunter rows; every other class gets Swing States and MELEE READY.
local function Blank() return NS.EllesmereKitBlank and NS.EllesmereKitBlank() or {type='label',text=''} end
-- Option rows read and write the live settings table on every call (tracker A1): a profile switch,
-- import or re-attach hands out a new table.
local function Live(get)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get) end
    return setmetatable({},{__index=function(_,k) return get()[k] end,__newindex=function(_,k,v) get()[k]=v end})
end
local function NativeLink()
    return NS.EllesmereNativeLink and NS.EllesmereNativeLink('Ellesmere Swing Timer','EllesmereUIResourceBars','Swing Timer','LAYOUT',
        'Enable Swing Timer','The swing rows are the Ellesmere Swing Timer (Enable Swing Timer, under Layout on the Resource Bars Swing Timer page). The swing states are written on its rows, so they show nothing while it is off. This opens it.')
end
-- H-NEW-9 s5.1 A: Ellesmere's Movement Guide draws the plant on its Ranged row (merged upstream in 2b1d9ab5, not yet
-- released), so the bar is a link row, never a segment of ours. It shows only while Ellesmere's swing timer profile
-- carries moveGuide (a plain saved-key read, TIER_C.md section 6 R11): absent before that release, so no row.
local function PlantBarLink()
    local cfg=ERBSettings()
    if not (cfg and type(cfg.moveGuide)=='string') then return nil end
    return NS.EllesmereNativeLink and NS.EllesmereNativeLink('Plant Bar','EllesmereUIResourceBars','Swing Timer','DISPLAY','Movement Guide',
        'Ellesmere\'s Movement Guide marks the half second to stand still before Auto Shot or a wand shot on the Ranged row. This opens it.')
end
NS.EllesmerePlantBarLink=PlantBarLink
function NS.AddEllesmereSwingLayoutOptions(Row)
    local link=NativeLink()
    local s=Live(Settings)
    local function Set(key,v) s[key]=v;NS.SyncEllesmereSwingTimers() end
    local OFF=hunter and 'Hunter Swing States' or 'Swing States'
    local off=function() return s.overlay~=true end
    local function Dep(c) c.disabled=off;c.disabledTooltip=OFF;c.dependsOn=OFF;return c end
    local function Toggle(text,key,tip,invert)
        return Dep({type='toggle',text=text,tooltip=tip,
            getValue=function() if invert then return s[key]~=true end return s[key]==true end,
            setValue=function(v) if invert then Set(key,not v) else Set(key,v==true) end end})
    end
    local function Swatch(key,tip,test,why,fallback)
        return {tooltip=tip,hasAlpha=false,
            disabled=test,disabledTooltip=why,
            getValue=function()
                local c=s[key]
                if type(c)=='table' then return c.r,c.g,c.b,1 end
                local d=fallback and fallback() or WHITE
                return d[1],d[2],d[3],1
            end,
            setValue=function(r,g,b)
                if type(r)~='number' or type(g)~='number' or type(b)~='number' then return end
                Set(key,{r=r,g=g,b=b})
            end}
    end
    local master={type='toggle',text=OFF,
        tooltip=hunter and 'Writes the hunter states on the Ellesmere swing timer rows: BOTH CD and MELEE READY on the Main Hand row, CAST, RETRY and AUTO SHOT READY on the Ranged row. They need the Ellesmere Swing Timer on.'
            or 'Writes MELEE READY on the Ellesmere swing timer\'s Main Hand row while melee is free and auto attack is on. It needs the Ellesmere Swing Timer on.',
        getValue=function() return s.overlay==true end,setValue=function(v) Set('overlay',v==true) end}
    local meleeReady=Toggle('Show Melee Ready','showMeleeReady','The Main Hand row reads MELEE READY while melee is free and an attack is on: violet with the target in reach, gray out of it. It steps aside while Ellesmere\'s Attack State is Full, whose Waiting color shows it, and while Ellesmere names a queued attack on the row.')
    local h=HS()
    local extra=h and h.OptionRows and h.OptionRows({s=s,Set=Set,Dep=Dep,Toggle=Toggle,Swatch=Swatch,off=off,OFF=OFF}) or nil
    -- F1R-09 (player 2026-10-09 could not find Enable Swing Timer): the link to Ellesmere's own switch
    -- sits right under the master (player 2026-10-09, option b). It relies on the link's `solo=true`
    -- (Bootstrap.lua NS.EllesmereNativeLink).
    if extra then
        Row(master,extra.clip or Blank())
        if link then Row(link,Blank()) end
        Row(extra.both or Blank(),meleeReady)
        Row(extra.retry or Blank(),extra.weave or Blank())
    else
        Row(master,meleeReady)
        if link then Row(link,Blank()) end
    end
    local position=Dep({type='dropdown',text='State Text Position',values={left='Left',center='Center',right='Right'},order={'left','center','right'},
        tooltip='Where the state sits on the swing row. Ellesmere keeps its weapon label on the left and the time on the right. The cog sets size, outline and opacity.',
        getValue=function() return s.textAlign end,setValue=function(v) Set('textAlign',v) end})
    position.move={title='State Text Offset',disabled=off,disabledTooltip=OFF,rows={
        {type='slider',label='X Offset',min=-200,max=200,step=1,tooltip='Moves the state text left or right, in pixels.',get=function() return s.textX end,set=function(v) if type(v)=='number' then Set('textX',v) end end},
        {type='slider',label='Y Offset',min=-40,max=40,step=1,tooltip='Moves the state text up or down, in pixels.',get=function() return s.textY end,set=function(v) if type(v)=='number' then Set('textY',v) end end}}}
    position.cog={title='State Text',disabled=off,disabledTooltip=OFF,rows={
        {type='slider',label='Text Size',min=6,max=24,step=1,tooltip='Size of the state text.',get=function() return s.textSize end,set=function(v) if type(v)=='number' then Set('textSize',v) end end},
        {type='dropdown',label='Text Outline',values={default='Font Default',none='None',outline='Outline',thick='Thick Outline'},order={'default','none','outline','thick'},
            tooltip='Outline around the state text.',get=function() return s.textOutline end,set=function(v) Set('textOutline',v) end},
        {type='slider',label='Opacity',min=10,max=100,step=1,tooltip='How opaque the state text is, in percent. 100 is fully solid.', -- F4.RR-21 (RU-05, N22)
            get=function() return math.floor(s.textAlpha*100+.5) end,set=function(v) if type(v)=='number' then Set('textAlpha',v/100) end end}}}
    local colouring=Dep({type='dropdown',text='State Text Color',values={state='Swing State',custom='Custom'},order={'state','custom'},
        tooltip=hunter and 'Swing State: each state in its Hunter color (melee, both cooling, cast, retry, shooting; gray out of reach). Custom: one color, set with the swatch.'
            or 'Swing State: MELEE READY in the melee color, gray out of reach. Custom: one color, set with the swatch.',
        getValue=function() return s.textColourMode end,setValue=function(v) Set('textColourMode',v) end})
    colouring.swatches={Swatch('textColour','Custom State Text Color',function() return off() or s.textColourMode~='custom' end,'This option requires State Text Color set to Custom')}
    Row(position,colouring)
    if extra and extra.queue then Row(extra.queue,Blank()) end
    local plantBar=PlantBarLink()
    if plantBar then Row(plantBar,Blank()) end
    if NS.EllesmereSectionReset then
        -- F4.RR-22 (RU-07, N34): the Reset alone on the last row, so the master never pairs with it while it is off.
        -- AGENTS P4 (F4.R360-RESETS): the switches stay (the states, Show Melee Ready, the clip marker, Cast / Retry, Weave
        -- Ready States); Swing Layout and the state text come back.
        local SWITCHES={'overlay','showMeleeReady','showRetry','fhkActiveRowOnly','fhkClipMarker'}
        local reset=NS.EllesmereSectionReset('Swing States',function()
            local live=Settings()
            local kept={}
            for _,k in ipairs(SWITCHES) do kept[k]=rawget(live,k) end
            for k in pairs(live) do live[k]=nil end
            for k,v in pairs(kept) do live[k]=v end
            if live.overlay==nil then live.overlay=false end -- the retired bars' choices do not switch the states back on
            dirty=true
            NS.SyncEllesmereSwingTimers()
        end,hunter and 'Restores the state text and Swing Layout (back to Both CD Label, and the cursor rings\' Both layout with it). Hunter Swing States and its switches stay on or off.' or 'Restores the state text. Swing States and Show Melee Ready stay on or off.',
            hunter and {OFF,'Show Melee Ready','Auto Shot Clip Marker','Auto Shot Cast / Retry','Weave Ready States'} or {OFF,'Show Melee Ready'})
        reset.solo=true
        Row(reset,Blank())
    end
end

-- Live page header rows (Resource Bars > Swing Timer): the Main Hand row (and a hunter's Ranged row)
-- in the Ellesmere Swing Timer's own size and colors, carrying the states as configured. Off: dimmed.
local function Clamp(v,lo,hi,d) v=tonumber(v);if not v or v~=v then return d end return math.max(lo,math.min(hi,v)) end
local SAMPLE_FILL={.62,.8}
function NS.BuildEllesmereSwingHeaderRows(box)
    local host=CreateFrame('Frame',nil,box);host:SetAllPoints(box);box.rowsHost=host
    box.rows={}
    for i=1,hunter and 2 or 1 do
        local row=CreateFrame('Frame',nil,host)
        row.bg=row:CreateTexture(nil,'BACKGROUND');row.bg:SetAllPoints(row)
        row.fill=row:CreateTexture(nil,'ARTWORK');row.fill:SetPoint('TOPLEFT',row,'TOPLEFT',0,0);row.fill:SetPoint('BOTTOMLEFT',row,'BOTTOMLEFT',0,0)
        box.rows[i]=row
    end
end
-- Paints the rows; returns their width and height.
function NS.PaintEllesmereSwingHeaderRows(box)
    local s=Settings()
    local cfg=ERBSettings() or EMPTY
    local rw,rh,sp=Clamp(cfg.width,50,400,220),Clamp(cfg.height,6,40,12),Clamp(cfg.rowSpacing,0,20,2)
    local bright=NS.EllesmereSwingColors or EMPTY
    local h=HS()
    local samples=h and h.HeaderSamples and h.HeaderSamples(s,bright,Quiet)
        or {{s.showMeleeReady and cfg.attackState~='full' and 'MELEE READY' or nil,bright.melee,'mh'}} -- Full: Ellesmere's Waiting shows it
    for i,row in ipairs(box.rows) do
        local sample=samples[i] or EMPTY
        local key=sample[3] or 'mh'
        row:SetSize(rw,rh)
        row:ClearAllPoints();row:SetPoint('TOPLEFT',box,'TOPLEFT',0,-(i-1)*(rh+sp))
        row.bg:SetColorTexture(Clamp(cfg.bgR,0,1,0),Clamp(cfg.bgG,0,1,0),Clamp(cfg.bgB,0,1,0),Clamp(cfg.bgA,0,1,.7))
        row.fill:SetColorTexture(Clamp(cfg[key..'R'],0,1,1),Clamp(cfg[key..'G'],0,1,1),Clamp(cfg[key..'B'],0,1,1),1)
        row.fill:SetWidth(rw*SAMPLE_FILL[i])
        PaintLabel(Label(row),s,sample[1],sample[2])
    end
    box.rowsHost:SetAlpha(s.overlay==true and 1 or .35)
    local total=rh*#box.rows+sp*(#box.rows-1)
    -- A hunter's Combined Bar sample over the rows (G-NEW-6 5.2).
    if h and h.PaintHeaderMerged then h.PaintHeaderMerged(box,s,cfg,rw,total,bright) end
    return rw,total
end
end
-- The per-timer sections (MELEE / OFF HAND / RANGED SWING TIMER) are retired with the bars: they
-- build nothing, so RefinementOptions leaves their titles out (Batch 3 removes the calls).
function FHK.AddEllesmereSwingTimerOptions() end

-- Live page header: one composed sample. Every class sees the Cursor Swing Rings and the Ellesmere
-- swing rows with their states beside them (FHK.BuildEllesmereSwingHeaderRows / PaintEllesmereSwingHeaderRows
-- above; a hunter sees both rows, other classes the Main Hand row). Off: dimmed.
local previewBox,previewOwner
local NO_ROWS={}
-- Click-to-scroll (G-NEW-7 5.3): the swing rows (dimmed while off) lead to the states' master row (a
-- hunter's Hunter Swing States, other classes' Swing States), the rings to theirs.
local PREVIEW_MAP={swingStates={'SWING TIMERS','Hunter Swing States','Swing States'},swingRings={'CURSOR SWING RINGS','Cursor Swing Rings'}}
local function Prebuild() return type(EUI.IsSearchPrebuild)=='function' and EUI.IsSearchPrebuild() or false end
local function RepaintPreview()
    local box=previewBox
    if not box or not box:GetParent() then return end
    local owner=previewOwner
    if owner then FHK.PreviewPaintBegin(owner,box:GetParent()) end
    local w,h,gap=0,0,24
    if box.rows and FHK.PaintEllesmereSwingHeaderRows then w,h=FHK.PaintEllesmereSwingHeaderRows(box) end
    if box.rings and FHK.RepaintEllesmereSwingRingsPreview then
        local size=FHK.RepaintEllesmereSwingRingsPreview() or 0
        -- The rings frame carries its own scale: its offsets are in its own units.
        local sc=box.rings.GetScale and box.rings:GetScale()
        sc=type(sc)=='number' and sc>0 and sc or 1
        box.rings:ClearAllPoints()
        box.rings:SetPoint('CENTER',box,'TOPLEFT',((w>0 and w+gap or 0)+size/2)/sc,-math.max(h,size)/2/sc)
        w,h=(w>0 and w+gap or 0)+size,math.max(h,size)
    end
    w,h=math.max(1,w),math.max(1,h)
    box:SetSize(w,h)
    local fit=math.min(1,(box.fhkWidth-80)/w,150/h)
    box:SetScale(fit)
    box:ClearAllPoints();box:SetPoint('TOP',box:GetParent(),'TOP',0,-12/fit)
    local height=math.floor(12+h*fit+12.5)
    -- LT-061 (F4.RR-06, RS-05): a repaint from the ST_Apply hook or a color refresh while another page is shown
    -- leaves Ellesmere's one shared content header alone; the height lands at the next repaint while ours shows.
    if box.fhkHeight and box.fhkHeight~=height then
        if type(box.IsVisible)=='function' and box:IsVisible()==false then height=box.fhkHeight
        elseif FHK.SetEllesmereHeaderHeight then FHK.SetEllesmereHeaderHeight(height)
        elseif type(EUI.UpdateContentHeaderHeight)=='function' then pcall(EUI.UpdateContentHeaderHeight,EUI,height) end
    end
    box.fhkHeight=height
    if owner then
        for i,row in ipairs(box.rows or NO_ROWS) do FHK.PreviewHit(owner,row,'swingStates',i) end
        if box.rings then FHK.PreviewHit(owner,box.rings,'swingRings') end
        FHK.PreviewPaintEnd(owner)
    end
    return height
end
FHK.RepaintEllesmereSwingHeader=function() return RepaintPreview() end
function FHK.BuildEllesmereSwingPreview(header,width)
    if Prebuild() or type(header)~='table' then return 0 end
    if previewBox then previewBox:Hide() end
    local box=CreateFrame('Frame',nil,header)
    previewOwner=FHK.PreviewOwner and FHK.PreviewOwner('swing','sample',PREVIEW_MAP) or nil
    box.fhkWidth=type(width)=='number' and width>100 and width or 600
    if FHK.BuildEllesmereSwingHeaderRows then FHK.BuildEllesmereSwingHeaderRows(box) end
    if FHK.BuildEllesmereSwingRingsPreview then box.rings=FHK.BuildEllesmereSwingRingsPreview(box) end
    previewBox=box
    return RepaintPreview() or 0
end

-- At login: the saved settings are in, so an enabled ring starts listening (once; the kit's hub),
-- and the live header of Resource Bars > Swing Timer registers (RefinementOptions loads last).
if FHK.On then
    FHK.On('PLAYER_LOGIN', 'swingRings.login', function()
        FHK.Off('PLAYER_LOGIN', 'swingRings.login'); Apply()
        if FHK.RegisterEllesmerePagePreview then FHK.RegisterEllesmerePagePreview('resourcebars','Swing Timer',FHK.BuildEllesmereSwingPreview) end
    end)
end
