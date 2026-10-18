if EUI_CLIENT_BLOCKED then return end
-- Resurrection helpers (core: every class; G-NEW-3, scopes/G-NEW-3-resurrection-helpers.md revision 2,
-- ROADMAP F4.G3). Warnings > Leveling > RESURRECTION: three independent rows, all off by default.
--   Release Spirit (G3b): on PLAYER_DEAD in the open world, a "Release <n>" countdown on the warning
--   lane (Release Delay seconds), then RepopMe() once. Never in an instance, while PvP-flagged, in a
--   group (unless Allow in Groups), with a resurrection offer, with a usable or unreadable
--   self-resurrection (C_DeathInfo.GetSelfResurrectOptions: nothing returned = no option), with a
--   no-release aura, while an encounter suppresses release, or while falling at zero.
--   Retrieve Corpse (G3c): on CORPSE_IN_RANGE as a ghost, waits until the corpse recovery delay is 0,
--   then a "Revive 3/2/1" countdown, then RetrieveCorpse() once. CORPSE_OUT_OF_RANGE cancels. Never
--   while PvP-flagged or in a group (unless Allow in Groups).
--   Accept Resurrections (G3d): on RESURRECT_REQUEST, once the recovery delay is 0 and while the same
--   offer stands (at most delay + 60 s), AcceptResurrect() once: from a group member resolved by a
--   bounded party1..4 / raid1..40 name scan who is out of combat (in combat or unreadable: wait), or,
--   with Accept From Anyone, from anyone (their combat is not known). A secret or duplicate name makes
--   the inviter unresolved. No sickness offer. Stands down while Leatrix_Plus is loaded (addon level;
--   its code is never read).
--   Accept Spirit Healer (G3a) is HELD until the /fdk res arm evidence at levels 2-9 (scope s1 and its
--   Decision): no row, no setter, no saved key and no CONFIRM_XP_LOSS code. Its greyed row left the menu (V360-09,
--   F4.RR-25, 360 review 2026-10-14: a row that does nothing reads as noise); building it is a later change.
-- Holding Shift cancels a countdown or a waiting accept. Hardcore, or a Hardcore state that cannot be
-- read (C_GameRules.IsHardcoreActive), turns every row off. Every missing, erroring or secret safety
-- input means no action; each action is called once and never retried. Blizzard closes its own death
-- popups; no popup or protected frame is touched.
-- Tier A only: Blizzard events and functions, our warning lane (NS.ShowEllesmereWarning) and the
-- options kit; no Ellesmere hook, wrapper or `_` read.
-- Off: no event, no driver job. On: each enabled row subscribes only its trigger event; a pending
-- action adds its cancel events and one 0.25 s driver job until it acts or is cancelled.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local R={}
NS.Resurrection=R
local DEFAULTS={release=false,releaseDelay=3,releaseGroups=false,corpse=false,corpseGroups=false,accept=false,acceptAnyone=false}
local DELAY_MIN,DELAY_MAX=1,10
local REVIVE=3          -- the fixed Revive countdown (scope 5.2 G3c)
local OFFER_WINDOW=60   -- an offer is followed for at most recovery delay + 60 s
local MAX_OPTIONS=16    -- self-resurrection options read at most
local TOKEN='resurrectCue'
local LEATRIX='Leatrix_Plus'
local HC_TIP='This option is off on Hardcore characters.'
local LEATRIX_TIP='This option is off while Leatrix Plus is loaded.'
local LANE_RELEASE,LANE_CORPSE='resurrectRelease','resurrectCorpse'
-- Lane texts and unit tokens made once: no string building per tick.
local RELEASE_TEXT,REVIVE_TEXT,PARTY,RAID={},{},{},{}
for n=1,DELAY_MAX do RELEASE_TEXT[n]='Release '..n end
for n=1,REVIVE do REVIVE_TEXT[n]='Revive '..n end
for i=1,4 do PARTY[i]='party'..i end
for i=1,40 do RAID[i]='raid'..i end

