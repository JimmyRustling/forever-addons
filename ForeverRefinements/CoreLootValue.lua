if EUI_CLIENT_BLOCKED then return end
-- Loot value classifier (core: every class; G-NEW-38 scopes/G-NEW-38-loot-highlights.md s5.6, ROADMAP F4.G38). The
-- one place that sorts a loot slot, a Loot Left Behind record or a bag item into a category. G-NEW-38 built first, so
-- this file is its: the category rules (s5.2) and the bag rule (G-NEW-42 s4.3, copied in with that pointer). G-NEW-42
-- (Smart Loot Order) adds its ordering on top later and consumes this file as it is.
--   Read-only: it reads GetLootSlotInfo, GetLootSlotLink, C_Item.GetItemInfoInstant, C_Item.GetItemFamily,
--   C_Container bag sizes, UnitClass and, only for a bag when all four bag slots are full, the loot tooltip. It
--   calls no LootSlot, registers no event, makes no frame and no timer, and writes nothing. Every read is a pcall
--   with the secret test first; an unknown value gives no category, never a wrong one.
-- Categories (a Common or better item, never a quest item; the caller rules quest items out):
--   bag        a bag worth having (G-NEW-42 s4.3, below)
--   recipe     class 9
--   consumable class 0, subclass 1 Potion, 2 Elixir, 3 Flask, 4 Scroll, 7 Bandage
--   trade      class 7 Tradegoods or 5 Reagent
-- The bag rule, with the bag slots 1-4 read once per snapshot (the backpack is fixed and never the smallest bag):
--   a looted container is class 1 (any subclass) or class 11 subclass 2 Quiver / 3 Ammo Pouch;
--   quivers and ammo pouches (families 1 and 2, one ammo group) count only for a hunter, soul bags (family 4) only
--   for a warlock; profession bags follow the family rule for everyone;
--   any bag slot reading 0 slots (an empty slot on the bag bar): every usable bag counts;
--   otherwise a bag counts when its family has no equipped bag (the first one), or its slot count is bigger than the
--   smallest equipped bag of that family;
--   a bag slot that does not read, a family that is nil, or a looted bag whose slot count is unknown: not counted.
-- The looted bag's slot count is read from the loot tooltip line that matches the client's CONTAINER_SLOTS format
-- ("%d Slot %s"); whether Forever has that string and that line is probe P38-2, so until it does the count is
-- unknown and a full bag bar counts no bag (rule 3).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local V={}
NS.LootValue=V
local CONTAINER,AMMO_CLASS,RECIPE,CONSUMABLE,TRADE,REAGENT,QUEST_CLASS=1,11,9,0,7,5,12
local KEEP_CONSUMABLE={[1]=true,[2]=true,[3]=true,[4]=true,[7]=true}
local SOUL_FAMILY=4
local MAX_BAGS,MAX_LINES,MAX_SLOTS=8,16,64

-- The equipped bags: one table, refreshed in place (no allocation per window). fresh: read since the last Stale().
local snap={fresh=false,empty=false,unknown=false,class=nil,n=0,slots={},family={}}
-- Marks the snapshot out of date: a loot window opened or closed, or a Loot Left Behind close is about to read.
function V.Stale() snap.fresh=false end
local function Group(family) if family==2 then return 1 end return family end
-- Bag slots 1-4: slot counts and families, and the verdicts the bag rule needs. Unreadable bags make the snapshot
-- unknown unless some slot reads a plain 0 (an empty slot is still known to be empty).
function V.Snapshot()
    if snap.fresh then return snap end
    local n=NS.SafeNumber(_G.NUM_BAG_SLOTS) or 4
    if n<1 then n=1 elseif n>MAX_BAGS then n=MAX_BAGS end
    snap.n,snap.empty,snap.unknown=n,false,false
    local cslots,cfree=C_Container and C_Container.GetContainerNumSlots,C_Container and C_Container.GetContainerNumFreeSlots
    for bag=1,n do
        snap.slots[bag],snap.family[bag]=false,false
        local ok,count=false,nil
        if type(cslots)=='function' then ok,count=pcall(cslots,bag) end
        count=ok and NS.SafeNumber(count) or nil
        if count==nil then snap.unknown=true
        elseif count==0 then snap.empty=true
        else
            snap.slots[bag]=count
            local fok,_,family=false,nil,nil
            if type(cfree)=='function' then fok,_,family=pcall(cfree,bag) end
            if not fok or NS.IsSecret(family) or (family~=nil and type(family)~='number') then snap.unknown=true
            else snap.family[bag]=family or 0 end
        end
    end
    local _,class=NS.SafeRead(_G.UnitClass,'player')
    snap.class=NS.SafeString(class)
    snap.fresh=true
    return snap
end
-- The smallest equipped bag of a family group, or nil when the player has none of it.
local function Smallest(group)
    local least
    for bag=1,snap.n do
        local count,family=snap.slots[bag],snap.family[bag]
        if count and family and Group(family)==group and (least==nil or count<least) then least=count end
    end
    return least
end

