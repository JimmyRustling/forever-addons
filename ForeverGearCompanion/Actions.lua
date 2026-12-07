-- Forever Gear Companion: bounded action transactions and item-data waiters.
-- CC BY-NC-SA 4.0. See LICENSE.md. No protected frame changes.
if EUI_CLIENT_BLOCKED then return end
local _, ns = ...
local S, A, H = ns.Safe, {}, ns.handlers
ns.Actions = A
local generation, queued, transaction = 0, false, nil
local waiters, failures, rolls = {}, {}, {}
local budgets={}
local questGeneration, questOpen, questShift = 0, false, false
local Quest -- the reward-window pass, defined below; A.Refresh runs it again for a window that is still open
local turnInReport
-- A pick due in combat (F6.AUTOPICK-COMBAT): GetQuestReward is protected, so it waits for PLAYER_REGEN_ENABLED. Set only while
-- one is pending: {token,index,link} of the window and choice it was due for.
local questRetry
local retryQueued, cursorRetries, castRetries = false, 0, 0
-- Slots the player changed by hand (review GC1): auto-equip leaves them until the next level.
local manual, ownedUntil = {}, 0
-- Items Gear itself took off (review GC4): live Hunter weights move with the worn item, so two near-equal
-- items could otherwise swap back and forth.
local removed = {}
-- The ammo slot refused a drop (F1.15): the reason is structural, so ammo auto-equip stops for the session.
local ammoRefused = false
-- Ammo that left the hand but that no slot read showed within 2 seconds (F1.15b): taken, and not dropped
-- again this session, so an unreadable slot never turns into a drop on every bag update.
local ammoUnread
-- Forever's character sheet fills its ammo slot by dropping the cursor item on it with PickupInventoryItem
-- (Camelot PaperDollFrame.lua, PaperDollItemSlotButton_OnClick on CharacterAmmoSlot). EquipCursorItem(0)
-- was refused in game (F1R-06). The slot references the bag stack; the stack stays put. Gear's key for
-- the slot is 0; the client's inventory ID comes from ns.Engine.Inventory(0) (the sheet's own, F1.15b).
local AMMO_SLOT = 0
local function Timer(delay, fn)
    if not S.Call('timer', C_Timer and C_Timer.After, delay, fn) then S.Note('scheduler','Timer unavailable') end
end
-- Casting, channelling (Hearthstone, Tame Beast, eating, a bandage, fishing) or in a Druid form
-- (review R4-8): an equip could interrupt it or fail. Gear waits; waiting is never a failure.
local function Casting()
    if S.Read(UnitCastingInfo,'player')~=nil or S.Read(UnitChannelInfo,'player')~=nil then return true end
    local _,class=S.Read(UnitClass,'player')
    if class=='DRUID' then local form=S.Read(GetShapeshiftForm);return S.Number(form) and form>0 or false end
    return false
end
A.Casting=Casting
-- Busy, and whether only a cast or form is in the way.
local function Busy()
    local cursor,targeting=S.Read(CursorHasItem),S.Read(SpellIsTargeting)
    -- Dead, or dragging a spell, macro or money (review GC10): a pickup would drop what the player holds.
    local dead,held=S.Read(UnitIsDeadOrGhost,'player'),S.Read(GetCursorInfo)
    if not S.OutsideCombat() or not S.Plain(cursor) or cursor~=false or not S.Plain(targeting) or targeting~=false or dead==true or held~=nil then return true,false end
    if Casting() then return true,true end
    return false,false
end
A.Busy=Busy
-- The failure record's key is the item, not where it sits (F6.BUG-BIND). The bag slot changed on every move or
-- sort, and Forever's links carry your level and spec (fields 9 and 10 of item:..., item:2825::::::::22:1485:...
-- in the dev kit's records), so a moved item or a level-up made a new key and a declined item came back.
-- Copies of one item share the record. Memoised, at most 256 links.
local identities,identityCount={},0
local function Identity(link)
    if not S.Text(link) then return tostring(link) end
    local id=identities[link]
    if id then return id end
    id=link
    local s,e=link:find('item:[^|]*')
    if s then
        local fields,n={},0
        for field in (link:sub(s+5,e) .. ':'):gmatch('([^:]*):') do n=n+1;fields[n]=(n==9 or n==10) and '' or field end
        id=link:sub(1,s+4) .. table.concat(fields,':') .. link:sub(e+1)
    end
    if identityCount>=256 then identities,identityCount={},0 end
    identities[link]=id;identityCount=identityCount+1
    return id
end
A.Identity=Identity
local function Key(job) return Identity(job.info.link) end
local function Source(job)
    local C=C_Container
    local info=S.Read(C and C.GetContainerItemInfo,job.bag,job.slot)
    return S.Table(info) and S.Text(info.hyperlink) and info.hyperlink==job.info.link and info.isLocked==false
