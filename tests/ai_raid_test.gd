## How the computer picks what to raid, what to send and where to fill up:
## - of two enemy flag houses it takes the one that is less trouble, not the nearest, when that one has turrets round it;
## - a house on an island is nothing for a tank: it raids what it can drive to, and once only the island is left (or
##   the bridge there has gone down) the helicopter is sent;
## - a tank low on fuel or ammo but in good shape fills up at a depot, either side's, instead of going home, and then
##   gets on with it; badly hurt it goes home;
## - it takes a base from the outside in, from beyond the turrets' reach;
## - it turns back while it has a few rounds left, and with none it goes round what it would have to shoot.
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
