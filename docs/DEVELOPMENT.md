# Working on Open Fire

Notes for anyone changing the game: how it is put together, where the original's files come from, the command-line
switches, the tests and the art tools. Everything is GDScript in Godot 4.8; there are no plugins or add-ons to install.

## Getting started

Open the repository folder in Godot 4.8 or later and press F5, or from a terminal (macOS path shown):

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

Online play by code needs Godot's webrtc-native extension: run `tools/fetch-webrtc.sh` once. It puts version 1.2.2 in
`addons/webrtc_native/` (gitignored), checked against its SHA-256. The first import that finds it crashes Godot 4.8's
editor on exit, after the import is done; the next start is fine. Without it the game runs, but the field radio can't
make a code.

The game needs the original's files to run a match (see the README). The launcher imports them once from your copy
into `original/` in the data folder, and headless runs and the tests read the same imported copy. A developer can
instead keep a `media/` folder in the checkout (gitignored), with the same layout as the imported copy: `maps/`,
`sound/`, `icons/`, `win*/`. Never commit it: the repository holds no original files.

## Layout

| Folder     | What's in it                                                                                    |
| ---------- | ----------------------------------------------------------------------------------------------- |
| `scripts/` | All the game code, one class per file (`class_name`), entry point `main.gd`                     |
| `scenes/`  | `main.tscn`, a single node running `main.gd`; everything else is built in code                  |
| `shaders/` | Terrain, water and effect shaders                                                               |
| `data/`    | Tables the game reads at start: tiles, destruction effects, vehicle stats, the map list         |
| `assets/`  | Fonts, badges, logo, icons, the launcher picture and the crest                                  |
| `tests/`   | Headless tests, one script each                                                                 |
| `tools/`   | Scripts that regenerate the art in `assets/`                                                    |
| `docs/`    | This file, the website (`index.html`) and the screenshots (`.gdignore` keeps Godot out)         |

The vehicle and building models are built in code (`scripts/models.gd`), not loaded from files.

## The launcher and the original files

Every start with a window opens the launcher first (`scripts/launcher.gd`), a small portrait window laid out like the
1996 CD's autorun: a picture (`assets/launcher/boxart.jpg`) and a brushed-steel sheet of plates with PLAY, CONFIGURE,
LOCATE, HELP and QUIT. P, C, L, H and Q press them; arrows or a pad move between them. A lamp in the status line shows
red (no files), amber (reading) or green (ready).

- **LOCATE** takes the CD, a copy of its files, a disc image (`.iso`, or `.cue`/`.bin` with 2048- or 2352-byte
  sectors) or a `.zip` of either, from the system file picker or dropped on the window (`scripts/disc_reader.gd`).
  `scripts/original_import.gd` then copies, on a thread, into `original/` in the data folder:
  - the maps (`WORLDS/` → `maps/`)
  - the sound effects (`SOUND/*.SDT`, plain WAVs → `sound/wav/`)
  - the music, cut from `SOUND/SCORE.WAV` at the original's cue marks and compressed (QOA, `sound/music/<key>.res`)
  - the films (`TITLE/*.STM`, Cinepak decoded by `scripts/stm_film.gd`): the intro's (→ `intro/`) and the victory
    films (→ `win*/`). The title film, `RF.STM`, is stored in greys; its fire colours are the palette in its header
  - the intro's still logos (`TITLE/*.RFA`, plain bitmaps → `intro/*.png`)
  - the vehicle icons of the fleet lists and lives row (`ART/ART.CAR` sprites, `scripts/art_car.gd` → `icons/`)

  About 120 MB, some 15 seconds. A bunker-style screen ticks off maps, sounds, music and films; a failed read keeps
  the copy already in place.
- **PLAY** waits for the files, then grows the window to the saved screen settings, plays the intro (`scripts/intro.gd`:
  the original's logos and title film, in its order and with its fades; any key skips it, Configure → Startup turns it
  off) and opens the title menu. A start that goes somewhere directly has no intro; `--screen=intro` shows it.
- **CONFIGURE** opens the settings in a second window, like the original's setup program. Screen changes wait for PLAY.
- **HELP** says what the game needs and where a copy might come from, with a link to the Internet Archive's disc image
  (`Launcher.DISC_IMAGE_PAGE`; the same dump as `dumps` in `recomplauncher.json`).
- An exported game placed in (or next to) the original's install folder finds the files there by itself.

`scripts/game_paths.gd` decides where files come from: the imported copy when there is one, else `media/` in a
developer checkout (`--no-dev-media` ignores it, to try the launcher as a player sees it). Test runs (`-s`) keep using
`media/`. Without a window (headless runs, tests) the game skips the launcher and opens the title menu.

Without the original's `ART.CAR`, the fleet lists fall back to our own vehicle renders in `assets/vehicles/`.

### Recomp Launcher

`recomplauncher.json` describes the game to [Recomp Launcher](https://recomplauncher.com/sdk): one input, the player's
Return Fire disc image or folder (checked for `RFIRE.BIN`). Its setup step (`prepare`) runs the game headless with
`-- --prepare --game=<path>` (`scripts/prepare.gd`): `OriginalImport` reads the copy into `original/` in the data folder,
printing `progress <share> <step>` lines, or `wrong-input game <reason>` for a copy that isn't Return Fire. It runs
again after every new release, and without the copy when the player has none to hand (`keeps_copy`): with the files in,
in this `OriginalImport.FORMAT`, it prints `progress 1 Already built`. Bump `FORMAT` when the import reads something new,
and the next release reads the CD again. A player who has deleted theirs keeps playing with the older files; raise
`PLAYABLE_FORMAT` too when the game can't do without the new ones, and they are asked for the CD. Play passes `-- --play`: the
launcher shows for a moment and presses PLAY by itself, so the disc image can go once the setup step has run.
`project.godot` flushes stdout on every print (`run/flush_stdout_on_print`): a release build would otherwise hold the
setup step's lines back until it quits. Recomp
Launcher's data folder (`RECOMPLAUNCHER_DATA`) takes the place of the user folder for saves, settings, editor maps and
the imported files.
Godot's log goes there too, as `logs/godot.log` (`--log-file`, before the `--`), where the launcher's crash reports
pick it up. Only Godot's shader cache still goes to the user folder: Godot has no switch to move it.

The launcher's game page shows the Screen and Sound settings (display mode, 3D resolution, shadows, vertical sync,
sound effects, music): it edits them in `progress.json` (`settings/<key>`) before the game starts, keeping the rest of
the file. Keep those rows in step when a setting's key or values change. The disc's `dumps` entry is Redump's one PC
disc, Return Fire (Europe) (En,Fr,De,Es,It) as a raw 2352-byte `.bin`: that dump gets the launcher's verified badge;
any other copy still plays without it.

