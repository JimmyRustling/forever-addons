if EUI_CLIENT_BLOCKED then return end
-- Danger Mob Alert (core: every class; G-NEW-39, scopes/G-NEW-39-danger-mob-alert.md revision 2 with the build-wave
-- review BWR-1..11 and the re-check BWC-3; ROADMAP F4.G39). Nameplates > Display > DANGER MOB ALERT, off by default.
-- When the nameplate of a mob that can kill you appears (a skull, level -1; a world boss; or a mob at least Levels Above
-- over your level, default 3): one sound (Raid Warning by default), a crisp line pulse on the top and bottom screen edges
-- and a pulse round its plate, both two pulses and gone, in the danger red. Elites below that level are the Elites choice
-- (Off, Plate Pulse: that plate only, no sound or line; Full Alert: danger). Rares and rare elites count only through the
-- level rule (rares belong to RareScanner). The same mob alerts again only after Repeat After. One loud alert (sound and
-- line) per quiet window, shared with Hostile Player Alert. Silent while resting, on a flight, dead, in an instance or a
-- sanctuary. An unknown or secret classification, level, reaction or attackable read means no alert, never a guess.
-- The mob GUID of a non-player unit may be secret (UnitDocumentation.lua:1241-1243; probe P39-1 says whether it is on
-- open-world plates). Both branches are built (BWC-3):
--   GUID plain: a mob is remembered for Repeat After seconds (64 at most); re-adding its plate inside that time gives
--     nothing, so a skull pacing at the plate edge alerts once.
--   GUID secret (the first secret read switches this for the session): Repeat After is the loud-alert cooldown for every
--     danger mob, global, never shorter than the 10 s window. The plate pulse is keyed to it: a unit token pulses once per
--     cooldown, and is cleared when the cooldown ends, not on NAME_PLATE_UNIT_REMOVED (that would re-pulse a pacing mob on
--     every re-add). A different mob taking the same token inside the cooldown gets no pulse: the player was just warned.
-- Tier A only: Blizzard events through the kit hub, our own frames (CorePlateAlert.lua: the screen line on UIParent, pooled
-- plate pulses on the bar NS.PlateAnchorFrame gives), Companion's cue sound player. No hook, no wrapper, no `_` read.
-- Off: no event, no driver job, no frame of its own, nothing written. On: NAME_PLATE_UNIT_ADDED, NAME_PLATE_UNIT_REMOVED,
-- PLAYER_ENTERING_WORLD and ZONE_CHANGED_NEW_AREA; one driver job only while a plate pulse waits for Ellesmere to fill its
-- plate. The dev kit reads NS.DangerAlertState().
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local P=NS.PlateAlert
if not P then return end
local D={}
NS.DangerAlert=D
local KEY='dangerAlert'
local TOKEN='dangerAlert'
local BUILD='dangerAlert.build'
local WHY='Danger Mob Alert'
local PULSES={screen='Screen Edge',plate='Nameplate',both='Both'}
local PULSE_ORDER={'screen','plate','both'}
local ELITES={off='Off',plate='Plate Pulse',full='Full Alert'}
local ELITE_ORDER={'off','plate','full'}
local DEFAULTS={enabled=false,sound='raid',pulse='both',alpha=.8,levelsAbove=3,elites='off',repeatAfter=300}
local REPEAT_MIN,REPEAT_MAX,REPEAT_STEP=60,600,30
local LEVEL_MIN,LEVEL_MAX=1,10
local HIDDEN_TIP='Enemy nameplates are hidden, so no alert can fire out of combat.'
local QUIET,SEEN_CAP=P.QUIET,P.SEEN_CAP
D.DEFAULTS,D.PULSES,D.ELITES=DEFAULTS,PULSES,ELITES
local IsSecret=NS.IsSecret

-- Settings: the profile key dangerAlert (Profiles.lua PROFILE_KEYS). Missing reads as the defaults and nothing is written
-- until a setter runs.
local function Validate(t)
    local v=rawget(t,'enabled');if v~=nil and type(v)~='boolean' then t.enabled=nil end
    v=rawget(t,'pulse');if v~=nil and not PULSES[v] then t.pulse=nil end
    v=rawget(t,'elites');if v~=nil and not ELITES[v] then t.elites=nil end
    v=rawget(t,'sound')
    if v~=nil and (type(v)~='string' or (NS.ValidEllesmereCueSound and not NS.ValidEllesmereCueSound(v))) then t.sound=nil end
    P.Range(t,'alpha',0,1);P.Range(t,'repeatAfter',REPEAT_MIN,REPEAT_MAX);P.Range(t,'levelsAbove',LEVEL_MIN,LEVEL_MAX)
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[KEY])~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS,Validate)
end
D.Settings=Settings
-- The alert color: the saved swatch (hunterColors, per profile), else the Bootstrap token (the danger red).
local shipped
do
    local c=NS.Colours and NS.Colours[TOKEN]
    shipped=type(c)=='table' and {c[1],c[2],c[3]} or {1,.3,.25}
