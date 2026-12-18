## North-up chase camera at the original's steep oblique angle, leading in the direction of travel.
class_name FollowCamera
extends Camera3D

@export var pitch_deg := 58.0
## Group of the match cameras (`TerrainView` sways only the trees near one).
const GROUP := "follow_cameras"
@export var distance := 52.0
@export var lead_seconds := 0.45
@export var follow_rate := 4.0

## The vehicle followed. A new one coming up out of the bunker starts the rise framing (`_begin_rise`).
var target: Vehicle:
	set(v):
		if v != target and v != null and v.rising > 0.0:
			_begin_rise(v)
		target = v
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

## Coming up out of the bunker: as the motor pool hands over, the view is straight down over the pad from far off
## (`sub_437D80` → `sub_40A260`: distance 250, pitch 64), then closes in low on the lift as it rises, 10 px above
## its deck at pitch 24 (`sub_437DD0`, distance `dword_44DD10` per kind); it stays on the vehicle a while once it is
## up (`sub_419C30`, `byte_44DD38` ticks), then eases back out to the follow. All in the original camera's units
## (distance past its 300 px focal length; pitch in 256ths of a turn, 32 its resting 45°), eased by its own rule
## (`_step_axis`) and turned into this camera's in `_place`.
const RISE_SNAP_DISTANCE := 250.0
const RISE_SNAP_PITCH := 64.0
const RISE_LOOK_PITCH := 24.0
const RISE_LOOK_HEIGHT := 10.0 / MapWorld.PX_PER_WORLD
const RISE_LOOK_DISTANCE := {"tank": -170.0, "jeep": -170.0, "asv": -170.0, "helicopter": -100.0}
const RISE_HOLD_TICKS := {"tank": 60.0, "jeep": 90.0, "asv": 60.0, "helicopter": 180.0}
const FOCAL_PX := 300.0
const REST_PITCH := 32.0
## `unk_449950` +72 and +84: the original camera's distance and pitch rates (speed-up, brake, top speed; a tick).
const DISTANCE_RATE := Vector3(0x1999 / 65536.0, 0xccc / 65536.0, 3.0)
const PITCH_RATE := Vector3(0xa3d / 65536.0, 0x28f / 65536.0, 1.0)

## The rise framing under way, its distance and pitch (each [value, speed]), the ticks it has left on the vehicle
## once it is up, and the height it looks at.
var _rise := false
var _rise_distance := Vector2.ZERO
var _rise_pitch := Vector2.ZERO
var _rise_hold := 0.0
var _rise_y := 0.0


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
	_rise = false
	_place()


## Look at `p` (ground position) for `seconds`, then hand back to the follow camera. It takes over from the rise
## framing.
func look_at_for(p: Vector3, seconds: float = FLAG_LOOK_SECONDS) -> void:
	_look_at = p + Vector3(0, FLAG_LOOK_HEIGHT, 0)
	_look_left = seconds
	_rise = false


func is_looking() -> bool:
	return _look_left > 0.0


## Whether the camera is framing a vehicle coming up out of the bunker (and easing back out from it).
func is_rising() -> bool:
	return _rise


func _begin_rise(v: Vehicle) -> void:
	_rise = true
	_rise_distance = Vector2(RISE_SNAP_DISTANCE, 0.0)
	_rise_pitch = Vector2(RISE_SNAP_PITCH, 0.0)
	_rise_hold = RISE_HOLD_TICKS.get(v.kind, 60.0)
	_rise_y = 0.0
	_focus = MapWorld.to_3d(v.x, v.z)
	_lead = Vector3.ZERO
	zoom = 1.0
	_place()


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
		if _rise:
			_step_rise(dt, drawn.y)
		var p := Vector3(drawn.x, _rise_y if _rise else 0.0, drawn.z) + _lead
		_focus = _focus.lerp(p, 1.0 - exp(-follow_rate * dt))
		var want_zoom := 1.18 if target.kind == "helicopter" and target.altitude > 1.0 else 1.0
		zoom = lerpf(zoom, want_zoom, 1.0 - exp(-1.5 * dt))
	_shake_time += dt
	_shake = move_toward(_shake, 0.0, dt * 2.2)
	_place()


## One frame of the rise framing: in on the lift (whose deck is at `deck_y`) while it rises and for the hold after,
## then back out to the resting distance and pitch, where it ends.
func _step_rise(dt: float, deck_y: float) -> void:
	var ticks := dt * 60.0
	if target.rising <= 0.0:
		_rise_hold -= ticks
	var near := _rise_hold > 0.0
	var want_distance: float = RISE_LOOK_DISTANCE.get(target.kind, -170.0) if near else 0.0
	var want_pitch := RISE_LOOK_PITCH if near else REST_PITCH
	_rise_distance = _step_axis(_rise_distance, want_distance, DISTANCE_RATE, ticks)
	_rise_pitch = _step_axis(_rise_pitch, want_pitch, PITCH_RATE, ticks)
	_rise_y = lerpf(_rise_y, minf(deck_y, 0.0) + RISE_LOOK_HEIGHT if near else 0.0, 1.0 - exp(-4.0 * dt))
	if not near and floorf(_rise_distance.x) == floorf(want_distance) and floorf(_rise_pitch.x) == floorf(want_pitch):
		_rise = false


## `sub_40B590`: one axis of the original camera ([value, speed]) toward `goal`, `ticks` on: it speeds up by
## `rate.x` a tick to at most `rate.z`, braking by `rate.y` in time to stop there; it stops once the whole numbers
## match.
static func _step_axis(axis: Vector2, goal: float, rate: Vector3, ticks: float) -> Vector2:
	if floorf(axis.x) == floorf(goal):
		return Vector2(axis.x, 0.0)
	var gap := absf(goal - axis.x)
	var top := rate.z
	var accel := rate.x
	var brake := sqrt(gap * rate.y)
	if top > brake:
		top = brake
		accel = rate.y
	var want := top if goal > axis.x else -top
	var speed := move_toward(axis.y, want, ticks * accel)
	var next := axis.x + ticks * speed
	if (goal > axis.x and next > goal) or (goal < axis.x and next < goal):
		next = goal
	return Vector2(next, speed)


## The original camera's pitch (256ths of a turn) as this camera's, in degrees: its resting 32 is `pitch_deg`; above
## it the view tilts on to straight down at 64, below it drops by the original's own degrees (as the flag look does).
func _pitch_for(units: float) -> float:
	if units >= REST_PITCH:
		return lerpf(pitch_deg, 90.0, (units - REST_PITCH) / (RISE_SNAP_PITCH - REST_PITCH))
	return pitch_deg - (REST_PITCH - units) * 360.0 / 256.0


func _place() -> void:
	var b := smoothstep(0.0, 1.0, _look_blend)
	var p := deg_to_rad(pitch_deg - FLAG_LOOK_PITCH_DROP * b)
	var d := distance * zoom * lerpf(1.0, FLAG_LOOK_DISTANCE_SCALE, b)
	if _rise:
		p = deg_to_rad(_pitch_for(_rise_pitch.x))
		d = distance * zoom * (FOCAL_PX + _rise_distance.x) / FOCAL_PX
	var jolt := Vector3(sin(_shake_time * 53.0), 0, cos(_shake_time * 47.0)) * _shake * _shake * 0.9
	position = _focus + Vector3(0, sin(p) * d, cos(p) * d) + jolt
	rotation = Vector3(-p, 0, sin(_shake_time * 61.0) * _shake * _shake * 0.02)
