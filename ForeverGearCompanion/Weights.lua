-- Forever Gear Companion: which stat weights score an item, and Pawn-format import/export.
-- Order: the player's own weights for class/spec/phase (merged over the defaults), then weights
-- imported from AutoGear, then the built-in defaults (Data/Weights.lua) with the Forever fixes below.
-- ForeverGear's scores (levels 1-20, when installed) are a separate source the engine asks directly.
-- Adapted from AutoGear (CC BY-NC-SA 4.0); this file is CC BY-NC-SA 4.0. See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _, ns = ...
local W = {}
ns.Weights = W
local S = ns.Safe
W.version = 1 -- bumped whenever the effective weights may change; item scores are cached per version

-- Stats shown on the Stat Weights page, in this order.
W.STATS = {'Agility', 'Strength', 'Stamina', 'Intellect', 'Spirit', 'AttackPower', 'RangedAttackPower',
    'Crit', 'Hit', 'Haste', 'Armor', 'RangedDPS', 'MeleeDPS', 'SpellPower', 'Healing', 'SpellCrit',
    'SpellHit', 'Mp5', 'SpellDamage', 'ArcaneDamage', 'FireDamage', 'FrostDamage', 'NatureDamage',
    'ShadowDamage', 'HolyDamage', 'Hp5', 'Defense', 'Dodge', 'Parry', 'Block', 'BlockValue',
    'HastePercent', 'Resistance', 'Procs', 'Damage', 'WeaponSkill', 'DPS'}
W.LABELS = {AttackPower = 'Attack Power', RangedAttackPower = 'Ranged Attack Power', Crit = 'Crit (per 1%)',
    Hit = 'Hit (per 1%)', RangedDPS = 'Ranged Weapon DPS', MeleeDPS = 'Melee Weapon DPS', SpellPower = 'Spell Power',
    SpellCrit = 'Spell Crit (per 1%)', SpellHit = 'Spell Hit (per 1%)', Mp5 = 'Mana per 5 Sec',
    SpellDamage = 'Spell Damage (no healing)', ArcaneDamage = 'Arcane Spell Damage', FireDamage = 'Fire Spell Damage',
    FrostDamage = 'Frost Spell Damage', NatureDamage = 'Nature Spell Damage', ShadowDamage = 'Shadow Spell Damage',
    HolyDamage = 'Holy Spell Damage', Hp5 = 'Health per 5 Sec', HastePercent = 'Attack Speed (per 1%)',
    Resistance = 'Resistance (any school)', Procs = 'Default Procs per Minute', Block = 'Block (per 1%)', BlockValue = 'Shield Block Value',
    Damage = 'Average Weapon Damage', WeaponSkill = 'Weapon Skill (per point)', DPS = 'Weapon DPS (fallback)'}

-- Client item-stat keys (C_Item.GetItemStats) to our stat names.
W.ITEM_MOD = {
    ITEM_MOD_STRENGTH_SHORT = 'Strength', ITEM_MOD_AGILITY_SHORT = 'Agility', ITEM_MOD_STAMINA_SHORT = 'Stamina',
    ITEM_MOD_INTELLECT_SHORT = 'Intellect', ITEM_MOD_SPIRIT_SHORT = 'Spirit', RESISTANCE0_NAME = 'Armor',
    ITEM_MOD_ATTACK_POWER_SHORT = 'AttackPower', ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 'RangedAttackPower',
    ITEM_MOD_CRIT_RATING_SHORT = 'Crit', ITEM_MOD_CRIT_MELEE_RATING_SHORT = 'Crit', ITEM_MOD_CRIT_RANGED_RATING_SHORT = 'Crit',
    ITEM_MOD_HIT_RATING_SHORT = 'Hit', ITEM_MOD_HIT_MELEE_RATING_SHORT = 'Hit', ITEM_MOD_HIT_RANGED_RATING_SHORT = 'Hit',
    ITEM_MOD_HASTE_RATING_SHORT = 'Haste', ITEM_MOD_DODGE_RATING_SHORT = 'Dodge', ITEM_MOD_PARRY_RATING_SHORT = 'Parry',
    ITEM_MOD_BLOCK_RATING_SHORT = 'Block', ITEM_MOD_BLOCK_VALUE_SHORT = 'BlockValue', ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 'Defense',
    ITEM_MOD_SPELL_POWER_SHORT = 'SpellPower', ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 'SpellDamage',
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = 'Healing', ITEM_MOD_SPELL_CRIT_RATING_SHORT = 'SpellCrit',
    ITEM_MOD_SPELL_HIT_RATING_SHORT = 'SpellHit', ITEM_MOD_MANA_REGENERATION_SHORT = 'Mp5', ITEM_MOD_POWER_REGEN0_SHORT = 'Mp5',
    ITEM_MOD_SPELL_PENETRATION_SHORT = 'SpellPenetration', ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = 'ArmorPenetration',
    ITEM_MOD_EXPERTISE_RATING_SHORT = 'Expertise', ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 'DPS',
    RESISTANCE1_NAME = 'Resistance', RESISTANCE2_NAME = 'Resistance', RESISTANCE3_NAME = 'Resistance',
    RESISTANCE4_NAME = 'Resistance', RESISTANCE5_NAME = 'Resistance', RESISTANCE6_NAME = 'Resistance',
}

