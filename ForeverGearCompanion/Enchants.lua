-- Forever Gear Companion: applied temporary weapon enchants in weapon comparisons (0.5.8). The enchant on a
-- hand is read live, identified (Data/Enchants.lua), and priced on the worn weapon and on every candidate
-- for that hand at each weapon's own speed: a player re-applies the same poison, imbue or stone to a new
-- weapon, so speed matters (a fast dagger procs Instant Poison more often than a slow one).
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _, ns = ...
local S = ns.Safe
local N = {}
ns.Enchants = N
local D = ns.EnchantData
local INDEX = {[16] = 0, [17] = 1, [18] = 2}
local ENUM_KEY = {[16] = 'MainHand', [17] = 'OffHand', [18] = 'Ranged'}
N.HAND_NAMES = {[16] = 'Main Hand', [17] = 'Off Hand', [18] = 'Ranged'}
local applied -- slot -> record, read once per equipment / enchant change
function N.Invalidate() applied = nil end
-- Value Applied Weapon Enchants (Model page, on by default: a scoring correction).
function N.On() return ns.Char().valueEnchants == true end

-- The client read: has (true / false), enchantID or nil. Nil when unreadable (a secret, an error, no API).
local function ReadAPI(slot)
    local C = C_Item
    if C and type(C.GetWeaponEnchantInfo) == 'function' then
        local slots = Enum and Enum.WeaponSlot
        local index = S.Table(slots) and S.Number(slots[ENUM_KEY[slot]]) and slots[ENUM_KEY[slot]] or INDEX[slot]
        local list = S.Read(C.GetWeaponEnchantInfo, index)
        if not S.Plain(list) then return nil end
        if not S.Table(list) then return false end
        for _, e in pairs(list) do
            if not S.Plain(e) then return nil end
            if type(e) == 'table' then
                if not S.Plain(e.hasEnchant) or not S.Plain(e.enchantType) then return nil end
                -- ItemEnchantType: 1 is permanent; the rest on a weapon slot is temporary or an imbue.
                if e.hasEnchant == true and S.Number(e.enchantType) and e.enchantType ~= 1 then
                    return true, S.Number(e.enchantID) and e.enchantID > 0 and e.enchantID or nil
                end
            end
        end
        return false
    end
    -- Classic global: hasMainHand, expiration, charges, mainHandID, hasOffHand, expiration, charges, offHandID.
    local fn = rawget(_G, 'GetWeaponEnchantInfo')
    if type(fn) == 'function' and slot ~= 18 then
        local a, _, _, b, c, _, _, d = S.Read(fn)
        local has, id = slot == 16 and a or c, slot == 16 and b or d
        if not S.Plain(has) or not S.Plain(id) then return nil end
        return has == true or has == 1, S.Number(id) and id > 0 and id or nil
    end
    -- No enchant API at all: nothing to read, as before 0.5.8 (no temporary enchant is seen).
    return false
end
-- The enchant named on the weapon's own tooltip, when the client gives no enchant ID.
local ROMAN = {I = 1, II = 2, III = 3, IV = 4, V = 5, VI = 6, VII = 7, VIII = 8}
local function FromLine(text)
    for _, rule in ipairs(D.LINES) do
        local a = text:match(rule.pattern)
        if a then
            if rule.flat then
                local amount = tonumber(a)
                if amount then return {family = text:match('^Sharpened') and 'Sharpening Stone' or 'Weightstone', kind = 'flat', damage = amount,
                    name = text:match('^(%a+ %(%+%d+ Damage%))') or 'Stone'} end
            elseif rule.imbue then return {family = rule.imbue .. ' Weapon', imbue = rule.imbue}
            else
                a = a:gsub('%s+$', '')
                local rank = ROMAN[a:match(' ([IVX]+)$') or 'I'] or 1
                for _, e in pairs(D) do if type(e) == 'table' and e.family == rule.family and e.rank == rank then return e end end
                return {family = rule.family, kind = 'unpriced'}
            end
        end
    end
end
local function ReadLine(slot)
    local info = C_TooltipInfo
    local data = info and S.Read(info.GetInventoryItem, 'player', slot)
    if not (S.Table(data) and S.Table(data.lines)) then return nil end
    for i, line in ipairs(data.lines) do
        if i > 1 and S.Table(line) and S.Text(line.leftText) then
            local found = FromLine(line.leftText)
            if found then return found end
        end
    end
