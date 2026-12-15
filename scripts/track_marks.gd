## Tyre and track marks pressed into the sand behind ground vehicles, fading out over a few seconds.
## One MultiMesh ring buffer, so marks are cheap however long the match runs.
class_name TrackMarks
extends MultiMeshInstance3D

const CAPACITY := 1600
const LIFE := 9.0

var _ages := PackedFloat32Array()
var _next := 0
## Marks still fading: the last `_live` stamped, ending just before `_next` (they age together and the ring overwrites
## the oldest first, so the live ones are always the newest run), so a frame touches only those, not all 1,600.
var _live := 0
## What a mark is pressed in: dark in sand, a shadow in snow (`Scenery`).
var _ink := Scenery.color("track")


func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE
	plane.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = plane
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = CAPACITY
	_ages.resize(CAPACITY)
	_ages.fill(LIFE)
	for i in CAPACITY:
		multimesh.set_instance_color(i, Color(0, 0, 0, 0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## One pair of marks (left and right wheel or track) at world (x, z) for heading `yaw`.
func stamp(x: float, z: float, yaw: float, half_track: float, width: float, length: float) -> void:
	var b := Basis(Vector3.UP, -yaw).scaled(Vector3(width, 1, length))
	var right := Vector3(cos(yaw), 0, sin(yaw))  # game (cos h, -sin h) in Godot space
	for s in [-1.0, 1.0]:
		var p: Vector3 = MapWorld.to_3d(x, z, 0.035) + right * s * half_track
		multimesh.set_instance_transform(_next, Transform3D(b, p))
		_ages[_next] = 0.0
		_next = (_next + 1) % CAPACITY
		_live = mini(_live + 1, CAPACITY)


## The colour a mark is drawn in now: the scenery's ink in the hour's shade (`Daylight`). A mark is drawn without
## light, so at night its own colour would shine.
func ink() -> Color:
	var shade := Daylight.shade
	return Color(_ink.r * shade.r, _ink.g * shade.g, _ink.b * shade.b)


func _process(dt: float) -> void:
	var now := ink()
	var start := (_next - _live + CAPACITY) % CAPACITY
	var gone := 0
	for k in _live:
		var i := (start + k) % CAPACITY
		_ages[i] += dt
		var a := clampf(1.0 - _ages[i] / LIFE, 0.0, 1.0) * 0.32
		multimesh.set_instance_color(i, Color(now.r, now.g, now.b, a))
		if _ages[i] >= LIFE:
			gone += 1  # faded out (now clear): the oldest, at the start of the run
	_live -= gone
