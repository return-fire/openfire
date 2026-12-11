## Tyre and track marks pressed into the sand behind ground vehicles, fading out over a few seconds.
## One MultiMesh ring buffer, so marks are cheap however long the match runs.
class_name TrackMarks
extends MultiMeshInstance3D

const CAPACITY := 1600
const LIFE := 9.0

var _ages := PackedFloat32Array()
var _next := 0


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


func _process(dt: float) -> void:
	for i in CAPACITY:
		if _ages[i] >= LIFE:
			continue
		_ages[i] += dt
		var a := clampf(1.0 - _ages[i] / LIFE, 0.0, 1.0) * 0.32
		multimesh.set_instance_color(i, Color(0.33, 0.24, 0.15, a))
