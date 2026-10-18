if EUI_CLIENT_BLOCKED then return end
-- Pet food (FOREVER_HUNTER_COVERAGE_PLAN.md sections 3 and 10.3 item 5). Player report:
-- Feed Pet shows every bag item. Both parts are opt-in:
--   Food Button: one click feeds the best edible stack (the highest item level); right
--     click opens the Pet Food Bar with every edible stack. Secure macro buttons, built and
--     re-assigned out of combat only; a state driver hides them in combat and without a pet.
--   Pet Food Bar (player decision, 2026-10-06; replaced Food Only and the Pet Food Row, which
--     wrapped Ellesmere's bag renderer and marked its bag buttons against the plugin rules):
--     while Feed Pet waits for food, a small bar of our own lists everything the pet eats
--     (raw meat too) in Ellesmere's bag-slot look; a click feeds that stack. It closes after
--     feeding, on Escape, or when Feed Pet's targeting ends. Secure buttons, set out of combat
--     only (Feed Pet cannot be cast in combat). Ellesmere's bags are never opened, called or
--     hooked. Event-driven: no OnUpdate and no ticker.
--     Blizzard's rule for "waiting for food" (Blizzard_FrameXMLUtil/ItemUtil.lua): the target
--     spell is Feed Pet, C_Spell.GetTargetSpellID() == 6991.
--   Feeding is never automatic (WoW only casts Feed Pet from a key press or click); the
--     Feed Pet Warning in Warnings says when the pet needs food.
--   Food counts for the No / Low Pet Food warning (Warnings.lua).
--   Feed Pet timer: the food button sweeps while the pet is eating (Feed Pet Effect).
--   Auto-Buy Pet Food moved to the Vendor Restock engine (Restock.lua, Warnings > VENDOR
--     RESTOCK; review S19-S21). Here: the player's own food the engine bought is not pet food
--     (count, button, bar) while it is at or under their Food Keep, and each
--     CanPetEatItem answer feeds Restock's per-family diet cache (F.OnEdible, set only while
--     the Pet Food category is on).
-- Edible = C_PetInfo.CanPetEatItem(itemID) is readably true; unreadable never counts.
-- Runtime (audit Batch 2b P6, 2026-10-07): events through the Bootstrap kit's hub (key 'petFood'),
-- the open bar's 0.5 s feeding re-check on the kit's shared timer, work asked for in combat on
-- the kit's combat queue (NS.AfterCombat), settings validated once (NS.Settings). Hunters only:
-- other classes load nothing (C34; Restock.lua and Warnings.lua read NS.PetFood guarded).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local F={}
NS.PetFood=F
local FEED_PET=6991
local unpack=unpack or table.unpack
-- foodBar: the Pet Food Bar on Feed Pet. barSize/barColumns/barAlpha and barStyle (the icon kit:
-- borderSize, iconZoom) shape the bar; buttonStyle the Food Button. Defaults are Ellesmere's bag
-- slots: 34 px, 1 px border, 8% zoom. The old 'view' key is read once, for the migration.
local DEFAULTS={button=false,size=28,choice='level',barSize=34,barColumns=8,barAlpha=1}
local LIMITS={size={20,44},barSize={24,48},barColumns={1,12},barAlpha={.2,1}}
local BAR_MAX=36
-- The Feed Pet watch job (below); declared here so F.CloseBar stops it too (CODEC-5).
local WATCH_JOB='petFood.watch'
-- Food far below the pet pleases it little (Classic rule; unverified on Forever): Cheapest
-- only picks food at most this many levels below the pet, else falls back to the closest.
local CHEAP_FLOOR=20
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Num(v) return Plain(v) and type(v)=='number' and v==v end
-- Validated once per profile revision (C27); defaults read through the kit's metatable. A setter
-- that replaces a sub-table (the section Reset) invalidates the cache.
local function Validate(s)
    -- Once (player, 2026-10-06): the Pet Food Bar replaced Food Only and the Pet Food Row. It
    -- starts on only for an explicit choice (compliance review 3): the row views were picked by
    -- hand; Food Only was the default every hunter got, so it does not count (F1.2).
    if rawget(s,'foodBar')==nil then
        local v=rawget(s,'view')
        s.foodBar=v=='row' or v=='rowgrey' or v=='grey'
    end
    if type(s.foodBar)~='boolean' or not Plain(s.foodBar) then s.foodBar=false end
    for k,l in pairs(LIMITS) do
        local x=rawget(s,k)
        if x~=nil and (not Num(x) or x<l[1] or x>l[2]) then s[k]=nil end
    end
    local cols=rawget(s,'barColumns')
    if cols then s.barColumns=math.floor(cols) end
    if s.choice~='level' and s.choice~='cheap' then s.choice=nil end
    if type(rawget(s,'barStyle'))~='table' then s.barStyle={} end
    if type(rawget(s,'buttonStyle'))~='table' then s.buttonStyle={} end
    -- Hunger Glow (patch 2 B6, agent J): None until a style is picked; set once, so Match Action
    -- Bars (an unset Match key) stays chosen.
    if s.buttonStyle.hungerGlowType==nil then s.buttonStyle.hungerGlowMatch=false;s.buttonStyle.hungerGlowType=0 end
end
function NS.EllesmerePetFoodSettings() return NS.Settings('petFood',DEFAULTS,Validate) end
local function ViewOn() return NS.EllesmerePetFoodSettings().foodBar==true end

local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c,d,e,f,g,h,i,j=pcall(fn,...)
    if ok and Plain(a) then return a,b,c,d,e,f,g,h,i,j end
end
local function InCombat() return Read(_G.InCombatLockdown)~=false end
local function Hunter() return select(2,Read(_G.UnitClass,'player'))=='HUNTER' end
local function FeedName()
    local name=C_Spell and Read(C_Spell.GetSpellName,FEED_PET)
    return type(name)=='string' and name or nil
end
local function FeedKnown()
    return Read(C_SpellBook and C_SpellBook.IsSpellKnown,FEED_PET)==true or Read(_G.IsPlayerSpell,FEED_PET)==true
