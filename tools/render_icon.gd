## Renders the app icon art: the low-poly jeep in green with a red flag, three-quarter view, on a transparent
## background → res://tools/icon_art/icon_jeep.png (1024²). tools/make_icons.py turns it into the favicon and app icons.
## (tools/icon_art has a .gdignore: these are tool inputs, neither imported nor exported.)
## Needs a window:  Godot --path . -s tools/render_icon.gd   (and again with `-- small`)
extends SceneTree

const PX := 1024
const OUT := "res://tools/icon_art/icon_jeep.png"
## `-- small`: a slightly thicker pole and taller cloth, for the 16–48 px favicon.
const OUT_SMALL := "res://tools/icon_art/icon_jeep_small.png"


func _initialize() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(PX, PX)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.82, 0.9)
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(40), 0)
	sun.light_energy = 1.4
	vp.add_child(sun)
	var jeep := Models.vehicle("jeep", 1)
	vp.add_child(jeep)
	await process_frame  # nodes enter the tree on the next frame
	# A red flag flying low from the right rear corner, the size a jeep carries it in the game (`Game._mount_flag`).
	var small := "small" in OS.get_cmdline_user_args()
	var pole := 1.45 if small else 1.26
	var cloth := Vector3(1.78, 1.0, 0.06) if small else Vector3(1.78, 0.8, 0.05)
	var k := MeshKit.new()
	k.cylinder(Vector3(0, 0, 0), 0.07 if small else 0.05, 0.05 if small else 0.04, pole, 6, Color(0.2, 0.2, 0.2))
	k.box(Vector3(cloth.x / 2, pole - cloth.y / 2 - 0.06, 0), cloth, Color(0.86, 0.12, 0.1))
	var flag := k.instance("Flag")
	var aabb := _aabb(jeep)
	flag.position = Vector3(3.75, 0, 6.75) / MapWorld.PX_PER_WORLD * Models.VEHICLE_SCALE + Vector3(0, 0.4, 0)
	flag.rotation.y = -PI / 2  # cloth streams backwards (+z, behind the jeep)
	vp.add_child(flag)
	# Frame the jeep and flag together, three-quarter view from the front left.
	var all := aabb.merge(AABB(flag.position + Vector3(-0.1, 0, 0), Vector3(0.2, pole + 0.1, cloth.x)))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var centre := all.get_center()
	vp.add_child(cam)
	await process_frame
	cam.look_at_from_position(centre + Vector3(-1, 0.8, -1.1).normalized() * 20.0, centre, Vector3.UP)
	cam.size = all.size.length() * 0.68
	cam.current = true
	for i in 8:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var out := OUT_SMALL if small else OUT
	img.save_png(ProjectSettings.globalize_path(out))
	print("wrote %s" % out)
	quit()


func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out
