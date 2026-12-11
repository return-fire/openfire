## Loose flags on water (web `flagGroundPhysics.ts`, original 0.1 px/tick): a flag dropped at sea drifts back toward
## the last dry place it was, easing in over 2 s up to 0.75 wu/s, and stops once it reaches land; one that was never
## on land heads for the nearest shore. A flag on land stays put.
##   Godot --headless --path godot --fixed-fps 60 -s tests/flag_drift_test.gd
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
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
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

	game.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
