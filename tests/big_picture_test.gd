## Started from Recomp Launcher's Big Picture mode (`Display.big_picture`, from RECOMPLAUNCHER_MODE=bigpicture): a
## windowed setting plays full screen without being changed, another saved mode stays as it is, and a mode the player
## picks wins for the rest of the session. Runs on a scratch data folder.
##   Godot --headless --path . -s tests/big_picture_test.gd
extends "res://tests/test_base.gd"

var _dir := OS.get_user_data_dir().path_join("big-picture-test")


func _initialize() -> void:
	Updater.remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir)
	GamePaths.data_override = _dir
	_check(Display.big_picture == (OS.get_environment("RECOMPLAUNCHER_MODE") == "bigpicture"), "it follows RECOMPLAUNCHER_MODE")

	Display.big_picture = true
	Progress.set_setting("window_mode", "windowed")
	_check(Display.mode() == "fullscreen", "a windowed setting plays full screen")
	_check(Progress.setting("window_mode", "") == "windowed", "without changing the saved setting")
	Progress.set_setting("window_mode", "exclusive")
	_check(Display.mode() == "exclusive", "exclusive full screen stays exclusive")

	Display.set_mode("windowed", root)
	_check(not Display.big_picture and Display.mode() == "windowed", "a mode the player picks wins")

	Display.big_picture = false
	Progress.set_setting("window_mode", "windowed")
	_check(Display.mode() == "windowed", "outside Big Picture, windowed is a window")
	Updater.remove_tree(_dir)
	_finish()
