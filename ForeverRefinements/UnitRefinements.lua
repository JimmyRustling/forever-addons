if EUI_CLIENT_BLOCKED then return end
-- Unit frame and nameplate refinements drawn over Ellesmere's frames. Plugin rules
-- (compliance round 2026-10-06): no Ellesmere function is hooked or replaced. Our colours
-- adjust Ellesmere's own after it paints them: post-hooks on its bar colour setters and on its
-- text font strings (audit Batch 2b P5: C16, C42, C43), each installed only once its feature is on
-- and silent while off. Events, timers and Ellesmere internals go through the Bootstrap kit
-- (C25, C30, C31; every module read is NS.EUIModule, every '_' field NS.EUIField). Ellesmere's
-- module tables are only read (frames, profile), never written to, except the data migration
-- of older companion keys out of its profile.
local EUI, FHK = _G.EllesmereUI, _G.FHKEllesmereNS
if not EUI or not FHK then return end
local Field = FHK.EUIField
local function UFNS() return FHK.EUIModule('EllesmereUIUnitFrames') end
local installed
-- Eye previews (coverage matrix base 8): each shows its overlay on the frames you can see for a
-- few seconds (flee, darkLine, petCombat, lootHealth), then the eye turns it off.
local previews = {}
FHK.EllesmereFramePreviews = previews
function FHK.PreviewEllesmereFrameOverlay(kind, on)
    previews[kind] = on and true or nil
    if FHK.SyncEllesmereUnitRefinements then FHK.SyncEllesmereUnitRefinements() end
    -- The Frame Cues header shows it too (G8: the Loot Icon eye shows its target dead).
    if FHK.RepaintEllesmereFramePreview then FHK.RepaintEllesmereFramePreview() end
    return on == true
end
local function PreviewEye(kind, tip, off, why)
    return {tip=tip, duration=4, disabled=off, disabledTooltip=why,
        show=function() FHK.PreviewEllesmereFrameOverlay(kind, true) end,
        hide=function() FHK.PreviewEllesmereFrameOverlay(kind, false) end}
end
-- Look settings validated once per stored table (a profile switch brings a new one).
local LOOKS = {
    lootHealthIcon = {defaults = {size = 0, opacity = 1, x = 0, y = 0},
        limits = {size = {0, 40}, opacity = {.1, 1}, x = {-100, 100}, y = {-100, 100}}},
}
local lookChecked = {}
local function Look(key)
    if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end
    local s = FHKEllesmereDB[key]
    if type(s) ~= 'table' then s = {}; FHKEllesmereDB[key] = s end
    if lookChecked[key] == s then return s end
    local spec = LOOKS[key]
    for k, d in pairs(spec.defaults) do
        local v, lim = s[k], spec.limits[k]
        if type(v) ~= 'number' or v ~= v or (issecretvalue and issecretvalue(v)) then s[k] = d
        else s[k] = math.max(lim[1], math.min(lim[2], v)) end
    end
    local c = s.colour
    if c ~= nil and not (type(c) == 'table' and type(c.r) == 'number' and type(c.g) == 'number' and type(c.b) == 'number') then s.colour = nil end
    lookChecked[key] = s
    return s
end
FHK.EllesmereLootHealthIconSettings = function() return Look('lootHealthIcon') end
local function IsUnitFrame(frame)
    local kind = type(frame)
    return (kind == 'table' or kind == 'userdata') and type(frame.GetFrameLevel) == 'function' and
        type(Field(frame, '_euiUnit') or Field(frame, '_euiBaseUnit')) == 'string'
end
-- The unit a frame shows (oUF's public unit first), and the profile key it uses.
local function FrameUnit(frame) return Field(frame, '_euiUnit') or Field(frame, '_euiBaseUnit') end
local function FrameKey(frame)
    local key = Field(frame, '_euiBaseUnit') or Field(frame, '_euiUnit')
    if type(key) == 'string' and key:match('^boss') then key = 'boss' end
    return type(key) == 'string' and key or nil
end
local C = FHK.Colours or {}
local white, coolWhite, amber, coral = C.text or {.96, .945, .925}, C.resourceText or {.87, .91, .96},
    C.caution or {1, .82, 0}, C.danger or {1, .3, .25}
local orange = C.worry or {1, .5, .25}
-- F3.PERF W3: the default colours the paint paths fall back to, built once (each was a new table per paint). Callers only
-- read them (Token's fallback and the dark fill), never write.
local DEFAULT_RGB = {gold = {1, .82, 0}, sunflower = {.878, .647, .149}, petGreen = {.30, .85, .30}, hostile = {.784, .188, .165},
    damage = {.86, .18, .16}, darkFill = {.11, .114, .13}, loot = {1, 1, 1}}
-- True when the bar fill carries the health warning, so the number can stay
-- white like Blizzard's own frames (one warning at a time). Assigned below,
-- after the dark-mode helpers.
local FillsWarn
-- The unit's resource colour as neon (dark mode power text and line). Assigned
-- below, beside ResourceColor.
local ResourceNeon
local function PublicNumber(v)
    return not (issecretvalue and issecretvalue(v)) and type(v) == 'number'
end
local function Dark() return FHK.EllesmereDarkMode and FHK.EllesmereDarkMode() or false end
-- Publishing rule (suite review SF-8; options review 3 M2 / compliance review 3 M5, 2026-10-06;
-- F1.2): every frame look below starts off for everyone. A value the player saved always wins.
local FRAME_DEFAULTS = {petMoodIcon=false,
    healthTextColors=false, resourceTextColors=false, totOnYou=false, fleeTick=false,
    petCombatIcon=false, lootInHealthText=false, darkHealthLine=false,
    rarityLevelColours=false, nameplateRangeText=false, rangeNameColors=false,
    targetRangeGlow=false, nonTargetRange=false, lootCues=false, skinCues=false}
function FHK.EllesmereFrameSetting(key)
    local v
    if type(FHKEllesmereDB) == 'table' then v = FHKEllesmereDB[key] end
    if v ~= nil then return v end
    return FRAME_DEFAULTS[key]
end
local FrameSetting = FHK.EllesmereFrameSetting
-- An on/off frame setting, off until chosen.
local function On(key) local v = FrameSetting(key); return v ~= false and v ~= nil end
FHK.EllesmereFrameOn = On
local function OwnUnit(unit)
    if (issecretvalue and issecretvalue(unit)) or type(unit)~='string' then return false end
    if unit=='player' or unit=='pet' then return true end
    if UnitIsUnit then
        local player,pet=UnitIsUnit(unit,'player'),UnitIsUnit(unit,'pet')
        return (not (issecretvalue and issecretvalue(player)) and player==true) or
            (not (issecretvalue and issecretvalue(pet)) and pet==true)
    end
    return false
end
-- Neon: a colour at full brightness with at least 60 % saturation, so it glows
-- against the black of dark mode while keeping its hue.
-- Colour helpers write into an output table (review 3 M2: no garbage per sweep or power
-- event). Callers use the result at once; a caller that keeps it passes its own table.
local function Neon(r, g, b, out)
    if not (PublicNumber(r) and PublicNumber(g) and PublicNumber(b)) then return nil end
    out = out or {}
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    if mx - mn < .001 then out[1], out[2], out[3] = 1, 1, 1; return out end
    local s = math.max((mx - mn) / math.max(mx, .001), .6)
    local k = s / (mx - mn)
    out[1], out[2], out[3] = 1 - s + (r - mn) * k, 1 - s + (g - mn) * k, 1 - s + (b - mn) * k
    return out
end
-- Dark mode text at rest: the player's class colour as neon (theme aligned; for
-- a hunter, neon lime, WoW's own healthy green). Warnings take over below 60 %.
-- Rebuilt only when the class colour changes.
local neonClass = {r = nil, g = nil, b = nil}
local function NeonClass()
    local _, class = UnitClass('player')
    if not class or (issecretvalue and issecretvalue(class)) then return white end
    local c = EUI.GetClassColor and EUI.GetClassColor(class) or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return white end
    if neonClass.r ~= c.r or neonClass.g ~= c.g or neonClass.b ~= c.b or not neonClass[1] then
        if not Neon(c.r, c.g, c.b, neonClass) then return white end
        neonClass.r, neonClass.g, neonClass.b = c.r, c.g, c.b
    end
    return neonClass
end
FHK.EllesmereNeon, FHK.EllesmereNeonClass = Neon, NeonClass
-- Text ramp in WoW's own order: rest colour (white, or neon in dark mode), gold
-- at 40 %, orange at 25 %, red at 10 %.
local healthScratch = {}
local function HealthColorAt(pct, top, out)
    top = top or white
    if pct >= .60 then return top end
    if pct <= .10 then return coral end
    local from, to, t
    if pct >= .40 then from, to, t = amber, top, (pct - .40) / .20
    elseif pct >= .25 then from, to, t = orange, amber, (pct - .25) / .15
    else from, to, t = coral, orange, (pct - .10) / .15 end
    t = t * t * (3 - 2 * t)
    out = out or healthScratch
    out[1], out[2], out[3] = from[1] + (to[1] - from[1]) * t,
        from[2] + (to[2] - from[2]) * t, from[3] + (to[3] - from[3]) * t
    return out
end
local function HealthColor(unit, context, key)
    if not OwnUnit(unit) then return end
    if not unit or not UnitExists(unit) then return end
    if context and FillsWarn(context, key, unit) then return white end
    local hp, max = UnitHealth(unit), UnitHealthMax(unit)
    if not PublicNumber(hp) or not PublicNumber(max) or max <= 0 then return end
    -- Off hands text colour back to Ellesmere (audit F16).
    if not On('healthTextColors') then return end
    return HealthColorAt(math.max(0, math.min(1, hp / max)), Dark() and NeonClass() or nil)
end
FHK.EllesmereHealthColor = HealthColor
-- Health text keeps warning when health is restricted (combat): the same colour
-- ramp as a native curve, evaluated C-side by UnitHealthPercent and applied as a
-- vertex tint over white text, so Lua never compares the value.
-- One curve per rest colour (white, or the neon of dark mode), built once each.
local healthTextCurves = {}
local lastCurve = {}
local function HealthTextCurve()
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return end
    local top = Dark() and NeonClass() or white
    -- The key string is built only when the rest colour changed (review 3 M2).
    if lastCurve.curve and lastCurve[1] == top[1] and lastCurve[2] == top[2] and lastCurve[3] == top[3] then return lastCurve.curve end
    local id = string.format('%.3f/%.3f/%.3f', top[1], top[2], top[3])
    lastCurve[1], lastCurve[2], lastCurve[3] = top[1], top[2], top[3]
    lastCurve.curve = healthTextCurves[id]
    if healthTextCurves[id] then return healthTextCurves[id] end
    local curve = C_CurveUtil.CreateColorCurve()
    for i = 0, 40 do
        local c = HealthColorAt(i / 40, top)
        curve:AddPoint(i / 40, CreateColor(c[1], c[2], c[3], 1))
    end
    healthTextCurves[id] = curve; lastCurve.curve = curve
    return curve
end
-- context/key name the bar beside the text ('unitframes', 'nameplates',
-- 'resourcebars' + key). Without one the text always warns.
function FHK.PaintEllesmereHealthText(fs, unit, context, key)
    if not fs or not fs.SetTextColor then return false end
    if FHK.ApplyEllesmereCueText then FHK.ApplyEllesmereCueText(fs,'bar') end
    if not OwnUnit(unit) then
        if fs._fhkTint then fs:SetVertexColor(1,1,1,1);fs._fhkTint=nil end
        -- Nameplates: white reads over our warning fills. Unit frames keep Ellesmere's own
        -- colour (class or custom right text) for every unit that is not yours (review U3).
        -- Only over our dark fill (suite review SF-5): otherwise the plate's Text Slot Color
        -- stays Ellesmere's. Written on change only, never every sweep.
        if context=='nameplates' and Dark() and not (not On('healthTextColors')) then
            local r,g,b
            if fs.GetTextColor then r,g,b=fs:GetTextColor() end
            -- The client stores colours as floats: compare within a small tolerance.
            if not (PublicNumber(r) and PublicNumber(g) and PublicNumber(b)) or math.abs(r-white[1])>.004 or
                math.abs(g-white[2])>.004 or math.abs(b-white[3])>.004 then
                fs:SetTextColor(white[1],white[2],white[3],1)
            end
        end
        return false
    end
    local off = not On('healthTextColors')
    if not off and context and unit and UnitExists(unit) and FillsWarn(context, key, unit) then
        if fs._fhkTint then fs:SetVertexColor(1, 1, 1, 1); fs._fhkTint = nil end
        fs:SetTextColor(white[1], white[2], white[3], 1)
        return true
    end
    local c = not off and HealthColor(unit)
    if c then
        if fs._fhkTint then fs:SetVertexColor(1, 1, 1, 1); fs._fhkTint = nil end
        fs:SetTextColor(c[1], c[2], c[3], 1)
        return true
    end
    if not off and unit and UnitExists(unit) and UnitHealthPercent and fs.SetVertexColor then
        local curve = HealthTextCurve()
        local colour = curve and UnitHealthPercent(unit, true, curve)
        if colour and colour.GetRGB then
            fs:SetTextColor(1, 1, 1, 1); fs:SetVertexColor(colour:GetRGB()); fs._fhkTint = true
            return true
        end
    end
    if fs._fhkTint then fs:SetVertexColor(1, 1, 1, 1); fs._fhkTint = nil end
    return false
end
local function ResourceType(unit)
    local types = FHK.EUIGlobal('_EUI_ResolvedPowerType', 'table')
    local resolved = types and types[unit]
    if unit == 'player' and EUI.GetPlayerPowerOverride then resolved = EUI.GetPlayerPowerOverride() or resolved end
    if PublicNumber(resolved) then return resolved end
    local kind = UnitPowerType(unit)
    return PublicNumber(kind) and kind or nil
end
local barStates = setmetatable({}, {__mode='k'})
-- Fills: deeper versions of the same WoW gold/orange/red, readable under white text.
local fillMid, fillLow, fillCritical = C.healthMid or {.878, .647, .149}, C.healthLow or {.717, .338, .086},
    C.healthCritical or {.695, .137, .097}
local function Blend(a, b, t)
    if t >= 1 then return b[1],b[2],b[3] end
    if t <= 0 then return a[1],a[2],a[3] end
    t = t * t * (3 - 2 * t)
    return a[1]+(b[1]-a[1])*t, a[2]+(b[2]-a[2])*t, a[3]+(b[3]-a[3])*t
end
-- Health warns with colour (base -> yellow -> orange -> red). Resources keep
-- their own colour and only lose brightness as they empty, so warm warning
-- colours always mean health.
local RESOURCE_FLOOR = .45
local VIVID_HOLD = .6
local function Shade(state, p)
    local base=state.vividBase or state.base
    if state.resource then
        local k = RESOURCE_FLOOR + (1 - RESOURCE_FLOOR) * p
        return base[1]*k, base[2]*k, base[3]*k
    end
    local mid,low,critical=state.warningMid or fillMid,state.warningLow or fillLow,state.warningCritical or fillCritical
    -- Coloured holds the class colour while health is not a concern: a long
    -- RGB blend of deep class green toward gold reads olive (player rejected).
    if state.vividBase then
        if p>=VIVID_HOLD then return base[1],base[2],base[3] end
        if p>=.5 then return Blend(mid,base,(p-.5)/(VIVID_HOLD-.5)) end
    end
    if p>=.5 then return Blend(mid,base,(p-.5)/.5)
    elseif p>=.25 then return Blend(low,mid,(p-.25)/.25) end
    return Blend(critical,low,p/.25)
end
local vividWarningStops
-- Pet health is WoW's friendly green, deepened (#2E9E33, hue 123: the friendly
-- reaction hue). 34 deg from hunter lime, 39 deg from the jade shooting fill
-- (the old #2C9F5F sat 16 deg from jade, audit 2026-10-03).
local vividPetBase={46/255,158/255,51/255}
local vividClassBases={}
local function VividBase(state)
    local healthy=OwnUnit(state.unit)
    local on=healthy and FHK.EllesmereVividFillEnabled and FHK.EllesmereVividFillEnabled()
    local base=state.base
    local classIdentity=false
    if on and not state.resource then
        local pet=state.unit=='pet' or UnitIsUnit and UnitIsUnit(state.unit,'pet')
        if not (issecretvalue and issecretvalue(pet)) and pet==true then
            base=vividPetBase
        else
            local _,class=UnitClass('player')
            if not (issecretvalue and issecretvalue(class)) and type(class)=='string' then
                local c=EUI.GetClassColor and EUI.GetClassColor(class)
                if c and not (issecretvalue and issecretvalue(c)) and
                    PublicNumber(c.r) and PublicNumber(c.g) and PublicNumber(c.b) then
                    local cached=state.classBase
                    if not cached or cached[1]~=c.r or cached[2]~=c.g or cached[3]~=c.b then
                        cached={c.r,c.g,c.b};state.classBase=cached
                    end
                    base=cached;classIdentity=true
                else
                    local w=EUI.CLASS_COLOR_MAP and EUI.CLASS_COLOR_MAP[class]
                    if w then
                        local cached=vividClassBases[class]
                        if not cached then cached={w.r,w.g,w.b};vividClassBases[class]=cached end
                        base=cached;classIdentity=true
                    end
                end
            end
        end
    end
    if state.vividOn==on and state.vividHealthy==healthy and state.vividR==base[1] and
        state.vividG==base[2] and state.vividB==base[3] and state.vividClass==classIdentity then return end
    state.vividClass=classIdentity
    state.vividOn,state.vividHealthy=on,healthy
    state.vividR,state.vividG,state.vividB=base[1],base[2],base[3]
    local prior=state.vividBase
    state.vividBase=nil
    state.warningMid,state.warningLow,state.warningCritical=nil,nil,nil
    if on and FHK.EllesmereReadableBarFill then
        -- Your class bar is WoW's class colour as is (player); pet and warning
        -- fills keep the readable cap.
        local r,g,b=base[1],base[2],base[3]
        if not classIdentity then r,g,b=FHK.EllesmereReadableBarFill(base[1],base[2],base[3]) end
        if prior and prior[1]==r and prior[2]==g and prior[3]==b then state.vividBase=prior
        else state.vividBase={r,g,b} end
        if not vividWarningStops then
            vividWarningStops={{FHK.EllesmereReadableBarFill(unpack(fillMid))},
                {FHK.EllesmereReadableBarFill(unpack(fillLow))},{FHK.EllesmereReadableBarFill(unpack(fillCritical))}}
        end
        state.warningMid,state.warningLow,state.warningCritical=unpack(vividWarningStops)
    end
    if state.vividBase~=prior then state.curve=nil end
end
-- Hunter pet happiness (Forever C_PetInfo, 1-3). The pet bar's colour is its one glance home (DESIGN_DECISIONS
-- pet happiness, player 2026-10-15; G-NEW-33): Pet Happiness Bar Color (petHappinessColors == true, opt-in), a
-- thin strip in dark themes. Off, the pet bar shows health like every other bar and our icon square may show it.
local HAPPINESS = {[1]=C.unhappy or {1,.3,.25},[2]=C.content or {1,.82,0},[3]=C.happy or {.30,.85,.30}}
local function Mood()
    if not (C_PetInfo and C_PetInfo.GetPetHappiness) then return end
    local ok, happiness = pcall(C_PetInfo.GetPetHappiness)
    if ok and PublicNumber(happiness) then return HAPPINESS[happiness], happiness end
end
-- Hide When Happy (forum request): happiness shows only when it needs attention.
local function HideHappy() return FHKEllesmereDB and FHKEllesmereDB.petMoodHideHappy == true end
local function ShownMood()
    local colour, happiness = Mood()
    if happiness == 3 and HideHappy() then return end
    return colour
end
local function PetHappinessColor(state)
    if state.resource or state.unit ~= 'pet' then return end
    if not (FHKEllesmereDB and FHKEllesmereDB.petHappinessColors == true) then return end
    return Mood()
end
-- G-NEW-33 (DD:96): the bar colour is on and Ellesmere's pet frame (its public global name) is there to carry it.
-- Our icon square and the Feed Pet Warning (HunterWarnings.lua) stand down for it. A settings read only.
function FHK.EllesmerePetMoodBarHome()
    local db = FHKEllesmereDB
    return type(db) == 'table' and db.petHappinessColors == true and type(rawget(_G, 'EllesmereUIUnitFrames_Pet')) == 'table'
end
local function NativeDark()
    local uf=UFNS()
    return uf and uf.db and uf.db.profile and uf.db.profile.darkTheme
end
-- Resource Bars Dark Mode, one switch per bar (health/primary).
local function ERBDark(key)
    local rb = FHK.EUIModule('EllesmereUIResourceBars')
    local p = rb and rb.ERB and rb.ERB.db and rb.ERB.db.profile
    local section = p and key and p[key]
    return type(section) == 'table' and section.darkTheme == true
end
-- Dark mode owns the bar fill; warnings move to the text (player decision).
-- Unit frames share one switch; Resource Bars have one per bar (health/primary).
local function DarkFor(state)
    if state.context == 'unitframes' then return NativeDark() end
    -- Ellesmere has no dark nameplates; the companion follows the same switch.
    if state.context == 'nameplates' then return Dark() end
    if state.context == 'resourcebars' then return ERBDark(state.key) end
end
-- Bar colors retired (overlap audit 2026-10-06): Ellesmere's Dynamic Health Color and
-- Threshold Coloring color these fills, so the text always keeps the warning.
FillsWarn = function() return false end
-- Dark themes keep the pet fill dark and show happiness as a thin placeable strip.
local MOOD_DEFAULTS={side='top',thickness=2,gap=0,length=100,align='center',opacity=1,always=false}
local moodChecked -- validated once per stored table (review 3 S2)
function FHK.EllesmerePetMoodSettings()
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.petMoodStrip
    if type(s)~='table' then s={}; FHKEllesmereDB.petMoodStrip=s end
    if moodChecked==s and s.side~=nil and s.thickness~=nil and s.opacity~=nil then return s end
    moodChecked=s
    -- The icon now carries happiness in every theme: the "all themes" strip that
    -- an earlier reviewed preset forced on is switched off once (player decision).
    if s.iconCarriesMood==nil then s.always=false; s.iconCarriesMood=true end
    for k,v in pairs(MOOD_DEFAULTS) do if s[k]==nil then s[k]=v end end
    return s
end
local function MoodStripWanted()
    return NativeDark() or FHK.EllesmerePetMoodSettings().always==true
end
local function Pixel(v) return EUI.PP and EUI.PP.FromPixels and EUI.PP.FromPixels(v) or v end
local function PaintMoodStrip(frame, colour)
    local t = frame._fhkMoodStrip
    if not colour then if t then t:Hide() end return end
    local host = frame.Health
    if not host then return end
    if not t then
        local holder = CreateFrame('Frame', nil, frame)
        holder:SetAllPoints(host); holder:SetFrameLevel(frame:GetFrameLevel() + 21); holder:EnableMouse(false)
        t = holder:CreateTexture(nil, 'OVERLAY'); frame._fhkMoodStrip = t
    end
    local s = FHK.EllesmerePetMoodSettings()
    local width = host:GetWidth() or 0
    local key = table.concat({s.side, s.thickness, s.gap, s.length, s.align, math.floor(width + .5)}, ':')
    if t._key ~= key then
        t:ClearAllPoints()
        local size, gap = Pixel(s.thickness), Pixel(s.gap)
        if s.side == 'left' or s.side == 'right' then
            local edge = s.side == 'left' and 'LEFT' or 'RIGHT'
            local dx = s.side == 'left' and -gap or gap
            t:SetPoint('TOP'..edge, host, 'TOP'..edge, dx, 0); t:SetPoint('BOTTOM'..edge, host, 'BOTTOM'..edge, dx, 0)
            t:SetWidth(size)
        else
            local edge = s.side == 'bottom' and 'BOTTOM' or 'TOP'
            local dy = edge == 'TOP' and gap or -gap
            if (s.length or 100) >= 100 then
                t:SetPoint(edge..'LEFT', host, edge..'LEFT', 0, dy); t:SetPoint(edge..'RIGHT', host, edge..'RIGHT', 0, dy)
            else
                local point = edge .. (s.align == 'left' and 'LEFT' or s.align == 'right' and 'RIGHT' or '')
                t:SetPoint(point, host, point, 0, dy); t:SetWidth(width * s.length / 100)
            end
            t:SetHeight(size)
        end
        t._key = key
    end
    t:SetColorTexture(colour[1], colour[2], colour[3], s.opacity or 1)
    t:Show()
end
FHK.PaintEllesmerePetMoodStrip = PaintMoodStrip
-- Ellesmere's pet frame carries Blizzard's stock mood faces; its position, size options and hover tooltip stay
-- native. The paw glyph is retired (player 2026-10-15: "the paw is kinda shitty doesn't align with the rest/wider
-- ellesmere style"; DD:96): a saved petMoodStyle 'paw' now reads as the square.
-- Square happiness (player: the paw and Blizzard's faces looked out of place;
-- "something clean, just a square"): a 12-unit block in the mood colour with a
-- black outline, the same grammar as the range block. Drawn on our own textures
-- inside the native icon's slot, so native refreshes and the tooltip stay.
-- The square fills 60 % of Ellesmere's icon (12 at its default Size 20), so Ellesmere's own Size,
-- Position and X / Y keep placing it (audit A7: the indicator is never moved; only the colour states,
-- Hide When Happy and the strip, which Ellesmere lacks, are ours).
local MOOD_SQUARE = .6
local function PaintMoodSquare(h, tex, mood)
    local sq = h._fhkSquare
    if not mood then
        if sq then sq:Hide(); tex:SetAlpha(1) end
        return
    end
    -- The shared framed block: the racial icons' pixel border (player).
    if not sq then
        if not FHK.CreateEllesmereFramedBlock then return end
        sq = FHK.CreateEllesmereFramedBlock(h); h._fhkSquare = sq
    end
    local w = h.GetWidth and h:GetWidth()
    local size = PublicNumber(w) and w > 0 and math.floor(w * MOOD_SQUARE + .5) or 12
    sq:ClearAllPoints(); sq:SetPoint('CENTER', h, 'CENTER', 0, 0); sq:SetSize(size, size)
    sq.fill:SetVertexColor(mood[1], mood[2], mood[3], 1)
    sq:Show(); tex:SetAlpha(0)
end
local function StylePetMood(h)
    local tex = Field(h, '_tex')
    if type(h) ~= 'table' or not tex then return end
    -- Fade the native icon (a plain hover frame) instead of hiding it, so native
    -- Show/Hide stays in charge; hover is dropped while it is faded.
    local _, happiness = Mood()
    local hidden = happiness == 3 and HideHappy()
    if h._fhkHappyHidden ~= hidden then
        h:SetAlpha(hidden and 0 or 1)
        if h.EnableMouseMotion then h:EnableMouseMotion(not hidden) end
        h._fhkHappyHidden = hidden
    end
    -- G-NEW-33 (DD:96): the square stands down while the bar colour carries happiness; Ellesmere's own icon shows.
    local mood
    if FrameSetting('petMoodIcon') ~= false and not FHK.EllesmerePetMoodBarHome() then mood = Mood() end
    PaintMoodSquare(h, tex, mood)
    if not mood and FHK.ApplyEllesmereIconEdge then FHK.ApplyEllesmereIconEdge(tex) end
end
FHK.StyleEllesmerePetMood = StylePetMood
-- Ellesmere repaints its icon only on a mood change, through its texture's SetAtlas: a post-hook
-- there restyles it at once (no next-frame repaint of ours). Installed while a pet happiness look
-- is on (feature 'petMood'), silent while off.
local function OnMoodAtlas(tex)
    local h = tex.GetParent and tex:GetParent()
    if h then StylePetMood(h) end
end
local function MoodWanted()
    return FrameSetting('petMoodIcon') ~= false or HideHappy() or false
end
local function SyncPetMood(frame)
    local h = Field(frame, '_petHappy')
    if not h then return end
    local tex = Field(h, '_tex')
    if tex then FHK.EUIHook(tex, 'SetAtlas', OnMoodAtlas, 'petMood') end
    StylePetMood(h)
end
-- After a colour toggle is switched off, let Ellesmere repaint its own text colours.
function FHK.RestoreEllesmereNativeText()
    local uf = UFNS()
    if uf and uf.ReloadFrames and not InCombatLockdown() then pcall(uf.ReloadFrames) end
    local np = FHK.EUIModule('EllesmereUINameplates')
    if np and np.RefreshAllSettings then pcall(np.RefreshAllSettings) end
    local rb = FHK.EUIModule('EllesmereUIResourceBars')
    if rb and rb.ERB and rb.ERB.ApplyAll then pcall(rb.ERB.ApplyAll, rb.ERB) end
end
-- Dark mode health line (player request: black bars that still say everything).
-- Dark health bars are a dark shade of black over black, so a 1px line along the
-- top of the remaining health carries the amount at a glance, in the same colour
-- ramp as the number: light, then WoW gold, orange and red. Anchored to the fill
-- texture, so it follows the bar natively, restricted values included.
-- Dark Mode Health Line style (full control standard): thickness in pixels and opacity.
-- The colour is the health / resource ramp itself. Validated once per stored table.
local darkLineChecked
local function DarkLineStyle()
    if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end
    local s = FHKEllesmereDB.darkLine
    if type(s) ~= 'table' then s = {}; FHKEllesmereDB.darkLine = s end
    if darkLineChecked == s then return s end
    s.thickness = PublicNumber(s.thickness) and math.max(1, math.min(6, math.floor(s.thickness + .5))) or 1
    s.opacity = PublicNumber(s.opacity) and math.max(.1, math.min(1, s.opacity)) or 1
    darkLineChecked = s
    return s
end
FHK.EllesmereDarkLineSettings = DarkLineStyle
local function PaintDarkLine(bar, state, dark)
    local line = state.darkLine
    -- Health everywhere dark; power on the unit frames (player request), in its resource colour.
    -- The eye draws it on the unit frame health bars outside dark mode too.
    local wanted = (dark and (not state.resource or state.context == 'unitframes') or
        previews.darkLine and not state.resource and state.context == 'unitframes') and
        not (not On('darkHealthLine'))
    local unit = state.unit
    if not wanted or not unit then
        if line then line:Hide() end
        return
    end
    local gone = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)
    if not UnitExists(unit) or (not (issecretvalue and issecretvalue(gone)) and gone == true) then
        if line then line:Hide() end
        return
    end
    local host = state.texture and bar.GetParent and bar:GetParent() or bar
    local fill = state.texture and bar or bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if not host or not fill or not host.CreateTexture then return end
    if not line then
        line = host:CreateTexture(nil, 'OVERLAY', nil, 7)
        line:SetPoint('TOPLEFT', fill, 'TOPLEFT', 0, 0)
        line:SetPoint('TOPRIGHT', fill, 'TOPRIGHT', 0, 0)
        line:SetColorTexture(1, 1, 1, 1)
        state.darkLine = line
    end
    local style = DarkLineStyle()
    if line._fhkThickness ~= style.thickness then line:SetHeight(Pixel(style.thickness)); line._fhkThickness = style.thickness end
    if line._fhkOpacity ~= style.opacity then line:SetAlpha(style.opacity); line._fhkOpacity = style.opacity end
    if state.resource then
        local c = ResourceNeon(unit) or coolWhite
        line:SetVertexColor(c[1], c[2], c[3], 1); line:Show()
        return
    end
    if not OwnUnit(unit) then line:SetVertexColor(white[1],white[2],white[3],1);line:Show();return end
    local textOff = not On('healthTextColors')
    local c = textOff and white or HealthColor(unit)
    if c then line:SetVertexColor(c[1], c[2], c[3], 1)
    else
        local curve = HealthTextCurve()
        local colour = curve and UnitHealthPercent and UnitHealthPercent(unit, true, curve)
        if colour and colour.GetRGB then line:SetVertexColor(colour:GetRGB()) end
    end
    line:Show()
end
-- The hostile colour as Ellesmere paints it (one helper for the neutral aggro hue and the unit frame mock, G-NEW-32
-- VC-7 / G32R-4): the nameplate profile's Hostile color, or the unit frames' Enemy Colors override, else our token.
-- uf: a unit frame profile already read (the header mock reads the public GetActiveProfileData, never _ModuleNS).
local function HostileRGB(context,uf)
    local c
    if context=='nameplates' then
        local np=_G.EllesmereNameplates_NS
        local p=np and ((np.NP_GetProfile and np.NP_GetProfile()) or (np.db and np.db.profile))
        c=p and p.hostile
    elseif context=='unitframes' then
        local p=uf
        if not p then local m=UFNS();p=m and m.db and m.db.profile end
        c=type(p)=='table' and type(p.enemyColors)=='table' and p.enemyColors.hostile
    end
    c=type(c)=='table' and c or C.reactionHostile or DEFAULT_RGB.hostile
    local r,g,b=c.r or c[1],c.g or c[2],c.b or c[3]
    if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) then return r,g,b end
