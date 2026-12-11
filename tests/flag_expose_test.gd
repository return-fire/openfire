## The flag shows once its house is damaged, but a jeep can only take it once the house is destroyed (original, web
## `flagBase.data.stage === 2`). After a local win, the confirm keys continue to the map selector instead of the menu.
##   Godot --headless --path godot --fixed-fps 60 -s tests/flag_expose_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _initialize() -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap101")[0]
	var game := Game.new()
	root.add_child(game)
	game.start(entry, Game.Mode.HOTSEAT)
	game.turrets._turrets.clear()
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	var flag: Dictionary = game.flags[1]
	flag["relocations"] = -1  # no slipping away to another house
	var b: Vector2i = flag["building"]
	_check(flag["state"] == "hidden", "starts hidden")
	game.world._set_stage(b.x, b.y, MapWorld.Stage.DAMAGED)
	_check(flag["state"] == "ground" and game.flag_locked(1), "a damaged flag house shows the flag, locked in")

	var seat := game.seats[0]
	seat.local = false
	game.deploy(seat, "jeep")
	var v := seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	var at: Vector2 = flag["pos"]
	for i in 3:
		v.x = at.x
		v.z = at.y
		await physics_frame
	_check(flag["state"] == "ground" and not v.carrying_flag, "the jeep can't take it from the damaged house")
	game.world._set_stage(b.x, b.y, MapWorld.Stage.DESTROYED)
	for i in 3:
		v.x = at.x
		v.z = at.y
		await physics_frame
	_check(flag["state"] == "carried" and v.carrying_flag, "once the house is destroyed the jeep takes it")

	var went := []
	game.continue_requested.connect(func() -> void: went.append("continue"))
	game.exit_to_menu.connect(func() -> void: went.append("menu"))
	game._win(0)
	var enter := InputEventKey.new()
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	game._unhandled_input(enter)
	_check(went == ["continue"], "Enter after a win goes on to the map selector (got %s)" % [went])

	game.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
