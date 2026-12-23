## How the computer picks what to raid, what to send and where to fill up:
## - of two enemy flag houses it takes the one that is less trouble, not the nearest, when that one has turrets round it;
## - a house on an island is nothing for a tank: it raids what it can drive to, and once only the island is left (or
##   the bridge there has gone down) the helicopter is sent;
## - a tank low on fuel or ammo but in good shape fills up at a depot, either side's, instead of going home, and then
##   gets on with it; badly hurt it goes home;
## - it takes a base from the outside in, from beyond the turrets' reach;
## - it turns back while it has a few rounds left, and with none it goes round what it would have to shoot;
## - turrets along the way to a target go first;
## - a jeep isn't sent through fire, and nothing goes out when there is nothing it could do;
## - a tank that drowns off the only way across doesn't close that way for the rest of the match, a second one does;
## - with the way home gone it fights on, and with nothing left to do there blows itself up for a new vehicle;
## - a guard keeps moving (drones come for whoever stays put), and a tank, ASV or helicopter shoots down a drone;
## - an ASV is clear of the mines it lays before they arm, keeps the way home open and never closes its own way out.
##   Godot --headless --path . --fixed-fps 60 -s tests/ai_raid_test.gd
extends "res://tests/test_base.gd"

const HOUSE := 180
const FUEL_N := 190
const FUEL_W := 170
const AMMO := 194
const PALM := 121
const DEEP := 1
const ISLAND := Vector2i(90, 40)


func _initialize() -> void:
	TileDb.ensure_loaded()
	seed(1)
	await _targets()
	await _depots()
	await _dry()
	await _the_way_there()
	await _causeway()
	await _stranded()
	await _drones()
	await _mines()
	_finish()


func _arena() -> RfmMap:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	return arena


func _start(arena: RfmMap) -> Game:
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.VS_CPU)
	game.hazards.set_physics_process(false)
	return game


func _send(game: Game, kind: String, cell: Vector2i) -> Vehicle:
	var seat: Game.Seat = game.seats[1]
	game.deploy(seat, kind)
	var v := seat.vehicle
	v.rising = 0.0
	v.leaving = 0
	seat.state = Game.State.DRIVING
	seat.pad_armed = true
	v.x = game.world.cell_center(cell.x, cell.y).x
	v.z = game.world.cell_center(cell.x, cell.y).y
	seat.ai._new_vehicle(v)
	return v


func _targets() -> void:
	var arena := _arena()
	var guarded := Vector2i(80, 64)
	var quiet := Vector2i(74, 80)
	arena.set_tile(guarded.x, guarded.y, HOUSE)
	for d: Vector2i in [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2)]:
		arena.set_tile(guarded.x + d.x, guarded.y + d.y, MapRules.TURRET[0])
	arena.set_tile(quiet.x, quiet.y, HOUSE)
	# The island: deep water for further round it than a tank shoots.
	for dy in range(-10, 11):
		for dx in range(-10, 11):
			if maxi(absi(dx), absi(dy)) > 1:
				arena.set_tile(ISLAND.x + dx, ISLAND.y + dy, DEEP)
	arena.set_tile(ISLAND.x, ISLAND.y, HOUSE)
	var game := _start(arena)
	game.set_physics_process(false)
	await process_frame
	var ai: AiPlayer = game.seats[1].ai
	var w := game.world
	var pad: Vector2 = game.seats[1].pad
	game.flags[0]["state"] = "hidden"
	_check(w.flag_buildings[0].size() == 3, "three enemy flag houses")
	_check(ai._best_raid("tank", pad) == quiet, "the quiet one before the nearer one with four turrets")
	_check(ai._best_raid("helicopter", w.cell_center(ISLAND.x, ISLAND.y)) == ISLAND, "the helicopter can take the island's")
	_check(ai._spot_in_reach(ISLAND, "tank", pad) == Vector2.INF, "no tank gets in range of it")
	_check(ai._pool_weights()["tank"] == AiPlayer.POOL_WEIGHTS["tank"] and not ai._air_job, "a tank is the usual pick")
	w._set_stage(quiet.x, quiet.y, MapWorld.Stage.DESTROYED)
	_check(ai._best_raid("tank", pad) in ai._guards_of(guarded), "then the other one's turrets")
	var first: Vector2i = ai._best_raid("tank", pad)
	var spot := ai._spot_in_reach(first, "tank", pad)
	_check(ai._covering(spot).is_empty() and w.cell_center(first.x, first.y).distance_to(spot) < AiPlayer.RANGE["tank"], \
			"…from where none of them reaches")
	_check(ai._pool_weights()["helicopter"] == 1.0, "…which is no job for the helicopter")
	for t: Vector2i in ai._guards_of(guarded):
		w._set_stage(t.x, t.y, MapWorld.Stage.DESTROYED)
	_check(ai._best_raid("tank", pad) == guarded, "then that house")
	w._set_stage(guarded.x, guarded.y, MapWorld.Stage.DESTROYED)
	_check(ai._best_raid("tank", pad).x < 0, "with only the island left there is nothing for a tank")
	_check(ai._pool_weights()["helicopter"] > 20.0 and ai._air_job, "…and the helicopter is the pick")
	_send(game, "tank", Vector2i(100, 64))
	ai._decide()
	_check(ai._goal == AiPlayer.Goal.HOME, "a tank that is out goes home to swap for it")
	_send(game, "helicopter", Vector2i(100, 64))
	_check(ai._role == "raid" and ai._raid_target() == ISLAND, "…to raid it")
	game.queue_free()
	await process_frame


