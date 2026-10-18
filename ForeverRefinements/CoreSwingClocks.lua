if EUI_CLIENT_BLOCKED then return end
-- Core (every class): the public Forever weapon clocks; other addons may read this public API.
-- This file was HunterRuntime.lua until F1.4 (2026-10-08): its clocks serve every class (the
-- cursor swing rings, the attack squares), so it is a Core file (AGENTS.md P8).
-- Event driven, no ticker (audit 2026-10-07, C23 / C41 / C44): PLAYER_SWING owns each real weapon
-- cycle, the Auto Shot cast / retry cue and the attack state (auto attack and Auto Shot on or off)
-- come from their own events. Readers poll the getters at their own pace. A feature that reacts to
-- a change registers with NS.UseSwingClocks(key, fn); the events (on the Bootstrap kit's hub) are
-- registered only while at least one feature does, so nothing runs while every consumer is off.
-- Ellesmere's own Swing Timer draws the swing rows; the old fallback bars are retired.
local _, NS = ...
-- Every class gets the weapon clocks (a melee cursor swing ring for melee classes, Shoot / Throw).
-- Hunter-only: the bow reset after melee.
local hunter = select(2, UnitClass('player')) == 'HUNTER'
local clocks, ends = {}, {}
local autoRepeat, meleeOn, castEnd, retryEnd, castDuration = false, false, nil, nil, .52
local rangedShotAt
-- H-NEW-9 Amendment A (F7.H9-A): when Auto Shot (or Shoot / Throw) last started, from START_AUTOREPEAT_SPELL; nil when
-- off or not seen (the clocks started listening with it already on).
local autoAt
-- G-NEW-6 3.3: did the client send a Ranged PLAYER_SWING within 0.1 s of a real melee swing (the
-- "echo" that restarts Ellesmere's Ranged row)? Once seen, it stays seen for the session.
local meleeRealAt, rangedSwingAt, echoSeen
-- H-NEW-9 / G-NEW-22C (F7.H9, F7.G22C): the one movement tracker. Client 70425 holds Auto Shot (and a wand Shoot)
-- until you have stood still 0.5 s, plus lag (kit record 2026-10-16 22:32:59, 19 stops; scopes/H-NEW-9-auto-shot-plant-bar.md
-- s4 and its review SR-H9-1: no reader claims the shot time). The edges listen only while a consumer asks for them
-- (NS.UseSwingClocks(key, fn, true)).
local moving, stopAt, moveLive = false, nil, false
local types = Enum and Enum.PlayerSwingType or {}
local kinds = {[types.MainHand or 0]='main',[types.OffHand or 1]='off',[types.Ranged or 2]='ranged'}
local function Number(v)
    return not (issecretvalue and issecretvalue(v)) and type(v) == 'number' and v == v and v > 0 and v < math.huge
end
-- Movement edges (documented, no payload; UnitDocumentation PLAYER_STARTED_MOVING / PLAYER_STOPPED_MOVING).
-- IsPlayerMoving seeds the flag when listening starts: documented with no secret flag and read plain in combat 13 of
-- 13 times at 70425 (kit record); a secret or missing read is unknown, which reads as standing (today's behaviour).
local function SeedMoving()
    local v = type(IsPlayerMoving) == 'function' and IsPlayerMoving() or nil
    moving = not (issecretvalue and issecretvalue(v)) and v == true
end
function NS.GetCursorSwingClock(kind)
    local c = clocks[kind]
    if c then return c.start, c.duration, c.finish end
end
function NS.GetWeaveCycle()
    local c = clocks.ranged
    if c then return rangedShotAt, c.finish, c.duration end
end
function NS.GetAutoShotCue()
    local now=GetTime()
    if castEnd and castEnd>now then return 'cast',castEnd-castDuration,castDuration,castEnd end
    if retryEnd and retryEnd>now and math.max(ends.main or 0,ends.off or 0,ends.ranged or 0)<=now then
        return 'retry',retryEnd-.5,.5,retryEnd
    end
end
-- Auto Shot / Shoot / Throw on, and auto attack on, from their start and stop events (C44: no
-- IsCurrentSpell polling per tick). Read once when the clocks start listening.
function NS.GetAttackState() return autoRepeat, meleeOn end
function NS.GetAutoRepeatStart() return autoRepeat and autoAt or nil end
function NS.SwingRangedEchoSeen() return echoSeen == true end
-- Clocks: 'ranged', 'melee' (both hands merged, for the rings and hunter states) and each
-- hand on its own ('main', 'off'). Entries are reused.
local function SetClock(kind, now, duration)
    local c = clocks[kind]
    if not c then c = {}; clocks[kind] = c end
    c.start, c.duration, c.finish = now, duration, now+duration
end
-- Attack speed changes mid-swing (haste, slows, a weapon swap): the swing keeps its progress
-- and runs at the new speed. Parry/dodge resets are not exposed to addons on this client.
-- A clock under 0.5 s is the main-hand touch each Auto Shot causes, not a swing (SwingCursor.lua
-- RealMeleeSwing): it stays a touch (F4.G6e, GN6S-20). Expired clocks are left alone too.
local function Rescale(kind, speed, now)
    local c = clocks[kind]
    if not c or not Number(speed) or not Number(c.duration) or c.duration < .5 or c.finish <= now or speed == c.duration then return end
    local done = (now - c.start) / c.duration
    c.duration = speed; c.start = now - done*speed; c.finish = c.start + speed
    ends[kind] = c.finish
end
local function Clear()
    for k in pairs(clocks) do clocks[k] = nil end
    for k in pairs(ends) do ends[k] = nil end
    rangedShotAt, castEnd, retryEnd = nil, nil, nil
    meleeRealAt, rangedSwingAt = nil, nil
    autoRepeat, meleeOn, autoAt = false, false, nil
    stopAt = nil
end
local function Current(id)
    local fn = C_Spell and C_Spell.IsCurrentSpell
    local ok, v = pcall(fn, id)
    return ok and not (issecretvalue and issecretvalue(v)) and v == true
end
-- The attack squares (Companion) follow the same start / stop edges.
local function PushAttackState(now)
    if NS.UpdateEllesmereAttackCues then NS.UpdateEllesmereAttackCues(autoRepeat, meleeOn, now or GetTime()) end
end

------------------------------------------------------------------------------
-- Consumers: NS.UseSwingClocks(key, fn) with fn(event) called after the clocks took the event
-- (true: keep the clocks running without a callback); NS.UseSwingClocks(key, nil) leaves.
------------------------------------------------------------------------------
local keys, fns, live = {}, {}, false
local failedKeys = {} -- F1.B13-RP-3: a consumer that raises is reported once, not on every event and movement edge
local movers = {} -- keys that also take the movement edges (NS.UseSwingClocks(key, fn, true))
local function Notify(event, moveOnly, a, b, c)
    local i = 1
    while i <= #keys do
        local key = keys[i]
        local fn = fns[key]
        if type(fn) == 'function' and (not moveOnly or movers[key]) then
            local ok, err = pcall(fn, event, a, b, c)
            if not ok and not failedKeys[key] then failedKeys[key] = true; local h = geterrorhandler and geterrorhandler(); if h then h(err) end end
        end
        if keys[i] == key then i = i + 1 end
    end
end

local function OnEvent(event, a1, a2, a3)
    if event == 'PLAYER_ENTER_COMBAT' or event == 'PLAYER_LEAVE_COMBAT' then
        meleeOn = event == 'PLAYER_ENTER_COMBAT'; PushAttackState(); Notify(event); return
    end
    if event == 'PLAYER_ENTERING_WORLD' then Clear(); if moveLive then SeedMoving() end; PushAttackState(); Notify(event); return end
    if event == 'UNIT_ATTACK_SPEED' then
        local now=GetTime()
        local main,off
        if UnitAttackSpeed then main,off=UnitAttackSpeed('player') end
        Rescale('main',main,now);Rescale('off',off,now)
        if UnitRangedDamage then Rescale('ranged',(UnitRangedDamage('player')),now) end
        local c=clocks.melee
        if c and c.finish>now then
            local finish=math.max(clocks.main and clocks.main.finish or 0,clocks.off and clocks.off.finish or 0)
            if finish>now then c.finish=finish;c.duration=finish-c.start end
        end
        Notify(event); return
    end
    if event=='START_AUTOREPEAT_SPELL' then autoRepeat,autoAt=true,GetTime(); PushAttackState(); Notify(event); return end
    if event=='STOP_AUTOREPEAT_SPELL' then autoRepeat,castEnd,retryEnd,autoAt=false,nil,nil,nil; PushAttackState(); Notify(event); return end
    if event ~= 'PLAYER_SWING' then
        -- UNIT_SPELLCAST_*: (unit, castGUID, spellID), player only (registered for the player).
        local spellID = a3
        if a1~='player' or (issecretvalue and issecretvalue(spellID)) or spellID~=75 then return end
        local now=GetTime()
        if NS.AutoCueDebug and not InCombatLockdown() then
            print('FHK auto cue: '..event..' for Auto Shot out of combat (autoRepeat='..tostring(autoRepeat)..')')
        end
        if event=='UNIT_SPELLCAST_START' then
            castDuration=.52
            if UnitCastingInfo then
                local _,_,_,startMS,endMS=UnitCastingInfo('player')
                if Number(startMS) and Number(endMS) and endMS>startMS then castDuration=(endMS-startMS)/1000 end
            end
            castEnd,retryEnd=now+castDuration,nil
        elseif event=='UNIT_SPELLCAST_FAILED_QUIET' and autoRepeat and
            math.max(ends.main or 0,ends.off or 0,ends.ranged or 0)<=now then retryEnd,castEnd=now+.5,nil
        elseif event=='UNIT_SPELLCAST_INTERRUPTED' then castEnd=nil
        elseif event=='UNIT_SPELLCAST_SUCCEEDED' then castEnd,retryEnd=nil,nil end
        Notify(event); return
    end
    -- PLAYER_SWING: (swingDuration, swingType)
    local duration, swingType = a1, a2
    local kind = not (issecretvalue and issecretvalue(swingType)) and kinds[swingType]
    if not kind or not Number(duration) then return end
    local now = GetTime(); ends[kind] = now+duration
    if NS.AutoCueDebug and not InCombatLockdown() then
        print(string.format('FHK auto cue: PLAYER_SWING %s %.2fs out of combat',kind,duration))
    end
    if kind == 'ranged' then
        rangedSwingAt = now
        if meleeRealAt and now - meleeRealAt <= .1 then echoSeen = true end
        rangedShotAt = now
        SetClock('ranged',now,duration)
    else
        if duration >= .5 then
            meleeRealAt = now
            if rangedSwingAt and now - rangedSwingAt <= .1 then echoSeen = true end
        end
        SetClock(kind,now,duration)
        local finish = math.max(ends.main or 0,ends.off or 0)
        -- A later hand extends the clock from its own start (review C10): no jump back to 0 %.
        local c = clocks.melee
        if not c or c.finish <= now then SetClock('melee',now,finish-now)
        elseif finish > c.finish then c.duration, c.finish = finish-c.start, finish end
        local cfg = type(FHKEllesmereDB) == 'table' and type(FHKEllesmereDB.swingCursor) == 'table' and FHKEllesmereDB.swingCursor or nil
        -- The getter exists for a hunter only (WeaveTiming.lua), and this runs for every class before the hunter test:
        -- nil-safe, and a non-hunter keeps the swingCursor fallback (RF-FEAT-06 residue).
        local get=NS.GetRestartBowAfterMelee
        local reset=get and get() or (not get and not (cfg and cfg.resetOnMelee==false))
        if reset and hunter then
            local speed = UnitRangedDamage and UnitRangedDamage('player')
            if not Number(speed) then speed = clocks.ranged and clocks.ranged.duration end
            if Number(speed) then SetClock('ranged',now,speed) end
        end
    end
    castEnd,retryEnd=nil,nil
    -- A consumer that wants the plain swing itself gets (kind, duration, echo): echo is a Ranged event within 0.1 s of a real
    -- melee swing (G-NEW-6 3.3), not a shot. Only Number() durations get here.
    Notify(event,nil,kind,duration,kind=='ranged' and meleeRealAt~=nil and now-meleeRealAt<=.1 or nil)
end

local EVENTS = {'PLAYER_SWING','PLAYER_ENTERING_WORLD','PLAYER_ENTER_COMBAT','PLAYER_LEAVE_COMBAT',
    'START_AUTOREPEAT_SPELL','STOP_AUTOREPEAT_SPELL'}
-- Player only: the client drops every other unit's casts before Lua runs.
local PLAYER_EVENTS = {'UNIT_ATTACK_SPEED','UNIT_SPELLCAST_START','UNIT_SPELLCAST_SUCCEEDED',
    'UNIT_SPELLCAST_FAILED_QUIET','UNIT_SPELLCAST_INTERRUPTED'}
local function Listen(on)
    if on == live or type(NS.On) ~= 'function' then return end
    live = on
    for _, event in ipairs(EVENTS) do
        if on then NS.On(event, 'swingClocks', OnEvent) else NS.Off(event, 'swingClocks') end
    end
    for _, event in ipairs(PLAYER_EVENTS) do
        if on then NS.On(event, 'swingClocks', OnEvent, 'player') else NS.Off(event, 'swingClocks') end
    end
    -- Nobody listened in between: start from what is true now, not a stale cycle.
    Clear()
    if on then autoRepeat = Current(75) or Current(5019) or Current(2764); meleeOn = Current(6603) end
end

local function OnMove(event)
    if event == 'PLAYER_STARTED_MOVING' then moving = true else moving, stopAt = false, GetTime() end
    Notify(event, true)
end
local MOVE_EVENTS = {'PLAYER_STARTED_MOVING', 'PLAYER_STOPPED_MOVING'}
local function ListenMove(on)
    if on == moveLive or type(NS.On) ~= 'function' then return end
    moveLive = on
    for _, event in ipairs(MOVE_EVENTS) do
        if on then NS.On(event, 'swingClocks', OnMove) else NS.Off(event, 'swingClocks') end
    end
    stopAt = nil
    if on then SeedMoving() else moving = false end
end
-- Moving now, and when you last stopped (nil: no stop seen while listening). Unknown, or nobody listening: standing.
function NS.GetPlayerMovement()
    if not moveLive then return false, nil end
    return moving, stopAt
end
-- The Auto Shot plant time: the game's fixed 0.5 s plus world latency (clamped to 0-0.5 s), Ellesmere's own rule for
-- its Movement Guide and the kit record. No setting: it is a game fact (H-NEW-9 s5.4). Latency read at most every 5 s.
local PLANT_BASE, plantLag, plantAt = .5, 0, nil
function NS.GetPlantSeconds(now)
    now = Number(now) and now or GetTime()
    if not plantAt or now - plantAt > 5 or now < plantAt then
        plantAt, plantLag = now, 0
        if type(GetNetStats) == 'function' then
            local _, _, home, world = GetNetStats()
            local ms = Number(world) and world or Number(home) and home or 0
            plantLag = math.min(.5, ms / 1000)
        end
    end
    return PLANT_BASE + plantLag
end
-- fn(event, kind, duration, echo) after the clocks took the event (a PLAYER_SWING also passes its plain kind, duration and
-- melee-echo flag); move=true also passes the movement edges to that key.
function NS.UseSwingClocks(key, fn, move)
    if key == nil then return false end
    if fn then
        if fns[key] == nil then keys[#keys + 1] = key end
        fns[key] = type(fn) == 'function' and fn or true
        movers[key] = move == true or nil
    elseif fns[key] ~= nil then
        fns[key], movers[key] = nil, nil
        failedKeys[key] = nil; for i = #keys, 1, -1 do if keys[i] == key then table.remove(keys, i) end end
    end
    Listen(#keys > 0)
    ListenMove(next(movers) ~= nil)
    return live
end
-- Live consumers (tests, diagnostics): 0 means the clocks register no event at all.
function NS.SwingClockUsers() return #keys end