end
local function Token()
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKEN]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return shipped
end
D.Token=Token

-- Live state (the dev kit and the tests read it through NS.DangerAlertState).
local S={on=false,zoneOK=false,loud=0,quietSkips=0,reason='off',secretGuid=false,epochAt=nil,loudEpoch=false}
local seen=P.NewSeen()     -- plain GUIDs: mob -> time of its alert
local marks,markCount={},0 -- secret GUIDs: unit token -> pulsed in this cooldown
-- The documented reads this feature needs; a client without one never alerts.
local NEEDS={'UnitCanAttack','UnitIsPlayer','UnitIsDead','UnitIsDeadOrGhost','UnitReaction','UnitLevel','UnitClassification',
    'UnitGUID','IsResting','UnitOnTaxi','IsInInstance','UnitIsPVPSanctuary','GetTime'}
local function Ready() return P.HasAll(NEEDS) end
local function WipeMarks()
    for k in pairs(marks) do marks[k]=nil end
    markCount=0
end
-- A plate pulse is still due while the plate shows what was seen: the same GUID when it was plain, else (secret GUID, ident
-- true) a unit token that still exists and can be attacked.
local client=P.Client{key=KEY,
    ok=function(unit,ident)
        if type(ident)=='string' then
            local g=_G.UnitGUID(unit)
            return not IsSecret(g) and g==ident
        end
        local v=_G.UnitCanAttack('player',unit)
        return not IsSecret(v) and v==true
    end,
    alpha=function() return Settings().alpha end,colour=Token}

-- What a plate is worth: 'danger' (loud), 'elite' (plate pulse only) or nil. Every read is checked; unknown means nil.
local function Plain(v) return not IsSecret(v) end
local function Worth(unit,s)
    local v=_G.UnitCanAttack('player',unit)
    if not Plain(v) or v~=true then return nil end
    v=_G.UnitIsPlayer(unit)
    if not Plain(v) or v~=false then return nil end
    v=_G.UnitIsDead(unit)
    if not Plain(v) or v~=false then return nil end
    v=_G.UnitReaction(unit,'player')
    if not Plain(v) or type(v)~='number' or v>3 then return nil end
    local level=_G.UnitLevel(unit)
    if not Plain(level) or type(level)~='number' then return nil end
    local kind=_G.UnitClassification(unit)
    if not Plain(kind) or type(kind)~='string' then return nil end
    if level==-1 or kind=='worldboss' then return 'danger' end
    if level>0 then
        local mine=_G.UnitLevel('player')
        if Plain(mine) and type(mine)=='number' and mine>0 and level-mine>=s.levelsAbove then return 'danger' end
    end
    if kind=='elite' then
        if s.elites=='full' then return 'danger' end
        if s.elites=='plate' then return 'elite' end
    end
    return nil
end

-- A loud alert (sound and screen line), once per shared quiet window.
local function Loud(s,now)
    if not P.Loud(now) then S.quietSkips=S.quietSkips+1;return false end
    S.loud=S.loud+1
    if s.pulse~='plate' then P.Screen(s.alpha,Token()) end
    if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(s.sound,KEY) end
    return true
end
local function OnAdded(_,unit)
    if not S.zoneOK or IsSecret(unit) or type(unit)~='string' then return end
    local s=Settings()
    local worth=Worth(unit,s)
    if not worth then return end
    if not P.PlayerFree() then return end
    local danger=worth=='danger'
    local guid=_G.UnitGUID(unit)
    if IsSecret(guid) then S.secretGuid=true elseif type(guid)~='string' then return end
    local now=_G.GetTime()
    if not S.secretGuid then
        -- A plain GUID: one alert per mob per Repeat After, whatever happens to its plate in between.
        local at=seen.t[guid]
        if at and now-at<s.repeatAfter then return end
        P.Remember(seen,guid,now,s.repeatAfter)
        if danger then Loud(s,now) end
        if not danger or s.pulse~='screen' then P.Queue(client,unit,guid) end
        return
    end
    -- A secret GUID: Repeat After is the cooldown of the loud alert for all danger mobs, and the marks (one plate pulse per
    -- unit token) end with it, lazily, at the next sighting (no timer).
    local cool=s.repeatAfter
    if cool<QUIET then cool=QUIET end
    if S.epochAt and now-S.epochAt>=cool then
        WipeMarks();S.epochAt,S.loudEpoch=nil,false
    end
    if danger then
        if S.loudEpoch then S.quietSkips=S.quietSkips+1
        elseif Loud(s,now) then
            WipeMarks();S.epochAt,S.loudEpoch=now,true
        end
    end
    if marks[unit] then return end
    if markCount>=SEEN_CAP then WipeMarks() end
    marks[unit]=true;markCount=markCount+1
    if not S.epochAt then S.epochAt=now end
    if not danger or s.pulse~='screen' then P.Queue(client,unit,true) end
