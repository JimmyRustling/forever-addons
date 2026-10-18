# Forever Refinements and Forever Gear Companion

Two addons for [EllesmereUI](https://github.com/EllesmereGaming/EllesmereUI) on **WoW Forever**. They load next to
EllesmereUI, never change its files, and put their settings in EllesmereUI's own options window, each in its own
sidebar entry.

> **Tester preview.** These builds are a pre-release for testers ahead of the first public release. Expect rough edges,
> and please report anything odd (what you did, what you saw, and any Lua error text) in this repo's Issues.

| Addon | Folder | What it does | Licence |
|---|---|---|---|
| **Forever Refinements** 1.9.5 | `ForeverRefinements` | A page for your class with its own kit (buffs, weapon enchants, supplies, cues), warnings and cues, range and swing timer helpers, pet tools and leveling helpers for every class. Deepest for hunters. | MIT |
| **Forever Gear Companion** 0.6.0 | `ForeverGearCompanion` | Upgrade scores on gear, quest reward choice, auto-equip, loot rolls and a best-in-slot planner for leveling. Adapted from AutoGear. | CC BY-NC-SA 4.0 |

What each one offers, feature by feature: [Forever Refinements](ForeverRefinements/README.md),
[Forever Gear Companion](ForeverGearCompanion/README.md), and every detail in [docs/FEATURES.md](docs/FEATURES.md).

## What you need

- **WoW Forever** (the `_classic_beta_` game folder). Both addons load only on WoW Forever.
- **EllesmereUI**, installed first from CurseForge or Wago, with its modules as they come.
- Nothing else. Install either addon or both: neither needs the other.

## Install

1. Open the [releases page](https://github.com/JimmyRustling/forever-addons/releases) and download the zip you want:
   - `ForeverRefinements-1.9.5.zip`: Forever Refinements;
   - `ForeverGearCompanion-0.6.0.zip`: Forever Gear Companion;
   - `ForeverRefinements-1.9.5_ForeverGearCompanion-0.6.0.zip`: both.
2. Close WoW completely.
3. Unzip into `World of Warcraft/_classic_beta_/Interface/AddOns/`. You should end up with
   `Interface/AddOns/ForeverRefinements/ForeverRefinements.toc` (and the same for
   `ForeverGearCompanion`), not a folder inside a folder.
4. Start WoW. At character select, open **AddOns** and check that EllesmereUI and the addons you installed are
   enabled.
5. In game, type `/eui` to open EllesmereUI's options. The new sidebar entries are near the bottom.

New addon files need a full restart of the game: `/reload` is not enough after installing or updating. To update,
close WoW, replace the folders and start again: your settings are kept. Downloading this repository as a zip works
too: copy the two addon folders out of it.

## First steps

**Everything starts off.** Nothing changes until you turn it on.

- **Forever Refinements:** its first page is named after your class. Its first section holds one card that turns on
  a set chosen for your class (**Turn On Recommended Set** on the **Class Kit** tab; hunters: **Turn On Recommended
  Hunter Set** on the **Aspects & Range** tab; **Quick Setup** on the General page takes you there). **Undo** on the
  same card puts every setting of the set back as it was.
  The other pages follow EllesmereUI's modules: General, Action Bars, Unit Frames, Nameplates, Resource Bars, Quests
  and Warnings.
- **Forever Gear Companion:** the **Markers** page turns on the tooltip score and the upgrade marks, and the
  **Automation** page turns on auto-equip, quest reward choice and loot rolls, each on its own switch.
- Most bars and icons move in EllesmereUI's **Unlock Mode**. The eye on a row previews its element, and most pages
  draw a live sample at the top.
- Settings follow your EllesmereUI profile. What Gear does by itself (auto-equip, loot rolls) stays with each
  character, so an imported profile never turns it on.
- Neither addon changes your keybinds or macros.

## Standalone or together

Each addon works with EllesmereUI alone, and both work together; neither looks for the other. Without EllesmereUI
neither addon loads: the game lists it as "Dependency missing" and it does nothing.

## Known limits on WoW Forever

- **Hidden values in combat.** WoW Forever hides some values from addons during combat (for example crit, hit and
  attack speed). The addons never guess them: a feature that needs one shows it as unknown or waits until combat
  ends, and Gear never equips anything from a hidden value.
- **No combat log.** WoW Forever gives addons no combat log, so nothing here depends on one.
- **EllesmereUI updates.** Both addons build on EllesmereUI. A new EllesmereUI release can change something they use;
  until an update follows, a feature may stand down. Each release names the EllesmereUI version it was tested with.
- **Testing.** Every release passes automated tests for all nine classes, with each addon alone and both together.
  Most play testing so far is on a hunter; reports from other classes are very welcome.

## Problems and ideas

Please [open an issue](https://github.com/JimmyRustling/forever-addons/issues) with:

1. what you did and what you expected;
2. a screenshot, with the error window if one appeared (type `/console scriptErrors 1` once so errors show);
3. your class, level and EllesmereUI version;
4. for a slowdown, what `/fhkperf` prints after a minute of play.

To switch an addon off, untick it at character select. Every switch puts EllesmereUI's own look back when you turn
it off.

## Licences

- Forever Refinements: MIT, see [ForeverRefinements/LICENSE.md](ForeverRefinements/LICENSE.md).
- Forever Gear Companion: CC BY-NC-SA 4.0, adapted from AutoGear by Synthetikaryote and BujuArena, see
  [ForeverGearCompanion/LICENSE.md](ForeverGearCompanion/LICENSE.md).
- EllesmereUI is its author's work and is not included. These are independent addons, not made or endorsed by the
  EllesmereUI author.

More: [LICENSE.md](LICENSE.md) (which licence covers which folder) and [docs/RELEASE.md](docs/RELEASE.md) (how
releases are made).
