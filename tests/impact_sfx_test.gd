## Round impact sounds follow the original's impact records (`sub_4347F0` → `off_453610`): an intact tower's gun
## object (`sub_418E30`, hit slot `sub_418930`) rings MetalHit; a wrecked tower, a wall or a building (map cells, `sub_4349F0`)
## gives SmallBoom; a shell on a road Concrete, on sand DirtHit.
##   Godot --headless --path . --fixed-fps 60 -s tests/impact_sfx_test.gd
extends SceneTree

const DT := 1.0 / 60.0

var _heard: Array[String] = []


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var rfm := RfmMap.load_path(GamePaths.media() + "/maps/1player/level6/rfmap046.rfm")
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	proj.sfx.connect(func(n: String, _at: Vector3) -> void: _heard.append(n))
	var cells := {}
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var it = w.tile_info(col, row).get("item")
			var c := w.cell_center(col, row)
			var key := ""
			if it == "turret" or it == "road":
				key = it
			elif it in ["wall", "buildingGeneral", "buildingBarracks"]:
				key = "structure"
			elif it == null and w.solid_class(col, row) == "" and w.water_level(c.x, c.y) == 0 and w.surface(c.x, c.y) == "sand":
				key = "sand"
			if key == "" or cells.has(key):
				continue
			# The shell starts in a clear neighbouring cell.
			for d: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
				var from := w.cell_at(c.x + d.x * MapWorld.TILE, c.y + d.y * MapWorld.TILE)
				if w.in_map(from.x, from.y) and w.solid_class(from.x, from.y) == "":
					cells[key] = [Vector2i(col, row), d]
					break
	var failures: Array[String] = []
	var want := {"turret": "METALHIT", "structure": "SMALLBOOM", "road": "CONCRETE", "sand": "DIRTHIT"}
	for key in ["turret", "structure", "road", "sand"]:
		if not cells.has(key):
			failures.append("no %s cell on the map" % key)
			continue
		var heard := _shoot(proj, w, cells[key][0], cells[key][1], key == "road" or key == "sand")
		print("shell on %-9s heard %s" % [key, heard])
		if want[key] not in heard:
			failures.append("a shell on a %s should play %s, heard %s" % [key, want[key], heard])
	# The wrecked tower has lost its gun: a cell hit.
	if cells.has("turret"):
		var c: Vector2i = cells["turret"][0]
		while w.cell_stage(c.x, c.y) == MapWorld.Stage.INTACT:
			w.damage_cell(c.x, c.y, "missile")
		var heard := _shoot(proj, w, c, cells["turret"][1], false)
		print("shell on wrecked tower heard %s" % [heard])
		if "SMALLBOOM" not in heard or "METALHIT" in heard:
			failures.append("a shell on a wrecked tower should play SMALLBOOM only, heard %s" % [heard])
	for f in failures:
		printerr(f)
	print("OK" if failures.is_empty() else "FAILED")
	quit(1 if not failures.is_empty() else 0)


## Fires one player tank shell into `cell` from the centre of its neighbour on side `side` (aimed down for a ground
## hit) and returns the sounds it made.
func _shoot(proj: Projectiles, w: MapWorld, cell: Vector2i, side: Vector2, down: bool) -> Array[String]:
	_heard.clear()
	var c := w.cell_center(cell.x, cell.y)
	var start := c + side * MapWorld.TILE
	var spec := {"weapon": "tankShell", "origin": Vector3(start.x, 1.0, start.y), "dir": -side, "team": 0}
	if down:
		spec["origin"] = Vector3(c.x, 0.6, c.y)
		spec["pitch"] = -1.2
	proj.spawn(spec)
	for i in 120:
		proj._physics_process(DT)
		if proj._shots.is_empty():
			break
	proj._shots.clear()
	return _heard.duplicate()
