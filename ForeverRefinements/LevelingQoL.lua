if EUI_CLIENT_BLOCKED then return end
-- Levelling helpers (plan 10.3 priority 2/3 and section 11 forum picks). Each is a separate
-- toggle and registers its events only while on.
--   Breath / Fatigue / Feign Death bars (player: "skin the breath bar"): Forever's
--     MirrorTimerContainer bars get the flat Ellesmere look: dark track, 1 px border, state
--     colour, the suite font. Blizzard keeps the timers, layout and Edit Mode position.
--   Target Range Fade (forum, 22 + 6): the target frame fades while Ellesmere's own range check
--     says the target is beyond attack range (audit A20), at the cutoff its nameplate Range Check
--     uses, so the frame and the plate agree; the dead zone counts as in range.
--   Loot Left Behind (player idea): when a loot window closes with items of a chosen
--     rarity still in it (full bags, rushing), say what was left and whether bags are full.
--     The same collector feeds the Loot Left Behind Window (CoreLootReminder.lua, G-NEW-8).
--   Gathering Tracking (FR25): out of combat with no tracking at all, name the learned
--     Find Herbs / Find Minerals.
--   Zone Levels On Map is retired (player decision D10, 2026-10-07): Leatrix Maps already shows
--     zone levels, and the suite does not overlap addons Forever players commonly run. The saved
--     key stays; nothing reads it.
--   Close Bags Opened By NPCs (FR32): a vendor, mailbox, auction house or trade window opens
--     the bags through OpenAllBags, which Ellesmere follows, but nothing closes Ellesmere's
--     bags again. When that window closes, bags that opened with it (within half a second)
--     close through Ellesmere; bags you had open, opened later, or a Feed Pet selection stay.
--   Show When Mana Missing (FR23) is retired (plugin rules, 2026-10-06): it replaced two
--     functions in Ellesmere's unit frame module, and Ellesmere's reveal has no public way in.
--     The saved key stays; nothing reads it.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local L={}
local unpack=unpack or table.unpack
NS.LevelingQoL=L
-- Everything starts off for everyone (compliance review 3, 2026-10-06; F1.2).
local DEFAULTS={rangeFade=false,rangeAlpha=.45,lootQuality=2,gatherTrack=false,manaVisible=false,
    mirrorSkin=false,lootLeft=false,closeBags=false}
local prepared=setmetatable({},{__mode='k'})
local function PrepareSettings(s)
    for k,v in pairs(DEFAULTS) do
        local own=s[k]
        if (issecretvalue and issecretvalue(own)) or type(own)~=type(v) or
            type(v)=='number' and (own~=own or own<=-math.huge or own>=math.huge) then s[k]=v end
    end
    if s.rangeAlpha<.1 or s.rangeAlpha>.9 then s.rangeAlpha=DEFAULTS.rangeAlpha end
    if s.lootQuality<0 or s.lootQuality>5 then s.lootQuality=DEFAULTS.lootQuality end
    prepared[s]=true
end
function NS.EllesmereLevelingSettings()
    if NS.Settings then return NS.Settings('levelingQoL',{},PrepareSettings) end
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.levelingQoL
    if type(s)~='table' then s={};FHKEllesmereDB.levelingQoL=s end
    if not prepared[s] then PrepareSettings(s) end
    return s
end
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Public(v) if Plain(v) then return v end end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c,d,e,f,g,h=pcall(fn,...)
    if ok then return Public(a),Public(b),Public(c),Public(d),Public(e),Public(f),Public(g),Public(h) end
end
local function Num(v) return Plain(v) and type(v)=='number' and v==v end
local function InCombat() return Read(_G.InCombatLockdown)~=false end
local function Font(fs,size)
    if not (fs and fs.SetFont) then return end
    local path=EUI.GetFontPath and EUI.GetFontPath('extras') or 'Fonts\\FRIZQT__.TTF'
    fs:SetFont(path,size,'OUTLINE')
end
local C=NS.Colours or {}

-------------------------------------------------------------------------------
-- Breath / Fatigue / Feign Death bars.
-------------------------------------------------------------------------------
local MIRROR={BREATH=C.mirrorBreath or {.25,.6,1},EXHAUSTION=C.mirrorFatigue or C.caution or {1,.82,0},
    FEIGNDEATH=C.mirrorFeign or {.7,.62,.85},DEATH=C.danger or {1,.3,.25}}
