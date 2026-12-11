## Idle-punishment drones (`Hazards`, original `sub_432ED0` / `sub_433400`): the barrel has to slew onto the target
## before a drone fires, so one hovering right over a tank can't hit it; the cap counts drones per target; a drone
## never spawns inside the other player's box.
##   Godot --headless --path godot --fixed-fps 60 -s tests/drone_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _drone_shots(game: Game) -> int:
	return game.projectiles._shots.filter(func(s) -> bool: return s["weapon"] == "droneShot").size()


func _initialize() -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var game := Game.new()
	root.add_child(game)
	game.start(entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap101")[0], Game.Mode.HOTSEAT)
	game.troops.set_physics_process(false)
	var a := game.seats[0]
	var b := game.seats[1]
	for s in [a, b]:
		s.local = false
		game.deploy(s, "tank")
		s.vehicle.rising = 0.0
		s.state = Game.State.DRIVING
	await physics_frame
	var h := game.hazards
	h.set_physics_process(false)
	h.vehicles = [a.vehicle, b.vehicle]
	var t := a.vehicle

	# Hovering right over the tank: the barrel can't reach that far down, so no shot.
	h._spawn_drone(t)
	var d: Dictionary = h._drones[-1]
	d["pos"] = Vector2(t.x, t.z) + Vector2(0.0, 4.2)
	for i in 30:
		d["heading"] = atan2(t.x - d["pos"].x, t.z - d["pos"].y)
		h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) == 0, "a drone just above its target holds fire (barrel out of reach)")

	# At 8 wu the tank is 35° down: past the barrel's 28° while the drone hovers level.
	d["pos"] = Vector2(t.x, t.z) + Vector2(0.0, 8.0)
	d["pitch"] = 0.0
	for i in 60:
		d["heading"] = atan2(t.x - d["pos"].x, t.z - d["pos"].y)
		h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) == 0, "a level (hovering) drone can't hit a ground target 8 wu off")

	# Nose-down at full speed it reaches: the barrel slews over a few ticks, then it fires.
	d["pitch"] = Hazards.BODY_PITCH_MAX
	d["barrel_pitch"] = -Hazards.BARREL_PITCH_MAX
	d["cooldown"] = 0.0
	h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) == 0, "the barrel must arrive before the first shot")
	for i in 60:
		d["heading"] = atan2(t.x - d["pos"].x, t.z - d["pos"].y)
		h._try_fire(d, t, Vector2(t.x, t.z) - d["pos"], 1.0 / 60.0)
	_check(_drone_shots(game) > 0, "then it fires")

	# Cap 1: tank A already has its drone; B idling still gets one of its own.
	h.cap = 1
	b.vehicle.x = t.x + 200.0
	b.vehicle.z = t.z
	var before: int = h._drones.size()
	h._idle[t] = {"tile": game.world.cell_at(t.x, t.z), "sec": 10.0}
	h._idle[b.vehicle] = {"tile": game.world.cell_at(b.vehicle.x, b.vehicle.z), "sec": 10.0}
	h._spawn_idle_drones(0.0)
	_check(h._drones.size() == before + 1 and h._drones[-1]["target"] == b.vehicle, "the cap counts drones per target")

	# Spawn points stay out of the other player's box.
	b.vehicle.x = t.x + 40.0
	var ok := true
	for i in 200:
		var n: int = h._drones.size()
		h._spawn_drone(t)
		if h._drones.size() > n and Hazards._in_spawn_box(h._drones[-1]["pos"], b.vehicle):
			ok = false
	_check(ok, "no drone spawns inside the other player's box")

	game.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
