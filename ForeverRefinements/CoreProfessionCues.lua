if EUI_CLIENT_BLOCKED then return end
-- Profession Cap Cue (core: every class; G-NEW-11, scopes/G-NEW-11-profession-cap-cue.md revision 2,
-- ROADMAP F4.G11). Warnings > Leveling > PROFESSIONS. One short caution cue on the warning lane at the
-- moment a learned profession's base skill reaches its current trained cap ("Skinning 150/150: At current
-- cap"). Ellesmere DataBars' Professions blocks already show rank/cap on a bar; this adds only the alert
-- they lack, plus a link row to them. It never claims a higher rank, a trainer, a cost or a level.
-- Route (documented, Forever UI source 70338): C_TradeSkillUI.GetProfessionSkillLineID(Enum.Profession.X)
-- gives each profession's skill line from the client itself; C_SkillInfo.GetSkillLineInfoByID(id) gives
-- its base rank and maxRank (tempPoints and modifier are left out). A missing, failing, secret, NaN or
-- infinite answer reads as unknown: nothing is shown, and that line's session state is cleared.
-- The first readable value of a line (login, reload, enable, profile switch, learning it) is a baseline:
-- only a change of the rank/cap pair that lands on the cap cues, once per pair per session.
-- Tier A only: Blizzard APIs, our warning lane (NS.ShowEllesmereWarning) and the options kit; no Ellesmere
-- hook, wrapper or `_` read; DataBars is never read.
-- Off: no event, no driver job, no read. On: SKILL_LINES_CHANGED and PLAYER_ENTERING_WORLD through the
-- hub; a burst is coalesced into one 0.5 s driver job that ends when nothing waits; in combat the read
-- waits for combat to end (NS.AfterCombat) and then reads fresh values.
-- This file also hosts the Weapon Skill Cue (G-NEW-21, ROADMAP F8.G21) at its end: its own feature that
-- shares the skill-line reader (Line) and the sound list.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local P={}
NS.ProfessionCap=P
local DEFAULTS={enabled=false,secondary=false,hold=8,sound='none'}
local HOLD_MIN,HOLD_MAX=3,30
local TOKEN='professionCue'
local LANE='professionCap'   -- the warning lane key
local KEY='professionCap'    -- hub, driver and combat-queue key
local TICK=.5
local NAME='Profession Cap Cue'
local SAMPLE='Mining 75/75: At current cap'
-- Code switch (CHANGELOG F4.G11): Include Secondary Skills stays greyed until probe P11-5 classifies the
-- secondary lines in game (scope s5); true makes the row live. The setting is kept either way.
local SECONDARY_READY=false
local SECONDARY_TIP='This option waits for the in-game secondary skill checks.'
-- Enum.Profession names (ProfessionConstantsDocumentation.lua): the vanilla professions only.
local PRIMARY={'Alchemy','Blacksmithing','Enchanting','Engineering','Herbalism','Leatherworking','Mining','Skinning','Tailoring'}
local SECONDARY={'Cooking','FirstAid','Fishing'}

-- Settings: the profile key `professionCap` (Profiles.lua PROFILE_KEYS). Missing reads as the defaults and
-- nothing is written until a setter runs (the search pre-build reads too).
local function Validate(t)
    local h=rawget(t,'hold')
    if h~=nil and (NS.IsSecret(h) or type(h)~='number' or h~=h or h<HOLD_MIN or h>HOLD_MAX or h%1~=0) then t.hold=nil end
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db.professionCap)~='table' then return DEFAULTS end
    end
    return NS.Settings('professionCap',DEFAULTS,Validate)