local skinned={}
function L.SkinMirror(frame)
    if not (frame and frame.StatusBar) then return end
    local on=NS.EllesmereLevelingSettings().mirrorSkin
    local bar=frame.StatusBar
    local st=skinned[frame]
    if not on then
        if st then
            if frame.Border then frame.Border:SetAlpha(st.borderAlpha or 1) end
            if frame.TextBorder then frame.TextBorder:SetAlpha(st.textBorderAlpha or 1) end
            if st.font and frame.Text then frame.Text:SetFont(unpack(st.font)) end
            if st.bg then st.bg:Hide() end
            if st.border and st.border.SetAlpha then st.border:SetAlpha(0) end
            if frame.timer and _G.MirrorTimerAtlas and bar.SetStatusBarTexture then bar:SetStatusBarTexture(MirrorTimerAtlas[frame.timer]) end
            if bar.SetStatusBarColor then bar:SetStatusBarColor(1,1,1,1) end
        end
        return
    end
    if not st then
        st={}
        st.borderAlpha=frame.Border and Read(frame.Border.GetAlpha,frame.Border)
        st.textBorderAlpha=frame.TextBorder and Read(frame.TextBorder.GetAlpha,frame.TextBorder)
        if frame.Text then
            local path,size,flags=Read(frame.Text.GetFont,frame.Text)
            if type(path)=='string' and Num(size) then st.font={path,size,flags or ''} end
        end
        st.bg=bar:CreateTexture(nil,'BACKGROUND',nil,-7);st.bg:SetAllPoints();st.bg:SetColorTexture(.055,.065,.075,.95)
        st.border=EUI.MakeBorder and EUI.MakeBorder(bar,0,0,0,1) or nil
        skinned[frame]=st
    end
    for _,t in ipairs({frame.Border,frame.TextBorder}) do if t then t:SetAlpha(0) end end
    st.bg:Show()
    if st.border and st.border.SetAlpha then st.border:SetAlpha(1) end
    if bar.SetStatusBarTexture then bar:SetStatusBarTexture('Interface\\Buttons\\WHITE8x8') end
    local c=MIRROR[frame.timer] or MIRROR.BREATH
    if bar.SetStatusBarColor then bar:SetStatusBarColor(c[1],c[2],c[3],1) end
    Font(frame.Text,11)
end
local mirrorHooked=false
function L.HookMirror()
    -- F4.RF-P2 (RF-FEAT-11): with the skin off and never hooked there is nothing to hook and nothing to restore.
    if not mirrorHooked and not NS.EllesmereLevelingSettings().mirrorSkin then return end
    local box=rawget(_G,'MirrorTimerContainer')
    if type(box)~='table' or type(box.mirrorTimers)~='table' then return end
    if not mirrorHooked then
        for _,frame in ipairs(box.mirrorTimers) do
            if type(frame.Setup)=='function' then hooksecurefunc(frame,'Setup',L.SkinMirror) end
        end
        mirrorHooked=true
    end
    for _,frame in ipairs(box.mirrorTimers) do if frame.timer then L.SkinMirror(frame) end end
end

-------------------------------------------------------------------------------
-- Target Range Fade.
-------------------------------------------------------------------------------
local faded,fadeTicker=nil,nil
-- Ellesmere's public target frame (its global name), never the module's internals.
local function TargetFrame()
    local f=rawget(_G,'EllesmereUIUnitFrames_Target')
    return type(f)=='table' and type(f.SetAlpha)=='function' and f or nil
end
function L.CheckRange()
    local s=NS.EllesmereLevelingSettings()
    local f=TargetFrame()
    local want=false
    if s.rangeFade and f and Read(_G.UnitExists,'target')==true and EUI.Range_IsBeyondAttackRange then
        local cutoff=NS.EllesmereNativeRangeCutoff and NS.EllesmereNativeRangeCutoff() or nil
        want=Read(EUI.Range_IsBeyondAttackRange,'target',cutoff)==true
    end
    if faded and faded.frame~=f then faded.frame:SetAlpha(faded.alpha);faded=nil end
    if want and not faded and f then
        faded={frame=f,alpha=Read(f.GetAlpha,f) or 1}
    end
    if want and f then f:SetAlpha(Num(s.rangeAlpha) and s.rangeAlpha or .45)
    elseif faded then
        faded.frame:SetAlpha(faded.alpha)
        faded=nil
    end
end
-- The eye (matrix #17, agent M): the target frame faded for three seconds, then back to its real state.
local fadePreview
function NS.PreviewEllesmereRangeFade()
    local f=TargetFrame()
    if not f then return end
    local s=NS.EllesmereLevelingSettings()
    if not fadePreview then fadePreview={frame=f,alpha=faded and faded.alpha or Read(f.GetAlpha,f) or 1,token=0} end
    fadePreview.token=fadePreview.token+1
    local token=fadePreview.token
    f:SetAlpha(Num(s.rangeAlpha) and s.rangeAlpha or .45)
    if C_Timer and C_Timer.After then C_Timer.After(3,function() if fadePreview and fadePreview.token==token then NS.EndEllesmereRangeFadePreview() end end) end
end
function NS.EndEllesmereRangeFadePreview()
    if not fadePreview then return end
    local p=fadePreview;fadePreview=nil
    if not faded then p.frame:SetAlpha(p.alpha) end
    L.CheckRange()
end
local function RangeTicker(on)
    if on and not fadeTicker and C_Timer and C_Timer.NewTicker then fadeTicker=C_Timer.NewTicker(.25,L.CheckRange)
    elseif not on and fadeTicker then fadeTicker:Cancel();fadeTicker=nil end
end

-------------------------------------------------------------------------------
-- Loot Left Behind.
-------------------------------------------------------------------------------
local loot,cleared,lootActive={}, {},false
local lootSlots=0 -- the highest slot read in this loot window
local lootToken=0
local invFull=false -- an inventory-full error during this loot window (Loot Left Behind Window only)
local driver
-- Free general bag slots; nil when no bag could be read, so unknown never counts as full (G-NEW-8 G8RR-2).
-- Only bag family 0 counts (B2-1, 2026-10-10 run): a quiver or ammo pouch reports its own free slots,
-- which loot cannot use, so a hunter's empty quiver slots never hide full bags. A nil family (the
-- return is nilable) counts as general.
local function FreeSlots()
    local free,read=0,false
    for bag=0,(_G.NUM_BAG_SLOTS or 4) do
        local n,family=Read(C_Container and C_Container.GetContainerNumFreeSlots,bag)
        if Num(n) then
            read=true
            if family==nil or family==0 then free=free+n end
        end
    end
    return read and free or nil
