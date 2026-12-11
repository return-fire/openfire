# Open Fire

A low-poly capture-the-flag war game for one or two players, made with Godot 4.7: a remake of Return Fire (Silent
Software, 1996, PC). Jeeps, tanks, helicopters and ASVs on the original's maps, in hotseat split screen, online or
against the computer, with random maps and a map editor.

## You need Return Fire

Open Fire ships none of the original's files. It plays the maps, sounds, music and victory films of **your own copy**
of Return Fire (PC, 1996): the CD, a copy of its files, or a disc image (`.iso`, or `.cue`/`.bin`, or a `.zip` of
either). The launcher asks for it on the first start and copies what the game needs into its data folder, once.

Open Fire is a fan project. It is not affiliated with or endorsed by Silent Software or anyone holding rights to Return
Fire. What this repository holds is the project's own work, or third-party material listed in `CREDITS.md`; the
original's art, maps, sounds and music reach the game only from the player's copy.

## Licence

GNU General Public License, version 3 (`LICENSE`). The fonts keep their own licence (SIL Open Font License); see
`CREDITS.md`.

## Run

Open this folder in Godot 4.7 or later and press F5, or from a terminal (macOS path shown):

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

The launcher opens first: press L (LOCATE) and pick your copy of Return Fire, then P to play. Headless runs and the
tests read the same imported copy, or a developer `media/` folder in this directory when there is one (gitignored; the
same layout as the imported copy: `maps/`, `sound/`, `icons/`, `win*/`).

## The launcher and the original files

Every start with a window opens the launcher first (`scripts/launcher.gd`), a small portrait window laid out like the
1996 CD's autorun: a picture (`assets/launcher/boxart.jpg`) and a brushed-steel sheet of plates
(after `Art/BtnsEng.rfa`) with PLAY, CONFIGURE, LOCATE, HELP and QUIT. P, C, L, H and Q press them; arrows or a pad
move between them. A lamp in the status line shows red (no files), amber (reading) or green (ready).

- **LOCATE** takes the CD, a copy of its files, a disc image (`.iso`, or `.cue`/`.bin` with 2048- or 2352-byte
  sectors) or a `.zip` of either, from the system file picker or dropped on the window (`scripts/disc_reader.gd`).
  `scripts/original_import.gd` then copies, on a thread, into `original/` in the data folder: the maps
  (`WORLDS/` → `maps/`), the sound effects (`SOUND/*.SDT`, plain WAVs → `sound/wav/`), the music cut from
  `SOUND/SCORE.WAV` at the original's cue marks and compressed (QOA, `sound/music/<key>.res`) and the victory films
  (`TITLE/WIN*.STM`, Cinepak decoded by `scripts/stm_film.gd` → `win*/`), and the vehicle icons of the fleet
  lists and lives row (`ART/ART.CAR` sprites, `scripts/art_car.gd` → `icons/`). About 100 MB, some 15 seconds. A bunker-style
  screen ticks off maps, sounds, music and films; a failed read keeps the copy already in place.
- **PLAY** waits for the files, then grows the window to the saved screen settings and opens the title menu.
- **CONFIGURE** opens the settings in a second window, like the original's setup program. Screen changes wait for PLAY.
- **HELP** says what the game needs and where a copy might come from.
- An exported game placed in (or next to) the original's install folder finds the files there by itself.

`scripts/game_paths.gd` decides where files come from: the imported copy when there is one, else `media/` in a developer
checkout (`--no-dev-media` ignores it, to try the launcher as a player sees it). Test runs (`-s`) keep using `media/`.
Without a window (headless runs, tests) the game skips the launcher and opens the title menu as before.

### Recomp Launcher

