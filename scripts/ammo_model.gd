## A small 3D view of the actual round a vehicle fires (the in-game projectile and mine models), turning slowly
## on its side. Used for the motor pool's ammo line.
class_name AmmoModel
extends SubViewportContainer

var _pivot := Node3D.new()


## `weapon`: a Projectiles weapon key (tankShell, heliShell, heliMissile, asvMissile, grenade), "mine", or "fuel"
## (a jerrycan, like the fuel icon on the original's dashboards).
## `shell_scale`: how big round shells (and grenades) are drawn relative to a missile's length; small icons pass more.
func _init(weapon: String, team: int, px: Vector2 = Vector2(48, 26), shell_scale: float = 0.62) -> void:
	custom_minimum_size = px
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # a still picture, drawn every frame
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.size = Vector2i(px * 2.0)
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.82, 0.9)
	env.environment.ambient_light_energy = 0.7
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	var mi := MeshInstance3D.new()
	if weapon == "fuel":
		mi.mesh = jerrycan_mesh()
	elif weapon == "mine":
		mi.mesh = Projectiles.mine_mesh()
	else:
		mi.mesh = Projectiles.projectile_mesh(weapon, team)
	# Lie the round along +x (its nose to the right), centred and scaled to fill the view.
	var aabb := mi.mesh.get_aabb()
	var long := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	# Long rounds (missiles) fill the width; round shells and the mine stay smaller so they read as ammo.
	var target := 1.6 if weapon.ends_with("Missile") else (1.15 if weapon == "mine" else (0.9 if weapon == "fuel" else shell_scale))
	var s := target / maxf(long, 0.01)
	mi.scale = Vector3.ONE * s
	mi.position = -aabb.get_center() * s
	if weapon != "mine" and weapon != "fuel":
		mi.rotation.y = -PI / 2
		mi.position = Vector3(aabb.get_center().z, -aabb.get_center().y, 0) * s
	_pivot.add_child(mi)
	_pivot.rotation.x = 0.45 if weapon == "mine" else (0.15 if weapon == "fuel" else 0.25)
	vp.add_child(_pivot)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.0 if weapon == "mine" else 0.95
	cam.position = Vector3(0, 0, 4)
	vp.add_child(cam)


func _process(dt: float) -> void:
	# Spin about the round's long axis (a mine turns flat), so it reads as a solid model.
	_pivot.rotate_object_local(Vector3.RIGHT if _pivot.get_child(0).rotation.y != 0.0 else Vector3.UP, dt * 1.2)


static var _jerrycan: Mesh


## Yellow jerrycan: a flat upright can with an X pressed into each side, a three-bar handle on top and a spout cap.
static func jerrycan_mesh() -> Mesh:
	if _jerrycan == null:
		var k := MeshKit.new()
		var yellow := Color(0.95, 0.78, 0.12)
		var ridge := yellow.darkened(0.25)
		Models._bevel(k, Vector3(0, 0.35, 0), Vector3(0.5, 0.7, 0.24), yellow, 0.04)
		for side in [-1.0, 1.0]:
			for a in [0.62, -0.62]:
				k.box(Vector3(0, 0.33, side * 0.125), Vector3(0.05, 0.62, 0.02), ridge, Basis(Vector3.BACK, a))  # the X
			k.box(Vector3(0, 0.33, side * 0.125), Vector3(0.44, 0.03, 0.02), ridge)  # seam
		for x in [-0.14, 0.0, 0.14]:
			k.box(Vector3(x, 0.76, 0), Vector3(0.05, 0.12, 0.1), ridge)  # handle bars
		k.box(Vector3(0, 0.82, 0), Vector3(0.36, 0.04, 0.1), ridge)
		k.cylinder(Vector3(0.18, 0.7, 0), 0.06, 0.05, 0.1, 6, Color(0.75, 0.15, 0.1))  # spout cap
		_jerrycan = k.commit()
	return _jerrycan