end
-- A neutral creature turns hostile when it has aggro on the player or pet.
-- Public threat/target signals only; health amount never changes this hue.
local function NeutralAggroColor(state)
    local unit=state.unit
    -- Unit frames only (suite review SF-6): nameplates have Ellesmere's own in-combat
    -- neutral colour, which this would repaint on the same frame.
    if state.context~='unitframes' then return end
    if state.resource or OwnUnit(unit) or type(unit)~='string' or not UnitReaction then return end
    local reaction=UnitReaction(unit,'player')
    if not PublicNumber(reaction) or reaction~=4 then return end
    local tapped=UnitIsTapDenied and UnitIsTapDenied(unit)
    if not (issecretvalue and issecretvalue(tapped)) and tapped then return end
    local status=UnitThreatSituation and UnitThreatSituation('player',unit)
    local aggro=PublicNumber(status) and status>=2
    if not aggro and UnitIsUnit and UnitAffectingCombat then
        local combat=UnitAffectingCombat(unit)
        if not (issecretvalue and issecretvalue(combat)) and combat==true then
            local player=UnitIsUnit(unit..'target','player')
            local pet=UnitIsUnit(unit..'target','pet')
            aggro=(not (issecretvalue and issecretvalue(player)) and player==true) or
                (not (issecretvalue and issecretvalue(pet)) and pet==true)
        end
    end
    if not aggro then return end
    return HostileRGB(state.context)
end
-- Target of target (review C7): while a hostile target attacks you, its bar takes the On You
-- colour (aggroYou, the gold nameplate edge); while it attacks your pet, the On Pet colour
-- (aggroPet, pet green). Fills deepen the bright token for white text; the shipped gold keeps
-- its hand-tuned fill pair (healthMid) until the player picks another. Restricted reads stay native.
local function Token(key, fallback)
    local c = C[key]
    if type(c) == 'table' and PublicNumber(c[1]) and PublicNumber(c[2]) and PublicNumber(c[3]) then return c end
    return fallback
end
local function ReadableFill(c)
    if FHK.EllesmereReadableBarFill then
        local x, y, z = FHK.EllesmereReadableBarFill(c[1], c[2], c[3])
        if x then return x, y, z end
    end
    return c[1], c[2], c[3]
end
local function TargetOfTargetFill()
    local hostile = UnitCanAttack and UnitCanAttack('player', 'target')
    if (issecretvalue and issecretvalue(hostile)) or hostile ~= true then return end
    local you = UnitIsUnit('targettarget', 'player')
    if issecretvalue and issecretvalue(you) then return end
    if you == true then
        local saved = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB.hunterColors
        if type(saved) == 'table' and type(saved.aggroYou) == 'table' then return ReadableFill(Token('aggroYou', DEFAULT_RGB.gold)) end
        return ReadableFill(Token('healthMid', DEFAULT_RGB.sunflower))
    end
    if type(FHKEllesmereDB) == 'table' and FHKEllesmereDB.totOnPet == false then return end
    local pet = UnitIsUnit('targettarget', 'pet')
    if (issecretvalue and issecretvalue(pet)) or pet ~= true then return end
    return ReadableFill(Token('aggroPet', DEFAULT_RGB.petGreen))
end
FHK.EllesmereTargetOfTargetFill = TargetOfTargetFill
-- Ellesmere's own fill options win (suite review SF-1, SF-3): a gradient, Dynamic Health
-- Color, or a Resource Bars threshold or band colouring owns the fill, so ours steps aside
-- and never writes it (a flat write would wipe the gradient Ellesmere caches as applied).
local function UFSettings(bar, state)
    local uf = UFNS()
    local p = uf and uf.db and uf.db.profile
    if type(p) ~= 'table' then return end
    local key = Field(bar, '_euiUnitKey')
    if type(key) ~= 'string' then
        key = state.unit
        if type(key) ~= 'string' or (issecretvalue and issecretvalue(key)) then return end
        if key:find('^boss') then key = 'boss' end
    end
    local s = p[key]
    return type(s) == 'table' and s or nil
end
local function ERBSettings(key)
    local resolve = key == 'health' and FHK.EUIGlobal('_ERB_ResolveHealthCfg', 'function') or key == 'primary' and FHK.EUIGlobal('_ERB_ResolvePowerCfg', 'function')
    local cfg
    if type(resolve) == 'function' then
        local ok, value = pcall(resolve)
        if ok then cfg = value end
    end
    if type(cfg) ~= 'table' then
        local rb = FHK.EUIModule('EllesmereUIResourceBars')
        local p = rb and rb.ERB and rb.ERB.db and rb.ERB.db.profile
        cfg = type(p) == 'table' and key and p[key] or nil
    end
    return type(cfg) == 'table' and cfg or nil
end
local function Bands(cfg, entry)
    local on, bands = entry and entry.multiBandEnabled, entry and entry.bands
    if on == nil then on = cfg.multiBandEnabled end
    if type(bands) ~= 'table' or #bands == 0 then bands = cfg.bands end
    return on == true and type(bands) == 'table' and #bands > 0
end
local function NativeOwnsFill(bar, state)
    local fill = state.texture and bar or (bar.GetStatusBarTexture and bar:GetStatusBarTexture())
    if type(fill) == 'table' and Field(fill, '_lgOn') == true then return true end
    if state.context == 'resourcebars' then
        local cfg = ERBSettings(state.key)
        if not cfg then return false end
        if cfg.gradientEnabled == true then return true end
        local entry
        local spec = FHK.EUIGlobal('_ERB_ResolveThresholdSpecEntry', 'function')
        if spec then
            local ok, value = pcall(spec, cfg)
            if ok and type(value) == 'table' then entry = value end
        elseif cfg.thresholdEnabled == true then return true end -- older suites keep it on the bar
        if entry and entry.thresholdEnabled ~= false then return true end
        return Bands(cfg, entry)
    elseif state.context == 'unitframes' then
        local s = UFSettings(bar, state)
        if not s then return false end
        if state.resource then return s.powerGradientEnabled == true end
        if s.gradientEnabled == true then return true end
        local mode = s.healthColorMode
        return mode ~= nil and mode ~= 'none'
    end
    return false
end
FHK.EllesmereNativeOwnsFill = NativeOwnsFill
local function PaintBar(bar, state)
    if not state.painting then PaintDarkLine(bar, state, DarkFor(state)) end
    if state.painting or not state.base then return end
    if NativeOwnsFill(bar, state) then
        -- Forget what we painted, so a later switch back to a flat fill repaints from Ellesmere's colour.
        state.r, state.g, state.b, state.a = nil, nil, nil, nil
        return
    end
    local r, g, b = unpack(state.base)
    local unit = state.unit
    if not unit or not UnitExists(unit) then return end
    local enabled = OwnUnit(unit) and (not FHKEllesmereDB or FHKEllesmereDB[state.resource and 'resourceBarColors' or 'healthBarColors'] ~= false)
    local nativeDark=DarkFor(state)
    VividBase(state)
    -- Dark mode: unit-frame power and nameplate health become the dark fill too
    -- (Ellesmere darkens neither); the line and the neon text carry the detail.
    if nativeDark and (state.resource and state.context == 'unitframes' or state.context == 'nameplates') then
        local d = FHK.darkFill or DEFAULT_RGB.darkFill
        if state.r == d[1] and state.g == d[2] and state.b == d[3] and state.a == 1 then return end
        state.painting = true
        if state.texture then bar:SetVertexColor(d[1], d[2], d[3], 1) else bar:SetStatusBarColor(d[1], d[2], d[3], 1) end
        state.painting = nil
        state.r, state.g, state.b, state.a = d[1], d[2], d[3], 1
        return
    end
    -- Native Dark Mode owns its flat health and resource fills; warnings stay in the text.
    if nativeDark then enabled=false end
    -- Plates of other units keep Ellesmere's colour (SF-6, SF-11): nothing more to read. The
    -- colour is handed back once, then the plate is Ellesmere's again (state.r nil gates the
    -- colour hook and the sweep off it while dark mode is off; review 3 M3).
    if state.context == 'nameplates' and not enabled then
        if state.r == nil then return end
        state.painting = true
        if state.texture then bar:SetVertexColor(r,g,b,state.base[4]) else bar:SetStatusBarColor(r,g,b,state.base[4]) end
        state.painting = nil
        state.r,state.g,state.b,state.a = nil,nil,nil,nil
        return
    end
    local isDead = UnitIsDead(unit)
    -- Part of Gold Target of Target (Batch 2b, C16): a neutral enemy attacking you or your pet takes
    -- Ellesmere's hostile colour only while that row is on.
    if not nativeDark and On('totOnYou') and not (issecretvalue and issecretvalue(isDead)) and not isDead then
        local x,y,z=NeutralAggroColor(state)
        if x then r,g,b=x,y,z end
    end
    -- Pet happiness is the pet's bar colour, unless the strip shows it (dark themes).
    local mood = not (state.context == 'unitframes' and MoodStripWanted()) and PetHappinessColor(state)
    if mood and not (issecretvalue and issecretvalue(isDead)) and not isDead then
        r, g, b = mood[1], mood[2], mood[3]
        enabled = false
    end
    -- Target of target is you: its bar turns WoW gold, the "act now" colour the
    -- gold plate edge uses (player request). On your pet it is pet green; other
    -- units keep their colour. A restricted identity read stays native. Gold is
    -- act now, so only a hostile target counts; a friend or yourself targeting
    -- you keeps your class colour, which already reads as you (player, after review).
    if not state.resource and unit == 'targettarget' and state.context == 'unitframes' and
        not (not On('totOnYou')) and UnitIsUnit then
        local x, y, z = TargetOfTargetFill()
        if x then r, g, b = x, y, z; enabled = false end
    end
    -- The health-percent ramp is retired (overlap audit 2026-10-06): Ellesmere's Dynamic Health
    -- Color and Threshold Coloring warn on the fill. The theme's identity color (full value) stays.
    if enabled and not (issecretvalue and issecretvalue(isDead)) and not isDead then
        r,g,b = Shade(state, 1)
    end
    local alpha = state.base[4]
    if r == state.r and g == state.g and b == state.b and alpha == state.a then return end
    state.painting = true
    if state.texture then bar:SetVertexColor(r,g,b,alpha) else bar:SetStatusBarColor(r,g,b,alpha) end
    state.painting = nil
    state.r,state.g,state.b,state.a = r,g,b,alpha
end
-- Colour post-hooks (C16): a widget hook on each Ellesmere bar's colour setter re-applies our
-- refinement after Ellesmere paints. Installed the first time a colour refinement is on, then
-- silent (one upvalue read) while none is; turning the last one off hands every fill back.
local colourOn = false
local function RefineBar(bar, unit, resource, texture, context, key)
    if not colourOn then return end
    local getter=texture and 'GetVertexColor' or 'GetStatusBarColor'
    local setter=texture and 'SetVertexColor' or 'SetStatusBarColor'
    if not bar or type(bar[getter]) ~= 'function' then return end
    local state = barStates[bar]
    -- Resource Bars Fill Opacity going back to 100 clears the instance setter, and our hook
    -- with it (suite review SF-2): hook again and start from the colour shown now.
    if state and state.hooked ~= false and state.hooked ~= nil and rawget(bar, setter) ~= state.hooked then
        state.gen = (state.gen or 0) + 1
        state.base, state.curve, state.hooked = nil, nil, nil
        state.r, state.g, state.b, state.a = nil, nil, nil, nil
    end
    if not state or state.hooked == nil then
        if not state then
            state = {unit=unit,resource=resource,texture=texture,context=context,key=key,gen=1}; barStates[bar]=state
        end
        local r,g,b,a = bar[getter](bar)
        if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) then state.base={r,g,b,a} end
        local gen = state.gen
        hooksecurefunc(bar,setter,function(self,r,g,b,a)
            -- Off, or a hook replaced by a newer one (above): silent.
            if not colourOn or state.painting or state.gen ~= gen then return end
            -- A plate we have not painted costs nothing while dark mode is off (review 3 M3).
            if state.context == 'nameplates' and state.r == nil and not Dark() then
                if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) then
                    local old = state.base
                    if old then old[1],old[2],old[3],old[4]=r,g,b,a else state.base={r,g,b,a} end
                end
                return
            end
            -- A pooled plate repaints inside SetUnit: read its new unit, not the last sweep's (review U6).
            if state.plate then state.unit = state.plate.unit end
            -- Preserve each new native class/reaction colour, including recycled plates.
            state.r,state.g,state.b,state.a = nil,nil,nil,nil
            if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) then
                local old=state.base
                if not old or old[1]~=r or old[2]~=g or old[3]~=b then state.curve=nil end
                -- Reused: native colour passes arrive with every health event (no garbage).
                if old then old[1],old[2],old[3],old[4]=r,g,b,a else state.base={r,g,b,a} end
                PaintBar(self,state)
            else state.base=nil end
        end)
        state.hooked = rawget(bar, setter) or false
    elseif state.r == nil then
        -- Not painted by us (the hook slept while colours were off): Ellesmere's colour now is the base.
        local r,g,b,a = bar[getter](bar)
        if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) then
            local old = state.base
            if old then old[1],old[2],old[3],old[4]=r,g,b,a else state.base={r,g,b,a} end
        end
    end
    state.unit,state.resource,state.context,state.key=unit,resource,context,key
    PaintBar(bar,state)
end
FHK.RefineEllesmereBar=RefineBar
FHK.EllesmereBarColoursOn=function() return colourOn end
-- Every colour refinement off: each fill we painted gets Ellesmere's colour back, lines hide.
local function RestoreBars()
    for bar, state in pairs(barStates) do
        if state.darkLine then state.darkLine:Hide() end
        local base = state.base
        if state.r ~= nil and base then
            state.painting = true
            if state.texture then bar:SetVertexColor(base[1],base[2],base[3],base[4]) else bar:SetStatusBarColor(base[1],base[2],base[3],base[4]) end
            state.painting = nil
        end
        state.r, state.g, state.b, state.a = nil, nil, nil, nil
    end
end
-- Own health bars repaint with their value, not on the next sweep (SF-18).
function FHK.RepaintEllesmereOwnBar(bar)
    local state=colourOn and barStates[bar]
    if state and not state.resource and state.context=='unitframes' and (state.unit=='player' or state.unit=='pet') then PaintBar(bar,state) end
end
-- Group bars retain native class/health identity. Deepen public fill colours
-- under labels without dimming the shared class palette used by names/icons.
-- Only the Vivid fill changes them (C17): the hook sleeps while it is off and allocates nothing.
local raidBars=setmetatable({},{__mode='k'})
local raidInstalled,raidDirty
local raidOn=false
local function PaintRaidBar(bar,state)
    if state.painting or not state.base then return end
    local r,g,b,a=unpack(state.base)
    if raidOn and FHK.EllesmereReadableBarFill then
        local x,y,z=FHK.EllesmereReadableBarFill(r,g,b)
        if x then r,g,b=x,y,z end
    end
    if not (issecretvalue and issecretvalue(a)) and state.r==r and state.g==g and state.b==b and state.a==a then return end
    state.painting=true;bar:SetStatusBarColor(r,g,b,a);state.painting=nil
    state.r,state.g,state.b,state.a=r,g,b,a
end
local function SetRaidBase(state,r,g,b,a)
    if not (PublicNumber(r) and PublicNumber(g) and PublicNumber(b)) then state.base=nil;return end
    local base=state.base
    if base then base[1],base[2],base[3],base[4]=r,g,b,a else state.base={r,g,b,a} end
end
local function AttachRaidButton(button)
    local ns=raidInstalled
    if not button or not ns then return end
    local unit=button.GetAttribute and button:GetAttribute('unit')
    if issecretvalue and issecretvalue(unit) then return end
    if type(unit)=='string' and UnitCanAttack then
        local attackable=UnitCanAttack('player',unit)
        if not (issecretvalue and issecretvalue(attackable)) and attackable==true then return end
    end
    local data=ns.GetFFD and ns.GetFFD(button)
    local bar=Field(button,'_health') or (data and data.health)
    if not bar or not bar.GetStatusBarColor or not bar.SetStatusBarColor then return end
    local state=raidBars[bar]
    if not state then
        state={};raidBars[bar]=state
        SetRaidBase(state,bar:GetStatusBarColor())
        hooksecurefunc(bar,'SetStatusBarColor',function(self,r,g,b,a)
            if not raidOn or state.painting then return end
            state.r,state.g,state.b,state.a=nil,nil,nil,nil
            SetRaidBase(state,r,g,b,a)
            PaintRaidBar(self,state)
        end)
    elseif state.stale then SetRaidBase(state,bar:GetStatusBarColor()) end
    state.stale=nil
    PaintRaidBar(bar,state)
end
-- Raid buttons are found by reading Ellesmere's button lists (read only) at login, on roster
-- changes and on settings syncs; no hook on its raid-frame functions (compliance 2026-10-06).
-- Each found bar keeps its widget colour hook above.
local NO_BUTTONS={}
local function InstallRaidFills()
    if not raidOn then return end
    local ns=FHK.EUIModule('EllesmereUIRaidFrames')
    if not ns then return end
    if ns~=raidInstalled then raidInstalled,raidDirty=ns,true end
    if not raidDirty then return end
    raidDirty=false
    local pf=Field(ns,'_PF')
    for _,list in ipairs({Field(ns,'_allButtons') or NO_BUTTONS,Field(ns,'_flatButtons') or NO_BUTTONS,pf and pf.buttons or NO_BUTTONS}) do
        for _,button in pairs(list) do AttachRaidButton(button) end
    end
end
-- Vivid fill turned off: raid fills go back to Ellesmere's colour, and the hooks sleep.
local function SyncRaidFills(on)
    on=on and true or false
    if on==raidOn then return end
    raidOn=on
    if on then raidDirty=true;InstallRaidFills();return end
    for bar,state in pairs(raidBars) do
        local base=state.base
        if base and state.r~=nil then state.painting=true;bar:SetStatusBarColor(base[1],base[2],base[3],base[4]);state.painting=nil end
        state.r,state.g,state.b,state.a=nil,nil,nil,nil
        state.stale=true
    end
end
FHK.EllesmereResourceType=ResourceType
local neonScratch = {}
ResourceNeon = function(unit)
    local kind = ResourceType(unit)
    if kind == nil then return end
    local r, g, b
    if EUI.ResolveUnitPowerColor then r, g, b = EUI.ResolveUnitPowerColor(unit) end
    if not PublicNumber(r) then
        local key = EUI.POWER_ENUM_TO_KEY and EUI.POWER_ENUM_TO_KEY[kind]
        local info = key and EUI.GetPowerColor and EUI.GetPowerColor(key)
        r, g, b = info and info.r, info and info.g, info and info.b
    end
    return Neon(r, g, b, neonScratch)
