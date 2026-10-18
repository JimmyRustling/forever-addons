if EUI_CLIENT_BLOCKED then return end
-- Reputation Follows (core: every class; G-NEW-40, scopes/G-NEW-40-reputation-follows-zone.md revision 2, ROADMAP
-- F4.G40). Warnings > Leveling > REPUTATION FOLLOWS. The reputation bar (Ellesmere's Rep bar and its DataBars XP/Rep
-- block, which show only the watched faction) follows what you do: inside the zones and dungeons of the vanilla
-- reputation grinds the listed faction is watched, and with Return To My Choice the faction you picked yourself comes
-- back when you leave; with On Gain the faction you just gained reputation with is watched. We change which faction the
-- game watches (C_Reputation.SetWatchedFactionByID, a Blizzard setting); Ellesmere repaints itself on UPDATE_FACTION.
-- Tier A only: no Ellesmere hook, frame hook, `_` read or saved-key read.
-- THE SWITCH (probes P40-0 and P40-1, E3 pending): ON_GAIN = false keeps On Gain and Zone, Then Gain unavailable (the
-- Follow dropdown offers Zone Only, a saved On Gain acts as Zone Only) until the probes answer: P40-0 must show the client
-- does not already auto-watch on a gain (otherwise On Gain is Blizzard's and is dropped, the strip rule) and P40-1 settles
-- what FACTION_STANDING_CHANGED and a collapsed header give. Flip it to true then. The gain branch is built and tested.
-- Off: no event, no table, no timer, nothing written. On: UPDATE_FACTION (the player's own choice, and the gain diff in
-- the gain modes), PLAYER_ENTERING_WORLD, and ZONE_CHANGED_NEW_AREA in the zone modes, all through the hub; one short
-- driver job per gain burst. A switch asked in combat waits for combat to end (NS.AfterCombat). Nothing here ever calls
-- ExpandFactionHeader or ExpandAllFactionHeaders (they change the player's Reputation frame).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local R={}
NS.RepFollow=R
local KEY='repFollow'
local JOB='repFollow.burst'
local SET_KEY='repFollow.set'
local NAME='Reputation Follows'
local MODES={gain='On Gain',zoneGain='Zone, Then Gain',zone='Zone Only'}
local MODE_ORDER={'gain','zoneGain','zone'}
local DEFAULTS={enabled=false,mode='gain',returnToChoice=false}
local ON_GAIN=false
local MAX_REACTION=8 -- Exalted
local MAX_FACTIONS=120
local BURST,STEP=1,.25
-- The zone list: a short hand-written table of facts (scope s4). uiMapID -> factionID for zones; instanceID (the 8th
-- GetInstanceInfo result, the Map table ID) -> factionID, or by side for the battlegrounds. Every id was looked up in
-- wago.tools DB2 at Forever build 1.60.1.70450 (Db2Csv.js, cache coverage/db2-cache, 2026-10-17): Faction.ID -> Name_lang,
-- Map.ID -> MapName_lang and InstanceType (1 party, 2 raid, 3 battleground), UiMap.ID -> Name_lang; each id's table and
-- row name is in its comment. Probe P40-3 stays the in-game confirmation (GetBestMapForUnit and GetInstanceInfo in
-- Felwood, Western Plaguelands, Stratholme and Zul'Gurub); an id that is not in the table means "not in a listed zone".
local MAPS={
    [1448]=576,[1452]=576, -- Faction 576 Timbermaw Hold: UiMap 1448 Felwood, 1452 Winterspring
    [1422]=529,[1423]=529, -- Faction 529 Argent Dawn: UiMap 1422 Western Plaguelands, 1423 Eastern Plaguelands
    [1451]=609,            -- Faction 609 Cenarion Circle: UiMap 1451 Silithus
    [1427]=59,             -- Faction 59 Thorium Brotherhood: UiMap 1427 Searing Gorge
}
local INSTANCES={
    [329]=529,[289]=529,   -- Faction 529 Argent Dawn: Map 329 Stratholme, 289 Scholomance (both InstanceType 1)
    [509]=609,             -- Faction 609 Cenarion Circle: Map 509 Ruins of Ahn'Qiraj (2)
    [230]=59,              -- Faction 59 Thorium Brotherhood: Map 230 Blackrock Depths (1)
    [409]=749,             -- Faction 749 Hydraxian Waterlords: Map 409 Molten Core (2)
    [309]=270,             -- Faction 270 Zandalar Tribe: Map 309 Zul'Gurub (2)
    [531]=910,             -- Faction 910 Brood of Nozdormu: Map 531 Ahn'Qiraj Temple (2)
    [30]={Alliance=730,Horde=729},  -- Map 30 Alterac Valley (3): Faction 730 Stormpike Guard, 729 Frostwolf Clan
    [489]={Alliance=890,Horde=889}, -- Map 489 Warsong Gulch (3): Faction 890 Silverwing Sentinels, 889 Warsong Outriders
    [529]={Alliance=509,Horde=510}, -- Map 529 Arathi Basin (3): Faction 509 The League of Arathor, 510 The Defilers
}
R.MAPS,R.INSTANCES=MAPS,INSTANCES

local function Validate(t)
    local m=rawget(t,'mode')
    if m~=nil and (NS.IsSecret(m) or not MODES[m]) then t.mode=nil end
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db.repFollow)~='table' then return DEFAULTS end
    end
    return NS.Settings('repFollow',DEFAULTS,Validate)
end
R.Settings=Settings
-- The mode in force: until the probes answer, a mode with a gain part acts as Zone Only.
local function Mode()
    local m=Settings().mode
    if not MODES[m] then m='gain' end
    if not ON_GAIN and m~='zone' then return 'zone' end
    return m
end
R.Mode=Mode

-- The character keys (Profiles.lua NS.EllesmereCharacterKeys): the faction the player picked, and the one we set last.
local function CharGet(k)
    local db=_G.FHKEllesmereDB
    return type(db)=='table' and NS.SafeNumber(rawget(db,k)) or nil
end
local function CharSet(k,v)
    local db=_G.FHKEllesmereDB
    if type(db)=='table' then rawset(db,k,v) end
end

local enabled=false
local seeded=false
local seen={}                 -- factionID -> last currentStanding (bounded by the factions)
local gainIds,gainVals,ngain={}, {},0
local burstAt
local choice,lastSet
local inZone=false
local wantId

local function Now() local f=_G.GetTime;local t=type(f)=='function' and f() or nil;return type(t)=='number' and t or 0 end
local function Rep() local C=_G.C_Reputation;return type(C)=='table' and C or nil end
local function WatchedID()
    local C=Rep()
    if not C then return nil end
    local d=NS.SafeRead(C.GetWatchedFactionData)
    if type(d)~='table' then return nil end
    local id=NS.SafeNumber(d.factionID)
    return id and id>0 and id or nil
end
-- The player changed the watched faction themselves when it is not the one we set last: remember it.
local function Learn()
    local w=WatchedID()
    if w and w~=lastSet and w~=choice then
        choice=w;CharSet('repFollowChoice',w)
    end
end
local function Apply(id)
    local C=Rep()
    if not C or type(C.SetWatchedFactionByID)~='function' then return end
    Learn()
    if WatchedID()==id then return end
    lastSet=id;CharSet('repFollowLastSet',id)
    pcall(C.SetWatchedFactionByID,id)
end
-- Out of combat now, else after combat; the latest wish wins.
local function Want(id)
    wantId=id
    NS.AfterCombat(SET_KEY,function()
        local w=wantId;wantId=nil
        if w then Apply(w) end
    end)
end

-- The factions: header rows skipped, at most MAX_FACTIONS; a collapsed header's children may be missing from the list
-- (isCollapsed, BWC-4): a faction missing from the seed counts as seeded at zero, so its first gain counts.
local function Scan(collect)
    local C=Rep()
    if not C then return end
    local n=NS.SafeNumber((NS.SafeRead(C.GetNumFactions)))
    if not n then return end
    if n>MAX_FACTIONS then n=MAX_FACTIONS end
    for i=1,n do
        local d=NS.SafeRead(C.GetFactionDataByIndex,i)
        if type(d)=='table' and not (d.isHeader==true and d.isHeaderWithRep~=true) then
            local id,st=NS.SafeNumber(d.factionID),NS.SafeNumber(d.currentStanding)
            if id and st then
                if collect then
                    local prev=seen[id] or 0
                    if st>prev then
                        local j=0
                        for k=1,ngain do if gainIds[k]==id then j=k;break end end
                        if j==0 then ngain=ngain+1;j=ngain;gainIds[j]=id;gainVals[j]=0 end
                        gainVals[j]=gainVals[j]+(st-prev)
                    end
                end
                seen[id]=st
            end
        end
    end
end
local function Seed()
    for k in pairs(seen) do seen[k]=nil end
    ngain=0
    Scan(false)
    seeded=true
end

-- The zone rule: the listed faction of the instance, else of the zone; nil when not in a listed place.
local function ZoneFaction()
    local ok,_,_,_,_,_,_,_,iid=pcall(_G.GetInstanceInfo or function() end)
    iid=ok and NS.SafeNumber(iid) or nil
    local hit=iid and INSTANCES[iid]
    if type(hit)=='table' then
        local side=NS.SafeRead(_G.UnitFactionGroup,'player')
        hit=type(side)=='string' and hit[side] or nil
    end
    if hit then return hit end
    local M=_G.C_Map
    local map=type(M)=='table' and NS.SafeNumber((NS.SafeRead(M.GetBestMapForUnit,'player'))) or nil
    return map and MAPS[map] or nil
end
local function CheckZone()
    if not enabled then return end
    local z=ZoneFaction()
    if z then
        inZone=true
        Want(z)
    elseif inZone then
        inZone=false
        if Settings().returnToChoice==true and choice then Want(choice) end
    end
end

-- A burst of gains is collected for BURST seconds (a quest turn-in often gives two or three at once); the largest
-- increase among the factions not at Exalted becomes watched, unless the watched faction gained in the same burst or a
-- zone rule holds the bar.
local function Resolve()
    NS.Driver(JOB,nil)
    burstAt=nil
    local n=ngain
    ngain=0
    if not enabled or n==0 then return end
    local mode=Mode()
    if mode=='zone' or (mode=='zoneGain' and inZone) then return end
    local watched=WatchedID()
    local C=Rep()
    local best,bestVal
    for i=1,n do
        local id,v=gainIds[i],gainVals[i]
        if id==watched then return end
        local d=C and NS.SafeRead(C.GetFactionDataByID,id)
        local reaction=type(d)=='table' and NS.SafeNumber(d.reaction) or nil
        if reaction and reaction<MAX_REACTION and (not bestVal or v>bestVal) then best,bestVal=id,v end
    end
    if best then Want(best) end
end
local function Burst()
    if burstAt and Now()-burstAt>=BURST then Resolve() end
end
local function OnFaction()
    if not enabled then return end
    Learn()
    local mode=Mode()
    if mode=='zone' or not seeded then return end
    Scan(true)
    if ngain>0 and not burstAt then
        burstAt=Now()
        NS.Driver(JOB,Burst,STEP)
    end
end
local function OnWorld()
    if not enabled then return end
    if Mode()~='zone' then Seed() end
    if Mode()~='gain' then CheckZone() end
end

-- Every setter and every profile switch (Profiles.lua Resync). Turning the master off with Return To My Choice on
-- watches the stored choice once (SR-40-2); off with it off changes nothing.
function NS.SyncEllesmereRepFollow()
    local s=Settings()
    local on=s.enabled==true
    NS.OffAll(KEY);NS.Driver(JOB,nil);NS.CancelAfterCombat(SET_KEY)
    burstAt,ngain,wantId=nil,0,nil
    if not on then
        if enabled and s.returnToChoice==true and choice then
            enabled=false
            Learn()
            Want(choice)
        end
        enabled=false;seeded=false;inZone=false
        for k in pairs(seen) do seen[k]=nil end
        return
    end
    local was=enabled
    enabled=true
    choice,lastSet=CharGet('repFollowChoice'),CharGet('repFollowLastSet')
    NS.On('UPDATE_FACTION',KEY,OnFaction)
    NS.On('PLAYER_ENTERING_WORLD',KEY,OnWorld)
    local mode=Mode()
    if mode~='gain' then NS.On('ZONE_CHANGED_NEW_AREA',KEY,CheckZone) end
    if mode~='zone' then Seed() else seeded=false;for k in pairs(seen) do seen[k]=nil end end
    if mode~='gain' then CheckZone() elseif not was then inZone=false end
end

-- The switch the probes flip (tests; the constant above is the shipped value).
function R.SetOnGain(v) ON_GAIN=v==true;if enabled then NS.SyncEllesmereRepFollow() end end
function R.State()
    return {enabled=enabled,mode=Mode(),onGain=ON_GAIN,choice=choice,lastSet=lastSet,inZone=inZone,seeded=seeded,
        burst=burstAt~=nil,job=NS.DriverHas(JOB),pending=wantId,waitingCombat=NS.AfterCombatPending(SET_KEY)}
end
function NS.RepFollowState() return R.State() end

-- Options: Warnings > Leveling > REPUTATION FOLLOWS (RefinementOptions.lua). Behaviour, not a drawn element: no header
-- part and no eye. No section Reset (SR-40-1, G34R-9): a Reset to On Gain would widen what the automatic switch does for a
-- player on Zone Only; the module's sidebar Reset covers the section. Building reads and writes no settings.
function NS.AddEllesmereRepFollowOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text=NAME},{type='label',text='Follow'})
        Row({type='label',text='Return To My Choice'},blank)
        return
    end
    local function Off() return Settings().enabled~=true end
    local function Put(k,v)
        Settings(true)[k]=v
        NS.SyncEllesmereRepFollow()
    end
    local master={type='toggle',text=NAME,
        tooltip='Keeps the reputation bar on the faction you are working on: inside the zones and dungeons of the vanilla reputation grinds (Timbermaw Hold, Argent Dawn, Cenarion Circle, Thorium Brotherhood, Zandalar Tribe, Hydraxian Waterlords, the battlegrounds) the listed faction is watched.',
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end}
    local values,order=MODES,MODE_ORDER
    local tip='Zone Only: the listed zones switch the bar.'
    if not ON_GAIN then
        values,order={zone=MODES.zone},{'zone'}
        tip=tip..' On Gain and Zone, Then Gain are waiting on an in-game check.'
    else
        tip='On Gain: the faction you just gained reputation with. Zone, Then Gain: the listed zones hold the bar, gains move it elsewhere. Zone Only: gains never move it.'
    end
    local follow={type='dropdown',text='Follow',values=values,order=order,disabled=Off,disabledTooltip=NAME,tooltip=tip,
        getValue=Mode,setValue=function(v) if MODES[v] then Put('mode',v) end end}
    Row(master,follow)
    local function ReturnOff() return Off() or Mode()=='gain' end
    local function ReturnWhy()
        if Off() then return NAME end
        return 'This option requires Follow set to a Zone mode'
    end
    Row({type='toggle',text='Return To My Choice',
        tooltip='On leaving a listed zone, watch again the faction you picked yourself.',
        getValue=function() return Settings().returnToChoice==true end,setValue=function(v) Put('returnToChoice',v==true) end,
        disabled=ReturnOff,disabledTooltip=ReturnWhy},blank)
end

NS.On('PLAYER_LOGIN','repFollow.boot',function()
    NS.Off('PLAYER_LOGIN','repFollow.boot')
    NS.SyncEllesmereRepFollow()
end)
