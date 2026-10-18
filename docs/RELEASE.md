# How releases are made

This repository is the published copy of two addons. They are developed and tested elsewhere; each release replaces
the addon folders here with a built copy and attaches the zips to a GitHub Release.

## What a release contains

- `ForeverRefinements/`: Forever Refinements 1.9.5 (MIT).
- `ForeverGearCompanion/`: Forever Gear Companion 0.6.0 (CC BY-NC-SA 4.0).
- Release assets: `ForeverRefinements-1.9.5.zip`, `ForeverGearCompanion-0.6.0.zip`, `ForeverRefinements-1.9.5_ForeverGearCompanion-0.6.0.zip` (both), and `SHA256SUMS.txt` with the checksum
  of each zip.

Each addon folder holds only what the game loads (the files its `.toc` lists and their artwork), its licence, its
README and its changelog. Tests, tools and development notes are not part of it.

## Versions

Each addon has one version: the `## Version` line of its `.toc`. The zip names, the README headings and the release
notes take it from there, and the version the addon reports in game is checked against it before every release.

## Checks before every release

- The automated tests of both addons, for all nine classes.
- A clean install: the built zips are unpacked into an empty game folder next to EllesmereUI and loaded in a mocked
  game client, with each addon alone, both together in either order, a first login with no saved settings, a profile
  switch and a reload. Without EllesmereUI neither addon may load.
- Each feature is turned on alone on a fresh profile, with every other feature off.
- No addon reads or writes the other's names or settings.
- A scan for personal or private details in every file that ships.

## Reporting a problem

[Open an issue](https://github.com/JimmyRustling/forever-addons/issues) with what you did, what you expected, a screenshot of any error, your class,
level and EllesmereUI version.
