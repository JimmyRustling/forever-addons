-- Forever Gear Companion: versioned looks on the active Ellesmere profile.
-- CC BY-NC-SA 4.0. See LICENSE.md. Ownership and restore snapshots never transfer.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S=ns.Safe
local applying=false
-- hunter: the Hunter Model source (review GU1); without it a profile using it failed to import.
local CHOICES={source={auto=true,weights=true,forevergear=true,hunter=true},phase={auto=true,levelling=true,endgame=true},
    ratingUnits={unknown=true,percent=true,rating=true},comparisonModel={weights=true,rotation=true},
    weaponStyle={preset=true,any=true,['2h']=true,['dual wield']=true,['weapon and shield']=true,['dagger and any']=true},
    objective={damage=true},markerStyle={pixel=true,border=true,arrow=true,diamond=true,plus=true},greedMarkerStyle={pixel=true,border=true,coin=true,diamond=true,plus=true},
    markerPosition={TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true,CENTER=true},
    hunterPet={auto=true,pet=true,none=true},rollNonGear={player=true,greed=true,need=true},
    -- 0.5.6 pop-up look (popBorderStyle is checked below: Ellesmere's border list includes SharedMedia names).
    popStrata={BACKGROUND=true,LOW=true,MEDIUM=true,HIGH=true,DIALOG=true,FULLSCREEN=true,FULLSCREEN_DIALOG=true,TOOLTIP=true},
    popTextOutline={none=true,outline=true,thick=true,shadow=true},popTitleColour={accent=true,class=true,custom=true},
    -- Amendment E E1: the planner's Slot Button Look.
    plannerSlotLook={arrow=true,icon=true}}
local LIMITS={autoEquipMaxQuality={0,5},equipBoEMaxQuality={0,5},rollNonGearMaxQuality={0,5},phaseLevel={10,60},fightLength={1,600},meleeShare={0,1},incomingHits={0,10},useUptime={0,1},markerSize={8,48},markerOpacity={0.1,1},markerOffsetX={-32,32},markerOffsetY={-32,32},multiTargets={1,10},popDuration={3,30},rollMinGain={0,50},rollNeedLevelsAhead={0,5},
    popScale={0.5,2},popAlpha={0.1,1},popWidth={240,480},popSpacing={0,30},popMax={1,6},popBorderSize={0,4},popBgAlpha={0,1},
    popTitleSize={6,32},popNameSize={6,32},popBodySize={6,32},popPushedType={0,6},popHighlightType={0,6},popFeelBorder={1,10},
    -- GEAR-NEW-1 section 6: the planner panel's look.
    plannerWidth={280,400},plannerBorderSize={0,4},plannerBgAlpha={0,1},plannerTextSize={9,12}}
function ns.ParseProcRate(text)
    if not S.Text(text) or #text>512 then return nil,'Enter an item ID and a proc rate.' end
    local id,body=text:match('^%s*(%d+)%s*,%s*(.+)$')
    id=tonumber(id)
    if not S.Number(id) or id<1 or id>1000000000 then return nil,'Enter a valid item ID.' end
    if body:match(',%s*,') or body:match(',%s*$') then return nil,'Remove empty proc rate entries.' end
    local out={}
    for entry in (body or ''):gmatch('[^,]+') do
        local key,number=entry:match('^%s*(%a+)%s*=%s*(%S+)%s*$')
        local value=tonumber(number)
        local maximum=key=='ppm' and 60 or key=='chance' and 100 or key=='icd' and 600
        if not maximum or out[key]~=nil or not S.Number(value) or value<0 or value>maximum then return nil,'Invalid proc rate entry: ' .. entry end
        out[key]=value
    end
    if (out.ppm==nil)==(out.chance==nil) then return nil,'Enter either ppm or chance, plus an optional icd.' end
    return id,out
end
-- Every Gear setting has a scope (review R4-3). The Ellesmere profile is shared by every character on the
-- account, so only looks ride it: markers, pop-ups, tooltip, chat and colors. Everything else is this
-- character's: what Gear may do by itself and its limits (automation, Levelling Mode, rarity caps,
-- bags, ammo, every roll rule), and the character model (spec, weapon style, score source, phase,
-- rating units, model assumptions, talents, pet, procs, rotation), plus this character's choice to
-- share its lists. A key missing here is per character.
local LOOKS={markQuest=true,tooltip=true,chat=true,markBags=true,markRoll=true,markCharacter=true,
    markerStyle=true,greedMarkerStyle=true,markerSize=true,markerOpacity=true,markerPosition=true,markerOffsetX=true,markerOffsetY=true,
    popActions=true,popFound=true,popDuration=true,markerColours=true,textColours=true,markQuestDetail=true,
    popScale=true,popAlpha=true,popStrata=true,popWidth=true,popSpacing=true,popMax=true,popBorderStyle=true,popBorderSize=true,popBgAlpha=true,
    popTitleSize=true,popNameSize=true,popBodySize=true,popTextOutline=true,popTitleColour=true,
    popPushedType=true,popHighlightType=true,popFeelClass=true,popFeelBorder=true,popColours=true,
    -- 0.5.7: the tooltip's "replaced: sell" note is a look.
    markReplaced=true,
    -- GEAR-NEW-1 (F6.GN1.B, section 6): the planner's master, auto-open and panel look ride the profile.
    plannerEnabled=true,plannerAutoOpen=true,plannerWidth=true,plannerBorderSize=true,plannerBgAlpha=true,plannerTextSize=true,
    plannerColours=true,
    -- Amendment D GN1DR-10: Character Slot Buttons is a look (the glyphs on the character window).
    plannerSlotButtons=true,
    -- Amendment E E1: the glyphs' look is a look too.
    plannerSlotLook=true,
    -- GEAR-NEW-1E3: Dungeon Reminder is a behaviour, per profile like Character Slot Buttons.
    plannerDungeonReminder=true}
