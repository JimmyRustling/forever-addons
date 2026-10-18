# Forever Refinements and Forever Gear Companion: feature list

Two addons for [EllesmereUI](https://github.com/EllesmereGaming/EllesmereUI) on WoW Forever. They load next to EllesmereUI, never edit its files, and put their settings inside Ellesmere's own options. Install either or both: neither needs the other.
- **Forever Refinements** (folder `ForeverRefinements`): Hunter, class and Forever refinements across the suite. It has its own Forever Refinements entry in the options sidebar. The first page is named after your class and holds its features in tabs; the others match Ellesmere's modules. Options follow the logged-in class.
- **Forever Gear Companion** (folder `ForeverGearCompanion`): an AutoGear replacement, on its own Forever Gear Companion entry.

**How they behave:**
- Settings use Ellesmere's own controls: toggles, dropdowns, sliders, cogs, move arrows, preview eyes, color swatches and Apply To. Every row explains itself on hover. Options under a switch hide until it is on. Each section with looks or tuning to restore has a Reset, which keeps which features are on and every position.
- Elements get the styling Ellesmere gives its own, where it applies: border style, size and color, opacity, strata, glow, pushed and highlight types, bar texture, text color mode, outline or drop shadow, and Corner Radius on bars.
- Most pages draw a live sample at the top in your own Ellesmere look (nameplates and unit frames mirror your Ellesmere settings; the Unit Frames, Swing Timer and Hunter headers have a dropdown or tabs like Ellesmere's); a row's eye shows its element until you click it again or close the options.
- **Click-to-scroll previews** (Forever Refinements): as on Ellesmere's own pages, hovering a part of a page's top sample draws an accent edge, and clicking it scrolls to that part's setting on the same page, whose half of the row glows briefly. A part whose setting is on another page, or whose look is Ellesmere's own (the unit frame and pet frame bodies), is not clickable. A one-line hint under the sample goes after your first click on that character. No setting.
- The Hunter page has a tab per area: Aspects & Range, Cues, Auras, Warnings and Pet. Its first section is one card that turns on a Recommended Hunter Set (pet, aspect, range, combat and leveling helpers, Hunter Swing States while Ellesmere's swing timer is on, the Auto Shot Clip Marker, the Hostile Player Alert with its alarm sound, Pet Happiness Bar Color (your happiness icon choice is left as it is), the Pet Missing Glow in your action bar glow style unless you picked one, and the Pet Health Cue on the pet frame unless you chose Center Mark or Both); while this profile has an undo point the card reads Undo, which puts every setting of the set back as it was before Turn On; when the set has rows Turn On has not yet turned on (rows added since), a Turn On card sits beside Undo and turns on only those, adding them to Undo. Turn On and Undo refresh the affected pages. General > General opens with **Quick Setup**, one row that takes you to this card. Each scoped Hunter section has one confirmed Reset that keeps its declared feature toggles and positions.
- A class's own features load only for that class: another class's cues, warnings and sections never load. Features several classes share load for each of them.
- Settings are saved per Ellesmere profile and follow profile switches.
- Nothing changes your keybinds, macros or game settings by itself.
- Every feature starts off, for every player. Turn on what you want.
- Requires EllesmereUI, and loads only on WoW Forever; no other addons needed. Each release names the EllesmereUI version it was tested with.
- Nothing Ellesmere already does is duplicated: only what it lacks is added.

Status: every release passes automated tests in a mocked game client for all nine classes, with each addon alone and both together, and a clean-install test of the release zips. Most in-game testing so far is on a hunter.

---

## Forever Refinements

### Hunter range and the dead zone

- **Range Indicator** (Resource Bars > Range):
  - A bar, block or weapon icon whose color says where you stand: shooting range, approaching the dead zone, dead zone, melee, too far, or out of range.
  - Optional range text.
  - Uses Ellesmere's public item-range ladder for the target, with spell probes and the melee swing API; it has the same range sources with or without private addons. Unknown answers stay unknown. Shooting range warms from jade through gold to orange only when a narrow bracket establishes closeness; the dead zone is red and beyond range is grey.
  - Style, length, size, thickness, opacity, border style, frame strata, font size, and a text color mode (range state, class or custom).
  - A live sample at the top of the page shows every range state your class reads.
  - Per bracket (its cog): Pulse On Entering (Off, In Combat or Always) and Sound On Entering. Leaving range pulses once: Too Far and Out Of Range together give one pulse or sound per crossing. Problems Only pulses In Combat.
  - Moves in Ellesmere Unlock Mode.
  - Hawk Eye counts in the hunter's shooting range (2 yards per rank) once the talent tree reports its rank; an unreadable rank adds nothing, and a client range that already includes it is not counted twice. A Shooting Range you set yourself is used as it is.
  - **Charge Band** (warrior, off by default): out of combat the indicator reads CHARGE, in jade, while Charge would reach your target, and TOO CLOSE, in caution gold, inside its 8 yard minimum. Each is its own bracket (Show In Charge / Charge Text, Show In Too Close / Too Close Text, with color, label, pulse and sound); the presets treat Charge like Shooting and Too Close like the dead zone. In combat, or when the game gives no answer, the normal reading stays; nameplates and the unit frame range bar are unchanged. The page sample and the preview eye add both states; Reset Range Indicator restores their colors, labels, pulses and sounds, and keeps Charge Band and the Show In rows on or off.
- **Facing and line-of-sight cues:**
  - FACE TARGET, NO LINE OF SIGHT or STOP MOVING on the range indicator after a confirmed client error.
  - Each clears on a successful cast, a target change or a short timeout.
- **Auto Attack Indicators:**
  - Squares or icons for Auto Shot / Shoot / Throw and melee, lit while each is active.
  - Labels; class or combat artwork; orientation (including either side of the range block).
  - Gap, size, opacity, strata, lit / unlit square and label colors, a preview eye; Unlock Mode position.
- **Unit Frame Range Bar** on the target, focus and target-of-target frames (Unit Frames > Frame Cues): position, placement, thickness, background, border style and a preview eye.
- **Nameplate range cues** (Nameplates > Display > Nameplate Cues, and Nameplates > Range):
  - Presets: Minimal, Weaving, Detailed or Custom.
  - Range text and yard units; range-colored names; a tinted target glow; a non-target range mark.
  - **Only In Range** (off by default): the range number under your target's nameplate shows only while the target is within your class's range, and nothing out of range (the out-of-range glow and Ellesmere's Out of Range Opacity already say it). Hunters: a switch in the Range Text cog (Hunter > Aspects & Range); in range means shooting, the dead zone (the plain number in red), melee, or a band inside your shot maximum with Hawk Eye and the Sniper bonus. Other classes: Range Text on Nameplates > Display is this in-range form (melee "0-5", casters inside their longest harmful spell), under the link to Ellesmere's Distance to Target Text, and it switches off while that text is on, so a plate never shows two numbers. The page samples and the eye show your class's reading.
  - Range Indicator Style: stripe position, thickness, gap, opacity, style and color; range text color and size.
  - Hunter Range For Fade is retired: a link row opens Ellesmere's Range Check (Custom, 35 yards; 40 with Hawk Eye 3/3).
- **Nameplate opacity** (Nameplates > Display > Nameplate Opacity):
  - Target, non-target and out-of-range opacity are Ellesmere's own; a link row opens them.
  - Added: Mouseover Opacity with its own percentage, Keep Target At Full Opacity, and Attacking You At Full (off by default: a plate Ellesmere faded whose enemy is targeting you shows at full opacity; a header eye shows it).
  - Dim Friendly Names (off by default): in combat, friendly player names fade to Friendly Name Opacity (40% by default), so they do not cover enemy plates; a friendly player you target stays solid; they come back after the fight. Open world only. A header eye shows a friendly name at that opacity.
  - Dead Zone Out of Range is retired (F4 cut, 2026-10-17): the dead zone shows on the Range Indicator and the plate range cues.
- **Sniper Shot:** the range cue counts the talent's +10 yards while its buff is up, and shows the shots left and its timer (color, opacity, glow, preview).

### Swing timer and weaving (Resource Bars > Swing Timer)

- **Our own swing timers:** retired: Ellesmere's Swing Timer (Main Hand, Off Hand and Ranged rows) is the timer. The row right under the Swing States switch, **Ellesmere Swing Timer**, opens Ellesmere's Resource Bars > Swing Timer > Layout at **Enable Swing Timer**: the states below show nothing while it is off.
- **Swing States** (every class, off by default): MELEE READY on Ellesmere's Main Hand row while melee is free and auto attack is on, in the melee color with the target in reach and gray out of it (other classes than the hunter: from 0.3 s after the swing is due, so steady melee does not blink between swings). With a newer Ellesmere release, MELEE READY steps aside while Ellesmere's Attack State is Full (its Waiting color shows it; a hunter shooting with auto attack off still sees it), and the Main Hand label steps aside while Ellesmere names a queued attack on the row ("MH - Raptor Strike"). State text position, size, outline, opacity and color; a Reset.
- **Hunter Swing States** (hunters) add to it, on Ellesmere's own swing timer rows:
  - BOTH CD and MELEE READY on the Main Hand row; CAST, RETRY and AUTO SHOT READY on the Ranged row.
  - An **Auto Shot clip marker** on Ellesmere's cast bar while Aimed Shot, Multi-Shot or Sniper Shot casts, with its color.
  - **Swing Layout** (was Show Both On Cooldown): Separate, Both CD Label (BOTH CD on the Main Hand row) or **Combined Bar**. The cursor rings' Both follows it.
- **Combined Bar** (hunters, Swing Layout Combined Bar): while a real melee swing and Auto Shot both cool, one bar covers Ellesmere's swing rows and counts to the first free attack, reading BOTH CD; when the faster attack is ready the rows split again. It takes Ellesmere's texture, background, border, corners, text size, spark and fill direction. COMBINED BAR section: First Ready Edge (the border in the color of the attack that frees first), Show Merged Time, Merged Opacity with its Merged Color swatch, and a Reset. If the client stops restarting Ellesmere's Ranged row on a melee hit, the bar holds that row until Auto Shot is ready. While Ellesmere's Movement Guide is on, the bar steps aside so its stand-still band shows; the Main Hand row reads BOTH CD instead.
  - **Show Plant Phase** (off by default; hunters, any Swing Layout, needs Hunter Swing States): while Auto Shot is on, the Ranged swing bar shows the full swing with its final half second plus latency marked in the Plant Phase Color. Stand still in that zone and a full Plant timer takes over the same bar. The first Auto Shot starts with Plant, from auto-repeat or its cast-start event. Moving in Plant restores the ranged bar and marked zone; every stop restarts the full plant timer. It holds full until the actual shot; quiet retries cannot hide it. While Ellesmere's Movement Guide is on, only the first-shot plant phase is ours (Ellesmere draws the rest). Always + Hide When Idle keeps the first Plant visible while the swing shell is idle. Same place and look as Ellesmere's Ranged row; the header shows the plant phase.
- **Raptor Strike queue:** retired: Ellesmere names a queued Raptor Strike on its own melee row (Attack State; Highlight Queued Attacks in older releases); a link row opens it.
- **Hunter Timing Compatibility:** one toggle, Restart Bow After Melee: a melee swing restarts the Auto Shot clock, and the swing states, the Combined Bar and the cursor rings follow it.
- **Cursor swing rings** (Resource Bars > Swing Timer > Cursor Swing Rings):
  - Auto Shot and melee readiness as rings around the cursor.
  - Four modes; radius, ring scale, ring texture and opacity; a preview eye. For a hunter, Both - Combined and Both - Separate follow Swing Layout.
  - Ring Coloring: swing state, swing colors, custom or class color; keep clear of the GCD and cast rings.
  - Attack pulses with an icon size; combat only.
  - **Show Plant Time** (off by default): on client 70425 Auto Shot waits until you have stood still for half a second. While you move as Auto Shot cools, an arc in the Moving color warns on the ring's last half second (plus your latency); after you stop, the arc in the Still color marks the half second from where you stopped. When moving holds the shot the ring stays full in the Moving color, and a stop gives one plant sweep, then the ring stays full until the shot lands, the first shot of a fight included. It never claims when the shot comes. Two colors, a header eye. Hunters now; wand users once a probe confirms the same rule.
  - **Plant Bar** (Swing Timers): a link to Ellesmere's own Movement Guide on its Ranged row, shown once an Ellesmere release with it is installed.

### Hunter Auras (Hunter page > Auras)

- Icons for the 4 WoW Forever hunter auras no Ellesmere display covers: Sniper Shot's shots left (from your own casts in combat), the Rapid Killing and Resourcefulness procs (out of combat: in combat your auras are hidden from addons), and Lone Wolf (a cue while the learned talent buff is missing). Deadly Aspects, Expose Prey, Rapid Recuperation, Strider Kick and Trueshot Aura were retired: add them to Ellesmere's Cooldown Manager tracked buffs; Trueshot Aura has the Trueshot Aura Cue. While Sniper Shot Shots Left shows on the Range Indicator, the Sniper Shot icon here stands down (its row greys and keeps your choice).
- Each aura has its own icon, glow (Ellesmere's styles), sound, timer and pop-up, with Apply To for several at once.
- Plain buffs are Ellesmere's Player Aura Bars and Cooldown Manager, your debuffs on the target are its unit frame and nameplate auras, and your pet's auras are our Pet Auras (Pet tab).

### Aspects (Hunter page > Aspects & Range)

- **Aspect Element:**
  - Your current aspect as an icon, a bar of every **learned** aspect, or Current Only (hover for the bar). While Ellesmere's Show Current Aspect (Forever Essentials) shows your aspect, the Icon display shows only the aspect to switch to, with its edge.
  - Size, spacing, orientation and dimming in the cog.
  - Key labels and the aspect name.
- **Advice:**
  - Suggests Hawk for shooting, Monkey when a mob is on you (optional), Beast for melee style, and Cheetah while travelling out of combat.
  - Melee Style: Auto, Ranged, Ranged + Weave or Melee.
  - Click Advice Out of Combat casts the suggestion.
- **Cheetah / Pack in combat:** the wrong aspect pulses red, and the one to switch to gets a gold edge, on the icon and on the bar.
- **Visibility:**
  - Always, In Combat, Mouseover, or **Only When Wrong**: hidden out of combat and while the right aspect is up; shows Cheetah when it is wrong in combat, or Hawk when you have no aspect.
- **Colors:** advice and danger edges, plus a color per aspect. Pushed and highlight types, border style, opacity and strata. Preview eye; Unlock Mode position.

### Pet (Hunter page > Pet; warlocks: Warlock page > Pet)

- **Hide Train All At Pet Trainers** (hunters; Hunter page > Pet > Hunter Tools; off by default): at Beast Training, hides Ellesmere's Train All button, where Forever reserves pet purchases for the Blizzard UI (Blizzard's Train button stays). Class and profession trainers keep Ellesmere's button. Needs Ellesmere Quality of Life.
- **Pet Auras** under the pet frame: buffs and debuffs, harmful first with red borders, stacks and a `+` when they overflow. In combat the client hides most auras from addons: the readable ones still show and a `?` marks the hidden ones (R3-5). Size, slots, opacity and offset. This is the one home for your pet's auras (Hunter Auras no longer lists them).
  - **Ellesmere's own pet auras** (the EllesmereUI versions this release was tested with, Unit Frames > pet frame buffs or debuffs): while Ellesmere's pet frame shows a group, ours for that group steps aside, its Pet Buffs or Pet Debuffs toggle greys with the reason, and the page sample hides it. Hunters with Mend Pet Cleanse Edge on and Improved Mend Pet keep only the debuffs Mend Pet can remove, with the gold edge. Re-read when the options close, at the end of combat, on a spec change and on login; a keybind-only flip waits for the next of these. Other Ellesmere versions, or Blizzard's pet frame: unchanged.
- **Mend Pet Cleanse Edge:** gold on a debuff that Improved Mend Pet can remove.
- **Pet Target:** the mob your pet is attacking, its name and health, with width, height, gap and the bar styling (border, texture, background, smooth animation).
- **Demon Health Cue** (Warlock > Pet > Pet Health; the Pet Health Cue engine moved to Core, so the warlock uses the hunter's cue): a pulsing low-health edge on the pet frame and an optional filled Center Mark while your demon is at or below the Health Funnel point (cog: Health Funnel At, 5-90, default 40; Low Color, Edge Size, Cue Opacity, Pulse When Low, Low Glow, Center Mark Size and Opacity, Unlock Mode position). Off by default; quiet while you channel Health Funnel, before you know it, and while the demon is dead or away; no range part. Built E2, unverified (probe P-H57-2 on a warlock; the kit's Health Funnel channel read owed).
- **Pet Health Cue** (Hunter > Pet > Pet Health): a low-health edge on the pet frame and a notch when beyond Mend Pet range, with an optional filled/hollow Center Mark. Off by default; owns the Mend Pet threshold (Reset restores it), and stays quiet while mending or when the state is unknown. It is the one place that shows a low or far pet: the Mend Pet, Mend Range and Health Funnel text warnings are retired, because Forever keeps pet health secret from addons even out of combat. Secret health uses client curves straight into the display setters. Colors, glow, pulse, sizes and opacities are configurable; the header eye is static and the mark moves in Unlock Mode. Reset keeps the mode and mark position.
- **Pet XP Bar:**
  - Pet XP with height and offset; a guarded loyalty level/name and training points in its tooltip. The loyalty line hides when unreadable.
  - A gold TP badge for unspent training points.
  - A stance letter in its own Pet Stance Color (Passive in red), and a tooltip listing the pet's abilities with autocast state.
  - The letter keeps the left end and the TP badge the right; the XP text sits between them, shortened to the numbers, then to the percent with one decimal as Ellesmere's XP bar writes it ("1.2%", "50%"), and only then cut with an ellipsis when the bar is too narrow, so the three never overlap. The tooltip keeps the full numbers.
- **Placing them (Unlock Mode):** Pet Auras, Pet Target and Pet XP Bar are in Ellesmere's Unlock Mode (Unit Frames group). Each move popover starts with **Anchor To**: **Pet Frame** (the default, where they always sat; a locked, orange-labelled mover) or **None**, which frees it on the spot, at the same size, to drag anywhere; its offset slider greys until it is attached again. An attached XP bar under a freed aura row moves to the pet frame, so moving the auras never drags it. With Unlock Mode open, the elements show sample content even without a pet (the Pet Target sample only out of combat, and it never takes a click). Pet Frame, or Unlock Mode's reset, puts an element back. Reset Pet Elements asks first and keeps which elements are on and where they are placed.
- **Pet page header:** a mock of your pet frame at the size it has on screen (its own scale, shrunk only to fit the header), with its name and power bar, and the pet auras, Pet Target and Pet XP Bar where they sit in game (an element on Anchor To None is drawn apart, under the others); only the elements that are on are drawn, and it repaints as you change a setting. While our pet elements have no pet frame to attach to (the Blizzard pet frame, or all three off), the mock is darkened with "Disabled" over it.
- **Pet happiness:**
  - **Pet Happiness Bar Color:** the pet bar in your happy, content and unhappy colors (a thin strip in dark themes): the one glance home for happiness. While it is on, the square icon and the Feed Pet Warning stand down (greyed, your choices kept).
  - A square icon in the same colors (the paw is retired; a saved paw shows as the square); Hide When Happy; the happiness strip (position, thickness, length, alignment, gap, opacity, all themes).
- **Pet Summon Glow:** while your pet is missing or dead, the Ellesmere action buttons that hold Call Pet and Revive Pet (warlocks: the demon summons) glow, in Ellesmere's glow styles (None by default). Quiet for Lone Wolf, Demonic Sacrifice (unless you have Demonic Pact) and "I play without a pet". Pet and summon spells themselves go on an Ellesmere action bar or a Quickdraw menu (the row links there); our own Pets And Summons bar is retired.
- **Summon Hawk Timer:** retired: each Summon Hawk fills a totem slot on Forever, so Ellesmere's Active Totem Bar shows every hawk with its countdown. A link row on Hunter page > Pet > Summon Hawk opens Resource Bars > Totem Bars > Active Totem Bar; pick Hunter under Enabled Classes.
- **Pet Combat Icon:** beside the pet frame while the pet fights, with size and X/Y position.
- **Pet Food** (Hunter page > Pet > Pet Food):
  - **Pet Food Bar:** casting Feed Pet opens a small bar, in Ellesmere's bag style, of every food in your bags your pet eats, raw meat included. Click to feed; it closes when you feed or cancel. Slot size, columns, border, strata and a preview eye.
  - **Pet Food Button:** one click feeds your chosen food; right click opens the Pet Food Bar. The border shows happiness, and a sweep shows the feeding timer. Size and Unlock Mode position.
  - Food Choice: Highest Level, or Cheapest that still pleases the pet.
  - **Auto-Buy Pet Food:** tops up to your amount at a vendor, at most two stacks per visit and a tenth of your money, and prints every purchase.

### Warnings (a warning lane at the top of the screen)

- **Ammo:** low, critical, empty slot, wrong ammo for your weapon. Thresholds in the cog. The amber Low Ammo line shows for a few seconds, then again while a vendor window is open or when you enter a town; the critical lines stay.
- **Pet:**
  - Missing or dead pet in combat. A low or far pet shows on the pet frame (Pet Health Cue), not as a warning line.
  - Feed Pet reminder (content and unhappy); quiet while Pet Happiness Bar Color shows happiness, or while the Pet Food Button's Hunger Glow lights (a glow style picked and food your pet eats in your bags).
  - No or low pet food: it shows for a few seconds, then again while a vendor window is open, when you enter a town, or when you run out. No Pet Food stays while the Pet Food Button is off. While the warning is on, the Pet Food Button count turns gold below your amount and orange at zero.
- **Combat:**
  - Cheetah / Pack in combat.
  - Frenzy: Tranquilizing Shot (only when the client lets addons read the Frenzy in combat; a hidden aura stays quiet). Kept until boss Frenzy effects are checked in combat.
  - Unspent talent points.
- **Error line:**
  - **Top Alert Lane:** the red game error line moves into the warning lane, enlarged to match, with a position and a preview eye.
  - **Hide Error Types** (Warnings > WARNING LANES, every class): tick the kinds of red error line to hide, with their voice; nothing ticked by default. Offered today: Not Ready ("Spell is not ready yet"); Out of Range, Not Enough Power, Target Too Close and No Target join once a probe shows their error types carry nothing else. Greyed, with the reason, while Ellesmere's Hide Error Messages (Quality of Life) is on, since that option already hides these errors.
  - **Hide Errors A Warning Shows**. The two share one switch, so neither shows an error the other hides. They share it with Ellesmere's Hide Error Messages too, and like it they only ever switch an error off: an error you stop hiding shows again at once, in Blizzard's red with its voice, until the next load.
- **Combat Warnings Above Character:** act-now warnings move above you in combat; height adjustable.
- **Sounds:** separate act-now and other warning sounds.
- **Colors:** act-now and caution swatches.
- **Reset Warning Lanes** (confirmed) restores both lanes, the warning sounds, the warning colors and the hidden error types.
- **Reset Hunter Warnings** (other classes: Reset Warnings; warlocks also Reset Pet Warnings) restores thresholds, cog options, lanes and sounds. Which warnings are on stays as you set it.

### Hunter cues (Hunter page > Cues), each on its own switch

- **Feign Death:** Resisted, and a countdown before Forever's 6-minute limit (start time in the cog).
- **Growl:** a reminder in groups, and optionally when it is off while solo.
- **Tracking:** with Improved Tracking, names the Track spell for your target's type. It shows "+N%" only when the talent rank can be read (1% per rank); otherwise no number.
- **Pet Idle:** in combat, your pet has had no target for 1.5 seconds.
- **Mongoose Bite / Counterattack Glow:** their buttons glow, in your Action Bars Proc Glow style, while usable. Off by default; the Recommended Hunter Set turns it on.
- **Hunter's Mark** missing on elites, rare elites and bosses, out of combat; quiet while Next Shot shows the Mark on its centre icon.
- **Trueshot Aura** missing (with the talent).
- **Rapid Killing** proc shown, out of combat (to open the next pull with it).
- **Not Shooting:** in combat, in shooting range with Auto Shot off for the set time.
- Stop Attack On Your CC and Trap Broken were retired: your crowd control on the target is hidden from addons in combat, so they could never show.
- **Stop Attacking Mark** (off by default; built, unverified in the client): while your Freezing Trap or Scatter Shot holds your target, a mark with the spell's icon sits on the target frame, so you know not to attack it; it pulses while you Auto Shot or melee the target and disappears the moment the effect breaks or ends. It works in combat because the game draws it (a Blizzard aura container), not our code. Cog: Mark Size; swatch: Held Color; **Pulse While Attacking** is its own switch (Reduce Motion keeps the mark still). The eye shows a sample on a mini target bar in the page header.
- **Beast tooltip:** family, attack speed (fast in gold) and whether the beast's level allows taming.
- **Reset Hunter Cues** (warlocks: Reset Pet Cues) restores the cue timers, cog options, lanes and sounds, the mark size and the held color. Which cues are on, and Pulse While Attacking, stay as you set them.
- **Next Shot Advisor** (Hunter > Cues > Next Shot): lights the hunter button to press next. Opener: Hunter's Mark first on a new target, the aspect your Aspect Element asks for, and (on the centre icon) sending your pet in. Then Serpent Sting when it pays at your ranks (never rank 1; Long Fights Only by default), Summon Hawk while fewer than two of your hawks are out, Arcane Shot, and Aimed Shot or Multi-Shot only when the cast ends before your next Auto Shot. Nothing lit means Auto Shot is doing the work. Shown with Blizzard's suggestion ring (where the client has it) or an Ellesmere glow style, on the button, on one centre icon (Unlock Mode), or both; a proc or pet glow always wins a shared button. It never sees target health, mana or auras in combat; a secret or unknown value skips the rule. Off by default; one Reset; header eye. Also, each off by default: **Melee Mode** In Melee (Hunter > Cues > Melee and Threat) picks the melee strike when the target is in your swing range (Raptor Strike for the next swing, Intimidation when the mob is on you, Lacerate on longer fights, Summon Hawk with a free slot) and Summon Hawk or Intimidation between 5 and 8 yards, never asking you to step in or out; **Threat Guard** keeps Aimed Shot and Multi-Shot unlit while your pet tanks and your threat nears pulling it (or cannot be read); **Proc Queue** puts Mongoose Bite and Counterattack first in melee once a dodge or parry makes them usable (not when mana returns); **Expected Damage** draws a bar under the centre icon with a tick for the other shot where damage decided the pick; **Weave Margin** sets how early a cast-time shot must end before the next Auto Shot. On the centre icon only, each off by default (Hunter > Cues > Center Icon): **Queue Length** 2 or 3 adds smaller, dimmer icons after the pick for what is likely next (the button highlight stays on the one pick); **Show Auto Shot** puts the next Auto Shot in that order, filling up towards the shot and edged in the Auto Shot Color while it aims or is late (instant shots before it, Aimed Shot and Multi-Shot only after it; it stands down, greyed with your choice kept, while Hunter Swing States or Cursor Swing Rings already shows your Auto Shot); a small grey Hunter's Mark in front means the advisor cannot tell whether the target is marked (in a group, after a reload in a fight, or when the aura cannot be read), never lit; solo, a new target without your Mark is still lit. The centre icon now defaults to the right of the character (170, 0).

### Leveling helpers (Warnings > Leveling, and where noted)

- **Leveling page header:** one sample at the top of Warnings > Leveling: the Loot Left Behind warning as it shows in game (darkened with "Disabled" while Loot Left Behind is off). The eyes on the page add their own samples to it, never to the screen: the Loot Left Behind Window toasts, the New Spells cue, the Profession Cap Cue, the Weapon Skill Cue and the Release / Revive countdowns. It repaints as you change a setting, grows and shrinks with the samples shown, and clicking a sample scrolls to its setting.
- **Breath, fatigue and Feign Death bars** (General > Mirror Bars) skinned in the Ellesmere style, a color each.
- **Loot Left Behind:** when a loot window closes with items in it, lists them in chat, warns, and says if your bags are full. Rarity threshold.
- **Loot Left Behind Window** (Warnings > Leveling > Loot Window, needs Loot Left Behind; off by default): each useful item you left in a loot window shows as a toast (icon, quality-colored name, count) in the Loot Feed look, newest on top, at the top left of the screen (move it in Unlock Mode). Each toast glides in and stays for its own Display Time (2-120 seconds, 30 by default), then fades; Keep Until Hovered keeps a toast until you have hovered it once. Hovering a toast holds it and shows the item tooltip; right-click dismisses it; shift-click links the item. Useful Items (on with the window) adds bags, quivers, food, potions, trade goods, reagents, ammo, recipes and keys of Common quality and up below Loot Left Behind From; grey items never show unless the threshold is Poor, and quest items never show. Only With Full Bags (off by default) keeps it to loot windows closed with full bags. Style: Accent Bar (default; Accent Bar Width in its cog), Box or Loot Toast. Max Rows (the wheel scrolls the rest), Width (240 by default), Row Height, Text Size, Background with its color, Border Size with its color and Corner Radius (Box). A preview eye adds three sample toasts to the page header. Reset Loot Window.
- **Loot Highlights** (Warnings > Leveling > Loot Highlights; off by default): a small colored square at the top left of an item icon in the loot window and on Loot Left Behind toasts, for what is worth a bag slot beyond its quality color: a bag worth having (any bag while a bag slot is empty, then only a bigger one; a hunter's first quiver or ammo pouch, a warlock's first soul bag), a recipe, a potion, elixir, flask, scroll or bandage, or a trade good (cloth, leather, ore, herbs, meat). Grey items, quest items, plain white weapons and armor and currencies get no square, and quality gets no second mark because the game, Ellesmere and the toast edge already show it. Show On (Loot Window, Loot Left Behind), Categories, Tag Colors (cyan, magenta, copper, indigo), Tag Size (6-16 pixels, 10 by default) and Tag Opacity, with a preview eye that draws four sample items on the header and Reset Loot Highlights. A bag whose size the game does not tell is not tagged when all four bag slots are full.
- **Junk Items link** (Warnings > Leveling > Leveling Helpers): one link to Ellesmere's Junk Items section (Forever Essentials > General), which lists your cheapest junk and deletes it on Ctrl + Left Click. It shows only while Forever Essentials is loaded; no setting.
- **Target Range Fade** (Unit Frames > Frame Cues): the target frame fades while the target is out of range. Opacity in the cog, and a preview eye.
- **Target Quest Mark** (Unit Frames > Frame Cues > Target Quest Mark; off by default): a quest-yellow "!" outside a corner of Ellesmere's target frame while your target is a mob you still need for a quest. Choose Quest Marker, Quest Marker and Count (the progress beside it, such as "2/6", when the game gives readable numbers) or Count Only (the "!" when there is no count). A finished objective, a quest you are not on, or anything the game does not say clearly shows nothing. Open world only, unless Ellesmere's nameplate Show In Instances is on. Size, Opacity, color, and corner (Top Right, Top Left, Right, Left) with X / Y offsets; the Frame Cues header shows it while it shows Target. Needs Ellesmere's own target frame. Reset Target Quest Mark.
- **Close Bags Opened By NPCs** when a vendor, mailbox, auction house or trade window closes.
- **Gathering Tracking Reminder** (Warnings > Cues): names Find Herbs or Find Minerals when no tracking is on.
- **Profession Cap Cue** (Warnings > Leveling > Professions, off by default): the moment a profession's own skill reaches the cap your current training allows, a short caution-gold cue on the warning lane, for example "Mining 75/75: At current cap". Once per rank and cap per session; a cap you already had when you logged in, reloaded or turned it on stays quiet, and so do temporary bonuses. It never says where or whether a higher rank can be trained. In combat it waits until combat ends. Unknown or unreadable skills show nothing. Cue Hold Time (3-30 seconds, 8 by default) and Sound (None by default) in the cog, Profession Cue Color on the row, and a preview eye that adds the cue to the page header. Include Secondary Skills (Cooking, First Aid, Fishing) is shown greyed until the in-game secondary skill checks. Profession Blocks opens Ellesmere's DataBars page, whose Professions blocks show each rank and cap on a bar (only while DataBars is loaded). Reset Professions.
- **Weapon Skill Cue** (Warnings > Leveling > Weapon Skill, off by default): when the weapon in your hands (main hand, off-hand weapon, ranged slot; Feral Combat while a druid is shapeshifted) has a skill far below its cap, one short caution-gold cue on the warning lane, for example "Bows 40/150: Behind"; several behind weapons share one cue. It checks when you change weapons or forms, level up or log in, and says it at most once per weapon skill per session. A weapon type you have never used (skill 1) stays quiet, and so do temporary bonuses. In combat it waits until combat ends. Unknown or unreadable skills show nothing. Behind By (10-100 points, 25 by default), Cue Hold Time (3-30 seconds, 8 by default) and Sound (None by default) in the cog, Weapon Skill Cue Color on the row, and a preview eye that adds the cue to the page header. Reset Weapon Skill.
- **Reputation Follows** (Warnings > Leveling > Reputation Follows, off by default): the reputation bar follows the zone you are in. Inside Felwood and Winterspring (Timbermaw Hold), the Plaguelands, Stratholme and Scholomance (Argent Dawn), Silithus and Ruins of Ahn'Qiraj (Cenarion Circle), Searing Gorge and Blackrock Depths (Thorium Brotherhood), Molten Core, Zul'Gurub, Temple of Ahn'Qiraj and the battlegrounds, the listed faction is watched; Return To My Choice watches the faction you picked yourself again when you leave. A switch asked in combat waits for combat to end. Zone Only is what ships; On Gain and Zone, Then Gain wait on an in-game check.
- **Resurrection** (Warnings > Leveling > Resurrection), three separate switches, all off by default, never on Hardcore characters; holding Shift cancels:
  - **Release Spirit:** after you die in the open world, "Release 3, 2, 1" on the warning lane, then your spirit is released. Never in an instance, while PvP-flagged, in a group (unless Allow in Groups), or while a soulstone, Reincarnation or a resurrection offer is available. Release Delay 1-10 seconds (3 by default).
  - **Retrieve Corpse:** when your ghost reaches your corpse, waits for the corpse delay, shows "Revive 3, 2, 1", then revives you. Never while PvP-flagged, or in a group (unless Allow in Groups, in the cog).
  - Both countdowns share one Countdown Color (a swatch on each row); each preview eye adds its countdown sample to the page header.
  - **Accept Resurrections:** accepts a resurrection from a group member who is out of combat, once the delay has ended. Accept From Anyone in the cog. Stands down while Leatrix Plus is loaded.
  - Reset Resurrection.

### Unit frames (Unit Frames > Frame Cues)

- **Health and resource colors:**
  - Health numbers warn at 50% (sunflower gold), 25% and critical, each with its own swatch. Ellesmere's own health colors warn on the fill.
  - Neutral mobs use the same sunflower gold `#E0A526` (it replaced the older olive gold; a neutral you picked yourself stays).
  - Resource bar and text colors.
  - Readable colored fills and a dark mode health line.
- **Text:**
  - Player resource text format. (Align Power and Health Text is retired: Ellesmere's text X / Y offsets do it.)
  - **Health and resource text slots** (Resource Bars > Text Slots): left, center and right content on both bars, each with its own color, size, outline and position.
  - **Power Text Order:** Percent First ("% | Value") per frame, with Apply To; Ellesmere's own Power Bar rows style the text.
- **Combat and status icons:**
  - The combat indicator's style, color and position are Ellesmere's own (a colorable Square among them): one link row opens Unit Frames > Main Frames > Extras. The White Block and Status Icons on Frame Edge are retired.
  - A sunflower-gold target-of-target bar when the target is attacking you (green when it is attacking your pet).
- **Combat feedback:**
  - **Flee Mark:** a mark at 20% on the target bar where an NPC may run; learns each creature that runs.
  - **Loot Icon Replaces 0%** on lootable or skinnable corpses, with size, opacity and position.
- **Execute Mark** (warrior, paladin, rogue, priest, warlock): a line on the target health bar at your Forever execute threshold, with color, thickness, outline, height, opacity, an optional glow and a preview eye.
- **Drain Soul Mark** (warlock, off by default): a second line on your hostile target's health bar (25% by default) showing where to start Drain Soul so the kill gives a Soul Shard, once you know Drain Soul and while your shards are below Class Supplies' Low Soul Shards Below (or always). Works without the Execute Mark, with its own color (the warlock class color), thickness, outline, height, opacity, glow, preview eye and Reset; the Frame Cues header draws it.
- **PvP Flag Timer:** the time left on your PvP flag near the player frame (Blizzard's frame shows it on Forever; Ellesmere's does not).
- A live sample of the player, target, dead target and pet frames at the top of the page.
  - **Damage Flash and Instant Health Feedback:** lost health drains in red while the real fill updates at once. The unit frame and nameplate flashes are set here, side by side, each with its own toggle, color, cog and Reset; Apply To copies one to the other.

### Nameplates

- **Pet edge:** green when an enemy is attacking your pet, with a color. (The gold on-you edge is retired: Ellesmere's Threat Colors mark it, and Attacking You At Full keeps that plate at full opacity.)
- **Nameplate Glows:** pet edge, target range and range mark glows in Ellesmere's glow styles.
- **Icons:** loot icons, skinning icons (ready or not) with size, opacity and position, extra combat icons (beside engaged plates and above the center HUD, which moves in Ellesmere Unlock Mode as Center HUD). (The Object Interact Icon and Soft-Target Sword Icons rows are retired, audits A25 and A21: they only switched the game's own settings.)
- **Class Icons** on enemy player nameplates (off by default).
- **Enemy Abilities** (Nameplates > Display > Enemy Abilities, off by default): the moment an enemy uses an ability, its icon pops in beside their nameplate with a sweep for their global cooldown (1.5 s, 1 s for rogues; an estimate, since the game does not say which spells trigger it). Icons Shown keeps the last 1 to 4, older ones sliding outward and dimming; Show For sets how long each stays. Show On: Target Only, Enemy Players or All Enemies (hostile NPCs too). Ability Position: Top Right, Right, Left or Below (14 px under the bar, where Ellesmere's cast bar can cover it during a cast), with X and Y offsets; it moves outward past Class Icons and the combat icon on the same side. GCD Sweep and Show Spell Name are switches; Reduce Companion Motion drops the pop and the slide. It needs the enemy's nameplate and shows only what the game reports to addons; a hunter's Auto Shot may show when the game hides which spell it was. Ellesmere's cast bar still shows casts in progress. A header eye shows a sample strip.
- **Hostile Player Alert** (Nameplates > Display > Hostile Player Alert, off by default): when the nameplate of a player who can attack you appears, one sound (Alarm), a line pulse along the top and bottom of the screen and two pulses round that player's plate (Pulse: Screen Edge, Nameplate or Both; Alert Color; Pulse Opacity). Once per player per Repeat After (120 s); players arriving within 10 s of an alert get only their plate pulse. Silent while resting, on a flight, dead, in instances and in sanctuaries. Stealthed players have no plate, and Ellesmere's Hide Enemy Nameplates out of Combat stops it out of combat (the toggle's tooltip warns). A header eye shows it on the live sample.
- **Danger Mob Alert** (Nameplates > Display > Danger Mob Alert, off by default): when the nameplate of a mob that can kill you appears (a skull, a world boss, or a mob Levels Above you, 3 by default), one sound (Raid Warning), a line pulse along the top and bottom of the screen and two pulses round that mob's plate, in danger red (Pulse: Screen Edge, Nameplate or Both; Alert Color; Pulse Opacity; Sound). Elites below that level: Off, Plate Pulse (their plate only, no sound) or Full Alert. Rares count only through the level rule. The same mob alerts again only after Repeat After (the master's cog, 300 s by default); when the game hides which mob is which, Repeat After is instead the time before the next loud alert for any danger mob. One loud alert per 10 s window, shared with Hostile Player Alert. Silent while resting, on a flight, dead, in instances and in sanctuaries. Ellesmere's Hide Enemy Nameplates out of Combat stops it out of combat (the toggle's tooltip warns). A header eye shows it on the live sample. Reset Danger Mob Alert keeps it on or off.
- **Smooth Cue Fades** for guide and raid markers, with a marker opacity.
- **Damage Flash** on nameplates: set beside the unit frame one (Unit Frames > Frame Cues); a link row on Nameplate Cues opens it.
- **Mob Rarity:**
  - Elite and rare level markers and gold / silver level colors.
  - Native elite / rare badges with size and position; a skull for skull-ranked mobs.
  - The quest count beside the bar corner, with its color.
  - A level format such as 13E, 13R, 13RE.
- A live sample of three plates at the top of the page. Nameplate work sleeps completely while none of these options are on.

### Action bars

- **XP Text** (Action Bars > XP Bar), on Ellesmere's XP bar or Blizzard's:
  - Left, center and right slots: XP to level or % to level (right: XP to level by default). On Blizzard's bar also XP this level, % this level, level max and rested.
  - Kills To Level: about how many kills like your last ten you still need (`~14 kills`), from the XP gains that arrive in or just after a fight, with the rested pool counted; a quest turn-in of the same XP is left out. Nothing shows until a kill has been seen this session.
  - Full, rounded or Ellesmere number format; each slot on, above or below the bar, with offsets.
  - Current, Current %, Current / Max and Rested are Ellesmere's own XP bar text (the XP Bar Text link row opens it); the rest of the XP bar is Ellesmere's own too.
  - On Ellesmere's XP bar the slots take Ellesmere's own XP text look: its font, outline, shadow, Text Size, white and Text Background, and its number and percent format; Text Size, Outline and XP Text Color then apply on Blizzard's bar only.
- **Key Press and Action History:**
  - Flash Every Action Press (opacity, duration).
  - **Recent Action History:**
    - a movable strip of what you pressed, with keys;
    - count, size, spacing, zoom, direction, idle hide and opacities;
    - key presses or successful casts, fold repeats, mouse clicks;
    - mouse side-button labels (Naga Button Labels, shown once a keybind setup hands its side-button map over; none by default); a preview eye.
- **Key Labels And Menu:**
  - Keyboard-First Key Labels: the keyboard key wins over a mouse side-button output (SG, not SF12) once a keybind setup hands over which keys its side buttons send (none by default); Ins and Del shortened.
  - Menu And Bags Visibility is retired: a link row opens Ellesmere's own Micro Menu and Bag Bar Visibility, and a Restore button (shown only while a restore point exists) puts back, once, the visibility the old option captured.
  - The modern micro menu and bag slot look is retired: a link row opens Ellesmere's own Micro Menu Skin and Bag Bar Skin. Nothing of ours restyles those buttons or Ellesmere's XP bar any more.
- **Bars page header** (every class): one of your action buttons and a Cooldown Manager icon side by side, each with its key exactly as it reads on your bars (font, color and place included), so switching Keyboard-First Key Labels on, or a Cooldown Key Labels change, shows at the top at once. The button is one that holds the icon's spell, preferring one bound to both a keyboard key and a Naga button; for a hunter the icon is the Shared Cooldown Split sample. A key that is hidden in play (Ellesmere's Show Keybind off) is hidden here too. After Keyboard-First is switched off, the button keeps its keyboard key until Ellesmere next redraws its labels, here as on the bar. Clicking a part scrolls to its setting.

### Cooldown Manager

- **Manual key labels** on cooldown icons: `/fhkcdm label <spell> = <text>`. Bindings never change.
- **Shared Cooldown Split** (hunters for now; Action Bars > Bars > Shared Cooldowns; off by default): on a Cooldown Manager icon whose spell shares its cooldown with another spell you know, half of the icon (right or left) shows that spell, so one icon and its own sweep stand for both: Arcane Shot / Summon Hawk, Aimed Shot / Multi-Shot, Immolation / Explosive Trap, Freezing / Frost Trap. The half follows the icon's zoom, shape, tint, desaturation and hiding (Ellesmere's cooling-only setting included); a divider line with its color and width, and Partner Opacity. The Bars page header shows it on its Cooldown Manager icon, with the host spell's key. No cooldown is read.

### Quest tracker and quest log (Quests)

- **Objective Colors** (Quests > Quest Tracker > Objective Colors; off by default): each quest objective in the tracker shows its progress by color. Not Started is white (0/8, a step such as "Speak to ...", and Ready for turn-in), In Progress is a pale gold (at least one counted), Done is dim. Failed stays Blizzard's red. Each color has its own swatch (State Colors); the header shows a sample quest that repaints as you change them, in your Ellesmere title and header colors. A link opens Ellesmere's own Quest Tracker colors (titles, headers, the line). Reset Objective Colors. Once an Ellesmere release with Color Objectives by Progress is installed, this steps aside: the section is one link row to Ellesmere's option, and Quest Log Colors' Objective Colors button opens it too.
- **Quest Log Colors** (Quests > Quest Log > Quest Log Colors; off by default): the world map's quest log without the wall of yellow. Quest names are white with a thin mark at the row's edge in the game's own difficulty color (Difficulty Shown As: Edge Mark; the mark follows the map's Quest Difficulty filter, and Edge Mark Width sets it to 1, 2 or 3 pixels), or keep their difficulty color (Title Color). A finished quest's name is pale gold (Ready to Turn In) with no mark. Objective lines, in the list and in an open quest, use the tracker's Objective Colors, and a finished objective in an open quest is dim. Zone headers and an open quest's headings (Description, Objectives, Rewards) are a quiet grey; the hover glow is grey instead of yellow. Each color has its own swatch (Title Colors, Header Colors); the header shows a sample quest log that repaints as you change them. The NPC quest window is not changed. Reset Quest Log Colors.

### Look and feel (General)

- **Forever Theme Presets:** no preset is left. Colored and Dark were retired and Afterglow later: a link row opens Ellesmere's Global Settings > Colors (Dark Mode, darkening, class and power colors). A profile still on Colored, Dark or Afterglow keeps its colors and gets Restore Original Look, once.
  - Strong outlines, pixel icon edges, a health / power separator; readable colored fills only on a profile still on the retired Colored preset. All four act only while the profile still carries a retired preset (Restore Original Look turns them off with it).
- **Global Element Opacity** (General > Style > Element Opacity): one Opacity (40 to 100) for Ellesmere's unit frames, resource bars and action bars together; the Elements dropdown picks which of the three it covers (all three by default). Ellesmere's own fades (Fade Out of Combat, mouseover, range) still work and get lighter with it. Full in Combat makes everything solid in a fight; everything is solid while Unlock Mode is open; off puts everything back as it was. Reset Element Opacity.
- **Dim in Combat** (General > Style > Dim In Combat): the elements you do not need in a fight turn see-through while you are in combat and come back when it ends. Ellesmere Elements picks the XP & Reputation Bars, Micro Menu and Bag Bar (end caps included), Minimap, Quest Tracker and Pet Bar (the minimap and pet bar are off by default); Refinements Elements picks Action History and, for hunters and warlocks, the Pet XP Bar. Combat Opacity (20 to 90, default 30) sets how solid they are; each list's cog gives a member its own (the minimap starts at 60). It multiplies Ellesmere's own fades and Element Opacity; a dimmed element still takes clicks, the minimap's blips stay bright, and everything is solid while Unlock Mode is open. Reset Dim in Combat.
  - Not covered in this version: 3D portraits (the game does not pass opacity to them), player aura bars, the class power bar, the cast, GCD, totem and swing bars, the cooldown manager, nameplates, the minimap, chat, raid frames and the Companion's own elements.
- **Forever Motion:**
  - Reduce Motion: one switch that steadies every Forever Refinements animation.
- **Audio Device On Data Bars:** the sound output device on an Ellesmere data bar, short or full name, with the device list in its tooltip (display only).
- **Hunter Colors** (Hunter page > Warnings > Hunter Colors):
  - Shooting, melee, cast, retry, danger and caution: the shared colors behind every cue.
  - Every other cue color sits in its own section with a Reset.
- **House style** (no setting): the Companion's own elements follow Ellesmere's look. One red only for danger ("bags full" is caution gold); one Disabled overlay on every header preview; the Pet Health Cue edge and marks and the Loot Left Behind Window icon frames are drawn in real pixels on Ellesmere's pixel border (Edge Size now means pixels, default 3); hostile samples in the previews take your Ellesmere hostile color; header previews carry no captions, each sample shows its state itself (a faded plate is drawn faded, the hovered elite takes your Ellesmere hover highlight, and the Range Cues half of the Hunter > Aspects & Range header shows only while Range Text is on); the Beast tooltip and Talent Planner golds follow your Caution color, and the planner legend names states (Maxed, Planned, Learned), not colors.

### Class kits (every class; each feature off until you turn it on)

- **Class page:** named after your class, holding its features in tabs: **Class Kit** (and **Pet** for warlocks); hunters have Aspects & Range, Cues, Auras, Warnings and Pet.
- **Recommended Set** (Class Kit > Recommended, every class but the hunter, who has the Recommended Hunter Set; General > General > Quick Setup takes you there): one card. **Turn On Recommended Set** turns on the leveling basics (Unspent Talent Warning, New Spell Alerts, Top Alert Lane, Combat Warnings Above Character, Range Indicator, Facing Failure Cue, Auto Attack Indicators, Hostile Player Alert with its alarm sound) plus the class helpers most players of your class want; then the card reads **Undo Recommended Set**, which puts back exactly what it changed, per profile. The same lists for everyone; nothing that spends gold or acts for you, and no row with an open Forever finding.
  - Warrior: Wrong Stance Cue, Reactive Ability Glow, Stance Mismatch Hint, Execute Mark, Swing States, Low Ammo Warning.
  - Paladin: Class Buff Bar, Missing / Expiring Cues, Class Supplies, Swing States.
  - Rogue: Stealth First Cue, Must Be Behind Cue, Stealth Opener Cue, Riposte Glow, Behind Indicator, Class Supplies, Swing States, Low Ammo Warning.
  - Priest: the basics only. Shaman: Class Supplies, Totems Left Behind. Mage: Class Buff Bar, Missing / Expiring Cues, Class Supplies.
  - Warlock: Class Buff Bar, Missing / Expiring Cues, Class Supplies, Soul Bag Full Warning, Missing / Dead Pet Warning, Pet On Passive Warning, Pet Idle Cue, Execute Mark, Pet Missing Glow (Match Action Bars, unless you picked a style).
  - Druid: Class Buff Bar, Missing / Expiring Cues, Prowl First Cue, Leave Form Cue, Must Be Behind Cue, Prowl Opener Cue, Behind Indicator.
- **Class Buffs** (Class Kit > Class Buffs): click-to-cast buttons for:
  - paladin auras, seals and blessings (preferred blessing; NO SEAL only while you auto-attack, with a short grace after Judgement; a seal's time also shows in combat, drawn by the client), and Salvation (off until you turn it on; it stacks with a blessing since client 70425, so it never counts as one; Mass Salvation or another paladin's copy counts; right click removes it);
  - priest Inner Fire (its charges and time also show in combat, drawn by the client), Fortitude and Shadowform (out of combat only), and Divine Spirit (off until you turn it on; another priest's copy or Prayer of Spirit counts);
  - mage armors and Intellect;
  - warlock armor, and Soul Link (off until you turn it on; it asks only while your Imp, Voidwalker, Succubus, Incubus or Felhunter is out);
  - shaman shields with charges (the charges and time also show in combat, drawn by the client; the Low cue waits for a readable aura, so it never guesses in a fight; quiet in Ghost Wolf);
  - druid Mark and Thorns (caster form; Omen of Clarity is passive on Forever);
  - warrior Battle Shout (a recast in combat counts).

  Every rank is matched by name. The current buff is highlighted, and a Missing Buff Glow can mark the button; a missing buff's icon pulses once, then keeps its edge. Missing and expiring warnings are quiet while dead, mounted, on a taxi or resting (your choice). With Leave Raid Buffs To Ellesmere (Fortitude, Intellect, Mark, Battle Shout), only the missing warning stands down in instances, where Ellesmere reminds you once the buff is gone; the expiring warning stays. In a group, the same switch also stands down the missing warning for Fortitude, Divine Spirit, Mark and Thorns while Ellesmere's Raid Frames show them as Missing Buffs; the expiring warning stays, and solo nothing changes. Blessings keep their missing warning in a group. Missing Buffs draws nothing when it is off in Ellesmere (Raid Frames > Indicators), when that buff is unchecked there, for Thorns on others while Thorns Only on Tank is on, or on your own frame while Party > Hide Self is on: turn Leave Raid Buffs To Ellesmere off to keep the missing warning in a group then.
- **Weapon Enchants** is retired (F4 cut, 2026-10-17): Class Kit > Weapon Enchants (hunters: Auras > Weapon Enchants) holds one row, Weapon Enchant Timers, which opens Ellesmere's Player Aura Bars (the time left and charges of your enchants, poisons and imbues). Weapon reminders with an item pick and charge minimums: ToppedOff Forever.
  - Druids: quiet in Cat and Bear Form (no warning or glow; an applied stone or oil keeps its active color).
- **Class Supplies** (Class Kit > Class Supplies): counts for shards, healthstones, soulstones, Ankh, powders, conjured water, food and gems, runes, symbols, candles and seeds.
  - Click to create stones and conjures.
  - Soul bag full, and a Soulstone-on-someone timer.
  - Smart warnings: a bought reagent is named only at a vendor that sells it ("Buy Flash Powder here"). Each reagent has its own Warn Below.
  - **Poison Reagents** (rogue, off by default): one list of the reagents your known poison recipes use (Empty, Leaded and Crystal Vial, Dust of Decay, Essence of Pain, Deathweed, Dust of Deterioration, Essence of Agony); tick the ones to count, with one Reagent Warn Below for all of them.
- **Behind Indicator** (Class Kit, rogue and druid): two colors, behind or in front of your target, with an In Front glow and bar styling.
  - The evidence is the target targeting you, the "must be behind" error, and a Backstab or Shred landing.
  - A stunned target reads unknown, not in front.
- **Energy Tick** (Class Kit, rogue and cat druid): a spark for the next energy tick, with bar styling.
- **Banked Cat Energy** (Class Kit, druid, off by default): out of Cat Form, a thin bar under your power bar fills over 10 seconds: the energy Forever's Furor banks for your next Cat Form (full 10 seconds after you leave Cat at every rank). Its right edge lights when full; Show Number adds +N once your Furor rank is known; Show In Bear Form keeps it empty above the power bar in Bear (Bear spends the bank). It shows the guaranteed time part only (energy cannot be read). Its own colors, size, look, preview eye, Unlock Mode position and Reset.
- **Class Cues** (Class Kit > Class Cues):
  - Stealth or Prowl First, Must Be Behind, Leave Form, and the warrior stance you need.
  - A stealth opener.
  - Reactive glows: Overpower, Revenge, Execute, Victory Rush, Riposte.
  - A stance hint (after a dodge, parry or block, or while Execute can be used on your target), never telling a grouped tank to leave Defensive.
  - Slice and Dice missing or expiring; **Venom** missing or expiring (rogue, Forever).
  - **Judgement Cue** (paladin): your Judgement on the target about to run out, or gone in combat.
  - **Undead And Demon Glow** (paladin, off by default): while your hostile target is Undead or a Demon, Exorcism, Turn Undead (Undead only) and Holy Wrath glow on your action bars when you can cast them (the game shows them usable on every mob). One box per spell in the cog, a preview eye, and the shared Glow Style row. An unreadable creature type stays dark.
  - **Totems Left Behind** (shaman, off by default): out of combat, when a buff totem of yours is still down but its effect no longer reaches you, the warning lane names it ("STRENGTH OF EARTH BEHIND", or "TOTEMS BEHIND" for two or more) after 2 seconds. Optional Re-Drop Warning (0-120 s, off by default) names a buff totem you are in reach of when it is about to run out, and an optional **Totemic Recall Glow** lights Totemic Recall while a totem is behind, with its own glow style. Quiet in combat (totems cannot be read then). Color, lane and sound in the row, a preview eye, and reset by Reset Class Cues. Totemic Recall Glow also lights the Recall button on Blizzard's call totem bar.
  - **Forever Proc Glow:** your action button glows on a WoW Forever proc: Cutthroat (Ambush), Maelstrom Weapon (Lightning Bolt), Heating Up (Pyroblast), Fingers of Frost (Ice Lance), Missile Barrage (Arcane Missiles), Nightfall (Shadow Bolt), Decimation (Soul Fire), Infusion of Light (Holy Light) and Eclipse (Starfire). One switch per proc. Fingers of Frost lights out of combat only. In a fight the aura is unreadable; the engine can read the empowered spell's own cast time or cost instead (route 0, CN-02R), but every such row is switched off until the in-combat probe (SR-P3) confirms it.
- **New Spells** (Warnings > Leveling > New Spells): on level-up, at login and on a Poisons skill-up, "New: Instant Poison III" or "N new spells at your trainer". Its preview eye adds the cue to the page header, in its color, with no sound. **Next Training Cost** (off by default, beside Clear Ignore List; it hides with New Spell Alerts and greys while List New Spells In Chat is off) ends the chat list, and your visit to a class trainer, with "Next training: level 14, about 1g 40s (3 spells)." from the prices your trainer showed you (kept per character; "at least" when some are not priced yet; no price before a visit lists them). Built E2, unverified (probe PNSA1-1).
  - Mage teleports count at the portal trainer.
  - An ignore list; at a trainer, how many you can afford.
  - Data from Forever's own client tables.
- **Vendor Restock** (Warnings > Vendor & Training > Vendor Restock), with one budget per visit (repair bill first, Max Spend Per Visit) and one chat line. Shift skips a visit. Categories:
  - **Ammo:** the highest tier you can use (or Highest Common Tier); Fill Quiver by default; buys only 200 just before better ammo unlocks.
  - **Food**, and **Drink** for mana users. Never for a mage who conjures unless you choose Buy Anyway; water from a party mage counts.
  - **Class Reagents** up to Keep. Thieves' Tools is bought once. Rogues tick poison reagents in one Buy Poison Reagents list, with one Keep and Warn Below for all of them.
  - **Pet Food:** never eats your own food; works with the pet dismissed.
- **Pets** (hunters and warlocks; warlocks see demon wording on their Pet tab):
  - Pet On Passive.
  - Missing / Dead Pet out of combat; warlocks see Summon Demon, quiet after Demonic Sacrifice unless they have Demonic Pact.
  - Pet level notice, Pet Idle.
- **Training** (Warnings > Vendor & Training > Training):
  - **Auto Train:** trains at your class trainer, upgrades first. Weapon masters and new professions are left to you.
  - **Talent Planner** (`/fhktalentplan`): plan your talents by level on the real talent grid, in Ellesmere's style, and learn them in order.

### For other addons (no setting)

- **Account-wide store** (`FHKEllesmereNS.AccountStore`): when an addon or preset changes a game setting that every character shares (graphics and interact options, Ellesmere's options Window Scale, the Unit Frames Module Outline), the Companion remembers once per account the value it replaced and who changed it. Undo puts your own value back, never another character's, and never overwrites a change you made yourself since. Nothing changes until another addon or a Companion feature asks for it. Needs a full game restart the first time.

### Commands

- `/fhkeui`: companion commands.
- `/fhkpreview <scenario>`: show a preview state.
- `/fhkcdm`: cooldown labels.
- `/fhkopacity`: nameplate opacity layers under the mouse.
- `/fhkperf`: the companion's CPU use, from the game's profiler.
- Diagnostics: `/fhkfacing`, `/fhkprobe`, `/fhktalents`, `/fhkswingdebug`, `/fhktheme`.

---

## Forever Gear Companion (AutoGear replacement)

### Automation (each on its own switch)

- **Auto-Equip Upgrades** out of combat, up to a rarity you choose (Grey to Legendary). Higher rarities are still marked.
  - A slot you change by hand is left as you set it until your next level.
  - An item that fails twice, or whose bind prompt you decline, is left alone for the session.
- **Auto-Pick Quest Rewards:** the best upgrade, or the highest vendor value when nothing is one. Choices with non-gear items stay yours.
- **Auto-Roll on Loot:** Need on upgrades and Greed on the rest, each policy separate, with an optional roll-prompt confirm. Need follows the auto-equip rules; works in combat.
  - Roll etiquette: Minimum Need Gain, and Need Only My Armor Type and Main Stat.
  - **Non-Gear Loot Rolls:** Player Roll (default), Greed or Need, up to a rarity. Mounts, pets, recipes, quest items, keys and anything you can't use are always your roll.
  - Hold Shift as a quest reward window opens to choose yourself.
- **Levelling Mode:** automation runs at levels 1-59. From 60, Gear only marks.
- **Bags and ammo:**
  - Empty bag slots get bigger general bags, one each; occupied bags stay manual.
  - Better ammo for your ranged weapon goes in, including a new tier at the level it unlocks, once you have a real stack of it (200, or as many as you wear).
- **Bind on equip:** Auto-Equip Bind-on-Equip has its own **Bind on Equip Up To** rarity (default Uncommon). Auto-Confirm Bind Prompt confirms only the item Gear is equipping. Rarity choices are shown in their quality colors.
- **Profiles:** looks and scoring follow your Ellesmere profile. What Gear does by itself (Auto-Equip, Auto-Roll, Need and the confirmations) stays with each character, so an imported profile never turns it on.
- **Feedback:**
  - Ellesmere-style action pop-ups (equipped, quest reward, roll).
  - Upgrade Found cards with Equip and Never Equip. Duration and preview; Unlock Mode position.
  - **Pop-Ups page:** a live sample card; layout, scale, max cards, border style, text, title color (accent, class or custom), and pushed / highlight effects on the buttons.
  - Chat lines, and a Weapon Skill Maxed notice.
- **Applied weapon enchants:** poisons, shaman imbues, stones and oils are priced on the worn weapon and on each candidate at that weapon's speed, as if re-applied; the tooltip adds a line when the enchant is part of a score, and `/fhkgear item` shows procs per second for both weapons. Value Applied Weapon Enchants (Model page, on).
- **Count Banked Gear** (off by default): the bank is read while open; banked gear counts in the "best you own" comparison. Nothing is equipped from the bank.
- **AutoGear:** while it is enabled, Gear only marks; one button disables it.

### Scoring

- **Forever weapon rules:** Weaponmaster and Hack and Slash by weapon type, Ghostly Strike and Hemorrhage with daggers, Dual Wield Specialization off-hand damage, Two-Handed Weapon Specialization, and Holy Strike (percent of a normalized hit every 10 s, from Wowhead Forever spell data).
- **Hunter model** (default for Hunters): weights from your live character, using WoW Forever's stat conversions and your learned stat talents. It uses:
  - ranged attack power, crit, hit, haste;
  - weapon speed (through Aimed Shot), ammo type and weapon skill;
  - pet and talents.

  Tooltips show the DPS gain; `/fhkgear hunter` shows every input.
- **Stat weights:**
  - Built in per class and spec, with Levelling and Endgame phases (switching by level if you like).
  - Your own weights per spec and phase.
  - Pawn scale import (it asks first, names the Hunter model when its weights are in use, and lists any stat Gear skips), lossless sharing, reset to built-in. With Pawn installed, Pawn Compatibility (export as a Pawn scale) has its own PAWN section.
- **Score sources:** automatic, Hunter model, stat weights, or ForeverGear at levels 1-20 when that addon is installed.
- **Model assumptions:** comparison model, weapon preference, fight length, melee share, Use-effect availability, hits taken per second, target creature type, rating units and conversions.
- **Procs:** per-item proc rates (PPM or chance, internal cooldown); procs are counted as an expected value. Automation only uses estimated procs when you allow it.

### Markers

- A **tooltip score** line on gear.
- **Quest reward borders:** upgrade color, or greed color on the best vendor value. While Ellesmere's Most Valuable Reward is on, the vendor coin steps aside for Ellesmere's money bag; upgrade marks and Auto-Pick stay.
- **Bag upgrade icons** in Blizzard and Ellesmere bags (they step aside while Pawn's bag arrows are on); loot roll marks; character slot marks.
- **Appearance:** marker styles, color swatches, size, opacity and placement, with a live preview.

### Planner (Gear > Planner; off until you turn it on)

- **Best in Slot Planner:** a tab under the character window's side tabs opens a panel docked beside the window: your best item for each slot at your level (and up to 5 levels ahead), with its icon, colored name, key stats, how much better it is than what you wear, and where it comes from. Ranked only by Gear's own scores (the Hunter model for Hunters).
- **Candidates without an item scan:** your bags (and your bank while it is open) and the rewards of quests in your log; with **AtlasLoot Sources** on and AtlasLoot Forever installed, the dungeon and raid loot of the instances at your level, with the boss that drops it.
- **More sources (each off until you turn it on):** **Load AtlasLoot Tables** lets the planner load AtlasLoot's Crafting, World Epics and Factions tables when it opens (crafted items say whether you can make or learn them, reputation items name the standing); **Questie Sources** finds quest rewards you have not picked up, vendors and named-mob drops through QuestieDB's public API, each with its zone (white when it is your zone); **Auction House Prices** adds upgrades you browse at the Auction House with their price.
- **Recorded and Spyglass sources (each off until you turn it on):** **Record Item Sources** remembers, for your account, the quest rewards you are offered, the loot you see in dungeons and raids (with the boss, after a kill) and the gear vendors sell, so the planner names where an item comes from and lists it again at your level; **Recorded Sources** has **Forget**, which deletes them after you confirm. **Spyglass Sources** names dungeon, raid, quest, crafting and reputation sources from an installed Spyglass addon (it never shows drop chances and never adds items of its own).
- **Dungeons view:** the instances at your level and the next one, each with your best upgrades from it; click one to see them slot by slot.
- **Upgrades view:** every item that beats what you wear, grouped by slot, best first.
- **Slot picker:** click a slot for the best options for it (up to 40): your item pinned on top (both rings or trinkets for those slots), each option's score and how much better or worse it is (better in the upgrade color, worse in grey, never red), and where it comes from. Search inside the list, page through it with the arrows or the mouse wheel, sort by upgrade or level; Shift-click links an item. Select a row to **Add to Plan**, **Mark Acquired** (takes it out of your upgrade lists until you mark it not acquired) or **Clear Plan**.
- **Plan view:** your saved plan for every slot, with each item's difference from what you wear. **Auto-fill** plans the best upgrade for each slot under your filters (or keeps what you wear when nothing beats it), with Main Hand, Off Hand and Ranged choices and **Replace My Picks**; it never equips anything. **Clear Plan** asks first.
- **Character Slot Buttons:** a small button on each character window slot while the planner is open opens that slot's list.
- **Filters:** a drawer for sources, armour and weapon types, random suffixes, the other faction, items you own, Solo Only, **Hide Raids** and **Hide No Required Level**; it scrolls when it is long.
- **Display:** panel width, border, colors, opacity, text size and row colors, with a live preview; **Open With Character Window**; `/fhkgear planner` toggles it while the window is open.

### Look

- **House style:** Gear's windows follow Ellesmere's look. Buttons brighten on hover without changing color (your accent marks the selected view and the main action); unset planner and pop-up backgrounds take Ellesmere's panel tint; one grey for anything that is not an upgrade; caution text in WoW gold; Pixel Border markers are drawn in real pixels.

### Equipment rules

- Lock any slot, including each bag slot.
- **Never Equip** an item, or just one enchanted or random-suffix variant.
- Import AutoGear's slot locks.

### Commands

`/fhkgear` opens Gear. `scan` lists bag (and banked) upgrades; `planner` toggles the planner while the character window is open; `item` explains the hovered item and why it is not equipped; `hunter` shows the Hunter model; `status`, `context` and `errors` are diagnostics.

Licence: Forever Gear Companion adapts AutoGear and is shared under CC BY-NC-SA 4.0.
