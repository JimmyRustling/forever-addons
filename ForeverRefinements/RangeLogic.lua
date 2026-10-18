if EUI_CLIENT_BLOCKED then return end
-- Public-only range classification for Companion.
local _, NS = ...
local Range = {}
NS.RangeLogic = Range

local function Number(value)
    return (not issecretvalue or not issecretvalue(value)) and
        type(value) == 'number' and value == value and
        value > -math.huge and value < math.huge
end

local function Readable(value)
    return not issecretvalue or not issecretvalue(value)
end

function Range.ReadDistance(unit)
    if type(UnitDistanceSquared) ~= 'function' then return nil end
    local ok, squared, checked = pcall(UnitDistanceSquared, unit)
    if not ok or not Readable(checked) or checked ~= true or
        not Number(squared) or squared < 0 then return nil end
    return math.sqrt(squared)
end

-- The fine yard bracket (RG-01, UL-2): Ellesmere's public item ladder,
-- EllesmereUI.Range_ItemBracket(unit, stopRange) -> minYards, maxYards (Tier A; EllesmereUI_Range.lua:361-374,
-- identical in 9.3.9 and 9.4). It walks Forever-valid harm items (5, 10, 20, 25, 30, 35, 40 yd), returns nil
-- when no rung answered and a nil maximum beyond the last rung, and gates item checks in combat or protected
-- instances to attackable units (:282-293), so it never makes a blocked call. Its cache has one slot per unit
-- (:366-372), so only the target asks; plates keep the spell probes, which never include a melee-only spell
-- (F4.BUG-MELEEPROBE, B7R-02), so a plate's melee stays unknown. Every player gets the same precision.
-- LibRangeCheck-3.0 is an optional second source (P1 optional bridge): looked up once (RG-07), never required,
-- read only for the target (RP-01). The result is one reused table (review M2): callers read it at once and never keep it.
local rangeLib, libLooked
local BRACKET = {}
local function Bracket(low, high)
    if not Number(low) or low < 0 then return nil end
    if high ~= nil and (not Number(high) or high <= low) then return nil end
    BRACKET.low, BRACKET.high = low, high
    return BRACKET
end
local function Library()
    if libLooked then return rangeLib end
    if type(IsLoggedIn) == 'function' and IsLoggedIn() ~= true then return nil end -- addons still loading
    libLooked = true
    local stub = rawget(_G, 'LibStub')
    if type(stub) ~= 'function' and type(stub) ~= 'table' then return nil end
    local ok, lib = pcall(stub, 'LibRangeCheck-3.0', true)
    if ok and type(lib) == 'table' and type(lib.GetRange) == 'function' then rangeLib = lib end
    return rangeLib
end
-- Both sources are read and the narrower band wins (player, 2026-10-11: "before it did like 0-5 5-8 8-10"):
-- Ellesmere's ladder alone gives the fine bands in combat on Forever (item checks are plain there, B7-5; the old 8-35
-- came from Measure discarding the band, RTP-01), so every player gets them; LibRangeCheck only narrows. Each answer is a lower and upper bound, so their intersection is still a true bracket; a
-- contradiction (no overlap) keeps Ellesmere's band (LT-003, B9R-06: the library's 0-5 against the ladder's 5-10 gave a
-- false Melee); the library alone only when the ladder has no answer. No allocation: two locals per call.
function Range.ReadBracket(unit)
    unit = unit or 'target'
    local eLow, eHigh
    local eui = rawget(_G, 'EllesmereUI')
    local item = type(eui) == 'table' and eui.Range_ItemBracket
    if type(item) == 'function' and unit == 'target' then
        local ok, low, high = pcall(item, unit)
        if ok and Number(low) and low >= 0 and (high == nil or (Number(high) and high > low)) then eLow, eHigh = low, high end
    end
    local lLow, lHigh
    local lib = Library()
    if lib and unit == 'target' then -- RP-01 (F1-B7): only the target asks; plates keep the spell probes
        local ok, low, high = pcall(lib.GetRange, lib, unit, true, false, 0.15)
        if ok and Number(low) and low >= 0 and (high == nil or (Number(high) and high > low)) then lLow, lHigh = low, high end
    end
    if eLow == nil then if lLow == nil then return nil end; return Bracket(lLow, lHigh) end
    if lLow == nil then return Bracket(eLow, eHigh) end
    local low = math.max(eLow, lLow)
    -- B7R-01: an if/else, not and/or: with both maxima nil (both sources say "beyond") the old and/or reached
    -- math.min(nil, nil) and threw, which stopped the range block for that target.
    local high
    if eHigh == nil then high = lHigh
    elseif lHigh == nil then high = eHigh
    else high = math.min(eHigh, lHigh) end
    if high ~= nil and high <= low then return Bracket(eLow, eHigh) end
    return Bracket(low, high)