end
D.OnAdded=OnAdded
-- A removed plate stops its pulse. The marks stay: a pacing mob re-adding its plate must not pulse again (BWC-3).
local function OnRemoved(_,unit)
    if IsSecret(unit) or type(unit)~='string' then return end
    P.Remove(client,unit)
end
local function OnZone() S.zoneOK=P.ZoneAllowed() end

-- The Nameplates > Display header (Companion.lua): while the master's eye is on, the sample enemy has the plate pulse round
-- its bar and the screen line runs along the header's top and bottom, at the chosen color and opacity, static (the eye is
-- untimed, N8). Pulse, Pulse Opacity and Alert Color repaint it; Levels Above, Elites and Repeat After draw nothing.
local previewing=false
local samples=setmetatable({},{__mode='k'}) -- header holder -> its sample frames
function NS.EllesmereDangerAlertPreviewing() return previewing and Settings().enabled==true end
function NS.PaintEllesmereDangerAlertSample(holder,bar)
    local s=Settings()
    return P.PaintSample(samples,NS.EllesmereDangerAlertPreviewing(),holder,bar,s.pulse,s.alpha,Token())
end
local function Repaint() if NS.PaintEllesmerePlatePreview then NS.PaintEllesmerePlatePreview() end end

function NS.SyncEllesmereDangerAlert()
    local s=Settings()
    if s.enabled==true and Ready() then
        S.on,S.reason=true,'on'
        NS.On('NAME_PLATE_UNIT_ADDED',KEY,OnAdded)
        NS.On('NAME_PLATE_UNIT_REMOVED',KEY,OnRemoved)
        NS.On('PLAYER_ENTERING_WORLD',KEY,OnZone)
        NS.On('ZONE_CHANGED_NEW_AREA',KEY,OnZone)
        NS.AfterCombat(BUILD,P.Build)
        OnZone()
    else
        S.on,S.reason,S.zoneOK=false,s.enabled==true and 'noApi' or 'off',false
        NS.OffAll(KEY);NS.CancelAfterCombat(BUILD)
        P.Stop(client);P.Forget(seen);P.ClearLoud()
        WipeMarks();S.epochAt,S.loudEpoch=nil,false
        previewing=false
    end
    Repaint()
end
-- The dev kit's read: what the feature sees and shows now. A fresh table per call (diagnostic, not hot).
function NS.DangerAlertState()
    local s=Settings()
    return {on=S.on,reason=S.reason,enabled=s.enabled==true,pulse=s.pulse,sound=s.sound,alpha=s.alpha,levelsAbove=s.levelsAbove,
        elites=s.elites,repeatAfter=s.repeatAfter,zoneOK=S.zoneOK,built=P.Built(),buildPending=NS.AfterCombatPending(BUILD),
        seen=seen.n,marks=markCount,secretGuid=S.secretGuid,cooling=S.loudEpoch,loud=S.loud,platePulses=client.pulses,
        quietSkips=S.quietSkips,platesPlaying=P.Playing(client),platesWaiting=P.Waiting(client),screenShown=P.ScreenShown(),
        platesHidden=P.PlatesHidden()}
end
D.Seen=function() return seen.t,seen.n end
-- Reset Danger Mob Alert: every field and the color back to the defaults; the alert stays on or off (AGENTS P4,
-- F4.R360-RESETS).
function D.Reset()
    local s=Settings(true)
    for k in pairs(DEFAULTS) do if k~='enabled' then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereDangerAlert()
end

