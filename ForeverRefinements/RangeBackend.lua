if EUI_CLIENT_BLOCKED then return end
-- Discover public spell/item probes and classify the current unit's range.
local _, NS = ...
local DASH = '\226\128\147' -- en dash: range text format shared with FHK

-- F4.RF-P2 (RF-CORE-05): the spellbook walk is lazy. Nothing is registered and nothing is walked until the first
-- reading (Ensure); from then on SPELLS_CHANGED only marks the probes stale and the next reading walks again.
local probes = {}
local shot = nil
local discovered, watching = false, false



------------------------------------------------------------
-- VALUE HELPERS
------------------------------------------------------------

local function Readable(value)

    return not (
        issecretvalue
        and issecretvalue(value)
    )
end

local function Number(value)

    return
        Readable(value)
        and type(value) == 'number'
        and value == value
        and value > -math.huge
        and value < math.huge
end

local function Call(fn, ...)

    if type(fn) ~= 'function' then
        return nil
    end

    local ok, value =
        pcall(
            fn,
            ...
        )

    if ok
        and Readable(value)
    then
        return value
    end
end

local function Boolean(value)

    if value == true
        or value == 1
    then
        return true
    end

    if value == false
        or value == 0
    then
        return false
    end
end

------------------------------------------------------------
-- DISCOVER HUNTER RANGE PROBES
------------------------------------------------------------

local function Discover()

    probes = {}
    shot = nil

    local book =
        C_SpellBook

    local spells =
        C_Spell

    local bank =
        Enum
        and Enum.SpellBookSpellBank
        and Enum.SpellBookSpellBank.Player

    local count =
        Call(
            book
            and book.GetNumSpellBookSkillLines
        )

    if not Number(count)
        or not bank
    then
        return
    end

    local seen = {}
    local brackets = {}

    for line = 1, count do

        local skill =
            Call(
                book.GetSpellBookSkillLineInfo,
                line
            )

        if type(skill) == 'table'
            and Number(skill.itemIndexOffset)
            and Number(skill.numSpellBookItems)
        then

            local first =
                skill.itemIndexOffset + 1

            local last =
                skill.itemIndexOffset
                + skill.numSpellBookItems

            for slot = first, last do

                local item =
                    Call(
                        book.GetSpellBookItemInfo,
                        slot,
                        bank
                    )

                local id =
                    type(item) == 'table'
                    and item.spellID

                if Number(id)
                    and not seen[id]
                then

                    seen[id] =
                        true

                    local info =
                        Call(
                            spells
                            and spells.GetSpellInfo,
                            id
                        )

                    if type(info) == 'table'
                        and Number(info.minRange)
                        and Number(info.maxRange)
                        and info.minRange >= 0
                        and info.maxRange > info.minRange
                    then

                        local probe = {
                            id = id,
                            slot = slot,
                            min = info.minRange,
                            max = info.maxRange,
                        }

                        ------------------------------------------------
                        -- AUTO SHOT
                        ------------------------------------------------

                        local auto =
                            Call(
                                book.IsRangedAutoAttackSpellBookItem,
                                slot,
                                bank
                            ) == true

                            or Call(
                                spells.IsRangedAutoAttackSpell,
                                id
                            ) == true

                            or id == 75

                        if auto then
                            shot = probe
                        end

                        ------------------------------------------------
                        -- HARMFUL SPELL RANGE PROBES
                        ------------------------------------------------

                        -- F4.BUG-MELEEPROBE (B7R-02): no melee-only spell is a probe. On Forever the range check
                        -- answered "in range" for Raptor Strike (0-0, "Combat Range") at 25-35+ yd, 77 of 77 kit
                        -- samples (ingame/FDK_ALL_2026-10-12_B7.md 2.1), which read as a false 0-5 Melee wherever
                        -- the ladder is absent. Melee comes only from C_SwingTimer (target) and Ellesmere's 5 yd item
                        -- rung (RangeLogic.ReadBracket); otherwise it stays unknown. Wing Clip has no kit data yet.
                        local harmful =
                            info.maxRange > 5 and
                            Call(
                                spells.IsSpellHarmful,
                                id
                            ) == true

                        local key =
                            info.minRange
                            .. ':'
                            .. info.maxRange

                        if harmful
                            and not brackets[key]
                            and #probes < 16
                        then

                            brackets[key] =
                                true

                            probes[
                                #probes + 1
                            ] = probe
                        end
                    end
                end
            end
        end
    end

    --------------------------------------------------------
    -- FALLBACK AUTO SHOT
    --------------------------------------------------------

    if not shot then

        local info =
            Call(
                spells
                and spells.GetSpellInfo,
                75
            )

        if type(info) == 'table'
            and Number(info.minRange)
            and Number(info.maxRange)
            and info.maxRange > info.minRange
        then

            shot = {
                id = 75,
                min = info.minRange,
                max = info.maxRange,
            }
        end
    end
