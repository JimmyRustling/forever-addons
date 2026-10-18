if EUI_CLIENT_BLOCKED then return end
-- Class Supplies (build plan row C, CLASS_KITS engine E3, 2026-10-06): a compact strip of the
-- class's reagents and made items with their bag counts, colored when low or gone, and secure click-to-create for
-- warlock stones and mage conjures; the warlock's Soulstone timer, Soul Bag Full warning and equip stones. F4.CUT-1
-- (cut list K6, audit-2026-10-17/F4_CUT_LIST.md, approved by the player 2026-10-17): the low and none-left lane cues
-- are ToppedOff Forever's (CHARTER s3 step 3: it counts reagents, conjures and healthstones, with bank counts), so the
-- lane keeps only the warlock's Soul Bag Full and Soulstone Expired warnings. Only spells you know add an icon; a class with no supplies gets no frames, events or
-- option rows. Data (E1): Forever client tables, build 1.60.1.70205 (SpellReagents, SpellEffect
-- create-item, SpellName/NameSubtext): every spell and item ID below was checked there.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local S={}
NS.ClassStock=S
local DEFAULTS={enabled=false,size=28,spacing=3,orientation='horizontal',visibility='always',counts=true,dim=true,
    cues='auto',sound='none',shardLow=3,conjuredLow=6,soulTimer=true,bagWarn=true}
local CHOICES={orientation={horizontal=true,vertical=true},visibility={always=true,combat=true,nocombat=true,mouseover=true,low=true},
    cues={off=true,auto=true,ooc=true,rest=true,always=true},sound={none=true,raid=true,alarm=true,ready=true,tick=true}}
local LIMITS={size={18,48},spacing={0,12},shardLow={0,32},conjuredLow={0,40}}
local LOW_LIMIT={0,40}
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Text(v) return Plain(v) and type(v)=='string' and v~='' end
local function Table(v) return Plain(v) and type(v)=='table' end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b=pcall(fn,...)
    if ok and Plain(a) then return a,Plain(b) and b or nil end
