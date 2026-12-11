## Tests that play the original's maps, sounds or music call `skip(self)` first. Without the player's imported copy
## or a developer `media/` folder (a fresh clone, the CI run) they print SKIP and exit 0 instead of hanging on missing
## files or passing having checked nothing.
extends RefCounted


static func skip(tree: SceneTree) -> bool:
	if GamePaths.has_media():
		return false
	print("SKIP: needs the original's files (an imported copy or media/)")
	tree.quit(0)
	return true