end
FHK.EllesmereResourceNeon = ResourceNeon
do -- locals scoped: the main chunk is near Lua's 200-local limit
local resourceScratch = {}
-- The palette: the tint (Ellesmere's power colour), the pale end l and the rest colour n.
-- Both the plain path and the curve path below read it, so they draw one ramp.
local pal = {}
local function ResourcePalette(unit, kind)
    local r, g, b
    if EUI.ResolveUnitPowerColor then r, g, b = EUI.ResolveUnitPowerColor(unit) end
    local key = EUI.POWER_ENUM_TO_KEY and EUI.POWER_ENUM_TO_KEY[kind]
    local info = key and EUI.GetPowerColor and EUI.GetPowerColor(key)
    if not PublicNumber(r) then r, g, b = info and info.r, info and info.g, info and info.b end
    local n1, n2, n3 = coolWhite[1], coolWhite[2], coolWhite[3]
    local tinted = PublicNumber(r) and PublicNumber(g) and PublicNumber(b)
    if tinted then n1, n2, n3 = n1 * .88 + r * .12, n2 * .88 + g * .12, n3 * .88 + b * .12 end
    -- Pale at full reserves, richer blue/tint when spent. Never dim below a
    -- readable pastel, and never imply that empty rage is a health warning.
    local l1, l2, l3 = .48, .70, .96
    if kind ~= 0 then
        l1, l2, l3 = .58 + (tinted and r or .5) * .24, .58 + (tinted and g or .5) * .24, .58 + (tinted and b or .5) * .24
    end
    pal[1], pal[2], pal[3], pal[4], pal[5], pal[6] = n1, n2, n3, l1, l2, l3
    return pal
end
local function ResourceAt(p, pct, out)
    local t = math.min(1, pct / .65); t = t * t * (3 - 2 * t)
    out[1], out[2], out[3] = p[4] + (p[1] - p[4]) * t, p[5] + (p[2] - p[5]) * t, p[6] + (p[3] - p[6]) * t
    return out
end
-- Returns the colour, and true when it was computed from a readable value.
local function ResourceColor(unit)
    if not OwnUnit(unit) then return end
    local kind = ResourceType(unit)
    if kind == nil then return coolWhite end
    -- Off hands the colour back to Ellesmere: nothing is read or computed.
    if not On('resourceTextColors') then return end
    -- Dark mode (player request): the number in its resource colour, as neon.
    if Dark() then
        local neon = ResourceNeon(unit)
        if neon then return neon end
    end
    local p = ResourcePalette(unit, kind)
    local out = resourceScratch
    local value, max = UnitPower(unit, kind), UnitPowerMax(unit, kind)
    if not PublicNumber(value) or not PublicNumber(max) or max <= 0 then out[1], out[2], out[3] = p[1], p[2], p[3]; return out end
    return ResourceAt(p, math.max(0, math.min(1, value / max)), out), true
end
FHK.EllesmereResourceColor = function(unit) return (ResourceColor(unit)) end
-- Mana is restricted even out of combat (E3 kit, F4.SR-01): the same ramp as one native colour curve per
-- palette, evaluated C-side by UnitPowerPercent and applied as a vertex tint over white text. Lua never
-- compares the value. Built once per (kind, tint), the health curve's pattern.
local function SetColour(fs, c)
    local r, g, b = fs:GetTextColor()
    if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) and math.abs(r - c[1]) < .002 and
        math.abs(g - c[2]) < .002 and math.abs(b - c[3]) < .002 then return end
    fs:SetTextColor(c[1], c[2], c[3], 1)
end
local resourceCurves, lastRes = {}, {}
local resScratch = {}
local function ResourceTextCurve(unit, kind)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return end
    local p = ResourcePalette(unit, kind)
    if lastRes.curve and lastRes.kind == kind then
        local same = true
        for i = 1, 6 do if lastRes[i] ~= p[i] then same = false; break end end
        if same then return lastRes.curve end
    end
    local id = string.format('%d/%.3f/%.3f/%.3f/%.3f/%.3f/%.3f', kind, p[1], p[2], p[3], p[4], p[5], p[6])
    local curve = resourceCurves[id]
    if not curve then
        curve = C_CurveUtil.CreateColorCurve()
        for i = 0, 40 do
            local c = ResourceAt(p, i / 40, resScratch)
            curve:AddPoint(i / 40, CreateColor(c[1], c[2], c[3], 1))
        end
        resourceCurves[id] = curve
    end
    lastRes.kind, lastRes.curve = kind, curve
    for i = 1, 6 do lastRes[i] = p[i] end
    return curve
end
-- Paints a resource number for an own unit. Returns true when it set a colour.
function FHK.PaintEllesmereResourceText(fs, unit)
    if not fs or not fs.SetTextColor then return false end
    local c, plain = ResourceColor(unit)
    if not c then
        if fs._fhkTint then fs:SetVertexColor(1, 1, 1, 1); fs._fhkTint = nil end
        return false
    end
    if plain or not (fs.SetVertexColor and UnitPowerPercent and UnitExists(unit)) or Dark() then
        if fs._fhkTint then fs:SetVertexColor(1, 1, 1, 1); fs._fhkTint = nil end
        SetColour(fs, c)
        return true
    end
    local kind = ResourceType(unit)
    local curve = kind and ResourceTextCurve(unit, kind)
    local colour = curve and UnitPowerPercent(unit, kind, false, curve)
    if colour and colour.GetRGB then
        fs:SetTextColor(1, 1, 1, 1); fs:SetVertexColor(colour:GetRGB()); fs._fhkTint = true
        return true
    end
    -- No curve route: the flat tint, never a guessed colour.
    if fs._fhkTint then fs:SetVertexColor(1, 1, 1, 1); fs._fhkTint = nil end
    SetColour(fs, c)
    return true
end
end
local function Departed(unit)
    if type(unit)~='string' or not UnitIsDeadOrGhost then return false end
    local gone=UnitIsDeadOrGhost(unit)
    return not (issecretvalue and issecretvalue(gone)) and gone==true
end
-- A dead unit's resource reads like its health, "0% | DEAD" (player), instead of
-- the last value it had.
local function ResourceNumber(unit)
    local kind = ResourceType(unit)
    if kind == nil then return '' end
    if Departed(unit) then return 'DEAD' end
    local value, max = UnitPower(unit, kind), UnitPowerMax(unit, kind)
    local ns = installed or UFNS()
    if not PublicNumber(value) or not PublicNumber(max) then
        -- EUI's native display lane accepts restricted numbers; keep the value
        -- visible even when this client forbids inspecting it for a gradient.
        return ns and ns.TextPieces and ns.TextPieces.curpp(unit) or ''
    end
    if max <= 0 then return '' end
    local abbreviate = ns and ns.AbbreviateNumbers or AbbreviateNumbers
    local config = FHK.EUIGlobal('_EUI_AbbrevDecimalCfg')
    if not abbreviate then return tostring(math.floor(value)) end
    return config and abbreviate(value, config) or abbreviate(value)
end
local function ResourcePercentPlain(unit)
    local kind = ResourceType(unit)
    if kind == nil then return '' end
    if Departed(unit) then return '0' end
    local value, max = UnitPower(unit, kind), UnitPowerMax(unit, kind)
    if not PublicNumber(value) or not PublicNumber(max) then
        local ns = installed or UFNS()
        return ns and ns.TextPieces and ns.TextPieces.perpp(unit) or ''
    end
    if max <= 0 then return '' end
    return string.format('%d', math.floor(math.max(0, math.min(1, value / max)) * 100 + .5))
end
local function Settings(ns, frame)
    local key = FrameKey(frame)
    local p = key and ns.db and ns.db.profile
    return p and p[key]
end
-- Resource text pairs (suite review SC-2). Ellesmere's own Unit Frames profile keeps a
-- native key (Resource # or Resource %), so an export, a player without the companion, or
-- the companion switched off still shows that value. The pair lives in our own profile store
-- (ufTextVariants[unit][slot]) and is drawn on top while the native key is its stand-in.
local TEXT_VARIANTS = {fhk_manaboth='curpp', fhk_manaperfirst='perpp'}
local POWER_VARIANTS = {perppnum='both'}
local TEXT_SLOTS = {'leftText', 'rightText', 'centerText', 'extraText'}
local function VariantStore(write)
    if type(FHKEllesmereDB) ~= 'table' then
        if not write then return end
        FHKEllesmereDB = {}
    end
    local t = FHKEllesmereDB.ufTextVariants
    if type(t) ~= 'table' then
        if not write then return end
        t = {}; FHKEllesmereDB.ufTextVariants = t
    end
    return t
end
-- The variant shown in a slot, or nil when the native key is no longer its stand-in.
local function TextVariant(unitKey, slot, native)
    local t = VariantStore()
    local u = t and unitKey and t[unitKey]
    local v = type(u) == 'table' and u[slot] or nil
    -- Percent First draws "% | #" over whatever Ellesmere's Power Text shows (patch 2 A6):
    -- the player needs no particular Ellesmere format for it to work.
    if slot == 'powerText' then return POWER_VARIANTS[v] and native ~= 'none' and v or nil end
    -- Either pair works over either single resource value (no write to Ellesmere's profile).
    return TEXT_VARIANTS[v] and (native == 'curpp' or native == 'perpp') and v or nil
end
local function SetTextVariant(unitKey, slot, variant)
    local t = VariantStore(variant ~= nil)
    if not t then return end
    local u = t[unitKey]
    if type(u) ~= 'table' then
        if variant == nil then return end
        u = {}; t[unitKey] = u
    end
    u[slot] = variant
    if next(u) == nil then t[unitKey] = nil end
end
-- Moves companion keys an older version wrote into Ellesmere's profile into our store and
-- writes the closest native key back. Plain table writes: safe in combat, no frame work.
local function MigrateTextVariants(ns)
    local p = ns and ns.db and ns.db.profile
    if type(p) ~= 'table' then return 0 end
    local moved = 0
    for unitKey, s in pairs(p) do
        if type(s) == 'table' and type(unitKey) == 'string' then
            for _, slot in ipairs(TEXT_SLOTS) do
                local field = slot .. 'Content'
                local native = TEXT_VARIANTS[s[field]]
                if native then SetTextVariant(unitKey, slot, s[field]); s[field] = native; moved = moved + 1 end
            end
            local power = POWER_VARIANTS[s.powerTextFormat]
            if power then SetTextVariant(unitKey, 'powerText', s.powerTextFormat); s.powerTextFormat = power; moved = moved + 1 end
        end
    end
    return moved
end
FHK.MigrateEllesmereTextVariants = function() return MigrateTextVariants(UFNS()) end
FHK.EllesmereTextVariant = TextVariant
FHK.SetEllesmereTextVariant = SetTextVariant
-- Percent First and Both Values (SC-2; reworked for C42, audit Batch 2b P5): Ellesmere's own font
-- string is rewritten right after Ellesmere paints it (the text post-hook below), so its font,
-- colour, position and visibility stay Ellesmere's. Nothing is drawn over a faded Ellesmere text
-- any more: that overlay drew nothing on screen (the blank power text, player report 2026-10-07).
-- Turning an option off asks Ellesmere to paint the text again.
local SLOT_FIELDS = {leftText='LeftText', rightText='RightText', centerText='CenterText', extraText='ExtraText'}
local PERCENT_FIRST = {[true]='%s%% | %s', [false]='%s | %s'}
local activeVariant = setmetatable({}, {__mode='k'})   -- Ellesmere font string -> variant key
local frameVariants = setmetatable({}, {__mode='k'})   -- frame -> {fs, kind, fs, kind, ...; n, sign}
local rewriting -- our own write into Ellesmere's text: the post-hook stays out of it
-- The values go to SetFormattedText as they are (a restricted value is never formatted in Lua).
local function PaintVariantText(fs, kind, unit, sign)
    local pct, value = ResourcePercentPlain(unit), ResourceNumber(unit)
    rewriting = true
    if kind == 'perppnum' then fs:SetFormattedText(PERCENT_FIRST[sign], pct, value)
    elseif not (issecretvalue and issecretvalue(pct)) and pct == '' then fs:SetText('')
    elseif kind == 'fhk_manaperfirst' then fs:SetFormattedText('%s%% | %s', pct, value)
    else fs:SetFormattedText('%s | %s%%', value, pct) end
    rewriting = nil
end
-- Percent First text style (overlap audit G9, 2026-10-07): none of our own. It is Ellesmere's Power
-- Text in another order, so Ellesmere's POWER BAR rows set its size, color and position. The values
-- an earlier version saved stay readable here (no data loss).
function FHK.EllesmerePercentFirstTextSettings()
    if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end
    local s = FHKEllesmereDB.percentFirstText
    if type(s) ~= 'table' then s = {}; FHKEllesmereDB.percentFirstText = s end
    return s
end
-- Which Ellesmere texts of this frame carry a variant now. Returns true when one was dropped
-- (Ellesmere then paints its own text again).
local function SyncVariants(frame, ns)
    local s = Settings(ns, frame)
    local key = FrameKey(frame)
    local list = frameVariants[frame]
    if not list then list = {}; frameVariants[frame] = list end
    local n, dropped = 0, false
    local power = Field(frame.Power, '_ppFS')
    if power then
        local kind = s and s.powerPercentText and s.powerPercentText ~= 'none' and
            TextVariant(key, 'powerText', s.powerTextFormat) or nil
        if activeVariant[power] and not kind then dropped = true end
        activeVariant[power] = kind
        if kind then list[n + 1], list[n + 2] = power, kind; n = n + 2 end
        list.sign = not (s and s.powerShowPercent == false)
    end
    for slot, field in pairs(SLOT_FIELDS) do
        local fs = frame[field]
        if fs and fs.SetFormattedText then
            local kind = s and TextVariant(key, slot, s[slot .. 'Content']) or nil
            if activeVariant[fs] and not kind then dropped = true end
            activeVariant[fs] = kind
            if kind then list[n + 1], list[n + 2] = fs, kind; n = n + 2 end
        end
    end
    for i = n + 1, (list.n or 0) do list[i] = nil end
    list.n = n
    return dropped
end
local function PaintVariants(frame, unit)
    local list = frameVariants[frame]
    if not list or (list.n or 0) == 0 or type(unit) ~= 'string' then return end
    for i = 1, list.n, 2 do PaintVariantText(list[i], list[i + 1], unit, list.sign) end
end
-- /run FHKEllesmereNS.ExplainEllesmerePowerText(): what the Percent First and pair texts are doing.
function FHK.ExplainEllesmerePowerText()
    local any = false
    for frame, list in pairs(frameVariants) do
        for i = 1, (list.n or 0), 2 do
            local fs, kind = list[i], list[i + 1]
            any = true
            local okT, text = pcall(function() return tostring(fs:GetText() or '') end)
            print(('FHK power text %s: %s on the Ellesmere text (post-hook %s), shown %s, alpha %s, says "%s"'):format(
                tostring(FrameUnit(frame)), tostring(kind), tostring(FHK.EUIHooked(fs, 'SetFormattedText', 'ufText')),
                tostring(fs:IsShown()), tostring(fs:GetAlpha()), okT and text or '(restricted)'))
        end
    end
    if not any then print('FHK power text: no Percent First or pair text is active.') end
end
-- What is on, set by Recompute (the event block below) from the settings.
local live = {health=false, resource=false, text=false, sweep=false, any=false}
local separators=setmetatable({},{__mode='k'})
local function PaintBarSeparator(frame)
    if not frame then return end
    local power=frame and frame.Power
    local line=separators[frame]
    if line and line._fhkPower~=power then line:Hide();line=nil;separators[frame]=nil end
    local stock=(installed and installed.UF_Blizz and installed.UF_Blizz()) or Field(frame,'_blizzGeom')
    local on=frame.Health and power and not stock and FHK.EllesmereVividThemeEnabled and
        FHK.EllesmereVividThemeEnabled() and not (FHKEllesmereDB and FHKEllesmereDB.pixelBarSeparators==false)
    if not line and on and power.CreateTexture and not InCombatLockdown() then
        line=power:CreateTexture(nil,'OVERLAY',nil,7);separators[frame]=line
        line._fhkPower=power
        line:SetColorTexture(0,0,0,1)
        line:SetPoint('TOPLEFT',power,'TOPLEFT',0,0);line:SetPoint('TOPRIGHT',power,'TOPRIGHT',0,0)
    end
    if line then
        local scale=power:GetEffectiveScale()
        if PublicNumber(scale) and scale>0 then
            local px=(EUI.PP and EUI.PP.perfect or 1)/scale
            if line._fhkHeight~=px then line:SetHeight(px);line._fhkHeight=px end
        end
        line:SetShown(on)
    end
    return line
end
FHK.PaintEllesmereBarSeparator=PaintBarSeparator
-- A dead or ghost unit has no usable resource. The health row already says
-- DEAD, so the power fill and power-only text go empty instead of showing the
-- mana the unit died with. Alpha only: values and native painting are untouched.
-- Most beasts have no resource at all; their row read "0 | 0%" (player report).
-- A public zero maximum hides it. In combat the maximum is restricted (secret),
-- so the reading taken for the same unit before combat is kept; any unit change
-- forgets it, and a unit never read publicly keeps its row.
local powerless={}
local function Powerless(unit)
    if type(unit)~='string' or not UnitPowerMax or not UnitExists(unit) then return false end
    local max=UnitPowerMax(unit)
    if PublicNumber(max) then powerless[unit]=max<=0;return max<=0 end
    return powerless[unit]==true
end
-- The power value text and any zone that shows only power: Ellesmere's own font strings.
local NO_ZONES, NO_PIECES = {}, {}
-- What a zone shows, by Ellesmere's own text pieces (its module's TextPieces; P.healthshort since 9.5.4@3a3b059f, EUI_UnitFrames_Text.lua:388, :835, :955).
local function ZoneKind(z, P)
    local resource, health = false, false
    if P then
        for _, piece in ipairs(z.pieces or NO_PIECES) do
            if piece == P.perpp or piece == P.curpp then resource = true end
            if piece == P.perhp or piece == P.curhpshort or piece == P.perhpnosign or piece == P.healthshort then health = true end
        end
    end
    return resource, health
end
-- One reused list (review 3 M2): callers walk it at once.
local powerTextList={}
local function PowerTexts(frame)
    local list,n=powerTextList,0
    for i=#list,1,-1 do list[i]=nil end
    local power=Field(frame.Power,'_ppFS')
    if power then n=n+1;list[n]=power end
    local P=installed and installed.TextPieces
    for _,z in ipairs(Field(frame,'_euiTextZones') or NO_ZONES) do
        local resource,health=ZoneKind(z,P)
        if resource and not health and z.fs~=list[1] then n=n+1;list[n]=z.fs end
    end
    return list
end
-- An NPC first targeted mid-fight has a restricted maximum and no earlier
-- reading. A native curve over its power percent tints the text clear at 0 %
-- and leaves it untouched above, so "0 | 0%" disappears for a resourceless enemy
-- without Lua ever reading the value. A vertex tint multiplies over Ellesmere's
-- own text colour. Players keep their rows (a warrior can sit at 0 rage).
local emptyCurve
local function EmptyPowerCurve()
    if emptyCurve or not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return emptyCurve end
    emptyCurve=C_CurveUtil.CreateColorCurve()
    emptyCurve:AddPoint(0,CreateColor(1,1,1,0))
    emptyCurve:AddPoint(.005,CreateColor(1,1,1,1))
    emptyCurve:AddPoint(1,CreateColor(1,1,1,1))
    return emptyCurve
end
local function PaintEmptyPower(frame,unit)
    local colour
    if type(unit)=='string' and UnitPowerPercent and UnitExists(unit) and not OwnUnit(unit) then
        local player=UnitIsPlayer and UnitIsPlayer(unit)
        local max=UnitPowerMax(unit)
        if not (issecretvalue and issecretvalue(player)) and not player and
            not PublicNumber(max) and not powerless[unit] then
            local curve=EmptyPowerCurve()
            local c=curve and UnitPowerPercent(unit,ResourceType(unit),false,curve)
            if c and c.GetRGBA then colour=c end
        end
    end
    for _,fs in ipairs(PowerTexts(frame)) do
        if colour then fs:SetVertexColor(colour:GetRGBA());fs._fhkEmpty=true
        elseif fs._fhkEmpty then fs:SetVertexColor(1,1,1,1);fs._fhkEmpty=nil end
    end
end
-- Everything of ours off: the power fill and texts get Ellesmere's own opacity and colour back.
local function ReleasePowerDeath(frame,power)
    if frame._fhkFillAlpha~=nil then
        local fill=power.GetStatusBarTexture and power:GetStatusBarTexture()
        if fill then fill:SetAlpha(frame._fhkFillAlpha) end
        frame._fhkFillAlpha=nil
    end
    if frame._fhkPowerFaded then for fs in pairs(frame._fhkPowerFaded) do fs:SetAlpha(1) end;frame._fhkPowerFaded=nil end
    for _,fs in ipairs(PowerTexts(frame)) do if fs._fhkEmpty then fs:SetVertexColor(1,1,1,1);fs._fhkEmpty=nil end end
    frame._fhkPowerAlpha,frame._fhkPowerGone=nil,nil
end
local function PaintPowerDeath(frame,unit)
    local power=frame.Power
    if not power then return end
    if not live.any then ReleasePowerDeath(frame,power);return end
    PaintEmptyPower(frame,unit)
    local gone,none=Departed(unit),Powerless(unit)
    local alpha=(gone or none) and 0 or 1   -- the fill empties on death
    local textAlpha=none and 0 or 1          -- the text stays: "0% | DEAD"
    local fill=power.GetStatusBarTexture and power:GetStatusBarTexture()
    local text,zones=Field(power,'_ppFS'),Field(frame,'_euiTextZones')
    if frame._fhkPowerAlpha==alpha and frame._fhkPowerTextAlpha==textAlpha and frame._fhkPowerObject==power and frame._fhkPowerFill==fill and
        frame._fhkPowerText==text and frame._fhkPowerZones==zones then return end
    local changed=frame._fhkPowerGone~=gone
    frame._fhkPowerAlpha,frame._fhkPowerObject,frame._fhkPowerFill=alpha,power,fill
    frame._fhkPowerTextAlpha,frame._fhkPowerGone=textAlpha,gone
    frame._fhkPowerText,frame._fhkPowerZones=text,zones
    if fill then
        -- Ellesmere stores Power Bar Opacity in this alpha (review U2): fade from it, return to it.
        if alpha==0 then
            if frame._fhkFillAlpha==nil then local a=fill.GetAlpha and fill:GetAlpha();frame._fhkFillAlpha=type(a)=='number' and a>0 and a or 1 end
            fill:SetAlpha(0)
        elseif frame._fhkFillAlpha~=nil then
            fill:SetAlpha(frame._fhkFillAlpha);frame._fhkFillAlpha=nil
        end
    end
    -- Restore everything faded last time, even a zone since changed to other content.
    local faded=frame._fhkPowerFaded or {}
    for fs in pairs(faded) do fs:SetAlpha(1); faded[fs]=nil end
    frame._fhkPowerFaded=faded
    -- Death and release do not always fire a power event: repaint our texts now ("0% | DEAD").
    if changed then PaintVariants(frame,unit) end
    if textAlpha==1 then return end
    for _,fs in ipairs(PowerTexts(frame)) do faded[fs]=true end
    for fs in pairs(faded) do fs:SetAlpha(0) end
end
FHK.PaintEllesmerePowerDeath=PaintPowerDeath
-- Text refinements (C42, audit Batch 2b P5): Health Text Colors, Resource Text Colors and the
-- Percent First / pair texts adjust Ellesmere's own text right after Ellesmere's painter writes it,
-- through a post-hook on that font string's SetFormattedText (feature 'ufText'). Ellesmere's painter
-- already runs on every health and power change of the frame, so we add no events: the old pair of
-- power event frames and the overlay font strings are gone. Silent while every text option is off.
local unitFrames = {}                                   -- unit -> unit frame (sweep built)
local resourceTexts = setmetatable({}, {__mode='k'})    -- frame -> Ellesmere resource-only texts
local textFrame = setmetatable({}, {__mode='k'})        -- Ellesmere font string -> its unit frame
local textRole = setmetatable({}, {__mode='k'})         -- Ellesmere font string -> 'health' (a health zone) or 'resource' (only a resource)
local function OnText(fs)
    if rewriting then return end
    local frame = textFrame[fs]
    local unit = frame and FrameUnit(frame)
    if type(unit) ~= 'string' then return end
    local role = textRole[fs]
    if role == 'health' then
        if live.health then FHK.PaintEllesmereHealthText(fs, unit, 'unitframes') end
        return
    end
    local kind = activeVariant[fs]
    if kind then
        local list = frameVariants[frame]
        PaintVariantText(fs, kind, unit, list and list.sign)
    end
    if live.resource and role == 'resource' then
        FHK.PaintEllesmereResourceText(fs, unit)
    end
end
-- Resource text colour and our texts, painted now (a settings sync; the hook keeps them after).
local function PaintPowerFeedback(frame, unit)
    local list = resourceTexts[frame]
    if list and list.n > 0 then
        for i = 1, list.n do FHK.PaintEllesmereResourceText(list[i], unit) end
    end
    PaintVariants(frame, unit)
end
FHK.PaintEllesmerePowerFeedback = PaintPowerFeedback
-- Which of this frame's Ellesmere texts we adjust, and their post-hooks (installed once each
-- while the text feature is on; EUIHook never installs a second).
local function CollectResourceTexts(frame)
    local list = resourceTexts[frame]
    if not list then list = {n = 0}; resourceTexts[frame] = list end
    local n = 0
    local P = installed and installed.TextPieces
    local hook = FHK.EUIFeatureOn('ufText')
    local power = Field(frame.Power, '_ppFS')
    if power then
        n = n + 1; list[n] = power; textFrame[power], textRole[power] = frame, 'resource'
        if hook then FHK.EUIHook(power, 'SetFormattedText', OnText, 'ufText') end
    end
    for _, z in ipairs(Field(frame, '_euiTextZones') or NO_ZONES) do
        local fs = z.fs
        if fs then
            local resource, health = ZoneKind(z, P)
            textFrame[fs], textRole[fs] = frame, health and 'health' or (resource and 'resource') or nil
            if resource and not health and fs ~= power then n = n + 1; list[n] = fs end
            if hook and (resource or health or activeVariant[fs]) then FHK.EUIHook(fs, 'SetFormattedText', OnText, 'ufText') end
        end
    end
    -- A pair on a slot that is not a zone any more still needs its hook.
    local variants = hook and frameVariants[frame]
    if variants then
        for i = 1, (variants.n or 0), 2 do
            local fs = variants[i]
            textFrame[fs] = frame
            FHK.EUIHook(fs, 'SetFormattedText', OnText, 'ufText')
        end
    end
    for i = n + 1, list.n do list[i] = nil end
    list.n = n
    return list
end
local function InstallText()
    local ns = UFNS()
    if installed or not ns or not ns.db or not ns.db.profile then return end
    installed = ns
    -- Keys an older version wrote into Ellesmere's profile move into our store (SC-2).
    MigrateTextVariants(ns)
