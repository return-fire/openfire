## North-up chase camera at the original's steep oblique angle, leading in the direction of travel. In its original
## style (`style_wanted`) it is the original's own follow camera instead (`OriginalCamera`): the same lift rise and
## flag look, but 45° at rest, pulling back and tilting to 70° at speed, never leading, at the original's lens.
class_name FollowCamera
extends Camera3D

@export var pitch_deg := 58.0
## Group of the match cameras (`TerrainView` sways only the trees near one).
const GROUP := "follow_cameras"
## The follow's distance and lens. `--zoom` and `--focus` scale `distance`; the original style scales by the same
## share of this.
const FOLLOW_DISTANCE := 52.0
const FOV := 36.0
@export var distance := FOLLOW_DISTANCE
@export var lead_seconds := 0.45
@export var follow_rate := 4.0

## The two cameras a match can use: Open Fire's own, and the original's (Configure → Screen, `--camera`).
const STYLE_OPEN_FIRE := "open_fire"
const STYLE_ORIGINAL := "original"
## Progress setting holding the player's pick. Only the look of their own screen, so nothing of it goes over the line.
const STYLE_SETTING := "camera"
## This run's style whatever the setting says (`--camera`); "" goes by the setting.
static var forced := ""
## The match's style for both players when it sets one (online: the host's pick, `Game.camera_style`), whatever this
## player's own is; "" goes by `style_wanted`.
var match_style := ""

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

## Two-player pane: -1 for one player's whole view, 0 the left pane, 1 the right. The original style frames each a
## little differently (`OriginalCamera.OFFSET_PANES`).
var pane := -1
## For the original style: squared px from this view to the nearest air threat (`OriginalCamera.follow_tick`). The
## game sets it every tick.
var air_threat_px2 := INF
var _orig := OriginalCamera.new()
var _original := false
## Where the flag look points, in the original's px.
var _look_px := Vector2.ZERO

## Flag reveal (`sub_419390`): 10 px above the flag, pitch 24 (33.75°, 11.25° below the 45° rest), distance −150
## against the resting 0 (focal 300 + distance, so half as far), for 120 ticks.
const FLAG_LOOK_HEIGHT := 10.0 / MapWorld.PX_PER_WORLD
const FLAG_LOOK_PITCH_DROP := 11.25
const FLAG_LOOK_DISTANCE_SCALE := 150.0 / 300.0
const FLAG_LOOK_SECONDS := 120.0 / 60.0
## The same look in the original's units, for the original style (`dword_449948`).
const FLAG_LOOK_DISTANCE := -150.0
const FLAG_LOOK_PITCH := 24.0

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
## A vehicle going off the map, down the lift, shot or drowned: the view turns to a fixed look at where it was
## (`sub_41A320`), 10 px above its height then, at pitch 62 (87°, all but straight down) and distance −120. It does not
## follow the lift down, a wreck rolling on or a helicopter falling. Logged live in DxWnd (2026-12-18 and 19): down the
## lift it is at pitch 52 and 89 px in when the view has faded out; from a kill it has 120 ticks (a helicopter 200).
const LEAVE_LOOK_HEIGHT := 10.0 / MapWorld.PX_PER_WORLD
const LEAVE_LOOK_PITCH := 62.0
const LEAVE_LOOK_DISTANCE := -120.0
## Then, as the skull screen starts, home to the player's bunker (`sub_40C5B0`): on the ground, pitch 24, distance 0.
const HOME_LOOK_PITCH := 24.0
const FOCAL_PX := OriginalCamera.FOCAL_PX
const REST_PITCH := OriginalCamera.PITCH_SLOW
## `unk_449950` +72 and +84: the original camera's distance and pitch rates (speed-up, brake, top speed; a tick).
const DISTANCE_RATE := OriginalCamera.DISTANCE_RATE
const PITCH_RATE := OriginalCamera.PITCH_RATE

## The rise framing under way, its distance and pitch (each [value, speed]), the ticks it has left on the vehicle
## once it is up, and the height it looks at.
var _rise := false
var _rise_distance := Vector2.ZERO
var _rise_pitch := Vector2.ZERO
var _rise_hold := 0.0
var _rise_y := 0.0
## Looking at where the vehicle was lost or went below (`LEAVE_LOOK_PITCH`), until the next vehicle: the point looked
## at, and the distance and pitch to ease to (Open Fire's style with the rise framing's `_rise_distance` and so on).
var _leave := false
var _leave_at := Vector3.ZERO
var _leave_distance := 0.0
var _leave_pitch := 0.0
## The view is on its way home from there (`look_home`). Open Fire's style pans it with `_orig`'s ground point, at the
## original's speed: its own follow would cross the map in a lurch.
var _home := false


