-- Forever Gear Companion: the planner's recorded item sources and the optional Spyglass bridge (GEAR-NEW-1 phase 4).
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S=ns.Safe
local R={}
ns.PlannerSources=R
-- Scope GEAR-NEW-1 4.5 steps 2-3, 4.5.1, 4.6, 5.2.1 (owner plannerRecord), section 6 (plannerSources) and the phase 4
-- decisions P4-1..P4-12 (lead, 2026-10-16). Both parts are off by default: Record Item Sources (plannerRecord) and
-- Spyglass Sources (plannerSpyglass) are character settings (Core.lua DEFAULTS, Profiles.lua CHARACTER_SETTINGS); the
-- recorded sources are account data in FHKGearDB.plannerSources, never exported, kept by the module Reset and wiped
-- only by Forget. Nothing here runs while both switches are off: no event, no table, no Spyglass read.
local function Name(v) return S.Text(v) and v~='' and #v<=120 and v or nil end
local function LinkID(link) return S.Text(link) and tonumber(link:match('item:(%d+)')) or nil end
local function Instant(id) return S.Read(C_Item and C_Item.GetItemInfoInstant,'item:' .. id) end

-- Recorded sources ----------------------------------------------------------------------------------------------------
-- FHKGearDB.plannerSources = {version = 1, seq = n, items = {[itemID] = {q = {title, ...}, d = {{n = instance, e =
-- encounter}, ...}, v = {vendor, ...}, t = n, r = required level}}}. t is a saved sequence number (P4-4: the session
-- clock orders wrongly across restarts, GN1DR-14); r is the required level when the client held it at record time.
-- Caps (section 6): 4,000 items (at the cap the oldest 1,000 by t go in one sweep; F1.B13-RP-4: at about 150-300 bytes
-- an item that is 0.6-1.2 MB retained, inside the memory budget; the planner ranks only items near the player level) and 3 entries per kind per item.
-- Only items with an equip location are recorded: the planner ranks nothing else.
local MAX_ITEMS,DROP,PER_KIND=4000,1000,3
local MAX_QUEST,MAX_LOOT,MAX_MERCHANT=10,30,200
R.MAX_ITEMS,R.DROP,R.PER_KIND=MAX_ITEMS,DROP,PER_KIND
local store,count -- the checked table and its item count (counted once a session)
local built,builtN={},0 -- session: id -> source records built from the store
local bands,walk -- session: recorded ids by 5-level band of r (0: unknown); the walk that builds them
local function Band(r) return S.Number(r) and r>0 and math.floor((r-1)/5)+1 or 0 end
local function Forgotten() built,builtN,bands,walk={},0,nil,nil end
function R.RecordActive() local c=ns.Char();return c.plannerEnabled==true and c.plannerRecord==true end
local function Store()
    local acct=ns.Account()
    local s=acct.plannerSources
    if s~=nil and not (S.Table(s) and s.version==1 and S.Table(s.items)) then
        S.Note('account:plannerSources','Invalid recorded sources reset');s=nil
    end
    if not s then s={version=1,seq=0,items={}};acct.plannerSources=s end
    if not S.Number(s.seq) then s.seq=0 end
    if store~=s then store,count=s,nil;Forgotten() end
    return s