end
-- NPCs that flee do so near 20 % health: a tick on the target bar marks the point
-- to have Concussive Shot ready (audit P3). Restricted reads draw nothing.
-- Creature type alone misses fleers (player screenshot: a Ghostpaw Runner, a
-- beast, ran at 14 %), so besides humanoids the mark learns: a mob whose
-- "attempts to run away in fear" emote has been seen keeps it by name, per character.
local function FleeLearned(write)
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local t=rawget(FHKEllesmereDB,'fleeLearned')
    if write and type(t)~='table' then t={};rawset(FHKEllesmereDB,'fleeLearned',t) end
    return type(t)=='table' and t or nil
end
local function LearnFlee(text,name)
    if type(text)~='string' or (issecretvalue and issecretvalue(text)) or not text:lower():find('run away in fear',1,true) then return end
    if type(name)~='string' or (issecretvalue and issecretvalue(name)) or name=='' then name=text:match('^(.-) attempts to run away') end
    if type(name)=='string' and name~='' and not name:find('%%') then FleeLearned(true)[name]=true end
end
FHK.LearnEllesmereFlee=LearnFlee
local function Yes(v) return not (issecretvalue and issecretvalue(v)) and v==true end
local function FleeingKind(unit)
    local kind=UnitCreatureType and UnitCreatureType(unit)
    local flees=not (issecretvalue and issecretvalue(kind)) and kind=='Humanoid'
    if not flees then
        local learned,name=FleeLearned(),UnitName and UnitName(unit)
        flees=learned and type(name)=='string' and not (issecretvalue and issecretvalue(name)) and learned[name]==true
    end
    if not flees then return false end
    local player=UnitIsPlayer(unit)
    return not (issecretvalue and issecretvalue(player)) and player==false and Yes(UnitCanAttack('player',unit))
end
local function PaintFleeTick(frame,unit)
    local bar=frame.Health
    if not bar then return end
    local tick=bar._fhkFleeTick
    local width=bar.GetWidth and bar:GetWidth()
    -- The eye shows the mark on the player and target frames whatever the target is.
    local want=not (not On('fleeTick')) and PublicNumber(width) and width>0 and
        (unit=='target' and FleeingKind(unit) or previews.flee and (unit=='target' or unit=='player'))
    local low=bar._fhkFleeTickLow
    if not want then if tick then tick:Hide();low:Hide();tick.edge:Hide();low.edge:Hide() end return end
    -- Two short notches on the top and bottom edges, like a ruler mark (player:
    -- a full-height line ran through the centre-facing health text). Solid white
    -- with a black pixel edge each side (player: "needs to be clearer"), so it
    -- reads on red, gold and class-colour fills alike.
    if not tick then
        local function Notch()
            local t=bar:CreateTexture(nil,'OVERLAY',nil,7)
            t.edge=bar:CreateTexture(nil,'OVERLAY',nil,6);t.edge:SetColorTexture(0,0,0,1)
            return t
        end
        tick=Notch();bar._fhkFleeTick=tick
        low=Notch();bar._fhkFleeTickLow=low
    end
    -- Style (full control standard, 2026-10-06): mark width and outline in pixels, notch
    -- height, the health % it marks, colours and opacity. Defaults equal the shipped look:
    -- a 3 px white core inside a 5 px black outline, 30 % of the bar height, at 20 %.
    local S=FHK.EllesmereFleeMarkSettings()
    local px=(EUI.PP and EUI.PP.perfect or 1)/bar:GetEffectiveScale()
    local x=width*S.at/100
    local height=bar.GetHeight and bar:GetHeight()
    local notch=PublicNumber(height) and height>0 and math.max(4*px,height*S.height/100) or 5*px
    local reverse=bar.GetReverseFill and bar:GetReverseFill()
    local side,dx=reverse and 'RIGHT' or 'LEFT',reverse and -x or x
    tick:ClearAllPoints();tick:SetPoint('TOP'..side,bar,'TOP'..side,dx,0)
    low:ClearAllPoints();low:SetPoint('BOTTOM'..side,bar,'BOTTOM'..side,dx,0)
    local c,e=S.colour,S.edge
    for i=1,2 do
        local t=i==1 and tick or low
        t:SetSize(S.width*px,notch);t:SetColorTexture(c.r,c.g,c.b,S.opacity);t:Show()
        t.edge:ClearAllPoints();t.edge:SetPoint('CENTER',t,'CENTER',0,0)
        t.edge:SetSize((S.width+2*S.outline)*px,notch);t.edge:SetColorTexture(e.r,e.g,e.b,S.opacity)
        t.edge:SetShown(S.outline>0)
    end
end
-- Flee Mark style, validated once per stored table (review 3 S2).
local FLEE_DEFAULTS={width=3,outline=1,height=30,at=20,opacity=1}
local FLEE_LIMITS={width={1,8},outline={0,4},height={10,100},at={5,50},opacity={.1,1}}
local fleeChecked
function FHK.EllesmereFleeMarkSettings()
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.fleeMark
    if type(s)~='table' then s={};FHKEllesmereDB.fleeMark=s end
    if fleeChecked==s then return s end
    for k,v in pairs(FLEE_DEFAULTS) do
        local lim=FLEE_LIMITS[k]
        if not PublicNumber(s[k]) or s[k]~=s[k] then s[k]=v else s[k]=math.max(lim[1],math.min(lim[2],s[k])) end
    end
    for _,k in ipairs({'colour','edge'}) do
        local c=s[k]
        if not (type(c)=='table' and PublicNumber(c.r) and PublicNumber(c.g) and PublicNumber(c.b)) then
            s[k]=k=='colour' and {r=1,g=1,b=1} or {r=0,g=0,b=0}
        end
    end
    fleeChecked=s
    return s
end
-- The Flee Mark row (Unit Frames > COLOR AND TEXT REFINEMENTS): toggle with its two colours
-- as swatches, the style in the cog, the position (health %) in the move tool. Returns its look
-- reset for the section's one Reset (RU-B12-01).
function FHK.AddEllesmereFleeMarkRow(Row)
    local function Sync() if FHK.SyncEllesmereUnitRefinements then FHK.SyncEllesmereUnitRefinements() end end
    local off=function() return not On('fleeTick') end
    local function Swatch(key,tip)
        return {tooltip=tip,hasAlpha=false,disabled=off,disabledTooltip='Flee Mark',
            getValue=function() local c=FHK.EllesmereFleeMarkSettings()[key];return c.r,c.g,c.b,1 end,
            setValue=function(r,g,b) if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) then FHK.EllesmereFleeMarkSettings()[key]={r=r,g=g,b=b};Sync() end end}
    end
    local function Slider(label,key,min,max,step,tip,scale)
        scale=scale or 1
        return {type='slider',label=label,min=min,max=max,step=step,tooltip=tip,
            get=function() return math.floor(FHK.EllesmereFleeMarkSettings()[key]*scale+.5) end,
            set=function(v) if PublicNumber(v) then FHK.EllesmereFleeMarkSettings()[key]=v/scale;fleeChecked=nil;Sync() end end}
    end
    local toggle={type='toggle',text='Flee Mark',
        tooltip='Two short notches on the target health bar where an enemy NPC may run away: every humanoid, plus any creature you have seen run away in fear.',
        getValue=function() return On('fleeTick') end,
        setValue=function(v) if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end;FHKEllesmereDB.fleeTick=v==true;Sync() end,
        swatches={Swatch('colour','Flee Mark Color'),Swatch('edge','Flee Mark Outline Color')},
        cog={title='Flee Mark',disabled=off,disabledTooltip='Flee Mark',rows={
            Slider('Mark Width','width',1,8,1,'Width of each notch in pixels.'),
            Slider('Outline Size','outline',0,4,1,'Outline on each side of the notch in pixels; 0 hides it.'),
            Slider('Notch Height %','height',10,100,5,'Height of each notch as a share of the health bar; 100 draws one full line.'),
            Slider('Opacity','opacity',10,100,1,'Opacity of the mark and its outline, in percent.',100)}},
        move={title='Flee Mark Position',disabled=off,disabledTooltip='Flee Mark',rows={
            Slider('Health %','at',5,50,1,'The health percentage the mark points at (NPCs usually run near 20%).')}},
        preview=PreviewEye('flee','Preview the Flee Mark on your player and target frames',off,'Flee Mark')}
    Row(toggle,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    -- The size, colors, opacity and health % back; Flee Mark stays on or off.
    return function() FHKEllesmereDB.fleeMark=nil;fleeChecked=nil;Sync() end
end
do -- Execute Mark (coverage audit G10, agent R; main chunk local limit: everything stays in this block)
-- A line on the target health bar at your Forever execute threshold, for the spell or talent you
-- know (foreverdb.net, E1): Execute (warrior) and Hammer of Wrath (paladin) at 20%; Quietus
-- (rogue talent, +10% below 35%) and Decimation (warlock talent, below 35%) at 35%; Early Demise
-- (priest talent, Shadow Word: Death crits below 20%) at 20%. Ellesmere's own Execute Pulse Glow
-- is nameplate only and keyed by retail spec IDs (no paladin or rogue entry; warlock gated on retail
-- talents), so it gives Forever none of these windows on the unit frames.
-- Off by default and free while off: no event, no frame, one table read per painted frame.
-- Secret safe: the mark never reads health. Its glow (Ellesmere's glow styles, None by default)
-- sits in a clip frame running from the health fill's edge to the empty end of the bar, so it
-- shows only while the fill is at or below the mark, which the client works out from the bar.
local EXECUTE = {
    WARRIOR = {{ids = {5308}, pct = 20, name = 'Execute'}},
    PALADIN = {{ids = {24275, 24274, 24239}, pct = 20, name = 'Hammer of Wrath'}},
    ROGUE = {{ids = {1310728}, pct = 35, name = 'Quietus'}},
    PRIEST = {{ids = {1310076}, pct = 20, name = 'Early Demise'}},
    WARLOCK = {{ids = {440870}, pct = 35, name = 'Decimation'}},
}
FHK.EllesmereExecuteSpells = EXECUTE
local DEFAULTS = {enabled = false, width = 2, outline = 1, height = 100, opacity = 1}
local LIMITS = {width = {1, 8}, outline = {0, 4}, height = {10, 100}, opacity = {.1, 1}}
local FALLBACK = {1, .82, 0}
local checked
local function Settings()
    if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end
    local s = FHKEllesmereDB.executeMark
    if type(s) ~= 'table' then s = {}; FHKEllesmereDB.executeMark = s end
    if checked == s then return s end
    for k, v in pairs(DEFAULTS) do
        local x, lim = s[k], LIMITS[k]
        if type(v) == 'boolean' then
            if (issecretvalue and issecretvalue(x)) or type(x) ~= 'boolean' then s[k] = v end
        elseif not PublicNumber(x) or x ~= x then s[k] = v
        else s[k] = math.max(lim[1], math.min(lim[2], x)) end
    end
    -- Glow: None until a style is picked; set once, so a chosen Match Action Bars sticks.
    if s.glowType == nil then s.glowMatch = false; s.glowType = 0 end
    checked = s
    return s
end
FHK.EllesmereExecuteMarkSettings = Settings
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
-- Any rank (F4.SC-09): the kit's NS.SpellKnown (the spell's name gives the highest learned rank).
local function Known(id) return FHK.SpellKnown(id) end
local function PlayerClass()
    local ok, _, class = pcall(UnitClass, 'player')
    return ok and Plain(class) and type(class) == 'string' and class or nil
end
-- The class's threshold (percent) and its source, from the highest known window; cached until
-- the spellbook changes (false: nothing known).
local cache
local function Threshold()
    if cache == nil then
        cache = false
        for _, e in ipairs(EXECUTE[PlayerClass() or ''] or {}) do
            for _, id in ipairs(e.ids) do
                if Known(id) and (not cache or e.pct > cache.pct) then cache = e end
            end
        end
    end
    return cache and cache.pct or nil, cache and cache.name or nil
end
FHK.EllesmereExecuteThreshold = Threshold
-- Spellbook watcher on the kit's event hub, subscribed only while the mark is on.
local watchOn
local function OnSpells()
    cache = nil
    if FHK.SyncEllesmereUnitRefinements then FHK.SyncEllesmereUnitRefinements() end
end
local function SyncWatch(on)
    on = on == true
    if on == watchOn then return end
    watchOn = on
    if on then
        FHK.On('SPELLS_CHANGED', 'unitRefinements.execute', OnSpells)
        FHK.On('PLAYER_ENTERING_WORLD', 'unitRefinements.execute', OnSpells)
    else FHK.OffAll('unitRefinements.execute') end
end
FHK.EllesmereExecuteMarkWanted = function()
    local s = Settings()
    SyncWatch(s.enabled == true)
    if not s.enabled then cache = nil; return false end
    return Threshold() ~= nil
end
local function Colour()
    local c = FHK.Colours and FHK.Colours.executeMark
    if type(c) == 'table' and PublicNumber(c[1]) and PublicNumber(c[2]) and PublicNumber(c[3]) then return c end
    return FALLBACK
end
local function Attackable()
    local ok, v = pcall(UnitCanAttack, 'player', 'target')
    return ok and Plain(v) and v == true
end
-- s: the mark's look table (width, outline, height, opacity and its 'glow' prefix).
local function HideMark(m, s)
    if not m then return end
    m.line:Hide(); m.edge:Hide()
    if m.host and m.host.IsShown and m.host:IsShown() then
        if FHK.ApplyEllesmereGlow then FHK.ApplyEllesmereGlow(m.host, s, 'glow', 1, 1, false, 'bar') end
        m.host:Hide()
    end
end
-- One mark on a bar at pct (0-100) in colour c with the look s; m is the bar's mark (nil: made on the first
-- draw). Returns the mark. Shared by the Execute Mark and the class files' marks (WLK-NEW-3).
local DrawMark
function FHK.PaintEllesmereExecuteMark(frame, unit)
    local bar = frame and frame.Health
    if not bar then return end
    local m = bar._fhkExecMark
    local s = Settings()
    local preview = previews.execute and (unit == 'target' or unit == 'player')
    SyncWatch(s.enabled)
    if not (s.enabled or preview) then HideMark(m, s); return end
    local pct = Threshold()
    if preview then pct = pct or 20
    elseif not (s.enabled and unit == 'target' and pct and Attackable()) then HideMark(m, s); return end
    local made = DrawMark(bar, m, s, pct, Colour(), preview)
    if made ~= m then bar._fhkExecMark = made end
end
DrawMark = function(bar, m, s, pct, c, preview)
    local width = bar.GetWidth and bar:GetWidth()
    if not PublicNumber(width) or width <= 0 then HideMark(m, s); return m end
    if not m then
        m = {}
        m.edge = bar:CreateTexture(nil, 'OVERLAY', nil, 5)
        m.line = bar:CreateTexture(nil, 'OVERLAY', nil, 6)
    end
    local px = (EUI.PP and EUI.PP.perfect or 1) / (bar.GetEffectiveScale and bar:GetEffectiveScale() or 1)
    local height = bar.GetHeight and bar:GetHeight()
    height = PublicNumber(height) and height > 0 and height or 10
    local h = math.max(2 * px, height * s.height / 100)
    local reverse = bar.GetReverseFill and bar:GetReverseFill()
    reverse = Plain(reverse) and reverse == true
    local side = reverse and 'RIGHT' or 'LEFT'
    local x = (reverse and -1 or 1) * width * pct / 100
    m.line:ClearAllPoints(); m.line:SetPoint('CENTER', bar, side, x, 0)
    m.line:SetSize(s.width * px, h); m.line:SetColorTexture(c[1], c[2], c[3], s.opacity); m.line:Show()
    m.edge:ClearAllPoints(); m.edge:SetPoint('CENTER', m.line, 'CENTER', 0, 0)
    m.edge:SetSize((s.width + 2 * s.outline) * px, h); m.edge:SetColorTexture(0, 0, 0, s.opacity)
    m.edge:SetShown(s.outline > 0)
    -- Glow: only built once a style is chosen (None by default costs nothing).
    local styled = FHK.EllesmereGlowSpec and FHK.EllesmereGlowSpec(s, 'glow') ~= nil
    if not styled then
        if m.host and m.host.IsShown and m.host:IsShown() then
            if FHK.ApplyEllesmereGlow then FHK.ApplyEllesmereGlow(m.host, s, 'glow', 1, 1, false, 'bar') end
            m.host:Hide()
        end
        return m
    end
    -- The clip frame: from the fill's edge to the bar's empty end, a little taller than the bar.
    local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if not m.clip and fill then
        m.clip = CreateFrame('Frame', nil, bar)
        if m.clip.SetClipsChildren then m.clip:SetClipsChildren(true) end
        if m.clip.EnableMouse then m.clip:EnableMouse(false) end
        m.clipReverse = nil
    end
    if m.clip and m.clipReverse ~= reverse then
        local pad = 8
        m.clip:ClearAllPoints()
        if reverse then
            m.clip:SetPoint('TOPLEFT', bar, 'TOPLEFT', -pad, pad); m.clip:SetPoint('BOTTOMRIGHT', fill, 'BOTTOMLEFT', 0, -pad)
        else
            m.clip:SetPoint('BOTTOMRIGHT', bar, 'BOTTOMRIGHT', pad, -pad); m.clip:SetPoint('TOPLEFT', fill, 'TOPRIGHT', 0, pad)
        end
        m.clipReverse = reverse
    end
    if not m.host then m.host = CreateFrame('Frame', nil, m.clip or bar); if m.host.EnableMouse then m.host:EnableMouse(false) end end
    -- The eye shows the glow whatever the health (unclipped).
    local parent = (preview or not m.clip) and bar or m.clip
    if m.parent ~= parent then m.host:SetParent(parent); m.parent = parent end
    if m.host.SetFrameLevel and bar.GetFrameLevel then m.host:SetFrameLevel((bar:GetFrameLevel() or 1) + 4) end
    local w = (s.width + 2 * s.outline + 4) * px
    m.host:ClearAllPoints(); m.host:SetPoint('CENTER', m.line, 'CENTER', 0, 0); m.host:SetSize(w, h)
    m.host:Show()
    if FHK.ApplyEllesmereGlow then FHK.ApplyEllesmereGlow(m.host, s, 'glow', w, h, true, 'bar') end
    return m
