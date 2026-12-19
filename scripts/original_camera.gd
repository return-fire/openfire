## The original's field camera, ported from RFire.bin: the follow (`sub_40A580`), the look-at (`sub_40A460`), the jump
## (`sub_40A260`) and the camera's own tick (`sub_40B110`, each axis eased by `sub_40B590`). It came by way of the web
## remake's `originalCamera.ts`, whose numbers were logged live in DxWnd on The Cakewalk (2026-11-11); the air-threat
## pitch and the slow-distance floor in `follow_tick` are read from the code only (that level has no drones).
##
## Everything here is in the original's units: world pixels (32 a tile, 8 a world unit, +y south), pitch in 256ths of
## a turn (32 is 45°, 64 straight down), distance in pixels past the 300 px focal length, time in 60 Hz ticks.
## `FollowCamera` turns it into a Godot camera in its original style.
class_name OriginalCamera
extends RefCounted

## `dword_44A100`: the projection's focal length, in pixels.
const FOCAL_PX := 300.0
## Rows the field shows (`sub_4101E0`): one player's band is 320 × 152, a two-player pane 156 × 149.
const FIELD_ROWS := 152.0
const PANE_ROWS := 149.0
## `sub_40AC20`: the view centres this far north of the camera point (and in a two-player pane this far west, then
## east), so the vehicle sits below the middle, and toward the screen's middle in two-player.
const OFFSET_SOLO := Vector2(0, 12)
const OFFSET_PANES := [Vector2(8, 12), Vector2(-8, 12)]

## Rate records, each [speed-up, brake, top speed] a tick: the template's ground point, distance and pitch
## (`unk_449950` +60, +72, +84), and the vehicle defs' own distance record (+176) for easing back in.
const POSITION_RATE := Vector3(0x1999 / 65536.0, 0xccc / 65536.0, 4.0)
const DISTANCE_RATE := Vector3(0x1999 / 65536.0, 0xccc / 65536.0, 3.0)
const PITCH_RATE := Vector3(0xa3d / 65536.0, 0x28f / 65536.0, 1.0)
const DISTANCE_IN_RATE := Vector3(0x147a / 65536.0, 0xa3d / 65536.0, 1.0)

## The follow's words in the vehicle defs (`0x44DD28`): the distance at rest (word 76) and at speed (word 179), and
## the pitch at rest and at speed (words 182 and 181, the same for every kind). The look-ahead (word 75) is 0 for
## every kind, so the original never leads the vehicle.
const SLOW_DISTANCE := {"tank": 0.0, "jeep": 0.0, "asv": 0.0, "helicopter": 60.0}
const FAR_DISTANCE := {"tank": 100.0, "jeep": 250.0, "asv": 100.0, "helicopter": 200.0}
const PITCH_SLOW := 32.0
const PITCH_FAST := 50.0
## A speed word (px a tick) above this picks the far words, once it has held for `STEADY_TICKS`.
const FAST_SPEED := 13107.0 / 65536.0
const STEADY_TICKS := 30.0
## Squared pixels (`sub_4270E0`): an enemy drone this near the view, or the other side's helicopter this near the
## vehicle (512 px, 16 tiles), tips the follow to the fast pitch whatever the speed.
const AIR_THREAT_PX2 := 512.0 * 512.0

## Each axis is [value, speed a tick].
var x := Vector2.ZERO
var y := Vector2.ZERO
var distance := Vector2.ZERO
var pitch := Vector2(PITCH_SLOW, 0.0)
## What the camera is heading for (camera words 75–77, 81 and the look-at height 74). Kept from tick to tick as in
## the original, so a look-at's distance and pitch carry over into the follow after it.
var aim := Vector2.ZERO
var height := 0.0
var aim_distance := 0.0
var aim_pitch := PITCH_SLOW
var distance_rate := DISTANCE_RATE
## The follow's speed latch (camera words 36 and 37): the speed word last tick, and how many ticks it has held.
var speed_seen := 0.0
var steady := 0.0


## `sub_40A260`: jump straight to a framing (the bunker deploy). The speeds are kept, as in the original.
func jump(point: Vector2, h: float, d: float, p: float) -> void:
	x.x = point.x
	y.x = point.y
	distance.x = d
	pitch.x = p
	look_at(point, h, d, p)