ns.PROFILE_SETTINGS=LOOKS
-- Per character on purpose (listed so each new key has a recorded scope; anything not in LOOKS is per
-- character anyway). 0.5.7: Count Banked Gear changes what Gear treats as owned (behaviour), and the
-- bank cache is this character's bank. Neither is ever exported or imported.
-- 0.5.8: Value Applied Weapon Enchants is part of the character model (like the other Model page assumptions).
-- 0.5.9 (G18): rarityCapsVersion is a version flag (the two-cap migration ran on this character).
-- 0.6.0 (E28, E6): ownerFresh lists the keys a new character still takes its login defaults for (cleared at login).
-- GEAR-NEW-1 (F6.GN1.B): AtlasLoot Sources reads another addon this character has (like Spyglass Sources), and the
-- panel's filters are this character's view (both never exported; Amendment B B6, section 6).
-- Amendment C C6: Load AtlasLoot Tables, Questie Sources and Auction House Prices read or load other addons this
-- character has (like AtlasLoot Sources): per character, never exported.
-- Amendment D D7 (GN1DR-15): plannerAcquired (the acquired marks) and plannerPlan (the saved plan) are this
-- character's data, never exported or imported, kept by the module Reset and cleared by the full wipe.
-- Phase 4 (F6.GN1.P4, section 6): Record Item Sources and Spyglass Sources act on what this character sees and has
-- installed: per character, never exported. The recorded sources live in FHKGearDB.plannerSources (account data, never
-- exported, kept by the module Reset, wiped only by Forget).
ns.CHARACTER_SETTINGS={bankBaseline=true,bank=true,valueEnchants=true,rarityCapsVersion=true,ownerFresh=true,plannerAtlasLoot=true,plannerFilters=true,
    plannerAtlasLootLoad=true,plannerQuestie=true,plannerAuction=true,plannerAcquired=true,plannerPlan=true,
    plannerRecord=true,plannerSpyglass=true}
function ns.ExportProfile(includeWeights,includeRules)
    local c,out=ns.Char(),{version=1,settings={}}
    for key in pairs(ns.CHAR_DEFAULTS) do if LOOKS[key] then out.settings[key]=S.Copy(c[key]) end end
    for _,key in ipairs({'markerColours','textColours','popColours','plannerColours'}) do out.settings[key]=S.Copy(c[key]) end
    if includeRules then out.rules={locked=S.Copy(c.locked),ignore=S.Copy(c.ignore),ignoreLinks=S.Copy(c.ignoreLinks)} end
    if includeWeights then out.weights=S.Copy(ns.Account().weights);out.imported=S.Copy(ns.Account().imported) end
    return out
end
local function Map(value,check)
    if not S.Table(value) then return false end
    local count=0
    for key,entry in pairs(value) do
        count=count+1
        if count>2048 or not check(key,entry) then return false end
    end
    return true