-- Settings: the profile key `resurrection` (Profiles.lua PROFILE_KEYS). Missing reads as the defaults
-- and nothing is written until a setter runs (the search pre-build reads too).
local function Validate(t)
    local d=rawget(t,'releaseDelay')
    if d~=nil and (NS.IsSecret(d) or type(d)~='number' or d~=d or d<DELAY_MIN or d>DELAY_MAX or d%1~=0) then t.releaseDelay=nil end
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db.resurrection)~='table' then return DEFAULTS end
    end
    return NS.Settings('resurrection',DEFAULTS,Validate)
end
R.Settings=Settings
-- The countdown color: the saved swatch (hunterColors, per profile), else the Bootstrap token.
local shipped
do
    local c=NS.Colours and NS.Colours[TOKEN]
    shipped=type(c)=='table' and {c[1],c[2],c[3]} or {1,.82,0}
end
local function Token()
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKEN]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return shipped
end
R.Token=Token

-- Reads. Bool: true or false, or nil when the function is missing, errors or returns a secret.
local function Api(t,k) local T=_G[t];return type(T)=='table' and T[k] or nil end
local function Bool(fn,...)
    local v=NS.SafeRead(fn,...)
    if type(v)=='boolean' then return v end
    return nil
end
local function Num(fn) return NS.SafeNumber((NS.SafeRead(fn))) end
local function Now() local f=_G.GetTime;local t=type(f)=='function' and f() or nil;return type(t)=='number' and t or 0 end
local function Hardcore() return Bool(Api('C_GameRules','IsHardcoreActive'))~=false end
local function Leatrix() return Bool(Api('C_AddOns','IsAddOnLoaded'),LEATRIX) end
local function Shift() return Bool(_G.IsShiftKeyDown)~=false end -- held, or unreadable
R.Hardcore,R.Leatrix=Hardcore,Leatrix
-- The raid index of the player, false when not in a raid, nil when unreadable (UnitInRaid returns nil
-- outside a raid, so an error is told apart from the answer).
local function InRaid()
    local f=_G.UnitInRaid
    if type(f)~='function' then return nil end
    local ok,v=pcall(f,'player')
    if not ok or NS.IsSecret(v) then return nil end
    return v~=nil
end
-- In a party or raid, or unknown (fails closed for the group-only rows).
local function Grouped()
    if Bool(_G.UnitInParty,'player')~=false then return true end
    return InRaid()~=false
end
-- The pending offer: false for none (nil or ''), the offerer's name, or nil when unreadable.
local function Offer()
    local f=_G.ResurrectGetOfferer
    if type(f)~='function' then return nil end
    local ok,v=pcall(f)
    if not ok or NS.IsSecret(v) then return nil end
    if v==nil or v=='' then return false end
    return type(v)=='string' and v or nil
end
R.Offer=Offer
-- True when a self-resurrection is usable or the answer is unknown (missing API, error, secret).
local function SelfResBlocks()
    local f=Api('C_DeathInfo','GetSelfResurrectOptions')
    if type(f)~='function' then return true end
    local ok,list=pcall(f)
    if not ok or NS.IsSecret(list) then return true end
    if list==nil then return false end
    if type(list)~='table' or #list>MAX_OPTIONS then return true end
    for i=1,#list do
        local o=list[i]
        if type(o)~='table' or NS.IsSecret(o) then return true end
        local use=o.canUse
        if NS.IsSecret(use) or type(use)~='boolean' or use then return true end
    end
    return false
end
-- A unit's name and realm (realm nil on the home realm); false when either is secret.
local function NameOf(unit)
    local f=_G.UnitName
    if type(f)~='function' then return nil end
    local ok,name,realm=pcall(f,unit)
    if not ok then return nil end
    if NS.IsSecret(name) or NS.IsSecret(realm) then return false end
    if type(name)~='string' or name=='' then return nil end
    return name,(type(realm)=='string' and realm~='' and realm or nil)