end
-- Target marks of the class files (WLK-NEW-3, F8.WLK3): a class file registers a line of its own on the
-- target health bar. Each is drawn in its own pass from the unit frame loop, so it never waits on the Execute
-- Mark's switch (WLK3R-2), with its own look, glow (prefix 'glow' on its table), colour and eye. Secret safe as
-- the Execute Mark: placed by bar width, never by health. def:
--   key      its eye key (FHK.PreviewEllesmereFrameOverlay) and header part; label: its options row
--   Settings()  its look table;  Colour()  {r, g, b};  Pct()  the percent
--   Active()    true while it may draw (keeps the unit sweep awake; its own events follow it)
--   Wanted()    true while it draws on a hostile target now;  Enabled()  its switch (the header sample)
--   Row(Row)    optional: its options rows (Unit Frames > COLOR AND TEXT REFINEMENTS, after the Execute Mark)
local MARKS = {}
FHK.EllesmereTargetMarks = MARKS
function FHK.RegisterEllesmereTargetMark(def)
    if type(def) ~= 'table' or type(def.key) ~= 'string' then return false end
    for _, k in ipairs({'Settings', 'Colour', 'Pct', 'Active', 'Wanted', 'Enabled'}) do
        if type(def[k]) ~= 'function' then return false end
    end
    def.store = setmetatable({}, {__mode = 'k'}) -- bar -> its mark (our table, no field on Ellesmere's bar)
    def.lineKey, def.edgeKey, def.hitKey = def.key .. 'Line', def.key .. 'Edge', 'frame' .. def.key
    MARKS[#MARKS + 1] = def
    return true
end
FHK.EllesmereTargetMarksWanted = function()
    for i = 1, #MARKS do if MARKS[i].Active() then return true end end
    return false
end
function FHK.PaintEllesmereTargetMarks(frame, unit)
    local n = #MARKS
    if n == 0 then return end
    local bar = frame and frame.Health
    if not bar then return end
    for i = 1, n do
        local def = MARKS[i]
        local m = def.store[bar]
        local preview = previews[def.key] and (unit == 'target' or unit == 'player')
        if preview or (unit == 'target' and def.Wanted() and Attackable()) then
            local pct = def.Pct()
            if PublicNumber(pct) and pct > 0 and pct < 100 then def.store[bar] = DrawMark(bar, m, def.Settings(), pct, def.Colour(), preview)
            else HideMark(m, def.Settings()) end
        elseif m then HideMark(m, def.Settings()) end
    end
end
-- Returns one look reset over every mark's (RU-B12-01), or nil when no mark has rows.
function FHK.AddEllesmereTargetMarkRows(Row)
    local resets = {}
    for i = 1, #MARKS do
        local fn = MARKS[i].Row and MARKS[i].Row(Row)
        if type(fn) == 'function' then resets[#resets + 1] = fn end
    end
    if #resets == 0 then return nil end
    return function() for i = 1, #resets do resets[i]() end end
end
-- The row (Unit Frames > COLOR AND TEXT REFINEMENTS, under Flee Mark): toggle with its color token
-- as a swatch, look in the cog, the eye; the glow row below. Returns its look reset (RU-B12-01).
function FHK.AddEllesmereExecuteMarkRow(Row)
    local class = PlayerClass()
    if class and not EXECUTE[class] then return end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label', text='Execute Mark'}, {type='label', text='Execute Mark Glow'})
        return
    end
    local WHY = 'Execute Mark'
    local function Sync() checked = nil; if FHK.SyncEllesmereUnitRefinements then FHK.SyncEllesmereUnitRefinements() end end
    local off = function() return not Settings().enabled end
    local function Slider(label, key, min, max, step, tip, scale)
        scale = scale or 1
        return {type='slider', label=label, min=min, max=max, step=step, tooltip=tip,
            get=function() return math.floor(Settings()[key] * scale + .5) end,
            set=function(v) if PublicNumber(v) and v == v and v >= min and v <= max then Settings()[key] = v / scale; Sync() end end}
    end
    local spells = {}
    for _, e in ipairs(EXECUTE[class or ''] or {}) do spells[#spells + 1] = e.name .. ' ' .. e.pct .. '%' end
    local list = #spells > 0 and table.concat(spells, ', ') or 'Execute and Hammer of Wrath 20%, Quietus and Decimation 35%, Early Demise 20%'
    -- The color is the 'executeMark' token (Bootstrap Colours), set like every other token.
    local swatch = FHK.EllesmereColorSwatch and FHK.EllesmereColorSwatch('executeMark', 'Execute Mark Color') or
        {tooltip='Execute Mark Color', hasAlpha=false,
            getValue=function() local c = Colour(); return c[1], c[2], c[3], 1 end,
            setValue=function(r, g, b)
                if not (PublicNumber(r) and PublicNumber(g) and PublicNumber(b)) then return end
                local db = FHKEllesmereDB
                db.hunterColors = type(db.hunterColors) == 'table' and db.hunterColors or {}
                db.hunterColors.executeMark = {r, g, b}
                if FHK.ApplyEllesmereHunterColours then FHK.ApplyEllesmereHunterColours() else Sync() end
            end}
    swatch.disabled, swatch.disabledTooltip = off, WHY
    local toggle = {type='toggle', text=WHY,
        tooltip='A line on the target health bar at your Forever execute threshold (' .. list .. '), once you know the spell or talent. Hostile targets only. The glow below can light it while the target is inside the window.',
        getValue=function() return Settings().enabled end,
        setValue=function(v) Settings().enabled = v == true; Sync() end,
        swatches={swatch},
        cog={title=WHY, disabled=off, disabledTooltip=WHY, rows={
            Slider('Thickness', 'width', 1, 8, 1, 'Width of the line in pixels.'),
            Slider('Outline Size', 'outline', 0, 4, 1, 'Black outline on each side of the line in pixels; 0 hides it.'),
            Slider('Line Height %', 'height', 10, 100, 5, 'Height of the line as a share of the health bar; 100 is the full bar.'),
            Slider('Opacity', 'opacity', 10, 100, 1, 'Opacity of the line and its outline, in percent.', 100)}},
        preview=PreviewEye('execute', 'Preview the Execute Mark on your player and target frames', off, WHY)}
    Row(toggle, EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''})
    local glow = FHK.EllesmereGlowRow and FHK.EllesmereGlowRow(WHY, Settings, Sync, {prefix='glow', host='bar', disabled=off, why=WHY,
        tooltip='A glow on the mark while the target\'s health bar is at or below it (read from the bar itself, so it works in combat). None by default; Match Action Bars follows the Ellesmere action bars proc glow.'})
    if glow then Row(glow, EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''}) end
    -- The size, color, opacity and glow back; whether it is on stays as it is.
    return function()
        local on = Settings().enabled
        FHKEllesmereDB.executeMark = {enabled = on}; checked = nil
        local saved = FHKEllesmereDB.hunterColors
        if type(saved) == 'table' then saved.executeMark = nil end
        Sync()
    end
end
end
-- An enemy attacking you rather than your pet gets a WoW-gold edge on its plate:
-- the "act now" colour (Feign Death, reposition, let the pet take it back).
-- Restricted target reads draw nothing (audit P3).
-- Opt-in (forum: "who is the enemy hitting"): an enemy on your pet gets a pet-green
-- edge, so gold (you), green (pet) and none (someone else) read at a glance.
local ON_PET=C.aggroPet or C.happy or {.30,.85,.30}
local PLATE_TEXTS = {'hpText', 'hpNumber'}
-- Plates we painted, by unit token: NAME_PLATE_UNIT_REMOVED releases the old unit's
-- edge, dark line and background at once (review U6), without a hook on the plate's
-- own SetUnit / ClearUnit (compliance 2026-10-06).
local platesByUnit = {}
local function ReleasePlate(unit)
    local plate = platesByUnit[unit]
    if not plate then return end
    platesByUnit[unit] = nil
    local hp = plate.health
    if hp and hp._fhkAggro then hp._fhkAggro:Hide() end
    local s = hp and barStates[hp]
    if s and s.darkLine then s.darkLine:Hide() end
    plate._fhkDarkBG = nil
end
FHK.ReleaseEllesmerePlateRefinements = ReleasePlate
-- The pet-green edge can take an Ellesmere glow style (Companion's FHK.AddEllesmerePlateGlowRows,
-- prefix 'aggro'); the default None keeps today's 2 px edge.
local function PaintAggro(plate)
    local hp=plate.health
    if not hp then return end
    local unit=plate.unit
    local db=FHKEllesmereDB
    -- The gold on-you edge is retired (overlap audit 2026-10-06): Ellesmere's nameplate threat colors
    -- (Has Aggro, Show Threat On) mark it. The pet-green edge has no Ellesmere equivalent and stays.
    local pet=db and db.petAggroPlates==true
    -- Ellesmere's Threat Colors border owns the plate edge while it is on (suite review SF-5).
    if Field(plate,'_threatBdOn') then pet=false end
    local engaged=pet and type(unit)=='string' and
        not (issecretvalue and issecretvalue(unit)) and Yes(UnitAffectingCombat(unit)) and Yes(UnitCanAttack('player',unit))
    local colour=engaged and Yes(UnitIsUnit(unit..'target','pet')) and ON_PET or nil
    local on=colour~=nil
    local edge=hp._fhkAggro
    if not on then
        if edge and edge:IsShown() then edge:Hide() end
        if edge and edge._fhkGlowKey and FHK.PaintEllesmerePlateGlow then FHK.PaintEllesmerePlateGlow(edge,'aggro',false,nil,nil,'bar') end
        return
    end
    if not edge then
        edge=CreateFrame('Frame',nil,hp);edge:EnableMouse(false);edge.sides={}
        for i=1,4 do edge.sides[i]=edge:CreateTexture(nil,'OVERLAY',nil,7) end
        hp._fhkAggro=edge
    end
    local px=(EUI.PP and EUI.PP.perfect or 1)/hp:GetEffectiveScale()
    if edge._px~=px then
        local w=2*px
        edge:ClearAllPoints();edge:SetPoint('TOPLEFT',hp,'TOPLEFT',-w,w);edge:SetPoint('BOTTOMRIGHT',hp,'BOTTOMRIGHT',w,-w)
        local t,b,l,r=unpack(edge.sides)
        t:ClearAllPoints();t:SetPoint('TOPLEFT');t:SetPoint('TOPRIGHT');t:SetHeight(w)
        b:ClearAllPoints();b:SetPoint('BOTTOMLEFT');b:SetPoint('BOTTOMRIGHT');b:SetHeight(w)
        l:ClearAllPoints();l:SetPoint('TOPLEFT');l:SetPoint('BOTTOMLEFT');l:SetWidth(w)
        r:ClearAllPoints();r:SetPoint('TOPRIGHT');r:SetPoint('BOTTOMRIGHT');r:SetWidth(w)
        edge._px=px
    end
    if edge._colour~=colour or edge._r~=colour[1] or edge._g~=colour[2] or edge._b~=colour[3] then
        edge._r,edge._g,edge._b=colour[1],colour[2],colour[3]
        for _,t in ipairs(edge.sides) do t:SetColorTexture(colour[1],colour[2],colour[3],1) end
        edge._colour=colour
    end
    local level=hp:GetFrameLevel()+5
    if edge._level~=level then edge:SetFrameLevel(level);edge._level=level end
    if not edge:IsShown() then edge:Show() end
    -- A chosen glow style replaces the solid sides.
    local w,h=hp:GetWidth(),hp:GetHeight()
    local glow=FHK.PaintEllesmerePlateGlow and FHK.PaintEllesmerePlateGlow(edge,'aggro',true,
        PublicNumber(w) and w or nil,PublicNumber(h) and h or nil,'bar') or false
    if edge._fhkSolid~=not glow then
        for _,t in ipairs(edge.sides) do t:SetShown(not glow) end
        edge._fhkSolid=not glow
    end
end
-- Player-set sizes and offsets (the Pet Combat Icon cogs), clamped.
local function Setting(key,default,min,max)
    local v=FHKEllesmereDB and FHKEllesmereDB[key]
    if type(v)~='number' or v~=v then return default end
    return math.max(min,math.min(max,v))
end
-- Pet combat icon (player: "combat indicators are important, on both"). It sits in
-- the status column outside the pet frame's outer edge, beside the happiness
-- square, and matches the player frame's combat icon so both read as one.
local PET_COMBAT_SIZE=16
local function PaintPetCombat(frame,ns)
    local hp=frame.Health or frame
    local icon=frame._fhkPetCombat
    local on=not (not On('petCombatIcon')) and Yes(UnitExists('pet')) and
        (Yes(UnitAffectingCombat('pet')) or previews.petCombat) and not Yes(UnitIsDead('pet'))
    if not on then if icon then icon:Hide() end return end
    if not icon then
        local holder=CreateFrame('Frame',nil,frame);holder:SetAllPoints(frame);holder:EnableMouse(false)
        holder:SetFrameLevel(frame:GetFrameLevel()+22)
        icon=holder:CreateTexture(nil,'OVERLAY',nil,7);frame._fhkPetCombat=icon;icon._fhkPetIcon=true
        frame._fhkPetCombatHolder=holder
    end
    -- Opacity (full control standard): on the holder.
    local opacity=Setting('petCombatOpacity',100,10,100)/100
    local holder=frame._fhkPetCombatHolder
    if holder and holder._fhkOpacity~=opacity then holder:SetAlpha(opacity);holder._fhkOpacity=opacity end
    local source=Field(ns and ns.frames and ns.frames.player,'_combatIndicator')
    local tex=source and source.GetTexture and source:GetTexture()
    if tex and not (issecretvalue and issecretvalue(tex)) then
        icon:SetTexture(tex)
        if source.GetTexCoord then icon:SetTexCoord(source:GetTexCoord()) end
        if source.GetVertexColor then icon:SetVertexColor(source:GetVertexColor()) end
    else
        icon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\combat\\combat-indicator-custom.png');icon:SetTexCoord(0,1,0,1)
    end
    local size=Setting('petCombatSize',PET_COMBAT_SIZE,8,32)
    icon:SetSize(size,size)
    icon:ClearAllPoints();icon:SetPoint('RIGHT',hp,'LEFT',Setting('petCombatX',-4,-200,200),Setting('petCombatY',0,-200,200))
    if FHK.ApplyEllesmereIconEdge then FHK.ApplyEllesmereIconEdge(icon) end
    icon:Show()
end
-- Loot in the health readout (player: replace a dead enemy's 0% with the loot bag).
-- A corpse's 0 % says nothing; the bag (or skinning knife) in the same spot says
-- what to do next, white within reach. Only a zone that shows health alone
-- gives way, so names, levels and power values never disappear.
local function LootTextZone(frame,P)
    if not P or (not On('lootInHealthText')) then return end
    for _,zone in ipairs(Field(frame,'_euiTextZones') or NO_ZONES) do
        local health,other=false,false
        for _,piece in ipairs(zone.pieces or NO_PIECES) do
            if piece==P.perhp or piece==P.perhpnosign or piece==P.curhpshort or piece==P.healthshort then health=true else other=true end
        end
        if health and not other and zone.fs then return zone.fs end
    end
end
-- One nameplate's refinements: dark background, fill, aggro edge, damage flash and health
-- text. Called by Companion's shared plate pass, by plate events and by settings syncs.
local function PaintPlate(np, plate, dark)
    -- Dark mode: lost health is black, as on the unit frames. Written on change; a plate
    -- given to another unit, or an Ellesmere settings refresh, paints it again.
    local bg = plate.healthBG
    if bg and dark then
        if not plate._fhkDarkBG then bg:SetColorTexture(0, 0, 0, 1); plate._fhkDarkBG = true end
    elseif bg and plate._fhkDarkBG then
        local p = np.db and np.db.profile
        local c, a = p and p.bgColor or {r=.12, g=.12, b=.12}, p and p.bgAlpha or 1
        bg:SetColorTexture(c.r, c.g, c.b, a); plate._fhkDarkBG = nil
    end
    -- Plate fills are ours only in dark mode (or while handing a painted plate back).
    local st0 = plate.health and barStates[plate.health]
    if dark or (st0 and st0.r ~= nil) or (st0 and st0.darkLine and st0.darkLine:IsShown()) then
        RefineBar(plate.health,plate.unit,false,false,'nameplates')
    end
    local st = plate.health and barStates[plate.health]
    if st then st.plate = plate end
    if type(plate.unit) == 'string' and not (issecretvalue and issecretvalue(plate.unit)) then platesByUnit[plate.unit] = plate end
    PaintAggro(plate)
    if FHK.AttachEllesmereDamageTrail then FHK.AttachEllesmereDamageTrail(plate.health,plate.unit,'nameplates') end
    for _, key in ipairs(PLATE_TEXTS) do
        if plate[key] then FHK.PaintEllesmereHealthText(plate[key], plate.unit, 'nameplates') end
    end
end
function FHK.PaintEllesmerePlateRefinements(plate)
    local np = _G.EllesmereNameplates_NS
    if np and plate then PaintPlate(np, plate, Dark()) end
end
local lastPlatePasses
local NO_SETTINGS, CORNER_POINTS = {}, {topright='TOPRIGHT',bottomright='BOTTOMRIGHT',bottomleft='BOTTOMLEFT',topleft='TOPLEFT'}
-- What each part needs, worked out on every settings sync, on the ALWAYS events below and while the
-- options panel is open (review 3 M1; C16, C25, C43). The colour post-hooks (C16): our fill or line
-- colours, or the bar of a target or neutral enemy that attacks you (Gold Target of Target). Resource
-- Bars Dark Mode counts only with our Dark Mode Health Line: alone the pass wrote Ellesmere's fill back.
local function ColourWanted()
    if previews.darkLine then return true end
    if Dark() or NativeDark() or On('darkHealthLine') and (ERBDark('health') or ERBDark('primary')) then return true end
    if FHK.EllesmereVividFillEnabled and FHK.EllesmereVividFillEnabled() then return true end
    if On('totOnYou') then return true end
    local db = FHKEllesmereDB
    return type(db) == 'table' and db.petHappinessColors == true
end
-- The sweep (C43): cues with no event of their own (loot range, pet combat, the flee and execute
-- marks, the dark line's ramp, death and empty-power fades of the texts we adjust), on the kit's
-- shared 0.25 s ticker. Bar colours and texts are never repainted by it.
local SWEEP_KEYS = {'fleeTick','petCombatIcon','lootInHealthText','petMoodIcon'}
local function SweepWanted()
    if not installed and not _G.EllesmereNameplates_NS then return false end
    if next(previews) then return true end
    if live.text then return true end
    if FHK.EllesmereVividThemeEnabled and FHK.EllesmereVividThemeEnabled() then return true end
    if On('darkHealthLine') and (Dark() or NativeDark()) then return true end
    for i = 1, #SWEEP_KEYS do if On(SWEEP_KEYS[i]) then return true end end
    if FHK.EllesmereExecuteMarkWanted and FHK.EllesmereExecuteMarkWanted() then return true end
    if FHK.EllesmereTargetMarksWanted and FHK.EllesmereTargetMarksWanted() then return true end
    local db = FHKEllesmereDB
    if type(db) == 'table' and (db.petAggroPlates == true or db.petHappinessColors == true or db.petMoodHideHappy == true or
        type(db.petMoodStrip) == 'table' and db.petMoodStrip.always == true) then return true end
    return FHK.EllesmereDamageTrailWanted and FHK.EllesmereDamageTrailWanted() or false
end
FHK.EllesmereUnitSweepWanted = SweepWanted
local function RepaintBar(bar)
    local state = bar and barStates[bar]
    if state and state.hooked ~= nil then PaintBar(bar, state) end
end
local Paint
do -- the paint helpers stay local to this block (main chunk local limit)
-- One unit frame's paint (P360-01): Paint below runs it for every frame, or for the units a threat,
-- faction or target change touched (QueueTick).
local function PaintUnitFrame(frame, unit, mode, ns, P)
    if mode ~= 'sweep' then
        -- A pair or Percent First turned off: Ellesmere paints its own text again.
        if SyncVariants(frame, ns) then
            frame._fhkPowerAlpha = nil
            if type(ns.UF_PaintText) == 'function' and type(unit) == 'string' then ns.UF_PaintText(frame, unit) end
        end
        if unit == 'pet' and FHK.ObserveEllesmerePetBar and frame.Health then FHK.ObserveEllesmerePetBar(frame.Health) end
    end
    if mode == 'sync' then
        RefineBar(frame.Health,unit,false,false,'unitframes')
        RefineBar(frame.Power,unit,true,false,'unitframes')
    elseif colourOn then
        if mode == 'event' then RepaintBar(frame.Health); RepaintBar(frame.Power)
        else
            -- The dark line's ramp follows health, which repaints no fill colour.
            local state = frame.Health and barStates[frame.Health]
            if state and state.darkLine then PaintDarkLine(frame.Health, state, DarkFor(state)) end
        end
    end
    PaintBarSeparator(frame)
    PaintPowerDeath(frame,unit)
    PaintFleeTick(frame,unit)
    if FHK.PaintEllesmereExecuteMark then FHK.PaintEllesmereExecuteMark(frame,unit) end
    if FHK.PaintEllesmereTargetMarks then FHK.PaintEllesmereTargetMarks(frame,unit) end
    local combat = Field(frame, '_combatIndicator')
    if combat and FHK.ApplyEllesmereIconEdge then FHK.ApplyEllesmereIconEdge(combat) end
    if FHK.AttachEllesmereDamageTrail then FHK.AttachEllesmereDamageTrail(frame.Health,unit,'unitframes') end
    if unit == 'pet' then
        local dead = UnitIsDead('pet')
        local alive = not (issecretvalue and issecretvalue(dead)) and not dead and UnitExists('pet')
        PaintMoodStrip(frame, alive and MoodStripWanted() and ShownMood() or nil)
        SyncPetMood(frame)
        PaintPetCombat(frame, ns)
    end
    local lootColor, lootAlpha, lootTexture
    if FHK.EllesmereLootAppearance then
        local ignored
        lootColor, ignored, lootAlpha, lootTexture = FHK.EllesmereLootAppearance(unit)
    end
    -- The Loot Icon Replaces 0% eye: a ready bag on the player and target frames.
    if previews.lootHealth and not lootColor and (unit == 'player' or unit == 'target') then
        lootColor, lootAlpha, lootTexture = DEFAULT_RGB.loot, .9, 'Interface\\AddOns\\EllesmereUI\\media\\micromenu\\menu-bags.png'
    end
    local H = lootColor and Look('lootHealthIcon')
    if H then lootAlpha = lootAlpha * H.opacity end
    if lootColor and not frame._fhkLootIcon then
        local holder = CreateFrame('Frame', nil, frame)
        holder:SetAllPoints(frame); holder:SetFrameLevel(frame:GetFrameLevel() + 22)
        holder:EnableMouse(false)
        frame._fhkLootIcon = holder:CreateTexture(nil, 'OVERLAY')
        frame._fhkLootIcon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\micromenu\\menu-bags.png')
    end
    local loot = frame._fhkLootIcon
    local lootText = lootColor and LootTextZone(frame, P) or nil
    if frame._fhkLootText and frame._fhkLootText ~= lootText then frame._fhkLootText:SetAlpha(1) end
    frame._fhkLootText = lootText
    if lootText then lootText:SetAlpha(0) end
    if loot then
        loot:SetShown(lootColor ~= nil)
        if not lootColor and FHK.ResetEllesmereCueAlpha then FHK.ResetEllesmereCueAlpha(loot) end
        if lootColor then
            loot:SetTexture(lootTexture)
            local settings = ns.db and ns.db.profile and ns.db.profile[Field(frame, '_euiBaseUnit') or unit] or NO_SETTINGS
            local native = combat
            loot:ClearAllPoints()
            if lootText then
                -- Sized to the text it replaces, on the same side.
                local _, fontSize = lootText:GetFont()
                local size = PublicNumber(fontSize) and math.max(14, math.min(24, math.floor(fontSize * 1.3 + .5))) or 18
                -- Icon Size 0 (default) keeps the text's size; offsets move it (matrix U05).
                if H.size > 0 then size = H.size end
                loot:SetSize(size, size)
                local justify = lootText.GetJustifyH and lootText:GetJustifyH()
                local point = (justify == 'LEFT' or justify == 'CENTER') and justify or 'RIGHT'
                loot:SetPoint(point, lootText, point, H.x, H.y)
            -- An enabled native combat icon is the position authority.
            elseif native and settings.combatIndicatorStyle and settings.combatIndicatorStyle ~= 'none' then
                if H.size > 0 or H.x ~= 0 or H.y ~= 0 then
                    local w = H.size > 0 and H.size or native.GetWidth and native:GetWidth()
                    if not PublicNumber(w) then w = 18 end
                    loot:SetSize(w, w); loot:SetPoint('CENTER', native, 'CENTER', H.x, H.y)
                else loot:SetAllPoints(native) end
            else
                local size, x, y = settings.combatIndicatorSize or 18,
                    (settings.combatIndicatorX or 0) + H.x, (settings.combatIndicatorY or 0) + H.y
                if H.size > 0 then size = H.size end
                loot:SetSize(size, size)
                local pos = settings.combatIndicatorPosition or 'healthbar'
                local anchor = pos == 'portrait' and frame.Portrait or pos == 'textbar' and Field(frame, '_btb') or frame.Health or frame
                local point = CORNER_POINTS[pos] or 'CENTER'
                loot:SetPoint(point, anchor, point, x, y)
            end
            if FHK.SetEllesmereCueAlpha then
                loot:SetVertexColor(lootColor[1],lootColor[2],lootColor[3],1)
                FHK.SetEllesmereCueAlpha(loot,unit,lootAlpha)
            else loot:SetVertexColor(lootColor[1],lootColor[2],lootColor[3],lootAlpha) end
            if native then native:Hide() end
            if FHK.ApplyEllesmereIconEdge then FHK.ApplyEllesmereIconEdge(loot) end
        end
    end
    if mode ~= 'sweep' then
        -- Health texts (names and class fills untouched), resource-only texts and our
        -- Percent First / pair texts, painted now; their post-hooks keep them after.
        for _, zone in ipairs(Field(frame, '_euiTextZones') or NO_ZONES) do
            if FHK.ApplyEllesmereCueText then FHK.ApplyEllesmereCueText(zone.fs,'bar') end
            local _, health = ZoneKind(zone, P)
            if health then FHK.PaintEllesmereHealthText(zone.fs, unit, 'unitframes') end
        end
        local power = Field(frame.Power, '_ppFS')
        if power and FHK.ApplyEllesmereCueText then FHK.ApplyEllesmereCueText(power,'bar') end
        CollectResourceTexts(frame)
        PaintPowerFeedback(frame, unit)
    end
end
-- P360-02: the sweep skips a hidden frame once that frame has our OnShow post-hook (Tier B, HookScript on
-- the Ellesmere frame, installed out of combat only), which paints the frame's cues the moment it shows.
-- The hook returns at once while the sweep is off. F1.B11-RS-1: the paint runs in a pcall (a boundary, P9) and
-- its first error is reported once, as the driver sweep does, never again on every show (target change).
local OnFrameShow
do
    local reported
    OnFrameShow = function(frame)
        local ns = installed
        if not live.sweep or not ns then return end
        local unit = FrameUnit(frame)
        if type(unit) ~= 'string' then return end
        local ok, err = pcall(PaintUnitFrame, frame, unit, 'sweep', ns, ns.TextPieces)
        if not ok and not reported then
            reported = true
            local h = type(geterrorhandler) == 'function' and geterrorhandler()
            if type(h) == 'function' then pcall(h, err) end
        end
    end
end
local showHooked = setmetatable({}, {__mode = 'k'}) -- unit frame -> true once it has the hook (nothing written on it)
local function SweepSkips(frame)
    if showHooked[frame] then return frame.IsVisible ~= nil and not frame:IsVisible() end
    if frame.HookScript and not (InCombatLockdown and InCombatLockdown()) then
        frame:HookScript('OnShow', OnFrameShow); showHooked[frame] = true
    end
    return false
end
-- Paint modes: 'sync' (settings sync, login, world, roster): find frames, install hooks, paint every
-- part; 'event' (target, focus, threat, pet): cues, and our bar colours repainted; 'sweep': cues only.
-- only (P360-01): a set of units; only their frames repaint, and no plate (plates have their own dirty set).
Paint = function(mode, only)
    InstallText()
    if mode ~= 'sync' and not live.any then return end
    InstallRaidFills()
    local ns = installed
    for k in pairs(unitFrames) do unitFrames[k] = nil end
    if ns then
        local P = ns.TextPieces
        for _, frame in pairs(ns.frames or NO_SETTINGS) do
            if IsUnitFrame(frame) then
                local unit = FrameUnit(frame)
                if type(unit) == 'string' and not unitFrames[unit] then unitFrames[unit] = frame end
                if only then
                    if only[unit] then PaintUnitFrame(frame, unit, mode, ns, P) end
                elseif mode ~= 'sweep' or not SweepSkips(frame) then PaintUnitFrame(frame, unit, mode, ns, P) end
            end
        end
    end
    if only then return end
    -- Nameplates: Companion's shared plate pass paints them (suite review SF-11); this
    -- sweep covers them only when no such pass ran since its last tick.
    if mode ~= 'sync' then
        local passes = FHK.EllesmerePlatePasses
        if passes and passes ~= lastPlatePasses then lastPlatePasses = passes; return end
    end
    local np = _G.EllesmereNameplates_NS
    local dark = Dark()
    -- P360-02: the sweep repaints a plate only when it is not painted for its unit yet (a new or reused plate),
    -- or while a plate cue moves with time: dark mode (fills, line, texts), the pet-green edge, and the health
    -- text colour on your own or your pet's plate. Events and syncs repaint every plate as before.
    local db = FHKEllesmereDB
    local every = mode ~= 'sweep' or dark or type(db) == 'table' and db.petAggroPlates == true
    for _, plate in pairs(np and np.plates or NO_SETTINGS) do
        local u = plate.unit
        if every or not (type(u) == 'string' and not (issecretvalue and issecretvalue(u)) and platesByUnit[u] == plate) or
            live.health and OwnUnit(u) then PaintPlate(np, plate, dark) end
    end
end
end
-- A colour swatch changed a token: cached colour curves rebuild from the new values.
function FHK.ResetEllesmereColourCurves()
    for _,state in pairs(barStates) do state.curve=nil;state.vividOn=nil end
    -- Warning stops and text curves are built from the colour tokens too (review U5).
    vividWarningStops=nil
    for k in pairs(healthTextCurves) do healthTextCurves[k]=nil end
    lastCurve.curve=nil; neonClass[1]=nil
end
do -- event and timer state stays local to this block (main chunk local limit)
-- Events through the kit's hub (C25, C31): PLAYER_LOGIN once (the boot); the ALWAYS set (loading,
-- the world, the roster, when Ellesmere builds its frames) only while something of ours is on, the
-- options panel is open or the pet elements watch Ellesmere's pet bar (F1.4: zero events while
-- off); the frame events below only while something of ours is on (or the options panel is open);
-- the flee emote only while Flee Mark is on.
local KEY, LIVE, FLEE, BOOT = 'unitRefinements', 'unitRefinements.live', 'unitRefinements.flee', 'unitRefinements.boot'
local SWEEP_JOB, QUEUE_JOB = 'unitRefinements.sweep', 'unitRefinements.queue'
local ALWAYS = {'ADDON_LOADED', 'PLAYER_ENTERING_WORLD', 'GROUP_ROSTER_UPDATE'}
local alwaysOn = false
local LIVE_EVENTS = {'PLAYER_TARGET_CHANGED', 'PLAYER_FOCUS_CHANGED', 'PLAYER_REGEN_DISABLED', 'UNIT_PET', 'UNIT_HAPPINESS',
    'UNIT_THREAT_SITUATION_UPDATE', 'UNIT_THREAT_LIST_UPDATE', 'UNIT_FACTION', 'UNIT_TARGET', 'NAME_PLATE_UNIT_REMOVED'}
local BATCHED = {UNIT_THREAT_SITUATION_UPDATE=true, UNIT_THREAT_LIST_UPDATE=true, UNIT_FACTION=true, UNIT_TARGET=true}
local optionsOpen, liveOn, fleeOn = false, false, false
local queued = false
-- Plates whose mob changed target, threat or faction repaint once on the next queue tick, alone
-- (suite review SF-11: event-driven where possible, instead of waiting for a sweep).
local dirtyPlates, platesQueued = {}, false
-- P360-01: likewise the unit frames: a threat, faction or target change of a unit repaints that unit's
-- frame and the frame of its target (target of target), not every frame. The player's own changes: below.
local dirtyUnits, unitsQueued = {}, false
-- F1.B11-RP-2: the player's own events are bounded too. Only the neutral aggro hue reads the player's threat
-- (unit frames that can show an enemy). A target change reads the target and target of target frames, a corpse
-- frame's loot cue (its range rung answers for the target only) and the old and new target plate (Ellesmere
-- restyles both). Both still paint a plate not yet painted for its unit (new, or handed to another unit: Dark
-- Mode's fill and background), as the full repaint did. The player's faction still repaints everything (every
-- plate's UnitCanAttack check). One table, for the main chunk local limit (with the target-of units).
local mine = {of = {target='targettarget', focus='focustarget'}, units = {target=true, targettarget=true}, plate = nil,
    enemy = {target=true, targettarget=true, focus=true, focustarget=true, boss1=true, boss2=true, boss3=true, boss4=true, boss5=true},
    corpse = {'focus', 'focustarget', 'boss1', 'boss2', 'boss3', 'boss4', 'boss5'}, newPlates = false}
function mine.TargetUnits()
    local units, corpse = mine.units, mine.corpse
    for i = 1, #corpse do
        local dead = UnitIsDead(corpse[i])
        units[corpse[i]] = (issecretvalue and issecretvalue(dead)) or dead == true or nil
    end
    return units
end
-- Plates not yet painted for their unit; with target, also the old and the new target plate.
function mine.Plates(target)
    local np = _G.EllesmereNameplates_NS
    local plates = np and np.plates
    local old = mine.plate
    if target or type(plates) ~= 'table' then mine.plate = nil end
    if type(plates) ~= 'table' then return end
    local dark = Dark()
    for _, plate in pairs(plates) do
        local u = plate.unit
        local plain = type(u) == 'string' and not (issecretvalue and issecretvalue(u))
        local paint = not (plain and platesByUnit[u] == plate)
        if target and plain then
            local is = UnitIsUnit(u, 'target')
            -- A secret answer in combat paints the plate (as every plate did), never compared.
            if issecretvalue and issecretvalue(is) then paint = true
            elseif is == true then paint = true; mine.plate = plate end
        end
        if paint then PaintPlate(np, plate, dark) end
    end
    if target and old and old ~= mine.plate and type(old.unit) == 'string' and not (issecretvalue and issecretvalue(old.unit)) and
        plates[old.unit] == old then PaintPlate(np, old, dark) end
end
local OnEvent
-- P360-02: the sweep runs every 0.25 s while something live can change (combat, a target or focus, plates,
-- unlock mode: the shared idle gate, Profiles.lua) and every 1 s at rest; the options panel keeps 0.25 s.
local sweepRate
local function SweepRate()
    if optionsOpen or not FHK.EllesmereSweepInterval then return .25 end
    local i = FHK.EllesmereSweepInterval()
    return type(i) == 'number' and i >= 1 and 1 or .25
end
local SweepTick
local function ArmSweep()
    if live.sweep or optionsOpen then sweepRate = SweepRate(); FHK.Driver(SWEEP_JOB, SweepTick, sweepRate)
    else sweepRate = nil; FHK.Driver(SWEEP_JOB, nil) end
end
SweepTick = function()
    if optionsOpen then FHK.SyncEllesmereUnitRefinements() else Paint('sweep') end
    if sweepRate and SweepRate() ~= sweepRate then ArmSweep() end
end
-- Threat, faction and target traffic shares one repaint, at most ten a second (shared 0.1 s ticker).
local function QueueTick()
    FHK.Driver(QUEUE_JOB, nil)
    if platesQueued then
        platesQueued = false
        local np = _G.EllesmereNameplates_NS
        local dark = Dark()
        for unit in pairs(dirtyPlates) do
            dirtyPlates[unit] = nil
            local plate = np and np.plates and np.plates[unit]
            if plate then PaintPlate(np, plate, dark) end
        end
    end
    if queued then queued = false; Paint('event')
    elseif unitsQueued then
        Paint('event', dirtyUnits)
        if mine.newPlates then mine.Plates() end
    end
    mine.newPlates = false
    if unitsQueued then
        unitsQueued = false
        for unit in pairs(dirtyUnits) do dirtyUnits[unit] = nil end
    end
end
local function RaidLater() raidDirty = true end
-- The flags, the hooks' features and the subscriptions, from the settings now.
local function Recompute()
    local colour = ColourWanted() and true or false
    if colour ~= colourOn then
        colourOn = colour
        if not colour then RestoreBars() end
    end
    SyncRaidFills(FHK.EllesmereVividFillEnabled and FHK.EllesmereVividFillEnabled())
    live.health, live.resource = On('healthTextColors') and true or false, On('resourceTextColors') and true or false
    local db = FHKEllesmereDB
    live.text = live.health or live.resource or (type(db) == 'table' and type(db.ufTextVariants) == 'table' and next(db.ufTextVariants) ~= nil) or false
    FHK.EUIFeature('ufText', live.text)
    FHK.EUIFeature('petMood', MoodWanted())
    live.sweep = SweepWanted() and true or false
    live.any = colourOn or live.text or live.sweep or raidOn or optionsOpen
    if live.any ~= liveOn then
        liveOn = live.any
        if live.any then for _, event in ipairs(LIVE_EVENTS) do FHK.On(event, LIVE, OnEvent) end
        else FHK.OffAll(LIVE); FHK.Driver(QUEUE_JOB, nil); queued, platesQueued, unitsQueued = false, false, false end
    end
    local always = (live.any or FHK.ObserveEllesmerePetBar ~= nil) and true or false
    if always ~= alwaysOn then
        alwaysOn = always
        if always then for _, event in ipairs(ALWAYS) do FHK.On(event, KEY, OnEvent) end
        else FHK.OffAll(KEY) end
    end
    ArmSweep()
    local flee = On('fleeTick') and true or false
    if flee ~= fleeOn then
        fleeOn = flee
        if flee then FHK.On('CHAT_MSG_MONSTER_EMOTE', FLEE, OnEvent) else FHK.Off('CHAT_MSG_MONSTER_EMOTE', FLEE) end
    end
end
FHK.EllesmereUnitRefinementsState = function()
    return {colour=colourOn, text=live.text, sweep=live.sweep, live=liveOn, flee=fleeOn, raid=raidOn, options=optionsOpen, always=alwaysOn}
end
-- The pet elements (PetElements.lua) call this when they start or stop watching Ellesmere's pet bar.
FHK.RecomputeEllesmereUnitRefinements = function() Recompute() end
function FHK.SyncEllesmereUnitRefinements()
    InstallText()
    if installed then
        -- A switched or imported profile may carry keys an older version wrote (SC-2).
        MigrateTextVariants(installed)
    end
    Recompute()
    raidDirty = true
    Paint('sync')
    if raidOn then for bar,state in pairs(raidBars) do PaintRaidBar(bar,state) end end
    -- The Resource Bars fills share the colour post-hook: their file follows the same switch.
    if FHK.SyncEllesmereResourceSweep then FHK.SyncEllesmereResourceSweep() end
end
OnEvent = function(event, unit, sender)
    if event=='CHAT_MSG_MONSTER_EMOTE' then LearnFlee(unit,sender);return end
    -- Forget only the units this event changed (UNIT_TARGET is frequent in combat).
    if event=='PLAYER_TARGET_CHANGED' then powerless.target,powerless.targettarget=nil,nil
    elseif event=='PLAYER_FOCUS_CHANGED' then powerless.focus,powerless.focustarget=nil,nil
    elseif event=='UNIT_PET' then powerless.pet=nil
    elseif event=='UNIT_TARGET' and (unit=='target' or unit=='focus') then
        -- Only the two target-of units we draw (review 3 S6: no string per raid or plate event).
        powerless[mine.of[unit]]=nil
    end
    if event == 'NAME_PLATE_UNIT_REMOVED' then
        if type(unit)=='string' and not (issecretvalue and issecretvalue(unit)) then ReleasePlate(unit) end
        return
    end
    -- Unit Frames > Frame Cues live header: registered here, after the options file (it loads last
    -- and registers the PvP preview alone); ours draws that one below its own.
    if event == 'PLAYER_LOGIN' and FHK.RegisterEllesmerePagePreview and FHK.BuildEllesmereFramePreview then
        FHK.RegisterEllesmerePagePreview('unitframes', 'Frame Cues', FHK.BuildEllesmereFramePreview)
    end
    if event == 'ADDON_LOADED' then InstallText(); Recompute(); return end
    if event == 'PLAYER_LOGIN' or event == 'GROUP_ROSTER_UPDATE' or event == 'PLAYER_ENTERING_WORLD' then
        InstallText(); Recompute()
        -- The pet elements (PetElements.lua) hang off Ellesmere's pet frame, whatever is on here.
        local pet = FHK.ObserveEllesmerePetBar and installed and installed.frames and installed.frames.pet
        if pet and pet.Health then FHK.ObserveEllesmerePetBar(pet.Health) end
        if not live.any then return end
        -- Ellesmere builds its buttons after the roster event: look again shortly after too.
        raidDirty = true
        if raidOn and C_Timer and C_Timer.After then C_Timer.After(.5, RaidLater) end
        Paint('sync')
        return
    end
    if not live.any then return end
    if BATCHED[event] then
        -- Threat, faction and target changes arrive from every mob in a fight. A plate repaints
        -- on its own token's event (the target/focus token fires too); the rest share one repaint.
        if type(unit)~='string' or (issecretvalue and issecretvalue(unit)) then return end
        if unit:find('^nameplate') then dirtyPlates[unit]=true; platesQueued=true
        elseif unit=='player' then
            -- F1.B11-RP-2: faction, everything; target (PLAYER_TARGET_CHANGED painted already), the two target
            -- frames once more; threat, the frames that can show an enemy. Both, new plates.
            if event=='UNIT_FACTION' then queued=true
            else
                if event=='UNIT_TARGET' then dirtyUnits.target,dirtyUnits.targettarget=true,true
                else for u in pairs(mine.enemy) do dirtyUnits[u]=true end end
                unitsQueued,mine.newPlates=true,true
            end
        -- Only units we draw (review U1): raid and party threat/target traffic arrives every frame.
        elseif unit=='pet' or unit=='target' or unit=='focus' or unit=='targettarget' or unit:find('^boss') then
            dirtyUnits[unit]=true; unitsQueued=true
            local of=mine.of[unit]
            if of then dirtyUnits[of]=true end
        else return end
        FHK.Driver(QUEUE_JOB, QueueTick, .1)
        return
    end
    if event == 'PLAYER_TARGET_CHANGED' then Paint('event', mine.TargetUnits()); mine.Plates(true) else Paint('event') end
    -- A target, focus or fight wakes a resting sweep now (P360-02), not at its next 1 s tick.
    if sweepRate and SweepRate() ~= sweepRate then ArmSweep() end
end
-- The boot: once at login (the frame preview, the text install, the subscriptions above).
FHK.On('PLAYER_LOGIN', BOOT, function(event) FHK.Off('PLAYER_LOGIN', BOOT); OnEvent(event) end)
-- The options panel open keeps a settings sync running on the 0.25 s ticker, so a setting changed
-- there (ours or Ellesmere's) shows at once; closing it lets everything sleep again.
if type(EUI.RegisterOnShow) == 'function' then pcall(EUI.RegisterOnShow, EUI, function() optionsOpen = true; Recompute() end) end
if type(EUI.RegisterOnHide) == 'function' then pcall(EUI.RegisterOnHide, EUI, function() optionsOpen = false; Recompute() end) end
end
-- The Target of Target row (review C7) for COLOUR AND TEXT REFINEMENTS: the toggle with the
-- two shared colours as swatches (they also colour the nameplate edges) and a cog for the
-- pet half. Swatches grey out with the reason while their part is off (review C9).
local function DB() if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end return FHKEllesmereDB end
local function Repaint() if FHK.SyncEllesmereUnitRefinements then FHK.SyncEllesmereUnitRefinements() end end
local function SharedSwatch(key, tip, off, why)
    local fallback = key == 'aggroPet' and DEFAULT_RGB.petGreen or DEFAULT_RGB.gold
    return {tooltip=tip, hasAlpha=false, disabled=off, disabledTooltip=why,
        getValue=function()
            -- LT-052 (F4.RR-19): until On You is saved the bar draws the healthMid sunflower
            -- (TargetOfTargetFill), so the swatch shows that color, not the aggroYou token.
            local saved = key == 'aggroYou' and DB().hunterColors
            local c = (key == 'aggroYou' and not (type(saved) == 'table' and type(saved.aggroYou) == 'table'))
                and Token('healthMid', DEFAULT_RGB.sunflower) or Token(key, fallback)
            return c[1], c[2], c[3], 1
        end,
        setValue=function(r, g, b)
            if not (PublicNumber(r) and PublicNumber(g) and PublicNumber(b)) then return end
            local db = DB()
            if type(db.hunterColors) ~= 'table' then db.hunterColors = {} end
            db.hunterColors[key] = {r, g, b}
            if FHK.ApplyEllesmereHunterColours then FHK.ApplyEllesmereHunterColours() else Repaint() end
        end}
end
function FHK.AddEllesmereTargetOfTargetRow(Row)
    local OFF = 'Gold Target of Target on You'
    local off = function() return not On('totOnYou') end
    local petOff = function() return off() or DB().totOnPet == false end
    local petWhy = function() return off() and OFF or 'Green When On Your Pet' end
    local toggle = {type='toggle', text=OFF,
        tooltip='While an enemy target attacks you, the target of target bar turns the On You color (sunflower gold, the 50 % health color, until you pick one with the swatch). While it attacks your pet or summoned minion, the bar turns the On Pet color (green). A neutral enemy that attacks you or your pet also takes the Ellesmere hostile color on its unit frame.',
        getValue=function() return On('totOnYou') end,
        setValue=function(v) DB().totOnYou = v; Repaint() end,
        swatches={SharedSwatch('aggroYou', 'On You Color', off, OFF),
            SharedSwatch('aggroPet', 'On Pet Color (shared with the nameplate edge)', petOff, petWhy)},
        cog={title='Target of Target', disabled=off, disabledTooltip=OFF, rows={
            {type='toggle', label='Green When On Your Pet', tooltip='Off: only attacks on you change the bar.',
                get=function() return DB().totOnPet ~= false end, set=function(v) DB().totOnPet = v; Repaint() end}}}}
    Row(toggle, EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''})
    -- Its look reset (RU-B12-01): the On You and On Pet colors (the pet nameplate edge shares On Pet) and Green When
    -- On Your Pet back on; the toggle stays.
    return function()
        local saved = DB().hunterColors
        if type(saved) == 'table' then saved.aggroYou, saved.aggroPet = nil, nil end
        DB().totOnPet = nil
        if FHK.ApplyEllesmereHunterColours then FHK.ApplyEllesmereHunterColours() else Repaint() end
    end
end
-- Resource text extras on our Unit Frames page (suite review SC-2; compliance 2026-10-06;
-- overlap audit G9, 2026-10-07): only what Ellesmere does not have. Its Power Text already
-- shows Value | %, so the power row is one Percent First toggle per frame. Ellesmere's own
-- profile keeps its value, so an export, or a player without the companion, still reads correctly.
local function UnitProfile(key)
    local ns = UFNS()
    local p = ns and ns.db and ns.db.profile
    local s = type(p) == 'table' and p[key]
    return type(s) == 'table' and s or nil
end
local PERCENT_FIRST_WHY = 'Power Text (Ellesmere Unit Frames, this frame)'
local PERCENT_FIRST_FRAMES = {'player', 'target', 'focus', 'pet'}
local PERCENT_FIRST_LABELS = {player='Player', target='Target', focus='Focus', pet='Pet'}
local function PercentFirstOn(key)
    local t = VariantStore()
    local u = t and t[key]
    return type(u) == 'table' and u.powerText == 'perppnum' or false
end
local function SetPercentFirst(key, on) SetTextVariant(key, 'powerText', on and 'perppnum' or nil) end
FHK.EllesmerePercentFirstOn = PercentFirstOn
-- One toggle row config per frame, for this page and for A's COLOR AND TEXT section.
function FHK.EllesmerePercentFirstConfig(key, unitName)
    local off = function()
        local s = UnitProfile(key)
        return not s or not s.powerPercentText or s.powerPercentText == 'none'
    end
    return {type='toggle', text=(unitName or PERCENT_FIRST_LABELS[key] or 'Player') .. ' Power Text Percent First',
        tooltip='Shows this frame\'s power text as percent then value (85% | 18.2K), whatever format Ellesmere\'s Power Text uses. Ellesmere keeps its own setting.',
        disabled=off, disabledTooltip=PERCENT_FIRST_WHY,
        getValue=function() return PercentFirstOn(key) end,
        setValue=function(v) SetPercentFirst(key, v == true); Repaint() end}
end
-- The four frames as rows, Ellesmere's own "Apply to: All | Multiple" on the Player row when its
-- public widget is present (EllesmereUI.BuildSyncIcon, as on its Unit Frames page).
function FHK.AddEllesmerePercentFirstRows(Row)
    local prebuild = EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() or false
    local cfgs = {}
    for i, key in ipairs(PERCENT_FIRST_FRAMES) do cfgs[i] = FHK.EllesmerePercentFirstConfig(key) end
    local first = Row(cfgs[1], cfgs[2])
    Row(cfgs[3], cfgs[4])
    -- No text style rows of our own (overlap audit G9, 2026-10-07): the Percent First text is
    -- Ellesmere's Power Text in another order, so its size, color and position are Ellesmere's own
    -- POWER BAR rows (Power Text, Text Position, Text Color). The old percentFirstText values stay saved.
    if prebuild or type(EUI.BuildSyncIcon) ~= 'function' then return end
    local region = FHK.EUIField(first, '_leftRegion')
    if not region then return end
    pcall(EUI.BuildSyncIcon, {region=region,
        tooltip='Apply Player Power Text Percent First to all frames',
        isSynced=function()
            local on = PercentFirstOn('player')
            for _, key in ipairs(PERCENT_FIRST_FRAMES) do if PercentFirstOn(key) ~= on then return false end end
            return true
        end,
        onClick=function()
            local on = PercentFirstOn('player')
            for _, key in ipairs(PERCENT_FIRST_FRAMES) do SetPercentFirst(key, on) end
            Repaint()
            if EUI.RefreshPage then pcall(EUI.RefreshPage, EUI) end
        end,
        multiApply={elementKeys=PERCENT_FIRST_FRAMES, elementLabels=PERCENT_FIRST_LABELS,
            getCurrentKey=function() return 'player' end,
            onApply=function(checked)
                local on = PercentFirstOn('player')
                for _, key in ipairs(checked or {}) do if PERCENT_FIRST_LABELS[key] then SetPercentFirst(key, on) end end
                Repaint()
                if EUI.RefreshPage then pcall(EUI.RefreshPage, EUI) end
            end}})
end
function FHK.AddEllesmereUnitTextVariantRows(Row)
    local ns = UFNS()
    local p = ns and ns.db and ns.db.profile
    local blank = EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''}
    if type(p) ~= 'table' then
        Row({type='label', text='Needs Ellesmere Unit Frames'}, blank)
        return
    end
    if not (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) then MigrateTextVariants(ns) end
    -- Percent First per frame (patch 2 A6), the one extra Ellesmere's Power Text lacks. The Both Values
    -- rows are gone (overlap audit G9, 2026-10-07): Ellesmere 9.3.9's health text slots no longer offer
    -- resource values, and its Power Text shows Value | % itself. A pair saved earlier still draws while
    -- Ellesmere's slot keeps its Resource # or %; any other value picked there ends it (no data loss).
    FHK.AddEllesmerePercentFirstRows(Row)
end
-- The Dark Mode Health Line row (Unit Frames > COLOR AND TEXT REFINEMENTS): toggle, thickness
-- and opacity in the cog (full control standard, 2026-10-06). Returns its look reset (RU-B12-01).
function FHK.AddEllesmereDarkLineRow(Row)
    local off = function() return not On('darkHealthLine') end
    local function Slider(label, key, min, max, step, tip, scale)
        scale = scale or 1
        return {type='slider', label=label, min=min, max=max, step=step, tooltip=tip,
            get=function() return math.floor(DarkLineStyle()[key] * scale + .5) end,
            set=function(v) if PublicNumber(v) then DarkLineStyle()[key] = v / scale; darkLineChecked = nil; Repaint() end end}
    end
    Row({type='toggle', text='Dark Mode Health Line',
        tooltip='In Dark Mode, a thin line along the top of the remaining health shows the amount and turns gold, orange and red with the health number.',
        getValue=function() return On('darkHealthLine') end,
        setValue=function(v) DB().darkHealthLine = v == true; Repaint() end,
        cog={title='Dark Mode Health Line', disabled=off, disabledTooltip='Dark Mode Health Line', rows={
            Slider('Thickness', 'thickness', 1, 6, 1, 'Line thickness in pixels.'),
            Slider('Opacity', 'opacity', 10, 100, 1, 'Opacity of the line, in percent.', 100)}},
        preview=PreviewEye('darkLine', 'Preview the health line on your unit frames, also outside Dark Mode', off, 'Dark Mode Health Line')},
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''})
    -- The line thickness and opacity back; the toggle stays.
    return function() DB().darkLine = nil; darkLineChecked = nil; Repaint() end
end
do -- row builders and the live header (main chunk local limit)
-- Loot Icon Replaces 0% (full control standard, coverage matrix U05): the toggle with its cog
-- (icon size, opacity), move icon (offsets) and eye. Agent A wires this in place of the plain
-- toggle in COLOR AND TEXT REFINEMENTS. Returns its look reset (RU-B12-01).
local function LookSlider(key, label, field, min, max, step, scale, tip)
    scale = scale or 1
    return {type='slider', label=label, min=min, max=max, step=step, tooltip=tip,
        get=function() return math.floor(Look(key)[field] * scale + .5) end,
        set=function(v) if PublicNumber(v) and v == v then Look(key)[field] = v / scale; lookChecked[key] = nil; Repaint() end end}
end
function FHK.AddEllesmereLootInHealthRow(Row)
    local WHY = 'Loot Icon Replaces 0%'
    local off = function() return not On('lootInHealthText') end
    local toggle = {type='toggle', text=WHY,
        tooltip='On a dead unit you can loot or skin, the loot bag or skinning icon takes the place of the 0% health text: white within reach, dim when farther away. Uses the Loot Icons setting under Nameplates. The cog sets its size and opacity, the move icon its position.',
        getValue=function() return On('lootInHealthText') end,
        setValue=function(v) DB().lootInHealthText = v == true; Repaint() end,
        cog={title=WHY, disabled=off, disabledTooltip=WHY, rows={
            LookSlider('lootHealthIcon', 'Icon Size', 'size', 0, 40, 1, nil, 'Width and height of the icon, in pixels. 0 sizes it to the health text it replaces.'),
            LookSlider('lootHealthIcon', 'Opacity', 'opacity', 10, 100, 1, 100, 'Opacity of the icon, in percent of its ready and not-ready opacity.')}},
        move={title=WHY .. ' Position', disabled=off, disabledTooltip=WHY, rows={
            LookSlider('lootHealthIcon', 'X Offset', 'x', -100, 100, 1, nil, 'Moves the icon left or right from the text it replaces, in pixels.'),
            LookSlider('lootHealthIcon', 'Y Offset', 'y', -100, 100, 1, nil, 'Moves the icon up or down from the text it replaces, in pixels.')}},
        preview=PreviewEye('lootHealth', 'Preview the loot bag on your player and target frames', off, WHY)}
    Row(toggle, EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''})
    -- The icon size and opacity back; the toggle and the position (X / Y Offset) stay (P4).
    return function()
        local s = DB().lootHealthIcon
        if type(s) == 'table' then s.size, s.opacity = nil, nil end
        lookChecked.lootHealthIcon = nil; Repaint()
    end
