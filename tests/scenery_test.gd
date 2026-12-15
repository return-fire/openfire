## The sceneries (`Scenery`): every set has every entry Tropical has, of the same kind; an unknown key is Tropical;
## Tropical leaves the ground the original's tile colours; and a scenery only repaints: on one map, every set draws
## the same roads and kerbs and grows the same tufts and pebbles in the same places (the code reads the tiles'
## colours as facts, so a set that repainted them at the source would lose them).
## Winter: snow on the ground and on what stands (not on wreckage, the bunker's pad or the vehicles), firs where the
## map has palms, a whitewashed mine. The player's choice is a setting (Configure → Screen) that the title backdrop
## takes at once.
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
		# (The ground and the dust may be null: the tiles' own colours, the sand's own tans.)
		var wrong: Array = tropical.keys().filter(func(e: String) -> bool: return e not in ["ground", "dust"] and p.has(e) and typeof(p[e]) != typeof(tropical[e]))
		_check(wrong.is_empty(), "%s: each entry is the kind Tropical's is %s" % [key, wrong])
		var ground = p["ground"]
		_check(ground == null or (ground is Dictionary and Scenery.Ground.values().all(func(g: int) -> bool: return ground.get(g) is Color)),
			"%s: its ground is null or a colour for each kind" % key)
		_check(str(p["name"]) != "" and Scenery.title(key) == p["name"], "%s has a name (%s)" % [key, p["name"]])
		_check(p["dust"] == null or p["dust"] is Color, "%s: its dust is null or a colour" % key)
		_check(p["tree"] in ["palm", "pine"], "%s: its tree is one there is a model for (%s)" % [key, p["tree"]])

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
	_winter()
	await _setting()
	_finish()


## Winter against Tropical, model by model.
func _winter() -> void:
	TileDb.ensure_loaded()
	var house := TileDb.get_tile(180)  # a flag house
	var palm := TileDb.get_tile(121)
	var bunker := TileDb.get_tile(57)
	var cactus := {}
	for id in 256:
		if TileDb.get_tile(id).get("shape") == "BNO_CACTUS":
			cactus = TileDb.get_tile(id)
	var warm := {"house": _white(Models.prop_mesh(house, 0, 0, 0)), "wreck": _colours(Models.prop_mesh(house, 2, 0, 0)),
		"palm": Models.prop_mesh(palm, 0, 0, 0), "bunker": _colours(Models.prop_mesh(bunker, 0, 0, 0)),
		"tank": _tree_colours(Models.vehicle("tank", 0)), "mine": _lightness(Projectiles.mine_mesh()),
		"sand": Scenery.ground(Color8(183, 137, 92), Scenery.Ground.SAND)}
	_check(Scenery.use(Scenery.WINTER) and Scenery.in_use() == Scenery.WINTER, "Winter is a scenery")
	_check(Scenery.repaints_ground(), "Winter repaints the ground")
	var snow := Scenery.ground(Color8(183, 137, 92), Scenery.Ground.SAND)
	var road := Scenery.ground(Color8(144, 134, 122), Scenery.Ground.ROAD)
	_check(snow.get_luminance() > 0.85 and snow.get_luminance() > warm["sand"].get_luminance() + 0.3, "sand is snow (%s)" % snow)
	_check(road.get_luminance() < snow.get_luminance() - 0.3, "a road is swept: it shows dark on the snow")
	_check(Models.prop_mesh(palm, 0, 0, 0) != warm["palm"], "a change of scenery drops the cached meshes")
	_check(_white(Models.prop_mesh(house, 0, 0, 0)) > warm["house"] + 6, "snow lies on a flag house's roof (%d white vertices to %d)" % [_white(Models.prop_mesh(house, 0, 0, 0)), warm["house"]])
	_check(_colours(Models.prop_mesh(house, 2, 0, 0)) == warm["wreck"], "but not on its wreckage")
	_check(_colours(Models.prop_mesh(bunker, 0, 0, 0)) == warm["bunker"], "nor on the bunker's pad and its stripes")
	_check(_tree_colours(Models.vehicle("tank", 0)) == warm["tank"], "nor on a vehicle")
	var fir := Models.prop_mesh(palm, 0, 0, 0)
	_check(fir != null and fir.surface_get_array_len(0) != (warm["palm"] as Mesh).surface_get_array_len(0), "a palm's place has a fir")
	_check(Models.prop_mesh(palm, 2, 0, 0) != null and Models.prop_mesh(palm, 1, 0, 0) != null, "which can be hit and felled")
	if not cactus.is_empty():
		_check(Models.prop_mesh(cactus, 0, 0, 0) != null, "and a cactus's a low bush")
	_check(_lightness(Projectiles.mine_mesh()) > warm["mine"] + 0.1, "a mine is whitewashed (%.2f to %.2f)" % [_lightness(Projectiles.mine_mesh()), warm["mine"]])
	_check(Scenery.dust(Color(0.85, 0.72, 0.52, 0.55)).get_luminance() > 0.85 and is_equal_approx(Scenery.dust(Color(0.85, 0.72, 0.52, 0.55)).a, 0.55),
		"what a vehicle throws up is snow, as thin as the dust was")
	Scenery.use(Scenery.TROPICAL)
	_check(_white(Models.prop_mesh(house, 0, 0, 0)) == warm["house"] and _lightness(Projectiles.mine_mesh()) == warm["mine"]
		and Scenery.dust(Color(0.85, 0.72, 0.52, 0.55)) == Color(0.85, 0.72, 0.52, 0.55), "back in Tropical it is all as it was")