end
-- The one group unit whose name is the inviter's ("Name" or "Name-Realm"). nil: no member matches;
-- false: two match, a name is secret, or the group cannot be read.
local function Resolve(inviter)
    local raid=InRaid()
    if raid==nil then return false end
    local units=raid and RAID or PARTY
    local home=NS.SafeString((NS.SafeRead(_G.GetNormalizedRealmName)))
    local found
    for i=1,#units do
        local unit=units[i]
        local name,realm=NameOf(unit)
        if name==false then return false end
        if name then
            local hit=inviter==name or (realm and inviter==name..'-'..realm) or (not realm and home and inviter==name..'-'..home)
            if hit then
                if found then return false end
                found=unit
            end
        end
    end
    return found
end
R.Resolve=Resolve

-- Guards, rechecked at the trigger, on every tick and right before the call.
local function ReleaseOK(s)
    if s.release~=true or Hardcore() then return false end
    if Bool(_G.UnitIsDeadOrGhost,'player')~=true or Bool(_G.UnitIsGhost,'player')~=false then return false end
    if Bool(_G.IsInInstance)~=false or Bool(_G.UnitIsPVP,'player')~=false then return false end
    if s.releaseGroups~=true and Grouped() then return false end
    if Offer()~=false or SelfResBlocks() then return false end
    local left=Num(_G.GetReleaseTimeRemaining)
    if not left or not (left>0 or left==-1) then return false end
    if Bool(_G.HasNoReleaseAura)~=false then return false end
    return Bool(Api('C_InstanceEncounter','IsEncounterSuppressingRelease'))==false
end
local function CorpseOK(s)
    if s.corpse~=true or Hardcore() then return false end
    if Bool(_G.UnitIsGhost,'player')~=true then return false end
    -- RS-04 (readiness F1-B2 SAFE): never while PvP-flagged (or unreadable), as Release Spirit (scope Q5).
    if Bool(_G.UnitIsPVP,'player')~=false then return false end
    return s.corpseGroups==true or not Grouped()
end
local function AcceptOK(s)
    return s.accept==true and not Hardcore() and Leatrix()==false and Bool(_G.UnitIsDeadOrGhost,'player')==true
        and Bool(_G.ResurrectHasSickness)==false
end

-- Pending actions. One driver job serves all three while any is pending.
local release={on=false,at=0}
local corpse={on=false,at=nil,limit=0}
local accept={on=false,inviter=nil,unit=nil,name=nil,realm=nil,limit=0}
local Tick,Alive
local function Arm()
    if release.on or corpse.on or accept.on then
        NS.On('PLAYER_ALIVE','res.pending',Alive);NS.On('PLAYER_UNGHOST','res.pending',Alive)
        if not NS.DriverHas('resurrection') then NS.Driver('resurrection',Tick,.25) end
    else
        NS.Off('PLAYER_ALIVE','res.pending');NS.Off('PLAYER_UNGHOST','res.pending')
        NS.Driver('resurrection',nil)
    end
end
local function Lane(key,text) if NS.ShowEllesmereWarning then NS.ShowEllesmereWarning(key,text,Token()) end end
local function Unlane(key) if NS.HideEllesmereWarning then NS.HideEllesmereWarning(key) end end
local function Count(left,max) local n=math.ceil(left);if n<1 then n=1 elseif n>max then n=max end return n end
local function StopRelease()
    if not release.on then return end
    release.on=false
    NS.Off('RESURRECT_REQUEST','res.releaseWait');NS.Off('SELF_RES_SPELL_CHANGED','res.releaseWait')
    Unlane(LANE_RELEASE);Arm()
end
local function StopCorpse()
    if not corpse.on then return end
    corpse.on=false;corpse.at=nil
    NS.Off('CORPSE_OUT_OF_RANGE','res.corpseWait')
    Unlane(LANE_CORPSE);Arm()
