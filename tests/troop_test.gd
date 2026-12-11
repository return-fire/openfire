## Soldiers (MAN, `sub_404BE0` / `sub_404610` / `sub_404AB0`): they run away from the nearest vehicle and never
## throw while running; cornered within 12 wu of an enemy they stop and lob one grenade, then stand.
##   Godot --headless --path godot -s tests/troop_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)


func _initialize() -> void:
	TileDb.ensure_loaded()
	seed(5)
	var rfm := RfmMap.blank()
	var w := MapWorld.new()
	for id in 256:  # plain dry land, nothing on it
		rfm.tiles.fill(id)
		w.load_rfm(rfm)
		if w.water_level(0.0, 0.0) == 0 and w.solid_class(64, 64) == "" and w.tile_info(64, 64).get("item") == null:
			break
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	var troops := Troops.new()
	root.add_child(troops)
	troops.set_physics_process(false)
	troops.setup(w, proj)
	var jeep := Vehicle.new()
	jeep.kind = "jeep"
	jeep.team = 0
	jeep.health = 10.0
	troops.vehicles = [jeep]
	var step := 1.0 / 60.0

	# Open ground, 10 wu from an enemy jeep: he runs straight away and throws nothing while running.
	jeep.x = 0.0
	jeep.z = 0.0
	troops._spawn(Vector2(0.0, 10.0), 1, 0.0)
	var t: Dictionary = troops._troops[0]
	t["grenades"] = 4
	for i in 28:  # under the shortest run (30 ticks)
		troops._think(t, step)
	var p: Vector2 = t["pos"]
	_check(p.y > 10.5 and absf(p.x) < 0.3, "he did not run away from the jeep: %s" % p)
	_check(t["grenades"] == 4 and t["mode"] == "flee", "he threw while running (%s, %d left)" % [t["mode"], t["grenades"]])
	_check(t["state"] == "run", "state %s" % t["state"])

	# Cornered in the map's north-west corner with the jeep 10 wu away: he stops, winds up and throws once.
	troops._troops.clear()
	var corner := w.cell_center(0, 0) + Vector2(-1.8, 1.8)
	jeep.x = corner.x + 7.0
	jeep.z = corner.y - 7.0
	troops._spawn(corner, 1, 0.0)
	t = troops._troops[0]
	t["grenades"] = 4
	var thrown_at := -1
	for i in 120:
		troops._think(t, step)
		if thrown_at < 0 and t["grenades"] < 4:
			thrown_at = i
	_check(thrown_at > 0, "a cornered man never threw")
	_check(t["grenades"] == 3, "threw %d grenades, expected 1" % (4 - t["grenades"]))
	_check(t["mode"] == "stand", "after a throw he is %s, not standing" % t["mode"])

	# His own side's jeep: he still runs from it, but never throws.
	troops._troops.clear()
	jeep.team = 1
	troops._spawn(corner, 1, 0.0)
	t = troops._troops[0]
	t["grenades"] = 4
	for i in 300:
		troops._think(t, step)
	_check(t["grenades"] == 4, "threw at his own side's jeep")

	# The jeep he runs from drives back into its bunker, which frees it: he lets it go and looks again. (He used to
	# stop thinking instead, with a script error every tick for casting the freed jeep.)
	troops._troops.clear()
	var gone := Vehicle.new()
	gone.kind = "jeep"
	gone.team = 0
	gone.health = 10.0
	troops.vehicles = [gone]
	troops._spawn(Vector2(0.0, 10.0), 1, 0.0)
	t = troops._troops[0]
	troops._think(t, step)
	_check(t["target"] == gone and t["mode"] == "flee", "he did not run from the jeep (%s)" % t["mode"])
	troops.vehicles = []
	gone.free()
	troops._think(t, step)
	_check(typeof(t["target"]) == TYPE_NIL and t["mode"] == "idle", "he held on to the freed jeep (%s)" % t["mode"])

	troops._troops.clear()
	troops.vehicles = []
	jeep.free()

	if failures.is_empty():
		print("OK")
	else:
		for f in failures:
			print(f)
		print("FAILED")
	quit(0 if failures.is_empty() else 1)