## The style a match camera uses now: `forced`, else the player's pick (Open Fire's unless they chose the original).
static func style_wanted() -> String:
	var pick := forced if forced != "" else str(Progress.setting(STYLE_SETTING, STYLE_OPEN_FIRE))
	return STYLE_ORIGINAL if pick == STYLE_ORIGINAL else STYLE_OPEN_FIRE


## Kick the view; amounts around 0.3 (near miss) to 1.0 (own vehicle blown up). Decays in about half a second.
func shake(amount: float) -> void:
	_shake = clampf(maxf(_shake, amount), 0.0, 1.2)


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # eased every frame (`_process`)


func _ready() -> void:
	add_to_group(GROUP)
	fov = FOV
	far = 600.0
	_original = _wants_original()


func snap_to(p: Vector3) -> void:
	_focus = p
	_lead = Vector3.ZERO
	_rise = false
	var at := _px(p)
	_orig.x = Vector2(at.x, 0.0)
	_orig.y = Vector2(at.y, 0.0)
	_orig.aim = at
	_place()


## Look at `p` (ground position) for `seconds`, then hand back to the follow camera. It takes over from the rise
## framing.
func look_at_for(p: Vector3, seconds: float = FLAG_LOOK_SECONDS) -> void:
	_look_at = p + Vector3(0, FLAG_LOOK_HEIGHT, 0)
	_look_px = _px(p)
	_look_left = seconds
	_rise = false


func is_looking() -> bool:
	return _look_left > 0.0


## Whether the camera is framing a vehicle coming up out of the bunker (and easing back out from it).
func is_rising() -> bool:
	return _rise


## Whether this camera is the original's (`style_wanted`), as of its last frame.
func is_original() -> bool:
	return _original


## Whether the camera is on the spot where its vehicle was lost or went below (and since, until the next vehicle).
func is_leaving() -> bool:
	return _leave


## The original camera's state, for tests.
func original_camera() -> OriginalCamera:
	return _orig


## The middle of the view on the ground, in the original's px (+y south): what the original measures drones from.
func view_origin_px() -> Vector2:
	return _orig.view_origin(_offset()) if _original else _px(_focus)


## Where this view hears from, in px with z up (`Audio.set_ears`): the original keeps a view's ear at its point, raised
## by the camera's distance (`sub_40B110`, view +24…+32), so its view pulled back at speed hears its own vehicle less.
## Open Fire's own camera doesn't pull back, so it hears from the ground.
func ear_px() -> Vector3:
	var p := view_origin_px()
	return Vector3(p.x, p.y, _orig.distance.x if _original else 0.0)


func _begin_rise(v: Vehicle) -> void:
	_rise = true
	_leave = false
	_rise_distance = Vector2(RISE_SNAP_DISTANCE, 0.0)
	_rise_pitch = Vector2(RISE_SNAP_PITCH, 0.0)
	_rise_hold = RISE_HOLD_TICKS.get(v.kind, 60.0)
	_rise_y = 0.0
	_focus = MapWorld.to_3d(v.x, v.z)
	_lead = Vector3.ZERO
	zoom = 1.0
	# The original style jumps there too, keeping its speeds (`sub_40A260`).
	_orig.jump(_px(_focus), -Vehicle.RISE_DEPTH * MapWorld.PX_PER_WORLD, RISE_SNAP_DISTANCE, RISE_SNAP_PITCH)
	_place()


## Start or end the look at where a vehicle was lost. It takes over from the flag look and from a rise not yet eased
## out (the original keeps one look-at a player, the latest), and stays until the next vehicle; behind the motor
## pool, with no vehicle, the camera stands still.
func _update_leave() -> void:
	if target == null or not is_instance_valid(target):
		return
	var gone := target.lowering > 0.0 or target.is_destroyed()
	if gone and not _leave:
		_leave_at = MapWorld.to_3d(target.x, target.z, (0.0 if target.lowering > 0.0 else target.position.y) + LEAVE_LOOK_HEIGHT)
		_leave_distance = LEAVE_LOOK_DISTANCE
		_leave_pitch = LEAVE_LOOK_PITCH
		_look_left = 0.0
		if not _rise:
			# From the framing on screen: at rest, or as far into the flag look as it is (as `_place` has it).
			var b := smoothstep(0.0, 1.0, _look_blend)
			_rise_distance = Vector2(FOCAL_PX * (FLAG_LOOK_DISTANCE_SCALE - 1.0) * b, 0.0)
			_rise_pitch = Vector2(REST_PITCH - FLAG_LOOK_PITCH_DROP * b * 256.0 / 360.0, 0.0)
			_rise_y = 0.0
		_rise = false
		_home = false
	_leave = gone