end
local function CursorIs(link)
    local kind,id,hyperlink=S.Read(GetCursorInfo)
    if not (S.Text(kind) and kind=='item') then return false end
    if S.Text(hyperlink) then return hyperlink==link end
    -- An ID alone cannot prove ownership of an enchanted/random-suffix variant.
    return false
end
-- Blizzard's bind prompt is still on screen (F6.BUG-BIND): true or false from StaticPopup_Visible, Blizzard's secure
-- read of its shown dialogs (Blizzard_StaticPopup/StaticPopup.lua); nil without it (unknown).
local function PromptUp()
    if type(StaticPopup_Visible)~='function' then return nil end
    return S.Read(StaticPopup_Visible,'EQUIP_BIND')~=nil
end
-- Behind Blizzard's bind prompt is nothing in hand but Gear's item: the item, or an empty hand while the client
-- holds it as the pending equip.
local function HandFree(tx)
    local kind=S.Read(GetCursorInfo)
    return S.Plain(kind) and kind==nil or CursorIs(tx.link)
end
-- Withdraw Gear's own prompt (R4-9 unanswered, an accept that landed under it): Blizzard's OnHide runs
-- CancelPendingEquip, as its Cancel does. Only while it is up and only Gear's item is behind it.
local function HidePrompt(tx)
    local up=PromptUp()
    -- Without the dialog read, the client's own rule: the prompt stays only while the hand holds an item
    -- (Camelot EventImplementation.lua HandleCursorChanged).
    if up==nil then up=CursorIs(tx.link) end
    if up and HandFree(tx) and type(StaticPopup_Hide)=='function' then S.Call('hide bind prompt',StaticPopup_Hide,'EQUIP_BIND') end
end
-- Forever blocked EquipPendingItem for Gear this session (ADDON_ACTION_BLOCKED or _FORBIDDEN naming it, or an
-- accept it ignored): the bind prompt is left to the player and Auto-Confirm Bind Prompt shows why (the options page).
local bindBlocked,confirming=false,false
function A.BindBlocked() return bindBlocked end
local function Block()
    if bindBlocked then return end
    bindBlocked=true
    if ns.InvalidateOptions then S.Call('bind blocked page',ns.InvalidateOptions) end
    ns.Say('Forever does not let addons accept the bind prompt, so Auto-Confirm Bind Prompt is off this session: accept the prompt yourself.',true)
end
-- Ammo has no variants, so its item ID on the cursor is enough (F1.15b): the worn ammo's link may be unreadable.
local function HoldsAmmo(tx,id)
    local kind,held=S.Read(GetCursorInfo)
    return tx.target==AMMO_SLOT and S.Text(kind) and kind=='item' and S.Number(held) and S.Number(id) and held==id or false
end
local function ClearOwned(tx)
    if tx and (CursorIs(tx.link) or tx.oldLink and CursorIs(tx.oldLink) or HoldsAmmo(tx,tx.id) or HoldsAmmo(tx,tx.oldID)) then S.Call('clear owned cursor',ClearCursor) end
end
local function Failed(tx)
    if not tx then return end
    local size=0
    for key,record in pairs(failures) do
        -- Expired records are kept 10 minutes so a repeat failure still counts (review GC3).
        if record.untilTime+600<S.Time() then failures[key]=nil else size=size+1 end
    end
    if size>=128 then failures={} end
    local rec=failures[tx.key] or {tries=0,prompts=0}
    -- Failures back off (1, 3, 9, then 30 minutes; review R4-8), so a failed equip is tried again later and
    -- never dropped for the session. A bind prompt left unanswered twice is the player's no (review R4-9):
    -- that item waits for the session.
    rec.tries=rec.tries+1
    -- A cancelled prompt (SC6G-7) counts as the second unanswered one: the player's no.
    if tx.declined then rec.prompts=math.max(2,(rec.prompts or 0)+1) elseif tx.unanswered then rec.prompts=(rec.prompts or 0)+1 end
    if tx.target==AMMO_SLOT and tx.stage=='equip' then
        -- The ammo was in hand and the slot did not take it: no retry loop (F1.15). The tooltip still
        -- says which ammo is better.
        rec.untilTime=1e9;rec.ammo=true
        if not ammoRefused then ammoRefused=true;ns.Say('Auto-equip could not put ' .. tostring(tx.link) .. ' in your ammo slot, so it stops trying this session. Drag it onto the ammo slot on your character sheet.') end
    elseif (rec.prompts or 0)>=2 then
        rec.untilTime=1e9
        if not rec.told then rec.told=true;ns.Say('Auto-equip leaves ' .. tostring(tx.link) .. ' in your bags this session: its bind prompt was not accepted. Equip it by hand if you want it.') end
    else
        rec.untilTime=S.Time()+math.min(1800,60*3^(rec.tries-1))
        if rec.tries==2 and not rec.told then rec.told=true;ns.Say('Auto-equip could not equip ' .. tostring(tx.link) .. ' twice. It tries again in a few minutes; equip it by hand if you want it now.') end
    end
    failures[tx.key]=rec
    ClearOwned(tx);transaction=nil