-- The client's CONTAINER_SLOTS ("%d Slot %s") as a Lua pattern, built once per string; nil when it is not a plain
-- one-count format (unknown stays unknown).
local patFor,pat
local function SlotPattern()
    local fmt=rawget(_G,'CONTAINER_SLOTS')
    if type(fmt)~='string' or NS.IsSecret(fmt) then return nil end
    if fmt==patFor then return pat end
    patFor,pat=fmt,nil
    -- Only %d (once) and %s may carry a percent: a positional (%1$d) or other conversion is unknown.
    local rest,counts=fmt:gsub('%%d','')
    if counts~=1 or rest:gsub('%%s',''):find('%%') then return nil end
    local esc=(fmt:gsub('([%^%$%(%)%.%[%]%*%+%-%?])','%%%1'))
    local made=esc:gsub('%%d','(%%d+)')
    made=made:gsub('%%s','.+')
    pat='^'..made..'$'
    return pat
end
-- The looted bag's slot count from its loot tooltip (slot: the loot slot); nil when any step is unknown.
local function LootedSize(slot)
    if NS.SafeNumber(slot)==nil then return nil end
    local p=SlotPattern()
    local T=_G.C_TooltipInfo
    local api=type(T)=='table' and T.GetLootItem or nil
    if not p or type(api)~='function' then return nil end
    local ok,data=pcall(api,slot)
    if not ok or type(data)~='table' or NS.IsSecret(data) then return nil end
    local lines=data.lines
    if type(lines)~='table' or NS.IsSecret(lines) then return nil end
    for i=1,MAX_LINES do
        local line=lines[i]
        if line==nil then break end
        if type(line)=='table' and not NS.IsSecret(line) then
            local text=line.leftText
            if type(text)=='string' and not NS.IsSecret(text) then
                local size=tonumber(text:match(p))
                if size and size>0 and size<=MAX_SLOTS then return size end
            end
        end
    end
    return nil
end
-- The looted container's family: nil when unknown.
local function ItemFamily(link)
    local fn=C_Item and C_Item.GetItemFamily
    if type(fn)~='function' then return nil end
    local ok,family=pcall(fn,link)
    if not ok then return nil end
    return NS.SafeNumber(family)
end
-- The bag rule for one looted container; the snapshot is read here, so a loot without a bag never reads the bags.
local function BagWorth(link,classID,subClassID,slot)
    if classID==AMMO_CLASS and subClassID~=2 and subClassID~=3 then return false end
    local family=ItemFamily(link)
    if family==nil then return false end
    local group=Group(family)
    local s=V.Snapshot()
    if group==1 and s.class~='HUNTER' then return false end
    if family==SOUL_FAMILY and s.class~='WARLOCK' then return false end
    if s.empty then return true end
    if s.unknown then return false end
    local least=Smallest(group)
    if least==nil then return true end
    local size=LootedSize(slot)
    return size~=nil and size>least
end

-- The category of a Common or better item from its own values: nil for none or unknown. quality and classID go
-- through NS.SafeNumber (a secret reads as unknown); link and slot only feed the bag rule.
function V.Classify(link,quality,classID,subClassID,slot)
    quality,classID=NS.SafeNumber(quality),NS.SafeNumber(classID)
    if quality==nil or quality<1 or classID==nil then return nil end
    subClassID=NS.SafeNumber(subClassID)
    if classID==CONTAINER or classID==AMMO_CLASS then
        if type(link)=='string' and BagWorth(link,classID,subClassID,slot) then return 'bag' end
        return nil
    end
    if classID==RECIPE then return 'recipe' end
    if classID==CONSUMABLE then return subClassID~=nil and KEEP_CONSUMABLE[subClassID] and 'consumable' or nil end
    if classID==TRADE or classID==REAGENT then return 'trade' end
    return nil
end
-- A Loot Left Behind record (LevelingQoL.lua ReadSlot with the Loot Left Behind Window on).
function V.RecordCategory(e)
    if type(e)~='table' or e.qualityKnown~=true or e.quest==true or e.questSecret==true then return nil end
    return V.Classify(e.link,e.quality,e.classID,e.subClassID,nil)
end
-- A live loot slot (the loot window's row): the category, or nil for none, a currency, a quest item or an unknown.
-- GetLootSlotInfo returns texture, name, quantity, currencyID, quality, locked, isQuestItem, questID (LootFrame.lua:477).
function V.SlotCategory(slot)
    if NS.SafeNumber(slot)==nil then return nil end
    local info,linkFn,instant=_G.GetLootSlotInfo,_G.GetLootSlotLink,C_Item and C_Item.GetItemInfoInstant
    if type(info)~='function' or type(linkFn)~='function' or type(instant)~='function' then return nil end
    local ok,_,_,_,currency,quality,_,isQuest,questID=pcall(info,slot)
    if not ok or NS.IsSecret(currency) or NS.IsSecret(quality) or NS.IsSecret(isQuest) or NS.IsSecret(questID) then return nil end
    if currency~=nil or type(quality)~='number' or isQuest==true or (type(questID)=='number' and questID>0) then return nil end
    local lok,link=pcall(linkFn,slot)
    if not lok or NS.IsSecret(link) or type(link)~='string' then return nil end
    local iok,_,_,_,_,_,classID,subClassID=pcall(instant,link)
    if not iok or NS.IsSecret(classID) or classID==QUEST_CLASS then return nil end
    return V.Classify(link,quality,classID,subClassID,slot)
end
