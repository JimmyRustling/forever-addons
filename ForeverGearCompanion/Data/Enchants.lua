-- Forever Gear Companion: temporary weapon enchants (0.5.8). Rogue poisons, shaman imbues, sharpening and
-- weight stones, wizard and mana oils, keyed by the enchant ID that C_Item.GetWeaponEnchantInfo reports.
-- CC BY-NC-SA 4.0 (part of Forever Gear Companion). See LICENSE.md.
--
-- Sources (read 2026-10-07):
--   Enchant IDs per item: our own table, read from the client (C_Item.GetWeaponEnchantInfo).
--   Imbue rank 1 enchant IDs cross-checked on Wowhead Forever ("Unknown Effect #360 (id)"):
--     https://www.wowhead.com/forever/spell=8232 (Windfury 283), =8024 (Flametongue 5), =8033 (Frostbrand 2),
--     =8017 (Rockbiter 29). Poison proc chances: https://www.wowhead.com/forever/spell=8679 (Instant Poison,
--     "Aura proc chance: 20%"), https://www.wowhead.com/forever/spell=2823 (Deadly Poison, 30%, enchant 7).
--   Use texts (chance, damage, amounts): https://foreverdb.net/item/<itemID> for every poison, stone and oil
--   below, and https://foreverdb.net/spell/<spellID> for every imbue rank below. Wowhead's Forever item pages
--   and list pages are drawn by script and came back empty; Wowhead spell 8680 (Instant Poison proc) reads
--   "School Damage (Nature) Value: 16" against ForeverDB's 13 to 17 (rank 1), and spell 8034 (Frostbrand
--   Attack) reads 33 against ForeverDB's 32: the ForeverDB texts are used, the live tooltip decides in game.
-- Kinds:
--   hit      chance per weapon hit, instant damage (min to max)
--   dot      chance per hit, damage over duration, stacks
--   utility  chance per hit, no damage to price (slows, healing cuts, casting time): worth 0, still priced
--   flat     + weapon damage per hit (stones): becomes weapon DPS at the weapon's own speed
--   crit     + crit chance on that weapon (Elemental Sharpening Stone)
--   stats    character stats while the weapon carries it (oils, Rockbiter's attack power)
--   windfury chance per hit for extra attacks with bonus attack power
--   tongue   Flametongue: fire damage per hit by weapon speed (min to max)
--   ppm      procs per minute, damage per proc (Frostbrand)
if EUI_CLIENT_BLOCKED then return end
local _, ns = ...
local D = {}
ns.EnchantData = D
local function Add(ids, entry)
    for rank, id in ipairs(ids) do
        local e = {}
        for k, v in pairs(entry) do e[k] = v end
        local r = entry.ranks and entry.ranks[rank] or {}
        for k, v in pairs(r) do e[k] = v end
        e.ranks, e.rank = nil, rank
        D[id] = e
    end
end
local ROMAN = {'', ' II', ' III', ' IV', ' V', ' VI', ' VII', ' VIII'}
D.ROMAN = ROMAN
-- Rogue poisons. Items 6947, 6949, 6950, 8926, 8927, 8928 (enchants 323, 324, 325, 623, 624, 625).
-- Forever lowers Classic's damage and raises the charges.
Add({323, 324, 325, 623, 624, 625}, {family = 'Instant Poison', kind = 'hit', chance = 20, school = 'Nature', ranks = {
    {min = 13, max = 17}, {min = 20, max = 26}, {min = 29, max = 37}, {min = 45, max = 57}, {min = 62, max = 80}, {min = 76, max = 100}}})
-- Items 2892, 2893, 8984, 8985, 20844 (enchants 7, 8, 626, 627, 2630): damage over 12 sec, 5 stacks.
Add({7, 8, 626, 627, 2630}, {family = 'Deadly Poison', kind = 'dot', chance = 30, duration = 12, stacks = 5, school = 'Nature', ranks = {
    {total = 24}, {total = 36}, {total = 56}, {total = 72}, {total = 92}}})
-- Items 10918, 10920, 10921, 10922 (enchants 703 to 706): healing cut only.
Add({703, 704, 705, 706}, {family = 'Wound Poison', kind = 'utility', chance = 30})
-- Items 3775, 3776 (enchants 22, 603): movement slow.
Add({22, 603}, {family = 'Crippling Poison', kind = 'utility', chance = 30})
-- Items 5237, 6951, 9186 (enchants 35, 23, 643): casting time.
Add({35, 23, 643}, {family = 'Mind-numbing Poison', kind = 'utility', chance = 20})
-- Sharpening stones 2862, 2863, 2871, 7964, 12404 (enchants 40, 13, 14, 483, 1643): + weapon damage.
-- Weightstones 3239, 3240, 3241, 7965, 12643 (enchants 19, 20, 21, 484, 1703): the same amounts, blunt.
-- A stone of the same tier is assumed for the other weapon type (sharp or blunt).
Add({40, 13, 14, 483, 1643}, {family = 'Sharpening Stone', kind = 'flat', ranks = {{damage = 2, name = 'Rough Sharpening Stone'},
    {damage = 3, name = 'Coarse Sharpening Stone'}, {damage = 4, name = 'Heavy Sharpening Stone'}, {damage = 6, name = 'Solid Sharpening Stone'},
    {damage = 8, name = 'Dense Sharpening Stone'}}})
Add({19, 20, 21, 484, 1703}, {family = 'Weightstone', kind = 'flat', ranks = {{damage = 2, name = 'Rough Weightstone'},
    {damage = 3, name = 'Coarse Weightstone'}, {damage = 4, name = 'Heavy Weightstone'}, {damage = 6, name = 'Solid Weightstone'},
    {damage = 8, name = 'Dense Weightstone'}}})
-- Elemental Sharpening Stone 18262 (enchant 2506): +2 % crit on that weapon.
D[2506] = {family = 'Elemental Sharpening Stone', name = 'Elemental Sharpening Stone', kind = 'crit', crit = 2, rank = 1}
-- Wizard oils 20744, 20746, 20750, 20749 (enchants 2623, 2626, 2627, 2628): spell damage and healing.
Add({2623, 2626, 2627, 2628}, {family = 'Wizard Oil', kind = 'stats', ranks = {
    {name = 'Minor Wizard Oil', stats = {SpellPower = 8}}, {name = 'Lesser Wizard Oil', stats = {SpellPower = 16}},
    {name = 'Wizard Oil', stats = {SpellPower = 24}}, {name = 'Brilliant Wizard Oil', stats = {SpellPower = 36, SpellCrit = 1}}}})
-- Mana oils 20745, 20747, 20748 (enchants 2624, 2625, 2629): mana per 5 sec and healing.
Add({2624, 2625, 2629}, {family = 'Mana Oil', kind = 'stats', ranks = {
    {name = 'Minor Mana Oil', stats = {Mp5 = 5, Healing = 10}}, {name = 'Lesser Mana Oil', stats = {Mp5 = 10, Healing = 20}},
    {name = 'Brilliant Mana Oil', stats = {Mp5 = 15, Healing = 30}}}})
-- Shaman imbues. The enchant ID names the family; the rank (and so the value) is the highest rank you
-- know, read from its live description first. Fallback values per rank from ForeverDB:
--   Windfury 8232, 8235, 10486, 16362: 20 % per hit, 2 extra attacks with 46 / 119 / 249 / 333 attack power.
--   Flametongue 8024, 8027, 8030, 16339, 16341, 16342: 3-13, 5-19, 8-29, 14-46, 23-75, 31-100 by speed.
--   Frostbrand 8033, 8038, 10456, 16355, 16356: 32, 48, 77, 127, 158 Frost damage; procs per minute 9
--     (the Classic rate; the Forever text says only "a chance": probe owed).
--   Rockbiter 8017, 8018, 8019, 10399, 16314, 16315, 16316: + 29 / 58 / 88 / 129 / 211 / 393 / 554 attack power.
D.IMBUES = {
    Windfury = {kind = 'windfury', chance = 20, attacks = 2, spells = {8232, 8235, 10486, 16362}, ap = {46, 119, 249, 333}},
    Flametongue = {kind = 'tongue', spells = {8024, 8027, 8030, 16339, 16341, 16342},
        min = {3, 5, 8, 14, 23, 31}, max = {13, 19, 29, 46, 75, 100}},
    Frostbrand = {kind = 'ppm', ppm = 9, spells = {8033, 8038, 10456, 16355, 16356}, damage = {32, 48, 77, 127, 158}},
    Rockbiter = {kind = 'stats', spells = {8017, 8018, 8019, 10399, 16314, 16315, 16316}, ap = {29, 58, 88, 129, 211, 393, 554}},
}
for family, ids in pairs({Windfury = {283, 284, 525, 1669, 7569}, Flametongue = {5, 4, 3, 523, 1665, 1666, 7567},
        Frostbrand = {2, 12, 524, 1667, 1668, 7566}, Rockbiter = {29, 6, 1, 503, 1663, 683, 1664, 7568}}) do
    for _, id in ipairs(ids) do D[id] = {family = family .. ' Weapon', imbue = family} end
end
-- Recognised but not priced (they keep the comparison manual): Shadow and Frost Oil, the anti-undead
-- stone and oil, Forever's own poisons, the Blackfathom items, and the Warlock's Firestone and Spellstone.
for _, id in ipairs({25, 26, 2684, 2685, 7254, 7255, 7256, 7098, 7099, 1803, 1823, 1824, 1825, 8059, 8060, 8061}) do
    D[id] = {family = 'Weapon enchant', kind = 'unpriced'}
end
-- Tooltip lines when the client gives no enchant ID: "Instant Poison VI (30 min)", "Sharpened (+8 Damage)",
-- "Weighted (+8 Damage)", "Windfury 4", a stone or oil by name.
D.LINES = {
    {pattern = '^(Instant Poison[ IVX]*)', family = 'Instant Poison'},
    {pattern = '^(Deadly Poison[ IVX]*)', family = 'Deadly Poison'},
    {pattern = '^(Wound Poison[ IVX]*)', family = 'Wound Poison'},
    {pattern = '^(Crippling Poison[ IVX]*)', family = 'Crippling Poison'},
    {pattern = '^(Mind%-numbing Poison[ IVX]*)', family = 'Mind-numbing Poison'},
    {pattern = '^Sharpened %(%+(%d+) Damage%)', flat = true},
    {pattern = '^Weighted %(%+(%d+) Damage%)', flat = true},
    {pattern = '^(Windfury)', imbue = 'Windfury'}, {pattern = '^(Flametongue)', imbue = 'Flametongue'},
    {pattern = '^(Frostbrand)', imbue = 'Frostbrand'}, {pattern = '^(Rockbiter)', imbue = 'Rockbiter'},
}
