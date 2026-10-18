-- Forever Gear Companion: finite scoring with explicit effect assumptions.
-- Adapted from AutoGear; CC BY-NC-SA 4.0. See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S,E=ns.Safe,{}
ns.Engine=E
local epsilon=0.000001
local RANGED={INVTYPE_RANGED=true,INVTYPE_THROWN=true,INVTYPE_RANGEDRIGHT=true}
local MELEE={INVTYPE_WEAPON=true,INVTYPE_WEAPONMAINHAND=true,INVTYPE_WEAPONOFFHAND=true,INVTYPE_2HWEAPON=true}
E.RANGED,E.MELEE=RANGED,MELEE
local scores=setmetatable({},{__mode='k'})
local providerSnapshot,providerTime,providerMethod,version,passDepth=nil,-1,nil,-1,0
local equippedCache,equippedVersion,equippedItems
-- Bumped whenever cached scores or the worn set may be stale (0.6.0, E25): the tooltip memo checks it.
local generation=0
function E.Generation() return generation end
-- One bag pass shares one memo (0.6.0, E23): the bag snapshot, the worn setup's score and each item's
-- verdict, so the markers, Upgrade Found, auto-equip and the Hunter model's ammo read never repeat a
-- scan or a comparison. It lives only while the outermost pass is open, so nothing outside it goes stale.
local passMemo
function E.PassMemo() return passMemo end
-- Scores changed inside a pass (the Hunter model moved): drop the comparisons, keep the bag snapshot.
local function DropComparisons() if passMemo then passMemo.base,passMemo.verdict=setmetatable({},{__mode='k'}),setmetatable({},{__mode='k'}) end end
local function Provider(force)
    local api=rawget(_G,'ForeverGearAPI')
    local method=S.Table(api) and api.IsReady
    if not force and (passDepth>0 or S.Time()-providerTime<0.25 and providerMethod==method) then return providerSnapshot end
    providerTime,providerMethod=S.Time(),method
    local c=ns.Char();local class,spec=ns.Weights.ClassSpec()
    local custom=ns.Weights.Custom(class,spec,ns.Weights.Phase())
    local imported=ns.Account().imported and ns.Account().imported[class .. ':' .. spec]
    local hunterModel=ns.HunterModel and ns.HunterModel.Active()
    -- SC6G-4: Automatic picks ForeverGear only while every automatic action is off; with any on it keeps Stat Weights.
    local acting=c.autoEquip==true or c.autoRoll==true or c.autoQuest==true
    local chosen=c.source=='forevergear' or c.source=='auto' and not acting and not hunterModel and ns.Level()<=20 and not imported and not (custom and next(custom))
    local ready=chosen and ns.AddOnLoaded('ForeverGear') and S.Table(api) and api.apiVersion==1 and type(api.GetUpgradeState)=='function' and S.Yes(S.Read(method,api))
    local nextProvider=ready and api or nil
    if nextProvider~=providerSnapshot then scores=setmetatable({},{__mode='k'});equippedCache=nil;generation=generation+1 end
    providerSnapshot=nextProvider;return providerSnapshot
end
function E.ForeverGearAvailable()
    local api=rawget(_G,'ForeverGearAPI')
    return ns.AddOnLoaded('ForeverGear') and S.Table(api) and api.apiVersion==1 and type(api.GetUpgradeState)=='function' and S.Yes(S.Read(api.IsReady,api))
end
function E.UsesForeverGear() return Provider()~=nil end
local lastPending={}
-- The reason a ForeverGear score gives (SC6G-4): read by the why-not list and the tests.
local FOREVERGEAR_MARKS='ForeverGear scores only mark upgrades'
E.FOREVERGEAR_MARKS=FOREVERGEAR_MARKS
function E.BeginPass()
    if passDepth==0 then
        -- Weights built from a secret read are rebuilt once reads are public again (SC6G-3), before anything compares.
        if ns.Weights.Settle and ns.Weights.Settle() then E.Invalidate() end
        passMemo={base=setmetatable({},{__mode='k'}),verdict=setmetatable({},{__mode='k'})}
        Provider(true);ns.Items.BeginScope()
    end
    passDepth=passDepth+1
end
function E.EndPass() passDepth=math.max(0,passDepth-1);if passDepth==0 then passMemo=nil;lastPending=ns.Items.EndScope() end end
function E.PendingIDs()
    local ids,out=passDepth>0 and ns.Items.ScopeIDs() or lastPending,{}
    for id in pairs(ids) do if ns.Items.PendingIDs()[id] then out[id]=true end end
    return out