## As the skull screen starts, the view turns home from the loss to the player's own bunker at `pad` (`sub_40C5B0`).
func look_home(pad: Vector2) -> void:
	_update_leave()
	if not _leave:
		return
	_look_left = 0.0
	_leave_at = MapWorld.to_3d(pad.x, pad.y)
	_leave_distance = 0.0
	_leave_pitch = HOME_LOOK_PITCH
	if not _original:
		_pan_from_focus()
	_home = true


func _process(dt: float) -> void:
	_update_leave()
	_look_left = maxf(_look_left - dt, 0.0)
	_look_blend = move_toward(_look_blend, 1.0 if _look_left > 0.0 else 0.0, dt * 1.6)
	_use_style(_wants_original())
	if _original:
		_frame_original(dt)
	elif _look_left > 0.0 and not hold:
		_focus = _focus.lerp(_look_at, 1.0 - exp(-follow_rate * dt))
	elif _leave and not hold and target and is_instance_valid(target):
		_step_leave(dt)
		_lead = _lead.lerp(Vector3.ZERO, 1.0 - exp(-2.0 * dt))
		if _home:
			_orig.pan(_px(_leave_at), dt * 60.0)
			_focus = Vector3(_orig.x.x / MapWorld.PX_PER_WORLD, _rise_y, _orig.y.x / MapWorld.PX_PER_WORLD)
		else:
			_focus = _focus.lerp(Vector3(_leave_at.x, _rise_y, _leave_at.z) + _lead, 1.0 - exp(-follow_rate * dt))
		zoom = lerpf(zoom, 1.0, 1.0 - exp(-1.5 * dt))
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


## The original style's follow (`sub_40A580`) runs once a tick, as its speed latch counts ticks. Not while a look-at
## has the camera (the flag look, the lift rise, a lost vehicle): in the original only the first of its controllers runs.
func _physics_process(_dt: float) -> void:
	_update_leave()
	if not _original or hold or _look_left > 0.0 or _rise or _leave or target == null or not is_instance_valid(target):
		return
	_orig.follow_tick(target.kind, target.drive_speed / Vehicle.PX_PER_TICK, air_threat_px2)


func _wants_original() -> bool:
	return (match_style if match_style != "" else style_wanted()) == STYLE_ORIGINAL


## Switch between the styles mid-match (from the settings over a match), picking up where the view is.
func _use_style(original: bool) -> void:
	if original == _original:
		return
	_original = original
	if original:
		var at := _px(_focus)
		_orig.x = Vector2(at.x, 0.0)
		_orig.y = Vector2(at.y, 0.0)
		var kind: String = target.kind if target and is_instance_valid(target) else "tank"
		_orig.distance = Vector2(OriginalCamera.SLOW_DISTANCE.get(kind, 0.0), 0.0)
		_orig.pitch = Vector2(OriginalCamera.PITCH_SLOW, 0.0)
		_orig.look_at(at, 0.0, _orig.distance.x, OriginalCamera.PITCH_SLOW)
	else:
		var o := _orig.view_origin(_offset()) / MapWorld.PX_PER_WORLD
		_focus = Vector3(o.x, 0.0, o.y)
		_lead = Vector3.ZERO
		_pan_from_focus()
		fov = FOV


## Stand `_orig`'s ground point where this style's view is, for a pan from there.
func _pan_from_focus() -> void:
	var at := _px(_focus)
	_orig.x = Vector2(at.x, 0.0)
	_orig.y = Vector2(at.y, 0.0)


