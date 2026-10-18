-- Forever Gear Companion: the planner's run-time candidate providers (GEAR-NEW-1 Amendment B, F6.GN1.B).
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S=ns.Safe
local C={}
ns.PlannerCandidates=C
-- The providers while the data addon is absent (Amendment B B5.1, Amendment C C5.1): AtlasLoot Forever's tables
-- (AtlasLoot Sources on), the bags (and the bank while its containers read), the quest log, QuestieDB (Questie
-- Sources on, part C3) and the Auction House results the player browsed (Auction House Prices on, part C4). Each
-- gives {id, link, sources, random}; the planner reads them live through Gear's own Items.Read and ranks them only
-- with E.Verdict and E.Score. Nothing here runs while the planner is hidden or off.
--
-- Amendment C C6: the three source switches (plannerAtlasLootLoad, plannerQuestie, plannerAuction) are character
-- settings, off for every player: Core.lua DEFAULTS and Profiles.lua CHARACTER_SETTINGS (F6.GN1.D follow-up).
--
-- AtlasLoot Forever is GPL v2 and is read, never copied (GEAR-NEW-2 s4, s6.2; ruling R-4): its loaded tables
-- are walked read-only in session memory, nothing is written to them or saved and no AtlasLoot function is hooked.
-- Gear loads only the three modules ruling R-C1 names, behind Load AtlasLoot Tables (below). Entry points (cited,
-- not copied): the global and its tostring prefix
-- (AtlasLootClassic/Init.lua:28-41), ItemDB:Get (ItemDB/ItemDB.lua:113), content GetName and
-- GetNameForItemTable with raw = true (:508, :554), GetContentType (:499), GetDifficultys (:388) and
-- GetItemTableType (:422); the created item and minimum skill of a craft spell from Data/Profession.lua
-- GetCreatedItemID (:4669) and GetProfessionData (:4633; row layout :76).
C.ADDON,C.MODULE,C.CONTINUED='AtlasLootClassic','AtlasLootClassic_DungeonsAndRaids','AtlasLootContinued'
-- Amendment C C1 (GN1C-2): the dungeon module, then the Crafting, Collections (World Epics only) and Factions
-- modules, each only when it is loaded (the player opened it in AtlasLoot, or Load AtlasLoot Tables loaded it:
-- part C2, ruling R-C1). {module, source kind, the one content read}.
local MODULES={{C.MODULE,'dungeon'},{'AtlasLootClassic_Crafting','crafted'},{'AtlasLootClassic_Collections','world','WorldEpics'},
    {'AtlasLootClassic_Factions','reputation'}}
C.MODULES=MODULES
local MAX_CONTENTS,MAX_BOSSES,MAX_DIFFS,MAX_ROWS,MAX_CHAIN,MAX_PLACES=400,64,10,200,4,3
local index,job=nil,nil -- index: the finished walk; job: the walk in progress
local errors,broken=0,false
local closedAt=nil
local Q={errors=0,broken=false} -- the QuestieDB provider's session state (part C3, below)
local byIdCache,byIdCount={},0 -- planned items' sources by id (Amendment D D6, C.SourcesById below)

local function Plain(v) return S.Text(v) and v or nil end
-- Names without inline icons, atlases or colour codes (Forever names carry an icon, data.lua:29).
local function Strip(text)
    if not S.Text(text) then return nil end
    text=text:gsub('|T.-|t',''):gsub('|A.-|a',''):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
    text=text:match('^%s*(.-)%s*$')
    return text~='' and text or nil
end
C.Strip=Strip
local function Fail(message)
    errors=errors+1
    S.Note('atlasloot',message or 'AtlasLoot Forever read failed')
    if errors>=3 then broken=true;index,job=nil,nil end
end

-- Provider check (GEAR-NEW-2 s6.2, Amendment B B5.4): cheap, every pass and every options paint.
-- Returns 'ok' or the reason the option is unavailable: off, absent, continued, module or broken.
function C.State()
    if ns.Char().plannerAtlasLoot~=true then return 'off' end
    if broken then return 'broken' end
    local al=rawget(_G,'AtlasLoot')
    local owner=S.Table(al) and S.Read(tostring,al) or nil
    if S.Text(owner) and owner:find('^'..C.CONTINUED) then return 'continued' end
    if not ns.AddOnLoaded(C.ADDON) or not S.Table(al) then return 'absent' end
    if not (S.Text(owner) and owner:find('^'..C.ADDON)) then
        -- An unnamed table (F6.GN1-ALF, 2026-10-16): AtlasLoot Forever "Forever 1.60.1" names itself only when its
        -- Version line matches "v<n>.<n>.<n>" (AtlasLootClassic/Init.lua:15; the name is set at :35-41, after the
        -- format that fails without a revision), so its global has no name. It counts as AtlasLoot Forever while
        -- AtlasLoot Forever is loaded and AtlasLoot Continued is not; a named other owner stays refused.
        if S.Text(owner) and not owner:find('^table:') then return 'absent' end
        if ns.AddOnLoaded(C.CONTINUED) then return 'continued' end
    end
    if not (S.Table(al.ItemDB) and type(al.ItemDB.Get)=='function') then return 'broken' end
    if not ns.AddOnLoaded(C.MODULE) then return 'module' end
    return 'ok'
end
C.REASONS={off='AtlasLoot Sources is off.',absent='This option requires the AtlasLoot Forever addon.',
    continued='AtlasLoot Continued is loaded; this option reads AtlasLoot Forever.',
    module='Open AtlasLoot once to load its dungeon loot.',broken='AtlasLoot Forever could not be read; AtlasLoot Sources is off until you reload.'}
function C.Active() return C.State()=='ok' end

-- Load AtlasLoot Tables (Amendment C part C2; ruling R-C1, verbatim limits): C_AddOns.LoadAddOn
-- (AddOnsDocumentation.lua:347) for exactly these three LoadOnDemand modules, only while the planner, AtlasLoot
-- Sources and Load AtlasLoot Tables are on and the provider check passes; only out of combat and after a player act
-- (the switch turned on, or a planner open: C.StartLoads), never at login; at most once per module per session;
-- never a module the player disabled (IsAddOnLoadable :304, GetAddOnEnableState :98), never an AtlasLoot Continued
-- or PvP module. AtlasLoot runs a full garbage collection on each of its modules' loads (Loader.lua:78-81,
-- GN1CR-2), so the loads are spaced and each one's time is recorded for probe P-AC-1 (C.LoadLog). The modules stay
-- loaded until reload; switching off unloads nothing.
local LOADABLE={'AtlasLootClassic_Crafting','AtlasLootClassic_Collections','AtlasLootClassic_Factions'}
C.LOADABLE,C.LOAD_SPACING=LOADABLE,2
local loadTried,loadLog,loadWaiting={},{},false
local function Disabled(name)
    if S.Read(C_AddOns and C_AddOns.IsAddOnLoadable,name)~=true then return true end
    local who=S.Read(UnitName,'player')
    local state=S.Read(C_AddOns.GetAddOnEnableState,name,S.Text(who) and who or nil)
    return S.Number(state) and state==0 or false
end
local function NextModule()
    for _,name in ipairs(LOADABLE) do
        if not loadTried[name] and not ns.AddOnLoaded(name) and not Disabled(name) then return name end
    end
end
-- 'ok', or why the switch cannot act: 'atlas' (AtlasLoot Sources off), the provider check's state, or
-- 'unloadable' (every module disabled, missing or failed to load, and none loaded).
function C.LoadState()
    if ns.Char().plannerAtlasLoot~=true then return 'atlas' end
    local st=C.State()
    if st~='ok' then return st end
    for _,name in ipairs(LOADABLE) do if ns.AddOnLoaded(name) or not loadTried[name] and not Disabled(name) then return 'ok' end end
    return 'unloadable'
end
C.REASONS.unloadable='AtlasLoot\'s Crafting, Collections and Factions modules are disabled or could not be loaded.'
local LoadNext
LoadNext=function()
    loadWaiting=false
    local c=ns.Char()
    if not (c.plannerEnabled==true and c.plannerAtlasLootLoad==true) or C.LoadState()~='ok' then return end
    if S.Read(InCombatLockdown)~=false then return end -- in combat, or unknown: the next player act tries again
    local name=NextModule()
    if not name then return end
    loadTried[name]=true
    local t0=S.Read(debugprofilestop)
    local ok,loaded,value=S.Call('atlasloot load',C_AddOns and C_AddOns.LoadAddOn,name)
    local t1=S.Read(debugprofilestop)
    loadLog[#loadLog+1]={name=name,loaded=ok and loaded==true or false,reason=S.Text(value) and value or nil,
        ms=S.Number(t0) and S.Number(t1) and t1-t0 or nil,at=S.Time()}
    if NextModule() then
        loadWaiting=true
        if not S.Call('atlasloot load timer',C_Timer and C_Timer.After,C.LOAD_SPACING,LoadNext) then loadWaiting=false end
    end