func _depots() -> void:
	var arena := _arena()
	arena.set_tile(70, 60, FUEL_N)
	arena.set_tile(60, 60, AMMO)
	# An ammo and a fuel depot corner to corner: their pads overlap, and there only the first one gives anything.
	arena.set_tile(84, 95, AMMO)
	arena.set_tile(85, 96, FUEL_W)
	arena.set_tile(50, 64, HOUSE)
	var game := _start(arena)
	await process_frame
	var ai: AiPlayer = game.seats[1].ai
	game.flags[0]["state"] = "hidden"
	var v := _send(game, "tank", Vector2i(66, 66))
	v.fuel = v.max_fuel * 0.3
	v.ammo = 1.0
	v.ammo2 = 0.0
	ai._decide()
	_check(ai._goal == AiPlayer.Goal.SUPPLY, "low on fuel and ammo, in good shape: to a depot")
	v.health = v.max_health * 0.25
	ai._decide()
	_check(ai._goal == AiPlayer.Goal.HOME, "badly hurt: home")
	v.health = v.max_health
	ai._goal = AiPlayer.Goal.RAID  # (on its way home it stops for nothing)
	ai._think = 0.0
	var ticks := 0
	var full_fuel := false
	var full_ammo := false
	while ticks < 60 * 60 and not (full_fuel and full_ammo):
		await physics_frame
		ticks += 1
		full_fuel = full_fuel or v.fuel > v.max_fuel * 0.95
		full_ammo = full_ammo or v.ammo >= float(v.stats["primaryAmmoMax"])
	_check(full_fuel and full_ammo, "it fills up at both (%.0f s; fuel %.0f of %.0f, ammo %.0f)" % [ticks / 60.0, v.fuel, v.max_fuel, v.ammo])
	for i in 60:
		await physics_frame
	_check(ai._goal == AiPlayer.Goal.RAID, "…and goes on with its raid")
	_check(game.seats[1].vehicle == v and not v.is_destroyed(), "…the same vehicle")
	v.x = game.world.cell_center(80, 100).x
	v.z = game.world.cell_center(80, 100).y
	v.fuel = v.max_fuel * 0.3
	v.ammo = float(v.stats["primaryAmmoMax"])
	ai._path.clear()
	ai._think = 0.0
	ticks = 0
	while ticks < 60 * 40 and v.fuel < v.max_fuel * 0.95:
		await physics_frame
		ticks += 1
	_check(v.fuel >= v.max_fuel * 0.95, "fuel from a depot whose pad overlaps an ammo depot's (%.0f s)" % (ticks / 60.0))
	game.queue_free()
	await process_frame


