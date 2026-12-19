## The computer's jeep (issue #55: it lost all eight at one spot). Wide of its way at speed it ran on into a house
## under a gun tower, and the next ones after it: it slows down while it swings round to its next waypoint, and a tower
## that reaches a place where a jeep was lost covers the way until it falls, so no other is sent before that.
## And home with the flag past a rock beside its pad (issue #63: it drove straight at the pad, the rock in the way, and stood
## there pushing for the rest of the match).
##   Godot --headless --path . --fixed-fps 60 -s tests/ai_jeep_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	TileDb.ensure_loaded()
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var tower := Vector2i(60, 52)
	arena.set_tile(tower.x, tower.y, MapRules.TURRET[0])
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.VS_CPU)
	game.set_physics_process(false)
	game.hazards.set_physics_process(false)
	await process_frame
	var seat: Game.Seat = game.seats[1]
	var ai := seat.ai
	var w := game.world
	game.flags[0]["state"] = "ground"
	game.flags[0]["pos"] = w.cell_center(30, 64)
	_check(w.turrets.has(tower) and w.cell_owner(tower.x, tower.y) == 0, "an enemy gun tower off the way")

	game.deploy(seat, "jeep")
	var v := seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	seat.pad_armed = true
	ai._new_vehicle(v)
	ai.prepare()
	var speeds := {}
	for off: float in [0.0, 90.0]:
		v.x = w.cell_center(80, 64).x
		v.z = w.cell_center(80, 64).y
		ai._path.assign([Vector2i(70, 64), Vector2i(69, 64), Vector2i(68, 64)])
		ai._path_i = 0
		var dest := ai._next_waypoint(ai._here())
		v.heading = atan2(dest.x - v.x, dest.y - v.z) + deg_to_rad(off)
		v.drive_speed = 12.0
		v.horizontal_speed = 12.0
		speeds[off] = ai._drive_ground(1.0 / 60.0)["throttle"]
	_check(speeds[0.0] == 1.0 and speeds[90.0] == -1.0, "full on towards its waypoint, braking while it still turns to it (%s)" % speeds)

	_check(ai._route_guard(0).x < 0 and ai._jeep_run_safe(0), "the tower is too far off to cover the way: a jeep may go")
	v.x = w.cell_center(61, 56).x
	v.z = w.cell_center(61, 56).y
	v.take_damage(999.0)
	ai._route_guard_clock = 0.0
	_check(v.is_destroyed() and not v.drowned and ai._route_guard(0) == tower, "a jeep lost in its reach: now it does")
	_check(not ai._jeep_run_safe(0), "…so no jeep is sent")
	w._set_stage(tower.x, tower.y, MapWorld.Stage.DESTROYED)
	_check(ai._jeep_run_safe(0), "until the tower falls")
	game.queue_free()
	await process_frame
	await _home_past_a_rock()
	_finish()


func _home_past_a_rock() -> void:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(55, 69, 77)
	# Two rocks. (What the map's tiles add up to places them in their cells: one tile more or less moves both.)
	arena.set_tile(54, 68, 126)
	arena.set_tile(55, 68, 125)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.VS_CPU)
	game.hazards.set_physics_process(false)
	await process_frame
	var seat: Game.Seat = game.seats[1]
	game.deploy(seat, "jeep")
	var v := seat.vehicle
	v.rising = 0.0
	v.leaving = 0
	seat.state = Game.State.DRIVING
	seat.pad_armed = true
	v.x = seat.pad.x + 0.4  # behind the rock
	v.z = seat.pad.y + 8.0
	v.heading = PI
	game.flags[0]["state"] = "carried"
	game.flags[0]["carrier"] = 1
	v.carrying_flag = true
	seat.ai._new_vehicle(v)
	_check(not seat.ai._clear_to_pad(seat.ai._here()), "a rock is in its straight way to the pad")
	var ticks := 0
	while game.result < 0 and ticks < 1200:
		await physics_frame
		ticks += 1
	_check(game.result == seat.team, "the jeep brings the flag home round it (%.1f s)" % (ticks / 60.0))
	game.queue_free()
	await process_frame
