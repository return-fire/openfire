## The intro (`Intro`) on a made-up disc (`disc_fixture.gd`) that has one still and the title film: only those parts
## play, in the original's order, each with its fades, then it ends by itself; a key, a left click or a pad button
## skips all of it, Alt alone or a key held down doesn't; the setting and a copy without an intro turn it off.
##   Godot --headless --path . --fixed-fps 60 -s tests/intro_test.gd
extends "res://tests/test_base.gd"

const Fixture := preload("res://tests/disc_fixture.gd")

var _dir := OS.get_user_data_dir().path_join("intro-test")


func _initialize() -> void:
	OriginalImport._remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir.path_join("data"))
	GamePaths.data_override = _dir.path_join("data")
	GamePaths.dev_media = false
	GamePaths.refresh()
	_run.call_deferred()


func _run() -> void:
	_check(not Intro.available() and not Intro.wanted(), "no files: no intro")
	var disc := Fixture.write_folder(_dir.path_join("disc"))
	var reader := DiscReader.open(disc)
	_check(OriginalImport.new(reader, disc).run(), "the made-up disc is read")
	reader.close()
	GamePaths.refresh()
	_check(Intro.parts().map(func(p: Array) -> String: return p[0]) == ["silent", "rf"], "only the parts this copy has, in order")
	_check(Intro.wanted(), "it plays unless turned off")
	Progress.set_setting(Intro.SKIP_SETTING, true)
	_check(not Intro.wanted(), "Configure's Skip turns it off")
	Progress.set_setting(Intro.SKIP_SETTING, false)

	# Left alone: 0.5 s black, the still's 0.5 + 2.5 + 0.5 s, the film's two frames.
	var ended := [false]
	var intro := _open(ended)
	var frames := 0
	var still_lit := 0
	var film_seen := false
	var lit_size := Vector2.ZERO
	while not ended[0] and frames < 600:
		await process_frame
		frames += 1
		if is_instance_valid(intro) and not ended[0]:
			if intro._still.visible and intro._stage.modulate == Color.WHITE:
				still_lit += 1
			lit_size = lit_size.max(intro._still.size)
			film_seen = film_seen or (intro._film.size == intro._stage.size and intro._film.visible and intro._film.texture != null)
	_check(absi(frames - 249) <= 8, "it ends by itself after 4.1 s (%d frames)" % frames)
	_check(absi(still_lit - 151) <= 3, "the still is fully lit for 2.5 s (%d frames)" % still_lit)
	_check(lit_size.x >= 100.0 and lit_size.y >= 100.0, "the still fills the screen (%s)" % lit_size)
	_check(film_seen, "the title film plays, as large")
	await process_frame
	_check(not is_instance_valid(intro), "and it is gone")

	var held := InputEventKey.new()
	held.keycode = KEY_SPACE
	held.pressed = true
	held.echo = true
	var alt := InputEventKey.new()
	alt.keycode = KEY_ALT
	alt.pressed = true
	for e: InputEvent in [held, alt]:
		_check(not await _skips(e), "%s doesn't skip" % e.as_text())
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	for e: InputEvent in [key, click, pad]:
		_check(await _skips(e), "%s skips it" % e.as_text())

	GamePaths.data_override = ""
	GamePaths.dev_media = true
	GamePaths.refresh()
	OriginalImport._remove_tree(_dir)
	_finish()


func _open(ended: Array) -> Intro:
	var intro := Intro.new()
	intro.finished.connect(func() -> void: ended[0] = true)
	root.add_child(intro)
	return intro


func _skips(event: InputEvent) -> bool:
	var ended := [false]
	var intro := _open(ended)
	await process_frame
	root.push_input(event)
	await process_frame
	if not ended[0]:
		intro.queue_free()
	return ended[0]
