-- Forever Gear Companion: the best-in-slot planner core (GEAR-NEW-1 phase 2, scope 5.2, 5.2.1, 5.3.3, 5.3.7).
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S,E,D,C,R=ns.Safe,ns.Engine,ns.PlannerData,ns.PlannerCandidates,ns.PlannerSources
local P={}
ns.Planner=P
-- No frames here. The panel (phase 3) calls Open and Close, drives Step and Pump from its own OnUpdate while
-- HasWork or Pending, asks Confirm for its visible rows and paints Results; P.onChange(what) tells it when.
local EPS=0.000001
local function InCombat() return S.Read(InCombatLockdown)==true end
local function Num(v) return S.Number(v) and v or nil end
local function Notify(what) if P.onChange then S.Call('planner change',P.onChange,what) end end

-- Filters (scope 5.3.7, section 6): FHKGearCharDB.plannerFilters, checked on read; a bad field is reset with
-- S.Note. The defaults show everything this character can use (GN1B-28).
-- Amendment D (D5.3): Hide Raids and Hide No Required Level join the defaults, their check and the first-edit seed.
-- Amendment E E2 (F6.GN1.P1, finished from live reads): Bind on Equip Only joins them; it acts on data rows and on read items.
local DEFAULTS={lookahead=0,hideSource={},hideTypes={},hideSuffix=false,otherFaction=false,hideOwned=false,soloOnly=false,sort='upgrade',
    hideRaids=false,hideNoReq=false,boeOnly=false}
