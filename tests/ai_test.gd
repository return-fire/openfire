## Versus computer AI (stage 1), on real matches:
## - Out: with the person still in the motor pool, the AI deploys and drives well away from its pad, without
##   drowning or wrecking itself.
## - Defend: a tank parked out in the open near the AI's base gets shot at by the AI (turrets, troops and drones
##   switched off, so every hit is the AI's).
## - Win: against a player who never leaves the motor pool, the AI finds the flag (raiding turrets and flag houses),
##   fetches it in a jeep and brings it home, on small maps within a few minutes (turrets and all left on).
##   Godot --headless --path . --fixed-fps 60 -s tests/ai_test.gd
## It prints its random seed; run a failed one again with `-- <seed>`.
extends SceneTree

const MAPS := ["2player_l1_rfmap101", "2player_l1_rfmap102", "2player_l2_rfmap103", "2player_l2_rfmap105"]
const WIN_MAPS := ["2player_l1_rfmap101", "2player_l2_rfmap107", "2player_l2_rfmap108", "2player_l2_rfmap110"]
## (rfmap107 is mostly won in 3 to 5 minutes, but about one match in a hundred there takes over 8.)
const WIN_MINUTES := 12.0


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var args := OS.get_cmdline_user_args()
	var seeded := int(args[0]) if not args.is_empty() else randi()
	print("seed %d" % seeded)
	seed(seeded)
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var failures: Array[String] = []
	for id in MAPS:
		var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == id)[0]
		var out: Dictionary = await _run_out(entry)
		print("%-22s out:    deployed %-10s furthest %5.1f wu from pad, lost %d" % [id, out["kind"], out["furthest"], out["lost"]])
		if out["kind"] == "":
			failures.append("%s: the AI never deployed" % id)
		elif out["furthest"] < 12.0:
			failures.append("%s: the AI %s only got %.1f wu from its pad" % [id, out["kind"], out["furthest"]])
		if out["lost"] > 0:
			failures.append("%s: the AI lost %d vehicles with nobody shooting at it" % [id, out["lost"]])
		var defend: Dictionary = await _run_defend(entry)
		print("%-22s defend: AI in %-10s fired %3d, hit the parked tank %3d times" % [id, defend["kind"], defend["fired"], defend["hits"]])
		if defend["hits"] < 1:
			failures.append("%s: the AI never hit a tank parked near its base (fired %d)" % [id, defend["fired"]])
	for id in WIN_MAPS:
		var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == id)[0]
		var win: Dictionary = await _run_win(entry)
		print("%-22s win:    %s after %.1f min, jeeps lost %d" % [id, "won" if win["won"] else "no win", win["minutes"], win["jeeps_lost"]])
		if not win["won"]:
			failures.append("%s: the AI did not bring the flag home within %.0f minutes" % [id, WIN_MINUTES])
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)


func _new_game(entry: Dictionary) -> Game:
	var game := Game.new()
	game.names = ["Tester", "Computer"]
	root.add_child(game)
	game.start(entry, Game.Mode.VS_CPU)
	# Only the AI shoots: no turrets, troops or drones.
	game.turrets._turrets.clear()
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	return game


func _run_out(entry: Dictionary) -> Dictionary:
	var game := _new_game(entry)
	var ai := game.seats[1]
	var furthest := 0.0
	var kind := ""
	for i in 60 * 40:
		await physics_frame
		if ai.vehicle and not ai.vehicle.is_destroyed():
			kind = ai.vehicle.kind
			furthest = maxf(furthest, Vector2(ai.vehicle.x, ai.vehicle.z).distance_to(ai.pad))
	var lost := ai.lost
	game.queue_free()
	await process_frame
	return {"kind": kind, "furthest": furthest, "lost": lost}


func _run_defend(entry: Dictionary) -> Dictionary:
	var game := _new_game(entry)
	var me := game.seats[0]
	var ai := game.seats[1]
	game.deploy(me, "tank")
	var tank := me.vehicle
	tank.rising = 0.0
	var spot := _open_spot_near(game, ai)
	tank.x = spot.x
	tank.z = spot.y
	me.pad_armed = true
	var hits := [0]
	tank.hit.connect(func(_d: float) -> void: hits[0] += 1)
	var fired := [0]
	var watched: Array = []
	var kind := ""
	for i in 60 * 45:
		await physics_frame
		tank.health = tank.max_health
		tank.x = spot.x
		tank.z = spot.y
		var v := ai.vehicle
		if v and not watched.has(v):
			watched.append(v)
			v.fired.connect(func(_s: Dictionary) -> void: fired[0] += 1)
		if v:
			kind = v.kind
	game.queue_free()
	await process_frame
	return {"kind": kind, "fired": fired[0], "hits": hits[0]}


func _run_win(entry: Dictionary) -> Dictionary:
	var game := Game.new()
	game.names = ["Tester", "Computer"]
	root.add_child(game)
	game.start(entry, Game.Mode.VS_CPU)
	var ai := game.seats[1]
	var jeeps: int = ai.lives["jeep"]
	var frames := 0
	for i in int(60 * 60 * WIN_MINUTES):
		await physics_frame
		frames = i
		if game.result >= 0:
			break
	var won := game.result == ai.team
	var lost: int = jeeps - int(ai.lives["jeep"])
	game.queue_free()
	await process_frame
	return {"won": won, "minutes": frames / 3600.0, "jeeps_lost": lost}


## Open ground 20–34 wu from the AI's bunker, as close to its flag as possible.
func _open_spot_near(game: Game, ai: Game.Seat) -> Vector2:
	var w := game.world
	var flag: Vector2 = game.flags[ai.team]["pos"]
	var best := ai.pad + Vector2(0, -24)
	var best_d := INF
	var c0 := w.cell_at(ai.pad.x, ai.pad.y)
	for dy in range(-9, 10):
		for dx in range(-9, 10):
			var c := c0 + Vector2i(dx, dy)
			var p := w.cell_center(c.x, c.y)
			var d := p.distance_to(ai.pad)
			if d < 20.0 or d > 34.0 or ai.ai.base_cost("ground", c.x, c.y) > 1.0:
				continue
			# Not hemmed in: all eight neighbours open too.
			var open := true
			for ny in range(-1, 2):
				for nx in range(-1, 2):
					if ai.ai.base_cost("ground", c.x + nx, c.y + ny) > 1.2:
						open = false
			if open and p.distance_to(flag) < best_d:
				best_d = p.distance_to(flag)
				best = p
	return best