end
-- An imbue's numbers from the highest rank you know: its live description first, the data table second.
local function Known(id) return ns.HunterModel and ns.HunterModel.Known and ns.HunterModel.Known(id) == true end
local function Imbue(family, index)
    local t = D.IMBUES[family]
    if not t then return nil end
    local rank
    for r = #t.spells, 1, -1 do if not rank and Known(t.spells[r]) then rank = r end end
    -- Not known (a totem, or a rank read before the spellbook): the enchant's own position in the family.
    rank = rank or math.max(1, math.min(#t.spells, index or 1))
    local e = {family = family .. ' Weapon', kind = t.kind, rank = rank, name = family .. ' Weapon (Rank ' .. rank .. ')'}
    local text = S.Read(C_Spell and C_Spell.GetSpellDescription, t.spells[rank])
    local lower = S.Text(text) and text:lower() or ''
    if t.kind == 'windfury' then
        local chance, attacks, ap = lower:match('(%d+)%% chance of granting you (%d+) extra attacks? with (%d+) extra melee attack power')
        e.chance, e.attacks, e.ap = tonumber(chance) or t.chance, tonumber(attacks) or t.attacks, tonumber(ap) or t.ap[rank]
    elseif t.kind == 'tongue' then
        local a, b = lower:match('causes (%d+) to (%d+) additional fire damage')
        e.min, e.max = tonumber(a) or t.min[rank], tonumber(b) or t.max[rank]
    elseif t.kind == 'ppm' then
        e.ppm, e.damage = t.ppm, tonumber(lower:match('causing (%d+) additional frost damage')) or t.damage[rank]
    elseif t.kind == 'stats' then
        e.stats = {AttackPower = tonumber(lower:match('attack power by (%d+)')) or t.ap[rank]}
        e.handAP = true
    end
    e.read = S.Text(text) and true or false
    return e
end
local function Resolve(id, slot)
    local e = id and D[id]
    if not e then e = ReadLine(slot) end
    if not e then return nil end
    if e.imbue then
        local index
        for i, other in ipairs(({Windfury = {283, 284, 525, 1669, 7569}, Flametongue = {5, 4, 3, 523, 1665, 1666, 7567},
            Frostbrand = {2, 12, 524, 1667, 1668, 7566}, Rockbiter = {29, 6, 1, 503, 1663, 683, 1664, 7568}})[e.imbue] or {}) do
            if other == id then index = i end
        end
        return Imbue(e.imbue, index)
    end
    if not e.name then
        local copy = {}
        for k, v in pairs(e) do copy[k] = v end
        copy.name = e.family .. (D.ROMAN[e.rank or 1] or '')
        e = copy
    end
    return e
end
-- What is on a hand: {has, ok, id, entry}. ok = false when the read failed (then nothing is priced).
function N.Applied(slot)
    applied = applied or {}
    local rec = applied[slot]
    if rec then return rec end
    local has, id = ReadAPI(slot)
    rec = {has = has == true, ok = has ~= nil, id = id}
    if rec.has then rec.entry = Resolve(id, ns.Engine.Inventory and ns.Engine.Inventory(slot) or slot) end
    applied[slot] = rec
    return rec
end
-- The enchant on that hand can be priced (identified, a known kind). False while the toggle is off.
function N.Priced(slot)
    if not N.On() then return false end
    local rec = N.Applied(slot)
    if not rec.ok then return false end
    if not rec.has then return true end
    return rec.entry ~= nil and rec.entry.kind ~= nil and rec.entry.kind ~= 'unpriced'
end
local function Speed(info)
    if S.Number(info.speed) and info.speed > 0 then return info.speed end
    local dps, hit = info.stats and info.stats.DPS, info.stats and info.stats.Damage
    if S.Number(dps) and dps > 0 and S.Number(hit) and hit > 0 then return hit / dps end
end
N.Speed = Speed
-- Share of swings a melee weapon really makes: a Hunter weaves (Melee Participation); everyone else swings.
local function Share()
    local _, class = S.Read(UnitClass, 'player')
    if class == 'HUNTER' then local c = ns.Char();return S.Number(c.meleeShare) and math.max(0, math.min(1, c.meleeShare)) or 0.175 end
    return 1
end
N.MeleeShare = Share
-- The value an enchant adds to this weapon in this hand (score units), known, and the breakdown.
function N.Value(e, info, slot, w)
    local detail = {name = e.name or e.family, kind = e.kind, chance = e.chance}
    if not e.kind or e.kind == 'unpriced' then return 0, false, detail end
    w = w or ns.Weights.Current() or {}
    local off = slot == 17
    local rules = ns.Weights.WeaponRules and ns.Weights.WeaponRules() or {offHand = 0.5}
    local offFactor = off and (S.Number(rules.offHand) and rules.offHand or 0.5) or 1
    local direct = w.DirectDPS or w.RangedDPS or w.MeleeDPS or w.DPS or 0
    local weaponWeight = w.MeleeDPS or w.DPS or 0
    local speed = Speed(info)
    detail.speed = speed
    local fight = S.Number(ns.Char().fightLength) and math.max(1, ns.Char().fightLength) or 15
    local value = 0
    local kind = e.kind
    if kind == 'stats' then
        for stat, amount in pairs(e.stats or {}) do value = value + amount * ns.Engine.StatWeight(w, stat) end
        -- Rockbiter's attack power counts on that weapon's swings only: half in the off hand.
        if e.handAP and off then value = value * 0.5 end
        detail.value = value
        return value, true, detail
    elseif kind == 'crit' then
        value = (e.crit or 0) * (S.Number(w.Crit) and w.Crit or 0) * (off and 0.5 or 1)
        detail.value = value
        return value, true, detail
    elseif kind == 'ppm' then
        detail.rate = (e.ppm or 0) / 60 * Share()
        detail.perProc = e.damage or 0
        value = detail.rate * detail.perProc * direct
        detail.value = value
        return value, true, detail
    end
    if not speed then return 0, false, detail end
    local share = Share()
    if kind == 'flat' then
        -- Extra weapon damage per hit: weapon DPS at this speed, with the off-hand share.
        local dps = (e.damage or 0) / speed
        value = (dps * weaponWeight + (e.damage or 0) * (S.Number(w.Damage) and w.Damage or 0)) * offFactor
        detail.perProc, detail.dps = e.damage, dps
    elseif kind == 'tongue' then
        -- Flametongue: max x speed / 4 per hit, within the rank's range (slower weapons hit harder).
        local hit = math.max(e.min or 0, math.min(e.max or 0, (e.max or 0) * speed / 4))
        detail.rate, detail.perProc = share / speed, hit
        value = detail.rate * hit * direct
    else
        local rate = share * (e.chance or 0) / 100 / speed
        detail.rate = rate
        if kind == 'hit' then
            detail.perProc = ((e.min or 0) + (e.max or 0)) / 2
            value = rate * detail.perProc * direct
        elseif kind == 'dot' then
            -- Each proc adds a stack, up to stacks at once: no more than stacks / duration procs count.
            local duration = e.duration or 12
            local total = (e.total or 0) * (duration > fight and fight / duration or 1)
            local counted = math.min(rate, (e.stacks or 1) / duration)
            detail.perProc = total
            value = counted * total * direct
        elseif kind == 'windfury' then
            -- Extra swings with this weapon and bonus attack power (your own attack power read live).
            local base, pos, neg = S.Read(UnitAttackPower, 'player')
            local ap = (S.Number(base) and base or 0) + (S.Number(pos) and pos or 0) + (S.Number(neg) and neg or 0)
            local dps = S.Number(info.stats.DPS) and info.stats.DPS or 0
            local hit = (dps + (math.max(0, ap) + (e.ap or 0)) / 14) * speed
            detail.perProc = hit * (e.attacks or 1)
            value = rate * detail.perProc * weaponWeight * offFactor
        elseif kind == 'utility' then
            value = 0 -- a slow, a healing cut or a casting delay: nothing your damage gains
        else return 0, false, detail end
    end
    if not S.Number(value) then return 0, false, detail end
    detail.value = value
    return value, true, detail
end
-- The applied enchant of that hand, re-applied to this weapon: value, known, detail. 0 and known when
-- the hand has no enchant. Off: 0 (the old rule then keeps the comparison manual).
function N.SlotValue(slot, info, w)
    if not N.On() or (slot ~= 16 and slot ~= 17) or not info or not ns.Engine.MELEE[info.equipLoc] then return 0, true end
    local rec = N.Applied(slot)
    if not rec.ok then return 0, false end
    if not rec.has then return 0, true end
    if not rec.entry then return 0, false, {name = 'an unidentified enchant'} end
    return N.Value(rec.entry, info, slot, w)
end
-- One line per hand for /fhkgear status.
function N.Status()
    local out = {}
    for _, slot in ipairs({16, 17}) do
        local rec = N.Applied(slot)
        if rec.has then
            local e = rec.entry
            out[#out + 1] = ('%s %s%s'):format(N.HAND_NAMES[slot], e and (e.name or e.family) or 'unidentified enchant' .. (rec.id and (' ' .. rec.id) or ''),
                N.Priced(slot) and '' or ' (not priced)')
        end
    end
    return out
end
