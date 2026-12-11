## Building destruction plays each type's own record from the original's building table (`sub_4377F0` →
## `sub_4375D0`, +44 effect / +40 drive-over, `data/destruction.json`), with that record's sounds (op 3), flashes and
## debris; broken bridge spans throw 2–8 planks (`sub_402FD0`) that splash down (`sub_428A30`).
##   Godot --headless --path godot --fixed-fps 60 -s tests/destruction_fx_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)


func _tile(shape: String) -> Dictionary:
	TileDb.ensure_loaded()
	for id in 256:
		var t := TileDb.get_tile(id)
		if t.get("shape") == shape:
			return t
	return {}


## The record a stage change plays, or "" for none.
func _record(shape: String, from: int, to: int, crushed := false) -> String:
	var t := _tile(shape)
	_check(not t.is_empty(), "no tile with shape %s" % shape)
	var destroyed := Fx.destroyed_shape(t, MapWorld.Span.NONE, from, to)
	if destroyed == "":
		return ""
	var e := Fx.building_effect(destroyed, crushed)
	return "" if e.is_empty() else str(e["name"])


func _sounds(name_: String) -> Array:
	return Fx.destruction()["effects"][name_]["sounds"]


func _initialize() -> void:
	var I := MapWorld.Stage.INTACT
	var D := MapWorld.Stage.DAMAGED
	var X := MapWorld.Stage.DESTROYED
	# Which record each type plays (todo.md "Building destruction effects and debris").
	var cases := [
		["BNO_BLDG_N", D, X, "b44cb48"], ["BNO_BNKR_S", D, X, "b44cb48"], ["BNO_FACT_N", D, X, "b44ccc0"],
		["BNO_FACT_W", D, X, "b44cb48"], ["BNO_FLAG", I, D, "b44c748"], ["BNO_FLAG", D, X, "b44ccc0"],
		["BNO_HOSP_S", D, X, "b44c8e8"], ["BNO_PRISON_S", D, X, "b44c9b8"], ["BNO_WTOWER_NE", I, X, "b44c700"],
		["BNO_OUTPOST", D, X, "b44c700"], ["BNO_FUEL_S", D, X, "b44c4d8"], ["BNO_AMMO", D, X, "b445cf8"],
		["BNO_TENT_V", I, X, "b44cf90"], ["BNO_WALL_H", I, X, "b44c628"], ["BNO_GATE_V", I, X, "b44c628"],
		["BNO_TOWER", I, D, "b44c628"], ["BNO_TOWER", D, X, "b44c628"], ["BNO_PALM_1S", I, X, "b44c3a8"],
		["BNO_BUSH_1S", I, X, "b44c3a8"], ["BNO_PLANTER_STONE", I, X, "b44c628"],
	]
	for c in cases:
		var got := _record(c[0], c[1], c[2])
		_check(got == c[3], "%s %d->%d plays %s, expected %s" % [c[0], c[1], c[2], got, c[3]])
	# A house's first damage is a remake-only stage: the type does not change, nothing plays.
	_check(_record("BNO_BLDG_N", I, D) == "", "house damage stage plays a record")
	_check(_record("BNO_ROCK_1S", I, X) == "", "rocks have no building-table entry")
	_check(_record("BNO_BLDG_N", X, X) == "", "no stage change, no effect")
	# Run over: the +40 record (no fire face shows, debris row 7, BushCrush); planters too; palms have no +40.
	_check(_record("BNO_BUSH_1S", I, X, true) == "b44d9d0", "crushed bush")
	_check(_record("BNO_PALM_1S", I, X, true) == "b44c3a8", "a palm has no drive-over record")
	# Bridge spans are types 74/75 whatever their tile.
	_check(Fx.building_effect(Fx.destroyed_shape({}, MapWorld.Span.EW, I, X))["name"] == "b44c818", "EW span")
	_check(Fx.building_effect(Fx.destroyed_shape({}, MapWorld.Span.NS, I, X))["name"] == "b44c818", "NS span")

	# Sounds at their script ticks (op 3 after op 2 waits; the clock is 1.0 on the first tick).
	_check(_sounds("b44cb48") == [[0.0, "BOOM"]], "house sound %s" % [_sounds("b44cb48")])
	_check(_sounds("b44c3a8") == [[0.0, "SMALLBOOM"]], "palm sound")
	_check(_sounds("b44cf90") == [[0.0, "BUSHCRUS"]], "tent sound")
	_check(_sounds("b44d9d0") == [[0.0, "BUSHCRUS"]], "crush sound")
	_check(_sounds("b445cf8") == [[0.0, "EXPLLAR"], [40.0, "EXPLLOW"]], "ammo sounds %s" % [_sounds("b445cf8")])
	_check(_sounds("b44c4d8") == [[0.0, "EXPLLAR"], [40.0, "BOOM"]], "fuel sounds %s" % [_sounds("b44c4d8")])
	# Debris: the palm's row 6 at once, the ammo dump's own shape 0x445BF0 on row 8 at tick 24.
	var palm := Fx.building_effect("BNO_PALM_1S")
	_check(palm["row"] == 6.0 and (palm["pieces"] as Array).size() == 3, "palm debris %s" % [palm["row"]])
	var ammo := Fx.building_effect("BNO_AMMO")
	_check(ammo["row"] == 8.0 and (ammo["pieces"] as Array).size() == 9, "ammo debris")
	_check(ammo["effect"]["debris"] == [[24.0, -1.0]], "ammo op 17(-1) at tick 24")
	_check(Fx.building_effect("BNO_WTOWER_NE")["offset"] == Vector2(-9.5, -9.5), "watchtower flag 0x10 offset")
	_check((Fx.building_effect("BNO_BLDG_N")["pieces"] as Array).is_empty(), "houses throw no debris")

	# Plank layout (`sub_402FD0`) over many breaks.
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var counts := {}
	for n in 3000:
		var planks := Fx.plank_layout(r, n % 2 == 0)
		counts[planks.size()] = true
		var prev := -16.0
		for p in planks:
			_check(p["along"] > prev and p["along"] <= 16.0, "plank slot %s" % p["along"])
			prev = p["along"]
			_check(p["length"] >= 8.0 and p["length"] <= 19.0, "plank length")
			_check(p["across"] >= -16.0 and p["across"] + p["length"] <= 16.0, "plank across")
			var push: Vector3 = p["push"]
			_check(absf(push.x) < 0.5 and absf(push.y) < 0.5 and push.z >= 0.229 and push.z < 1.43, "plank push %s" % push)
	_check(counts.keys().min() == 2 and counts.keys().max() == 8, "plank counts %s" % [counts.keys()])

	# Planks fly, fall from age 20 and splash down on water; the rest expire at the record's 200 ticks.
	var fx := Fx.new()
	root.add_child(fx)
	fx.set_process(false)
	fx.rng.seed = 3
	fx.surface_at = func(_at: Vector3) -> String: return "water"
	var heard: Array[String] = []
	fx.sfx.connect(func(s: String) -> void: heard.append(s))
	var thrown := 0
	for k in 20:
		thrown += fx.bridge_planks(Vector3.ZERO, k % 2 == 0)
	var landed_early := false
	for tick in 201:
		fx.tick_debris()
		if tick < 19 and not heard.is_empty():
			landed_early = true
	_check(not landed_early, "a plank landed before age 20")
	_check(fx.debris_count() == 0, "planks left after 200 ticks: %d" % fx.debris_count())
	_check(heard.size() > thrown / 3 and heard.size() <= thrown, "splashes %d of %d planks" % [heard.size(), thrown])
	_check(heard.all(func(s: String) -> bool: return s == "SPLASH"), "plank landing sounds %s" % [heard])
	# Palm debris (row 6, op 9) sinks to the ground and goes.
	var n_palm := fx.spawn_debris(Vector3.ZERO, palm["pieces"], "6", Color.GREEN)
	_check(n_palm == 3, "palm pieces %d" % n_palm)
	for tick in 100:
		fx.tick_debris()
	_check(fx.debris_count() == 0, "palm debris left")
	fx.queue_free()

	# In a match: a shot palm throws its debris, a broken span its planks, and a wall-end refresh replays nothing.
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var pick: Dictionary = {}
	for entry in entries:
		var rfm := RfmMap.load_path(GamePaths.media() + str(entry["path"]))
		if rfm == null:
			continue
		var probe := MapWorld.new()
		probe.load_rfm(rfm)
		if probe.span.has(MapWorld.Span.EW) or probe.span.has(MapWorld.Span.NS):
			pick = entry
			break
	_check(not pick.is_empty(), "no map with a bridge span")
	var game := Game.new()
	root.add_child(game)
	game.start(pick, Game.Mode.SOLO)
	await process_frame
	game.turrets._turrets.clear()
	var w := game.world
	var palm_cell := Vector2i(-1, -1)
	var span_cell := Vector2i(-1, -1)
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			if palm_cell.x < 0 and w.tile_info(col, row).get("item") == "palm":
				palm_cell = Vector2i(col, row)
			if span_cell.x < 0 and w.span[w.idx(col, row)] != MapWorld.Span.NONE:
				span_cell = Vector2i(col, row)
	_check(palm_cell.x >= 0 and span_cell.x >= 0, "map has no palm or span")
	var before := game.fx.debris_count()
	w._set_stage(palm_cell.x, palm_cell.y, MapWorld.Stage.DESTROYED)
	_check(game.fx.debris_count() > before, "shot palm threw no debris")
	before = game.fx.debris_count()
	w._set_stage(span_cell.x, span_cell.y, MapWorld.Stage.DESTROYED)
	await process_frame
	var planks := game.fx.debris_count() - before
	_check(planks >= 2 and planks <= 8, "span threw %d planks" % planks)
	var fires := game.fx.get_child_count()
	w.cell_changed.emit(span_cell.x, span_cell.y)  # a refresh without a new stage
	_check(game.fx.get_child_count() == fires, "a refresh replayed the effect")
	game.queue_free()

	if failures.is_empty():
		print("OK")
	else:
		for f in failures:
			print(f)
		print("FAILED")
	quit(0 if failures.is_empty() else 1)