end

-- SPELLS_CHANGED comes in bursts (review R8): a burst marks the probes stale once; the walk waits for a reading.
local function OnSpellsChanged()
    NS.ResetEllesmereRangeCache()
    discovered = false
end

-- Every reader of probes and shot (ShotMinimum, ShotMaximum, NS.EllesmereShotRange, Measure) calls this first.
local function Ensure()
    if discovered then return end
    discovered = true
    if not watching and NS.On and NS.On('SPELLS_CHANGED', 'rangeProbes', OnSpellsChanged) then
        watching = true
    end
    Discover()
end

------------------------------------------------------------
-- SPELL RANGE
------------------------------------------------------------

local function SpellRange(probe, unit)

    local book =
        C_SpellBook

    local bank =
        Enum
        and Enum.SpellBookSpellBank
        and Enum.SpellBookSpellBank.Player

    --------------------------------------------------------
    -- Spellbook range API first
    --------------------------------------------------------

    local value =
        probe.slot
        and Call(
            book
            and book.IsSpellBookItemInRange,
            probe.slot,
            bank,
            unit or 'target'
        )

    local answer =
        Boolean(value)

    if answer ~= nil then
        return answer
    end

    --------------------------------------------------------
    -- Direct spell API fallback
    --------------------------------------------------------

    return Boolean(
        Call(
            C_Spell
            and C_Spell.IsSpellInRange,
            probe.id,
            unit or 'target'
        )
    )
end

-- RG-06: the colour model that used to live here (out of range red, a second gradient) had no reader;
-- Companion.lua RangeAppearance is the one range colour rule.

------------------------------------------------------------
-- FALLBACK BRACKET PARSER
------------------------------------------------------------

local function Bracket(text)

    if type(text) ~= 'string' then
        return nil, nil, nil
    end

    local low, high =
        text:match(
            '~([%d%.]+)%-([%d%.]+) yd'
        )

    if low then

        return
            string.format(
                '%s' .. DASH .. '%s yd',
                low,
                high
            ),
            tonumber(low),
            tonumber(high)
    end

    high =
        text:match(
            '<=([%d%.]+) yd'
        )

    if high then

        return
            '0' .. DASH
            .. high
            .. ' yd',
            0,
            tonumber(high)
    end

    low =
        text:match(
            '>([%d%.]+) yd'
        )

    if low then

        return
            low
            .. '+ yd',
            tonumber(low),
            nil
    end

    return nil, nil, nil
end

------------------------------------------------------------
-- AUTO SHOT RANGE
------------------------------------------------------------

-- Custom range distances (RangeIntegration, tracker A12): set only while the bracket preset
-- is Custom and only for the distances the player moved.
local function Custom(key)
    local c = NS.EllesmereRangeCustom
    return c and c[key]
end

local function ShotMinimum()

    if not discovered then Ensure() end

    local custom = Custom('deadzone')
    if custom then return custom end

    if shot
        and Number(shot.min)
        and shot.min > 0
    then

        return shot.min
    end

    -- Hunter fallback
    return 8
end

-- Sniper Shot (Forever talent 1310687): the next 3 shots reach 10 yards further while its
-- buff is up. Read at most twice a second, only with the talent learned.
-- F4.H3 LW-3: while Hunter Auras tracks the Sniper Shot state (count or icon shown), that state is the
-- answer: the aura read when readable, the player's own cast while auras are restricted in combat.
-- Otherwise the aura read below (0 while it is hidden).
local sniperAt,sniperBonus=0,0
local function SniperBonus()
    local now=GetTime and GetTime() or 0
    if now-sniperAt<.5 then return sniperBonus end
    sniperAt,sniperBonus=now,0
    local T=NS.HunterTalents
    if not (T and T.Has and T.Has('sniperShot')) then return 0 end
    local state=NS.EllesmereSniperShotState
    if type(state)=='function' then
        local tracked,active=state()
        if tracked==true then sniperBonus=active==true and 10 or 0;return sniperBonus end
    end
    local name=C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(1310687)
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(name)=='string' and type(get)=='function' then
        local ok,aura=pcall(get,'player',name,'HELPFUL')
        if ok and type(aura)=='table' and not (issecretvalue and issecretvalue(aura)) then sniperBonus=10 end
    end
    return sniperBonus
