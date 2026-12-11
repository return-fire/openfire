## Flag reveal camera (original `sub_419390`): when the real flag house falls, the attacker's camera looks at the
## flag for 120 ticks (2 s) if their vehicle is within 320 px (40 units), then follows the vehicle again. Only that
## player's view moves; a far-off attacker's view does not.
##   Godot --headless --path godot --fixed-fps 60 -s tests/flag_look_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _drive_near(game: Game, seat: Game.Seat, at: Vector2) -> void:
	game.deploy(seat, "tank")
	var v := seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	v.x = at.x
	v.z = at.y


func _initialize() -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap101")[0]
	var game := Game.new()
	root.add_child(game)
	game.start(entry, Game.Mode.HOTSEAT)
	game.turrets._turrets.clear()
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	var seat := game.seats[0]
	var foe := game.seats[1]
	seat.local = false
	foe.local = false

	# Seat 0 attacks team 1's real flag house from 9 units (72 px) south, as the dxwnd check did.
	var flag: Dictionary = game.flags[foe.team]
	flag["relocations"] = -1  # no slipping away to another house
	var house: Vector2i = flag["building"]
	var c := game.world.cell_center(house.x, house.y)
	_drive_near(game, seat, c + Vector2(0, -9.0))
	_drive_near(game, foe, game.world.cell_center(house.x, house.y) + Vector2(60, 0))  # defender: not the attacker
	await physics_frame
	var cam: FollowCamera = seat.view.camera
	cam.snap_to(MapWorld.to_3d(seat.vehicle.x, seat.vehicle.z))
	game.world.set_stage(house.x, house.y, MapWorld.Stage.DESTROYED)
	await process_frame
	_check(cam.is_looking(), "the attacker's camera looks at the flag")
	_check(not foe.view.camera.is_looking(), "the defender's camera does not")
	for i in 60:
		await process_frame
	var want := MapWorld.to_3d(c.x, c.y) + Vector3(0, FollowCamera.FLAG_LOOK_HEIGHT, 0)
	_check(cam._focus.distance_to(want) < 1.0, "after 1 s it is centred on the flag (off by %.2f)" % cam._focus.distance_to(want))
	for i in 70:
		await process_frame
	_check(not cam.is_looking(), "after 120 ticks it hands back to the follow camera")

	# Another real flag house far from the attacker: no look.
	var flag2: Dictionary = game.flags[seat.team]
	flag2["relocations"] = -1
	var home: Vector2i = flag2["building"]
	var hc := game.world.cell_center(home.x, home.y)
	foe.vehicle.x = hc.x + 50.0  # 400 px away
	foe.vehicle.z = hc.y
	game.world.set_stage(home.x, home.y, MapWorld.Stage.DESTROYED)
	await process_frame
	_check(not foe.view.camera.is_looking(), "an attacker 400 px away keeps the follow camera")

	game.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
