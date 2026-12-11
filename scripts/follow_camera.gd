## North-up chase camera at the original's steep oblique angle, leading in the direction of travel.
class_name FollowCamera
extends Camera3D

@export var pitch_deg := 58.0
## Group of the match cameras (`TerrainView` sways only the trees near one).
const GROUP := "follow_cameras"
@export var distance := 52.0
@export var lead_seconds := 0.45
@export var follow_rate := 4.0

var target: Vehicle
var _focus := Vector3.ZERO
var _lead := Vector3.ZERO
var zoom := 1.0
## Stay where `snap_to` put the camera (scenery checks).
var hold := false
var _shake := 0.0
var _shake_time := 0.0
## Look-at override (original `sub_40A340`, e.g. the flag reveal): point, seconds left, and how far it is eased in.
var _look_at := Vector3.ZERO
var _look_left := 0.0
var _look_blend := 0.0

## Flag reveal (`sub_419390`): 10 px above the flag, pitch 24 (33.75°, 11.25° below the 45° rest), distance −150
## against the resting 0 (focal 300 + distance, so half as far), for 120 ticks.
const FLAG_LOOK_HEIGHT := 10.0 / MapWorld.PX_PER_WORLD
const FLAG_LOOK_PITCH_DROP := 11.25
const FLAG_LOOK_DISTANCE_SCALE := 150.0 / 300.0
const FLAG_LOOK_SECONDS := 120.0 / 60.0


## Kick the view; amounts around 0.3 (near miss) to 1.0 (own vehicle blown up). Decays in about half a second.
func shake(amount: float) -> void:
	_shake = clampf(maxf(_shake, amount), 0.0, 1.2)


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # eased every frame (`_process`)


func _ready() -> void:
	add_to_group(GROUP)
	fov = 36.0
	far = 600.0


func snap_to(p: Vector3) -> void:
	_focus = p
	_lead = Vector3.ZERO
	_place()


## Look at `p` (ground position) for `seconds`, then hand back to the follow camera.
func look_at_for(p: Vector3, seconds: float = FLAG_LOOK_SECONDS) -> void:
	_look_at = p + Vector3(0, FLAG_LOOK_HEIGHT, 0)
	_look_left = seconds


func is_looking() -> bool:
	return _look_left > 0.0


func _process(dt: float) -> void:
	_look_left = maxf(_look_left - dt, 0.0)
	_look_blend = move_toward(_look_blend, 1.0 if _look_left > 0.0 else 0.0, dt * 1.6)
	if _look_left > 0.0 and not hold:
		_focus = _focus.lerp(_look_at, 1.0 - exp(-follow_rate * dt))
	elif target and is_instance_valid(target) and not hold:
		var want_lead := Vector3(target.vel.x, 0, -target.vel.y) * lead_seconds
		_lead = _lead.lerp(want_lead, 1.0 - exp(-2.0 * dt))
		# Where the vehicle is drawn: between physics ticks with physics interpolation, so the camera glides with it.
		var drawn := target.get_global_transform_interpolated().origin
		var p := Vector3(drawn.x, 0.0, drawn.z) + _lead
		_focus = _focus.lerp(p, 1.0 - exp(-follow_rate * dt))
		var want_zoom := 1.18 if target.kind == "helicopter" and target.altitude > 1.0 else 1.0
		zoom = lerpf(zoom, want_zoom, 1.0 - exp(-1.5 * dt))
	_shake_time += dt
	_shake = move_toward(_shake, 0.0, dt * 2.2)
	_place()


func _place() -> void:
	var b := smoothstep(0.0, 1.0, _look_blend)
	var p := deg_to_rad(pitch_deg - FLAG_LOOK_PITCH_DROP * b)
	var d := distance * zoom * lerpf(1.0, FLAG_LOOK_DISTANCE_SCALE, b)
	var jolt := Vector3(sin(_shake_time * 53.0), 0, cos(_shake_time * 47.0)) * _shake * _shake * 0.9
	position = _focus + Vector3(0, sin(p) * d, cos(p) * d) + jolt
	rotation = Vector3(-p, 0, sin(_shake_time * 61.0) * _shake * _shake * 0.02)