end
P.Settings=Settings
-- The cue color: the saved swatch (hunterColors, per profile), else the Bootstrap token.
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
P.Token=Token
-- The saved sound, or 'none' when it is missing or unknown: the live call never passes nil (a nil would
-- keep the lane's default sound).
local function Sound()
    local v=NS.SafeString(Settings().sound)
    if v=='none' or (v and NS.ValidEllesmereCueSound and NS.ValidEllesmereCueSound(v)) then return v end
    return 'none'
end
P.Sound=Sound
local function SoundChoices()
    if NS.EllesmereCueSoundChoices then return NS.EllesmereCueSoundChoices() end
    return {none='None'},{'none'}
end

-- Reads.
local function Finite(v)
    v=NS.SafeNumber(v)
    if v and v>-math.huge and v<math.huge then return v end
end
local function Now() local f=_G.GetTime;local t=type(f)=='function' and f() or nil;return type(t)=='number' and t or 0 end
-- id -> 'primary' or 'secondary', from the client; nil while the route cannot answer (asked again later).
local lines
local function SkillLines()
    if lines then return lines end
    local T,E=_G.C_TradeSkillUI,_G.Enum
    local get=type(T)=='table' and T.GetProfessionSkillLineID
    local enum=type(E)=='table' and E.Profession
    if type(get)~='function' or type(enum)~='table' then return nil end
    local out,n={},0
    local function Add(list,kind)
        for _,name in ipairs(list) do
            local value=Finite(enum[name])
            local id=value and Finite((NS.SafeRead(get,value)))
            if id and id>0 and id%1==0 and not out[id] then out[id]=kind;n=n+1 end
        end
    end
    Add(PRIMARY,'primary');Add(SECONDARY,'secondary')
    if n>0 then lines=out end
    return lines
end
-- A learned line's base rank, cap and name, or nil when anything is unknown.
local function Line(id)
    local S=_G.C_SkillInfo
    local info=NS.SafeRead(type(S)=='table' and S.GetSkillLineInfoByID,id)
    if type(info)~='table' then return nil end
    local header,sid=info.isHeader,info.skillID
    if NS.IsSecret(header) or header==true then return nil end
    if sid~=nil and (NS.IsSecret(sid) or sid~=id) then return nil end
    local rank,cap=Finite(info.rank),Finite(info.maxRank)
    if not rank or not cap or rank<1 or cap<1 or rank>cap then return nil end
    local name=NS.SafeString(info.name)
    if not name or name=='' then return nil end
    return rank,cap,name
end
P.Line=Line

-- Session state (never saved): the last readable pair per line and the last pair cued.
local enabled=false
local seenRank,seenCap,cuedRank,cuedCap={}, {}, {}, {}
local pending,expires,lastText=false,nil,nil
local headerEye=false
local Tick
local function Forget()
    for k in pairs(seenRank) do seenRank[k]=nil end
    for k in pairs(seenCap) do seenCap[k]=nil end
    for k in pairs(cuedRank) do cuedRank[k]=nil end
    for k in pairs(cuedCap) do cuedCap[k]=nil end
end
local function Hide()
    expires=nil
    if NS.HideEllesmereWarning then NS.HideEllesmereWarning(LANE) end
end
local function PaintPreview() if NS.RepaintEllesmereLevelingPreview then NS.RepaintEllesmereLevelingPreview() end end
local function Cue(name,rank,cap)
    lastText=name..' '..rank..'/'..cap..': At current cap'
    if not NS.ShowEllesmereWarning then return end
    NS.ShowEllesmereWarning(LANE,lastText,Token(),false,false,Sound())
    expires=Now()+Settings().hold
    NS.Driver(KEY,Tick,TICK)
end
local function Evaluate()
    if not enabled then return end
    local list=SkillLines()
    if not list then return end
    local secondary=SECONDARY_READY and Settings().secondary==true
    for id,kind in pairs(list) do
        local rank,cap,name
        if kind=='primary' or secondary then rank,cap,name=Line(id) end
        if not rank then
            seenRank[id],seenCap[id],cuedRank[id],cuedCap[id]=nil,nil,nil,nil
        else
            local was,wasCap=seenRank[id],seenCap[id]
            seenRank[id],seenCap[id]=rank,cap
            if rank==cap and was and (was~=rank or wasCap~=cap) and not (cuedRank[id]==rank and cuedCap[id]==cap) then
                cuedRank[id],cuedCap[id]=rank,cap
                Cue(name,rank,cap)
            end
        end
    end
end
P.Evaluate=Evaluate
function Tick()
    if pending then pending=false;NS.AfterCombat(KEY,Evaluate) end
    if expires and Now()>=expires then Hide() end
    if not pending and not expires then NS.Driver(KEY,nil) end
end
local function Queue()
    if not enabled then return end
    pending=true
    if not NS.DriverHas(KEY) then NS.Driver(KEY,Tick,TICK) end
end

-- Every setter that changes what is read, every profile switch (Profiles.lua Resync) and login: the
-- session state starts again from a baseline.
function NS.SyncEllesmereProfessionCap()
    local on=Settings().enabled==true
    NS.Driver(KEY,nil);NS.CancelAfterCombat(KEY)
    pending=false
    if enabled or expires then Hide() end
    Forget()
    enabled=on
    if not on then
        NS.OffAll(KEY)
        lines=nil
        if headerEye then headerEye=false;PaintPreview() end
        return
    end
    NS.On('SKILL_LINES_CHANGED',KEY,Queue)
    NS.On('PLAYER_ENTERING_WORLD',KEY,Queue)
    Queue()
    PaintPreview()
end
-- Reset Professions: the hold, sound and cue color back to the defaults; Profession Cap Cue and Include Secondary Skills
-- stay on or off (AGENTS P4, F4.R360-RESETS).
function P.Reset()
    local s=Settings(true)
    for k in pairs(DEFAULTS) do if k~='enabled' and k~='secondary' then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereProfessionCap()
end

-- The public state read (the dev kit's next /fdk verify records it; probes P11-1 to P11-5): what the route
-- returns for each profession line now, raw (secret values as 'secret'), and the feature's own state.
-- Builds tables: for diagnostics only, never from a hot path.
local FIELDS={'skillID','name','rank','maxRank','tempPoints','modifier','isHeader','skillLineCategoryID','parentSkillLineID'}
function P.State()
    local list=SkillLines()
    local out={}
    local S=_G.C_SkillInfo
    for id,kind in pairs(list or {}) do
        local t={id=id,kind=kind}
        local info=NS.SafeRead(type(S)=='table' and S.GetSkillLineInfoByID,id)
        if type(info)=='table' then
            for _,k in ipairs(FIELDS) do local v=info[k];if NS.IsSecret(v) then t[k]='secret' else t[k]=v end end
            t.readRank,t.readCap=Line(id)
        end
        t.seenRank,t.seenCap,t.cuedRank,t.cuedCap=seenRank[id],seenCap[id],cuedRank[id],cuedCap[id]
        out[#out+1]=t
    end
    table.sort(out,function(a,b) return a.id<b.id end)
    return {enabled=enabled,route=list~=nil,secondaryReady=SECONDARY_READY,secondary=Settings().secondary==true,
        hold=Settings().hold,sound=Sound(),pending=pending,job=NS.DriverHas(KEY),cueShown=expires~=nil,lastText=lastText,
        events=NS.EventSubscribers and NS.EventSubscribers('SKILL_LINES_CHANGED') or nil,lines=out}
end

-- The eye (G-NEW-12 s5.1, N8): untimed, it adds the cue sample to the Warnings > Leveling header
-- (LevelingQoL.lua draws it) in the cue color and the lane's font: the last real cue of this session, else
-- a fixed sample. No lane row, timer or sound; clicks lead to the master row.
if NS.SetEllesmereLevelingPreviewLines then
    NS.SetEllesmereLevelingPreviewLines('professionCap',60,{professionCap={'PROFESSIONS',NAME}},1,function(add)
        if not (headerEye and Settings().enabled==true) then return end
        add(lastText or SAMPLE,Token(),'professionCap')
    end)
end
function P.SetHeaderEye(on)
    on=on==true and Settings().enabled==true
    if on==headerEye then return end
    headerEye=on
    PaintPreview()
end
P.HeaderEye=function() return headerEye end

-- Options: Warnings > Leveling > PROFESSIONS (RefinementOptions.lua). Building reads and writes no settings.
function NS.AddEllesmereProfessionCapOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Off() return Settings().enabled~=true end
    local function Put(k,v)
        Settings(true)[k]=v
        if k=='enabled' or k=='secondary' then NS.SyncEllesmereProfessionCap() else PaintPreview() end
    end
    local master={type='toggle',text=NAME,
        tooltip='A short cue on the warning lane the moment a profession reaches its current skill cap.',
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end,
        preview={tip='Preview the cue in the header',show=function() P.SetHeaderEye(true) end,hide=function() P.SetHeaderEye(false) end,
            disabled=Off,disabledTooltip=NAME}}
    local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,'Profession Cue Color')
    if sw then
        local set=sw.setValue
        sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
        sw.setValue=function(...) set(...);PaintPreview() end
        sw.disabled=Off;sw.disabledTooltip=NAME
        master.swatches={sw}
    end
    local values,order=SoundChoices()
    master.cog={title=NAME,disabled=Off,disabledTooltip=NAME,rows={
        {type='slider',label='Cue Hold Time (Sec)',min=HOLD_MIN,max=HOLD_MAX,step=1,
            tooltip='How long the cue stays on the warning lane, in seconds.',
            get=function() return Settings().hold end,
            set=function(v) v=NS.SafeNumber(v);if v and v>=HOLD_MIN and v<=HOLD_MAX then Put('hold',math.floor(v+.5)) end end},
        {type='dropdown',label='Sound',values=values,order=order,tooltip='The sound played with the cue. Choosing one plays it once.',
            get=Sound,
            set=function(v)
                if type(v)~='string' or not (v=='none' or (NS.ValidEllesmereCueSound and NS.ValidEllesmereCueSound(v))) then return end
                Put('sound',v)
                if v~='none' and NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,LANE..'Preview') end
            end}}}
    local secondary={type='toggle',text='Include Secondary Skills',tooltip='Also cues Cooking, First Aid and Fishing.',
        disabled=function() return Off() or not SECONDARY_READY end,
        disabledTooltip=function() if Off() then return NAME end return SECONDARY_TIP end,
        getValue=function() return SECONDARY_READY and Settings().secondary==true end,
        -- Held (as Resurrection's Accept Spirit Healer): no setter until the switch is on.
        setValue=SECONDARY_READY and function(v) Put('secondary',v==true) end or nil}
    Row(master,secondary)
    -- Nil while DataBars is not loaded: then no row and no gap (N13).
    local link=NS.EllesmereNativeLink and NS.EllesmereNativeLink('Profession Blocks','EllesmereUIDataBars','DataBars',nil,nil,
        'Ellesmere DataBars can show each profession\'s rank and cap on a bar.')
    if link then Row(link,NS.EllesmereKitBlank and NS.EllesmereKitBlank() or blank) end
    local tip='Restores the cue timing, sound and color to their defaults. Profession Cap Cue and Include Secondary Skills stay on or off.'
    Row(NS.EllesmereSectionReset and NS.EllesmereSectionReset('Professions',P.Reset,tip,{NAME,'Include Secondary Skills'})
        or {type='button',text='Reset Professions',tooltip=tip,onClick=P.Reset},blank)
end

NS.On('PLAYER_LOGIN','professionCap.boot',function()
    NS.Off('PLAYER_LOGIN','professionCap.boot')
    NS.SyncEllesmereProfessionCap()
end)

-- Weapon Skill Cue (core: every class; G-NEW-21, scopes/G-NEW-21-weapon-skill-cue.md with its Review and the
-- Lead verification, ROADMAP F8.G21). Warnings > Leveling > WEAPON SKILL. Its own feature: own keys, lane key,
-- token, section and Reset; it shares only the guarded skill-line reader (Line), Finite, Now and the sound
-- list above. One caution cue when the weapon in hand (main hand, off-hand weapon, ranged; Feral Combat in a
-- druid form) has maxRank - rank at or above Behind By ("Bows 40/150: Behind"; several lines in one cue).
-- A weapon type never trained (no readable line, or rank 1) stays quiet (lead, G21R-1), and each line cues at
-- most once per session (never saved). Item route (documented, scope D4): ItemLocation:CreateFromEquipmentSlot
-- (FrameXML mixin, Blizzard_FrameXMLUtil/ItemUtil.lua:332), C_Item.DoesItemExist / GetItemID /
-- GetItemInfoInstant (ItemDocumentation.lua:131, :551, :659). Subclass to skill line: the client's own table
-- (Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua:19-35), Feral Combat 3014 (:37) in any druid form
-- (:631, GetShapeshiftForm, FrameXML global SD-16). Tier A only.
-- Off: no event, driver job, read or frame. On: PLAYER_EQUIPMENT_CHANGED (weapon slots only), PLAYER_LEVEL_UP,
-- PLAYER_ENTERING_WORLD and, for druids, UPDATE_SHAPESHIFT_FORM through the hub; SKILL_LINES_CHANGED only as a
-- one-shot after login, a level-up or an unknown read (G21R-5); a burst is one 0.5 s driver job that ends when
-- nothing waits; in combat the check waits for combat to end and then reads fresh values.
do
local W={}
NS.WeaponSkillCue=W
local DEFAULTS={enabled=false,gap=25,hold=8,sound='none'}
local GAP_MIN,GAP_MAX,GAP_STEP=10,100,5
local TOKEN='weaponSkillCue'
local LANE='weaponSkill'
local KEY='weaponSkill'
local NAME='Weapon Skill Cue'
local SAMPLE='Bows 40/150: Behind'
local SLOTS={16,17,18} -- INVSLOT_MAINHAND, INVSLOT_OFFHAND, INVSLOT_RANGED (Blizzard_FrameXMLBase/Constants.lua:151-153)
local FERAL=3014
-- Enum.ItemWeaponSubclass name -> skill line (PaperDollFrameStats.lua:19-35).
local SKILL_OF={Sword1H=43,Axe1H=44,Bows=45,Guns=46,Mace1H=54,Sword2H=55,Staff=136,Mace2H=160,Axe2H=172,Dagger=173,
    Thrown=176,Crossbow=226,Wand=228,Polearm=229,Unarmed=162}

local function Validate(t)
    local h=rawget(t,'hold')
    if h~=nil and (NS.IsSecret(h) or type(h)~='number' or h~=h or h<HOLD_MIN or h>HOLD_MAX or h%1~=0) then t.hold=nil end
    local g=rawget(t,'gap')
    if g~=nil and (NS.IsSecret(g) or type(g)~='number' or g~=g or g<GAP_MIN or g>GAP_MAX or g%GAP_STEP~=0) then t.gap=nil end
end
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db.weaponSkillCue)~='table' then return DEFAULTS end
    end
    return NS.Settings('weaponSkillCue',DEFAULTS,Validate)
end
W.Settings=Settings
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
W.Token=Token
local function Sound()
    local v=NS.SafeString(Settings().sound)
    if v=='none' or (v and NS.ValidEllesmereCueSound and NS.ValidEllesmereCueSound(v)) then return v end
    return 'none'
end
W.Sound=Sound

-- Reads. subclass id -> skill line, built once from the client's enum (nil while it is missing).
local skillOf
local function SkillMap()
    if skillOf then return skillOf end
    local E=_G.Enum
    local sub=type(E)=='table' and E.ItemWeaponSubclass
    if type(sub)~='table' then return nil end
    local out,n={},0
    for name,line in pairs(SKILL_OF) do
        local v=Finite(sub[name])
        if v and v>=0 and v%1==0 then out[v]=line;n=n+1 end
    end
    if n>0 then skillOf=out end
    return skillOf
end
local locs={} -- one ItemLocation per slot, made once
local function SlotLine(slot)
    local C,L=_G.C_Item,_G.ItemLocation
    if type(C)~='table' or type(L)~='table' or type(L.CreateFromEquipmentSlot)~='function' then return nil end
    local loc=locs[slot]
    if not loc then
        loc=NS.SafeRead(L.CreateFromEquipmentSlot,L,slot)
        if type(loc)~='table' then return nil end
        locs[slot]=loc
    end
    if not NS.SafeTrue(C.DoesItemExist,loc) then return nil end
    local id=Finite((NS.SafeRead(C.GetItemID,loc)))
    if not id or id<1 or type(C.GetItemInfoInstant)~='function' then return nil end
    local ok,_,_,_,_,_,classID,subID=pcall(C.GetItemInfoInstant,id)
    if not ok then return nil end
    classID,subID=Finite(classID),Finite(subID)
    local E=_G.Enum
    local weapon=type(E)=='table' and type(E.ItemClass)=='table' and Finite(E.ItemClass.Weapon)
    if not classID or not subID or not weapon or classID~=weapon then return nil end
    local map=SkillMap()
    return map and map[subID] or nil
end
W.SlotLine=SlotLine
local function Druid()
    local _,class=NS.SafeRead(_G.UnitClass,'player')
    return class=='DRUID'
end
local function InForm()
    local v=Finite((NS.SafeRead(_G.GetShapeshiftForm)))
    return v~=nil and v~=0
end

-- Session state (never saved): the lines cued this session, the checked lines of the last check.
local enabled,druid=false,false
local cued={}
local want,wantN={},0
local pending,expires,lastText,skillArmed,retried=false,nil,nil,false,false
local headerEye=false
local parts={}
local Tick,Queue
local function Hide()
    expires=nil
    if NS.HideEllesmereWarning then NS.HideEllesmereWarning(LANE) end
end
local function PaintPreview() if NS.RepaintEllesmereLevelingPreview then NS.RepaintEllesmereLevelingPreview() end end
local function Want(line)
    for i=1,wantN do if want[i]==line then return end end
    wantN=wantN+1;want[wantN]=line
end
-- A one-shot SKILL_LINES_CHANGED: armed after login, a level-up or an unknown read; dropped when it fires. The
-- check it starts never re-arms it, so a line that stays unknown cannot turn it into a listener on every skill-up.
local function ArmSkill(on)
    if on==skillArmed then return end
    skillArmed=on
    if on then NS.On('SKILL_LINES_CHANGED',KEY,function() NS.Off('SKILL_LINES_CHANGED',KEY);skillArmed=false;retried=true;Queue() end)
    else NS.Off('SKILL_LINES_CHANGED',KEY) end
end
local function Evaluate()
    if not enabled then return end
    for i=wantN,1,-1 do want[i]=nil end
    wantN=0
    local unknown=false
    if druid and InForm() then Want(FERAL)
    else
        for i=1,#SLOTS do local line=SlotLine(SLOTS[i]);if line then Want(line) end end
    end
    local gap=Settings().gap
    local n=0
    for i=1,wantN do
        local id=want[i]
        if not cued[id] then
            local rank,cap,name=Line(id)
            if not rank then unknown=true
            elseif rank>1 and cap-rank>=gap then
                cued[id]=true
                n=n+1;parts[n]=name..' '..rank..'/'..cap
            end
        end
    end
    for i=#parts,n+1,-1 do parts[i]=nil end
    if unknown and not retried then ArmSkill(true) end
    retried=false
    if n==0 then return end
    lastText=table.concat(parts,', ',1,n)..': Behind'
    if not NS.ShowEllesmereWarning then return end
    NS.ShowEllesmereWarning(LANE,lastText,Token(),false,false,Sound())
    expires=Now()+Settings().hold
    NS.Driver(KEY,Tick,TICK)
end
W.Evaluate=Evaluate
function Tick()
    if pending then pending=false;NS.AfterCombat(KEY,Evaluate) end
    if expires and Now()>=expires then Hide() end
    if not pending and not expires then NS.Driver(KEY,nil) end
end
function Queue()
    if not enabled then return end
    pending=true
    if not NS.DriverHas(KEY) then NS.Driver(KEY,Tick,TICK) end
end
local function OnEquip(_,slot)
    slot=Finite(slot)
    if slot==16 or slot==17 or slot==18 then Queue() end
end
local function Refresh() ArmSkill(true);Queue() end

-- Every setter that changes what is read and every profile switch (Profiles.lua Resync). The lines already
-- cued stay cued for the session (at most once per weapon per session).
function NS.SyncEllesmereWeaponSkillCue()
    local on=Settings().enabled==true
    NS.Driver(KEY,nil);NS.CancelAfterCombat(KEY)
    pending=false
    if enabled or expires then Hide() end
    enabled=on
    skillArmed,retried=false,false
    NS.OffAll(KEY)
    if not on then
        if headerEye then headerEye=false;PaintPreview() end
        return
    end
    druid=Druid()
    NS.On('PLAYER_EQUIPMENT_CHANGED',KEY,OnEquip)
    NS.On('PLAYER_LEVEL_UP',KEY,Refresh)
    NS.On('PLAYER_ENTERING_WORLD',KEY,Refresh)
    if druid then NS.On('UPDATE_SHAPESHIFT_FORM',KEY,Queue) end
    Refresh()
    PaintPreview()
end
-- Reset Weapon Skill: the gap, hold, sound and cue color back to the defaults; Weapon Skill Cue stays on or off (AGENTS
-- P4, F4.R360-RESETS).
function W.Reset()
    local s=Settings(true)
    for k in pairs(DEFAULTS) do if k~='enabled' then s[k]=nil end end
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereWeaponSkillCue()
end

-- The public state read (the dev kit's /fdk verify; probes P21-1 to P21-4): per slot the item's line, the
-- raw route answer (secret values as 'secret') and the gap; the Feral Combat line; the feature's own state.
-- Builds tables: for diagnostics only, never from a hot path.
local FIELDS={'skillID','name','rank','maxRank','tempPoints','modifier'}
local function Raw(id)
    local t={id=id}
    local S=_G.C_SkillInfo
    local info=NS.SafeRead(type(S)=='table' and S.GetSkillLineInfoByID,id)
    if type(info)=='table' then
        for _,k in ipairs(FIELDS) do local v=info[k];if NS.IsSecret(v) then t[k]='secret' else t[k]=v end end
        local rank,cap=Line(id)
        t.readRank,t.readCap=rank,cap
        t.gap=rank and cap-rank or nil
    end
    t.cued=cued[id]==true
    return t
end
function W.State()
    local slots={}
    for i=1,#SLOTS do
        local line=SlotLine(SLOTS[i])
        slots[i]={slot=SLOTS[i],line=line,read=line and Raw(line) or nil}
    end
    return {enabled=enabled,druid=druid,inForm=druid and InForm() or false,feral=druid and Raw(FERAL) or nil,slots=slots,
        gap=Settings().gap,hold=Settings().hold,sound=Sound(),pending=pending,job=NS.DriverHas(KEY),skillArmed=skillArmed,
        cueShown=expires~=nil,lastText=lastText,route=SkillMap()~=nil and type(_G.ItemLocation)=='table'}
end

-- The eye (G-NEW-12 s5.1, N8): untimed, it adds the cue sample to the Warnings > Leveling header, after
-- PROFESSIONS (60) and before RESURRECTION (80). No lane row, timer or sound; clicks lead to the master row.
if NS.SetEllesmereLevelingPreviewLines then
    NS.SetEllesmereLevelingPreviewLines('weaponSkill',70,{weaponSkill={'WEAPON SKILL',NAME}},1,function(add)
        if not (headerEye and Settings().enabled==true) then return end
        add(lastText or SAMPLE,Token(),'weaponSkill')
    end)
end
function W.SetHeaderEye(on)
    on=on==true and Settings().enabled==true
    if on==headerEye then return end
    headerEye=on
    PaintPreview()
end
W.HeaderEye=function() return headerEye end

-- Options: Warnings > Leveling > WEAPON SKILL (RefinementOptions.lua). Building reads and writes no settings.
function NS.AddEllesmereWeaponSkillCueOptions(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Off() return Settings().enabled~=true end
    local function Put(k,v)
        Settings(true)[k]=v
        if k=='enabled' then NS.SyncEllesmereWeaponSkillCue()
        else
            if k=='gap' then Queue() end
            PaintPreview()
        end
    end
    local master={type='toggle',text=NAME,
        tooltip='A short cue on the warning lane when the skill of the weapon in your hands is far below its cap.',
        getValue=function() return Settings().enabled==true end,setValue=function(v) Put('enabled',v==true) end,
        preview={tip='Preview the cue in the header',show=function() W.SetHeaderEye(true) end,hide=function() W.SetHeaderEye(false) end,
            disabled=Off,disabledTooltip=NAME}}
    local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,'Weapon Skill Cue Color')
    if sw then
        local set=sw.setValue
        sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
        sw.setValue=function(...) set(...);PaintPreview() end
        sw.disabled=Off;sw.disabledTooltip=NAME
        master.swatches={sw}
    end
    local values,order=SoundChoices()
    master.cog={title=NAME,disabled=Off,disabledTooltip=NAME,rows={
        -- Step 5 (N23 deviation, G21R-3): weapon caps rise 5 per level.
        {type='slider',label='Behind By',min=GAP_MIN,max=GAP_MAX,step=GAP_STEP,
            tooltip='How many points below its cap a weapon skill must be before the cue shows.',
            get=function() return Settings().gap end,
            set=function(v)
                v=NS.SafeNumber(v)
                if v and v>=GAP_MIN and v<=GAP_MAX then Put('gap',math.floor(v/GAP_STEP+.5)*GAP_STEP) end
            end},
        {type='slider',label='Cue Hold Time (Sec)',min=HOLD_MIN,max=HOLD_MAX,step=1,
            tooltip='How long the cue stays on the warning lane, in seconds.',
            get=function() return Settings().hold end,
            set=function(v) v=NS.SafeNumber(v);if v and v>=HOLD_MIN and v<=HOLD_MAX then Put('hold',math.floor(v+.5)) end end},
        {type='dropdown',label='Sound',values=values,order=order,tooltip='The sound played with the cue. Choosing one plays it once.',
            get=Sound,
            set=function(v)
                if type(v)~='string' or not (v=='none' or (NS.ValidEllesmereCueSound and NS.ValidEllesmereCueSound(v))) then return end
                Put('sound',v)
                if v~='none' and NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,LANE..'Preview') end
            end}}}
    Row(master,blank)
    local tip='Restores the cue settings and color to their defaults. Weapon Skill Cue stays on or off.'
    Row(NS.EllesmereSectionReset and NS.EllesmereSectionReset('Weapon Skill',W.Reset,tip,{NAME})
        or {type='button',text='Reset Weapon Skill',tooltip=tip,onClick=W.Reset},blank)
end

NS.On('PLAYER_LOGIN','weaponSkill.boot',function()
    NS.Off('PLAYER_LOGIN','weaponSkill.boot')
    NS.SyncEllesmereWeaponSkillCue()
end)
end