end
-- Icons (player report 2026-10-11: the button showed a "?"). A bag slot's iconFileID is read once per bag
-- scan; before the client has the item's data it is the question mark (134400), and the scan kept it until
-- the next bag change. The food's icon is read again when painted; unknown, the Feed Pet icon stands in (its
-- art by path when the spell icon is unreadable) and the scan redoes itself once the item's data arrives.
local QUESTION=134400
local FEED_ART='Interface\\Icons\\Ability_Hunter_BeastTraining'
local function Icon(v) return Num(v) and v>0 and v~=QUESTION and v or nil end
local function FeedIcon() return Icon(C_Spell and Read(C_Spell.GetSpellTexture,FEED_PET)) or FEED_ART end
local function FoodIcon(food) return Icon(C_Item and Read(C_Item.GetItemIconByID,food.id)) or Icon(food.icon) end
F.FeedIcon,F.FoodIcon=FeedIcon,FoodIcon

-------------------------------------------------------------------------------
-- Bag scan, cached until the bags or the pet change.
-------------------------------------------------------------------------------
-- The bag list is rebuilt after bag changes; what the pet eats is kept until the pet
-- changes (its diet), so a bag update costs one CanPetEatItem per new item, not per slot.
local cache,edibleById,lastCount=nil,{},nil
function F.Invalidate(petChanged) cache=nil;if petChanged then edibleById={} end end
local function Edible(id)
    local known=edibleById[id]
    if known~=nil then return known end
    local eats=Read(C_PetInfo and C_PetInfo.CanPetEatItem,id)
    -- Unreadable answers are not remembered, so they are asked again next scan.
    if eats==true or eats==false then
        edibleById[id]=eats
        -- Restock's diet cache (S20): learnt only while its Pet Food category is on.
        if F.OnEdible then F.OnEdible(id,eats) end
    end
    return eats==true
end
F.Edible=Edible
local function ItemFacts(id)
    local get=C_Item and C_Item.GetItemInfo
    local _,_,_,level,_,_,_,_,_,_,price=Read(get,id)
    return Num(level) and level or nil,Num(price) and price or nil