end
local function StopAccept()
    if not accept.on then return end
    accept.on=false;accept.inviter,accept.unit,accept.name,accept.realm=nil,nil,nil,nil
    Arm()
end
R.Stop=function() StopRelease();StopCorpse();StopAccept() end
function Alive() StopRelease();StopCorpse();StopAccept() end
local function CheckRelease() if release.on and not ReleaseOK(Settings()) then StopRelease() end end

local function StepRelease(now,s)
    if Shift() or not ReleaseOK(s) then StopRelease();return end
    local left=release.at-now
    if left>0 then Lane(LANE_RELEASE,RELEASE_TEXT[Count(left,DELAY_MAX)]);return end
    StopRelease() -- one call, whatever it does
    if Bool(_G.IsFalling)==false then pcall(_G.RepopMe) end
end
local function StepCorpse(now,s)
    if Shift() or not CorpseOK(s) or now>corpse.limit then StopCorpse();return end
    local d=Num(_G.GetCorpseRecoveryDelay)
    if not d then StopCorpse();return end
    if not corpse.at then
        if d>0 then return end
        corpse.at=now+REVIVE
    end
    local left=corpse.at-now
    if left>0 then Lane(LANE_CORPSE,REVIVE_TEXT[Count(left,REVIVE)]);return end
    StopCorpse()
    if d<=0 then pcall(_G.RetrieveCorpse) end
end
local function StepAccept(now,s)
    if Shift() or not AcceptOK(s) or now>accept.limit or Offer()~=accept.inviter then StopAccept();return end
    local d=Num(_G.GetCorpseRecoveryDelay)
    if not d then StopAccept();return end
    if d>0 then return end
    if accept.unit then
        local name,realm=NameOf(accept.unit)
        if name~=accept.name or realm~=accept.realm then StopAccept();return end -- the roster changed
        if Bool(_G.UnitAffectingCombat,accept.unit)~=false then return end      -- in combat or unreadable: wait
    elseif s.acceptAnyone~=true then StopAccept();return end
    StopAccept()
    pcall(_G.AcceptResurrect)
end
function Tick()
    local now,s=Now(),Settings()
    if release.on then StepRelease(now,s) end
    if corpse.on then StepCorpse(now,s) end
    if accept.on then StepAccept(now,s) end
end

-- Triggers.
local function OnDead()
    local s=Settings()
    if release.on or Shift() or not ReleaseOK(s) then return end
    release.on=true;release.at=Now()+s.releaseDelay
    NS.On('RESURRECT_REQUEST','res.releaseWait',StopRelease) -- an offer cancels the release
    NS.On('SELF_RES_SPELL_CHANGED','res.releaseWait',CheckRelease)
    Arm();StepRelease(Now(),s)
end
local function OnCorpseInRange()
    local s=Settings()
    if corpse.on or Shift() or not CorpseOK(s) then return end
    local d=Num(_G.GetCorpseRecoveryDelay)
    if not d then return end
    local now=Now()
    corpse.on=true;corpse.at=nil;corpse.limit=now+math.max(d,0)+REVIVE+1
    NS.On('CORPSE_OUT_OF_RANGE','res.corpseWait',StopCorpse)
    Arm();StepCorpse(now,s)
end
local function OnRequest(_,inviter)
    StopAccept() -- a new request is checked afresh; the old one is never carried over
    local s=Settings()
    if NS.IsSecret(inviter) or type(inviter)~='string' or inviter=='' then return end
    if Shift() or not AcceptOK(s) then return end
    local d=Num(_G.GetCorpseRecoveryDelay)
    if not d then return end
    local unit=Resolve(inviter)
    if not unit and s.acceptAnyone~=true then return end
    local now=Now()
    accept.on=true;accept.inviter=inviter;accept.unit=unit or nil;accept.limit=now+math.max(d,0)+OFFER_WINDOW
    if unit then accept.name,accept.realm=NameOf(unit) end
    Arm();StepAccept(now,s)
