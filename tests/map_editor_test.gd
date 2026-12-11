## Map editor: painting, box fill, undo/redo, picking, placement rules (`MapRules`), save → reload, the palette's
## atlas and tile names, and starting a game from an unsaved map.
##   Godot --headless --path . -s tests/map_editor_test.gd
extends SceneTree


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var failures: Array[String] = []
	var ed := MapEditor.new()
	ed.size = Vector2(1280, 720)
	root.add_child(ed)
	await process_frame  # the editor builds itself in _ready
	var c: MapEditor.MapCanvas = ed._canvas
	# Paint a stroke of water with a gap between the two mouse positions: the line must be filled in.
	ed.select_tile(1)
	ed.begin_edit()
	ed.paint(c._line(Vector2i(10, 10), Vector2i(20, 14)))
	for x in range(10, 21):
		var y := roundi(lerpf(10, 14, (x - 10) / 10.0))
		if ed.map.tile(x, y) != 1:
			failures.append("stroke gap at %d,%d" % [x, y])
	# Box fill via the canvas: Shift-press at one corner, release over the other.
	ed.select_tile(2)
	c._box_start = Vector2i(40, 40)
	c.hover = Vector2i(43, 42)
	c._release(null)
	var boxed := 0
	for row in range(40, 43):
		for col in range(40, 44):
			boxed += 1 if ed.map.tile(col, row) == 2 else 0
	if boxed != 12:
		failures.append("box fill painted %d of 12 cells" % boxed)
	if not ed.dirty:
		failures.append("not marked dirty after painting")
	ed.undo()
	if ed.map.tile(40, 40) != 0 or ed.map.tile(10, 10) != 1:
		failures.append("undo should drop the box but keep the stroke")
	ed.redo()
	if ed.map.tile(41, 41) != 2:
		failures.append("redo did not bring the box back")
	ed.pick(Vector2i(10, 10))
	if ed.selected != 1:
		failures.append("pick chose %d, want 1" % ed.selected)
	# Rules: no objects in water, on roads or on bridges; a gate on a road gets a turret either side.
	ed.select_tile(180)  # flag house
	ed.paint([Vector2i(10, 10)])  # water from the stroke
	if ed.map.tile(10, 10) != 1 or ed._rule_label.text == "":
		failures.append("an object went into the water")
	ed.select_tile(52)  # north–south road
	ed.paint([Vector2i(60, 59), Vector2i(60, 60), Vector2i(60, 61)])
	ed.select_tile(180)
	ed.paint([Vector2i(60, 61)])
	if ed.map.tile(60, 61) != 52:
		failures.append("an object went onto a road")
	ed.select_tile(49)  # bridge deck
	ed.paint([Vector2i(70, 70)])
	ed.select_tile(174)
	ed.paint([Vector2i(70, 70)])
	if ed.map.tile(70, 70) != 49:
		failures.append("an object went onto a bridge")
	ed.select_tile(191)  # brown gate across a north–south road
	ed.paint([Vector2i(60, 60)])
	if ed.map.tile(60, 60) != 191 or ed.map.tile(59, 60) != 174 or ed.map.tile(61, 60) != 174:
		failures.append("gate without its turrets: %d %d %d" % [ed.map.tile(59, 60), ed.map.tile(60, 60), ed.map.tile(61, 60)])
	if ed._rule_label.text != "":
		failures.append("rule message left after a good paint")
	# Walls: each stroke ends in turrets, and a wall can run on through the turret that ends it.
	ed.select_tile(192)  # brown wall along x
	ed.paint([Vector2i(80, 80), Vector2i(81, 80), Vector2i(82, 80)])
	if ed.map.tile(79, 80) != 174 or ed.map.tile(83, 80) != 174:
		failures.append("wall without end turrets: %d … %d" % [ed.map.tile(79, 80), ed.map.tile(83, 80)])
	ed.paint([Vector2i(83, 80), Vector2i(84, 80)])
	if ed.map.tile(83, 80) != 192 or ed.map.tile(85, 80) != 174:
		failures.append("extending the wall did not move its end turret")
	ed.select_tile(0)
	ed.paint([Vector2i(85, 80)])
	if ed.map.tile(85, 80) != 174:
		failures.append("the turret ending a wall was painted over")
	ed.select_tile(191)  # a gate dropped into the wall: its turrets replace the wall either side
	ed.paint([Vector2i(82, 80)])
	if ed.map.tile(82, 80) != 191 or ed.map.tile(81, 80) != 174 or ed.map.tile(83, 80) != 174:
		failures.append("gate in a wall: %d %d %d" % [ed.map.tile(81, 80), ed.map.tile(82, 80), ed.map.tile(83, 80)])
	ed.select_tile(192)
	ed.paint([Vector2i(9, 10)])  # its end would be in the water at (10, 10)
	if ed.map.tile(9, 10) == 192 or ed._rule_label.text == "":
		failures.append("a wall went in with no room for its end turret")
	ed.select_tile(231)  # green gate beside the water: no room for its turret
	ed.paint([Vector2i(9, 10)])  # its wall runs east–west, and (10, 10) is water
	if ed.map.tile(9, 10) == 231 or ed._rule_label.text == "":
		failures.append("gate placed with water beside it")
	# Save and reload.
	ed.map.map_name = "Editor Test"
	ed.map.jeep_lives = 5
	var file := OS.get_user_data_dir() + "/editor_test.rfm"
	ed._write(file)
	if ed.dirty:
		failures.append("still dirty after save")
	var back := RfmMap.load_path(file)
	if back == null or back.tiles != ed.map.tiles or back.map_name != "Editor Test" or back.jeep_lives != 5:
		failures.append("saved map does not read back the same")
	DirAccess.remove_absolute(file)
	# Palette: our own atlas and names. Every id named in data/editor_tiles.json gets one button, and only those.
	var names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MapEditor.NAMES_PATH))["names"]
	if ed._palette_buttons.size() != names.size() or names.size() < 150:
		failures.append("%d palette tiles for %d names" % [ed._palette_buttons.size(), names.size()])
	for key: String in names:
		if not ed._palette_buttons.has(int(key)):
			failures.append("tile %s is named but not in the palette" % key)
	var atlas_img := ed.atlas().get_image()
	if atlas_img == null or atlas_img.get_size() != Vector2i(1024, 1024) or atlas_img.get_region(Rect2i(ed.tile_rect(1))).is_invisible():
		failures.append("low-poly atlas missing or empty")
	# Bunkers and structures carry the colour their icon shows (team, else owner, else team 0): 233 is owned by 0 but
	# painted for team 1, and 228 has neither, so it is brown. Plants have a team in the data but no paint.
	var want := {0: "Sand", 49: "Bridge, east end", 57: "Home bunker (Brown)", 121: "Tall palm", 180: "Flag house (Brown)",
		220: "Flag house (Green)", 228: "House (Brown)", 231: "Gate in E-W wall (Green)", 233: "Tent E-W (Green)", 250: "Tile 250"}
	for id: int in want:
		if ed.tile_name(id) != want[id]:
			failures.append("tile %d is named '%s', want '%s'" % [id, ed.tile_name(id), want[id]])
	# Test drive: a game starts from the in-memory map (no file).
	var g := Game.new()
	root.add_child(g)
	var m := ed._copy_map()
	# Give it a bunker each so the game has somewhere to start: copy a real map's tiles.
	var real := GamePaths.load_map("/maps/1player/level1/rfmap001.rfm")
	m.tiles = real.tiles
	g.start({"id": "custom:test", "name": "test", "path": "", "rfm": m, "playerMode": "1player", "level": 0}, Game.Mode.SOLO)
	if g.world == null or g.rfm != m:
		failures.append("game did not start from the editor's map")
	g.free()
	ed.free()
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