## A frame of the original style: the flag look, the lift rise, a lost vehicle or the follow, all through the
## original's camera, stepped by this frame's share of a tick so it glides between physics ticks. Nothing to follow (in the motor pool),
## it stands still, as the original's field camera doesn't tick there.
func _frame_original(dt: float) -> void:
	if hold:
		return
	var ticks := dt * 60.0
	if _look_left > 0.0:
		_orig.look_at(_look_px, FLAG_LOOK_HEIGHT * MapWorld.PX_PER_WORLD, FLAG_LOOK_DISTANCE, FLAG_LOOK_PITCH)
	elif _leave and target and is_instance_valid(target):
		_orig.look_at(_px(_leave_at), _leave_at.y * MapWorld.PX_PER_WORLD, _leave_distance, _leave_pitch)
	elif target and is_instance_valid(target):
		var drawn := target.get_global_transform_interpolated().origin
		var at := _px(drawn)
		var h := drawn.y * MapWorld.PX_PER_WORLD  # up the lift from below, or the helicopter's height
		if _rise:
			if target.rising <= 0.0:
				_rise_hold -= ticks
			if _rise_hold > 0.0:
				var d: float = RISE_LOOK_DISTANCE.get(target.kind, -170.0)
				_orig.look_at(at, RISE_LOOK_HEIGHT * MapWorld.PX_PER_WORLD + h, d, RISE_LOOK_PITCH)
			else:
				_rise = false
		if not _rise:
			_orig.aim = at
			_orig.height = h
	else:
		return
	_orig.step(ticks)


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


## One frame of the look at where a vehicle was lost, or home from it, at the original's own rates.
func _step_leave(dt: float) -> void:
	_rise_distance = _step_axis(_rise_distance, _leave_distance, DISTANCE_RATE, dt * 60.0)
	_rise_pitch = _step_axis(_rise_pitch, _leave_pitch, PITCH_RATE, dt * 60.0)
	_rise_y = lerpf(_rise_y, _leave_at.y, 1.0 - exp(-4.0 * dt))


## `sub_40B590`: one axis of the original camera ([value, speed]) toward `goal`, `ticks` on.
static func _step_axis(axis: Vector2, goal: float, rate: Vector3, ticks: float) -> Vector2:
	return OriginalCamera.step_axis(axis, goal, rate, ticks)


## The original camera's pitch (256ths of a turn) as this camera's, in degrees: its resting 32 is `pitch_deg`; above
## it the view tilts on to straight down at 64, below it drops by the original's own degrees (as the flag look does).
func _pitch_for(units: float) -> float:
	if units >= REST_PITCH:
		return lerpf(pitch_deg, 90.0, (units - REST_PITCH) / (RISE_SNAP_PITCH - REST_PITCH))
	return pitch_deg - (REST_PITCH - units) * 360.0 / 256.0


func _place() -> void:
	var jolt := Vector3(sin(_shake_time * 53.0), 0, cos(_shake_time * 47.0)) * _shake * _shake * 0.9
	var roll := sin(_shake_time * 61.0) * _shake * _shake * 0.02
	if _original:
		_place_original(jolt, roll)
		return
	var b := smoothstep(0.0, 1.0, _look_blend)
	var p := deg_to_rad(pitch_deg - FLAG_LOOK_PITCH_DROP * b)
	var d := distance * zoom * lerpf(1.0, FLAG_LOOK_DISTANCE_SCALE, b)
	if _rise or _leave:
		p = deg_to_rad(_pitch_for(_rise_pitch.x))
		d = distance * zoom * (FOCAL_PX + _rise_distance.x) / FOCAL_PX
	position = _focus + Vector3(0, sin(p) * d, cos(p) * d) + jolt
	rotation = Vector3(-p, 0, roll)


## The original's projection (`sub_40AC20`, focal `dword_44A100`) as a Godot camera: its own pitch, the eye 300 px
## plus the distance back from the view's middle (12 px north of the camera point), and a lens that shows the
## original's rows of field top to bottom.
func _place_original(jolt: Vector3, roll: float) -> void:
	var p := _orig.pitch_rad()
	var o := _orig.view_origin(_offset()) / MapWorld.PX_PER_WORLD
	var eye := (OriginalCamera.FOCAL_PX + _orig.distance.x) / MapWorld.PX_PER_WORLD * distance / FOLLOW_DISTANCE
	position = Vector3(o.x, 0.0, o.y) + Vector3(0, sin(p) * eye, cos(p) * eye) + jolt
	rotation = Vector3(-p, 0, roll)
	var rows := OriginalCamera.FIELD_ROWS if pane < 0 else OriginalCamera.PANE_ROWS
	fov = rad_to_deg(2.0 * atan(rows * 0.5 / OriginalCamera.FOCAL_PX))


func _offset() -> Vector2:
	return OriginalCamera.OFFSET_SOLO if pane < 0 else OriginalCamera.OFFSET_PANES[clampi(pane, 0, 1)]


## A Godot position on the ground as the original's px (+y south).
static func _px(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) * MapWorld.PX_PER_WORLD