end
R.Pending=function() return release.on,corpse.on,accept.on end

-- Previews (the eyes, G-NEW-12 s5.1): untimed static samples in one composed part of the Warnings >
-- Leveling header (LevelingQoL.lua draws it), "Release <Release Delay>" and "Revive 3" in the countdown
-- color and the lane's font; never a lane row, timer or action. Each sample leads to its own row. The
-- page refresh, the swatch and Release Delay repaint it.
local preview={release=false,corpse=false}
if NS.SetEllesmereLevelingPreviewLines then
    NS.SetEllesmereLevelingPreviewLines('resurrection',80,{release={'RESURRECTION','Release Spirit'},corpse={'RESURRECTION','Retrieve Corpse'}},2,function(add)
        if preview.release then add(RELEASE_TEXT[Settings().releaseDelay] or RELEASE_TEXT[3],Token(),'release') end
        if preview.corpse then add(REVIVE_TEXT[REVIVE],Token(),'corpse') end
    end)
end
local function PaintPreview() if NS.RepaintEllesmereLevelingPreview then NS.RepaintEllesmereLevelingPreview() end end
function R.Preview(which,on)
    if which~='release' and which~='corpse' then return end
    if on then
        if Hardcore() or Settings()[which]~=true then return end
        preview[which]=true;PaintPreview()
    elseif preview[which] then
        preview[which]=false;PaintPreview()
    end
end
R.Previewing=function(which) return preview[which]==true end

-- Every setter, profile switch (Profiles.lua Resync) and login.
function NS.SyncEllesmereResurrection()
    local s=Settings()
    local hc=Hardcore()
    if s.release==true and not hc then NS.On('PLAYER_DEAD','res.release',OnDead)
    else NS.Off('PLAYER_DEAD','res.release');StopRelease();R.Preview('release',false) end
    if s.corpse==true and not hc then NS.On('CORPSE_IN_RANGE','res.corpse',OnCorpseInRange)
    else NS.Off('CORPSE_IN_RANGE','res.corpse');StopCorpse();R.Preview('corpse',false) end
    if s.accept==true and not hc and Leatrix()==false then NS.On('RESURRECT_REQUEST','res.accept',OnRequest)
    else NS.Off('RESURRECT_REQUEST','res.accept');StopAccept() end
    PaintPreview()
end
-- Reset Resurrection: the delay, the cog options (back off, so a Reset never widens what the automatic actions do,
-- G34R-9) and the countdown color back to the defaults. Release Spirit, Retrieve Corpse and Accept Resurrections stay
-- on or off (AGENTS P4, F4.R360-RESETS).
local SWITCHES={release=true,corpse=true,accept=true}
function R.Reset()
    local s=Settings(true)
    for k in pairs(DEFAULTS) do if not SWITCHES[k] then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereResurrection()
end