end
NS.EllesmereSniperBonus=SniperBonus
-- The measured Auto Shot range (spell probes, no custom distance, no Sniper bonus).
function NS.EllesmereShotRange()
    if not discovered then Ensure() end
    local low = shot and Number(shot.min) and shot.min > 0 and shot.min or 8
    local high = shot and Number(shot.max) and shot.max > 0 and shot.max or 35
    return low, high
end
-- Hawk Eye (F4.H4, scopes/H-NEW-5-hawk-eye-range-correction.md s3): its yards count on the measured
-- and fallback maximum only while that is the untalented 35 yd. A measured range that differs already
-- counts the talent (no double bonus); an unknown tree rank adds 0 (NS.HunterTalents.RangeBonus).
local function HawkEyeBonus(high)
    if high ~= 35 then return 0 end
    local T = NS.HunterTalents
    local b = T and type(T.RangeBonus) == 'function' and T.RangeBonus() or 0
    return Number(b) and b > 0 and b or 0
end
NS.EllesmereHawkEyeBonus = HawkEyeBonus
local function ShotMaximum()

    if not discovered then Ensure() end

    local custom = Custom('shoot')
    if custom then return custom+SniperBonus() end -- the player's full maximum: no Hawk Eye

    if shot
        and Number(shot.max)
        and shot.max > 0
    then

        return shot.max+HawkEyeBonus(shot.max)+SniperBonus()
    end

    -- Hunter fallback
    return 35+HawkEyeBonus(35)+SniperBonus()
end
-- Diagnostics and /fdk verify (F4.H4, probe P4): one reused table, never a hot path. bonus is what
-- the shot maximum adds now; rank and method are Hawk Eye's as HunterTalents read them.
local hawkState = {}
function NS.EllesmereHawkEyeState()
    local T = NS.HunterTalents
    local _, high = NS.EllesmereShotRange()
    hawkState.rank = T and T.Rank and T.Rank('hawkEye') or nil
    hawkState.method = T and T.Method and T.Method('hawkEye') or nil
    hawkState.treeRank = T and T.TreeRank and T.TreeRank('hawkEye') or nil
    hawkState.perRank = T and T.HAWK_EYE_YARDS or nil
    hawkState.talentBonus = T and T.RangeBonus and T.RangeBonus() or 0
    hawkState.measured, hawkState.custom = high, Custom('shoot')
    hawkState.bonus = hawkState.custom and 0 or HawkEyeBonus(high)
    hawkState.maximum = ShotMaximum()
    return hawkState
end