## `sub_40A460`: head for `point`, `h` px up, at distance `d` and pitch `p`, at the template's rates.
func look_at(point: Vector2, h: float, d: float, p: float) -> void:
	aim = point
	height = h
	aim_distance = d
	aim_pitch = p
	distance_rate = DISTANCE_RATE


## `sub_40A580`, a tick of the follow: head for the vehicle (the caller sets `aim` and `height` from it), and pick the
## distance and pitch for a vehicle of `kind` whose speed word is `speed` (px a tick, negative in reverse).
## `threat_px2` is the nearer of the nearest enemy drone to the view and the other side's helicopter to the vehicle.
func follow_tick(kind: String, speed: float, threat_px2: float) -> void:
	var d := aim_distance
	var p := aim_pitch
	if speed == speed_seen:
		steady += 1.0
		if steady >= STEADY_TICKS:
			var fast := speed > FAST_SPEED
			d = FAR_DISTANCE[kind] if fast else SLOW_DISTANCE[kind]
			p = PITCH_FAST if fast else PITCH_SLOW
	else:
		steady = 0.0
	speed_seen = speed
	# Nearer in than the vehicle's resting distance (after the deploy look), it heads back out to that distance on
	# the vehicle's own slower record, whatever the latch says.
	var rest: float = SLOW_DISTANCE[kind]
	distance_rate = DISTANCE_RATE
	if distance.x < rest:
		distance_rate = DISTANCE_IN_RATE
		d = rest
	aim_distance = d
	aim_pitch = PITCH_FAST if threat_px2 < AIR_THREAT_PX2 else p


## `sub_40B110`: `ticks` (60 a second) of the pitch, then the ground point, then the distance, toward the aim.
func step(ticks: float) -> void:
	pitch = step_axis(pitch, aim_pitch, PITCH_RATE, ticks)
	# The ground point heads north of the aim by the look-at height's share of the current pitch.
	pan(Vector2(aim.x, aim.y - cos(pitch_rad()) * height), ticks)
	distance = step_axis(distance, aim_distance, distance_rate, ticks)


## The ground point's part of `step`: `ticks` toward `to`, at most 4 px each.
func pan(to: Vector2, ticks: float) -> void:
	var gap_x := floorf(x.x - to.x)
	var gap_y := floorf(y.x - to.y)
	var reach := floorf(sqrt(gap_x * gap_x + gap_y * gap_y))
	if reach > 0.0:
		x = _step_ground(x, to.x, gap_x, gap_x / reach, ticks)
		y = _step_ground(y, to.y, gap_y, gap_y / reach, ticks)


func pitch_rad() -> float:
	return pitch.x * TAU / 256.0


## The view's centre on the ground (camera words 6 and 7), in px, for a layout's origin offset.
func view_origin(offset: Vector2) -> Vector2:
	return Vector2(x.x, y.x) - offset


## `sub_40B590`: one axis ([value, speed]) toward `goal`, `ticks` on: it speeds up by `rate.x` a tick to at most
## `rate.z`, braking by `rate.y` in time to stop there; it stops once the whole numbers match.
static func step_axis(axis: Vector2, goal: float, rate: Vector3, ticks: float) -> Vector2:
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


## One ground axis of `sub_40B110`: `gap` is the whole pixels from the goal and `dir` its share of the way, both
## pointing away from the goal. It brakes on this axis's own gap, so a moving vehicle stays ahead of the view.
static func _step_ground(axis: Vector2, goal: float, gap: float, dir: float, ticks: float) -> Vector2:
	var brake := sqrt(POSITION_RATE.y * absf(gap))
	var want := -dir * POSITION_RATE.z
	var accel := POSITION_RATE.x
	if want >= 0.0:
		if brake < want:
			want = brake
			accel = POSITION_RATE.y
	elif -brake > want:
		want = -brake
		accel = POSITION_RATE.y
	var speed := move_toward(axis.y, want, accel * ticks)
	var next := axis.x + ticks * speed
	next = minf(next, goal) if gap <= 0.0 else maxf(next, goal)
	return Vector2(next, speed)
