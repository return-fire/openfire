## The debug "All levels" switch opens a later level that has not been won, and remembers the choice.
## The player's saved settings are restored afterwards.
##   Godot --headless --path godot -s tests/progress_test.gd
extends SceneTree


func _initialize() -> void:
	var settings: Dictionary = Progress.section("settings")
	var had: bool = settings.has("unlock_all")
	var old = settings.get("unlock_all", false)
	var old_flag: bool = Progress.unlock_all
	var maps: Array = [{"id": "__unlock_probe__", "playerMode": "1player", "level": 2}]
	var failures: Array[String] = []

	Progress.set_unlock_all(false)
	if Progress.level_unlocked(maps, "1player", 3):
		failures.append("level 3 stays locked while All levels is off")
	Progress.set_unlock_all(true)
	if not Progress.level_unlocked(maps, "1player", 3):
		failures.append("All levels opens level 3")
	if Progress.setting("unlock_all", false) != true:
		failures.append("All levels is saved")

	if had:
		Progress.set_unlock_all(bool(old))
	else:
		Progress.section("settings").erase("unlock_all")
		Progress.save()
	Progress.unlock_all = old_flag
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