end
function C.StartLoads() if not loadWaiting then LoadNext() end end
-- True while a spaced load waits: the planner's walk waits for it, so the index is built once.
function C.Loading() return loadWaiting end
function C.LoadLog() return loadLog end

-- The index (Amendment B B5.1 step 1.2): itemID -> packed place (one number; a small list for an item in 2-3
-- places). place = ((content * 64) + boss) * 2 + otherFaction. Per content {name, min, max, raid, bosses, ids}.
local function Pack(ci,bi,other) return (ci*64+bi)*2+(other and 1 or 0) end
function C.Unpack(p) return math.floor(p/128),math.floor(p/2)%64,p%2==1 end
local function AddPlace(items,id,p)
    local cur=items[id]
    if cur==nil then items[id]=p;return true end
    if type(cur)=='number' then if cur==p then return false end;items[id]={cur,p};return true end
    if #cur>=MAX_PLACES then return false end
    for i=1,#cur do if cur[i]==p then return false end end
    cur[#cur+1]=p
    return true
end
function C.Places(id)
    local cur=index and index.items[id]
    if cur==nil then return nil end
    if type(cur)=='number' then return {cur} end
    return cur
end
-- A difficulty's item rows, following a number alias or GetItemsFromDiff within the same boss read-only, at
-- most 4 steps; a string (another module) or a longer chain is left out as unknown (GEAR-NEW-2 s6.2).
local function DiffRows(boss,di,depth)
    local v=boss[di]
    depth=depth or 0
    if depth>MAX_CHAIN then return nil end
    if type(v)=='number' then
        if v==di or not (S.Number(v) and v>=1 and v<=MAX_DIFFS) then return nil end
        return DiffRows(boss,v,depth+1)
    end
    if not S.Table(v) then return nil end
    local from=v.GetItemsFromDiff
    if from==nil then return v,nil end
    if not (S.Number(from) and from~=di) then return nil end
    local base,baseExtra=DiffRows(boss,from,depth+1)
    if not base then return nil end
    return v,base,baseExtra
end
local function ReadRows(list,visit)
    for i=1,math.min(#list,MAX_ROWS) do
        local row=list[i]
        if S.Table(row) then
            local id=row[2]
            if S.Number(id) and id>0 and id==math.floor(id) then visit(id,row[1]) end
        end
    end
end
local function Faction()
    local f=S.Read(UnitFactionGroup,'player')
    return S.Text(f) and f:lower() or nil
end
-- AtlasLoot's item table type for one difficulty (ItemDB.lua:149-171: the difficulty's TableType, else the boss's,
-- the items', the content's; none is the module's first type, an item table). GN1C-2: "Item" rows hold item ids,
-- "Profession" rows craft spell ids; any other type, or one that cannot be named, is skipped.
local function TableKind(storage,content,boss,diff)
    local tt=S.Table(diff) and diff.TableType or boss.TableType or content.items.TableType or content.TableType
    if tt==nil then return 'Item' end
    local t=S.Number(tt) and S.Read(storage.GetItemTableType,storage,tt) or nil
    local name=S.Table(t) and t[1]
    return (name=='Item' or name=='Profession') and name or nil
end
-- A craft spell's created item, minimum skill and AtlasLoot profession index (Profession.lua:18-34, :76); a recipe
-- that creates nothing (an enchant) gives nil.
local function Created(prof,spell)
    local id=S.Read(prof.GetCreatedItemID,spell)
    if not (S.Number(id) and id>0 and id==math.floor(id)) then return nil end
    local data=S.Read(prof.GetProfessionData,spell)
    data=S.Table(data) and data or {}
    return id,S.Number(data[3]) and data[3] or nil,S.Number(data[2]) and data[2] or nil
end
-- A Factions table's standing (C4.4): its first rows hold a "f<factionID>rep<standing>" token (data.lua:67).
local function Standing(rows)
    for i=1,math.min(#rows,4) do
        local v=S.Table(rows[i]) and rows[i][2]
        if S.Text(v) then
            local f,n=v:match('^f(%d+)rep(%d)$')
            if n then return tonumber(n),tonumber(f) end
        end
    end
end
-- One content, inside a pcall boundary by the caller. kind: the module's source kind; prof: AtlasLoot's
-- profession data (Profession rows are skipped without it).
local function WalkContent(storage,key,ci,diffs,faction,classic,kind,prof)
    local content=storage[key]
    if not (S.Table(content) and S.Table(content.items)) then return nil end
    if content.IgnoreAsSource then return nil end
    -- Only AtlasLoot's classic tables (ItemDB.lua:73 stamps each content); TBC tables are never walked (GN1AB-8).
    if content.gameVersion~=classic then return nil end
    local name=Strip(S.Read(content.GetName,content,true)) or Strip(Plain(content.name))
    local typeName=content.ContentType~=nil and S.Read(content.GetContentType,content) or nil
    local range=content.LevelRange
    local lo,hi
    if S.Table(range) and S.Number(range[2]) and S.Number(range[3]) and range[2]<=range[3] then lo,hi=range[2],range[3] end
    local out={key=key,kind=kind or 'dungeon',name=name,min=lo,max=hi,raid=S.Text(typeName) and typeName:find('Raid')~=nil or false,bosses={},ids={},
        instanceID=S.Number(content.InstanceID) and content.InstanceID or nil} -- GEAR-NEW-1E3: the Dungeon Reminder's match (data.lua InstanceID)
    if out.kind=='reputation' then out.standing,out.faction={},S.Number(content.FactionID) and content.FactionID or nil end
    local seen={}
    for bi=1,math.min(#content.items,MAX_BOSSES-1) do
        local boss=content.items[bi]
        if S.Table(boss) and not boss.IgnoreAsSource and boss.link==nil then
            out.bosses[bi]=Strip(S.Read(content.GetNameForItemTable,content,bi,true)) or Strip(Plain(boss.name))
            for di=1,math.min(#diffs,MAX_DIFFS) do
                local d=diffs[di]
                local unique=S.Table(d) and Plain(d.uniqueName) or nil
                local factionDiff=unique=='alliance' or unique=='horde'
                local other=factionDiff and unique~=faction or false
                local rows,base=DiffRows(boss,di)
                local tk=rows and TableKind(storage,content,boss,boss[di]) or nil
                if tk=='Profession' and not prof then tk=nil end
                if tk then
                    if out.standing and not out.standing[bi] then
                        local n,f=Standing(rows)
                        if n then out.standing[bi]=n;out.faction=out.faction or f end
                    end
                    local held={}
                    local function Add(id,pos)
                        if pos~=nil then held[pos]=true end
                        if AddPlace(index.items,id,Pack(ci,bi,other)) and not seen[id] then seen[id]=true;out.ids[#out.ids+1]=id end
                    end
                    local visit=Add
                    if tk=='Profession' then
                        visit=function(spell,pos)
                            local id,skill,pi=Created(prof,spell)
                            if not id then return end
                            if not index.spell[id] then index.spell[id],index.skill[id],index.prof[id]=spell,skill,pi end
                            Add(id,pos)
                        end
                    end
                    ReadRows(rows,visit)
                    if base then ReadRows(base,function(id,pos) if pos==nil or not held[pos] then visit(id,pos) end end) end
                end
            end
        end
    end
    return out
end
-- One module's difficulties and content keys (sorted), or nil and the failure. only: the one content read.
local function Contents(storage,only)
    local ok,diffs=S.Call('atlasloot difficulties',storage.GetDifficultys,storage)
    if not ok or not S.Table(diffs) then return nil end
    local keys={}
    if only then
        if S.Table(storage[only]) then keys[1]=only end
    else
        for k,v in pairs(storage) do
            if S.Text(k) and k~='__atlaslootdata' and S.Table(v) and S.Table(v.items) and #keys<MAX_CONTENTS then keys[#keys+1]=k end
        end
        table.sort(keys)
    end
    return diffs,keys
end
-- The set of extra modules loaded now (GN1CR-13): the index is rebuilt when the player loads one in AtlasLoot.
local function Mods()
    local sig=0
    for i=2,#MODULES do if ns.AddOnLoaded(MODULES[i][1]) then sig=sig+2^(i-1) end end
    return sig
end
-- The walk, in chunks under the planner's frame budget, out of combat (Amendment B B7). Returns true while
-- work is left. budget: contents (or module opens) per call.
function C.IndexStep(budget)
    if index and index.mods~=Mods() then index,job=nil,nil end
    if index and index.done then return false end
    if C.State()~='ok' or S.Read(InCombatLockdown)==true then return false end
    local al=rawget(_G,'AtlasLoot')
    if not job then
        local ok,storage=S.Call('atlasloot get',al.ItemDB.Get,al.ItemDB,C.MODULE)
        if not ok or not S.Table(storage) then Fail('AtlasLoot dungeon table unavailable');return false end
        local diffs,keys=Contents(storage)
        if not diffs then Fail('AtlasLoot difficulties unavailable');return false end
        local classic=S.Number(al.CLASSIC_VERSION_NUM) and al.CLASSIC_VERSION_NUM or 1
        local data=S.Table(al.Data) and al.Data or nil
        local prof=data and S.Table(data.Profession) and data.Profession or nil
        index={revision=S.Number(al.__addonrevision) and al.__addonrevision or 0,contents={},items={},skill={},spell={},prof={},done=false,mods=Mods()}
        job={m=1,storage=storage,diffs=diffs,keys=keys,k=1,faction=Faction(),classic=classic,prof=prof}
    end
    budget=S.Number(budget) and budget>0 and budget or 4
    while budget>0 do
        budget=budget-1
        if job.k>#job.keys then
            -- The next extra module, only when it is loaded already (never loaded here: C2, R-C1).
            job.m=job.m+1
            local mod=MODULES[job.m]
            if not mod then index.done=true;job=nil;return false end
            job.keys,job.k={},1
            if ns.AddOnLoaded(mod[1]) then
                local ok,storage=S.Call('atlasloot get',al.ItemDB.Get,al.ItemDB,mod[1])
                local diffs,keys
                if ok and S.Table(storage) then diffs,keys=Contents(storage,mod[3]) end
                if diffs then job.storage,job.diffs,job.keys=storage,diffs,keys
                else Fail('AtlasLoot ' .. mod[1] .. ' could not be read');if broken then return false end end
            end
        else
            local key=job.keys[job.k]
            local ci=#index.contents+1
            local ok,content=S.Call('atlasloot content',WalkContent,job.storage,key,ci,job.diffs,job.faction,job.classic,MODULES[job.m][2],job.prof)
            if not ok then Fail('AtlasLoot content could not be read: ' .. tostring(key));if broken then return false end
            elseif content then index.contents[ci]=content end
            job.k=job.k+1
        end
    end
    return true
end
function C.Index() return index and index.done and index or nil end
-- Session cache (GN1BR-4, lead ruling): the index is built on the planner's first open in a session, and an open
-- more than 5 minutes after the last close, a new AtlasLoot revision or the option going off drop it.
function C.Opened()
    local now=S.Time()
    if closedAt and now-closedAt>300 then index,job=nil,nil;Q.index,Q.job,Q.win=nil,nil,nil end
    local al=rawget(_G,'AtlasLoot')
    if index and S.Table(al) and S.Number(al.__addonrevision) and al.__addonrevision~=index.revision then index,job=nil,nil end
    closedAt=nil
    byIdCache,byIdCount={},0
end
function C.Closed()
    closedAt=S.Time();job=nil
    if index and not index.done then index=nil end
    Q.job=nil
    if Q.index and not Q.index.done then Q.index=nil end
    if Q.win and not Q.win.done then Q.win=nil end
end
function C.Drop() index,job=nil,nil end


-- The instance window (Amendment B B5.2): a content is in range when [min, max] overlaps [L, L + A + 2]; the
-- next instance is the dungeon not in range with the lowest min above L + A; raids only from their own min.
-- A content with no range (classic raids) takes a "~" range from the required levels of its items read so far;
-- before any is read it is offered only from level + lookahead 55 (the scope's "in practice at 55-60").
local derived,derivedGen={},0 -- derivedGen: bumped when a range moves, so the cached queues follow the window
function C.Derive(ci,reqLevel)
    if not S.Number(reqLevel) then return end
    local d=derived[ci]
    if not d then derived[ci]={reqLevel,reqLevel};derivedGen=derivedGen+1
    elseif reqLevel<d[1] or reqLevel>d[2] then d[1]=math.min(d[1],reqLevel);d[2]=math.max(d[2],reqLevel);derivedGen=derivedGen+1 end
end
function C.Range(ci)
    local c=index and index.contents[ci]
    if not c then return nil end
    if c.min then return c.min,c.max,false end
    local d=derived[ci]
    if d then return d[1],d[2],true end
    return nil
end
function C.Window(level,look)
    local idx=C.Index()
    local inRange,nextCi,nextMin={},nil,nil
    if not idx then return inRange,nil end
    local top=level+look
    for ci,c in pairs(idx.contents) do
        local lo,hi=C.Range(ci)
        if c.kind~='dungeon' then -- crafting, world epics and factions are not instances (Amendment C C5.2)
        elseif not lo then
            if top>=ns.MAX_LEVEL-5 then inRange[#inRange+1]=ci end
        elseif c.raid then
            if top>=lo and hi>=level then inRange[#inRange+1]=ci end
        elseif lo<=top+2 and hi>=level then inRange[#inRange+1]=ci
        elseif lo>top and (not nextMin or lo<nextMin) then nextCi,nextMin=ci,lo end
    end
    table.sort(inRange,function(a,b)
        local la,lb=C.Range(a) or 999,C.Range(b) or 999
        if la~=lb then return la<lb end
        return a<b
    end)
    return inRange,nextCi
end
function C.Content(ci) return index and index.contents[ci] or nil end
-- The dungeon content of the instance you stand in (GEAR-NEW-1E3): by the content's InstanceID against GetInstanceInfo's instanceID,
-- else by the stripped name (Forever-only contents carry no InstanceID). Reads the finished walk only; nil without one.
function C.InstanceContent(instanceID,name)
    local idx=C.Index()
    if not idx then return nil end
    local want=S.Text(name) and Strip(name) or nil
    want=want and want:lower() or nil
    local byName
    for ci,c in ipairs(idx.contents) do
        if c.kind=='dungeon' then
            if S.Number(instanceID) and c.instanceID==instanceID then return ci end
            if not byName and want and S.Text(c.name) and c.name:lower()==want then byName=ci end
        end
    end
    return byName
end

-- Source records (Amendment B B5.3; scope 4.5.1): {kind, line, tip, ci}. A missing or secret name leaves the
-- kind's word.
function C.DungeonSource(ci,bi)
    local c=C.Content(ci)
    local inst=c and Plain(c.name)
    local boss=c and Plain(c.bosses[bi])
    local lo,hi,derivedRange=C.Range(ci)
    local levels=lo and (' (levels ' .. (derivedRange and '~' or '') .. lo .. '-' .. hi .. ')') or ''
    local line=inst and boss and (inst .. ': ' .. boss) or inst or 'Dungeon'
    local tip=boss and inst and ('Dropped by ' .. boss .. ' in ' .. inst .. levels) or inst and ('Dropped in ' .. inst .. levels) or 'Dungeon'
    return {kind='dungeon',line=line,short=boss or inst or 'Dungeon',tip=tip,ci=ci,bi=bi,group=true}
end
-- Recipe states (Amendment C C4.2, part C2): "you can make it" when C_SpellBook.IsSpellKnown(craft spell) is true
-- (SpellBookDocumentation.lua:738; probe P-AC-2), "you could learn it" when it is false and your rank in the
-- profession (C_SkillInfo.GetSkillLineInfoByID rank, SkillInfoDocumentation.lua:121) reaches the recipe's minimum,
-- else other. An unanswered IsSpellKnown leaves the state unknown (never guessed): the plain "Crafted" text.
-- AtlasLoot profession index -> skill line id, our own reference facts checked against the client's SkillLine table
-- (coverage/db2-cache/1.60.1.70338/SkillLine.csv): First Aid 129, Blacksmithing 164, Leatherworking 165, Alchemy
-- 171, Tailoring 197, Engineering 202, Enchanting 333 (the professions that make equippable items).
local SKILL_LINES={[1]=129,[2]=164,[3]=165,[4]=171,[8]=197,[9]=202,[10]=333}
function C.RecipeState(id)
    local spell=index and index.spell[id]
    if not spell then return nil end
    local known=S.Read(C_SpellBook and C_SpellBook.IsSpellKnown,spell)
    if not (S.Plain(known) and type(known)=='boolean') then return nil end
    if known then return 'known' end
    local line,skill=SKILL_LINES[index.prof[id] or 0],index.skill[id]
    local info=line and S.Read(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID,line)
    local rank=S.Table(info) and info.rank
    if skill and S.Number(rank) and rank>0 and rank>=skill then return 'learn' end
    return 'other'
end
-- Your standing with a faction (C4.4: C_Reputation.GetFactionDataByID(id).reaction, ReputationInfoDocumentation.lua:48,
-- :348; probe P-AC-7), read once per gather. The words are ours (FACTION_STANDING_LABEL is undocumented, GN1CR-9).
local STANDINGS={'Hated','Hostile','Unfriendly','Neutral','Friendly','Honored','Revered','Exalted'}
local reactions={}
local function Reaction(faction)
    if not faction then return nil end
    local r=reactions[faction]
    if r==nil then
        local data=S.Read(C_Reputation and C_Reputation.GetFactionDataByID,faction)
        r=S.Table(data) and S.Number(data.reaction) and data.reaction or false
        reactions[faction]=r
    end
    return r or nil
end
-- The other AtlasLoot kinds (Amendment C C5.3): crafted by recipe state ("You can make this" white, "Learn:
-- <Profession> <skill>" in skill, "Crafted: <Profession> <skill>"), reputation "<Faction>: <Standing>" (the table's
-- standing name; in skill while your standing is below it), world "World drop". token: the source text's colour.
function C.PlaceSource(ci,bi,id)
    local c=C.Content(ci)
    local kind=c and c.kind or 'dungeon'
    if kind=='dungeon' then return C.DungeonSource(ci,bi) end
    local name=c and Plain(c.name)
    if kind=='crafted' then
        local skill=index and index.skill[id]
        local what=name and (skill and (name .. ' ' .. skill) or name)
        local tip=name and ('Crafted with ' .. name .. (skill and (' (skill ' .. skill .. ')') or '')) or 'Crafted'
        local state=C.RecipeState(id)
        if state=='known' then return {kind='crafted',line='You can make this',short='You can make this',tip=tip .. '; you know the recipe',token='white'} end
        if state=='learn' then return {kind='crafted',line=what and ('Learn: ' .. what) or 'Learn',short=what or 'Learn',tip=tip .. '; you could learn it',token='skill'} end
        return {kind='crafted',line=what and ('Crafted: ' .. what) or 'Crafted',short=what or 'Crafted',tip=tip}
    elseif kind=='reputation' then
        local standing=c and Plain(c.bosses[bi])
        local line=name and standing and (name .. ': ' .. standing) or name or 'Reputation'
        local s={kind='reputation',line=line,short=line,tip=name and standing and ('Reputation reward: ' .. name .. ', ' .. standing) or 'Reputation reward'}
        local need,yours=c.standing and c.standing[bi],Reaction(c.faction)
        if need and yours and yours<need then s.token='skill';s.tip=s.tip .. ' (you are ' .. (STANDINGS[yours] or '?') .. ')' end
        return s
    end
    return {kind='world',line='World drop',short='World drop',tip='World drop'}
end
-- Sources are ranked before the cap of 3 (GN1CR-3, Amendment C C5.1 step 2): owned first, then the quest log,
-- then a dungeon boss, then the other kinds; an equal rank keeps its arrival order.
local RANK={owned=1,quest=2,dungeon=3,crafted=4,reputation=5,world=6,vendor=7,auction=8,boe=9}
C.SOURCE_RANK=RANK
local function AddSource(c,s)
    local list=c.sources
    local r=RANK[s.kind] or 10
    local at=#list+1
    for i=1,#list do
        local o=list[i]
        if o==s or o.kind==s.kind and (o.line==s.line or o.qid~=nil and o.qid==s.qid) then return end
        if at>#list and (RANK[o.kind] or 10)>r then at=i end
    end
    if at>3 then return end
    table.insert(list,at,s)
    if #list>3 then list[4]=nil end
end
C.AddSource=AddSource

-- Random-suffix base items (Amendment B B5.1 step 5; P-B12): the base tooltip carries "<Random enchantment>".
-- Read once per item per session, for AtlasLoot candidates only (bag items carry their real suffix).
local randomSeen={}
function C.IsRandom(link,id)
    if randomSeen[id]~=nil then return randomSeen[id] end
    local want=rawget(_G,'ITEM_RANDOM_ENCHANT')
    want=S.Text(want) and want or '<Random enchantment>'
    local lines=ns.Items.Lines(link)
    local found=false
    for i=1,math.min(#lines,30) do local t=lines[i] and lines[i][1];if S.Text(t) and t==want then found=true;break end end
    randomSeen[id]=found
    return found
end

-- Gathering, once per pass (Amendment B B5.1 steps 1-2). ctx: {level, look, otherFaction, quests, bags,
-- dungeon}. Returns the candidate list and the providers. GN1C-1: owned (bags, bank) and quest-log candidates
-- are gathered first and never cut (their own loops bound them: 13 containers of 40 slots, 75 quests of 20
-- rewards); AtlasLoot fills what is left of the 300 reads, one inventory type in turn, so no slot is starved.
local CAP=300
-- bag and slot: where the first copy sits, so Bind on Equip can read its bound state from the slot (Amendment E E2:
-- a link's tooltip cannot say that a Bind on Equip item you carry is soulbound now).
local function Owned(out,byID,id,link,source,bag,slot)
    local c=byID[id]
    if not c then
        c={id=id,link=link,sources={},owned=true,bag=bag,slot=slot}
        byID[id]=c;out[#out+1]=c
    else c.link=link;c.owned=true;if c.bag==nil then c.bag,c.slot=bag,slot end end -- a real link (with its suffix) wins over a base link
    AddSource(c,source)
end
local BAG_SOURCE={kind='owned',line='In your bags',short='In your bags',tip='In your bags'}
local BANK_SOURCE={kind='owned',line='In your bank',short='In your bank',tip='In your bank'}
C.BAG_SOURCE,C.BANK_SOURCE=BAG_SOURCE,BANK_SOURCE
-- Amendment E E2: the Bind on Equip source a live read gains (the text of a data row's, PlannerData.lua Sources).
C.BOE_SOURCE={kind='boe',line='Bind on Equip',short='Bind on Equip',tip='Binds when equipped: you can buy or trade for it'}
local function LinkID(link) return S.Text(link) and tonumber(link:match('item:(%d+)')) or nil end
local function ReadBag(out,byID,bag,source)
    local n=S.Read(C_Container and C_Container.GetContainerNumSlots,bag)
    if not (S.Number(n) and n>0) then return end
    for slot=1,math.min(n,40) do
        local link=S.Read(C_Container.GetContainerItemLink,bag,slot)
        local id=LinkID(link)
        if id then Owned(out,byID,id,link,source,bag,slot) end
    end
end
-- The bank containers are read only while they report slots (P-AB-5 settles which ids Forever uses).
function C.BankBags()
    local list={}
    local bank=Enum and Enum.BagIndex and Enum.BagIndex.Bank
    list[1]=S.Number(bank) and bank or -1
    local first=(S.Number(NUM_BAG_SLOTS) and NUM_BAG_SLOTS or 4)+1
    local count=S.Number(NUM_BANKBAGSLOTS) and NUM_BANKBAGSLOTS or 7
    for b=first,first+math.min(count,8)-1 do list[#list+1]=b end
    return list
end
local function QuestTitle(info)
    local t=S.Table(info) and info.title
    return S.Text(t) and t~='' and t or nil
end
-- Quests in the log: choices and fixed rewards (FrameXML globals GetNumQuestLogChoices, GetNumQuestLogRewards,
-- GetQuestLogItemLink: Blizzard_FrameXMLUtil/Mainline/QuestUtils.lua:1017-1026, Blizzard_FrameXML/PVPUITemplates.lua:79;
-- argument shapes are probe P-AB-4). record: Record Item Sources is on, so each reward is also recorded (P4-5: no event of
-- its own; the planner reads the log anyway).
local function ReadQuests(out,byID,record)
    local count=S.Read(C_QuestLog and C_QuestLog.GetNumQuestLogEntries)
    if not S.Number(count) then return end
    for i=1,math.min(count,75) do
        local info=S.Read(C_QuestLog.GetInfo,i)
        if S.Table(info) and not info.isHeader and S.Number(info.questID) then
            local qid=info.questID
            local title=QuestTitle(info)
            -- Solo Only (C5.4): a quest the log marks for a group (suggestedGroup, QuestLogDocumentation.lua:1557).
            local group=S.Number(info.suggestedGroup) and info.suggestedGroup>1 or nil
            local source={kind='quest',qid=qid,line=title and ('Quest: ' .. title) or 'Quest',short=title and ('Quest: ' .. title) or 'Quest',
                tip=title and ('Reward of a quest in your log: ' .. title) or 'Quest',group=group}
            for _,kind in ipairs({'choice','reward'}) do
                local n=S.Read(kind=='choice' and rawget(_G,'GetNumQuestLogChoices') or rawget(_G,'GetNumQuestLogRewards'),qid,true)
                if S.Number(n) then
                    for j=1,math.min(n,10) do
                        local link=S.Read(rawget(_G,'GetQuestLogItemLink'),kind,j,qid)
                        local id=LinkID(link)
                        if id and record and title then ns.PlannerSources.Record(link,'q',title) end
                        if id then
                            local c=byID[id]
                            if not c then c={id=id,link=link,sources={}};byID[id]=c;out[#out+1]=c end
                            AddSource(c,source)
                        end
                    end
                end
            end
        end
    end
end
-- A cheap signature of the quest log's quest ids (GN1BR-9): a pass re-gathers only when it changed.
function C.QuestSignature()
    local count=S.Read(C_QuestLog and C_QuestLog.GetNumQuestLogEntries)
    if not S.Number(count) then return 0 end
    local n,sum=0,0
    for i=1,math.min(count,75) do
        local id=S.Read(C_QuestLog.GetQuestIDForLogIndex,i)
        if S.Number(id) and id>0 then n=n+1;sum=(sum+id*(i%7+1))%2147483647 end
    end
    return n*2147483647+sum
end
-- The bags' gear ids (not counts: every Auto Shot changes the quiver stack). RP-B9-02: a loot that cannot change the
-- planner (an item no slot takes: cloth, a quest item, a potion) leaves the signature as it was, so it starts no
-- pass. Whether an id is gear is read once (instant facts) and kept, at most 512 ids.
local gearIds,gearCount={},0
local function IsGear(id)
    local g=gearIds[id]
    if g==nil then
        local iid,_,_,loc=S.Read(C_Item and C_Item.GetItemInfoInstant,'item:' .. id)
        if not S.Number(iid) then return true end -- unknown yet: count it, never guess it away
        g=S.Text(loc) and loc~='' or false
        if gearCount>=512 then gearIds,gearCount={},0 end
        gearIds[id]=g;gearCount=gearCount+1
    end
    return g
end
function C.BagSignature()
    local sum,n=0,0
    for bag=0,(S.Number(NUM_BAG_SLOTS) and NUM_BAG_SLOTS or 4) do
        local slots=S.Read(C_Container and C_Container.GetContainerNumSlots,bag)
        if S.Number(slots) then
            for slot=1,math.min(slots,40) do
                local id=LinkID(S.Read(C_Container.GetContainerItemLink,bag,slot))
                if id and IsGear(id) then n=n+1;sum=(sum+id*((bag*41+slot)%13+1))%2147483647 end
            end
        end
    end
    return n*2147483647+sum
end
-- An AtlasLoot id's instant facts (inventory type, class and subclass), cached with the index (dropped with it).
-- An id no slot takes ('' or unknown) is never queued: the planner drops it before any read anyway (B5.1 step 2).
local function Loc(id)
    local locs,cls=index.locs,index.cls
    if not locs then locs,cls={},{};index.locs,index.cls=locs,cls end
    local loc=locs[id]
    if loc==nil then
        local iid,_,_,l,_,class,sub=S.Read(C_Item and C_Item.GetItemInfoInstant,'item:' .. id)
        loc=S.Number(iid) and S.Text(l) and l~='' and l or false
        locs[id]=loc
        if loc then cls[id]=(S.Number(class) and class or -1)*1000+(S.Number(sub) and sub or 0) end
    end
    if not loc then return nil end
    local k=cls[id]
    return loc,math.floor(k/1000),k%1000
end
-- One AtlasLoot id's sources: in-window dungeon places and every place of the other kinds, ranked (GN1CR-3).
-- An owned or quest-log candidate only gains them. Returns true when the id became a new candidate.
local function AddPlaces(out,byID,id,want,otherFaction)
    local c=byID[id]
    local fresh=false
    for _,p in ipairs(C.Places(id) or {}) do
        local pci,bi,other=C.Unpack(p)
        local content=index.contents[pci]
        if content and (content.kind~='dungeon' or want[pci]) and (otherFaction or not other) then
            if not c then c={id=id,link='item:' .. id,sources={},atlasloot=true};byID[id]=c;out[#out+1]=c;fresh=true
            elseif not c.owned and not c.atlasloot then c.link,c.atlasloot='item:' .. id,true end
            AddSource(c,C.PlaceSource(pci,bi,id))
        end
    end
    return fresh
end
-- The read queue (Amendment C C5.1 step 3, GN1C-1, GN1CR-5): providers in priority order, each with a quota of
-- the reads left after owned and quest-log candidates, scaled to the providers that have ids; what a provider
-- leaves unused goes to the next in the same order. recipe: crafted items whose recipe you know (C2); quest and
-- vendor: QuestieDB (C3); world: AtlasLoot World Epics, then QuestieDB named-mob drops; auction: the Auction House (C4);
-- recorded: the items Record Item Sources saw (phase 4, P4-3: PlannerSources.lua R.Candidates).
local PRIORITY={'dungeon','recipe','quest','vendor','recorded','reputation','world','crafted','auction'}
local QUOTA={dungeon=120,recipe=30,quest=60,vendor=30,recorded=30,reputation=20,world=20,crafted=20,auction=20}
C.PRIORITY,C.QUOTA=PRIORITY,QUOTA
-- The queues (readiness F1-B9 PERF RP-B9-02): each id once, under the first provider that lists it (in-window
-- dungeons first), bucketed by inventory type after the instant facts (ctx.admit: the class's proficiency rule), so a
-- quota counts ids a slot of this class can take, never raw ids. Built once per index, level window and class rule
-- (ctx.admitKey), in budgeted steps inside the planner's index stage (C.QueueStep), and kept on the index (dropped
-- with it): a later pass (an arrival, a loot) reads no AtlasLoot id again and only walks the cached buckets.
local function QueueKey(ctx) return ctx.level .. ':' .. ctx.look .. ':' .. derivedGen .. ':' .. tostring(ctx.admitKey or '') end
local function NewQueues(ctx)
    local inRange,nextCi=C.Window(ctx.level,ctx.look)
    local want,list={},{}
    for _,ci in ipairs(inRange) do want[ci]=true;list[#list+1]={'dungeon',ci} end
    for _,kind in ipairs({'crafted','reputation','world'}) do
        for ci=1,#index.contents do if index.contents[ci].kind==kind then list[#list+1]={kind,ci} end end
    end
    return {key=QueueKey(ctx),inRange=inRange,nextCi=nextCi,want=want,list=list,li=1,pos=1,queued={},queues={},done=false}
end
-- Returns true while ids are left to queue. n: ids per call (each id costs at most one instant read).
function C.QueueStep(ctx,n)
    if not (index and index.done) then return false end
    local qs=index.queues
    if not qs or qs.key~=QueueKey(ctx) then qs=NewQueues(ctx);index.queues=qs end
    if qs.done then return false end
    n=S.Number(n) and n>0 and n or 200
    while n>0 do
        local entry=qs.list[qs.li]
        if not entry then qs.done=true;return false end
        local kind,ids=entry[1],index.contents[entry[2]].ids
        local id=ids[qs.pos]
        if id==nil then qs.li,qs.pos=qs.li+1,1
        else
            qs.pos=qs.pos+1
            n=n-1
            if not qs.queued[id] then
                qs.queued[id]=true
                local loc,class,sub=Loc(id)
                if loc and not (ctx.admit and not ctx.admit(class,sub,loc)) then
                    -- A crafted item whose recipe you know reads first, under its own quota (C5.1 step 3).
                    local qk=kind=='crafted' and C.RecipeState(id)=='known' and 'recipe' or kind
                    local q=qs.queues[qk]
                    if not q then q={kind=qk,buckets={},locs={},max=0};qs.queues[qk]=q end
                    local b=q.buckets[loc]
                    if not b then b={};q.buckets[loc]=b;q.locs[#q.locs+1]=loc end
                    b[#b+1]=id
                    if #b>q.max then q.max=#b end
                end
            end
        end
    end
    return true
end
-- One id per inventory type in turn (content order inside a type); cur is the pass's own cursor.
local function NextId(q,cur)
    while cur.round<=q.max do
        while cur.i<=#q.locs do
            local loc=q.locs[cur.i]
            local id=q.buckets[loc][cur.round]
            cur.i=cur.i+1
            if id then return id,loc end
        end
        cur.i,cur.round=1,cur.round+1
    end
end
-- The admission prefilter (C5.1 step 4, C5.2), a cost bound applied before any read and only to facts the client
-- already holds: an item more than 5 item levels below what you wear in every slot it fits is skipped; for the
-- non-dungeon kinds the required level must lie in [max(1, L - 10), L + A]. Unknown facts pass. Facts once read are
-- kept with the index (item level * 1000 + required level).
local function Keep(ctx,kind,id,loc)
    local facts=index.facts
    if not facts then facts={};index.facts=facts end
    local f=facts[id]
    if f==nil then
        if S.Read(C_Item and C_Item.IsItemDataCachedByID,id)~=true then return true end
        local _,_,_,ilvl,req=S.Read(C_Item.GetItemInfo,'item:' .. id)
        ilvl=S.Number(ilvl) and ilvl>0 and math.floor(ilvl) or 0
        req=S.Number(req) and req>0 and math.floor(req) or 0
        f=ilvl*1000+math.min(req,999)
        facts[id]=f
    end
    local ilvl,req=math.floor(f/1000),f%1000
    if kind~='dungeon' and req>0 and (req<math.max(1,ctx.level-10) or req>ctx.level+ctx.look) then return false end
    local floor=ctx.floor and ctx.floor(loc)
    if ilvl>0 and S.Number(floor) and ilvl<floor-5 then return false end
    return true
end
local function Fill(ctx,q,cur,limit,out,byID,want)
    local n=0
    while n<limit do
        local id,loc=NextId(q,cur)
        if not id then break end
        -- An owned or quest-log id already has its sources and takes no read.
        if not byID[id] and Keep(ctx,q.kind,id,loc) and AddPlaces(out,byID,id,want,ctx.otherFaction) then n=n+1 end
    end
    return n
end

-- QuestieDB (Amendment C part C3; ruling R-C2, verbatim): only QuestieDB's documented public read API (its shipped
-- contract, QuestieDB/Types/*.t.lua: LibQuestieDB.t.lua:21-25, :36; Item.t.lua:9-17, :35; Quest.t.lua:4-20;
-- Npc.t.lua:4-16), behind a provider check that requires LibQuestieDB.RequireContract(3) to return ok. No other
-- QuestieDB or Questie file is opened; nothing read is saved, copied or hooked; InvalidateCache, Support.Get and
-- loadstring are never used. Three errors switch the provider off until reload; Gear works fully without it.
-- The walk is item first (GN1C-5) and GetItemInfoInstant filters each id before any QuestieDB read (GN1CR-1):
-- only ids a slot of this class can take are read for their required level and item level (one scalar row each);
-- the table fields (questRewards, vendors, npcDrops) only for ids in the level window that pass the item-level
-- prefilter, at most RESOLVE_MAX a window. All of it is session memory, chunked out of combat in the planner's stages.
local RESOLVE_MAX=400
C.RESOLVE_MAX=RESOLVE_MAX
local function QLib() local lib=rawget(_G,'LibQuestieDB');return S.Table(lib) and lib or nil end
local function QFail(message)
    Q.errors=Q.errors+1
    S.Note('questie',S.Text(message) and ('QuestieDB read failed: ' .. message) or 'QuestieDB read failed')
    if Q.errors>=3 then Q.broken=true;Q.index,Q.job,Q.win=nil,nil,nil end
end
-- 'ok', or off, absent, contract or broken. RequireContract is asked once a session (the contract cannot change).
function C.QuestieState()
    if ns.Char().plannerQuestie~=true then return 'off' end
    if Q.broken then return 'broken' end
    local lib=QLib()
    if not (ns.AddOnLoaded('QuestieDB') and lib) then return 'absent' end
    if Q.contract==nil then Q.contract=S.Read(lib.RequireContract,3)==true end
    if not (Q.contract and S.Table(lib.Item) and S.Table(lib.Quest) and S.Table(lib.Npc)) then return 'contract' end
    return 'ok'
end
C.QUESTIE_REASONS={absent='This option requires the Questie addon.',contract='This Questie version is not supported.',
    broken='Questie\'s database could not be read; Questie Sources is off until you reload.'}
function C.QuestieDrop() Q.index,Q.job,Q.win=nil,nil,nil end
local function Bit(mask,b) return math.floor(mask/b)%2==1 end
local zoneNames,zoneCount={},0
-- An area id's name (C_Map.GetAreaInfo, MapDocumentation.lua:34; probe P-AC-9); a secret or empty name is unknown.
local function Zone(area)
    if not (S.Number(area) and area>0) then return nil end
    local z=zoneNames[area]
    if z==nil then
        local name=S.Read(C_Map and C_Map.GetAreaInfo,area)
        z=S.Text(name) and name~='' and name or false
        if zoneCount<256 then zoneNames[area]=z;zoneCount=zoneCount+1 end
    end
    return z or nil
end
local function Name(v) return S.Text(v) and v~='' and v or nil end
-- A reward quest you can still take (C4.3): its required level within level + lookahead, your race and class in
-- its masks (race bits from Enum.raceMaskById), not completed, no exclusiveTo quest completed (QuestLogDocumentation
-- .lua:916). 0 or a missing number is unknown and passes. Prerequisite chains are not walked; group size unknown.
local function QuestSource(lib,ctx,me,qid)
    if not (S.Number(qid) and qid>0) then return nil end
    local QD=lib.Quest
    local req=QD.requiredLevel(qid)
    req=S.Number(req) and req>0 and req or nil
    if req and req>ctx.level+ctx.look then return nil end
    local races,classes=QD.requiredRaces(qid),QD.requiredClasses(qid)
    if me.race and S.Number(races) and races>0 and not Bit(races,me.race) then return nil end
    if me.class and S.Number(classes) and classes>0 and not Bit(classes,me.class) then return nil end
    local done=C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if S.Read(done,qid)==true then return nil end
    local ex=QD.exclusiveTo(qid)
    if S.Table(ex) then for i=1,math.min(#ex,10) do if S.Number(ex[i]) and S.Read(done,ex[i])==true then return nil end end end
    local title=Name(QD.name(qid))
    local zs=QD.zoneOrSort(qid)
    local zone=S.Number(zs) and zs>0 and Zone(zs) or nil
    local where=zone and req and (zone .. ', level ' .. req) or zone or req and ('level ' .. req) or nil
    return {kind='quest',qid=qid,line=title and ('Quest: ' .. title) or 'Quest',short=title and ('Quest: ' .. title) or 'Quest',zone=zone,
        tip='Reward of ' .. (title or 'a quest') .. (where and (' (' .. where .. ')') or '')}
end
-- A vendor (other-faction vendors hidden unless Show Other Faction) or a named mob (elite: rank above 0, a group
-- source). Prices are not shown (no documented price field).
local function NpcSource(lib,ctx,me,npc,kind)
    if not (S.Number(npc) and npc>0) then return nil end
    local N=lib.Npc
    if kind=='vendor' then
        local friendly=N.friendlyToFaction(npc)
        if S.Text(friendly) and me.faction and not friendly:find(me.faction,1,true) and not ctx.otherFaction then return nil end
    end
    local name,zone=Name(N.name(npc)),Zone(N.zoneID(npc))
    local at=zone and (' in ' .. zone) or ''
    if kind=='vendor' then
        return {kind='vendor',line=name and ('Vendor: ' .. name) or 'Vendor',short=name and ('Vendor: ' .. name) or 'Vendor',zone=zone,
            tip=name and ('Sold by ' .. name .. at) or 'Vendor'}
    end
    local rank=N.rank(npc)
    local elite=S.Number(rank) and rank>0 or nil
    return {kind='world',line=name and ('Dropped by ' .. name) or 'World drop',short=name and ('Dropped by ' .. name) or 'World drop',zone=zone,
        tip=(name and ('Dropped by ' .. name .. at) or 'World drop') .. (elite and ' (elite)' or ''),group=elite}
end
local function ByRank(a,b) return (RANK[a.kind] or 10)<(RANK[b.kind] or 10) end
-- One item's QuestieDB sources: up to 3 reward quests, 2 vendors and 2 named-mob drops, ranked (C5.1 step 2).
local function Resolve(lib,ctx,me,id)
    local out={}
    local function Take(list,limit,fn,kind)
        if not S.Table(list) then return end
        local n=0
        for i=1,math.min(#list,8) do
            local s=fn(lib,ctx,me,list[i],kind)
            if s then out[#out+1]=s;n=n+1;if n>=limit then return end end
        end
    end
    local I=lib.Item
    Take(I.questRewards(id),3,QuestSource)
    Take(I.vendors(id),2,NpcSource,'vendor')
    Take(I.npcDrops(id),2,NpcSource,'world')
    table.sort(out,ByRank)
    return out
end
-- The index (once a session per class rule): equippable ids this class can take, by 5-level band of their required
-- level (0: none recorded), with item level * 1000 + required level and the inventory type.
local function IndexChunk(lib,ctx,n)
    local job,ix=Q.job,Q.index
    local ids=job.ids
    local last=math.min(#ids,job.pos+n-1)
    for i=job.pos,last do
        job.pos=i+1
        local id=ids[i]
        if S.Number(id) and id>0 then
            local iid,_,_,loc,_,class,sub=S.Read(C_Item and C_Item.GetItemInfoInstant,'item:' .. id)
            if S.Number(iid) and S.Text(loc) and loc~='' and (not ctx.admit or ctx.admit(class,sub,loc)) then
                local req,ilvl=lib.Item.requiredLevel(id),lib.Item.itemLevel(id)
                req=S.Number(req) and req>0 and math.min(math.floor(req),999) or 0
                ilvl=S.Number(ilvl) and ilvl>0 and math.floor(ilvl) or 0
                ix.facts[id],ix.locs[id]=ilvl*1000+req,loc
                local b=math.floor(req/5)
                local band=ix.bands[b]
                if not band then band={};ix.bands[b]=band end
                band[#band+1]=id
            end
        end
    end
    if job.pos>#ids then ix.done=true;Q.job=nil end -- GetAllIds' list is dropped once read (GN1CR-1)
end
-- The window (C5.2: required level in [max(1, L - 10), L + A], or none recorded), one inventory type in turn.
local function NewWin(lib,ctx,key)
    local lo,hi=math.max(1,ctx.level-10),ctx.level+ctx.look
    local q={buckets={},locs={},max=0}
    local ix=Q.index
    local function Band(b)
        for _,id in ipairs(ix.bands[b] or {}) do
            local req=ix.facts[id]%1000
            if req==0 or req>=lo and req<=hi then
                local loc=ix.locs[id]
                local list=q.buckets[loc]
                if not list then list={};q.buckets[loc]=list;q.locs[#q.locs+1]=loc end
                list[#list+1]=id
                if #list>q.max then q.max=#list end
            end
        end
    end
    if math.floor(lo/5)>0 then Band(0) end
    for b=math.floor(lo/5),math.floor(hi/5) do Band(b) end
    local _,_,raceID=S.Read(UnitRace,'player')
    local _,_,classID=S.Read(UnitClass,'player')
    local faction=S.Read(UnitFactionGroup,'player')
    local masks=S.Table(lib.Enum) and S.Table(lib.Enum.raceMaskById) and lib.Enum.raceMaskById or nil
    local race=S.Number(raceID) and masks and masks[raceID]
    local me={race=S.Number(race) and race>0 and race or nil,class=S.Number(classID) and classID>0 and 2^(classID-1) or nil,
        faction=faction=='Alliance' and 'A' or faction=='Horde' and 'H' or nil}
    return {key=key,q=q,cur={round=1,i=1},me=me,resolved=0,lists={quest={},vendor={},world={}},byId={},done=false}
end
local function WinChunk(lib,ctx,n)
    local win=Q.win
    while n>0 do
        if win.resolved>=RESOLVE_MAX then win.done=true;return end
        local id,loc=NextId(win.q,win.cur)
        if not id then win.done=true;return end
        n=n-1
        local ilvl=math.floor(Q.index.facts[id]/1000)
        local floor=ctx.floor and ctx.floor(loc)
        if not (ilvl>0 and S.Number(floor) and ilvl<floor-5) then
            win.resolved=win.resolved+1
            local sources=Resolve(lib,ctx,win.me,id)
            if #sources>0 then
                win.byId[id]=sources
                local list=win.lists[sources[1].kind]
                list[#list+1]={id=id,loc=loc,sources=sources}
            end
        end
    end
end
local function WinKey(ctx)
    ctx.qsig=ctx.qsig or C.QuestSignature()
    return ctx.level .. ':' .. ctx.look .. ':' .. tostring(ctx.otherFaction) .. ':' .. ctx.qsig
end
-- Returns true while work is left. n: ids per call for the index (one instant read each); a tenth of that for the
-- window (each a few QuestieDB reads). One pcall per chunk (C7); an error counts toward the three.
function C.QuestieStep(ctx,n)
    if C.QuestieState()~='ok' or S.Read(InCombatLockdown)==true then return false end
    local lib=QLib()
    local key=tostring(ctx.admitKey or '')
    if Q.index and Q.index.key~=key then Q.index,Q.job,Q.win=nil,nil,nil end
    n=S.Number(n) and n>0 and n or 200
    if not (Q.index and Q.index.done) then
        if not Q.job then
            local ok,ids=pcall(lib.Item.GetAllIds)
            if not (ok and S.Table(ids)) then QFail(not ok and tostring(ids) or 'item ids unavailable');return false end
            Q.index={key=key,bands={},facts={},locs={},done=false}
            Q.job={ids=ids,pos=1}
        end
        local ok,err=pcall(IndexChunk,lib,ctx,n)
        if not ok then QFail(tostring(err)) end
        return not Q.broken
    end
    local wkey=WinKey(ctx)
    if not Q.win or Q.win.key~=wkey then Q.win=NewWin(lib,ctx,wkey) end
    if Q.win.done then return false end
    local ok,err=pcall(WinChunk,lib,ctx,math.max(1,math.floor(n/10)))
    if not ok then QFail(tostring(err)) end
    return not Q.broken and not Q.win.done
end
-- The resolved window for a gather (a direct call finishes the work; the planner does it in budgeted steps).
local function QuestieWindow(ctx)
    for _=1,100000 do if not C.QuestieStep(ctx,100000) then break end end
    return Q.win and Q.win.done and Q.win.key==WinKey(ctx) and Q.win or nil
end
function C.QuestieIndex() return Q.index end

-- Auction House Prices (Amendment C part C4): passive only. While the planner panel is shown with the switch on,
-- AUCTION_HOUSE_SHOW and AUCTION_HOUSE_CLOSED are claimed; the browse events only while the Auction House is open
-- (AuctionHouseDocumentation.lua:1221, :1143, :1137, :1127). The planner reads C_AuctionHouse.GetBrowseResults
-- (:216; BrowseResultInfo :1592-1601), the results of searches the player made: never a Send*Query,
-- ReplicateItems, RequestMoreBrowseResults, purchase, bid or post call, never the Auction House frame. At most 20
-- usable items with their lowest price, session memory only, dropped 5 minutes after the Auction House closes or
-- when the switch goes off. The classic auction API is not in the Forever docs: a client without C_AuctionHouse
-- greys the switch (GN1CR-7; which frame Forever opens is probe P-AC-6).
local AH={prices={},order={},skip={},skipOld={},skipN=0,open=false,closedAt=nil,claimed=false,browse=false}
local AH_MAX=20
-- Ids read once and found to be no gear (F1.B10-RP-4): two generations of at most SKIP_MAX each. When the current one
-- is full, the older one is cleared and they swap, so the memory stays bounded and an id is read again only after
-- SKIP_MAX others were skipped since (never once per browse event).
local SKIP_MAX=512
local function Skip(id)
    if AH.skipN>=SKIP_MAX then
        local old=AH.skipOld
        for k in pairs(old) do old[k]=nil end
        AH.skipOld,AH.skip,AH.skipN=AH.skip,old,0
    end
    AH.skip[id]=true;AH.skipN=AH.skipN+1
end
local lastAdmit
function C.AuctionState()
    if ns.Char().plannerAuction~=true then return 'off' end
    if not (S.Table(C_AuctionHouse) and type(C_AuctionHouse.GetBrowseResults)=='function') then return 'unsupported' end
    return 'ok'
end
C.AUCTION_REASONS={unsupported='This client\'s Auction House is not supported.'}
-- Our own money text (GetMoneyString is FrameXML): "12g 30s", "45s 5c", "80c".
function C.Money(copper)
    copper=math.floor(copper)
    local g,s,c=math.floor(copper/10000),math.floor(copper/100)%100,copper%100
    if g>0 then return g .. 'g' .. (s>0 and (' ' .. s .. 's') or '') end
    if s>0 then return s .. 's' .. (c>0 and (' ' .. c .. 'c') or '') end
    return c .. 'c'
end
local function AuctionSource(price)
    local m=C.Money(price)
    return {kind='auction',line='Auction House: ' .. m,short='Auction House: ' .. m,tip='On the Auction House this session from ' .. m}
end
local function TakeResults(list)
    if not S.Table(list) then return false end
    local changed=false
    for i=1,math.min(#list,500) do
        local r=list[i]
        local key=S.Table(r) and r.itemKey
        local id,price=S.Table(key) and key.itemID,S.Table(r) and r.minPrice
        if S.Number(id) and id>0 and S.Number(price) and price>0 and not AH.skip[id] and not AH.skipOld[id] then
            local old=AH.prices[id]
            if old then if price<old then AH.prices[id]=price;changed=true end
            else
                -- The item id itself (GetItemInfoInstant takes an id): no string per result.
                local iid,_,_,loc,_,class,sub=S.Read(C_Item and C_Item.GetItemInfoInstant,id)
                if S.Number(iid) and S.Text(loc) and loc~='' and (not lastAdmit or lastAdmit(class,sub,loc)) then
                    if #AH.order>=AH_MAX then AH.prices[table.remove(AH.order,1)]=nil end
                    AH.order[#AH.order+1]=id;AH.prices[id]=price;changed=true
                elseif S.Number(iid) then Skip(id) end
            end
        end
    end
    return changed
end
local OnBrowse
local BROWSE={'AUCTION_HOUSE_BROWSE_RESULTS_UPDATED','AUCTION_HOUSE_BROWSE_RESULTS_ADDED'}
local function Browse(on)
    if on==AH.browse then return end
    AH.browse=on
    for _,event in ipairs(BROWSE) do ns.WantFor('plannerAH',event,on);ns.Listen('plannerAH',event,on and OnBrowse or nil) end
end
OnBrowse=function(event,added)
    local list=event=='AUCTION_HOUSE_BROWSE_RESULTS_ADDED' and added or S.Read(C_AuctionHouse.GetBrowseResults)
    if TakeResults(list) and C.onAuction then S.Call('planner auction',C.onAuction) end
end
local function OnShow() AH.open,AH.closedAt=true,nil;Browse(true);OnBrowse('AUCTION_HOUSE_SHOW') end
local function OnClosed() AH.open,AH.closedAt=false,S.Time();Browse(false) end
local AH_EVENTS={AUCTION_HOUSE_SHOW=OnShow,AUCTION_HOUSE_CLOSED=OnClosed}
-- The planner's claim (P.Open, P.Close, P.Reclaim): on only while the panel is shown and the switch is on.
function C.AuctionClaim(on)
    on=on and C.AuctionState()=='ok' or false
    if on==AH.claimed then return end
    AH.claimed=on
    for event,fn in pairs(AH_EVENTS) do ns.WantFor('plannerAH',event,on);ns.Listen('plannerAH',event,on and fn or nil) end
    if on then
        -- Results the player browsed before the panel opened (C4.5 "GetBrowseResults on open").
        local list=S.Read(C_AuctionHouse.GetBrowseResults)
        if S.Table(list) and #list>0 then AH.open,AH.closedAt=true,nil;Browse(true);TakeResults(list) end
    else
        Browse(false)
        if AH.open then AH.open,AH.closedAt=false,S.Time() end
    end
end
function C.AuctionDrop() AH.prices,AH.order={},{} end
local function AuctionList()
    if AH.closedAt and S.Time()-AH.closedAt>300 then C.AuctionDrop();AH.closedAt=nil end
    if #AH.order==0 then return nil end
    local list={}
    for i,id in ipairs(AH.order) do list[i]={id=id,sources={AuctionSource(AH.prices[id])}} end
    return list
end
function C.AuctionPrices() return AH.prices end

-- A provider list (QuestieDB, the Auction House): ids not yet candidates join with every source of theirs.
local function FillList(ctx,feed,limit,out,byID,want)
    local n=0
    while n<limit and feed.pos<=#feed.list do
        local e=feed.list[feed.pos]
        feed.pos=feed.pos+1
        if not byID[e.id] then
            local c={id=e.id,link='item:' .. e.id,sources={},base=true}
            byID[e.id]=c;out[#out+1]=c
            for _,s in ipairs(e.sources) do AddSource(c,s) end
            if want then AddPlaces(out,byID,e.id,want,ctx.otherFaction) end
            n=n+1
        end
    end
    return n
end
-- A planned item that is not a candidate this session (Amendment D D6): its sources by id, from the AtlasLoot packed
-- index (no new AtlasLoot read) and, with Questie Sources on, the resolved window or QuestieDB's by-id getters after
-- the instant facts (GN1CR-1 order). Session memory, at most 32 ids; dropped with the session caches. Nothing saved.
local function AddById(out,s) if #out<3 then out[#out+1]=s end end
function C.SourcesById(id,otherFaction)
    if not S.Number(id) then return {} end
    local hit=byIdCache[id]
    if hit then return hit end
    local out={}
    if index and index.done then
        for _,p in ipairs(C.Places(id) or {}) do
            local pci,bi,other=C.Unpack(p)
            if index.contents[pci] and (otherFaction or not other) then
                local s=C.PlaceSource(pci,bi,id)
                local dup=false
                for _,o in ipairs(out) do if o.line==s.line then dup=true end end
                if not dup and #out<3 then out[#out+1]=s end
            end
        end
    end
    if C.QuestieState()=='ok' and Q.win then
        local list=Q.win.byId[id]
        if not list then
            local iid,_,_,loc=S.Read(C_Item and C_Item.GetItemInfoInstant,'item:' .. id)
            if S.Number(iid) and S.Text(loc) and loc~='' then
                local ctx={level=ns.Level(),look=0,otherFaction=otherFaction}
                local ok,res=pcall(Resolve,QLib(),ctx,Q.win.me,id)
                if ok and S.Table(res) then list=res elseif not ok then QFail(tostring(res)) end
            end
        end
        for _,s in ipairs(list or {}) do if #out<3 then out[#out+1]=s end end
    end
    -- Phase 4: Spyglass and the recorded sources by id too (D6), in the 4.5 chain.
    local R=ns.PlannerSources
    local sg=R.SpyglassBegin()
    R.Each(id,otherFaction,AddById,out,sg,R.RecordActive())
    if byIdCount<32 then byIdCache[id]=out;byIdCount=byIdCount+1 end
    return out
end
function C.Gather(ctx)
    local byID,providers,own={},{},{}
    reactions={}
    lastAdmit=ctx.admit
    if ctx.bags~=false then
        providers.bags=true
        for bag=0,(S.Number(NUM_BAG_SLOTS) and NUM_BAG_SLOTS or 4) do ReadBag(own,byID,bag,BAG_SOURCE) end
        for _,bag in ipairs(C.BankBags()) do
            local n=S.Read(C_Container and C_Container.GetContainerNumSlots,bag)
            if S.Number(n) and n>0 then providers.bank=true;ReadBag(own,byID,bag,BANK_SOURCE) end
        end
    end
    if ctx.quests~=false then providers.quests=true;ReadQuests(own,byID,ctx.recorded) end
    local out={}
    local feeds,want={},nil
    local function Feed(kind,f) local l=feeds[kind];if not l then l={};feeds[kind]=l end;l[#l+1]=f end
    if ctx.dungeon and C.Index() then
        providers.atlasloot=true
        -- The planner builds the queues in its budgeted index stage; a direct call finishes them here.
        while C.QueueStep(ctx,100000) do end
        local qs=index.queues
        ctx.inRange,ctx.nextCi=qs.inRange,qs.nextCi
        want=qs.want
        -- Owned and quest-log candidates gain their AtlasLoot sources (no read).
        for i=1,#own do AddPlaces(out,byID,own[i].id,want,ctx.otherFaction) end
        for _,kind in ipairs(PRIORITY) do if qs.queues[kind] then Feed(kind,{q=qs.queues[kind],cur={round=1,i=1}}) end end
    elseif ctx.dungeon then
        ctx.inRange,ctx.nextCi=C.Window(ctx.level,ctx.look)
    end
    local qw=ctx.questie and QuestieWindow(ctx) or nil
    if qw then
        providers.questie=true
        for _,kind in ipairs({'quest','vendor','world'}) do if #qw.lists[kind]>0 then Feed(kind,{list=qw.lists[kind],pos=1}) end end
    end
    local ah=ctx.auction and AuctionList() or nil
    if ah then providers.auction=true;Feed('auction',{list=ah,pos=1}) end
    -- Phase 4 (P4-3, P4-6): the recorded ids feed candidates; Spyglass only labels them.
    local R=ns.PlannerSources
    local rec=ctx.recorded and R.Candidates(ctx) or nil
    if rec then providers.recorded=true;if #rec>0 then Feed('recorded',{list=rec,pos=1}) end end
    local sg=ctx.spyglass and R.SpyglassBegin() or false
    if sg then providers.spyglass=true end
    local function Drain(kind,limit)
        local n=0
        for _,f in ipairs(feeds[kind]) do
            if n>=limit then break end
            if f.q then n=n+Fill(ctx,f.q,f.cur,limit-n,out,byID,want) else n=n+FillList(ctx,f,limit-n,out,byID,want) end
        end
        return n
    end
    local budget,total=CAP-#own,0
    for _,kind in ipairs(PRIORITY) do if feeds[kind] then total=total+QUOTA[kind] end end
    local left=budget
    for _,kind in ipairs(PRIORITY) do if feeds[kind] and left>0 then left=left-Drain(kind,math.min(left,math.floor(budget*QUOTA[kind]/total))) end end
    for _,kind in ipairs(PRIORITY) do if feeds[kind] and left>0 then left=left-Drain(kind,left) end end
    -- Every candidate gains the QuestieDB and Auction House sources of its id (C5.1 step 2; the merge order is the
    -- rank, and a quest-log source keeps its quest over QuestieDB's record of the same quest).
    -- Then Spyglass and the recorded sources (the 4.5 chain; P4-6: at gather time, so the source filters see them).
    if qw or ah or sg or rec then
        for _,list in ipairs({out,own}) do
            for _,c in ipairs(list) do
                for _,s in ipairs(qw and qw.byId[c.id] or {}) do AddSource(c,s) end
                local p=ah and AH.prices[c.id]
                if p then AddSource(c,AuctionSource(p)) end
                if sg or rec then R.Each(c.id,ctx.otherFaction,AddSource,c,sg,rec~=nil) end
            end
        end
    end
    -- Candidate order: the providers, then bags and bank, then the quest log.
    for i=1,#own do out[#out+1]=own[i] end
    return out,providers
end
-- Tests only: forget the session caches.
function C.Reset()
    index,job,errors,broken,closedAt=nil,nil,0,false,nil;derived,randomSeen,gearIds,gearCount={},{},{},0
    byIdCache,byIdCount={},0
    Q.errors,Q.broken,Q.contract,Q.index,Q.job,Q.win=0,false,nil,nil,nil,nil;zoneNames,zoneCount={},0
    loadTried,loadLog,loadWaiting={},{},false
    C.AuctionClaim(false);C.AuctionDrop();AH.skip,AH.skipOld,AH.skipN,AH.closedAt,AH.open=({}),({}),0,nil,false
end