end
-- The older name, kept for callers that still use it.
Range.ReadLibraryBracket = Range.ReadBracket

local MEASURE_LABELS = {melee = 'Melee', close = 'Too close', shoot = 'Shooting',
    far = 'Too far', distance = 'Distance', beyond = 'Out of range',
    out = 'Out of range', unknown = 'Range unavailable'}
-- RTP-01 (player 2026-10-11: "we broke our range indicator"): one spell answer narrows the band only while it
-- agrees with what is already known. The kit run of 2026-10-11 22:23 had Ellesmere's ladder at 10-20 in combat
-- while the reading said 8-35 (964 samples): one probe contradicted the ladder, the band went empty, and the empty
-- band dropped every yard, so the label fell back to the whole shot range. The item bracket comes first (the
-- finest source, fresh within 0.1 s), then Auto Shot, then the other spells; an answer that would empty the band
-- is skipped, never the band.
local function Narrow(probe, low, high)
    if not (Number(probe.min) and Number(probe.max) and probe.max > 0 and Readable(probe.inside)) then
        return low, high, false
    end
    local nLow, nHigh = low, high
    if probe.inside == true then nLow, nHigh = math.max(low, probe.min), math.min(high, probe.max)
    elseif probe.inside == false and probe.min == 0 then nLow = math.max(low, probe.max)
    else return low, high, false end
    if nLow >= nHigh then return low, high, false end
    return nLow, nHigh, true
end
function Range.Measure(probes, melee, ranged, shot, bracket)
    local low, high, measured = 0, math.huge, false
    if bracket and Number(bracket.low) and bracket.low >= 0 and
        (bracket.high == nil or (Number(bracket.high) and bracket.high > bracket.low)) then
        low, high, measured = bracket.low, bracket.high or math.huge, true
    end
    local used
    for pass = 1, 2 do
        for _, probe in ipairs(probes) do
            if (probe == shot) == (pass == 1) then
                low, high, used = Narrow(probe, low, high)
                measured = measured or used
            end
        end
    end
    if (not Readable(ranged) or type(ranged) ~= 'boolean') and shot and
        Readable(shot.inside) and type(shot.inside) == 'boolean' then
        ranged = shot.inside
    end
    local state, inside = 'unknown', false
    if Readable(ranged) and ranged == true then state = 'shoot'
    elseif Readable(melee) and melee == true then state = 'melee'
    elseif Readable(ranged) and ranged == false and shot then
        if high <= shot.min and high < math.huge and shot.min > 0 then
            state, high = 'close', math.min(high, shot.min)
        elseif measured and low >= 5 and low < shot.min and
            high <= shot.max then
            -- A coarse 5-10 bracket can straddle the 8-yard boundary.
            -- The measured lower bound rules out melee, and Ranged=false
            -- rules out shooting. No separate melee API answer is needed.
            state, high = 'close', math.min(high, shot.min)
        elseif measured and low >= shot.max then
            state, low = 'far', math.max(low, shot.max)
        elseif measured and Number(shot.max) and Number(shot.min) and shot.min > 0 and
            high <= shot.max then
            -- RG-02: Auto Shot false with the target known to be within its maximum can only mean
            -- inside its minimum: melee or the dead zone, never out of range. Melee false (or a
            -- 5 yd lower bound, above) is the dead zone; with melee unknown it stays a Distance
            -- inside the minimum, which the indicator shows as DEADZONE?.
            high = math.min(high, shot.min)
            if Readable(melee) and melee == false then state = 'close' else inside = true end
        end
    end
    -- A measured 0-5 yard bracket is melee even when the swing-range API
    -- has not yet reported true for this target.
    if measured and high <= 5 and state ~= 'shoot' then state = 'melee' end
    -- A band that Auto Shot's live yes rules out (a stale ladder answer at a rung edge) is no shooting band.
    if state == 'shoot' and shot and Number(shot.min) and Number(shot.max) and
        (high <= shot.min or low >= shot.max) then low = high end
    if low >= high then
        -- A stale library bracket against a live yes/no answer (review R2): keep the answer,
        -- drop the yards. Only a conflict with nothing else known is unavailable.
        if state == 'shoot' or state == 'melee' then low, high, measured = 0, math.huge, false
        else return 'unknown', 'Range unavailable' end
    end
    if state == 'unknown' and not inside and Readable(ranged) and ranged == false then state = 'out' end
    if state == 'unknown' and measured then
        state = high == math.huge and 'beyond' or 'distance'
    end
    local yards = 'yards unavailable'
    if measured then
        if high == math.huge then yards = string.format('>%g yd', low)
        elseif low == 0 then yards = string.format('<=%g yd', high)
        else yards = string.format('~%g-%g yd', low, high) end
    end
    local labels = MEASURE_LABELS
    if state == 'unknown' then return state, labels[state] end
    return state, labels[state] .. ' | ' .. yards
end