end
local function Count(s) if not count then local n=0;for _ in pairs(s.items) do n=n+1 end;count=n end;return count end
-- Items recorded, without creating the table (the Forget confirm's count).
function R.Count()
    local s=ns.Account().plannerSources
    if not (S.Table(s) and S.Table(s.items)) then return 0 end
    if s==store then return Count(s) end
    local n=0;for _ in pairs(s.items) do n=n+1 end;return n
end
local function Evict(s)
    local cut,drop=s.seq-(MAX_ITEMS-DROP),{}
    for id,e in pairs(s.items) do if not (S.Table(e) and S.Number(e.t)) or e.t<=cut then drop[#drop+1]=id end end
    for i=1,#drop do s.items[drop[i]]=nil end
    count=count-#drop
    Forgotten()
end
local function ReqLevel(id)
    if S.Read(C_Item and C_Item.IsItemDataCachedByID,id)~=true then return nil end
    local _,_,_,_,req=S.Read(C_Item.GetItemInfo,'item:' .. id)
    return S.Number(req) and req>=0 and req<=ns.MAX_LEVEL and math.floor(req) or nil
end
local function Same(kind,a,b) if kind=='d' then return S.Table(a) and a.n==b.n and a.e==b.e end;return a==b end
-- One source for one item. kind: 'q' (quest title), 'd' (instance, extra = encounter), 'v' (vendor name). A secret or
-- missing string, a link without an id, an item with no equip location, a known source or a full kind writes nothing.
-- Returns true when something was written.
function R.Record(link,kind,text,extra)
    if kind~='q' and kind~='d' and kind~='v' then return false end
    local id=LinkID(link)
    text=Name(text)
    if not (id and text) then return false end
    if kind=='d' then extra=Name(extra) else extra=nil end
    local iid,_,_,loc=Instant(id)
    if not (S.Number(iid) and S.Text(loc) and loc~='') then return false end
    local s=Store()
    local value=kind=='d' and {n=text,e=extra} or text
    local e=s.items[id]
    if not S.Table(e) then e=nil end
    local list=e and e[kind]
    if list~=nil and not S.Table(list) then list=nil end
    if list then
        for i=1,#list do if Same(kind,list[i],value) then return false end end
        if #list>=PER_KIND then return false end
    end
    local fresh=false
    if not e then
        if Count(s)>=MAX_ITEMS then Evict(s);if count>=MAX_ITEMS then return false end end
        e={};s.items[id]=e;count=count+1;fresh=true
        -- A new key: a band walk in progress starts again (next() is not safe across an added key).
        walk=nil
    end
    if not list then list={};e[kind]=list end
    list[#list+1]=value
    s.seq=s.seq+1;e.t=s.seq
    if e.r==nil then e.r=ReqLevel(id) end
    if fresh and bands then local b=Band(e.r);bands[b]=bands[b] or {};bands[b][#bands[b]+1]=id end
    if built[id] then built[id]=nil;builtN=builtN-1 end
    return true
end
-- Forget (5.4.1): wipes every recorded source after the player confirmed.
function R.Forget()
    local acct=ns.Account()
    acct.plannerSources={version=1,seq=0,items={}}
    store,count=acct.plannerSources,0
    Forgotten()
end
-- An item's recorded sources as planner source records (scope 4.5.1, P4-7), built once a session per id. Bad saved
-- entries are skipped (noted once), never guessed. Nil while Record Item Sources is off.
local function Built(e)
    local out={}
    local bad=false
    local q,d,v=e.q,e.d,e.v
    if S.Table(q) then for i=1,math.min(#q,PER_KIND) do local t=Name(q[i])
        if t then out[#out+1]={kind='quest',line='Quest: ' .. t,short='Quest: ' .. t,tip='Quest reward you were offered: ' .. t,recorded=true} else bad=true end end
    elseif q~=nil then bad=true end
    if S.Table(d) then for i=1,math.min(#d,PER_KIND) do
        local r=d[i]
        local inst=S.Table(r) and Name(r.n)
        if inst then
            local enc=Name(r.e)
            out[#out+1]={kind='dungeon',line=enc and (inst .. ': ' .. enc) or inst,short=enc or inst,
                tip='In your loot in ' .. inst .. (enc and (' after ' .. enc) or ''),group=true,recorded=true}
        else bad=true end
    end elseif d~=nil then bad=true end
    if S.Table(v) then for i=1,math.min(#v,PER_KIND) do local n=Name(v[i])
        if n then out[#out+1]={kind='vendor',line='Vendor: ' .. n,short='Vendor: ' .. n,tip='Sold by ' .. n,recorded=true} else bad=true end end
    elseif v~=nil then bad=true end
    if bad then S.Note('planner recorded','Invalid recorded source skipped') end
    return out
end
function R.Recorded(id)
    if not (S.Number(id) and R.RecordActive()) then return nil end
    local hit=built[id]
    if hit then return hit end
    local e=Store().items[id]
    if not S.Table(e) then return nil end
    if builtN>=1024 then built,builtN={},0 end
    hit=Built(e)
    built[id]=hit;builtN=builtN+1
    return hit
end
-- The band index (P4-3), built once a session in the planner's index stage, n items per call. Returns true while work
-- is left.
function R.IndexStep(n)
    if bands or not R.RecordActive() then return false end
    local items=Store().items
    if not walk then walk={b={}} end
    local b=walk.b
    for _=1,(S.Number(n) and n>0 and n or 500) do
        local id,e=next(items,walk.k)
        if id==nil then bands,walk=b,nil;return false end
        walk.k=id
        if S.Number(id) and S.Table(e) then local k=Band(e.r);local l=b[k];if not l then l={};b[k]=l end;l[#l+1]=id end
    end
    return true
end
-- Recorded ids as a candidate provider (P4-3; Amendment B B5.1 step 6 "recorded vendors"): ids whose required level is
-- in [max(1, L - 10), L + A] (unknown passes, as the C5.1 prefilter), newest bands first, then unknown; ctx.admit (the
-- class's proficiency rule) on the instant facts before an id counts. At most 400 ids looked at a pass. Entries
-- {id, sources} for the read queue; nil while off.
local LOOK=400
function R.Candidates(ctx)
    if not R.RecordActive() then return nil end
    while R.IndexStep(100000) do end
    local items=Store().items
    local lo,hi=math.max(1,ctx.level-10),ctx.level+(ctx.look or 0)
    local out,looked={},0
    local function Take(list)
        for i=#list,1,-1 do
            if looked>=LOOK then return end
            local id=list[i]
            local e=items[id]
            local r=S.Table(e) and e.r
            if S.Table(e) and not (S.Number(r) and r>0 and (r<lo or r>hi)) then
                looked=looked+1
                local iid,_,_,loc,_,class,sub=Instant(id)
                if S.Number(iid) and S.Text(loc) and loc~='' and not (ctx.admit and not ctx.admit(class,sub,loc)) then
                    local src=R.Recorded(id)
                    if src and #src>0 then out[#out+1]={id=id,sources=src} end
                end
            end
        end
    end
    for k=Band(hi),Band(lo),-1 do if bands[k] then Take(bands[k]) end end
    if bands[0] then Take(bands[0]) end
    return out
end

-- The recorder (5.2.1 owner plannerRecord): 'before' listeners on QUEST_DETAIL, QUEST_COMPLETE, LOOT_OPENED,
-- MERCHANT_SHOW and ENCOUNTER_END, claimed only while the master and Record Item Sources are on, so the quest choices
-- are read before Gear's QUEST_COMPLETE work may pick one (GN1Z-7). Read-only: FrameXML globals GetTitleText,
-- GetNumQuestChoices, GetNumQuestRewards, GetQuestItemLink (Blizzard_UIPanels_Game/Mainline/QuestInfo.lua:143, :646,
-- :526; QuestFrame.lua:155), GetNumLootItems, GetLootSlotLink (Mainline/LootFrame.lua:227, :69), GetMerchantNumItems,
-- GetMerchantItemLink (Mainline/MerchantFrame.lua:253, :258) and UnitName('npc') (as MerchantFrame.lua); documented
-- IsInInstance and GetInstanceInfo (InstanceDocumentation.lua:170, :103) and ENCOUNTER_END's encounterName
-- (EncounterInfoDocumentation.lua:40). Every string is checked for secrets (S.Text); a secret one is not recorded.
local EVENTS={'QUEST_DETAIL','QUEST_COMPLETE','LOOT_OPENED','MERCHANT_SHOW','ENCOUNTER_END'}
R.EVENTS=EVENTS
local claimed=false
local lastEnc={} -- the last boss killed: {inst, name}, kept only for the instance it was killed in
local function Instance()
    if not S.Yes(S.Read(IsInInstance)) then return nil end
    return Name(S.Read(GetInstanceInfo))
end
local function Quest()
    local title=Name(S.Read(GetTitleText))
    if not title then return end
    for _,kind in ipairs({'choice','reward'}) do
        local n=S.Read(kind=='choice' and GetNumQuestChoices or GetNumQuestRewards)
        if S.Number(n) then for i=1,math.min(n,MAX_QUEST) do R.Record(S.Read(GetQuestItemLink,kind,i),'q',title) end end
    end
end
local function Loot()
    local inst=Instance()
    if not inst then return end
    local enc=lastEnc.inst==inst and lastEnc.name or nil
    local n=S.Read(GetNumLootItems)
    if S.Number(n) then for i=1,math.min(n,MAX_LOOT) do R.Record(S.Read(GetLootSlotLink,i),'d',inst,enc) end end
end
local function Merchant()
    local who=Name(S.Read(UnitName,'npc'))
    if not who then return end
    local n=S.Read(GetMerchantNumItems)
    if S.Number(n) then for i=1,math.min(n,MAX_MERCHANT) do R.Record(S.Read(GetMerchantItemLink,i),'v',who) end end
end
local function OnEvent(event,_,name,_,_,success)
    if event=='QUEST_DETAIL' or event=='QUEST_COMPLETE' then Quest()
    elseif event=='LOOT_OPENED' then Loot()
    elseif event=='MERCHANT_SHOW' then Merchant()
    elseif event=='ENCOUNTER_END' then
        local inst=S.Number(success) and success==1 and Name(name) and Instance()
        if inst then lastEnc.inst,lastEnc.name=inst,name end
    end
end
R.OnEvent=OnEvent
-- Called from Gear's ns.Refresh (every settings write): the claims follow the two switches.
function R.Sync()
    local want=R.RecordActive()
    if want==claimed then return end
    claimed=want
    for _,event in ipairs(EVENTS) do
        ns.WantFor('plannerRecord',event,want)
        ns.Listen('plannerRecord',event,want and OnEvent or nil,'before')
    end
    if not want then lastEnc.inst,lastEnc.name=nil,nil;Forgotten() end
end

-- The Spyglass bridge (scope 4.6): an optional third-party provider read through its documented API (docs/API.md at
-- commit b8b6e92 of github.com/Karl-HeinzSchneider/WoW-Spyglass, MIT). It only labels candidates (P4-6: it adds none;
-- the planner is not a browser, GN1B-20). Provider check every read; never loads Spyglass_Database or any Spyglass
-- addon; never writes a Spyglass table; never reads an entry's chance (GN1B-19); every call is a pcall boundary and a
-- wrong shape or an error counts: three switch the bridge off until reload (/fhkgear errors names spyglass). Session
-- cache by item id, dropped when Data:GetVersion() changes, when the switch goes off, and by an open more than 5 minutes
-- after the last close.
local SG={errors=0,broken=false,cache={},n=0,ver=nil,closedAt=nil}
local SG_ENTRIES,SG_CACHE=5,1024
R.SG_ENTRIES=SG_ENTRIES
R.SPYGLASS_REASONS={absent='This option requires the Spyglass addon (API version 1).',
    broken='Spyglass could not be read; Spyglass Sources is off until you reload.'}
R.SPYGLASS_REASONS.version,R.SPYGLASS_REASONS.shape=R.SPYGLASS_REASONS.absent,R.SPYGLASS_REASONS.absent
-- 'ok', or off, absent, version (API_VERSION is not 1), shape (Data lacks GetItemSources or GetVersion) or broken.
function R.SpyglassState()
    if ns.Char().plannerSpyglass~=true then return 'off' end
    if SG.broken then return 'broken' end
    if not ns.AddOnLoaded('Spyglass') then return 'absent' end
    local sg=rawget(_G,'Spyglass')
    if not S.Table(sg) then return 'absent' end
    local v=sg.API_VERSION
    if not (S.Number(v) and v==1) then return 'version' end
    local d=sg.Data
    if not (S.Table(d) and type(d.GetItemSources)=='function' and type(d.GetVersion)=='function') then return 'shape' end
    return 'ok'
end
local function Fail(message)
    SG.errors=SG.errors+1
    S.Note('spyglass',message or 'Spyglass read failed')
    if SG.errors>=3 then SG.broken=true;SG.cache,SG.n={},0 end
end
local function Call(d,name,...)
    local fn=d[name]
    if type(fn)~='function' then return nil end
    local ok,v=pcall(fn,d,...)
    if not ok then Fail(S.Text(v) and v or ('Spyglass ' .. name .. ' failed'));return nil end
    return v
end
local STANDINGS={'Hated','Hostile','Unfriendly','Neutral','Friendly','Honored','Revered','Exalted'}
local function Id(v) return (S.Number(v) or S.Text(v)) and v or nil end
-- One GetItemSources entry as a source record (scope 4.5.1, P4-7). Returns the record, or nil and true for a wrong shape.
local function Map(d,entry,me)
    if not S.Table(entry) then return nil,true end
    local kind,eid=entry.kind,Id(entry.id)
    if not (S.Text(kind) and eid) then return nil,true end
    if kind=='boss' then
        local boss=Name(Call(d,'GetBossName',eid))
        local row=Call(d,'GetBoss',eid)
        local iid=S.Table(row) and Id(row.instanceID)
        local inst=iid and Name(Call(d,'GetInstanceName',iid)) or nil
        return {kind='dungeon',line=inst and boss and (inst .. ': ' .. boss) or inst or boss or 'Dungeon',short=boss or inst or 'Dungeon',
            tip=boss and inst and ('Dropped by ' .. boss .. ' in ' .. inst) or boss and ('Dropped by ' .. boss) or inst and ('Dropped in ' .. inst) or 'Dungeon',
            group=true,spyglass=true}
    elseif kind=='trash' then
        local inst=Name(Call(d,'GetInstanceName',eid))
        return {kind='dungeon',line=inst or 'Dungeon',short=inst or 'Dungeon',tip=inst and ('Dropped by creatures in ' .. inst) or 'Dungeon',group=true,spyglass=true}
    elseif kind=='quest' then
        local q=Name(Call(d,'GetQuestName',eid))
        if q and q:match('^#%d+$') then q=nil end -- the "#<id>" placeholder counts as no name
        local side=entry.side
        local other=S.Text(side) and (side=='Alliance' or side=='Horde') and S.Text(me) and side~=me or nil
        return {kind='quest',line=q and ('Quest: ' .. q) or 'Quest',short=q and ('Quest: ' .. q) or 'Quest',
            tip=(q and ('Quest reward: ' .. q) or 'Quest reward') .. (other and (' (' .. side .. ')') or ''),other=other,spyglass=true}
    elseif kind=='recipe' then
        local line=entry.skillLineID
        local prof=S.Number(line) and Name(Call(d,'GetName','skillLines',line)) or nil
        return {kind='crafted',line=prof and ('Crafted: ' .. prof) or 'Crafted',short=prof or 'Crafted',tip=prof and ('Crafted with ' .. prof) or 'Crafted',spyglass=true}
    end
    -- A list row (reputation, PvP): named by Data:GetList(kind, id).name, with its standing or rank. Any other kind is
    -- not a source the planner knows: skipped, not an error.
    local standing,rank=entry.standing,entry.rank
    if not (S.Number(rank) or S.Number(standing) or S.Text(standing)) then return nil end
    local list=Call(d,'GetList',kind,eid)
    local name=S.Table(list) and Name(list.name) or nil
    if S.Number(rank) then
        local line=name and (name .. ': rank ' .. rank) or ('PvP rank ' .. rank)
        return {kind='vendor',line=line,short=line,tip='PvP reward: rank ' .. rank,spyglass=true}
    end
    local word=S.Number(standing) and STANDINGS[standing] or Name(standing)
    local line=name and word and (name .. ': ' .. word) or name or 'Reputation'
    return {kind='reputation',line=line,short=line,tip=name and word and ('Reputation reward: ' .. name .. ', ' .. word) or 'Reputation reward',spyglass=true}
end
-- Once per gather: the provider check and the staleness check (Data:GetVersion()). Returns true when the bridge reads.
function R.SpyglassBegin()
    if R.SpyglassState()~='ok' then return false end
    local d=rawget(_G,'Spyglass').Data
    local v=Call(d,'GetVersion')
    if SG.broken then return false end
    if (S.Number(v) or S.Text(v)) and v~=SG.ver then SG.ver,SG.cache,SG.n=v,{},0 end
    return true
end
-- An item's Spyglass sources (records; a quest of the other faction carries other = true and is shown only with Show
-- Other Faction). At most 5 entries read. Nil while off, absent or broken.
function R.Spyglass(id)
    if not S.Number(id) or R.SpyglassState()~='ok' then return nil end
    local hit=SG.cache[id]
    if hit then return hit end
    local d=rawget(_G,'Spyglass').Data
    local list=Call(d,'GetItemSources',id)
    if SG.broken then return nil end
    local out={}
    if list~=nil then
        if not S.Table(list) then Fail('Spyglass GetItemSources returned no list')
        else
            local me=S.Read(UnitFactionGroup,'player')
            local wrong=false
            for i=1,SG_ENTRIES do
                local entry=list[i]
                if entry==nil then break end
                local s,bad=Map(d,entry,me)
                if SG.broken then return nil end
                if s then out[#out+1]=s elseif bad then wrong=true end
            end
            if wrong then Fail('Spyglass source entry has an unexpected shape') end
        end
    end
    if SG.broken then return nil end
    if SG.n>=SG_CACHE then SG.cache,SG.n={},0 end
    SG.cache[id]=out;SG.n=SG.n+1
    return out
end
function R.SpyglassDrop() SG.cache,SG.n,SG.ver={},0,nil end

-- Every source of this file for one candidate, in the 4.5 chain (Spyglass, then recorded): add(target, s) is the caller's
-- merge (no closure per candidate).
local NONE={}
function R.Each(id,otherFaction,add,target,spyglass,recorded)
    if spyglass then for _,s in ipairs(R.Spyglass(id) or NONE) do if otherFaction or not s.other then add(target,s) end end end
    if recorded then for _,s in ipairs(R.Recorded(id) or NONE) do add(target,s) end end
end
-- The planner's open and close (the 5-minute rule of 4.6).
function R.Opened()
    if SG.closedAt and S.Time()-SG.closedAt>300 then R.SpyglassDrop() end
    SG.closedAt=nil
end
function R.Closed() SG.closedAt=S.Time();walk=nil end
-- Tests only: forget the session state.
function R.Reset()
    store,count=nil,nil;Forgotten()
    SG.errors,SG.broken,SG.cache,SG.n,SG.ver,SG.closedAt=0,false,{},0,nil,nil
    lastEnc.inst,lastEnc.name=nil,nil
end
