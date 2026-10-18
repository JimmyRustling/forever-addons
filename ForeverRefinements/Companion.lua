if EUI_CLIENT_BLOCKED then return end
-- All Ellesmere customization lives here; no vendor files are patched.
local EUI, FHK = _G.EllesmereUI, _G.FHKEllesmereNS
if not EUI or not FHK or not FHK.GetTargetRange then return end
local DASH, DOT = '\226\128\147', '\194\183' -- en dash, middle dot: shared range text format
local driver = CreateFrame('Frame')
local hunter = select(2, UnitClass('player')) == 'HUNTER'
local class = select(2, UnitClass('player'))
local hud, range, combat, db, cues
local palette = {}
local samples, samplesGen = {}, 0
local overlays = setmetatable({}, {__mode = 'k'})
local fades = setmetatable({}, {__mode = 'k'})
-- Idle cost (coverage matrix #12, perf M1 residue): the driver frame is hidden (no OnUpdate at
-- all) while nothing it paints is on; events, fades, previews, Unlock Mode, the options panel
-- and settings syncs show it again. A hidden frame still receives its events.
local awake = true
local attackPreview = false -- the Auto Attack Indicators eye (agent N's row)
-- Forward declarations: option rows built above the sweep (plate glow rows) call Tick.
-- TargetRepaint (F4.RF-P1): a target change's one coalesced Tick, next frame (defined with the events below).
local Tick, TickWanted, SyncListening, TargetRepaint
local function Wake()
    if awake then return end
    awake = true; driver:Show()
    if SyncListening then SyncListening() end
end
FHK.WakeEllesmereCompanion = Wake
FHK.EllesmereCompanionAwake = function() return awake end
local rangedEquipType,throwPulseUntil
local function RangedEquipment()
    if not GetInventoryItemID then return end
    local id=GetInventoryItemID('player',18)
    if issecretvalue and issecretvalue(id) then return end
    local info=C_Item and C_Item.GetItemInfoInstant
    if id and info then
        local _,_,_,equip=info(id)
        if not (issecretvalue and issecretvalue(equip)) then rangedEquipType=equip end
    else rangedEquipType=nil end
end

function FHK.FadeEllesmere(frame, visible)
    if frame._fhkSwingKind and FHK.EllesmereNativeSwingOwnsBars then visible = false end
    local target = visible and 1 or 0
    local f = fades[frame]
    if f and f.target == target then if visible and not frame:IsShown() then frame:Show() end; return end
    local current = f and f.current or frame:GetAlpha()
    if current == target then
        if visible then frame:Show() elseif frame._fhkHideAfterFade then frame:Hide() end
        return
    end
    fades[frame] = {from = current, current = current, target = target, elapsed = 0,
        duration = target == 1 and 0.2 or 0.35}
    Wake()
    if visible then frame:Show() end
end

local function StepFades(dt)
    for frame, f in pairs(fades) do
        if f.current ~= f.target then
            f.elapsed = f.elapsed + dt
            local t = math.min(1, f.elapsed / f.duration)
            t = t * t * (3 - 2 * t)
            f.current = f.from + (f.target - f.from) * t
            frame:SetAlpha(f.current)
            if f.current==0 and frame._fhkHideAfterFade then frame:Hide() end
        end
        if f.current == f.target then fades[frame] = nil end
    end
end

-- F4.RF-P1 (RF-CORE-01; V-B: one read per tick): every FHKEllesmereDB read walks the profile proxy (about 0.3 us).
-- While a sweep runs (SweepBegin .. SweepEnd: the timer tick, an event's Tick, the coalesced target repaint) each
-- setting is read through the proxy once and then answered from a memo; outside a sweep every read is live, as before.
-- Same path and same values: the memo only drops repeat reads within one sweep, which writes no settings.
local sweep = {on = false, gen = 0, savedGen = {}, saved = {}, onGen = {}, onVal = {}}
local function SweepBegin() sweep.on = true; sweep.gen = sweep.gen + 1 end
local function SweepEnd() sweep.on = false end
-- db[key] (the profile proxy), once per sweep.
local function Saved(key)
    if not db then return nil end
    if not sweep.on then return db[key] end
    if sweep.savedGen[key] == sweep.gen then return sweep.saved[key] end
    local v = db[key]
    sweep.savedGen[key], sweep.saved[key] = sweep.gen, v
    return v
end
-- An on/off setting, off until chosen (UnitRefinements' EllesmereFrameOn, looked up at call
-- time: that file loads after this one).
local function ReadOn(key)
    if FHK.EllesmereFrameOn then return FHK.EllesmereFrameOn(key) end
    local v = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB[key]
    if v == nil then return false end
    return v ~= false
end
local function On(key)
    if not sweep.on then return ReadOn(key) end
    if sweep.onGen[key] == sweep.gen then return sweep.onVal[key] end
    local v = ReadOn(key)
    sweep.onGen[key], sweep.onVal[key] = sweep.gen, v
    return v
end
local function Unlocked() return EUI.IsUnlockModeActive and EUI.IsUnlockModeActive() == true or false end
local function CleanTrue(value)
    if issecretvalue and issecretvalue(value) then return false end
    return value == true or value == 1
end
local function AttackCueSize()
    local value=db and db.attackCueSize
    if not (issecretvalue and issecretvalue(value)) and type(value)=='number' and value==value and value>=12 and value<=64 then return value end
    return 28
end

-- Range readings are cached per unit (suite review SF-11): the target for 0.1 s, other
-- plates for 0.3 s, longer than the 0.15 s sweep so a reading serves two sweeps. Entries are
-- reused, so a sweep allocates no cache tables. Events that move range expire them all.
local SAMPLE_TTL, TARGET_TTL = 0.3, 0.1
local function SampleUnit(unit)
    unit = unit or 'target'
    if CleanTrue(UnitIsUnit(unit, 'target')) then unit = 'target' end
    local now = GetTime()
    local guid = UnitGUID and UnitGUID(unit)
    local public = not (issecretvalue and issecretvalue(guid))
    local hit = samples[unit]
    local ttl = unit == 'target' and TARGET_TTL or SAMPLE_TTL
    if public and hit and hit.guid == guid and hit.gen == samplesGen and now >= hit.at and now - hit.at < ttl then return hit.value end
    local value = FHK.GetEllesmereRange and FHK.GetEllesmereRange(unit) or FHK.GetUnitRange(unit)
    if public then
        if not hit then hit = {}; samples[unit] = hit end
        hit.guid, hit.value, hit.at, hit.gen = guid, value, now, samplesGen
    end
    return value
end
FHK.EllesmereRangeSampleTTL = function() return SAMPLE_TTL, TARGET_TTL end
FHK.GetEllesmereRangeSample = SampleUnit
local function Sample() return SampleUnit('target') end

local function Color(info, fallback)
    return info and {info.r, info.g, info.b} or fallback
end

local function RefreshPalette()
    -- Semantic tokens from Bootstrap (audit F19); copies so nothing mutates the shared set.
    local C = FHK.Colours or {}
    local function Token(c, fallback) c = c or fallback; return {c[1], c[2], c[3]} end
    palette.shoot = Token(C.shoot, {0.25, 0.84, 0.66}) -- jade
    palette.warning = Token(C.caution, {1, 0.82, 0}) -- approaching the deadzone (WoW gold)
    palette.worry = Token(C.worry, {1, 0.5, 0.25}) -- at the deadzone edge (WoW orange; RG-05)
    palette.melee = Token(C.melee, {199/255, 135/255, 1}) -- violet #C787FF
    palette.close = Token(C.danger, {1, 0.3, 0.25}) -- WoW red: the deadzone, a hunter's danger
    palette.boundary = palette.close
    -- Out of range (35+) is no action available, not danger (player, 2026-10-03):
    -- the same grey as unknown range and the dimmed action buttons. Red is left
    -- meaning only the deadzone.
    palette.distance, palette.unknown = Token(C.neutral, {0.62, 0.66, 0.70}), Token(C.neutral, {0.62, 0.66, 0.70})
    palette.far, palette.out, palette.beyond = palette.distance, palette.distance, palette.distance
    -- Range bracket colors (agent S, 2026-10-07): range readouts only, keyed by range state, from
    -- the range* tokens (each follows its shared token until the player sets it). The shared
    -- entries above stay for swing timers, attack squares, rings and cues.
    local R = {}
    R.melee = Token(C.rangeMelee or C.melee, {199/255, 135/255, 1})
    R.close = Token(C.rangeDeadZone or C.danger, {1, 0.3, 0.25})
    R.shoot = Token(C.rangeShoot or C.shoot, {0.25, 0.84, 0.66})
    R.far = Token(C.rangeFar or C.neutral, {0.62, 0.66, 0.70})
    R.out = Token(C.rangeOut or C.neutral, {0.62, 0.66, 0.70})
    R.unknown = Token(C.rangeUnknown or C.neutral, {0.62, 0.66, 0.70})
    R.boundary, R.beyond, R.distance = R.close, R.out, R.unknown
    palette.range = R
    FHK.EllesmereRangePalette = R
    -- Rings and icons over the world use the bright set. Retry is acid lime.
    local cast = Token(C.cast, {1, 0.435, 0.694})
    palette.retry = Token(C.retry, {198/255, 1, 61/255}) -- acid lime: its own colour
    -- Both timers cooling is a wait, not a danger: slate, so red keeps meaning
    -- out of range / hostile / low health (player rule: not actionable = quiet).
    FHK.EllesmereSwingColors = {ranged = palette.shoot, melee = palette.melee,
        ready = palette.melee, blocked = palette.distance,
        cast = cast,
        retry = palette.retry}
    -- Bars carry white labels, so they take the deep fills of the same colours.
    FHK.EllesmereSwingFillColors = {ranged = Token(C.shootFill, {0.183, 0.615, 0.483}),
        melee = Token(C.meleeFill, {0.762, 0.358, 0.991}), blocked = Token(C.quiet, {0.25, 0.26, 0.29}),
        cast = Token(C.castFill, {254/255, 81/255, 164/255}), retry = Token(C.retryFill, {184/255, 235/255, 46/255})}
    FHK.EllesmerePalette = palette
end

local function Font(fs, size)
    if EUI.ApplyModuleFont then EUI.ApplyModuleFont(fs, nil, size, 'extras')
    else
        fs:SetFont((EUI.GetFontPath and EUI.GetFontPath('extras')) or EUI.EXPRESSWAY or
            'Fonts\\FRIZQT__.TTF', size, 'OUTLINE')
        fs:SetShadowOffset(0, 0)
    end
    if FHK.ApplyEllesmereCueText then FHK.ApplyEllesmereCueText(fs,'world') end
end

local function Pixels(n)
    return EUI.PP and EUI.PP.FromPixels and EUI.PP.FromPixels(n) or n
end

local function Solid(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a)
    return t
end

local function ClassIcon(parent, size)
    local t = parent:CreateTexture(nil, 'OVERLAY')
    t:SetSize(size, size)
    t:SetPoint('CENTER')
    local coords = EUI.CLASS_ICON_SPRITE_COORDS and EUI.CLASS_ICON_SPRITE_COORDS[class]
    if coords then
        t:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\combat\\combat-indicator-class-custom.png')
        t:SetTexCoord(unpack(coords))
    else t:SetAtlas('classicon-' .. class:lower()) end
    return t
end

local function AnchorHUD()
    hud:ClearAllPoints()
    hud:SetPoint(db.point or 'CENTER', UIParent, db.relPoint or 'CENTER', db.x or 0, db.y or -125)
end
-- The HUD position is per profile (review C3): a profile switch moves it.
FHK.AnchorEllesmereHUD = function() if hud then AnchorHUD() end end

local function CreateHUD()
    hud = CreateFrame('Frame', 'FHKEllesmereHUD', UIParent)
    hud:SetSize(260, 62)
    hud:SetFrameStrata('MEDIUM')
    hud:SetClampedToScreen(true)
    -- No mover of our own (L7-04, F1.11; Ellesmere extension rules): the HUD moves in Ellesmere's
    -- Unlock Mode as Center HUD (RegisterHUDElement below), its range and attack parts as their own elements.
    hud:EnableMouse(false)
    AnchorHUD()
    FHK.EllesmereSwingAnchor = hud

    range = CreateFrame('Frame', 'FHKEllesmereRange', hud)
    range:SetSize(260, 22)
    range:SetPoint('TOP')
    range.left = range:CreateFontString(nil, 'OVERLAY')
    range.left:SetPoint('TOPLEFT', 2, -1)
    range.right = range:CreateFontString(nil, 'OVERLAY')
    range.right:SetPoint('TOPRIGHT', -2, -1)
    Font(range.left, 11); Font(range.right, 11)
    range.rail = Solid(range, 'BACKGROUND', 0.12, 0.14, 0.16, 0.9)
    range.rail:SetPoint('BOTTOMLEFT'); range.rail:SetPoint('BOTTOMRIGHT'); range.rail:SetHeight(Pixels(3))
    range.fill = range:CreateTexture(nil, 'ARTWORK')
    range.fill:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\textures\\atrocity.tga')
    range.fill:SetPoint('BOTTOMLEFT'); range.fill:SetPoint('BOTTOMRIGHT'); range.fill:SetHeight(Pixels(3))
    combat = CreateFrame('Frame', 'FHKEllesmereCombat', hud)
    combat:SetSize(24, 24)
    combat:SetPoint('BOTTOM', hud, 'TOP', 0, 6)
    ClassIcon(combat, 24)
    combat:Hide()
    cues = CreateFrame('Frame', 'FHKEllesmereAttackCues', hud)
    cues:SetSize(74, 24)
    cues:SetPoint('TOP', hud, 'BOTTOM', 0, -3)
    cues.cells = {}
    for i, label in ipairs({'AUTO', 'MELEE'}) do
        local cell = CreateFrame('Frame', nil, cues)
        cell:SetSize(34, 30); cell:SetPoint('LEFT', (i - 1) * 40, 0)
        cell.icon = ClassIcon(cell, AttackCueSize())
        if i == 2 then
            cell.icon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\combat\\combat-indicator-custom.png')
            cell.icon:SetTexCoord(0, 1, 0, 1)
        end
        cell.text = cell:CreateFontString(nil, 'OVERLAY')
        cell.text:SetPoint('TOP', cell, 'BOTTOM', 0, 0); Font(cell.text, 8)
        cell.text:SetText(label); cell:SetAlpha(0)
        cues.cells[i] = cell
    end
    cues.retry=CreateFrame('Frame',nil,cues)
    cues.retry:SetSize(28,28); cues.retry:SetPoint('LEFT',cues,'RIGHT',12,0)
    cues.retry.icon=cues.retry:CreateTexture(nil,'ARTWORK'); cues.retry.icon:SetAllPoints()
    cues.retry.icon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\icons\\undo.png')
    cues.retry.text=cues.retry:CreateFontString(nil,'OVERLAY'); Font(cues.retry.text,8)
    cues.retry.text:SetPoint('TOP',cues.retry,'BOTTOM',0,0); cues.retry.text:SetText('RETRY')
    cues.retry:SetAlpha(0)
end
FHK.UpdateEllesmereRetryCue=function(active)
    if not cues or not cues.retry then return end
    -- Beside the range block, retry is the Auto Shot square's own state (player:
    -- only Auto Shot can be retried), so the separate retry glyph stays hidden.
    if cues._flank then
        FHK.FadeEllesmere(cues.retry,false)
        local retrying=active and true or false
        if cues._retrying~=retrying then
            cues._retrying=retrying
            FHK.UpdateEllesmereAttackCues(nil,nil,GetTime())
        end
        return
    end
    cues._retrying=nil
    local c=palette.retry or palette.warning
    cues.retry.icon:SetVertexColor(c[1],c[2],c[3],1)
    cues.retry.text:SetTextColor(c[1],c[2],c[3],1)
    FHK.FadeEllesmere(cues.retry,active)
end

-- Attack cues: one smooth pulse when an attack starts, then static; a smooth
-- fade when it stops (player). Native animation groups, no per-frame maths;
-- reduced motion switches straight between states.
-- Sections below keep their file-only locals in do blocks, so the main chunk keeps headroom under Lua 5.1's 200
-- locals (ARCH 360 A360-01); a name used after its block is declared just before it.
local AttackColour
do -- the attack cues (A360-01)
local function CueGroup(cell, steps)
    local ag = cell:CreateAnimationGroup()
    ag._steps = {}
    for i, step in ipairs(steps) do
        local a = ag:CreateAnimation('Alpha')
        a:SetOrder(i); a:SetDuration(step[1]); a:SetSmoothing(step[2])
        ag._steps[i] = a
    end
    return ag
end
local function SetCue(cell, on, opacity, calm)
    if cell._fhkOn == on and cell._fhkOpacity == opacity then return end
    if not cell._fhkOnset and type(cell.CreateAnimationGroup) ~= 'function' then
        cell._fhkOn, cell._fhkOpacity = on, opacity
        cell:SetAlpha(on and opacity or 0); return
    end
    if not cell._fhkOnset then
        cell._fhkOnset = CueGroup(cell, {{.2, 'OUT'}, {.35, 'IN_OUT'}, {.35, 'IN_OUT'}})
        cell._fhkFadeOut = CueGroup(cell, {{.3, 'IN_OUT'}})
    end
    local was, shown = cell._fhkOn, cell._fhkOpacity or opacity
    cell._fhkOn, cell._fhkOpacity = on, opacity
    if on then
        cell._fhkFadeOut:Stop()
        cell:SetAlpha(opacity)
        if not was and not calm then
            local s = cell._fhkOnset._steps
            s[1]:SetFromAlpha(0); s[1]:SetToAlpha(opacity)
            s[2]:SetFromAlpha(opacity); s[2]:SetToAlpha(opacity * .5)
            s[3]:SetFromAlpha(opacity * .5); s[3]:SetToAlpha(opacity)
            cell._fhkOnset:Play()
        end
    else
        cell._fhkOnset:Stop()
        cell:SetAlpha(0)
        if was and not calm then
            local s = cell._fhkFadeOut._steps
            s[1]:SetFromAlpha(shown); s[1]:SetToAlpha(0)
            cell._fhkFadeOut:Play()
        end
    end
end

-- The start/stop event state of each attack, for the swing timers and rings.
FHK.EllesmereAttackState = function()
    if not cues then return false, false end
    return cues._rangedActive and true or false, cues._meleeActive and true or false
end
-- A saved {r,g,b} colour as a reusable array, or nil (unset or damaged).
local colourCache = setmetatable({}, {__mode = 'k'})
function AttackColour(c)
    if type(c) ~= 'table' or type(c.r) ~= 'number' or type(c.g) ~= 'number' or type(c.b) ~= 'number' then return nil end
    local hit = colourCache[c]
    if not hit or hit[1] ~= c.r or hit[2] ~= c.g or hit[3] ~= c.b then hit = {c.r, c.g, c.b}; colourCache[c] = hit end
    return hit
end
-- File-scope probes (review 3 M2: no closures per cue update).
local function Current(id)
    local current=C_Spell and C_Spell.IsCurrentSpell
    local ok,v=pcall(current,id);return ok and CleanTrue(v)
end
local function Repeating(id)
    local fn=C_Spell and C_Spell.IsAutoRepeatSpell
    if type(fn)~='function' then return false end
    local ok,v=pcall(fn,id);return ok and CleanTrue(v)
end
local LIT = {}
FHK.UpdateEllesmereAttackCues = function(rangedActive, meleeActive, now)
    if not cues then return end
    if rangedActive~=nil then cues._rangedActive=CleanTrue(rangedActive) end
    if meleeActive~=nil then cues._meleeActive=CleanTrue(meleeActive) end
    -- C_Spell first (API audit 2026-10-06): the bare globals are retail-removed shims, and
    -- C_Spell.IsAutoRepeatSpell needs a spell.
    local current=C_Spell and C_Spell.IsCurrentSpell
    local shot=current and Current(75)
    local shoot=current and Current(5019)
    local throwing=current and Current(2764)
    local repeating=Repeating(75) or Repeating(5019) or Repeating(2764)
    local pulsing=throwPulseUntil and throwPulseUntil>now
    rangedActive=not not (cues._rangedActive or shot or shoot or throwing or repeating or pulsing)
    -- /fhkautodebug: name the source when the ranged cue lights outside combat.
    if FHK.AutoCueDebug and rangedActive and not cues._debugOn and not InCombatLockdown() then
        print(string.format('FHK auto cue on out of combat: event=%s autoShot=%s shoot=%s throw=%s repeat=%s pulse=%s',
            tostring(cues._rangedActive),tostring(shot),tostring(shoot),tostring(throwing),tostring(repeating),tostring(pulsing)))
    end
    cues._debugOn=rangedActive
    meleeActive=not not (cues._meleeActive or current and Current(6603))
    -- The eye lights both squares until it is turned off (or the options panel closes).
    if attackPreview then rangedActive,meleeActive=true,true end
    local label=(throwing or rangedEquipType=='INVTYPE_THROWN') and 'THROW' or shoot and 'SHOOT' or hunter and 'AUTO' or 'SHOOT'
    if cues._rangedLabel~=label then cues.cells[1].text:SetText(label);cues._rangedLabel=label end
    local settings=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('attacks')
    cues:SetShown(not settings or settings.enabled~=false or Unlocked())
    if cues._flank then
        -- Framed squares beside the range block (player): a square appears only
        -- while its attack is switched on, in the attack's fill, with lime RETRY
        -- on the Auto Shot square. One pulse as it lights, then it holds.
        local calm=Unlocked() or (FHK.EllesmereReduceMotion and FHK.EllesmereReduceMotion())
        local C=FHK.Colours or {}
        local fills=FHK.EllesmereSwingFillColors or {}
        local quiet,grey=C.quiet or {.25,.26,.29},palette.distance or {.62,.66,.70}
        local opacity=settings and settings.opacity or 1
        local showIdle=settings and settings.showIdle==true
        -- Player colors (full control standard, matrix H03): unset keeps today's state colors.
        local lit=LIT -- reused every tick (F1R-04)
        lit[1],lit[2]=settings and AttackColour(settings.rangedColour) or nil,settings and AttackColour(settings.meleeColour) or nil
        local unlit=settings and AttackColour(settings.idleColour)
        local labelColour=settings and AttackColour(settings.labelColour)
        for i=1,2 do
            local cell=cues.cells[i]
            local allowed=not settings or (i==1 and settings.ranged~=false or i==2 and settings.melee~=false)
            local retry=i==1 and cues._retrying
            local active=retry or (i==1 and rangedActive or i==2 and meleeActive)
            local visible=Saved('attackPulses')~=false and allowed and (active or showIdle or Unlocked()) and true or false
            FHK.FadeEllesmere(cell,visible)
            if cell._fhkOpacity~=opacity then
                cell._fhkOpacity=opacity
                if cell.square then cell.square:SetAlpha(opacity) end
                cell.text:SetAlpha(opacity)
            end
            local state=retry and 'retry' or active and (i==1 and 'ranged' or 'melee') or 'idle'
            local text=retry and 'RETRY' or i==1 and label or 'MELEE'
            if cell.text:GetText()~=text then cell.text:SetText(text) end
            if cell._fhkState~=state then
                local fill=state=='idle' and (unlit or quiet) or state~='retry' and lit[i] or fills[state] or palette[state] or quiet
                local tc=labelColour or state=='idle' and grey or state=='retry' and (palette.retry or fill) or
                    (i==1 and palette.shoot or palette.melee)
                if cell.square then cell.square.fill:SetVertexColor(fill[1],fill[2],fill[3],1) end
                cell.text:SetTextColor(tc[1],tc[2],tc[3],1)
                if state~='idle' and cell._fhkState=='idle' and not calm and cell.square and cell.square.CreateAnimationGroup then
                    if not cell.square._fhkPulse then
                        cell.square._fhkPulse=CueGroup(cell.square,{{.35,'IN_OUT'},{.5,'IN_OUT'}})
                    end
                    local s=cell.square._fhkPulse._steps
                    s[1]:SetFromAlpha(opacity);s[1]:SetToAlpha(opacity*.45);s[2]:SetFromAlpha(opacity*.45);s[2]:SetToAlpha(opacity)
                    cell.square._fhkPulse:Play()
                end
                -- Auto Attack Glow (agent J, patch 2 B6): Ellesmere's glow styles on the square while
                -- its attack is on; None by default (RangeIntegration defaults).
                if FHK.ApplyEllesmereGlow and cell.square and settings then
                    local w,h=cell.square:GetWidth(),cell.square:GetHeight()
                    FHK.ApplyEllesmereGlow(cell.square,settings,'activeGlow',w,h,state~='idle','icon')
                end
                cell._fhkState=state
            end
        end
        return
    end
    for i=1,2 do
        local active=i==1 and rangedActive or i==2 and meleeActive
        local cell, c = cues.cells[i], i == 1 and palette.shoot or palette.melee
        local own = settings and AttackColour(i == 1 and settings.rangedColour or settings.meleeColour)
        local tc = settings and AttackColour(settings.labelColour) or own or c
        c = own or c
        cell.icon:SetVertexColor(c[1], c[2], c[3], 1)
        cell.text:SetTextColor(tc[1], tc[2], tc[3], 1)
        local allowed=not settings or (i==1 and settings.ranged~=false or i==2 and settings.melee~=false)
        local on = Saved('attackPulses')~=false and allowed and (active or Unlocked()) and true or false
        SetCue(cell, on, settings and settings.opacity or 1,
            Unlocked() or (FHK.EllesmereReduceMotion and FHK.EllesmereReduceMotion()))
    end
end
end
-- SC-14: the lime retry square (DESIGN_DECISIONS "The retry square turns lime"). The shared swing
-- clocks (CoreSwingClocks.lua) raise the Auto Shot retry cue for 0.5 s on a quiet Auto Shot failure
-- (UNIT_SPELLCAST_FAILED_QUIET, player, spell 75; a secret id is skipped there). While a hunter's
-- attack squares are on, the squares follow it on each clock event and each tick, so the cue also
-- clears when its window ends. Off: no clock consumer and nothing per tick.
local retryShown, retryUsing = false, false
local function SyncRetry()
    -- RP-B8-03: the settings read (a table per call) only when the cue or the square can change.
    local cue = FHK.GetAutoShotCue and FHK.GetAutoShotCue() == 'retry' or false
    if not cue and not retryShown then return end
    local s = FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('attacks')
    local on = cue and db and Saved('attackPulses')~=false and
        not (s and (s.enabled == false or s.ranged == false)) or false
    if on == retryShown then return end
    retryShown = on
    FHK.UpdateEllesmereRetryCue(on)
end
local function SyncRetryClocks(on)
    if on == retryUsing or not FHK.UseSwingClocks then return end
    retryUsing = on
    FHK.UseSwingClocks('attackRetry', on and SyncRetry or nil)
    if not on and retryShown then retryShown = false; FHK.UpdateEllesmereRetryCue(false) end
end

function FHK.ApplyAttackCueSize()
    if not cues then return end
    local size = AttackCueSize()
    local settings=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('attacks') or {}
    local vertical=settings.orientation=='vertical'
    -- Either side of the range block (player): Auto Shot / Shoot / Throw on the
    -- left, melee on the right, retry in the middle over the block while it
    -- shows. Gap is the space between each icon and the block.
    local flank=settings.orientation=='flank'
    local gap=settings.gap or 20
    local rs=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('range') or {}
    local middle=rs.orientation=='block' and rs.blockWidth or 48
    if flank then cues:SetSize(middle+2*gap+2*size,size)
    else cues:SetSize(vertical and size+12 or size*2+gap+6,vertical and size*2+gap+12 or size+12) end
    -- Switching layouts hands the cells to the other painter from a clean state.
    if cues._flank~=flank then
        for _,cell in ipairs(cues.cells) do
            cell._fhkState,cell._fhkOn,cell._fhkOpacity=nil,nil,nil;cell.text:SetAlpha(1)
            -- A fade or onset still running would keep writing alpha after the switch (review C9).
            fades[cell]=nil
            if cell._fhkOnset then cell._fhkOnset:Stop() end
            if cell._fhkFadeOut then cell._fhkFadeOut:Stop() end
        end
    end
    cues._flank=flank
    for i,cell in ipairs(cues.cells) do
        -- A settings change repaints the square and label colors on the next update (no pulse).
        cell._fhkState=nil
        cell:SetSize(flank and size or size+6,size); cell.icon:SetSize(size,size)
        cell:ClearAllPoints()
        if flank then cell:SetPoint(i==1 and 'LEFT' or 'RIGHT',cues,i==1 and 'LEFT' or 'RIGHT',0,0)
        elseif vertical then cell:SetPoint('TOP',cues,'TOP',0,-(i-1)*(size+gap))
        else cell:SetPoint('LEFT',cues,'LEFT',(i-1)*(size+gap),0) end
        -- Beside the range block each cell is a framed square (the racial icons'
        -- border) with its label underneath; the other layouts keep the glyph.
        if flank and not cell.square and FHK.CreateEllesmereFramedBlock then
            cell.square=FHK.CreateEllesmereFramedBlock(cell);cell.square:SetAllPoints(cell)
        end
        if cell.square then cell.square:SetShown(flank) end
        cell.icon:SetShown(not flank)
        cell.text:ClearAllPoints();cell.text:SetPoint('TOP',cell,'BOTTOM',0,flank and -1 or 0)
        cell.text:SetShown(settings.labels~=false)
        if FHK.ApplyEllesmereIconEdge then FHK.ApplyEllesmereIconEdge(cell.icon) end
        if i==1 then
            local coords=EUI.CLASS_ICON_SPRITE_COORDS and EUI.CLASS_ICON_SPRITE_COORDS[class]
            if settings.style~='combat' and coords then
                cell.icon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\combat\\combat-indicator-class-custom.png');cell.icon:SetTexCoord(unpack(coords))
            elseif settings.style=='combat' then
                cell.icon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\combat\\combat-indicator-custom.png');cell.icon:SetTexCoord(0,1,0,1)
            else cell.icon:SetAtlas('classicon-'..class:lower()) end
        end
    end
    if cues.retry then
        -- Beside the range block retry lives in the Auto Shot square instead.
        cues.retry:ClearAllPoints();cues.retry:SetSize(28,28);cues.retry:SetPoint('LEFT',cues,'RIGHT',12,0)
        cues.retry.text:SetShown(settings.labels~=false)
        if flank then cues.retry:SetAlpha(0) end
    end
    if FHK.ApplyEllesmereIconEdge and cues.retry then FHK.ApplyEllesmereIconEdge(cues.retry.icon) end
end
-- Swing bars another addon hands over (public: StyleEllesmereSwingBar(bar, 'ranged'|'melee')) sit on
-- the HUD in the companion's look; they are restyled when the palette changes.
local styledSwings = setmetatable({}, {__mode = 'k'})
function FHK.StyleEllesmereSwingBar(bar, kind)
    if type(bar) ~= 'table' then return end
    styledSwings[bar] = kind
    if not hud then return end
    local status = bar.StatusBar
    if not status then return end
    bar._fhkSwingKind = kind
    bar:ClearAllPoints()
    bar:SetParent(hud)
    bar:SetSize(260, kind == 'ranged' and 18 or 14)
    bar:SetPoint('TOP', hud, 'TOP', 0, kind == 'ranged' and -26 or -47)
    bar:SetFrameStrata('MEDIUM')
    if bar.Background then
        if kind == 'melee' then bar.Background:SetColorTexture(57/255, 47/255, 40/255, 0.95)
        else bar.Background:SetColorTexture(0.055, 0.065, 0.075, 0.95) end
    end
    if bar.Border then bar.Border:SetColorTexture(0, 0, 0, 0.85) end
    -- The old atlas border is replaced by a background; no gold trim remains.
    if bar.Border then bar.Border:SetDrawLayer('BACKGROUND', -1) end
    status:ClearAllPoints()
    status:SetPoint('TOPLEFT', bar, 'TOPLEFT', Pixels(1), -Pixels(1))
    status:SetPoint('BOTTOMRIGHT', bar, 'BOTTOMRIGHT', -Pixels(1), Pixels(1))
    status.fill:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\textures\\atrocity.tga')
    status:SetStatusBarTexture(status.fill)
    status.Pip:SetColorTexture(1, 1, 1, 0.75)
    status.Pip:SetSize(Pixels(1), kind == 'ranged' and 16 or 12)
    Font(status.TypeLabel, 10); Font(status.TimeLabel, 10)
    status.TypeLabel:SetTextColor(0.94, 0.94, 0.94)
    status.TimeLabel:SetTextColor(0.94, 0.94, 0.94)
end

local function StyleSwings()
    for bar, kind in pairs(styledSwings) do FHK.StyleEllesmereSwingBar(bar, kind) end
end

local shootSteps = {}
-- In range is a gradient (DESIGN_DECISIONS Range; RG-05, the lead's UL-2 ruling): orange (worry) at the dead-zone
-- edge m, gold (caution) half way, jade (rangeShoot) from j = m + 12 (20 yd by default) out to the shot maximum.
-- The gradient warms only on evidence of closeness: an exact distance, or a bracket whose TOP edge is at or
-- inside j (then the bracket's middle, from m). A wide band (8-35, 10-30) or one past j reads jade.
local function ShootingColor(sample)
    local m = tonumber(sample.minimum) or 8
    local j = math.min(tonumber(sample.maximum) or 35, m + 12)
    local distance = sample.exact and tonumber(sample.exact:match('^([%d%.]+) yd$'))
    local position = j
    if distance then position = distance
    else
        local low, high = sample.bracket:match('^([%d%.]+)' .. DASH .. '([%d%.]+) yd$')
        low, high = tonumber(low), tonumber(high)
        if low and high and high <= j then position = (math.max(low, m) + high) / 2 end
    end
    local t = math.max(0, math.min(1, (position - m) / math.max(1, j - m)))
    -- F1R-04: one table per 1/32 step of the blend, kept until the palette changes; the target plate,
    -- the indicator and the frame marks repaint several times a second and allocate nothing. A plate
    -- may keep the table it was given: each one stays the same colour.
    local near, gold, mint = palette.worry, palette.warning, (palette.range or palette).shoot
    if shootSteps.near ~= near or shootSteps.gold ~= gold or shootSteps.mint ~= mint or
        shootSteps.n1 ~= near[1] or shootSteps.n2 ~= near[2] or shootSteps.n3 ~= near[3] or
        shootSteps.g1 ~= gold[1] or shootSteps.g2 ~= gold[2] or shootSteps.g3 ~= gold[3] or
        shootSteps.m1 ~= mint[1] or shootSteps.m2 ~= mint[2] or shootSteps.m3 ~= mint[3] then
        for k in pairs(shootSteps) do shootSteps[k] = nil end
        shootSteps.near, shootSteps.gold, shootSteps.mint = near, gold, mint
        shootSteps.n1, shootSteps.n2, shootSteps.n3 = near[1], near[2], near[3]
        shootSteps.g1, shootSteps.g2, shootSteps.g3 = gold[1], gold[2], gold[3]
        shootSteps.m1, shootSteps.m2, shootSteps.m3 = mint[1], mint[2], mint[3]
    end
    local step = math.floor(t * 32 + .5)
    local c = shootSteps[step]
    if not c then
        t = step / 32
        local from, to, u = near, gold, t * 2
        if t > .5 then from, to, u = gold, mint, (t - .5) * 2 end
        c = {from[1] + (to[1] - from[1]) * u, from[2] + (to[2] - from[2]) * u, from[3] + (to[3] - from[3]) * u}
        shootSteps[step] = c
    end
    return c
end
-- Range state -> the bracket a player configures (Range Indicator section).
local BRACKET_OF={melee='melee',close='deadzone',shoot='shoot',far='far',out='out',beyond='out',distance='unknown',unknown='unknown'}
-- Colors come from the range bracket tokens (palette.range), never the shared shoot / melee /
-- danger / neutral set: the indicator, plates and unit frame bars read range through here.
local function RangeAppearance(sample)
    local R = palette.range or palette
    if not hunter then
        local c=sample.state=='melee' and R.melee or
            (sample.state=='out' or sample.state=='far' or sample.state=='beyond') and R.out or
            sample.state=='unknown' and R.unknown or
            sample.distance and sample.distance>=.8*(sample.maximum or 40) and palette.warning or R.shoot
        -- Other classes: in range reads as Shooting for the brackets.
        local bracket=sample.state=='distance' and sample.distance and 'shoot' or BRACKET_OF[sample.state] or 'unknown'
        return c,sample.state=='melee' and 'Melee' or '',bracket
    end
    local low, high = sample.bracket:match('^([%d%.]+)' .. DASH .. '([%d%.]+) yd$')
    -- DEADZONE? (red): a Distance that cannot rule the dead zone out. Either it straddles the minimum from 5 yd
    -- (5-10), or Auto Shot said no while the target is known to be inside its minimum, melee unknown (RG-02:
    -- RangeLogic clips it to 0-8; never grey Out of range).
    low, high = tonumber(low), tonumber(high)
    local boundary = sample.state == 'distance' and low and high and low < sample.minimum and
        (low >= 5 and high > sample.minimum or high > 5 and high <= sample.minimum) or false
    local c = sample.state == 'shoot' and ShootingColor(sample) or
        R[boundary and 'boundary' or sample.state] or R.unknown
    return c, sample.state == 'close' and 'DEADZONE' or boundary and 'DEADZONE?' or sample.title,
        boundary and 'deadzone' or BRACKET_OF[sample.state] or 'unknown'
end
FHK.EllesmereRangeAppearance = RangeAppearance
-- The centre indicator only: a class band reading (WAR-NEW-1, RangeIntegration.lua) takes its own color, label and
-- bracket; every other reader (plates, the unit frame range bar) keeps RangeAppearance (Decision D4).
FHK.EllesmereIndicatorAppearance = function(sample)
    if sample.band and FHK.EllesmereRangeBandAppearance then
        local c, label, key = FHK.EllesmereRangeBandAppearance(sample)
        if c then return c, label, key end
    end
    return RangeAppearance(sample)
end
local function BracketSettings(key)
    return FHK.EllesmereRangeBracket and FHK.EllesmereRangeBracket(key) or nil
end
-- Whether the centre indicator shows for this sample (per-bracket Show In ...).
local function BracketShown(sample)
    local _, _, key = FHK.EllesmereIndicatorAppearance(sample)
    local b = BracketSettings(key)
    return not b or b.show ~= false
end
FHK.EllesmereRangeBracketShown = BracketShown
-- Entering a bracket: one pulse and one sound, never on a target change or a repaint.
-- G-NEW-31 (F4.G31): Pulse On Entering is Off / In Combat / Always (pulse + pulseWhen; anything but
-- 'combat' is Always, G31R-5). Leaving range is one crossing (G31R-1): from Melee, Dead Zone or Shooting
-- into Too Far and Out Of Range, the first of those brackets with a cue that fires (pulse or sound) fires,
-- and nothing more until the target is in range again or changes; a bracket with no cue passes the turn
-- on, so an Out Of Range-only setup still pulses. Unknown neither starts nor ends a crossing (G31R-3).
-- A pet that pulls before you are flagged in combat gives no In Combat pulse (G31R-6).
-- The state sits in a block: this file's main chunk is at Lua 5.1's 200-local limit.
local EnterBracket
do
local lastBracket, lastBracketGuid
local FAMILY = {melee = 'in', deadzone = 'in', shoot = 'in', far = 'out', out = 'out', charge = 'in', tooclose = 'in'}
local knownFamily, crossing, crossFired
function EnterBracket(key, b)
    local guid = UnitGUID and UnitGUID('target')
    if issecretvalue and issecretvalue(guid) then guid = nil end
    local entering = lastBracket ~= nil and lastBracket ~= key and guid ~= nil and guid == lastBracketGuid
    if guid ~= lastBracketGuid then knownFamily, crossing, crossFired = nil, false, false end
    lastBracket, lastBracketGuid = key, guid
    local family = FAMILY[key]
    if family == 'in' then crossing, crossFired = false, false
    elseif family == 'out' and knownFamily == 'in' then crossing, crossFired = true, false end
    if family then knownFamily = family end
    if not entering or not b then return end
    -- Inside one crossing only the first cue fires; a crossing that never started (no known in-range
    -- reading before it) fires nothing.
    if family == 'out' and (not crossing or crossFired) then return end
    local fired = false
    if b.pulse and (b.pulseWhen ~= 'combat' or FHK.InCombat and FHK.InCombat()) and range:IsShown()
        and not (FHK.EllesmereReduceMotion and FHK.EllesmereReduceMotion()) then
        -- G31R-4: a block still fading in (it was hidden until this bracket) ends its fade first, so the
        -- blink reads as a blink, not as part of the fade-in.
        local f = fades[range]
        if f and f.target == 1 then fades[range] = nil; range:SetAlpha(1) end
        if not range.fhkPulse and range.CreateAnimationGroup then
            local g = range:CreateAnimationGroup()
            local down = g:CreateAnimation('Alpha'); down:SetFromAlpha(1); down:SetToAlpha(.25); down:SetDuration(.15); down:SetOrder(1)
            local up = g:CreateAnimation('Alpha'); up:SetFromAlpha(.25); up:SetToAlpha(1); up:SetDuration(.25); up:SetOrder(2)
            range.fhkPulse = g
        end
        if range.fhkPulse then range.fhkPulse:Stop(); range.fhkPulse:Play() end
        -- Agent B's Range Pulse Glow (Ellesmere glow styles), fired with the pulse.
        if FHK.PulseEllesmereRangeGlow then FHK.PulseEllesmereRangeGlow() end
        fired = true
    end
    if b.sound and b.sound ~= 'none' and FHK.PlayEllesmereCueSound then FHK.PlayEllesmereCueSound(b.sound, 'bracket'); fired = true end
    if family == 'out' and fired then crossFired = true end
end
FHK.EllesmereRangeBracketReset = function() lastBracket, lastBracketGuid, knownFamily, crossing, crossFired = nil, nil, nil, false, false end
end

-- Unlock Mode with no target: constant readings (PaintRange neither keeps nor changes a sample; RF-CORE-23).
local UNLOCK_HUNTER_SAMPLE = {state='close',title='Deadzone',bracket='5' .. DASH .. '8 yd',minimum=8,maximum=35}
local UNLOCK_SAMPLE = {state='distance',title='Distance',bracket='5' .. DASH .. '10 yd',minimum=0,maximum=40,distance=7}
local function PaintRange(sample, live)
    local c, label, key = FHK.EllesmereIndicatorAppearance(sample)
    local b = BracketSettings(key)
    local yards = FHK.EllesmereDistanceText(sample.bracket ~= '' and sample.bracket or '? yd')
    if b then
        if b.label ~= '' then label = b.label end
        if b.content == 'label' then yards = ''
        elseif b.content == 'yards' then label = ''
        elseif b.content == 'none' then label, yards = '', '' end
        if live then EnterBracket(key, b) end
    end
    range.left:SetText(label)
    range.right:SetText(yards)
    local settings=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('range')
    -- Text coloring (Ellesmere's text color modes): Range State (default), Class Color or Custom.
    local tc=settings and settings.textColourMode=='custom' and AttackColour(settings.textColour) or
        settings and settings.textColourMode=='class' and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] and
        AttackColour(RAID_CLASS_COLORS[class]) or c
    range.left:SetTextColor(tc[1],tc[2],tc[3],1); range.right:SetTextColor(tc[1],tc[2],tc[3],1)
    local custom=settings and settings.colourMode=='custom' and settings.colour
    range.fill:SetVertexColor(custom and custom.r or c[1],custom and custom.g or c[2],custom and custom.b or c[3],settings and settings.opacity or .95)
    -- Weapon icon style follows the equipped ranged weapon.
    if range.icon and range.icon:IsShown() and GetInventoryItemTexture then
        local tex=GetInventoryItemTexture('player',18)
        if tex and range.icon._tex~=tex then range.icon:SetTexture(tex);range.icon._tex=tex end
    end
end

function FHK.EllesmereDistanceText(text)
    if FHKEllesmereDB and FHKEllesmereDB.showRangeUnits then return text end
    return (text:gsub(' yd', ''))
end


local function RestorePlateGlow(f, ns)
    local textures = f.tintedGlow
    if not textures then return end
    f.tintedGlow = nil
    local color = ns.GetTargetGlowColor and ns.GetTargetGlowColor() or nil
    if type(color) ~= 'table' then color = {r = 1, g = 1, b = 1} end
    local alpha = ns.GetTargetGlowAlpha and ns.GetTargetGlowAlpha() or 1
    for _, tex in ipairs(textures) do tex:SetVertexColor(color.r, color.g, color.b, alpha) end
end
-- Tint Target Glow (audit A13): our colour on Ellesmere's target glow textures, laid on again after
-- Ellesmere's own plate:ApplyTarget() repaints them (a post-hook on that plate, 'plateTint').
local function TintPlateGlow(f, textures, r, g, b, a)
    f.tintedGlow = textures
    f.tintR, f.tintG, f.tintB, f.tintA = r, g, b, a
    for _, tex in ipairs(textures) do tex:SetVertexColor(r, g, b, a) end
end
local function GlowRepainted(plate)
    local f = overlays[plate]
    local textures = f and f.tintedGlow
    if not textures or textures ~= plate.glowTextures or not plate.unit or not CleanTrue(UnitIsUnit(plate.unit, 'target')) then return end
    for _, tex in ipairs(textures) do tex:SetVertexColor(f.tintR, f.tintG, f.tintB, f.tintA) end
end

-- Loot and skinning icon look (full control standard, coverage matrix N01): icon size, opacity
-- (a share of the readiness opacity), offsets from the plate's top-right corner, and the loot
-- text's style (Ellesmere text coloring: Default keeps the readiness color). Defaults are
-- today's look. Validated once per stored table; a profile switch brings a new one.
local LOOT_LOOK = {size = 14, opacity = 1, x = 5, y = 10}
local LOOT_LIMITS = {size = {8, 40}, opacity = {.1, 1}, x = {-100, 100}, y = {-100, 100}}
local lootLookChecked
function FHK.EllesmerePlateLootSettings()
    if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end
    local s = FHKEllesmereDB.plateLootIcon
    if type(s) ~= 'table' then s = {}; FHKEllesmereDB.plateLootIcon = s end
    if lootLookChecked == s then return s end
    for k, d in pairs(LOOT_LOOK) do
        local v, lim = s[k], LOOT_LIMITS[k]
        if type(v) ~= 'number' or v ~= v or (issecretvalue and issecretvalue(v)) then s[k] = d
        else s[k] = math.max(lim[1], math.min(lim[2], v)) end
    end
    if s.texts ~= nil and type(s.texts) ~= 'table' then s.texts = nil end
    lootLookChecked = s
    return s
end
FHK.ResetEllesmerePlateLootSettings = function() lootLookChecked = nil end
local BAG_ICON = 'Interface\\AddOns\\EllesmereUI\\media\\micromenu\\menu-bags.png'
local TEXT_FLAGS = {outline = 'OUTLINE', thick = 'THICKOUTLINE', none = ''}
local function ClassRGB()
    local colors = rawget(_G, 'RAID_CLASS_COLORS')
    local c = type(colors) == 'table' and colors[class]
    if type(c) == 'table' and type(c.r) == 'number' then return c.r, c.g, c.b end
    return 1, 1, 1
end
-- The loot text's Drop Shadow choice: Ellesmere's public shadow font object, taken off again when
-- the text leaves the loot cue or the choice changes.
local function PrimeShadow(fs, on)
    on = on == true
    if (fs._fhkShadow == true) == on then return end
    if type(EUI.PrimeFontShadow) == 'function' then pcall(EUI.PrimeFontShadow, fs, on)
    elseif fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, on and 1 or 0); if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end end
    fs._fhkShadow = on or nil
end
-- Previews (eyes): sample cues on the nameplates you can see now, never left on screen.
local lootPreview, platePreview = false, false
local PLATE_PREVIEW_READING = {state = 'shoot', title = 'Shooting', bracket = '25' .. DASH .. '30 yd', exact = '27.0 yd', minimum = 8, maximum = 35}
local function PlateOverlay(plate)
    if overlays[plate] then return overlays[plate] end
    if not plate.health then return end
    local f = CreateFrame('Frame', nil, plate)
    f:SetAllPoints(plate.health)
    f:SetFrameLevel(plate:GetFrameLevel() + 35)
    f.icon = ClassIcon(f, 12)
    -- The health value needs the middle of the bar; put combat beside the name.
    f.icon:ClearAllPoints()
    f.icon:SetPoint('LEFT', plate.health, 'TOPRIGHT', 5, 10)
    f.loot = f:CreateTexture(nil, 'OVERLAY')
    f.loot:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\micromenu\\menu-bags.png')
    f.loot:SetSize(14, 14)
    f.loot:SetPoint('LEFT', plate.health, 'TOPRIGHT', 5, 10)
    f.rangeStrip = f:CreateTexture(nil, 'OVERLAY')
    -- Full-height accent inside the right edge, independent of target glow.
    f.rangeStrip:SetPoint('TOPRIGHT', plate.health, 'TOPRIGHT', 0, 0)
    f.rangeStrip:SetPoint('BOTTOMRIGHT', plate.health, 'BOTTOMRIGHT', 0, 0)
    f.rangeStrip:SetWidth(Pixels(6))
    f.rangeStrip:SetColorTexture(1, 1, 1, 1)
    f.rangeStrip:Hide()
    f.text = f:CreateFontString(nil, 'OVERLAY')
    Font(f.text, 10)
    f.icon:Hide(); f.loot:Hide(); f.text:Hide()
    f.baseNameColor = {}
    overlays[plate] = f
    return f
end

-- Ellesmere's threat Name colour owns the name while it is on (suite review SF-5).
local function ThreatName(plate) return FHK.EUIField and FHK.EUIField(plate, '_threatNameOn') == true or false end
-- Post-hook on the plate name's SetTextColor (audit C15): installed on the first plate we colour a
-- name on, inert while no name cue is on ('plateNames'). Ellesmere's repaint becomes the colour we
-- hand back; ours is laid on again after it.
local nameOwner = setmetatable({}, {__mode = 'k'}) -- plate name font string -> its plate
local function NameRepainted(name, r, g, b, a)
    local plate = nameOwner[name]
    local f = plate and overlays[plate]
    if not f or f.settingName or f.nameApplied == nil then return end
    local base = f.baseNameColor
    base[1], base[2], base[3], base[4] = r, g, b, a or 1
    if f.nameColor and not ThreatName(plate) then
        f.settingName = true; name:SetTextColor(unpack(f.nameColor)); f.settingName = nil
    end
end

-- Written on change only (suite review SF-5); Ellesmere's own threat Name colour wins.
local function PaintPlateName(plate, f, color)
    if color ~= nil and ThreatName(plate) then color = nil end
    local name = plate.name
    -- Font treatment is change-gated inside; the colour below is written on change only.
    if name and FHK.ApplyEllesmereCueText then FHK.ApplyEllesmereCueText(name,'world') end
    if color == nil then
        f.nameColor = nil
        if f.nameApplied == nil or not name then f.nameApplied = nil; return end
        -- Hand back Ellesmere's colour only when we had painted over it.
        f.nameApplied = nil
        local c = f.baseNameColor
        if c and #c >= 3 then f.settingName = true; name:SetTextColor(unpack(c)); f.settingName = nil end
        return
    end
    if not name then return end
    if f.nameApplied == nil then
        -- First colour of ours on this name: Ellesmere's current colour is the one handed back.
        local base, r, g, b, a = f.baseNameColor, name:GetTextColor()
        if issecretvalue and (issecretvalue(r) or issecretvalue(g) or issecretvalue(b)) then r, g, b, a = 1, 1, 1, 1 end
        base[1], base[2], base[3], base[4] = r or 1, g or 1, b or 1, a or 1
        nameOwner[name] = plate
        if FHK.EUIHook then FHK.EUIHook(name, 'SetTextColor', NameRepainted, 'plateNames') end
    end
    f.nameColor = color
    if not name or f.nameApplied == color and f.nameR == color[1] and f.nameG == color[2] and f.nameB == color[3] then return end
    f.settingName = true; name:SetTextColor(unpack(color)); f.settingName = nil
    f.nameApplied, f.nameR, f.nameG, f.nameB = color, color[1], color[2], color[3]
end

-- Corpse cues (F4.BUG-CORPSERANGE, player 2026-10-12: "the wow cursor when hovering goes from greyed out to
-- coloured"). SetUnitCursorTexture paints the cursor art a unit would give. For the hovered unit that is the
-- hardware cursor the player sees switch from Unable (grey) to ready as reach changes, so it decides reach. For
-- any other token nothing shows the client computes reach (Forever's own UI asks it only for soft targets,
-- Blizzard_NamePlates.lua:187-210), so there the art only names the action (loot or skin); reach then needs a
-- measured distance or a bracket ending at 5 yd, and without one the cue stays grey, never a guessed white.
local lootCursorProbe
local CorpseCursorAction, LootAppearance
do
    local lootCursorReferences
    local CURSOR_NAMES = {'Loot', 'LootAll', 'UnableLoot', 'UnableLootAll', 'Skin', 'UnableSkin'}
    -- Atlas or path names the client may expose instead of a file ID, read once per name (no strings per visit).
    local cursorNameAction, cursorNameReady, cursorNames = {}, {}, 0
    local function CursorNameVerdict(name)
        if issecretvalue and issecretvalue(name) then return end
        if type(name) ~= 'string' or name == '' then return end
        local action = cursorNameAction[name]
        if action == nil then
            local n, ready = name:lower():gsub('[^%a]', ''), nil
            if n:find('unableloot', 1, true) then action, ready = 'loot', false
            elseif n:match('lootall$') or n:match('loot$') or n:match('lootallblp$') or n:match('lootblp$') then action, ready = 'loot', true
            elseif n:find('unableskin', 1, true) then action, ready = 'skin', false
            elseif n:match('skin$') or n:match('skinblp$') or n:match('skinning$') then action, ready = 'skin', true
            else action = false end
            if cursorNames < 64 then cursorNames = cursorNames + 1; cursorNameAction[name], cursorNameReady[name] = action, ready end
            if not action then return end
            return action, ready
        end
        if action then return action, cursorNameReady[name] end
    end
    -- Some styles reuse the ready file and desaturate or dim it for an error.
    local function ProbeDimmed()
        if lootCursorProbe.IsDesaturated and CleanTrue(lootCursorProbe:IsDesaturated()) then return true end
        if not lootCursorProbe.GetVertexColor then return false end
        local r, g, b = lootCursorProbe:GetVertexColor()
        if type(r) ~= 'number' or type(g) ~= 'number' or type(b) ~= 'number' then return false end
        if issecretvalue and (issecretvalue(r) or issecretvalue(g) or issecretvalue(b)) then return false end
        return math.max(r, g, b) < .8
    end
    -- action ('loot' / 'skin' / nil), ready (the art's own state), hovered (the art came from the mouseover route).
    CorpseCursorAction = function(unit)
        local hovered = CleanTrue(UnitIsUnit(unit, 'mouseover'))
        if type(SetUnitCursorTexture) ~= 'function' then return nil, nil, hovered end
        if not lootCursorProbe then
            lootCursorProbe = driver:CreateTexture(nil, 'BACKGROUND'); lootCursorProbe:Hide()
            lootCursorReferences = {}
            for i = 1, #CURSOR_NAMES do
                local name = CURSOR_NAMES[i]
                local reference = driver:CreateTexture(nil, 'BACKGROUND'); reference:Hide()
                reference:SetTexture('Interface\\Cursor\\' .. name)
                lootCursorReferences[i] = {texture=reference, action=name:find('Skin') and 'skin' or 'loot', ready=not name:find('Unable')}
            end
        end
        -- Clear first: a failed or empty query must not reuse another corpse's art.
        lootCursorProbe:SetTexture(nil)
        lootCursorProbe:SetVertexColor(1,1,1,1)
        lootCursorProbe:SetDesaturated(false)
        local style = Enum and Enum.CursorStyle and Enum.CursorStyle.Mouse
        -- The hovered corpse goes through the hardware cursor's own unit route; never another corpse's.
        local ok, hasCursor = pcall(SetUnitCursorTexture, lootCursorProbe, hovered and 'mouseover' or unit, style, true)
        if not ok or not CleanTrue(hasCursor) then return nil, nil, hovered end
        local texture = lootCursorProbe:GetTexture()
        local action, ready
        if texture and not (issecretvalue and issecretvalue(texture)) then
            for i = 1, #lootCursorReferences do
                local reference = lootCursorReferences[i]
                local expected = reference.texture:GetTexture()
                if expected and not (issecretvalue and issecretvalue(expected)) and texture == expected then
                    action, ready = reference.action, reference.ready; break
                end
            end
            if not action then action, ready = CursorNameVerdict(texture) end
        end
        if not action and lootCursorProbe.GetAtlas then action, ready = CursorNameVerdict(lootCursorProbe:GetAtlas()) end
        if not action then return nil, nil, hovered end
        if ready and ProbeDimmed() then ready = false end
        return action, ready, hovered
    end

    -- The text under a corpse's plate, rebuilt only when what it shows changes (one small table per unit token).
    local READY_WHITE = {1, 1, 1}
    local lootTexts = {}
    local function LootText(unit, looting, yards, bracket)
        local low, high = bracket and bracket.low or nil, bracket and bracket.high or nil
        local units = FHKEllesmereDB and FHKEllesmereDB.showRangeUnits and true or false
        local c = lootTexts[unit]
        if not c then c = {}; lootTexts[unit] = c end
        if c.text and c.looting == looting and c.yards == yards and c.low == low and c.high == high and c.units == units then return c.text end
        local distance = yards and string.format('%.1f yd', yards) or low and
            (high and string.format('%g' .. DASH .. '%g yd', low, high) or string.format('%g+ yd', low))
        c.looting, c.yards, c.low, c.high, c.units = looting, yards, low, high, units
        c.text = (looting and 'Loot ' .. DOT .. ' ' or 'Skin ' .. DOT .. ' ') .. FHK.EllesmereDistanceText(distance or '? yd')
        return c.text
    end
    local skinRoot, skinArt
    -- color, text, alpha, icon, hovered (the fifth tells the plate sweep to follow this corpse every tick).
    LootAppearance = function(unit)
        local lootOff = not On('lootCues')
        local skinOff = not On('skinCues')
        if lootOff and skinOff then return end
        if not unit or not CanLootUnit or not UnitGUID or not CleanTrue(UnitExists(unit)) or
            not CleanTrue(UnitIsDead(unit)) then return end
        local guid = UnitGUID(unit)
        if (issecretvalue and issecretvalue(guid)) or not guid then return end
        local ok, hasLoot, allowed = pcall(CanLootUnit, guid)
        if not ok or (issecretvalue and issecretvalue(hasLoot)) or hasLoot == nil then return end
        local action, cursorReady, hovered = CorpseCursorAction(unit)
        local looting = CleanTrue(hasLoot)
        -- Loot always takes priority. Offer skinning only after the loot is gone,
        -- and only when the client reports a skinning cursor for this corpse.
        -- Each cue honours only its own toggle (audit F05).
        if looting and lootOff then return end
        if not looting and (action ~= 'skin' or skinOff) then return end
        local logic = FHK.RangeLogic
        local yards = logic and logic.ReadDistance(unit)
        local readBracket = logic and (logic.ReadBracket or logic.ReadLibraryBracket)
        -- The item ladder answers for the target only (RangeLogic.ReadBracket): a targeted corpse's plate asks for it.
        local bracket = not yards and readBracket and CleanTrue(UnitIsUnit(unit, 'target')) and readBracket('target') or nil
        local wanted = looting and 'loot' or 'skin'
        local ready
        if hovered and action == wanted then
            -- The hovered corpse: the client's cursor art (it includes loot rights and skill) decides.
            ready = cursorReady == true
        else
            -- Any other corpse: a documented reach proof (UnitDistanceSquared, or the target's 0-5 yd rung), loot
            -- rights for loot, and no Unable art. A broad bracket or the duel distance never proves loot reach.
            local inReach = yards and yards <= 5 or bracket and bracket.high and bracket.high <= 5 or false
            ready = inReach and not (action == wanted and cursorReady == false) and (not looting or CleanTrue(allowed))
        end
        local color = ready and READY_WHITE or palette.unknown
        if not looting then
            local root = FHK.RefinementsMediaRoot or 'Interface\\AddOns\\ForeverRefinements\\media\\'
            if root ~= skinRoot then skinRoot, skinArt = root, root .. 'menu-skinning.png' end
        end
        return color, LootText(unit, looting, yards, bracket), ready and .9 or .28, looting and BAG_ICON or skinArt, hovered
    end
end
FHK.EllesmereLootAppearance = LootAppearance
FHK.EllesmereCursorDiagnostics = function(unit)
    local action, ready, hovered = CorpseCursorAction(unit)
    local guid = UnitGUID(unit)
    local hasLoot, allowed
    if not (issecretvalue and issecretvalue(guid)) and guid and CanLootUnit then hasLoot,allowed=CanLootUnit(guid) end
    local function Value(v) return issecretvalue and issecretvalue(v) and '<restricted>' or tostring(v) end
    print('Ellesmere cursor: ' .. Value(unit) .. ' | action=' .. Value(action) ..
        ' | ready=' .. Value(ready) .. ' | hovered=' .. Value(hovered) .. ' | loot=' .. Value(hasLoot) .. ' | allowed=' .. Value(allowed))
    if lootCursorProbe then
        local texture=lootCursorProbe:GetTexture()
        if not (issecretvalue and issecretvalue(texture)) then print('Cursor texture: ' .. tostring(texture)) end
    end
end

-- Dark mode plate names show who a unit is, in WoW's bright reaction colours.
local function ReactionColour(unit)
    local reaction = unit and UnitReaction and UnitReaction(unit, 'player')
    if not reaction or (issecretvalue and issecretvalue(reaction)) then return nil end
    if reaction == 4 then return palette.warning end -- neutral: WoW gold
    if reaction <= 3 then return palette.close end   -- hostile: WoW red
    local C = FHK.Colours or {}
    return C.happy or {.30, .85, .30}                 -- friendly: WoW green
end
-- One plate: range, opacity, loot, glow, name and range text, then the unit-frame
-- refinements for the same plate (suite review SF-11: one shared plate pass).
local targetPlate, passCutoff
-- The corpse whose cue came from the hovered cursor: repainted every tick, its reach changes with no event.
local hoverPlate
-- Ellesmere's last range verdict a plate was painted with (its plate._ntCurAlpha fade input).
local markVerdict = setmetatable({}, {__mode = 'k'})
local function NativeFaded(plate)
    local oor = FHK.EUIField and FHK.EUIField(plate, '_oorCurAlpha')
    return type(oor) == 'number' and oor < 1 or false
end
-- Ellesmere glow styles on our nameplate cues (Bootstrap's NS.EllesmereGlowRow /
-- NS.ApplyEllesmereGlow, built on EllesmereUI.Glows). One settings table, a prefix per cue:
-- aggro (pet edge), tint (target glow), mark (non-target range mark), loot (loot icon).
-- Default: no glow style ("None"), so each cue keeps today's look; a picked style draws
-- Ellesmere's glow instead; Match Action Bars follows its proc glow. Read live every call.
-- By name, each cue's default glow color: the swatch shows it while unset, and the plate paints it then
-- (F4.SC-11-GLOW, G34R-5: before, the plate painted Ellesmere's default instead).
local GLOW_PREFIXES = {'aggro', 'tint', 'mark', 'loot',
    aggro = {r = .30, g = .85, b = .30}, tint = {r = 1, g = .82, b = 0}, mark = {r = 1, g = .82, b = 0}, loot = {r = 1, g = 1, b = 1}}
function FHK.EllesmerePlateGlowSettings()
    if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end
    local t = FHKEllesmereDB.nameplateGlows
    if type(t) ~= 'table' then t = {}; FHKEllesmereDB.nameplateGlows = t end
    for i = 1, #GLOW_PREFIXES do
        local p = GLOW_PREFIXES[i]
        -- Unset means None here (today's look), once; the row's Match choice stores nil later.
        if t[p .. 'Init'] == nil then t[p .. 'Init'] = true; if t[p .. 'Match'] == nil then t[p .. 'Match'] = false end end
    end
    return t
end
-- True while the player picked an Ellesmere glow for this cue.
function FHK.EllesmerePlateGlowChosen(prefix)
    if not FHK.EllesmereGlowSpec then return false end
    return FHK.EllesmereGlowSpec(FHK.EllesmerePlateGlowSettings(), prefix) ~= nil
end
-- Starts / stops the glow on a host frame only when its state or look changed (no restart per sweep).
-- hostKind: 'bar' for cues drawn along a health bar (pet edge, target tint, range mark), 'icon'
-- for the loot icon, so Ellesmere resolves the styles it offers for each host (coverage #5).
function FHK.PaintEllesmerePlateGlow(host, prefix, on, w, h, hostKind)
    if not host or not FHK.ApplyEllesmereGlow then return false end
    local s = FHK.EllesmerePlateGlowSettings()
    local dc = GLOW_PREFIXES[prefix]
    local spec = on and FHK.EllesmereGlowSpec and FHK.EllesmereGlowSpec(s, prefix, dc) or nil
    hostKind = hostKind == 'bar' and 'bar' or 'icon'
    -- The background fields too (G34R-6): a glow repaints when only its background changes.
    local key = spec and (tostring(spec.style) .. ':' .. tostring(spec.r) .. tostring(spec.g) .. tostring(spec.b) ..
        tostring(spec.lines) .. tostring(spec.thickness) .. tostring(spec.speed) .. ':' .. tostring(spec.bg) .. tostring(spec.bgR) ..
        tostring(spec.bgG) .. tostring(spec.bgB) .. ':' .. tostring(w) .. 'x' .. tostring(h) .. hostKind) or nil
    if host._fhkGlowKey == key then return spec ~= nil end
    host._fhkGlowKey = key
    FHK.ApplyEllesmereGlow(host, s, prefix, w, h, spec ~= nil, hostKind, dc)
    return spec ~= nil
end
local function GlowHost(f, key, anchor)
    local h = f[key]
    if not h then h = CreateFrame('Frame', nil, f); h:EnableMouse(false); f[key] = h end
    if h._fhkAnchor ~= anchor then h:ClearAllPoints(); h:SetAllPoints(anchor); h._fhkAnchor = anchor end
    return h
end
local function Size(r)
    local w, h = r.GetWidth and r:GetWidth(), r.GetHeight and r:GetHeight()
    if issecretvalue and (issecretvalue(w) or issecretvalue(h)) then return nil, nil end
    return w, h
end
-- The glow rows for agent A's pages (Ellesmere's style dropdown + swatch + cog per cue).
function FHK.AddEllesmerePlateGlowRows(Row)
    if not FHK.EllesmereGlowRow then return end
    local function Sync() if not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) then Tick() end end
    local S = FHK.EllesmerePlateGlowSettings
    local D = GLOW_PREFIXES
    local aggro = FHK.EllesmereGlowRow('Pet Edge', S, Sync, {prefix='aggro', host='bar', defaultColor=D.aggro,
        tooltip='The edge on enemy nameplates attacking your pet. None keeps the thin green edge; any other style draws Ellesmere\'s glow instead.'})
    local tint = FHK.EllesmereGlowRow('Target Range', S, Sync, {prefix='tint', host='bar', defaultColor=D.tint,
        tooltip='The target nameplate glow while Tint Target Glow is on. None keeps Ellesmere\'s target glow in the range color; any other style draws Ellesmere\'s glow instead.'})
    local mark = FHK.EllesmereGlowRow('Range Mark', S, Sync, {prefix='mark', host='bar', defaultColor=D.mark,
        tooltip='A glow on nameplates showing the Non-Target Range Mark. None keeps the mark alone.'})
    local loot = FHK.EllesmereGlowRow('Loot Icon', S, Sync, {prefix='loot', host='icon', defaultColor=D.loot,
        tooltip='A glow on the loot and skinning icons over corpses. None keeps the icon alone.'})
    local blank = EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''}
    if aggro or tint then Row(aggro or blank, tint or blank) end
    if mark or loot then Row(mark or blank, loot or blank) end
    -- Reset Nameplate Glows (G-NEW-34, F4.SC-11; N34): alone on the section's last row. It clears the color and
    -- Pixel Glow keys of Ellesmere's glow schema (EllesmereUI.Glows.PrefixKeys) in place, so each cue's default color
    -- and Ellesmere's glow defaults apply again; the glow choices (<p>Type, <p>Match, <p>Init) stay, as each is the
    -- glow's on or off (Q2). The page refresh and Tick repaint the header and the plates.
    if (aggro or tint or mark or loot) and FHK.EllesmereSectionReset then
        local reset = FHK.EllesmereSectionReset('Nameplate Glows', function()
            local t = FHK.EllesmerePlateGlowSettings()
            local keys = {'ColorMode', 'ClassColor', 'R', 'G', 'B', 'Lines', 'Thickness', 'Speed', 'Background',
                'BackgroundR', 'BackgroundG', 'BackgroundB'}
            for i = 1, #GLOW_PREFIXES do
                local p = GLOW_PREFIXES[i]
                for j = 1, #keys do t[p .. keys[j]] = nil end
            end
            Tick()
        end, 'Puts the glow colors and Pixel Glow settings of the four nameplate glows back to their defaults. The glow styles you picked stay.',
            {'Pet Edge Glow', 'Target Range Glow', 'Range Mark Glow', 'Loot Icon Glow'})
        reset.solo = true
        Row(reset, blank)
    end
end
local function UpdatePlate(ns, plate, sample, dark)
    local unit = plate.unit
    local f = PlateOverlay(plate)
    if not f then return end
    -- One combat glyph (player frame): the engaged mark repeats what the gold
    -- aggro edge and the plate's own state say. Opt back in with Extra Combat Icons.
    local engaged = Saved('extraCombatIcons') == true and unit and UnitAffectingCombat(unit)
    f.icon:SetShown(CleanTrue(engaged) and not CleanTrue(UnitIsDead(unit)))
    local lootColor, lootText, lootAlpha, lootIcon, hovered = LootAppearance(unit)
    if hovered and lootColor then hoverPlate = plate elseif hoverPlate == plate then hoverPlate = nil end
    -- Eye preview: a ready loot bag on every plate you can see.
    if lootPreview and not lootColor and unit then
        lootColor, lootText, lootAlpha, lootIcon = {1, 1, 1}, 'Loot ' .. DOT .. ' ' .. FHK.EllesmereDistanceText('3.0 yd'), .9, BAG_ICON
    end
    f.loot:SetShown(lootColor ~= nil)
    if not lootColor and FHK.ResetEllesmereCueAlpha then FHK.ResetEllesmereCueAlpha(f.loot) end
    if lootColor then
        local L = FHK.EllesmerePlateLootSettings()
        if f._fhkLootSize ~= L.size or f._fhkLootX ~= L.x or f._fhkLootY ~= L.y then
            f.loot:SetSize(L.size, L.size); f.loot:ClearAllPoints()
            f.loot:SetPoint('LEFT', plate.health, 'TOPRIGHT', L.x, L.y)
            f._fhkLootSize, f._fhkLootX, f._fhkLootY = L.size, L.x, L.y
        end
        lootAlpha = lootAlpha * L.opacity
    end
    local enemy = unit and CleanTrue(UnitExists(unit)) and CleanTrue(UnitCanAttack('player', unit)) and
        not CleanTrue(UnitIsDead(unit))
    local selected = unit and CleanTrue(UnitIsUnit(unit, 'target'))
    if selected then targetPlate = plate end
    -- Range (audit C39): the target reads our own bracket probe (the shared target sample); every
    -- other plate takes Ellesmere's own verdict (EllesmereUI.Range_SweepBeyond, its cache and its
    -- Range Check cutoff), and only while a cue on it shows range.
    local mark = not selected and (dark or On('nonTargetRange'))
    local reading, c, label
    if enemy and selected then
        reading = sample
        if reading and reading.state ~= 'unknown' then c, label = RangeAppearance(reading) end
    elseif enemy and mark then
        markVerdict[plate] = NativeFaded(plate)
        local beyond = FHK.EllesmerePlateBeyond and FHK.EllesmerePlateBeyond(unit, passCutoff)
        if beyond ~= nil then
            local R = palette.range or palette
            c = beyond and R.out or R.shoot
        end
    end
    -- Eye preview of the range cues: every living plate reads as an enemy in shooting range.
    if platePreview and unit and not CleanTrue(UnitIsDead(unit)) then
        -- G35R-3: another class previews a reading of its own (RangeIntegration.lua).
        enemy, reading = true, FHK.EllesmereRangePreviewReading and FHK.EllesmereRangePreviewReading(PLATE_PREVIEW_READING) or PLATE_PREVIEW_READING
        c, label = RangeAppearance(reading)
    end
    if lootPreview then enemy = false end
    local showGlow = enemy and c ~= nil
    -- Dark mode: every enemy plate carries its range strip (player request).
    mark = showGlow and (dark or not selected and On('nonTargetRange'))
    if FHK.SetEllesmereRangeMarkShown then FHK.SetEllesmereRangeMarkShown(plate, f, mark)
    else f.rangeStrip:SetShown(mark) end
    -- Ellesmere glow styles on the cues (patch 2 B6). Default None: today's look.
    local hp = plate.health
    local pw, ph = Size(hp)
    local tintGlow = FHK.PaintEllesmerePlateGlow(GlowHost(f, '_fhkTintGlow', hp), 'tint',
        not dark and On('targetRangeGlow') and showGlow and selected or false, pw, ph, 'bar')
    FHK.PaintEllesmerePlateGlow(GlowHost(f, '_fhkMarkGlow', hp), 'mark', mark and not selected or false, pw, ph, 'bar')
    local lw, lh = Size(f.loot)
    FHK.PaintEllesmerePlateGlow(GlowHost(f, '_fhkLootGlow', f.loot), 'loot', lootColor ~= nil and f.loot:IsShown() or false, lw, lh, 'icon')
    local native = not tintGlow and not dark and On('targetRangeGlow') and showGlow and selected and plate.glowFrame and plate.glowFrame:IsShown() and plate.glowTextures
    if dark and selected and plate.glowTextures then
        -- On black the target glow overpowers everything: a faint light edge instead.
        TintPlateGlow(f, plate.glowTextures, 1, 1, 1, .3)
    elseif native then TintPlateGlow(f, native, c[1], c[2], c[3], .7)
    else RestorePlateGlow(f, ns) end
    if f.tintedGlow and FHK.EUIHook then FHK.EUIHook(plate, 'ApplyTarget', GlowRepainted, 'plateTint') end
    -- Range Text, on the target only (its row: "under the target nameplate"). G-NEW-35 (F5.G35): a hunter's every
    -- reading, or only in range with Only In Range; other classes the in-range form only (G35R-1), standing down for
    -- Ellesmere's Distance to Target Text (RangeIntegration.lua). In range with no number, or an open "0+" bracket,
    -- shows nothing (G35R-8).
    local textMode = false
    if selected and not dark then
        if FHK.EllesmereRangeTextMode then textMode = FHK.EllesmereRangeTextMode()
        elseif hunter then textMode = On('nameplateRangeText') and 'all' end
    end
    if textMode == 'inrange' and not (reading and FHK.EllesmereRangeInRange and FHK.EllesmereRangeInRange(reading) and
        type(reading.bracket) == 'string' and reading.bracket ~= '' and not reading.bracket:find('^0%+')) then textMode = false end
    local rangeText = textMode ~= false
    f.text:SetShown(lootColor ~= nil or showGlow and reading ~= nil and rangeText)
    if showGlow then
        if f.text._fhkShadow then PrimeShadow(f.text, false) end
        -- Range-Colored Names: the target's name (audit A13); dark mode names show reaction.
        PaintPlateName(plate, f, dark and ReactionColour(unit) or selected and On('rangeNameColors') and c or nil)
        if FHK.PaintEllesmereRangeStripe then FHK.PaintEllesmereRangeStripe(plate,f,c)
        else f.rangeStrip:SetVertexColor(c[1],c[2],c[3],.7) end
        if selected and reading then
            -- Text strings are rebuilt only when the reading changes (no garbage per sweep).
            if f.textBracket ~= reading.bracket or f.textLabel ~= label or f.textMode ~= textMode then
                f.textBracket, f.textLabel, f.textMode = reading.bracket, label, textMode
                -- Only In Range: the dead zone is the plain number, in its red (G35R-5).
                f.textValue = FHK.EllesmereDistanceText(textMode ~= 'inrange' and (label == 'DEADZONE' or label == 'DEADZONE?') and
                    (reading.bracket .. ' ' .. DOT .. ' ' .. label) or (reading.bracket ~= '' and reading.bracket or '? yd'))
                f.textDistance = FHK.EllesmereDistanceText(reading.bracket)
            end
            f.text:SetText(f.textValue)
            if FHK.PaintEllesmereRangeText then
                -- RangeIntegration places and colours the text with the player's offsets (SF-9).
                -- Dark mode: the strip carries range, so the text stays off.
                local assigned=FHK.PaintEllesmereRangeText(plate,f,f.textDistance,label,c,rangeText)
                f.text:SetShown(not assigned and rangeText)
            else
                f.text:SetTextColor(unpack(c))
                f.text:ClearAllPoints()
                local anchor = plate.cast and plate.cast:IsShown() and plate.cast or plate.health
                f.text:SetPoint('TOP', anchor, 'BOTTOM', 0, -5)
            end
        else
            if FHK.PaintEllesmereRangeText then FHK.PaintEllesmereRangeText(plate,f,'','',c,false) end
            f.text:Hide()
        end
    elseif lootColor then
        if FHK.PaintEllesmereRangeText then FHK.PaintEllesmereRangeText(plate,f,'','',palette.unknown,false) end
        PaintPlateName(plate, f, nil)
        f.loot:SetTexture(lootIcon)
        if FHK.SetEllesmereCueAlpha then
            f.loot:SetVertexColor(lootColor[1],lootColor[2],lootColor[3],1)
            FHK.SetEllesmereCueAlpha(f.loot,unit,lootAlpha)
        else f.loot:SetVertexColor(lootColor[1],lootColor[2],lootColor[3],lootAlpha) end
        if FHK.ApplyEllesmereIconEdge then FHK.ApplyEllesmereIconEdge(f.loot) end
        f.text:SetText(lootText)
        -- Loot text style (text kit): size, outline and offsets, re-applied when the style or the
        -- anchor changed; the range text re-fonts and re-places itself when it returns.
        local st = FHK.EllesmereTextStyle and FHK.EllesmereTextStyle(FHK.EllesmerePlateLootSettings(), 'loot', 10)
        local sig = st and (st.size .. st.outline .. st.x .. ':' .. st.y) or ''
        if f._fhkTextAnchor ~= 'loot' or f._fhkLootTextSig ~= sig then
            -- Drop Shadow (Kit v2): Ellesmere's shadow font object first, then size with no outline.
            PrimeShadow(f.text, st and st.outline == 'shadow')
            Font(f.text, st and st.size or 10)
            if st and st.outline == 'shadow' then
                local path = f.text:GetFont()
                if path and not (issecretvalue and issecretvalue(path)) then f.text:SetFont(path, st.size, '') end
            elseif st and TEXT_FLAGS[st.outline] then
                local path = f.text:GetFont()
                if path and not (issecretvalue and issecretvalue(path)) then f.text:SetFont(path, st.size, TEXT_FLAGS[st.outline]) end
            end
            f.text:ClearAllPoints(); f.text:SetPoint('TOP', plate.health, 'BOTTOM', st and st.x or 0, -5 + (st and st.y or 0))
            f._fhkTextAnchor, f._fhkLootTextSig = 'loot', sig
        end
        -- Default keeps the readiness color; Custom and Class Color are the player's.
        if st and st.color == 'custom' then f.text:SetTextColor(st.rgb[1], st.rgb[2], st.rgb[3], 1)
        elseif st and st.color == 'class' then f.text:SetTextColor(ClassRGB())
        else f.text:SetTextColor(unpack(lootColor)) end
    else
        if FHK.PaintEllesmereRangeText then FHK.PaintEllesmereRangeText(plate,f,'','',palette.unknown,false) end
        PaintPlateName(plate, f, dark and enemy and ReactionColour(unit) or nil)
    end
    if FHK.PaintEllesmerePlateRefinements then FHK.PaintEllesmerePlateRefinements(plate) end
end
-- Plates are painted on events, never swept for range (audit C22, C33, C39):
-- * a settings change, preview or login paints every plate once ('full');
-- * a target change repaints the old and the new target plate;
-- * a plate that appears is painted alone, on the next frame (a pull adds a dozen in one frame);
-- * Ellesmere's own range fade repaints a plate's range mark when its verdict for that plate
--   changes (post-hook on its ns.NT_Apply, below);
-- * the timer tick repaints the target plate (its range moves with you) and, only while loot,
--   skinning or combat icons are on, visits a few other plates in turn for those corpse and combat
--   states, which nothing of Ellesmere's reports.
local PLATE_BUDGET = 8
local plateQueue, plateIndex = {}, 1
FHK.EllesmerePlateBudget = function() return PLATE_BUDGET end
local function Live(ns, plate) return plate and plate.unit and ns.plates[plate.unit] == plate end
-- Overlays of plates Ellesmere released go dark (and give Ellesmere's colours back).
local function ReleaseOverlays(ns)
    for plate, f in pairs(overlays) do
        if not Live(ns, plate) then
            if not f.released then
                RestorePlateGlow(f, ns); PaintPlateName(plate, f, nil); f:Hide(); f.released = true
            end
        elseif f.released or not f:IsShown() then f.released = nil; f:Show() end
    end
end
local function PeriodicPlateCues() return Saved('extraCombatIcons') == true or On('lootCues') or On('skinCues') end
local function UpdatePlates(sample, mode)
    local ns = _G.EllesmereNameplates_NS
    if not ns or type(ns.plates) ~= 'table' then return end
    local dark = FHK.EllesmereDarkMode and FHK.EllesmereDarkMode() or false
    passCutoff = FHK.EllesmereNativeRangeCutoff and FHK.EllesmereNativeRangeCutoff() or nil
    if mode == 'full' then
        -- Unit refinements skip their own plate sweep after a full pass of ours (SF-11).
        FHK.EllesmerePlatePasses = (FHK.EllesmerePlatePasses or 0) + 1
        targetPlate = nil
        for _, plate in pairs(ns.plates) do UpdatePlate(ns, plate, sample, dark) end
        ReleaseOverlays(ns)
        return
    end
    local old = targetPlate
    if mode == 'target' then
        -- One loop to find the new target plate (no unit is named by the event).
        targetPlate = nil
        for _, plate in pairs(ns.plates) do
            if plate.unit and CleanTrue(UnitIsUnit(plate.unit, 'target')) then targetPlate = plate; break end
        end
        if old and old ~= targetPlate and Live(ns, old) then UpdatePlate(ns, old, sample, dark) end
    end
    local current = targetPlate
    if Live(ns, current) then UpdatePlate(ns, current, sample, dark) end
    if mode ~= 'tick' or not PeriodicPlateCues() then return end
    local hover = hoverPlate
    if hover and hover ~= current then
        if Live(ns, hover) then UpdatePlate(ns, hover, sample, dark) else hoverPlate, hover = nil, nil end
    end
    -- F4.PERF-CORPSE (S-4 route B): only corpse plates (or a plate still showing a corpse cue) take a full paint;
    -- a living plate costs one UnitIsDead read. Extra Combat Icons and the eye previews still visit every plate.
    local every = Saved('extraCombatIcons') == true or lootPreview or platePreview
    local budget = PLATE_BUDGET
    if plateIndex > #plateQueue then
        for i = #plateQueue, 1, -1 do plateQueue[i] = nil end
        for _, plate in pairs(ns.plates) do plateQueue[#plateQueue + 1] = plate end
        plateIndex = 1
    end
    while budget > 0 and plateIndex <= #plateQueue do
        local plate = plateQueue[plateIndex]
        plateIndex = plateIndex + 1
        -- Plates released since the queue was taken are skipped.
        if plate ~= current and plate ~= hover and Live(ns, plate) then
            local f = not every and overlays[plate]
            if every or CleanTrue(UnitIsDead(plate.unit)) or f and f.loot:IsShown() then
                UpdatePlate(ns, plate, sample, dark); budget = budget - 1
            end
        end
    end
end
-- Plates added or removed since the last frame (C33): only those are painted.
local pendingPlates, releasePending = {}, false
local function PaintPending()
    local ns = _G.EllesmereNameplates_NS
    if not ns or type(ns.plates) ~= 'table' then
        for unit in pairs(pendingPlates) do pendingPlates[unit] = nil end
        return
    end
    local dark = FHK.EllesmereDarkMode and FHK.EllesmereDarkMode() or false
    passCutoff = FHK.EllesmereNativeRangeCutoff and FHK.EllesmereNativeRangeCutoff() or nil
    local sample
    for unit in pairs(pendingPlates) do
        pendingPlates[unit] = nil
        local plate = ns.plates[unit]
        if plate then
            sample = sample or Sample()
            UpdatePlate(ns, plate, sample, dark)
        end
    end
    if releasePending then releasePending = false; ReleaseOverlays(ns) end
end
-- Ellesmere's range fade calls its ns.NT_Apply(plate) when its verdict for that plate changes: the
-- plate's range mark follows ('plateRangeMark', a post-hook installed while the mark is on).
local function RangeVerdictChanged(plate)
    if not db or not plate or not plate.unit or plate == targetPlate then return end
    local beyond = NativeFaded(plate)
    if markVerdict[plate] == beyond then return end
    markVerdict[plate] = beyond
    local ns = _G.EllesmereNameplates_NS
    if not ns or type(ns.plates) ~= 'table' or ns.plates[plate.unit] ~= plate or not overlays[plate] then return end
    passCutoff = FHK.EllesmereNativeRangeCutoff and FHK.EllesmereNativeRangeCutoff() or nil
    UpdatePlate(ns, plate, nil, FHK.EllesmereDarkMode and FHK.EllesmereDarkMode() or false)
end

local RefineNativeIndicators
do -- the neutral-fill repair (A360-01)
-- Only Whispers Wake Chat left the public addon (personal setup, now private) with its Chat module hook and the legacy chat-fade repair
-- (F4.CUT-1, cut list C33; AGENTS H4: nothing of the public addons touches Ellesmere's Chat module; TIER_C C7 retired).

-- Neutral reaction fill: sunflower gold under shadowed white text (Colours.reactionNeutral).
-- Version 2 wrote the old pastel caution yellow here, which left neutral mobs
-- cream with unreadable white text (player report); version 3 replaced exactly
-- that value with an olive gold, which read as mustard beside the vivid fills
-- (player report), then an amber that read as orange. Version 5 replaced any
-- of those exact old values with WoW gold #C5A100, which the player then called olive;
-- version 6 (F1.5, 2026-10-08) replaces it too, with sunflower #E0A526. Any colour
-- the player picked is left alone.
local function NeutralFill()
    local c = (FHK.Colours and FHK.Colours.reactionNeutral) or {.878, .647, .149}
    return {r = c[1], g = c[2], b = c[3]}
end
local function OldPastelNeutral(c)
    if type(c) ~= 'table' or type(c.r) ~= 'number' or type(c.g) ~= 'number' or type(c.b) ~= 'number' then return false end
    local function Is(r, g, b) return math.abs(c.r - r) < .001 and math.abs(c.g - g) < .001 and math.abs(c.b - b) < .001 end
    return Is(.914, .835, .541) or Is(.62, .53, .10) or Is(.797, .579, .098) or Is(.772, .632, 0)
end
local function MigrateNeutralFill()
    local np = _G.EllesmereNameplates_NS
    if np and np.db and np.db.profile and OldPastelNeutral(np.db.profile.neutral) then
        np.db.profile.neutral = NeutralFill()
        if np.RefreshAllSettings then np.RefreshAllSettings() end
    end
    local uf = FHK.EUIModule and FHK.EUIModule('EllesmereUIUnitFrames')
    local p = uf and uf.db and uf.db.profile
    if p and p.enemyColors and OldPastelNeutral(p.enemyColors.neutral) then
        p.enemyColors.neutral = NeutralFill()
        if uf.ApplyEnemyColors then uf.ApplyEnemyColors() end
    end
    -- Theme preset backups captured the pastel as "original"; Restore must not bring it back.
    local store = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB or {}
    for _, state in pairs(store.themePresets or {}) do
        local backup = type(state) == 'table' and state.backup
        if backup and backup.enemyColors and OldPastelNeutral(backup.enemyColors.neutral) then backup.enemyColors.neutral = NeutralFill() end
        if backup and backup.plate and OldPastelNeutral(backup.plate.neutral) then backup.plate.neutral = NeutralFill() end
    end
end

FHK.MigrateEllesmereNeutralFill = MigrateNeutralFill
-- The legacy neutral-fill repair (versions 2-5), once. An unset version is left alone: a fresh
-- install has nothing to repair.
function RefineNativeIndicators()
    local v = db.refinementVersion
    if type(v) == 'number' and v >= 2 and v < 6 then MigrateNeutralFill(); db.refinementVersion = 6 end
end
end

-- The range adapters that replaced Ellesmere's EllesmereUI.Range_* functions with hunter
-- readings are gone (plugin rules, compliance 2026-10-06). Ellesmere's own range check runs
-- as it is; our hunter range draws on our own elements, and the dead-zone fade is our own
-- layer over Ellesmere's plate opacity (CueFades.lua).

-- Range bar on Ellesmere target / focus / target-of-target frames.
local FRAME_MARK_UNITS = {target = true, focus = true, targettarget = true}
local function UpdateFrameMarks(sample)
    local uf = FHK.EUIModule and FHK.EUIModule('EllesmereUIUnitFrames')
    if not uf or not uf.frames or not FHK.PaintEllesmereFrameRangeMark or not FHK.EllesmereIndicatorSettings then return end
    local settings = FHK.EllesmereIndicatorSettings('frame')
    for _, frame in pairs(uf.frames) do
        local unit = type(frame) == 'table' and (FHK.EUIField and (FHK.EUIField(frame, '_euiUnit') or FHK.EUIField(frame, '_euiBaseUnit')))
        if FRAME_MARK_UNITS[unit] and type(frame.GetFrameLevel) == 'function' then
            local reading
            if settings.enabled ~= false and settings[unit] ~= false and CleanTrue(UnitExists(unit)) and
                CleanTrue(UnitCanAttack('player', unit)) and not CleanTrue(UnitIsDead(unit)) then
                reading = unit == 'target' and sample or SampleUnit(unit)
            end
            if reading and reading.state ~= 'unknown' then
                FHK.PaintEllesmereFrameRangeMark(frame, (RangeAppearance(reading)), true)
            else FHK.PaintEllesmereFrameRangeMark(frame, nil, false) end
        end
    end
end

-- Repeatable preview scenarios (audit F32): fixed range states for the centre
-- indicator, so a style change can be compared on the same state every time.
local SCENARIOS = {
    inrange = {state='shoot',title='Shooting',bracket='25' .. DASH .. '30 yd',exact='27.0 yd',minimum=8,maximum=35},
    approaching = {state='shoot',title='Shooting',bracket='8' .. DASH .. '10 yd',minimum=8,maximum=35},
    deadzone = {state='close',title='Deadzone',bracket='5' .. DASH .. '8 yd',minimum=8,maximum=35},
    melee = {state='melee',title='Melee',bracket='0' .. DASH .. '5 yd',minimum=8,maximum=35},
    -- Too Far (35+ yd, the backend's 'far') and Out Of Range ('out': beyond the custom Out Of
    -- Range From distance, or no ranged reach at all) are separate brackets (agent S, 2026-10-07).
    far = {state='far',title='Out of range',bracket='35+ yd',minimum=8,maximum=35},
    out = {state='out',title='Out of range',bracket='41+ yd',minimum=8,maximum=35},
    unknown = {state='unknown',title='Range unavailable',bracket='',minimum=8,maximum=35},
}
-- The Range Indicator eye cycles every state this class reaches, in bracket order, 1.5 s each,
-- until it is turned off (agent S). Other classes: Melee, In Range, Out Of Range, Unknown.
local CYCLE_HUNTER = {'melee', 'deadzone', 'inrange', 'far', 'out', 'unknown'}
local CYCLE_OTHER = {'melee', 'inrange', 'out', 'unknown'}
local CYCLE_STEP = 1.5
local cycleIndex = 1
-- A class band (WAR-NEW-1) adds its states after Melee while its master is on (RangeIntegration.lua).
local function CycleList() return hunter and CYCLE_HUNTER or FHK.EllesmereRangeBandCycle and FHK.EllesmereRangeBandCycle(CYCLE_OTHER) or CYCLE_OTHER end
local scenario, scenarioToken
do -- the preview scenario, the facing cue and the tick (A360-01)
-- The sample the indicator shows for the running scenario (the cycle's current step).
local function ScenarioSample()
    if scenario == 'cycle' then return SCENARIOS[CycleList()[cycleIndex]] end
    return scenario and SCENARIOS[scenario]
end
-- Tick and TickWanted are declared at the top of the file (the glow rows call Tick).
local facing={untilTime=0,token=0}
local function FacingEnabled()
    local s=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('range')
    return not s or s.enabled~=false and (s.facingWarning~=false or s.castFailureWarning==true)
end
local function ClearFacing()
    facing.untilTime=0;facing.token=facing.token+1
    if facing.timer then facing.timer:Cancel();facing.timer=nil end
end
local function FacingError(id,message)
    if issecretvalue and (issecretvalue(id) or issecretvalue(message)) then return false end
    local s=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('range')
    if not s or s.facingWarning~=false then
        for _,key in ipairs({'ERR_BADATTACKFACING','SPELL_FAILED_UNIT_NOT_INFRONT','SPELL_FAILED_NOT_INFRONT'}) do
            local expected=_G[key]
            if type(expected)=='string' and message==expected then return 'FACE TARGET' end
        end
        for _,key in ipairs({'LE_GAME_ERR_BADATTACKFACING','LE_GAME_ERR_SPELL_FAILED_NOT_IN_FRONT','LE_GAME_ERR_SPELL_FAILED_UNIT_NOT_INFRONT'}) do
            local expected=_G[key]
            if type(expected)=='number' and id==expected then return 'FACE TARGET' end
        end
    end
    if s and s.castFailureWarning==true then
        for key,label in pairs({SPELL_FAILED_LINE_OF_SIGHT='NO LINE OF SIGHT',SPELL_FAILED_MOVING='STOP MOVING'}) do
            local expected=_G[key]
            if type(expected)=='string' and message==expected then return label end
        end
    end
    return false
end
function FHK.SyncEllesmereFacingCue()
    if not db then return end
    local s=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('range')
    if facing.label and s and (facing.label=='FACE TARGET' and s.facingWarning==false or
        facing.label~='FACE TARGET' and s.castFailureWarning~=true) then ClearFacing() end
    if not FacingEnabled() then
        if facing.events then facing.events:UnregisterAllEvents() end
        ClearFacing();if Tick then Tick('quiet') end;return
    end
    if not facing.events then
        facing.events=CreateFrame('Frame')
        facing.events:SetScript('OnEvent',function(_,event,a,b,c)
            if event=='UI_ERROR_MESSAGE' then
                local label=FacingError(a,b)
                if not label or not CleanTrue(UnitExists('target')) then return end
                ClearFacing();facing.label=label;facing.untilTime=GetTime()+1.2
                local token=facing.token
                local function Expire()
                    if token~=facing.token then return end
                    facing.untilTime=0;facing.timer=nil;Tick()
                end
                if C_Timer.NewTimer then facing.timer=C_Timer.NewTimer(1.2,Expire)
                else C_Timer.After(1.2,Expire) end
            elseif event=='UNIT_SPELLCAST_SUCCEEDED' then
                if issecretvalue and (issecretvalue(a) or issecretvalue(c)) then return end
                if a~='player' then return end
                local ok,harmful=false,false
                if C_Spell and C_Spell.IsSpellHarmful then ok,harmful=pcall(C_Spell.IsSpellHarmful,c) end
                if not ok or not CleanTrue(harmful) then return end
                ClearFacing()
            elseif event=='PLAYER_TARGET_CHANGED' then
                -- F4.RF-P1: the cue clears now (an edge); its full repaint joins the sweep's target repaint, next frame.
                ClearFacing();TargetRepaint('full');return
            else ClearFacing() end
            Tick()
        end)
    end
    for _,event in ipairs({'UI_ERROR_MESSAGE','PLAYER_TARGET_CHANGED','PLAYER_ENTERING_WORLD'}) do
        facing.events:RegisterEvent(event)
    end
    -- Player casts only (review C11): every nearby unit's cast is wasted work in crowds.
    for _,event in ipairs({'UNIT_SPELLCAST_SUCCEEDED'}) do
        if facing.events.RegisterUnitEvent then facing.events:RegisterUnitEvent(event,'player') else facing.events:RegisterEvent(event) end
    end
    -- An indicator switched on (ApplyEllesmereIndicators lands here) wakes the sweep.
    if not awake and TickWanted and TickWanted() then Wake() end
end
-- Diagnostic only: public coordinates do not establish spell-specific facing rules.
function FHK.ReadEllesmereFacingPosition()
    if not UnitPosition or not GetPlayerFacing then return nil,'position or facing API unavailable' end
    local function Position(unit)
        local ok,x,y,z,map=pcall(UnitPosition,unit)
        local function Number(v)
            return not (issecretvalue and issecretvalue(v)) and type(v)=='number' and v==v and math.abs(v)<math.huge
        end
        if ok and Number(x) and Number(y) and Number(z) and Number(map) then return x,y,map end
    end
    local px,py,pm=Position('player')
    local tx,ty,tm=Position('target')
    local ok,angle=pcall(GetPlayerFacing)
    if not ok or issecretvalue and issecretvalue(angle) or type(angle)~='number' or
        angle~=angle or math.abs(angle)==math.huge or not px or not tx then return nil,'positions or character facing unreadable' end
    if pm~=tm then return nil,'units are on different maps' end
    local dx,dy=tx-px,ty-py
    if dx*dx+dy*dy<.01 then return nil,'positions are coincident or unavailable' end
    return dx*math.cos(angle)+dy*math.sin(angle)>=0,'public position estimate'
end
function FHK.ExplainEllesmereFacing()
    local front,why=FHK.ReadEllesmereFacingPosition()
    print('FHK facing: '..(front==nil and why or front and 'position estimate: target in the forward half' or 'position estimate: target behind the character')..
        '. Character direction determines facing; camera free-look can differ.')
    print('FACE TARGET uses the client\'s confirmed facing error and clears on a harmful cast, target change or after 1.2 seconds.')
end
SLASH_FHKFACING1='/fhkfacing'
SlashCmdList.FHKFACING=function() FHK.ExplainEllesmereFacing() end
function FHK.SetEllesmerePreviewScenario(name)
    if name == 'warnings' then return FHK.PreviewEllesmereWarnings and FHK.PreviewEllesmereWarnings() or nil end
    if name == 'history' then return FHK.PreviewEllesmereActionHistory and FHK.PreviewEllesmereActionHistory() or nil end
    scenario = (SCENARIOS[name] or name == 'cycle') and name or nil
    local started = scenario ~= nil
    local token = {}; scenarioToken = token
    Tick()
    if scenario == 'cycle' then
        -- One timer at a time, only while the cycle runs: nothing is scheduled once it ends.
        cycleIndex = 1
        local function Step()
            if scenarioToken ~= token or scenario ~= 'cycle' then return end
            cycleIndex = cycleIndex % #CycleList() + 1
            Tick()
            C_Timer.After(CYCLE_STEP, Step)
        end
        if C_Timer then C_Timer.After(CYCLE_STEP, Step) end
    elseif started and C_Timer then C_Timer.After(10, function() if scenarioToken == token then scenario = nil; Tick() end end) end
    return started
end
FHK.EllesmerePreviewScenarios = SCENARIOS
-- What the preview shows now: the scenario name, and for the cycle its current step (tests).
FHK.EllesmerePreviewScenarioNow = function()
    if scenario == 'cycle' then return 'cycle', CycleList()[cycleIndex] end
    return scenario
end
FHK.EllesmereRangeCycleStates = function() return CycleList(), CYCLE_STEP end

-- mode: nil or 'full' (a settings change, preview or login: every plate once), 'target' (a target
-- change), 'tick' (the timer) or 'quiet' (an event that moves no plate: the target plate only).
local platesPainted = false
Tick = function(mode)
    if not db then return end
    if not mode or mode == 'full' then SyncListening() end
    if not awake and TickWanted() then Wake() end
    -- The target reading is taken only for what draws from it (the HUD with a live target, plate cues, frame marks):
    -- with every range element off the tick reads no range, so the spellbook walk behind it never runs.
    local target = hud and CleanTrue(UnitExists('target')) and CleanTrue(UnitCanAttack('player', 'target')) and not CleanTrue(UnitIsDead('target'))
    local plates = lootPreview or platePreview or FHK.EllesmerePlateCuesOn()
    local s
    if target or plates or platesPainted then s = Sample()
    else
        -- UpdateFrameMarks reads the target sample only while the frame range marks are on.
        local marks = FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('frame')
        if marks and marks.enabled ~= false then s = Sample() end
    end
    if hud then
        local settings=FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('range')
        FHK.FadeEllesmere(range,(not settings or settings.enabled~=false) and (scenario or Unlocked() or target and BracketShown(s)))
        FHK.FadeEllesmere(combat, Saved('extraCombatIcons') == true and (Unlocked() or CleanTrue(UnitAffectingCombat('player'))))
        if scenario then PaintRange(ScenarioSample())
        elseif Unlocked() and not target then
            PaintRange(hunter and UNLOCK_HUNTER_SAMPLE or UNLOCK_SAMPLE)
        elseif target then PaintRange(s, true) end
        if target and FacingEnabled() and facing.untilTime>GetTime() then
            range.left:SetText(facing.label or 'FACE TARGET');range.left:Show()
            range.left:SetTextColor(unpack(palette.close))
            range.fill:SetVertexColor(palette.close[1],palette.close[2],palette.close[3],settings and settings.opacity or .95)
        elseif settings then
            range.left:SetShown(settings.text~=false and settings.orientation~='icon' and settings.orientation~='block')
            if settings.orientation=='block' then range.right:Hide() end
        end
    end
    -- Zero plate work while every plate cue is off (audit C22); one last pass hands the plates back.
    if plates then
        UpdatePlates(s, mode or 'full'); platesPainted = true
    elseif platesPainted then
        platesPainted = false
        local ns = _G.EllesmereNameplates_NS
        if ns and type(ns.plates) == 'table' then
            local dark = FHK.EllesmereDarkMode and FHK.EllesmereDarkMode() or false
            for plate in pairs(overlays) do if ns.plates[plate.unit or ''] == plate then UpdatePlate(ns, plate, s, dark) end end
            ReleaseOverlays(ns)
        end
    end
    UpdateFrameMarks(s)
    if retryUsing then SyncRetry() end
    FHK.UpdateEllesmereAttackCues(nil,nil,GetTime())
end
end

do -- hunter colours, the HUD element, start-up, events, the update loop and the eye previews (A360-01)
-- Hunter colours (plan section 5, player: selectable colours). The identity tokens change
-- in place, so every cached reference follows; a token's bar fill follows its colour (the
-- palette's fills sit at 73 % of the bright value). Unset keys keep the shipped palette.
local HUNTER_COLOURS={shoot='shootFill',melee='meleeFill',cast='castFill',retry='retryFill',danger=false,caution=false,
    alert=false,happy=false,content=false,unhappy=false,healthMid=false,healthLow=false,healthCritical=false,quest=false,
    rarityElite=false,rarityRare=false,aggroYou=false,aggroPet=false,mirrorBreath=false,mirrorFatigue=false,mirrorFeign=false,
    sniperShot=false,executeMark=false,mergedSwing=false,lootWindowBackground=false,lootWindowBorder=false,
    lootTagBag=false,lootTagRecipe=false,lootTagConsumable=false,lootTagTrade=false,
    petLowCue=false,petFarCue=false,ccHeld=false,plantStill=false,plantMoving=false,plantPhase=false,
    rangeMelee=false,rangeDeadZone=false,rangeShoot=false,rangeFar=false,rangeOut=false,rangeUnknown=false,
    rangeCharge=false,rangeTooClose=false}
-- Range bracket colors (agent S, 2026-10-07): until the player sets one, it follows its shared
-- token, so a Range And Attack Colors (or warning) edit still reaches the range readouts.
local RANGE_FOLLOWS={rangeMelee='melee',rangeDeadZone='danger',rangeShoot='shoot',rangeFar='neutral',rangeOut='neutral',rangeUnknown='neutral'}
FHK.EllesmereRangeColourFollows=RANGE_FOLLOWS
local shipped
local function ApplyHunterColours(restyle)
    local C=FHK.Colours
    if type(C)~='table' then RefreshPalette();return end
    if not shipped then
        shipped={}
        for key,fill in pairs(HUNTER_COLOURS) do
            if type(C[key])=='table' then shipped[key]={C[key][1],C[key][2],C[key][3]} end
            if fill and type(C[fill])=='table' then shipped[fill]={C[fill][1],C[fill][2],C[fill][3]} end
        end
    end
    local saved=FHKEllesmereDB and FHKEllesmereDB.hunterColors
    for key,fill in pairs(HUNTER_COLOURS) do
        local own=type(saved)=='table' and type(saved[key])=='table' and saved[key] or nil
        local base=shipped[key]
        if base and type(C[key])=='table' then
            local v=own or base
            C[key][1],C[key][2],C[key][3]=v[1],v[2],v[3]
            if fill and shipped[fill] and type(C[fill])=='table' then
                local f=own and {v[1]*.73,v[2]*.73,v[3]*.73} or shipped[fill]
                C[fill][1],C[fill][2],C[fill][3]=f[1],f[2],f[3]
            end
        end
    end
    for key,follow in pairs(RANGE_FOLLOWS) do
        local own=type(saved)=='table' and type(saved[key])=='table' and saved[key] or nil
        local src=type(C[follow])=='table' and C[follow] or nil
        if not own and src then
            if type(C[key])~='table' then C[key]={} end
            C[key][1],C[key][2],C[key][3]=src[1],src[2],src[3]
        elseif own and type(C[key])~='table' then C[key]={own[1],own[2],own[3]} end
    end
    RefreshPalette()
    if restyle then
        for _,name in ipairs({'ResetEllesmereColourCurves','SyncEllesmereUnitRefinements','RefreshEllesmereRarity','SyncEllesmereLeveling',
            'RepaintEllesmereWarnings','SyncEllesmerePetElements','SyncEllesmereHunterCues','RefreshEllesmereSwingColours','LayoutEllesmereWarnings'}) do
            if type(FHK[name])=='function' then pcall(FHK[name]) end
        end
        if hunter then StyleSwings() end
        if FHK.ApplySwingCursor then pcall(FHK.ApplySwingCursor) end
        if FHK.ApplyEllesmereIndicators then pcall(FHK.ApplyEllesmereIndicators) end
        Tick()
    end
end
FHK.ApplyEllesmereHunterColours=function() ApplyHunterColours(true) end
FHK.EllesmereHunterColourDefaults=function() return shipped end

-- The center HUD as an Unlock Mode element (L7-04, F1.11): it carries the combat icon (Extra Combat
-- Icons) and swing bars another addon hands over; the range and attack parts are their own
-- elements (RangeIntegration.lua). Same saved place as before (db.point / relPoint / x / y, per profile).
local function RegisterHUDElement()
    if not (hud and EUI.MakeUnlockElement and EUI.RegisterUnlockElements) then return end
    EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='ForeverCenterHUD',label='Center HUD',group='Resource & Cast Bars',order=284,noResize=true,
        getFrame=function() return hud end,getSize=function() return hud:GetWidth(),hud:GetHeight() end,
        isHidden=function() return not (db and Saved('extraCombatIcons') == true or next(styledSwings) ~= nil) end,
        savePos=function(_,point,relPoint,x,y) db.point,db.relPoint,db.x,db.y=point,relPoint,x,y;if not Unlocked() then AnchorHUD() end end,
        loadPos=function() return db.point and {point=db.point,relPoint=db.relPoint or db.point,x=db.x or 0,y=db.y or 0} or nil end,
        clearPos=function() db.point,db.relPoint,db.x,db.y=nil,nil,nil,nil end,
        applyPos=function() AnchorHUD() end})},'ForeverRefinements')
end
local function Initialize()
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    db = FHKEllesmereDB
    ApplyHunterColours(false)
    RangedEquipment()
    CreateHUD(); FHK.ApplyAttackCueSize()
    if FHK.RegisterEllesmereIndicators then FHK.RegisterEllesmereIndicators(range,cues,hud) end
    RegisterHUDElement()
    if hunter then StyleSwings() end
    RefineNativeIndicators()
    FHK.SyncEllesmereFacingCue()
    -- Colour changes: Ellesmere's public registrations (accent, dark mode refresh) instead of
    -- a hook on its ApplyColorsToOUF (compliance 2026-10-06); swatch edits reach our elements
    -- on the next sweep, which repaints from the live colours.
    local function Restyle()
        RefreshPalette(); StyleSwings(); Tick()
        if FHK.SyncEllesmereUnitRefinements then FHK.SyncEllesmereUnitRefinements() end
    end
    if EUI.RegisterDarkModeRefresh then EUI.RegisterDarkModeRefresh(Restyle) end
    if EUI.RegAccent then EUI.RegAccent({type = 'callback', fn = Restyle}) end
    Tick()
    -- Nameplates > Display live header: the plate mock below (it includes the class icons).
    if FHK.RegisterEllesmerePagePreview and FHK.BuildEllesmerePlatePreview then
        FHK.RegisterEllesmerePagePreview('nameplates', 'Display', FHK.BuildEllesmerePlatePreview)
    end
end

driver:RegisterEvent('PLAYER_LOGIN')
-- Registered only while something of ours wants them (audit C22): SyncListening below.
local COMPANION_EVENTS = {'PLAYER_TARGET_CHANGED', 'PLAYER_FOCUS_CHANGED', 'NAME_PLATE_UNIT_ADDED', 'NAME_PLATE_UNIT_REMOVED',
    'PLAYER_REGEN_DISABLED', 'PLAYER_REGEN_ENABLED', 'SPELLS_CHANGED', 'PLAYER_EQUIPMENT_CHANGED', 'PLAYER_SWING',
    'START_AUTOREPEAT_SPELL', 'STOP_AUTOREPEAT_SPELL'}
-- CODEC-10 / PERF-5 (F1.HUB-ONCE): a sweep that raises is reported once, not on every event and every tick
-- (the kit's driver jobs and hub handlers do the same).
-- The pcall sits in the two callers, not in a wrapper: one call level less on the sweep's hot path.
local tickFailed = false
local function TickFailed(err)
    if tickFailed then return end
    tickFailed = true
    local report = type(geterrorhandler) == 'function' and geterrorhandler()
    if type(report) == 'function' then report(err) else error(err, 0) end -- no handler (a bare test world): raise
end
-- F4.RF-P1 (PERF-03): a target change repaints once, on the next frame (NS.Repainter), however many target changes
-- and handlers ask in that frame. The handlers keep their edges at once (the readings expire, the facing cue clears).
-- The sweep asks for the target pass, the facing cue for a full one; a full pass covers the target pass (it paints
-- every plate and finds the target plate). Tick re-reads every live state, so the paint is the same, one frame on.
local pendingMode, markRepaint -- nil, 'target' or 'full'
local function RepaintFlush()
    local mode = pendingMode
    pendingMode = nil
    if not mode or not db then return end
    SweepBegin()
    local ok, err = pcall(Tick, mode)
    SweepEnd()
    if not ok then TickFailed(err) end
end
TargetRepaint = function(mode)
    if pendingMode ~= 'full' then pendingMode = mode end
    if markRepaint == nil then markRepaint = FHK.Repainter and FHK.Repainter('companion.targetRepaint', RepaintFlush) or false end
    if markRepaint then markRepaint() else RepaintFlush() end -- no kit coalescer (a bare test world): at once
end
driver:SetScript('OnEvent', function(_, event, arg1, swingType)
    if event=='PLAYER_EQUIPMENT_CHANGED' then RangedEquipment()
    elseif event=='START_AUTOREPEAT_SPELL' and cues then cues._rangedActive=true
    elseif event=='STOP_AUTOREPEAT_SPELL' and cues then cues._rangedActive=false
    elseif event=='PLAYER_SWING' and rangedEquipType=='INVTYPE_THROWN' and
        not (issecretvalue and issecretvalue(swingType)) and swingType==(Enum.PlayerSwingType.Ranged or 2) then
        throwPulseUntil=GetTime()+.75
    end
    if event == 'PLAYER_LOGIN' then C_Timer.After(0, Initialize); return end
    if not db then return end
    -- A plate that appears is painted alone on the next frame (C33: a pull adds a dozen at once);
    -- plate events change no range (review C2, SF-11): the samples stay.
    if event == 'NAME_PLATE_UNIT_ADDED' then
        if type(arg1) == 'string' and not (issecretvalue and issecretvalue(arg1)) then pendingPlates[arg1] = true end
        if awake then return end
        Wake(); return
    elseif event == 'NAME_PLATE_UNIT_REMOVED' then
        releasePending = true
        if not awake then Wake() end
        return
    end
    -- Swing and auto-repeat events change no range either: the centre indicator and the target
    -- plate repaint, nothing else.
    local quiet = event == 'PLAYER_SWING' or event == 'START_AUTOREPEAT_SPELL' or event == 'STOP_AUTOREPEAT_SPELL'
    -- Expire every cached reading without dropping the reused entries.
    if not quiet then samplesGen = samplesGen + 1 end
    if event == 'PLAYER_TARGET_CHANGED' then TargetRepaint('target'); return end
    local mode = 'quiet'
    if (event == 'PLAYER_REGEN_DISABLED' or event == 'PLAYER_REGEN_ENABLED') and Saved('extraCombatIcons') == true then mode = 'full' end
    SweepBegin()
    local ok, err = pcall(Tick, mode)
    SweepEnd()
    if not ok then TickFailed(err) end
end)
local elapsed = 0
-- Review 3 M1: the per-frame work is one addition until the constant 0.15 s floor; the
-- busy/idle interval is read only then, and a tick runs only while something it paints is on
-- (the HUD indicators, Unlock Mode or previews, or a plate cue that moves with you).
local function IndicatorOn(kind)
    local s = FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings(kind)
    return not s or s.enabled ~= false
end
-- Plate cues (coverage matrix #12). Those on the target plate (its range moves with you) and the
-- corpse / combat-state cues keep the timer; the non-target range mark and text styles are
-- event-driven. With every one off, nothing of ours touches a plate. Unit-frame refinements on
-- plates (pet edge, damage flash, health text) are covered by UnitRefinements' own sweep.
-- Mob rarity, nameplate opacity and marker fades are hooks of their own (Rarity.lua, CueFades.lua).
local TARGET_CUE_KEYS = {'rangeNameColors', 'targetRangeGlow'}
if hunter then table.insert(TARGET_CUE_KEYS, 1, 'nameplateRangeText') end -- a hunter's only (audit A14)
local function PlateTickWanted()
    if lootPreview or platePreview or PeriodicPlateCues() then return true end
    for i = 1, #TARGET_CUE_KEYS do if On(TARGET_CUE_KEYS[i]) then return true end end
    -- G-NEW-35: another class's Range Text (the in-range form) keeps the target sweep only while not stood down (G35R-7).
    if not hunter and FHK.EllesmereRangeTextMode and FHK.EllesmereRangeTextMode() then return true end
    -- Ellesmere's Dark Mode restyles plate cues of ours that are on; it never switches one on by itself
    -- (readiness F1 PERF RP-3, P9): with every cue off, no sweep, event or hook.
    if not (On('nonTargetRange') or FHK.EllesmereVividTextEnabled and FHK.EllesmereVividTextEnabled()) then return false end
    return FHK.EllesmereDarkMode and FHK.EllesmereDarkMode() or false
end
local function PlateCuesOn()
    if PlateTickWanted() or On('nonTargetRange') then return true end
    return FHK.EllesmereVividTextEnabled and FHK.EllesmereVividTextEnabled() or false
end
FHK.EllesmerePlateCuesOn = function() return db ~= nil and PlateCuesOn() end
local optionsOpen = false
local function HudWanted()
    if optionsOpen or scenario or Unlocked() or Saved('extraCombatIcons') == true then return true end
    return IndicatorOn('range') or IndicatorOn('attacks') or IndicatorOn('frame')
end
TickWanted = function()
    if HudWanted() then return true end
    local np = _G.EllesmereNameplates_NS
    return np ~= nil and type(np.plates) == 'table' and next(np.plates) ~= nil and PlateTickWanted()
end
FHK.EllesmereCompanionTickWanted = function() return db ~= nil and TickWanted() end
-- Events and plate hooks follow the settings (audit C15, C22): nothing is registered while
-- neither the HUD nor a plate cue is on; each post-hook is inert while its cue is off.
local listening = false
SyncListening = function()
    if not db then return end
    local plates = PlateCuesOn()
    local on = plates or HudWanted()
    if on ~= listening then
        listening = on
        for i = 1, #COMPANION_EVENTS do
            if on then driver:RegisterEvent(COMPANION_EVENTS[i]) else driver:UnregisterEvent(COMPANION_EVENTS[i]) end
        end
        -- RG-01: declare our use of Ellesmere's range engine (the item bracket) only while a range readout
        -- of ours is on, and release it with them (Tier A; EllesmereUI_Range.lua:486-509). It only keeps
        -- Ellesmere's spell-ladder invalidation events registered while any consumer is active; nothing
        -- Ellesmere shows changes.
        if type(EUI.Range_SetActive) == 'function' then pcall(EUI.Range_SetActive, 'fhkRangeReadout', on) end
    end
    -- SC-14: the retry cue comes from the shared swing clocks, wanted only by a hunter's Auto Shot square.
    local att = hunter and Saved('attackPulses')~=false and FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('attacks')
    SyncRetryClocks(att and att.enabled ~= false and att.ranged ~= false or false)
    local feature = FHK.EUIFeature
    if not feature then return end
    local dark = plates and FHK.EllesmereDarkMode and FHK.EllesmereDarkMode() or false
    feature('plateNames', plates and (dark or On('rangeNameColors')) or false)
    feature('plateTint', plates and (dark or On('targetRangeGlow')) or false)
    local marks = plates and (dark or On('nonTargetRange')) or false
    feature('plateRangeMark', marks)
    local np = marks and _G.EllesmereNameplates_NS
    if np and FHK.EUIHook then FHK.EUIHook(np, 'NT_Apply', RangeVerdictChanged, 'plateRangeMark') end
end
FHK.EllesmereCompanionListening = function() return listening end
-- A settings change (RangeIntegration's ApplyEllesmereIndicators) re-reads at once whether the events
-- are wanted: switching the last HUD element off unregisters them now (F1.4: on then off returns
-- to zero), not at the next tick.
FHK.SyncEllesmereCompanionListening = function() if SyncListening then SyncListening() end end
local function OnUpdate(_, dt)
    if next(fades) then StepFades(dt) end
    if releasePending or next(pendingPlates) then PaintPending() end
    elapsed = elapsed + dt
    if elapsed < 0.15 then return end
    -- Range and corpse cues only move while something is live (audit F35).
    local interval = (scenario or not FHK.EllesmereSweepInterval) and 0.15 or FHK.EllesmereSweepInterval()
    if elapsed < interval then return end
    elapsed = 0
    if db then SyncListening() end
    if not db or not TickWanted() then
        -- Nothing to paint and nothing easing: sleep until an event, a fade or a sync.
        if not next(fades) then awake = false; driver:Hide() end
        return
    end
    SweepBegin()
    local ok, err = pcall(Tick, 'tick')
    SweepEnd()
    if not ok then TickFailed(err) end
end
driver:SetScript('OnUpdate', OnUpdate)
-- The options panel open keeps the sweep awake, so a setting changed there shows at once;
-- closing it lets the next tick decide (Profiles re-syncs on close as well).
if type(EUI.RegisterOnShow) == 'function' then pcall(EUI.RegisterOnShow, EUI, function() optionsOpen = true; Wake() end) end
if type(EUI.RegisterOnHide) == 'function' then
    pcall(EUI.RegisterOnHide, EUI, function()
        optionsOpen = false
        if lootPreview or platePreview then lootPreview, platePreview = false, false; if db then Tick() end end
    end)
end
if type(EUI.RegisterUnlockModeListener) == 'function' then pcall(EUI.RegisterUnlockModeListener, EUI, 'FHKEllesmereCompanionWake', function() Wake() end) end
-- Eye previews (coverage matrix base 8): sample loot bags, or every living plate read as an enemy
-- in shooting range, on the nameplates you can see now. The eye turns them off again.
function FHK.PreviewEllesmerePlateLoot(on)
    lootPreview = on == true
    if lootPreview then Wake() end
    if db then Tick() end
    return lootPreview
end
function FHK.PreviewEllesmerePlateRange(on)
    platePreview = on == true
    if platePreview then Wake() end
    if db then Tick() end
    return platePreview
end
end

-- /fhkperf: the game's own addon profiler, ranked (player report: FPS dropped).
-- Read-only; nothing runs until the command is typed. /fhkperf mark sets a
-- baseline, so later reports count slow frames in play, not the login spike.
SLASH_FHKPERF1 = '/fhkperf'
local perfMark
SlashCmdList.FHKPERF = function(input)
    local command = tostring(input or ''):lower():match('^%s*(%S*)')
    local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    local fps = GetFramerate and GetFramerate() or 0
    print(string.format('FHK perf: %.0f FPS (%.1f ms per frame)', fps, fps > 0 and 1000 / fps or 0))
    if not (P and P.GetAddOnMetric and M and M.RecentAverageTime and C_AddOns) then
        print('FHK perf: the addon profiler is not available on this client.'); return
    end
    if P.IsEnabled and not P.IsEnabled() then print('FHK perf: the addon profiler reports it is off; numbers may be zero.') end
    local marking = command == 'mark'
    if marking then perfMark = {} end
    local rows, total = {}, 0
    for i = 1, C_AddOns.GetNumAddOns() do
        local name = C_AddOns.GetAddOnInfo(i)
        if name and C_AddOns.IsAddOnLoaded(name) then
            local ok, recent = pcall(P.GetAddOnMetric, name, M.RecentAverageTime)
            local okPeak, peak = pcall(P.GetAddOnMetric, name, M.PeakTime)
            -- Peak includes login/reload; the 50 ms count separates one load spike from repeated stutter.
            local okSlow, slow = false, nil
            if M.CountTimeOver50Ms then okSlow, slow = pcall(P.GetAddOnMetric, name, M.CountTimeOver50Ms) end
            if marking then perfMark[name] = okSlow and type(slow) == 'number' and slow or 0 end
            if ok and type(recent) == 'number' then
                rows[#rows + 1] = {name, recent, okPeak and type(peak) == 'number' and peak or 0,
                    okSlow and type(slow) == 'number' and slow or nil,
                    perfMark and perfMark[name] and okSlow and type(slow) == 'number' and slow - perfMark[name] or nil}
                total = total + recent
            end
        end
    end
    if marking then
        print('FHK perf: marked. Play normally, then /fhkperf counts slow frames since now.'); return
    end
    table.sort(rows, function(a, b) return a[2] > b[2] end)
    for i = 1, math.min(12, #rows) do
        local r = rows[i]
        local slow = r[5] and string.format(', %d over 50 ms since mark', r[5]) or
            r[4] and string.format(', %d over 50 ms', r[4]) or ''
        print(string.format('%2d. %s  %.3f ms/frame  (peak %.1f ms%s)', i, r[1], r[2], r[3], slow))
    end
    print(string.format('FHK perf: all addons %.2f ms per frame.', total))
    -- Review 3: memory before and after a full collection; a large drop is churn, not a leak.
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        UpdateAddOnMemoryUsage()
        local before = GetAddOnMemoryUsage('ForeverRefinements') or 0
        -- P360-08: never a full collection in combat (a long freeze over the whole heap), as the dev kit (B7-4).
        if InCombatLockdown and InCombatLockdown() == true then
            print(string.format('FHK perf: ForeverRefinements memory %.0f KB; memory not collected in combat.', before))
        else
            collectgarbage('collect')
            UpdateAddOnMemoryUsage()
            local after = GetAddOnMemoryUsage('ForeverRefinements') or 0
            print(string.format('FHK perf: ForeverRefinements memory %.0f KB, %.0f KB after a full collection.', before, after))
        end
    end
    if not perfMark then print('FHK perf: peaks include login and loading screens. /fhkperf mark, play, then /fhkperf to count only in-play stutter.') end
end

-- /fhkautodebug: session-only trace for the Auto Shot cue (player report:
-- it flashes outside combat). Prints nothing until switched on.
SLASH_FHKAUTODEBUG1 = '/fhkautodebug'
SlashCmdList.FHKAUTODEBUG = function()
    FHK.AutoCueDebug = not FHK.AutoCueDebug
    print('FHK: Auto Shot cue trace '..(FHK.AutoCueDebug and 'on. It prints the cause when the cue lights outside combat.' or 'off.'))
end

SLASH_FHKELLESMERE1 = '/fhkeui'
SlashCmdList.FHKELLESMERE = function(input)
    if not db then return end
    local command, value = tostring(input or ''):lower():match('^%s*(%S*)%s*(%S*)')
    if command == 'unlock' or command == 'lock' then
        -- L7-04 (F1.11): no mover of our own; Ellesmere's Unlock Mode moves the HUD and its parts.
        print('FHK Ellesmere: move the center HUD in Ellesmere Unlock Mode (/unlock): Center HUD, Range Indicator and Auto Attack Indicators, under Resource & Cast Bars.')
    elseif command == 'reset' and hud then
        db.point, db.relPoint, db.x, db.y = nil, nil, nil, nil
        AnchorHUD()
        print('FHK Ellesmere: center HUD back at its default place. Move it in Ellesmere Unlock Mode (Center HUD).')
    elseif command == 'chat' then
        -- L7-05 (F1.11): the chat fade is personal setup or Ellesmere's own Chat options. F4.CUT-1 (cut list C33): the
        -- one-time restore of the snapshot a personal chat preset saved moved to that preset (a private undo),
        -- so the public addon touches nothing of Ellesmere's Chat module.
        print('FHK Ellesmere: set the chat idle fade in Ellesmere\'s Chat options.')
    elseif command == 'units' then
        db.showRangeUnits = value == 'on'
        Tick()
        print('FHK Ellesmere: range units ' .. (db.showRangeUnits and 'shown.' or 'hidden.'))
    elseif command == 'status' then
        print('Forever Refinements ' .. tostring(FHK.RefinementsVersion) .. ': active; vendor files unchanged.') -- the TOC version (F9.REL-1)
        if hunter then local s = Sample(); print('Range: ' .. s.title .. ' | ' .. s.bracket) end
    elseif command == 'cursor' then
        FHK.EllesmereCursorDiagnostics(value ~= '' and value or 'mouseover')
      else print('/fhkeui unlock | lock | reset | chat restore | units [on/off] | cursor [unit] | status') end
end

SLASH_FHKPREVIEW1 = '/fhkpreview'
SlashCmdList.FHKPREVIEW = function(input)
    local name = tostring(input or ''):lower():match('^%s*(%S*)')
    if name == '' or name == 'off' then FHK.SetEllesmerePreviewScenario(nil); return end
    if not FHK.SetEllesmerePreviewScenario(name) and not (name == 'warnings' or name == 'history') then
        print('FHK preview: inrange, approaching, deadzone, melee, out, unknown, warnings, history, off')
    end
end

-- Range cue rows (patch 2 A3): every cue a Range Cue Preset switches, as rows that stay visible
-- under the preset dropdown, so Custom always has something to customise. Changing any of
-- them makes the preset read Custom; the page refreshes so the dropdown says so.
function FHK.AddEllesmereRangeCueRows(Row)
    local function DBT() if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end return FHKEllesmereDB end
    local function Refresh()
        if FHK.ApplyEllesmereIndicators then pcall(FHK.ApplyEllesmereIndicators) end
        if not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) then
            Tick()
        end
    end
    local function Flat(text, key, tip, default)
        return {type='toggle', text=text, tooltip=tip,
            getValue=function()
                if default == false then return DBT()[key] == true end
                return On(key)
            end,
            setValue=function(v) DBT()[key] = v == true; Refresh() end}
    end
    local function Indicator(text, kind, key, tip)
        return {type='toggle', text=text, tooltip=tip,
            getValue=function()
                local s = FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings(kind)
                return s ~= nil and s[key] ~= false
            end,
            setValue=function(v)
                local s = FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings(kind)
                if s then s[key] = v == true end
                Refresh()
            end}
    end
    local rangeText = Flat('Range Text', 'nameplateRangeText', 'The range number under your target nameplate (shooting, dead zone, melee, too far), in the range colors.')
    -- G-NEW-35 (F5.G35): Only In Range in its cog; not a preset key (RefinementOptions marks Custom on setValue only).
    rangeText.cog = {title = 'Range Text', disabled = function() return not On('nameplateRangeText') end, disabledTooltip = 'Range Text',
        rows = {{type = 'toggle', label = 'Only In Range', tooltip = 'Shows the range number only while your target is in range.',
            get = function() return DBT().nameplateRangeTextInRange == true end,
            set = function(v) DBT().nameplateRangeTextInRange = v == true; Refresh() end}}}
    -- The eye: every living plate you can see reads as an enemy in shooting range for 5 seconds.
    rangeText.preview = {tip = 'Preview the range cues on the nameplates you can see', duration = 5,
        show = function() FHK.PreviewEllesmerePlateRange(true) end, hide = function() FHK.PreviewEllesmerePlateRange(false) end}
    Row(rangeText, Flat('Show Range Units', 'showRangeUnits', 'Adds yards to the range number.', false))
    Row(Flat('Range-Colored Names', 'rangeNameColors', 'The target nameplate\'s name takes the range color.'),
        Flat('Tint Target Glow', 'targetRangeGlow', 'Ellesmere\'s target glow takes the range color.'))
    Row(Flat('Non-Target Range Mark', 'nonTargetRange', 'A small range mark on nameplates you are not targeting, so you see which mobs are in range.'),
        Indicator('Range Indicator Text', 'range', 'text', 'The range word inside the center range indicator.'))
    Row(Indicator('Range Bar On Frames', 'frame', 'enabled', 'A range bar on the target and focus unit frames.'),
        Indicator('Target of Target Range Bar', 'frame', 'targettarget', 'The range bar on the target of target frame too.'))
    Row(Indicator('Attack Labels', 'attacks', 'labels', 'AUTO / MELEE labels on the attack cues beside the range indicator.'),
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''})
end

-- Loot and skinning icon rows for NAMEPLATE CUES (full control standard, coverage matrix N01):
-- each toggle with its cog (icon size, opacity) and move icon (offsets), the eye, then the loot
-- text style and a section Reset. The look rows hide while both cues are off (Ellesmere's
-- section gate, D6). Agent A wires this in place of the two plain toggles.
function FHK.AddEllesmerePlateLootRows(Row)
    local function DBT() if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end return FHKEllesmereDB end
    local function Prebuild() return EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() or false end
    local function Sync() if db and not Prebuild() then Wake(); Tick() end end
    local function Section(fn) return FHK.EllesmereSectionToggle and FHK.EllesmereSectionToggle(fn) or fn end
    local function AnyOn() return On('lootCues') or On('skinCues') end
    local off = function() return not AnyOn() end
    local WHY = 'Loot Icons or Skinning Icons'
    local L = FHK.EllesmerePlateLootSettings
    local function Num(label, key, min, max, step, scale, tip)
        scale = scale or 1
        return {type='slider', label=label, min=min, max=max, step=step, tooltip=tip,
            get=function() return math.floor(L()[key] * scale + .5) end,
            set=function(v) if type(v) == 'number' and v == v then L()[key] = v / scale; lootLookChecked = nil; Sync() end end}
    end
    local loot = {type='toggle', text='Loot Icons',
        tooltip='A loot bag over corpses you can loot: white when you can reach it (the corpse under your mouse, or one measured within 5 yd), dim otherwise. The cog sets its size and opacity, the move icon its position; Skinning Icons share them.',
        getValue=function() return On('lootCues') end,
        setValue=Section(function(v) DBT().lootCues = v == true; Sync() end),
        cog={title='Loot And Skinning Icons', disabled=off, disabledTooltip=WHY, rows={
            Num('Icon Size', 'size', 8, 40, 1, nil, 'Width and height of the loot and skinning icons, in pixels.'),
            Num('Opacity', 'opacity', 10, 100, 1, 100, 'Opacity of the icons, in percent of their ready and not-ready opacity.')}},
        move={title='Loot And Skinning Icon Position', disabled=off, disabledTooltip=WHY, rows={
            Num('X Offset', 'x', -100, 100, 1, nil, 'Moves the icons left or right from the plate\'s top-right corner, in pixels.'),
            Num('Y Offset', 'y', -100, 100, 1, nil, 'Moves the icons up or down from the plate\'s top-right corner, in pixels.')}},
        preview={tip='Preview a loot bag on the nameplates you can see', duration=5, disabled=off, disabledTooltip=WHY,
            show=function() FHK.PreviewEllesmerePlateLoot(true) end, hide=function() FHK.PreviewEllesmerePlateLoot(false) end}}
    local skin = {type='toggle', text='Skinning Icons',
        tooltip='A skinning icon over corpses you can skin: white when ready, translucent gray when not. It shares the Loot Icons size, opacity, position and text style.',
        getValue=function() return On('skinCues') end,
        setValue=Section(function(v) DBT().skinCues = v == true; Sync() end)}
    Row(loot, skin)
    -- Loot Icons, Skinning Icons and the icon position stay (AGENTS P4, F4.R360-RESETS).
    local function ResetLoot()
        local d = DBT()
        local old = d.plateLootIcon
        d.plateLootIcon = nil
        if type(old) == 'table' and (old.x ~= nil or old.y ~= nil) then d.plateLootIcon = {x = old.x, y = old.y} end
        lootLookChecked = nil; Sync()
        if EUI.RefreshPage then pcall(EUI.RefreshPage, EUI, true) end
    end
    local resetTip = 'Returns the loot and skinning icon size, opacity and the loot text style to their defaults. Loot Icons, Skinning Icons and the icon position stay.'
    local keeps = {'Loot Icons', 'Skinning Icons'}
    local reset = FHK.EllesmereSectionReset and FHK.EllesmereSectionReset('Loot Icons', ResetLoot, resetTip, keeps) or
        {type='button', text='Reset Loot Icons', tooltip=resetTip, onClick=ResetLoot, resetKeeps=keeps}
    local blank = EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''}
    -- N34 (SC6C-2): the confirmed Reset sits alone on its row, never beside the Loot text style.
    reset.solo = true
    if AnyOn() or Prebuild() then
        local text = FHK.EllesmereTextStyleRow and FHK.EllesmereTextStyleRow('Loot', L, 'loot', 10, Sync, {disabled=off, why=WHY})
        if text then text.tooltip = 'How the loot and skinning text under a corpse\'s nameplate is colored. Default keeps the readiness colors (white within reach, gray farther away); Custom uses the swatch; Class Color uses your class color. Size, outline and position are in the cog.' end
        if text then Row(text, blank) end
    end
    Row(reset, blank)
end

-- Header previews carry no captions (G-NEW-32A, N2): each fact is drawn on the sample itself.
local function Clean(v) return not (issecretvalue and issecretvalue(v)) and type(v) == 'number' and v == v and v or nil end
-- A hostile sample's fill (G-NEW-32 VC-6, G32R-4): the nameplate profile's Hostile color as Ellesmere paints it, else
-- our reactionHostile token.
local function PlateHostile()
    local p = FHK.EllesmerePlatePreviewProfile and FHK.EllesmerePlatePreviewProfile()
    local c = type(p) == 'table' and p.hostile
    if type(c) == 'table' and Clean(c.r) and Clean(c.g) and Clean(c.b) then return c.r, c.g, c.b end
    c = type(FHK.Colours) == 'table' and FHK.Colours.reactionHostile or {.784, .188, .165}
    return c[1], c[2], c[3]
end

-- Nameplates > Display live header (coverage matrix base 8; rebuilt by agent U, 2026-10-07):
-- three sample plates (a target, an elite you are not targeting, a corpse) in the player's own
-- Ellesmere nameplate look, with the companion's cues painted on top the way the live sweep
-- paints them. The look is read only, through Ellesmere's public EllesmereUI.GetActiveProfileData()
-- (profile.addons.EllesmereUINameplates) and its public font, texture and border helpers; a
-- missing profile or key falls back to Ellesmere's shipped defaults. Repainted on every page
-- refresh and whenever the header shows, so a change on either side shows at once.
do
    local PV_BAR_W = 150 -- Ellesmere's base plate width; healthBarWidth is added to it
    local WHITE = 'Interface\\Buttons\\WHITE8x8'
    local GLOW_TEX = 'Interface\\AddOns\\EllesmereUINameplates\\Media\\background.png'
    -- Ellesmere's shipped defaults (EllesmereUINameplates.lua), for a missing profile or key.
    local D = {healthBarWidth = 6, healthBarHeight = 17, healthBarTexture = 'none', bgAlpha = 1,
        bgColor = {r = .12, g = .12, b = .12}, showBorder = true, borderSize = 1, borderColor = {r = .067, g = .067, b = .067},
        customBorderEnabled = false, customBorderTexture = 'solid', customBorderSize = 1,
        customBorderColor = {r = .067, g = .067, b = .067}, customBorderAlpha = 1,
        enemyInCombat = {r = .8, g = .137, b = .137}, hostile = {r = .39, g = .11, b = .09}, tapped = {r = .5, g = .5, b = .5},
        target = {r = .459, g = .89, b = .58}, targetGlowStyle = 'ellesmereui', targetGlowColor = {r = .4117, g = .6667, b = 1},
        targetGlowAlpha = 1, targetBorderColor = {r = 1, g = 1, b = 1}, targetHighlightColor = {r = 1, g = 1, b = 1},
        targetHighlightAlpha = .2, textSlotTop = 'enemyName', textSlotRight = 'healthPercent', textSlotLeft = 'none',
        textSlotCenter = 'none', textSlotBottomLeft = 'none', textSlotBottomRight = 'none', textSlotTopSize = 10,
        textSlotTopYOffset = 0, nameYOffset = 0, classificationSlot = 'topleft', rareEliteIconSize = 20,
        nonTargetAlpha = 100, targetScale = 100, hoverColor = {r = 1, g = 1, b = 1}, hoverAlpha = .3, hoverOverlayTexture = 'none'}
    -- WoW Forever's own defaults where they differ (level slot, larger raised top text).
    local FOREVER = {textSlotLeft = 'level', textSlotTopSize = 12, textSlotTopYOffset = 3}
    local SLOTS = {
        {key = 'textSlotTop', point = 'BOTTOM', rel = 'TOP', x = 0, top = true, justify = 'CENTER'},
        {key = 'textSlotLeft', point = 'LEFT', rel = 'LEFT', x = 4, justify = 'LEFT'},
        {key = 'textSlotCenter', point = 'CENTER', rel = 'CENTER', x = 0, justify = 'CENTER'},
        {key = 'textSlotRight', point = 'RIGHT', rel = 'RIGHT', x = -2, justify = 'RIGHT'},
        {key = 'textSlotBottomLeft', point = 'TOPLEFT', rel = 'BOTTOMLEFT', x = 0, bottom = true, justify = 'LEFT'},
        {key = 'textSlotBottomRight', point = 'TOPRIGHT', rel = 'BOTTOMRIGHT', x = 0, bottom = true, justify = 'RIGHT'}}
    local NAME_ELEMENTS = {enemyName = true, levelName = true, nameLevel = true}
    local RANGE_ELEMENTS = {euiRangeDistance = true, euiRangeState = true, euiRangeFull = true}
    local CLASS_ANCHORS = {left = {'RIGHT', 'LEFT'}, right = {'LEFT', 'RIGHT'}, top = {'BOTTOM', 'TOP'}, bottom = {'TOP', 'BOTTOM'}, center = {'CENTER', 'CENTER'}}
    local OUTLINES = {outline = 'OUTLINE', thick = 'THICKOUTLINE', none = ''}
    local ABOVE, BELOW = 36, 30
    -- Ellesmere's stripe overlays, kept in its nameplates Media folder (EUI_Nameplates_Overlays.lua OVERLAY_STRIPE_KEYS,
    -- 9.5.4); every other Hover Texture resolves through the bar texture list.
    local STRIPES = {['striped-v2'] = true, ['striped-wide-v2'] = true, ['stripes-medium'] = true,
        ['stripes-small-close'] = true, ['stripes-small-spread'] = true, ['striped-tiny'] = true}
    local function Call(fn, ...)
        if type(fn) ~= 'function' then return end
        local ok, a, b, c = pcall(fn, ...)
        if ok then return a, b, c end
    end
    local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
    local function Num(v) return Plain(v) and type(v) == 'number' and v == v and v > -math.huge and v < math.huge end
    -- The player's nameplate profile, read only (nil when Ellesmere or the profile is absent).
    local function PlateProfile()
        local data = Call(EUI.GetActiveProfileData)
        local p = type(data) == 'table' and type(data.addons) == 'table' and data.addons.EllesmereUINameplates
        return type(p) == 'table' and p or nil
    end
    FHK.EllesmerePlatePreviewProfile = PlateProfile
    local function Get(p, key)
        local v = p and p[key]
        if v ~= nil then return v end
        if EUI.IS_FOREVER == true and FOREVER[key] ~= nil then return FOREVER[key] end
        return D[key]
    end
    -- Elite mark on the plain elite sample (E941-05, LT-002), by the plate look as Ellesmere's NP_Style reads it (profile keys):
    -- Classic marks rarity only (none); the WoW Forever look draws none before 9.4.1 (public EllesmereUI.VERSION), then follows
    -- the Elite/Rare Indicator box, which Ellesmere seeds on there (unset reads hidden); every other look follows the box.
    local verSeen, verAtLeast941 = false, false
    local function EliteMarkShown(p)
        if Get(p, 'classificationSlot') == 'none' or (p and p.useClassicStyle) then return false end
        local hide = p and p.classificationHideRare
        if EUI.IS_FOREVER == true and p and p.useBlizzardStyle and p.useForeverStyle == true then
            local v = EUI.VERSION
            if v ~= verSeen then
                verSeen = v
                local a, b, c = (type(v) == 'string' and v or ''):match('^(%d+)%.?(%d*)%.?(%d*)')
                a, b, c = tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
                verAtLeast941 = a > 9 or (a == 9 and (b > 4 or (b == 4 and c >= 1)))
            end
            if not verAtLeast941 then return false end
            if hide == nil then hide = true end
        end
        return not hide
    end
    FHK.EllesmerePlateEliteMarkShown = EliteMarkShown
    local function GetNum(p, key, lo, hi, fallback)
        local v = Get(p, key)
        if not Num(v) then v = fallback or D[key] or 0 end
        return math.max(lo, math.min(hi, v))
    end
    local function GetRGB(p, key, fallback)
        local c = p and p[key]
        if type(c) ~= 'table' or not (Num(c.r) and Num(c.g) and Num(c.b)) then c = D[key] or fallback or {r = 1, g = 1, b = 1} end
        return c.r, c.g, c.b, Num(c.a) and c.a or 1
    end
    local function Hex(r, g, b)
        local function B(v) return math.floor(math.max(0, math.min(1, v)) * 255 + .5) end
        return string.format('|cff%02x%02x%02x', B(r), B(g), B(b))
    end
    -- Ellesmere's bar texture list (public), plus SharedMedia keys through its public resolver.
    local function BarTexture(key)
        if type(key) ~= 'string' or key == '' or key == 'none' then return WHITE end
        if key == 'blizzard' then return 'Interface\\TargetingFrame\\UI-StatusBar' end
        local tex = Call(EUI.BuildBarTextureTables, true)
        if type(tex) == 'table' and tex[key] then return tex[key] end
        local path = Call(EUI.ResolveTexturePath, type(tex) == 'table' and tex or nil, key, WHITE)
        return (type(path) == 'string' or type(path) == 'number') and path or WHITE
    end
    -- Ellesmere's nameplate font, outline and shadow (public font helpers).
    local function PlateFont(fs, size, p)
        local path = Call(EUI.GetFontPath, 'nameplates')
        if type(path) ~= 'string' then path = p and type(p.font) == 'string' and p.font or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF' end
        local flags = Call(EUI.GetFontOutlineFlag, 'nameplates')
        if type(flags) ~= 'string' then flags = 'OUTLINE' end
        Call(EUI.PrimeFontShadow, fs, Call(EUI.GetFontUseShadow, 'nameplates') == true)
        fs:SetFont(path, size, flags)
    end
    local function ClassColour(token)
        local colors = rawget(_G, 'RAID_CLASS_COLORS')
        local c = type(colors) == 'table' and token and colors[token]
        if type(c) == 'table' and Num(c.r) then return c.r, c.g, c.b end
    end
    local function DifficultyRGB(level)
        local r, g, b = Call(EUI.GetLevelDifficultyColor, level, true)
        if Num(r) and Num(g) and Num(b) then return r, g, b end
    end
    local function FirstNameSlot(p)
        for _, slot in ipairs(SLOTS) do if NAME_ELEMENTS[Get(p, slot.key)] then return slot.key end end
    end
    -- A slot's Core Text Coloring mode, derived as Ellesmere derives an unset one.
    local function SlotMode(p, key, element)
        local m = p and p[key .. 'ColorMode']
        if m == 'class' or m == 'custom' then return m end
        if m == 'level' then return element ~= 'targetOfTarget' and 'level' or 'custom' end
        if element == 'level' and p and p.levelDifficultyColor == true then return 'level' end
        if p and p[key .. 'ClassColor'] == true then return 'class' end
        if p and p.enemyNameTextReactionColor == true and NAME_ELEMENTS[element] and FirstNameSlot(p) == key then return 'class' end
        return 'custom'
    end
    local function SlotRGB(p, key, element, s)
        local mode = SlotMode(p, key, element)
        if mode == 'class' then
            local r, g, b = ClassColour(s.class)
            if r then return r, g, b end
            return GetRGB(p, p and p.enemyNameHostileColor and 'enemyNameHostileColor' or 'hostile')
        elseif mode == 'level' then
            local r, g, b = DifficultyRGB(s.level)
            if r then return r, g, b end
        end
        return GetRGB(p, key .. 'Color', {r = 1, g = 1, b = 1})
    end
    local function NameText(p, key, element, s)
        local name = s.name
        local format = EUI.IS_FOREVER == true and p and p[key .. 'NameFormat']
        if format then
            local short = Call(EUI.ForeverShortName, name, format)
            if type(short) == 'string' then name = short end
        end
        if element == 'enemyName' then return name end
        local lvl = tostring(s.level)
        if p and p[key .. 'NameColorOn'] == true then name = Hex(GetRGB(p, key .. 'NameColor')) .. name .. '|r' end
        local diff = p and p[key .. 'LevelDiffOn']
        if diff == nil then diff = p and p.levelDifficultyColor == true end
        if p and p[key .. 'LevelColorOn'] == true then lvl = Hex(GetRGB(p, key .. 'LevelColor')) .. lvl .. '|r'
        elseif diff and SlotMode(p, key, element) ~= 'level' then
            local r, g, b = DifficultyRGB(s.level)
            if r then lvl = Hex(r, g, b) .. lvl .. '|r' end
        end
        return element == 'levelName' and (lvl .. ' | ' .. name) or (name .. ' | ' .. lvl)
    end
    local function Abbrev(n)
        local text = Call(rawget(_G, 'AbbreviateNumbers'), n)
        return type(text) == 'string' and text or tostring(n)
    end
    local function HealthText(p, key, element, s)
        local dec = p and p[key .. 'PctDecimal'] == true
        local pct = dec and string.format('%.1f%%', s.pct) or string.format('%d%%', s.pct)
        local bare = dec and string.format('%.1f', s.pct) or string.format('%d', s.pct)
        local num = s.dead and '0' or Abbrev(s.hp)
        if element == 'healthPercent' then return pct end
        if element == 'healthPercentNoSign' then return bare end
        if element == 'healthNumber' then return num end
        if element == 'healthPctNum' then return pct .. ' | ' .. num end
        if element == 'healthNumPct' then return num .. ' | ' .. pct end
        if element == 'healthPctNumDash' then return pct .. ' - ' .. num end
        if element == 'healthNumPctDash' then return num .. ' - ' .. pct end
        if element == 'level' then return tostring(s.level) end
        if element == 'targetOfTarget' then return s.tot end
    end
    -- Ellesmere's target glow art (its 9-slice background), drawn around one sample bar.
    local function NineSlice(host, extend, corner, blend)
        local g = CreateFrame('Frame', nil, host)
        g:SetPoint('TOPLEFT', host, 'TOPLEFT', -extend, extend); g:SetPoint('BOTTOMRIGHT', host, 'BOTTOMRIGHT', extend, -extend)
        g.textures = {}
        local m = .48
        local function T(l, r, t, b)
            local tex = g:CreateTexture(nil, 'BACKGROUND')
            tex:SetTexture(GLOW_TEX); tex:SetTexCoord(l, r, t, b)
            if tex.SetBlendMode then tex:SetBlendMode(blend) end
            g.textures[#g.textures + 1] = tex
            return tex
        end
        local tl, tr, bl, br = T(0, m, 0, m), T(1 - m, 1, 0, m), T(0, m, 1 - m, 1), T(1 - m, 1, 1 - m, 1)
        tl:SetSize(corner, corner); tl:SetPoint('TOPLEFT'); tr:SetSize(corner, corner); tr:SetPoint('TOPRIGHT')
        bl:SetSize(corner, corner); bl:SetPoint('BOTTOMLEFT'); br:SetSize(corner, corner); br:SetPoint('BOTTOMRIGHT')
        local top = T(m, 1 - m, 0, m); top:SetHeight(corner); top:SetPoint('TOPLEFT', tl, 'TOPRIGHT'); top:SetPoint('TOPRIGHT', tr, 'TOPLEFT')
        local bottom = T(m, 1 - m, 1 - m, 1); bottom:SetHeight(corner); bottom:SetPoint('BOTTOMLEFT', bl, 'BOTTOMRIGHT'); bottom:SetPoint('BOTTOMRIGHT', br, 'BOTTOMLEFT')
        local left = T(0, m, m, 1 - m); left:SetWidth(corner); left:SetPoint('TOPLEFT', tl, 'BOTTOMLEFT'); left:SetPoint('BOTTOMLEFT', bl, 'TOPLEFT')
        local right = T(1 - m, 1, m, 1 - m); right:SetWidth(corner); right:SetPoint('TOPRIGHT', tr, 'BOTTOMRIGHT'); right:SetPoint('BOTTOMRIGHT', br, 'TOPRIGHT')
        local centre = T(m, 1 - m, m, 1 - m); centre:SetPoint('TOPLEFT', left, 'TOPRIGHT'); centre:SetPoint('BOTTOMRIGHT', right, 'BOTTOMLEFT')
        g:Hide()
        return g
    end
    local function Sides(parent, layer)
        local edge = CreateFrame('Frame', nil, parent); edge.sides = {}
        for i = 1, 4 do edge.sides[i] = edge:CreateTexture(nil, layer or 'OVERLAY') end
        return edge
    end
    -- Four sides of w px, inside (inset 0) or outside (inset w) the host.
    local function PlaceSides(edge, host, w, outside)
        local o = outside and w or 0
        edge:ClearAllPoints(); edge:SetPoint('TOPLEFT', host, 'TOPLEFT', -o, o); edge:SetPoint('BOTTOMRIGHT', host, 'BOTTOMRIGHT', o, -o)
        local t, b, l, r = edge.sides[1], edge.sides[2], edge.sides[3], edge.sides[4]
        t:ClearAllPoints(); t:SetPoint('TOPLEFT'); t:SetPoint('TOPRIGHT'); t:SetHeight(w)
        b:ClearAllPoints(); b:SetPoint('BOTTOMLEFT'); b:SetPoint('BOTTOMRIGHT'); b:SetHeight(w)
        l:ClearAllPoints(); l:SetPoint('TOPLEFT'); l:SetPoint('BOTTOMLEFT'); l:SetWidth(w)
        r:ClearAllPoints(); r:SetPoint('TOPRIGHT'); r:SetPoint('BOTTOMRIGHT'); r:SetWidth(w)
    end
    local function ColourSides(edge, r, g, b, a) for _, t in ipairs(edge.sides) do t:SetColorTexture(r, g, b, a or 1) end end
    local function NewCell(holder)
        local m = {}
        m.frame = CreateFrame('Frame', nil, holder)
        m.glow = NineSlice(m.frame, 6, 12, 'ADD')
        m.bar = CreateFrame('StatusBar', nil, m.frame); m.bar:SetAllPoints(m.frame)
        m.bar:SetFrameLevel(m.frame:GetFrameLevel() + 1); m.bar:SetMinMaxValues(0, 100)
        m.bg = m.bar:CreateTexture(nil, 'BACKGROUND'); m.bg:SetAllPoints(m.bar)
        m.highlight = m.bar:CreateTexture(nil, 'ARTWORK'); m.highlight:SetAllPoints(m.bar); m.highlight:Hide()
        m.hover = m.bar:CreateTexture(nil, 'ARTWORK', nil, 2); m.hover:SetAllPoints(m.bar); m.hover:Hide()
        m.borderHost = CreateFrame('Frame', nil, m.bar); m.borderHost:SetAllPoints(m.bar)
        m.borderHost:SetFrameLevel(m.bar:GetFrameLevel() + 2)
        m.edges = Sides(m.borderHost); m.edges:Hide()
        -- Our cues: the same overlay shape the live sweep builds on each plate (Companion PlateOverlay).
        m.overlay = CreateFrame('Frame', nil, m.bar); m.overlay:SetAllPoints(m.bar)
        m.overlay:SetFrameLevel(m.bar:GetFrameLevel() + 3)
        m.overlay.rangeStrip = m.overlay:CreateTexture(nil, 'OVERLAY'); m.overlay.rangeStrip:Hide()
        m.text = CreateFrame('Frame', nil, m.bar); m.text:SetAllPoints(m.bar)
        m.text:SetFrameLevel(m.bar:GetFrameLevel() + 5)
        m.slots = {}
        for _, slot in ipairs(SLOTS) do m.slots[slot.key] = m.text:CreateFontString(nil, 'OVERLAY') end
        m.rangeText = m.text:CreateFontString(nil, 'OVERLAY'); m.rangeText:Hide()
        m.pet = Sides(m.overlay); m.pet:Hide()
        m.loot = m.overlay:CreateTexture(nil, 'OVERLAY'); m.loot:Hide()
        m.lootHost = CreateFrame('Frame', nil, m.overlay); m.lootHost:SetAllPoints(m.loot)
        m.tintHost = CreateFrame('Frame', nil, m.overlay); m.tintHost:SetAllPoints(m.bar)
        m.markHost = CreateFrame('Frame', nil, m.overlay); m.markHost:SetAllPoints(m.bar)
        m.badge = m.text:CreateTexture(nil, 'OVERLAY'); m.badge:Hide()
        m.classFrame = CreateFrame('Frame', nil, m.frame); m.classFrame:SetFrameLevel(m.bar:GetFrameLevel() + 6)
        m.classIcon = m.classFrame:CreateTexture(nil, 'ARTWORK'); m.classIcon:SetAllPoints(m.classFrame)
        m.classFrame:Hide()
        return m
    end
    -- Ellesmere's health border as the player set it: Custom (its border engine) or Basic (PP).
    local function PaintBorder(m, p, s)
        local tbsz = s.target and p and p.targetGlowBorderSize == true and Num(p.targetBorderSizeValue) and p.targetBorderSizeValue or nil
        local recolour = s.target and (p and p.targetGlowBorderColor ~= nil and p.targetGlowBorderColor == true or
            (p == nil or p.targetGlowBorderColor == nil) and Get(p, 'targetGlowStyle') == 'vibrant')
        if Get(p, 'customBorderEnabled') == true and type(EUI.ApplyBorderStyle) == 'function' then
            m.edges:Hide(); if m.pp then Call(EUI.PP.HideBorder, m.bar) end
            local tex = Get(p, 'customBorderTexture')
            local size = tbsz or GetNum(p, 'customBorderSize', 0, 16)
            local r, g, b = GetRGB(p, recolour and 'targetBorderColor' or 'customBorderColor')
            local px = not tbsz and Call(EUI.BorderPx, p and p.customBorderSizePx, size, tex) or nil
            m.borderHost:Show()
            Call(EUI.ApplyBorderStyle, m.borderHost, size, r, g, b, GetNum(p, 'customBorderAlpha', 0, 1), tex,
                p and p.customBorderOffset, p and p.customBorderOffsetY, p and p.customBorderShiftX, p and p.customBorderShiftY,
                'nameplates', size, nil, px)
            m.custom = true
            return
        end
        if m.custom then Call(EUI.ApplyBorderStyle, m.borderHost, 0); m.custom = nil end
        local on = Get(p, 'showBorder') ~= false
        local size = tbsz or GetNum(p, 'borderSize', 0, 10)
        local r, g, b = GetRGB(p, recolour and 'targetBorderColor' or 'borderColor')
        local PP = EUI.PP
        if PP and type(PP.CreateBorder) == 'function' then
            m.edges:Hide()
            if not m.pp then m.pp = Call(PP.CreateBorder, m.bar, r, g, b, 1, size, 'OVERLAY', 7) or true end
            Call(PP.SetBorderSize, m.bar, size); Call(PP.SetBorderColor, m.bar, r, g, b, 1)
            if on and size > 0 then Call(PP.ShowBorder, m.bar) else Call(PP.HideBorder, m.bar) end
            return
        end
        if on and size > 0 then
            PlaceSides(m.edges, m.borderHost, size, false); ColourSides(m.edges, r, g, b, 1); m.edges:Show()
        else m.edges:Hide() end
    end
    -- One sample's text slots: name (with level), health values and our range text where slotted.
    local function PaintSlots(m, p, s, nameRGB, range)
        local nameFS, levelFS
        local nameY = GetNum(p, 'nameYOffset', -100, 100, 0)
        local rs = range and range.settings or {}
        for _, slot in ipairs(SLOTS) do
            local key, fs = slot.key, m.slots[slot.key]
            local element = Get(p, key)
            local text, r, g, b
            if NAME_ELEMENTS[element] then
                text = NameText(p, key, element, s); r, g, b = SlotRGB(p, key, element, s); nameFS = fs
                if nameRGB then r, g, b = nameRGB[1], nameRGB[2], nameRGB[3] end
            elseif RANGE_ELEMENTS[element] then
                if range and range.visible then
                    text = element == 'euiRangeState' and range.label or element == 'euiRangeFull' and (range.distance .. ' | ' .. range.label) or range.distance
                    local c = range.textRGB or rs.textColourMode == 'slot' and {GetRGB(p, key .. 'Color', {r = 1, g = 1, b = 1})} or range.rgb
                    r, g, b = c[1] or c.r, c[2] or c.g, c[3] or c.b
                end
            elseif element and element ~= 'none' then
                text = HealthText(p, key, element, s)
                r, g, b = SlotRGB(p, key, element, s)
                if element == 'level' and s.rarityRGB then r, g, b = s.rarityRGB[1], s.rarityRGB[2], s.rarityRGB[3] end
            end
            if type(text) == 'string' and text ~= '' then
                local size = GetNum(p, key .. 'Size', 4, 40, (slot.top and Get(p, 'textSlotTopSize')) or 10)
                PlateFont(fs, size, p)
                local x, y = GetNum(p, key .. 'XOffset', -200, 200, 0), GetNum(p, key .. 'YOffset', -200, 200, 0)
                fs:ClearAllPoints()
                if slot.top then fs:SetPoint(slot.point, m.bar, slot.rel, slot.x + x, 4 + nameY + y)
                elseif slot.bottom then fs:SetPoint(slot.point, m.bar, slot.rel, slot.x + x, -2 + y)
                else fs:SetPoint(slot.point, m.bar, slot.rel, slot.x + x, y) end
                fs:SetJustifyH(slot.justify)
                fs:SetText(text); fs:SetTextColor(r or 1, g or 1, b or 1, 1); fs:Show()
                if element == 'level' then levelFS = fs end
            else fs:SetText(''); fs:Hide() end
        end
        -- The plate name takes the companion's world-text treatment, as on a live plate.
        if nameFS and nameFS:IsShown() then Call(FHK.ApplyEllesmereCueText, nameFS, 'world') end
        return nameFS, levelFS
    end
    -- Click-to-scroll (G-NEW-7 5.3): each part leads to the row that sets it. Edges, marks and glows get
    -- their thin sides (an 8 px hit each), never the whole plate. The corpse body, the hunter's range word
    -- (Hunter > Aspects & Range) and the glows' own rows (deferred) have none; a hunter's Non-Target Range
    -- Mark and Tint Target Glow rows live on another page, so the kit gives them no overlay.
    local PREVIEW_MAP = {plateTarget = {'NAMEPLATE OPACITY', 'Keep Target At Full Opacity'}, plateOther = {'NAMEPLATE OPACITY', 'Mouseover Opacity'},
        platePet = {'NAMEPLATE CUES', 'Green Edge When Attacking Your Pet'}, plateLoot = {'NAMEPLATE CUES', 'Loot Icons'},
        plateClass = {'CLASS ICONS', 'Class Icons On Nameplates'}, plateLevel = {'MOB RARITY', 'Gold / Silver Level Colors'},
        plateMark = {'NAMEPLATE CUES', 'Non-Target Range Mark'}, plateTint = {'NAMEPLATE CUES', 'Tint Target Glow'},
        plateHostile = {'HOSTILE PLAYER ALERT', 'Hostile Player Alert'}, plateDanger = {'DANGER MOB ALERT', 'Danger Mob Alert'}, plateAttack = {'NAMEPLATE OPACITY', 'Attacking You At Full'},
        plateFriendly = {'NAMEPLATE OPACITY', 'Dim Friendly Names'},
        -- Enemy Abilities' eye (G-NEW-43 Part A, N6): the newest icon leads to its size, the older ones to the position,
        -- the sweep to GCD Sweep.
        plateAbilities = {'ENEMY ABILITIES', 'Ability Icon Size'}, plateAbilitiesPos = {'ENEMY ABILITIES', 'Ability Position'},
        plateAbilitiesSweep = {'ENEMY ABILITIES', 'GCD Sweep'}}
    local HIT_ABOVE = {above = true}
    local previewOwner
    -- The four sides (textures 5-8) of a nine-slice glow (Ellesmere's target glow art and the range glow:
    -- tl, tr, bl, br, top, bottom, left, right, centre), pooled from base + 1.
    local function HitSides(o, textures, key, base)
        if type(textures) ~= 'table' then return end
        for i = 1, 4 do local t = textures[4 + i]; if t then FHK.PreviewHit(o, t, key, base + i, HIT_ABOVE) end end
    end
    local cells, holder, lastWidth, lastHeight = nil, nil, 600, 0
    local function Paint()
        if not holder or not cells then return end
        local p = PlateProfile()
        local d = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB or {}
        local C = FHK.Colours or {}
        local pal = FHK.EllesmerePalette or palette
        local dark = FHK.EllesmereDarkMode and Call(FHK.EllesmereDarkMode) == true or false
        local width = lastWidth
        -- Size: Ellesmere's bar width and height, scaled down only when three do not fit the header.
        local barW = GetNum(p, 'healthBarWidth', -140, 450) + PV_BAR_W
        local barH = GetNum(p, 'healthBarHeight', 2, 60)
        local colW = width / 3
        local fit = math.min(1, colW / (barW + 70))
        local tScale = GetNum(p, 'targetScale', 50, 200) / 100
        local maxScale = fit * math.max(1, tScale)
        local centreY = ABOVE * maxScale + barH * maxScale / 2
        local height = math.ceil(centreY + (barH / 2 + BELOW) * maxScale + 4)
        holder:SetSize(width, height)
        if height ~= lastHeight then
            if lastHeight > 0 then
                if FHK.SetEllesmereHeaderHeight then FHK.SetEllesmereHeaderHeight(height)
                elseif type(EUI.UpdateContentHeaderHeight) == 'function' then pcall(EUI.UpdateContentHeaderHeight, EUI, height) end
            end
            lastHeight = height
        end
        -- Samples: a target at your level (an enemy player when Class Icons are on, as they mark
        -- players only), an elite two levels up, and a corpse.
        local mine = Call(UnitLevel, 'player'); if not Num(mine) or mine < 1 then mine = 60 end
        local cs = FHK.EllesmereNameplateClassIconSettings and Call(FHK.EllesmereNameplateClassIconSettings)
        local classIcons = type(cs) == 'table' and cs.enabled == true and cs.hostile ~= false
        -- Hostile Player Alert's eye (G-NEW-24 RV24-9): the target sample is an enemy player while it shows.
        local hostileEye = FHK.EllesmereHostileAlertPreviewing and Call(FHK.EllesmereHostileAlertPreviewing) == true
        -- Danger Mob Alert's eye (G-NEW-39): the target sample is a mob five levels above you while it shows.
        local dangerEye = not hostileEye and FHK.EllesmereDangerAlertPreviewing and Call(FHK.EllesmereDangerAlertPreviewing) == true
        local samples = {
            {target = true, enemy = true,
                name = hostileEye and 'Enemy Rogue' or dangerEye and 'Stonevault Ogre' or classIcons and 'Enemy Mage' or 'Ridge Stalker',
                class = hostileEye and 'ROGUE' or not dangerEye and classIcons and 'MAGE' or nil,
                level = dangerEye and mine + 5 or mine, pct = 70, hp = 840, tot = 'You'},
            {enemy = true, name = 'Elite Guardian', level = mine + 2, pct = 100, hp = 2400, rank = 'elite', tot = 'Pet'},
            {dead = true, name = 'Ridge Boar', level = math.max(1, mine - 1), pct = 0, hp = 0, tot = ''}}
        -- Dim Friendly Names' eye (G-NEW-26, G26R-10): the corpse makes way for a friendly player's name-only plate.
        local friendEye = FHK.EllesmereFriendlyDimPreviewing and Call(FHK.EllesmereFriendlyDimPreviewing) == true
        if friendEye then samples[3] = {friendly = true, name = 'Friendly Paladin', class = 'PALADIN', level = mine, pct = 100, hp = 0, tot = ''} end
        -- Range reading: the preview sample the plate eye uses (Shooting), coloured as the sweep colours it.
        -- G-NEW-35 (G35R-3): another class's reading is its own (in range at its cutoff), and Range Text shows for every class.
        local pr = FHK.EllesmereRangePreviewReading and Call(FHK.EllesmereRangePreviewReading, PLATE_PREVIEW_READING) or PLATE_PREVIEW_READING
        local ok, rc, label = pcall(RangeAppearance, pr)
        if not ok or type(rc) ~= 'table' then rc, label = (pal.range or pal).shoot or C.shoot or {.25, .84, .66}, pr.title end
        local rangeS = FHK.EllesmereIndicatorSettings and Call(FHK.EllesmereIndicatorSettings, 'plate')
        if type(rangeS) ~= 'table' then rangeS = {} end
        local textC = FHK.EllesmereRangeTextColour and Call(FHK.EllesmereRangeTextColour, rangeS)
        local textOn
        if FHK.EllesmereRangeTextMode then textOn = Call(FHK.EllesmereRangeTextMode) else textOn = hunter and On('nameplateRangeText') end
        local range = {visible = textOn and not dark or false, label = label or '', rgb = rc, settings = rangeS,
            distance = FHK.EllesmereDistanceText(pr.bracket),
            textRGB = type(textC) == 'table' and {textC.r, textC.g, textC.b} or nil}
        -- Opacity (player rule 2026-10-07: the preview shows what the options do): Ellesmere's own
        -- Non-Target Opacity and Out of Range Opacity at the sample's shooting distance, with our gap
        -- options on top: Keep Target At Full Opacity and Mouseover Opacity.
        local ntAlpha = GetNum(p, 'nonTargetAlpha', 0, 100) / 100
        local oorAlpha = GetNum(p, 'outOfRangeAlpha', 0, 100) / 100
        local mode = Get(p, 'outOfRangeMode')
        local nativeFaded = false
        if oorAlpha < 1 and (mode == 'auto' or mode == 'custom') then
            -- Ellesmere's own cutoff: Auto is the class range (a hunter's melee range on WoW Forever),
            -- Custom the range in its cog. The sample stands at PLATE_PREVIEW_READING.exact (27 yd).
            local cutoff
            if mode == 'custom' then cutoff = GetNum(p, 'outOfRangeCustomRange', 5, 50, 35)
            else cutoff = Call(EUI.Range_GetAttackCutoff) end
            if not Num(cutoff) then cutoff = select(2, Call(UnitClass, 'player')) == 'HUNTER' and 5 or 30 end
            nativeFaded = cutoff < 27
        end
        local keepTarget = FHK.EllesmereTargetFullOpacityEnabled and Call(FHK.EllesmereTargetFullOpacityEnabled) == true
        local rangeMul = nativeFaded and oorAlpha or 1
        local hoverOn = FHK.EllesmereNameplateOpacityEnabled and Call(FHK.EllesmereNameplateOpacityEnabled) == true
        local hoverAlpha = 0
        if hoverOn then
            local os = FHK.EllesmereNameplateOpacitySettings and Call(FHK.EllesmereNameplateOpacitySettings)
            hoverAlpha = type(os) == 'table' and Num(os.mouseover) and math.max(0, math.min(1, os.mouseover)) or .75
        end
        local alphas = {keepTarget and 1 or rangeMul, ntAlpha * rangeMul, ntAlpha}
        if hoverOn then alphas[2] = math.max(alphas[2], hoverAlpha) end
        -- Attacking You At Full's eye (G-NEW-25, RV25-6): the elite is on you, at full opacity; it wins over hover.
        local attackEye = FHK.EllesmereAttackFullPreviewing and Call(FHK.EllesmereAttackFullPreviewing) == true
        if attackEye then alphas[2] = 1; samples[2].tot = 'You' end
        if friendEye then
            local fa = FHK.EllesmereFriendlyNameAlpha and Call(FHK.EllesmereFriendlyNameAlpha)
            alphas[3] = Num(fa) and fa or .4
        end
        FHK.EllesmerePlatePreviewAlphas = alphas
        -- The hovered elite (G-NEW-32A, G32AR-2): Ellesmere's own hover highlight, as it paints the plate under the mouse
        -- (EUI_Nameplates_CastState.lua ShowHoverEffect, 9.5.4): its Highlight box (unset reads on), Hover Color and Opacity,
        -- a flat wash or the chosen Hover Texture. The eye of Attacking You At Full puts the elite on you instead (RV25-6).
        local hoverBox = p and p.hoverGlowHighlight
        if hoverBox == nil then hoverBox = true end
        local hoverWash = hoverOn and not attackEye and hoverBox == true
        local glowStyle = Get(p, 'targetGlowStyle')
        local euiGlow = p and p.targetGlowEllesmereUI
        if euiGlow == nil then euiGlow = glowStyle == 'ellesmereui' or glowStyle == 'vibrant' end
        local o = previewOwner
        if o then FHK.PreviewPaintBegin(o, holder:GetParent()) end
        -- Each sample paints on its own (player report 2026-10-07: an error on the elite plate stopped the
        -- whole header after the target). The last error is kept for /run FHKEllesmereNS.EllesmerePlatePreviewError.
        -- RF-CORE-24: the per-sample closure below took 54 of Lua 5.1's 60 upvalues. This paint's values pass in one
        -- table V and the closure re-declares them as its own locals, so it holds 35 and the body is unchanged.
        local V = {fit = fit, tScale = tScale, colW = colW, barW = barW, barH = barH, centreY = centreY, alphas = alphas, p = p, o = o,
            euiGlow = euiGlow, hoverWash = hoverWash, dark = dark, pal = pal, rc = rc, C = C, range = range, rangeS = rangeS,
            d = d, cs = cs, attackEye = attackEye}
        for i, s in ipairs(samples) do
          local okCell, errCell = pcall(function()
            local fit, tScale, colW, barW, barH, centreY, alphas = V.fit, V.tScale, V.colW, V.barW, V.barH, V.centreY, V.alphas
            local p, o, euiGlow, hoverWash, dark, pal, rc = V.p, V.o, V.euiGlow, V.hoverWash, V.dark, V.pal, V.rc
            local C, range, rangeS, d, cs, attackEye = V.C, V.range, V.rangeS, V.d, V.cs, V.attackEye
            local m = cells[i]
            local scale = fit * (s.target and tScale or 1)
            local cx = colW * (i - .5)
            if m.frame.SetScale then m.frame:SetScale(scale) end
            m.frame:SetSize(barW, barH)
            m.frame:ClearAllPoints(); m.frame:SetPoint('CENTER', holder, 'TOPLEFT', cx / scale, -centreY / scale)
            m.frame:SetAlpha(alphas[i] or 1)
            m.hover:Hide()
            if s.friendly then
                -- Name only, in the same cell: the bar, border and corpse cues go clear (the next corpse paint restores
                -- them); the name at Ellesmere's Friendly Name Size, in its class color, at the frame's alpha above.
                m.bar:SetStatusBarColor(0, 0, 0, 0); m.bg:SetColorTexture(0, 0, 0, 0)
                if m.custom then Call(EUI.ApplyBorderStyle, m.borderHost, 0); m.custom = nil end
                m.edges:Hide(); if m.pp then Call(EUI.PP and EUI.PP.HideBorder, m.bar) end
                m.glow:Hide(); m.highlight:Hide(); m.badge:Hide(); m.rangeText:Hide(); m.loot:Hide(); m.classFrame:Hide()
                Call(FHK.PaintEllesmerePlateGlow, m.lootHost, 'loot', false, nil, nil, 'icon')
                for _, fs in pairs(m.slots) do fs:SetText(''); fs:Hide() end
                local fs = m.slots.textSlotTop
                PlateFont(fs, GetNum(p, 'friendlyNameSize', 6, 40, 15), p)
                fs:ClearAllPoints(); fs:SetPoint('CENTER', m.bar, 'CENTER', 0, 0); fs:SetJustifyH('CENTER')
                local r, g, b = ClassColour(s.class)
                fs:SetText(s.name); fs:SetTextColor(r or 1, g or 1, b or 1, 1); fs:Show()
                if o then FHK.PreviewHit(o, fs, 'plateFriendly') end
                return
            end
            -- Ellesmere's look: texture, fill colour, background, border and the target effects.
            m.bar:SetStatusBarTexture(BarTexture(Get(p, 'healthBarTexture')))
            local fr, fg, fb
            if s.dead then fr, fg, fb = GetRGB(p, 'tapped')
            elseif s.target and p and p.targetColorEnabled == true then fr, fg, fb = GetRGB(p, 'target')
            elseif s.class then fr, fg, fb = ClassColour(s.class) end
            if not fr then fr, fg, fb = GetRGB(p, 'enemyInCombat') end
            m.bar:SetStatusBarColor(fr, fg, fb, 1)
            m.bar:SetValue(s.pct)
            local br, bgg, bb = GetRGB(p, 'bgColor')
            m.bg:SetColorTexture(br, bgg, bb, GetNum(p, 'bgAlpha', 0, 1))
            PaintBorder(m, p, s)
            local glowOn = s.target and euiGlow == true
            if glowOn then
                local gr, gg, gb = GetRGB(p, 'targetGlowColor'); local ga = GetNum(p, 'targetGlowAlpha', 0, 1)
                for _, t in ipairs(m.glow.textures) do t:SetVertexColor(gr, gg, gb, ga) end
                m.glow:Show()
            else m.glow:Hide() end
            if s.target and p and p.targetGlowHighlight == true then
                local hr, hg, hb = GetRGB(p, 'targetHighlightColor')
                m.highlight:SetColorTexture(hr, hg, hb, GetNum(p, 'targetHighlightAlpha', 0, 1)); m.highlight:Show()
            else m.highlight:Hide() end
            if i == 2 and hoverWash then
                local hr, hg, hb = GetRGB(p, 'hoverColor')
                local ha = GetNum(p, 'hoverAlpha', 0, 1)
                local key = Get(p, 'hoverOverlayTexture')
                if type(key) == 'string' and key ~= '' and key ~= 'none' then
                    -- The elite is at full health: the texture's filled part covers the bar. A stripe keeps its density
                    -- (cropped to the bar's share of its 200 px span, as Ellesmere crops it).
                    local stripe = STRIPES[key] == true
                    m.hover:SetTexture(stripe and 'Interface\\AddOns\\EllesmereUINameplates\\Media\\' .. key .. '.png' or BarTexture(key))
                    m.hover:SetTexCoord(0, stripe and math.min(1, barW / 200) or 1, 0, 1)
                    m.hover:SetVertexColor(hr, hg, hb); m.hover:SetAlpha(ha); m.hover:Show()
                else
                    m.highlight:SetColorTexture(hr, hg, hb, ha); m.highlight:Show()
                end
            end
            -- Ellesmere's elite mark, at its slot and size, when Ellesmere would draw it (EliteMarkShown).
            local slot = Get(p, 'classificationSlot')
            if s.rank == 'elite' and EliteMarkShown(p) then
                local sz = GetNum(p, 'rareEliteIconSize', 6, 64)
                m.badge:SetAtlas('nameplates-icon-elite-gold'); m.badge:SetSize(sz, sz); m.badge:ClearAllPoints()
                if slot == 'topright' then m.badge:SetPoint('BOTTOMRIGHT', m.bar, 'TOPRIGHT', 0, 2)
                elseif slot == 'left' then m.badge:SetPoint('RIGHT', m.bar, 'LEFT', -2, 0)
                elseif slot == 'right' then m.badge:SetPoint('LEFT', m.bar, 'RIGHT', 2, 0)
                elseif slot == 'top' then m.badge:SetPoint('BOTTOM', m.bar, 'TOP', 0, 2)
                else m.badge:SetPoint('BOTTOMLEFT', m.bar, 'TOPLEFT', 0, 2) end
                m.badge:Show()
            else m.badge:Hide() end
            -- Our cues, painted from the same settings the live sweep reads.
            local enemy = s.enemy and not s.dead
            local nameRGB = enemy and (dark and pal.close or On('rangeNameColors') and rc) or nil
            s.rarityRGB = s.rank == 'elite' and On('rarityLevelColours') and (C.rarityElite or {1, 215/255, 154/255}) or nil
            local slotted = false
            for _, sl in ipairs(SLOTS) do if RANGE_ELEMENTS[Get(p, sl.key)] then slotted = true end end
            local _, levelFS = PaintSlots(m, p, s, nameRGB, enemy and range or nil)
            -- Range text under the bar (when no Ellesmere text slot holds it) or the loot text on a corpse.
            local rt = m.rangeText
            if enemy and range.visible and not slotted then
                local size = Num(rangeS.textSize) and rangeS.textSize or 10
                PlateFont(rt, size, p)
                local flags = OUTLINES[rangeS.textOutline]
                if flags then local path = rt:GetFont(); if type(path) == 'string' then rt:SetFont(path, size, flags) end end
                Call(FHK.ApplyEllesmereTextShadow, rt, rangeS.textShadow)
                rt:ClearAllPoints(); rt:SetPoint('TOP', m.bar, 'BOTTOM', Num(rangeS.textX) and rangeS.textX or 0, Num(rangeS.textY) and rangeS.textY or -5)
                local c = range.textRGB or rc
                rt:SetText(range.distance); rt:SetTextColor(c[1], c[2], c[3], 1); rt:Show()
            elseif not s.dead then rt:Hide() end
            -- Target glow tint (or the player's chosen Ellesmere glow style) and the range mark.
            local w, h = barW, barH
            local tintChosen = s.target and not dark and On('targetRangeGlow') and FHK.EllesmerePlateGlowChosen and Call(FHK.EllesmerePlateGlowChosen, 'tint') == true
            Call(FHK.PaintEllesmerePlateGlow, m.tintHost, 'tint', tintChosen or false, w, h, 'bar')
            if glowOn and not tintChosen then
                if dark then for _, t in ipairs(m.glow.textures) do t:SetVertexColor(1, 1, 1, .3) end
                elseif On('targetRangeGlow') then for _, t in ipairs(m.glow.textures) do t:SetVertexColor(rc[1], rc[2], rc[3], .7) end end
            end
            local mark = enemy and (dark or not s.target and On('nonTargetRange')) or false
            local fakePlate = {health = m.bar, unit = nil}
            if FHK.SetEllesmereRangeMarkShown and FHK.PaintEllesmereRangeStripe then
                m.overlay._rangeRevision = nil
                Call(FHK.SetEllesmereRangeMarkShown, fakePlate, m.overlay, mark)
                if mark then Call(FHK.PaintEllesmereRangeStripe, fakePlate, m.overlay, rc) end
                -- Its soft glow lives in the world's BACKGROUND strata: keep it in the header's.
                local g = m.overlay.rangeGlow
                if g and g.SetFrameStrata and holder.GetFrameStrata then g:SetFrameStrata(holder:GetFrameStrata()); g:SetFrameLevel(m.frame:GetFrameLevel()) end
            else
                local t = m.overlay.rangeStrip
                t:ClearAllPoints(); t:SetPoint('TOPRIGHT', m.bar, 'TOPRIGHT', 0, 0); t:SetPoint('BOTTOMRIGHT', m.bar, 'BOTTOMRIGHT', 0, 0)
                t:SetWidth(4); t:SetColorTexture(rc[1], rc[2], rc[3], .7); t:SetShown(mark)
            end
            Call(FHK.PaintEllesmerePlateGlow, m.markHost, 'mark', mark and not s.target or false, w, h, 'bar')
            -- Pet edge: the elite is the mob on your pet (2 px outside the bar, or the chosen glow).
            local pet = i == 2 and d.petAggroPlates == true
            if pet then
                local pc = C.aggroPet or C.happy or {.30, .85, .30}
                PlaceSides(m.pet, m.bar, Pixels(2), true); ColourSides(m.pet, pc[1], pc[2], pc[3], 1)
                m.pet:SetFrameLevel(m.bar:GetFrameLevel() + 5); m.pet:Show()
                local glow = Call(FHK.PaintEllesmerePlateGlow, m.pet, 'aggro', true, w, h, 'bar') == true
                for _, t in ipairs(m.pet.sides) do t:SetShown(not glow) end
            else
                if m.pet:IsShown() then Call(FHK.PaintEllesmerePlateGlow, m.pet, 'aggro', false, nil, nil, 'bar') end
                m.pet:Hide()
            end
            -- Class icon (enemy players only), as Class Icons places it.
            if s.class and type(cs) == 'table' and cs.enabled then
                local a = CLASS_ANCHORS[cs.side] or CLASS_ANCHORS.left
                local size = Num(cs.size) and cs.size or 20
                m.classFrame:SetSize(size, size); m.classFrame:ClearAllPoints()
                m.classFrame:SetPoint(a[1], m.bar, a[2], Num(cs.x) and cs.x or 0, Num(cs.y) and cs.y or 0)
                m.classIcon:SetAtlas('classicon-' .. s.class:lower())
                local z = Num(cs.iconZoom) and cs.iconZoom or 0; m.classIcon:SetTexCoord(z, 1 - z, z, 1 - z)
                m.classFrame:SetAlpha(Num(cs.opacity) and cs.opacity or 1)
                if Num(cs.borderSize) and cs.borderSize > 0 and EUI.MakeBorder then
                    m.classBorder = m.classBorder or Call(EUI.MakeBorder, m.classFrame, 0, 0, 0, 1)
                    local bc = cs.borderMode == 'class' and {ClassColour(s.class)} or type(cs.borderColor) == 'table' and cs.borderColor or {0, 0, 0}
                    local f = FHK.EUIField and FHK.EUIField(m.classBorder, '_frame')
                    if f then f:Show(); Call(EUI.ApplyBorderStyle, f, cs.borderSize, bc[1] or 0, bc[2] or 0, bc[3] or 0, 1, cs.borderStyle) end
                elseif FHK.EUIField and FHK.EUIField(m.classBorder, '_frame') then FHK.EUIField(m.classBorder, '_frame'):Hide() end
                m.classFrame:Show()
            else m.classFrame:Hide() end
            -- Corpse: the loot bag (or skinning icon) and its text, ready, as the live cue draws them.
            local lootOn, skinOn = On('lootCues'), On('skinCues')
            if s.dead and (lootOn or skinOn) then
                local L = FHK.EllesmerePlateLootSettings()
                m.loot:SetTexture(lootOn and BAG_ICON or ((FHK.RefinementsMediaRoot or 'Interface\\AddOns\\ForeverRefinements\\media\\') .. 'menu-skinning.png'))
                m.loot:SetSize(L.size, L.size); m.loot:ClearAllPoints(); m.loot:SetPoint('LEFT', m.bar, 'TOPRIGHT', L.x, L.y)
                m.loot:SetVertexColor(1, 1, 1, 1); m.loot:SetAlpha(.9 * L.opacity); m.loot:Show()
                Call(FHK.ApplyEllesmereIconEdge, m.loot)
                Call(FHK.PaintEllesmerePlateGlow, m.lootHost, 'loot', true, L.size, L.size, 'icon')
                local st = FHK.EllesmereTextStyle and FHK.EllesmereTextStyle(L, 'loot', 10) or {size = 10, outline = 'default', color = 'default', rgb = {1, 1, 1}, x = 0, y = 0}
                PrimeShadow(rt, st.outline == 'shadow')
                Font(rt, st.size)
                local flags = st.outline == 'shadow' and '' or TEXT_FLAGS[st.outline]
                if flags then local path = rt:GetFont(); if type(path) == 'string' then rt:SetFont(path, st.size, flags) end end
                rt:ClearAllPoints(); rt:SetPoint('TOP', m.bar, 'BOTTOM', st.x, -5 + st.y)
                rt:SetText((lootOn and 'Loot ' or 'Skin ') .. DOT .. ' ' .. FHK.EllesmereDistanceText('3.0 yd'))
                if st.color == 'custom' then rt:SetTextColor(st.rgb[1], st.rgb[2], st.rgb[3], 1)
                elseif st.color == 'class' then rt:SetTextColor(ClassRGB())
                else rt:SetTextColor(1, 1, 1, 1) end
                rt:Show()
            elseif s.dead then
                m.loot:Hide(); rt:Hide()
                Call(FHK.PaintEllesmerePlateGlow, m.lootHost, 'loot', false, nil, nil, 'icon')
            else m.loot:Hide() end
            if o then
                if s.target then FHK.PreviewHit(o, m.frame, 'plateTarget')
                elseif not s.dead then FHK.PreviewHit(o, m.frame, attackEye and 'plateAttack' or 'plateOther') end
                if pet and m.pet:IsShown() then for k, t in ipairs(m.pet.sides) do FHK.PreviewHit(o, t, 'platePet', k, HIT_ABOVE) end end
                if s.dead and lootOn and m.loot:IsShown() then FHK.PreviewHit(o, m.loot, 'plateLoot', 1, HIT_ABOVE) end
                if m.classFrame:IsShown() then FHK.PreviewHit(o, m.classFrame, 'plateClass') end
                if s.rank == 'elite' and levelFS then FHK.PreviewHit(o, levelFS, 'plateLevel') end
                -- The mark shows on the elite (and, in Dark Mode, on the target too): one pool slot per plate.
                local ov, base = m.overlay, (i - 1) * 4
                if ov.rangeStrip:IsShown() then FHK.PreviewHit(o, ov.rangeStrip, 'plateMark', base + 1, HIT_ABOVE)
                elseif ov.darkStrip and ov.darkStrip:IsShown() then FHK.PreviewHit(o, ov.darkStrip, 'plateMark', base + 1, HIT_ABOVE)
                elseif ov.rangeGlow and ov.rangeGlow:IsShown() then HitSides(o, ov.rangeGlow.textures, 'plateMark', base) end
                if s.target and m.glow:IsShown() then HitSides(o, m.glow.textures, 'plateTint', 0) end
            end
          end)
          if not okCell then FHK.EllesmerePlatePreviewError = ('sample ' .. i .. ': ' .. tostring(errCell)) end
        end
        -- Hostile Player Alert's eye: its plate pulse round the target sample and its screen line on the header
        -- (CoreHostileAlert.lua draws both, in the alert color at Pulse Opacity); each side leads to its master row.
        local hPlate, hScreen = Call(FHK.PaintEllesmereHostileAlertSample, holder, cells[1] and cells[1].bar)
        -- Enemy Abilities' eye: its sample strip beside the target sample (CoreEnemyAbilities.lua draws it in place).
        local ea = Call(FHK.PaintEllesmereEnemyAbilitySample, holder, cells[1] and cells[1].bar)
        if o and type(ea) == 'table' and type(ea.cells) == 'table' then
            for k = 1, Num(ea.count) and ea.count or 0 do
                local c = ea.cells[k]
                if c then FHK.PreviewHit(o, c, k == 1 and 'plateAbilities' or 'plateAbilitiesPos', k, HIT_ABOVE) end
                if k == 1 and c and c.cd and c.cd:IsShown() then FHK.PreviewHit(o, c.cd, 'plateAbilitiesSweep', 1, HIT_ABOVE) end
            end
        end
        -- Danger Mob Alert's eye (G-NEW-39): the same two parts, in its own color, leading to its master row.
        local dPlate, dScreen = Call(FHK.PaintEllesmereDangerAlertSample, holder, cells[1] and cells[1].bar)
        if o then
            if type(hPlate) == 'table' and hPlate.sides then for k, t in ipairs(hPlate.sides) do FHK.PreviewHit(o, t, 'plateHostile', k, HIT_ABOVE) end end
            if type(hScreen) == 'table' and hScreen.sides then for k, t in ipairs(hScreen.sides) do FHK.PreviewHit(o, t, 'plateHostile', 4 + k, HIT_ABOVE) end end
            if type(dPlate) == 'table' and dPlate.sides then for k, t in ipairs(dPlate.sides) do FHK.PreviewHit(o, t, 'plateDanger', k, HIT_ABOVE) end end
            if type(dScreen) == 'table' and dScreen.sides then for k, t in ipairs(dScreen.sides) do FHK.PreviewHit(o, t, 'plateDanger', 4 + k, HIT_ABOVE) end end
            FHK.PreviewPaintEnd(o)
        end
    end
    local function SafePaint() local ok, err = pcall(Paint); if not ok then FHK.EllesmerePlatePreviewError = 'paint: ' .. tostring(err) end; return ok end
    FHK.PaintEllesmerePlatePreview = SafePaint
    function FHK.BuildEllesmerePlatePreview(header, width)
        if type(header) ~= 'table' or not header.CreateTexture then return 0 end
        if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
        lastWidth = Num(width) and width > 0 and width or 600
        lastHeight = 0
        -- One sample at a time: hide the last build on a header Ellesmere may hand us again.
        if holder and holder.Hide then holder:Hide() end
        holder = CreateFrame('Frame', nil, header)
        holder:SetPoint('TOPLEFT', header, 'TOPLEFT', 0, 0)
        cells = {NewCell(holder), NewCell(holder), NewCell(holder)}
        previewOwner = FHK.PreviewOwner and FHK.PreviewOwner('plates', 'samples', PREVIEW_MAP) or nil
        local mine = holder
        local ok = SafePaint()
        if not ok then lastHeight = 100 end
        -- Repaint on every page refresh (our settings and Ellesmere's alike) and when the cached
        -- header is shown again; only the newest header paints.
        local function Repaint() if holder == mine then SafePaint() end end
        if type(EUI.RegisterWidgetRefresh) == 'function' then pcall(EUI.RegisterWidgetRefresh, Repaint) end
        if holder.HookScript then holder:HookScript('OnShow', Repaint) elseif holder.SetScript then holder:SetScript('OnShow', Repaint) end
        return lastHeight
    end
end

-- Hunter page > Aspects & Range header, Range Cues half (player report 2026-10-07: the full
-- three-plate Nameplates preview squeezed into half a header showed one odd plate). The nameplate
-- range readout at four distances, coloured and worded as the range cues paint it. Its own frames
-- (the Nameplates header keeps its own state), one box per header host (L360-01: a rebuild of the same
-- header repaints that box; a new box per build stacked stale text under the new). Returns height, nil, repaint.
-- No titles (G-NEW-32A, N2): each readout names its range itself. Range Text is all this half mocks, so with it off the
-- half hides and returns height 0 (G32AR-4; the side-by-side header closes up). Its cells are made on the first paint
-- with Range Text on. Click-to-scroll (G-NEW-7 5.3): each readout cell leads to Range Text.
local RANGE_CUE_PREVIEW_MAP = {rangeText = {'HUNTER RANGE CUES', 'Range Text'}}
do
local rangeCueBoxes = setmetatable({}, {__mode = 'k'}) -- header host -> {box, cells}
function FHK.BuildEllesmereRangeCuePreview(header, width)
    if type(header) ~= 'table' or not header.CreateTexture then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    width = type(width) == 'number' and width > 0 and width or 300
    local pv = rangeCueBoxes[header]
    if not pv then
        pv = {box = CreateFrame('Frame', nil, header), cells = {}}
        pv.box:SetPoint('TOP', header, 'TOP', 0, -10) -- the top margin the other header parts keep
        rangeCueBoxes[header] = pv
    end
    local box, cells = pv.box, pv.cells
    local readings = {SCENARIOS.melee, SCENARIOS.deadzone, SCENARIOS.inrange, SCENARIOS.far}
    local font = (type(EUI.GetFontPath) == 'function' and EUI.GetFontPath('nameplates')) or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF'
    local owner = FHK.PreviewOwner and FHK.PreviewOwner('rangeCues', 'cells', RANGE_CUE_PREVIEW_MAP)
    local function Paint()
        if owner then FHK.PreviewPaintBegin(owner, header) end
        if not On('nameplateRangeText') then
            box:Hide()
            if owner then FHK.PreviewPaintEnd(owner) end
            return 0
        end
        box:Show() -- a header refresh may have hidden what an earlier build drew
        local n, barH = #readings, 8
        local cw = math.floor(math.min(120, (width - 8) / n))
        -- G-NEW-35 (G35R-2): with Only In Range a reading out of range carries no number, as on the plate.
        local inOnly = On('nameplateRangeTextInRange')
        local hr, hg, hb = PlateHostile()
        for i, r in ipairs(readings) do
            local c = cells[i]
            if not c then
                c = CreateFrame('Frame', nil, box)
                c.back = c:CreateTexture(nil, 'BACKGROUND'); c.fill = c:CreateTexture(nil, 'ARTWORK')
                c.text = c:CreateFontString(nil, 'OVERLAY')
                cells[i] = c
            end
            c:SetSize(cw - 6, barH + 18); c:ClearAllPoints(); c:SetPoint('TOPLEFT', box, 'TOPLEFT', (i - 1) * cw, 0)
            local ok, rc, label = pcall(RangeAppearance, r)
            if not ok or type(rc) ~= 'table' then rc, label = {.62, .66, .70}, r.title end
            c.back:ClearAllPoints(); c.back:SetPoint('TOPLEFT', c, 'TOPLEFT', 0, 0); c.back:SetSize(cw - 6, barH)
            c.back:SetColorTexture(.06, .06, .07, .9)
            c.fill:ClearAllPoints(); c.fill:SetPoint('TOPLEFT', c.back, 'TOPLEFT', 1, -1); c.fill:SetSize(math.max(1, (cw - 8) * .7), barH - 2)
            c.fill:SetColorTexture(hr, hg, hb, 1)
            c.text:SetFont(font, 10, 'OUTLINE'); c.text:ClearAllPoints(); c.text:SetPoint('TOP', c.back, 'BOTTOM', 0, -3)
            local words = (type(label) == 'string' and label ~= '' and label .. ' ' or '') .. FHK.EllesmereDistanceText(r.bracket)
            if inOnly and not (FHK.EllesmereRangeInRange and FHK.EllesmereRangeInRange(r)) then words = '' end
            c.text:SetText(words)
            c.text:SetTextColor(rc[1], rc[2], rc[3], 1)
            if owner then FHK.PreviewHit(owner, c, 'rangeText', i) end
        end
        if owner then FHK.PreviewPaintEnd(owner) end
        box:SetSize(n * cw, barH + 18)
        return barH + 30
    end
    local ok, h = pcall(Paint)
    return ok and h or 0, nil, function() local okR, hR = pcall(Paint); return okR and hR or nil end
end
end

-- Auto Attack Indicators eye (agent N's row in RangeIntegration appears once this exists): both
-- squares light until the eye is turned off or the options panel closes.
function FHK.PreviewEllesmereAttackIndicators(on)
    attackPreview = on == true
    if attackPreview then Wake() end
    if db then FHK.UpdateEllesmereAttackCues(nil, nil, GetTime()); Tick() end
    return attackPreview
end
if type(EUI.RegisterOnHide) == 'function' then
    pcall(EUI.RegisterOnHide, EUI, function() if attackPreview then FHK.PreviewEllesmereAttackIndicators(false) end end)
end
-- Square and label colors (full control standard, matrix H03), saved in the Auto Attack
-- Indicators settings (indicators.attacks: per profile, cleared by Reset Attack Indicators).
-- Unset keeps today's state colors; the swatch shows the color in use.
local ATTACK_COLOUR_DEFAULTS = {
    rangedColour = function() return (FHK.EllesmereSwingFillColors or {}).ranged or palette.shoot end,
    meleeColour = function() return (FHK.EllesmereSwingFillColors or {}).melee or palette.melee end,
    idleColour = function() return (FHK.Colours or {}).quiet or {.25, .26, .29} end,
    labelColour = function() return palette.shoot or {1, 1, 1} end,
}
function FHK.EllesmereAttackColourSwatch(key, tip, off, why)
    local function S() return FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('attacks') or {} end
    return {tooltip = tip, hasAlpha = false, disabled = off, disabledTooltip = why,
        getValue = function()
            local c = AttackColour(S()[key]) or (ATTACK_COLOUR_DEFAULTS[key] and ATTACK_COLOUR_DEFAULTS[key]()) or {1, 1, 1}
            return c[1], c[2], c[3], 1
        end,
        setValue = function(r, g, b)
            if type(r) ~= 'number' or type(g) ~= 'number' or type(b) ~= 'number' then return end
            S()[key] = {r = r, g = g, b = b}
            if FHK.ApplyEllesmereIndicators then FHK.ApplyEllesmereIndicators() end
        end}
end
-- Range indicator text coloring (Ellesmere's "Text Coloring": dropdown in the cog, swatch for
-- Custom) on a row config of agent N's RANGE INDICATOR section. Saved in indicators.range
-- (textColourMode nil = Range State, today's look; textColour).
function FHK.DecorateEllesmereRangeTextColour(cfg)
    if type(cfg) ~= 'table' then return cfg end
    local function S() return FHK.EllesmereIndicatorSettings and FHK.EllesmereIndicatorSettings('range') or {} end
    local function Apply() if FHK.ApplyEllesmereIndicators then FHK.ApplyEllesmereIndicators() end; if db then Tick() end end
    local customOff = function() return (cfg.disabled and cfg.disabled()) or S().textColourMode ~= 'custom' end
    cfg.cog = cfg.cog or {title = 'Range Indicator Text', rows = {}}
    cfg.cog.rows = cfg.cog.rows or {}
    table.insert(cfg.cog.rows, 1, {type = 'dropdown', label = 'Text Coloring',
        values = {range = 'Range State', class = 'Class Color', custom = 'Custom'}, order = {'range', 'class', 'custom'},
        tooltip = 'Range State colors the text by range (today\'s look); Class Color uses your class color; Custom uses the swatch on this row.',
        get = function() local m = S().textColourMode; return (m == 'class' or m == 'custom') and m or 'range' end,
        set = function(v) S().textColourMode = (v == 'class' or v == 'custom') and v or nil; Apply() end})
    cfg.swatches = cfg.swatches or {}
    cfg.swatches[#cfg.swatches + 1] = {tooltip = 'Range Indicator Text Custom Color', hasAlpha = false, disabled = customOff,
        disabledTooltip = 'This option requires Text Coloring set to Custom',
        getValue = function() local c = AttackColour(S().textColour) or {.94, .95, .97}; return c[1], c[2], c[3], 1 end,
        setValue = function(r, g, b)
            if type(r) ~= 'number' or type(g) ~= 'number' or type(b) ~= 'number' then return end
            S().textColour = {r = r, g = g, b = b}; Apply()
        end}
    return cfg
end