-- RP-08: the caller passes the bracket it already parsed; the edge list is reused.
local edges = {0, 10, 15, 20, 25, 30, 0}
local function ShootingBracket(measuredLow, measuredHigh, yards)
    local minimum, maximum = ShotMinimum(), ShotMaximum()
    local point = Number(yards) and yards or nil
    edges[1], edges[7] = minimum, maximum
    for index = 1, #edges - 1 do
        local low, high = edges[index], edges[index + 1]
        if high > low and
            ((point and point >= low and (point < high or
                index == #edges - 1 and point <= high)) or
            (not point and Number(measuredLow) and Number(measuredHigh) and
                measuredLow >= low and measuredHigh <= high)) then
            return string.format('%g' .. DASH .. '%g yd', low, high)
        end
    end
    -- A coarse probe spanning several bins does not justify a finer label.
    if Number(measuredLow) and Number(measuredHigh) then
        return string.format('%g' .. DASH .. '%g yd', math.max(minimum, measuredLow),
            math.min(maximum, measuredHigh))
    end
    return string.format('%g' .. DASH .. '%g yd', minimum, maximum)
end

------------------------------------------------------------
-- EXACT DISTANCE VALIDATION
------------------------------------------------------------

local function ExactMakesSense(
    state,
    yards
)

    if not Number(yards)
        or yards < 0
    then
        return false
    end

    local minRange =
        ShotMinimum()

    local maxRange =
        ShotMaximum()

    --------------------------------------------------------
    -- Small tolerances are deliberate.
    --
    -- The different range APIs do not necessarily update
    -- on precisely the same frame.
    --------------------------------------------------------

    if state == 'melee' then

        return
            yards <= 5.75

    elseif state == 'close' then

        return
            yards >= 4.25
            and yards <= minRange + 0.75

    elseif state == 'shoot' then

        return
            yards >= minRange - 0.75
            and yards <= maxRange + 1.0

    elseif state == 'far'
        or state == 'out'
        or state == 'beyond'
    then

        return
            yards >= maxRange - 1.0

    elseif state == 'distance'
        or state == 'unknown'
    then

        return true
    end

    return false
end

------------------------------------------------------------
-- PRESENTATION
------------------------------------------------------------

local PRESENT_LABELS = {melee = 'Melee', close = 'Deadzone', shoot = 'Shooting', far = 'Out of range',
    out = 'Out of range', beyond = 'Out of range', distance = 'Distance'}
local function Present(
    state,
    raw,
    yards
)

    local minRange =
        ShotMinimum()

    local maxRange =
        ShotMaximum()

    --------------------------------------------------------
    -- USE EXACT RANGE TO CORRECT AMBIGUOUS STATES
    --
    -- We deliberately do NOT let it override an already
    -- confident Shooting / Melee / Deadzone result.
    --------------------------------------------------------

    -- RP-08: one parse of the reading's bracket text, shared below.
    local measured, low, high
    local parsed = false
    if state == 'out' or state == 'distance' or state == 'unknown' then
        measured, low, high = Bracket(raw)
        parsed = true
        if Number(yards) then
            local out = Custom('out')
            if yards <= (Custom('melee') or 5) then state = 'melee'
            elseif yards < minRange then state = 'close'
            elseif yards < maxRange then state = 'distance'
            elseif out and yards >= out then state = 'out'
            else state = 'far' end
        elseif measured then
            if high and high <= 5 then state = 'melee'
            elseif low and low >= 5 and low < minRange and high and
                high <= minRange then state = 'close'
            elseif low and low >= maxRange then state = 'far'
            -- Out of shot range stays out of range: a coarse library bracket (for example 30-100) that
            -- starts inside the shot range must not turn it into a plain Distance (player, 2026-10-10).
            elseif state ~= 'out' then state = 'distance' end
        end
    end

    --------------------------------------------------------
    -- STATE LABEL
    --------------------------------------------------------

    -- Constant labels, hoisted (review M2); unknown uses the raw text below.
    local labels = PRESENT_LABELS

    local title =
        state == 'unknown' and (raw or 'Range unavailable')
        or labels[state]
        or raw
        or 'Range unavailable'

    --------------------------------------------------------
    -- AUTHORITATIVE GAMEPLAY BRACKET
    --------------------------------------------------------

    local bracket

    if not parsed and (state == 'shoot' or state == 'distance' or state == 'beyond'
        or state == 'out') then
        measured, low, high = Bracket(raw)
    end

    if state == 'melee' then

        bracket =
            '0' .. DASH .. '5 yd'

    elseif state == 'close' then

        bracket =
            string.format(
                '5' .. DASH .. '%g yd',
                minRange
            )

    elseif state == 'shoot' then

        bracket = ShootingBracket(low, high, yards)

    elseif state == 'far'
    then

        bracket =
            string.format(
                '%g+ yd',
                maxRange
            )

    elseif state == 'distance' or state == 'beyond' or state == 'out' then

        bracket = measured
        -- Out of range means at least the shot maximum away: a library bracket that starts lower
        -- (30-100 with a 35 yd Auto Shot) reads from the shot maximum (35-100) (player, 2026-10-10).
        if state ~= 'distance' then
            if Number(low) and Number(high) and low < maxRange and high > maxRange then
                bracket = string.format('%g' .. DASH .. '%g yd', maxRange, high)
            end
        end

    else

        bracket =
            ''
    end

    bracket =
        bracket
        or ''

    --------------------------------------------------------
    -- LIVE EXACT DISTANCE
    --------------------------------------------------------

    local exact =
        '\226\128\148'

    if ExactMakesSense(
        state,
        yards
    )
    then

        exact =
            string.format(
                '%.1f yd',
                yards
            )
    end

    return
        title,
        exact,
        bracket,
        state
end

------------------------------------------------------------
-- RANGE MEASUREMENT
------------------------------------------------------------

local CHECKS, CHECK_POOL, AUTO = {}, {}, {}
local function Measure(unit)

    if not discovered then Ensure() end

    unit = unit or 'target'

    local api =
        NS.RangeLogic

    --------------------------------------------------------
    -- TARGET VALIDATION
    --------------------------------------------------------

    if Call(
        UnitExists,
        unit
    ) ~= true
    then

        return
            'unknown',
            'No target',
            nil
    end

    if Call(
        UnitIsDead,
        unit
    ) == true
    then

        return
            'unknown',
            'Target dead',
            nil
    end

    if Call(
        UnitCanAttack,
        'player',
        unit
    ) ~= true
    then

        return
            'unknown',
            'Friendly target',
            nil
    end

    --------------------------------------------------------
    -- NATIVE SWING RANGE
    --------------------------------------------------------

    local types =
        Enum
        and Enum.PlayerSwingType

    local native =
        unit == 'target'
        and C_SwingTimer
        and C_SwingTimer.IsTargetWithinSwingRange

    local melee =
        types
        and Boolean(
            Call(
                native,
                types.MainHand
            )
        )

    local ranged =
        types
        and Boolean(
            Call(
                native,
                types.Ranged
            )
        )

    --------------------------------------------------------
    -- SPELL RANGE PROBES
    --------------------------------------------------------

    -- Reused entries (review M2): Measure reads them at once and keeps none.
    local checks = CHECKS
    local count = 0

    for _, probe in ipairs(
        probes
    ) do

        count = count + 1
        local entry = CHECK_POOL[count]
        if not entry then entry = {}; CHECK_POOL[count] = entry end
        entry.min, entry.max, entry.inside = probe.min, probe.max, SpellRange(probe, unit)
        checks[count] = entry
    end

    --------------------------------------------------------
    -- AUTO SHOT RANGE
    --------------------------------------------------------

    local auto

    if shot then

        -- The Sniper Shot bonus counts here too (review R3), as on the display.
        auto = AUTO
        auto.min, auto.max, auto.inside = shot.min, shot.max+SniperBonus(), SpellRange(shot, unit)

        if auto.inside ~= nil then

            ranged =
                auto.inside
        end

        count = count + 1
        checks[count] =
            auto
    end
    for i = count + 1, #checks do checks[i] = nil end

    --------------------------------------------------------
    -- ITEM BRACKET (Ellesmere's public item ladder, RangeLogic.ReadBracket; target only)
    --------------------------------------------------------

    local read = api and (api.ReadBracket or api.ReadLibraryBracket)
    local bracket = read and read(unit)

    --------------------------------------------------------
    -- RANGELOGIC CLASSIFICATION
    --------------------------------------------------------

    local state, text =
        api.Measure(
            checks,
            melee,
            ranged,
            auto,
            bracket
        )

    --------------------------------------------------------
    -- LIVE EXACT DISTANCE
    --------------------------------------------------------

    local yards =
        api.ReadDistance
        and api.ReadDistance(
            unit
        )

    return
        state,
        text,
        yards
end


-- Bar, cursor, aspect and plate code all ask about the target many times a second
-- (review R5): one measurement per unit and GUID per 0.05 s.
local rangeCache,noUnitReading={},{}
function NS.GetUnitRange(unit)
    unit=unit or 'target'
    local now=GetTime and GetTime() or 0
    local guid=UnitGUID and UnitGUID(unit)
    if issecretvalue and issecretvalue(guid) then guid=false end -- false: a GUID we may not read; nil: no unit
    local hit=rangeCache[unit]
    if guid and hit and hit.guid==guid and now>=hit.at and now-hit.at<.05 then return hit.value end
    local state, text, yards = Measure(unit)
    local title, exact, bracket, resolved = Present(state, text, yards)
    -- F1R-04: a unit with a GUID keeps one reading table, refreshed in place (the target is read up to
    -- 20 times a second in combat, each plate every sweep). A caller that keeps it sees the newer
    -- reading of the same unit token; the Companion sample cache checks the GUID before reusing it.
    -- A secret GUID (restricted identity): a fresh table, uncached, as two units cannot be told apart. No GUID that
    -- is not secret means no unit (F3.PERF W7: the 1 Hz sweep with no target made 384 B a call): one reading per unit
    -- token, refreshed in place the same way, uncached.
    local value
    if guid then
        if not hit then hit={value={}};rangeCache[unit]=hit end
        value=hit.value
        hit.guid,hit.at=guid,now
    elseif guid==false then rangeCache[unit]=nil;value={}
    else
        rangeCache[unit]=nil
        value=noUnitReading[unit]
        if not value then value={};noUnitReading[unit]=value end
    end
    value.state,value.title,value.exact,value.bracket=resolved,title,exact,bracket
    value.minimum,value.maximum=ShotMinimum(),ShotMaximum()
    return value
end
function NS.ResetEllesmereRangeCache() for k in pairs(rangeCache) do rangeCache[k]=nil end end
function NS.GetTargetRange() return NS.GetUnitRange('target') end
