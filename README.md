<p align="center"><img src="assets/logo.svg" alt="Open Fire" width="400"></p>

<p align="center">
A low-poly capture-the-flag war game for one or two players.<br>
A fan remake of <b>Return Fire</b> (Silent Software, 1996), made with Godot.
</p>

<p align="center"><a href="https://recomplauncher.com/game/openfire"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a></p>

![The title menu: a squad of brown vehicles parked on a generated island](docs/images/title.jpg)

Each side has an underground bunker, a motor pool of jeeps, tanks, helicopters and amphibious ASVs, and a flag hidden
in one of its flag houses. Send your vehicles out one at a time, find the enemy flag by blowing up their flag houses,
and drive it home in a jeep before they get yours.

- **Training:** single player, through the original's nine levels.
- **Tournament:** a second player in hotseat split screen on one keyboard (or two gamepads), or the computer on three
  skill levels.
- **Online:** two computers over a LAN or the internet.
- **Random maps:** a fresh map whenever you want one, built like the originals with several walled bases joined by roads: islands, atolls, bends and isthmuses, small to large.
  Pick the size, the shape, how heavily it is defended, each side's fleet and whether anyone flies.
- **Winter:** the same islands under snow, with firs for palms and snow falling. Pick it in Configure → Screen; it is
  only how your own screen looks, so it works on every map and online.
- **Day and night:** set Time of day to Cycle in Configure → Screen and dusk, a moonlit night and dawn pass over the
  match, a day in ten minutes. Also only how your own screen looks: nothing is hidden at night.
- **The original's camera:** set Camera to Original in Configure → Screen to play with the 1996 game's follow camera:
  close in at 45° when still, pulling back and tilting to 70° at speed. Both players use the same one; online, the
  host's.
- **The original's intro:** the logos and the burning title film play when the game starts, from your copy. Any key
  skips them; Configure → Startup turns them off. If your files were read by 1.1.1 or earlier, press LOCATE once more
  to bring them in.
- **Map editor:** paint your own maps and test-drive them at once.
- **Hall of Fame and medals:** best times per map and 27 badges to earn.

| Split screen | Motor pool | Map editor |
| --- | --- | --- |
| ![Two players in split screen, a tank and a helicopter](docs/images/hotseat.jpg) | ![The motor pool: four bays and the lift](docs/images/motorpool.jpg) | ![The map editor with a generated island](docs/images/editor.jpg) |

| Winter | Day and night |
| --- | --- |
| ![Winter: a base on the map Dawn Crossing under snow, with firs and snow falling](docs/images/winter.jpg) | ![The same base at noon, dusk, night and dawn](docs/images/day-night.jpg) |

## You need Return Fire

<img src="docs/images/launcher.jpg" alt="The launcher asking for the game files" width="235" align="right">

Open Fire ships none of the original's files. It plays the maps, sounds, music and films of **your own copy**
of Return Fire for PC (1996). That can be the CD, a copy of its files, or a disc image (`.iso`, or `.cue`/`.bin`, or a
`.zip` of either).

