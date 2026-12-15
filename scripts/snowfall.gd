## Snow falling in front of one camera (`Scenery`'s "snowfall"): flakes drift down through a box above the ground the
## camera looks at, and the box follows the camera, so it snows wherever the player is without snowing on the whole
## map. Purely for the eye; each view has its own, which only its camera draws (`over`).
class_name Snowfall
extends CPUParticles3D

## The camera whose patch of ground it snows on.
var camera: Camera3D
## How high above the ground the flakes start, and how wide the box is (x, z).
const HEIGHT := 13.0
const REACH := Vector2(44.0, 34.0)
## The render layer of the first view's snow; each further view's is the next one up.
const FIRST_LAYER := 11
var _flake: StandardMaterial3D
var _shade := Color.WHITE


## The snow in front of `cam`, the camera of view number `index` of `count`. Only that camera draws it: where two
## players in split screen stand close, each would otherwise see both falls, twice as thick, and the edge of the
## other's box.
static func over(cam: Camera3D, index: int = 0, count: int = 1) -> Snowfall:
	var snow := Snowfall.new()
	snow.camera = cam
	snow.layers = 1 << (FIRST_LAYER - 1 + index)
	for other in count:
		if other != index:
			cam.cull_mask &= ~(1 << (FIRST_LAYER - 1 + other))
	return snow


func _init() -> void:
	amount = 620
	lifetime = 5.2
	preprocess = 5.2  # already falling when the match fades in
	local_coords = false
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(REACH.x * 0.5, 0.5, REACH.y * 0.5)
	direction = Vector3(0.25, -1.0, 0.1)
	spread = 6.0
	gravity = Vector3.ZERO
	initial_velocity_min = 2.2
	initial_velocity_max = 3.1
	scale_amount_min = 0.7
	scale_amount_max = 1.4
	var flake := QuadMesh.new()
	flake.size = Vector2(0.11, 0.11)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake.material = mat
	_flake = mat
	mesh = flake
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # moved every frame with the camera


func _process(_dt: float) -> void:
	# A flake is drawn without light: at night it takes the hour's shade (`Daylight`), or it would shine.
	if _shade != Daylight.shade:
		_shade = Daylight.shade
		_flake.albedo_color = Color(_shade.r, _shade.g, _shade.b, 0.9)
	if camera == null or not is_instance_valid(camera):
		return
	# Over the point of ground the camera looks at.
	var from := camera.global_position
	var along := -camera.global_basis.z
	var reach := from.y / maxf(-along.y, 0.05)
	var ground := from + along * reach
	global_position = Vector3(ground.x, HEIGHT, ground.z)
