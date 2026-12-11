## Renders the vehicle icons (the map picker's fleet list and the vehicle-lost screen's lives row): each of our
## vehicles side-on, facing right, as a 16 px two-tone blue silhouette in the manner of the original's →
## res://assets/vehicles/<jeep|heli|tank|asv>.png. Drawn 2× with nearest filtering where they are used.
## Needs a window:  Godot --path godot -s tools/render_vehicle_icons.gd
extends SceneTree

const KINDS := {"jeep": "jeep", "heli": "helicopter", "tank": "tank", "asv": "asv"}
const OUT := "res://assets/vehicles/%s.png"
const PX := 16
## Rendered this many times larger, then reduced: a pixel is set where the vehicle covers enough of its block.
const OVER := 8
const LIGHT := Color8(63, 155, 217)
const DARK := Color8(24, 121, 178)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for file: String in KINDS:
		var vp := SubViewport.new()
		vp.size = Vector2i(PX * OVER, PX * OVER)
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_CLEAR_COLOR
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color.WHITE
		env.environment.ambient_light_energy = 0.5
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-60), 0, 0)  # from above: tops light, sides and undersides dark
		vp.add_child(sun)
		var model := Models.vehicle(KINDS[file], 0)
		model.rotation.y = -PI / 2  # front (−z) to the right
		vp.add_child(model)
		var box := _bounds(model)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = maxf(box.size.x, box.size.y) * 1.08
		cam.position = Vector3(box.get_center().x, box.get_center().y, 50.0)
		vp.add_child(cam)
		cam.current = true
		for i in 8:
			await process_frame
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		var out := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
		var lums: Array[float] = []
		var cover := {}
		for y in PX:
			for x in PX:
				var a := 0.0
				var l := 0.0
				for by in OVER:
					for bx in OVER:
						var c := img.get_pixel(x * OVER + bx, y * OVER + by)
						a += c.a
						l += c.get_luminance() * c.a
				if a / (OVER * OVER) > 0.4:
					cover[Vector2i(x, y)] = l / a
					lums.append(l / a)
		lums.sort()
		var split := lums[lums.size() / 2] if not lums.is_empty() else 0.5
		for p: Vector2i in cover:
			out.set_pixelv(p, LIGHT if cover[p] >= split else DARK)
		out.save_png(OUT % file)
		print("wrote ", OUT % file)
		vp.queue_free()
		await process_frame
	quit()


## The model's bounds in its parent's space (meshes only, the rotor blur left out).
func _bounds(model: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.name == "Blur" or mi.mesh == null:
			continue
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