**No CD?** Return Fire isn't sold any more, but the Internet Archive keeps a
[disc image of the European release](https://archive.org/details/ReturnFireEuropeEnFrDeEsIt). Download its `.zip`
(304 MB) and pick it as it is; there is no need to unpack it.

On the first start, the launcher asks for your copy: press **L** (LOCATE) and pick it, or drop it on the window. It
copies what the game needs into its own data folder, about 120 MB in some 15 seconds, and never needs the copy again.
Then press **P** to play.

Open Fire is a fan project. It is not affiliated with or endorsed by Silent Software or anyone holding rights to Return
Fire.

<br clear="right">

## Get it

Download a build for Windows, macOS or Linux from the [Releases](https://github.com/return-fire/openfire/releases) page
and unzip it.

- **Windows:** run `RFire.exe`. Placed in (or next to) an installed Return Fire, it finds the files by itself.
- **macOS:** `Open Fire.app` (Apple Silicon and Intel), signed and notarised by Apple. Version 0.1.2 and earlier
  aren't: the first time, right-click the app and choose Open.
- **Linux:** run `OpenFire.x86_64` (mark it executable if your unzip tool didn't).

Or install it through [Recomp Launcher](https://recomplauncher.com/game/openfire), which keeps it up to date.

**Updates:** the launcher shows your version at the bottom right. When a newer release is out, its lamp turns amber:
press **U** to read what changed, then **U** again to download it and restart. The check asks GitHub for the latest
release when the launcher opens and sends nothing else. Turn it off in Configure → Startup. Under Recomp Launcher the
game doesn't check: Recomp Launcher updates it.

**From source (any system):** install [Godot](https://godotengine.org/download) 4.8 or later, open this folder in it
and press F5 (for online play by code, run `tools/fetch-webrtc.sh` once first). Or from a terminal (macOS path shown):

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

## How to play

You start in the motor pool. Pick a vehicle and it rides the lift up to your bunker pad.

- **Jeep:** fast, throws grenades, and inflates floats to cross water (J). Only a jeep can carry a flag.
- **Tank:** slow and tough, with a turret you turn with Q and E (K centres it).
- **Helicopter:** flies over everything; K switches between shells and missiles. It refuels only in the motor pool.
- **ASV:** amphibious, fires missiles straight ahead (turn the whole vehicle to aim), lays mines (K). Once
  armed, a mine goes off under any vehicle, yours included.

Stop on any intact fuel or ammo depot pad to refill. To swap vehicles, stop on your bunker pad and press a fire button.
A jeep bringing the enemy flag home wins just by driving onto the pad. Two-player games can start with a ceasefire of
up to 10 minutes: time to lay mines and move your flag before anyone can get hurt.

## Controls

| Action                         | Player 1 | Player 2 (hotseat)             |
| ------------------------------ | -------- | ------------------------------ |
| Drive                          | W A S D  | Numpad 8 5 4 6 or arrows       |
| Turret (tank), heli strafe     | Q E      | Numpad 7 9 or , .              |
| Primary / secondary / third    | H J K    | Numpad − + Enter, or / \ Enter |

Playing alone (single player or online), player 1 can also use the arrows and Space / Shift / Ctrl. In the motor
pool, the turn keys choose a bay and forward or primary deploys (1–4 deploy at once when alone). M toggles music, Esc
pauses. Keys can be changed under CONFIGURE → CONTROLS.

**Gamepads:** left stick or d-pad drives, right stick turns the turret (helicopter: strafes), A / B / X
fire, Start pauses. In the motor pool the d-pad chooses, A deploys and B shows the map. In hotseat, player 1 has
controller 1 and player 2 controller 2.

## Online

1. **Host:** New game → Online → Host game → pick a map, one of your own from the editor too. The field radio gives
   you a six-letter code (C copies it).
2. **Join:** New game → Online → Join game → type the host's code → Connect. On the same network the host's game is
   also in the list under GAMES ON YOUR NETWORK.

No port forwarding: the field radio introduces the two computers, which then link directly, or through a relay when
a router won't allow that. The field radio is our own small service on Cloudflare
([godot-rendezvous](https://github.com/PetterRuud/godot-rendezvous)); it sees the two computers' IP addresses to
link them, and keeps nothing after the game starts. Without the internet, the host's lobby shows this computer's
addresses instead: the other player types one under "Or an address on your network" (UDP port 24680, same network).
Allow the game through the firewall when asked.

Both players need the same version of Open Fire. The host's map comes with the match, so the other player doesn't
need it, and a map from the editor is kept in their ADD-ONS as "<name> (from <host>)".

## Map editor

Title menu → MAP EDITOR. Paint the 128×128 tile grid with the game's own tiles, set the fleets and the map's name, and
press **Test drive** to play it straight away. Maps are saved as `.rfm` files, the same format as the original's, and
show up under ADD-ONS in the level list. Drag paints, Shift-drag fills a box, Alt-click picks a tile, right-drag or
Space pans, the wheel zooms, Ctrl+Z / Ctrl+Shift+Z undo and redo, Ctrl+S saves. RANDOM MAP starts from a generated
island.

## Working on Open Fire

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md): how the game is put together, where the original's files come from,
command-line switches, the tests and the art tools. Bug reports and pull requests are welcome:
[CONTRIBUTING](.github/CONTRIBUTING.md) says how.

## Licence

Open Fire is free software under the GNU General Public License, version 3 ([`LICENSE`](LICENSE)). The fonts keep
their own licence (SIL Open Font License). [`CREDITS.md`](CREDITS.md) lists everything that isn't the project's own
work. The original's art, maps, sounds and music reach the game only from the player's copy.
