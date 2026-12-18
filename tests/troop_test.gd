## Soldiers (MAN, `sub_404BE0` / `sub_404610` / `sub_404AB0`): they run away from the nearest vehicle and never
## throw while running; cornered within 12 wu of an enemy they stop and lob one grenade, then stand, keeping the
## heading they last tried (not turned to the vehicle). Running into a building at a slant, a man slides along it;
## head on he sticks (his box is wider than it reaches ahead); another man in the way stops him; a grenade whose
## vehicle has gone out of reach by the throw is lost.
##   Godot --headless --path . -s tests/troop_test.gd
extends "res://tests/test_base.gd"

func _init() -> void:
	verbose = false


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
	var thrown_facing := 0.0
	for i in 120:
		troops._think(t, step)
		if thrown_at < 0 and t["grenades"] < 4:
			thrown_at = i
			thrown_facing = t["heading"]
	_check(thrown_at > 0, "a cornered man never threw")
	var to_jeep := Vector2(jeep.x, jeep.z) - corner
	_check(absf(angle_difference(thrown_facing, atan2(to_jeep.x, to_jeep.y))) > PI * 0.5, "he threw still facing away, the way he last tried (%.0f°), not turned to the jeep" % rad_to_deg(thrown_facing))
	_check(t["grenades"] == 3, "threw %d grenades, expected 1" % (4 - t["grenades"]))
	_check(t["mode"] == "stand", "after a throw he is %s, not standing" % t["mode"])

	# Winding up, the jeep gets out of reach: at the throw the grenade is gone all the same, and nothing flies.
	troops._troops.clear()
	jeep.x = 0.0
	jeep.z = 0.0
	troops._spawn(Vector2(0.0, 20.0), 1, 0.0)
	t = troops._troops[0]
	t["grenades"] = 4
	t["target"] = jeep
	t["mode"] = "windup"
	t["timer"] = 0.001
	var shots := proj._shots.size()
	troops._think(t, step)
	_check(t["grenades"] == 3 and proj._shots.size() == shots and t["mode"] != "windup", "out of reach at the throw: grenade lost, none thrown, he thinks again (%d left, %s)" % [t["grenades"], t["mode"]])

	# Run into a building from the east: beside it, he goes north (his heading's half of the compass), along its side.
	troops._troops.clear()
	var col := 70
	var row := 64
	var land := rfm.tiles[0]
	for id in 256:
		rfm.set_tile(col, row, id)
		w.load_rfm(rfm)
		if w.solid_class(col, row) != "struct" or w.water_level(0.0, 0.0) != 0:
			continue
		var c := w.cell_center(col, row)
		var met: Variant = w.man_blocker(c.x + 1.6, c.y, PI * 1.5, Troops.MAN_FRONT, Troops.MAN_BACK, Troops.MAN_SIDE)
		if met != null and (met as Rect2).size.x > 3.0 and (met as Rect2).size.y > 3.0:
			break  # a house-sized block filling the cell (not a watchtower's legs)
	var house := w.cell_center(col, row)
	var face := (w.man_blocker(house.x + 1.6, house.y, PI * 1.5, Troops.MAN_FRONT, Troops.MAN_BACK, Troops.MAN_SIDE) as Rect2).end.x
	# Head on from the east: stopped with his 1.5 px reach, he is too close to turn his 4 px width north along it, so
	# he stays put, facing the last way he tried (north) — as the original's boxes have it.
	var start := Vector2(face + 0.2, house.y)
	jeep.x = house.x + 8.0
	jeep.z = house.y
	troops._spawn(start, 1, 0.0)
	t = troops._troops[0]
	troops._think(t, step)  # picks the jeep to run from
	t["offset"] = 0.0
	for i in 20:
		troops._think(t, step)
	p = t["pos"]
	_check(p.x > face and absf(p.y - start.y) < 0.001 and is_equal_approx(t["heading"], 0.0), "head on into the house he is stuck, facing north, the last way he tried (at %s, facing %.0f°)" % [p - house, rad_to_deg(t["heading"])])
	# At a slant (running north-west): his corner meets the wall further out, so he can sidestep north along it.
	troops._troops.clear()
	start = Vector2(face + 0.4, house.y)
	jeep.x = start.x + 8.0
	jeep.z = start.y - 8.0
	troops._spawn(start, 1, 0.0)
	t = troops._troops[0]
	troops._think(t, step)
	t["offset"] = 0.0
	for i in 40:
		troops._think(t, step)
	p = t["pos"]
	_check(p.x > face and p.y > start.y + 0.5 and is_equal_approx(t["heading"], 0.0), "at a slant he slides north along its side (moved %s, facing %.0f°)" % [p - start, rad_to_deg(t["heading"])])
	rfm.set_tile(col, row, land)
	w.load_rfm(rfm)

	# Two men, one just behind the other, running the same way: the one behind can't step into him and stands.
	troops._troops.clear()
	jeep.x = 0.0
	jeep.z = 0.0
	troops._spawn(Vector2(0.0, 10.0), 1, 0.0)
	troops._spawn(Vector2(0.0, 10.3), 1, 0.0)
	var behind: Dictionary = troops._troops[0]
	var ahead: Dictionary = troops._troops[1]
	for m in [behind, ahead]:
		troops._think(m, step)
		m["offset"] = 0.0
	troops._think(behind, step)
	troops._think(ahead, step)
	_check(behind["pos"] == Vector2(0.0, 10.0) and (ahead["pos"] as Vector2).y > 10.3, "the man behind is stopped by the one ahead, who runs on (%s, %s)" % [behind["pos"], ahead["pos"]])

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