## Out of rounds with a palm in its way (it stood there pulling the trigger for the rest of the match).
func _dry() -> void:
	var arena := _arena()
	for row in range(58, 71):
		if row != 60:
			arena.set_tile(90, row, PALM)
	var game := _start(arena)
	await process_frame
	var seat: Game.Seat = game.seats[1]
	game.flags[0]["state"] = "hidden"
	var v := _send(game, "tank", Vector2i(80, 64))
	v.ammo = AiPlayer.AMMO_RESERVE
	v.ammo2 = 0.0
	seat.ai._decide()
	_check(seat.ai._goal == AiPlayer.Goal.HOME, "down to its last rounds it turns back")
	v.ammo = 0.0
	seat.ai._path.assign([Vector2i(88, 64), Vector2i(89, 64), Vector2i(90, 64), Vector2i(91, 64)])
	seat.ai._path_i = 0
	seat.ai._path_goal = seat.ai._goal_pos
	seat.ai._repath = 30.0
	var ticks := 0
	while ticks < 60 * 40 and seat.vehicle == v and seat.state == Game.State.DRIVING:
		await physics_frame
		ticks += 1
	_check(seat.state != Game.State.DRIVING and not v.is_destroyed(), "with none left it goes round a palm in its way, home (%.0f s)" % (ticks / 60.0))
	game.queue_free()
	await process_frame


func _the_way_there() -> void:
	var arena := _arena()
	var house := Vector2i(30, 64)
	arena.set_tile(house.x, house.y, HOUSE)
	# Four rows of turrets right across the map, and one on its own.
	for col: int in [50, 55, 60, 65]:
		for row in range(4, 125, 6):
			arena.set_tile(col, row, MapRules.TURRET[0])
	var lone := Vector2i(100, 100)
	arena.set_tile(lone.x, lone.y, MapRules.TURRET[0])
	var game := _start(arena)
	game.set_physics_process(false)
	await process_frame
	var seat: Game.Seat = game.seats[1]
	var ai := seat.ai
	var w := game.world
	game.flags[0]["state"] = "hidden"
	var way := ai._way("tank", seat.pad, ai._spot_in_reach(house, "tank", seat.pad))
	_check(ai._fire_on(way) > AiPlayer.WAY_FIRE_MAX, "a way through a lot of fire")
	var first := ai._best_raid("tank", seat.pad)
	_check(first.x == 65 and ai._covering(ai._spot_in_reach(first, "tank", seat.pad)).is_empty(), \
			"the turrets on this side of it go first, from out of their reach (%s)" % first)
	_check(ai._best_raid("jeep", seat.pad).x < 0, "that is no way for a jeep")
	for t: Vector2i in w.turrets:
		if t != lone:
			w._set_stage(t.x, t.y, MapWorld.Stage.DESTROYED)
	_check(ai._best_raid("jeep", seat.pad) == house, "…till they are gone")
	game.queue_free()
	await process_frame


func _causeway() -> void:
	var arena := _arena()
	for row in 128:
		for col in range(60, 71):
			if row != 64:
				arena.set_tile(col, row, DEEP)
	arena.set_tile(30, 64, HOUSE)
	var game := _start(arena)
	game.set_physics_process(false)
	await process_frame
	var seat: Game.Seat = game.seats[1]
	var ai := seat.ai
	game.flags[0]["state"] = "hidden"
	var house := Vector2i(30, 64)
	_check(ai._best_raid("tank", seat.pad) == house, "a house beyond a causeway")
	for i in 2:
		var v := _send(game, "tank", Vector2i(65, 64))
		v.drowned = true
		ai._remember_drowning(v)
		if i == 0:
			_check(ai._best_raid("tank", seat.pad) == house, "a tank drowned there: it is the only way, so it stays open")
	_check(ai._best_raid("tank", seat.pad).x < 0, "a second one: no more")
	seat.lives["helicopter"] = 0
	_check(ai._nothing_to_do(), "with no helicopter left either, they all stay in the bunker")
	seat.lives["helicopter"] = 1
	_check(not ai._nothing_to_do(), "…with one there is something to do")
	game.queue_free()
	await process_frame


func _stranded() -> void:
	var arena := _arena()
	for row in 128:
		for col in range(60, 71):
			arena.set_tile(col, row, DEEP)
	arena.set_tile(30, 64, HOUSE)
	var game := _start(arena)
	await process_frame
	var seat: Game.Seat = game.seats[1]
	game.flags[0]["state"] = "hidden"
	var v := _send(game, "tank", Vector2i(40, 64))
	v.ammo = AiPlayer.AMMO_RESERVE
	v.ammo2 = 0.0
	var ticks := 0
	while ticks < 60 * 60 and not v.is_destroyed():
		await physics_frame
		ticks += 1
	_check(game.world.cell_stage(30, 64) != MapWorld.Stage.INTACT, "a tank cut off from home shoots the house it can get at with its last rounds")
	_check(v.is_destroyed() and not v.drowned and ticks > 60 * 10, "…and then blows itself up (%.0f s)" % (ticks / 60.0))
	game.queue_free()
	await process_frame