Medals reach Recomp Achievements (`scripts/recomp_achievements.gd`). The launcher starts the game with `RL_SESSION`
naming a Unix socket (macOS, Linux) or a named pipe (Windows), and the game sends JSON lines in the Recomp Achievements
format: `hello`, each medal it already had once as an `earlier` event (kept, never Ranked), then each medal won as an
`event` named by its `Achievements.LIST` id. The achievement list on recomplauncher.com (the developer hub's
Achievements page) maps those names to its achievements, so an id must never change. `recomp-achievements.json` is
the copy pasted there, and `recomp_achievements_test` fails until it has an entry for every medal: add the new one at
the end (achievement ids never change either) and paste the file into the hub again, or the medal unlocks only in the
game. The launcher answers `quiet` and shows the unlock itself, so `Achievements.quiet` keeps
the game's own pop-up away. Without `RL_SESSION` (a start outside the launcher, or achievements off there), nothing is
sent. A new best time sends leaderboard times (milliseconds): board N is level N's single-player maps added up, once
each is won, and board 10 (`CAMPAIGN_BOARD`) all of them; only times beaten during a launcher session go. The boards are
in `recomp-achievements.json` too. `RecompAchievements.now_playing` sets the "Now playing" line on the player's profile:
the mode and map during a match, "Building a map" in the editor, "In the menus" otherwise. Started from the launcher's
Big Picture mode (`RECOMPLAUNCHER_MODE=bigpicture`), a windowed setting plays full screen without being changed
(`Display.big_picture`) until the player picks a mode. Windows is off for now (`RecompAchievements.WINDOWS_PIPE`): Godot's `FileAccess.open` checks a path before it
opens it, and on a pipe that check connects and leaves, using up the one instance the launcher keeps waiting. It works
once the launcher keeps two waiting.

## Menus

Every menu uses the original's look: a strip of steel plates along the bottom with red italic lettering (the
underlined letter presses a plate; ← → move) and a grey line under it explaining the lit plate, bunker windows
(riveted gunmetal round black screens) on a gunmetal wall, camo side panels, and team banners with a crest. The pieces
are in `scripts/kit.gd` (`Kit`: colours, fonts, generated steel, camo and wall, badges), `steel_plate.gd`,
`plate_bar.gd`, `bunker.gd`, `chip.gd`, `team_banner.gd`, and the menus' own helpers in `menu_parts.gd`. Each
achievement has its own badge (`assets/badges/*.svg`); the crest is a render of a model made with Tripo
(`assets/ui/crest.png`).

The title menu has NEW GAME, HALL OF FAME, MAP EDITOR, CONFIGURE and QUIT (Credits is the small chip top right).
Behind it the camera circles a squad parked on one of our generated maps (`TITLE_MAP` in `scripts/main.gd`), its
turrets holding fire. New game offers the original's names: TRAINING (single player), TOURNAMENT (a second player in
hotseat, split screen and one keyboard, or the computer on the two-player maps, full screen) and ONLINE. Each mode
opens its Player Selector first (player names, team colours (brown and green unless picked; an online guest plays in
the host's), the computer's skill, the ceasefire, a summary of the keys with a shortcut to change them), then the
Level Selector (★ RANDOM, LEVEL 1–9 and ADD-ONS, your editor maps). The Hall of Fame has TRAINING, TOURNAMENT, ONLINE
and MEDALS tables; CONFIGURE has CONTROLS, SCREEN and SOUND; the Credits screen (`scripts/credits.gd`) thanks the 1995
team first, then shows Open Fire's licence notice, the fonts and the Godot Engine licence.

In a match, Esc opens a pause poster (RESUME, CONFIGURE, LEAVE MATCH). A lost vehicle washes that player's view,
console included, to full black before the motor pool; its camera first looks down at where it was lost, then turns
home to the bunker with the skull screen (`FollowCamera.LEAVE_LOOK_PITCH`, `look_home`). Going down the lift, the
vehicle sinks 0.3 px a tick and the view fades to black from the 55th tick (`Game.LOWER_FADE_TICK`); the camera meanwhile tilts to look all but straight
down at the pad and closes in (the same `LEAVE_LOOK_PITCH`). The pool then fades in over 15 ticks and takes no
pick, nor shows the map, until it is lit (`MotorPool.LIGHT_STEP`). A pick runs the bay's lift script, the original's step for step
(`MotorPool.SCRIPTS`, `launch_plan`): its sounds, the lift and the vehicle at 0.5 px a tick, and a 15-tick fade to
black, after which the match fades back in (`PlayerView.hide_pool`). The console under the view stays lit all the
while: in the pool its bay shows a screen with the chosen vehicle, how many are left, its ammo and what the two buttons do
(`PoolScreen`); at the script's "launch" step the vehicle's dashboard slides up over it at 0.8 px a tick, dark and empty,
and once the vehicle is up on the pad the radar comes on and the gauges fill; in the pool again it drops away at 1.1
(`BottomBar.raise`, `retract`). Nothing rolls back into a bay on the way down: the
original has no script for it. Up top the pad is the original's lift object (`Game._update_hatch`,
`TerrainView.set_pad_lift`): the hatch's two halves slide apart to the sides and the deck, the hatch over again in
one piece, brings the vehicle up from a tile down at 0.3 px a tick, to be the shut hatch when it arrives 107 ticks
on. The jeep then stands 98 ticks while its engine starts and goes at half its top speed, the tank and the ASV drive
themselves straight on for 15 ticks (`Vehicle.LEAVE_TICKS`). Going down it sinks with the vehicle and the halves slide back in over it. A win shows the winner's banner, a debrief with any medals earned, and CONTINUE, HALL OF
FAME or MENU.

Maps you have won move to the bottom of their level's list with a tick and your best time; after a win, Continue (the
default on the victory screen) returns to the map list with the next unbeaten map picked.

## Frames, rendering and loading