-- Options: Nameplates > Display > DANGER MOB ALERT (RefinementOptions.lua), four rows: the master (Repeat After in its cog)
-- with Sound; Pulse with the color swatch with Pulse Opacity; Levels Above with Elites; the Reset alone on the last row.
-- The search pre-build runs the real rows without the swatch; building reads and writes no settings.
function NS.AddEllesmereDangerAlertOptions(Row)
    local prebuild=EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()
    local function Off() return Settings().enabled~=true end
    -- Only Pulse and Pulse Opacity (and the swatch) change what the header draws (N4); the other rows repaint nothing.
    local function Put(k,v)
        Settings(true)[k]=v
        if k=='enabled' then NS.SyncEllesmereDangerAlert() elseif k=='pulse' or k=='alpha' then Repaint() end
    end
    local function Num(v,lo,hi) v=NS.SafeNumber(v);if v and v>=lo and v<=hi then return v end end
    local TIP='A pulse, a sound and a screen line when a mob that could kill you comes into nameplate range: a skull, a world boss or a mob well above your level. Silent while resting, on a flight, in instances and in sanctuaries.'
    local master={type='toggle',text=WHY,
        tooltip=function()
            if not Off() and P.PlatesHidden() then return TIP..'\n\n'..HIDDEN_TIP end
            return TIP
        end,
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end,
        preview={tip='Preview the alert in the header',show=function() previewing=true;Repaint() end,
            hide=function() previewing=false;Repaint() end,disabled=Off,disabledTooltip=WHY}}
    master.cog={title=WHY,disabled=Off,disabledTooltip=WHY,rows={
        {type='slider',label='Repeat After',min=REPEAT_MIN,max=REPEAT_MAX,step=REPEAT_STEP,
            tooltip='How long before the same mob can alert again, in seconds. If the game hides which mob is which, it is the time before the next loud alert for any danger mob.',
            get=function() return Settings().repeatAfter end,
            set=function(v) v=Num(v,REPEAT_MIN,REPEAT_MAX);if v then Put('repeatAfter',math.floor(v/REPEAT_STEP+.5)*REPEAT_STEP) end end}}}
    local values,order
    if NS.EllesmereCueSoundChoices then values,order=NS.EllesmereCueSoundChoices() end
    if type(values)~='table' then values,order={none='None',raid='Raid Warning'},{'none','raid'} end
    local sound={type='dropdown',text='Sound',values=values,order=order,disabled=Off,disabledTooltip=WHY,
        tooltip='The sound played with the alert. Choosing one plays it once.',
        getValue=function() return Settings().sound end,
        setValue=function(v)
            if values[v] then Put('sound',v);if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,KEY..'.preview') end end
        end}
    local pulse={type='dropdown',text='Pulse',values=PULSES,order=PULSE_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip="Where the pulse shows: along the top and bottom of the screen, round the mob's nameplate, or both.",
        getValue=function() return Settings().pulse end,setValue=function(v) if PULSES[v] then Put('pulse',v) end end}
    if not prebuild then
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,'Alert Color')
        if sw then
            local set=sw.setValue
            sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
            sw.setValue=function(...) set(...);Repaint() end
            sw.disabled=Off;sw.disabledTooltip=WHY
            pulse.swatches={sw}
        end
    end
    local opacity={type='slider',text='Pulse Opacity',min=0,max=100,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='How strong the pulse is at its brightest. 0 leaves only the sound.',
        getValue=function() return math.floor(Settings().alpha*100+.5) end,
        setValue=function(v) v=Num(v,0,100);if v then Put('alpha',math.floor(v+.5)/100) end end}
    local levels={type='slider',text='Levels Above',min=LEVEL_MIN,max=LEVEL_MAX,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='How many levels above you a mob must be to count as dangerous. Skulls and world bosses always count.',
        getValue=function() return Settings().levelsAbove end,
        setValue=function(v) v=Num(v,LEVEL_MIN,LEVEL_MAX);if v then Put('levelsAbove',math.floor(v+.5)) end end}
    local elites={type='dropdown',text='Elites',values=ELITES,order=ELITE_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='Elites below the danger level: Off ignores them, Plate Pulse pulses only their nameplate, Full Alert treats them as dangerous.',
        getValue=function() return Settings().elites end,setValue=function(v) if ELITES[v] then Put('elites',v) end end}
    local tip='Restores the alert sound, pulse, opacity, levels, elites, repeat time and color. Danger Mob Alert stays on or off.'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset(WHY,D.Reset,tip,{WHY})
        or {type='button',text='Reset '..WHY,tooltip=tip,onClick=D.Reset}
    -- N34: the Reset is never paired with a setting; alone on the section's last row.
    reset.solo=true
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    Row(master,sound)
    Row(pulse,opacity)
    Row(levels,elites)
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','dangerAlert.boot',function()
    NS.Off('PLAYER_LOGIN','dangerAlert.boot')
    NS.SyncEllesmereDangerAlert()
end)
