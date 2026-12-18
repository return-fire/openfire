## Flags, on the first two-player map, each part on a match of its own:
## - showing: the flag shows once its house is damaged, but a jeep can only take it once the house is destroyed
##   (original, web `flagBase.data.stage === 2`). After a local win, the confirm keys continue to the map selector.
## - the look (original `sub_419390`): when the real flag house falls, the attacker's camera looks at the flag for 120
##   ticks (2 s) if their vehicle is within 320 px (40 units), then follows the vehicle again. Only that player's view
##   moves; a far-off attacker's view does not.
## - your own flag (original, web `updateCaptureTheFlag` / `releaseCarriedFlag`): your jeep can pick up your own exposed
##   flag and drop it somewhere else. Carrying it is no win and plays no flag music; taking it down the lift or losing
##   the jeep hides it again in one of your flag houses. The enemy's jeep can still take it from where it was dropped.
## - drifting (web `flagGroundPhysics.ts`, original 0.1 px/tick): a flag dropped at sea drifts back toward the last dry
##   place it was, easing in over 2 s up to 0.75 wu/s, and stops once it reaches land; one that was never on land heads
##   for the nearest shore. A flag on land stays put.
##   Godot --headless --path . --fixed-fps 60 -s tests/flag_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	await _showing()
	await _look()
	await _own_flag()
	await _drift()
	_finish()


## A hotseat match on the first two-player map, its soldiers and drones still; `turrets`: its gun towers left standing.
func _match(turrets: bool) -> Game:
	var game := Game.new()
	root.add_child(game)
	game.start(_map_entry("2player_l1_rfmap101"), Game.Mode.HOTSEAT)
	if not turrets:
		game.turrets._turrets.clear()
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	return game


func _over(game: Game) -> void:
	game.queue_free()
	await process_frame


func _showing() -> void:
	var game := _match(false)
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
	await _over(game)


func _drive_near(game: Game, seat: Game.Seat, at: Vector2) -> void:
	game.deploy(seat, "tank")
	var v := seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	v.x = at.x
	v.z = at.y


func _look() -> void:
	var game := _match(false)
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
	await _over(game)


func _own_flag() -> void:
	var game := _match(false)
	var seat := game.seats[0]
	var foe := game.seats[1]
	seat.local = false  # drive both from `seat.input`
	foe.local = false
	var flag: Dictionary = game.flags[0]

	# Expose our flag beside the pad and drive onto it.
	game.deploy(seat, "jeep")
	var v := seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	var spot := seat.pad + Vector2(10, 0)
	flag["state"] = "ground"
	flag["pos"] = spot
	v.x = spot.x
	v.z = spot.y
	await physics_frame
	await physics_frame
	_check(flag["state"] == "carried" and flag["carrier"] == seat.slot, "our jeep picks up our own exposed flag")
	_check(v.carrying_own_flag and not v.carrying_flag, "it counts as our own flag, not the enemy's")
	seat.local = true  # music follows local seats
	game._update_music()
	seat.local = false
	_check(game.audio._music_key == "jeep", "jeep music, not flag music, for our own flag (got %s)" % game.audio._music_key)

	# Drop it somewhere else with the third button.
	v.x = spot.x + 20.0
	seat.input = {"tertiary": true}
	await physics_frame
	await physics_frame
	seat.input = {}
	_check(flag["state"] == "ground" and not v.carrying_own_flag, "the third button drops it")
	_check((flag["pos"] as Vector2).distance_to(Vector2(v.x, v.z)) < 4.0, "it lies where the jeep dropped it")

	# The enemy jeep can take it from there.
	game.deploy(foe, "jeep")
	var fv := foe.vehicle
	fv.rising = 0.0
	foe.state = Game.State.DRIVING
	fv.x = flag["pos"].x
	fv.z = flag["pos"].y
	for i in 5:
		await physics_frame
	_check(flag["state"] == "carried" and flag["carrier"] == foe.slot and fv.carrying_flag, "the enemy jeep picks it up from the drop spot")
	fv.take_damage(9999.0, true)
	await physics_frame
	_check(flag["state"] == "ground", "it drops again when the enemy jeep dies")

	# Pick it up again; driving onto our own pad wins nothing.
	for i in 70:
		await physics_frame  # the drop cooldown runs out
	v.x = flag["pos"].x
	v.z = flag["pos"].y
	await physics_frame
	await physics_frame
	_check(v.carrying_own_flag, "picked up again")
	v.x = seat.pad.x
	v.z = seat.pad.y
	seat.pad_armed = true
	await physics_frame
	await physics_frame
	_check(game.result < 0, "our own flag on our pad is no win")

	# Down the lift: hidden again in an intact flag house of ours.
	game._return_to_pool(seat)
	_check(game.result < 0, "taking it down the lift is no win")
	_check(flag["state"] == "hidden" and flag["carrier"] == -1, "down the lift it is hidden again")
	_check((game.world.flag_buildings[0] as Array).has(flag["building"]), "in one of our flag houses")
	_check(not v.carrying_own_flag, "the jeep no longer carries it")

	# Losing the jeep while carrying it also hides it at home.
	for i in 200:
		await physics_frame
		if seat.state == Game.State.POOL:
			break
	game.deploy(seat, "jeep")
	v = seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	flag["state"] = "ground"
	flag["pos"] = seat.pad + Vector2(10, 0)
	v.x = flag["pos"].x
	v.z = flag["pos"].y
	await physics_frame
	await physics_frame
	_check(v.carrying_own_flag, "picked up for the last check")
	v.take_damage(9999.0, true)
	await physics_frame
	_check(flag["state"] == "hidden" and not v.carrying_own_flag, "losing the jeep hides it at home")
	await _over(game)


