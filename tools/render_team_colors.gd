## Team colour sheet: one row per `TeamPalette` preset with the four vehicles, a turret, the flag building, a building
## and a wall in that preset's paint → the PNG named after `--` (default res://tmp_team_colors.png).
## Needs a window:  Godot --path godot -s tools/render_team_colors.gd -- /abs/out.png
extends SceneTree

const SPACING := 7.5
const ROW := 7.0


func _initialize() -> void:
	TileDb.ensure_loaded()
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://tmp_team_colors.png")
	var n := TeamPalette.PRESETS.size()
	var vp := SubViewport.new()
	vp.size = Vector2i(1800, 1700)
	vp.msaa_3d = Viewport.MSAA_8X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.72, 0.56, 0.38)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	vp.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.72, 0.56, 0.38)
	pm.material = gm
	ground.mesh = pm
	vp.add_child(ground)
	var tiles := {}
	for t in TileDb.tiles:
		var item = t.get("item")
		var shape = str(t.get("shape"))
		if item == "flagBuilding" and not tiles.has("flag"):
			tiles["flag"] = t
		elif item == "turret" and not tiles.has("turret"):
			tiles["turret"] = t
		elif item == "fuelDepot" and not tiles.has("fuel"):
			tiles["fuel"] = t
		elif item == "wall" and shape.ends_with("_H") and not tiles.has("wall"):
			tiles["wall"] = t
	var z0 := -(n - 1) * ROW * 0.5
	for p in n:
		TeamPalette.use([p, 0 if p != 0 else 1])
		var z := z0 + p * ROW
		var x := -3.5 * SPACING
		for kind in Game.KINDS:
			var v := Models.vehicle(kind, 0)
			v.position = Vector3(x, 0, z)
			v.rotation.y = 0.7
			vp.add_child(v)
			x += SPACING
		for key in ["turret", "flag", "fuel", "wall"]:
			if not tiles.has(key):
				x += SPACING
				continue
			var t: Dictionary = tiles[key].duplicate()
			t["team"] = 0
			var mi := MeshInstance3D.new()
			mi.mesh = Models.prop_mesh(t, 0, 0, 0)
			mi.position = Vector3(x, 0, z)
			vp.add_child(mi)
			if key == "turret":
				var head := Models.turret_head(0)
				head.position = Vector3(x, Models._height(t, 2.0), z)
				head.rotation.y = 0.7
				vp.add_child(head)
			x += SPACING
	var cam := Camera3D.new()
	vp.add_child(cam)
	await process_frame
	cam.fov = 30
	cam.position = Vector3(0, 95, 55)
	cam.look_at(Vector3(0, 0, 1.5))
	cam.current = true
	for i in 8:
		await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	print("wrote %s" % out)
	quit()