-- Options: Warnings > Leveling > RESURRECTION (RefinementOptions.lua). The eyes add their samples to the
-- page header (G-NEW-12; the player's answer replaced the 2026-10-09 no-header ruling).
-- Building reads and writes no settings.
function NS.AddEllesmereResurrectionOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Put(k,v) Settings(true)[k]=v;NS.SyncEllesmereResurrection() end
    local function Off(k) return function() return Hardcore() or Settings()[k]~=true end end
    local function Why(label) return function() if Hardcore() then return HC_TIP end return label end end
    local function Swatch(k,label)
        local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,'Countdown Color')
        if not sw then return nil end
        local set=sw.setValue
        sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
        sw.setValue=function(...) set(...);PaintPreview() end
        sw.disabled=Off(k);sw.disabledTooltip=Why(label)
        return sw
    end
    local function Eye(k,label,tip)
        return {tip=tip,show=function() R.Preview(k,true) end,hide=function() R.Preview(k,false) end,disabled=Off(k),disabledTooltip=Why(label)}
    end
    local rel={type='toggle',text='Release Spirit',disabled=Hardcore,disabledTooltip=HC_TIP,
        tooltip='Releases your spirit after a short countdown in the open world. Never while a self-resurrection or resurrection offer is available.',
        getValue=function() return Settings().release==true end,setValue=function(v) Put('release',v==true) end,
        swatches={Swatch('release','Release Spirit')},
        preview=Eye('release','Release Spirit','Preview the release countdown'),
        cog={title='Release Spirit',disabled=Off('release'),disabledTooltip=Why('Release Spirit'),rows={
            {type='slider',label='Release Delay',min=DELAY_MIN,max=DELAY_MAX,step=1,
                tooltip='Seconds the countdown runs before your spirit is released.',
                get=function() return Settings().releaseDelay end,
                set=function(v) v=NS.SafeNumber(v);if v and v>=DELAY_MIN and v<=DELAY_MAX then Put('releaseDelay',math.floor(v+.5)) end end},
            {type='toggle',label='Allow in Groups',tooltip='Also releases while you are in a party or raid.',
                get=function() return Settings().releaseGroups==true end,set=function(v) Put('releaseGroups',v==true) end}}}}
    local cor={type='toggle',text='Retrieve Corpse',disabled=Hardcore,disabledTooltip=HC_TIP,
        tooltip='Revives at your corpse after the delay and a short countdown. Hold Shift to wait.',
        getValue=function() return Settings().corpse==true end,setValue=function(v) Put('corpse',v==true) end,
        swatches={Swatch('corpse','Retrieve Corpse')},
        preview=Eye('corpse','Retrieve Corpse','Preview the revive countdown'),
        cog={title='Retrieve Corpse',disabled=Off('corpse'),disabledTooltip=Why('Retrieve Corpse'),rows={
            {type='toggle',label='Allow in Groups',tooltip='Also revives at your corpse while you are in a party or raid.',
                get=function() return Settings().corpseGroups==true end,set=function(v) Put('corpseGroups',v==true) end}}}}
    local function AcceptBlocked() return Hardcore() or Leatrix()==true end
    local function AcceptWhy() if Hardcore() then return HC_TIP end return LEATRIX_TIP end
    local acc={type='toggle',text='Accept Resurrections',disabled=AcceptBlocked,disabledTooltip=AcceptWhy,
        tooltip='Accepts a group member\'s resurrection when they are out of combat and the delay has ended. Hold Shift to skip.',
        getValue=function() return Settings().accept==true end,setValue=function(v) Put('accept',v==true) end,
        cog={title='Accept Resurrections',disabled=function() return AcceptBlocked() or Settings().accept~=true end,
            disabledTooltip=function() if AcceptBlocked() then return AcceptWhy() end return 'Accept Resurrections' end,rows={
            {type='toggle',label='Accept From Anyone',tooltip='Also accepts resurrections from players outside your group.',
                get=function() return Settings().acceptAnyone==true end,set=function(v) Put('acceptAnyone',v==true) end}}}}
    Row(rel,cor)
    Row(acc,blank)
    local tip='Restores the release delay, the cog options (Allow in Groups and Accept From Anyone back off) and the countdown color. Release Spirit, Retrieve Corpse and Accept Resurrections stay on or off.'
    local keeps={'Release Spirit','Retrieve Corpse','Accept Resurrections'}
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Resurrection',R.Reset,tip,keeps)
        or {type='button',text='Reset Resurrection',tooltip=tip,onClick=R.Reset,resetKeeps=keeps}
    -- N34: alone on the section's last row (the row kit would otherwise pair it with Accept Resurrections, F4.360-B-4).
    reset.solo=true
    Row(reset,blank)
end

NS.On('PLAYER_LOGIN','res.boot',function()
    NS.Off('PLAYER_LOGIN','res.boot')
    NS.SyncEllesmereResurrection()
end)