end
function F.Scan()
    if cache then return cache end
    local list={}
    local C=C_Container
    if Read(_G.UnitExists,'pet')==true and C and C.GetContainerNumSlots then
        for bag=0,(_G.NUM_BAG_SLOTS or 4) do
            local slots=Read(C.GetContainerNumSlots,bag)
            for slot=1,Num(slots) and slots or 0 do
                local info=Read(C.GetContainerItemInfo,bag,slot)
                local id=type(info)=='table' and info.itemID or Read(C.GetContainerItemID,bag,slot)
                if Num(id) and Edible(id) then
                    local count=type(info)=='table' and Num(info.stackCount) and info.stackCount or 1
                    local level,price=ItemFacts(id)
                    list[#list+1]={bag=bag,slot=slot,id=id,count=count,level=level,price=price,
                        icon=type(info)=='table' and info.iconFileID or nil}
                end
            end
        end
    end
    list=F.Reserve(list)
    cache=list
    -- One count, two displays (player screenshot 2026-10-11: the button read 20, the warning "Low Pet Food
    -- (8)"). Both read NS.EllesmerePetFoodCount, but each repainted only on its own events, and a rescan
    -- asked for by one (the pet's level, an item's data, Restock's player food) left the other showing the
    -- older count. A new count now repaints both.
    local n=0
    for _,food in ipairs(list) do n=n+food.count end
    n=math.max(0,n-(F.held or 0))
    if n~=lastCount then lastCount=n;if F.CountChanged then F.CountChanged() end end
    return list
end
-- Review S19: the player food the Vendor Restock engine bought (its last 3 IDs) stays the
-- player's while it is at or under their Food Keep. Food the pet cannot eat covers that first;
-- with nothing left over those stacks leave the list (button, row, Food Only), else only the
-- held amount leaves the count. An unreadable total holds all of it.
F.held,F.hidden=0,nil
function F.Reserve(list)
    F.held,F.hidden=0,nil
    local set,keep
    if NS.EllesmerePlayerFoodReservation then set,keep=NS.EllesmerePlayerFoodReservation() end
    if not set or not Num(keep) then return list end
    local edible=0
    for _,food in ipairs(list) do if set[food.id] then edible=edible+food.count end end
    if edible==0 then return list end
    local total=0
    for id in pairs(set) do
        local n=Read(C_Item and C_Item.GetItemCount,id)
        if not Num(n) then total=nil;break end
        total=total+n
    end
    local hold=total and math.min(edible,math.max(0,keep-(total-edible))) or edible
    if hold<edible then F.held=hold;return list end
    local kept={}
    for _,food in ipairs(list) do if not set[food.id] then kept[#kept+1]=food end end
    F.hidden=set
    return kept
end
function NS.EllesmerePetFoodCount()
    local n=0
    for _,food in ipairs(F.Scan()) do n=n+food.count end
    return math.max(0,n-(F.held or 0))
end
-- Best: the highest item level the pet eats (player report 2026-10-11: "pet's staying yellow despite me
-- feeding it ... is the food too low a level now?"). Food far below the pet pleases it much less, and food
-- above it never less (Classic rule), so higher never loses; the old closest-level pick took a level 19
-- stack over a level 25 one for a level 20 pet. Ties go to the bigger stack. Unknown levels sort last.
-- petLevel is kept for the callers (Cheapest, Restock).
function F.Rank(list,petLevel)
    local sorted={}
    for i,food in ipairs(list) do sorted[i]=food end
    local function Level(food) return Num(food.level) and food.level or -1 end
    table.sort(sorted,function(a,b)
        local ga,gb=Level(a),Level(b)
        if ga~=gb then return ga>gb end
        if a.count~=b.count then return a.count>b.count end
        return a.bag*100+a.slot<b.bag*100+b.slot
    end)
    return sorted
end
-- Cheapest (player request): the lowest vendor value that still pleases the pet; then the
-- lower level, then the smaller stack, so odd leftovers get used up first.
function F.RankCheap(list,petLevel)
    local fit={}
    for _,food in ipairs(list) do
        if food.level and Num(petLevel) and food.level>=petLevel-CHEAP_FLOOR then fit[#fit+1]=food end
    end
    if #fit==0 then return F.Rank(list,petLevel) end
    table.sort(fit,function(a,b)
        local pa,pb=a.price or math.huge,b.price or math.huge
        if pa~=pb then return pa<pb end
        if a.level~=b.level then return a.level<b.level end
        if a.count~=b.count then return a.count<b.count end
        return a.bag*100+a.slot<b.bag*100+b.slot
    end)
    return fit
end
function F.Ranked()
    local petLevel=Read(_G.UnitLevel,'pet')
    if NS.EllesmerePetFoodSettings().choice=='cheap' then return F.RankCheap(F.Scan(),petLevel) end
    return F.Rank(F.Scan(),petLevel)
end
function F.Best() return F.Ranked()[1] end
local function Macro(food)
    local name=FeedName()
    if not (food and name) then return '' end
    return '/cast '..name..'\n/use '..food.bag..' '..food.slot
end
F.Macro=Macro

-------------------------------------------------------------------------------
-- Food Button.
-------------------------------------------------------------------------------
local C=NS.Colours or {}
local MOOD={[1]=C.unhappy or {1,.3,.25},[2]=C.content or {1,.82,0},[3]=C.happy or {.30,.85,.30}}
local button,pending=nil,false
local function Font(fs,size,module)
    local path=EUI.GetFontPath and EUI.GetFontPath(module or 'extras') or 'Fonts\\FRIZQT__.TTF'
    local flags=module=='bags' and EUI.GetFontOutlineFlag and Read(EUI.GetFontOutlineFlag,'bags') or 'OUTLINE'
    fs:SetFont(path,size,type(flags)=='string' and flags or 'OUTLINE')
end
local function Square(b,size)
    b:SetSize(size,size)
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints();b.icon:SetTexCoord(.08,.92,.08,.92)
    b.border=EUI.MakeBorder and EUI.MakeBorder(b,0,0,0,1) or nil
    b.count=b:CreateFontString(nil,'OVERLAY');Font(b.count,10);b.count:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',-1,2)
end
local function Tooltip(b)
    if not (GameTooltip and b.food) then return end
    GameTooltip:SetOwner(b,'ANCHOR_RIGHT')
    if GameTooltip.SetBagItem then GameTooltip:SetBagItem(b.food.bag,b.food.slot) end
    GameTooltip:Show()
end
local function HideTooltip() if GameTooltip then GameTooltip:Hide() end end
-- Over the pet frame (player report 2026-10-11: "the whole space isn't clickable only partly"). The button
-- and Ellesmere's pet frame share the MEDIUM strata, and the pet frame's children sit at higher levels: Pet
-- Auras' empty slots (alpha 0, mouse motion on for their tooltips, eight of them reaching past the frame's
-- right edge), the Pet Target, Ellesmere's own parts (borders about 20 levels up). Where one reached under
-- the button it took the mouse. Our own frame (Tier A) goes 30 levels over the pet frame, out of combat;
-- its border, cooldown and glow children follow it. Never lowered.
local OVER_PET=30
local function RaiseOverPet(pf)
    if type(pf)~='table' or type(button.SetFrameLevel)~='function' then return end
    local lvl,own=Read(pf.GetFrameLevel,pf),Read(button.GetFrameLevel,button)
    if not Num(lvl) then return end
    local want=math.min(lvl+OVER_PET,9000)
    if not Num(own) or own<want then button:SetFrameLevel(want) end
end
-- Beside Ellesmere's pet frame (its public global name), never through module internals.
local function Position()
    if not button or InCombat() then return end
    local p=NS.EllesmerePetFoodSettings().position
    local pf=rawget(_G,'EllesmereUIUnitFrames_Pet')
    RaiseOverPet(pf)
    button:ClearAllPoints()
    if p then button:SetPoint(p.point,UIParent,p.relPoint or p.point,p.x or 0,p.y or 0);return end
    if type(pf)=='table' then button:SetPoint('LEFT',pf,'RIGHT',6,0) else button:SetPoint('CENTER',UIParent,'CENTER',-160,-220) end
end
F.Position=Position
local VISIBILITY='[combat][nopet][@pet,dead] hide; show'
local function Visibility(b,on)
    if not (RegisterStateDriver and UnregisterStateDriver) then b:SetShown(on);return end
    if on then RegisterStateDriver(b,'visibility',VISIBILITY)
    else UnregisterStateDriver(b,'visibility');b:Hide() end
end
-- A food icon the client does not have yet (FoodIcon): its data is asked for once, and one listener waits
-- for it, only while the button shows the stand-in. Asked once per item: an item whose icon stays unknown
-- keeps the Feed Pet icon, never a loop of requests (the result event can fire inside the request).
local ICON_EVENT,ICON_KEY='ITEM_DATA_LOAD_RESULT','petFood.icon'
local waitingIcon,askedIcon
local WaitIcon
local function IconLoaded(_,id)
    if id~=waitingIcon then return end
    WaitIcon(nil);F.Invalidate();F.Refresh()
end
WaitIcon=function(id)
    if id==waitingIcon then return end
    if waitingIcon then waitingIcon=nil;NS.Off(ICON_EVENT,ICON_KEY) end
    if not id or id==askedIcon then return end
    waitingIcon,askedIcon=id,id
    NS.On(ICON_EVENT,ICON_KEY,IconLoaded)
    if C_Item and type(C_Item.RequestLoadItemDataByID)=='function' then pcall(C_Item.RequestLoadItemDataByID,id) end
end
F.WaitingIcon=function() return waitingIcon end
local FEED_EFFECT=1539
function F.FeedTimer()
    if not (button and button.cooldown) then return end
    local name=C_Spell and Read(C_Spell.GetSpellName,FEED_EFFECT)
    local aura=type(name)=='string' and Read(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName,'pet',name,'HELPFUL')
    if type(aura)=='table' and Num(aura.expirationTime) and Num(aura.duration) and aura.duration>0 then
        button.cooldown:SetCooldown(aura.expirationTime-aura.duration,aura.duration)
    elseif button.cooldown.Clear then button.cooldown:Clear() end
end
local painting=false
function F.Refresh()
    if not button then return end
    if InCombat() then pending=true;return end
    pending=false;painting=true
    local s=NS.EllesmerePetFoodSettings()
    local best=F.Best()
    button.food=best
    button:SetSize(s.size,s.size)
    button:SetAttribute('macrotext',Macro(best))
    local wait
    if best then
        local icon=FoodIcon(best)
        if not icon then wait=best.id end
        button.icon:SetTexture(icon or FeedIcon());button.icon:SetDesaturated(false);button.icon:SetAlpha(1)
        button.count:SetText(tostring(NS.EllesmerePetFoodCount()))
    else
        -- No food: the Feed Pet icon, greyed, with a zero. Clicking does nothing.
        button.icon:SetTexture(FeedIcon())
        button.icon:SetDesaturated(true);button.icon:SetAlpha(.5);button.count:SetText('0')
    end
    -- Style kit (polish round 2026-10-06): border px and icon zoom, today's look by default.
    if NS.ApplyEllesmereIconStyle and NS.EllesmereIconStyle then NS.ApplyEllesmereIconStyle(button,NS.EllesmereIconStyle(s.buttonStyle)) end
    if NS.ApplyEllesmereTextStyle then NS.ApplyEllesmereTextStyle(button.count,NS.EllesmereTextStyle(s.buttonStyle,'count',10)) end
    -- H-NEW-7 D2 (H7R-1, -5): while Pet Food Warning is on, the count carries its state in the editable Colours
    -- tokens (caution below the threshold, worry at zero) over the Count Text Color; otherwise that color stays.
    local tone=NS.EllesmerePetFoodTone and NS.EllesmerePetFoodTone()
    local c=tone and NS.Colours and NS.Colours[tone]
    local fs=button.count
    if type(c)=='table' then
        fs.fhkTextPainting=true;fs:SetTextColor(c[1],c[2],c[3],1);fs.fhkTextPainting=nil
    elseif button.fhkToned and not rawget(fs,'fhkTextColor') then fs:SetTextColor(1,1,1,1) end
    button.fhkToned=type(c)=='table'
    local mood=C_PetInfo and Read(C_PetInfo.GetPetHappiness)
    local c=Num(mood) and MOOD[mood]
    if button.border and button.border.SetColor then
        if c then button.border:SetColor(c[1],c[2],c[3],1) else button.border:SetColor(0,0,0,1) end
    end
    -- Pushed / highlight art (Ellesmere's types) and the Hunger Glow while the pet is not happy.
    if NS.ApplyEllesmereButtonFeel then NS.ApplyEllesmereButtonFeel(button,s.buttonStyle) end
    if NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(button,s.buttonStyle,'hungerGlow',s.size,s.size,Num(mood) and mood<3 and best~=nil or false,'icon') end
    painting=false
    WaitIcon(wait)
end
-- G-NEW-33 2.3 (G33R-2): the Hunger Glow would light for a pet that is not happy: the Pet Food Button on (and so
-- shown out of combat with a live pet) with Feed Pet known, a Hunger Glow style other than None, and food the pet
-- eats in the bags. Feed Pet Warning (HunterWarnings.lua) stands down only then; without food it still shows.
function F.HungerGlowCovers()
    local s=NS.EllesmerePetFoodSettings()
    if s.button~=true or not Hunter() or not FeedKnown() or not NS.EllesmereGlowSpec then return false end
    return NS.EllesmereGlowSpec(s.buttonStyle,'hungerGlow')~=nil and F.Best()~=nil
end
-- A new food count (F.Scan): the warnings re-check, and the button repaints unless it is the one painting.
function F.CountChanged()
    if NS.CheckEllesmerePetFood then NS.CheckEllesmerePetFood() end
    if NS.CheckEllesmerePetFeed then NS.CheckEllesmerePetFeed() end
    if button and not painting and NS.EllesmerePetFoodSettings().button then F.Refresh() end
end
-- H-NEW-7: the warning's state changed (its toggle, threshold or count): the count repaints its color.
function NS.RepaintEllesmerePetFoodButton()
    if button and not painting and NS.EllesmerePetFoodSettings().button then F.Refresh() end
end
local function BuildButton()
    if button then return end
    local s=NS.EllesmerePetFoodSettings()
    button=CreateFrame('Button','FHKEllesmerePetFoodButton',UIParent,'SecureActionButtonTemplate')
    button:RegisterForClicks('AnyUp');button:SetAttribute('useOnKeyDown',false) -- act on the release (F1R-13, see AspectBar.lua)
    button:SetAttribute('type1','macro')
    Square(button,s.size)
    button.cooldown=CreateFrame('Cooldown',nil,button,'CooldownFrameTemplate');button.cooldown:SetAllPoints()
    button:SetScript('OnEnter',Tooltip)
    button:SetScript('OnLeave',HideTooltip)
    -- Right click: the Pet Food Bar with every stack (it replaced the old chooser column).
    button:HookScript('OnClick',function(_,mouse)
        if mouse=='RightButton' and not InCombat() then
            if F.BarMode()=='button' then F.CloseBar() else F.OpenBar('button') end
        end
    end)
    Position()
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmerePetFood',label='Pet Food',group='Unit Frames',order=640,
            getFrame=function() return button end,
            getSize=function() local size=NS.EllesmerePetFoodSettings().size;return size,size end,
            isHidden=function() return not NS.EllesmerePetFoodSettings().button end,
            savePos=function(_,point,relPoint,x,y) NS.EllesmerePetFoodSettings().position={point=point,relPoint=relPoint,x=x,y=y} end,
            loadPos=function() return NS.EllesmerePetFoodSettings().position end,
            clearPos=function() NS.EllesmerePetFoodSettings().position=nil end,
            applyPos=Position,noResize=true,
        })},'ForeverRefinements') -- our mover: never exported or dropped with a suite module's layout (SC-3)
    end
end

-------------------------------------------------------------------------------
-- Pet Food Bar: our own bar in Ellesmere's bag-slot look (EllesmereUIBags 9.3.8, read only:
-- 34 px slots 4 px apart, 8% icon zoom, a 1 px border in the item's quality color, the bags
-- font count at the bottom right, a near-black panel). Nothing of Ellesmere's is called.
-------------------------------------------------------------------------------
local function FeedTargeting()
    local id=C_Spell and Read(C_Spell.GetTargetSpellID)
    if Num(id) then return id==FEED_PET end
    -- Older clients without GetTargetSpellID: Feed Pet must be both targeting and current.
    if Read(_G.SpellIsTargeting)~=true then return false end
    local current=Read(C_Spell and C_Spell.IsCurrentSpell,FEED_PET)
    return current==true
