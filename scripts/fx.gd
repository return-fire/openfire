## Cheap low-poly effects: explosions, puffs, splashes and muzzle flashes (tweened meshes, no particles).
class_name Fx
extends Node3D

## Emitted for the effects an online client must replay (host only listens).
signal played(kind: String, at: Vector3, scale: float)

static var _sphere: Mesh
var _quiet := false
static var _cube: BoxMesh
static var _tongue: Mesh


## Lumpy low-poly ball (the rocks' and bushes' blob), radius 0.5: fire, smoke, clods.
static func _sphere_mesh() -> Mesh:
	if _sphere == null:
		var k := MeshKit.new()
		k.blob(Vector3.ZERO, Vector3.ONE * 0.5, Color.WHITE, 7, 0.22)
		_sphere = k.commit()
	return _sphere


## Three chunky flame tongues on a base, 1 unit tall: orange body, near-white tips (vertex colours).
static func _tongue_mesh() -> Mesh:
	if _tongue == null:
		var k := MeshKit.new()
		var orange := Color(1.0, 0.48, 0.08)
		var yellow := Color(1.0, 0.82, 0.28)
		var white := Color(1.0, 0.97, 0.82)
		k.taper(Vector3.ZERO, Vector2(0.46, 0.4), Vector2(0.36, 0.3), 0.1, Color(0.85, 0.2, 0.04), Basis.IDENTITY, Vector2.ZERO, orange)
		for i in 3:
			var a := TAU * i / 3.0 + 0.4 * i
			var off := Vector3(cos(a), 0, sin(a)) * 0.1
			var tilt := Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.25 * (i - 1))
			var h := 1.0 if i == 0 else 0.7
			k.taper(off + Vector3(0, 0.08, 0), Vector2(0.3, 0.26), Vector2(0.17, 0.14), h * 0.45, orange, tilt, Vector2.ZERO, yellow)
			k.taper(off + Vector3(0, 0.08, 0) + tilt * Vector3(0, h * 0.45, 0), Vector2(0.17, 0.14), Vector2(0.02, 0.02), h * 0.55, yellow, tilt, Vector2(0.04, 0.0), white)
		_tongue = k.commit()
	return _tongue


static func _cube_mesh() -> BoxMesh:
	if _cube == null:
		_cube = BoxMesh.new()
		_cube.size = Vector3.ONE
	return _cube


## One material of each kind the effects make, kept as long as this node. Godot frees the shader it generates for a
## kind of material along with the last material of that kind, and generating it again stalls the frame that needs
## it (6–12 ms): any fire, smoke or debris that started after a lull paid that.
var _keep: Array[Material] = []


func _ready() -> void:
	_keep = [_mat(Color.WHITE, false), _mat(Color.WHITE, true), _flame_mat(false), _flame_mat(true), _solid_mat(Color.WHITE)]
	for m in _keep:
		m.get_rid()  # a material only makes its shader once something asks for it
	# Made once a session on first use, which stalled that frame: the blood and crater meshes (4.5 ms and 0.7 ms) and
	# the debris table (1.5 ms, read by the first building to fall).
	_blood_mesh_set()
	_scorch_mesh_set()
	destruction()


func _mat(color: Color, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## A flame's: fireball lumps take their colour from it, tongues from their vertex colours.
func _flame_mat(tongues: bool) -> StandardMaterial3D:
	var m := _mat(Color(1.0, 1.0, 1.0, 1.0) if tongues else Color(1.0, 0.68, 0.25, 1.0), true)
	m.vertex_color_use_as_albedo = tongues
	m.vertex_color_is_srgb = true
	return m


## Opaque and lit: clods and crate bits.
func _solid_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


func _blob(at: Vector3, size: float, color: Color, life: float, grow: float, rise: float, unshaded := false, mesh: Mesh = null, drift := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh if mesh else _sphere_mesh()
	var mat := _mat(color, unshaded)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = Vector3.ONE * size
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	add_child(mi)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size * grow, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var move := tw.tween_property(mi, "position", at + Vector3(0, rise, 0) + drift, life)
	if drift != Vector3.ZERO:
		move.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)  # blown out fast, then hanging
	tw.tween_property(mat, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


func puff(at: Vector3, size: float, color: Color, life: float) -> void:
	_blob(at, size, color, life, 2.2, 0.4)


## A missile's back-blast: a hot flash at the launcher's rear and smoke blowing out backwards along `back`.
func backblast(at: Vector3, back: Vector3) -> void:
	_blob(at, 0.35, Color(1.0, 0.8, 0.45, 0.9), 0.12, 1.8, 0.0, true)
	for i in 4:
		var jitter := Vector3(randf_range(-0.15, 0.15), randf_range(0.0, 0.15), randf_range(-0.15, 0.15))
		_blob(at + back * 0.15 * i, 0.3 + i * 0.08, Color(0.85, 0.85, 0.82, 0.75 - i * 0.1), 0.7 + i * 0.12, 2.4, 0.3, false, null, back * (1.0 + i * 0.45) + jitter)


func play(kind: String, at: Vector3, scale_: float = 1.0) -> void:
	match kind:
		"muzzle":
			muzzle_flash(at)
		"explosion":
			explosion(at, scale_)
		"big":
			big_explosion(at)
		"splash":
			splash(at)
		"dust":
			dust(at)
		"mine":
			mine_blast(at)
		"scorch":
			scorch(at, scale_)
		"blood":
			blood(at, scale_)
		_:
			if kind.begins_with("building:"):  # "building:<shape>:<crushed 0/1>"
				var parts := kind.split(":")
				building_destruction(at, parts[1], parts.size() > 2 and parts[2] == "1")


func muzzle_flash(at: Vector3) -> void:
	played.emit("muzzle", at, 1.0)
	_blob(at, 0.6, Color(1.0, 0.85, 0.4, 0.95), 0.12, 1.8, 0.0, true)
	_flash_light(at, Color(1.0, 0.75, 0.4), 3.0, 5.0, 0.1)


## Brief light that lights up the ground and nearby models (fireballs, muzzle flashes).
func _flash_light(at: Vector3, color: Color, energy: float, light_range: float, life: float) -> void:
	var l := OmniLight3D.new()
	l.position = at + Vector3(0, 0.8, 0)
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, life).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)


