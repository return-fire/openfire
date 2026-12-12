## The launcher (`Launcher`): without the game's files PLAY is greyed out and LOCATE lit; a folder without them gives
## "Not Return Fire"; H opens and closes HELP; a copy of the disc (`disc_fixture.gd`) is read on a thread and PLAY lights
## up; P then starts; and Recomp Launcher's copy, already imported, or --play after its setup step goes straight to
## PLAY. Runs on a scratch data folder.
##   Godot --headless --path . -s tests/launcher_test.gd
extends "res://tests/test_base.gd"

const Fixture := preload("res://tests/disc_fixture.gd")

var _dir := OS.get_user_data_dir().path_join("launcher-test")


func _init() -> void:
	verbose = false


func _initialize() -> void:
	OriginalImport._remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir.path_join("data"))
	GamePaths.data_override = _dir.path_join("data")
	GamePaths.dev_media = false
	GamePaths.refresh()
	root.content_scale_size = Launcher.SIZE
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(2)


## Waits for the copy-reading thread, by the clock (up to 30 s): headless frames run as fast as they can, so a frame
## count passes in well under a second on a busy machine, before the thread is done.
func _wait_reading(l: Launcher) -> void:
	var until := Time.get_ticks_msec() + 30000
	while l.state == Launcher.State.READING and Time.get_ticks_msec() < until:
		await process_frame


func _status(l: Launcher) -> String:
	return (l.find_child("Status", true, false) as Label).text


func _run() -> void:
	var l := Launcher.new()
	root.add_child(l)
	await _frames(3)
	_check(l.state == Launcher.State.MISSING, "no files: the launcher says so")
	_check(l.plates["play"].disabled, "PLAY is greyed out")
	_check(l.plates["locate"].has_focus(), "LOCATE is lit")
	_check(_status(l).contains("NO GAME FILES"), "the status line says what to do: %s" % _status(l))

	DirAccess.make_dir_recursive_absolute(_dir.path_join("holiday photos"))
	l.locate(_dir.path_join("holiday photos"))
	await _wait_reading(l)
	_check(l.state == Launcher.State.WRONG, "a folder without the game: 'not Return Fire'")
	_check(_status(l).contains("NOT RETURN FIRE"), "the status line agrees: %s" % _status(l))

	await _key(KEY_H)
	_check(l.state == Launcher.State.HELP, "H opens HELP")
	await _key(KEY_H)
	_check(l.state == Launcher.State.MISSING, "H again closes it")

	var disc := Fixture.write_folder(_dir.path_join("disc"))
	l.locate(disc)
	_check(l.state == Launcher.State.READING, "LOCATE reads the copy")
	_check(l.plates["quit"].disabled, "the plates wait while it reads")
	await _wait_reading(l)
	_check(l.state == Launcher.State.READY, "the copy is in")
	_check(not l.plates["play"].disabled and l.plates["play"].has_focus(), "PLAY lights up")
	_check(_status(l).contains("READY"), "the status line says ready: %s" % _status(l))
	_check(GamePaths.media() == GamePaths.original_dir(), "the game reads the imported copy")
	var played := [false]
	l.play.connect(func() -> void: played[0] = true)
	await _key(KEY_P)
	_check(played[0], "P starts the game")
	l.queue_free()

	# Recomp Launcher hands over the same copy: straight to PLAY.
	var r := Launcher.new()
	r.recomp_path = disc
	var auto := [false]
	r.play.connect(func() -> void: auto[0] = true)
	root.add_child(r)
	await _frames(3)
	_check(auto[0], "Recomp Launcher's copy, already in, goes straight to PLAY")
	r.queue_free()
	await _frames(2)

	# Recomp Launcher after its setup step read the copy (--play): straight to PLAY, no copy needed.
	var p := Launcher.new()
	p.recomp_play = true
	var went := [false]
	p.play.connect(func() -> void: went[0] = true)
	root.add_child(p)
	await _frames(3)
	_check(went[0], "--play with the files in goes straight to PLAY")
	p.queue_free()
	await _frames(2)

	GamePaths.data_override = ""
	GamePaths.dev_media = true
	GamePaths.refresh()
	OriginalImport._remove_tree(_dir)
	for f in failures:
		push_error(f)
	print("OK" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