end
-- The full-bags verdict, read-only (F3.2a: the dev kit and diagnostics): true when the general bags read 0
-- free slots, false when some are free, nil when no bag could be read (unknown never counts as full). It
-- reads on call only: no event, cache or cost.
function L.BagsFull()
    local free=FreeSlots()
    if free==nil then return nil end
    return free==0
end
-- The Loot Left Behind Window (CoreLootReminder.lua) adds two events, only between open and close.
local function WindowOn() return NS.LootWindow and NS.LootWindow.On and NS.LootWindow.On() or false end
local function WindowEvents(on)
    if not driver then return end
    for _,e in ipairs({'LOOT_SLOT_CHANGED','UI_ERROR_MESSAGE'}) do
        if on then driver:RegisterEvent(e) else driver:UnregisterEvent(e) end
    end
end
-- While the window is on (G-NEW-8 s4.2) a slot is read raw: each return is tested with issecretvalue
-- before any type check, and a secret one is kept as this marker (compared by identity only), so a
-- secret quest flag stays "cannot rule out" instead of reading as "no".
local SECRET={}
local function Raw(v) if not Plain(v) then return SECRET end return v end
local ITEM_SLOT=Enum and Enum.LootSlotType and Enum.LootSlotType.Item or 1
-- One slot: icon (GetLootSlotInfo return 1, LootFrame.lua:228), count, quality, link. A later open
-- read never drops a snapshot (auto-loot empties the window); a changed slot that no longer reads
-- as a lootable item does. Window on: also qualityKnown, the quest flags (returns 7 and 8) and the item
-- class (C_Item.GetItemInfoInstant returns 6 and 7, ItemDocumentation.lua:676-677) for the s4.1 filter.
local function ReadSlot(i,changed)
    local icon,count,quality,locked,known,quest,questSecret,_ -- CODEC-3: the skipped returns stay local
    local window=WindowOn()
    if window then
        local fn=_G.GetLootSlotInfo
        local ok,a,_,c,_,e,f,g,h
        if type(fn)=='function' then ok,a,_,c,_,e,f,g,h=pcall(fn,i) end
        if not ok then if changed then loot[i]=nil end;return end
        icon,count,locked=Public(a),Public(c),Public(f)
        local q,isQuest,questID=Raw(e),Raw(g),Raw(h)
        known=type(q)=='number' and q==q
        quality=known and q or nil
        quest=isQuest==true or (type(questID)=='number' and questID>0)
        questSecret=isQuest==SECRET or questID==SECRET
    else
        icon,_,count,_,quality,locked=Read(_G.GetLootSlotInfo,i)
    end
    local link=Read(_G.GetLootSlotLink,i)
    local kind=Read(_G.GetLootSlotType,i)
    local isItem=kind==nil or kind==ITEM_SLOT
    -- Locked slots (a group roll, someone else's loot) were never yours to take.
    if not cleared[i] and type(link)=='string' and isItem and locked~=true then
        local item={link=link,count=Num(count) and count or 1,quality=Num(quality) and quality or 0,
            icon=(Num(icon) or type(icon)=='string') and icon or nil}
        if window then
            item.qualityKnown,item.quest,item.questSecret=known,quest,questSecret
            local _,_,_,_,_,classID,subClassID=Read(C_Item and C_Item.GetItemInfoInstant,link)
            item.classID=Num(classID) and classID or nil
            item.subClassID=Num(subClassID) and subClassID or nil
        end
        loot[i]=item
    elseif changed then loot[i]=nil end
end
function L.LootOpened()
    if not NS.EllesmereLevelingSettings().lootLeft then return end
    if not lootActive then
        loot,cleared={},{};lootActive=true;invFull=false;lootSlots=0
        if WindowOn() then WindowEvents(true) end
    end
    local n=Read(_G.GetNumLootItems)
    n=Num(n) and n or 0
    if n>lootSlots then lootSlots=n end
    for i=1,n do ReadSlot(i) end
end
function L.LootCleared(slot) if Num(slot) then cleared[slot]=true;loot[slot]=nil end end
function L.LootChanged(slot) if lootActive and Num(slot) and not cleared[slot] then ReadSlot(slot,true);if slot>lootSlots then lootSlots=slot end end end
-- The inventory-full error by its game error name (GetGameMessageInfo, GameErrorDocumentation.lua:10).
function L.LootError(errorType)
    if lootActive and Num(errorType) and Read(_G.GetGameMessageInfo,errorType)=='ERR_INV_FULL' then invFull=true end
end
function L.LootClosed()
    local s=NS.EllesmereLevelingSettings()
    lootActive=false
    WindowEvents(false)
    local errorFull=invFull;invFull=false
    if not s.lootLeft then loot,cleared={},{};return end
    local left={}
    -- In slot order, so the window lists items as the loot window did. The chat line and the warning keep
    -- the threshold alone (G-NEW-8 Q7); the window gets every kept slot and filters them itself (s4.1),
    -- before the return below, so a close that left only useful items still reaches it.
    local window=WindowOn() and NS.LootWindow.Add
    local slots=window and {} or nil
    for i=1,lootSlots do
        local item=loot[i]
        if item then
            if item.quality>=(s.lootQuality or 2) then left[#left+1]=item end
            if slots then slots[#slots+1]=item end
        end
    end
    loot,cleared={},{}
    local free=(#left>0 or (slots and #slots>0)) and FreeSlots() or nil
    local full=free==0
    if slots and #slots>0 then window(slots,full or errorFull) end
    if #left==0 then return end
    local parts={}
    for _,item in ipairs(left) do parts[#parts+1]=item.link..(item.count>1 and ('x'..item.count) or '') end
    -- Bags full is not danger (DD:22, G-NEW-32 VC-1): the caution token, as the warning below paints it.
    local g=C.caution or {1,.82,0}
    local bags=full and ('|cff%02x%02x%02x(bags full)|r'):format(math.floor(g[1]*255+.5),math.floor(g[2]*255+.5),math.floor(g[3]*255+.5))
    local line='|cff0cd29fForever Refinements:|r Left in the loot window: '..table.concat(parts,', ')..(bags and ' '..bags or '')
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage(line) end
    if NS.ShowEllesmereWarning then
        NS.ShowEllesmereWarning('lootLeft','Loot Left Behind ('..#left..')'..(full and ' - Bags Full' or ''),C.caution or {1,.82,0})
        lootToken=lootToken+1
        local token=lootToken
        if C_Timer and C_Timer.After then C_Timer.After(5,function() if token==lootToken and NS.HideEllesmereWarning then NS.HideEllesmereWarning('lootLeft') end end) end
    end
    return left,full
end

-------------------------------------------------------------------------------
-- Gathering Tracking.
-------------------------------------------------------------------------------
local GATHER={2383,2580} -- Find Herbs, Find Minerals
local function SpellName(id)
    local name=C_Spell and Read(C_Spell.GetSpellName,id)
    return type(name)=='string' and name or nil
end
local function Known(id) return NS.SpellKnown(id) end -- any rank (F4.SC-09, the kit)
function L.CheckGather()
    local s=NS.EllesmereLevelingSettings()
    local show
    -- Not while the player cannot act on it (SCENARIO_REVIEW S50).
    local away=NS.EllesmereAway and NS.EllesmereAway('act')
    if s.gatherTrack and not InCombat() and not away then
        local M=C_Minimap
        local n=M and Read(M.GetNumTrackingTypes)
        local any,readable=false,Num(n)
        for i=1,Num(n) and n or 0 do
            local info=Read(M.GetTrackingInfo,i)
            if type(info)~='table' or not Plain(info.type) or not Plain(info.active) then readable=false
            elseif info.type=='spell' and info.active==true then any=true end
        end
        if readable and not any then
            for _,id in ipairs(GATHER) do if Known(id) then show=SpellName(id);break end end
        end
    end
    if show and NS.ShowEllesmereWarning then NS.ShowEllesmereWarning('gather',show,{.96,.945,.925})
    elseif NS.HideEllesmereWarning then NS.HideEllesmereWarning('gather') end
end

-------------------------------------------------------------------------------
-- Close Bags Opened By NPCs.
-------------------------------------------------------------------------------
local OPEN_EVENTS={MERCHANT_SHOW=true,MAIL_SHOW=true,AUCTION_HOUSE_SHOW=true,TRADE_SHOW=true}
local CLOSE_EVENTS={MERCHANT_CLOSED=true,MAIL_CLOSED=true,AUCTION_HOUSE_CLOSED=true,TRADE_CLOSED=true}
local bagsShownAt,interactionAt,bagsHooked=nil,nil,false
local closeToken=0
local function Now() return GetTime and GetTime() or 0 end
local function BagsRoot()
    local root=rawget(_G,'EUI_Bags')
    return type(root)=='table' and root or nil
end
function L.WatchBags()
    local root=BagsRoot()
    if bagsHooked or not root or not root.HookScript then return end
    bagsHooked=true
    root:HookScript('OnShow',function() bagsShownAt=Now() end)
    root:HookScript('OnHide',function() bagsShownAt=nil end)
    if Read(root.IsShown,root)==true then bagsShownAt=-100 end
end
function L.Interaction(event)
    local root=BagsRoot()
    if not root then return end
    if OPEN_EVENTS[event] then closeToken=closeToken+1;interactionAt=Now();return end
    if not CLOSE_EVENTS[event] or not interactionAt then return end
    local started=interactionAt;interactionAt=nil
    if not NS.EllesmereLevelingSettings().closeBags or Read(root.IsShown,root)~=true or not bagsShownAt then return end
    if NS.PetFood and NS.PetFood.FeedTargeting and NS.PetFood.FeedTargeting() then return end
    -- Opened with the window: shown at most half a second either side of it opening.
    if math.abs(bagsShownAt-started)>.5 then return end
    closeToken=closeToken+1
    local token,shownAt=closeToken,bagsShownAt
    C_Timer.After(0,function()
        if token~=closeToken or interactionAt or bagsShownAt~=shownAt or not NS.EllesmereLevelingSettings().closeBags then return end
        if NS.PetFood and NS.PetFood.FeedTargeting and NS.PetFood.FeedTargeting() then return end
        if Read(root.IsShown,root)==true and type(ToggleAllBags)=='function' then pcall(ToggleAllBags) end
    end)
end

-------------------------------------------------------------------------------
-- Events and options.
-------------------------------------------------------------------------------
function L.OnEvent(_,event,arg1)
    if OPEN_EVENTS[event] or CLOSE_EVENTS[event] then L.WatchBags();L.Interaction(event);return end
    if event=='LOOT_OPENED' or event=='LOOT_READY' then L.LootOpened()
    elseif event=='LOOT_SLOT_CLEARED' then L.LootCleared(arg1)
    elseif event=='LOOT_SLOT_CHANGED' then L.LootChanged(arg1)
    elseif event=='UI_ERROR_MESSAGE' then L.LootError(arg1)
    elseif event=='LOOT_CLOSED' then L.LootClosed()
    elseif event=='PLAYER_TARGET_CHANGED' then
        L.CheckRange();RangeTicker(NS.EllesmereLevelingSettings().rangeFade and Read(_G.UnitExists,'target')==true)
    elseif event=='ADDON_LOADED' then
        if arg1=='Blizzard_MirrorTimer' then
            L.HookMirror()
            if mirrorHooked then driver:UnregisterEvent('ADDON_LOADED') end
        end
    else
        L.CheckGather()
        if event=='PLAYER_ENTERING_WORLD' then L.HookMirror() end
    end
end
function NS.SyncEllesmereLeveling()
    local s=NS.EllesmereLevelingSettings()
    if not s.lootLeft then
        loot,cleared,lootActive={}, {},false;lootToken=lootToken+1
        if NS.HideEllesmereWarning then NS.HideEllesmereWarning('lootLeft') end
    end
    if not s.closeBags then interactionAt=nil;closeToken=closeToken+1 end
    if not driver then driver=CreateFrame('Frame');driver:SetScript('OnEvent',L.OnEvent) end
    driver:UnregisterAllEvents()
    -- F4.RF-P2 (RF-FEAT-11): the world-load event is for the two helpers that read the world on it (mirror skin, gathering
    -- cue) and ADDON_LOADED only until the mirror timers are hooked; with every helper off nothing is registered here.
    if s.mirrorSkin and not mirrorHooked then driver:RegisterEvent('ADDON_LOADED') end
    if s.mirrorSkin or s.gatherTrack then driver:RegisterEvent('PLAYER_ENTERING_WORLD') end
    if s.lootLeft then for _,e in ipairs({'LOOT_OPENED','LOOT_READY','LOOT_SLOT_CLEARED','LOOT_CLOSED'}) do driver:RegisterEvent(e) end end
    if s.lootLeft and lootActive and WindowOn() then WindowEvents(true) end
    if s.rangeFade then driver:RegisterEvent('PLAYER_TARGET_CHANGED') end
    -- Death, taxi and mount changes re-check it too (away rule, SCENARIO_REVIEW S50).
    if s.gatherTrack then for _,e in ipairs({'MINIMAP_UPDATE_TRACKING','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','SPELLS_CHANGED',
        'PLAYER_DEAD','PLAYER_ALIVE','PLAYER_UNGHOST','PLAYER_CONTROL_LOST','PLAYER_CONTROL_GAINED','PLAYER_MOUNT_DISPLAY_CHANGED'}) do
        if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e) then driver:RegisterEvent(e) end
    end end
    if s.closeBags then
        L.WatchBags()
        for e in pairs(OPEN_EVENTS) do driver:RegisterEvent(e) end
        for e in pairs(CLOSE_EVENTS) do driver:RegisterEvent(e) end
    end
    if NS.EndEllesmereRangeFadePreview then NS.EndEllesmereRangeFadePreview() end
    -- Loot Highlights first (G-NEW-38): it classifies the records the window then repaints.
    if NS.LootHighlights and NS.LootHighlights.Sync then NS.LootHighlights.Sync() end
    if NS.LootWindow and NS.LootWindow.Sync then NS.LootWindow.Sync() end
    L.HookMirror();L.CheckGather();L.CheckRange()
    if mirrorHooked then driver:UnregisterEvent('ADDON_LOADED') end
    RangeTicker(s.rangeFade and Read(_G.UnitExists,'target')==true)
end
-- Options read and write the live settings table on every get and set (player report A1,
-- 2026-10-07: a table captured at build time was orphaned by a profile switch or import).
-- The kit's live settings view (Bootstrap); a plain one where the kit is not loaded (test worlds).
local function LiveTable(get)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get) end
    return setmetatable({},{__index=function(_,k) return get()[k] end,__newindex=function(_,k,v) get()[k]=v end})
end
-- Hover tooltips for rows that had none (player, 2026-10-06), see NS.EllesmereTipRows.
local TIPS={['Loot Left Behind From']='The lowest item quality that counts as left behind.',
    ['Out Of Range Opacity']='How faded the target frame is while your target is out of range.'}
function NS.AddEllesmereLevelingOptions(Row)
    if NS.EllesmereTipRows then Row=NS.EllesmereTipRows(Row,TIPS) end
    if NS.EllesmereAutoDependsOn then Row=NS.EllesmereAutoDependsOn(Row) end
    local s=LiveTable(NS.EllesmereLevelingSettings)
    -- Hunter wording only for hunters (options review 3); an unreadable class sees everything.
    local cls=select(2,Read(_G.UnitClass,'player'))
    local hunter=cls=='HUNTER' or type(cls)~='string'
    local function Set(key,v) s[key]=v;NS.SyncEllesmereLeveling() end
    local skin={type='toggle',text='Skin Breath And Fatigue Bars',tooltip=(hunter and 'Breath, fatigue and Feign Death bars' or 'Breath and fatigue bars')..' take the flat Ellesmere look: dark track, thin border, a color per timer. Move them in Blizzard Edit Mode.',
        getValue=function() return s.mirrorSkin end,setValue=function(v) Set('mirrorSkin',v) end}
    if NS.EllesmereColorSwatch then
        skin.swatches={NS.EllesmereColorSwatch('mirrorBreath','Breath Bar Color'),NS.EllesmereColorSwatch('mirrorFatigue','Fatigue Bar Color'),
            hunter and NS.EllesmereColorSwatch('mirrorFeign','Feign Death Bar Color') or nil}
        -- The colors apply to skinned bars only: they say so while the skin is off.
        for _,sw in ipairs(skin.swatches) do sw.disabled=function() return not s.mirrorSkin end;sw.disabledTooltip='Skin Breath And Fatigue Bars' end
    end
    Row(skin,{type='toggle',text='Loot Left Behind',tooltip='When a loot window closes with items still in it (full bags or rushing), lists them in chat and warns, saying when your bags are full.',
        getValue=function() return s.lootLeft end,setValue=function(v) Set('lootLeft',v) end})
    Row({type='dropdown',text='Loot Left Behind From',values={['0']='Poor',['1']='Common',['2']='Uncommon',['3']='Rare',['4']='Epic'},order={'0','1','2','3','4'},
        disabled=function() return not s.lootLeft end,disabledTooltip='Loot Left Behind',
        getValue=function() return tostring(s.lootQuality) end,setValue=function(v) Set('lootQuality',tonumber(v) or 2) end},
        EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    local fade={type='toggle',text='Target Range Fade',tooltip=hunter and 'The target frame fades while your target is out of range. Never in the dead zone, where the range indicator already says so.' or 'The target frame fades while your target is out of range.',
        getValue=function() return s.rangeFade end,setValue=function(v) Set('rangeFade',v) end}
    fade.cog={title='Target Range Fade',disabled=function() return not s.rangeFade end,disabledTooltip='Target Range Fade',rows={
        {type='slider',label='Out Of Range Opacity',min=10,max=90,step=1, -- F4.RR-21 (N22)
            get=function() return math.floor(s.rangeAlpha*100+.5) end,
            set=function(v) s.rangeAlpha=v/100;L.CheckRange() end}}}
    fade.preview={tip='Preview the fade on your target frame (needs a target)',show=NS.PreviewEllesmereRangeFade,hide=NS.EndEllesmereRangeFadePreview,duration=3,
        disabled=function() return not s.rangeFade end,disabledTooltip='Target Range Fade'}
    Row(fade,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    -- N34 (SC6C-2): the confirmed Reset Bar Colors sits alone on its row (the row kit keeps it apart).
    if NS.EllesmereResetColors then Row(NS.EllesmereResetColors({'mirrorBreath','mirrorFatigue','mirrorFeign'},'Reset Bar Colors'),EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    -- Explanations live in the tooltips (Ellesmere style, polish round 2026-10-06).
    Row({type='toggle',text='Close Bags Opened By NPCs',tooltip='When a vendor, mailbox, auction house or trade window closes, your bags close too if they opened with it. Bags you had open or opened yourself stay. The bank already does this by itself.',
        getValue=function() return s.closeBags end,setValue=function(v) Set('closeBags',v) end},
        {type='toggle',text='Gathering Tracking Cue',tooltip='Out of combat with no tracking on: names your learned Find Herbs or Find Minerals. Quiet while any tracking is on (tracking spells share one slot), and while dead, mounted or on a taxi.',
        getValue=function() return s.gatherTrack end,setValue=function(v) Set('gatherTrack',v) end,
        -- The eye (matrix #17, agent M): a sample cue in the lane for three seconds.
        preview={tip='Preview the cue',duration=3,disabled=function() return not s.gatherTrack end,disabledTooltip='Gathering Tracking Cue',
            show=function() if NS.PreviewEllesmereWarning then NS.PreviewEllesmereWarning('gather',SpellName(GATHER[1]) or 'Find Herbs',{.96,.945,.925},false,3) end end,
            hide=function() if NS.EndEllesmereWarningPreviews then NS.EndEllesmereWarningPreviews() end end}})
end

-------------------------------------------------------------------------------
-- Warnings > Leveling header (G-NEW-12, scopes/G-NEW-12-leveling-header-preview.md revision 3, ROADMAP
-- F4.0.UI; the player's "Add the header"). One composed preview of the page's parts: the base part is the
-- Loot Left Behind warning sample, darkened with "Disabled" while Loot Left Behind is off (N5); each eye on
-- the page adds its own part (N8) through NS.SetEllesmereLevelingPreviewPart / Lines: the loot toast rows
-- (CoreLootReminder.lua), the New Spell Alerts cue (RankNotifier.lua) and the resurrection countdowns
-- (CoreResurrection.lua). One cached box, reattached when Ellesmere detached the header before rebuilding it
-- (RU-01), repainted in place from the page's widget refresh (no rebuild registration, LHR3-2); the header
-- height follows the visible parts. Each part maps to its own row (G-NEW-7 kit). Tier A only (public
-- SetContentHeader through RefinementOptions.lua, our own frames); no event, job, timer or hook.
-------------------------------------------------------------------------------
local HEADER_MAP={lootLeft={'LEVELING HELPERS','Loot Left Behind'}}
local SAMPLE_WARNING='Loot Left Behind (2) - Bags Full'
local PART_GAP,HEADER_TOP=8,12
local headerParts={}
-- A provider's part: paint(box) -> frame, width, height (made once per box, shown only while its eye and
-- master are on); frame.fhkHits = {{region, mapKey}, ...}; map = {mapKey = {'SECTION', 'Row Label'}}.
function NS.SetEllesmereLevelingPreviewPart(key,order,map,paint)
    if type(key)~='string' or type(paint)~='function' then return false end
    for i=#headerParts,1,-1 do if headerParts[i].key==key then table.remove(headerParts,i) end end
    headerParts[#headerParts+1]={key=key,order=Num(order) and order or 100,map=type(map)=='table' and map or {},paint=paint}
    table.sort(headerParts,function(a,b) return a.order<b.order end)
    return true
end
-- One lane-style sample line (the warning lane's font, size and outline; the suite font at 14 without the
-- lane): returns its width and size.
local function SampleLine(fs,text,c)
    local size=NS.PaintEllesmereWarningSample and NS.PaintEllesmereWarningSample(fs) or nil
    if not Num(size) then size=14;Font(fs,size) end
    fs:SetText(text)
    if fs.SetTextColor and type(c)=='table' then fs:SetTextColor(c[1],c[2],c[3],1) end
    local w=Read(fs.GetStringWidth,fs)
    if not (Num(w) and w>0) then w=#text*size*.55 end
    return w,size
end
-- A provider of sample lines (New Spell Alerts, the resurrection countdowns): lines(add) calls
-- add(text, color, mapKey) for each line it shows now, at most maxLines. The part and its maxLines line
-- frames are made once per header box here, so the provider makes no frame of its own.
function NS.SetEllesmereLevelingPreviewLines(key,order,map,maxLines,lines)
    if type(lines)~='function' or not Num(maxLines) or maxLines<1 then return false end
    local part={n=0,y=0,w=0}
    function part.add(text,c,mapKey)
        if part.n>=#part.pool or type(text)~='string' then return end
        part.n=part.n+1
        local l,pair=part.pool[part.n],part.pairs[part.n]
        local tw,size=SampleLine(l.fs,text,c)
        l:SetSize(tw+8,size+6);l:ClearAllPoints();l:SetPoint('TOP',part.frame,'TOP',0,-part.y);l:Show()
        pair[2]=mapKey;part.frame.fhkHits[part.n]=pair
        part.y,part.w=part.y+size+6,math.max(part.w,tw+8)
    end
    return NS.SetEllesmereLevelingPreviewPart(key,order,map,function(box)
        if part.box~=box then
            local f=CreateFrame('Frame',nil,box)
            part.box,part.frame,part.pool,part.pairs=box,f,{},{}
            f.fhkHits={}
            for i=1,math.floor(maxLines) do
                local l=CreateFrame('Frame',nil,f)
                l.fs=l:CreateFontString(nil,'OVERLAY');l.fs:SetPoint('CENTER',l,'CENTER',0,0)
                part.pool[i],part.pairs[i]=l,{l,nil}
            end
        end
        local f=part.frame
        part.n,part.y,part.w=0,0,0
        lines(part.add)
        for i=part.n+1,#part.pool do part.pool[i]:Hide();f.fhkHits[i]=nil end
        if part.n==0 then f:Hide();return f,0,0 end
        f:SetSize(part.w,part.y);f:Show()
        return f,part.w,part.y
    end)
end
local hv -- the header's frames: one box, moved onto the newest header
local function HeaderFrames(header)
    if hv then
        if hv.box:GetParent()~=header then hv.box:SetParent(header) end
        hv.header=header
        return hv
    end
    local box=CreateFrame('Frame',nil,header)
    local base=CreateFrame('Frame',nil,box)
    local fs=base:CreateFontString(nil,'OVERLAY')
    fs:SetPoint('CENTER',base,'CENTER',0,0)
    local ov=CreateFrame('Frame',nil,base);ov:SetAllPoints(base)
    local lvl=Read(base.GetFrameLevel,base)
    if Num(lvl) and ov.SetFrameLevel then ov:SetFrameLevel(lvl+10) end
    ov.bg=ov:CreateTexture(nil,'OVERLAY');ov.bg:SetAllPoints(ov)
    if ov.bg.SetColorTexture then ov.bg:SetColorTexture(0,0,0,.6) end -- Ellesmere's disabled overlay look
    ov.text=ov:CreateFontString(nil,'OVERLAY');Font(ov.text,11);ov.text:SetPoint('CENTER',ov,'CENTER',0,0)
    local label=type(EUI.L)=='function' and EUI.L('Disabled') or nil
    ov.text:SetText(type(label)=='string' and label or 'Disabled')
    hv={header=header,box=box,base=base,fs=fs,overlay=ov,height=0}
    return hv
end
L.HeaderFrames=function() return hv end -- the mocked tests
L.HeaderPartFrame=function(key) for _,p in ipairs(headerParts) do if p.key==key then return p.frame end end end
local function PaintHeader()
    local v=hv
    for _,p in ipairs(headerParts) do for k,t in pairs(p.map) do HEADER_MAP[k]=t end end
    local owner=NS.PreviewOwner and NS.PreviewOwner('leveling','header',HEADER_MAP)
    if owner then NS.PreviewPaintBegin(owner,v.header) end
    local tw,size=SampleLine(v.fs,SAMPLE_WARNING,C.caution or {1,.82,0})
    local bw,bh=tw+16,size+10
    v.base:SetSize(bw,bh);v.base:ClearAllPoints();v.base:SetPoint('TOP',v.box,'TOP',0,0)
    if NS.EllesmereLevelingSettings().lootLeft==true then v.overlay:Hide() else v.overlay:Show() end
    if owner then NS.PreviewHit(owner,v.base,'lootLeft') end
    local y,maxW=bh,bw
    for _,p in ipairs(headerParts) do
        local ok,f,w,h=pcall(p.paint,v.box)
        if ok and type(f)=='table' and type(f.IsShown)=='function' then
            p.frame=f
            if f:IsShown() and Num(w) and Num(h) and w>0 and h>0 then
                f:ClearAllPoints();f:SetPoint('TOP',v.box,'TOP',0,-(y+PART_GAP))
                y,maxW=y+PART_GAP+h,math.max(maxW,w)
            end
            if owner and type(f.fhkHits)=='table' then for _,hit in ipairs(f.fhkHits) do NS.PreviewHit(owner,hit[1],hit[2]) end end
        end
    end
    if owner then NS.PreviewPaintEnd(owner) end
    -- N3: shrink to fit the header width less the content padding; top-anchored 12 px down (G-NEW-7 5.5).
    local width=Num(v.width) and v.width>100 and v.width or 600
    local real=Read(UIParent and UIParent.GetEffectiveScale,UIParent)
    local here=Read(v.header.GetEffectiveScale,v.header)
    local scale=(Num(real) and real>0 and Num(here) and here>0) and real/here or 1
    scale=math.min(scale,(width-60)/math.max(1,maxW))
    v.box:SetSize(maxW,y)
    if v.box.SetScale then v.box:SetScale(scale) end
    v.box:ClearAllPoints();v.box:SetPoint('TOP',v.header,'TOP',0,-HEADER_TOP/scale)
    return math.floor(y*scale+2*HEADER_TOP+.5)
end
-- The page refresh (every setter, swatch and cog), the eyes and a restored cached header repaint in place.
-- While the page is not shown (the box hidden or stashed by Ellesmere) the parts repaint but the header
-- height is left alone; the next refresh on the page sets it.
function NS.RepaintEllesmereLevelingPreview()
    local v=hv
    if not v then return end
    local h=PaintHeader()
    if Read(v.box.IsVisible,v.box)~=false and h~=v.height then
        v.height=h
        if NS.SetEllesmereHeaderHeight then NS.SetEllesmereHeaderHeight(h) end
    end
end
function NS.BuildEllesmereLevelingPreview(header,width)
    if type(header)~='table' or not header.CreateFontString then return 0 end
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then return 0 end
    local v=HeaderFrames(header)
    v.width=width
    v.box:Show() -- the header's rebuild hides the frames an earlier build added
    v.height=PaintHeader()
    if type(EUI.RegisterWidgetRefresh)=='function' then pcall(EUI.RegisterWidgetRefresh,NS.RepaintEllesmereLevelingPreview) end
    return v.height
end

local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereLeveling() end)