end
F.FeedTargeting=FeedTargeting
-- Every food the pet eats, in Food Choice order (Cheapest lists the out-of-range rest after).
function F.Ordered()
    local petLevel=Read(_G.UnitLevel,'pet')
    local ranked=F.Rank(F.Scan(),petLevel)
    if NS.EllesmerePetFoodSettings().choice~='cheap' then return ranked end
    local cheap,seen=F.RankCheap(F.Scan(),petLevel),{}
    for _,food in ipairs(cheap) do seen[food]=true end
    for _,food in ipairs(ranked) do if not seen[food] then cheap[#cheap+1]=food end end
    return cheap
end
local BAR_PAD,BAR_SPACING=6,4
local GREY={.25,.25,.25}
-- barMode: 'feed' (Feed Pet waits for food), 'button' (right click on the Food Button),
-- 'preview' (the eye: no actions), nil (closed).
local bar,slots,barMode,closePending,previewToken=nil,{},nil,false,0
local watchToken=0 -- the feeding re-check chain (Watch, below)
F.BarMode=function() return barMode end
local function Quality(id)
    local get=C_Item and C_Item.GetItemInfo
    local q=select(3,Read(get,id))
    local colors=rawget(_G,'ITEM_QUALITY_COLORS')
    local c=Num(q) and type(colors)=='table' and colors[q]
    if type(c)=='table' and Num(c.r) and Num(c.g) and Num(c.b) then return c.r,c.g,c.b end
    return GREY[1],GREY[2],GREY[3]
end
local function BarPosition()
    if not bar or InCombat() then return end
    local s=NS.EllesmerePetFoodSettings()
    local p=s.barPosition
    bar:ClearAllPoints()
    if type(p)=='table' and type(p.point)=='string' then bar:SetPoint(p.point,UIParent,p.relPoint or p.point,Num(p.x) and p.x or 0,Num(p.y) and p.y or 0)
    elseif button and s.button then bar:SetPoint('BOTTOMLEFT',button,'TOPLEFT',0,6)
    else bar:SetPoint('CENTER',UIParent,'CENTER',0,-120) end
end
F.BarPosition=BarPosition
local function BuildBar()
    if bar then return bar end
    bar=CreateFrame('Frame','FHKEllesmerePetFoodBar',UIParent)
    bar:SetFrameStrata('DIALOG');bar:EnableMouse(true);bar:Hide()
    bar.bg=bar:CreateTexture(nil,'BACKGROUND');bar.bg:SetAllPoints();bar.bg:SetColorTexture(.02,.02,.02,.95)
    bar.border=EUI.MakeBorder and EUI.MakeBorder(bar,GREY[1],GREY[2],GREY[3],1) or nil
    bar.empty=bar:CreateFontString(nil,'OVERLAY');Font(bar.empty,11,'bags');bar.empty:SetPoint('CENTER',bar,'CENTER',0,0)
    if bar.empty.SetTextColor then bar.empty:SetTextColor(.6,.6,.6) end
    -- Escape closes it through Blizzard's special-frame list; then OnHide tidies up.
    local special=rawget(_G,'UISpecialFrames')
    if type(special)=='table' then special[#special+1]='FHKEllesmerePetFoodBar' end
    bar:SetScript('OnHide',function() if barMode and not InCombat() then F.CloseBar() end end)
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key='FHKEllesmerePetFoodBar',label='Pet Food Bar',group='Unit Frames',order=641,
            getFrame=function() return bar end,
            getSize=function() return bar:GetWidth(),bar:GetHeight() end,
            isHidden=function() local s=NS.EllesmerePetFoodSettings();return not (s.foodBar or s.button) end,
            savePos=function(_,point,relPoint,x,y) NS.EllesmerePetFoodSettings().barPosition={point=point,relPoint=relPoint,x=x,y=y} end,
            loadPos=function() return NS.EllesmerePetFoodSettings().barPosition end,
            clearPos=function() NS.EllesmerePetFoodSettings().barPosition=nil end,
            applyPos=BarPosition,noResize=true,
        })},'ForeverRefinements')
    end
    return bar
