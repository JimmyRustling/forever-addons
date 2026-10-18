-- Forever Gear Companion: legal complete setups and independent reward comparisons.
-- Adapted slot vocabulary from AutoGear; CC BY-NC-SA 4.0. See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S,E=ns.Safe,ns.Engine
local SLOTS={INVTYPE_HEAD={1},INVTYPE_NECK={2},INVTYPE_SHOULDER={3},INVTYPE_CHEST={5},INVTYPE_ROBE={5},INVTYPE_WAIST={6},
    INVTYPE_LEGS={7},INVTYPE_FEET={8},INVTYPE_WRIST={9},INVTYPE_HAND={10},INVTYPE_FINGER={11,12},INVTYPE_TRINKET={13,14},INVTYPE_CLOAK={15},
    INVTYPE_WEAPON={16,17},INVTYPE_WEAPONMAINHAND={16},INVTYPE_2HWEAPON={16},INVTYPE_WEAPONOFFHAND={17},INVTYPE_SHIELD={17},INVTYPE_HOLDABLE={17},
    INVTYPE_RANGED={18},INVTYPE_THROWN={18},INVTYPE_RANGEDRIGHT={18},INVTYPE_RELIC={18},INVTYPE_BAG={20,21,22,23},INVTYPE_QUIVER={20,21,22,23}}
