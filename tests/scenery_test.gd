## The sceneries (`Scenery`): every set has every entry Tropical has, of the same kind; an unknown key is Tropical;
## Tropical leaves the ground the original's tile colours; and a scenery only repaints: on one map, every set draws
## the same roads and kerbs and grows the same tufts and pebbles in the same places (the code reads the tiles'
## colours as facts, so a set that repainted them at the source would lose them).
##   Godot --headless --path . -s tests/scenery_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	await process_frame
	var tropical: Dictionary = Scenery.PRESETS[Scenery.TROPICAL]
	for key: String in Scenery.keys():
		var p: Dictionary = Scenery.PRESETS[key]
		var missing: Array = tropical.keys().filter(func(e: String) -> bool: return not p.has(e))
		var extra: Array = p.keys().filter(func(e: String) -> bool: return not tropical.has(e))
		_check(missing.is_empty() and extra.is_empty(), "%s has Tropical's entries (missing %s, extra %s)" % [key, missing, extra])
		var wrong: Array = tropical.keys().filter(func(e: String) -> bool: return e != "ground" and p.has(e) and typeof(p[e]) != typeof(tropical[e]))
		_check(wrong.is_empty(), "%s: each entry is the kind Tropical's is %s" % [key, wrong])
		var ground = p["ground"]
		_check(ground == null or (ground is Dictionary and Scenery.Ground.values().all(func(g: int) -> bool: return ground.get(g) is Color)),
			"%s: its ground is null or a colour for each kind" % key)
		_check(str(p["name"]) != "" and Scenery.title(key) == p["name"], "%s has a name (%s)" % [key, p["name"]])

	Scenery.use(Scenery.TROPICAL)
	_check(not Scenery.use("nowhere") and Scenery.in_use() == Scenery.TROPICAL, "an unknown key is Tropical")
	_check(not Scenery.repaints_ground(), "Tropical doesn't repaint the ground")
	var same := true
	for c in [Color8(183, 137, 92), Color8(118, 124, 51), Color8(144, 134, 122), Color8(20, 90, 140), Color8(1, 2, 3)]:
		for kind: int in Scenery.Ground.values():
			same = same and Scenery.ground(c, kind) == c
	_check(same, "in Tropical a tile's colour is the colour drawn")

	# One map in every scenery: the same things in the same places.
	var w := MapWorld.new()
	w.load_rfm(MapGenerator.generate(12, 2))
	var first := {}
	for key: String in Scenery.keys():
		Scenery.use(key)
		var tv := TerrainView.new()
		root.add_child(tv)
		tv.build(w)
		var seen := _census(tv)
		tv.free()
		if first.is_empty():
			first = seen
			_check(int(seen.get("GrassTufts", 0)) > 100 and int(seen.get("Pebbles", 0)) > 20 and int(seen.get("Kerbs", 0)) > 100,
				"the map has tufts, pebbles and kerbs to count: %s" % [seen])
		else:
			_check(seen == first, "%s draws what %s draws: %s" % [key, Scenery.keys()[0], seen])
	# A scenery that repaints keeps each kind's light and dark: a darker tile comes out darker.
	for key: String in Scenery.keys():
		Scenery.use(key)
		if Scenery.repaints_ground():
			var sand := Scenery.ground(Color8(183, 137, 92), Scenery.Ground.SAND)
			var dark := Scenery.ground(Color8(150, 110, 75), Scenery.Ground.SAND)
			_check(dark.get_luminance() < sand.get_luminance(), "%s: darker sand stays darker" % key)
	Scenery.use(Scenery.TROPICAL)
	_finish()


## How many tufts and pebbles a terrain grew, how many vertices its kerbs have, and where the tufts stand (a hash).
func _census(tv: TerrainView) -> Dictionary:
	var out := {}
	for c in tv.get_children():
		if c is MultiMeshInstance3D:
			var mm := (c as MultiMeshInstance3D).multimesh
			out[c.name] = mm.instance_count
			var at: Array = []
			for i in mm.instance_count:
				at.append(mm.get_instance_transform(i).origin)
			out[str(c.name) + " at"] = hash(at)
		elif c is MeshInstance3D and c.name == "Kerbs":
			out["Kerbs"] = (c as MeshInstance3D).mesh.surface_get_array_len(0)
	return out
