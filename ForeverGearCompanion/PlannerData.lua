-- Forever Gear Companion: the planner's item data (GEAR-NEW-1 phase 2, scope 5.2 steps 1-3, 4.5, 5.6).
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S=ns.Safe
local D={}
ns.PlannerData=D
-- The load-on-demand data addon ForeverGearCompanionData (scope 5.6; F6.GN1.P1), generated per client build by
-- FHK-Ellesmere-Patch/tools/GenerateGearItemData.js from the dev kit's item scan and the client tables. Its files fill
-- one global, FGC_ITEMS; the planner takes it on its first open and clears the global. Gear works without it (B1).
D.ADDON='ForeverGearCompanionData'
-- The row schema the generator writes (header.schema); a data addon of another schema is not used.
D.SCHEMA=1
-- One row per item, positional, in the order of scope 5.6 (schema 1, fixed by the phase 1 generator):
-- - FLAGS: nil or a table {unique, uniqueCategory, uniqueLimit, suffixable, random, quest, partialLines, cut, unknownStats};
-- - STATS: a flat list {statIndex, value, ...}, statIndex into header.stats (client ITEM_MOD keys; armour is ARMOR);
-- - LINES: a list of indexes into header.lines (the effect-line texts Gear's parser reads);
-- - CLASSMASK, RACEMASK: bit n-1 for class or race ID n, nil (or -1) everyone; STANDING 1-8 (Hated to Exalted).
-- FGC_ITEMS = {header = {schema, build, buildNumber, partial, coverage, stats, lines, ...}, items = {[id] = row},
--   suffixes = {[id] = {{id = bonusListID, name, stats, est}, ...}},
--   sources = {crafted = {[id] = {skillLineID, rank}}, professions = {[skillLineID] = name}, factions = {[id] = name}}}
local R={NAME=1,ICON=2,QUALITY=3,ILVL=4,REQ=5,CLASS=6,SUB=7,INVTYPE=8,BIND=9,SET=10,FLAGS=11,STATS=12,
    DMIN=13,DMAX=14,SPEED=15,ARMOR=16,CAPACITY=17,HASTE=18,AMMODPS=19,LINES=20,CLASSMASK=21,RACEMASK=22,
    SKILL=23,SKILLRANK=24,FACTION=25,STANDING=26,PVPRANK=27}
D.ROW=R
local data,state,index=nil,'none',nil -- state: none (not asked yet), loaded, failed
function D.State() return state end
local function Num(v) return S.Number(v) and v or nil end
-- First open, out of combat (scope 5.2 step 1): one LoadAddOn inside a pcall; the global is cleared at once.
function D.Load()
    if state=='loaded' then return true end
    if state=='failed' or S.Read(InCombatLockdown)==true then return false end
    local ok,loaded,reason=S.Call('planner data',C_AddOns and C_AddOns.LoadAddOn,D.ADDON)
    local t=rawget(_G,'FGC_ITEMS')
    rawset(_G,'FGC_ITEMS',nil)
    if not ok or loaded==false or not (S.Table(t) and S.Table(t.header) and S.Table(t.items)) then
        -- Not installed is a normal case: the providers rank instead (Amendment B, GN1BR-3), so only a data
        -- addon that is there and fails is recorded.
        state='failed'
        if reason~='MISSING' then S.Note('planner data','Planner item data unavailable') end
        return false
    end
    if t.header.schema~=D.SCHEMA then
        state='failed'
        S.Note('planner data','Planner item data is for another Gear version')
        return false
    end
    data,state=t,'loaded'
    if not S.Table(data.suffixes) then data.suffixes={} end
    if not S.Table(data.sources) then data.sources={} end
    return true
end
function D.Header() return data and data.header or nil end
-- True when the loaded data holds a row for this item (Amendment B B5.1 step 7: nothing is read twice).
function D.Has(id) return index~=nil and index.rows[id]~=nil end
-- Class and race masks: bit n-1 for class or race ID n; nil, 0 or a negative mask means everyone.
local function Bit(mask,n)
    if not S.Number(mask) or mask<=0 then return true end
    if not S.Number(n) or n<1 then return false end
    return math.floor(mask/2^(n-1))%2==1
end
D.Bit=Bit
-- The index (scope 5.2 step 2, GN1B-21): this class's rows, bucketed by required level in 5-level bands.
-- Kept: weapons, armour this class ever wears, and for Hunters projectiles (6) and quivers (11). Left out:
-- weapon Miscellaneous (2:14) and Fishing Poles (2:20). The full table is dropped afterwards.
local function Keep(row,classID,classFile)
    local class,sub=row[R.CLASS],row[R.SUB]
    if not Bit(row[R.CLASSMASK],classID) then return false end
    if (Num(row[R.REQ]) or 1)>ns.MAX_LEVEL then return false end
    if class==2 then return sub~=14 and sub~=20 end
    if class==4 then
        local armor=ns.Engine.ARMOR[classFile]
        if row[R.INVTYPE]=='INVTYPE_CLOAK' or not (S.Number(sub) and sub>=1 and sub<=4) then return true end
        return not armor or sub<=armor[1]
    end
    return (class==6 or class==11) and classFile=='HUNTER'
end
function D.Index()
    if index then return index end
    if state~='loaded' or not S.Table(data.items) then return nil end
    local _,classFile,classID=S.Read(UnitClass,'player')
    if not (S.Text(classFile) and S.Number(classID)) then return nil end
    local bands,rows,count={},{},0
    for id,row in pairs(data.items) do
        if S.Number(id) and S.Table(row) and Keep(row,classID,classFile) then
            local band=math.floor((math.max(1,Num(row[R.REQ]) or 1)-1)/5)+1
            bands[band]=bands[band] or {}
            bands[band][#bands[band]+1]=id
            rows[id]=row;count=count+1
        end
    end
    for _,list in pairs(bands) do table.sort(list) end
    index={bands=bands,rows=rows,count=count,classID=classID,classFile=classFile}
    data.items=nil
    return index
end
function D.Band(level) return math.floor((math.max(1,level)-1)/5)+1 end
-- Proficiency (one rule for the index and the drawer, GN1R-7, GN1Q-13). Skill line IDs: wago.tools SkillLine
-- at 70291 (scope 4.7 P-B8); item subclasses as scope 5.3.7. Returns {['class:sub'] = 'now' or 'at40'}.
-- 'class:subclass' keys, made once each (no string building per row in a pass).
local typeKeys={}
function D.TypeKey(class,sub)
    local t=typeKeys[class]
    if not t then t={};typeKeys[class]=t end
    local key=t[sub]
    if not key then key=tostring(class) .. ':' .. tostring(sub);t[sub]=key end
    return key
end
local ARMOR_LINES={{415,1},{414,2},{413,3},{293,4},{433,6}}
local WEAPON_LINES={{44,0},{172,1},{45,2},{46,3},{54,4},{160,5},{229,6},{43,7},{55,8},{136,10},{473,13},{173,15},{176,16},{226,18},{228,19}}
local SHIELDS={WARRIOR=true,PALADIN=true,SHAMAN=true}
local function SkillRank(line)
    local info=S.Read(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID,line)
    if not (S.Table(info) and S.Number(info.rank)) then return nil end
    return info.rank+(S.Number(info.modifier) and info.modifier or 0)
end
D.SkillRank=SkillRank
function D.Proficiency(level,lookahead)
    local out={}
    local _,classFile=S.Read(UnitClass,'player')
    local armor=S.Text(classFile) and ns.Engine.ARMOR[classFile]
    local target=math.min(ns.MAX_LEVEL,level+(lookahead or 0))
    -- Everyone knows Cloth: no answer for it means the skill lines are unreadable.
    if SkillRank(415) then
        for _,p in ipairs(ARMOR_LINES) do local r=SkillRank(p[1]);if r and r>0 then out['4:' .. p[2]]='now' end end
        for _,p in ipairs(WEAPON_LINES) do local r=SkillRank(p[1]);if r and r>0 then out['2:' .. p[2]]='now' end end
    else
        -- Fallback (GN1Q-13): every armour subclass up to the class table's value, Shields for Warriors,
        -- Paladins and Shamans, and the subclasses of the worn weapons.
        out.fallback=true
        if armor then for sub=1,(level>=40 and armor[1] or armor[2]) do out['4:' .. sub]='now' end end
        if SHIELDS[classFile] then out['4:6']='now' end
        for _,slot in ipairs({16,17,18}) do
            local link=S.Read(GetInventoryItemLink,'player',slot)
            local info=S.Text(link) and ns.Items.Read(link) or nil
            if info and not info.missing and info.classID==2 and S.Number(info.subclassID) then out['2:' .. info.subclassID]='now' end
        end
    end
    -- Mail for Hunters and Shamans, Plate for Warriors and Paladins, once level + lookahead reaches 40.
    if armor and level<40 and target>=40 and armor[1]>armor[2] and out['4:' .. armor[1]]~='now' then out['4:' .. armor[1]]='at40' end
    return out
end
-- Can this character wear the row (class and race masks, proficiency, required skill), within the level
-- window? ctx: {classID, raceID, otherFaction, prof, window}. Returns ok and the level a lookahead
-- proficiency needs (40) or nil. Projectiles and quivers pass here; their own rows judge them.
function D.Admit(row,ctx)
    if (Num(row[R.REQ]) or 1)>ctx.window then return false end
    if not ctx.otherFaction and not Bit(row[R.RACEMASK],ctx.raceID) then return false end
    local class,sub=row[R.CLASS],row[R.SUB]
    local profLevel
    if class==4 then
        if row[R.INVTYPE]~='INVTYPE_CLOAK' and S.Number(sub) and (sub>=1 and sub<=4 or sub==6) then
            local p=ctx.prof[D.TypeKey(4,sub)]
            if not p then return false end
            if p=='at40' then profLevel=40 end
        end
    elseif class==2 then
        if ctx.prof[D.TypeKey(2,sub)]~='now' then return false end
    elseif class~=6 and class~=11 then return false end
    local skill,rank=Num(row[R.SKILL]),Num(row[R.SKILLRANK])
    -- A required skill (a profession item): with readable skill lines, no answer means not learned.
    if skill and rank and rank>0 and not ctx.prof.fallback then
        local have=SkillRank(skill)
        if not have or have<rank then return false end
    end
    return true,profLevel
end
local function AddStatList(raw,list)
    local names=data.header.stats
    if not (S.Table(list) and S.Table(names)) then return end
    for i=1,#list-1,2 do
        local key,value=names[list[i]],list[i+1]
        if S.Text(key) and S.Number(value) then raw[key]=(raw[key] or 0)+value end
    end
end
-- A cheap weighted sum for the prefilter (scope 5.2 step 4): stats, armour and weapon or ammo DPS.
local function CheapList(list,loc,w)
    local names,E,sum=data.header.stats,ns.Engine,0
    if not (S.Table(list) and S.Table(names)) then return 0 end
    for i=1,#list-1,2 do
        local stat=ns.Weights.ITEM_MOD[names[list[i]] or '']
        local value=list[i+1]
        if stat and S.Number(value) then
            local weight
            if stat=='DPS' then weight=E.RANGED[loc] and (w.RangedDPS or w.DPS) or E.MELEE[loc] and (w.MeleeDPS or w.DPS) or w.DPS
            else weight=E.StatWeight(w,stat) end
            if S.Number(weight) then sum=sum+weight*value end
        end
    end
    return sum
end
function D.Cheap(row,variant,w)
    local loc=row[R.INVTYPE]
    local sum=CheapList(row[R.STATS],loc,w)+(variant and CheapList(variant.stats,loc,w) or 0)
    if S.Number(row[R.ARMOR]) and S.Number(w.Armor) then sum=sum+row[R.ARMOR]*w.Armor end
    return sum
end
function D.Variants(id,row)
    local flags=row[R.FLAGS]
    local list=data.suffixes[id]
    if S.Table(flags) and flags.suffixable and S.Table(list) and #list>0 then return list end
    return nil
end
-- Record to item (scope 5.2 step 3): the shape Items.Read returns, parsed by Gear's own parser.
-- profLevel: 40 for a family learned at 40 (D.Admit). The planner admits only what this character can
-- wear, so the only block left is the level: such items are levelOnly (judged at the lookahead level).
function D.Info(id,row,variant,profLevel)
    local flags=S.Table(row[R.FLAGS]) and row[R.FLAGS] or {}
    local name=S.Text(row[R.NAME]) and row[R.NAME] or ('Item ' .. id)
    local info={link='item:' .. id,id=id,name=name,icon=Num(row[R.ICON]),quality=Num(row[R.QUALITY]) or 1,
        itemLevel=Num(row[R.ILVL]) or 0,reqLevel=Num(row[R.REQ]) or 1,equipLoc=S.Text(row[R.INVTYPE]) and row[R.INVTYPE] or '',
        classID=Num(row[R.CLASS]),subclassID=Num(row[R.SUB]),bindType=Num(row[R.BIND]),setID=Num(row[R.SET]) and row[R.SET]>0 and row[R.SET] or nil,
        stats={},usable=true,usableKnown=true,lineStats={},unparsed={},unknown={},rawRatings={},planned=true}
    if info.bindType==2 then info.bound='boe' elseif info.bindType==1 then info.bound='bop' end
    local raw={}
    AddStatList(raw,row[R.STATS])
    if variant then
        AddStatList(raw,variant.stats)
        info.bonusListID=Num(variant.id)
        if S.Text(variant.name) then info.name=name .. ' ' .. variant.name;info.suffix=variant.name end
        if variant.est then info.unknown[#info.unknown+1]='Suffix stats estimated' end
    end
    if Num(row[R.ARMOR]) and row[R.ARMOR]>0 and raw.RESISTANCE0_NAME==nil then raw.RESISTANCE0_NAME=row[R.ARMOR] end
    local fromStats=ns.Items.AddStats(info,raw)
    local dmin,dmax=Num(row[R.DMIN]),Num(row[R.DMAX])
    if dmin and dmax then info.damageMin,info.damageMax=dmin,dmax;info.stats.Damage=(dmin+dmax)/2 end
    info.speed=Num(row[R.SPEED])
    -- Ammo DPS goes where AmmoDPS reads it when the scan's stats lack it (GN1Z-4).
    if info.classID==6 and not S.Number(info.stats.DPS) and Num(row[R.AMMODPS]) then info.stats.DPS=row[R.AMMODPS] end
    info.capacity,info.quiverHaste=Num(row[R.CAPACITY]),Num(row[R.HASTE])
    if flags.unique then info.unique=true end
    if S.Text(flags.uniqueCategory) then info.uniqueCategory,info.uniqueLimit=flags.uniqueCategory,Num(flags.uniqueLimit) or 1 end
    info.questItem=flags.quest and true or nil
    local lines,texts={},data.header.lines
    if S.Table(row[R.LINES]) and S.Table(texts) then
        for _,i in ipairs(row[R.LINES]) do local text=texts[i];if S.Text(text) then lines[#lines+1]={text} end end
    end
    ns.Items.ParseLines(info,lines,fromStats)
    if flags.random and not variant then info.unknown[#info.unknown+1]='Random suffix: stats vary' end
    if flags.unknownStats then info.unknown[#info.unknown+1]='Some stats were secret when scanned' end
    if flags.partialLines then info.unknown[#info.unknown+1]='Some tooltip lines were not scanned' end
    if flags.cut then info.unknown[#info.unknown+1]='Line may be cut' end
    local need=math.max(info.reqLevel,profLevel or 0)
    info.planLevel=need
    if need>ns.Level() then info.usable,info.levelOnly,info.reason=false,true,('Requires level %d'):format(need) end
    return info
end
-- Bind on Equip by the data (bind type 2): the Bind on Equip Only filter (Amendment E E2) acts on it.
function D.BoE(row) return S.Table(row) and row[R.BIND]==2 or false end
-- Source kinds from the client tables (scope 4.5 step 1): crafted, bind on equip, vendor (reputation or PvP).
function D.Kinds(id,row)
    local crafted=S.Table(data.sources.crafted) and data.sources.crafted[id]~=nil
    local boe=row[R.BIND]==2
    local vendor=Num(row[R.FACTION])~=nil and Num(row[R.STANDING])~=nil or (Num(row[R.PVPRANK]) or 0)>0
    return crafted,boe,vendor
end
local STANDING={'Hated','Hostile','Unfriendly','Neutral','Friendly','Honored','Revered','Exalted'}
local function Standing(n)
    local label=rawget(_G,'FACTION_STANDING_LABEL' .. tostring(n))
    if S.Text(label) then return label end
    return STANDING[n]
end
-- The generator's sources in chain order, each {kind, line, tip} (scope 4.5.1); none means unknown.
-- Built only for shown rows; a missing name leaves the kind's word alone.
function D.Sources(id,row)
    local out={}
    local src=data.sources
    local craft=S.Table(src.crafted) and src.crafted[id]
    if S.Table(craft) then
        local prof=S.Table(src.professions) and src.professions[craft[1]]
        local rank=Num(craft[2])
        if S.Text(prof) then
            out[#out+1]={kind='crafted',line='Crafted: ' .. prof .. (rank and (' ' .. rank) or ''),tip='Crafted with ' .. prof .. (rank and (' (skill ' .. rank .. ')') or '')}
        else out[#out+1]={kind='crafted',line='Crafted',tip='Crafted'} end
    end
    if row[R.BIND]==2 then out[#out+1]={kind='boe',line='Bind on Equip',tip='Binds when equipped: you can buy or trade for it'} end
    local faction,standing=Num(row[R.FACTION]),Num(row[R.STANDING])
    if faction and standing then
        local fname=S.Table(src.factions) and src.factions[faction]
        local label=Standing(standing)
        if S.Text(fname) and label then out[#out+1]={kind='vendor',line=fname .. ': ' .. label,tip='Reputation reward: ' .. fname .. ', ' .. label}
        else out[#out+1]={kind='vendor',line='Vendor',tip='Vendor'} end
    end
    local pvp=Num(row[R.PVPRANK])
    if pvp and pvp>0 then out[#out+1]={kind='vendor',line='PvP rank ' .. pvp,tip='PvP reward: rank ' .. pvp} end
    if #out==0 then out[1]={kind='unknown',line='?',tip='Source unknown. Click the ? to copy a Wowhead Forever address.'} end
    return out
end
-- The build dot (scope 5.3.3): complete, partial, stale (built for another client build) or none.
function D.BuildState()
    if state~='loaded' then return 'none' end
    local h=data.header
    local _,build=S.Read(GetBuildInfo)
    build=S.Text(build) and tonumber(build) or Num(build)
    if not (Num(h.buildNumber) and build) or h.buildNumber~=build then return 'stale' end
    if h.partial then return 'partial' end
    return 'complete'
end
local DOT={complete='upgrade',partial='caution',stale='plannerQuiet',none='plannerQuiet'}
function D.BuildToken() return DOT[D.BuildState()] end
-- Drawer labels (GN1Q-6): the client's subclass name, else this table.
local LABELS={['4:1']='Cloth',['4:2']='Leather',['4:3']='Mail',['4:4']='Plate',['4:6']='Shields',
    ['2:0']='One-Handed Axes',['2:1']='Two-Handed Axes',['2:2']='Bows',['2:3']='Guns',['2:4']='One-Handed Maces',
    ['2:5']='Two-Handed Maces',['2:6']='Polearms',['2:7']='One-Handed Swords',['2:8']='Two-Handed Swords',
    ['2:10']='Staves',['2:13']='Fist Weapons',['2:15']='Daggers',['2:16']='Thrown',['2:18']='Crossbows',['2:19']='Wands'}
function D.TypeLabel(key)
    local class,sub=key:match('^(%d+):(%d+)$')
    local name=class and S.Read(C_Item and C_Item.GetItemSubClassInfo,tonumber(class),tonumber(sub))
    if S.Text(name) and name~='' then return name end
    return LABELS[key] or key
end
-- Tests only: forget the loaded data.
function D.Reset() data,state,index=nil,'none',nil end
