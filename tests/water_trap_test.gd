## The water trap (`AiPlayer._water_lure`, hard only): the computer's jeep with an enemy tank on its tail heads over
## deep water from the shallows on its floats, and a tank driving straight after it drowns; on normal it just goes
## home. On a shipped map, the jeep is put on land a few tiles from deep water with the tank 12 wu behind it, on the
## side away from the water; the tank follows the jeep's trail.
##   Godot --headless --path . --fixed-fps 60 -s tests/water_trap_test.gd
extends "res://tests/test_base.gd"

const MAPS := ["2player_l1_rfmap101", "2player_l1_rfmap102", "2player_l2_rfmap103", "2player_l2_rfmap105"]
const SECONDS := 30.0


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var tried := false
	for id in MAPS:
		var r: Dictionary = await _run(_map_entry(id))
		if r.is_empty():
			continue
		tried = true
		print("%s: lure %s; jeep crossed deep water %s, drowned %s; tank drowned %s after %.1f s" % [id, r["lure"], r["crossed"],
			r["jeep_drowned"], r["tank_drowned"], r["time"]])
		_check(not r["normal_lures"], "%s: on normal the jeep doesn't lay the trap" % id)
		_check(r["crossed"] and not r["jeep_drowned"], "%s: the jeep crosses deep water on its floats" % id)
		_check(r["tank_drowned"], "%s: the tank driving straight after it drowns" % id)
		break
	_check(tried, "a spot for the trap on one of %s" % [MAPS])
	_finish()


## {} when this map has no spot where the jeep would lay the trap.
func _run(entry: Dictionary) -> Dictionary:
	var game := Game.new()
	game.names = ["Tester", "Computer"]
	root.add_child(game)
	game.start(entry, Game.Mode.VS_CPU)
	game.turrets._turrets.clear()
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	game.ceasefire_left = 0.0
	var me := game.seats[0]
	var ai := game.seats[1]
	me.local = false  # the tank runs on `me.input`
	game.deploy(me, "tank")
	game.deploy(ai, "jeep")
	var tank := me.vehicle
	var jeep := ai.vehicle
	tank.rising = 0.0
	jeep.rising = 0.0
	me.state = Game.State.DRIVING
	ai.state = Game.State.DRIVING
	me.pad_armed = true
	ai.pad_armed = true
	if ai.ai._vehicle != jeep:
		ai.ai._new_vehicle(jeep)  # (as its first `drive` would)
	var spot := _trap_spot(game, ai.ai, jeep, tank)
	if spot.is_empty():
		game.queue_free()
		await process_frame
		return {}
	# The same chase on normal: no trap.
	ai.ai.difficulty = 1
	ai.ai._update_lure(tank)
	var normal_lures: bool = ai.ai._lure != Vector2.INF
	ai.ai._lure = Vector2.INF
	ai.ai._lure_looked = false
	ai.ai.difficulty = 2
	jeep.x = spot["jeep"].x
	jeep.z = spot["jeep"].y
	tank.x = spot["tank"].x
	tank.z = spot["tank"].y
	tank.heading = atan2(jeep.x - tank.x, jeep.z - tank.z)
	var out := {"lure": spot["lure"], "normal_lures": normal_lures, "crossed": false, "jeep_drowned": false, "tank_drowned": false, "time": SECONDS}
	# The tank follows the jeep's trail, as a person chasing it does: it steers at where the jeep was, a little under a
	# second back (never closer than 3 wu ahead of the tank).
	var trail: Array[Vector2] = []
	for i in int(SECONDS * 60):
		if not is_instance_valid(jeep) or not is_instance_valid(tank) or jeep.is_destroyed() or tank.is_destroyed():
			out["time"] = i / 60.0
			break
		if i % 6 == 0:
			trail.append(Vector2(jeep.x, jeep.z))
		var aim := trail[maxi(0, trail.size() - 8)]
		var tank_at := Vector2(tank.x, tank.z)
		for k in range(maxi(0, trail.size() - 8), trail.size()):
			aim = trail[k]
			if aim.distance_to(tank_at) > 3.0:
				break
		var to := aim - tank_at
		var err := angle_difference(tank.heading, atan2(to.x, to.y))
		me.input = {"throttle": 1.0, "steer": clampf(err * 2.5, -1.0, 1.0)}
		await physics_frame
		if not is_instance_valid(jeep) or not is_instance_valid(tank):
			break
		var c := game.world.cell_at(jeep.x, jeep.z)
		if not jeep.is_destroyed() and ai.ai._centre_level(c.x, c.y) == 2:
			out["crossed"] = true
		out["jeep_drowned"] = out["jeep_drowned"] or jeep.drowned
		if tank.drowned:
			out["tank_drowned"] = true
			out["time"] = i / 60.0
			break
	game.queue_free()
	await process_frame
	return out


## A land cell a few tiles from deep water where the computer, its jeep there with the tank 12 wu behind it (away
## from the water, on open ground), finds a far shore to lure it to: {jeep, tank, lure}, or {}.
func _trap_spot(game: Game, ai: AiPlayer, jeep: Vehicle, tank: Vehicle) -> Dictionary:
	var w := game.world
	for row in range(2, MapWorld.ROWS - 2):
		for col in range(2, MapWorld.COLS - 2):
			if ai._centre_level(col, row) != 0 or w.solid_class(col, row) != "":
				continue
			var deep := Vector2i(-1, -1)
			for r in range(-3, 4):
				for c in range(-3, 4):
					if w.in_map(col + c, row + r) and ai._centre_level(col + c, row + r) == 2:
						deep = Vector2i(col + c, row + r)
			if deep.x < 0:
				continue
			var at := w.cell_center(col, row)
			var away := (at - w.cell_center(deep.x, deep.y)).normalized()
			var bc := w.cell_at(at.x + away.x * 12.0, at.y + away.y * 12.0)
			if not _open_around(w, ai, bc):
				continue
			var back := w.cell_center(bc.x, bc.y)  # (a cell centre clear all round: nothing to wedge the tank)
			jeep.x = at.x
			jeep.z = at.y
			tank.x = back.x
			tank.z = back.y
			var lure := ai._water_lure(tank)
			if lure != Vector2.INF:
				return {"jeep": at, "tank": back, "lure": lure}
	return {}


## The cell and the eight round it are open dry land.
func _open_around(w: MapWorld, ai: AiPlayer, cell: Vector2i) -> bool:
	for r in range(-1, 2):
		for c in range(-1, 2):
			var n := cell + Vector2i(c, r)
			if not w.in_map(n.x, n.y) or ai._centre_level(n.x, n.y) != 0 or w.solid_class(n.x, n.y) != "":
				return false
	return true