static var _ring_mesh: CylinderMesh


## Flat ring of dust racing out along the ground.
func _shockwave(at: Vector3, radius: float, life: float) -> void:
	_ring(at + Vector3(0, 0.15, 0), Color(0.95, 0.88, 0.72, 0.55), Vector3(0.3, 1, 0.3), Vector3(radius, 2.5, radius), life, true)


## A flat ring (the shared open cylinder) that grows from scale `from` to `to` and fades out over `life`: shockwaves
## (`sharp`: a cubic burst and a late fade) and ripples on the water.
func _ring(at: Vector3, color: Color, from: Vector3, to: Vector3, life: float, sharp: bool) -> void:
	if _ring_mesh == null:
		_ring_mesh = CylinderMesh.new()
		_ring_mesh.top_radius = 1.0
		_ring_mesh.bottom_radius = 1.0
		_ring_mesh.height = 0.08
		_ring_mesh.radial_segments = 14
		_ring_mesh.cap_top = false
		_ring_mesh.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	var mat := _mat(color, true)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = from
	add_child(mi)
	var tw := create_tween().set_parallel(true)
	var grow := tw.tween_property(mi, "scale", to, life).set_ease(Tween.EASE_OUT)
	var fade := tw.tween_property(mat, "albedo_color:a", 0.0, life)
	if sharp:
		grow.set_trans(Tween.TRANS_CUBIC)
		fade.set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


func explosion(at: Vector3, scale_: float = 1.0) -> void:
	if not _quiet:
		played.emit("explosion", at, scale_)
	_blob(at + Vector3(0, 0.3, 0), 1.2 * scale_, Color(1.0, 0.75, 0.3, 1.0), 0.25, 2.4, 0.3, true)
	_blob(at + Vector3(0, 0.5, 0), 0.8 * scale_, Color(1.0, 0.95, 0.7, 1.0), 0.12, 2.0, 0.2, true)
	# Fireball body: lumps round the core, orange and red, rising and burning off.
	for i in 5:
		var a := TAU * i / 5.0 + randf() * 0.5
		var off := Vector3(cos(a) * 0.55, 0.35 + (i % 2) * 0.35, sin(a) * 0.5) * scale_
		_blob(at + off, randf_range(0.6, 0.85) * scale_, Color(1.0, 0.5, 0.1) if i % 2 == 0 else Color(0.92, 0.28, 0.06), randf_range(0.3, 0.45), 1.7, 0.6 * scale_, true)
	_flash_light(at, Color(1.0, 0.6, 0.25), 4.0 * scale_, 7.0 * scale_, 0.35)
	if scale_ >= 1.0 and at.y < 1.5:
		_shockwave(at, 3.0 * scale_, 0.45)
	# Sparks: small bright chips flung outward that fade quickly.
	for i in int(5 * scale_):
		var dir := Vector3(randf_range(-1, 1), randf_range(0.4, 1.2), randf_range(-1, 1)).normalized()
		_blob(at + dir * 0.3, 0.12, Color(1.0, 0.85, 0.4, 1.0), 0.3, 0.6, 0.0, true)
		var spark := get_child(get_child_count() - 1) as Node3D
		create_tween().tween_property(spark, "position", at + dir * randf_range(2.0, 3.5) * scale_, 0.3).set_ease(Tween.EASE_OUT)
	for i in int(4 * scale_) + 2:
		var off := Vector3(randf_range(-0.8, 0.8), randf_range(0.2, 0.9), randf_range(-0.8, 0.8)) * scale_
		_blob(at + off, randf_range(0.6, 1.1) * scale_, Color(0.27, 0.25, 0.24, 0.8), randf_range(0.9, 1.6), 2.6, randf_range(1.5, 3.0))
	for i in int(3 * scale_) + 1:
		_debris(at, Color(0.35, 0.3, 0.25))


func big_explosion(at: Vector3) -> void:
	played.emit("big", at, 2.0)
	_quiet = true
	explosion(at, 2.0)
	_quiet = false
	for i in 6:
		_debris(at, Color(0.25, 0.25, 0.22))


## Mine: a flash, then a column of fire and smoke that keeps burning for the blast's 2.5 s.
func mine_blast(at: Vector3) -> void:
	played.emit("mine", at, 1.0)
	_quiet = true
	explosion(at, 1.6)
	_quiet = false
	var tw := create_tween()
	for i in 12:
		tw.tween_callback(func() -> void:
			var off := Vector3(randf_range(-1.5, 1.5), 0.2, randf_range(-1.5, 1.5))
			_blob(at + off, randf_range(0.5, 0.9), Color(1.0, 0.55, 0.15, 0.9), 0.35, 1.8, 0.8, true)
			_blob(at + off + Vector3(0, 0.6, 0), randf_range(0.6, 1.0), Color(0.15, 0.14, 0.13, 0.7), 1.4, 2.4, 2.5))
		tw.tween_interval(0.2)


## Flat ring spreading out on the water surface (vehicle wakes).
func ripple(at: Vector3, size: float, life: float) -> void:
	_ring(at, Color(0.97, 1.0, 1.0, 0.95), Vector3(size * 0.3, 1.5, size * 0.3), Vector3(size, 1.5, size), life, false)