- **60 ticks a second.** The game moves everything in `_physics_process` at 60 Hz, as the original's ticks do.
  Physics interpolation (project setting) draws the things that move there between ticks, so they glide on faster
  screens. It is off at the root (`Main`), for the match as a whole (`Game._init`) and in every view's SubViewport
  (viewports don't inherit it), and on only for what moves in the physics tick: vehicles (`Game.deploy`), rounds,
  turrets, troops, drones and the submarine. A new node that moves every frame (a tween, `_process`) under one of those
  needs `physics_interpolation_mode = OFF`; something that jumps needs `reset_physics_interpolation()` (an online
  vehicle does after a late snapshot). The follow camera tracks the vehicle's interpolated position.
- **Two follow cameras.** `FollowCamera` is Open Fire's own (58°, leading the vehicle) unless Configure → Screen →
  Camera or `--camera=original` picks the original's (`OriginalCamera`, ported from `sub_40A580`/`sub_40B110` in the
  original's units): 45° and close at rest, pulled back and tilted to 70° after half a second at a steady speed, never
  leading, at the original's lens. A match under way takes a new pick at once. Unlike the scenery it is one pick for
  both players, since Open Fire's camera is the easier: two players on one computer share the setting, and online the
  host's goes for both (`Game.camera_style`, sent with the match in `Main.net_begin` and again by `net_camera` when the
  host changes it; the guest's chips are locked over the match). The lift rise, the look down at a lost
  vehicle or the lift and the flag look run through whichever is on. The original style needs each view's pane (`pane`) and the nearest air threat
  (`air_threat_px2`, set by `Game` every tick from `Hazards.nearest_drone_px2` and the other side's helicopter).
- **The original's sound mixer.** Effects go through `SoundMix`, ported in the original's units from `sub_40E6D0`,
  `sub_40E870`, `sub_40E9F0` and the gain `sub_40EDE0`. Each plays where it happens (`Audio.play(name, at)` with a world
  point; null for the flat ones: the bunker, the beacon, the laugh) and is heard by this screen's ears
  (`Game._update_ears`, `FollowCamera.ear_px`): one view hears with two ears 10 px either side of its point, raised by
  the original camera's distance; two views (hotseat) with one each, player one's on the left speaker. A sound is full
  within 40 px of an ear and silent from 424 px. There are 15 voices: a new sound is dropped when all are in use, or
  when no ear can hear it. Each speaker's 0x7FFF is shared out by priority, and a voice left 0 still plays at −22 dB.
  The engines, the rotor and the drones' hum are loops held by key (`Audio.hold`, `Game._hold_loops`). Each voice
  plays on two players, each holding a one-sided copy of the sample, so the pair gives DirectSound's volume and pan.
  Online the host sends each sound's point (`net_sfx`), and the guest hears it from its own view. All of this was read
  from the code; none of it has been compared with the original by ear.
- **Sharp 3D in any window.** The canvas is 1280×720 (`canvas_items` stretch). The match views, the motor pool and the
  vehicle-lost screen render through `SharpView`, which sizes its SubViewport in real window pixels, so the 3D is as
  sharp as the 2D at any window size. The 3D resolution setting scales the render on top.
- **Scenery.** The colours of the land, the sea and the light come from `Scenery` (`scripts/scenery.gd`), one set at a
  time: Tropical is the game as it was made, Winter the same islands under snow. The player picks one in Configure →
  Screen (`--scenery=<key>` for one run); the title backdrop takes it at once, a match from its start. The ground's
  own colours stay the original's tile colours (`data/`, `TerrainView._colors`), which the code also reads as facts (a
  grey sub-cell is road, a green one grows tufts); a scenery repaints them only on their way into a mesh
  (`Scenery.ground`). A scenery changes nothing but the look, so it never has to match between two players, and
  nothing of it goes over the line. What Winter adds, a new scenery can use too: snow on every upward face of what
  stands on the land (`MeshKit.snow`: not on wreckage, the bunker's pad or anything that moves), a fir where the map
  has a palm (`Models.tree`), falling snow in front of each camera (`Snowfall`), snow for dust, and a whitewashed mine
  (`Scenery.camouflaged`), so a mine is no easier to spot on snow than on sand. A new entry in `Scenery.PRESETS` needs
  every entry Tropical has (`scenery_test`).
- **Day and night.** With "Time of day" on Cycle (Configure → Screen), a match has a `Daylight`
  (`scripts/daylight.gd`) that moves its light through a day in ten minutes: it starts in the morning, has about six
  minutes of daylight, one of dusk, two of moonlit night and one of dawn. Like a scenery it is only the look and the
  player's own (the night hides nothing, and nothing goes over the line), so it can be turned on and off in a match
  under way; with Day there is no `Daylight` and the light is the scenery's. The day is a list of keys in seconds
  (`Daylight.KEYS`), each a change to the scenery's own light, so it works in every scenery and at noon is exactly
  that scenery. There is one shadow-casting light: at sunset the sun fades out at the horizon, turns to the moon's
  place while it is out, and fades in as the moon. It turns half a degree at a time (`Daylight.turn_step`), once or
  twice a second: turned every frame, its shadows are drawn anew every frame and their edges shimmer. The sea (`TerrainView.shade_sea`), the motor pool's sky
  (`MotorPool.daylight`) and what is drawn without light (falling snow, track marks: `Daylight.shade`) follow the
  hour; fire, tracers and lamps stay bright. The clock runs on frame time and stands still while the match is
  paused. The title backdrop stays in daylight.
- **Measuring.** `--fps` with a direct start (`--mode=solo --map=random:9 --vehicle=tank --fps`) prints the frame
  rate and the slow frames, the GPU and CPU time of each player's view (a match is drawn in those, so the window's own
  viewport says next to nothing), what was drawn and how long the match took to load. Keep the window in front: the
  system stops drawing one that is covered. At 2560×1440 on an M1 Pro a match view is about 7.9 ms of GPU with High
  shadows, of which the soft shadows are 3.6 ms (2.0 of that their soft edges), ambient occlusion 1.0 and 2×
  multisampling 0.9; the scripts take 0.5 to 0.9 ms a tick, the biggest shipped maps included. Fewer shadow splits
  save nothing (the cost is the filtering), and one split is slower.
- **No first-time stalls.** Behind the title screen, `ShaderWarmup` draws every effect, round, wreck and material a
  match uses, out of sight, so their shaders are built there and not when the first thing blows up, and
  `Audio.warm_up` reads every sound and track on a thread into a cache shared by all matches.

## Random maps, the editor and the computer player

The ★ RANDOM tab offers a random map (`scripts/map_generator.gd`), a fresh one from Another map or after Continue.
It is laid out the way the original's maps are: several bases on each side, each with one job, joined from gate to
gate by straight roads. The seed decides the rest:

- **Shape:** an island, an isthmus (two lobes and a neck), a bend (an S) or an atoll (two arms round a lagoon, so two
  ways across).
- **Size:** small, medium or large, with the bunkers 30 to 88 tiles apart. Bigger maps get more bases (about 6, 10 and
  13 on the whole map), flag houses, long walls and turrets.
- **Bases** (`scripts/map_base.gd`): home (bunker, flag house, depots), forts (a flag house in a ring road), barracks,
  depots and villages. Straight streets cut a base into blocks, each block holds one kind of thing, buildings face
  their street and every depot has road at its dock. Most are walled, with a gate where a road comes in and a turret
  every few tiles. A few stand on islands of their own, without a flag house, since a jeep can't drive there.
- **In the field:** long walls across the land with a gate at the road, posts beside the roads, and some turrets.
- **Crossing:** open land, a ford, or a strait with two bridges (one on a one-player map).

A two-player map is mirrored, so neither side is favoured. A one-player map isn't: the player has a home base without a
flag house, and every other base is the enemy's.

The ★ RANDOM tab lets the player take some of that out of the seed's hands, and set the match's rules: a size, a
shape, the defences (light, normal or heavy: how many turrets), each side's fleet (small, standard or large) and
whether it has helicopters. These are for random maps only; the original's maps keep the rules they came with. The
picks are saved with the settings and go to `MapGenerator.make(seed, players, options)`. The rules are in the map's
header, so they reach an online guest with the map. A map made easier than the usual (light defences or a large
fleet) earns no medals, as a map from the editor doesn't (`Game.medals_count`). A map's id carries its options after
the seed
(`random:12:large:atoll:heavy:no-helicopters`, `MapGenerator.option_words`), and a seed with none is that seed's plain map.

`MapGenerator.make(seed)` returns the generator with what it drew (`describe()`: "large atoll, 12 bases"). The same
seed gives the same map, which `map_generator_test` holds to with fingerprints. The generator keeps its own sums that
decide a tile to plain arithmetic (`MapGenerator._length`), because compiled vector maths can differ in the last bit
between processors; the noise is still the engine's, so an online host sends a random map's tiles and not its seed.
Random maps and editor test drives keep no best times, and test drives earn no achievements. The generator and the
map editor share placement rules (`scripts/map_rules.gd`): no objects on roads, bridges or water, and every gate gets
a turret on each side.

The map editor (`scripts/map_editor.gd`) writes 16,746-byte `.rfm` files, the original's map format, to `maps/` in
the data folder. Tiles show as the game's own low-poly models (`assets/editor_tiles.png`). Their names, and which tiles
the palette offers, are in `data/editor_tiles.json`, written by hand; the editor adds the team colour to team tiles.

The computer (`scripts/ai_player.gd`) plays by the same rules and controls: it guards, hunts or raids, finds your flag
by shooting flag houses, clears turrets off the route and fetches the flag in a jeep (floats and all). It raids the
flag house that is the least trouble to get at (the drive, and the turrets round it), takes its turrets from the outside
in, on normal and hard from just beyond their reach (and first those along the way, when that leads through a lot of
fire), sends the helicopter for what no tank can drive to, and fills up at depots of either side. It shoots down drones
that are after it, keeps moving on guard so that none come, and stays in its bunker when there is nothing it could do
outside. It lays mines with its ASV on the ways in to its base, from the far end back home, but none that would close
its own way out, and steers round the mines it sees (its own go off under it too: it drives clear of each before it
arms); in a ceasefire (normal and hard) it moves its own flag to a better hiding place when one is in reach. It sees
more than a player: every mine on the map, the enemy vehicle's health, and which of its own flag houses holds its flag.

`addons/rendezvous` is a copy of the client from [godot-rendezvous](https://github.com/PetterRuud/godot-rendezvous)
(commit 21eac4d, MIT): copy the folder again to update it.

Online, a host gets a code from the field radio (`Rendezvous`, `RENDEZVOUS_SERVER`, the godot-rendezvous Worker on
Cloudflare) and the other player joins with it; the two link over WebRTC, directly or through Cloudflare's TURN
relay. Without the field radio (no internet, `--no-radio`, or a copy without the WebRTC library) the host opens UDP
port 24680 and the other joins by address over ENet, as before codes. A host also announces its game on the network
(`LanBeacon`, UDP broadcast on port 24681: name, map, and its code or port), and the Join screen lists what it hears.
Once the match starts the room closes and the announcing stops; the link stays. The host runs the match; the joining
player sends its input and draws the host's snapshots (every other tick: the whole state, packed). Its own vehicle
doesn't wait for them (`Game._predict_own`): every input is numbered, the guest moves its own copy of the vehicle with
it on the same tick, and the host plays the inputs one a tick in the order sent (`Game._guest_input`) and says in each
snapshot which one it got to. The guest then puts the vehicle where the host has it, plays the inputs sent since over
it again, and eases the model across if that lands somewhere else. Only the movement runs ahead: shots, damage, fuel,
crushing and the lift stay the host's (`Vehicle.predicting`). Vehicles the guest only draws are carried on from each
snapshot by the host's clock (`Vehicle.apply_state`), so they move every tick. After half a second without word from
the other side neither goes on alone: the guest shows its vehicle where the host last had it, and the host lets go of
the guest's controls. `--net-lag=75,10,2` on both computers plays a 150 ms round trip with 10 ms of jitter and 2 %
loss on one machine, and `--no-predict` shows the difference.
Before that (`OnlineMatch`), both computers send their version in Godot's
authentication step and go on only with exactly the same one: RPCs are numbered by name across the whole node, so
any change to them between versions would call the wrong one. The host then sends the map itself in `net_begin`, its
bytes with their SHA-256 (a random map too, as its tiles), so the guest plays exactly the host's island; a map from the
editor is kept in the guest's maps as "<name> (from <host>)", once per checksum.

## Command-line switches

After `--`; the full list is at the top of `scripts/main.gd`. Any of these skips the launcher.

| Switch                                        | Does                                                                  |
| --------------------------------------------- | --------------------------------------------------------------------- |
| `--mode=solo\|hotseat\|cpu\|host\|join`       | Start that mode directly (needs `--map`, except join; `custom:<file>` for an editor map) |
| `--map=<id>`                                  | A map id from `data/maps.json`, or `random:<seed>` / `random:solo<seed>`, with options after it (`random:12:large:atoll:heavy`) |
| `--ai=easy\|normal\|hard`                     | Versus computer skill (default: the one picked in its setup)          |
| `--ceasefire=MIN`                             | Two-player modes: minutes neither side can hurt the other             |
| `--ip=<address>`                              | Join address                                                          |
| `--vehicle=<kind>`, `--vehicle2=<kind>`       | Deploy at once (jeep, helicopter, tank, asv)                          |
| `--launch=<kind>`                             | Pick that vehicle once the motor pool is lit (plays the lift)         |
| `--autoplay[=home]`                           | Player 1 drives at the enemy flag building (smoke test)               |
| `--kill=<s>`, `--damage=<f>`                  | Destroy or damage player 1's vehicle                                  |
| `--zoom=<f>`                                  | Camera distance multiplier                                            |
| `--gallery[=vehicles\|closeup]`               | Model review sheet                                                    |
| `--screen=<menu screen>`                      | Open a menu screen (`title`, `newgame`, `maps`, `editor`, `credits`, …) |
| `--editor-map=<file.rfm>`                     | With `--screen=editor`: open that map                                 |
| `--level=<n>`                                 | With a map list screen (`maps`, `hotseatmaps`, `cpumaps`): open that tab (0: ★ Random, -1: Add-ons) |
| `--scenery=<key>`                             | Play this run in that scenery (`tropical`, `winter`), whatever Configure → Screen says |
| `--camera=original\|open-fire`               | Play this run with that follow camera, whatever Configure → Screen says |
| `--cycle`                                     | Play this run with the day-night cycle on, whatever Configure → Screen says |
| `--time=<seconds>`                            | The cycle on and held at that second of its 600 (0 morning, 120 noon, 375 dusk, 480 night): for screenshots |
| `--day-length=<seconds>`                      | The cycle on, a whole day in that many seconds instead of 600         |
| `--fps[=<seconds>]`                           | Measure a match for 5 s (or as given), vertical sync off, then quit: see below |
| `--unlock-all`                                | Open every level in the map picker                                    |
| `--shot=<file.png>`, `--shot-delay=<s>`       | Save a screenshot and quit                                            |
| `--screen=launcher`                           | Show the launcher                                                     |
| `--game=<path>`                               | Read that copy of Return Fire in the launcher, then play              |
| `--play`                                      | Recomp Launcher: the launcher presses PLAY once the files are in      |
| `--prepare --game=<path>`                     | Recomp Launcher's setup step, headless: import that copy, then quit   |
| `--data=<folder>`                             | Keep saves, settings, editor maps and imported files there            |
| `--code=<code>`                               | With `--mode=join`: join by the host's field radio code               |
| `--no-radio`                                  | With `--mode=host`: no code, the address lobby (LAN without internet) |
| `--rendezvous=<url>`                          | Another field radio server (a local `wrangler dev`)                   |
| `--no-dev-media`                              | Ignore `media/`, as an exported game would                            |
| `--net-lag=<ms>[,<jitter>[,<loss %>]]`        | Online on one machine as over a slow line: what this computer receives comes that late (give it to both for a round trip of twice that) |
| `--no-predict`                                | Joining: draw only what the host sends, a round trip behind the keys  |
| `--no-update-check`                           | Don't ask GitHub for a newer release                                  |
| `--update-check`                              | Ask even when run from source (installing stays off)                  |
| `--fake-update=<version>`                     | From source: act as if that version is out (the update screen)        |
| `--update-test=<url>`                         | Exported: ask that feed instead of GitHub and install what it offers  |

For screenshots that show only Open Fire's own work, use a generated map (`--map=random:12`) and a fresh `--data`
folder, and move `media/icons` aside so the fleet lists show our own vehicle renders.

## Tests

Tests run headless, one script each:

```bash
Godot --headless --path . --fixed-fps 60 -s tests/<name>.gd
```

Each prints OK or FAIL last and exits with 0 or 1; failures go to stderr. The match tests play real matches, so
`--fixed-fps 60` runs them faster than real time. Script runs keep their own save (`progress-script-runs.json`), so the
tests never touch your progress. `collision_test.gd` shares its maps among one Godot process per core and takes about
3 minutes on 10 cores; the rest take under a minute each.

About half the tests run without the original's files: `aa`, `achievements`, `bunker_rise`, `credits`, `disc_reader`,
`depot` (its refilling; the shipped maps' pads need the files), `guest_prediction`, `hit_points`, `intro`, `jeep_float`, `launcher`, `map_generator`, `online_board`, `original_import`,
`original_camera`, `random_options`, `scenery`, `sound_mix`, `stm_film`, `team_palette`, `title`, `troop`, `volume` and `wall_record`. The rest play the original's maps, sounds
or music: without an imported copy or `media/` they
print `SKIP` and exit 0 (`tests/needs_original.gd`). A new test that needs those files should start the same way.

GitHub runs every test on each push and pull request (`.github/workflows/tests.yml`, Godot 4.8 on Linux). A fresh
checkout has no original files, so there the file-dependent tests skip; run them locally before sending a change that
touches gameplay.

| Test                      | Checks                                                                                                    |
| ------------------------- | --------------------------------------------------------------------------------------------------------- |
| `rfm_write_test.gd`       | .rfm writer matches a reference header byte for byte; every retail map survives save → load               |
| `map_editor_test.gd`      | painting, box fill, undo/redo, picking, save → reload, test drive from an unsaved map                     |
| `achievements_test.gd`    | counters unlock at their goals, wins unlock the right ones                                                 |
| `depot_test.gd`           | a depot fills a vehicle stopped on its pad side only; destroyed under one filling there, it goes on until it drives off; every depot pad is reachable on every map |
| `ai_jeep_test.gd`         | the computer's jeep brakes while it still turns to its next waypoint; after a jeep is lost within a gun tower's reach no other is sent until that tower falls; with the flag it goes round a rock beside its pad instead of pushing against it |
| `ai_raid_test.gd`         | what the computer raids and sends: the flag house with less trouble round it before the nearest, a base from the outside in, the helicopter for an island; it fills up at depots (two with overlapping pads too), turns back with a few rounds left, and out of rounds goes round what it would have to shoot; turrets along the way go first; a drowned tank doesn't close the only way across; it stays in with nothing to do, keeps moving on guard and shoots down drones; an ASV gets clear of the mines it lays, with the way home open, and lays none on its only way out |
| `ai_test.gd`              | the computer drives out safely, shoots a tank near its base, and wins by flag (it prints its random seed; `-- <seed>` runs the same match again) |
| `wreck_test.gd`           | wrecks block for 12 s after the vehicle is destroyed, then go; drowned ones leave none                     |
| `aa_test.gd`              | tank AA waits for the barrel raise; a tank shell reaches a cruising helicopter from 8 units ahead, an ASV missile from 4; the ASV's ground missile passes over a tank closer than 9 |
| `asv_aim_test.gd`         | the turret keys turn the tank's turret but not the ASV's launcher or the helicopter's guns, which point where the vehicle does; the computer turns the whole ASV to aim, and hits |
| `flag_test.gd`            | a damaged flag house shows the flag, a destroyed one gives it up; the attacker's camera (within 320 px) looks at the flag for 2 s when the real house falls; your jeep carries your own exposed flag elsewhere, no win, no flag music, the lift re-hides it; a flag dropped at sea drifts back to where it was last dry (0.75 wu/s), then stays ashore |
| `crush_test.gd`           | a tank running over bushes and planters crushes them (crunch, leaves), never blows them up                 |
| `grenade_test.gd`         | a jeep driven into a palm, bush, house or wall throws at it whichever way it faces, within 7.65 wu; an enemy in reach comes first; nothing touched, 6–7.75 wu ahead; tents and its own side's wrecks don't count |
| `original_looks_test.gd`  | as measured beside the running original: the jeep's wheels swinging out flat as its floats fill and the floats showing from half full, a carried flag on its right rear corner and never edge-on, its cloth flying only while the jeep drives forward and hanging short otherwise, a gate's leaves drawing into their posts over half a second with the posts' lamps lit until it is shut |
| `music_test.gd`           | each vehicle its piece, entry points, Hallelujah and drum roll played once before the next                 |
| `ceasefire_test.gd`       | no harm across sides until the ceasefire ends, then mines go off; the AI lays mines in it                  |
| `turret_test.gd`          | turrets hit parked vehicles, mostly miss fast ones, and hit their own cover                                |
| `collision_test.gd`       | every vehicle fits through every street on every map (one process per core)                               |
| `gate_blast_test.gd`      | a turret knocked down beside a gate destroys that gate 40 ticks later, on every map                        |
| `wall_record_test.gd`     | a fallen wall, gate or berry or stone planter, and a gun tower at each stage, breaks the walls' ends beside it and blows the gate it held, 40 ticks later (a run of gates falls one every 40); run over, a planter does neither; a guest told of the stage changes late ends with the host's map |
| `hit_points_test.gd`      | each building takes the original's number of hits from each weapon; one pool for houses, hospitals and outposts, a fresh one for the flag house's and gun towers' damaged stage; troops only at 1 point left |
| `map_generator_test.gd`   | random maps: same seed same map, every shape and size, mirrored piece for piece, a road from bunker to bunker, depot pads open |
| `team_palette_test.gd`    | team colour picks change models, radar and UI together; a clash swaps; bad input defaults                  |
| `credits_test.gd`         | the Credits screen shows the menu font, the Godot Engine licence and Open Fire's GPL notice                |
| `title_test.gd`           | the title backdrop is our own saved map (`TITLE_MAP`): turrets on, holding fire, squad in view             |
| `disc_reader_test.gd`     | a made-up disc reads alike as a folder, .iso, raw .bin via .cue, zip, and zip holding an image             |
| `stm_film_test.gd`        | Cinepak key and inter frames decode to the exact pixels; an .STM becomes JPEG frames and a WAV; a grey film takes its header's palette |
| `intro_test.gd`           | the parts a copy has play in order with their fades and end by themselves; a key, click or pad button skips; the setting |
| `original_import_test.gd` | import lays the files out as the game reads them; a failed one keeps the old copy (`RF_DISC=<copy>`: a real CD too) |
| `launcher_test.gd`        | no files → PLAY greyed; wrong folder; H for help; a copy read → PLAY lit; a Recomp copy or --play goes straight in |
| `lan_beacon_test.gd`      | an announcement reads as a game (not another game's or version's); a host over localhost is heard, then forgotten |
| `webrtc_test.gd`          | the WebRTC extension is there, and two peers in one process link and swap a message each way               |
| `random_options_test.gd`  | the ★ Random tab: a pick is saved and makes the same seed's map again of that kind and by those rules; a small map has no isthmus or bend; an id with its options gives that map |
| `scenery_test.gd`         | every scenery has Tropical's entries; Tropical leaves the tiles' colours alone; every scenery draws the same roads, kerbs, tufts and pebbles in the same places; Winter's snow, firs and whitewashed mine; the setting and the title backdrop |
| `daylight_test.gd`        | the day-night cycle: noon is the scenery's own light; the day wraps without a jump (the light changes sides of the sky only while it is out); six minutes of daylight, two of night; the night keeps a third of noon's light; in a match Day has no cycle, Cycle shades the sea, the pool's sky, the track marks and the snow, turns the sun in steps, stops with the pause, and turning it off (from the settings over the match too) puts the light back |
| `online_match_test.gd`    | same version on, another or none turned away; the host's map arrives whole (a random one too); a custom map kept once |
| `big_picture_test.gd`     | started from Big Picture: windowed plays full screen, unsaved; another mode stays; the player's pick wins |
| `prepare_test.gd`         | the setup step: wrong-input for a non-disc, progress 0 → 1, already built on a rerun or without the copy; an older format read again |
| `recomp_achievements_test.gd` | the hub list matches medals and boards; as the launcher: hello, earlier medals, live ones, quiet, reconnects, board times |
| `guest_prediction_test.gd` | a host and a guest in one process over a 150 ms round trip with jitter and loss: the guest's vehicle answers within two ticks, corrections stay small, both sides agree at rest and after a dead line, the host's vehicle moves every tick; the guest's camera frames its vehicle coming up, and a helicopter's blades come up folded; the host's camera pick goes for the guest's view; a tower shot down on the host brings down its gates and breaks a wall 40 ticks apart, and the guest ends with the same map; going down, the guest's view fades out at the host's tick and its pool comes in from black; up and down, the guest's own pad shows the lift's deck under its jeep and the hatch's halves aside for it; its tank shot, the guest's camera looks at the spot, then home |
| `console_test.gd`         | the console between the pool and the match, by numbers read live from the original: the pool's screen shows the vehicle, the count and the ammo; the plates start up at the lift script's launch tick, 69 ticks to the top, dark and empty until the vehicle is up, then the gauges fill at 0.6 px a tick; down again in 50; the fades leave the console alone |
| `bunker_rise_test.gd`     | each bay's lift script tick by tick (the view hands over 184, 186, 146 and 148 ticks after the pick; the climb, the roll, the rise, the fade); in a match its sounds at the script's ticks (for the tank PreRaise at full rate as the empty lift climbs from the lower row, then PreRaise as it rolls on, Raise once as the lift starts up), the pool black at the hand-over and the match fading in; in the pool's cut each vehicle rolling along its own bay's floor onto the lift standing level with it (the lower row's where the lift waits) before it rides up, and the lift's hazard blocks inside its platform; the pad's lift in the match: the deck (the hatch in one piece) level under the vehicle from 32 px down at 0.3 px a tick, up on the 107th, the hatch's halves sliding apart to the sides and out of sight after the 60th, the shut hatch and no deck the tick it is up; going down the halves back from the 10th tick and 3 px apart on the 60th; the pad unlit and the vehicle shown only between the halves on the lift, no fire button taking it down before the lift is up, then the jeep standing 98 ticks on an unlit pad while its engine starts and the tank and the ASV driving themselves off for 15, controls refused, the tank left alone coming to a stand where the original does; the pool fading in and refusing picks and the map for its first 15 ticks; going down: no sound, a steady 0.3 px a tick, the match fading out from tick 55, the pool on 69 with nothing rolling back; out of the bunker and back: the helicopter's blades stay folded in the motor pool and on the lift, spread on the pad before they spin, and after landing stop along the body, whirr and fold before the pad goes down (a guest sees the same); the camera starts straight down from far off, closes in low on the lift, then hands back to the follow |
| `original_camera_test.gd` | the original's follow camera: its ramps against the web remake's live logs, the 30-tick speed latch, the air-threat tilt, the trail; in a two-player match the lift rise, its lens and framing at rest and at speed, the flag look, and switching back to Open Fire's camera; down the lift, both styles tilting down and closing in, the original's by the numbers logged live, and swinging past straight down on the way back up; a tank shot or drowned and a helicopter shot down, the look staying over the spot, then turning home at the skull screen, without a jump, even out of a flag look, from 400 px off by the numbers logged live and in Open Fire's style no faster than the original; each kind's far framing at full throttle |
| `sound_mix_test.gd`       | the sound records (volumes, priorities, which loop, the engines' rates; with the files, each file there); the original's sound mixer, by numbers worked out by hand: gain by distance, volume and pan, a pulled-back view hearing less, one ear each in hotseat, six explosions turning a reload down to −22 dB, 15 voices, a sound out of earshot dropped, or (once heard) playing on until its channel comes round again; the one-sided copies of a sample; the gate's clunk as it shuts; `Audio`'s players following the mix |

The other tests (`destruction_fx`, `drone`, `impact_sfx`, `jeep_float`, `online_board`, `troop`, `volume`) each describe
what they check at the top of the file.

## Art tools

Re-run these after changing models, terrain or the logo. The ones marked "window" need a display, not `--headless`.

| Tool                            | Writes                                                                     |
| ------------------------------- | -------------------------------------------------------------------------- |
| `tools/render_editor_tiles.gd`  | `assets/editor_tiles.png`, the editor's low-poly tile atlas (window)       |
| `tools/render_icon.gd`          | `tools/icon_art/icon_jeep.png` (and `-- small`: `icon_jeep_small.png`), input for `make_icons.py` (window) |
| `tools/render_vehicle_icons.gd` | `assets/vehicles/*.png`, the fallback fleet-list icons (window)            |
| `tools/render_team_colors.gd`   | a sheet of every team colour on the models (window)                        |
| `tools/make_icons.py`           | `icon.png` and `assets/favicon.ico` (needs Pillow)                         |
| `tools/make_logo.py`            | `assets/logo.svg`, the title lettering; run `render_splash.gd` after it    |
| `tools/render_splash.gd`        | `assets/splash.png`, the boot splash, from `assets/logo.svg`               |

`tools/compare_buildings.gd` draws each building as the original did next to ours, for checking the models. It reads
the original's shapes from the web remake (`--web=<folder>`), which isn't public, so it only works for maintainers who
have that project.

## Releases

`.github/workflows/release.yml` builds a release and makes a draft of it, which you publish. To make one:

1. Set `config/version` in `project.godot` (the version players see in the launcher, on the title and in About) and
   merge that.
2. Tag the merged commit with the same version and push the tag. An annotated tag's message, a line or two per change
   for players, heads the release notes and the game's update screen:

   ```bash
   git tag -a v0.2.0 -m "Faster map loading" -m "- New lift sound"
   git push origin v0.2.0
   ```

   Pictures can go in the notes too. Commit them to `docs/images/` first (they have to be in the tagged commit),
   and end the message with a heading and one line per picture, its address pinned to the tag:

   ```bash
   git tag -a v0.2.0 --cleanup=whitespace -F notes.txt
   ```

   ```markdown
   Winter, and day and night.

   - Winter: the same islands under snow

   ## Pictures

   ![Winter on Dawn Crossing](https://raw.githubusercontent.com/return-fire/openfire/v0.2.0/docs/images/winter.jpg)
   ```

   In the release notes the workflow puts what follows the heading after the how-to-play lines, above GitHub's
   list of changes. The heading matters: the game's update screen shows the lines above the first heading as
   text, and versions up to 0.1.2 would show a picture's line there too. `--cleanup=whitespace` matters as well: without it git takes a
   line that starts with `#` for a comment and drops the heading.
3. Check the draft on the [releases page](https://github.com/return-fire/openfire/releases) once the workflow is done:
   the notes, the three files and the VirusTotal table. Only people who can write to the repository see it. Then
   publish it there (Edit → Publish release), or with `gh release edit v0.2.0 --draft=false`. From then on the game and
   Recomp Launcher offer it to players.

Releases are immutable: a published release's files can't be changed, though its notes can. If something is wrong with
the draft's files, delete the draft and make the next version, because the tag can't be moved either.

The workflow checks the tag against `project.godot`, exports the three presets with Godot 4.8 and its export templates
(both downloaded from Godot's own GitHub release and checked against their SHA-512), and puts these in the draft:
`OpenFire-v<version>-Windows-x64.zip`, `-macOS-universal.zip` and `-Linux-x64.tar.gz`, each with `recomplauncher.json`,
`LICENSE` and `CREDITS.md` beside the program. A version with a `-` in it (`0.2.0-beta.1`) becomes a
pre-release, which neither the game nor Recomp Launcher offers to players. Keep those file names: the game's update
check and Recomp Launcher both pick a file by them. A pull request that changes the workflow, the export presets or
`recomplauncher.json` runs the build without making a release, and so does Actions → Release → Run workflow, which keeps
the files as the run's artifact. The `release tags` ruleset stops a `v*` tag being moved or deleted once it's pushed.

Once the draft is made, `.github/workflows/virustotal.yml` uploads the three downloads and the program inside each to
VirusTotal (`tools/virustotal.py`) and adds a table of the results, with links to the reports, to the end of the release
notes, after GitHub's list of changes. Recomp Launcher's reviewers check these, so publish the draft when the table is
there. It takes about 10 minutes, because the free API allows 4 requests a minute, and it needs the `VIRUSTOTAL_API_KEY`
repository secret. Without the secret it warns and skips the scan. To scan a release again, or one published before the
workflow existed, use Actions → VirusTotal → Run workflow with its tag. A re-run replaces the table. Large unsigned Godot
programs sometimes get a flag or two from machine-learning or heuristic engines. Those are worth reporting to the vendor
as false positives.

The export presets (`export_presets.cfg`) write into `export/` (gitignored), each leaving out `media/`, `tests/` and
`tools/`, so a build carries none of the original's files. To build by hand, install Godot 4.8's export templates
(Editor → Manage Export Templates), then:

```bash
Godot --headless --path . --export-release "Windows Desktop" export/windows/RFire.exe
Godot --headless --path . --export-release "macOS" "export/macos/Open Fire.zip"
Godot --headless --path . --export-release "Linux" export/linux/OpenFire.x86_64
```

Godot signs the macOS app ad-hoc. The workflow's `sign-macos` job then signs it again with the Developer ID
certificate, has Apple notarise it and staples the ticket (`tools/sign-macos.sh`, Apple's own `codesign`, `notarytool`
and `stapler` on a macOS runner), so it opens like any other app. Before notarising, it starts the signed app headless
to check that it still loads the WebRTC library. It needs these repository secrets:

| Secret | What |
| --- | --- |
| `MACOS_CERTIFICATE` | The Developer ID Application certificate with its private key, exported from Keychain Access as a `.p12`, in base64 (`base64 -i cert.p12`) |
| `MACOS_CERTIFICATE_PASSWORD` | The password the `.p12` was exported with |
| `NOTARY_KEY` | An App Store Connect API key: the text of its `.p8` file |
| `NOTARY_KEY_ID` | That key's ID |
| `NOTARY_ISSUER_ID` | For a team key only: the issuer ID shown above the list of keys. An individual key has none, so leave it unset |

Only the developer account's Account Holder can make a Developer ID Application certificate: Xcode → Settings →
Accounts → Manage Certificates → + → Developer ID Application, or, if Xcode refuses, a certificate request from Keychain
Access (Certificate Assistant → Request a Certificate From a Certificate Authority, saved to disk) uploaded at
developer.apple.com → Certificates → + → Developer ID Application (G2 Sub-CA). It lasts about a year: a new one means
new `MACOS_CERTIFICATE` and `MACOS_CERTIFICATE_PASSWORD` secrets, and builds signed with the old one keep opening,
since their signatures carry Apple's timestamp. The API key comes from App Store Connect: a team key (Users and Access
→ Integrations → Team Keys, with the Developer role) where the account has them, or else an individual key (your name
at the top right → Edit Profile → Individual API Key). Either key's `.p8` can be downloaded only once. Without the
secrets (a fork's pull request, say) the job warns, the macOS build stays ad-hoc signed and the release notes tell
players to right-click → Open the first time. To sign a build by hand on a Mac with the certificate in its keychain:

```bash
SIGN_IDENTITY="Developer ID Application: …" NOTARY_KEY_FILE=AuthKey_….p8 NOTARY_KEY_ID=… NOTARY_ISSUER_ID=… \
  tools/sign-macos.sh OpenFire-v0.2.0-macOS-universal.zip
```

### Updates

When the launcher opens, an exported game asks GitHub for the latest release (`scripts/updater.gd`). If it's newer,
the status lamp turns amber. U opens the update screen with the notes, and there U downloads the file for this system,
checks it against the SHA-256 GitHub keeps, swaps it in beside the program and restarts. The replaced files wait in
`.openfire-update/` beside the program until the next start. Where the folder isn't writable, or macOS runs the app
from a temporary copy, U opens the release page instead. There's no check under Recomp Launcher (`RECOMPLAUNCHER` is
set, and its manifest passes `--no-update-check`), from source, or when Configure → Startup turns it off.

## Where things came from

Open Fire grew out of an earlier web remake of Return Fire, which isn't public. Several pieces were ported from it,
and code comments that name `.ts` files (`src/game/Game.ts`, `ui/tacticalMap.ts` and so on) point into that project.

`data/` was generated by that project's export (`pnpm godot:data`) and is committed here, so neither playing nor
working on the game needs it. It holds tables worked out from the original game: tile classes, shapes and heights,
collision volumes, structure hit points, water levels and tile colours (`tiles.json`), the destruction effects
(`destruction.json`), vehicle stats (`vehicle-stats.json`), the list of the original's maps (`maps.json`) and every
shape's, vehicle's and object's (soldier, flag) collision volumes with their heights (`volumes.json`, from that
project's `catalog/original-volumes.json`; rounds and the turrets' tracer test against these). `data/editor_tiles.json`
is the one file there that is written by hand.

Code comments also name functions and addresses in the original's program (`sub_418120`, `0x44F850` and so on). They
record where a behaviour or a number came from, so the next change can check against the original.

World units match the web remake: 4 wu per tile, x east, z north. Godot space is `(x, y, -z)`.

## Not yet done

See the open issues on GitHub. Recently ported: broken bridge spans keep a stub toward each neighbour that still
stands (`TerrainView._rebuild_stubs`, after `sub_402EA0`), and vehicles on water skim with a wake that starts, loops
and runs out as the original's does (`Vehicle._update_skim`, `sub_41BBA0`).