func _drift() -> void:
	var game := _match(true)
	var w := game.world
	# A dry cell with open water three tiles east of it: the shore we test from.
	var land := Vector2.INF
	var sea := Vector2.INF
	for row in range(4, MapWorld.ROWS - 4):
		for col in range(4, MapWorld.COLS - 8):
			var a := w.cell_center(col, row)
			var b := w.cell_center(col + 3, row)
			if w.surface(a.x, a.y) == "sand" and w.solid_class(col, row) == "" and w.surface(b.x, b.y) == "water" \
					and w.surface(w.cell_center(col + 2, row).x, a.y) == "water" and w.surface(w.cell_center(col + 1, row).x, a.y) == "water":
				land = a
				sea = b
				break
		if land != Vector2.INF:
			break
	_check(land != Vector2.INF, "found a shore to test on")
	var flag: Dictionary = game.flags[0]

	# Dropped at sea after being carried from the shore: drifts back.
	flag["state"] = "ground"
	flag["pos"] = sea
	flag["last_dry"] = land
	flag["water_sec"] = 0.0
	var start := sea.distance_to(land)
	for i in 60:
		await physics_frame
	var after_1 := (flag["pos"] as Vector2).distance_to(land)
	for i in 60 * 4:
		await physics_frame
	var after_5 := (flag["pos"] as Vector2).distance_to(land)
	print("distance to the shore spot: %.2f → %.2f (1 s) → %.2f (5 s)" % [start, after_1, after_5])
	_check(start - after_1 > 0.05 and start - after_1 < 0.4, "it eases in over the first seconds afloat")
	# 1 s ramping in (≈0.19 wu) then 4 s at about 0.75 wu/s ≈ 3.2 wu in all.
	_check(absf((start - after_5) - 3.2) < 0.5, "it drifts at about 0.75 wu/s toward where it was last dry (%.2f wu)" % (start - after_5))
	for i in 60 * 20:
		await physics_frame
	var p: Vector2 = flag["pos"]
	_check(w.surface(p.x, p.y) != "water", "it comes ashore and stops on land")
	var landed := p
	for i in 60:
		await physics_frame
	_check((flag["pos"] as Vector2).distance_to(landed) < 0.001, "a flag on land stays put")

	# Never on land (say it fell from a jeep that drowned far out): heads for the nearest shore.
	flag["pos"] = sea
	flag["last_dry"] = Vector2.INF
	flag["water_sec"] = 0.0
	var shore := game._nearest_shore(sea)
	var d0 := sea.distance_to(shore)
	for i in 60 * 3:
		await physics_frame
	_check((flag["pos"] as Vector2).distance_to(shore) < d0 - 1.0, "with no dry place known it heads for the nearest shore")
	await _over(game)