func _drones() -> void:
	for kind: String in ["tank", "asv", "helicopter"]:
		var game := _start(_arena())
		game.hazards.set_physics_process(true)
		await process_frame
		var v := _send(game, kind, Vector2i(80, 64))
		if kind == "helicopter":
			v.altitude = Vehicle.HELI_CRUISE_ALTITUDE
		game.hazards._spawn_drone(v)
		var id: int = game.hazards._drones[0]["id"]
		_check(not game.hazards.drone_after(v).is_empty(), "a drone comes for the %s" % kind)
		var ticks := 0
		while ticks < 60 * 40 and game.hazards._drones.any(func(d: Dictionary) -> bool: return d["id"] == id):
			await physics_frame
			ticks += 1
		_check(ticks < 60 * 40 and v.health > v.max_health * 0.7, \
				"…and is shot down (%.0f s, health %.0f of %.0f)" % [ticks / 60.0, v.health, v.max_health])
		if kind == "tank":
			game.seats[1].ai._role = "guard"
			var longest := 0
			var still := 0
			var cell := Vector2i(-1, -1)
			for i in 60 * 40:
				await physics_frame
				var now := game.world.cell_at(v.x, v.z)
				still = still + 1 if now == cell else 0
				cell = now
				longest = maxi(longest, still)
			_check(longest < 60 * 6 and not v.is_destroyed(), "a guard keeps moving (%.1f s at most in one place)" % (longest / 60.0))
		game.queue_free()
		await process_frame


## An ASV set down at `from` as a guard with these mines to lay: plays `secs` seconds.
func _lay(arena: RfmMap, from: Vector2i, spots: Array, secs: int, heading := -PI / 2) -> Dictionary:
	var game := _start(arena)
	await process_frame
	var v := _send(game, "asv", from)
	v.heading = heading
	var ai: AiPlayer = game.seats[1].ai
	ai._role = "guard"
	ai._bored_limit = INF
	ai._mines_planned = true
	for c: Vector2i in spots:
		ai._mine_spots.append(game.world.cell_center(c.x, c.y))
	for i in 60 * secs:
		await physics_frame
	var out := {
		"laid": Projectiles.ASV_MINES_PER_MATCH - int(game.projectiles.asv_mines_left[1]),
		"left": game.projectiles.mine_list().size(),
		"hurt": v.max_health - v.health,
		"at": game.world.cell_at(v.x, v.z),
		"spots": ai._mine_spots.size(),
	}
	game.queue_free()
	await process_frame
	return out


func _mines() -> void:
	# Standing on the first spot with its back to the next: turning round there takes about as long as the mine to arm.
	for next: Vector2i in [Vector2i(90, 64), Vector2i(70, 64)]:
		var turn := await _lay(_arena(), Vector2i(80, 64), [Vector2i(80, 64), next], 20, PI / 2 * signi(80 - next.x))
		_check(turn["laid"] == 2 and turn["left"] == 2 and turn["hurt"] == 0.0, \
				"an ASV drives clear of a mine it lays before it turns round (%s)" % turn)
	var apart := [Vector2i(80, 64), Vector2i(86, 68), Vector2i(80, 72), Vector2i(86, 76)]
	var field := await _lay(_arena(), Vector2i(90, 64), apart, 40)
	_check(field["laid"] == 4 and field["left"] == 4 and field["hurt"] == 0.0, "…and lays a field of four (%s)" % field)
	# A pier one tile wide, out into deep water.
	var pier := _arena()
	for row in range(90, 111):
		for col in range(40, 61):
			if row != 100 or col < 45:
				pier.set_tile(col, row, DEEP)
	var back := await _lay(pier, Vector2i(64, 100), [Vector2i(52, 100)], 40)
	_check(back["laid"] == 1 and back["left"] == 1 and back["hurt"] == 0.0 and back["at"].x > 60, \
			"one laid out on a pier leaves the way back open (%s)" % back)
	# The one way across to the enemy.
	var across := _arena()
	for row in 128:
		for col in range(60, 71):
			if row != 64:
				across.set_tile(col, row, DEEP)
	var shut := await _lay(across, Vector2i(80, 64), [Vector2i(65, 64)], 30)
	_check(shut["laid"] == 0 and shut["spots"] == 0 and shut["hurt"] == 0.0, "none on our only way out (%s)" % shut)