static var _scorch_meshes: Array[Mesh] = []
var _scorches: Array[Node3D] = []
const MAX_SCORCHES := 120


## The crater meshes: four shapes, made once.
static func _scorch_mesh_set() -> Array[Mesh]:
	if _scorch_meshes.is_empty():
		for i in 4:
			var k := MeshKit.new()
			k.blob(Vector3.ZERO, Vector3(1.0, 0.02, 0.85), Color(0.16, 0.14, 0.12), 31 + i, 0.4)
			k.blob(Vector3(0, -0.005, 0), Vector3(1.25, 0.018, 1.1), Color(0.55, 0.45, 0.32), 51 + i, 0.4)
			_scorch_meshes.append(k.commit())
	return _scorch_meshes


## Lasting crater: a dark scorch with a lighter rim of thrown-up dirt, fading after ~25 s (oldest go first).
func scorch(at: Vector3, size: float) -> void:
	played.emit("scorch", at, size)  # online clients get the crater too
	var meshes := _scorch_mesh_set()
	var mi := MeshInstance3D.new()
	mi.mesh = meshes[randi() % meshes.size()]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(at.x, 0.03, at.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(size, 1.0, size)
	add_child(mi)
	_scorches.append(mi)
	if _scorches.size() > MAX_SCORCHES:
		_scorches.pop_front().queue_free()
	var tw := create_tween()
	tw.tween_interval(20.0)
	tw.tween_property(mi, "scale", Vector3(size * 0.6, 0.2, size * 0.6), 6.0)
	tw.tween_callback(func() -> void:
		_scorches.erase(mi)
		mi.queue_free())


static var _casing_mesh: Mesh


## A spent brass casing flicked out sideways, falling and tumbling.
func casing(at: Vector3, side: Vector3) -> void:
	if _casing_mesh == null:
		var k := MeshKit.new()
		k.cylinder(Vector3.ZERO, 0.07, 0.07, 0.24, 6, Color(0.95, 0.75, 0.3))
		_casing_mesh = k.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = _casing_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var v := side.normalized() * randf_range(2.0, 3.5) + Vector3(0, randf_range(1.0, 2.5), 0)
	var spin := Vector3(randf_range(-15, 15), randf_range(-15, 15), randf_range(-15, 15))
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		mi.position = at + v * t + Vector3(0, -9.8 * 0.5 * t * t, 0)
		mi.rotation = spin * t
	, 0.0, 0.8, 0.8)
	tw.tween_callback(mi.queue_free)


## A building comes down: a low ring of dust rolling outward.
func dust(at: Vector3) -> void:
	played.emit("dust", at, 1.0)
	for i in 10:
		var a := TAU * i / 10.0 + randf() * 0.3
		var start := at + Vector3(cos(a) * 1.2, 0.4, sin(a) * 1.2)
		_blob(start, randf_range(0.9, 1.4), Scenery.dust(Color(0.78, 0.7, 0.58, 0.7)), randf_range(1.4, 2.2), 2.4, 0.6)
		var cloud := get_child(get_child_count() - 1) as Node3D
		create_tween().tween_property(cloud, "position", start + Vector3(cos(a) * 2.5, 0.8, sin(a) * 2.5), 1.6).set_ease(Tween.EASE_OUT)


func splash(at: Vector3) -> void:
	played.emit("splash", at, 1.0)
	_blob(at, 0.6, Color(0.85, 0.95, 1.0, 0.85), 0.5, 2.5, 1.2)
	for i in 4:
		var off := Vector3(randf_range(-0.6, 0.6), 0.2, randf_range(-0.6, 0.6))
		_blob(at + off, 0.35, Color(0.8, 0.92, 1.0, 0.8), 0.6, 1.5, 1.6)


static var _blood_meshes: Array[Mesh] = []
var _bloods: Array[Node3D] = []
const MAX_BLOODS := 40
const BLOOD_RED := Color(0.62, 0.04, 0.03)


## The splat meshes: four shapes, made once.
static func _blood_mesh_set() -> Array[Mesh]:
	if _blood_meshes.is_empty():
		for i in 4:
			var k := MeshKit.new()
			k.blob(Vector3.ZERO, Vector3(1.4, 0.02, 1.15), BLOOD_RED.darkened(0.25), 71 + i, 0.6)
			k.blob(Vector3(0.3, 0.004, -0.2), Vector3(0.8, 0.02, 0.6), BLOOD_RED, 81 + i, 0.6)
			k.blob(Vector3(-0.4, 0.006, 0.35), Vector3(0.6, 0.02, 0.5), BLOOD_RED.darkened(0.1), 61 + i, 0.6)
			var rng := RandomNumberGenerator.new()
			rng.seed = 91 + i
			for s in 7:
				# Streaks and drops thrown out from the middle.
				var a := rng.randf() * TAU
				var d := rng.randf_range(0.9, 1.9)
				var length := rng.randf_range(0.25, 0.6)
				var out := Vector3(cos(a), 0, sin(a))
				k.xf = Transform3D(Basis(Vector3.UP, -a), out * d)  # long side pointing outwards
				k.blob(Vector3.ZERO, Vector3(length, 0.02, 0.14), BLOOD_RED.darkened(rng.randf_range(0.0, 0.3)), 101 + i * 10 + s, 0.3)
				k.xf = Transform3D.IDENTITY
				k.blob(out * (d + length + 0.2), Vector3(0.12, 0.02, 0.12), BLOOD_RED, 201 + i * 10 + s, 0.2)
			_blood_meshes.append(k.commit())
	return _blood_meshes