end
local function PositiveID(key) return S.Number(key) and key>=1 and key<=1000000000 and key==math.floor(key) end
local function Finite(value,minimum,maximum) return S.Number(value) and value>=minimum and value<=maximum end
local function NestedSetting(key,value)
    if key=='rotation' then return Map(value,function(id,n) return PositiveID(id) and Finite(n,0,1000) end) end
    if key=='hunterTalents' then
        local talents=ns.HunterData and ns.HunterData.talents or {}
        return Map(value,function(name,n) return S.Text(name) and talents[name] and Finite(n,0,talents[name].max) and n==math.floor(n) end)
    end
    if key=='ratingConversions' then
        local supported={Crit=true,Hit=true,SpellCrit=true,SpellHit=true,Haste=true,Dodge=true,Parry=true,Block=true}
        return Map(value,function(stat,n) return S.Text(stat) and supported[stat] and Finite(n,0.000001,100000) end)
    end
    if key=='textColours' then
        -- Colour tokens (review G12): only known keys, each a complete RGB in 0..1.
        return Map(value,function(name,colour)
            return S.Text(name) and ns.COLOUR_DEFAULTS[name]~=nil and ns.ValidColour(colour) and Map(colour,function(index) return S.Number(index) and index>=1 and index<=3 and index==math.floor(index) end)
        end)
    end
    if key=='popColours' then
        -- Pop-up colors (0.5.6): known parts only, each an RGB or RGBA in 0..1.
        return Map(value,function(name,colour)
            return S.Text(name) and ns.POP_COLOUR_PARTS[name]==true and Map(colour,function(index,n)
                return S.Number(index) and index==math.floor(index) and index>=1 and index<=4 and Finite(n,0,1)
            end) and S.Number(colour[1]) and S.Number(colour[2]) and S.Number(colour[3])
        end)
    end
    if key=='plannerColours' then
        -- GEAR-NEW-1 5.4.3: the panel border (RGBA) and background (RGB), each in 0..1.
        return Map(value,function(name,colour)
            return S.Text(name) and ns.PLANNER_COLOUR_DEFAULTS[name]~=nil and Map(colour,function(index,n)
                return S.Number(index) and index==math.floor(index) and index>=1 and index<=(name=='border' and 4 or 3) and Finite(n,0,1)
            end) and S.Number(colour[1]) and S.Number(colour[2]) and S.Number(colour[3])
        end)
    end
    if key=='markerColours' then
        return Map(value,function(name,colour)
            return S.Text(name) and (name=='upgrade' or name=='greed') and Map(colour,function(index,n)
                return S.Number(index) and index==math.floor(index) and index>=1 and index<=3 and Finite(n,0,1)
            end) and S.Number(colour[1]) and S.Number(colour[2]) and S.Number(colour[3])
        end)
    end
    return Map(value,function(id,rate)
        return PositiveID(id) and Map(rate,function(field,n)
            return S.Text(field) and ((field=='ppm' and Finite(n,0,60)) or (field=='chance' and Finite(n,0,100)) or (field=='icd' and Finite(n,0,600)))
        end) and ((rate.ppm~=nil)~=(rate.chance~=nil))
    end)
end
local function WeightLibrary(value)
    local stats={};for _,stat in ipairs(ns.Weights.STATS) do stats[stat]=true end
    return Map(value,function(name,scale)
        return S.Text(name) and #name<=100 and Map(scale,function(stat,n)
            return S.Text(stat) and (stats[stat] and Finite(n,0,100000) or stat=='weapons' and S.Text(n) and CHOICES.weaponStyle[n])
        end)
    end)