end
local function Yes(v) return Plain(v) and v==true end
local function OutsideCombat() local v=Read(_G.InCombatLockdown);return Plain(v) and v==false end
local function Now() local n=Read(_G.GetTime);return Number(n) and n or 0 end
-- This exact rank (F4.SC-09, the kit's NS.SpellRankKnown): Resolve walks the ranks for the highest one learned;
-- KnownByName below covers a rank the list does not hold.
local function Known(id) return NS.SpellRankKnown(id)==true end
local function SpellName(id)
    local n=Read(C_Spell and C_Spell.GetSpellName,id)
    return Text(n) and n or nil
end
-- A rank Forever added that is not listed here: the name gives the highest learned rank.
local function KnownByName(id)
    local name=SpellName(id)
    if not name then return false end
    local info=Read(C_Spell and C_Spell.GetSpellInfo,name)
    return Table(info) and Number(info.spellID) and Known(info.spellID) or false
end

-------------------------------------------------------------------------------
-- Data: per class, in strip order. ranks = {spell, item} low to high (the item that rank makes
-- or uses); gate = spells that make the entry relevant; extra = more items that count; all =
-- count every rank's item (else only the highest known rank's); create = click casts the
-- highest known rank ('missing' = the highest whose item is not in the bags); group = which
-- threshold applies (stone and tool: warn only when none is left); def = per-item default.
-- Vendor Restock (Restock.lua, scenario review section 9): keep = the count the engine buys to
-- (only bought supplies have one; made items are never bought), buy = its per-reagent default,
-- oneTime = bought once, never again (Thieves' Tools). low is shared by the cue and the engine.
-------------------------------------------------------------------------------
S.SOUL_SHARD=6265
S.KITS={
    WARLOCK={
        {key='shards',label='Soul Shards',items={6265},group='shard',def=true,
            gate={1120,8288,8289,11675,697,1322007,691,712,6201,693,698,2362,6366,17877}},
        {key='healthstone',label='Healthstone',group='stone',def=true,all=true,create=true,
            ranks={{6201,5512},{6202,5511},{5699,5509},{11729,5510},{11730,9421}},
            extra={19004,19005,19006,19007,19008,19009,19010,19011,19012,19013}},
        {key='soulstone',label='Soulstone',group='stone',def=true,all=true,create=true,
            ranks={{693,5232},{20752,16892},{20755,16893},{20756,16895},{20757,16896}}},
        {key='spellstone',label='Spellstone',group='stone',def=false,all=true,create=true,equip=true,
            ranks={{2362,5522},{17727,13602},{17728,13603}}},
        {key='firestone',label='Firestone',group='stone',def=false,all=true,create=true,equip=true,
            ranks={{6366,1254},{17951,13699},{17952,13700},{17953,13701}}},
        {key='infernalStone',label='Infernal Stone',items={5565},gate={1122},group='reagent',def=false,low=1,keep=1,buy=false},
        {key='figurine',label='Demonic Figurine',items={16583},gate={18540},group='reagent',def=false,low=1,keep=1,buy=false},
    },
    SHAMAN={
        {key='ankh',label='Ankh',items={17030},gate={20608},group='reagent',def=true,low=1,keep=2,buy=true},
        {key='fishOil',label='Fish Oil',items={17058},gate={546},group='reagent',def=false,low=1,keep=5,buy=false},
        {key='fishScales',label='Shiny Fish Scales',items={17057},gate={131},group='reagent',def=false,low=1,keep=5,buy=false},
    },
    ROGUE={
        {key='flashPowder',label='Flash Powder',items={5140},gate={1856,1857,1285372},group='reagent',def=true,low=3,keep=10,buy=true},
        {key='blindingPowder',label='Blinding Powder',items={5530},gate={2094},group='reagent',def=true,low=2,keep=5,buy=true},
        {key='thievesTools',label="Thieves' Tools",items={5060},gate={1804},group='tool',def=false,keep=1,buy=false,oneTime=true},
        {key='thistleTea',label='Thistle Tea',items={7676},group='tool',def=false},
        -- ROG-NEW-2 (F8.ROG2): poison reagents, each shown once you know a recipe that uses it (gate). Recipes
        -- from the Forever client tables 1.60.1.70291 (SkillLineAbility skill line 40, SpellReagents; reference
        -- use; Wowhead Forever spell=8681). bundle: one grouped row per section (Poison Reagents, Buy Poison
        -- Reagents) with one shared Warn Below and Keep. Off by default, never bought until ticked (P4).
        {key='poisonEmptyVial',label='Empty Vial',items={3371},gate={8681,3420,5763},group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
        {key='poisonLeadedVial',label='Leaded Vial',items={3372},gate={2835,2837,8687,8691,8694,13220,13228},group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
        {key='poisonCrystalVial',label='Crystal Vial',items={8925},gate={11341,3421,11342,11343,11357,11358,11400,13229,13230,25347,439500,439503,439505,458822,1214168},
            group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
        {key='poisonDustOfDecay',label='Dust of Decay',items={2928},gate={8681,5763,8687,8694},group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
        {key='poisonEssenceOfPain',label='Essence of Pain',items={2930},gate={3420,5763,8694,13220,13228},group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
        {key='poisonDeathweed',label='Deathweed',items={5173},gate={2835,2837,11357,11358,13220,13228,13229,13230,25347,458822,1214168},group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
        {key='poisonDustOfDeterioration',label='Dust of Deterioration',items={8924},gate={8691,11341,11342,11343,11400,439503,439505},group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
        {key='poisonEssenceOfAgony',label='Essence of Agony',items={8923},gate={3421,11400,13229,13230,439500,439505,458822},group='reagent',bundle='poison',def=false,low=5,keep=20,buy=false},
    },
    MAGE={
        {key='water',label='Conjured Water',group='conjured',def=true,all=true,create=true,
            ranks={{5504,5350},{5505,2288},{5506,2136},{6127,3772},{10138,8077},{10139,8078},{10140,8079},{468766,231778}}},
        {key='food',label='Conjured Food',group='conjured',def=true,all=true,create=true,
            ranks={{587,5349},{597,1113},{990,1114},{6129,1487},{10144,8075},{10145,8076},{28612,22895}}},
        {key='manaGem',label='Mana Gem',group='stone',def=true,all=true,create='missing',
            ranks={{759,5514},{3552,5513},{10053,8007},{10054,8008}}},
        {key='teleportRune',label='Rune of Teleportation',items={17031},gate={3561,3562,3563,3565,3566,3567,1297659},group='reagent',def=true,low=2,keep=5,buy=true},
        {key='portalRune',label='Rune of Portals',items={17032},gate={10059,11416,11417,11418,11419,11420},group='reagent',def=false,low=2,keep=5,buy=false},
        {key='mageFeather',label='Light Feather',items={17056},gate={130},group='reagent',def=false,low=3,keep=10,buy=false},
        {key='arcanePowder',label='Arcane Powder',items={17020},gate={23028},group='reagent',def=true,low=5,keep=20,buy=true},
    },
    PALADIN={
        {key='divinity',label='Symbol of Divinity',items={17033},gate={19752},group='reagent',def=false,low=1,keep=1,buy=false},
        {key='kings',label='Symbol of Kings',items={21177},gate={25782,25890,25894,25895,25898,25916,25918},group='reagent',def=true,low=10,keep=40,buy=true},
    },
    PRIEST={
        -- Prayer of Fortitude 1 takes Holy Candles; rank 2, Spirit and Shadow Protection take Sacred.
        {key='candles',label='Candles',group='reagent',def=true,low=5,ranks={{21562,17028},{27683,17029},{27681,17029},{21564,17029}},keep=20,buy=true},
        {key='priestFeather',label='Light Feather',items={17056},gate={1706},group='reagent',def=false,low=2,keep=5,buy=false},
    },
    DRUID={
        -- Rebirth rank N takes exactly seed N.
        {key='seeds',label='Rebirth Seeds',group='reagent',def=true,low=1,ranks={{20484,17034},{20739,17035},{20742,17036},{20747,17037},{20748,17038}},keep=2,buy=true},
        {key='giftHerbs',label='Gift of the Wild Herbs',group='reagent',def=true,low=3,ranks={{21849,17021},{21850,17026}},keep=10,buy=true},
    },
}
S.SOULSTONE_RES={[20707]=true,[20762]=true,[20763]=true,[20764]=true,[20765]=true}
S.SOULSTONE_SECONDS=1800
local ITEM_DEFAULTS={}
for _,kit in pairs(S.KITS) do for _,e in ipairs(kit) do ITEM_DEFAULTS[e.key]=e.def end end
S.ITEM_DEFAULTS=ITEM_DEFAULTS

function NS.EllesmereClassStockSettings()
    if not Table(FHKEllesmereDB) then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.classStock
    if not Table(s) then s={};FHKEllesmereDB.classStock=s end
    for k,v in pairs(DEFAULTS) do
        local x=s[k]
        if type(v)=='boolean' then if not Plain(x) or type(x)~='boolean' then s[k]=v end
        elseif LIMITS[k] then if not Number(x) or x<LIMITS[k][1] or x>LIMITS[k][2] then s[k]=v end
        elseif CHOICES[k] then if not Text(x) or not CHOICES[k][x] then s[k]=v end end
    end
    if not Table(s.items) then s.items={} end
    for k,v in pairs(ITEM_DEFAULTS) do local x=s.items[k];if not Plain(x) or type(x)~='boolean' then s.items[k]=v end end
    -- Per-item Warn Below (S22): unset keeps the item's own default.
    if not Table(s.lows) then s.lows={} end
    for k,v in pairs(s.lows) do if ITEM_DEFAULTS[k]==nil or not Number(v) or v<LOW_LIMIT[1] or v>LOW_LIMIT[2] then s.lows[k]=nil end end
    if s.colors~=nil and not Table(s.colors) then s.colors=nil end
    if s.position~=nil and not Table(s.position) then s.position=nil end
    -- Low Supply Glow (patch 2 B6, agent M): None until a style is picked; set once, so a chosen
    -- Match Action Bars (stateGlowMatch=nil) sticks.
    if s.stateGlowType==nil then s.stateGlowMatch=false;s.stateGlowType=0 end
    return s
end
local function Class() local _,c=Read(_G.UnitClass,'player');return c end
S.Class=Class
function S.HasKit(class) return class~=nil and S.KITS[class]~=nil end
-- A bundle's members (ROG-NEW-2): every one, or only those a known recipe gates (known=true). Options-time only.
function S.Bundle(class,name,known)
    local out={}
    for _,e in ipairs(class and S.KITS[class] or {}) do
        if e.bundle==name and (not known or S.Resolve(e)) then out[#out+1]=e end
    end
    return out
end

-------------------------------------------------------------------------------
-- Resolve (on spell changes) and count (on bag changes): pure, testable.
-------------------------------------------------------------------------------
local function ItemCount(id)
    local fn=C_Item and C_Item.GetItemCount
    local n=Read(fn,id)
    if Number(n) then return n end
end
local function Equipped(id)
    local fn=C_Item and C_Item.IsEquippedItem or _G.IsEquippedItem
    return Yes(Read(fn,id))
end
-- One resolved entry: what to count, which item to show, what a click casts.
function S.Resolve(e)
    local top,topItem
    if e.ranks then
        for i=#e.ranks,1,-1 do if Known(e.ranks[i][1]) then top=i;break end end
        if not top and KnownByName(e.ranks[1][1]) then top=#e.ranks end
        if not top then return nil end
        topItem=e.ranks[top][2]
    elseif e.gate then
        local ok=false
        for _,id in ipairs(e.gate) do if Known(id) then ok=true;break end end
        if not ok then ok=KnownByName(e.gate[1]) end
        if not ok then return nil end
    end
    local r={entry=e,key=e.key,group=e.group,item=topItem or (e.items and e.items[1]),count=nil,state='unknown'}
    local list={}
    if e.items then for _,id in ipairs(e.items) do list[#list+1]=id end end
    if e.ranks then
        -- A higher rank made by another player counts too.
        if e.all then for i=1,#e.ranks do list[#list+1]=e.ranks[i][2] end
        else list[#list+1]=topItem end
    end
    if e.extra then for _,id in ipairs(e.extra) do list[#list+1]=id end end
    r.countItems=list
    if e.create and e.ranks then
        r.knownRanks={}
        for i=1,top do if Known(e.ranks[i][1]) then r.knownRanks[#r.knownRanks+1]=e.ranks[i] end end
        if #r.knownRanks==0 then r.knownRanks[1]=e.ranks[top] end
    end
    return r
end
function S.Entries(class,s)
    s=s or NS.EllesmereClassStockSettings()
    local out={}
    local kit=class and S.KITS[class]
    if not kit then return out end
    for _,e in ipairs(kit) do
        if s.items[e.key] then local r=S.Resolve(e);if r then out[#out+1]=r end end
    end
    return out
end
-- Warn below this count. Reagents: per item (S22: four Ankhs are plenty, ten Symbols of Kings
-- are not); shards and conjures: the group slider; stones and tools: only when none is left.
function S.Threshold(group,s,e)
    s=s or NS.EllesmereClassStockSettings()
    if group=='shard' then return s.shardLow
    elseif group=='reagent' then local v=e and Table(s.lows) and s.lows[e.key];return Number(v) and v or (e and e.low) or 1
    elseif group=='conjured' then return s.conjuredLow end
    return 1
end
-- Count, state (ok / low / none / unknown) and the create spell for one resolved entry.
function S.Count(r,s)
    local n=0
    for _,id in ipairs(r.countItems) do
        local c=ItemCount(id)
        if not c then r.count,r.state=nil,'unknown';return r end
        n=n+c
    end
    if r.entry.equip and n==0 then for _,id in ipairs(r.countItems) do if Equipped(id) then n=1;break end end end
    r.count=n
    local low=S.Threshold(r.group,s,r.entry)
    r.state=n==0 and 'none' or n<low and 'low' or 'ok'
    if r.knownRanks then
        local pick=r.knownRanks[#r.knownRanks]
        if r.entry.create=='missing' then
            for i=#r.knownRanks,1,-1 do local c=ItemCount(r.knownRanks[i][2]);if c==0 then pick=r.knownRanks[i];break end end
        end
        r.create=SpellName(pick[1]) or pick[1]
        if r.entry.create=='missing' then r.item=pick[2] end
    end
    return r
end
-- Bag room for shards (bag family bit 4 = soul bags): 'soul' when the soul bags are full,
-- 'full' when no bag can take a new shard, nil otherwise or when unreadable.
function S.BagState()
    local C=C_Container
    if not (C and C.GetContainerNumFreeSlots) then return nil end
    local soulBag,soulFree,normalFree=false,0,0
    for bag=0,(Number(_G.NUM_BAG_SLOTS) and _G.NUM_BAG_SLOTS or 4) do
        local free,family=Read(C.GetContainerNumFreeSlots,bag)
        if not Number(free) then return nil end
        family=Number(family) and family or 0
        if math.floor(family/4)%2==1 then soulBag=true;soulFree=soulFree+free
        elseif family==0 then normalFree=normalFree+free end
    end
    if soulFree==0 and normalFree==0 then return 'full' end
    if soulBag and soulFree==0 then return 'soul' end
    return nil
end

-------------------------------------------------------------------------------
-- Frames.
-------------------------------------------------------------------------------
local holder
local buttons,active,shown,activeByKey={},{},{},{}
local driver=CreateFrame('Frame')
local pending,enabled,cfg,class=false,false,nil,nil
local bagState
local resting,atVendor=false,false
local soldHere -- item ID set of the open vendor (nil: unknown or none)
local restUntil=0 -- Smart: bought-reagent cues show for 10 s after entering rest (S23)
local soul -- {expires, target}
local previewUntil=0
local laneShown,lastState={},{}
local Flush
local function Font(fs,size)
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE')
end
local function Color(key)
    local c=cfg and Table(cfg.colors) and cfg.colors[key]
    if Table(c) and Number(c[1]) and Number(c[2]) and Number(c[3]) then return c[1],c[2],c[3] end
    local C=NS.Colours or {}
    c=key=='low' and (C.caution or {1,.82,0}) or key=='none' and (C.danger or {1,.3,.25}) or key=='full' and (C.worry or {1,.5,.25})
        or key=='timer' and (C.happy or {.30,.85,.30}) or (C.text or {.96,.945,.925})
    return c[1],c[2],c[3]
end
S.Color=function(key) return Color(key) end
local function SetBorder(border,r,g,b,a) if border and type(border.SetColor)=='function' then border:SetColor(r,g,b,a) end end
local itemNames={}
local function ItemName(r)
    -- Only rank-matched reagents (seeds, candles, herbs) name the item; the rest keep their label.
    if not (r.entry.ranks and not r.entry.all) then return r.entry.label end
    local id=r.item
    if id and itemNames[id] then return itemNames[id] end
    local n=id and Read(C_Item and C_Item.GetItemNameByID,id)
    if Text(n) then itemNames[id]=n;return n end
    return r.entry.label
end
local function Position()
    if not holder or not OutsideCombat() then pending=true;return end
    local p=NS.EllesmereClassStockSettings().position
    local valid=Table(p) and Text(p.point) and POINTS[p.point] and Text(p.relPoint) and POINTS[p.relPoint] and Number(p.x) and Number(p.y)
    holder:ClearAllPoints()
    holder:SetPoint(valid and p.point or 'CENTER',UIParent,valid and p.relPoint or 'CENTER',valid and p.x or 260,valid and p.y or -200)
end
local function Hover(frame)
    frame:HookScript('OnEnter',function() if cfg and cfg.visibility=='mouseover' and holder then holder:SetAlpha(1) end end)
    frame:HookScript('OnLeave',function()
        if cfg and cfg.visibility=='mouseover' and holder and not holder:IsMouseOver() and Now()>=previewUntil then holder:SetAlpha(0) end
    end)
end
local function Build()
    if holder then return end
    holder=CreateFrame('Frame','FHKEllesmereClassStock',UIParent,'SecureHandlerStateTemplate')
    holder:SetSize(28,28);holder:SetFrameStrata('MEDIUM');holder:EnableMouse(true);Hover(holder)
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmereClassStock',label='Class Supplies',group='Quality of Life',order=623,noResize=true,
            getFrame=function() return holder end,getSize=function() return holder:GetWidth(),holder:GetHeight() end,
            isHidden=function() return not enabled end,
            savePos=function(_,point,relPoint,x,y) if Text(point) and POINTS[point] and Text(relPoint) and POINTS[relPoint] and Number(x) and Number(y) then NS.EllesmereClassStockSettings().position={point=point,relPoint=relPoint,x=x,y=y};Position() end end,
            loadPos=function() return NS.EllesmereClassStockSettings().position end,
            clearPos=function() NS.EllesmereClassStockSettings().position=nil;Position() end,applyPos=Position
        })},'ForeverRefinements')
    end
end
local function Tooltip(self)
    local r=self.entry
    if not r or not GameTooltip then return end
    GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
    if r.item and type(GameTooltip.SetItemByID)=='function' then pcall(GameTooltip.SetItemByID,GameTooltip,r.item)
    else GameTooltip:SetText(r.entry.label,1,1,1,1,true) end
    if r.create and OutsideCombat() then GameTooltip:AddLine('Click: '..tostring(r.create),.6,.8,1) end
    if r.key=='soulstone' and soul and soul.expires>Now() then
        GameTooltip:AddLine(('Soulstone on %s: %d min'):format(soul.target or 'someone',math.ceil((soul.expires-Now())/60)),Color('timer'))
    end
    GameTooltip:Show()
end
local function Button(i)
    if buttons[i] then return buttons[i] end
    local b=CreateFrame('Button','FHKEllesmereClassStockButton'..i,holder,'SecureActionButtonTemplate')
    b:RegisterForClicks('AnyUp');b:SetAttribute('useOnKeyDown',false) -- act on the release (F1R-13, see AspectBar.lua)
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints(b);b.icon:SetTexCoord(.08,.92,.08,.92)
    b.border=Read(EUI.MakeBorder,b,0,0,0,1)
    b.count=b:CreateFontString(nil,'OVERLAY');Font(b.count,11);b.count:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',-1,2)
    b.timer=b:CreateFontString(nil,'OVERLAY');Font(b.timer,10);b.timer:SetPoint('TOP',b,'TOP',0,-2)
    -- The glow host is made here, out of combat, so a glow in combat only shows or hides it.
    if NS.EllesmereGlowHost then NS.EllesmereGlowHost(b) end
    b:HookScript('OnEnter',Tooltip)
    b:HookScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
    Hover(b)
    buttons[i]=b
    return b
end
local function Attributes(b,r)
    local want=r and r.create or nil
    if b.castAttr==want and b.castSet then return end
    if want then b:SetAttribute('type','spell');b:SetAttribute('spell',want)
    else b:SetAttribute('type',nil);b:SetAttribute('spell',nil) end
    b.castAttr,b.castSet=want,true
end
local function VisibilityDriver()
    local v=cfg.visibility
    if v=='combat' then return '[combat] show; hide' end
    if v=='nocombat' then return '[combat] hide; show' end
    return 'show'
end
-- Which resolved entries get an icon: all, or with Only When Low those not ok (preview: all).
local function Showing()
    local out={}
    local all=cfg.visibility~='low' or Now()<previewUntil
    for _,r in ipairs(active) do if all or r.state=='low' or r.state=='none' then out[#out+1]=r end end
    return out
end
local function Signature(list)
    local t={}
    for i,r in ipairs(list) do t[i]=r.key..'='..tostring(r.create) end
    return table.concat(t,';')
end
local laidOut
function S.Layout()
    if not holder or not cfg then pending=true;return end
    -- Secure buttons: new icons, sizes and click spells wait for combat to end; counts still paint.
    if not OutsideCombat() then pending=true;S.Paint();return end
    pending=false
    shown=Showing()
    laidOut=Signature(shown)
    local size,gap=cfg.size,cfg.spacing
    for i,r in ipairs(shown) do
        local b=Button(i);b.entry=r;Attributes(b,r)
        b:SetSize(size,size)
        b:ClearAllPoints()
        b:SetPoint('TOPLEFT',holder,'TOPLEFT',cfg.orientation=='horizontal' and (i-1)*(size+gap) or 0,cfg.orientation=='vertical' and -(i-1)*(size+gap) or 0)
        b:Show()
    end
    for i=#shown+1,#buttons do buttons[i].entry=nil;Attributes(buttons[i],nil);buttons[i]:Hide() end
    local long=math.max(1,#shown)*size+math.max(0,#shown-1)*gap
    holder:SetSize(cfg.orientation=='horizontal' and long or size,cfg.orientation=='vertical' and long or size)
    if type(RegisterStateDriver)=='function' then RegisterStateDriver(holder,'visibility',#shown>0 and VisibilityDriver() or 'hide')
    else holder:SetShown(#shown>0) end
    holder:SetAlpha((cfg.visibility=='mouseover' and Now()>=previewUntil) and 0 or 1)
    if NS.ApplyEllesmereIconStyle then local st=NS.EllesmereIconStyle(cfg);for _,b in ipairs(buttons) do NS.ApplyEllesmereIconStyle(b,st) end end
    if NS.ApplyEllesmereTextStyle then local cs,ts=NS.EllesmereTextStyle(cfg,'count',11),NS.EllesmereTextStyle(cfg,'timer',10)
        for _,b in ipairs(buttons) do NS.ApplyEllesmereTextStyle(b.count,cs);NS.ApplyEllesmereTextStyle(b.timer,ts) end
    end
    -- Pushed / Highlight Type (Ellesmere's action bar choices; default Match Action Bars).
    for _,b in ipairs(buttons) do b.glowSig=nil;if NS.ApplyEllesmereButtonFeel then NS.ApplyEllesmereButtonFeel(b,cfg) end end
    Position()
    S.Paint()
end
local function TimerText(left)
    if left>=60 then return math.ceil(left/60)..'m' end
    return math.max(0,math.floor(left))..'s'
end
function S.Paint()
    if not enabled or not holder or not cfg then return end
    local now=Now()
    for _,b in ipairs(buttons) do
        -- Spells learned in combat: the button keeps its old entry, the count comes from the new one.
        local r=b.entry and activeByKey[b.entry.key] or b.entry
        if r and b:IsShown() then
            local icon=r.item and Read(C_Item and C_Item.GetItemIconByID,r.item)
            if b.iconID~=icon then b.iconID=icon;b.icon:SetTexture(icon) end
            local st=r.state
            local edge=(st=='low' or st=='none') and st or nil
            -- Soul Shards: no room for new shards colors the edge too (red when no bag has room).
            if not edge and r.key=='shards' and bagState then edge=bagState=='full' and 'none' or 'full' end
            local br,bg,bb=.25,.25,.28
            if edge then br,bg,bb=Color(edge) end
            SetBorder(b.border,br,bg,bb,1)
            -- Low Supply Glow: low or none left (the gold and red edges).
            local glow=st=='low' or st=='none'
            local sig=glow and 'on' or 'off'
            if NS.ApplyEllesmereGlow and b.glowSig~=sig then b.glowSig=sig;NS.ApplyEllesmereGlow(b,cfg,'stateGlow',cfg.size,cfg.size,glow,'icon') end
            local tr,tg,tb=Color((st=='low' or st=='none') and st or 'ok')
            if type(b.count.SetTextColor)=='function' then b.count:SetTextColor(tr,tg,tb,1) end
            b.count:SetText(cfg.counts and (r.count and tostring(r.count) or '?') or '')
            if type(b.icon.SetDesaturated)=='function' then b.icon:SetDesaturated(cfg.dim and st=='none') end
            local timer=''
            if r.key=='soulstone' and soul and soul.expires>now then
                timer=TimerText(soul.expires-now)
                if type(b.timer.SetTextColor)=='function' then b.timer:SetTextColor(Color('timer')) end
            end
            b.timer:SetText(timer)
        end
    end
end

-------------------------------------------------------------------------------
-- Warning-lane cues.
-------------------------------------------------------------------------------
local function InCombat() return not OutsideCombat() end
-- Smart (default, lead review 2026-10-06): a bought reagent warns only where it can be bought
-- (resting or at a vendor), so a rogue without Flash Powder is not nagged across the zone; what
-- the player makes or farms (stones, conjures, shards) warns whenever out of combat.
local function Bought(group) return group=='reagent' or group=='tool' end
-- Does the open vendor sell this supply? (S23: "No Flash Powder" at the armorer helps nobody.)
local function SoldHere(r)
    if not soldHere or not r then return false end
    for _,id in ipairs(r.countItems or {}) do if soldHere[id] then return true end end
    return false
end
S.SoldHere=SoldHere
function S.CueWindow(group,r)
    if not cfg or cfg.cues=='off' then return false end
    -- Never while the player cannot act: dead, on a taxi or in a vehicle; made items also while mounted (S2, S25).
    if NS.EllesmereAway and NS.EllesmereAway(Bought(group) and 'bought' or 'made') then return false end
    if cfg.cues=='always' then return true end
    if InCombat() then return false end
    if cfg.cues=='rest' then return resting or atVendor end
    if cfg.cues=='auto' and Bought(group) then
        if atVendor then return r==nil or SoldHere(r) end
        return resting and Now()<restUntil
    end
    return true
end
local function Lane(key,text,colourKey,sound)
    if not NS.ShowEllesmereWarning then return end
    local r,g,b=Color(colourKey)
    NS.ShowEllesmereWarning(key,text,{r,g,b},true,false,sound)
    laneShown[key]=true
end
local function Unlane(key)
    if laneShown[key] then laneShown[key]=nil;if NS.HideEllesmereWarning then NS.HideEllesmereWarning(key) end end
end
local function HideAllCues() for key in pairs(laneShown) do Unlane(key) end end
S.HideAllCues=HideAllCues
function S.Cues()
    if not enabled or not cfg then HideAllCues();return end
    local want={}
    -- F4.CUT-1 (cut list K6): no per-supply No / Low / Buy here line (ToppedOff's); the strip still colours them.
    for _,r in ipairs(active) do
        if r.key=='shards' and cfg.bagWarn and bagState then
            want.classStock_bags=bagState=='full' and {'Bags Full - No Room for Shards','none','shard'} or {'Soul Bag Full','full','shard'}
        end
    end
    if soul and soul.expired and cfg.soulTimer then want.classStock_soulExpired={'Soulstone Expired','none','stone'} end
    -- A problem sounds once when it is first shown; it sounds again only after it was solved.
    for key in pairs(lastState) do if not want[key] then lastState[key]=nil end end
    for key in pairs(laneShown) do local w=want[key];if not w or not S.CueWindow(w[3],w[4]) then Unlane(key) end end
    -- One sound per refresh, through the lane (S1): a module choice of None keeps the lane's own sound.
    local sound=cfg.sound~='none' and cfg.sound or nil
    for key,w in pairs(want) do
        if S.CueWindow(w[3],w[4]) then
            local new=lastState[key]~=w[2]
            lastState[key]=w[2]
            Lane(key,w[1],w[2],new and sound or nil)
            if new then sound=nil end
        end
    end
end

-------------------------------------------------------------------------------
-- Soulstone on someone: the cast of Soulstone Resurrection (the item's spell) starts a 30
-- minute timer named after the target from UNIT_SPELLCAST_SENT. No combat log on Forever, so
-- an early use (the target died and took it) is not seen; a new Soulstone replaces the timer.
-------------------------------------------------------------------------------
local ticker
local sentTarget,sentGUID
local function SaveSoul()
    if not Table(FHKEllesmereDB) then return end
    FHKEllesmereDB.classStockSoulstone=soul and not soul.expired and {expires=soul.expires,target=soul.target} or nil
end
local function LoadSoul()
    local v=Table(FHKEllesmereDB) and FHKEllesmereDB.classStockSoulstone
    soul=nil
    if Table(v) and Number(v.expires) then
        local left=v.expires-Now()
        -- GetTime restarts with the computer: a timer further away than 30 minutes is stale.
        if left>0 and left<=S.SOULSTONE_SECONDS then soul={expires=v.expires,target=Text(v.target) and v.target or nil} end
    end
    if not soul and Table(FHKEllesmereDB) then FHKEllesmereDB.classStockSoulstone=nil end
end
local function StopTicker() if ticker then ticker:Cancel();ticker=nil end end
local function Tick()
    if not enabled or not soul then StopTicker();return end
    local now=Now()
    if soul.expired then
        if now>=soul.expiredUntil then soul=nil;StopTicker();S.Cues() end
        return
    end
    if now>=soul.expires then
        soul.expired=true;soul.expiredUntil=now+20;SaveSoul();S.Cues()
    end
    S.Paint()
end
S.Tick=Tick
local function StartTicker()
    if ticker or not (C_Timer and C_Timer.NewTicker) then return end
    ticker=C_Timer.NewTicker(1,Tick)
end
function S.Soulstone() return soul end
local function SoulActive() return enabled and cfg and cfg.soulTimer and class=='WARLOCK' end

-------------------------------------------------------------------------------
-- Events: coalesced to one refresh per frame.
-------------------------------------------------------------------------------
local queued,dirtySpells=false,false
local function Queue(spells)
    if spells then dirtySpells=true end
    if queued then return end
    queued=true
    if C_Timer and C_Timer.After then C_Timer.After(0,function() Flush() end) else Flush() end
end
function Flush()
    queued=false
    if not enabled then return end
    local relayout=false
    if dirtySpells then
        dirtySpells=false
        active=S.Entries(class,cfg)
        activeByKey={};for _,r in ipairs(active) do activeByKey[r.key]=r end
        relayout=true
    end
    for _,r in ipairs(active) do S.Count(r,cfg) end
    bagState=nil
    if class=='WARLOCK' and cfg.bagWarn then
        for _,r in ipairs(active) do if r.key=='shards' then bagState=S.BagState() end end
    end
    if relayout or pending or Signature(Showing())~=laidOut then S.Layout() else S.Paint() end
    S.Cues()
end
S.Flush=function() Flush() end
local AWAY_EVENTS={PLAYER_DEAD=true,PLAYER_ALIVE=true,PLAYER_UNGHOST=true,PLAYER_CONTROL_LOST=true,PLAYER_CONTROL_GAINED=true,
    PLAYER_MOUNT_DISPLAY_CHANGED=true,UNIT_ENTERED_VEHICLE=true,UNIT_EXITED_VEHICLE=true}
-- The open vendor's stock, as item IDs. Unreadable means unknown (no "Buy here").
function S.ReadMerchant()
    local n=Read(_G.GetMerchantNumItems)
    if not Number(n) then soldHere=nil;return end
    local set={}
    for i=1,math.min(n,200) do local id=Read(_G.GetMerchantItemID,i);if Number(id) then set[id]=true end end
    soldHere=set
end
-- Smart: entering rest shows the bought-reagent cues for 10 s, then the icon carries it.
function S.RestWindow()
    restUntil=Now()+10
    if C_Timer and C_Timer.After then C_Timer.After(10.1,function() if enabled then S.Cues() end end) end
end
-- Payloads: SENT (unit, target, castGUID, spellID); SUCCEEDED (unit, castGUID, spellID).
function S.OnEvent(_,event,unit,a,b,c)
    if not enabled then
        -- Turned off in combat: finish hiding the secure strip once combat ends.
        if event=='PLAYER_REGEN_ENABLED' and pending then NS.SyncEllesmereClassStock() end
        return
    end
    if event=='UNIT_SPELLCAST_SENT' then
        if unit~='player' or not SoulActive() or not Number(c) or not S.SOULSTONE_RES[c] then return end
        -- The target name can be restricted: then the timer runs without a name.
        sentTarget=Text(a) and a or nil
        sentGUID=Text(b) and b or nil
        return
    end
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        if unit~='player' or not SoulActive() or not Number(b) or not S.SOULSTONE_RES[b] then return end
        local target=(sentGUID==nil or (Text(a) and a==sentGUID)) and sentTarget or nil
        soul={expires=Now()+S.SOULSTONE_SECONDS,target=target}
        sentTarget,sentGUID=nil,nil
        SaveSoul();StartTicker();S.Cues();S.Paint()
        return
    end
    if event=='PLAYER_UPDATE_RESTING' then
        local was=resting
        resting=Yes(Read(_G.IsResting))
        if resting and not was then S.RestWindow() end
    elseif event=='MERCHANT_SHOW' then atVendor=true;S.ReadMerchant()
    -- Later updates (a purchase, a junk sale) re-read only while the list is still empty (suite review SQ-14).
    elseif event=='MERCHANT_UPDATE' then atVendor=true;if not soldHere or next(soldHere)==nil then S.ReadMerchant() end
    elseif event=='MERCHANT_CLOSED' then atVendor=false;soldHere=nil
    elseif AWAY_EVENTS[event] then
        -- Taxi and mount state settles a moment after the event.
        S.Cues();if C_Timer and C_Timer.After then C_Timer.After(.5,function() if enabled then S.Cues() end end) end;return
    elseif event=='PLAYER_REGEN_DISABLED' then S.Cues();return
    elseif event=='PLAYER_REGEN_ENABLED' then
        if not holder then NS.SyncEllesmereClassStock();return end
        if pending then S.Layout() end
        S.Cues();return
    end
    Queue(event=='SPELLS_CHANGED' or event=='PLAYER_ENTERING_WORLD')
end
driver:SetScript('OnEvent',S.OnEvent)
function S.State() return {holder=holder,buttons=buttons,active=active,shown=shown,enabled=enabled,pending=pending,driver=driver,
    ticker=ticker,laneShown=laneShown,bagState=bagState} end

-- Preview (eye): every supply icon shows for a few seconds, wherever the strip is.
function NS.PreviewEllesmereClassStock()
    if not holder or not enabled then return end
    previewUntil=Now()+3
    if OutsideCombat() then S.Layout();holder:Show();holder:SetAlpha(1) end
    if C_Timer and C_Timer.After then C_Timer.After(3.1,function() if OutsideCombat() and enabled then S.Layout() end end) end
end

-- The eye's off switch; a changed option (the sync below) ends the preview too.
function NS.EndEllesmereClassStockPreview()
    if Now()>=previewUntil then return end
    previewUntil=0
    if enabled and holder and OutsideCombat() then S.Layout() end
end
function NS.SyncEllesmereClassStock()
    previewUntil=0
    cfg=NS.EllesmereClassStockSettings()
    class=Class()
    enabled=cfg.enabled==true and S.HasKit(class)
    driver:UnregisterAllEvents()
    if not enabled then
        StopTicker();HideAllCues()
        active,activeByKey={},{}
        if holder and OutsideCombat() then
            pending=false
            if type(UnregisterStateDriver)=='function' then UnregisterStateDriver(holder,'visibility') end
            holder:Hide()
        elseif holder then pending=true;driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
        return
    end
    -- F4.CUT-1 (cut list K6): only the warlock's two lane warnings are left (made or farmed, never bought), so only a
    -- warlock on Resting or at a Vendor watches resting and merchants; every other class registers no cue event.
    local warns=class=='WARLOCK' and cfg.cues~='off'
    local where=warns and cfg.cues=='rest'
    if not where then resting,atVendor,soldHere=false,false,nil end
    -- Turned on in combat: the secure strip is built once combat ends.
    if not holder and not OutsideCombat() then pending=true;driver:RegisterEvent('PLAYER_REGEN_ENABLED');return end
    Build()
    for _,event in ipairs({'PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','SPELLS_CHANGED','PLAYER_ENTERING_WORLD','BAG_UPDATE_DELAYED'}) do driver:RegisterEvent(event) end
    if where then
        for _,event in ipairs({'PLAYER_UPDATE_RESTING','MERCHANT_SHOW','MERCHANT_UPDATE','MERCHANT_CLOSED'}) do driver:RegisterEvent(event) end
        local was=resting
        resting=Yes(Read(_G.IsResting))
        if resting and not was then S.RestWindow() end
    end
    -- Away changes (dead, taxi, mount, vehicle) re-check the cues; never while warnings are off.
    if warns then
        for event in pairs(AWAY_EVENTS) do
            if event:find('^UNIT_') then if driver.RegisterUnitEvent then driver:RegisterUnitEvent(event,'player') end
            elseif not (C_EventUtils and C_EventUtils.IsEventValid and Read(C_EventUtils.IsEventValid,event)==false) then driver:RegisterEvent(event) end
        end
    end
    if class=='WARLOCK' then
        if cfg.items.spellstone or cfg.items.firestone then driver:RegisterEvent('PLAYER_EQUIPMENT_CHANGED') end
        if cfg.soulTimer and driver.RegisterUnitEvent then
            driver:RegisterUnitEvent('UNIT_SPELLCAST_SENT','player');driver:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED','player')
        end
    end
    if SoulActive() then
        if not soul then LoadSoul() end
        if soul then StartTicker() end
    else StopTicker() end
    dirtySpells=true
    Flush()
end

-- Live page preview (Class Kit tab header, patch 2 agent M): your class's supplies as configured,
-- with sample counts (plenty, low, none). Nothing live is touched.
-- FDK-7 part 2 (batch-2 /fdk all B2-5): one box and three icons for every build, made once; a build moves
-- the box to the newest host (cf. RU-01) and repaints.
local pv -- {box, icons}
local function PreviewIcon(box)
    local f=CreateFrame('Frame',nil,box)
    f.icon=f:CreateTexture(nil,'ARTWORK');f.icon:SetAllPoints(f);f.icon:SetTexCoord(.08,.92,.08,.92)
    f.border=Read(EUI.MakeBorder,f,0,0,0,1)
    local fs=f:CreateFontString(nil,'OVERLAY')
    local path=Read(EUI.GetFontPath,'extras')
    fs:SetFont(Text(path) and path or 'Fonts\\FRIZQT__.TTF',11,'OUTLINE');fs:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',-1,2)
    f.count=fs
    return f
end
-- Click-to-scroll (G-NEW-7 5.3): the icons lead to the master row on the Class Kit tab.
local PREVIEW_MAP={classSupplies={'CLASS SUPPLIES','Class Supplies'}}
local STATES={{'ok',12},{'low',2},{'none',0}}
function NS.BuildEllesmereClassStockPreview(parent,width)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local kit=S.KITS[Class() or '']
    if not kit then return 0 end
    local owner=NS.PreviewOwner and NS.PreviewOwner('classSupplies','icons',PREVIEW_MAP)
    if owner then NS.PreviewPaintBegin(owner,parent) end
    local s=NS.EllesmereClassStockSettings()
    local st=NS.EllesmereIconStyle and NS.EllesmereIconStyle(s)
    if not pv then pv={box=CreateFrame('Frame',nil,parent),icons={}}
    elseif pv.box:GetParent()~=parent then pv.box:SetParent(parent) end
    local box=pv.box
    local horizontal=s.orientation~='vertical'
    local n=0
    for _,e in ipairs(kit) do if n<3 and s.items[e.key]~=false then
        n=n+1
        local state=STATES[n]
        local item=e.items and e.items[1] or e.ranks and e.ranks[1] and e.ranks[1][2]
        local icon=item and Read(C_Item and C_Item.GetItemIconByID,item)
        local br,bg,bb=.25,.25,.28
        if state[1]~='ok' then local saved=cfg;cfg=s;br,bg,bb=Color(state[1]);cfg=saved end
        local f=pv.icons[n] or PreviewIcon(box);pv.icons[n]=f
        f:SetSize(s.size,s.size)
        f.icon:SetTexture((Number(icon) or Text(icon)) and icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
        if st and NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(f,st) end
        if f.border and type(f.border.SetColor)=='function' then f.border:SetColor(br,bg,bb,1) end
        f:ClearAllPoints()
        f:SetPoint('TOPLEFT',box,'TOPLEFT',horizontal and (n-1)*(s.size+s.spacing) or 0,horizontal and 0 or -(n-1)*(s.size+s.spacing))
        if f.icon.SetDesaturated then f.icon:SetDesaturated(s.dim and state[1]=='none') end
        local t=f.count
        if s.counts then
            t:SetText(tostring(state[2]))
            if NS.ApplyEllesmereTextStyle and NS.EllesmereTextStyle then NS.ApplyEllesmereTextStyle(t,NS.EllesmereTextStyle(s,'count',11)) end
            if type(t.SetTextColor)=='function' then local saved=cfg;cfg=s;t:SetTextColor(Color(state[1]));cfg=saved end
            t:Show()
        else t:Hide() end
        f:Show()
    end end
    for i=n+1,#pv.icons do pv.icons[i]:Hide() end
    n=math.max(1,n)
    local long=n*s.size+(n-1)*s.spacing
    local w,h=horizontal and long or s.size,horizontal and s.size or long
    box:SetSize(w,h);box:ClearAllPoints();box:SetPoint('CENTER',parent,'CENTER',0,0);box:Show()
    if owner then NS.PreviewHit(owner,box,'classSupplies');NS.PreviewPaintEnd(owner) end
    return h+20,w
end
-- The Class Kit tab header: Class Buffs and Class Supplies side by side (Weapon Enchants retired, F4.CUT-1), each as
-- configured (only the ones your class has). For the class row's Class Kit tab (A9 grouping).
-- FDK-7 part 2: the three slots are made once and reattached to the header (Ellesmere detaches a header's
-- children before it rebuilds it, cf. RU-01); each build hides a slot's last drawing, then its builder
-- draws again (a builder that reuses its box shows it again; the page registers this header as rebuild).
local kitSlots={}
function NS.BuildEllesmereClassKitPreview(parent,width)
    if type(parent)~='table' or not parent.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local parts={}
    for i,fn in ipairs({NS.BuildEllesmereClassBuffsPreview,NS.BuildEllesmereClassStockPreview}) do
        if type(fn)=='function' then
            local slot=kitSlots[i]
            if not slot then slot=CreateFrame('Frame',nil,parent);kitSlots[i]=slot
            elseif slot:GetParent()~=parent then slot:SetParent(parent) end
            if type(slot.GetChildren)=='function' then for _,c in ipairs({slot:GetChildren()}) do c:Hide() end end
            slot:Show()
            local ok,h,w=pcall(fn,slot,width)
            if ok and Number(h) and h>0 then parts[#parts+1]={slot=slot,h=h,w=Number(w) and w or 60} else slot:Hide() end
        end
    end
    if #parts==0 then return 0 end
    local gap,total,maxH=40,0,0
    for _,p in ipairs(parts) do total=total+p.w;maxH=math.max(maxH,p.h) end
    total=total+gap*(#parts-1)
    local x=-total/2
    for _,p in ipairs(parts) do
        -- Top-anchored where centring put them, so a hint line under the header never overlaps them (G-NEW-7 5.5).
        p.slot:SetSize(p.w,maxH);p.slot:ClearAllPoints();p.slot:SetPoint('TOPLEFT',parent,'TOP',x,0);x=x+p.w+gap
    end
    return maxH
end

-------------------------------------------------------------------------------
-- Options: Warnings > CLASS SUPPLIES.
-------------------------------------------------------------------------------
local GROUP_ROWS={shard={'shardLow','Low Soul Shards Below','Soul Shards under this count turn the icon gold. 0 turns it only when none are left.'},
    conjured={'conjuredLow','Low Food And Water Below','Conjured food or water under this count turns the icon gold. 0 turns it only when none are left.'}}
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
local TIPS={['Show Counts']='Shows how many of each supply you carry.',
    ['Gray Out When None']='Supplies you have none of are grayed out.',
    ['Supply Warning Sound']='The sound a Soul Bag Full or Soulstone Expired warning plays.',
    ['Warn Below']='The icon turns gold when you carry fewer than this (Vendor Restock buys up to it).'}
function NS.AddEllesmereClassStockOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    local cls=Class()
    local kit=cls and S.KITS[cls]
    if not kit then return end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='Class Supplies'},{type='label',text='Supplies Visibility'})
        if cls=='WARLOCK' then Row({type='label',text='Supply Warnings'},{type='label',text='Supply Warning Sound'}) end
        if #S.Bundle(cls,'poison')>0 then Row({type='label',text='Poison Reagents'},{type='label',text='Reagent Warn Below'}) end
        Row({type='label',text='Supplies Border Size'},{type='label',text='Supplies Icon Zoom'})
        Row({type='label',text='Supplies Border Style'},{type='label',text='Supplies Opacity %'})
        Row({type='label',text='Supplies Frame Strata'},{type='label',text='Show Supplies Tooltip On Hover'})
        Row({type='label',text='Supply Count Text Color'},{type='label',text='Supply Timer Text Color'})
        Row({type='label',text='Low Supply Glow'},{type='label',text='Pushed Type'})
        Row({type='label',text='Highlight Type'},{type='label',text='Supply Icons Interactions Color'})
        Row({type='label',text='Class Colored Supply Icons Interactions'},{type='label',text='Reset Class Supplies'})
        return
    end
    local function Settings() return NS.EllesmereClassStockSettings() end
    local function Off() return not Settings().enabled end
    local function Set(k,v)
        if LIMITS[k] then if not Number(v) or v<LIMITS[k][1] or v>LIMITS[k][2] then return end
        elseif CHOICES[k] then if not Text(v) or not CHOICES[k][v] then return end
        elseif type(DEFAULTS[k])=='boolean' then if not Plain(v) or type(v)~='boolean' then return end
        else return end
        Settings()[k]=v;NS.SyncEllesmereClassStock()
    end
    local function Swatch(key,text)
        return {tooltip=text,hasAlpha=false,getValue=function()
            local saved=cfg;cfg=Settings();local r,g,b=Color(key);cfg=saved;return r,g,b,1
        end,setValue=function(r,g,b)
            if not Number(r) or not Number(g) or not Number(b) or r<0 or r>1 or g<0 or g>1 or b<0 or b>1 then return end
            local s=Settings();s.colors=Table(s.colors) and s.colors or {};s.colors[key]={r,g,b}
            if enabled then cfg=s;S.Paint();S.Cues() end
        end}
    end
    local warlock=cls=='WARLOCK'
    local master={type='toggle',text='Class Supplies',
        tooltip='A strip of your class reagents and made items with their bag counts: gold when low, red when none. Only spells you know add an icon. Warlock stones and mage conjures create on click (out of combat changes only).',
        getValue=function() return Settings().enabled end,setValue=function(v) Set('enabled',v) end}
    master.swatches={Swatch('ok','Count Color'),Swatch('low','Low Color'),Swatch('none','None Left Color')}
    if warlock then master.swatches[#master.swatches+1]=Swatch('full','Soul Bag Full Color');master.swatches[#master.swatches+1]=Swatch('timer','Soulstone Timer Color') end
    master.preview={tip='Preview the strip',show=NS.PreviewEllesmereClassStock,hide=NS.EndEllesmereClassStockPreview,duration=3,disabled=Off,disabledTooltip='Class Supplies'}
    master.cog={title='Class Supplies Layout',disabled=Off,disabledTooltip='Class Supplies',rows={
        {type='slider',label='Icon Size',min=18,max=48,step=1,get=function() return Settings().size end,set=function(v) Set('size',v) end},
        {type='slider',label='Spacing',min=0,max=12,step=1,get=function() return Settings().spacing end,set=function(v) Set('spacing',v) end},
        {type='dropdown',label='Orientation',values={horizontal='Horizontal',vertical='Vertical'},order={'horizontal','vertical'},
            get=function() return Settings().orientation end,set=function(v) Set('orientation',v) end},
        {type='toggle',label='Show Counts',get=function() return Settings().counts end,set=function(v) Set('counts',v) end},
        {type='toggle',label='Gray Out When None',get=function() return Settings().dim end,set=function(v) Set('dim',v) end}}}
    Row(master,{type='dropdown',text='Supplies Visibility',values={always='Always',combat='In Combat',nocombat='Out of Combat',mouseover='Mouseover',low='Only When Low'},
        order={'always','combat','nocombat','mouseover','low'},disabled=Off,disabledTooltip='Class Supplies',
        tooltip='Only When Low shows just the supplies that are low or gone (the strip updates out of combat).',
        getValue=function() return Settings().visibility end,setValue=function(v) Set('visibility',v) end})
    -- F4.CUT-1 (cut list K6): the low and none-left lane lines are ToppedOff's; the lane keeps the warlock's Soul Bag Full
    -- and Soulstone Expired warnings, so only a warlock gets the warning rows.
    local function CuesOff() return Off() or Settings().cues=='off' end
    if warlock then
    Row({type='dropdown',text='Supply Warnings',values={off='Off',auto='Smart',ooc='Out of Combat',rest='Resting or at a Vendor',always='Always'},
        order={'off','auto','ooc','rest','always'},disabled=Off,disabledTooltip='Class Supplies',
        tooltip='Soul Bag Full and Soulstone Expired in the warning lane. Smart and Out of Combat: out of combat. Resting or at a Vendor waits for an inn, a city or a merchant window. Low and empty supplies show on the strip itself.',
        getValue=function() return Settings().cues end,setValue=function(v) Set('cues',v) end},
        {type='dropdown',text='Supply Warning Sound',values={none='None',raid='Raid Warning',alarm='Alarm',ready='Ready Check',tick='Soft Tick'},
        order={'none','raid','alarm','ready','tick'},disabled=CuesOff,disabledTooltip='Supply Warnings',
        getValue=function() return Settings().sound end,
        setValue=function(v) Set('sound',v);if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,'classStockPreview') end end})
    end
    -- Thresholds for the groups this class has.
    local sliders,seen={},{}
    for _,e in ipairs(kit) do
        local g=GROUP_ROWS[e.group]
        if g and not seen[e.group] then
            seen[e.group]=true
            sliders[#sliders+1]={type='slider',text=g[2],tooltip=g[3],min=LIMITS[g[1]][1],max=LIMITS[g[1]][2],step=1,disabled=Off,disabledTooltip='Class Supplies',
                getValue=function() return Settings()[g[1]] end,setValue=function(v) Set(g[1],v) end}
        end
    end
    local blank=function() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
    for i=1,#sliders,2 do Row(sliders[i],sliders[i+1] or blank()) end
    -- One toggle per supply; bundled supplies share one grouped row below (ROG-NEW-2).
    local toggles={}
    for _,e in ipairs(kit) do if not e.bundle then
        local key=e.key
        local t={type='toggle',text=e.label,disabled=Off,disabledTooltip='Class Supplies',
            tooltip=e.create and 'Shows the count once you know the spell; click the icon to create one.' or 'Shows the count once you know a spell that uses it.',
            getValue=function() return Settings().items[key] end,
            setValue=function(v) if not Plain(v) or type(v)~='boolean' then return end;Settings().items[key]=v;NS.SyncEllesmereClassStock() end}
        if e.group=='reagent' then
            t.cog={title=e.label,disabled=function() return Off() or not Settings().items[key] end,disabledTooltip=e.label,rows={
                {type='slider',label='Warn Below',min=LOW_LIMIT[1],max=LOW_LIMIT[2],step=1,
                    get=function() return S.Threshold('reagent',Settings(),e) end,
                    set=function(v) if not Number(v) or v<LOW_LIMIT[1] or v>LOW_LIMIT[2] then return end;Settings().lows[key]=v;NS.SyncEllesmereClassStock() end}}}
        end
        toggles[#toggles+1]=t
    end end
    if warlock then
        toggles[#toggles+1]={type='toggle',text='Soulstone Timer',disabled=Off,disabledTooltip='Class Supplies',
            tooltip='Using a Soulstone on someone starts a 30 minute timer on the Soulstone icon, and a lane warning when it runs out. An early use cannot be seen.',
            getValue=function() return Settings().soulTimer end,setValue=function(v) Set('soulTimer',v) end}
        toggles[#toggles+1]={type='toggle',text='Soul Bag Full Warning',disabled=Off,disabledTooltip='Class Supplies',
            tooltip='Warns when your soul bags are full, and in red when no bag has room for a new shard.',
            getValue=function() return Settings().bagWarn end,setValue=function(v) Set('bagWarn',v) end}
    end
    for i=1,#toggles,2 do Row(toggles[i],toggles[i+1] or blank()) end
    -- Poison Reagents (ROG-NEW-2, N17 / N15): the reagents of the recipes you know in one checkbox dropdown, each
    -- off by default, paired with one Warn Below that writes every member (a reagent ticked later keeps it).
    local all=S.Bundle(cls,'poison')
    if #all>0 then
        local known=S.Bundle(cls,'poison',true)
        local items={}
        for _,e in ipairs(known) do items[#items+1]={key=e.key,label=e.label} end
        local function NoneTicked() for _,e in ipairs(all) do if Settings().items[e.key] then return false end end return true end
        local function ListOff() return Off() or #items==0 end
        Row({type='checkboxDropdown',text='Poison Reagents',items=items,
            tooltip='Counts the reagents of the poison recipes you know: vials, dusts, essences and Deathweed.',
            disabled=ListOff,disabledTooltip=#items==0 and 'This option lists the reagents of poison recipes you know, and you know none yet.' or 'Class Supplies',
            getItem=function(key) return Settings().items[key]==true end,
            setItem=function(key,v)
                if not Plain(v) or type(v)~='boolean' or ITEM_DEFAULTS[key]==nil then return end
                Settings().items[key]=v;NS.SyncEllesmereClassStock()
            end},
            {type='slider',text='Reagent Warn Below',min=LOW_LIMIT[1],max=LOW_LIMIT[2],step=1,
            tooltip='Every poison reagent under this count turns gold (Vendor Restock buys up to it). 0 turns it only when none are left.',
            disabled=function() return Off() or NoneTicked() end,
            disabledTooltip=function() return Off() and 'Class Supplies' or 'Poison Reagents' end,
            getValue=function() return S.Threshold('reagent',Settings(),all[1]) end,
            setValue=function(v)
                if not Number(v) or v<LOW_LIMIT[1] or v>LOW_LIMIT[2] then return end
                local lows=Settings().lows
                for _,e in ipairs(all) do lows[e.key]=math.floor(v) end
                NS.SyncEllesmereClassStock()
            end})
    end
    -- Low Supply Glow and the icons' pushed / highlight art (patch 2 B6, agent M).
    local glowRow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Low Supply',Settings,NS.SyncEllesmereClassStock,{prefix='stateGlow',disabled=Off,why='Class Supplies',
        tooltip='A glow on a supply icon while you carry few or none of it. None by default.'})
    if glowRow then Row(glowRow,blank()) end
    if NS.EllesmereButtonFeelRows then NS.EllesmereButtonFeelRows(Row,'Supply Icons',Settings,NS.SyncEllesmereClassStock,{disabled=Off,why='Class Supplies'}) end
    if NS.EllesmereIconStyleRows then NS.EllesmereIconStyleRows(Row,'Supplies',Settings,NS.SyncEllesmereClassStock,{color=false,tooltip=true,disabled=Off,why='Class Supplies'}) end
    if NS.EllesmereTextStyleRow then Row(NS.EllesmereTextStyleRow('Supply Count',Settings,'count',11,NS.SyncEllesmereClassStock,{disabled=Off,why='Class Supplies'}),
        NS.EllesmereTextStyleRow('Supply Timer',Settings,'timer',10,NS.SyncEllesmereClassStock,{disabled=Off,why='Class Supplies'})) end
    Row({type='label',text='Move the strip in Unlock Mode: Class Supplies'},blank())
    -- N34 (SC6C-2): the section's one Reset asks first and sits alone on its last row.
    -- G34R-9 (P4): Vendor Restock's minimum pass buys up to Warn Below, so while any restock category is on the
    -- Reset keeps the Warn Below counts (it never widens what auto-buy does); restored only when restock buys nothing.
    local function RestockBuys()
        local vr=FHKEllesmereDB.vendorRestock
        if not Table(vr) then return false end
        for _,k in ipairs({'reagents','food','drink','petFood'}) do if Table(vr[k]) and vr[k].enabled==true then return true end end
        return false
    end
    -- AGENTS P4 (F4.R360-RESETS): every switch stays: Class Supplies, which supplies show (items, the Poison Reagents
    -- ticks too), Supply Warnings (Off is the cue off), Soulstone Timer and Soul Bag Full Warning; and the position.
    local SWITCHES={enabled=true,cues=true,soulTimer=true,bagWarn=true}
    local function Reset()
        local s=Settings()
        local buying=RestockBuys()
        for k,v in pairs(DEFAULTS) do if not SWITCHES[k] then s[k]=v end end
        s.borderSize,s.edgeSize,s.iconZoom=nil,nil,nil
        -- Text styles, the glow and the pushed / highlight choices go back to their defaults too.
        s.texts,s.pushedType,s.highlightType,s.feelColor,s.feelClassColor,s.feelBorderSize=nil,nil,nil,nil,nil,nil
        for k in pairs(s) do if type(k)=='string' and k:find('^stateGlow') then s[k]=nil end end
        s.colors=nil
        if not buying then s.lows={} end
        NS.SyncEllesmereClassStock()
    end
    local tip='Restores the Class Supplies thresholds, layout, sound, look and colors. Which supplies show, the warnings and timers that are on, and where you moved the strip stay as they are. While a Vendor Restock category is on, Warn Below stays as you set it: restock buys up to it.'
    -- The Reset's declared contract (resetKeeps, VA-6): the switches, and the Warn Below rows while restock buys, read
    -- as the page builds.
    local keeps=warlock and {'Supply Warnings','Poison Reagents'} or {'Poison Reagents'}
    for _,t in ipairs(toggles) do keeps[#keeps+1]=t.text end
    if RestockBuys() then keeps[#keeps+1]='Warn Below';keeps[#keeps+1]='Reagent Warn Below' end
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Class Supplies',Reset,tip,keeps) or {type='button',text='Reset Class Supplies',tooltip=tip,onClick=Reset,resetKeeps=keeps}
    reset.solo=true
    Row(reset,blank())
end

local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereClassStock() end)