end
-- Pet Combat Icon (matrix P06): toggle, size and opacity cog, offsets in the move icon, the eye,
-- and its own Reset. Its look follows Ellesmere's combat indicator on the player frame.
function FHK.EllesmerePetCombatConfig()
    local WHY = 'Pet Combat Icon'
    local off = function() return not On('petCombatIcon') end
    local function Num(label, key, default, min, max, scale, tip)
        scale = scale or 1
        return {type='slider', label=label, min=min, max=max, step=1, tooltip=tip,
            get=function() return Setting(key, default, min / scale, max / scale) * scale end,
            set=function(v) if PublicNumber(v) then DB()[key] = v / scale; Repaint() end end}
    end
    return {type='toggle', text=WHY,
        tooltip='Shows the combat icon beside your pet frame while your pet is in combat, matching the player frame icon (the style and color of the Ellesmere Combat Indicator).',
        getValue=function() return On('petCombatIcon') end,
        setValue=function(v) DB().petCombatIcon = v == true; Repaint() end,
        cog={title=WHY, disabled=off, disabledTooltip=WHY, rows={
            Num('Size', 'petCombatSize', PET_COMBAT_SIZE, 8, 32, nil, 'Size of the pet combat icon, in pixels.'),
            {type='slider', label='Opacity', min=10, max=100, step=1, tooltip='How opaque the pet combat icon is, in percent. 100 is fully solid.',
                get=function() return Setting('petCombatOpacity', 100, 10, 100) end,
                set=function(v) if PublicNumber(v) then DB().petCombatOpacity = v; Repaint() end end}}},
        move={title=WHY .. ' Position', disabled=off, disabledTooltip=WHY, rows={
            Num('X Offset', 'petCombatX', -4, -200, 200, nil, 'Horizontal offset from the pet frame.'),
            Num('Y Offset', 'petCombatY', 0, -200, 200, nil, 'Vertical offset from the pet frame.')}},
        preview=PreviewEye('petCombat', 'Preview the pet combat icon (your pet must be out)', off, WHY)}