## The player's choice: saved with the settings, overridden by `--scenery`, taken by the title backdrop at once.
func _setting() -> void:
	var before = Progress.setting("scenery", null)
	Progress.set_setting("scenery", Scenery.TROPICAL)
	_check(Scenery.wanted() == Scenery.TROPICAL, "the usual scenery is Tropical")
	Progress.set_setting("scenery", "atlantis")
	_check(Scenery.wanted() == Scenery.TROPICAL, "a saved scenery there isn't is Tropical")
	Scenery.forced = Scenery.WINTER
	_check(Scenery.wanted() == Scenery.WINTER, "the command line's takes the saved one's place")
	Scenery.forced = "atlantis"
	_check(Scenery.wanted() == Scenery.TROPICAL, "and one there isn't from the command line is Tropical too")
	Scenery.forced = ""
	Progress.set_setting("scenery", Scenery.TROPICAL)
	# Split screen: each view's snow is drawn by its own camera alone.
	var cams: Array = [Camera3D.new(), Camera3D.new()]
	var falls: Array = [Snowfall.over(cams[0], 0, 2), Snowfall.over(cams[1], 1, 2)]
	_check(falls[0].layers != falls[1].layers and (cams[0].cull_mask & falls[0].layers) != 0 and (cams[0].cull_mask & falls[1].layers) == 0
		and (cams[1].cull_mask & falls[1].layers) != 0 and (cams[1].cull_mask & falls[0].layers) == 0 and (cams[0].cull_mask & 1) != 0,
		"in split screen a camera draws its own snow and not the other's")
	for n in cams + falls:
		n.free()
	var main: Node = (load("res://scripts/main.gd") as GDScript).new()
	root.add_child(main)
	await process_frame
	_check(main.get("_backdrop_scenery") == Scenery.TROPICAL, "the title backdrop is built in the scenery chosen")
	var backdrop: Node = main.get("_backdrop")
	main.call("_show_settings", "screen")
	await process_frame
	var chip := _tagged(main, "scenery:%d" % Scenery.keys().find(Scenery.WINTER))
	_check(chip != null, "Configure → Screen has the Scenery chips")
	if chip:
		(chip as BaseButton).pressed.emit()
		await process_frame
		_check(Progress.setting("scenery", "") == Scenery.WINTER, "a pick is saved")
		_check(main.get("_backdrop_scenery") == Scenery.WINTER and main.get("_backdrop") != backdrop and Scenery.in_use() == Scenery.WINTER,
			"and the backdrop is built again in it")
	main.queue_free()
	await process_frame
	Progress.set_setting("scenery", before if before != null else Scenery.TROPICAL)
	Scenery.use(Scenery.TROPICAL)


func _tagged(from: Node, key: String) -> Control:
	if from is Control and str(from.get_meta("focus_key", "")) == key and not from.is_queued_for_deletion():
		return from
	for c in from.get_children():
		var hit := _tagged(c, key)
		if hit:
			return hit
	return null


## A mesh's vertex colours.
func _colours(mesh: Mesh) -> PackedColorArray:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] if mesh else PackedColorArray()


## How many of a mesh's vertices are nearly white.
func _white(mesh: Mesh) -> int:
	var n := 0
	for c in _colours(mesh):
		if c.get_luminance() > 0.85 and c.s < 0.12:
			n += 1
	return n


func _lightness(mesh: Mesh) -> float:
	var sum := 0.0
	var cols := _colours(mesh)
	for c in cols:
		sum += c.get_luminance()
	return sum / maxi(cols.size(), 1)


## Every vertex colour under a node (a vehicle is several meshes).
func _tree_colours(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(_colours((node as MeshInstance3D).mesh))
	for c in node.get_children():
		out.append_array(_tree_colours(c))
	if node.get_parent() == null:
		node.free()
	return out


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