end
-- taken: ammo that left the hand with no slot read to show it (F1.15b), confirmed by the empty hand.
function A.Acknowledge(slot,taken)
    local tx=transaction
    if not tx or slot and ns.Engine.FromInventory(slot)~=tx.target then return false end
    -- Ammo has no variants and its slot only references the stack: the item ID, through Gear's one ammo
    -- reader (ID, link, then icon and count), is enough there.
    if tx.target==AMMO_SLOT then
        local _,id=ns.Engine.WornAmmo()
        if not taken and id~=tx.id then return false end
    elseif S.Read(GetInventoryItemLink,'player',ns.Engine.Inventory(tx.target))~=tx.link then return false end
    failures[tx.key]=nil;ClearOwned(tx);transaction=nil
    -- Gear's accept landed under a prompt the client left up (no hand to empty): close it, as its OK button would.
    if tx.accepted then HidePrompt(tx) end
    -- The equip event (and a displaced off hand's) can land after this acknowledgement.
    ownedUntil=S.Time()+2
    if S.Text(tx.oldLink) then removed[tx.oldLink]=S.Time()+600 end
    ns.Engine.InvalidateEquipped()
    local shown=false
    if ns.Notify then local _,ok=S.Call('pop-up equipped',ns.Notify.Equipped,tx.link,tx.delta,tx.oldLink);shown=ok==true end
    ns.SayAction('Equipped ' .. tx.link .. '.',shown)
    -- Continue a checked hand-pair plan only after the first hand is acknowledged.
    if tx.follow then
        local follow=tx.follow
        follow.planned=true
        Timer(0.3,function() if tx.generation==generation and ns.Automating('autoEquip') then A.Equip(follow) end end)
    end
    return true
end
-- A slot change Gear did not make is the player's choice (review GC1): never swap it straight back.
function A.Changed(slot)
    if not S.Number(slot) or transaction or S.Time()<ownedUntil then return end
    local target=ns.Engine.FromInventory(slot)
    if target==AMMO_SLOT then return end
    if manual[target] then return end
    manual[target]=true
    if ns.Automating('autoEquip') then ns.Say('Auto-equip leaves that slot as you set it until your next level.') end
end
function A.ClearManual() manual={} end
-- The failure record of this item (0.5.7, "why not equipped"): {tries, prompts, untilTime}.
function A.FailureFor(link)
    if not S.Text(link) then return nil end
    return failures[Identity(link)]
end
function A.Manual(target) return manual[target]==true end
-- Room for what a two-hander displaces: the candidate's vacated slot covers one weapon, the other
-- needs general storage.
local function HandsRoom(job)
    if job.info.equipLoc~='INVTYPE_2HWEAPON' or not S.Text(S.Read(GetInventoryItemLink,'player',17)) then return true end
    local free=0
    for bag=0,NUM_BAG_SLOTS or 4 do
        local count,family=S.Read(C_Container and C_Container.GetContainerNumFreeSlots,bag)
        if S.Number(count) and count>0 and (bag==0 or S.Number(family) and family==0) then free=free+count end
    end
    return free>=1
end
-- A broken item (durability 0) gives no stats: never equipped for you (review R4-16, 0.5.5 gaps list).
-- Unreadable durability is not broken.
local function Broken(job)
    if not (S.Number(job.bag) and S.Number(job.slot)) then return false end
    local current,maximum=S.Read(C_Container and C_Container.GetContainerItemDurability,job.bag,job.slot)
    return S.Number(current) and S.Number(maximum) and maximum>0 and current<=0 or false
end
A.Broken=Broken
function A.Eligible(job)
    if Broken(job) then return false end
    if manual[job.target] or job.info.equipLoc=='INVTYPE_2HWEAPON' and manual[17] then return false end
    if job.target==AMMO_SLOT and ammoUnread==job.info.id then return false end
    local back=removed[job.info.link]
    -- Into an empty slot, or the ammo slot (not weight-scored), it may go straight back on.
    if back and not job.planned and job.target~=0 then
        if back<=S.Time() then removed[job.info.link]=nil
        elseif S.Text(S.Read(GetInventoryItemLink,'player',ns.Engine.Inventory(job.target))) then return false end
    end
    if not Source(job) then return false end
    if not HandsRoom(job) then return false end
    local rec=failures[Key(job)]
    return not rec or rec.untilTime<S.Time()
end
-- The Upgrade Found card's Equip button (review R4-10): the player's click, so no rarity or manual-slot
-- rules, but the same safety checks as auto-equip. Nil when it cannot go on now, with the reason.
function A.CanEquipNow(job)
    if not S.Table(job) or not S.Table(job.info) or not S.Number(job.bag) or not S.Number(job.slot) or not S.Number(job.target) then return nil,'That item has moved; open your bags to equip it.' end
    if job.follow then return nil,'This upgrade swaps both hands; equip them from your bags.' end
    if not S.OutsideCombat() then return nil,'Gear can equip this after combat.' end
    local busy=Busy()
    if busy then return nil,'Gear cannot equip while you cast, hold an item or are in a form. Try again in a moment.' end
    if not Source(job) then return nil,'That item has moved; open your bags to equip it.' end
    if not HandsRoom(job) then return nil,'Make room in your bags for the off hand first.' end
    if Broken(job) then return nil,'That item is broken; repair it first.' end
    if not ns.Engine.BagSafe(job,true) then return nil,'That bag slot holds a bag with items; swap it by hand.' end
    return true
end
function A.ManualEquip(job)
    local ok,why=A.CanEquipNow(job)
    if not ok then ns.Say(why,true);return false end
    if not S.Call('pop-up pickup',C_Container.PickupContainerItem,job.bag,job.slot) or not CursorIs(job.info.link) then
        if CursorIs(job.info.link) then S.Call('pop-up clear',ClearCursor) end
        return false
    end
    S.Call('pop-up equip',EquipCursorItem,ns.Engine.Inventory(job.target))
    -- A bind-on-equip item waits on its bind prompt, which the player answers. Anything else still on
    -- the cursor did not go on: put it back, never leave it for a stray click.
    if job.info.bound~='boe' and CursorIs(job.info.link) then
        S.Call('pop-up clear',ClearCursor);ns.Say('Could not equip ' .. tostring(job.info.link) .. '.',true);return false
    end
    return true
end
function A.Equip(job)
    if not ns.Automating('autoEquip') or Busy() or transaction or not ns.AutoEquipAllowed(job.info) or not A.Eligible(job) then return false end
    local oldLink,oldID
    if job.target==AMMO_SLOT then oldLink,oldID=ns.Engine.WornAmmo() else oldLink=S.Read(GetInventoryItemLink,'player',ns.Engine.Inventory(job.target)) end
    local tx={generation=generation,key=Key(job),link=job.info.link,id=job.info.id,target=job.target,oldLink=oldLink,oldID=oldID,follow=job.follow,
        binding=job.info.bound=='boe',stage='pickup',delta=job.delta,bag=job.bag,slot=job.slot}
    transaction=tx
    if not S.Call('pickup',C_Container and C_Container.PickupContainerItem,job.bag,job.slot) or not CursorIs(tx.link) then Failed(tx);ns.QueueEquip(0.3);return false end
    tx.stage='equip'
    if job.target==AMMO_SLOT then
        if not S.Call('ammo slot',PickupInventoryItem,ns.Engine.Inventory(AMMO_SLOT)) then Failed(tx);return false end
        -- Confirmed by the slot read on the equipment event, or judged at the timeout below (F1.15b): the
        -- client may keep the stack in hand until the server answers, so in hand right now is no refusal yet.
        if A.Acknowledge() then return true end
    else
        -- The bind prompt event is synchronous (PaperDollInfoDocumentation.lua): one raised inside this call is
        -- Gear's own (F6.BUG-BIND).
        tx.calling=true
        local called=S.Call('equip cursor',EquipCursorItem,ns.Engine.Inventory(job.target))
        tx.calling=false
        if not called then Failed(tx);return false end
        if A.Acknowledge() then return true end
    end
    -- Combat can close a pending bind prompt or prevent the player from accepting it.
    -- Neither is a refusal. The combat-end handler retires this transaction without
    -- charging a failure and runs a fresh equip pass.
    local function CombatDeferred()
        if transaction~=tx or not tx.awaitingBind then return false end
        if tx.combatInterrupted or S.Yes(S.Read(InCombatLockdown)) then
            tx.combatInterrupted=true;ns.Want('PLAYER_REGEN_ENABLED',true);return true
        end
        return false
    end
    local function Timeout()
        if transaction~=tx then return end
        if tx.target==AMMO_SLOT then
            if A.Acknowledge() then return end
            -- Out of hand after 2 seconds: the slot took it, even when no read shows it (F1.15b). Still in
            -- hand and not read in the slot: refused; Failed puts it back and stops the ammo retries.
            if not (CursorIs(tx.link) or HoldsAmmo(tx,tx.id)) then ammoUnread=tx.id;A.Acknowledge(nil,true);return end
        end
        Failed(tx);if ns.Automating('autoEquip') then ns.QueueEquip(0.3) end
    end
    -- The player pressed Cancel or Escape on the bind prompt (SC6G-7; Escape runs the same OnCancel,
    -- CancelPendingEquip): the prompt is gone and the item is not worn. That is a no, not a missed prompt, so the
    -- item waits for the session at once (Failed), wherever it went: still in hand, its bag slot or another
    -- (F6.BUG-BIND: the old check wanted an empty hand and the item unlocked in its own slot, else it read a
    -- missed prompt and the item came back after the back-off). settled: the 15 s check, by when an accept has
    -- landed; at 2 s the item must be in hand or in its own unlocked slot (an accept on its way leaves neither).
    local function Declined(settled)
        if transaction==tx and tx.awaitingBind and not tx.declined then
            local up=PromptUp()
            -- Without the dialog read: the SC6G-7 rule, an empty hand with the item back in its own slot.
            if up==nil then tx.declined=not CursorIs(tx.link) and Source(job)
            else tx.declined=not up and (settled or CursorIs(tx.link) or Source(job)) end
        end
        return tx.declined
    end
    Timer(2,function()
        if transaction~=tx or CombatDeferred() then return end
        if transaction==tx and tx.awaitingBind and Declined() then Timeout()
        elseif transaction==tx and tx.awaitingBind then Timer(13,function()
            if transaction~=tx or CombatDeferred() then return end
            -- Unanswered (review R4-9): withdraw the equip and its prompt, so the item never waits on the
            -- cursor for a stray click. One failure, not a decline. Gear accepted it and it is still up 13 s on:
            -- Forever ignored the accept, which is a block by another name (F6.BUG-BIND).
            if transaction==tx and not Declined(true) then
                tx.unanswered=true
                if tx.accepted then Block() end
                HidePrompt(tx)
                if type(CancelPendingEquip)=='function' then S.Call('cancel pending equip',CancelPendingEquip,tx.bindSlot or ns.Engine.Inventory(tx.target)) end
            end
            Timeout()
        end) else Timeout() end
    end)
    return true
end
local function WakeEvent()
    ns.Want('GET_ITEM_INFO_RECEIVED',next(waiters)~=nil)
end
local function ArmWaiters()
    if retryQueued or not next(waiters) then return end
    retryQueued=true
    Timer(1,function()
        retryQueued=false
        local calls={}
        for key,job in pairs(waiters) do
            waiters[key]=nil
            if job.generation==generation and S.Time()<=job.deadline and job.tries<3 then
                job.tries=job.tries+1;calls[#calls+1]={key,job}
            end
        end
        for _,pair in ipairs(calls) do
            local key,job=pair[1],pair[2]
            A.Wait(key,job.fn,job.tries,job.deadline)
            job.fn()
        end
        WakeEvent();ArmWaiters()
    end)
end
function A.Wait(key,fn,tries,deadline,requested)
    local ids={}
    for id in pairs(requested or ns.Engine.PendingIDs()) do if ns.Items.PendingIDs()[id] then ids[id]=true end end
    if not next(ids) then
        -- No item ID to wait on yet, e.g. a reward link not built (review GC7): retry on a timer, same budget.
        if requested or tries then waiters[key],budgets[key]=nil,nil;WakeEvent();return end
        local budget=budgets[key] or {tries=0,deadline=S.Time()+10};budgets[key]=budget
        budget.tries=budget.tries+1
        if budget.tries>3 or S.Time()>budget.deadline then waiters[key],budgets[key]=nil,nil;WakeEvent();return end
        local epoch=generation
        Timer(1,function() if epoch==generation and budgets[key]==budget then fn() end end)
        return
    end
    local size=0;for _ in pairs(waiters) do size=size+1 end
    if not waiters[key] and size>=64 then S.Note('waiters','Item waiter limit reached');return end
    local old=waiters[key]
    local budget=budgets[key] or {tries=0,deadline=S.Time()+10};budgets[key]=budget
    budget.tries=math.max(budget.tries,tries or old and old.tries or 0)
    if deadline then budget.deadline=math.min(budget.deadline,deadline) end
    if budget.tries>=3 or S.Time()>budget.deadline then waiters[key]=nil;S.Note('wait timeout:' .. key,'Item work left manual after retry budget');WakeEvent();return end
    waiters[key]={ids=ids,fn=fn,tries=budget.tries,deadline=budget.deadline,generation=generation}
    WakeEvent();ArmWaiters()
end
function A.Cancel()
    generation=generation+1;queued=false
    ClearOwned(transaction);transaction=nil;waiters={};rolls={};budgets={}
    -- The reward window stays open across a settings change (F6.BUG-AUTOPICK): only its jobs are dropped; A.Refresh
    -- runs the window again. Shift held as it opened still makes the choice yours.
    questGeneration=questGeneration+1;questRetry=nil;cursorRetries,castRetries=0,0
    WakeEvent()
end
function A.Refresh()
    local c=ns.Char()
    ns.Want('PLAYER_REGEN_DISABLED',ns.Automating('autoEquip'))
    if not ns.Automating('autoEquip') then queued=false;ClearOwned(transaction);transaction=nil end
    -- Turning Auto-Equip Better Ammo off and on again asks for one more ammo try.
    if (ammoRefused or ammoUnread) and not c.autoAmmo then
        ammoRefused,ammoUnread=false,nil
        for key,rec in pairs(failures) do if rec.ammo then failures[key]=nil end end
    end
    if not ns.Automating('autoQuest') then waiters.quest=nil end
    -- F6.BUG-AUTOPICK: a reward window already open when Auto-Pick is switched on (or a setting changes) is marked and
    -- picked now, not only at the next QUEST_COMPLETE. Without its events Gear no longer sees the window close.
    if questOpen and not (ns.Automating('autoQuest') or c.markQuest) then questOpen,questShift=false,false end
    if questOpen then questGeneration=questGeneration+1;Quest(questGeneration) end
    if not ns.Automating('autoRoll') then rolls={} end
    if not ns.ActiveFeatures() then A.Cancel() end
    WakeEvent()
end
function A.PendingCount() local n=0;for _ in pairs(waiters) do n=n+1 end;return n end
-- One auto-equip pass: the best eligible bag upgrade, else better ammo. Inside a bag pass it reads the
-- pass's bag snapshot and verdicts (0.6.0, E23).
local equipToken
local function EquipPass()
    queued=false;equipToken=nil
    if not ns.Automating('autoEquip') then return end
    if not S.OutsideCombat() then ns.Want('PLAYER_REGEN_ENABLED',true);return end
    local busy,casting=Busy()
    if busy then
        -- A cast or form waits up to two minutes, checked each second; a held cursor four seconds.
        if casting then castRetries=castRetries+1;if castRetries<=120 then ns.QueueEquip(1) end;return end
        cursorRetries=cursorRetries+1
        if cursorRetries<=8 then ns.QueueEquip(0.5) end
        return
    end
    cursorRetries,castRetries=0,0
    local jobs=ns.Engine.BagUpgrades(nil,true,A.Eligible)
    if ns.Engine.HasPending() then A.Wait('equip',function() ns.QueueEquip(0.3) end) else waiters.equip,budgets.equip=nil,nil;WakeEvent() end
    local acted=false
    for _,job in ipairs(jobs) do if A.Equip(job) then acted=true;break end end
    -- Gear first, then ammo for the ranged weapon now worn (none after the slot refused it, F1.15).
    if not acted and not ammoRefused then local ammo=ns.Engine.AmmoJob();if ammo then A.Equip(ammo) end end
end
function A.AmmoRefused() return ammoRefused end
function A.AmmoUnread() return ammoUnread end
function ns.QueueEquip(delay)
    if queued or transaction or not ns.Automating('autoEquip') then return end
    queued=true
    local epoch,token=generation,{}
    equipToken=token
    Timer(delay or 0.3,function()
        if epoch~=generation or equipToken~=token then return end
        EquipPass()
    end)
end
-- The bag pass runs auto-equip at once, in place of a queued run (one scan for both).
function ns.EquipNow()
    if transaction or not ns.Automating('autoEquip') then return end
    EquipPass()
end
H.PLAYER_REGEN_DISABLED=function()
    local tx=transaction
    if tx and tx.awaitingBind then
        tx.combatInterrupted=true
        ns.Want('PLAYER_REGEN_ENABLED',true)
    end
end
H.PLAYER_REGEN_ENABLED=function()
    ns.Want('PLAYER_REGEN_ENABLED',false)
    local tx=transaction
    if tx and tx.combatInterrupted and S.OutsideCombat() then
        if not A.Acknowledge() then
            -- Retire only Gear's own pending equip, outside combat. A new bag pass
            -- revalidates the upgrade and raises a fresh prompt if it still qualifies.
            transaction=nil
            if HandFree(tx) then
                HidePrompt(tx)
                if type(CancelPendingEquip)=='function' then
                    S.Call('cancel combat-interrupted equip',CancelPendingEquip,tx.bindSlot or ns.Engine.Inventory(tx.target))
                end
                ClearOwned(tx)
            end
        end
    end
    local retry=questRetry;questRetry=nil
    if retry and questOpen and retry.token==questGeneration then Quest(retry.token,retry) end
    -- Auto-equip, bag work and Upgrade Found scans held during combat (review GU5, GU6) run as one bag pass (E23, E27).
    if ns.QueueBagPass then ns.QueueBagPass({equip=true}) else ns.QueueEquip(0.3) end
    if ns.BagsAfterCombat then ns.BagsAfterCombat() end
    if ns.Notify and ns.Notify.AfterCombat then ns.Notify.AfterCombat() end
end
local function Blocked(_,fn)
    if bindBlocked or not confirming or not (S.Text(fn) and fn:find('EquipPendingItem',1,true)) then return end
    Block()
end
H.ADDON_ACTION_BLOCKED=Blocked
H.ADDON_ACTION_FORBIDDEN=Blocked
-- The accept, one frame after the prompt (2026-10-11 bug): EQUIP_BIND_CONFIRM is a synchronous event
-- (PaperDollInfoDocumentation.lua), sent from inside EquipCursorItem, and Forever's own prompt accepts
-- later, from its OK button (Blizzard_StaticPopup_Game/Mainline/GameDialogDefs.lua, EQUIP_BIND OnAccept:
-- EquipPendingItem(data.slot); Camelot loads the Mainline family). Gear now accepts at that point too, after
-- the client has finished raising the prompt, with every ownership check made again. The blocked events
-- are registered only around the call (both synchronous, RestrictedActionsDocumentation.lua).
local function ConfirmBind(tx,slot)
    -- The hand holds Gear's item or nothing (the client may hold it as the pending equip); anything else is yours.
    local held=S.Read(GetCursorInfo)
    if transaction~=tx or tx.generation~=generation or not tx.awaitingBind or tx.combatInterrupted or bindBlocked or not ns.Char().confirmEquipBinds or
        not ns.Automating('autoEquip') or not S.OutsideCombat() or not S.Plain(held) or held~=nil and not CursorIs(tx.link) then return end
    ns.Want('ADDON_ACTION_BLOCKED',true);ns.Want('ADDON_ACTION_FORBIDDEN',true)
    confirming=true;tx.accepted=true
    local ok=S.Call('owned bind confirm',EquipPendingItem,slot)
    confirming=false
    ns.Want('ADDON_ACTION_BLOCKED',false);ns.Want('ADDON_ACTION_FORBIDDEN',false)
    -- Blocked, or the call failed: the prompt stays up for the player, as with the setting off. A failure here
    -- used to end the transaction under the open prompt, so your Cancel was never seen (F6.BUG-BIND).
    if bindBlocked or not ok then tx.accepted=nil;return end
    A.Acknowledge(slot)
end
H.EQUIP_BIND_CONFIRM=function(slot,location)
    if not S.Number(slot) then return end
    local tx=transaction
    if not (tx and tx.generation==generation and tx.stage=='equip' and tx.binding and ns.Automating('autoEquip') and S.OutsideCombat()) then return end
    -- Never infer ownership from a time window. Gear's prompt (F6.BUG-BIND) is the one raised inside Gear's own
    -- EquipCursorItem call (a synchronous event), the one whose item location is the bag slot Gear picked up from,
    -- or the one for Gear's target slot with Gear's item in hand. In game the hand and slot reads alone did not match:
    -- with Auto-Confirm on, Gear neither accepted the prompt nor recorded a block (dev kit, 2026-10-16).
    local bag,bagSlot=S.Read(S.Table(location) and location.GetBagAndSlot,location)
    if not (tx.calling or S.Number(bag) and S.Number(bagSlot) and bag==tx.bag and bagSlot==tx.slot or
        ns.Engine.FromInventory(slot)==tx.target and CursorIs(tx.link)) then return end
    tx.awaitingBind=true;tx.bindSlot=slot
    if not ns.Char().confirmEquipBinds or bindBlocked then return end
    Timer(0,function() ConfirmBind(tx,slot) end)
end
H.GET_ITEM_INFO_RECEIVED=function(id,success)
    if not ns.Items.Arrived(id,success) then return end
    ns.Engine.InvalidateEquipped()
    local calls={}
    for key,job in pairs(waiters) do
        if job.ids[id] then
            waiters[key]=nil
            if budgets[key] then budgets[key].tries=budgets[key].tries+1 end
            calls[#calls+1]=job
        end
    end
    for _,job in ipairs(calls) do if job.generation==generation and S.Time()<=job.deadline then job.fn() end end
    WakeEvent()
end
-- Shift held as the reward window opens, or while Gear would pick (review G3): the choice is yours.
-- Rewards are still marked. The flag lasts for this window only.
local function ShiftDown() local v=S.Read(IsShiftKeyDown);return S.Plain(v) and v==true end
-- EllesmereUI's Quest Tracker hands in a quest with one reward (or none) itself when its Auto Turn-In is on
-- (suite review SQ-4). Since 0.6.0 (E1) Gear never picks a single reward, so it reads nothing of Ellesmere's here
-- (SC6G-8: the module-function read of its setting is gone; the Automation page links to the row instead).
Quest=function(token,expect)
    if not questOpen or token~=questGeneration then return end
    local index,how,_,upgrades,vendor=ns.Engine.QuestChoice()
    if ns.MarkQuestRewards then ns.MarkQuestRewards(upgrades or {},vendor) end
    if how=='pending' then A.Wait('quest',function() Quest(token) end);return end
    waiters.quest,budgets.quest=nil,nil;WakeEvent()
    -- Auto-Pick fills the gap Ellesmere leaves (0.6.0, E1): a choice between two or more rewards. A quest
    -- with one reward is only marked; Ellesmere's Quest Tracker Auto Turn In (or you) hands it in.
    local choices=S.Read(GetNumQuestChoices)
    if index and S.Number(choices) and choices>=2 and ns.Automating('autoQuest') and questOpen and token==questGeneration then
        local link=S.Read(GetQuestItemLink,'choice',index)
        -- A retry after combat acts only on the choice it was due for (same window, same reward).
        if expect and (expect.index~=index or S.Text(expect.link) and expect.link~=link) then return end
        if not S.OutsideCombat() then
            if questShift or ShiftDown() then questShift=true;return end
            questRetry={token=token,index=index,link=S.Text(link) and link or nil};ns.Want('PLAYER_REGEN_ENABLED',true);return
        end
        if questShift or ShiftDown() then questShift=true;return end
        local taken=S.Call('quest reward',GetQuestReward,index)
        -- One pick per window: a refresh before QUEST_FINISHED never asks again.
        if taken then questOpen=false end
        if taken and S.Text(link) then
            local function Report()
                local shown=false
                if ns.Notify then local _,ok=S.Call('pop-up quest',ns.Notify.QuestReward,link,how);shown=ok==true end
                ns.SayAction('Picked quest reward ' .. link .. (how=='vendor' and ' (best vendor value).' or '.'),shown)
            end
            -- Said only when the turn-in went through (review R4-17): full bags refuse the reward.
            if ns.turnInEvent then turnInReport={fn=Report,untilTime=S.Time()+10} else Report() end
        end
    end
end
A.QuestShift=function() return questShift end
H.QUEST_COMPLETE=function()
    questGeneration=questGeneration+1;questOpen=true
    questShift=ns.Automating('autoQuest') and ShiftDown() or false
    Quest(questGeneration)
end
-- Quest text before accepting (0.5.5 gaps list, Mark Rewards Before Accepting): marks only, never a pick.
H.QUEST_DETAIL=function()
    local c=ns.Char()
    if not (c.markQuest and c.markQuestDetail and ns.MarkQuestRewards) then return end
    local _,how,_,upgrades,vendor=ns.Engine.QuestChoice()
    ns.MarkQuestRewards(upgrades or {},vendor)
    if how=='pending' then A.Wait('questDetail',function() H.QUEST_DETAIL() end) end
end
H.QUEST_TURNED_IN=function()
    local report=turnInReport;turnInReport=nil
    if report and S.Time()<=report.untilTime then report.fn() end
end
H.QUEST_FINISHED=function() questRetry=nil;questGeneration=questGeneration+1;questOpen=false;questShift=false;waiters.quest,budgets.quest=nil,nil;WakeEvent();if ns.ClearQuestMarks then ns.ClearQuestMarks() end end
local function Roll(id,rec)
    if rolls[id]~=rec or S.Time()>rec.deadline then rolls[id]=nil;waiters['roll:' .. id]=nil;return end
    local choice,why,info,upgrade=ns.Engine.RollChoice(id)
    if ns.MarkRoll then
        ns.MarkRoll(id,info,upgrade)
        Timer(0.1,function() if rolls[id]==rec and ns.Char().markRoll then ns.MarkRoll(id,info,upgrade) end end)
    end
    if why=='pending' then A.Wait('roll:' .. id,function() Roll(id,rec) end);return end
    waiters['roll:' .. id],budgets['roll:' .. id]=nil,nil;WakeEvent()
    -- RollOnLoot is not protected (review GC5): rolls are answered in combat too.
    if choice and ns.Automating('autoRoll') then
        rec.choice=choice
        local link=S.Read(GetLootRollItemLink,id)
        if not S.Call('loot roll',RollOnLoot,id,choice) then rolls[id]=nil
        elseif S.Text(link) then
            local shown=false
            if ns.Notify then local _,ok=S.Call('pop-up roll',ns.Notify.Rolled,link,choice);shown=ok==true end
            ns.SayAction(('Rolled %s on %s (%s).'):format(choice==1 and 'Need' or 'Greed',link,tostring(why or '')),shown)
        end
    end
end
H.START_LOOT_ROLL=function(id,time)
    if not S.Number(id) then return end
    local n=0;for _ in pairs(rolls) do n=n+1 end;if n>=64 then return end
    local duration=S.Number(time) and math.min(300,time/1000) or 60
    local rec={deadline=S.Time()+math.max(1,duration)};rolls[id]=rec
    Roll(id,rec)
    Timer(math.max(1,duration),function() if rolls[id]==rec then H.CANCEL_LOOT_ROLL(id) end end)
end
H.CANCEL_LOOT_ROLL=function(id) if not S.Number(id) then return end;rolls[id]=nil;waiters['roll:' .. id],budgets['roll:' .. id]=nil,nil;WakeEvent();if ns.ClearRollMark then ns.ClearRollMark(id) end end
H.CONFIRM_LOOT_ROLL=function(id,choice)
    if not S.Number(id) or not S.Number(choice) then return end
    local rec=rolls[id]
    if ns.Char().confirmLootRolls and rec and rec.choice==choice and S.Time()<=rec.deadline and ns.Automating('autoRoll') then
        S.Call('owned roll confirm',ConfirmLootRoll,id,choice);H.CANCEL_LOOT_ROLL(id)
    end
end