-- Forever fixes (Forever Gear Companion's own judgement, editable on the Stat Weights page):
-- * Explicit "chance to hit by 1%" lines are percentages. Structured rating units still need E3.
--   AutoGear's table values them per rating point, which makes 1% crit worth about 2 Agility.
--   These per-1% values follow common levelling guidance (1% crit or hit is worth roughly
--   18-22 points of a physical class's main stat; about 10-12 spell power for casters).
-- * Hunters: ranged weapon DPS values weapon-based shots; melee weapon DPS is a heuristic for weaving
--   (Survival melee builds value it more). AutoGear values both at DPS = 2.
-- * Healers value +healing items like spell power.
local ROLE = {
    DRUID = {None = 'caster', Balance = 'caster', Feral = 'physical', ['Feral Combat'] = 'physical', Guardian = 'tank', Restoration = 'healer'},
    HUNTER = {None = 'physical', ['Beast Mastery'] = 'physical', Marksmanship = 'physical', Survival = 'physical'},
    MAGE = {None = 'caster', Arcane = 'caster', Fire = 'caster', Frost = 'caster'},
    PALADIN = {None = 'physical', Holy = 'healer', Protection = 'tank', Retribution = 'physical'},
    PRIEST = {None = 'healer', Discipline = 'healer', Holy = 'healer', Shadow = 'caster'},
    ROGUE = {None = 'physical', Assassination = 'physical', Outlaw = 'physical', Combat = 'physical', Subtlety = 'physical'},
    SHAMAN = {None = 'physical', Elemental = 'caster', Enhancement = 'physical', Restoration = 'healer'},
    WARLOCK = {None = 'caster', Affliction = 'caster', Demonology = 'caster', Destruction = 'caster'},
    WARRIOR = {None = 'physical', Arms = 'physical', Fury = 'physical', Protection = 'tank'},
}
-- One-school spell damage ("+6 Arcane damage") is worth spell power times how much of the spec's
-- damage is that school. Hunters: only Arcane Shot is spell damage, so a small value.
local SCHOOLS = {
    MAGE = {None = {Arcane = 0.5, Fire = 0.8, Frost = 0.8}, Arcane = {Arcane = 1, Fire = 0.3, Frost = 0.5},
        Fire = {Fire = 1, Arcane = 0.2, Frost = 0.2}, Frost = {Frost = 1, Arcane = 0.2, Fire = 0.2}},
    WARLOCK = {None = {Shadow = 1, Fire = 0.5}, Affliction = {Shadow = 1, Fire = 0.2}, Demonology = {Shadow = 0.9, Fire = 0.4},
        Destruction = {Fire = 0.8, Shadow = 0.8}},
    PRIEST = {None = {Holy = 0.3, Shadow = 0.3}, Shadow = {Shadow = 1}, Holy = {Holy = 0.3}, Discipline = {Holy = 0.3}},
    DRUID = {None = {Nature = 0.4, Arcane = 0.3}, Balance = {Arcane = 0.9, Nature = 0.9}},
    SHAMAN = {None = {Nature = 0.4, Fire = 0.3, Frost = 0.2}, Elemental = {Nature = 1, Fire = 0.5, Frost = 0.3}},
    PALADIN = {None = {Holy = 0.4}, Holy = {Holy = 0.3}, Retribution = {Holy = 0.4}, Protection = {Holy = 0.5}},
    HUNTER = {None = {Arcane = 0.1}, ['Beast Mastery'] = {Arcane = 0.1}, Marksmanship = {Arcane = 0.15}, Survival = {Arcane = 0.1}},
}
W.SCHOOLS = SCHOOLS
local PERCENT = {
    physical = {Crit = 20, Hit = 18},
    tank = {Crit = 6, Hit = 10, Defense = 1.5, Dodge = 14, Parry = 12, Block = 8},
    caster = {SpellCrit = 11, SpellHit = 10, Crit = 0, Hit = 0},
    healer = {SpellCrit = 7, SpellHit = 0, Crit = 0, Hit = 0},
}
W.ROLE = ROLE
-- Wand users (Classic rules, levels 1-60): Priests, Mages and Warlocks shoot a wand between spells. What 1 wand DPS
-- is worth, in this table's spell power units (F6.R360-GEAR-1; Gear's own model, not AutoGear's 0.01):
-- * a direct-damage spell gets cast time / 3.5 s of each spell power point (the Classic coefficient rule; Frostbolt's
--   top rank, 0.814 in Context.lua, is 3.0 / 3.5 less 5 % for its slow), so 1 spell power is about 1 / 3.5 damage per second
--   while casting; a wand adds its DPS for each second spent shooting;
-- * levelling assumption, in the spirit of the fight length and Melee Participation: 40 % of a fight on the wand
--   (finishing mobs to save mana), 60 % casting.
-- 1 wand DPS = 0.4 / (0.6 / 3.5) = 2.33 spell power. Wand Specialization talents are not priced.
local WAND_CLASSES = {MAGE = true, PRIEST = true, WARLOCK = true}
W.WAND_SHARE = 0.4
W.WAND_SPELL_POWER = W.WAND_SHARE / ((1 - W.WAND_SHARE) / 3.5)

local function Copy(t) local c = {}; for k, v in pairs(t or {}) do c[k] = v end; return c end

-- Built-in defaults for class/spec with the Forever fixes applied.
function W.Defaults(class, spec)
    local byClass = ns.DefaultWeights and ns.DefaultWeights[class]
    if not byClass then return nil end
    local base = byClass[spec] or byClass.None
    if not base then return nil end
    local w = Copy(base)
    local role = ROLE[class] and (ROLE[class][spec] or ROLE[class].None) or 'physical'
    local main = math.max(w.Agility or 0, w.Strength or 0, w.SpellPower or 0, w.Intellect or 0, 0.5)
    for stat, perPercent in pairs(PERCENT[role] or {}) do
        -- Per-1% values are in "main stat" units (spell power for spell stats); scale to this table.
        local unit = stat:find('^Spell') and math.max(w.SpellPower or 1, 0.5) or main
        w[stat] = perPercent * unit
    end
    if role == 'healer' then w.Healing = w.SpellPower or 1 end
    -- Spell damage without healing: full spell power for damage dealers, little for healers.
    local sp = w.SpellPower or 0
    w.SpellDamage = role == 'healer' and sp * 0.15 or sp
    local schools = SCHOOLS[class] and (SCHOOLS[class][spec] or SCHOOLS[class].None) or {}
    for _, school in ipairs({'Arcane', 'Fire', 'Frost', 'Nature', 'Shadow', 'Holy'}) do
        local share = schools[school] or 0
        -- Hunters have almost no spell power weight; value their Arcane share against Agility instead.
        w[school .. 'Damage'] = class == 'HUNTER' and share * (w.Agility or 1) or share * w.SpellDamage
    end
    w.Hp5 = (w.Stamina or 0.1) * 2
    -- Attack speed procs (e.g. "+20% attack speed for 15 sec"): 1% haste is a little less than 1% crit.
    w.HastePercent = (role == 'physical' or role == 'tank') and (w.Crit or 0) * 0.9 or 0
    w.Resistance = 0.03 * main -- levelling: a little survival, never worth a real stat
    w.Procs = 1
    if role == 'tank' then w.BlockValue = 0.15 * main end
    -- Feral forms do not use the weapon's damage (Classic rules; Forever's Cat Form is 12 attack power plus
    -- Agility, Predatory Strikes 150 % of level, ForeverDB 768 / 16972): a feral's weapon is a stat stick.
    if class == 'DRUID' and (spec == 'Feral' or spec == 'Feral Combat' or spec == 'Guardian') then w.DPS = 0.01 end
    if class == 'HUNTER' then
        w.RangedDPS = w.DPS or 2
        w.MeleeDPS = spec == 'Survival' and 1 or 0.35
        w.DPS = nil
    end
    -- Wands (F6.R360-GEAR-1): the caster tables value weapon DPS at 0.01, right for a staff a caster never swings,
    -- but that also priced the wand, so a weaker wand with a point of Intellect beat a much stronger one.
    if WAND_CLASSES[class] then
        w.RangedDPS = W.WAND_SPELL_POWER * (w.SpellPower or 1)
        -- Proc and applied-enchant damage read DirectDPS first: they keep the table's DPS, as before.
        w.DirectDPS = w.DPS
    end
    return w
end

-- Spec: the player's choice, else the client's specialization name when it matches a known
-- spec, else "None". Forever has no classic talent API (probe 2026-10-04).
function W.Specs(class)
    local list = {}
    for spec in pairs(ns.DefaultWeights and ns.DefaultWeights[class] or {}) do list[#list + 1] = spec end
    table.sort(list, function(a, b) if a == 'None' then return true elseif b == 'None' then return false end return a < b end)
    return list
end
function W.DetectedSpec(class)
    local api = C_SpecializationInfo
    local index = S.Read(api and api.GetSpecialization)
    if S.Number(index) and index > 0 then
        local a,b = S.Read(api and api.GetSpecializationInfo, index)
        local name = S.Text(b) and b or S.Table(a) and S.Text(a.name) and a.name or nil
        if name and ns.DefaultWeights[class] and ns.DefaultWeights[class][name] then return name end
    end
    return 'None'
end
function W.ClassSpec()
    local _, class = S.Read(UnitClass,'player')
    if not S.Text(class) then return 'UNKNOWN','None' end
    local char = ns.Char()
    local spec = char.spec
    if not (spec and ns.DefaultWeights[class] and ns.DefaultWeights[class][spec]) then spec = W.DetectedSpec(class) end
    return class, spec
end
-- What the status line shows (review G1): the spec in use and how it was found.
-- 'chosen' = the Spec dropdown; 'detected' = the client's specialization; 'no spec detected' = class defaults.
function W.SpecLabel()
    local _, spec = W.ClassSpec()
    local chosen = ns.Char().spec
    local how = chosen and chosen == spec and 'chosen' or spec ~= 'None' and 'detected' or 'no spec detected'
    return spec == 'None' and 'No Spec' or spec, how
end
-- Your own weights exist for this class and spec in some phase (review G9: Phase only switches those).
function W.HasCustomPhases(class, spec)
    for _, phase in ipairs({'levelling', 'endgame'}) do
        local custom = W.Custom(class, spec, phase)
        if custom and next(custom) then return true end
    end
    return false
end
function W.Phase()
    local char = ns.Char()
    if char.phase == 'levelling' or char.phase == 'endgame' then return char.phase end
    local level = ns.Level and ns.Level() or S.Read(UnitLevel, 'player')
    local cutoff=S.Number(char.phaseLevel) and math.max(10,math.min(60,char.phaseLevel)) or 60
    return (S.Number(level) and level or 1) < cutoff and 'levelling' or 'endgame'
end

-- The player's own values for class/spec/phase (sparse; nil = use the default).
function W.Custom(class, spec, phase, create)
    local db = ns.Account()
    if not db.weights then if not create then return nil end; db.weights = {} end
    local key = class .. ':' .. spec .. ':' .. phase
    if create and not S.Table(db.weights[key]) then db.weights[key] = {} end
    return S.Table(db.weights[key]) and db.weights[key] or nil
end

-- Live stat conversions (Forever coverage audit W1 and gap 2). The built-in tables are retail-shaped
-- (Agility as every melee class's main stat), but Forever uses Classic formulas: Shamans and Druids get
-- 2 attack power per Strength, Rogues 1 per Strength and 1 per Agility, and so on. For physical and
-- tank specs, Strength and Agility are re-derived from the client's own conversions, the way the Hunter
-- model does it: Strength = AP per point x the AP weight; Agility = AP per point x the AP weight +
-- crit % per point x the weight of 1 % crit. Forever's Intellect talents add their share to Intellect.
-- Only the built-in defaults change: imported AutoGear scales and your own weights are left as they are.
-- Forever talents that turn Intellect into power (ForeverDB class changes, 2026-10-06). The value is
-- the share of Intellect at full rank; ranks scale it evenly.
local FOREVER_TALENTS = {
    SHAMAN = {
        {id = 415140, max = 3, name = 'Mental Dexterity', attackPower = 1.00},   -- AP equal to 100 % of Intellect
        {id = 30812, max = 2, name = 'Mental Quickness', spellPower = 0.30},    -- spell damage and healing, 30 %
        {id = 17485, max = 5, name = 'Ancestral Knowledge', intellectPercent = 0.10}, -- Intellect +10 %
    },
    PALADIN = {
        {id = 1311084, max = 3, name = 'Champion of the Light', spellDamage = 0.60}, -- spell damage, 60 %
    },
    -- Percent talents (0.5.5 gaps list): a point of the stat is worth that much more.
    PRIEST = {
        {id = 18551, max = 5, name = 'Mental Strength', intellectPercent = 0.15},  -- total Intellect +15 %
        {id = 14901, max = 5, name = 'Spiritual Guidance', spiritHealing = 0.25, spiritDamage = 0.08}, -- healing 25 %, damage 8 % of Spirit
    },
    MAGE = {
        {id = 11232, max = 5, name = 'Arcane Mind', intellectPercent = 0.10},      -- Intellect +10 %
    },
    DRUID = {
        {id = 17003, max = 5, name = 'Heart of the Wild', intellectPercent = 0.10}, -- Intellect +10 % (form bonuses not priced)
        {id = 1309631, max = 3, name = 'Living Spirit', spiritPercent = 0.15},      -- Spirit +15 %
    },
}
W.FOREVER_TALENTS = FOREVER_TALENTS

-- Forever weapon rules (0.5.7, gaps list G-6 to G-8). ForeverDB class changes and spell pages, read
-- 2026-10-07: Warrior https://foreverdb.net/class/Warrior/changes, Rogue .../Rogue/changes, Paladin
-- .../Paladin/changes, spells 1290261, 13960, 679, 10333.
-- Weapon item subclasses: 0 one-hand axe, 1 two-hand axe, 4 one-hand mace, 5 two-hand mace, 6 polearm,
-- 7 one-hand sword, 8 two-hand sword, 10 staff, 13 fist weapon, 15 dagger.
-- Per weapon type, at full rank (rank 1 is a fifth: 1 % crit, 3 % armour, 1 % extra attacks):
--   crit  = +5 % crit, priced as 5 x the weight of 1 % crit;
--   extra = 5 % extra attacks, priced as 5 % of the weapon's own value;
--   armor = 15 % of armour ignored, priced as about 5 % of the weapon's own value.
local AXE, MACE, SWORD = {[0] = true, [1] = true}, {[4] = true, [5] = true}, {[7] = true, [8] = true}
local function Types(...) local out = {}; for _, set in ipairs({...}) do for k in pairs(set) do out[k] = true end end; return out end
W.WEAPON_TALENTS = {
    WARRIOR = {
        -- Axe / Polearm: crit. Mace / Staff: armour. Sword: extra attacks. Replaces the Classic specializations.
        {id = 1290261, max = 5, name = 'Weaponmaster', crit = Types(AXE, {[6] = true}), armor = Types(MACE, {[10] = true}), extra = SWORD},
        -- Off hand +25 % at 5/5 (Forever keeps the Classic top value; the +50 % Rage is not priced).
        {id = 23584, max = 5, name = 'Dual Wield Specialization', offHand = 0.25},
        -- Cut to 3 ranks and 3 % on Forever (Classic: 5 ranks, 5 %).
        {id = 12163, max = 3, name = 'Two-Handed Weapon Specialization', twoHand = 0.03},
    },
    ROGUE = {
        -- Axe / Sword: extra attacks. Dagger / Fist: crit. Mace: armour. Replaces the Classic specializations.
        {id = 13960, max = 5, name = 'Hack and Slash', extra = Types(AXE, SWORD), crit = {[13] = true, [15] = true}, armor = MACE},
        -- Cut to 25 % at 5/5 on Forever (Classic: 50 %).
        {id = 13715, max = 5, name = 'Dual Wield Specialization', offHand = 0.25},
    },
}
W.WEAPON_EFFECTS = {crit = 5, extra = 0.05, armor = 0.05}
-- Abilities whose damage follows the main-hand weapon type or DPS. interval: seconds between casts
-- (Ghostly Strike's 20 s and Holy Strike's 10 s cooldowns from Wowhead Forever; Hemorrhage, which has no
-- cooldown, as a builder about every 6 s). Probes owed: the intervals actually used in play.
W.WEAPON_ABILITIES = {
    -- 125 % weapon damage, 180 % with a main-hand dagger (+55 % of the dagger's hit per cast). Wowhead
    -- Forever spell 14278: 126 % weapon damage, script value 181; 20 s cooldown.
    ROGUE = {
        {ids = {14278}, name = 'Ghostly Strike', dagger = 0.55, interval = 20},
        -- 100 % weapon damage, 145 % with a dagger (+45 %). Wowhead Forever spell 16511: 101 %, script value 146.
        {ids = {16511}, name = 'Hemorrhage', dagger = 0.45, interval = 6},
    },
    -- Holy Strike (Wowhead Forever spell data, read 2026-10-07, player pointer): an instant strike on a 10 s
    -- cooldown, "Weapon Damage %" of a normalized weapon hit plus a flat Holy amount (SP 0.429). Ranks,
    -- low to high: 679 26 %, 678 30 %, 1866 33 %, 680 37 %, 2495 40 %, 5569 44 %, 10332 47 %, 10333 51 %.
    -- Only the weapon part changes between weapons: percent x normalized hit, once per cooldown. (The
    -- ForeverDB changes page's "3 times the DPS" is Hammer of the Righteous; no longer assumed.) A live
    -- description with "N% weapon damage" still overrides the rank's percent.
    PALADIN = {
        {ids = {10333, 10332, 5569, 2495, 680, 1866, 678, 679}, name = 'Holy Strike', normalized = true, interval = 10, live = true,
            percentByID = {[679] = 0.26, [678] = 0.30, [1866] = 0.33, [680] = 0.37, [2495] = 0.40, [5569] = 0.44, [10332] = 0.47, [10333] = 0.51}},
    },
}
-- What the learned weapon talents and abilities do now, read once per weights version (talent, spell
-- and level changes bump it). offHand: share of an off-hand weapon's damage (Classic 50 %).
local rulesCache, rulesVersion
function W.WeaponRules()
    if rulesCache and rulesVersion == W.version then return rulesCache end
    local _, class = S.Read(UnitClass, 'player')
    local r = {offHand = 0.5, twoHand = 0, crit = {}, extra = {}, armor = {}, abilities = {}, used = {}}
    local rankOf = ns.HunterModel and ns.HunterModel.RankOf
    for _, t in ipairs(S.Text(class) and W.WEAPON_TALENTS[class] or {}) do
        local rank = rankOf and rankOf(t) or 0
        local share = S.Number(rank) and rank > 0 and math.min(1, rank / t.max) or 0
        if share > 0 then
            if t.offHand then r.offHand = 0.5 * (1 + t.offHand * share) end
            if t.twoHand then r.twoHand = t.twoHand * share end
            for _, kind in ipairs({'crit', 'extra', 'armor'}) do
                for sub in pairs(t[kind] or {}) do r[kind][sub] = (r[kind][sub] or 0) + W.WEAPON_EFFECTS[kind] * share end
            end
            r.used[#r.used + 1] = ('%s %d/%d'):format(t.name, rank, t.max)
        end
    end
    for _, a in ipairs(S.Text(class) and W.WEAPON_ABILITIES[class] or {}) do
        local known
        for _, id in ipairs(a.ids) do
            if not known and rankOf and (rankOf({id = id, max = 1, name = a.name})) > 0 then known = id end
        end
        if known then
            local ability = {name = a.name, dagger = a.dagger, times = a.times, interval = a.interval, normalized = a.normalized,
                percent = a.percentByID and a.percentByID[known] or nil}
            if a.live then
                local text = S.Read(C_Spell and C_Spell.GetSpellDescription, known)
                local lower = S.Text(text) and text:lower() or ''
                local times = tonumber(lower:match('(%d+%.?%d*) times the damage per second'))
                local percent = tonumber(lower:match('(%d+%.?%d*)%% weapon damage'))
                if times then ability.times = times
                elseif percent then ability.times, ability.percent = nil, percent / 100 end
                ability.read = S.Text(text) and (times or percent) and true or false
            end
            r.abilities[#r.abilities + 1] = ability
            r.used[#r.used + 1] = a.name
        end
    end
    rulesCache, rulesVersion = r, W.version
    return r
end
local STAT_INDEX = {strength = 1, agility = 2, intellect = 4}
-- SC6G-3: a stat read that came back secret (Forever, in combat) is never priced as if it were known. buildSecret is
-- set while W.Current builds; the weights it builds are then guessed (W.Guessed): no automatic action acts on them, and
-- the next pass out of combat rebuilds them (W.Settle).
local buildSecret, currentGuessed = false, false
function W.NoteSecret() buildSecret = true end
-- Change per point of a stat, from the client (difference over 10 points at your current value).
local function PerPoint(fn, index)
    if type(fn) ~= 'function' then return nil end
    local _, effective = S.Read(UnitStat, 'player', index)
    local current = S.Number(effective) and effective or 0
    local a, b = S.Read(fn, index, current + 10), S.Read(fn, index, current)
    if not (S.Plain(effective) and S.Plain(a) and S.Plain(b)) then buildSecret = true end
    if S.Number(a) and S.Number(b) then return math.max(0, (a - b) / 10) end
end
W.PerPoint = PerPoint
-- Adjusts w in place; returns a list of what changed (nil when nothing could be read).
function W.LiveConversions(w, class, spec)
    if not S.Table(w) or class == 'HUNTER' then return nil end
    local role = ROLE[class] and (ROLE[class][spec] or ROLE[class].None) or 'physical'
    local physical = role == 'physical' or role == 'tank'
    local main = math.max(w.Agility or 0, w.Strength or 0, 0.5)
    -- Attack power's worth in this table; tank tables that price it near zero use half a main stat.
    local apWeight = S.Number(w.AttackPower) and w.AttackPower > 0.01 and w.AttackPower or physical and main / 2 or 0
    local used = {}
    if physical then
        local strAP = PerPoint(rawget(_G, 'GetAttackPowerForStat'), STAT_INDEX.strength)
        local agiAP = PerPoint(rawget(_G, 'GetAttackPowerForStat'), STAT_INDEX.agility)
        local agiCrit = PerPoint(rawget(_G, 'GetCritChanceFromStat'), STAT_INDEX.agility)
        -- Cat Form: 1 attack power per Agility (Forever's character sheet, PaperDollFrameStats catFormAgility),
        -- which the client reports only while in the form.
        if agiAP and class == 'DRUID' and (spec == 'Feral' or spec == 'Feral Combat') then agiAP = math.max(agiAP, 1) end
        -- Tanks also gain block (Strength) and dodge and armour (Agility), which this does not price: never lower.
        local keep = role == 'tank'
        if strAP then
            local value = strAP * apWeight
            w.Strength = keep and math.max(w.Strength or 0, value) or value; used[#used + 1] = 'Strength'
        end
        if agiAP and agiCrit then
            local value = agiAP * apWeight + agiCrit * 100 * (w.Crit or 0)
            w.Agility = keep and math.max(w.Agility or 0, value) or value; used[#used + 1] = 'Agility'
        end
    end
    -- Intellect to attack power: from the client when it reports it, else from the talent rank.
    local intAP = PerPoint(rawget(_G, 'GetAttackPowerForStat'), STAT_INDEX.intellect) or 0
    local intellect = w.Intellect or 0
    local spirit, intPercent, spiritPercent = w.Spirit or 0, 0, 0
    for _, t in ipairs(FOREVER_TALENTS[class] or {}) do
        local rank = ns.HunterModel and ns.HunterModel.RankOf and ns.HunterModel.RankOf(t) or 0
        local share = S.Number(rank) and rank > 0 and rank / t.max or 0
        if share > 0 then
            if t.attackPower and intAP == 0 then intAP = t.attackPower * share end
            if t.spellPower then intellect = intellect + t.spellPower * share * (w.SpellPower or 0) end
            if t.spellDamage then intellect = intellect + t.spellDamage * share * (w.SpellDamage or 0) end
            if t.spiritHealing then spirit = spirit + t.spiritHealing * share * (w.Healing or 0) end
            if t.spiritDamage then spirit = spirit + t.spiritDamage * share * (w.SpellDamage or 0) end
            intPercent = intPercent + (t.intellectPercent or 0) * share
            spiritPercent = spiritPercent + (t.spiritPercent or 0) * share
            used[#used + 1] = t.name
        end
    end
    -- A percent talent multiplies everything a point of the stat gives, conversions included.
    intellect = (intellect + intAP * apWeight) * (1 + intPercent)
    spirit = spirit * (1 + spiritPercent)
    if intellect ~= (w.Intellect or 0) then w.Intellect = intellect; used[#used + 1] = 'Intellect' end
    if spirit ~= (w.Spirit or 0) then w.Spirit = spirit; used[#used + 1] = 'Spirit' end
    return #used > 0 and used or nil
end

local current, currentSource, currentVersion
function W.Invalidate() W.version = W.version + 1 end
-- Effective weights now, and a short label for where they came from.
function W.Current()
    if currentVersion == W.version and current then return current, currentSource end
    buildSecret = false
    local class, spec = W.ClassSpec()
    local phase = W.Phase()
    local w = W.Defaults(class, spec)
    local source = 'Built-in ' .. spec .. ' defaults'
    W.lastConversions = nil
    local imported = ns.Account().imported and ns.Account().imported[class .. ':' .. spec]
    if S.Table(imported) then
        w = w or {}
        for k,v in pairs(imported) do if S.Number(v) and v >= 0 and v <= 100000 then w[k] = v elseif k == 'weapons' then w[k] = v end end
        source = 'Imported from AutoGear'
    else
        W.lastConversions = w and class ~= 'HUNTER' and W.LiveConversions(w, class, spec) or nil
        if W.lastConversions then source = source .. ', live stat conversions' end
    end
    -- Hunters: the live model (HunterModel.lua) replaces the static table for every damage stat.
    local model = ns.HunterModel and ns.HunterModel.Current()
    if model then
        w = w or {}
        for k, v in pairs(model) do if type(v) == 'number' then w[k] = v end end
        w.scale, w.dps = model.scale, model.dps
        source = 'Hunter model (live stats)'
    end
    local custom = W.Custom(class, spec, phase)
    if custom and next(custom) then
        -- Your own numbers win; the model's weapon value is then off too (no mixed units).
        if model then w.scale, w.dps = nil, nil end
        w = w or {}
        for k, v in pairs(custom) do if S.Number(v) and v >= 0 and v <= 100000 then w[k] = v end end
        source = 'Your ' .. spec .. ' ' .. phase .. ' weights'
    end
    current, currentSource, currentVersion, currentGuessed = w, source, W.version, buildSecret
    return w, source
end
-- True while the weights in use were built from a secret read (SC6G-3): automatic actions stand down.
function W.Guessed() return currentGuessed and currentVersion == W.version end
-- Called as a pass opens (Engine.BeginPass): guessed weights are rebuilt once reads are public again (out of combat).
function W.Settle()
    if not (currentGuessed and currentVersion == W.version and S.OutsideCombat()) then return false end
    W.Invalidate()
    return true
end

-- Pawn-format import: ( Pawn: v1: "Hunter: Beast Mastery": Agility=1, Ap=0.5, ... ) or plain stat=value pairs.
local PAWN = {
    Strength = 'Strength', Agility = 'Agility', Stamina = 'Stamina', Intellect = 'Intellect', Spirit = 'Spirit',
    Armor = 'Armor', Ap = 'AttackPower', Rap = 'RangedAttackPower', CritRating = 'Crit', HitRating = 'Hit',
    HasteRating = 'Haste', SpellDamage = 'SpellPower', SpellPower = 'SpellPower', Healing = 'Healing',
    SpellCritRating = 'SpellCrit', SpellHitRating = 'SpellHit', Mp5 = 'Mp5', DefenseRating = 'Defense',
    DodgeRating = 'Dodge', ParryRating = 'Parry', BlockRating = 'Block', BlockValue = 'BlockValue',
    ArcaneSpellDamage = 'ArcaneDamage', FireSpellDamage = 'FireDamage', FrostSpellDamage = 'FrostDamage',
    NatureSpellDamage = 'NatureDamage', ShadowSpellDamage = 'ShadowDamage', HolySpellDamage = 'HolyDamage', Hp5 = 'Hp5',
    Dps = 'DPS', MeleeDps = 'MeleeDPS', RangedDps = 'RangedDPS',
}
W.PAWN = PAWN
local OWN = {}
for _, stat in ipairs(W.STATS) do OWN[stat] = stat end
-- Returns weights, scale name (or nil), or nil and a reason. Accepts Pawn stat names and our own.
function W.Parse(text, minimum)
    if not S.Text(text) or text == '' or #text > 32768 then return nil, 'Paste a weight scale or stat=value pairs.' end
    local name = text:match('Pawn:%s*v%d+:%s*"([^"]+)"')
    local native = text:match('^FHKW:2:') ~= nil
    if native then text = text:gsub('^FHKW:2:[^:]*:', '')
    elseif text:find('Pawn:', 1, true) then text = text:gsub('^.-Pawn:%s*v%d+:%s*"[^"]*"%s*:%s*', ''):gsub('%s*%)%s*$', '') end
    text = text:gsub('%s+([%w]+)%s*=', ',%1=')
    local out, count, skipped = {}, 0, {}
    for entry in text:gmatch('[^,]+') do
        local key, number = entry:match('^%s*([%w]+)%s*=%s*(%S+)%s*$')
        if not key then return nil, 'Use complete comma-separated stat=value entries.' end
        local stat, value = (native and OWN[key] or PAWN[key] or OWN[key]), tonumber(number)
        -- Unknown keys are skipped before their values are checked (review GU4): Pawn scales carry
        -- entries such as IsPlate=-1000000 that are not stats.
        if stat and (not S.Number(value) or value < 0 or value > 100000) then return nil, 'Invalid weight for ' .. key .. '.' end
        if stat then
            if out[stat] ~= nil then return nil, 'Duplicate stat: ' .. stat .. '.' end
            out[stat] = value
            count = count + 1
        elseif not key:match('^Is%u') and key ~= 'Class' and key ~= 'Spec' and #skipped < 12 then
            -- GEAR-NEW-2 GN2AR-3: a key that looks like a stat but is not one of Gear's is named, never dropped silently.
            skipped[#skipped + 1] = key
        end
    end
    minimum = minimum or 2
    if count < minimum then return nil, minimum < 2 and 'No usable values found.' or 'No usable weights found: include at least two stats.' end
    if not native then
        if out.DPS and not (out.RangedDPS or out.MeleeDPS) then out.RangedDPS, out.MeleeDPS = out.DPS, out.DPS end
        out.DPS = nil
    end
    -- Pawn's SpellDamage covers damage-and-healing items; it also prices damage-only ones.
    if out.SpellPower and not out.SpellDamage then out.SpellDamage = out.SpellPower end
    return out, name, skipped
end
local REVERSE = {}
for key, stat in pairs(PAWN) do if not REVERSE[stat] or #key < #REVERSE[stat] then REVERSE[stat] = key end end
REVERSE.Crit, REVERSE.Hit, REVERSE.SpellPower = 'CritRating', 'HitRating', 'SpellDamage'
function W.Export(w, name)
    local parts = {}
    for _, stat in ipairs(W.STATS) do
        local v = w and w[stat]
        if S.Number(v) and v >= 0 and v <= 100000 then parts[#parts + 1] = stat .. '=' .. ('%.17g'):format(v) end
    end
    return 'FHKW:2:' .. (name or 'Forever Gear Companion'):gsub('[:,\r\n]', ' ') .. ':' .. table.concat(parts, ', ')
end
function W.ExportPawn(w, name)
    local parts = {}
    for _, stat in ipairs(W.STATS) do
        local v = w and w[stat]
        if stat ~= 'SpellDamage' and S.Number(v) and v >= 0 and REVERSE[stat] then
            parts[#parts + 1] = REVERSE[stat] .. '=' .. ('%.17g'):format(v)
        end
    end
    return ('( Pawn: v1: "%s": %s )'):format((name or 'Forever Gear Companion'):gsub('["\r\n]', ''), table.concat(parts, ', ')),
        'Pawn cannot preserve separate damage-only weights. Rating/percent units must match your Pawn client.'
end