P.FILTER_DEFAULTS=DEFAULTS
-- The drawer's source kinds (Amendment C C5.4, GN1C-8): world, reputation and auction join with the Upgrades view.
-- auction stays inert until part C4 builds its provider.
local KINDS={quest=true,dungeon=true,crafted=true,boe=true,vendor=true,world=true,reputation=true,auction=true,unknown=true}
P.KINDS=KINDS
local function KindKey(k) return KINDS[k]==true end
local function TypeKeyText(k) return S.Text(k) and k:match('^%d+:%d+$')~=nil end
local function ResetFilter(f,key,value) S.Note('planner filter:' .. key,'Invalid planner filter reset');f[key]=value end
-- GN1CR-8: one unknown key (a later kind, a rollback) drops only itself; the player's other boxes stay.
local function CleanSet(f,key,valid)
    local t=f[key]
    if not S.Table(t) then ResetFilter(f,key,{});return end
    local bad
    for k,v in pairs(t) do if v~=true or not valid(k) then bad=bad or {};bad[#bad+1]=k end end
    if not bad then return end
    for i=1,#bad do t[bad[i]]=nil end
    S.Note('planner filter:' .. key,'Invalid planner filter dropped')
end
function P.Filters()
    local f=ns.Char().plannerFilters
    if not S.Table(f) then return DEFAULTS end
    local look=f.lookahead
    if not (S.Number(look) and look>=0 and look<=5 and look==math.floor(look)) then ResetFilter(f,'lookahead',0) end
    CleanSet(f,'hideSource',KindKey)
    CleanSet(f,'hideTypes',TypeKeyText)
    if type(f.hideSuffix)~='boolean' then ResetFilter(f,'hideSuffix',false) end
    if type(f.otherFaction)~='boolean' then ResetFilter(f,'otherFaction',false) end
    if type(f.hideOwned)~='boolean' then ResetFilter(f,'hideOwned',false) end
    if f.soloOnly~=nil and type(f.soloOnly)~='boolean' then ResetFilter(f,'soloOnly',false) end
    if f.hideRaids~=nil and type(f.hideRaids)~='boolean' then ResetFilter(f,'hideRaids',false) end
    if f.hideNoReq~=nil and type(f.hideNoReq)~='boolean' then ResetFilter(f,'hideNoReq',false) end
    if f.boeOnly~=nil and type(f.boeOnly)~='boolean' then ResetFilter(f,'boeOnly',false) end
    if f.sort~='upgrade' and f.sort~='level' then ResetFilter(f,'sort','upgrade') end
    return f
end
-- One source under the filters (GN1CR-3): owned always shows; a hidden kind does not; Solo Only hides group
-- sources (dungeons and raids, quests the log marks for a group). An unknown group size is never a group.
function P.Visible(s,f)
    f=f or P.Filters()
    if s.kind=='owned' then return true end
    if f.hideSource[s.kind] then return false end
    if f.soloOnly and s.group then return false end
    -- Hide Raids (Amendment D D5.3): a source whose AtlasLoot content is a raid.
    if f.hideRaids and s.ci then local ct=C.Content(s.ci);if ct and ct.raid then return false end end
    return true
end

-- Event claims (scope 5.2.1). Owner 'planner' holds the scoring events while the panel is shown, so their
-- cache steps run with every Gear feature off; it never listens to them itself: it ranks on Settled.
local shown=false
local SCORING_CLAIMS={'PLAYER_EQUIPMENT_CHANGED','PLAYER_LEVEL_UP','SKILL_LINES_CHANGED','SPELLS_CHANGED',
    'PLAYER_TALENT_UPDATE','PLAYER_SPECIALIZATION_CHANGED','WEAPON_ENCHANT_CHANGED'}
local function Claim(on)
    for _,event in ipairs(SCORING_CLAIMS) do ns.WantFor('planner',event,on) end
    -- UNIT_PET only while the Hunter model is on, as Gear claims it (GN1X-3).
    ns.WantFor('planner','UNIT_PET',on and ns.HunterModel~=nil and ns.HunterModel.Active()==true)
    ns.WantFor('planner','PLAYER_REGEN_DISABLED',on)
    ns.WantFor('planner','PLAYER_REGEN_ENABLED',on)
    -- Amendment B B7: the bags and the quest log feed candidates, so both are claimed while the panel shows.
    ns.WantFor('planner','BAG_UPDATE_DELAYED',on)
    ns.WantFor('planner','QUEST_LOG_UPDATE',on)
    -- Amendment C part C4: the Auction House events, only while the panel shows with Auction House Prices on.
    C.AuctionClaim(on)
end
-- Re-evaluated on Gear's ns.Refresh, the trigger Gear uses for its own UNIT_PET claim (GN1W-4), and by the
-- panel after a filter change.
function P.Reclaim() if shown then Claim(true) end;P.ReminderSync() end

-- The pass (scope 5.2 steps 2-5). Prepare reads the state once, Scan admits and prefilters the index in
-- budgeted steps, Rank judges each row with Gear's own E.Verdict and E.Score. Nothing runs in combat.
local work,results=nil,nil
local store,cstore -- the confirm store (64) and the candidate store (300), both only while shown
local ROWS={1,2,3,15,5,9,10,6,7,8,'finger','trinket',16,17,18}
local HUNTER_ROWS={'ammo','quiver'}
local PAIRS={finger={11,12},trinket={13,14}}
P.ROWS,P.HUNTER_ROWS,P.PAIRS=ROWS,HUNTER_ROWS,PAIRS
local LIMIT=40 -- the prefilter's top N per row (scope 5.2 step 4)
local VARIANTS=6 -- suffix variants judged per item (section 7)
local locKeys
local AMMO_KEYS,QUIVER_KEYS={'ammo'},{'quiver'}
local function LocKeys(loc)
    if not locKeys then
        locKeys={}
        for l,slots in pairs(E.SLOTS) do
            if l~='INVTYPE_BAG' and l~='INVTYPE_QUIVER' then
                local keys,seen={},{}
                for _,slot in ipairs(slots) do
                    local key=(slot==11 or slot==12) and 'finger' or (slot==13 or slot==14) and 'trinket' or slot
                    if not seen[key] then seen[key]=true;keys[#keys+1]=key end
                end
                locKeys[l]=keys
            end
        end
    end
    return locKeys[loc]
end
local function KeysFor(row)
    local R=D.ROW
    if row[R.CLASS]==6 then return AMMO_KEYS end
    local loc=row[R.INVTYPE]
    if row[R.CLASS]==11 or loc=='INVTYPE_QUIVER' then return QUIVER_KEYS end
    return LocKeys(loc)
end
local function Insert(list,entry)
    local n=#list
    if n>=LIMIT and entry.cheap<=list[n].cheap then return end
    local i=n+1
    while i>1 and list[i-1].cheap<entry.cheap do list[i]=list[i-1];i=i-1 end
    list[i]=entry
    if #list>LIMIT then list[#list]=nil end
end
-- The coverage dot (Amendment B B5.2, renamed build dot): upgrade = the data addon at this build and complete;
-- caution = providers with AtlasLoot, or a partial or stale data addon; plannerQuiet = bags and quests only.
local function Coverage(providers,hasData)
    local state=hasData and D.BuildState() or 'none'
    if state=='complete' then return 'upgrade' end
    if state=='partial' or state=='stale' or providers and (providers.atlasloot or providers.questie) then return 'caution' end
    return 'plannerQuiet'
end
P.Coverage=Coverage
local function Empty(w,providers,hasData)
    results={state='nodata',build=Coverage(providers,hasData),providers=providers or {},hasData=hasData,rows={},order={},dungeons={},set=E.Equipped()}
    return false
end
-- The proficiency rule of D.Admit (PlannerData.lua), for live facts: armour families known now, Mail or Plate at
-- 40 through lookahead, weapons known now. Returns ok and the family's state ('now', 'at40' or nil).
local function AdmitType(w,class,sub,loc)
    if class==4 then
        if loc~='INVTYPE_CLOAK' and sub and (sub>=1 and sub<=4 or sub==6) then
            local p=w.prof[D.TypeKey(4,sub)]
            return p~=nil,p
        end
        return true
    elseif class==2 then return sub~=14 and sub~=20 and w.prof[D.TypeKey(2,sub)]=='now'
    elseif class==6 then return w.ammoType~=nil and sub==w.ammoType
    elseif class==11 then return w.hunter end
    return false
end
-- The lowest item level you wear in the slots an inventory type fits (0: a slot is empty or unknown), for the
-- read queue's item-level prefilter (Amendment C C5.1 step 4). Bags and quivers rank by capacity: no floor.
local function WornFloor(w,loc)
    local f=w.floors[loc]
    if f==nil then
        local slots=loc~='INVTYPE_BAG' and loc~='INVTYPE_QUIVER' and E.SLOTS[loc] or nil
        f=0
        for i,slot in ipairs(slots or {}) do
            local entry=w.set[slot]
            local lvl=entry and entry.info and Num(entry.info.itemLevel) or 0
            if i==1 or lvl<f then f=lvl end
        end
        w.floors[loc]=f
    end
    return f>0 and f or nil
end
-- The gather context, read once per pass before the read queue (Amendment C C5.1 step 3: quotas count after the
-- instant facts, so the class rule comes first). admitKey names the rule, so the queues cached on the AtlasLoot
-- index are rebuilt only when it changes (RP-B9-02).
local function GatherContext(w)
    if w.gctx then return w.gctx end
    local index=D.Load() and D.Index() or nil
    local f=P.Filters()
    local level=ns.Level()
    local _,classFile,classID=S.Read(UnitClass,'player')
    if index then classID,classFile=index.classID,index.classFile end
    w.dataIndex,w.classFile,w.classID=index,classFile,classID
    w.prof=D.Proficiency(level,f.lookahead)
    w.hunter=classFile=='HUNTER'
    w.ammoType=w.hunter and E.AmmoType() or nil
    w.set=E.Equipped()
    w.floors={}
    local keys={}
    for k,v in pairs(w.prof) do keys[#keys+1]=tostring(k) .. '=' .. tostring(v) end
    table.sort(keys)
    w.gctx={level=level,look=f.lookahead,otherFaction=f.otherFaction,dungeon=C.Active(),questie=C.QuestieState()=='ok',auction=C.AuctionState()=='ok',
        spyglass=R.SpyglassState()=='ok',recorded=R.RecordActive(),
        admit=function(class,sub,loc) return (AdmitType(w,class,sub,loc)) end,floor=function(loc) return WornFloor(w,loc) end,
        admitKey=table.concat(keys,',') .. '|' .. tostring(w.ammoType) .. '|' .. tostring(w.hunter)}
    return w.gctx
end
-- Prepare (GN1BR-3): without the data addon the pass continues with the providers and takes the class from the
-- player; 'nodata' only when no provider gave a candidate either (B9 "No candidates yet").
local function Prepare(w)
    local gctx=GatherContext(w)
    local index,classFile,classID=w.dataIndex,w.classFile,w.classID
    local f=P.Filters()
    local level,look=gctx.level,gctx.look
    local window=math.min(ns.MAX_LEVEL,level+look)
    gctx.dungeon,gctx.questie,gctx.auction=C.Active(),C.QuestieState()=='ok',C.AuctionState()=='ok'
    gctx.spyglass,gctx.recorded=R.SpyglassState()=='ok',R.RecordActive()
    local cands,providers=C.Gather(gctx)
    if not index and #cands==0 then return Empty(w,providers,false) end
    local _,_,raceID=S.Read(UnitRace,'player')
    w.index,w.filters,w.level,w.window=index,f,level,window
    -- Bind on Equip Only (Amendment E E2): data rows by their bind field, read items by IsBoE; a pending read is never shown.
    w.boeOnly=f.boeOnly==true
    w.atLevel=look>0 and window or nil
    w.ctx={classID=Num(classID),raceID=Num(raceID),otherFaction=f.otherFaction,prof=w.prof,window=window}
    w.weights=ns.Weights.Current() or {}
    w.ids,w.pos,w.buckets,w.seen,w.types={},1,{},{},{}
    w.cands,w.cpos,w.extra,w.pending,w.store=cands,1,{},0,cstore or ns.Items.NewStore(300)
    if index then
        for band=1,D.Band(window) do
            local list=index.bands[band]
            if list then for i=1,#list do w.ids[#w.ids+1]=list[i] end end
        end
    end
    w.order={}
    for _,key in ipairs(ROWS) do w.order[#w.order+1]=key end
    if w.hunter then for _,key in ipairs(HUNTER_ROWS) do w.order[#w.order+1]=key end end
    local ctx={level=level,look=look}
    if providers.atlasloot then ctx.inRange,ctx.nextCi=C.Window(level,look) end
    w.dungeonCtx=ctx
    w.results={state='ready',build=Coverage(providers,index~=nil),providers=providers,hasData=index~=nil,level=level,lookahead=look,window=window,set=w.set,
        weights=w.weights,rows={},order=w.order,types=w.types,prof=w.prof,dungeons={}}
    return true
end
local function OwnedSource(list)
    for _,s in ipairs(list or {}) do if s.kind=='owned' then return true end end
    return false
end
local function Consider(w,id,row)
    local R=D.ROW
    local ok,profLevel=D.Admit(row,w.ctx)
    if not ok then return end
    local keys=KeysFor(row)
    if not keys then return end
    local class,sub=row[R.CLASS],row[R.SUB]
    if class==6 and (not w.ammoType or sub~=w.ammoType) then return end
    for i=1,#keys do w.seen[keys[i]]=(w.seen[keys[i]] or 0)+1 end
    -- The drawer's type boxes come from the same admitted rows (GN1R-7): one per class:subclass.
    local typeKey=(class==2 or class==4 and row[R.INVTYPE]~='INVTYPE_CLOAK' and S.Number(sub) and (sub>=1 and sub<=4 or sub==6)) and D.TypeKey(class,sub) or nil
    if typeKey then w.types[typeKey]=true end
    local f=w.filters
    if typeKey and f.hideTypes[typeKey] then return end
    local variants=D.Variants(id,row)
    if variants and f.hideSuffix then return end
    -- Hide No Required Level (D5.3, GN1DR-20): a data row whose REQ field is 0; a missing REQ reads 1 and stays.
    if f.hideNoReq and row[R.REQ]==0 and not OwnedSource(w.extra[id]) then return end
    if w.boeOnly and not D.BoE(row) then return end
    local hide=f.hideSource
    local crafted,boe,vendor=D.Kinds(id,row)
    if not (crafted and not hide.crafted or boe and not hide.boe or vendor and not hide.vendor or not (crafted or boe or vendor) and not hide.unknown) then return end
    local cheap
    if class==6 then cheap=Num(row[R.AMMODPS]) or D.Cheap(row,nil,w.weights)
    elseif variants then
        for i=1,math.min(#variants,VARIANTS) do local c=D.Cheap(row,variants[i],w.weights);if not cheap or c>cheap then cheap=c end end
    else cheap=D.Cheap(row,nil,w.weights) end
    local entry={id=id,row=row,cheap=cheap or 0,profLevel=profLevel,extra=w.extra[id]}
    for i=1,#keys do
        local key=keys[i]
        w.buckets[key]=w.buckets[key] or {}
        Insert(w.buckets[key],entry)
    end
end
-- The live-info path (Amendment B B5.1 steps 2-5) for provider candidates. The instant facts drop what no slot
-- of this class takes before any read; what is left is read live through Gear's own Items.Read into the
-- planner's candidate store. An unanswered item is requested and never guessed.
local function Copy(set) local out={};for k,v in pairs(set) do out[k]=v end;return out end
local function Instant(link)
    local id,_,_,loc,_,class,sub=S.Read(C_Item and C_Item.GetItemInfoInstant,link)
    return Num(id),S.Text(loc) and loc or '',Num(class),Num(sub)
end
-- Bind on Equip (Amendment E E2): the one predicate for the B source and the Bind on Equip Only filter, info.bound=='boe'.
-- An item you carry also reads its slot: a Bind on Equip item that is soulbound now is not Bind on Equip, and a bound state
-- that cannot be read is never guessed (a link's tooltip cannot say it).
local function IsBoE(cand,info)
    if info.bound~='boe' then return false end
    if cand.bag==nil then return true end
    local loc=S.Read(C_Container and C_Container.GetContainerItemInfo,cand.bag,cand.slot)
    return S.Table(loc) and S.Plain(loc.isBound) and loc.isBound==false
end
local function ConsiderLive(w,cand)
    local id=cand.id
    -- With the data addon, an id it holds uses its row (B5.1 step 7): the provider only adds its sources.
    if D.Has(id) then w.extra[id]=cand.sources;return end
    local iid,loc,class,sub=Instant(cand.link)
    if not iid or loc=='' then return end
    local ok,family=AdmitType(w,class,sub,loc)
    if not ok then return end
    local keys=class==6 and AMMO_KEYS or (class==11 or loc=='INVTYPE_QUIVER') and QUIVER_KEYS or nil
    keys=keys or LocKeys(loc)
    if not keys then return end
    local read=ns.Items.Read(cand.link,nil,nil,w.store)
    if not read then return end
    if read.missing then w.pending=w.pending+1;P.Request(id,true);return end
    local info=Copy(read)
    local need=math.max(Num(info.reqLevel) or 1,family=='at40' and 40 or 0)
    info.planLevel=need
    if family=='at40' then
        -- GN1BR-1: a family learned at 40 is a level block, never a lasting one. Items.Read sees the red "Mail"
        -- line as another block, so the level block replaces it, as D.Info does for data rows.
        if need>ns.Level() then info.usable,info.levelOnly,info.reason=false,true,('Requires level %d'):format(need)
        else info.usable,info.levelOnly,info.reason=true,nil,nil end
    elseif info.usable==false and not info.levelOnly then return end
    if need>w.window then return end
    for _,s in ipairs(cand.sources) do if s.ci then C.Derive(s.ci,Num(info.reqLevel)) end end
    if (cand.atlasloot or cand.base) and C.IsRandom(cand.link,id) then
        -- GN1BR-2: info.unknown stays a list; E.Score reads its first entry as the reason.
        local unknown={}
        for i,u in ipairs(info.unknown or {}) do unknown[i]=u end
        unknown[#unknown+1]='Random suffix: stats vary'
        info.unknown,info.randomSuffix=unknown,true
    end
    for i=1,#keys do w.seen[keys[i]]=(w.seen[keys[i]] or 0)+1 end
    local typeKey=(class==2 or class==4 and loc~='INVTYPE_CLOAK' and sub and (sub>=1 and sub<=4 or sub==6)) and D.TypeKey(class,sub) or nil
    if typeKey then w.types[typeKey]=true end
    local f=w.filters
    if typeKey and f.hideTypes[typeKey] then return end
    if info.randomSuffix and f.hideSuffix then return end
    -- Bind on Equip (E2): the source for the glyph and the Bind on Equip box (rank 9, last), and the filter, one predicate.
    local boe=IsBoE(cand,info)
    if w.boeOnly and not boe then return end
    if boe then C.AddSource(cand,C.BOE_SOURCE) end
    -- Hide No Required Level (D4, D5.3): a read required level of 0 (nil is pending and never hidden); owned exempt.
    if f.hideNoReq and info.reqLevel==0 and not OwnedSource(cand.sources) then return end
    -- An item shows while any of its sources is visible (GN1CR-3); the panel names the first visible one.
    local pass,any=false,false
    for _,s in ipairs(cand.sources) do
        any=true
        if P.Visible(s,f) then pass=true;break end
    end
    if not any and not f.hideSource.unknown then pass=true end
    if not pass then return end
    local cheap
    if class==6 then cheap=E.AmmoDPS(info)
    else local key=keys[1];local pair=PAIRS[key];cheap=Num(E.Score(info,pair and pair[1] or key=='quiver' and 20 or key)) end
    local entry={id=id,info=info,sources=cand.sources,cheap=cheap or 0}
    for i=1,#keys do
        local key=keys[i]
        w.buckets[key]=w.buckets[key] or {}
        Insert(w.buckets[key],entry)
    end
end
-- Ranking order (GN1R-3, GN1Q-14): upgrades by gain, then the rest by score, a nil score last.
local function Better(a,b)
    if (a.gain~=nil)~=(b.gain~=nil) then return a.gain~=nil end
    if a.gain and b.gain and a.gain~=b.gain then return a.gain>b.gain end
    if (a.score~=nil)~=(b.score~=nil) then return a.score~=nil end
    if a.score and b.score and a.score~=b.score then return a.score>b.score end
    return a.id<b.id
end
local function InRow(key,target)
    if not target then return false end
    local pair=PAIRS[key]
    if pair then return target==pair[1] or target==pair[2] end
    if key=='quiver' then return target>=20 end
    return target==key
end
local function ScoreSlot(key) local pair=PAIRS[key];return pair and pair[1] or key=='quiver' and 20 or key end
-- One entry per item: its best suffix variant, the others kept (scope 5.2 step 5).
local function Judge(w,key,c)
    local slot0=ScoreSlot(key)
    if c.info then
        -- A provider candidate: one live item, no variants (P1's suffix tables add them later, B5.6).
        local info=c.info
        if not E.Slots(info,w.weights,w.atLevel) then return nil end
        local delta,target=E.Verdict(info,w.set,w.atLevel,true)
        local score,known=E.Score(info,slot0)
        return {id=c.id,info=info,gain=InRow(key,target) and delta or nil,target=target,score=Num(score),known=known==true,
            later=(info.planLevel or 0)>w.level,sources=c.sources,live=true}
    end
    local variants=D.Variants(c.id,c.row)
    local slot=ScoreSlot(key)
    local best,others
    -- A random-suffix item always carries a suffix: only its variants are judged.
    for v=(variants and 1 or 0),(variants and math.min(#variants,VARIANTS) or 0) do
        local info=D.Info(c.id,c.row,variants and variants[v] or nil,c.profLevel)
        -- Never Equip and blocked items have no slots, so they never rank (E.Slots).
        if E.Slots(info,w.weights,w.atLevel) then
            local delta,target=E.Verdict(info,w.set,w.atLevel,true)
            local score,known=E.Score(info,slot)
            local e={id=c.id,info=info,gain=InRow(key,target) and delta or nil,target=target,score=Num(score),known=known==true,
                later=(info.planLevel or 0)>w.level,row=c.row,extra=c.extra}
            if v==0 and not variants then best=e
            elseif not best or Better(e,best) then
                if best then others=others or {};others[#others+1]=best end
                best=e
            else others=others or {};others[#others+1]=e end
        end
    end
    if best and others then table.sort(others,Better);best.variants=others end
    return best
end
local function RankAmmo(w)
    local row={key='ammo',list={}}
    if not w.ammoType then row.state,row.noRanged='empty',true;return row end
    local wornLink,wornID=E.WornAmmo()
    local worn=S.Text(wornLink) and ns.Items.Read(wornLink) or nil
    if worn and (worn.missing or worn.classID~=6) then worn=nil end
    row.worn,row.wornDPS=worn,worn and E.AmmoDPS(worn) or 0
    local ignore=ns.Char().ignore
    for _,c in ipairs(w.buckets.ammo or {}) do
        if c.id~=wornID and not ignore[c.id] then
            local info=c.info or D.Info(c.id,c.row,nil,c.profLevel)
            local dps=E.AmmoDPS(info)
            local gain=dps-row.wornDPS
            row.list[#row.list+1]={id=c.id,info=info,dps=dps,score=dps,gain=gain>0.0001 and gain or nil,target=0,known=true,
                later=(info.planLevel or 0)>w.level,row=c.row,sources=c.sources,live=c.info~=nil or nil,extra=c.extra}
        end
    end
    table.sort(row.list,Better)
    local first=row.list[1]
    if first and first.gain then row.best={entry=first,gain=first.gain,target=0} end
    return row
end
local function RankKey(w,key)
    local row
    if key=='ammo' then row=RankAmmo(w)
    else
        row={key=key,list={}}
        -- The worn item takes its place by its own score (E.Equipped), not as a candidate.
        local worn={}
        if key=='quiver' then
            for _,slot in ipairs(E.AmmoBagSlots()) do local entry=w.set[slot];if entry and entry.info then worn[entry.info.id]=true;row.worn=row.worn or entry end end
        else
            for _,slot in ipairs(PAIRS[key] or {key}) do local entry=w.set[slot];if entry and entry.info then worn[entry.info.id]=true;row.worn=row.worn or entry end end
        end
        for _,c in ipairs(w.buckets[key] or {}) do
            if not worn[c.id] then local e=Judge(w,key,c);if e then row.list[#row.list+1]=e end end
        end
        table.sort(row.list,Better)
        local first=row.list[1]
        if first and first.gain then row.best={entry=first,gain=first.gain,target=first.target} end
        -- Rings and trinkets as a pair (GN1Q-14): the next item is judged with the best one placed, so it
        -- is distinct and unique-legal, and takes the other slot.
        local pair=PAIRS[key]
        if pair and row.best then
            local placed=Copy(w.set)
            placed[first.target]={info=first.info,link=first.info.link}
            local second
            for i=2,#row.list do
                local e=row.list[i]
                if e.id~=first.id then
                    local d,t=E.Verdict(e.info,placed,w.atLevel,true)
                    if d and t~=first.target and InRow(key,t) and (not second or d>second.gain) then second={entry=e,gain=d,target=t} end
                end
            end
            row.second=second
            row.assigned={[first.target]=row.best}
            if second then row.assigned[second.target]=second end
        end
    end
    if not row.state then
        if row.best then row.state='upgrade'
        elseif #row.list>0 then row.state='best'
        elseif (w.seen[key] or 0)>0 then row.state='hidden'
        else row.state='empty' end
    end
    w.results.rows[key]=row
end
-- The Dungeons view (Amendment B B5.2): the in-range instances and the next one, each with its best upgrade per
-- slot (by gain) and the boss that drops it. Built once per pass from the ranked rows.
local function BuildDungeons(w)
    local ctx=w.dungeonCtx
    local out={}
    if not (ctx and ctx.inRange) then return out end
    local best={}
    for _,key in ipairs(w.order) do
        local row=w.results.rows[key]
        for _,e in ipairs(row and row.list or {}) do
            if e.gain then
                for _,s in ipairs(e.sources or {}) do
                    if s.ci then
                        local b=best[s.ci]
                        if not b then b={};best[s.ci]=b end
                        local cur=b[key]
                        if not cur or e.gain>cur.gain then b[key]={key=key,entry=e,gain=e.gain,target=e.target,source=s} end
                    end
                end
            end
        end
    end
    for _,ci in ipairs(ctx.inRange) do
        local list={}
        for _,pick in pairs(best[ci] or {}) do list[#list+1]=pick end
        table.sort(list,function(a,b) if a.gain~=b.gain then return a.gain>b.gain end;return tostring(a.key)<tostring(b.key) end)
        local lo,hi,derived=C.Range(ci)
        local c=C.Content(ci)
        out[#out+1]={ci=ci,name=c and c.name,min=lo,max=hi,derived=derived,raid=c and c.raid,upgrades=list}
    end
    if ctx.nextCi then
        local lo,hi=C.Range(ctx.nextCi)
        local c=C.Content(ctx.nextCi)
        out[#out+1]={ci=ctx.nextCi,name=c and c.name,min=lo,max=hi,next=true,upgrades={}}
    end
    return out
end
-- The frame budget (scope 5.2 step 5, Amendment B B7): 2 ms a frame where the client clock reads.
local function Clock() local t=S.Read(debugprofilestop);return S.Number(t) and t or nil end
-- The 2 ms frame budget, measured from t0 (RP-04, F4.RR-18: one function for every Step, no closure per frame).
local function Spent(t0) local t=t0 and Clock();return t and t-t0>=2 or false end
local rerank,lastPass=false,-10
function P.StartPass(reason)
    if not shown then return end
    work={stage='index',reason=reason,paused=InCombat()}
    rerank,lastPass=false,S.Time()
    Notify('work')
end
function P.HasWork() return work~=nil end
-- budget: rows to admit, or about 40 per ranked row. The panel's driver gives each frame a budget.
function P.Step(budget)
    local w=work
    if not w then return false end
    if w.paused or InCombat() then w.paused=true;return true end
    budget=S.Number(budget) and budget>0 and budget or 400
    local t0=Clock()
    if w.stage=='index' then
        -- Load AtlasLoot Tables (C2, R-C1): the walk waits for a spaced module load, so the index is built once.
        if C.Loading() then return true end
        -- The AtlasLoot walk (GN1BR-4: the first open in a session), a few contents a frame.
        while C.Active() and C.IndexStep(2) do if Spent(t0) or budget<=0 then return true end;budget=budget-50 end
        -- Phase 4 (P4-3): the recorded ids by level band, once a session, 400 items a step.
        while R.IndexStep(400) do if Spent(t0) or budget<=0 then return true end;budget=budget-50 end
        w.stage='queue'
    end
    if w.stage=='queue' then
        -- The read queue's instant facts, 50 ids a step under the same budget (RP-B9-02); cached on the index, so a
        -- later pass in the same window does no instant read here.
        if C.Active() then
            local gctx=GatherContext(w)
            while C.QueueStep(gctx,50) do if Spent(t0) or budget<=0 then return true end;budget=budget-50 end
        end
        -- The QuestieDB index and window (C3): 200 instant reads, or 20 resolved items, a step under the same budget.
        if C.QuestieState()=='ok' then
            local gctx=GatherContext(w)
            while C.QuestieStep(gctx,200) do if Spent(t0) or budget<=0 then return true end;budget=budget-50 end
        end
        w.stage='prepare'
    end
    if w.stage=='prepare' then
        if not Prepare(w) then work=nil;Notify('results');return false end
        w.stage='scan'
    end
    if w.stage=='scan' then
        local ids,rows=w.ids,w.index and w.index.rows
        while budget>0 and w.pos<=#ids do
            local id=ids[w.pos]
            w.pos=w.pos+1
            Consider(w,id,rows[id])
            budget=budget-1
        end
        while budget>0 and w.pos>#ids and w.cpos<=#w.cands do
            local cand=w.cands[w.cpos]
            w.cpos=w.cpos+1
            ConsiderLive(w,cand)
            budget=budget-8
            if Spent(t0) then break end
        end
        if w.pos>#ids and w.cpos>#w.cands then w.stage,w.k='rank',1 end
    end
    while w.stage=='rank' and budget>0 do
        local key=w.order[w.k]
        if key==nil then w.stage='done';break end
        RankKey(w,key)
        w.k=w.k+1
        budget=budget-LIMIT
        -- The 2 ms frame budget, as in every other stage (RF-GEAR-02): one row may judge up to LIMIT items.
        if Spent(t0) then return true end
    end
    if w.stage~='done' then return true end
    w.results.dungeons=BuildDungeons(w)
    w.results.pending=w.pending
    results=w.results
    work=nil
    Notify('results')
    if w.again then P.StartPass(w.reason) end
    return false
end
-- Tests and a first paint: run the pass to the end (bounded).
function P.Run()
    for _=1,10000 do if not P.Step(100000) then return true end end
    return false
end
function P.Results() return results end

-- Owned items (Hide Items I Own): worn, or in the bags. Applied when a row is read, so a bag change
-- re-filters the cached lists without re-ranking (GN1R-13).
function P.Owned(id)
    local set=results and results.set
    if set then for _,entry in pairs(set) do if entry.info and entry.info.id==id then return true end end end
    -- Amendment B B5.2: the bank counts too (C_Item.GetItemCount includeBank, ItemDocumentation.lua:451).
    local n=S.Read(C_Item and C_Item.GetItemCount,id,true)
    return S.Number(n) and n>0 or false
end
local function Shown(e) return not (results and P.Filters().hideOwned and P.Owned(e.id)) end
P.Shown=Shown

-- Mark Acquired (Amendment D D5.2): FHKGearCharDB.plannerAcquired = {[itemID] = n}, n a saved counter (GN1DR-14: the
-- session clock would order wrongly across restarts), at most 200 ids, the lowest n dropped first. Checked once per
-- table; a bad entry is dropped with S.Note. An acquired id leaves the upgrade answers (Pick, Upgrades, the Dungeons
-- picks) and stays in the slot picker and the Plan. Nothing else in Gear reads it (GN1D-8).
local ACQUIRED_MAX=200
local acqChecked,acqGen=nil,0
local function Acquired()
    local c=ns.Char()
    local t=c.plannerAcquired
    if not S.Table(t) then t={};c.plannerAcquired=t end
    if acqChecked~=t then
        acqChecked=t
        local bad
        for k,v in pairs(t) do
            if not (S.Number(k) and k>0 and k==math.floor(k) and S.Number(v)) then bad=bad or {};bad[#bad+1]=k end
        end
        if bad then for i=1,#bad do t[bad[i]]=nil end;S.Note('planner acquired','Invalid acquired item dropped') end
    end
    return t
end
function P.IsAcquired(id) return S.Number(id) and Acquired()[id]~=nil or false end
function P.AcquiredGen() return acqGen end
function P.SetAcquired(id,on)
    if not (S.Number(id) and id>0 and id==math.floor(id)) then return false end
    local t=Acquired()
    if on then
        local top,n,low,lowID=0,0,nil,nil
        for k,v in pairs(t) do n=n+1;if v>top then top=v end;if k~=id and (not low or v<low) then low,lowID=v,k end end
        if t[id]==nil and n>=ACQUIRED_MAX and lowID then t[lowID]=nil end
        t[id]=top+1
    else t[id]=nil end
    acqGen=acqGen+1
    Notify('acquired')
    return true
end
-- An upgrade answer: shown under Hide Items I Own and not marked acquired.
local function Answer(e) return Shown(e) and not P.IsAcquired(e.id) end
P.Answer=Answer
-- The row's pick for a slot: the best entry, or for rings and trinkets the one the pair ranking assigns.
-- Returns nil, 'hidden' when an upgrade exists but every one is marked acquired (state H, GN1DR-17).
function P.Pick(key,slot)
    local row=results and results.rows[key]
    if not row then return nil end
    local pick=row.assigned and slot and row.assigned[slot] or row.best
    if pick and Answer(pick.entry) then return pick end
    if not row.assigned and (P.Filters().hideOwned or pick and P.IsAcquired(pick.entry.id)) then
        for _,e in ipairs(row.list) do if e.gain and Answer(e) then return {entry=e,gain=e.gain,target=e.target} end end
    end
    if pick and Shown(pick.entry) and P.IsAcquired(pick.entry.id) then return nil,'hidden' end
    return nil
end
-- The slot view's list (5.3.6 sorting): Upgrade (the ranking) or Level (required level, then gain).
local function ByLevel(a,b)
    local la,lb=a.info.planLevel or 0,b.info.planLevel or 0
    if la~=lb then return la<lb end
    return Better(a,b)
end
function P.List(key)
    local row=results and results.rows[key]
    local out={}
    if not row then return out end
    for _,e in ipairs(row.list) do if Shown(e) then out[#out+1]=e end end
    if P.Filters().sort=='level' then table.sort(out,ByLevel) end
    return out
end
-- The Upgrades view (Amendment C C5.4): every ranked candidate that beats what you wear, grouped by slot. Groups
-- order by their best percent (the number the rows show; "+" for an empty slot first), each group's items as the
-- slot view sorts them (Upgrade or Level). Built from the ranked rows on a paint: no pass of its own.
local function PercentValue(row,e)
    local p=P.Percent(row,{entry=e,gain=e.gain,target=e.target})
    if p=='+' then return 1000 end
    return S.Number(p) and p or 0
end
function P.Upgrades()
    local out={}
    if not (results and results.order) then return out end
    for _,key in ipairs(results.order) do
        local row=results.rows[key]
        if row then
            local list,best,top={},nil,nil
            for _,e in ipairs(P.List(key)) do
                if e.gain and not P.IsAcquired(e.id) then
                    list[#list+1]=e
                    local v=PercentValue(row,e)
                    if not best or v>best then best,top=v,e end
                end
            end
            if #list>0 then out[#out+1]={key=key,row=row,list=list,best=best,top=top} end
        end
    end
    table.sort(out,function(a,b) if a.best~=b.best then return a.best>b.best end;return tostring(a.key)<tostring(b.key) end)
    return out
end
-- The percent (scope 5.3.3, GN1R-14): 100 x gain / the worn score for that case. Returns the number, or
-- '+' (an empty slot or a worn score at epsilon), '-' (no score) or nil (not an upgrade).
local function WornScore(row,pick)
    local set=results.set
    if row.key=='ammo' then return row.wornDPS end
    local target=pick.target
    local worn=target and set[target]
    if row.key=='quiver' then
        local i=worn and worn.info
        if not i then return nil end
        return E.BagCapacity(i)+(i.quiverHaste or 0)*((results.weights or {}).HastePercent or 1)
    end
    if target==16 and pick.entry.info.equipLoc=='INVTYPE_2HWEAPON' then
        local main,off=set[16],set[17]
        local sum=(main and main.info and Num(main.score) or 0)+(off and off.info and Num(off.score) or 0)
        return (main and main.info or off and off.info) and sum or nil
    end
    if not (worn and worn.info) then return nil end
    return Num(worn.score)
end
function P.Percent(row,pick)
    if not (row and pick and pick.gain) then return nil end
    if row.key~='ammo' and not pick.entry.score then return '-' end
    local worn=WornScore(row,pick)
    if not worn or worn<=EPS then return '+' end
    return math.min(999,100*pick.gain/worn)
end
-- The slot picker's reference (Amendment D D5.1 "Delta"): the score a non-upgrade is measured against. The worn
-- item in that slot; for rings and trinkets the pair's weaker worn item (the one Verdict would replace); a
-- two-hander in Main Hand against main plus off hand; ammo the worn ammo's DPS; a quiver its setup value. An empty
-- slot counts 0. Nil without results.
function P.WornRef(key,e)
    if not results then return nil end
    local set,row=results.set,results.rows[key]
    if key=='ammo' then return row and row.wornDPS or 0 end
    if key=='quiver' then
        local worn=row and row.worn
        local i=worn and worn.info
        if not i then return 0 end
        return E.BagCapacity(i)+(i.quiverHaste or 0)*((results.weights or {}).HastePercent or 1)
    end
    local function Score(slot) local w=set[slot];return w and w.info and Num(w.score) or 0 end
    local pair=PAIRS[key]
    if pair then return math.min(Score(pair[1]),Score(pair[2])) end
    if key==16 and e and e.info and e.info.equipLoc=='INVTYPE_2HWEAPON' then return Score(16)+Score(17) end
    return Score(key)
end

-- The Plan and Auto-fill (Amendment D D5.3; features.json gear/planner/plan-autofill). FHKGearCharDB.plannerPlan =
-- {v = 1, slots = {[key] = {id, link, bonus, manual}}, fill = {main, off, ranged, replace}}: ids, links of items you
-- own and a suffix's bonusListID only (GN1D-12, GN1DR-7); no source text is saved. Checked once per table; a bad
-- field is dropped with S.Note. The plan never equips, picks up or uses an item.
local PLAN_KEYS={1,2,3,15,5,9,10,6,7,8,11,12,13,14,16,17,18}
local HUNTER_PLAN_KEYS={'ammo','quiver'}
P.PLAN_KEYS,P.HUNTER_PLAN_KEYS=PLAN_KEYS,HUNTER_PLAN_KEYS
local PLAN_KEY={ammo=true,quiver=true}
for _,k in ipairs(PLAN_KEYS) do PLAN_KEY[k]=true end
function P.RowKey(key) return (key==11 or key==12) and 'finger' or (key==13 or key==14) and 'trinket' or key end
local function Whole(v) return S.Number(v) and v>0 and v==math.floor(v) and v<1e9 end
local function PlainLink(link,id) return S.Text(link) and #link<=512 and tonumber(link:match('item:(%d+)') or '')==id end
local function Choice(v) return v=='any' or v=='none' or v=='holdable' or S.Text(v) and v:match('^%d+:%d+$')~=nil end
local planChecked
function P.Plan()
    local c=ns.Char()
    local p=c.plannerPlan
    if not S.Table(p) then p={};c.plannerPlan=p end
    if planChecked==p then return p end
    planChecked=p
    local bad=false
    if p.v~=1 then if p.v~=nil then bad=true end;p.v=1 end
    if not S.Table(p.slots) then if p.slots~=nil then bad=true end;p.slots={} end
    if not S.Table(p.fill) then if p.fill~=nil then bad=true end;p.fill={replace=false} end
    local drop
    for k,s in pairs(p.slots) do
        if not (PLAN_KEY[k] and S.Table(s) and Whole(s.id)) then drop=drop or {};drop[#drop+1]=k
        else
            if s.link~=nil and not PlainLink(s.link,s.id) then s.link=nil;bad=true end
            if s.bonus~=nil and not Whole(s.bonus) then s.bonus=nil;bad=true end
            if s.manual~=nil and s.manual~=true then s.manual=nil;bad=true end
        end
    end
    for i=1,#(drop or {}) do p.slots[drop[i]]=nil;bad=true end
    for _,k in ipairs({'main','off','ranged'}) do if p.fill[k]~=nil and not Choice(p.fill[k]) then p.fill[k]=nil;bad=true end end
    if type(p.fill.replace)~='boolean' then if p.fill.replace~=nil then bad=true end;p.fill.replace=false end
    if bad then S.Note('planner plan','Invalid plan entry dropped') end
    return p
end
local function Owns(e) return P.Owned(e.id) or OwnedSource(e.sources) end
-- One plan entry from a ranked entry (a suffix sub-row keeps its variant) or a worn record.
local function PlanEntry(e,manual)
    local info=e.info
    local link=info and info.link
    return {id=e.id or info.id,link=(Owns(e) and PlainLink(link,e.id or info.id)) and link or nil,bonus=info and Whole(info.bonusListID) and info.bonusListID or nil,manual=manual or nil}
end
function P.SetPlan(key,e)
    if not PLAN_KEY[key] then return false end
    local p=P.Plan()
    p.slots[key]=e and PlanEntry(e,true) or nil
    Notify('plan')
    return true
end
function P.ClearPlan() P.Plan().slots={};Notify('plan') end
-- The hand choosers (D5.3): 'any', 'none', 'holdable' or 'class:subclass'.
local function Fits(choice,info)
    if not choice or choice=='any' then return true end
    if choice=='none' or not info then return false end
    if choice=='holdable' then return info.equipLoc=='INVTYPE_HOLDABLE' end
    return D.TypeKey(info.classID,info.subclassID)==choice
end
P.Fits=Fits
local AMMO_FOR={[2]=2,[18]=2,[3]=3} -- bows and crossbows take arrows, guns bullets (Data/Hunter.lua ammoFor)
local function AmmoFor(info) local m=ns.HunterData and ns.HunterData.ammoFor or AMMO_FOR;return info and info.classID==2 and m[info.subclassID] or nil end
-- Can Fill run now: only from finished rankings (no pass, no pending read).
function P.CanFill() return results~=nil and results.state=='ready' and work==nil and (results.pending or 0)==0 end
-- Fill (D5.3, GN1DR-2, GN1DR-3, GN1DR-22): per slot in overview order, the first entry of the row's ranked list
-- (row.list, the Better order; never P.List, so the Level chip does not matter) that is an upgrade (e.gain), passes
-- Hide Items I Own and the slot's hand chooser; acquired items count. With no upgrade the slot plans the worn item.
-- Rings and trinkets take the pair ranking's assignment, else the worn items. A two-hander planned in Main Hand
-- clears an automatic Off Hand pick. Ammo follows the planned Ranged's ammo type. A manual pick stays unless Replace
-- My Picks; a slot with nothing to plan keeps what it had.
function P.Fill()
    if not P.CanFill() then return false end
    local p=P.Plan()
    local fill,set=p.fill,results.set
    local keys={}
    for _,k in ipairs(PLAN_KEYS) do keys[#keys+1]=k end
    if results.rows.ammo or results.rows.quiver then for _,k in ipairs(HUNTER_PLAN_KEYS) do keys[#keys+1]=k end end
    local planned={}
    local function Worn(key)
        if key=='ammo' or key=='quiver' then
            local row=results.rows[key]
            local w=row and row.worn
            local info=w and (w.info or w)
            return info and info.id and {id=info.id,info=info,sources={{kind='owned'}}} or nil
        end
        local w=set[key]
        return w and w.info and {id=w.info.id,info=w.info,sources={{kind='owned'}}} or nil
    end
    local choice={[16]=fill.main,[17]=fill.off,[18]=fill.ranged}
    local twoHand=false
    for _,key in ipairs(keys) do
        local cur=p.slots[key]
        local keep=cur and cur.manual and not fill.replace
        local rowKey=P.RowKey(key)
        local row=results.rows[rowKey]
        local pick
        if not keep then
            if PAIRS[rowKey] then
                local a=row and row.assigned and row.assigned[key]
                pick=a and Shown(a.entry) and a.entry or nil
            elseif key==17 and twoHand or choice[key]=='none' then pick=false
            elseif key=='ammo' then
                local want=planned[18] and AmmoFor(planned[18].info)
                local have=set[18] and AmmoFor(set[18].info)
                if want and want~=have then pick=false end
            end
            if pick==nil and row and not PAIRS[rowKey] then
                for _,e in ipairs(row.list) do if e.gain and Shown(e) and Fits(choice[key],e.info) then pick=e;break end end
            end
            if pick==nil then local w=Worn(key);if w and Fits(choice[key],w.info) then pick=w end end
            if pick then p.slots[key]=PlanEntry(pick,nil)
            elseif pick==false and not (cur and cur.manual) then p.slots[key]=nil end
        end
        local s=p.slots[key]
        if s then
            local e=pick or nil
            if not e and row then for _,x in ipairs(row.list) do if x.id==s.id then e=x;break end end end
            if not e and set[key] and set[key].info and set[key].info.id==s.id then e={info=set[key].info} end
            planned[key]=e
            if key==16 and e and e.info and e.info.equipLoc=='INVTYPE_2HWEAPON' then twoHand=true end
        end
    end
    Notify('plan')
    return true
end
-- A planned item for the Plan view: its ranked entry (the variant it names), else a live read through the planner's
-- store (requested, never guessed). Returns entry, or nil and 'pending'.
-- The ranked entry a plan item names (the variant it names), or nil.
local function RankedPlanned(row,s)
    for _,e in ipairs(row and row.list or {}) do
        if e.id==s.id then
            if not s.bonus or e.info.bonusListID==s.bonus then return e end
            for _,v in ipairs(e.variants or {}) do if v.info.bonusListID==s.bonus then return v end end
        end
    end
end
function P.PlannedEntry(key,s)
    if not (results and S.Table(s)) then return nil end
    local row=results.rows[P.RowKey(key)]
    local ranked=RankedPlanned(row,s)
    if ranked then return ranked end
    local w=results.set[key]
    if w and w.info and w.info.id==s.id then return {id=s.id,info=w.info,score=Num(w.score),worn=true,live=true,sources={{kind='owned',line='Equipped'}}} end
    if key=='ammo' or key=='quiver' then
        local wr=row and row.worn
        local wi=wr and (wr.info or wr)
        if wi and wi.id==s.id then return {id=s.id,info=wi,worn=true,live=true,score=key=='ammo' and row.wornDPS or nil,sources={{kind='owned',line='Equipped'}}} end
    end
    if not shown then return nil,'pending' end
    local info
    if s.bonus and D.Has(s.id) then
        local drow=D.Index().rows[s.id]
        for _,v in ipairs(D.Variants(s.id,drow) or {}) do if v.id==s.bonus then info=D.Info(s.id,drow,v) end end
    end
    if not info then
        local read=ns.Items.Read(s.link or ('item:' .. s.id),nil,nil,store)
        if not read then return nil end
        if read.missing then P.Request(s.id);return nil,'pending' end
        info=read
    end
    local score,known
    if key=='ammo' then score,known=E.AmmoDPS(info),true else score,known=E.Score(info,key=='quiver' and 20 or key) end
    -- Usable here: Gear lets you use it now and it fits this plan slot (D8: otherwise kept, muted, with the reason).
    local fits=false
    if key=='ammo' then fits=info.classID==6 and info.usable==true
    else
        local slots=E.Slots(info,results.weights)
        if key=='quiver' then fits=slots~=nil else for _,sl in ipairs(slots or {}) do if sl==key then fits=true end end end
    end
    if not fits and not S.Text(info.reason) then info.reason='Not for this slot' end
    return {id=s.id,info=info,score=Num(score),known=known==true,planned=true,live=true,usable=fits,sources=C.SourcesById(s.id,P.Filters().otherFaction)}
end
-- The answer for one character slot, for the paper-doll glyphs (Amendment E E1): from the last ranking only, no pass and no
-- read. The slot's next upgrade is its Plan item (D3) when one is set, you do not wear it and it is a ranked upgrade, else the
-- row's pick (P.Pick, as the overview rows). An acquired pick reads as already best (GN1DR-17). Returns nil (no ranking yet,
-- rows still loading, or nothing ranked or shown for the slot) or {state='upgrade'|'later'|'best', key, entry, pick}; entry and
-- pick are set for an upgrade and a later level.
function P.SlotAnswer(slot)
    local res=results
    if not (res and res.state=='ready' and (res.pending or 0)==0) then return nil end
    local key=P.RowKey(slot)
    local row=res.rows[key]
    if not row or row.state~='upgrade' and row.state~='best' then return nil end
    local s=P.Plan().slots[slot]
    if S.Table(s) then
        local worn
        if key=='ammo' or key=='quiver' then local wr=row.worn;local wi=wr and (wr.info or wr);worn=wi and wi.id
        else local w=res.set[slot];worn=w and w.info and w.info.id end
        local e=worn~=s.id and RankedPlanned(row,s) or nil
        if e and e.gain then
            if P.IsAcquired(e.id) then return {state='best',key=key} end
            return {state=e.later and 'later' or 'upgrade',key=key,entry=e,pick={entry=e,gain=e.gain,target=e.target}}
        end
    end
    local pick=P.Pick(key,(key=='finger' or key=='trinket') and slot or nil)
    if pick then return {state=pick.entry.later and 'later' or 'upgrade',key=key,entry=pick.entry,pick=pick} end
    return {state='best',key=key}
end
-- The drawer's type list (GN1Q-6): the boxes of the admitted rows, armour then weapons by subclass;
-- a family learned at 40 is labelled "(at 40)".
function P.TypeList()
    local out={}
    if not results or not results.types then return out end
    for key in pairs(results.types) do
        local class,sub=key:match('^(%d+):(%d+)$')
        local label=D.TypeLabel(key)
        if results.prof[key]=='at40' then label=label .. ' (at 40)' end
        out[#out+1]={key=key,label=label,class=tonumber(class),sub=tonumber(sub)}
    end
    table.sort(out,function(a,b) if a.class~=b.class then return a.class>b.class end;return a.sub<b.sub end)
    return out
end

-- Live confirm (scope 5.2 step 7, GN1B-4): the shown rows only, read through the planner's own store; an
-- uncached item is requested at most 10 a second with at most 20 in flight, out of combat, while shown.
local queue,queued,inFlight,flying,sends={},{},{},0,{}
local candPending={} -- provider candidates waiting for the server; an arrival asks for one more pass
local itemsClaimed=false
local OnItem
local function ClaimItems()
    local want=shown and (#queue>0 or flying>0)
    if want==itemsClaimed then return end
    itemsClaimed=want
    ns.WantFor('plannerItems','GET_ITEM_INFO_RECEIVED',want)
    ns.WantFor('plannerItems','ITEM_DATA_LOAD_RESULT',want)
    ns.Listen('plannerItems','GET_ITEM_INFO_RECEIVED',want and OnItem or nil)
    ns.Listen('plannerItems','ITEM_DATA_LOAD_RESULT',want and OnItem or nil)
end
function P.Pending() return #queue>0 or flying>0 end
function P.Request(id,candidate)
    if not shown or not S.Number(id) then return end
    if candidate then candPending[id]=true end
    if queued[id] or inFlight[id] then return end
    queued[id]=true
    queue[#queue+1]=id
    ClaimItems()
end
function P.Pump()
    if not shown or InCombat() then return end
    local now=S.Time()
    for id,t in pairs(inFlight) do if now-t>15 then inFlight[id]=nil;flying=flying-1 end end
    local recent=0
    for i=1,#sends do if now-sends[i]<1 then recent=recent+1 end end
    while #queue>0 and flying<20 and recent<10 do
        local id=table.remove(queue,1)
        queued[id]=nil
        inFlight[id]=now;flying=flying+1
        S.Read(C_Item and C_Item.RequestLoadItemDataByID,id)
        table.insert(sends,1,now);sends[11]=nil
        recent=recent+1
    end
    ClaimItems()
    -- Provider candidates arrived: rank again, at most once a second (the rows were pending, never guessed).
    if rerank and not work and S.Time()-lastPass>=1 then P.StartPass('items') end
end
function P.Rerank() return rerank end
local function Refresh(e,key)
    local live=ns.Items.Read(e.info.link,nil,nil,store)
    if not live or live.missing then return false end
    live.planLevel=e.info.planLevel
    e.info,e.live=live,true
    local slot=ScoreSlot(key)
    if key=='ammo' then e.dps=E.AmmoDPS(live);e.score=e.dps
    else
        local delta,target=E.Verdict(live,results.set,results.lookahead>0 and results.window or nil,true)
        local score,known=E.Score(live,slot)
        e.gain=InRow(key,target) and delta or nil;e.target=target;e.score=Num(score);e.known=known==true
    end
    return true
end
-- entries: {key, entry} pairs of the shown rows (at most 34).
function P.Confirm(entries)
    if not (shown and results and S.Table(entries)) then return end
    local changed=false
    for i=1,math.min(#entries,34) do
        local pair=entries[i]
        local e=pair and pair.entry
        if e and not e.live then
            if S.Read(C_Item and C_Item.IsItemDataCachedByID,e.id)==true then
                if Refresh(e,pair.key) then changed=true end
            else P.Request(e.id) end
        end
    end
    if changed then Notify('rows') end
end
OnItem=function(_,id)
    if not S.Number(id) or not (inFlight[id] or queued[id]) then return end
    if inFlight[id] then inFlight[id]=nil;flying=flying-1 end
    if queued[id] then
        queued[id]=nil
        for i=#queue,1,-1 do if queue[i]==id then table.remove(queue,i) end end
    end
    if candPending[id] then candPending[id]=nil;rerank=true end
    ClaimItems()
    Notify(id)
end
local function DropRequests()
    queue,queued,inFlight,flying,sends,candPending={},{},{},0,{},{}
    rerank=false
    ClaimItems()
end

-- Combat and bags (owner 'planner', after listeners): yield, resume, re-filter.
-- GN1DR-11: combat starting also clears the picker's search focus (the panel's 'combat' signal).
local function OnCombat() if work then work.paused=true end;Notify('combat') end
local OnBags
local bagsAfterCombat=false
local function OnCombatEnd()
    if work then work.paused=false end;Notify('work')
    if bagsAfterCombat then OnBags() end
end
-- Bags and the quest log feed candidates (Amendment B B7): a pass re-gathers only when their item or quest ids
-- changed (GN1BR-9), so an Auto Shot or an objective update costs one signature read.
local bagSig,questSig
local function Regather(reason) if work then work.again=true else P.StartPass(reason) end end
-- RP-05 (F4.RR-18): in combat (a hunter's Auto Shot changes the quiver stack) the bags are not read; one read when
-- combat ends.
function OnBags()
    if InCombat() then bagsAfterCombat=true;return end
    bagsAfterCombat=false
    if results then Notify('owned') end
    local sig=C.BagSignature()
    if sig~=bagSig then bagSig=sig;Regather('bags') end
end
local function OnQuests()
    local sig=C.QuestSignature()
    if sig~=questSig then questSig=sig;Regather('quests') end
end
-- Caches settled (scope 5.2.1): level, skills, spells, spec and open change what this character can use, so
-- the pass reads proficiency again; every reason ranks again.
local function OnSettled(reason) if shown then P.StartPass(reason) end end
-- New Auction House prices the player browsed (C4): one more pass.
C.onAuction=function() if shown then Regather('auction') end end

-- The Dungeon Reminder (GEAR-NEW-1E3, F6.GN1.E3; features.json gear/planner/dungeon-reminder). On entering a dungeon or raid, up to
-- 3 of Gear's pop-up cards name the planned or best upgrades that drop there and the boss. It reads the last ranking only: it never
-- starts a pass, an AtlasLoot walk or an item read, so with no ranking this session (the planner never opened) nothing shows.
-- Events (owner 'plannerReminder') are claimed only while Best in Slot Planner, AtlasLoot Sources and Dungeon Reminder are on; a
-- zone change in combat waits for PLAYER_REGEN_ENABLED. Once per instance id (else name) per session.
local reminded,reminderOn,reminderWait={},false,false
local MAX_REMINDERS=3
local function ReminderWanted()
    local c=ns.Char()
    return c.plannerEnabled==true and c.plannerAtlasLoot==true and c.plannerDungeonReminder==true
end
local function Wears(res,id)
    for _,entry in pairs(res.set or {}) do if entry.info and entry.info.id==id then return true end end
    return false
end
-- The cards' rows: Plan items with a place in this instance first (not worn, not acquired), then the Dungeons picks that are
-- answers (by gain, as BuildDungeons ordered them). Each is {id, link, boss, percent, later, level}.
local function ReminderRows(res,ci)
    local out,seen={},{}
    local f=P.Filters()
    local plan=P.Plan().slots
    local keys={}
    for _,k in ipairs(PLAN_KEYS) do keys[#keys+1]=k end
    for _,k in ipairs(HUNTER_PLAN_KEYS) do keys[#keys+1]=k end
    local content=C.Content(ci)
    for _,k in ipairs(keys) do
        local s=plan[k]
        if S.Table(s) and not seen[s.id] and not P.IsAcquired(s.id) and not Wears(res,s.id) then
            for _,place in ipairs(C.Places(s.id) or {}) do
                local pci,bi,other=C.Unpack(place)
                if pci==ci and (not other or f.otherFaction) then
                    seen[s.id]=true
                    local e=RankedPlanned(res.rows[P.RowKey(k)],s)
                    out[#out+1]={id=s.id,link=e and e.info and e.info.link or s.link or ('item:' .. s.id),boss=content and content.bosses[bi],
                        entry=e,pick=e and e.gain and {entry=e,gain=e.gain,target=e.target} or nil,key=P.RowKey(k)}
                    break
                end
            end
        end
    end
    for _,d in ipairs(res.dungeons or {}) do
        if d.ci==ci then
            for _,pick in ipairs(d.upgrades or {}) do
                local e=pick.entry
                if e and not seen[e.id] and Answer(e) then
                    seen[e.id]=true
                    out[#out+1]={id=e.id,link=e.info and e.info.link or ('item:' .. e.id),boss=pick.source and pick.source.short or content and content.name,
                        entry=e,pick=pick,key=pick.key}
                end
            end
        end
    end
    return out
end
-- The detail line: "<boss>  +N%", or "<boss>  at level L" for a later level; the boss alone when there is no gain to name.
local function ReminderDetail(row,res)
    local boss=S.Text(row.boss) and row.boss or ''
    local e=row.entry
    if e and e.later then return boss .. '  at level ' .. tostring(e.info and (e.info.planLevel or e.info.reqLevel) or '?') end
    local p=row.pick and P.Percent(res.rows[row.key],row.pick)
    if p=='+' then return boss .. '  +' end
    if S.Number(p) then return boss .. ('  +%d%%'):format(math.floor(p+0.5)) end
    return boss
end
-- Shows the reminder for an instance (GetInstanceInfo's instanceID and name; /fdk verify may call it with its own). Returns the
-- number of cards shown. Nothing in combat (the zone handler waits and calls again), nothing without a ranking or a finished
-- AtlasLoot walk, nothing twice for one instance.
function P.Remind(instanceID,name)
    if not ReminderWanted() or InCombat() then return 0 end
    local res=results
    if not (res and res.state=='ready' and C.Index()) then return 0 end
    local key=S.Number(instanceID) and instanceID or S.Text(name) and name or nil
    if key==nil or reminded[key] then return 0 end
    reminded[key]=true
    local ci=C.InstanceContent(instanceID,name)
    if not ci then return 0 end
    local content=C.Content(ci)
    local rows=ReminderRows(res,ci)
    local title='Planned in ' .. (content and S.Text(content.name) and content.name or S.Text(name) and name or 'this dungeon')
    local shownN=0
    for i=1,math.min(#rows,MAX_REMINDERS) do
        local row=rows[i]
        if ns.Notify and ns.Notify.Planned(row.link,title,ReminderDetail(row,res)) then shownN=shownN+1 end
    end
    return shownN
end
local function OnZone()
    if not ReminderWanted() then return end
    if InCombat() then
        if not reminderWait then
            reminderWait=true
            ns.WantFor('plannerReminder','PLAYER_REGEN_ENABLED',true)
            ns.Listen('plannerReminder','PLAYER_REGEN_ENABLED',function()
                reminderWait=false
                ns.WantFor('plannerReminder','PLAYER_REGEN_ENABLED',false);ns.Listen('plannerReminder','PLAYER_REGEN_ENABLED',nil)
                OnZone()
            end)
        end
        return
    end
    local inside=S.Read(IsInInstance)
    if inside~=true then return end
    local name,_,_,_,_,_,_,instanceID=S.Read(GetInstanceInfo)
    P.Remind(instanceID,name)
end
-- Claims follow the three switches (called from P.Reclaim, so on every ns.Refresh): nothing is registered while any is off.
function P.ReminderSync()
    local on=ReminderWanted()
    if not on and not reminderOn then return end
    ns.WantFor('plannerReminder','PLAYER_ENTERING_WORLD',on)
    ns.WantFor('plannerReminder','ZONE_CHANGED_NEW_AREA',on)
    if on==reminderOn then return end
    reminderOn=on
    ns.Listen('plannerReminder','PLAYER_ENTERING_WORLD',on and OnZone or nil)
    ns.Listen('plannerReminder','ZONE_CHANGED_NEW_AREA',on and OnZone or nil)
    if not on and reminderWait then
        reminderWait=false
        ns.WantFor('plannerReminder','PLAYER_REGEN_ENABLED',false);ns.Listen('plannerReminder','PLAYER_REGEN_ENABLED',nil)
    end
end
-- Tests only: forget which instances were reminded.
function P.ReminderReset() reminded={} end

function P.IsOpen() return shown end
-- The core of the panel's Open() (scope 5.2.1 "At Open()"): claim, then rank on Settled('open'). With every
-- Gear feature off nobody kept the caches current while the panel was hidden, so they are dropped first.
function P.Open()
    if shown then return end
    shown=true
    store=store or ns.Items.NewStore(64)
    -- Opening the planner is a player act: Load AtlasLoot Tables may load its modules now (C2, R-C1).
    C.StartLoads()
    -- The candidate store (Amendment B B5.1 step 3): session memory, at most 300 items, dropped on hide.
    cstore=cstore or ns.Items.NewStore(300)
    C.Opened();R.Opened()
    bagSig,questSig=C.BagSignature(),C.QuestSignature()
    ns.Listen('planner','PLAYER_REGEN_DISABLED',OnCombat)
    ns.Listen('planner','PLAYER_REGEN_ENABLED',OnCombatEnd)
    ns.Listen('planner','BAG_UPDATE_DELAYED',OnBags)
    ns.Listen('planner','QUEST_LOG_UPDATE',OnQuests)
    ns.OnCachesSettled('planner',OnSettled)
    Claim(true)
    if not ns.ActiveFeatures() then
        E.InvalidateEquipped()
        ns.Items.InvalidateRequirements(true)
        ns.DropContextCaches(false,'open')
    end
    ns.SettleCaches('open')
end
-- Hidden: no claim, no listener, no pass, no request (zero cost; section 7). The last results stay.
function P.Close()
    if not shown then return end
    shown=false
    work=nil
    bagsAfterCombat=false
    Claim(false)
    DropRequests()
    store,cstore=nil,nil
    C.Closed();R.Closed()
    ns.Listen('planner','PLAYER_REGEN_DISABLED',nil)
    ns.Listen('planner','PLAYER_REGEN_ENABLED',nil)
    ns.Listen('planner','BAG_UPDATE_DELAYED',nil)
    ns.Listen('planner','QUEST_LOG_UPDATE',nil)
    ns.OnCachesSettled('planner',nil)
end
