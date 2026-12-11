## Draws one of everything a match shows for the first time, out of sight behind the title screen: explosions, smoke,
## flames, debris, splashes, blood, scorch marks, every kind of round and its shadow, a mine, track marks, a wreck, a
## vehicle's hit flash and lift clip. The first time a machine draws a kind of material (fresh install, new driver,
## cleared cache), Godot builds its shader pipelines in that frame: about 0.8 s, so the first explosion of a session
## froze the match. Here it happens behind the menus instead.
##
## A small viewport in the title's world (its sun, shadows and environment), multisampled like a match view
## (`PlayerView`), looking at a spot far outside the title camera's view; it runs for a few seconds, then frees itself.
## The motor pool and the vehicle-lost screen have worlds of their own and are not covered.
class_name ShaderWarmup
extends SubViewport

const SPOT := Vector3(3000, 0, 3000)
## Once a session is enough: the pipelines stay built (and Godot caches them on disk for the next start).
static var done := false
const SECONDS := 3.0

var _fx := Fx.new()
var _time := 0.0
var _started := false


func _init() -> void:
	size = Vector2i(320, 180)
	msaa_3d = Viewport.MSAA_2X  # as the match views, whose pipelines these are
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	audio_listener_enable_3d = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = SPOT + Vector3(0, 16, 12)
	cam.look_at(SPOT)
	cam.current = true
	_fx.name = "Fx"
	add_child(_fx)
	_fx.position = Vector3.ZERO
	# Models and materials drawn as a match draws them.
	Vehicle.prepare_materials()
	Projectiles.prepare_materials()
	var tank := Models.vehicle("tank", 0)
	_place(tank, Vector3(-3, 0, 0))
	for mi in tank.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = Vehicle._flash_material()
	var lifted := Models.vehicle("jeep", 1)
	_place(lifted, Vector3(3, 0, 0))
	for mi in lifted.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = Vehicle._lift_clip_kept
	var wreck := MeshInstance3D.new()
	wreck.mesh = Models.vehicle_wreck("tank", 0)
	wreck.material_override = Vehicle._wreck_material()
	_place(wreck, Vector3(0, 0, 3))
	var x := -5.0
	for weapon in Projectiles.DEFS:
		var round := MeshInstance3D.new()
		round.mesh = Projectiles.projectile_mesh(weapon, 0)
		_place(round, Vector3(x, 1.0, -3))
		var shadow := MeshInstance3D.new()
		shadow.mesh = Projectiles._shadow_mesh(weapon)
		_place(shadow, Vector3(x, 0.02, -3))
		x += 1.0
	var mine := MeshInstance3D.new()
	mine.mesh = Projectiles.mine_mesh()
	_place(mine, Vector3(0, 0, -5))
	var marks := TrackMarks.new()
	add_child(marks)
	marks.stamp(SPOT.x, -SPOT.z, 0.0, 0.6, 0.3, 1.0)


func _place(node: Node3D, offset: Vector3) -> void:
	add_child(node)
	node.position = SPOT + offset


func _process(dt: float) -> void:
	if not _started:
		_started = true
		# Every effect once, spread round the spot (game helpers take Godot positions).
		_fx.explosion(SPOT + Vector3(-4, 0.5, 2))
		_fx.big_explosion(SPOT + Vector3(4, 0.5, 2))
		_fx.mine_blast(SPOT + Vector3(0, 0.2, 4))
		_fx.muzzle_flash(SPOT + Vector3(-2, 1, -1))
		_fx.backblast(SPOT + Vector3(2, 1, -1), Vector3(0, 0, 1))
		_fx.puff(SPOT + Vector3(0, 1, 0), 1.0, Color(0.8, 0.75, 0.7, 0.7), 1.5)
		_fx.splash(SPOT + Vector3(-5, 0, -4))
		_fx.ripple(SPOT + Vector3(5, 0, -4), 1.0, 1.0)
		_fx.scorch(SPOT + Vector3(-1, 0, 1), 1.5)
		_fx.casing(SPOT + Vector3(1, 1, 1), Vector3.RIGHT)
		_fx.dust(SPOT + Vector3(0, 0, -2))
		_fx.blood(SPOT + Vector3(2, 0, 3))
		for shape in ["BNO_BLDG_N", "BNO_PALM_1S", "BNO_AMMO", "BNO_FUEL_N"]:
			_fx.building_destruction(SPOT + Vector3(randf_range(-4, 4), 0, randf_range(-3, 3)), shape)
		_fx.bridge_planks(SPOT + Vector3(0, 0.5, 5), false)
	_fx.tick_debris()
	_time += dt
	if _time > SECONDS:
		queue_free()
