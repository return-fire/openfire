## Ceasefire (`Game.ceasefire_sec`): until it runs out neither side can hurt the other (rounds pass through enemy
## vehicles, enemy structures shrug off hits, turrets hold fire, mines wait), then everything counts again. In
## versus computer the AI spends it laying mines with its ASV on the ways in to its base.
##   Godot --headless --path godot --fixed-fps 60 -s tests/ceasefire_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _initialize() -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap102")[0]  # (has turrets)
	var game := Game.new()
	game.ceasefire_sec = 20.0
	root.add_child(game)
	game.start(entry, Game.Mode.HOTSEAT)
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	var a := game.seats[0]
	var b := game.seats[1]
	a.local = false
	b.local = false
	await physics_frame
	_check(game.in_ceasefire(), "a match with a ceasefire starts in it")

	# A tank shell into the enemy tank does nothing, an enemy mine under it waits.
	for s in [a, b]:
		game.deploy(s, "tank")
		s.vehicle.rising = 0.0
		s.state = Game.State.DRIVING
	var at := a.pad + Vector2(14, 0)
	a.vehicle.x = at.x
	a.vehicle.z = at.y
	b.vehicle.x = at.x + 6.0
	b.vehicle.z = at.y
	b.vehicle.heading = 0.0
	var hp := b.vehicle.health
	game.projectiles.spawn({"weapon": "tankShell", "team": a.team, "shooter": a.vehicle, "origin": Vector3(at.x + 3.0, 0.6, at.y), "dir": Vector2(1, 0)})
	game.projectiles._add_mine(Vector2(at.x + 6.0, at.y + 1.0), a.team, 0.0)
	for i in 40:
		await physics_frame
	_check(b.vehicle.health == hp, "rounds and mines don't hurt the enemy during the ceasefire")
	_check(game.projectiles.mine_list().size() == 1, "the enemy mine under it waits")

	# Enemy structures shrug off hits; turrets hold fire at an enemy right beside them.
	var house: Vector2i = game.world.flag_buildings[1][0]
	var hc := game.world.cell_center(house.x, house.y)
	game.projectiles.spawn({"weapon": "tankShell", "team": a.team, "shooter": a.vehicle, "origin": Vector3(hc.x - 4.0, 0.6, hc.y), "dir": Vector2(1, 0)})
	var enemy_turrets: Array = game.world.turrets.filter(func(c: Vector2i) -> bool: return game.world.cell_owner(c.x, c.y) == b.team)
	if not enemy_turrets.is_empty():
		var tc := game.world.cell_center(enemy_turrets[0].x, enemy_turrets[0].y)
		a.vehicle.x = tc.x + 8.0  # well inside its reach
		a.vehicle.z = tc.y
	_check(not enemy_turrets.is_empty(), "the map has an enemy turret to test")
	var turret_shots := 0
	for i in 60 * 4:
		await physics_frame
		for sh in game.projectiles._shots:
			if sh["weapon"] == "turretMissile":
				turret_shots += 1
	_check(game.world.cell_stage(house.x, house.y) == MapWorld.Stage.INTACT, "an enemy flag house can't be damaged")
	_check(turret_shots == 0, "turrets hold fire")

	# Your own mine goes off under you, but its blast spares the enemy parked beside it (no breaking the ceasefire).
	# Your tank sitting on it also sets off your mine under the enemy; lay that one again for the last check.
	var trap := Vector2(at.x + 6.0, at.y - 3.0)
	game.projectiles._add_mine(trap, a.team, 0.0)
	a.vehicle.x = trap.x
	a.vehicle.z = trap.y
	for i in 170:
		await physics_frame
	_check(b.vehicle.health == hp, "your own mine's blast spares the enemy during the ceasefire")
	if game.projectiles.mine_list().is_empty():
		game.projectiles._add_mine(Vector2(at.x + 6.0, at.y + 1.0), a.team, 0.0)

	# Ceasefire over: the mine goes off under the enemy tank.
	game.ceasefire_left = 0.05
	for i in 30:
		await physics_frame
	_check(not game.in_ceasefire(), "the ceasefire runs out")
	_check(b.vehicle == null or b.vehicle.health < hp or b.state != Game.State.DRIVING, "after it, the mine goes off under the enemy")
	game.queue_free()
	await process_frame

	# Versus computer: the AI lays mines during a ceasefire.
	entry = entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap101")[0]
	var cpu := Game.new()
	cpu.ceasefire_sec = 120.0
	root.add_child(cpu)
	cpu.start(entry, Game.Mode.VS_CPU)
	var laid := 0
	for i in 60 * 75:
		await physics_frame
		laid = cpu.projectiles.mine_list().filter(func(m) -> bool: return int(m["team"]) == 1).size()
		if laid >= 4:
			break
	_check(laid >= 4, "the computer lays mines during the ceasefire (%d)" % laid)
	_check(cpu.seats[1].vehicle != null and cpu.seats[1].vehicle.health == cpu.seats[1].vehicle.max_health, "and comes to no harm doing it")
	cpu.queue_free()
	await process_frame

	# On a map with a much better hiding place in reach (rfmap107), the
	# computer (normal) shoots its flag house open, fetches the flag in its jeep and drops it there, inside 4 minutes.
	entry = entries.filter(func(m) -> bool: return m["id"] == "2player_l2_rfmap107")[0]
	var mover := Game.new()
	mover.ceasefire_sec = 240.0
	root.add_child(mover)
	mover.start(entry, Game.Mode.VS_CPU)
	var home: Vector2 = mover.flags[1]["pos"]
	var moved := false
	for i in 60 * 240:
		await physics_frame
		if mover.seats[1].ai._flag_moved and mover.flags[1]["state"] == "ground":
			moved = true
			break
	var now: Vector2 = mover.flags[1]["pos"]
	_check(moved and now.distance_to(home) > 40.0, "the computer moves its flag to a better place during the ceasefire (%.0f wu)" % now.distance_to(home))
	_check(mover.flags[1]["state"] == "ground" and mover.seats[1].ai._hideout.distance_to(now) < 8.0, "and leaves it at the hiding place it picked")
	mover.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
