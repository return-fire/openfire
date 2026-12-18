## Renders the map editor's low-poly tile atlas: every RFM tile id (0–237) drawn by the game's own renderer, seen
## straight down, one 64 px cell each in a 16×16 grid → res://assets/editor_tiles.png.
## Needs a window (not --headless):  Godot --path . -s tools/render_editor_tiles.gd
## Re-run after changing tile models or terrain.
extends SceneTree

const PX := 64
const OUT := "res://assets/editor_tiles.png"
const MAX_ID := 237
const BLOCK := 6  # cells per tile sample: a 5×5 patch plus a ground gutter
const PER_ROW := 21
## Pieces that stand on their own: drawn on plain ground instead of a patch of copies.
const SOLO := ["turret", "ammoDepot", "fuelDepot", "bunker", "flagBuilding", "palm", "bush", "rock", "bed", "gate",
	"buildingTent", "buildingHospital", "buildingPrison"]


func _initialize() -> void:
	var rfm := RfmMap.blank()
	var centres := {}
	var context := _retail_context()
	for id in MAX_ID + 1:
		@warning_ignore("integer_division")
		var c := Vector2i(1 + (id % PER_ROW) * BLOCK + 2, 1 + (id / PER_ROW) * BLOCK + 2)
		centres[id] = c
		var item = TileDb.get_tile(id).get("item")
		if item in SOLO:
			rfm.set_tile(c.x, c.y, id)
			continue
		# The 5×5 patch around a real use of this tile on a retail map (true shorelines, whole buildings); else copies.
		var patch: PackedByteArray = context.get(id, PackedByteArray())
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var t := id if patch.is_empty() else patch[(dy + 2) * 5 + dx + 2]
				rfm.set_tile(c.x + dx, c.y + dy, t)
	var w := MapWorld.new()
	w.jitter = false  # each sample centred in its cell, not shifted as on a map
	w.load_rfm(rfm)
	var vp := SubViewport.new()
	vp.size = Vector2i(PX, PX) * 2
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var tv := TerrainView.new()
	vp.add_child(tv)
	tv.build(w)
	var fx := Fx.new()
	vp.add_child(fx)
	var proj := Projectiles.new()
	vp.add_child(proj)
	proj.setup(w, fx)
	var turrets := Turrets.new()
	vp.add_child(turrets)
	turrets.setup(w, proj)
	turrets.process_mode = Node.PROCESS_MODE_DISABLED
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.48, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-35), 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = MapWorld.TILE
	cam.rotation = Vector3(-PI / 2, 0, 0)  # straight down, north up (like the editor grid)
	cam.far = 200
	vp.add_child(cam)
	cam.current = true
	for i in 10:
		await process_frame
	var atlas := Image.create(16 * PX, 16 * PX, false, Image.FORMAT_RGBA8)
	for id in MAX_ID + 1:
		var c: Vector2i = centres[id]
		var p := w.cell_center(c.x, c.y)
		cam.position = MapWorld.to_3d(p.x, p.y) + Vector3(0, 60, 0)
		# A bunker pad is wider than its tile (its frame and stripes lie round it): the whole pad, a little smaller.
		cam.size = Models.PAD_HALF * 2.0 if TileDb.get_tile(id).get("item") == "bunker" else MapWorld.TILE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.resize(PX, PX, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGBA8)
		@warning_ignore("integer_division")
		atlas.blit_rect(img, Rect2i(0, 0, PX, PX), Vector2i(id % 16, id / 16) * PX)
	atlas.save_png(ProjectSettings.globalize_path(OUT))
	print("wrote %s" % OUT)
	quit()


## For each tile id, the 5×5 neighbourhood of its most typical use on the retail maps: the spot where the most
## neighbours are the same tile (plain ground away from shores, long straight coastlines, whole buildings).
func _retail_context() -> Dictionary:
	var out := {}
	var best := {}
	var media := GamePaths.media()
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	for entry in maps:
		var m := RfmMap.load_path(media + str(entry["path"]))
		if m == null:
			continue
		for row in range(3, RfmMap.ROWS - 3):
			for col in range(3, RfmMap.COLS - 3):
				var id := m.tile(col, row)
				if id > MAX_ID or int(best.get(id, -1)) >= 25:
					continue
				var same := 0
				var patch := PackedByteArray()
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						var t := m.tile(col + dx, row + dy)
						patch.append(t)
						same += 1 if t == id else 0
				if same > int(best.get(id, -1)):
					best[id] = same
					out[id] = patch
	return out