end
function E.HasPending() return next(E.PendingIDs())~=nil end
function E.InvalidateEquipped() equippedCache=nil;generation=generation+1;DropComparisons();if E.ResetBagRoles then E.ResetBagRoles() end;if ns.Enchants then ns.Enchants.Invalidate() end end
function E.Invalidate() scores=setmetatable({},{__mode='k'});version=-1;providerTime=-1;equippedCache=nil;generation=generation+1;DropComparisons();if E.ResetBagRoles then E.ResetBagRoles() end;if ns.Enchants then ns.Enchants.Invalidate() end end
function E.StatWeight(w,stat)
    if stat=='RangedAttackPower' then return w.RangedAttackPower or w.AttackPower or 0 end
    if stat:match('Damage$') and stat~='Damage' then return ns.Context.SchoolWeight(stat,w) or 0 end
    if stat=='HastePercent' then return w.HastePercent or 0 end
    return w[stat] or 0
end
function E.ProcRate(info,p,w)
    local c=ns.Char()
    local seconds=S.Number(c.fightLength) and math.max(1,math.min(600,c.fightLength)) or 15
    if p.kind=='use' then
        if not S.Number(p.cooldown) or p.cooldown<=0 then return 0,false,'Use cooldown unknown' end
        local uptime=S.Number(c.useUptime) and math.max(0,math.min(1,c.useUptime)) or 0.8
        return (1+math.floor((seconds-0.001)/p.cooldown))*uptime/seconds,true,'uses per fight'
    end
    local override=c.procRates[info.id]
    local reference=ns.ProcReference.items[info.id]
    local ppm=S.Table(override) and override.ppm or reference and reference.ppm or w.Procs or 1
    local chance=S.Table(override) and override.chance or p.chance
    local icd=S.Table(override) and override.icd or 0
    local share=1
    -- Melee Participation is the Hunter weave share; every other class swings its melee weapon all fight
    -- (0.5.8: it used to cut every class's melee procs to 17.5 %).
    if MELEE[info.equipLoc] then
        local _,class=S.Read(UnitClass,'player')
        share=class=='HUNTER' and (S.Number(c.meleeShare) and math.max(0,math.min(1,c.meleeShare)) or 0.175) or 1
    end
    local rate,known,note
    if p.kind=='struck' then
        local hits=S.Number(c.incomingHits) and math.max(0,c.incomingHits) or 0
        rate=hits*(S.Number(chance) and chance/100 or 0)
        known=hits==0 or S.Number(chance);note='incoming hits per second x chance'
    elseif S.Number(chance) and chance>=0 and chance<=100 then
        local speed=S.Number(info.speed) and info.speed or nil
        rate=speed and share/speed*chance/100 or 0;known=speed~=nil;note='chance per eligible auto attack; specials not modeled'
    else
        rate=(S.Number(ppm) and math.max(0,math.min(60,ppm)) or 1)/60*share
        -- A default or reference PPM is an estimate. It may drive automation unless the player turns
        -- estimates off (Model page); a player-entered PPM is always known. (Audit status N01.)
        known=S.Table(override) and S.Number(override.ppm) or c.allowEstimates==true
        note=reference and ('sim reference: ' .. reference.note) or 'default PPM estimate'
    end
    if S.Number(icd) and icd>0 then rate=rate/(1+rate*icd) end
    return rate,known,note
end
function E.ProcValue(info,p,w)
    local rate,known,note=E.ProcRate(info,p,w)
    if p.partial then known=false;note='Part of this effect is not modeled' end
    local c=ns.Char();local fight=S.Number(c.fightLength) and math.max(1,c.fightLength) or 15
    local duration=S.Number(p.duration) and math.max(0,p.duration) or 0
    if next(p.stats or {}) and duration==0 then known=false;note='Buff duration unknown' end
    local uptime=math.min(1,math.min(duration,fight)*rate)
    local damage=p.damage or 0
    if duration>fight and (p.tick or p.totalOverTime) then damage=damage*fight/duration end
    local direct=w.DirectDPS or w.RangedDPS or w.MeleeDPS or w.DPS or 0
    local value=damage*rate*direct+(p.heal or 0)*rate*5*(w.Hp5 or 0)+(p.mana or 0)*rate*5*(w.Mp5 or 0)
    for stat,amount in pairs(p.stats or (p.stat and {[p.stat]=p.amount} or {})) do value=value+amount*uptime*E.StatWeight(w,stat) end
    if not S.Number(value) then return 0,false,'Invalid effect value' end
    return value,known,note
end
-- Which hand a melee weapon is scored in: the off hand for slot 17 (or an off-hand-only item scored
-- without a slot, as tooltips do), else the main hand. Nil for everything else.
local function Hand(info,slot)
    if not MELEE[info.equipLoc] then return nil end
    if slot==17 or not slot and info.equipLoc=='INVTYPE_WEAPONOFFHAND' then return 'off' end
    if slot==nil or slot==16 then return 'main' end
    return nil
end
E.Hand=Hand
-- Normalized weapon speed (a "Normalized Weapon Damage" hit): daggers 1.7, two-handers 3.3, else 2.4.
local function NormalizedSpeed(info)
    if info.subclassID==15 then return 1.7 end
    if info.equipLoc=='INVTYPE_2HWEAPON' then return 3.3 end
    return 2.4
end
E.NormalizedSpeed=NormalizedSpeed
-- An ability's extra damage per second for this main-hand weapon, in weapon DPS units (0.5.7, G-6, G-8).
local function AbilityDPS(a,info)
    local dps=S.Number(info.stats.DPS) and info.stats.DPS or nil
    local speed=S.Number(info.speed) and info.speed>0 and info.speed or nil
    if not dps and S.Number(info.stats.Damage) and speed then dps=info.stats.Damage/speed end
    local hit=S.Number(info.stats.Damage) and info.stats.Damage or dps and speed and dps*speed or nil
    -- A normalized hit depends on the weapon's DPS only, not its own speed.
    if a.normalized then hit=dps and dps*NormalizedSpeed(info) or nil end
    local interval=S.Number(a.interval) and a.interval>0 and a.interval or 6
    if a.dagger then
        if info.subclassID~=15 or not hit then return 0 end
        return a.dagger*hit/interval
    end
    if a.percent then return hit and a.percent*hit/interval or 0 end
    if a.times then
        if not dps and hit and speed then dps=hit/speed end
        return dps and a.times*dps/interval or 0
    end
    return 0
end
-- Forever's weapon-type talents and weapon abilities (0.5.7, gaps list G-6 to G-8): what this weapon adds
-- on top of its own value (base, already in score units) in that hand.
function E.WeaponTalentValue(info,hand,w,base,rules)
    rules=rules or ns.Weights.WeaponRules()
    if not hand or not S.Table(rules) then return 0 end
    local sub=info.subclassID
    local extra=0
    base=S.Number(base) and math.max(0,base) or 0
    if S.Number(sub) then
        -- Crit from the weapon type lands on that hand's swings: the off hand counts half.
        if rules.crit[sub] then extra=extra+rules.crit[sub]*(S.Number(w.Crit) and w.Crit or 0)*(hand=='off' and 0.5 or 1) end
        if rules.extra[sub] then extra=extra+rules.extra[sub]*base end
        if rules.armor[sub] then extra=extra+rules.armor[sub]*base end
    end
    if info.equipLoc=='INVTYPE_2HWEAPON' and S.Number(rules.twoHand) and rules.twoHand>0 then extra=extra+rules.twoHand*base end
    if hand=='main' then
        local weight=S.Number(w.MeleeDPS) and w.MeleeDPS or S.Number(w.DPS) and w.DPS or S.Number(w.DirectDPS) and w.DirectDPS or 0
        for _,a in ipairs(rules.abilities or {}) do extra=extra+AbilityDPS(a,info)*weight end
    end
    return S.Number(extra) and extra or 0
end
function E.Score(info,slot)
    if not info then return 0,true end
    if info.missing then return nil,false,'Item data pending' end
    if version~=ns.Weights.version then scores=setmetatable({},{__mode='k'});version=ns.Weights.version end
    local provider=Provider()
    local record=scores[info]
    local cached=record and record[slot or 0]
    if cached then return cached.value,cached.known,cached.reason end
    local score,known,reason=0,true,nil
    if provider then
        local _,value=S.Read(provider.GetUpgradeState,provider,info.link)
        if not S.Number(value) then return nil,false,'ForeverGear score unavailable' end
        -- SC6G-4: what GetUpgradeState's number means (an item score or an upgrade margin) is recorded nowhere we can
        -- check, so a ForeverGear score marks and ranks but is never certain enough for an automatic action.
        score,known,reason=value,false,FOREVERGEAR_MARKS
    elseif ns.Char().source=='forevergear' then return nil,false,'ForeverGear is not ready'
    else
        local w=ns.Weights.Current() or {}
        local hand=Hand(info,slot)
        local rules=hand and ns.Weights.WeaponRules() or nil
        local weaponPart=0
        for stat,value in pairs(info.stats or {}) do
            if not S.Number(value) then return nil,false,'Invalid ' .. tostring(stat) end
            local weight
            -- The Hunter model prices weapon damage itself (speed, ammo, skill): skip the flat DPS weight.
            if stat=='DPS' and w.scale and (RANGED[info.equipLoc] or MELEE[info.equipLoc]) then weight=0
            elseif stat=='DPS' then weight=RANGED[info.equipLoc] and (w.RangedDPS or w.DPS) or MELEE[info.equipLoc] and (w.MeleeDPS or w.DPS) or w.DPS
            else weight=E.StatWeight(w,stat) end
            if weight~=nil and not S.Number(weight) then return nil,false,'Invalid weight' end
            -- A melee weapon's damage (DPS and average hit) is its own value; talents scale it below.
            if hand and (stat=='DPS' or stat=='Damage') then weaponPart=weaponPart+(weight or 0)*value
            else score=score+(weight or 0)*value end
        end
        if hand and not w.scale then
            -- Off-hand damage (0.5.7, G-7): 50 % in Classic, plus Forever's Dual Wield Specialization
            -- (Warrior +25 %, Rogue +25 % at 5/5). Both models (was 50 % in Ability Adjusted only).
            if hand=='off' then weaponPart=weaponPart*rules.offHand end
            score=score+weaponPart+E.WeaponTalentValue(info,hand,w,weaponPart,rules)
        elseif hand then score=score+weaponPart end
        for _,p in ipairs(info.procs or {}) do local v,k,n=E.ProcValue(info,p,w);score=score+v;if not k then known=false;reason=n end end
        for _,effect in ipairs(info.conditional or {}) do
            if ns.Char().targetType==effect.creature then score=score+effect.amount*E.StatWeight(w,effect.stat) end
        end
        for _,amount in pairs(info.skills or {}) do score=score+amount*(w.WeaponSkill or 0) end
        if w.scale and ns.HunterModel and (RANGED[info.equipLoc] or MELEE[info.equipLoc]) then
            local value,k,why=ns.HunterModel.WeaponValue(info,slot,w)
            value=S.Number(value) and value or 0
            -- Weapon-type talents on the model's own weapon value (0.5.7, G-6; none for Hunters today).
            score=score+value+(hand and E.WeaponTalentValue(info,hand,w,value,rules) or 0)
            if not k then known=false;reason=why or 'Weapon skill unread' end
        elseif slot then
            local value,k=ns.Context.WeaponValue(info,slot,w)
            if value==nil then return nil,false,'Ability weapon requirement' end
            score=score+value;known=known and k
        end
    end
    if #(info.unknown or {})>0 then known=false;reason=info.unknown[1] end
    if #(info.unparsed or {})>0 then known=false;reason='Unscored tooltip effect' end
    if not S.Number(score) then return nil,false,'Non-finite score' end
    if score==0 then score=epsilon end
    record=record or {};record[slot or 0]={value=score,known=known,reason=reason};scores[info]=record
    return score,known,reason
end
function E.AutomationSafe(info)
    local score,known=E.Score(info)
    local w=ns.Weights.Current() or {}
    -- Weights built from a secret stat read are guesses (SC6G-3): marks only until they are rebuilt.
    if ns.Weights.Guessed() then return false end
    return S.Number(score) and known and #(info.unparsed or {})==0 and not (info.skills and (w.WeaponSkill or 0)==0)
end
-- F4.RF-P1 (RF-GEAR-01): a worn item the client has not answered yet used to rebuild the whole set on every tooltip
-- refresh (22 inventory reads, 22 item reads and a score per slot, every 0.2 s while hovering). Outside a bag pass the
-- incomplete set is now kept too, for at most 1 s (Gear's own ns.Coalesce), and taken again sooner when the item or
-- weight caches move. A pass still rebuilds it, so the pass sees and asks for every pending item as before.
local equippedPartial=false
local function ExpirePartial() if equippedPartial then equippedCache,equippedPartial=nil,false end end
function E.Equipped(fresh)
    Provider()
    if not fresh and equippedCache and equippedVersion==ns.Weights.version and equippedItems==ns.Items.version and
        (not equippedPartial or passDepth==0) then return equippedCache end
    local out,complete={},true
    for _,slot in ipairs(E.EQUIP_SLOTS) do
        local link=S.Read(GetInventoryItemLink,'player',E.Inventory and E.Inventory(slot) or slot)
        local info=S.Text(link) and ns.Items.Read(link) or nil
        local score=info and E.Score(info,slot) or 0
        if link and (not info or info.missing or not S.Number(score)) then complete=false end
        out[slot]={info=info,score=score,link=S.Text(link) and link or nil}
        -- A temporary enchant (poison, imbue, stone, oil) on a weapon slot (0.5.8: read and identified by
        -- Enchants.lua; with Value Applied Weapon Enchants on, a priced one no longer blocks automation).
        if info and slot>=16 and slot<=18 and ns.Enchants then
            local rec=ns.Enchants.Applied(slot)
            if rec.has then out[slot].temporaryEnchant=true;out[slot].enchant=rec end
        end
    end
    if complete or passDepth==0 then
        equippedCache,equippedVersion,equippedItems,equippedPartial=out,ns.Weights.version,ns.Items.version,not complete
        if not complete and ns.Coalesce then ns.Coalesce('equippedPartial',ExpirePartial,1) end
    end
    return out
end