end
-- The row alone: PET HAPPINESS AND COMBAT's one section Reset (RefinementOptions, H-41) restores its size
-- and opacity and keeps the icon's on/off and position.
function FHK.AddEllesmerePetCombatRow(Row)
    Row(FHK.EllesmerePetCombatConfig(), EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label', text=''})
end
function FHK.ResetEllesmerePetCombatLook()
    local d = DB()
    d.petCombatSize, d.petCombatOpacity = nil, nil
    Repaint()
end

-- Unit Frames > Frame Cues live header (G8, agent V, 2026-10-07): Ellesmere's own Unit Frames
-- header layout. A unit dropdown (Player / Target / Target of Target / Focus / Pet; a per-character
-- view setting) above one large sample frame in the player's own Ellesmere look: frame and bar
-- sizes, health fill and background, power bar and Power Text, the cast bar, buff and debuff icons,
-- the portrait and the frame border. The look is read only, through Ellesmere's public
-- EllesmereUI.GetActiveProfileData() (profile.addons.EllesmereUIUnitFrames) and its public texture,
-- font, color, number and border helpers; a missing key falls back to Ellesmere's shipped defaults.
-- Our overlays are painted on it from the current settings: Health Text Colors and the Dark Mode
-- Health Line, Flee Mark and Execute Mark (target), Loot Icon Replaces 0% (the target shows dead while
-- its eye is on), Gold Target of Target, Damage Flash, the
-- Pet Combat Icon, Percent First, the PvP Flag Timer and the Target Quest Mark (target). Repainted on
-- every page refresh and on an eye; nothing while the search prebuilds. Not mirrored (Ellesmere internals or rarely used): Dynamic
-- Health Color, gradients, reverse and vertical fills, 3D and class portraits, the Blizzard and
-- Classic frame styles, absorbs and heal prediction, class power pips, the bottom text bar, the extra
-- text, raid / leader / elite markers and aura growth and spacing options.
-- Its own function: the main chunk is near Lua's 200-locals limit.
(function()
local UF_NAMES = {player='Player', target='Target', targettarget='Target of Target', focus='Focus', pet='Pet'}
local UF_ORDER = {'player', 'target', 'targettarget', 'focus', 'pet'}
local DD_TOP, DD_H, DD_W, PAD = 20, 34, 350, 16
-- Ellesmere's shipped defaults (EllesmereUIUnitFrames.lua) for a key the profile lacks.
local UF_D = {frameWidth=181, healthHeight=46, powerHeight=6, powerPosition='below', powerX=0, powerY=-4, powerWidth=0,
    powerPercentText='none', powerTextFormat='perpp', powerPercentSize=9, powerPercentX=0, powerPercentY=0,
    healthBarOpacity=90, customBgAlpha=100, powerBarOpacity=100, customPowerBgAlpha=100, healthClassColored=true,
    leftTextContent='name', rightTextContent=EUI.IS_FOREVER == true and 'perhp' or 'both', centerTextContent='none',
    borderSize=1, buffSize=22, maxBuffs=4, buffAnchor='topleft', debuffSize=22, maxDebuffs=10, debuffAnchor='none',
    castbarHeight=14, playerCastbarHeight=14, combatIndicatorStyle='class', combatIndicatorPosition='healthbar',
    combatIndicatorSize=22, combatIndicatorX=0, combatIndicatorY=0, castSpellNameSize=11, castDurationSize=10}
local UF_MINI = {frameWidth=101, healthHeight=25, healthClassColored=false, rightTextContent='none'}
local UF_UNIT_D = {targettarget=UF_MINI, pet=UF_MINI, focus={frameWidth=160, healthHeight=34, rightTextContent='perhp'},
    target={combatIndicatorStyle='none'}}
-- Sample spells (class-neutral group buffs and debuffs; the player's own class spell on its cast bar).
local BUFF_IDS, DEBUFF_IDS = {1126, 1243, 1459}, {7386, 1130, 702, 772}
local CAST_IDS = {HUNTER=19434, MAGE=133, WARLOCK=686, PRIEST=2050, DRUID=5185, SHAMAN=403, PALADIN=635, WARRIOR=1464, ROGUE=408}
local function Call(fn, ...)
    if type(fn) ~= 'function' then return end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
-- The player's unit frame profile, read only (nil when Ellesmere or the profile is absent).
local function UFProfile()
    local data = Call(EUI.GetActiveProfileData)
    local p = type(data) == 'table' and type(data.addons) == 'table' and data.addons.EllesmereUIUnitFrames
    return type(p) == 'table' and p or nil
end
FHK.EllesmereFramePreviewProfile = UFProfile
local function Val(s, unit, key)
    local v = s and s[key]
    if v ~= nil and Plain(v) then return v end
    local u = UF_UNIT_D[unit]
    if u and u[key] ~= nil then return u[key] end
    return UF_D[key]
end
local function Num(s, unit, key, lo, hi)
    local v = Val(s, unit, key)
    if not PublicNumber(v) or v ~= v then
        v = UF_UNIT_D[unit] and UF_UNIT_D[unit][key]
        if not PublicNumber(v) then v = UF_D[key] or 0 end
    end
    return math.max(lo, math.min(hi, v))
end
local function RGB(c, r, g, b)
    if type(c) == 'table' and PublicNumber(c.r) and PublicNumber(c.g) and PublicNumber(c.b) then return c.r, c.g, c.b end
    return r, g, b
end
-- The unit the header shows (per character: an options window view, like Ellesmere's own pick).
local function PreviewUnit()
    local v = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB.framePreviewUnit or nil
    return UF_NAMES[v] and v or 'player'
end
FHK.EllesmereFramePreviewUnit = PreviewUnit
local repaint -- the live header's repaint (latest build only)
function FHK.SetEllesmereFramePreviewUnit(v)
    if not UF_NAMES[v] then return false end
    if type(FHKEllesmereDB) ~= 'table' then FHKEllesmereDB = {} end
    FHKEllesmereDB.framePreviewUnit = v
    if repaint then repaint(true) end
    return true
end
function FHK.RepaintEllesmereFramePreview() if repaint then repaint(false) end end
local function UFFont(fs, size)
    local path = Call(EUI.GetFontPath, 'unitFrames')
    local flags = Call(EUI.GetFontOutlineFlag, 'unitFrames')
    fs:SetFont(type(path) == 'string' and path or EUI.EXPRESSWAY or 'Fonts\\FRIZQT__.TTF', size, type(flags) == 'string' and flags or 'OUTLINE')
end
-- Ellesmere's bar texture list (public), SharedMedia keys through its public resolver.
local function BarTexture(key)
    if type(key) ~= 'string' or key == '' or key == 'none' then return nil end
    if key == 'blizzard' then return 'Interface\\TargetingFrame\\UI-StatusBar' end
    local tex = Call(EUI.BuildBarTextureTables, true)
    local path = type(tex) == 'table' and tex[key] or Call(EUI.ResolveTexturePath, type(tex) == 'table' and tex or nil, key, nil)
    return type(path) == 'string' and path or nil
end
local function Fill(tex, path, r, g, b, a)
    if path then tex:SetTexture(path); tex:SetVertexColor(r, g, b, 1) else tex:SetColorTexture(r, g, b, 1) end
    tex:SetAlpha(a or 1)
end
local function ClassRGB()
    local _, cls = Call(UnitClass, 'player')
    local colors = rawget(_G, 'CUSTOM_CLASS_COLORS') or rawget(_G, 'RAID_CLASS_COLORS')
    local c = type(colors) == 'table' and type(cls) == 'string' and colors[cls]
    return RGB(type(c) == 'table' and c or nil, 37/255, 193/255, 29/255)
end
local function PowerRGB(unit)
    local _, token = Call(UnitPowerType, unit == 'pet' and 'pet' or 'player')
    if not (Plain(token) and type(token) == 'string') then token = 'MANA' end
    local info = Call(EUI.GetPowerColor, token)
    if type(info) ~= 'table' then info = Call(EUI.GetPowerColor, 'MANA') end
    return RGB(type(info) == 'table' and info or nil, 0, 0, 1)
end
local function SpellIcon(id)
    local t = Call(C_Spell and C_Spell.GetSpellTexture, id)
    if t == nil then t = Call(rawget(_G, 'GetSpellTexture'), id) end
    return (type(t) == 'number' or type(t) == 'string') and Plain(t) and t or 134400
end
local function Abbrev(n)
    local s = Call(EUI.AbbreviateNumber, n)
    return type(s) == 'string' and s or tostring(math.floor(n + .5))
end
-- Health # Short in the sample: from 1,000 up, one decimal cut (not rounded), a zero decimal dropped, K / M / B
-- (Ellesmere's own rule, 9.5.4@3a3b059f EUI_UnitFrames_Text.lua:295-301; our own code, the sample only).
local SHORT_BANDS = {{1e9, 'B'}, {1e6, 'M'}, {1e3, 'K'}}
local function ShortHealth(n)
    for _, b in ipairs(SHORT_BANDS) do
        if n >= b[1] then
            local v = math.floor(n / b[1] * 10) / 10
            return (v == math.floor(v) and tostring(math.floor(v)) or string.format('%.1f', v)) .. b[2]
        end
    end
    return tostring(math.floor(n + .5))
end
local function Sample(unit)
    local smp = {hp = unit == 'player' and .45 or unit == 'target' and .18 or unit == 'pet' and .8 or .7, pp = .85}
    local function Str(v, fallback) return Plain(v) and type(v) == 'string' and v ~= '' and v or fallback end
    local me = Str(Call(UnitName, 'player'), 'Player')
    smp.name = unit == 'target' and 'Ogre Mage' or unit == 'focus' and 'Satyr' or
        unit == 'pet' and Str(Call(UnitName, 'pet'), 'Wolf') or me -- the target of target is you
    local lvl, hp, pp = Call(UnitLevel, 'player'), Call(UnitHealthMax, 'player'), Call(UnitPowerMax, 'player')
    smp.level = PublicNumber(lvl) and lvl > 0 and tostring(lvl) or '60'
    smp.maxHP = PublicNumber(hp) and hp > 0 and hp or 1000
    smp.maxPP = PublicNumber(pp) and pp > 0 and pp or 100
    -- The Loot Icon eye shows the target dead, its 0% replaced by the loot bag.
    if unit == 'target' and previews.lootHealth and On('lootInHealthText') then smp.hp, smp.dead = 0, true end
    return smp
end
-- Health texts take Health Text Colors; 'text' ones (Health # / Max #) are not health alone, so Loot Icon Replaces 0%
-- leaves them, as LootTextZone does in game (its max is another piece).
local HEALTH_CONTENT = {perhp=true, perhpnosign=true, curhpshort=true, healthshort=true, curmaxhp='text', perhpnum=true, perhpnumdash=true, both=true, bothdash=true}
local function Content(c, smp)
    local cur, pct = Abbrev(smp.maxHP * smp.hp), tostring(math.floor(smp.hp * 100 + .5))
    local pcur, ppct = Abbrev(smp.maxPP * smp.pp), tostring(math.floor(smp.pp * 100 + .5))
    if c == 'name' then return smp.name
    elseif c == 'nametotarget' then return smp.name .. ' > Target'
    elseif c == 'targetname' then return 'T: Target'
    elseif c == 'level' then return smp.level
    elseif c == 'levelname' then return smp.level .. ' | ' .. smp.name
    elseif c == 'namelevel' then return smp.name .. ' | ' .. smp.level
    elseif c == 'perhp' then return pct .. '%'
    elseif c == 'perhpnosign' then return pct
    elseif c == 'curhpshort' then return cur
    elseif c == 'healthshort' then return ShortHealth(smp.maxHP * smp.hp)
    elseif c == 'curmaxhp' then return cur .. ' / ' .. Abbrev(smp.maxHP)
    elseif c == 'perhpnum' then return pct .. '% | ' .. cur
    elseif c == 'perhpnumdash' then return pct .. '% - ' .. cur
    elseif c == 'both' then return cur .. ' | ' .. pct .. '%'
    elseif c == 'bothdash' then return cur .. ' - ' .. pct .. '%'
    elseif c == 'perpp' then return ppct .. '%'
    elseif c == 'curpp' then return pcur
    elseif c == 'curhp_curpp' then return cur .. ' | ' .. pcur
    elseif c == 'perhp_perpp' then return pct .. '% | ' .. ppct .. '%'
    elseif c == 'group' then return '3' end
    return ''
end
-- One region per key, created once and reused by every repaint.
local function Tex(st, key, parent, layer, sub)
    local t = st.pool[key]
    if not t then t = (parent or st.stage):CreateTexture(nil, layer or 'ARTWORK', nil, sub); st.pool[key] = t end
    t:Show()
    return t
end
local function Txt(st, key, parent)
    local t = st.pool[key]
    if not t then t = (parent or st.texts):CreateFontString(nil, 'OVERLAY'); st.pool[key] = t end
    t:Show()
    return t
end
local function Box(st, key, parent, level)
    local f = st.pool[key]
    if not f then
        f = CreateFrame('Frame', nil, parent or st.stage); st.pool[key] = f
        if level and f.SetFrameLevel then f:SetFrameLevel(((parent or st.stage).GetFrameLevel and (parent or st.stage):GetFrameLevel() or 1) + level) end
    end
    f:Show()
    return f
end
local EDGES = {{'Top', 'TOPLEFT', 'TOPRIGHT', true}, {'Bottom', 'BOTTOMLEFT', 'BOTTOMRIGHT', true},
    {'Left', 'TOPLEFT', 'BOTTOMLEFT', false}, {'Right', 'TOPRIGHT', 'BOTTOMRIGHT', false}}
-- A frame's border in Ellesmere's own style (public ApplyBorderStyle), else a plain pixel edge.
local function Border(st, key, frame, size, r, g, b, a, texKey, s)
    local bf = Box(st, key, frame, 5)
    bf:ClearAllPoints(); bf:SetAllPoints(frame)
    if type(EUI.ApplyBorderStyle) == 'function' and EUI.PP then
        local px = Call(EUI.BorderPx, s and s.borderSizePx, size, texKey)
        local ok = pcall(EUI.ApplyBorderStyle, bf, size, r, g, b, a, texKey, s and s.borderTextureOffset, s and s.borderTextureOffsetY,
            s and s.borderTextureShiftX, s and s.borderTextureShiftY, 'unitframes', size, nil, px)
        if ok then if size <= 0 and (texKey == nil or texKey == 'solid') then bf:Hide() end return end
    end
    for _, edge in ipairs(EDGES) do
        local e = Tex(st, key .. edge[1], bf, 'OVERLAY', 7)
        e:ClearAllPoints(); e:SetPoint(edge[2], bf, edge[2], 0, 0); e:SetPoint(edge[3], bf, edge[3], 0, 0)
        if edge[4] then e:SetHeight(size) else e:SetWidth(size) end
        e:SetColorTexture(r, g, b, a); e:SetShown(size > 0)
    end
end
-- Aura rows: the buffs and debuffs Ellesmere would draw, a few sample icons each.
local function AuraRows(s, unit)
    local rows = {}
    local mini = unit == 'targettarget' or unit == 'pet'
    if Val(s, unit, 'showBuffs') == true then
        rows[#rows + 1] = {ids = BUFF_IDS, n = math.min(3, Num(s, unit, 'maxBuffs', 0, 40)), size = Num(s, unit, 'buffSize', 8, 64),
            anchor = Val(s, unit, 'buffAnchor'), x = Num(s, unit, 'buffOffsetX', -50, 50), y = Num(s, unit, 'buffOffsetY', -50, 50)}
    end
    local da = not mini and Val(s, unit, 'debuffAnchor') or 'none'
    if da ~= 'none' then
        rows[#rows + 1] = {ids = DEBUFF_IDS, n = math.min(4, Num(s, unit, 'maxDebuffs', 0, 40)), size = Num(s, unit, 'debuffSize', 8, 64),
            anchor = da, x = Num(s, unit, 'debuffOffsetX', -50, 50), y = Num(s, unit, 'debuffOffsetY', -50, 50)}
    end
    local stack = {}
    for _, r in ipairs(rows) do
        r.stack = stack[r.anchor] or 0
        if r.n > 0 then stack[r.anchor] = r.stack + r.size + 2 end
    end
    return rows, math.max(stack.topleft or 0, stack.topright or 0), math.max(stack.bottomleft or 0, stack.bottomright or 0),
        stack.left or 0, stack.right or 0
end
-- The geometry of the picked unit's frame, in the frame's own pixels.
local function Layout(p, s, unit)
    local L = {}
    local mini = unit == 'targettarget' or unit == 'pet'
    -- Mini frames draw no power bar, except WoW Forever's pet (it has power there).
    local noPower = mini and not (unit == 'pet' and EUI.IS_FOREVER == true)
    L.fw, L.hh = Num(s, unit, 'frameWidth', 20, 600), Num(s, unit, 'healthHeight', 4, 200)
    L.pos = noPower and 'none' or Val(s, unit, 'powerPosition')
    L.ph = L.pos == 'none' and 0 or Num(s, unit, 'powerHeight', 0, 100)
    L.attached = L.pos == 'below' or L.pos == 'above'
    L.barH = L.hh + (L.attached and L.ph or 0)
    local style = s and s.portraitStyle or p and p.portraitStyle or 'attached'
    local supported = s and (s.showPortrait ~= nil or s.portraitMode ~= nil)
    L.pw = (supported and s.showPortrait ~= false and style == 'attached') and L.barH or 0
    L.side = (unit == 'target' or unit == 'targettarget') and 'right' or 'left'
    L.totalW = L.fw + L.pw
    local ch = 0
    if unit == 'player' then
        if Val(s, unit, 'showPlayerCastbar') == true then ch = Num(s, unit, 'playerCastbarHeight', 0, 80); if ch <= 0 then ch = 14 end end
    elseif unit == 'target' or unit == 'focus' then
        if Val(s, unit, 'showCastbar') ~= false then ch = Num(s, unit, 'castbarHeight', 0, 80) end
    end
    -- A cast bar moved away from the frame leaves no strip below it (Ellesmere's public check).
    if ch > 0 and type(EUI.UF_CastbarBelowFrame) == 'function' then
        local ok, below = pcall(EUI.UF_CastbarBelowFrame, unit)
        if ok and below == false then ch = 0 end
    end
    L.ch = ch
    L.py = Num(s, unit, 'powerY', -200, 200)
    L.detTop = L.pos == 'detached_top' and L.ph > 0 and math.max(0, L.ph + 15 + L.py) or 0
    L.detBottom = L.pos == 'detached_bottom' and L.ph > 0 and math.max(0, L.ph + 15 - L.py) or 0
    L.rows, L.auraTop, L.auraBottom, L.auraLeft, L.auraRight = AuraRows(s, unit)
    return L
end
-- Health fill and background colours, as Ellesmere's preview picks them.
local function HealthRGB(p, s, unit)
    if p and p.darkTheme == true then
        local r, g, b, a = Call(EUI.GetDarkModeFill)
        local br, bg, bb, ba = Call(EUI.GetDarkModeBg)
        return r or .2, g or .2, b or .2, a or 1, br or .067, bg or .067, bb or .067, ba or 1
    end
    local r, g, b
    if Val(s, unit, 'healthClassColored') == true then r, g, b = ClassRGB()
    elseif type(s and s.customFillColor) == 'table' then r, g, b = RGB(s.customFillColor, .8, .2, .2)
    elseif unit == 'player' then r, g, b = ClassRGB()
    elseif unit == 'pet' then r, g, b = 37/255, 193/255, 29/255
    else r, g, b = .8, .2, .2 end
    local br, bg, bb
    if s and s.bgClassColored then br, bg, bb = ClassRGB() else br, bg, bb = RGB(s and s.customBgColor, 17/255, 17/255, 17/255) end
    return r, g, b, Num(s, unit, 'healthBarOpacity', 0, 100) / 100, br, bg, bb, Num(s, unit, 'customBgAlpha', 0, 100) / 100
end
local function PaintBars(st, p, s, unit, L, smp)
    local stage = st.stage
    local fill = BarTexture(s and s.healthBarTexture or p and p.healthBarTexture or 'none')
    -- Portrait (2D, attached): a dark square with the player's portrait.
    local portrait = Box(st, 'portrait', stage)
    if L.pw > 0 then
        portrait:ClearAllPoints(); portrait:SetPoint('TOPLEFT', stage, 'TOPLEFT', L.x0 + (L.side == 'left' and 0 or L.fw), -L.y0); portrait:SetSize(L.pw, L.barH)
        Tex(st, 'portraitBg', portrait, 'BACKGROUND'):SetAllPoints(portrait); st.pool.portraitBg:SetColorTexture(.082, .082, .082, 1)
        local art = Tex(st, 'portraitArt', portrait, 'ARTWORK'); art:SetAllPoints(portrait)
        local setPortrait = rawget(_G, 'SetPortraitTexture')
        if type(setPortrait) == 'function' then pcall(setPortrait, art, 'player') end
        if art.SetTexCoord then art:SetTexCoord(.15, .85, .15, .85) end
    else portrait:Hide() end
    -- Health bar.
    local health = Box(st, 'health', stage)
    health:ClearAllPoints()
    health:SetPoint('TOPLEFT', stage, 'TOPLEFT', L.x0 + (L.side == 'left' and L.pw or 0), -(L.y0 + (L.pos == 'above' and L.ph or 0)))
    health:SetSize(L.fw, L.hh)
    local r, g, b, a, br, bg, bb, ba = HealthRGB(p, s, unit)
    -- Gold Target of Target (ours): the bar of a target attacking you.
    if unit == 'targettarget' and On('totOnYou') then
        local saved = type(FHKEllesmereDB) == 'table' and FHKEllesmereDB.hunterColors
        r, g, b = ReadableFill(type(saved) == 'table' and type(saved.aggroYou) == 'table' and Token('aggroYou', DEFAULT_RGB.gold) or Token('healthMid', DEFAULT_RGB.sunflower))
        st.totGold = true
    else st.totGold = false end
    local w = math.floor(L.fw * smp.hp + .5)
    local base = Tex(st, 'healthBase', health, 'BACKGROUND', -1); base:SetAllPoints(health); base:SetColorTexture(.1, .1, .1, .75)
    local empty = Tex(st, 'healthEmpty', health, 'BACKGROUND')
    empty:ClearAllPoints(); empty:SetPoint('TOPLEFT', health, 'TOPLEFT', w, 0); empty:SetPoint('BOTTOMRIGHT', health, 'BOTTOMRIGHT', 0, 0)
    empty:SetColorTexture(br, bg, bb, 1); empty:SetAlpha(ba)
    local hf = Tex(st, 'healthFill', health, 'ARTWORK')
    hf:ClearAllPoints(); hf:SetPoint('TOPLEFT', health, 'TOPLEFT', 0, 0); hf:SetPoint('BOTTOMLEFT', health, 'BOTTOMLEFT', 0, 0); hf:SetWidth(math.max(1, w))
    Fill(hf, fill, r, g, b, a); hf:SetShown(w > 0)
    st.health, st.healthW = health, w
    -- Power bar.
    local power = Box(st, 'power', stage)
    if L.ph > 0 then
        power:ClearAllPoints()
        if L.pos == 'above' then power:SetPoint('BOTTOMLEFT', health, 'TOPLEFT', 0, 0); power:SetSize(L.fw, L.ph)
        elseif L.pos == 'below' then power:SetPoint('TOPLEFT', health, 'BOTTOMLEFT', 0, 0); power:SetSize(L.fw, L.ph)
        else
            local pwid = Num(s, unit, 'powerWidth', 0, 600); pwid = pwid > 0 and pwid or L.fw
            local px = Num(s, unit, 'powerX', -300, 300)
            if L.pos == 'detached_top' then power:SetPoint('BOTTOM', health, 'TOP', px, 15 + L.py) else power:SetPoint('TOP', health, 'BOTTOM', px, -15 + L.py) end
            power:SetSize(pwid, L.ph)
        end
        local pr, pg, pb
        if Val(s, unit, 'powerPercentPowerColor') ~= false then pr, pg, pb = PowerRGB(unit)
        else pr, pg, pb = RGB(s and s.customPowerFillColor, 0, 0, 1) end
        local qr, qg, qb
        if s and s.powerBgPowerColored then
            local f = Call(EUI.GetPowerBgDarkenFactor); f = PublicNumber(f) and f or 1
            qr, qg, qb = PowerRGB(unit); qr, qg, qb = qr * f, qg * f, qb * f
        else qr, qg, qb = RGB(s and s.customPowerBgColor, 17/255, 17/255, 17/255) end
        local pbg = Tex(st, 'powerBg', power, 'BACKGROUND'); pbg:SetAllPoints(power)
        pbg:SetColorTexture(qr, qg, qb, 1); pbg:SetAlpha(Num(s, unit, 'customPowerBgAlpha', 0, 100) / 100)
        local pf = Tex(st, 'powerFill', power, 'ARTWORK')
        pf:ClearAllPoints(); pf:SetPoint('TOPLEFT', power, 'TOPLEFT', 0, 0); pf:SetPoint('BOTTOMLEFT', power, 'BOTTOMLEFT', 0, 0)
        pf:SetWidth(math.max(1, math.floor((power:GetWidth() or L.fw) * smp.pp + .5)))
        Fill(pf, fill, pr, pg, pb, Num(s, unit, 'powerBarOpacity', 0, 100) / 100)
        st.power, st.powerRGB = power, {pr, pg, pb}
        if not L.attached then Border(st, 'powerBorder', power, 1, 0, 0, 0, 1, 'solid') elseif st.pool.powerBorder then st.pool.powerBorder:Hide() end
    else power:Hide(); st.power = nil end
    -- The frame border around health, attached power and portrait.
    local area = Box(st, 'area', stage)
    area:ClearAllPoints(); area:SetPoint('TOPLEFT', stage, 'TOPLEFT', L.x0, -L.y0); area:SetSize(L.totalW, L.barH)
    local bc = s and s.borderColor
    local bs = Num(s, unit, 'borderSize', 0, 8)
    local br2, bg2, bb2 = RGB(bc, 0, 0, 0)
    Border(st, 'frameBorder', area, bs, br2, bg2, bb2, s and PublicNumber(s.borderAlpha) and s.borderAlpha or 1, s and s.borderTexture or 'solid', s)
    -- Cast bar under the frame: the player's own class spell, a common mob cast on the others.
    local cast = Box(st, 'cast', stage)
    if L.ch > 0 then
        cast:ClearAllPoints(); cast:SetPoint('TOPLEFT', stage, 'TOPLEFT', L.x0, -(L.y0 + L.barH + L.detBottom)); cast:SetSize(L.totalW, L.ch)
        local cbg = Tex(st, 'castBg', cast, 'BACKGROUND'); cbg:SetAllPoints(cast)
        local cr, cg, cb = RGB(s and s.castBgColor, 0, 0, 0)
        cbg:SetColorTexture(cr, cg, cb, 1); cbg:SetAlpha(s and PublicNumber(s.castBgAlpha) and s.castBgAlpha or .5)
        local icon = Tex(st, 'castIcon', cast, 'ARTWORK')
        local iconOn = Val(s, unit, unit == 'player' and 'showPlayerCastIcon' or 'showCastIcon') ~= false
        local right = Val(s, unit, unit == 'player' and 'playerCastbarIconRight' or 'castbarIconRight') == true
        local _, cls = Call(UnitClass, 'player')
        local id = unit == 'player' and CAST_IDS[cls or ''] or 133
        icon:ClearAllPoints(); icon:SetPoint(right and 'TOPRIGHT' or 'TOPLEFT', cast, right and 'TOPRIGHT' or 'TOPLEFT', 0, 0); icon:SetSize(L.ch, L.ch)
        icon:SetTexture(SpellIcon(id)); if icon.SetTexCoord then icon:SetTexCoord(.08, .92, .08, .92) end; icon:SetShown(iconOn)
        local inset = iconOn and L.ch or 0
        local cf = Tex(st, 'castFill', cast, 'ARTWORK', 1)
        cf:ClearAllPoints(); cf:SetPoint('TOPLEFT', cast, 'TOPLEFT', right and 0 or inset, 0); cf:SetPoint('BOTTOMLEFT', cast, 'BOTTOMLEFT', right and 0 or inset, 0)
        cf:SetWidth(math.max(1, math.floor((L.totalW - inset) * .6 + .5)))
        local fr, fg, fb
        if unit == 'player' and s and s.castbarClassColored then fr, fg, fb = ClassRGB()
        else fr, fg, fb = RGB(s and s.castbarFillColor or p and p.castbarColor, .114, .655, .514) end
        local ck = p and p.castBarTexture or 'inherit'
        Fill(cf, ck == 'inherit' and fill or BarTexture(ck), fr, fg, fb, 1)
        local name = Txt(st, 'castName', st.texts); UFFont(name, Num(s, unit, 'castSpellNameSize', 6, 32))
        name:ClearAllPoints(); name:SetPoint('LEFT', cast, 'LEFT', (right and 0 or inset) + 4, 0)
        local sn = Call(C_Spell and C_Spell.GetSpellName, id)
        name:SetText(Plain(sn) and type(sn) == 'string' and sn or 'Spell Name'); name:SetTextColor(RGB(s and s.castSpellNameColor, 1, 1, 1))
        local time = Txt(st, 'castTime', st.texts); UFFont(time, Num(s, unit, 'castDurationSize', 6, 32))
        time:ClearAllPoints(); time:SetPoint('RIGHT', cast, 'RIGHT', (right and -inset or 0) - 4, 0); time:SetText('1.0')
        time:SetTextColor(RGB(s and s.castDurationColor, 1, 1, 1)); time:SetShown(Val(s, unit, 'showCastDuration') ~= false)
        Border(st, 'castBorder', cast, 1, 0, 0, 0, 1, 'solid')
    else
        cast:Hide()
        for _, k in ipairs({'castName', 'castTime'}) do if st.pool[k] then st.pool[k]:Hide() end end
    end
end
-- Health and power texts, with our Health / Resource Text Colors and Percent First on them.
local function PaintTexts(st, s, unit, L, smp)
    local own = unit == 'player' or unit == 'pet'
    local ramp
    if own and On('healthTextColors') and not smp.dead then
        local c = HealthColorAt(smp.hp, Dark() and NeonClass() or nil); ramp = {c[1], c[2], c[3]}
    end
    st.healthSlot = nil
    for _, slot in ipairs({'left', 'right', 'center'}) do
        local fs = Txt(st, 'text' .. slot)
        local content = Val(s, unit, slot .. 'TextContent') or 'none'
        local size = s and PublicNumber(s[slot .. 'TextSize']) and s[slot .. 'TextSize'] or s and PublicNumber(s.textSize) and s.textSize or 12
        UFFont(fs, math.max(6, math.min(40, size)))
        fs:ClearAllPoints()
        local x, y = s and PublicNumber(s[slot .. 'TextX']) and s[slot .. 'TextX'] or 0, s and PublicNumber(s[slot .. 'TextY']) and s[slot .. 'TextY'] or 0
        local point = slot == 'left' and 'LEFT' or slot == 'right' and 'RIGHT' or 'CENTER'
        fs:SetPoint(point, st.health, point, (slot == 'left' and 5 or slot == 'right' and -5 or 0) + x, y)
        if fs.SetJustifyH then fs:SetJustifyH(point) end
        fs:SetText(Content(content, smp))
        if s and s[slot .. 'TextClassColor'] then
            if unit == 'player' then fs:SetTextColor(ClassRGB()) else local r, g, b = HostileRGB('unitframes', UFProfile() or {}); fs:SetTextColor(r or .784, g or .188, b or .165) end
        else fs:SetTextColor(s and PublicNumber(s[slot .. 'TextColorR']) and s[slot .. 'TextColorR'] or 1,
            s and PublicNumber(s[slot .. 'TextColorG']) and s[slot .. 'TextColorG'] or 1, s and PublicNumber(s[slot .. 'TextColorB']) and s[slot .. 'TextColorB'] or 1) end
        if HEALTH_CONTENT[content] then
            if ramp then fs:SetTextColor(ramp[1], ramp[2], ramp[3], 1) end
            if HEALTH_CONTENT[content] == true then st.healthSlot = st.healthSlot or {fs = fs, point = point} end
        end
        fs:SetShown(content ~= 'none')
    end
    -- Power Text (Ellesmere's POWER BAR section) and our Percent First order on it.
    local pt = Txt(st, 'powerText')
    local where, fmt = Val(s, unit, 'powerPercentText'), Val(s, unit, 'powerTextFormat')
    if st.power and where ~= 'none' and fmt ~= 'none' then
        UFFont(pt, Num(s, unit, 'powerPercentSize', 6, 40))
        local point = where == 'left' and 'LEFT' or where == 'right' and 'RIGHT' or 'CENTER'
        pt:ClearAllPoints()
        pt:SetPoint(point, st.power, point, (where == 'left' and 2 or where == 'right' and -2 or 0) + Num(s, unit, 'powerPercentX', -200, 200), Num(s, unit, 'powerPercentY', -200, 200))
        local sign = Val(s, unit, 'powerShowPercent') == false and '' or '%'
        local pct, cur = tostring(math.floor(smp.pp * 100 + .5)), Abbrev(smp.maxPP * smp.pp)
        local text = fmt == 'curpp' and cur or fmt == 'both' and (cur .. ' | ' .. pct .. sign) or (pct .. sign)
        if PercentFirstOn(unit) then text = pct .. sign .. ' | ' .. cur end
        pt:SetText(text)
        local c = st.powerRGB
        if s and s.powerPercentTextPowerColor then pt:SetTextColor(c[1], c[2], c[3])
        else pt:SetTextColor(RGB(s and s.powerTextColor, 1, 1, 1)) end
        -- Resource Text Colors (ours, your own units): pale resource tint, neon in Dark Mode.
        if own and On('resourceTextColors') then
            if Dark() then local n = Neon(c[1], c[2], c[3], {}); pt:SetTextColor(n[1], n[2], n[3], 1)
            else pt:SetTextColor(coolWhite[1] * .88 + c[1] * .12, coolWhite[2] * .88 + c[2] * .12, coolWhite[3] * .88 + c[3] * .12, 1) end
        end
    else pt:Hide() end
end
local function PaintAuras(st, L)
    local n = 0
    for _, r in ipairs(L.rows) do
        for i = 1, r.n do
            n = n + 1
            local holder = Tex(st, 'auraEdge' .. n, st.stage, 'ARTWORK', 2)
            local icon = Tex(st, 'aura' .. n, st.stage, 'ARTWORK', 3)
            local step = (i - 1) * (r.size + 2)
            local a, x, y = r.anchor, 0, 0
            local point = 'BOTTOMLEFT'
            if a == 'topleft' then x, y = L.x0 + step + r.x, -L.y0 + 2 + r.stack + r.y
            elseif a == 'topright' then point = 'BOTTOMRIGHT'; x, y = L.x0 + L.totalW - step + r.x, -L.y0 + 2 + r.stack + r.y
            elseif a == 'bottomleft' then point = 'TOPLEFT'; x, y = L.x0 + step + r.x, -(L.y0 + L.barH + L.detBottom + L.ch + 2 + r.stack) + r.y
            elseif a == 'bottomright' then point = 'TOPRIGHT'; x, y = L.x0 + L.totalW - step + r.x, -(L.y0 + L.barH + L.detBottom + L.ch + 2 + r.stack) + r.y
            elseif a == 'left' then point = 'TOPRIGHT'; x, y = L.x0 - 2 - step - r.stack + r.x, -L.y0 + r.y
            else point = 'TOPLEFT'; x, y = L.x0 + L.totalW + 2 + step + r.stack + r.x, -L.y0 + r.y end
            icon:ClearAllPoints(); icon:SetPoint(point, st.stage, 'TOPLEFT', x, y); icon:SetSize(r.size - 2, r.size - 2)
            icon:SetTexture(SpellIcon(r.ids[i] or r.ids[1])); if icon.SetTexCoord then icon:SetTexCoord(.08, .92, .08, .92) end
            holder:ClearAllPoints(); holder:SetPoint('TOPLEFT', icon, 'TOPLEFT', -1, 1); holder:SetPoint('BOTTOMRIGHT', icon, 'BOTTOMRIGHT', 1, -1)
            holder:SetColorTexture(0, 0, 0, 1)
        end
    end
    for k = n + 1, st.auras or 0 do
        if st.pool['aura' .. k] then st.pool['aura' .. k]:Hide(); st.pool['auraEdge' .. k]:Hide() end
    end
    st.auras = math.max(n, st.auras or 0)
end
-- Our overlays on the sample, each only while its setting is on (or its eye).
local function PaintCues(st, p, s, unit, L, smp)
    local health, w = st.health, st.healthW
    -- Dark Mode Health Line: in Dark Mode, or while its eye is on (as on the live frames).
    local line = Tex(st, 'darkLine', health, 'OVERLAY', 2)
    if On('darkHealthLine') and (p and p.darkTheme == true or previews.darkLine) and w > 0 then
        local Ls = DarkLineStyle()
        local c = HealthColorAt(smp.hp, Dark() and NeonClass() or nil)
        line:ClearAllPoints(); line:SetPoint('TOPLEFT', health, 'TOPLEFT', 0, 0); line:SetSize(w, Ls.thickness)
        line:SetColorTexture(c[1], c[2], c[3], Ls.opacity)
    else line:Hide() end
    -- Damage Flash: the lost-health segment after the fill.
    local trail = Tex(st, 'trail', health, 'ARTWORK', 2)
    if FHK.EllesmereDamageTrailOn and FHK.EllesmereDamageTrailOn('unitframes') and not smp.dead then
        local cfg = FHK.EllesmereDamageTrailSettings('unitframes')
        local d = Token('damage', DEFAULT_RGB.damage)
        local r, g, b = RGB(cfg.colour, d[1], d[2], d[3])
        trail:ClearAllPoints(); trail:SetPoint('TOPLEFT', health, 'TOPLEFT', w, 0); trail:SetPoint('BOTTOMLEFT', health, 'BOTTOMLEFT', w, 0)
        trail:SetWidth(math.max(1, math.floor(L.fw * .12 + .5))); trail:SetColorTexture(r, g, b, cfg.opacity or .85)
    else trail:Hide() end
    -- Flee Mark (target, or any frame while its eye is on).
    local fleeOn = On('fleeTick') and (unit == 'target' or previews.flee)
    local S = FHK.EllesmereFleeMarkSettings()
    for i, key in ipairs({'fleeTop', 'fleeBottom'}) do
        local n, e = Tex(st, key, health, 'OVERLAY', 5), Tex(st, key .. 'Edge', health, 'OVERLAY', 4)
        if fleeOn then
            local nh = math.max(2, L.hh * S.height / 100)
            local anchor = i == 1 and 'TOPLEFT' or 'BOTTOMLEFT'
            n:ClearAllPoints(); n:SetPoint(anchor, health, anchor, L.fw * S.at / 100 - S.width / 2, 0); n:SetSize(S.width, nh)
            n:SetColorTexture(S.colour.r, S.colour.g, S.colour.b, S.opacity)
            e:ClearAllPoints(); e:SetPoint('CENTER', n, 'CENTER', 0, 0); e:SetSize(S.width + 2 * S.outline, nh)
            e:SetColorTexture(S.edge.r, S.edge.g, S.edge.b, S.opacity); e:SetShown(S.outline > 0)
        else n:Hide(); e:Hide() end
    end
    -- Execute Mark (target): at your threshold, 20% while none is known yet.
    local X = FHK.EllesmereExecuteMarkSettings and FHK.EllesmereExecuteMarkSettings()
    local xl, xe = Tex(st, 'execLine', health, 'OVERLAY', 6), Tex(st, 'execEdge', health, 'OVERLAY', 5)
    if X and X.enabled and unit == 'target' then
        local pct = FHK.EllesmereExecuteThreshold and FHK.EllesmereExecuteThreshold() or 20
        local c = Token('executeMark', DEFAULT_RGB.gold)
        local lh = math.max(2, L.hh * X.height / 100)
        xl:ClearAllPoints(); xl:SetPoint('CENTER', health, 'LEFT', L.fw * (PublicNumber(pct) and pct or 20) / 100, 0)
        xl:SetSize(X.width, lh); xl:SetColorTexture(c[1], c[2], c[3], X.opacity)
        xe:ClearAllPoints(); xe:SetPoint('CENTER', xl, 'CENTER', 0, 0); xe:SetSize(X.width + 2 * X.outline, lh)
        xe:SetColorTexture(0, 0, 0, X.opacity); xe:SetShown(X.outline > 0)
    else xl:Hide(); xe:Hide() end
    -- The class files' target marks (WLK-NEW-3): each at its own percent while its switch is on.
    local marks = FHK.EllesmereTargetMarks
    for i = 1, marks and #marks or 0 do
        local def = marks[i]
        local ml, me = Tex(st, def.lineKey, health, 'OVERLAY', 7), Tex(st, def.edgeKey, health, 'OVERLAY', 6)
        local pct = def.Pct()
        if def.Enabled() and unit == 'target' and PublicNumber(pct) then
            local M, c = def.Settings(), def.Colour()
            local lh = math.max(2, L.hh * M.height / 100)
            ml:ClearAllPoints(); ml:SetPoint('CENTER', health, 'LEFT', L.fw * pct / 100, 0)
            ml:SetSize(M.width, lh); ml:SetColorTexture(c[1], c[2], c[3], M.opacity)
            me:ClearAllPoints(); me:SetPoint('CENTER', ml, 'CENTER', 0, 0); me:SetSize(M.width + 2 * M.outline, lh)
            me:SetColorTexture(0, 0, 0, M.opacity); me:SetShown(M.outline > 0)
        else ml:Hide(); me:Hide() end
    end
    -- Unit Frame Range Bar (player report 2026-10-07): on the target, focus and target of target samples,
    -- drawn by the range module's own sample painter in the Shooting colour, as the live bar shows it.
    local area = st.pool.area
    if area and FHK.PaintEllesmereFrameRangeMarkSample and FHK.EllesmereIndicatorSettings then
        local rs = FHK.EllesmereIndicatorSettings('frame')
        local barOn = type(rs) == 'table' and rs.enabled ~= false and rs[unit] == true and not smp.dead
        local okR, mark = pcall(FHK.PaintEllesmereFrameRangeMarkSample, area, 'shoot', barOn)
        st.rangeTab = barOn and okR and type(mark) == 'table' and type(mark.tab) == 'table' and mark.tab or nil
    end
    -- Loot Icon Replaces 0% (the dead target, while its eye is on): the bag in the health text's place.
    local bag = Tex(st, 'lootBag', st.texts, 'OVERLAY', 7)
    local slot = st.healthSlot
    if smp.dead and slot then
        local H = Look('lootHealthIcon')
        local size = H.size > 0 and H.size or 16
        slot.fs:Hide()
        bag:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\micromenu\\menu-bags.png')
        bag:ClearAllPoints(); bag:SetPoint(slot.point, slot.fs, slot.point, H.x, H.y); bag:SetSize(size, size)
        bag:SetVertexColor(1, 1, 1, 1); bag:SetAlpha(.9 * H.opacity)
    else bag:Hide() end
    -- Pet Combat Icon beside the pet frame.
    local petIcon = Tex(st, 'petCombat', st.texts, 'OVERLAY', 4)
    petIcon:Hide()
    if unit == 'pet' and On('petCombatIcon') then
        local size = Setting('petCombatSize', PET_COMBAT_SIZE, 8, 32)
        petIcon:ClearAllPoints(); petIcon:SetPoint('RIGHT', health, 'LEFT', Setting('petCombatX', -4, -200, 200), Setting('petCombatY', 0, -200, 200))
        petIcon:SetSize(size, size); petIcon:SetAlpha(Setting('petCombatOpacity', 100, 10, 100) / 100); petIcon:Show()
        petIcon:SetTexture('Interface\\AddOns\\EllesmereUI\\media\\combat\\combat-indicator-custom.png'); if petIcon.SetTexCoord then petIcon:SetTexCoord(0, 1, 0, 1) end
    end
    -- PvP Flag Timer: above the player frame's top right, where it sits until moved.
    local pvp = st.pvp
    if pvp then
        local on = unit == 'player' and FHK.EllesmerePvpTimerSettings and FHK.EllesmerePvpTimerSettings().enabled == true
        pvp:ClearAllPoints(); pvp:SetPoint('BOTTOMRIGHT', st.pool.area, 'TOPRIGHT', 0, 4); pvp:SetShown(on and true or false)
    end
    -- Target Quest Mark (G-NEW-10): only while the header shows Target, through the live mark's own style function.
    if FHK.PaintEllesmereTargetQuestMarkSample and st.pool.area then
        FHK.PaintEllesmereTargetQuestMarkSample(Txt(st, 'targetQuest'), Txt(st, 'targetQuestCount'), st.pool.area, unit == 'target')
    end
end
-- Click-to-scroll (G-NEW-7 5.3): our texts and cues on the sample frame lead to their rows; the frame body
-- is Ellesmere's look (no row of ours) and the pet combat icon's row lives on another page, so neither has one.
local PREVIEW_MAP = {frameHealth = {'COLOR AND TEXT REFINEMENTS', 'Health Text Colors'}, framePower = {'COLOR AND TEXT REFINEMENTS', 'Resource Text Colors'},
    frameDarkLine = {'COLOR AND TEXT REFINEMENTS', 'Dark Mode Health Line'}, frameDamage = {'COLOR AND TEXT REFINEMENTS', 'Damage Flash'},
    frameFlee = {'COLOR AND TEXT REFINEMENTS', 'Flee Mark'}, frameExecute = {'COLOR AND TEXT REFINEMENTS', 'Execute Mark'},
    frameLoot = {'COLOR AND TEXT REFINEMENTS', 'Loot Icon Replaces 0%'}, rangeBar = {'RANGE BAR', 'Unit Frame Range Bar'},
    pvpTimer = {'PVP FLAG TIMER', 'PvP Flag Timer'}, frameQuest = {'TARGET QUEST MARK', 'Target Quest Mark'}}
local HIT_ABOVE = {above = true}
local function PreviewHits(st)
    local o = st.owner
    if not o then return end
    local pool = st.pool
    FHK.PreviewPaintBegin(o, st.header)
    if st.healthSlot then FHK.PreviewHit(o, st.healthSlot.fs, 'frameHealth') end
    if pool.powerText then FHK.PreviewHit(o, pool.powerText, 'framePower') end
    if pool.darkLine then FHK.PreviewHit(o, pool.darkLine, 'frameDarkLine', 1, HIT_ABOVE) end
    if pool.trail then FHK.PreviewHit(o, pool.trail, 'frameDamage', 1, HIT_ABOVE) end
    if pool.fleeTop then FHK.PreviewHit(o, pool.fleeTop, 'frameFlee', 1, HIT_ABOVE) end
    if pool.fleeBottom then FHK.PreviewHit(o, pool.fleeBottom, 'frameFlee', 2, HIT_ABOVE) end
    if pool.execLine then FHK.PreviewHit(o, pool.execLine, 'frameExecute', 1, HIT_ABOVE) end
    local marks = FHK.EllesmereTargetMarks
    for i = 1, marks and #marks or 0 do
        local line = pool[marks[i].lineKey]
        if line then FHK.PreviewHit(o, line, marks[i].hitKey, 1, HIT_ABOVE) end
    end
    if pool.lootBag then FHK.PreviewHit(o, pool.lootBag, 'frameLoot', 1, HIT_ABOVE) end
    if st.rangeTab then FHK.PreviewHit(o, st.rangeTab, 'rangeBar', 1, HIT_ABOVE) end
    if st.pvp then FHK.PreviewHit(o, st.pvp, 'pvpTimer', 1, HIT_ABOVE) end
    if pool.targetQuest then FHK.PreviewHit(o, pool.targetQuest, 'frameQuest', 1, HIT_ABOVE) end
    if pool.targetQuestCount then FHK.PreviewHit(o, pool.targetQuestCount, 'frameQuest', 2, HIT_ABOVE) end
    FHK.PreviewPaintEnd(o)
end
-- One pass: geometry, bars, texts, icons and cues, then the scale and the header height.
local function PaintFrame(st, changed)
    local p = UFProfile()
    local unit = PreviewUnit()
    local s = p and type(p[unit]) == 'table' and p[unit] or nil
    local L = Layout(p, s, unit)
    -- The PvP Flag Timer sample follows its settings (size, label, background, border, opacity) before the layout uses
    -- its height.
    if st.pvpPaint then
        local ok, h = pcall(st.pvpPaint)
        if ok and type(h) == 'number' and h > 0 then st.pvpH = h; st.pvp:SetHeight(h) end
    end
    local pvpH = st.pvpH or 0
    L.x0 = L.auraLeft
    L.y0 = math.max(L.auraTop + L.detTop, unit == 'player' and pvpH + 4 or 0)
    local smp = Sample(unit)
    PaintBars(st, p, s, unit, L, smp)
    PaintTexts(st, s, unit, L, smp)
    PaintAuras(st, L)
    PaintCues(st, p, s, unit, L, smp)
    PreviewHits(st)
    local w = L.auraLeft + L.totalW + L.auraRight
    local h = L.y0 + L.barH + L.detBottom + L.ch + L.auraBottom
    st.stage:SetSize(math.max(1, w), math.max(1, h))
    -- Ellesmere's preview scale: the real frame's physical size, shrunk to fit the header.
    local scale = 1
    local ui, mine = Call(UIParent and UIParent.GetEffectiveScale, UIParent), Call(st.header.GetEffectiveScale, st.header)
    if PublicNumber(ui) and PublicNumber(mine) and mine > 0 then scale = ui / mine end
    scale = math.max(.3, math.min(scale, (st.width - 40) / math.max(1, w), 220 / math.max(1, h)))
    if st.stage.SetScale then st.stage:SetScale(scale) end
    st.stage:ClearAllPoints(); st.stage:SetPoint('TOP', st.header, 'TOP', 0, -st.top / scale)
    local height = math.floor(st.top + h * scale + PAD + .5)
    if st.height ~= height and st.height ~= nil then
        if FHK.SetEllesmereHeaderHeight then FHK.SetEllesmereHeaderHeight(height)
        elseif type(EUI.UpdateContentHeaderHeight) == 'function' then pcall(EUI.UpdateContentHeaderHeight, EUI, height) end
    end
    st.height, st.unit = height, unit
    return height
end
FHK.EllesmereFramePreviewLayout = function(unit)
    local p = UFProfile()
    return Layout(p, p and type(p[unit]) == 'table' and p[unit] or nil, unit)
end
function FHK.BuildEllesmereFramePreview(header, width)
    if type(header) ~= 'table' or not header.CreateTexture then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    -- One sample at a time (player screenshot 2026-10-07, stacked pet preview text): hide the last build's
    -- stage and dropdown before drawing on a header Ellesmere may hand us again.
    if FHK.EllesmereFramePreviewParts then
        local _, old = FHK.EllesmereFramePreviewParts()
        if type(old) == 'table' then
            if old.stage and old.stage.Hide then old.stage:Hide() end
            if old.dropdown and old.dropdown.Hide then old.dropdown:Hide() end
        end
    end
    local st = {header = header, width = type(width) == 'number' and width > 100 and width or 600, pool = {}, top = 12}
    -- The class files' target marks lead to their own rows (registered after this file loaded).
    for _, def in ipairs(FHK.EllesmereTargetMarks or NO_SETTINGS) do
        if type(def.label) == 'string' and not PREVIEW_MAP[def.hitKey] then PREVIEW_MAP[def.hitKey] = {'COLOR AND TEXT REFINEMENTS', def.label} end
    end
    st.owner = FHK.PreviewOwner and FHK.PreviewOwner('frameCues', 'sample', PREVIEW_MAP) or nil
    -- The unit dropdown, centred as on Ellesmere's own Unit Frames header (public BuildDropdownControl).
    if type(EUI.BuildDropdownControl) == 'function' then
        local level = (header.GetFrameLevel and header:GetFrameLevel() or 1) + 5
        local ok, dd = pcall(EUI.BuildDropdownControl, header, DD_W, level, UF_NAMES, UF_ORDER, PreviewUnit, FHK.SetEllesmereFramePreviewUnit)
        if ok and type(dd) == 'table' then
            dd:ClearAllPoints(); dd:SetPoint('TOP', header, 'TOP', 0, -DD_TOP); dd:SetHeight(DD_H)
            if dd.HookScript then
                dd:HookScript('OnEnter', function(self) if EUI.ShowWidgetTooltip then EUI.ShowWidgetTooltip(self, 'Which unit frame the header shows, in your Ellesmere look with the Refinements cues on it.') end end)
                dd:HookScript('OnLeave', function() if EUI.HideWidgetTooltip then EUI.HideWidgetTooltip() end end)
            end
            st.dropdown = dd
            st.top = DD_TOP + DD_H + PAD
        end
    end
    st.stage = CreateFrame('Frame', nil, header)
    st.texts = CreateFrame('Frame', nil, st.stage)
    st.texts:SetAllPoints(st.stage)
    if st.texts.SetFrameLevel then st.texts:SetFrameLevel((st.stage.GetFrameLevel and st.stage:GetFrameLevel() or 1) + 20) end
    -- The PvP Flag Timer sample (agent F's builder), placed on the player frame; its repaint runs on every refresh
    -- (F4.RF-BF7, RF-FEAT-08).
    if FHK.BuildEllesmerePvpTimerPreview then
        local sub = CreateFrame('Frame', nil, st.texts)
        sub:SetSize(80, 1)
        local ok, h, paint = pcall(FHK.BuildEllesmerePvpTimerPreview, sub, 80)
        if ok and type(h) == 'number' and h > 0 then
            sub:SetHeight(h); st.pvp, st.pvpH = sub, h
            st.pvpPaint = type(paint) == 'function' and paint or nil
        else sub:Hide() end
    end
    repaint = function(changed)
        if not st.stage then return end
        local shown = Call(st.stage.IsVisible, st.stage)
        if not changed and shown == false then return end
        pcall(PaintFrame, st, changed)
    end
    local live = repaint
    FHK.EllesmereFramePreviewParts = function() return st.pool, st end -- read by the mocked tests
    if type(EUI.RegisterWidgetRefresh) == 'function' then pcall(EUI.RegisterWidgetRefresh, function() if repaint == live then repaint(false) end end) end
    local ok, h = pcall(PaintFrame, st)
    return ok and h or st.top
end
end)()
end