end
local function Slot(i)
    local b=slots[i]
    if b then return b end
    b=CreateFrame('Button','FHKEllesmerePetFoodSlot'..i,bar,'SecureActionButtonTemplate')
    b:RegisterForClicks('AnyUp');b:SetAttribute('useOnKeyDown',false);b:SetAttribute('type','macro') -- F1R-13: act on the release
    b.bg=b:CreateTexture(nil,'BACKGROUND');b.bg:SetAllPoints();b.bg:SetColorTexture(.067,.067,.067,.95)
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints()
    b.border=EUI.MakeBorder and EUI.MakeBorder(b,GREY[1],GREY[2],GREY[3],1) or nil
    b.count=b:CreateFontString(nil,'OVERLAY');Font(b.count,11,'bags');b.count:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',-2,2)
    b:SetScript('OnEnter',Tooltip);b:SetScript('OnLeave',HideTooltip)
    -- A click feeds; the bar then closes (out of combat, where it lives).
    b:HookScript('PostClick',function() if barMode and barMode~='preview' and not InCombat() then F.CloseBar() end end)
    slots[i]=b
    return b
end
-- Fills the bar for a mode. 'feed' uses the bag slot (Feed Pet is waiting for an item); 'button'
-- casts Feed Pet first; 'preview' sets no action at all.
function F.FillBar(mode)
    if InCombat() then return 0 end
    BuildBar()
    local s=NS.EllesmerePetFoodSettings()
    local st=NS.EllesmereIconStyle and NS.EllesmereIconStyle(s.barStyle)
    local size,cols=s.barSize,s.barColumns
    local list=F.Ordered()
    local shown=math.min(#list,BAR_MAX)
    local feed=FeedName()
    for i=1,shown do
        local b,food=Slot(i),list[i]
        b.food=food
        local macro=''
        if mode=='feed' then macro='/use '..food.bag..' '..food.slot
        elseif mode=='button' and feed then macro='/cast '..feed..'\n/use '..food.bag..' '..food.slot end
        b:SetAttribute('macrotext',macro)
        b:SetSize(size,size)
        b.icon:SetTexture(FoodIcon(food) or FeedIcon()) -- never the question mark (see FoodIcon)
        b.count:SetText(food.count>1 and tostring(food.count) or '')
        if b.border and b.border.SetColor then local r,g,bl=Quality(food.id);b.border:SetColor(r,g,bl,1) end
        if st and NS.ApplyEllesmereIconStyle then NS.ApplyEllesmereIconStyle(b,st) elseif b.icon.SetTexCoord then b.icon:SetTexCoord(.08,.92,.08,.92) end
        if NS.ApplyEllesmereTextStyle then NS.ApplyEllesmereTextStyle(b.count,NS.EllesmereTextStyle(s.barStyle,'count',11)) end
        if NS.ApplyEllesmereButtonFeel then NS.ApplyEllesmereButtonFeel(b,s.buttonStyle) end
        local col,line=(i-1)%cols,math.floor((i-1)/cols)
        b:ClearAllPoints();b:SetPoint('TOPLEFT',bar,'TOPLEFT',BAR_PAD+col*(size+BAR_SPACING),-BAR_PAD-line*(size+BAR_SPACING))
        b:Show()
    end
    for i=shown+1,#slots do slots[i]:SetAttribute('macrotext','');slots[i]:Hide();slots[i].food=nil end
    if shown>0 then
        local perLine=math.max(1,math.min(cols,shown))
        local lines=math.ceil(shown/perLine)
        bar:SetSize(BAR_PAD*2+perLine*(size+BAR_SPACING)-BAR_SPACING,BAR_PAD*2+lines*(size+BAR_SPACING)-BAR_SPACING)
        bar.empty:SetText('')
    else
        bar:SetSize(220,size+BAR_PAD*2)
        bar.empty:SetText('Nothing in your bags your pet eats')
    end
    bar:SetAlpha(s.barAlpha)
    BarPosition()
    return shown
end
function F.OpenBar(mode)
    if InCombat() or not Hunter() then return false end
    barMode=mode;closePending=false
    F.FillBar(mode)
    -- Combat, no pet or a dead pet hide it (secure children); the preview ignores the driver.
    if mode~='preview' and RegisterStateDriver then RegisterStateDriver(bar,'visibility',VISIBILITY) end
    bar:Show()
    return true
end
function F.CloseBar()
    if not bar then barMode=nil;return end
    -- In combat the state driver already hides it; the rest waits for combat to end.
    if InCombat() then
        closePending=true
        if NS.InCombat() then NS.AfterCombat('petFood.close',F.CloseBar) end
        return
    end
    closePending=false;barMode=nil;previewToken=previewToken+1;watchToken=watchToken+1
    NS.Driver(WATCH_JOB,nil)
    if UnregisterStateDriver then UnregisterStateDriver(bar,'visibility') end
    for _,b in ipairs(slots) do b:SetAttribute('macrotext','') end
    bar:Hide()
end
-- The eye: the bar with your real food for three seconds, wherever it sits, with no actions.
function NS.PreviewEllesmerePetFoodBar()
    if barMode and barMode~='preview' then return end
    if not F.OpenBar('preview') then return end
    previewToken=previewToken+1
    local token=previewToken
    if C_Timer and C_Timer.After then C_Timer.After(3,function() if token==previewToken and barMode=='preview' then F.CloseBar() end end) end
end
-- Player report A7b (2026-10-07): the bar stayed up over the screen when not feeding. A Feed Pet
-- cancel can fire no event, and the open bar's state driver then kept showing it. While the bar is
-- open for feeding, a half-second re-check (the kit's shared 0.5 s timer, only then) closes it once
-- Feed Pet no longer waits for food.
local function WatchTick()
    if barMode~='feed' then NS.Driver(WATCH_JOB,nil);return end
    if not FeedTargeting() then NS.Driver(WATCH_JOB,nil);F.CloseBar() end
end
local function Watch() watchToken=watchToken+1;NS.Driver(WATCH_JOB,WatchTick,.5) end
F.Watching=function() return barMode=='feed' and NS.DriverHas(WATCH_JOB) and watchToken end
-- Feed Pet waiting for food opens the bar; when it stops waiting, the bar goes.
function F.UpdateView()
    local on=ViewOn() and Hunter() and FeedTargeting()
    if on then
        if barMode~='feed' then if F.OpenBar('feed') then Watch() end else F.FillBar('feed') end
    elseif barMode=='feed' then F.CloseBar() end
end

-------------------------------------------------------------------------------
-- Events: only for the parts that are on.
-------------------------------------------------------------------------------
local KEY='petFood'
local OnHub
local function OnEvent(_,event,unit,_,spell)
    if (event=='UNIT_PET' and unit~='player') or (event=='UNIT_LEVEL' and unit~='pet') then return end
    if event=='BAG_UPDATE_DELAYED' or event=='UNIT_LEVEL' then F.Invalidate()
    elseif event=='UNIT_PET' or event=='PLAYER_ENTERING_WORLD' then F.Invalidate(true) end
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        -- Fed: the bar closes.
        -- A secret spellID is unknown: never compared.
        if unit=='player' and Plain(spell) and spell==FEED_PET and barMode and barMode~='preview' then F.CloseBar() end
        return
    end
    if event=='CURRENT_SPELL_CAST_CHANGED' or event=='UPDATE_SPELL_TARGET_ITEM_CONTEXT' then F.UpdateView();return end
    if event=='UNIT_AURA' then F.FeedTimer();return end
    -- Combat is about to lock: close now, while that is still allowed. The button cannot feed in combat
    -- (its state driver hides it); its art goes too (player, 2026-10-11: "it's in combat it should just show
    -- nothing"). A texture and a text are not protected; the art comes back when combat ends.
    if event=='PLAYER_REGEN_DISABLED' then
        if button then button.icon:SetTexture(nil);button.count:SetText('');pending=true end
        if barMode then F.CloseBar() end
        return
    end
    -- A bar that is open follows bag and pet changes.
    if (event=='BAG_UPDATE_DELAYED' or event=='UNIT_PET') and barMode and barMode~='preview' then
        if event=='UNIT_PET' then F.CloseBar() else F.FillBar(barMode) end
    end
    if event=='PLAYER_REGEN_ENABLED' and not pending then return end
    F.Refresh()
end
F.OnEvent=OnEvent
-- The hub calls fn(event, ...): the same handler without the frame argument.
OnHub=function(event,...) OnEvent(nil,event,...) end
local function SyncLater() NS.SyncEllesmerePetFood() end
function NS.SyncEllesmerePetFood()
    local s=NS.EllesmerePetFoodSettings()
    local hunter=Hunter()
    NS.OffAll(KEY)
    -- G-NEW-33 (G33R-2): a changed button or Hunger Glow moves the Feed Pet Warning's stand-down at once.
    if NS.CheckEllesmerePetFeed then NS.CheckEllesmerePetFeed() end
    if not (s.button and hunter) then WaitIcon(nil) end -- the icon listener goes with the button
    -- A changed option ends the preview (polish round 2026-10-06) and closes what is now off.
    if barMode=='preview' or (barMode=='feed' and not s.foodBar) or (barMode=='button' and not s.button) or (barMode and not hunter) then F.CloseBar() end
    if button and not (s.button and hunter) then
        -- The button is secure: hidden once combat ends (the kit's combat queue).
        if InCombat() then pending=true;if NS.InCombat() then NS.AfterCombat('petFood.sync',SyncLater) end else Visibility(button,false) end
    end
    -- A bar left up in combat still closes when combat ends (review P4): CloseBar queued it.
    if not hunter or not (s.button or s.foodBar) then return end
    local function On(event,unit) NS.On(event,KEY,OnHub,unit) end
    On('BAG_UPDATE_DELAYED');On('PLAYER_ENTERING_WORLD');On('PLAYER_REGEN_ENABLED');On('PLAYER_REGEN_DISABLED')
    On('UNIT_PET','player');On('UNIT_LEVEL','pet');On('UNIT_SPELLCAST_SUCCEEDED','player')
    if s.foodBar then
        On('CURRENT_SPELL_CAST_CHANGED')
        if not C_EventUtils or Read(C_EventUtils.IsEventValid,'UPDATE_SPELL_TARGET_ITEM_CONTEXT')==true then On('UPDATE_SPELL_TARGET_ITEM_CONTEXT') end
    end
    if barMode and not InCombat() then F.FillBar(barMode) end
    if s.button then
        On('UNIT_HAPPINESS','pet');On('UNIT_AURA','pet')
        if InCombat() then pending=true;return end
        BuildButton();Position()
        Visibility(button,FeedKnown())
        F.Invalidate();F.Refresh()
    end
end

local LABELS={'Pet Food Button','Pet Food Bar','Food Choice','Auto-Buy Pet Food Settings','Pet Food Bar Border Size','Pet Food Bar Icon Zoom',
    'Pet Food Bar Border Style','Pet Food Bar Frame Strata','Show Pet Food Bar Tooltip On Hover',
    'Pet Food Button Border Size','Pet Food Button Icon Zoom','Pet Food Button Border Style','Pet Food Button Opacity %','Pet Food Button Frame Strata','Show Pet Food Button Tooltip On Hover','Pet Food Bar Count Text Color','Pet Food Button Count Text Color','Reset Pet Food',
    'Hunger Glow','Pushed Type','Highlight Type','Pet Food Buttons Interactions Color','Class Colored Pet Food Buttons Interactions'}
-- Options read and write the live settings table on every get and set (player report A1,
-- 2026-10-07: a table captured at build time was orphaned by a profile switch or import).
-- The kit's live settings view (Bootstrap); a plain one where the kit is not loaded (test worlds).
local function LiveTable(get)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get) end
    return setmetatable({},{__index=function(_,k) return get()[k] end,__newindex=function(_,k,v) get()[k]=v end})
end
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
local TIPS={['Pet Food Bar > Slot Size']='Width and height of each food slot, in pixels.',
    ['Pet Food Bar > Columns']='How many slots per row before the bar wraps.'}
function NS.AddEllesmerePetFoodOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    -- Search prebuild: labels only, no settings or frames.
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        for i=1,#LABELS,2 do Row({type='label',text=LABELS[i]},LABELS[i+1] and {type='label',text=LABELS[i+1]} or EUI.BlankRowCfg()) end
        return
    end
    local s=LiveTable(NS.EllesmerePetFoodSettings)
    local function Blank() return EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''} end
    local function Set(key,v)
        local l=LIMITS[key]
        if l and (not Num(v) or v<l[1] or v>l[2]) then return end
        s[key]=v;NS.SyncEllesmerePetFood()
    end
    local function RestockOn() return NS.EllesmereRestockPetFoodOn and NS.EllesmereRestockPetFoodOn() or false end
    local function ButtonOff() return not s.button end
    local function BarOff() return not (s.foodBar or s.button) end
    local function Slider(label,key,min,max)
        return {type='slider',label=label,min=min,max=max,step=1,get=function() return s[key] end,set=function(v) Set(key,v) end}
    end
    local btn={type='toggle',text='Pet Food Button',tooltip='A button beside the pet frame: left click feeds your chosen food; right click opens the Pet Food Bar with every food your pet eats. Hidden in combat. The border shows happiness. Move it in Unlock Mode: Pet Food.',
        getValue=function() return s.button end,setValue=function(v) Set('button',v==true) end}
    btn.cog={title='Pet Food Button',disabled=ButtonOff,disabledTooltip='Pet Food Button',rows={Slider('Size','size',20,44)}}
    local barRow={type='toggle',text='Pet Food Bar',tooltip='When you cast Feed Pet, a small bar lists every food in your bags your pet eats, raw meat included. Click one to feed it. It closes after feeding, on Escape, or when Feed Pet is cancelled. Move it in Unlock Mode: Pet Food Bar.',
        getValue=function() return s.foodBar end,setValue=function(v) Set('foodBar',v==true) end}
    barRow.cog={title='Pet Food Bar',disabled=BarOff,disabledTooltip='Pet Food Bar',rows={Slider('Slot Size','barSize',24,48),Slider('Columns','barColumns',1,12),
        {type='slider',label='Opacity',min=20,max=100,step=1,tooltip='How opaque the bar is, in percent. 100 is fully solid.',get=function() return math.floor(s.barAlpha*100+.5) end, -- F4.RR-21 (N22)
            set=function(v) if Num(v) then Set('barAlpha',v/100) end end}}}
    barRow.preview={tip='Preview the bar',show=NS.PreviewEllesmerePetFoodBar,hide=function() if F.BarMode()=='preview' then F.CloseBar() end end,duration=3,disabled=BarOff,disabledTooltip='Pet Food Bar'}
    Row(btn,barRow)
    Row({type='dropdown',text='Food Choice',values={level='Highest Level',cheap='Cheapest'},order={'level','cheap'},
        tooltip='Highest Level pleases your pet most. Cheapest uses the lowest vendor value that is no more than 20 levels below your pet.',
        -- The bar is ordered by Food Choice too (review P6).
        disabled=function() return not (s.button or RestockOn() or s.foodBar) end,disabledTooltip='Pet Food Button',
        getValue=function() return s.choice end,setValue=function(v) if v=='level' or v=='cheap' then Set('choice',v) end end},
    -- Auto-Buy Pet Food and Keep Pet Food moved to Warnings > VENDOR RESTOCK (settings migrated).
        {type='button',text='Auto-Buy Pet Food Settings',tooltip='Auto-buying pet food is part of Vendor Restock on the Warnings page.',
        onClick=function() if NS.OpenEllesmereCompanionSection then NS.OpenEllesmereCompanionSection({page='Warnings',section='VENDOR RESTOCK'}) end end})
    -- Style kit (polish round 2026-10-06): Ellesmere's icon knobs for the bar slots and the button.
    -- Hunger Glow on the button and the pushed / highlight art of the button and bar slots (patch 2 B6).
    local function ButtonStyle() return NS.EllesmerePetFoodSettings().buttonStyle end
    -- "Hunger Glow" (agent S, 2026-10-07): "Pet Food Button Hunger Glow" was cut off beside its glow tools.
    local hunger=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Hunger',ButtonStyle,function() NS.SyncEllesmerePetFood();F.Refresh() end,
        {prefix='hungerGlow',disabled=ButtonOff,why='Pet Food Button',tooltip='A glow on the Pet Food Button while your pet is not happy and you carry food it eats. None by default.'})
    if hunger then Row(hunger,Blank()) end
    if NS.EllesmereButtonFeelRows then NS.EllesmereButtonFeelRows(Row,'Pet Food Buttons',ButtonStyle,function() NS.SyncEllesmerePetFood();F.Refresh() end,{disabled=BarOff,why='Pet Food Bar'}) end
    if NS.EllesmereIconStyleRows then
        NS.EllesmereIconStyleRows(Row,'Pet Food Bar',function() return NS.EllesmerePetFoodSettings().barStyle end,NS.SyncEllesmerePetFood,{opacity=false,tooltip=true,disabled=BarOff,why='Pet Food Bar'})
        NS.EllesmereIconStyleRows(Row,'Pet Food Button',function() return NS.EllesmerePetFoodSettings().buttonStyle end,
            function() NS.SyncEllesmerePetFood();F.Refresh() end,{tooltip=true,disabled=ButtonOff,why='Pet Food Button'})
    end
    if NS.EllesmereTextStyleRow then
        Row(NS.EllesmereTextStyleRow('Pet Food Bar Count',function() return NS.EllesmerePetFoodSettings().barStyle end,'count',11,NS.SyncEllesmerePetFood,{disabled=BarOff,why='Pet Food Bar'}),
            NS.EllesmereTextStyleRow('Pet Food Button Count',function() return NS.EllesmerePetFoodSettings().buttonStyle end,'count',10,function() NS.SyncEllesmerePetFood();F.Refresh() end,{disabled=ButtonOff,why='Pet Food Button'}))
    end
    -- The section's one Reset (H-41, F5.N34b): confirmed, alone on the last row; which elements are on and
    -- both positions stay (N34: positions live in Unlock Mode).
    local function Reset()
        s.size,s.choice=DEFAULTS.size,DEFAULTS.choice
        s.barSize,s.barColumns,s.barAlpha=DEFAULTS.barSize,DEFAULTS.barColumns,DEFAULTS.barAlpha
        s.barStyle,s.buttonStyle={}, {}
        NS.InvalidateSettings('petFood') -- the new style tables are made ready again (Hunger Glow: None)
        NS.SyncEllesmerePetFood();F.Refresh()
    end
    local tip='Restores the button size, food choice and the bar and button look. Pet Food Button and Pet Food Bar stay on or off, and both stay where they are.'
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Pet Food',Reset,tip,{'Pet Food Button','Pet Food Bar'})
        or {type='button',text='Reset Pet Food',tooltip=tip,onClick=Reset,resetKeeps={'Pet Food Button','Pet Food Bar'}}
    reset.solo=true
    Row(reset,Blank())
end

NS.On('PLAYER_LOGIN',KEY..'.boot',function() NS.Off('PLAYER_LOGIN',KEY..'.boot');NS.SyncEllesmerePetFood() end)
