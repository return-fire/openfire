# Contributing to Open Fire

Bug reports, ideas and pull requests are all welcome.

## Reporting a bug

Open an issue with the **Bug report** form. It asks for your version (bottom right of the launcher), your system and
how you run the game. For a crash or an error, attach Godot's log (`godot.log`); the form says where to find it.

Something that plays differently from the original counts as a bug too. Say what the original does, and on which map,
if you can.

Never attach the original's files: no maps, sounds, music, films or disc images. They aren't ours to share.

For an idea, or anything that isn't a bug, open a blank issue.

## Changing the game

Read [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md) first. It covers how the game is put together, where the original's
files come from, the command-line switches, the tests and the art tools.

- **Godot 4.8, GDScript.** Don't add plugins or add-ons. The only exception is the WebRTC extension, which
  `tools/fetch-webrtc.sh` fetches.
- **No original files in the repository, ever.** Keep your copy imported in the data folder, or in a `media/` folder
  in the checkout (gitignored).
- **Run the tests.** GitHub runs every test on each pull request. It has no original files, so the tests that need them
  skip there. Run those locally before sending a change that touches gameplay. They're listed in
  [docs/DEVELOPMENT.md → Tests](../docs/DEVELOPMENT.md#tests).
- **Say where a number came from.** When a behaviour or a value comes from the original, name its function or address
  in a comment (`sub_418120`, `0x44F850`), as the rest of the code does.
- **Leave `data/` alone.** Its tables come from an export in a project that isn't public, and the next export
  overwrites them. The exception is `data/editor_tiles.json`, which is written by hand. If a number in `data/` is
  wrong, open an issue.
- **One change per pull request.** Commit subjects name the area first, then what changed, for example
  `Turret tracer: soldiers and a flag lying free let it fire`.

Every pull request needs the maintainer's approval, and the Tests check must pass.

## Licence

Open Fire is free software under the GNU General Public License, version 3. By sending a pull request, you agree that
your change is released under it. Anything you add that isn't your own work, such as a font, a sound or a model, needs
a licence that allows this, and goes in [CREDITS.md](../CREDITS.md).