## A tent run over with the soldiers inside, as in the original: red droplets spray out and a splat stays on the
## ground (wider than the flattened tent, streaked outwards), fading after ~30 s.
func blood(at: Vector3, size: float = 1.25) -> void:
	played.emit("blood", at, size)  # online clients see it too
	var meshes := _blood_mesh_set()
	var mi := MeshInstance3D.new()
	mi.mesh = meshes[randi() % meshes.size()]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(at.x, 0.035, at.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(size * 0.3, 1.0, size * 0.3)
	add_child(mi)
	_bloods.append(mi)
	if _bloods.size() > MAX_BLOODS:
		_bloods.pop_front().queue_free()
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3(size, 1.0, size), 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(28.0)
	tw.tween_property(mi, "scale", Vector3(size * 0.5, 0.2, size * 0.5), 6.0)
	tw.tween_callback(func() -> void:
		_bloods.erase(mi)
		mi.queue_free())
	# The spray: droplets arcing out and falling.
	for i in 14:
		var drop := MeshInstance3D.new()
		drop.mesh = _sphere_mesh()
		drop.material_override = _mat(BLOOD_RED.lightened(randf_range(0.0, 0.15)), false)
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drop.scale = Vector3.ONE * randf_range(0.08, 0.18)
		var from := Vector3(at.x, 0.4, at.z)
		drop.position = from
		add_child(drop)
		var v := Vector3(randf_range(-3.5, 3.5), randf_range(2.5, 5.5), randf_range(-3.5, 3.5)) * size
		var life := randf_range(0.45, 0.8)
		var dt := create_tween()
		dt.tween_method(func(time: float) -> void:
			drop.position = from + v * time + Vector3(0, -12.0 * 0.5 * time * time, 0)
			drop.position.y = maxf(drop.position.y, 0.04)
		, 0.0, life, life)
		dt.tween_callback(drop.queue_free)


func _debris(at: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere_mesh()
	var mat := _solid_mat(color)
	mi.material_override = mat
	mi.scale = Vector3.ONE * randf_range(0.15, 0.35)
	mi.position = at + Vector3(0, 0.3, 0)
	add_child(mi)
	var v := Vector3(randf_range(-4, 4), randf_range(4, 8), randf_range(-4, 4))
	var spin := Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	var t := 0.0
	var tw := create_tween()
	tw.tween_method(func(time: float) -> void:
		mi.position = at + Vector3(0, 0.3, 0) + v * time + Vector3(0, -9.8 * 0.5 * time * time, 0)
		mi.rotation = spin * time
		if mi.position.y < 0.0:
			mi.position.y = 0.0
	, t, 1.4, 1.4)
	tw.tween_callback(mi.queue_free)


# ── Original destruction effects ──────────────────────────────────────────────
# Data: `pnpm godot:data` → data/destruction.json (`exportDestruction` in scripts/export-godot-data.ts), from the
# building table (`0x44F850`: +44 effect, +40 drive-over effect, flag 0x10 offset), the Expl records (`sub_418120`)
# and the debris scripts (`funcs_428DD9`). Positions inside the records are px: x east, y south, z up; 8 px a unit.

## Sounds the debris landings ask for (`sub_428A30` → impact record op 3). Played locally on every peer, since the
## debris itself runs on every peer.
signal sfx(name: String, at: Vector3)

const DESTRUCTION_PATH := "res://data/destruction.json"
const PX := 1.0 / MapWorld.PX_PER_WORLD
const TICK := 1.0 / 60.0
## 16.16 fixed point and the binary's angle unit (0x400000 a turn).
const FX16 := 1.0 / 65536.0
const ANGLE := TAU / float(0x400000)

static var _destruction: Dictionary = {}

## `surface_at(Vector3) -> "water" | "concrete" | "ground"` for debris landings; set by the game.
var surface_at: Callable
## Randomness of debris and planks (`sub_42DF00`); seed it for repeatable tests.
var rng := RandomNumberGenerator.new()
var _pieces: Array[Dictionary] = []
var _tick_acc := 0.0


static func destruction() -> Dictionary:
	if _destruction.is_empty():
		var f := FileAccess.open(DESTRUCTION_PATH, FileAccess.READ)
		if f:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_destruction = d
	return _destruction


## The building type a stage change destroys (`sub_4377F0`: the destroyed type is the one the cell held; each stage
## of the flag house and gun tower is its own type). Bridge spans are types 74/75 whatever their tile. A remake-only
## stage (the type does not change, e.g. a house's first damage) destroys nothing. "" = no effect.
static func destroyed_shape(t: Dictionary, span_axis: int, from_stage: int, to_stage: int) -> String:
	if to_stage <= from_stage:
		return ""
	if span_axis == MapWorld.Span.EW:
		return "BNO_BRIGE_H"
	if span_axis == MapWorld.Span.NS:
		return "BNO_BRIGE_V"
	var shape = t.get("shape")
	if shape == null:
		return ""
	var damaged = t.get("damagedShape")
	if from_stage == MapWorld.Stage.INTACT:
		if to_stage == MapWorld.Stage.DAMAGED and (damaged == null or damaged == shape):
			return ""
		return str(shape)
	return str(damaged if damaged != null else shape)


## What destroying `shape` spawns: the record (`name`, its timeline `effect`), the debris row and pieces, and the
## shape offset in px (flag 0x10). `crushed`: run over (`sub_4028C0` swaps the +40 record in). {} when the type has
## no table entry (rocks).
static func building_effect(shape: String, crushed := false) -> Dictionary:
	var d := destruction()
	var b: Dictionary = d.get("buildings", {}).get(shape, {})
	if b.is_empty():
		return {}
	var crush: bool = crushed and b.get("crush") != null
	var name_: String = b["crush"] if crush else b["effect"]
	var off = b.get("offsetPx")
	return {
		"shape": shape,
		"name": name_,
		"effect": d["effects"][name_],
		"row": b["crushRow"] if crush else b["debrisRow"],
		"pieces": b["crushPieces"] if crush else b["pieces"],
		"offset": Vector2(off[0], off[1]) if off != null and not crush else Vector2.ZERO,
	}


## A building of type `shape` is destroyed at the cell centre `at` (ground level): plays its record's fire, flashes
## and debris. Returns the record (the caller plays its sounds), or {}.
func building_destruction(at: Vector3, shape: String, crushed := false) -> Dictionary:
	var e := building_effect(shape, crushed)
	if e.is_empty():
		return e
	played.emit("building:%s:%d" % [shape, int(crushed)], at, 1.0)
	var off: Vector2 = e["offset"]
	var rec: Dictionary = e["effect"]
	var fire_at := at + Vector3(off.x * PX, 0, off.y * PX)
	match e["name"]:
		"b44c4d8":
			_fuel_column(fire_at, rec)
		"b445cf8":
			_ammo_cookoff(fire_at, rec)
		_:
			_record_fire(fire_at, rec)
	for ev in rec["debris"]:
		var row := int(ev[1])
		if row < 0:
			row = -1 if e["row"] == null else int(e["row"])  # op 17(−1): the building's own table and shape
		if row < 0:
			continue
		var pieces: Array = e["pieces"]
		var key := str(row)
		var tint := _debris_tint(row)
		_later(float(ev[0]) * TICK, func() -> void: spawn_debris(at, pieces, key, tint))
	return e


func _later(sec: float, cb: Callable) -> void:
	if sec <= 0.0:
		cb.call()
	else:
		create_tween().tween_interval(sec).finished.connect(cb)


## Vegetation tables (rows 6 and 7) throw leaves; the others wood and stone.
static func _debris_tint(row: int) -> Color:
	return Color(0.27, 0.42, 0.16) if row == 6 or row == 7 else Color(0.42, 0.36, 0.3)


## An Expl record as low-poly fire: its faces' frame window gives when the flames show and fade (clipped to the
## record's own length), its mesh extent their size, its face count how many; op 6 flashes light the ground for the
## ticks they are on (80 or 160 px across).
func _record_fire(at: Vector3, rec: Dictionary) -> void:
	var ticks := int(rec["ticks"])
	var fire: Array = rec["fire"]
	var first := int(fire[0])
	var last := mini(int(fire[2]), ticks)
	var half := float(rec["halfPx"]) * PX
	var top := maxf(float(rec["heightPx"]) * PX, 0.4)
	# Vegetation (0x44C3A8) burns on its wreck on the ground: small flames, not a blast in the crown.
	var low: bool = rec["rec"] == "44c3a8"
	if low:
		half *= 0.55
		top = 0.4
	if first < last:
		var fade_from := clampi(int(fire[1]), first, last)
		var n := clampi(int(rec["faces"]), 1, 10)
		for i in n:
			var off := Vector3(randf_range(-0.5, 0.5) * half, randf_range(0.0, 0.15) if low else randf_range(0.2, 0.8) * top, randf_range(-0.5, 0.5) * half)
			_flame(at + off, half * randf_range(0.7, 1.1), first * TICK, (fade_from - first) * TICK, (last - fade_from) * TICK, low)
		for i in n / 2 + 1:
			var smoke_at := at + Vector3(randf_range(-0.4, 0.4) * half, top, randf_range(-0.4, 0.4) * half)
			var life := (last - first) * TICK * randf_range(1.2, 1.8)
			_later(first * TICK + 0.1, func() -> void: _blob(smoke_at, half * 0.6, Color(0.18, 0.17, 0.16, 0.8), life, 2.6, top + 1.5))
	# Flashes: one light per run of consecutive ticks.
	var flashes: Array = rec["flashes"]
	var i := 0
	while i < flashes.size():
		var start := int(flashes[i][0])
		var px := float(flashes[i][1])
		var j := i
		while j + 1 < flashes.size() and int(flashes[j + 1][0]) == int(flashes[j][0]) + 1:
			j += 1
		var span := (j - i + 1) * TICK
		_later(start * TICK, func() -> void: _flash_light(at, Color(1.0, 0.72, 0.4), px / 20.0, px * PX * 1.2, span + 0.1))
		i = j + 1


## Fuel depot (0x44C4D8, 48 px, 112 ticks): the tank goes up in a column of fire under a smoke cap; at the
## record's second sound (Boom, tick 40) a burst rings its foot, and flames burn on round it.
func _fuel_column(at: Vector3, rec: Dictionary) -> void:
	var boom := float(rec["sounds"][-1][0]) * TICK
	_quiet = true
	explosion(at, 2.4)
	_quiet = false
	_flash_light(at, Color(1.0, 0.7, 0.35), 10.0, 18.0, 0.5)
	for i in 9:
		var off := Vector3(randf_range(-0.6, 0.6), 1.0 + i * 0.9, randf_range(-0.6, 0.6))
		var col := Color(1.0, 0.85, 0.35) if i % 2 == 0 else Color(1.0, 0.5, 0.1)
		_later(i * 0.05, func() -> void: _blob(at + off, 2.6 - i * 0.1, col, 1.0, 1.6, 1.8, true))
	_later(0.35, func() -> void:
		for i in 5:
			_blob(at + Vector3(randf_range(-1.8, 1.8), 8.5, randf_range(-1.8, 1.8)), 2.4, Color(0.25, 0.23, 0.22, 0.85), 2.4, 2.2, 2.5))
	_later(boom, func() -> void:
		_flash_light(at, Color(1.0, 0.6, 0.3), 8.0, 16.0, 0.3)
		for i in 7:
			var a := TAU * i / 7.0
			_blob(at + Vector3(cos(a) * 2.6, 0.6, sin(a) * 2.4), 1.9, Color(1.0, 0.55, 0.12), 0.55, 2.0, 0.8, true))
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		_flame(at + Vector3(cos(a) * 1.9, 0, sin(a) * 1.7), 1.6, 0.1, 1.8, 0.4, true)


## Ammo depot (0x445CF8, 96 ticks): a blast, then the rounds cook off with a pop round the store at each of the
## record's later flashes (ticks 24, 40, 56), flinging crate bits.
func _ammo_cookoff(at: Vector3, rec: Dictionary) -> void:
	var crate := Color(0.42, 0.42, 0.26)
	_quiet = true
	explosion(at, 2.6)
	_quiet = false
	for i in 6:
		_debris(at, crate)
	for f in rec["flashes"].slice(1):
		_later(float(f[0]) * TICK, func() -> void:
			var off := Vector3(randf_range(-2.0, 2.0), 0.3, randf_range(-1.8, 1.8))
			_quiet = true
			explosion(at + off, 1.4)
			_quiet = false
			for j in 3:
				_debris(at + off, crate))


## One flame of a record: grows in, holds, then fades over the faces' fade frames. `tongues`: flame tongues standing
## on the ground (burning vegetation); otherwise a lump of fireball.
func _flame(at: Vector3, size: float, delay: float, hold: float, fade: float, tongues := false) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _tongue_mesh() if tongues else _sphere_mesh()
	var mat := _flame_mat(tongues)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = Vector3.ONE * 0.001
	mi.rotation.y = randf() * TAU
	add_child(mi)
	var tw := create_tween()
	tw.tween_interval(maxf(delay, 0.001))
	tw.tween_property(mi, "scale", Vector3.ONE * size, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3(size, size * 1.25, size) if tongues else Vector3.ONE * size * 1.3, maxf(hold - 0.12, 0.01))
	tw.parallel().tween_property(mat, "albedo_color", Color(1.0, 0.72, 0.55, 0.95) if tongues else Color(0.9, 0.35, 0.12, 0.95), maxf(hold, 0.01))
	tw.tween_property(mat, "albedo_color:a", 0.0, maxf(fade, 0.05))
	tw.parallel().tween_property(mi, "position", at + Vector3(0, size * 0.6, 0), maxf(fade, 0.05))
	tw.tween_callback(mi.queue_free)


## `sub_402FD0`: a bridge span breaks into rand(3) + rand(5) + 2 planks (2–8; `sub_42DF00(n)` is 0…n−1). They lie
## across the deck, 2 px wide and 8 + rand(12) px long (`dword_445720`, `dword_44571C`) from rand(32 − length) − 16 px
## off the centre line, stepping 4·(rand(slots left − planks left) + 1) px from 16 px back along the bridge (7 slots;
## a rand(0) still steps 4 px, so the last can reach +16). Each gets a constant push (debris words 13–15): ±(rand(0.25) + rand(0.25)) px/tick east and south (`dword_445718` /
## `dword_445714`, random signs) and 0.23 + 10·rand(0.12) px/tick up (`dword_44570C` / `dword_445708`).
## `vertical`: type 75, a north–south span (planks lie east–west and step south). Rows: {along, across, length, push}.
static func plank_layout(r: RandomNumberGenerator, vertical: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var count := _rand(r, 3) + _rand(r, 5) + 2
	var along := -16.0
	var slots := 7
	for k in count:
		var left := count - 1 - k
		var step := _rand(r, slots - left) + 1 if slots - left >= 0 else 0
		slots -= step
		along += step * 4.0
		var length := 8 + _rand(r, 12)
		var across := float(_rand(r, 32 - length) - 16)
		var px := float(_rand(r, 16384) + _rand(r, 16384)) * FX16
		if _rand(r, 2) != 0:
			px = -px
		var py := float(_rand(r, 16384) + _rand(r, 16384)) * FX16
		if _rand(r, 2) != 0:
			py = -py
		var pz := float(15073 + 10 * _rand(r, 7864)) * FX16
		out.append({"along": along, "across": across, "length": float(length), "push": Vector3(px, py, pz), "vertical": vertical})
	return out


## `sub_42DF00(n)`: 0 … n − 1.
static func _rand(r: RandomNumberGenerator, n: int) -> int:
	return r.randi_range(0, n - 1) if n > 0 else 0


## Throws the planks of a broken span at the cell centre `at` (deck height): each a debris piece running record
## `unk_445680` (`sub_428D00`, cel 166): 0.2 px/tick out along its centre's side, yaw and pitch spin, then from age 20
## gravity and the landing splash or hit (`sub_428A30`). Returns how many.
## `destroyer`: the velocity (wu/s, x east, z north) of the shell or missile that broke the span (zero for anything
## else). `sub_402FD0` adds a quarter of it to every plank's push, with the axes crossed as the original has them (east
## push from the round's southward speed, south push from its eastward speed).
func bridge_planks(at: Vector3, vertical: bool, destroyer := Vector2.ZERO) -> int:
	var script: Dictionary = destruction().get("scripts", {}).get("445680", {})
	if script.is_empty():
		return 0
	var px_tick := MapWorld.PX_PER_WORLD / 60.0
	var extra := Vector3(0.25 * -destroyer.y * px_tick, 0.25 * destroyer.x * px_tick, 0.0)  # px/tick: east, south, up
	var planks := plank_layout(rng, vertical)
	for p in planks:
		var along: float = p["along"]
		var length: float = p["length"]
		var centre: float = p["across"] + length / 2.0  # the quad's centroid (`sub_427F50`), its flying direction
		var pos := Vector3(centre, along, 0) if vertical else Vector3(along, centre, 0)
		var dir := Vector3(signf(centre), 0, 0) if vertical else Vector3(0, signf(centre), 0)
		var size := Vector3(length, 0.8, 2.0) if vertical else Vector3(2.0, 0.8, length)
		_add_piece(at, pos, dir, p["push"] + extra, size, Models.WOOD.darkened(rng.randf_range(0.0, 0.25)), script, Vector2(length, 2.0).length())
	return planks.size()


## Building debris (`sub_417CD0` → `sub_428E30`): one piece per classed face, running its class's script from table
## row `row` (`off_4517C0 + 16·row`), flying out from its part's origin. Returns how many.
func spawn_debris(at: Vector3, pieces: Array, row: String, color: Color) -> int:
	var d := destruction()
	var scripts: Array = d.get("rows", {}).get(row, [])
	var n := 0
	for pc in pieces:
		var cls := int(pc[0])
		var key = scripts[cls - 1] if cls - 1 < scripts.size() else null
		if key == null:
			continue
		var script: Dictionary = d["scripts"].get(str(key), {})
		if script.is_empty():
			continue
		var pos := Vector3(pc[1], pc[2], pc[3])
		var dir := pos - Vector3(pc[4], pc[5], pc[6])
		dir = dir.normalized() if dir.length() > 0.001 else Vector3.ZERO
		var edge := maxf(float(pc[7]) * 0.7, 2.0)
		# Leaves (rows 6 and 7) fly as thin fronds; the rest as chunks.
		var leaf := row == "6" or row == "7"
		var size := Vector3(edge * 0.18, 0.4, edge * 0.45) if leaf else Vector3(edge, edge * 0.5, edge)
		_add_piece(at, pos, dir, Vector3.ZERO, size, color.darkened(rng.randf_range(0.0, 0.25)), script, float(pc[7]))
		n += 1
	return n


## A debris piece: px position (east, south, up) from `at`, direction, constant push, box size in px.
func _add_piece(at: Vector3, pos: Vector3, dir: Vector3, push: Vector3, size_px: Vector3, color: Color, script: Dictionary, extent_px: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _cube_mesh()
	var mat := _mat(color, false)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = size_px * PX
	add_child(mi)
	var state := []
	state.resize((script["ops"] as Array).size())
	var p := {
		"node": mi, "mat": mat, "base": at, "script": script, "x": pos.x, "y": pos.y, "z": pos.z,
		"dir": dir, "push": push, "speed": 0.0, "vz": 0.0, "gravity": false, "yaw": 0.0, "pitch": 0.0,
		"yaw_rate": 0.0, "pitch_rate": 0.0, "age": 0.0, "state": state, "dead": false, "extent": extent_px,
		"flat": false, "dissolve": 0.0, "half_height": size_px.y * 0.5,
	}
	_pieces.append(p)
	_run_ops(p, 0)  # `sub_428D00` runs the ops once at spawn
	_place(p)


func _process(dt: float) -> void:
	if _pieces.is_empty():
		_tick_acc = 0.0
		return
	_tick_acc += dt
	while _tick_acc >= TICK:
		_tick_acc -= TICK
		tick_debris()


## One 60 Hz debris tick (`sub_428BE0`): the age clock starts at 1 and adds the script's rate; the piece goes at its
## life. Returns how many pieces are left.
func tick_debris() -> int:
	for p in _pieces:
		var script: Dictionary = p["script"]
		p["age"] = 1.0 if p["age"] == 0.0 else p["age"] + float(script["rate"])
		if p["age"] >= float(script["life"]):
			p["dead"] = true
		else:
			_run_ops(p, int(p["age"]))
	for p in _pieces:
		if p["dead"]:
			(p["node"] as Node).queue_free()
		else:
			_place(p)
	_pieces = _pieces.filter(func(p: Dictionary) -> bool: return not p["dead"])
	return _pieces.size()


func debris_count() -> int:
	return _pieces.size()


## The op handlers of `funcs_428DD9` (as `originalDebris.ts`): 2 speed along the piece's direction (`sub_428410`),
## 3 / 4 yaw / pitch spin (`sub_428500` / `sub_4285E0`), 5 cel animation (`sub_4286C0`: the 1917 dissolve, drawn here
## as the piece fading), 6 gravity (`sub_4287F0`, 1310/tick² down to −1 px/tick by default), 7 floor (`sub_4288A0`),
## 8 damping of the push (`sub_4288E0`), 9 gravity and flattening onto the ground (`sub_428980`), 10 landing effect
## (`sub_428A30`). Op 1 fades only cels 870/894/1061 (none thrown here). The push (words 13–15) is the base of each
## tick's move (`sub_428BE0`).
func _run_ops(p: Dictionary, age: int) -> void:
	var push: Vector3 = p["push"]
	var m := push
	var moved := false
	var ops: Array = (p["script"] as Dictionary)["ops"]
	var state: Array = p["state"]
	var dir: Vector3 = p["dir"]
	for i in ops.size():
		if p["dead"]:
			break
		var o: Array = ops[i]
		var op := int(o[0])
		var start := int(o[1])
		var end := int(o[2])
		var a4 := int(o[4])
		var a5 := int(o[5])
		var a6 := int(o[6])
		var a7 := int(o[7])
		var live := start <= age and age <= end
		match op:
			2:
				if not live:
					continue
				if state[i] == null:
					var target := a5
					if a7 != 0:
						target = a7 + 16 * _rand(rng, (a5 - a7) >> 4)
					state[i] = target
					if a4 != -1:
						p["speed"] = a4 * FX16
				p["speed"] = _ease(p["speed"], float(state[i]) * FX16, a6 * FX16)
				m.x += dir.x * p["speed"]
				m.y += dir.y * p["speed"]
				if not p["gravity"]:
					m.z += dir.z * p["speed"]
				moved = true
			3, 4:
				if not live:
					continue
				var rate_key := "yaw_rate" if op == 3 else "pitch_rate"
				if state[i] == null:
					if a4 != -1:
						p[rate_key] = float(a4)
					var target := a6
					if a6 != a7:
						var k := (a7 - a6 + 0x20000) >> 9
						target = a6 + ((_rand(rng, k) + _rand(rng, k)) << 8)
						if _rand(rng, 4) & 1:
							target = -target
					state[i] = target
				p[rate_key] = _ease(p[rate_key], float(state[i]), float(a5))
				if op == 3:
					p["yaw"] += p[rate_key] * ANGLE
				else:
					p["pitch"] += p[rate_key] * ANGLE
			5:
				if start <= age:
					var t := age - start
					p["dissolve"] = clampf(float(t + 1) / maxf(end, 1.0), 0.0, 1.0) if t < end else 1.0
			6, 9:
				if not live:
					continue
				if state[i] == null:
					state[i] = 0
					if op == 6 and (a4 & 1) != 0:
						p["vz"] = dir.z * p["speed"]
					p["gravity"] = true
				var accel := (a5 if op == 6 and a5 != 0 else 1310) * FX16
				var term := (a6 if op == 6 and a6 != 0 else -65536) * FX16
				p["vz"] = maxf(term, p["vz"] - accel)
				m.z += p["vz"]
				moved = true
				if op == 9 and p["z"] + m.z - p["half_height"] <= 0.0:
					p["flat"] = true
					if (a4 & 2) != 0:
						p["dead"] = true
			7:
				if live and p["z"] <= a4 * FX16:
					m.z = -p["z"]
					moved = true
			8:
				if not live:
					continue
				if a4 != 0:
					push.x = _ease(push.x, 0.0, a4 * FX16)
				if a5 != 0:
					push.y = _ease(push.y, 0.0, a5 * FX16)
				if a6 != 0:
					push.z = _ease(push.z, 0.0, a6 * FX16)
				p["push"] = push
			10:
				if live and state[i] == null and p["z"] <= 0.0 and _land(p, a4):
					state[i] = 0
					p["dead"] = true
	if moved and not p["dead"]:
		if p["z"] + m.z < 0.0:
			m.z = -p["z"]
		p["x"] += m.x
		p["y"] += m.y
		p["z"] += m.z


static func _ease(v: float, target: float, step: float) -> float:
	var d := target - v
	return target if absf(d) <= step else v + signf(d) * step


## `sub_428A30`: on water a splash sized by the piece's corner 0→2 diagonal (`0x44CDD0` SmSplash under 24 px, else
## `0x44CE00` Splash); on land only when the op's flag is set, `0x44D180` SmConcrete Hit on road and bridge classes
## 0x49–0x53, else `0x44CF58` SmDirt Hit. Returns whether it landed (else the piece keeps going).
func _land(p: Dictionary, flag: int) -> bool:
	var at: Vector3 = p["base"] + Vector3(p["x"] * PX, 0, p["y"] * PX)
	var surface := "ground"
	if surface_at.is_valid():
		surface = surface_at.call(at)
	if surface != "water" and (flag & 1) == 0:
		return false
	var name_ := "shellLand"
	if surface == "water":
		# Three sizes by the piece's corner diagonal (`sub_428A30`): under 24 px, up to 40, and bigger (all Splash).
		var extent := float(p["extent"])
		var big := extent >= 24.0
		var huge := extent > 40.0
		name_ = "missileWater" if big else "shellWater"
		var w := Vector3(at.x, TerrainView.WATER_Y, at.z)
		_blob(w, 0.85 if huge else (0.6 if big else 0.35), Color(0.85, 0.95, 1.0, 0.85), 0.45 if huge else 0.4, 2.2, 1.9 if huge else (1.4 if big else 0.8))
		ripple(w + Vector3(0, 0.04, 0), 1.9 if huge else (1.4 if big else 0.8), 0.6)
	else:
		if surface == "concrete":
			name_ = "shellConcrete"
		_blob(at + Vector3(0, 0.1, 0), 0.3, Scenery.dust(Color(0.78, 0.7, 0.58, 0.7)), 0.5, 2.0, 0.3)
	var rec: Dictionary = destruction().get("effects", {}).get(name_, {})
	for s in rec.get("sounds", []):
		# A landing piece plays the quiet "Sm" records (SmDirt, SmConcrete at 0xccc, `SoundMix.RECORDS`), not a round's.
		sfx.emit({"DIRTHIT": "SMDIRT", "CONCRETE": "SMCONCRETE"}.get(str(s[1]), str(s[1])), at)
	return true


func _place(p: Dictionary) -> void:
	var mi: MeshInstance3D = p["node"]
	var base: Vector3 = p["base"]
	mi.position = base + Vector3(p["x"] * PX, p["z"] * PX, p["y"] * PX)
	mi.rotation = Vector3(p["pitch"], -p["yaw"], 0)
	if p["flat"]:
		mi.scale.y = maxf(mi.scale.y * 0.7, 0.01)
	if p["dissolve"] > 0.0:
		(p["mat"] as StandardMaterial3D).albedo_color.a = 1.0 - p["dissolve"]
