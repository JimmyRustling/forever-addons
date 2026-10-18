if EUI_CLIENT_BLOCKED then return end
-- Hostile Player Alert (core: every class; G-NEW-24, scopes/G-NEW-24-hostile-player-alert.md with its review
-- RV24-1..14 and the lead verification of 2026-10-12; ROADMAP F4.G24). Nameplates > Display > HOSTILE PLAYER
-- ALERT, off by default.
-- When the nameplate of a player who can attack you appears: one sound (Alarm by default), a crisp line pulse on
-- the top and bottom screen edges and a pulse round that player's plate, both two pulses and gone (never steady,
-- RV24-5). The screen line has no gradient and no sides, so it is not Blizzard's low-health edge (RV24-4). The same
-- player alerts again only after Repeat After (120 s). After a loud alert a fixed 10 s quiet window gives later
-- arrivals only their plate pulse (RV24-1). Silent while resting, on a flight path, dead or a ghost, in an
-- instance or a sanctuary (RV24-2). An unknown or secret read means no alert, never a guess (probe P24-1).
-- Tier A only: Blizzard events through the kit hub, our own frames (the screen line on UIParent; pooled plate
-- pulses on the bar NS.PlateAnchorFrame gives, Ellesmere's health bar on its plate), the public
-- EllesmereUI.GetActiveProfileData (Hide Enemy Nameplates out of Combat, for the master's warning) and
-- Companion's cue sound player. No hook, no wrapper, no `_` read, no plate glow (RV24-3).
-- The pulse, sound and quiet-window engine lives in CorePlateAlert.lua since F4.G39 (Danger Mob Alert shares it, one quiet
-- window for both); this file keeps what is the player alert's own: its settings, its reads, its options.
-- Off: no event, no driver job, no frame, nothing written. On: NAME_PLATE_UNIT_ADDED, NAME_PLATE_UNIT_REMOVED,
-- PLAYER_ENTERING_WORLD and ZONE_CHANGED_NEW_AREA; one per-frame driver job only while a plate pulse waits for
-- Ellesmere to fill its plate (it removes itself on its first run, RV24-8). At most 64 players are remembered
-- (RV24-7). The dev kit reads NS.HostileAlertState().
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local P=NS.PlateAlert
if not P then return end
local H={}
NS.HostileAlert=H
local KEY='hostileAlert'
local TOKEN='hostileAlert'
local BUILD='hostileAlert.build'
local WHY='Hostile Player Alert'
local PULSES={screen='Screen Edge',plate='Nameplate',both='Both'}
local PULSE_ORDER={'screen','plate','both'}
local DEFAULTS={enabled=false,sound='alarm',pulse='both',alpha=.8,repeatAfter=120}
local REPEAT_MIN,REPEAT_MAX=30,300
local HIDDEN_TIP='Enemy nameplates are hidden, so no alert can fire out of combat.'
local QUIET,SEEN_CAP,POOL=P.QUIET,P.SEEN_CAP,P.POOL
H.DEFAULTS,H.PULSES,H.QUIET,H.SEEN_CAP,H.POOL=DEFAULTS,PULSES,QUIET,SEEN_CAP,POOL
local IsSecret=NS.IsSecret

-- Settings: the profile key hostileAlert (Profiles.lua PROFILE_KEYS). Missing reads as the defaults and nothing
-- is written until a setter runs.
local function Validate(t)
    local v=rawget(t,'enabled');if v~=nil and type(v)~='boolean' then t.enabled=nil end
    v=rawget(t,'pulse');if v~=nil and not PULSES[v] then t.pulse=nil end
    v=rawget(t,'sound')
    if v~=nil and (type(v)~='string' or (NS.ValidEllesmereCueSound and not NS.ValidEllesmereCueSound(v))) then t.sound=nil end
    P.Range(t,'alpha',0,1);P.Range(t,'repeatAfter',REPEAT_MIN,REPEAT_MAX)
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db[KEY])~='table' then return DEFAULTS end
    end
    return NS.Settings(KEY,DEFAULTS,Validate)
end
H.Settings=Settings
-- The alert color: the saved swatch (hunterColors, per profile), else the Bootstrap token.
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
H.Token=Token
H.PlatesHidden=P.PlatesHidden
H.ZoneAllowed=P.ZoneAllowed
H.Build,H.Play,H.Pool=P.Build,P.Play,P.Pool

-- Live state (the dev kit and the tests read it through NS.HostileAlertState).
local S={on=false,zoneOK=false,loud=0,quietSkips=0,reason='off'}
local seen=P.NewSeen()
-- The documented reads this feature needs; a client without one never alerts.
local NEEDS={'UnitIsPlayer','UnitCanAttack','UnitIsDeadOrGhost','UnitGUID','IsResting','UnitOnTaxi','IsInInstance','UnitIsPVPSanctuary','GetTime'}
local function Ready() return P.HasAll(NEEDS) end
-- The engine client: its plate pulses, in the alert color at Pulse Opacity. A pulse is still due only while the plate shows
-- the player that was seen (a recycled plate gets none).
local client=P.Client{key=KEY,
    ok=function(unit,guid) local now=_G.UnitGUID(unit);return not IsSecret(now) and now==guid end,
    alpha=function() return Settings().alpha end,colour=Token}

-- One plate add: an attackable living player with a readable GUID, while alerts are allowed here and now.
local function Plain(v) return not IsSecret(v) end
local function OnAdded(_,unit)
    if not S.zoneOK or IsSecret(unit) or type(unit)~='string' then return end
    local v=_G.UnitIsPlayer(unit)
    if not Plain(v) or v~=true then return end
    v=_G.UnitCanAttack('player',unit)
    if not Plain(v) or v~=true then return end
    v=_G.UnitIsDeadOrGhost(unit)
    if not Plain(v) or v~=false then return end
    local guid=_G.UnitGUID(unit)
    if not Plain(guid) or type(guid)~='string' then return end
    if not P.PlayerFree() then return end
    local s=Settings()
    local now=_G.GetTime()
    local at=seen.t[guid]
    if at and now-at<s.repeatAfter then return end
    P.Remember(seen,guid,now,s.repeatAfter)
    local pulse=s.pulse
    if P.Loud(now) then
        S.loud=S.loud+1
        if pulse~='plate' then P.Screen(s.alpha,Token()) end
        if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(s.sound,KEY) end
    else S.quietSkips=S.quietSkips+1 end
    if pulse~='screen' then P.Queue(client,unit,guid) end
end
H.OnAdded=OnAdded
local function OnRemoved(_,unit)
    if IsSecret(unit) or type(unit)~='string' then return end
    P.Remove(client,unit)
end
local function OnZone() S.zoneOK=P.ZoneAllowed() end

-- The Nameplates > Display header (Companion.lua): while the master's eye is on, the target sample is an enemy
-- player with the plate pulse round its bar, and the screen line runs along the header's top and bottom, at the
-- chosen color and opacity, static (the eye is untimed, N8). Returns the shown plate edge and screen line.
local previewing=false
local samples=setmetatable({},{__mode='k'}) -- header holder -> its sample frames
function NS.EllesmereHostileAlertPreviewing() return previewing and Settings().enabled==true end
function NS.PaintEllesmereHostileAlertSample(holder,bar)
    local s=Settings()
    return P.PaintSample(samples,NS.EllesmereHostileAlertPreviewing(),holder,bar,s.pulse,s.alpha,Token())
end
local function Repaint() if NS.PaintEllesmerePlatePreview then NS.PaintEllesmerePlatePreview() end end

function NS.SyncEllesmereHostileAlert()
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
        previewing=false
    end
    Repaint()
end
-- The dev kit's read: what the feature sees and shows now. A fresh table per call (diagnostic, not hot).
function NS.HostileAlertState()
    local s=Settings()
    return {on=S.on,reason=S.reason,enabled=s.enabled==true,pulse=s.pulse,sound=s.sound,alpha=s.alpha,repeatAfter=s.repeatAfter,
        zoneOK=S.zoneOK,built=P.Built(),buildPending=NS.AfterCombatPending(BUILD),seen=seen.n,loud=S.loud,
        platePulses=client.pulses,quietSkips=S.quietSkips,platesPlaying=P.Playing(client),platesWaiting=P.Waiting(client),
        screenShown=P.ScreenShown(),platesHidden=P.PlatesHidden()}
end
H.Seen=function() return seen.t,seen.n end
-- Reset Hostile Alert (the button fits 24 characters): every field and the color back to the defaults; Hostile Player
-- Alert stays on or off (AGENTS P4, F4.R360-RESETS).
function H.Reset()
    local s=Settings(true)
    for k in pairs(DEFAULTS) do if k~='enabled' then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereHostileAlert()
end

-- Options: Nameplates > Display > HOSTILE PLAYER ALERT (RefinementOptions.lua). The search pre-build runs the real
-- rows without the swatch; building reads and writes no settings.
function NS.AddEllesmereHostileAlertOptions(Row)
    local prebuild=EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()
    local function Off() return Settings().enabled~=true end
    local function Put(k,v)
        Settings(true)[k]=v
        if k=='enabled' then NS.SyncEllesmereHostileAlert() else Repaint() end
    end
    local function Num(v,lo,hi) v=NS.SafeNumber(v);if v and v>=lo and v<=hi then return v end end
    local TIP='A pulse and a sound when a player who can attack you comes into nameplate range. Silent while resting, on a flight, in instances and in sanctuaries. Stealthed players have no nameplate.'
    local master={type='toggle',text=WHY,
        tooltip=function()
            if not Off() and P.PlatesHidden() then return TIP..'\n\n'..HIDDEN_TIP end
            return TIP
        end,
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end,
        preview={tip='Preview the alert in the header',show=function() previewing=true;Repaint() end,
            hide=function() previewing=false;Repaint() end,disabled=Off,disabledTooltip=WHY}}
    local values,order
    if NS.EllesmereCueSoundChoices then values,order=NS.EllesmereCueSoundChoices() end
    if type(values)~='table' then values,order={none='None',alarm='Alarm'},{'none','alarm'} end
    local sound={type='dropdown',text='Sound',values=values,order=order,disabled=Off,disabledTooltip=WHY,
        tooltip='The sound played with the alert. Choosing one plays it once.',
        getValue=function() return Settings().sound end,
        setValue=function(v)
            if values[v] then Put('sound',v);if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,KEY..'.preview') end end
        end}
    local pulse={type='dropdown',text='Pulse',values=PULSES,order=PULSE_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip="Where the pulse shows: along the top and bottom of the screen, round the player's nameplate, or both.",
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
    local again={type='slider',text='Repeat After',min=REPEAT_MIN,max=REPEAT_MAX,step=10,disabled=Off,disabledTooltip=WHY,
        tooltip='How long before the same player can alert again, in seconds.',
        getValue=function() return Settings().repeatAfter end,
        setValue=function(v) v=Num(v,REPEAT_MIN,REPEAT_MAX);if v then Put('repeatAfter',math.floor(v/10+.5)*10) end end}
    local tip='Restores the alert sound, pulse, opacity, repeat time and color. Hostile Player Alert stays on or off.'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Hostile Alert',H.Reset,tip,{WHY})
        or {type='button',text='Reset Hostile Alert',tooltip=tip,onClick=H.Reset}
    -- LT-054 (F1.B9-RU-08, N34): the Reset is never paired with a setting; alone on the section's last row.
    reset.solo=true
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    Row(master,sound)
    Row(pulse,opacity)
    Row(again,blank)
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','hostileAlert.boot',function()
    NS.Off('PLAYER_LOGIN','hostileAlert.boot')
    NS.SyncEllesmereHostileAlert()
end)