end
function ns.ValidateProfile(payload)
    if not S.Table(payload) or not S.Number(payload.version) or payload.version~=1 or not S.Table(payload.settings) then return nil,'Unsupported Gear profile' end
    local out={version=1,settings={}}
    for key,default in pairs(ns.CHAR_DEFAULTS) do
        local value=payload.settings[key]
        if value~=nil then
            if type(default)=='boolean' and S.Plain(value) and type(value)=='boolean' then out.settings[key]=value
            elseif LIMITS[key] and S.Number(value) and value>=LIMITS[key][1] and value<=LIMITS[key][2] then out.settings[key]=value
            elseif CHOICES[key] and S.Text(value) and CHOICES[key][value] then out.settings[key]=value
            elseif key=='targetType' and S.Text(value) and #value<=40 then out.settings[key]=value
            elseif key=='popBorderStyle' and S.Text(value) and #value<=128 then out.settings[key]=value
            else return nil,'Invalid Gear profile setting: ' .. key end
        end
    end
    if payload.settings.spec~=nil and (not S.Text(payload.settings.spec) or #payload.settings.spec>64) then return nil,'Invalid Gear profile spec' end
    out.settings.spec=payload.settings.spec
    for _,key in ipairs({'rotation','procRates','ratingConversions','markerColours','hunterTalents','textColours','popColours','plannerColours'}) do
        if payload.settings[key]~=nil then
            if not NestedSetting(key,payload.settings[key]) then return nil,'Invalid Gear profile table: ' .. key end
            out.settings[key]=S.Copy(payload.settings[key])
        end
    end
    if payload.rules~=nil then
        local valid=Map(payload.rules,function(key,value)
            if key=='locked' then return Map(value,function(slot,on) return PositiveID(slot) and slot<=24 and S.Plain(on) and type(on)=='boolean' end) end
            if key=='ignore' then return Map(value,function(id,on) return PositiveID(id) and S.Plain(on) and type(on)=='boolean' end) end
            if key=='ignoreLinks' then return Map(value,function(link,on) return S.Text(link) and #link<=512 and link:find('item:%d+') and S.Plain(on) and type(on)=='boolean' end) end
            return false
        end)
        if not valid then return nil,'Invalid Gear profile equipment rules' end
        out.rules=S.Copy(payload.rules)
    end
    for _,key in ipairs({'weights','imported'}) do
        if payload[key]~=nil then
            if not WeightLibrary(payload[key]) then return nil,'Invalid Gear profile weight library' end
            out[key]=S.Copy(payload[key])
        end
    end
    return out
end
-- A profile (another character's, or an imported one) carries looks only (reviews R3-3, R4-3). Older
-- payloads that carry every setting still validate; their other keys are ignored. Lists and the weight
-- library come in only when this character has its own Include toggle on.
function ns.ApplyProfile(payload)
    local value,why=ns.ValidateProfile(payload);if not value then S.Note('profile',why);return false end
    applying=true
    local c=ns.Char()
    for key,v in pairs(value.settings) do if LOOKS[key] then c[key]=v end end
    if value.rules and c.profileIncludeRules then for _,key in ipairs({'locked','ignore','ignoreLinks'}) do c[key]=value.rules[key] or {} end end
    if c.profileIncludeWeights then
        if value.weights then ns.Account().weights=value.weights end
        if value.imported then ns.Account().imported=value.imported end
    end
    local ok=S.Call('apply Gear profile',ns.Changed,'items');applying=false;return ok
end
local PROFILE_KEY='fhkGearSettings'
ns.PROFILE_STORE_KEY=PROFILE_KEY
local seenProfile,seenPayload
local registeredDark,registeredHide=false,false
local function ActiveProfile()
    local e=rawget(_G,'EllesmereUI')
    local profile=S.Table(e) and S.Read(e.GetActiveProfileData)
    return S.Table(profile) and profile or nil
end
-- The active Ellesmere profile through the public EllesmereUI.GetActiveProfileData() (Tier A), or nil; Notify's
-- Match Action Bars reads its addons.EllesmereUIActionBars (RF-GEAR-06).
ns.EllesmereActiveProfile=ActiveProfile
function ns.StoreProfile()
    if applying then return end
    local profile=ActiveProfile()
    if not profile then return false end -- Character settings remain usable before profiles initialize.
    local c=ns.Char()
    profile[PROFILE_KEY]=ns.ExportProfile(c.profileIncludeWeights,c.profileIncludeRules)
    seenProfile,seenPayload=profile,profile[PROFILE_KEY]
    return true
end
function ns.SyncProfile()
    local profile=ActiveProfile()
    if not profile then return false end
    local payload=profile[PROFILE_KEY]
    -- The previous bridge stored Gear inside Companion's table. Copy it once without deleting the
    -- source, so old installs, profile copies and recovery snapshots retain their saved choices.
    if payload==nil and S.Table(profile.fhkEllesmere) then
        local legacy=profile.fhkEllesmere[PROFILE_KEY]
        local value=legacy and ns.ValidateProfile(legacy)
        if value then payload=S.Copy(value);profile[PROFILE_KEY]=payload end
    end
    seenProfile,seenPayload=profile,payload
    if payload~=nil then
        local ok=ns.ApplyProfile(payload)
        if ns.QueueOptionsRefresh then ns.QueueOptionsRefresh(true) end
        return ok
    end
    return ns.StoreProfile()
end
function ns.CheckProfileSwitch()
    if applying then return end
    local profile=ActiveProfile()
    if profile and (profile~=seenProfile or profile[PROFILE_KEY]~=seenPayload) then ns.SyncProfile() end
end
function ns.InstallProfileBridge()
    local e=rawget(_G,'EllesmereUI')
    if not S.Table(e) then return false end
    if not registeredDark and type(e.RegisterDarkModeRefresh)=='function' then
        registeredDark=S.Call('Gear profile callback',e.RegisterDarkModeRefresh,ns.CheckProfileSwitch)
    end
    if not registeredHide and type(e.RegisterOnHide)=='function' then
        registeredHide=S.Call('Gear profile panel callback',e.RegisterOnHide,e,ns.CheckProfileSwitch)
    end
    return ns.SyncProfile()
end