E.SLOTS=SLOTS
E.EQUIP_SLOTS={1,2,3,5,6,7,8,9,10,11,12,13,14,15,16,17,18,20,21,22,23}
-- Bag slots. Gear numbers them 20-23 (bags 1-4) and 24 (the reagent bag, when the client has one).
-- The client's own inventory IDs differ by build (Forever uses the retail offset, 31-35), so they are
-- asked from C_Container.ContainerIDToInventoryID only where an inventory API is called.
local reagentSlots=rawget(_G,'NUM_REAGENTBAG_SLOTS')
E.HAS_REAGENT_BAG=S.Number(reagentSlots) and reagentSlots>0 or false
if E.HAS_REAGENT_BAG then E.EQUIP_SLOTS[#E.EQUIP_SLOTS+1]=24 end
E.REAGENT_SLOT=24
function E.ContainerFor(slot)
    if slot==24 then
        local index=Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
        return S.Number(index) and index or (NUM_BAG_SLOTS or 4)+1
    end
    return slot-19
end
-- The ammo slot's inventory ID (F1.15b): the one Forever's character sheet gives its ammo button,
-- C_PaperDollInfo.GetInventorySlotInfo("AmmoSlot") (documented; Camelot PaperDollFrame.lua,
-- PaperDollItemSlotButton_OnLoad, then self:SetID), else INVSLOT_AMMO = 0 (Blizzard_FrameXMLBase/Constants.lua).
-- Gear's own key for the slot stays 0.
function E.AmmoInventory()
    local id=S.Read(C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo,'AmmoSlot')
    return S.Number(id) and id>=0 and id or 0
end
function E.Inventory(slot)
    if slot==0 then return E.AmmoInventory() end
    if not S.Number(slot) or slot<20 then return slot end
    local id=S.Read(C_Container and C_Container.ContainerIDToInventoryID,E.ContainerFor(slot))
    return S.Number(id) and id or slot
end
function E.FromInventory(id)
    if not S.Number(id) then return id end
    if id==E.AmmoInventory() then return 0 end
    for _,slot in ipairs({20,21,22,23,24}) do if (slot<24 or E.HAS_REAGENT_BAG) and E.Inventory(slot)==id then return slot end end
    return id
end
-- Reagent bags fit only the reagent bag slot, and general bags never go there.
function E.IsReagentBag(info)
    -- Forever's enum field is Reagent (API audit 2026-10-06).
    local sub=Enum and Enum.ItemContainerSubclass and (Enum.ItemContainerSubclass.Reagent or Enum.ItemContainerSubclass.ReagentContainer)
    return info and info.classID==1 and info.subclassID==(S.Number(sub) and sub or 11) or false
end
-- Ammo containers (quivers, ammo pouches: item class 11) are a Hunter's core bag. A worn one keeps its
-- slot: general bags never replace it, and a new quiver only replaces a quiver (or fills a slot when you
-- wear none). Read from the worn bags once per equipment change.
function E.IsAmmoBag(info) return info and (info.classID==11 or info.equipLoc=='INVTYPE_QUIVER') or false end
local ammoSlots
function E.ResetBagRoles() ammoSlots=nil;if E.BagsChanged then E.BagsChanged() end end
function E.AmmoBagSlots()
    if ammoSlots then return ammoSlots end
    local out={}
    for slot=20,23 do
        local link=S.Read(GetInventoryItemLink,'player',E.Inventory(slot))
        local info=S.Text(link) and ns.Items.Read(link) or nil
        if info and not info.missing and E.IsAmmoBag(info) then out[#out+1]=slot end
    end
    ammoSlots=out;return out
end
local GENERAL_BAG_SLOTS={20,21,22,23}
local function BagSlots(info)
    local ammo=E.AmmoBagSlots()
    if E.IsAmmoBag(info) then
        local _,class=S.Read(UnitClass,'player')
        if class~='HUNTER' then return nil end
        return #ammo>0 and ammo or GENERAL_BAG_SLOTS
    end
    if #ammo==0 then return GENERAL_BAG_SLOTS end
    local out={}
    for _,slot in ipairs(GENERAL_BAG_SLOTS) do local held=false;for _,a in ipairs(ammo) do if a==slot then held=true end end;if not held then out[#out+1]=slot end end
    return out
end
-- Ammo (item class 6: arrows 2, bullets 3) for the worn ranged weapon. Nil when it doesn't apply.
-- Forever's character sheet shows its ammo slot only when the client says ammo is used (Camelot
-- PaperDollFrame.lua: C_PaperDollInfo.AmmoNeeded, UnitUsesAmmo): a plain false from either means no ammo.
local function AmmoType()
    local _,class=S.Read(UnitClass,'player')
    if class~='HUNTER' then return nil end
    local needed=S.Read(C_PaperDollInfo and C_PaperDollInfo.AmmoNeeded)
    local uses=S.Read(UnitUsesAmmo,'player')
    if S.Plain(needed) and needed==false or S.Plain(uses) and uses==false then return nil end
    local link=S.Read(GetInventoryItemLink,'player',18)
    local ranged=S.Text(link) and ns.Items.Read(link) or nil
    return ranged and not ranged.missing and ns.HunterData and ns.HunterData.ammoFor[ranged.subclassID] or nil
end
local function AmmoDPS(info) return S.Number(info.stats.DPS) and info.stats.DPS or 0 end
-- Public for the planner's Ammo row (GEAR-NEW-1 phase 2, GN1Q-3): the same functions, behaviour kept.
E.AmmoType,E.AmmoDPS=AmmoType,AmmoDPS
local function AmmoUsable(info) return info.usable and (info.reqLevel or 0)<=ns.Level() and not ns.Char().ignore[info.id] end
-- Enough of it to matter (review GC2): a handful of better arrows runs out mid-fight, and an empty
-- ammo slot stops Auto Shot until combat ends. Unknown counts keep the old behaviour.
local AMMO_MINIMUM=200
local function AmmoCount(id)
    local n=S.Read(C_Item and C_Item.GetItemCount,id)
    return S.Number(n) and n or nil
end
local function AmmoPlenty(info,worn)
    local n=AmmoCount(info.id)
    if not n or n>=AMMO_MINIMUM or not worn then return true end
    local have=AmmoCount(worn.id)
    return have~=nil and n>=have
end
-- The worn ammo as link, item ID and how it was read; nil when the slot reads empty or unknown (F1.15b).
-- In game (2026-10-09) Gear's link read of the ammo slot gave nothing while the sheet showed the stack.
-- Forever's sheet reads its slot with GetInventoryItemID, GetInventoryItemLink, GetInventoryItemTexture and
-- GetInventoryItemCount (Camelot PaperDollFrame.lua, PaperDollItemSlotButton_Update). None of the four is in
-- the generated API docs; that FrameXML is the evidence. Gear tries the ID, then the link, then the slot's
-- icon matched to one ammo item in the bags (the slot references a bag stack), with the count to tell apart
-- items that share an icon. Secret values stay unknown.
local function LinkID(link) local id=S.Text(link) and link:match('item:(%d+)');return id and tonumber(id) or nil end
-- The icon read's answer is kept (readiness F1-B2 PERF RP-2): the bags are walked again only after a bag
-- change (BAG_UPDATE_DELAYED, E.BagsChanged), an equipment change (E.ResetBagRoles), new item data
-- (Items.version), or when the slot's icon or count reads differently. The walk reuses two lists.
local iconKnown,iconTexture,iconCount,iconItems,iconLink,iconID=false
local found,seen={},{}
function E.BagsChanged() iconKnown=false end
local function IconRead(slot,texture)
    local count=S.Read(GetInventoryItemCount,'player',slot)
    if not S.Number(count) then count=nil end
    if iconKnown and iconTexture==texture and iconCount==count and iconItems==ns.Items.version then return iconLink,iconID end
    for k in pairs(seen) do seen[k]=nil end
    for i=#found,1,-1 do found[i]=nil end
    for _,job in ipairs(E.BagItems()) do
        local i=job.info
        if i.classID==6 and S.Number(i.id) and not seen[i.id] and #found<8 then
            seen[i.id]=true
            local icon=S.Read(C_Item and C_Item.GetItemIconByID,i.id)
            if icon~=nil and S.Plain(icon) and icon==texture then found[#found+1]=i end
        end
    end
    local pick,n=nil,#found
    if n==1 then pick=found[1]
    elseif n>1 and count then
        -- Items sharing an icon: the slot's count (the sheet shows the total of that ammo) picks one.
        local hits=0
        for j=1,n do if AmmoCount(found[j].id)==count then hits=hits+1;pick=found[j] end end
        if hits~=1 then pick=nil end
    end
    for i=n,1,-1 do found[i]=nil end
    iconKnown,iconTexture,iconCount,iconItems=true,texture,count,ns.Items.version
    iconLink,iconID=pick and pick.link or nil,pick and pick.id or nil
    return iconLink,iconID
end
function E.WornAmmo()
    local slot=E.AmmoInventory()
    local id,link=S.Read(GetInventoryItemID,'player',slot),S.Read(GetInventoryItemLink,'player',slot)
    local fromLink=LinkID(link)
    if S.Number(id) and id>0 then return fromLink==id and link or 'item:' .. id,id,'id' end
    if fromLink then return link,fromLink,'link' end
    local texture=S.Read(GetInventoryItemTexture,'player',slot)
    if texture==nil or not S.Plain(texture) then return nil end
    local iconL,iconI=IconRead(slot,texture)
    if not iconI then return nil end
    return iconL,iconI,'icon'
end
local function WornAmmo(want,link)
    local info=S.Text(link) and ns.Items.Read(link) or nil
    if info and not info.missing and info.classID==6 and info.subclassID==want then return info end
end
-- The best usable ammo in your bags when it beats the ammo slot (or the slot is empty or holds the wrong
-- type). Higher-tier ammo becomes usable on level-up, when requirements are re-read.
function E.AmmoJob()
    if not ns.Char().autoAmmo then return nil end
    local want=AmmoType();if not want then return nil end
    local worn=WornAmmo(want,(E.WornAmmo()))
    local floor=worn and AmmoDPS(worn) or -1
    local best
    for _,job in ipairs(E.BagItems()) do
        local i=job.info
        if i.classID==6 and i.subclassID==want and not i.missing and AmmoUsable(i) and AmmoDPS(i)>floor+0.0001 and (not best or AmmoDPS(i)>AmmoDPS(best.info)) and AmmoPlenty(i,worn) then
            best={bag=job.bag,slot=job.slot,info=i,target=0,delta=AmmoDPS(i)-math.max(0,floor),reason='Better ammo'}
        end
    end
    return best
end
-- One tooltip line for ammo: better than the slot, worse, the wrong type, or usable later.
function E.AmmoVerdict(info)
    if not info or info.missing or info.classID~=6 then return nil end
    local want=AmmoType();if not want then return nil end
    if info.subclassID~=want then return 'does not fit your ranged weapon',false end
    if (info.reqLevel or 0)>ns.Level() then return ('usable at level %d'):format(info.reqLevel),false end
    -- The worn ammo is never "better ammo" (F1.15b): compared by item ID, before any item data is needed.
    local wornLink,wornID=E.WornAmmo()
    if wornID==info.id then return 'your equipped ammo',false end
    local worn=WornAmmo(want,wornLink)
    local diff=AmmoDPS(info)-(worn and AmmoDPS(worn) or 0)
    if not worn or diff>0.0001 then return ('better ammo (+%.1f damage per second)'):format(diff),true end
    return 'not better than your equipped ammo',false
end
local MAIN,OFF={16},{17}
-- The level an item becomes usable at: its required level, or 40 for Mail or Plate your class learns at 40 (R360-2).
function E.UsableAt(info) return info and (info.usableAt or info.reqLevel) or nil end
-- atLevel (tooltips only, review G11): judge an item as if you were that level. An item whose only
-- block is its level (info.levelOnly: its required level, or Mail or Plate learned at 40) then counts as usable.
function E.Slots(info,w,atLevel)
    if not S.Number(atLevel) then atLevel=nil end -- callers pass Weights.Current(), which also returns its source
    if not info or not (info.usable or atLevel and info.levelOnly) or (E.UsableAt(info) or 0)>(atLevel or ns.Level()) then return nil end
    local c=ns.Char();if c.ignore[info.id] or c.ignoreLinks[info.link] then return nil end
    local style=c.weaponStyle~='preset' and c.weaponStyle or w and w.weapons or 'any'
    local loc,dual=info.equipLoc,S.Yes(S.Read(CanDualWield))
    if loc=='INVTYPE_BAG' and E.IsReagentBag(info) then return E.HAS_REAGENT_BAG and {E.REAGENT_SLOT} or nil end
    -- Profession bags (container subclass other than general) stay the player's choice.
    if loc=='INVTYPE_BAG' and info.classID==1 and (info.subclassID or 0)~=0 then return nil end
    if loc=='INVTYPE_BAG' or loc=='INVTYPE_QUIVER' then return BagSlots(info) end
    if E.MELEE[loc] then
        if style=='2h' and loc~='INVTYPE_2HWEAPON' then return nil end
        if loc=='INVTYPE_2HWEAPON' and (style=='weapon and shield' or style=='dagger and any' or style=='dual wield' and dual) then return nil end
        if loc=='INVTYPE_WEAPONOFFHAND' then if not dual or style=='weapon and shield' then return nil end;return OFF end
        if loc=='INVTYPE_WEAPONMAINHAND' then if style=='dagger and any' and info.subclassID~=15 then return nil end;return MAIN end
        if loc=='INVTYPE_WEAPON' then
            if style=='dagger and any' and info.subclassID~=15 then return dual and OFF or nil end
            if not dual or style=='weapon and shield' then return MAIN end
        end
    elseif loc=='INVTYPE_SHIELD' and style~='any' and style~='weapon and shield' then return nil
    elseif loc=='INVTYPE_HOLDABLE' and style~='any' then return nil end
    return SLOTS[loc]
end
local function Copy(set) local out={};for k,v in pairs(set) do out[k]=v end;return out end
local function Legal(set)
    local main,off=set[16],set[17]
    if main and main.info and main.info.equipLoc=='INVTYPE_2HWEAPON' and off and off.info then return false end
    local ids,categories,quivers={},{},0
    for _,entry in pairs(set) do
        local info=entry.info
        if info then
            if info.missing then return false end
            if info.classID==11 then quivers=quivers+1;if quivers>1 then return false end end
            ids[info.id]=(ids[info.id] or 0)+1
            if info.unique and ids[info.id]>1 then return false end
            if info.uniqueCategory then
                local key=info.uniqueCategory
                local rule=categories[key] or {count=0,limit=info.uniqueLimit or 1}
                rule.count,rule.limit=rule.count+1,math.min(rule.limit,info.uniqueLimit or 1);categories[key]=rule
                if rule.count>rule.limit then return false end
            end
        elseif entry.link then return false end
    end
    return true
end
E.Legal=Legal
-- Bag space that helps everyone: general containers (item class 1, subclass 0) and ammo containers.
-- Profession bags (herb, enchanting, soul and so on) hold only their own goods, so their slots never
-- count, and a 12-slot herb bag can't replace a 10-slot general bag.
function E.BagCapacity(info)
    if not info then return 0 end
    if E.IsReagentBag(info) then return info.capacity or 0 end
    if info.classID==1 and (info.subclassID or 0)~=0 then return 0 end
    return info.capacity or 0
end
-- Read-only empty list and per-call scratch for SetupScore (RF-GEAR-10): iterated or wiped, never kept.
local EMPTY,setCount,setSeen={},{},{}
function E.SetupScore(set)
    if not Legal(set) then return nil,false end
    for k in pairs(setCount) do setCount[k]=nil end
    for k in pairs(setSeen) do setSeen[k]=nil end
    local value,known,sets,seen=0,true,setCount,setSeen
    for _,entry in pairs(set) do local i=entry.info;if i and i.setID then sets[i.setID]=(sets[i.setID] or 0)+1 end end
    local useCount,quiverHaste=0,0
    -- Applied weapon enchants (0.5.8): the enchant on a hand is priced on whichever weapon the setup puts
    -- there (re-applied). An enchant Gear cannot identify or price, or any enchant while Value Applied
    -- Weapon Enchants is off, keeps the comparison manual, as before.
    local N=ns.Enchants
    local enchants=N and N.On()
    for slot,entry in pairs(set) do
        if entry.temporaryEnchant and not (enchants and N.Priced(slot)) then known=false end
        local i=entry.info
        if i then
            local v,k=E.Score(i,slot);if not S.Number(v) then return nil,false end
            value=value+v;known=known and k
            if enchants and (slot==16 or slot==17) then
                local ev,ek=N.SlotValue(slot,i)
                value=value+(S.Number(ev) and ev or 0);known=known and ek
            end
            if slot>=20 then
                value=value+E.BagCapacity(i)
                if i.quiverHaste then
                    local ranged=set[18] and set[18].info
                    local matches=ranged and ((i.subclassID==3 and ranged.subclassID==3) or (i.subclassID==2 and (ranged.subclassID==2 or ranged.subclassID==18)))
                    -- Ranged haste from ammo containers does not stack: only the best matching one counts.
                    if matches then quiverHaste=math.max(quiverHaste,i.quiverHaste) end
                end
            end
            for _,p in ipairs(i.procs or EMPTY) do if p.kind=='use' then useCount=useCount+1 end end
            for _,effect in ipairs(i.setEffects or EMPTY) do
                local key=tostring(i.setID) .. ':' .. tostring(effect.threshold)
                if i.setID and effect.threshold and (sets[i.setID] or 0)>=effect.threshold and not seen[key] and effect.effect then
                    seen[key]=true;local p=effect.effect
                    if p.kind then local n,k2=E.ProcValue(i,p,ns.Weights.Current() or {});value=value+n;known=known and k2
                    else for stat,amount in pairs(p) do value=value+amount*E.StatWeight(ns.Weights.Current() or {},stat) end end
                end
            end
        end
    end
    value=value+quiverHaste*((ns.Weights.Current() or {}).HastePercent or 1)
    -- Tooltip text cannot identify every shared cooldown group. Such setups need a manual choice.
    if useCount>1 then known=false end
    return value,known
end
-- The worn setup's score, once per set in a pass (0.6.0, E23): every verdict in a bag pass compares
-- against the same set, so its sum is taken once.
local function Base(set)
    local memo=E.PassMemo()
    if not memo then return (E.SetupScore(set)) end
    local hit=memo.base[set]
    if hit==nil then hit=E.SetupScore(set) or false;memo.base[set]=hit end
    return hit or nil
end
local function Replacement(info,slot,set,ignoreLocks)
    local out=Copy(set);out[slot]={info=info,link=info.link}
    local c=ns.Char()
    if slot==16 and info.equipLoc=='INVTYPE_2HWEAPON' then
        if c.locked[17] and not ignoreLocks and set[17] and set[17].link then return nil end
        out[17]={}
    elseif slot==17 and set[16] and set[16].info and set[16].info.equipLoc=='INVTYPE_2HWEAPON' then return nil end
    return out
end
-- ignoreLocks (loot rolls, review R4-5): would it be an upgrade if your slot locks were off?
local Judge
function E.Verdict(info,set,atLevel,ignoreLocks)
    if not S.Number(atLevel) then atLevel=nil end
    if not info or info.missing then return nil,nil,'Item data pending' end
    set=set or E.Equipped()
    -- Inside a pass the plain verdict (now, with locks) is asked once per item and set (0.6.0, E23).
    local memo=not atLevel and not ignoreLocks and E.PassMemo()
    if not memo then return Judge(info,set,atLevel,ignoreLocks) end
    local bySet=memo.verdict[set]
    if not bySet then bySet=setmetatable({},{__mode='k'});memo.verdict[set]=bySet end
    local hit=bySet[info]
    if not hit then local d,tg,r,rep=Judge(info,set);hit={d,tg,r,rep};bySet[info]=hit end
    return hit[1],hit[2],hit[3],hit[4]
end
Judge=function(info,set,atLevel,ignoreLocks)
    local slots=E.Slots(info,ns.Weights.Current(),atLevel);if not slots then return nil,nil,info.reason or 'Blocked by requirements or equipment rules' end
    local base=Base(set);if not S.Number(base) then return nil,nil,'Equipped comparison unavailable' end
    local best,target
    for _,slot in ipairs(slots) do
        if ignoreLocks or not ns.Char().locked[slot] then
            local current=set[slot]
            if not (current and current.link==info.link) then
                local candidate=Replacement(info,slot,set,ignoreLocks)
                local score=candidate and E.SetupScore(candidate)
                if S.Number(score) and score>base+0.0000001 and (not best or score>best) then best,target=score,slot end
            end
        end
    end
    if not target then return nil,nil,'No supported upgrade' end
    local current=set[target]
    if not current or not current.info then return best-base,target,'Fills an empty slot' end
    -- The replaced item is the fourth value, so tooltips can name it (review G11).
    return best-base,target,('+%.1f over %s'):format(best-base,current.info.name or 'equipped item'),current.info
end
-- An automatic choice is only as certain as the items it touches: the candidate, whatever it
-- replaces, and a second Use: effect it would sit beside (shared cooldowns are not readable).
-- Uncertain gear elsewhere scores the same on both sides of the comparison, so it no longer
-- blocks unrelated upgrades. (Audit status N01/N02.)
function E.TouchedKnown(set,info,target)
    if not info or not target or not E.AutomationSafe(info) then return false end
    local touched={[target]=true}
    if info.equipLoc=='INVTYPE_2HWEAPON' then touched[17]=true end
    local uses=0
    for _,p in ipairs(info.procs or {}) do if p.kind=='use' then uses=uses+1 end end
    for slot,entry in pairs(set) do
        local worn=entry.info
        if worn then
            if touched[slot] then
                if entry.temporaryEnchant and not (ns.Enchants and ns.Enchants.Priced(slot)) then return false end
                local _,known=E.Score(worn,slot)
                if not known or not E.AutomationSafe(worn) then return false end
            else
                for _,p in ipairs(worn.procs or {}) do if p.kind=='use' then uses=uses+1 end end
            end
        end
    end
    -- The applied enchant must also price on the new weapon (its speed known).
    if ns.Enchants and (target==16 or target==17) then
        local _,known=ns.Enchants.SlotValue(target,info)
        if not known then return false end
    end
    return uses<=1
end
-- Every item in the bags as {bag, slot, info}. Inside a pass this is one snapshot, read once (0.6.0, E23);
-- callers treat it as read-only. Outside a pass every call reads the bags again.
function E.BagItems()
    local memo=E.PassMemo()
    if memo and memo.bags and memo.bagsVersion==ns.Items.version then return memo.bags end
    local out={};local C=C_Container
    for bag=0,NUM_BAG_SLOTS or 4 do
        local n=S.Read(C and C.GetContainerNumSlots,bag)
        if S.Number(n) and n>=0 and n<=200 then
            for slot=1,n do
                local link=S.Read(C.GetContainerItemLink,bag,slot)
                if S.Text(link) then local info=ns.Items.Read(link,bag,slot);if info then out[#out+1]={bag=bag,slot=slot,info=info} end end
            end
        end
    end
    if memo then memo.bags,memo.bagsVersion=out,ns.Items.version end
    return out
end
-- A bag goes only into an empty bag slot (or over a bag that holds nothing). manual: the player's own
-- click (Upgrade Found Equip, review R4-10) skips the Auto-Equip Empty Bag Upgrades setting, not the rule.
local function BagSafe(job,manual)
    local i=job.info
    if not S.Table(i) or not S.Number(job.target) then return false end
    if i.equipLoc~='INVTYPE_BAG' and i.equipLoc~='INVTYPE_QUIVER' then return true end
    if not manual and not ns.Char().autoBags then return false end
    local bag=E.ContainerFor(job.target);if job.bag==bag then return false end
    local n=S.Read(C_Container and C_Container.GetContainerNumSlots,bag)
    if not S.Number(n) then return false end
    for slot=1,n do if S.Read(C_Container.GetContainerItemLink,bag,slot) then return false end end
    return true
end
E.BagSafe=BagSafe
local function HandPlans(items,set,automatic,eligible)
    -- Multi-step swaps require rollback/capacity verification in the real client.
    -- Keep the complete setup recommendation, but never execute a partial pair automatically.
    if automatic then return nil end
    if ns.Char().locked[16] or ns.Char().locked[17] then return nil end
    local base=Base(set);if not base then return nil end
    local mains,offs={},{}
    local function Add(job)
        if job.info.missing or automatic and (not ns.AutoEquipAllowed(job.info) or not E.AutomationSafe(job.info)) then return end
        if job.bag~=nil and eligible and not eligible(job) then return end
        local slots=E.Slots(job.info,ns.Weights.Current())
        for _,slot in ipairs(slots or {}) do
            if slot==16 and job.info.equipLoc~='INVTYPE_2HWEAPON' then mains[#mains+1]=job end
            if slot==17 then offs[#offs+1]=job end
        end
    end
    if set[16] and set[16].info then Add({info=set[16].info,worn=16}) end
    if set[17] and set[17].info then Add({info=set[17].info,worn=17}) end
    for _,job in ipairs(items) do if E.MELEE[job.info.equipLoc] or job.info.equipLoc=='INVTYPE_SHIELD' or job.info.equipLoc=='INVTYPE_HOLDABLE' then Add(job) end end
    if #mains*#offs>4096 then return nil end
    local best,plan=base,nil
    for _,main in ipairs(mains) do for _,off in ipairs(offs) do
        if main~=off and not (main.bag~=nil and main.bag==off.bag and main.slot==off.slot) then
            local candidate=Copy(set);candidate[16]={info=main.info,link=main.info.link};candidate[17]={info=off.info,link=off.info.link}
            local value,known=E.SetupScore(candidate)
            if value and value>best+0.0001 and (not automatic or known) then
                local first=not main.worn and main or not off.worn and off
                if first then
                    best=value;plan={bag=first.bag,slot=first.slot,info=first.info,target=first==main and 16 or 17,delta=value-base,reason='Better main-hand and off-hand setup'}
                    if not main.worn and not off.worn then plan.follow={bag=off.bag,slot=off.slot,info=off.info,target=17} end
                end
            end
        end
    end end
    return plan
end
-- The best bag upgrade per slot, and (second value) every bag position holding an upgrade, keyed
-- bag * 1000 + slot (Ellesmere's own scheme), so markers need no second loop (0.6.0, E23, E26).
function E.BagUpgrades(set,automatic,eligible)
    E.BeginPass();set=set or E.Equipped()
    local positions={}
    if automatic and not S.Number(Base(set)) then E.EndPass();return {},positions end
    local items,bySlot=E.BagItems(),{}
    for _,item in ipairs(items) do
        -- A job of its own: the bag snapshot is shared by every consumer of the pass and never written.
        local job={bag=item.bag,slot=item.slot,info=item.info}
        if not automatic or ns.AutoEquipAllowed(job.info) and E.AutomationSafe(job.info) then
            if not eligible or eligible(job) then
                local delta,target,reason=E.Verdict(job.info,set)
                if delta and not automatic and S.Number(job.bag) and S.Number(job.slot) then positions[job.bag*1000+job.slot]=true end
                if delta and (not automatic or E.TouchedKnown(set,job.info,target)) then
                    job.delta,job.target,job.reason=delta,target,reason
                    if (not automatic or BagSafe(job)) and (not bySlot[target] or delta>bySlot[target].delta) then bySlot[target]=job end
                end
            end
        end
    end
    local pair=HandPlans(items,set,automatic,eligible)
    if pair and (not bySlot[pair.target] or pair.delta>bySlot[pair.target].delta) then bySlot[pair.target]=pair end
    local out={};for _,job in pairs(bySlot) do out[#out+1]=job end
    table.sort(out,function(a,b) return a.delta>b.delta end);E.EndPass();return out,positions
end
function E.BagBaseline()
    local worn=E.Equipped(true)
    -- The baseline is what you own. Uncertain worn items keep their estimate; bag items that are
    -- pending or uncertain are left out instead of aborting the search (audit status N02).
    local bestScore=E.SetupScore(worn)
    if not S.Number(bestScore) then return worn,false end
    local pools,slots,used,ids,categories,limits={},{},{},{},{},{}
    local set,best,steps,exhausted={},Copy(worn),0,false
    local setUpper,seenSet=0,{}
    local function ConsiderEffects(info)
        for _,effect in ipairs(info and info.setEffects or {}) do
            local key=tostring(info.setID) .. ':' .. tostring(effect.threshold)
            if not seenSet[key] and effect.effect then
                seenSet[key]=true;local value=0;local p=effect.effect
                if p.kind then value=E.ProcValue(info,p,ns.Weights.Current() or {})
                else for stat,n in pairs(p) do value=value+n*E.StatWeight(ns.Weights.Current() or {},stat) end end
                setUpper=setUpper+math.max(0,value)
            end
        end
    end
    local function Add(info,key,onlySlot)
        if not info or info.missing then return end
        ConsiderEffects(info)
        for _,slot in ipairs(onlySlot and {onlySlot} or E.Slots(info,ns.Weights.Current()) or {}) do
            if not ns.Char().locked[slot] or onlySlot then
                local value,k=E.Score(info,slot)
                -- The search's bound must include an applied enchant re-applied to this weapon (0.5.8).
                if value and ns.Enchants and (slot==16 or slot==17) then value=value+math.max(0,(ns.Enchants.SlotValue(slot,info))) end
                if value then
                    local upper=value+(slot>=20 and (E.BagCapacity(info)+(info.quiverHaste or 0)*((ns.Weights.Current() or {}).HastePercent or 1)) or 0)
                    pools[slot][#pools[slot]+1]={entry={info=info,link=info.link},key=key,value=upper}
                end
            end
        end
    end
    for _,slot in ipairs(E.EQUIP_SLOTS) do
        slots[#slots+1]=slot;pools[slot]={}
        if not ns.Char().locked[slot] or not worn[slot].info then pools[slot][1]={entry={},value=0,known=true} end
    end
    for _,slot in ipairs(slots) do
        local entry=worn[slot]
        if entry.info then
            Add(entry.info,'worn:' .. slot,slot)
            if not ns.Char().locked[slot] then Add(entry.info,'worn:' .. slot) end
        end
    end
    local items=E.BagItems()
    for _,job in ipairs(items) do
        if not job.info.missing and E.AutomationSafe(job.info) then Add(job.info,job.bag .. ':' .. job.slot) end
    end
    -- Count Banked Gear (0.5.7, G-1): what you banked is gear you own, so a reward or roll no better than
    -- it is not an upgrade. The baseline only compares; nothing is ever equipped from the bank.
    for i,job in ipairs(E.BankItems()) do
        if not job.info.missing and E.AutomationSafe(job.info) then Add(job.info,'bank:' .. i) end
    end
    local upper={}
    for i,slot in ipairs(slots) do
        table.sort(pools[slot],function(a,b) return a.value>b.value end)
        upper[i]=pools[slot][1] and pools[slot][1].value or 0
    end
    for i=#slots-1,1,-1 do upper[i]=upper[i]+upper[i+1] end
    local function Search(index,value)
        steps=steps+1;if steps>10000 then exhausted=true;return end
        if value+(upper[index] or 0)+setUpper<=bestScore+0.0000001 then return end
        if index>#slots then
            local score=E.SetupScore(set)
            if score and score>bestScore then bestScore,best=score,Copy(set) end
            return
        end
        local slot=slots[index]
        for _,candidate in ipairs(pools[slot]) do
            local info,key=candidate.entry.info,candidate.key
            local id=info and info.id
            local category=info and info.uniqueCategory
            local oldCount,oldLimit=category and categories[category] or 0,category and limits[category] or nil
            local allowed=not key or not used[key]
            if info and info.unique and (ids[id] or 0)>0 then allowed=false end
            if category and oldCount+1>math.min(oldLimit or 1000,info.uniqueLimit or 1) then allowed=false end
            if allowed then
                set[slot]=candidate.entry
                if key then used[key]=true end
                if id then ids[id]=(ids[id] or 0)+1 end
                if category then categories[category],limits[category]=oldCount+1,math.min(oldLimit or 1000,info.uniqueLimit or 1) end
                local hands=slot~=17 or not (set[16] and set[16].info and set[16].info.equipLoc=='INVTYPE_2HWEAPON' and info)
                if hands then Search(index+1,value+candidate.value) end
                if key then used[key]=nil end
                if id then ids[id]=ids[id]-1 end
                if category then categories[category],limits[category]=oldCount,oldLimit end
                set[slot]=nil
                if exhausted then return end
            end
        end
    end
    Search(1,0)
    E.lastBaselineSteps=steps
    return best,not exhausted
end
-- Banked gear (0.5.7, gaps list G-1). Read only while the bank is open; remembered per character in
-- FHKGearCharDB.bank = {time = epoch seconds, items = {link, ...}} (a cache, never a profile key).
-- Forever's bank is tabbed (Camelot BankFrame.lua: C_Bank.FetchPurchasedBankTabData, Enum.BankType);
-- the Classic bank (-1) and bank bags are read too when the client has them.
local BANK_LIMIT=256
function E.BankContainers()
    local out,seen={},{}
    local reagent=E.HAS_REAGENT_BAG and E.ContainerFor(24) or nil
    local function Add(id)
        if not S.Number(id) or seen[id] or id>=0 and id<=(NUM_BAG_SLOTS or 4) or id==reagent then return end
        seen[id]=true;out[#out+1]=id
    end
    local kind=Enum and Enum.BankType and Enum.BankType.Character
    if C_Bank and kind~=nil then
        local tabs=S.Read(C_Bank.FetchPurchasedBankTabData,kind)
        for _,tab in ipairs(S.Table(tabs) and tabs or {}) do if S.Table(tab) then Add(tab.ID) end end
    end
    local index=Enum and Enum.BagIndex
    if index then Add(index.Bank) end
    local n=rawget(_G,'NUM_BANKBAGSLOTS')
    if S.Number(n) and n>0 and n<=12 then local first=(NUM_BAG_SLOTS or 4)+1;for id=first,first+n-1 do Add(id) end end
    return out
end
-- Reads the open bank; false (cache untouched) when nothing could be read.
function E.ReadBank()
    local c=ns.Char()
    if not c.bankBaseline then return false end
    local C=C_Container
    local links,read={},false
    for _,bag in ipairs(E.BankContainers()) do
        local n=S.Read(C and C.GetContainerNumSlots,bag)
        if S.Number(n) and n>0 and n<=200 then
            read=true
            for slot=1,n do
                local link=S.Read(C.GetContainerItemLink,bag,slot)
                if S.Text(link) and #links<BANK_LIMIT then
                    local _,_,_,loc=S.Read(C_Item and C_Item.GetItemInfoInstant,link)
                    if S.Text(loc) and SLOTS[loc] then links[#links+1]=link end
                end
            end
        end
    end
    if not read then return false end
    local now=S.Read(rawget(_G,'time'))
    c.bank={time=S.Number(now) and now or 0,items=links}
    return true
end
-- Remembered banked gear as jobs {info, link} (no bag or slot: they are never equipped). Empty while off.
function E.BankItems()
    local c=ns.Char()
    if not c.bankBaseline or not S.Table(c.bank) or not S.Table(c.bank.items) then return {} end
    local out={}
    for _,link in ipairs(c.bank.items) do
        if #out>=BANK_LIMIT then break end
        if S.Text(link) and link:find('item:%d+') then
            local info=ns.Items.Read(link)
            if info then out[#out+1]={info=info,link=link,bank=true} end
        end
    end
    return out
end
function E.InBank(link)
    if not S.Text(link) then return false end
    for _,job in ipairs(E.BankItems()) do if job.link==link then return true end end
    return false
end
-- A saved Equipment Manager set uses this item (C_EquipmentSet, Camelot PaperDollFrame.lua:3180).
-- Unreadable sets count as none.
function E.InEquipmentSet(info)
    local api=C_EquipmentSet
    if not (info and api and type(api.GetEquipmentSetIDs)=='function' and type(api.GetItemIDs)=='function') then return false end
    local ids=S.Read(api.GetEquipmentSetIDs)
    for _,setID in ipairs(S.Table(ids) and ids or {}) do
        local items=S.Read(api.GetItemIDs,setID)
        for _,id in pairs(S.Table(items) and items or {}) do if S.Number(id) and id==info.id then return true end end
    end
    return false
end
-- The best the item can do in a slot it fits, against the worn setup: gap (negative = worse), slot,
-- and the worn item it would replace. Slot locks are ignored (the reason lists them on its own).
function E.ScoreGap(info,set)
    set=set or E.Equipped()
    local slots=E.Slots(info,ns.Weights.Current(),info.levelOnly and E.UsableAt(info) or nil)
    local base=E.SetupScore(set)
    if not slots or not S.Number(base) then return nil end
    local best,bestSlot
    for _,slot in ipairs(slots) do
        local candidate=Replacement(info,slot,set,true)
        local score=candidate and E.SetupScore(candidate)
        if S.Number(score) and (not best or score-base>best) then best,bestSlot=score-base,slot end
    end
    if not best then return nil end
    local worn=set[bestSlot] and set[bestSlot].info
    return best,bestSlot,worn and worn.name or nil
end
-- What the applied enchant of a hand does to this weapon's comparison (0.5.8): nil when the hand has no
-- priced enchant. value: the enchant re-applied to this weapon; worn: on the worn weapon(s) it replaces;
-- delta: the whole comparison with it; without: the comparison without it.
function E.EnchantEffect(info,slot,set)
    local N=ns.Enchants
    if not (N and N.On() and info and E.MELEE[info.equipLoc] and (slot==16 or slot==17)) then return nil end
    local rec=N.Applied(slot)
    if not (rec.has and rec.entry and N.Priced(slot)) then return nil end
    set=set or E.Equipped()
    local w=ns.Weights.Current() or {}
    local value,known,detail=N.SlotValue(slot,info,w)
    if not known then return nil end
    local out={name=detail.name,value=value,detail=detail,slot=slot}
    local worn=set[slot] and set[slot].info
    if worn and worn.link==info.link then out.worn,out.delta,out.without,out.wearing=value,0,0,true;return out end
    local candidate=Replacement(info,slot,set,true)
    local base,score=E.SetupScore(set),candidate and E.SetupScore(candidate)
    if not (S.Number(base) and S.Number(score)) then return out end
    -- The enchants' share of the comparison: what both hands carry in the new setup minus the old one.
    local function Hands(s0)
        local sum=0
        for _,s in ipairs({16,17}) do
            local i=s0[s] and s0[s].info
            if i and E.MELEE[i.equipLoc] then sum=sum+((N.SlotValue(s,i,w))) end
        end
        return sum
    end
    local diff=Hands(candidate)-Hands(set)
    out.worn,out.wornInfo=worn and E.MELEE[worn.equipLoc] and (N.SlotValue(slot,worn,w)) or 0,worn
    out.delta,out.diff=score-base,diff
    out.without=out.delta-diff
    return out
end
-- Replaced gear (0.5.7, gaps list E-4 / G-13): usable now, worse than what you wear in every slot it
-- fits, not an upgrade at a later level or for a locked slot, every slot it fits is filled, its score is
-- certain, and no Equipment Manager set uses it. Then it is safe to sell. Gear never sells anything.
function E.Replaced(info,set)
    if not info or info.missing or not SLOTS[info.equipLoc] or not info.usable then return false end
    if info.equipLoc=='INVTYPE_BAG' or info.equipLoc=='INVTYPE_QUIVER' or (info.reqLevel or 0)>ns.Level() then return false end
    local slots=E.Slots(info,ns.Weights.Current())
    if not slots or not E.AutomationSafe(info) then return false end
    set=set or E.Equipped()
    for _,slot in ipairs(slots) do
        local worn=set[slot]
        if not (worn and worn.info) or worn.link==info.link then return false end
        local _,known=E.Score(worn.info,slot)
        if not known then return false end
    end
    if E.Verdict(info,set) or E.Verdict(info,set,nil,true) then return false end
    local gap=E.ScoreGap(info,set)
    if not S.Number(gap) or gap>=0 then return false end
    return not E.InEquipmentSet(info)
end
local SLOT_NAMES={[0]='Ammo',[1]='Head',[2]='Neck',[3]='Shoulder',[5]='Chest',[6]='Waist',[7]='Legs',[8]='Feet',[9]='Wrist',[10]='Hands',
    [11]='Ring 1',[12]='Ring 2',[13]='Trinket 1',[14]='Trinket 2',[15]='Back',[16]='Main Hand',[17]='Off Hand',[18]='Ranged',
    [20]='Bag 1',[21]='Bag 2',[22]='Bag 3',[23]='Bag 4',[24]='Reagent Bag'}
E.SLOT_NAMES=SLOT_NAMES
local QUALITY_NAMES={[0]='Gray',[1]='White',[2]='Green',[3]='Blue',[4]='Purple',[5]='Orange'}
-- Why an item is not worn, and why auto-equip would not take it (0.5.7, gaps list G-15 / E-7). Every rule
-- that applies, in the order Gear checks them. Returns the reasons and the upgrade (delta, target) if any.
function E.WhyNot(info,set)
    local out={}
    local function Add(text) out[#out+1]=text end
    if not info or info.missing then Add('item data pending');return out end
    if not SLOTS[info.equipLoc] then Add('not gear');return out end
    local c=ns.Char()
    set=set or E.Equipped()
    for slot,entry in pairs(set) do
        if entry.link==info.link then Add(('you wear it (%s)'):format(SLOT_NAMES[slot] or slot));return out end
    end
    -- The item itself.
    if not info.usable then
        if info.levelOnly then Add(('needs level %d'):format(E.UsableAt(info) or 0))
        else Add('you cannot use it: ' .. tostring(info.reason or 'requirements')) end
    end
    if c.ignore[info.id] or c.ignoreLinks[info.link] then Add('on your Never Equip list') end
    -- The comparison.
    local delta,target=E.Verdict(info,set)
    if not delta and (info.usable or info.levelOnly) and not (c.ignore[info.id] or c.ignoreLinks[info.link]) then
        local at=info.levelOnly and E.UsableAt(info) or nil
        local later=at and E.Verdict(info,set,at)
        local _,locked=E.Verdict(info,set,at,true)
        if later then Add(('an upgrade once you reach level %d'):format(at))
        elseif locked and c.locked[locked] then Add(('slot locked (%s)'):format(SLOT_NAMES[locked] or locked))
        elseif info.usable then
            local gap,slot,over=E.ScoreGap(info,set)
            if S.Number(gap) then Add(('not an upgrade: %.1f below %s (%s)'):format(-gap,over or 'what you wear',SLOT_NAMES[slot] or slot))
            else Add('not an upgrade') end
        end
    end
    local inBags=false
    for _,job in ipairs(E.BagItems()) do if job.info.link==info.link then inBags=job;break end end
    if not inBags and E.InBank(info.link) then Add('in your bank: Gear never equips from the bank') end
    -- Auto-equip's own rules.
    if not c.autoEquip then Add('Auto-Equip Upgrades is off') end
    if ns.AutoGearActive() then Add('AutoGear is enabled, so Gear only marks') end
    if ns.LevellingCapped() then Add(('Leveling Mode: Gear only marks from level %d'):format(ns.MAX_LEVEL)) end
    if not S.OutsideCombat() then Add('in combat: auto-equip waits until combat ends') end
    -- 0.5.9 (G18): each rarity cap covers its own items (ns.AutoEquipAllowed).
    if info.bound=='boe' then
        local boeCap=ns.RarityCap(c.equipBoEMaxQuality)
        if not c.equipBoE then Add('Bind on Equip: Auto-Equip Bind on Equip Items is off')
        elseif S.Number(info.quality) and info.quality>boeCap then Add(('Bind on Equip above Bind on Equip Up To (%s)'):format(QUALITY_NAMES[boeCap] or boeCap)) end
    else
        local cap=ns.RarityCap(c.autoEquipMaxQuality)
        if S.Number(info.quality) and info.quality>cap then Add(('rarity above Auto-Equip Up To (%s)'):format(QUALITY_NAMES[cap] or cap)) end
    end
    if (info.equipLoc=='INVTYPE_BAG' or info.equipLoc=='INVTYPE_QUIVER') and not c.autoBags then Add('bags: Auto-Equip Empty Bag Upgrades is off') end
    local enchantBlock
    if delta and ns.Enchants then
        for _,slot in ipairs(info.equipLoc=='INVTYPE_2HWEAPON' and {16,17} or {target}) do
            local entry=set[slot]
            if entry and entry.temporaryEnchant and not ns.Enchants.Priced(slot) then enchantBlock=ns.Enchants.HAND_NAMES[slot] or slot end
        end
    end
    if enchantBlock then
        Add(('Gear cannot price the temporary enchant on your %s%s, so it stays your choice'):format(enchantBlock,
            ns.Enchants.On() and '' or ' (Value Applied Weapon Enchants is off)'))
    -- SC6G-4: the whole comparison is ForeverGear's, so say that rather than "cannot price part of it".
    elseif (delta or info.usable) and E.UsesForeverGear() then Add('ForeverGear scores it: Gear only marks ForeverGear upgrades, so it stays your choice')
    elseif delta and not E.TouchedKnown(set,info,target) then Add('Gear cannot price part of it or what it replaces, so it stays your choice')
    elseif not delta and info.usable and not E.AutomationSafe(info) then Add('Gear cannot price part of it, so it stays your choice') end
    local A=ns.Actions
    if A then
        if target and (A.Manual(target) or info.equipLoc=='INVTYPE_2HWEAPON' and A.Manual(17)) then
            Add('you changed that slot by hand: Gear leaves it until your next level')
        end
        -- Only a failure that still holds the item back (its retry time has not come).
        local rec=A.FailureFor and A.FailureFor(info.link)
        if rec and S.Number(rec.untilTime) and rec.untilTime>S.Time() then
            local wait=math.max(1,math.ceil((rec.untilTime-S.Time())/60))
            if (rec.prompts or 0)>=2 then Add('its bind prompt was cancelled, or went unanswered twice: it stays in your bags this session')
            elseif (rec.tries or 0)>=2 then Add(('auto-equip failed %d times; next try in %d min'):format(rec.tries,wait))
            else Add(('auto-equip failed once; next try in %d min'):format(wait)) end
        end
        if inBags and A.Broken and A.Broken(inBags) then Add('broken: repair it first') end
    end
    return out,delta,target
end
function E.QuestChoice()
    local n=S.Read(GetNumQuestChoices);if not S.Number(n) or n<1 then return nil,'none' end
    E.BeginPass();local set,complete=E.BagBaseline();local upgrades,nonGear,later,locked={},false,nil,false
    if not complete then E.EndPass();return nil,'manual','Setup search incomplete' end
    local index,gain,why,vendor,price,bestInfo,bestTarget,tied
    local anyLock=next(ns.Char().locked)~=nil
    for i=1,n do
        local link=S.Read(GetQuestItemLink,'choice',i);local info=link and ns.Items.Read(link)
        if not info or info.missing then E.EndPass();return nil,'pending' end
        if not SLOTS[info.equipLoc] then nonGear=true end
        if SLOTS[info.equipLoc] and not E.AutomationSafe(info) then nonGear=true end
        local delta,target,reason=E.Verdict(info,set)
        if delta then upgrades[i]=true;if not gain or delta>gain then index,gain,why,bestInfo,bestTarget=i,delta,reason,info,target end
        elseif info.levelOnly and E.Verdict(info,set,E.UsableAt(info)) then
            -- An upgrade once you reach its level (review R4-2), or once you learn its armour type at 40 (R360-2):
            -- never traded away for vendor value, and never passed over by Gear; the choice is yours. Marked in the level color.
            upgrades[i]='later';later=later or E.UsableAt(info)
        elseif anyLock and SLOTS[info.equipLoc] and E.Verdict(info,set,info.levelOnly and E.UsableAt(info) or nil,true) then
            -- An upgrade for a slot you locked (SC6G-2, as rolls do since R4-5): a reward choice cannot be undone,
            -- so it is never traded away for vendor value or another reward. Marked as an upgrade; the choice is yours.
            upgrades[i]=true;locked=true
        end
        local _,_,count=S.Read(GetQuestItemInfo,'choice',i)
        local value=info.price*(S.Number(count) and count>0 and count or 1)
        -- Equal best prices (SC6G-6): nothing tells the rewards apart, so neither is picked or marked.
        if S.Number(value) then
            if not price or value>price then price,vendor,tied=value,i,false elseif value==price then tied=true end
        end
    end
    -- No reward sells for more than another, or none sells at all (SC6G-6): there is no vendor choice to make.
    if tied or not price or price<=0 then vendor=nil end
    -- Only the best reward's own comparison has to be certain (audit status N02).
    local certain=index and E.TouchedKnown(set,bestInfo,bestTarget)
    E.EndPass()
    if nonGear then return nil,'manual',nil,upgrades,not index and not later and not locked and vendor or nil end
    if later then return nil,'manual',('Upgrade at level %d: choose yourself'):format(later),upgrades end
    if locked then return nil,'manual','Upgrade for a locked slot: choose yourself',upgrades end
    if index and not certain then return nil,'manual','Best reward replaces an item Gear cannot price',upgrades end
    if index then return index,'upgrade',why,upgrades end
    if not vendor then return nil,'manual','No upgrade, and no reward sells for more: choose yourself',upgrades end
    return vendor,'vendor','No upgrade: highest vendor value',upgrades,vendor
end
-- Roll etiquette (review G2). Armour type by class: {from level 40, below 40}. Classic-era proficiencies:
-- Hunters and Shamans learn Mail at 40, Warriors and Paladins Plate at 40. Item armour subclasses:
-- 1 Cloth, 2 Leather, 3 Mail, 4 Plate. Cloaks are cloth for everyone and never count.
local ARMOR={WARRIOR={4,3},PALADIN={4,3},HUNTER={3,2},SHAMAN={3,2},ROGUE={2,2},DRUID={2,2},MAGE={1,1},PRIEST={1,1},WARLOCK={1,1}}
E.ARMOR_NAMES={'Cloth','Leather','Mail','Plate'}
E.ARMOR=ARMOR -- read by the planner's proficiency rule (GEAR-NEW-1 phase 2, GN1R-7, GN1Q-13)
-- atLevel (optional): the type you wear at that level (R360-2: a Need on Mail you learn at 40 is judged at 40).
function E.ArmorType(atLevel)
    local _,class=S.Read(UnitClass,'player')
    local t=S.Text(class) and ARMOR[class]
    if not t then return nil end
    return (S.Number(atLevel) and atLevel or ns.Level())>=40 and t[1] or t[2]
end
-- The class or spec's main stat: the highest of Agility, Strength and Intellect in the weights in use.
local PRIMARY={'Agility','Strength','Intellect'}
function E.MainStat(w)
    w=w or ns.Weights.Current() or {}
    local best,value
    for _,stat in ipairs(PRIMARY) do
        local v=w[stat]
        if S.Number(v) and v>0 and (not value or v>value) then best,value=stat,v end
    end
    return best
end
-- Why Need would be bad etiquette for this upgrade, or nil. Each rule is its own toggle, off by default.
-- Bows, guns and crossbows (weapon subclasses 2, 3, 18) are Hunter weapons; wands and thrown are not.
local HUNTER_RANGED={[2]=true,[3]=true,[18]=true}
function E.NeedBlocked(info,delta,target,set)
    local c=ns.Char()
    -- Everyone can use a bag, so group etiquette is Greed (review R4-4). Hunters keep Need on quivers.
    if info.equipLoc=='INVTYPE_BAG' then return 'Bags are Greed' end
    -- Need Only My Weapons (review R4-4, off by default): a Hunter's ranged weapon is the Hunter's, and a
    -- Hunter's melee weapon is a stat stick unless the Hunter plays Survival.
    if c.rollNeedOwnWeapons and info.classID==2 then
        local _,class=S.Read(UnitClass,'player')
        if S.Text(class) then
            if E.RANGED[info.equipLoc] and HUNTER_RANGED[info.subclassID] and class~='HUNTER' then return 'Hunter weapon' end
            if E.MELEE[info.equipLoc] and class=='HUNTER' and select(2,ns.Weights.ClassSpec())~='Survival' then return 'Melee weapon (Hunters Need these only as Survival)' end
        end
    end
    if c.rollNeedArmorType and info.classID==4 and info.equipLoc~='INVTYPE_CLOAK' and S.Number(info.subclassID) and info.subclassID>=1 and info.subclassID<=4 then
        local mine=E.ArmorType(info.levelOnly and E.UsableAt(info) or nil)
        if mine and info.subclassID~=mine then return 'Not your armor type (' .. E.ARMOR_NAMES[mine] .. ')' end
    end
    if c.rollNeedMainStat then
        local main,hasPrimary=E.MainStat(),false
        for _,stat in ipairs(PRIMARY) do if S.Number(info.stats[stat]) and info.stats[stat]>0 then hasPrimary=true end end
        -- Items with no primary stat (weapon damage, spell power, a ring of Stamina) are judged by score alone.
        if main and hasPrimary and not (S.Number(info.stats[main]) and info.stats[main]>0) then return 'No ' .. main end
    end
    local minimum=S.Number(c.rollMinGain) and math.max(0,math.min(100,c.rollMinGain)) or 0
    if minimum>0 and S.Number(delta) then
        local worn=set and set[target] and set[target].info
        local score=worn and E.Score(worn,target)
        -- An empty slot, or a worn item worth nothing, is always a big enough gain.
        if S.Number(score) and score>0.0001 and delta/score*100<minimum then
            return ('Gain %.0f%% is below your Minimum Need Gain (%d%%)'):format(delta/score*100,minimum)
        end
    end
    return nil
end
-- Non-Gear Loot Rolls (player, 2026-10-06: "non gear loot should not default to auto greed think mounts
-- or whatever it should be a player roll or need"; "a toggle for auto need non loot rolls"): Player
-- Roll by default; Greed or Need only up to the chosen rarity, and never a mount, pet, recipe, quest
-- item or key. Unknown item data is the player's roll.
-- Item classes: 9 Recipe, 12 Quest, 13 Key, 15 Miscellaneous (2 companion pet, 5 mount), 17 Battle pet.
function E.NonGearAllowed(info,maxQuality)
    maxQuality=S.Number(maxQuality) and maxQuality or 2
    if not S.Table(info) or not S.Number(info.quality) or info.quality>maxQuality or not S.Number(info.classID) then return false end
    -- Something the client says you cannot use (another class's token, a red tooltip line) is yours to roll
    -- (R3-5). Items.Read reads that for every item (R4-1); an unread answer is yours to roll too.
    if info.usable~=true or info.usableKnown~=true then return false end
    local c,sc=info.classID,info.subclassID
    if c==9 or c==12 or c==13 or c==17 then return false end
    if c==15 and (sc==2 or sc==5 or not S.Number(sc)) then return false end
    return true
end
function E.RollChoice(id)
    E.BeginPass()
    local link=S.Read(GetLootRollItemLink,id);local info=link and ns.Items.Read(link)
    if not info or info.missing then E.EndPass();return nil,'pending' end
    local _,_,_,_,_,need,greed=S.Read(GetLootRollItemInfo,id)
    -- Non-gear loot (cloth, recipes, ammo...) is never an upgrade (review G2): Greed only with its own toggle.
    if not SLOTS[info.equipLoc] then
        E.EndPass()
        local c=ns.Char()
        if c.rollNonGear~='player' and E.NonGearAllowed(info,c.rollNonGearMaxQuality) then
            if c.rollNonGear=='need' and S.Yes(need) then return 1,'Non-gear loot',info,false end
            if c.rollNonGear=='greed' and S.Yes(greed) then return 2,'Non-gear loot',info,false end
        end
        return nil,'Non-gear loot: choose manually',info,false
    end
    local baseline,complete=E.BagBaseline()
    if not complete then E.EndPass();return nil,'Setup search incomplete: choose manually',info end
    local delta,target,reason=E.Verdict(info,baseline)
    -- Not an upgrade now. Gear that is one once you reach its level (review R4-2), or one for a slot you
    -- locked (review R4-5), is never Greeded away: it is your roll (or Need Upgrades Levels Ahead).
    local later,laterTarget,locked
    if not delta then
        if info.levelOnly and S.Number(E.UsableAt(info)) then later,laterTarget=E.Verdict(info,baseline,E.UsableAt(info)) end
        if not later and next(ns.Char().locked) then locked=E.Verdict(info,baseline,info.levelOnly and E.UsableAt(info) or nil,true) end
    end
    local certain=not (delta or later) or E.TouchedKnown(baseline,info,delta and target or laterTarget)
    E.EndPass()
    if locked then return nil,'Upgrade for a locked slot: choose manually',info,true end
    local mark=delta and true or later and 'later' or false
    if not E.AutomationSafe(info) or not certain then return nil,'Model uncertainty: choose manually',info,mark end
    -- Need follows the auto-equip rules (review GC6): rarity cap, Bind on Equip and bag settings.
    local bag=info.equipLoc=='INVTYPE_BAG' or info.equipLoc=='INVTYPE_QUIVER'
    if later then
        local c=ns.Char()
        local ahead=S.Number(c.rollNeedLevelsAhead) and c.rollNeedLevelsAhead or 0
        local at=E.UsableAt(info)
        local manual=('Upgrade at level %d: choose manually'):format(at)
        if ahead<1 or at-ns.Level()>ahead or not c.rollNeedUpgrades or not S.Yes(need) then return nil,manual,info,mark end
        if not ns.AutoEquipAllowed(info) or bag and not c.autoBags or E.NeedBlocked(info,later,laterTarget,baseline) then return nil,manual,info,mark end
        return 1,('Upgrade at level %d'):format(at),info,mark
    end
    if delta and (not ns.AutoEquipAllowed(info) or bag and not ns.Char().autoBags) then return nil,'Upgrade outside your auto-equip rules: choose manually',info,true end
    -- Etiquette rules (review G2): such an upgrade is not worth a Need; Greed it when Greed on Other Loot allows.
    local blocked=delta and ns.Char().rollNeedUpgrades and E.NeedBlocked(info,delta,target,baseline)
    if blocked then
        if S.Yes(greed) and ns.Char().rollGreedOthers then return 2,blocked,info,true end
        return nil,blocked .. ': choose manually',info,true
    end
    if delta and S.Yes(need) and ns.Char().rollNeedUpgrades then return 1,reason,info,true end
    if delta and not ns.Char().rollNeedUpgrades then return nil,'Need on upgrades is off: choose manually',info,true end
    if S.Yes(greed) and ns.Char().rollGreedOthers then return 2,delta and 'Upgrade, but Need is not allowed' or 'Not an upgrade',info,delta~=nil end
    return nil,'Greed is not allowed: choose manually',info,delta~=nil
end