`recomplauncher.json` describes the game to [Recomp Launcher](https://recomplauncher.com/sdk): one input, the player's
Return Fire disc image or folder (checked for `RFIRE.BIN`), passed as `-- --game=<path>`. The launcher reads that copy
straight away and starts the game when it's done (at once when that copy is already in). Recomp Launcher's data folder
(`RECOMPLAUNCHER_DATA`) takes the place of the user folder for saves, settings, editor maps and the imported files;
Godot's own logs and shader cache still go to the user folder. For a release, put `recomplauncher.json` at the top of
the zip next to `RFire.exe`, and name the zip like `OpenFire-v0.1.0-Windows-x64.zip` on a GitHub release.

## Menus

Every menu uses the original's look: a strip of steel
plates along the bottom with red italic lettering (the underlined letter presses a plate; ← → move) and a grey line
under it explaining the lit plate, bunker windows (riveted gunmetal round black screens) on a gunmetal wall, camo side
panels, and team banners with a crest. The pieces are in `scripts/kit.gd` (`Kit`: colours, fonts, generated steel,
camo and wall, badges), `steel_plate.gd`, `plate_bar.gd`, `bunker.gd`, `chip.gd`, `team_banner.gd`, and the menus' own
helpers in `menu_parts.gd`. Each achievement has its own badge (`assets/badges/*.svg`); the crest is a render of a model made with Tripo
(`assets/ui/crest.png`).

The title menu has NEW GAME, HALL OF FAME, MAP EDITOR, CONFIGURE and QUIT (Credits is the small chip top right).
Behind it the camera circles a squad parked on one of our generated maps (`TITLE_SEED` in `scripts/main.gd`), its
turrets holding fire. New game offers the original's names: TRAINING (single player), TOURNAMENT (a second player in
hotseat, split screen and one keyboard, or the computer on the two-player maps, full screen) and ONLINE. Each mode
opens its Player Selector first (player names, team colours (brown and green unless picked; an online guest plays in
the host's), the computer's skill, the ceasefire, a summary of the keys with a shortcut to change them), then the
Level Selector (★ RANDOM, LEVEL 1–9 and ADD-ONS, your editor maps). The Hall of Fame has TRAINING, TOURNAMENT, ONLINE
and MEDALS tables; CONFIGURE has CONTROLS, SCREEN and SOUND; the Credits screen ("About") thanks the 1995 team first.

In a match, Esc opens a pause poster (RESUME, CONFIGURE, LEAVE MATCH). A lost vehicle washes that player's view,
console included, to full black before the motor pool. A win shows the winner's banner, a debrief with any medals
earned, and CONTINUE, HALL OF FAME or MENU. The driving console and the motor pool card are as they were.

The ★ RANDOM tab offers a random map (`scripts/map_generator.gd`): a mirrored island with a base
for each side, a fresh one from Another map or after Continue; online, the guest builds the same map from its seed. Random maps
and editor test drives keep no best times, and test drives earn no achievements. The generator and the map editor share placement rules (`scripts/map_rules.gd`): no objects on roads, bridges or
water, and every gate gets a turret on each side. Maps you have won move to the bottom of
their level's list with a tick and your best time; after a win, Continue (the default on the victory screen) returns
to the map list with the next unbeaten map picked. The computer (`scripts/ai_player.gd`) plays by the same rules and controls: it guards,
hunts or raids, finds your flag by shooting flag houses, clears turrets off the route and fetches the flag in a jeep
(floats and all); it lays mines with its ASV on the ways in to its base and steers round the mines it sees; in a ceasefire
(normal and hard) it moves its own flag to a better hiding place when one is in reach.
It sees more than a player: every mine on the map, the enemy vehicle's health, and which of its own flag houses
holds its flag. Two-player modes can start with a ceasefire (map screen: off, 1–10 min):
until it ends neither side can hurt the other, turrets hold fire and mines wait — time to lay mines and move your flag.
Online: one player hosts (UDP port 24680, shown with the host's LAN addresses) and the other joins by IP. The host runs the match; the joining player sends input and draws
the host's snapshots.

Command-line shortcuts (after `--`, full list at the top of `scripts/main.gd`; any of these skips the launcher): `--mode=solo|hotseat|cpu|host|join`,
`--ai=easy|normal|hard` (versus computer; otherwise the skill picked in its setup),
`--ceasefire=MIN` (two-player modes: minutes neither side can hurt the other; otherwise the map screen's choice),
`--map=<id>`, `--ip=<address>`, `--vehicle=<kind>` / `--vehicle2=<kind>` (deploy at once), `--launch=<kind>` (play
the lift), `--autoplay[=home]`, `--kill=<s>`, `--zoom=<f>`, `--gallery[=vehicles|closeup|props]` (model review sheet),
`--screen=<menu screen>`, `--editor-map=<file.rfm>`, `--fps` (frame and render timings), `--unlock-all`,
`--shot=<file.png> --shot-delay=<s>`. Launcher and files: `--screen=launcher`, `--game=<path>` (read that copy, then play),
`--data=<folder>` (data folder instead of the user folder), `--no-dev-media`.

## Controls

| Action                         | Player 1 | Player 2 (hotseat)             |
| ------------------------------ | -------- | ------------------------------ |
| Drive                          | W A S D  | Numpad 8 5 4 6 or arrows       |
| Turret (tank/ASV), heli strafe | Q E      | Numpad 7 9 or , .              |
| Heli gun yaw                   | Z X      | Numpad 1 3 or ; '              |
| Primary / secondary / third    | H J K    | Numpad − + Enter, or / \ Enter |

Alone (solo or online) player 1 can also use the arrows, Space / Shift / Ctrl and [ ]. In the motor pool, turn keys
choose a bay and forward or primary deploys (1–4 quick-deploy when alone). M toggles music, Esc pauses (the pause
menu leaves the match; after the result, Esc goes back to the menu).

Gamepads work too: left stick or d-pad drive, right stick turret (helicopter: strafe), LB/RB helicopter gun, A / B /
X fire buttons, Start pauses; in the motor pool the d-pad chooses, A deploys and B shows the map. Single player and
online use controller 1; in hotseat player 1 has controller 1 and player 2 controller 2.

Jeep: grenades, J inflates tyres to float. Tank: K centres the turret. ASV: K lays mines (one every 2.3 s, as in the
original; once armed they go off under any vehicle, your own included). Heli: K switches shells /
missiles. To return to the motor pool, stop on your bunker pad and press any fire button (the helicopter hovers over
the pad, lands and then goes down); only a jeep bringing the enemy flag home wins just by driving onto it. Stop on
any intact fuel or ammo depot's pad, either side's, to refill; the helicopter never refills at depots, only in the
motor pool.

The motor pool follows the original: a cut through the ground with the lift shaft and four bays (helicopter and
tank above, ASV and jeep below). The chosen vehicle drives onto the lift and rides up before it appears on your pad.

## Online between two computers

1. Host: Start menu → Online → Host game → pick a map. The lobby lists the host's LAN addresses.
2. Make sure UDP port 24680 reaches the host (same LAN, or forward the port on the router for internet play), and
   allow Godot through the OS firewall when asked.
3. Joiner: Start menu → Online → Join game → enter one of those addresses → Connect.

## Map editor

Start menu → Map editor. Paints the 128×128 tile grid like the web remake's editor and writes the same
16,746-byte .rfm files, so maps move freely between the two. Drag paints, Shift-drag fills a box, Alt-click picks a
tile, right/middle drag or Space pans, the wheel zooms; Ctrl+Z / Ctrl+Shift+Z undo and redo, Ctrl+S saves, F fits.
New maps are saved to the user folder (`user://maps`) by default. **Test drive** plays the map as it stands (no save
needed) and returns to the editor afterwards, whether you leave or press Continue. Tiles show as the game's own
low-poly models (`assets/editor_tiles.png`). Their names, and which tiles the palette offers, are in
`data/editor_tiles.json`, written by hand; the editor adds the team colour to team tiles.

## Tests and tools

Tests run headless: `Godot --headless --path . --fixed-fps 60 -s tests/<name>.gd` (each prints OK or FAIL last,
exit code 0 / 1; failures go to stderr). The match tests play real matches, so `--fixed-fps 60` runs them faster than
real time. Some tests read and write your saved progress (`user://progress.json`); back it up first if it matters.

| Test                   | Checks                                                                                     |
| ---------------------- | ------------------------------------------------------------------------------------------ |
| `rfm_write_test.gd`    | .rfm writer matches the web editor byte for byte; every retail map survives save → load    |
| `map_editor_test.gd`   | painting, box fill, undo/redo, picking, save → reload, test drive from an unsaved map      |
| `achievements_test.gd` | counters unlock at their goals, wins unlock the right ones (saved progress restored after) |
| `depot_test.gd`        | every depot pad is reachable on every map                                                  |
| `ai_test.gd`           | the versus-computer AI drives out safely, shoots a tank near its base, and wins by flag    |
| `wreck_test.gd`        | wrecks block for 12 s after the vehicle is destroyed, then go; drowned ones leave none     |
| `aa_test.gd`           | tank AA waits for the barrel raise and has the remake's blind zone under a helicopter      |
| `own_flag_test.gd`     | your jeep carries your own exposed flag elsewhere; no win, no flag music; lift re-hides it |
| `crush_test.gd`        | a tank running over bushes and planters crushes them (crunch, leaves), never blows them up  |
| `music_test.gd`        | each vehicle its piece, entry points, Hallelujah and drum roll played once before the next |
| `ceasefire_test.gd`    | no harm across sides until the ceasefire ends, then mines go off; the AI lays mines in it  |
| `flag_look_test.gd`    | the real flag house falls: the attacker's camera (within 320 px) looks at the flag for 2 s |
| `flag_drift_test.gd`   | a flag dropped at sea drifts back to where it was last dry (0.75 wu/s), then stays ashore  |
| `turret_test.gd`       | turrets hit parked vehicles, mostly miss fast ones, and hit their own cover                |
| `collision_test.gd`    | every vehicle fits through every street on every map (slow: about 13 minutes)              |
| `gate_blast_test.gd`   | a turret knocked down beside a gate destroys that gate, on every map                       |
| `map_generator_test.gd`| random maps: same seed same map, mirrored bases joined by land, gates and walls guarded     |
| `team_palette_test.gd` | team colour picks change models, radar and UI together; a clash swaps; bad input defaults  |
| `credits_test.gd`      | the title menu's Credits button shows the menu font and the Godot Engine licence           |
| `title_test.gd`        | the title backdrop is generated map `TITLE_SEED`: turrets on, holding fire, squad in view  |
| `disc_reader_test.gd`  | a made-up disc reads alike as a folder, .iso, raw .bin via .cue, zip, and zip holding an image |
| `stm_film_test.gd`     | Cinepak key and inter frames decode to the exact pixels; an .STM becomes JPEG frames and a WAV |
| `original_import_test.gd` | import lays the files out as the game reads them; a failed one keeps the old copy (`RF_DISC=<copy>`: a real CD too) |
| `launcher_test.gd`     | no files → PLAY greyed; wrong folder; H for help; a copy read → PLAY lit; Recomp copy goes straight in |

Generated art (re-run after changing models, terrain or the logo; the first two need a window, not `--headless`):

| Tool                           | Writes                                                                     |
| ------------------------------ | -------------------------------------------------------------------------- |
| `tools/render_editor_tiles.gd` | `assets/editor_tiles.png`, the editor's low-poly tile atlas                |
| `tools/render_icon.gd`         | `assets/icon_jeep.png` (and `-- small`: `assets/icon_jeep_small.png`)      |
| `tools/make_icons.py`          | `icon.png` and `assets/favicon.ico` (the web remake keeps its own favicon) |
| `tools/make_logo.py`           | `assets/logo.svg`, the title lettering; run `render_splash.gd` after it    |
| `tools/render_splash.gd`       | `assets/splash.png`, the boot splash, from `assets/logo.svg`               |
| `tools/compare_buildings.gd`   | each building as the original drew it (its 3D shape and cels from the web project) next to ours, plus `index.html`: `-- --out=<folder>`; `--closeup` for near views, `--only=<bytes>`, `--green` for the green team, `--stage=1\|2` damaged or destroyed; `--vehicles` compares the four vehicles instead (`vehicles.html`) |

The menu font is Oswald (`assets/fonts/`, SIL Open Font License, see `OFL.txt`); the launcher's plates use Exo 2 Italic
(same licence, `Exo2-OFL.txt`). The title menu's Credits screen (the small button under Quit, `scripts/credits.gd`)
shows both and the Godot Engine licence.

## What comes from where

Open Fire grew out of a web remake of Return Fire. `data/` was generated by that project's export (`pnpm godot:data`
there, `scripts/export-godot-data.ts`) and is committed here, so neither playing nor working on the game needs the web
project. The `media/` rows are for development only: exports leave `media/` out, and players get the same files from
their own copy through the launcher.

| From the web remake                    | Copied to                                   | Used for                                                                                                     |
| -------------------------------------- | ------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| `src/` tile catalogs, `catalog/`       | `data/` (generated JSON)                    | Tile classes, original shapes and heights, structure HP, water levels, tile colours, vehicle stats, map list |
| `public/maps/**.rfm`                   | `media/maps/` (development)                 | Every map in the menu                                                                                        |
| `public/assets/sound/`                 | `media/sound/` (development)                | Sound effects and music                                                                                      |
| `public/assets/media/win*.mp4`         | `media/win*/` (`pnpm godot:media`, development) | Victory clips                                                                                            |
| The player's Return Fire CD            | `original/` in the data folder (launcher)   | Maps, sounds, music (cut from SCORE.WAV) and victory films, for players                                      |
| `src/game/vehicles/Vehicle.ts`         | ported to `scripts/vehicle.gd`              | Drive/coast/turn tables, jeep steer, road assist, heli takeoff/yaw easing, wrecks                            |
| `src/game/weapons/weaponEffects.ts`    | ported to `scripts/projectiles.gd`, `turrets.gd` | Weapons                                                                                                 |

`data/editor_tiles.json` is the one file in `data/` that is not generated: the export leaves it alone.
`scripts/game_paths.gd` holds the folders. Sounds in `media/` carry a "keep" import file, so Godot reads them
unchanged (the game reads them raw). The Windows export preset excludes `media/*`, so a build carries none of the
original's files.

World units match the remake (4 wu per tile, x east, z north); Godot space is `(x, y, -z)`.

## Not yet ported

Bridge-span damage effects beyond collapsing the deck, and the original wake/skim states.

## Credits

See `CREDITS.md`.
