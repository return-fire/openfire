## A player vehicle: game logic ported from `src/game/vehicles/Vehicle.ts` plus its low-poly model.
## Logic runs in remake world units (x east, z north, heading 0 = north, forward = (sin h, cos h)).
class_name Vehicle
extends Node3D

signal fired(spec: Dictionary)
signal destroyed(vehicle: Vehicle)
## A sound of its own, played where it is (`sound_at`).
signal sfx(name: String, at: Vector3)
## Damage actually taken (after armour), for camera shake and hit feedback.
signal hit(amount: float)
## A shot-down helicopter's wreck hit the ground.
signal crashed(vehicle: Vehicle)

const PX_PER_TICK := 60.0 / 8.0
const ANGLE_PER_TICK := (TAU / 0x400000) * 60.0
## Vehicle defs words 91–94: max reverse, accel and coast (wu/s, wu/s²) and turn (rad/s).
const DRIVE_DEFS := {
	"tank": {"reverse": 0.4 * PX_PER_TICK, "accel": 0.05 * PX_PER_TICK * 60, "coast": 0.025 * PX_PER_TICK * 60, "turn": 16384 * ANGLE_PER_TICK},
	"jeep": {"reverse": 0.8 * PX_PER_TICK, "accel": 0.05 * PX_PER_TICK * 60, "coast": 0.01 * PX_PER_TICK * 60, "turn": 32768 * ANGLE_PER_TICK},
	"asv": {"reverse": 0.3 * PX_PER_TICK, "accel": 0.04 * PX_PER_TICK * 60, "coast": 0.025 * PX_PER_TICK * 60, "turn": 13107 * ANGLE_PER_TICK},
	"helicopter": {"reverse": 0.6 * PX_PER_TICK, "accel": 0.02 * PX_PER_TICK * 60, "coast": 0.02 * PX_PER_TICK * 60, "turn": 49152 * ANGLE_PER_TICK},
}
const PRIMARY_COOLDOWN := {"jeep": 30.0 / 60, "helicopter": 15.0 / 60, "tank": 20.0 / 60, "asv": 30.0 / 60}
const HELI_MISSILE_COOLDOWN := 30.0 / 60
const ASV_SALVO_SIZE := 3
const ASV_SALVO_RELOAD := 40.0 / 60
## The tank's turret (rad/s): 19660 a tick (`sub_41BEB0`).
const TURRET_SPEED := 1.77
## Original: an ASV can drop a mine at most every 140 ticks.
const MINE_COOLDOWN := 140.0 / 60
## Tank barrel / ASV launcher raise for anti-air (`sub_41BEB0` / `sub_41C1E0`): angle 0 → 3903033 (25°) at 19660 a
## tick, about 0.25 s; it fires only once at the button's pitch, and a press mid-travel queues one shot (`0x41BC90`).
const LAUNCHER_RAISE_SEC := (0x400000 - 3903033) / 19660.0 / 60.0
const LAUNCHER_RAISE_RAD := (0x400000 - 3903033) / float(0x400000) * TAU
const ROAD_ASSIST_GAIN := 3.0
const ROAD_ASSIST_MAX_RATE := 0.48
const ROAD_ASSIST_MIN_THROTTLE := 0.1
const JEEP_STEER_MAX_DEG := 33.0
const JEEP_STEER_RATE_DEG := 120.0
const HELI_STRAFE_SPEED := 0.8 * PX_PER_TICK
const HELI_YAW_RAMP_UP := 1966 * ANGLE_PER_TICK * 60
const HELI_YAW_RAMP_DOWN := 7864 * ANGLE_PER_TICK * 60
const HELI_VEL_EASE := (1966.0 / 65536) * PX_PER_TICK * 60
const HELI_DRIFT_MAX := (1966.0 / 65536) * PX_PER_TICK
const HELI_TAKEOFF_GROUND_SEC := (65536.0 / (9 * 131) + 0x40000 / 1638.0) / 60.0
const HELI_UNFOLD_SEC := 65536.0 / (9 * 131) / 60.0
const HELI_CRUISE_ALTITUDE := 6.25
const HELI_CLIMB_SPEED := 3.75
const HELI_CLIMB_YAW_SPEED := (0x4000 / float(0x400000)) * TAU * 60
const HELI_CLIMB_DRIFT_X := 1.875
const HELI_PAD_HEADING := 3.0 * PI / 4.0
const WRECK_HOLD_SEC := 8.0 / 60
const WRECK_GRAVITY := (1310.0 / 65536) * PX_PER_TICK * 60
const WRECK_FALL_MAX := PX_PER_TICK
const CRUSH_MIN_SPEED := 3.75
const GROUND_MUZZLE_HEIGHT := 7.0 / 8.0
const GROUND_MUZZLE_REACH := 12.0 / 8.0
## Where these rounds leave the barrel or launcher instead, [ahead, up] (`sub_4032E0`): the muzzle turned with it about
## its pivot. The tank's is 6.75 px long on a pivot 5.25 px ahead and 7 up. The ASV's tubes are 15 px long and 1 px under a
## pivot 6 px behind the middle and 12 up: tipped 1.74° down for the ground shot, 40° up for anti-air, whose offset is then
## turned 45° up once more (weapon 9's flag 1, `sub_434580`), so that missile starts 25 px up.
const MUZZLES := {
	"tankShellAA": Vector2(10.42, 11.34) / 8.0,
	"asvMissile": Vector2(8.96, 10.544) / 8.0,
	"asvMissileAA": Vector2(4.34, 25.22) / 8.0,
}
## The jeep's grenades leave from its middle, 5 px up (its type data +408, `sub_434AA0`).
const GRENADE_HEIGHT := 5.0 / 8.0
const HELI_LAUNCHER_SIDE := 9.35 / 8.0
const HELI_LAUNCHER_FORWARD := 6.8 / 8.0
const HELI_AG_YAW_SPREAD := (0x20000 / float(0x400000)) * TAU
## Water: sink 0.4 px/tick on deep water, drown at def +344 px (`waterSink.ts`).
const SINK_PX_PER_SEC := 26214.0 / 65536.0 * 60.0
const DROWN_DEPTH_PX := {"tank": 14.0, "jeep": 13.0, "asv": 14.0}
const FUEL_PER_TILE := 1.0
const LOW_FUEL_FRACTION := 1.0 / 8.0
## Collision footprint (wu): front, back and side half-extents of the original's vehicle polygons
## (tank ±7.5 × ±11.25 px, jeep ±4.5 × ±7.5, ASV ±7.5 × −12…11.25; helicopter the remake's box), 8 px per wu.
const FOOTPRINT := {
	"jeep": [7.5 / 8.0, 7.5 / 8.0, 4.5 / 8.0],
	"tank": [11.25 / 8.0, 11.25 / 8.0, 7.5 / 8.0],
	"asv": [12.0 / 8.0, 11.25 / 8.0, 7.5 / 8.0],
	"helicopter": [1.15, 1.15, 1.15],
}
## Round size for vehicle-vs-vehicle contact, hits and pickups (the remake's).
const RADIUS := {"jeep": 0.85, "tank": 1.1, "asv": 1.15, "helicopter": 1.2}

var kind: String
var team: int
var world: MapWorld
var stats: Dictionary

var x := 0.0
var z := 0.0
var heading := PI
var altitude := 0.0
var drive_speed := 0.0
var turret_yaw := 0.0  ## the tank's; the other vehicles' guns are fixed
var health := 0.0
var max_health := 0.0
var armour := 0.0
var fuel := 0.0
var max_fuel := 0.0
var ammo := 0.0
var ammo2 := 0.0
var horizontal_speed := 0.0
var vel := Vector2.ZERO
var carrying_flag := false  ## the enemy flag (the one that wins)
var carrying_own_flag := false  ## our own flag, taken somewhere safer (no win, no flag music)
var tires_inflated := false
var tire_inflation := 0.0
var heli_missiles := false
## Tank barrel / ASV launcher: 0 level (ground fire) … 1 raised (anti-air).
var launcher_pitch := 0.0
var _launcher_target := 0
var _launcher_queued := false

var _steer_deg := 0.0
var _turn_speed := 0.0
var _cooldown := 0.0
var _mine_cooldown := 0.0
var _salvo := 0
var _was := {"primary": false, "secondary": false, "tertiary": false}
var _heli_yaw_rate := 0.0
var _heli_vel := Vector2.ZERO
var _heli_drift := Vector2.ZERO
var _heli_takeoff := 0.0
var _heli_climb_dir := 1.0
var _heli_shot_side := false
var _rotor_speed := 0.0
## The main rotor's turn (radians, anticlockwise seen from above; 0 has the blades along the body) and how far its
## blades are spread (0 folded over the nose, 1 out: `Models.set_rotor_unfold`). A helicopter comes up folded.
var _rotor_angle := 0.0
var rotor_unfold := 1.0
var _shown_unfold := 1.0  # what the model's blades show (`_sync_visual` moves them only when it changes)
## Skimming (`sub_41BBA0`): moving fast enough on water, with a wake behind it. `_skim_frame` is the wake's frame
## (state +72): it starts at 4 and runs +0.2 a tick, looping 8–13 while the vehicle keeps going on shallow water;
## otherwise it runs out to 13, wraps, and the state ends once it passes 3.
var skimming := false
var _skim_frame := 0.0
## Whether the last ground move went through (`_apply_move`), the original's "moved" for the water handlers.
var _moved := false


## The helicopter rotor's loop rate as a pitch of its 11025 Hz file: 2621 + 2621 × rotor speed Hz (`sub_41D910`): 0.36 idling
## on the ground (speed 0.5), 1.19 flying (4.0).
func rotor_pitch() -> float:
	return (2621.0 + 2621.0 * _rotor_speed) / 11025.0
var _landing: Dictionary = {}
var landed := false
var _sink_px := 0.0
var _wreck_sec := 0.0
var _wreck_fall := 0.0
var _fuel_warn := 0.0
var drowned := false
## Other vehicles (and wrecks) this one cannot drive through; filled by the game each frame.
var others: Array = []
## The depot this vehicle fills up at (`world.depots` entry, {} none), kept by the game (`Game._check_depots`).
var depot := {}
## Online client: state comes from the host, the vehicle only animates.
var remote := false
var deploy_id := 0
## An online guest's own vehicle, driven here ahead of the host's word (`Game._predict_own`): `tick` then moves it and
## nothing more. No shots, sounds, damage, drowning or crushing: those are the host's to decide, and reach the guest
## in its snapshots.
var predicting := false
## While the guest plays its unanswered inputs over again from a snapshot (`Game._predict_own`): those ticks have been
## played once already, so what only shows (the jeep's front wheels turning to the stick) isn't done again.
var replaying := false
## How far the model is drawn from where the vehicle is (x, z, heading): what the host's corrections have moved it
## by, easing out (`ease_net_offset`), so a correction glides in and doesn't jump.
var net_offset := Vector3.ZERO
## A guest's picture of a vehicle it only draws (`apply_state`): the host's tick of the snapshot last taken (−1: none
## yet), the heading in it, and how far the host had turned it per tick since the snapshot before.
var _net_tick := -1
var _net_heading := 0.0
var _net_turn := 0.0

var _model: Node3D
var _turret: Node3D
var _wheels: Array[Node3D] = []
var _steer_pivots: Array[Node3D] = []
var _tracks: Array[Node3D] = []
var _track_offset := {-1.0: 0.0, 1.0: 0.0}
var _barrel: Node3D
var _muzzle: Node3D  # tank gun's tip, where a shell's model leaves from
var _launcher: Node3D
var _tubes: Array[Node3D] = []  # ASV tube mouths, fired in turn
var _racks: Array[Node3D] = []  # helicopter missile rack rears
var _next_tube := 0
var _recoil := 0.0
var _anim_heading := 0.0
var _anim_ammo := 0.0
## Seconds since the last hit that got through the armour (hull flash 10 ticks, radar damage dot 73 ticks).
var hit_age := 99.0
var _flashing := false
const HIT_FLASH_SEC := 10.0 / 60.0
const DAMAGE_DOT_SEC := 73.0 / 60.0
var _outammo_clock := 0.0
var _last_exhaust_speed := 0.0
## 0 clean, 1 scorched (< 1/2 armour), 2 battered (< 1/4).
var _damage_level := 0
var _rotor: Node3D
var _tail_rotor: Node3D
## The rotor blur's material and the jeep's wheel set, looked up once at setup (`_sync_visual` runs every tick).
var _blur_mat: StandardMaterial3D
var _shown_floats := 0.0


func setup(p_kind: String, p_team: int, p_world: MapWorld, p_stats: Dictionary, spawn: Vector2) -> void:
	kind = p_kind
	team = p_team
	world = p_world
	stats = p_stats
	x = spawn.x
	z = spawn.y
	heading = HELI_PAD_HEADING if kind == "helicopter" else PI
	max_health = float(stats["maxHealth"])
	health = max_health
	armour = float(stats["armour"])
	max_fuel = float(stats["fuelMax"])
	fuel = max_fuel
	ammo = float(stats["primaryAmmoMax"])
	ammo2 = float(stats["secondaryAmmoMax"])
	_turn_speed = DRIVE_DEFS[kind]["turn"]
	_heli_climb_dir = 1.0 if randf() < 0.5 else -1.0
	_model = Models.vehicle(kind, team)
	add_child(_model)
	_turret = _model.get_node_or_null("Turret")
	_rotor = _model.get_node_or_null("Rotor")
	_tail_rotor = _model.get_node_or_null("TailRotor")
	var blur := _rotor.get_node_or_null("Blur") as MeshInstance3D if _rotor else null
	if blur:
		_blur_mat = (blur.mesh as CylinderMesh).material as StandardMaterial3D
	for w in _model.find_children("*", "Node3D", true, false):
		if w.has_meta("radius"):
			_wheels.append(w as Node3D)
	for n in ["SteerL", "SteerR"]:
		var p := _model.find_child(n, true, false)
		if p:
			_steer_pivots.append(p as Node3D)
	for n in ["TrackL", "TrackR"]:
		var t := _model.get_node_or_null(n)
		if t:
			_tracks.append(t as Node3D)
	_barrel = _model.find_child("Barrel", true, false) as Node3D
	_muzzle = _model.find_child("Muzzle", true, false) as Node3D
	_launcher = _model.find_child("Launcher", true, false) as Node3D
	if _launcher:
		for c in _launcher.get_children():
			if c.name.begins_with("Tube"):
				_tubes.append(c as Node3D)
	for n in ["RackL", "RackR"]:
		var r := _model.get_node_or_null(n)
		if r:
			_racks.append(r as Node3D)
	_anim_heading = heading
	_anim_ammo = ammo
	_sync_visual()


var move_speed: float:
	get:
		return float(stats["moveSpeed"]) * float(stats.get("moveSpeedModifier", 1.0))


var radius: float:
	get:
		return RADIUS[kind]


func is_destroyed() -> bool:
	return health <= 0.0


func is_airborne() -> bool:
	return kind == "helicopter" and altitude > 1.0


## The bunker lift moves 0.3 px a tick, up (`sub_437E50`) and down (`sub_437EF0`): 19660 / 0x10000.
const LIFT_PX_PER_TICK := 19660.0 / 65536.0
## Up, its deck starts a tile below the pad (`sub_437E20`: z −32 px) …
const RISE_DEPTH := 32.0 / MapWorld.PX_PER_WORLD
## … so it is up on the 107th tick (32 px at 0.3 a tick is 106.7).
const RISE_TICKS := 107
const RISE_TIME := RISE_DEPTH * MapWorld.PX_PER_WORLD / LIFT_PX_PER_TICK / 60.0
## Seconds left of the ride up out of the bunker; controls are held until it is up. On that same tick the original's
## lift makes the vehicle (`sub_437B80` → `sub_419C30`) and that starts its first state (measured in the running game).
var rising := 0.0

## Ticks a vehicle's first state keeps it from its controls once it is up (type data +20). The jeep stands on the pad
## while its engine starts: `sub_41C370` sets a timer 98 ticks ahead on the tick the lift is up, and when that is done
## `sub_41C390` starts the engine's loop and gives it half its top speed, so it moves on the 99th. The tank and the ASV don't
## wait: they drive straight ahead by themselves for 15 ticks (`sub_41BE80`, `sub_41C1B0`; the tank also logged live in
## DxWnd, 2026-12-19: up to 0.75 px a tick on the 15th, then coasting to a stand 16.9 px out on the 45th). (The helicopter's is
## `_heli_takeoff`.)
const LEAVE_TICKS := {"jeep": 98, "tank": 15, "asv": 15}
## How many of those are left.
var leaving := 0


func launch_from_bunker() -> void:
	rising = RISE_TIME
	if kind == "helicopter":
		rotor_unfold = 0.0  # it comes up with its blades folded; they spread on the pad (`_update_rotor`)
		_sync_visual()


## Whether its engine's sound runs: not before the lift has made it, and the jeep's only once it has started.
func engine_on() -> bool:
	return rising <= 0.0 and (kind != "jeep" or leaving == 0)


## Seconds left of the ride down into the bunker (`Game.LOWER_POOL_TICK` sends it below before this reaches 0).
var lowering := 0.0
## Down the lift the vehicle sinks over the 70 ticks `sub_438040` gives it (the hatch's count, shut at 0).
const LOWER_TICKS := 70
const LOWER_TIME := LOWER_TICKS / 60.0


## Riding the bunker lift, up or down.
func on_lift() -> bool:
	return (rising > 0.0 or lowering > 0.0) and not is_destroyed()


## Shown on the middle of the lift at once, as the original puts it on its lift object: it doesn't glide there from
## where it stood on the pad over the next tick.
func center_on_lift() -> void:
	_sync_visual()
	reset_physics_interpolation()


## How far below the pad the lift has it, in px: 0 once it is up.
func lift_drop_px() -> float:
	var ticks := rising * 60.0
	if lowering > 0.0:
		ticks += (LOWER_TIME - lowering) * 60.0
	return ticks * LIFT_PX_PER_TICK


## The same in world units.
func lift_drop() -> float:
	return lift_drop_px() / MapWorld.PX_PER_WORLD


## How far each half of the pad's hatch stands aside while the lift has the vehicle, in px. The halves slide 0.3 px
## a tick, as the lift moves (`sub_437940`: 19660 × the lift's count): apart from shut on the way up (`sub_437B80`
## counts up from 0 on every tick of `sub_437E50`), and shut again 70 ticks into the way down (`sub_438040` sets
## the count to 70, `sub_437EF0` counts it down).
func hatch_slide_px() -> float:
	var shut_px := LOWER_TICKS * LIFT_PX_PER_TICK if lowering > 0.0 else RISE_DEPTH * MapWorld.PX_PER_WORLD
	return shut_px - lift_drop_px()


# ── per-frame ─────────────────────────────────────────────────────────────────


func tick(dt: float, input: Dictionary) -> void:
	if is_destroyed():
		_tick_wreck(dt)
		_sync_visual()
		return
	if lowering > 0.0:
		lowering = maxf(0.0, lowering - dt)
		if kind == "helicopter":
			_update_rotor(dt)
		_sync_visual()
		return
	if rising > 0.0:
		rising = maxf(0.0, rising - dt)
		if rising == 0.0:
			leaving = LEAVE_TICKS.get(kind, 0)
			if kind == "jeep":
				sfx.emit("JEEPSTAR", sound_at())
		if kind == "helicopter":
			_update_rotor(dt)
		_sync_visual()
		return
	if leaving > 0:
		if kind == "jeep":
			leaving -= 1
			if leaving == 0:
				drive_speed = move_speed / 2.0
				vel = Vector2(sin(heading), cos(heading)) * drive_speed
				horizontal_speed = drive_speed
			_sync_visual()
			return
		leaving -= 1
		input = {"throttle": 1.0}
	var prev := Vector2(x, z)
	if not predicting:
		hit_age += dt  # (a guest's own vehicle: `show_state` counts it, once a tick)
	_cooldown = maxf(0.0, _cooldown - dt)
	_mine_cooldown = maxf(0.0, _mine_cooldown - dt)
	if kind == "helicopter":
		_update_helicopter(dt, input)
	else:
		_update_ground(dt, input)
	if is_destroyed():
		_sync_visual()
		return
	if kind == "tank" and input.get("tertiary", false):
		var off := wrapf(turret_yaw, -PI, PI)
		turret_yaw = off - signf(off) * minf(absf(off), TURRET_SPEED * dt)
	elif kind == "tank":
		# (The only gun that turns: the ASV and the helicopter fire along their heading, `sub_41BF70`.)
		turret_yaw += float(input.get("turret", 0.0)) * TURRET_SPEED * dt
	var moved := Vector2(x, z) - prev
	vel = moved / maxf(dt, 1e-5)
	horizontal_speed = vel.length()
	# `sub_41A3F0`: 1 fuel per tile of commanded speed.
	fuel = maxf(0.0, fuel - absf(drive_speed) * dt / MapWorld.TILE * FUEL_PER_TILE)
	if predicting:
		_predict_buttons(input)
		return  # drawn by `show_state`, once the guest has played its inputs over
	if fuel <= 0.0:
		take_damage(9999.0)
		return
	if fuel < max_fuel * LOW_FUEL_FRACTION:
		_fuel_warn -= dt
		if _fuel_warn <= 0.0:
			sfx.emit("FUELWARN", sound_at())
			_fuel_warn = 2.0
	_handle_weapons(input, dt)
	_animate_parts(dt)
	_sync_visual()


## `sub_41AC00`: held throttle accelerates toward the cap, otherwise (or when `coast`) bleeds toward 0.
func _step_drive_speed(throttle: float, cap_mul: float, dt: float, coast: bool) -> float:
	var d: Dictionary = DRIVE_DEFS[kind]
	var s := drive_speed
	if throttle > 0.0:
		s = minf(s + d["accel"] * dt, move_speed * cap_mul)
	if throttle < 0.0:
		s = maxf(s - d["accel"] * dt, -d["reverse"] * cap_mul)
	if coast:
		s = maxf(0.0, s - d["coast"] * dt) if s >= 0.0 else minf(0.0, s + d["coast"] * dt)
	drive_speed = s
	return s


func _apply_road_assist(throttle: float, steer: float, dt: float) -> void:
	var target := world.road_assist_yaw(x, z, heading)
	if is_nan(target) or absf(throttle) <= ROAD_ASSIST_MIN_THROTTLE:
		return
	var err := angle_difference(heading, target)
	var fade := maxf(0.0, 1.0 - absf(steer) * 1.35)
	var cap := ROAD_ASSIST_MAX_RATE * dt
	heading += clampf(ROAD_ASSIST_GAIN * err * dt * fade, -cap, cap)


## What a jeep last touched, which its grenades go for (`Game._grenade_target`): the cell that stopped it
## (`sub_41ABA0`, its state +164), and the vehicle or wreck (`sub_41ABC0`, +168 and, so that it is still the same
## object, +172). Nothing clears them but the next touch.
var touched_cell := Vector2i(-1, -1)
var touched_vehicle: Vehicle
## Whether `touched_vehicle` was a wreck by then: a wreck is a new object in the original, to be touched again.
var touched_wreck := false


func _can_move_to(nx: float, nz: float) -> bool:
	if kind == "helicopter":
		return altitude >= HELI_CRUISE_ALTITUDE or not _footprint_blocked(nx, nz, "tank", false)
	for o in others:
		var v := o as Vehicle
		if v == null or v == self or v.is_airborne():
			continue
		var d := Vector2(nx, nz).distance_to(Vector2(v.x, v.z))
		# Only block when moving closer, so overlapping vehicles can always separate.
		if d < radius + v.radius and d < Vector2(x, z).distance_to(Vector2(v.x, v.z)):
			touched_vehicle = v
			touched_wreck = v.is_destroyed()
			return false
	var fp: Array = FOOTPRINT[kind]
	var blocker := world.rect_blocker(nx, nz, heading, fp[0], fp[1], fp[2], kind, team, drive_speed > CRUSH_MIN_SPEED)
	# A tent stops a slow vehicle in its own handler (`sub_402CD0`), so the touch is never noted.
	if blocker.x >= 0 and world.solid_class(blocker.x, blocker.y) != "tent":
		touched_cell = blocker
	return blocker.x < 0


func _footprint_blocked(nx: float, nz: float, as_kind: String, crushing: bool) -> bool:
	var fp: Array = FOOTPRINT[kind]
	return world.rect_blocked(nx, nz, heading, fp[0], fp[1], fp[2], as_kind, team, crushing)


## `sub_426B70`: no wall slide. A blocked turning move reverts the turn and retries; a blocked straight move bounces to −¼.
func _apply_move(nx: float, nz: float, prev_heading: float) -> void:
	var ok := _can_move_to(nx, nz)
	if not ok and heading != prev_heading:
		heading = prev_heading
		ok = _can_move_to(nx, nz)
	elif not ok:
		drive_speed = -drive_speed / 4.0
	_moved = ok
	if ok:
		var p := world.clamp_xz(Vector2(nx, nz))
		x = p.x
		z = p.y


func _update_ground(dt: float, input: Dictionary) -> void:
	var has_fuel := fuel > 0.0
	var steer: float = input.get("steer", 0.0) if has_fuel else 0.0
	var throttle: float = input.get("throttle", 0.0) if has_fuel else 0.0
	var drive_throttle := throttle
	var cap_mul: float
	var coast: bool
	var surf := world.surface(x, z)
	if kind == "jeep":
		if not replaying:
			_update_steer_angle(steer, dt)
		tire_inflation += clampf((1.0 if tires_inflated else 0.0) - tire_inflation, -dt, dt)
		# Steer-only drives forward and turns, like holding throttle + steer.
		if absf(steer) > 0.05 and absf(throttle) <= 0.05:
			drive_throttle = 1.0
		cap_mul = maxf(absf(drive_throttle), absf(steer)) * MapWorld.drive_speed_multiplier(surf, tire_inflation == 1.0)
		coast = drive_throttle == 0.0 or absf(steer) <= 0.05
	else:
		cap_mul = absf(throttle) * MapWorld.drive_speed_multiplier(surf)
		coast = throttle == 0.0
	var prev_heading := heading
	heading += steer * _turn_speed * dt
	_apply_road_assist(drive_throttle, steer, dt)
	var step := _step_drive_speed(drive_throttle, cap_mul, dt, coast) * dt
	var nx := x + sin(heading) * step
	var nz := z + cos(heading) * step
	# `sub_4028C0` / `sub_402CD0`: forward over 0.5 px/tick crushes what the footprint meets at the new position (the
	# jeep only tents), inside the move test, so it is flattened even when something else then stops the move.
	if drive_speed > CRUSH_MIN_SPEED and step != 0.0 and not predicting:
		var fp: Array = FOOTPRINT[kind]
		world.crush_under(nx, nz, heading, fp[0], fp[1], fp[2], kind)
	_apply_move(nx, nz, prev_heading)
	_apply_water(dt)


func _update_steer_angle(steer: float, dt: float) -> void:
	var r := JEEP_STEER_RATE_DEG * dt
	if steer > 0.05:
		_steer_deg = minf(JEEP_STEER_MAX_DEG, _steer_deg + r)
	elif steer < -0.05:
		_steer_deg = maxf(-JEEP_STEER_MAX_DEG, _steer_deg - r)
	else:
		_steer_deg = move_toward(_steer_deg, 0.0, r)


## Deep water sinks the vehicle until it drowns, shallow water floats it back up (`stepWaterSink`, simplified).
func _apply_water(dt: float) -> void:
	var level := world.water_level(x, z)
	# The floats hold the jeep up from the press, while they still fill: the sink checks (`sub_41B940` and the
	# sink step) read the target (state +132), only the speed (`sub_41ADF0`) waits for full inflation (+128).
	var floats := kind == "jeep" and tires_inflated
	if level == 2 and not floats:
		if predicting:
			_sink_px = minf(_sink_px + SINK_PX_PER_SEC * dt, DROWN_DEPTH_PX[kind])  # it drowns when the host says so
		else:
			if _sink_px == 0.0:
				sfx.emit("SPLASH", sound_at())
			_sink_px += SINK_PX_PER_SEC * dt
			if _sink_px >= DROWN_DEPTH_PX[kind]:
				drowned = true
				take_damage(9999.0, true)
	elif level == 1 or floats:
		_sink_px = maxf(0.0, _sink_px - SINK_PX_PER_SEC * dt)
	else:
		_sink_px = 0.0
	_update_skim(level, floats, dt)


## The original's skimming state (`sub_41BBA0`, entered from the ground handler `sub_41B940`): a vehicle that moved
## forward at least `sub_41ADF0` · top speed / 2 on water (the water factor 0.75, 0.25 on floats) starts skimming at
## wake frame 4. While skimming, deep water hands over to sinking (unless on floats); keeping going on shallow water
## loops the wake (8–13), anything else lets it run out.
func _update_skim(level: int, floats: bool, dt: float) -> void:
	var ticks := dt * 60.0
	if skimming:
		var prev := _skim_frame
		_skim_frame += 0.2 * ticks
		if level == 2 and not floats:
			skimming = false  # sinking takes over (`_sink_px`)
			_skim_frame = 0.0
			return
		var going := level == 1 and _moved and drive_speed > 0.0
		if _skim_frame < 13.0:
			if not going and floorf(prev) <= 3.0 and floorf(_skim_frame) > 3.0:
				skimming = false
				_skim_frame = 0.0
		else:
			_skim_frame -= 5.0 if going else 13.0
		return
	if level == 0 or (level == 2 and not floats) or _sink_px > 0.0:
		return
	if _moved and (0.25 if floats else 0.75) * move_speed * 0.5 <= drive_speed:
		skimming = true
		_skim_frame = 4.0


## How strong the wake is: 1 while it runs (frames 4–13), fading as it runs out after the wrap (0–3), 0 when not
## skimming.
func wake_strength() -> float:
	if not skimming:
		return 0.0
	return 1.0 if _skim_frame >= 4.0 else 0.35 + _skim_frame * 0.1


## The helicopter's rotor: folded on the lift, unfolded on the pad (`sub_41D320`, 65536 / (9 × 131) ticks), spun up
## (`sub_41D390`), 4 in flight. After landing it spins down to 0.5, turns on at that until the blades lie along the
## body again (`sub_41D730`), stops there with the servo's whirr and folds (`sub_41D840`, as long as the unfold took);
## then the helicopter has `landed` and goes down.
func _update_rotor(dt: float) -> void:
	var ticks := dt * 60.0
	var step := (1638.0 / 65536.0) * ticks
	if not _landing.is_empty() and altitude <= 0.0:
		if _landing.get("stopped", false):
			_rotor_speed = 0.0
			rotor_unfold = maxf(0.0, rotor_unfold - dt / HELI_UNFOLD_SEC)
			landed = rotor_unfold == 0.0
		else:
			_rotor_speed = maxf(0.5, _rotor_speed - step)
			var turned := _rotor_angle + _rotor_speed / 64.0 * TAU * ticks
			if _rotor_speed <= 0.5 and turned >= TAU:
				_landing["stopped"] = true
				_rotor_speed = 0.0
				_rotor_angle = 0.0
				sfx.emit("SERVO", sound_at())
	elif altitude < HELI_CRUISE_ALTITUDE and _landing.is_empty():
		rotor_unfold = clampf(_heli_takeoff / HELI_UNFOLD_SEC, 0.0, 1.0)
		_rotor_speed = 0.0 if _heli_takeoff < HELI_UNFOLD_SEC else minf(4.0, _rotor_speed + step)
	else:
		rotor_unfold = 1.0
		_rotor_speed = 4.0
	if predicting:
		return  # `show_state` turns the blades, once a tick
	_turn_rotors(ticks)


## Turns the main and tail rotors on by `ticks` at the rotor's speed (64ths of a turn a tick, the tail's 40ths).
func _turn_rotors(ticks: float) -> void:
	_rotor_angle = fposmod(_rotor_angle + _rotor_speed / 64.0 * TAU * ticks, TAU)
	if _tail_rotor:
		_tail_rotor.rotate_x(_rotor_speed / 40.0 * TAU * ticks)


func begin_landing(pad: Vector2) -> void:
	if kind != "helicopter" or not _landing.is_empty() or altitude < HELI_CRUISE_ALTITUDE:
		return
	_landing = {"pad": pad, "from": Vector2(x, z), "from_heading": heading}
	drive_speed = 0.0
	_heli_vel = Vector2.ZERO


func is_landing() -> bool:
	return not _landing.is_empty()


func _update_helicopter(dt: float, input: Dictionary) -> void:
	_update_rotor(dt)
	if not _landing.is_empty():
		if altitude > 0.0:
			altitude = maxf(0.0, altitude - HELI_CLIMB_SPEED * dt)
			var t := altitude / HELI_CRUISE_ALTITUDE
			var pad: Vector2 = _landing["pad"]
			var p: Vector2 = pad.lerp(_landing["from"], t)
			x = p.x
			z = p.y
			heading = HELI_PAD_HEADING + angle_difference(HELI_PAD_HEADING, _landing["from_heading"]) * t
		return  # on the pad `_update_rotor` stops and folds the blades, then sets `landed`
	if altitude < HELI_CRUISE_ALTITUDE:
		# Rotor unfold and spin-up on the pad, then an uncontrolled climb with a slow turn and eastward drift.
		_heli_takeoff += dt
		if _heli_takeoff < HELI_TAKEOFF_GROUND_SEC:
			return
		altitude = minf(HELI_CRUISE_ALTITUDE, altitude + HELI_CLIMB_SPEED * dt)
		heading += _heli_climb_dir * HELI_CLIMB_YAW_SPEED * dt
		var p := world.clamp_xz(Vector2(x + HELI_CLIMB_DRIFT_X * dt, z))
		x = p.x
		return
	var has_fuel := fuel > 0.0
	var steer: float = input.get("steer", 0.0) if has_fuel else 0.0
	var throttle: float = input.get("throttle", 0.0) if has_fuel else 0.0
	var strafe: float = input.get("strafe", 0.0) if has_fuel else 0.0
	# `sub_427110` easing: slow ramp while the rate keeps its sign, fast otherwise.
	var goal := steer * _turn_speed
	var cur := _heli_yaw_rate
	var same_sign := cur <= 0.0 if goal < 0.0 else (goal > 0.0 and cur > 0.0)
	var ramp := (HELI_YAW_RAMP_UP if same_sign else HELI_YAW_RAMP_DOWN) * dt
	_heli_yaw_rate = cur + clampf(goal - cur, -ramp, ramp)
	var prev_heading := heading
	heading += _heli_yaw_rate * dt
	var f := Vector2(sin(heading), cos(heading))
	var r := Vector2(cos(heading), -sin(heading))
	var fwd := _step_drive_speed(throttle, absf(throttle), dt, throttle == 0.0)
	var side := strafe * HELI_STRAFE_SPEED if steer == 0.0 else 0.0
	var goal_v := f * fwd + r * side
	if goal_v == Vector2.ZERO and predicting:
		goal_v = _heli_drift  # the hover's wander is the host's dice: its snapshots bring it
	elif goal_v == Vector2.ZERO:
		var wander := func() -> float: return ((randf() * 655.0 - 327.0) / 65536.0) * PX_PER_TICK * dt * 60.0
		_heli_drift.x = clampf(_heli_drift.x + wander.call(), -HELI_DRIFT_MAX, HELI_DRIFT_MAX)
		_heli_drift.y = clampf(_heli_drift.y + wander.call(), -HELI_DRIFT_MAX, HELI_DRIFT_MAX)
		goal_v = _heli_drift
	else:
		_heli_drift = Vector2.ZERO
	var ease := HELI_VEL_EASE * dt
	_heli_vel.x += clampf(goal_v.x - _heli_vel.x, -ease, ease)
	_heli_vel.y += clampf(goal_v.y - _heli_vel.y, -ease, ease)
	_apply_move(x + _heli_vel.x * dt, z + _heli_vel.y * dt, prev_heading)


# ── weapons ───────────────────────────────────────────────────────────────────


func _edge(input: Dictionary, key: String) -> bool:
	return input.get(key, false) and not _was[key]


## The buttons of a guest's own vehicle (`predicting`): only what changes how it moves, the jeep's floats, by the
## same rule as `_handle_weapons` and without its sound. Everything else a button does is the host's.
func _predict_buttons(input: Dictionary) -> void:
	var floats := kind == "jeep" and _edge(input, "secondary")
	set_buttons(input)
	if not floats:
		return
	if tires_inflated:
		if world.water_level(x, z) < 2:
			tires_inflated = false
	elif world.surface(x, z) == "water":
		tires_inflated = true
		_sink_px = 0.0


## Which buttons were down in `input`, for the next tick's presses (`_edge`).
func set_buttons(input: Dictionary) -> void:
	for k in _was.keys():
		_was[k] = input.get(k, false)


func _handle_weapons(input: Dictionary, dt: float = 1.0 / 60.0) -> void:
	# Pulling the trigger on an empty weapon clicks (repeats while held, like the original).
	_outammo_clock = maxf(0.0, _outammo_clock - get_physics_process_delta_time())
	var trying: bool = input.get("primary", false) or input.get("secondary", false)
	var empty := ammo <= 0.0 if not (kind == "helicopter" and heli_missiles) else ammo2 <= 0.0
	if trying and empty and _outammo_clock <= 0.0 and not (kind == "helicopter" and altitude < HELI_CRUISE_ALTITUDE) and kind != "jeep" or (kind == "jeep" and _edge(input, "primary") and ammo <= 0.0):
		sfx.emit("OUTAMMO", sound_at())
		_outammo_clock = 0.35
	var p_edge := _edge(input, "primary")
	var s_edge := _edge(input, "secondary")
	var t_edge := _edge(input, "tertiary")
	# Self-destruct (`handleActions`): all three buttons pressed together blows the vehicle up. Holding the third
	# button with either fire button never fires a weapon (the jeep's third button still works).
	var p_down: bool = input.get("primary", false)
	var s_down: bool = input.get("secondary", false)
	var t_down: bool = input.get("tertiary", false)
	var all_now := p_down and s_down and t_down
	var all_before: bool = _was["primary"] and _was["secondary"] and _was["tertiary"]
	for k in _was.keys():
		_was[k] = input.get(k, false)
	if all_now and not all_before and health > 0.0:
		take_damage(999.0)
		return
	if t_down and (p_down or s_down) and kind != "jeep":
		return
	if kind == "helicopter" and altitude < HELI_CRUISE_ALTITUDE:
		return
	# Tank / ASV: the barrel or launcher swings to the button's pitch first (secondary = anti-air wins), then fires.
	var p_fire := p_down
	var s_fire := s_down
	if kind == "tank" or kind == "asv":
		if s_down:
			_launcher_target = 1
		elif p_down:
			_launcher_target = 0
		launcher_pitch = move_toward(launcher_pitch, float(_launcher_target), dt / LAUNCHER_RAISE_SEC)
		var ready := launcher_pitch == float(_launcher_target)
		if not ready and (p_down or s_down):
			_launcher_queued = true
		var want := ready and (_launcher_queued or p_down or s_down)
		p_fire = want and _launcher_target == 0
		s_fire = want and _launcher_target == 1
		if want and _cooldown <= 0.0:
			_launcher_queued = false
	match kind:
		"jeep":
			if p_edge and _cooldown <= 0.0 and ammo > 0.0:
				_fire({"weapon": "grenade"})
				ammo -= 1.0
				_cooldown = PRIMARY_COOLDOWN[kind]
			if s_edge:
				# Floats go out only on water, and can't be let down over deep water (original 0x41CA40).
				if tires_inflated:
					if world.water_level(x, z) < 2:
						tires_inflated = false
						sfx.emit("TIREIN", sound_at())
				elif world.surface(x, z) == "water":
					tires_inflated = true
					_sink_px = 0.0
					sfx.emit("TIREOUT", sound_at())
		"tank":
			if (p_fire or s_fire) and _cooldown <= 0.0 and ammo > 0.0:
				_fire({"weapon": "tankShellAA" if s_fire else "tankShell"})
				ammo -= 1.0
				_cooldown = PRIMARY_COOLDOWN[kind]
		"asv":
			if (p_fire or s_fire) and _cooldown <= 0.0 and ammo > 0.0:
				_fire({"weapon": "asvMissileAA" if s_fire else "asvMissile"})
				ammo -= 1.0
				_cooldown = PRIMARY_COOLDOWN[kind]
				_salvo += 1
				if _salvo >= ASV_SALVO_SIZE:
					_salvo = 0
					_cooldown += ASV_SALVO_RELOAD
					sfx.emit("RELOAD", sound_at())  # the Reload record: Servo.SDT, quieter than the Servo
			if t_edge and ammo2 > 0.0 and _mine_cooldown <= 0.0:
				_fire({"weapon": "mine"})
				ammo2 -= 1.0
				_mine_cooldown = MINE_COOLDOWN
		"helicopter":
			if t_edge:
				heli_missiles = not heli_missiles
				sfx.emit("CLICK", sound_at())
			var pool := ammo2 if heli_missiles else ammo
			if (input.get("primary", false) or input.get("secondary", false)) and _cooldown <= 0.0 and pool > 0.0:
				var aa: bool = input.get("secondary", false) and not input.get("primary", false)
				var weapon := ("heliMissileAA" if aa else "heliMissile") if heli_missiles else ("heliShellAA" if aa else "heliShell")
				var spread := 0.0
				if not aa:
					_heli_shot_side = not _heli_shot_side
					spread = HELI_AG_YAW_SPREAD if _heli_shot_side else -HELI_AG_YAW_SPREAD
				_fire({"weapon": weapon, "spread": spread})
				if heli_missiles:
					ammo2 -= 1.0
					_cooldown = HELI_MISSILE_COOLDOWN
				else:
					ammo -= 1.0
					_cooldown = PRIMARY_COOLDOWN[kind]


## Muzzle in world units: origin (x, y, z) and the horizontal bore direction.
func muzzle(spread: float = 0.0) -> Dictionary:
	var yaw := heading + turret_yaw + spread
	var f := Vector2(sin(yaw), cos(yaw))
	if kind == "jeep":
		return {"origin": Vector3(x, GRENADE_HEIGHT, z), "dir": f}
	var reach := HELI_LAUNCHER_FORWARD if kind == "helicopter" else GROUND_MUZZLE_REACH
	var o := Vector2(x, z) + f * reach
	if kind == "helicopter":
		var side := -HELI_LAUNCHER_SIDE if _heli_shot_side else HELI_LAUNCHER_SIDE
		o += Vector2(cos(heading), -sin(heading)) * side
	return {"origin": Vector3(o.x, altitude if kind == "helicopter" else GROUND_MUZZLE_HEIGHT, o.y), "dir": f}


func _fire(spec: Dictionary) -> void:
	if spec["weapon"] != "mine":
		_recoil = 1.0
	var m := muzzle(spec.get("spread", 0.0))
	spec["origin"] = m["origin"]
	spec["dir"] = m["dir"]
	if MUZZLES.has(spec["weapon"]):
		var tip: Vector2 = MUZZLES[spec["weapon"]]
		var at: Vector2 = Vector2(x, z) + m["dir"] * tip.x
		spec["origin"] = Vector3(at.x, tip.y, at.y)
	spec["team"] = team
	spec["carrier_vel"] = vel if kind == "helicopter" else Vector2.ZERO
	spec["shooter"] = self
	# The shot itself keeps the original's muzzle; only its model and smoke come from the real launcher: a tank
	# shell leaves the gun's tip, an ASV missile a tube mouth, and the back-blast ("exhaust": rear point, outward
	# direction, Godot space) blows out of that tube's rear or the helicopter rack's.
	if _muzzle and str(spec["weapon"]).begins_with("tankShell"):
		spec["visual_from"] = _muzzle.global_position
	elif not _tubes.is_empty() and str(spec["weapon"]).begins_with("asvMissile"):
		var tube := _tubes[_next_tube]
		_next_tube = (_next_tube + 1) % _tubes.size()
		var rear := tube.to_global(Vector3(0, 0, Models.ASV_TUBE_LENGTH))
		spec["visual_from"] = tube.global_position
		spec["exhaust"] = [rear, (rear - tube.global_position).normalized()]
	elif not _racks.is_empty() and str(spec["weapon"]).begins_with("heliMissile"):
		var at := MapWorld.to_3d(m["origin"].x, m["origin"].z, m["origin"].y)
		var rack := _racks[0] if _racks[0].global_position.distance_to(at) < _racks[1].global_position.distance_to(at) else _racks[1]
		spec["exhaust"] = [rack.global_position, rack.global_basis.z.normalized()]
	fired.emit(spec)


## `sub_41AEC0`: damage minus armour; a hit at or under the armour does nothing.
func take_damage(amount: float, ignore_armour: bool = false) -> void:
	if is_destroyed():
		return
	var dmg := amount if ignore_armour else amount - armour
	if dmg <= 0.0:
		return  # the round's own impact (MetalHit, `Projectiles._explode`) is the only sound
	health = maxf(0.0, health - dmg)
	hit_age = 0.0
	hit.emit(dmg)
	if health <= 0.0:
		_wreck_sec = 0.0
		destroyed.emit(self)


## Depot refill (`sub_41AFA0`, web `refillFuel` / `refillAmmo`): +0.5 fuel and ~0.5 rounds a tick. Weapons fill one
## after the other (primary, then secondary); ASV mines come from the team stock, never from a depot; the
## helicopter never refills at depots. Returns whether anything flowed in.
func refill(fuel_rate: float, ammo_rate: float, dt: float) -> bool:
	if kind == "helicopter":
		return false
	var before := fuel + ammo + ammo2
	fuel = minf(max_fuel, fuel + fuel_rate * dt)
	var max1 := float(stats["primaryAmmoMax"])
	if ammo < max1:
		ammo = minf(max1, ammo + ammo_rate * dt)
	elif kind != "asv":
		ammo2 = minf(float(stats["secondaryAmmoMax"]), ammo2 + ammo_rate * dt)
	return fuel + ammo + ammo2 > before + 0.001


## `sub_41B340`: the wreck coasts to rest; a shot-down helicopter falls.
func _tick_wreck(dt: float) -> void:
	_wreck_sec += dt
	if _wreck_sec > WRECK_HOLD_SEC:
		var decel := ((1966.0 if kind == "helicopter" else 6553.0) / 65536.0) * PX_PER_TICK * 60.0
		drive_speed = signf(drive_speed) * maxf(0.0, absf(drive_speed) - decel * dt)
	if altitude > 0.0:
		_wreck_fall = maxf(-WRECK_FALL_MAX, _wreck_fall - WRECK_GRAVITY * dt)
		altitude = maxf(0.0, altitude + _wreck_fall * dt)
		if altitude == 0.0:
			crashed.emit(self)
	if drowned:
		_sink_px += SINK_PX_PER_SEC * dt
		return
	var step := drive_speed * dt
	if step == 0.0:
		return
	var nx := x + sin(heading) * step
	var nz := z + cos(heading) * step
	if altitude > 0.0 or not _footprint_blocked(nx, nz, kind, false):
		var p := world.clamp_xz(Vector2(nx, nz))
		x = p.x
		z = p.y
	else:
		drive_speed = 0.0


# ── visuals ───────────────────────────────────────────────────────────────────


## Moving parts: wheels roll with ground speed (skid-steer: turning right runs the left side forward, the right back), jeep front wheels steer,
## tank track links run round their loop, and barrels / launchers kick back after a shot.
func _animate_parts(dt: float) -> void:
	if dt <= 0.0:
		return
	var yaw_rate := angle_difference(_anim_heading, heading) / dt
	_anim_heading = heading
	_anim_ammo = ammo
	var forward := vel.dot(Vector2(sin(heading), cos(heading)))
	var skid := kind == "tank" or kind == "asv"
	for w in _wheels:
		var side: float = w.get_meta("side", 1.0)
		var speed := forward - (side * yaw_rate * 1.1 if skid else 0.0)
		w.rotate_x(-speed * dt / float(w.get_meta("radius", 0.4)))
	for p in _steer_pivots:
		p.rotation.y = -deg_to_rad(_steer_deg)
	for t in _tracks:
		var side: float = t.get_meta("side")
		var straight: float = t.get_meta("straight")
		# The links run in the model's own units; the model is drawn `Models.VEHICLE_SCALE` larger.
		_track_offset[side] = fposmod(_track_offset[side] + (forward - side * yaw_rate * 1.1) * dt / _model.scale.z, straight * 2.0)
		var links := t.get_children()
		var top_y: float = t.get_meta("top_y", 0.71)
		var bottom_y: float = t.get_meta("bottom_y", 0.19)
		var spacing := straight * 2.0 / links.size()
		for i in links.size():
			var u := fposmod(i * spacing + _track_offset[side], straight * 2.0)
			var link := links[i] as Node3D
			# Top run moves toward the front (−z) when driving forward; the bottom run comes back.
			if u < straight:
				link.position = Vector3(link.position.x, top_y, straight * 0.5 - u)
			else:
				link.position = Vector3(link.position.x, bottom_y, -straight * 0.5 + (u - straight))
	_recoil = move_toward(_recoil, 0.0, dt * 3.5)
	if _barrel:
		_barrel.position.z = _recoil * 0.45
		_barrel.rotation.x = launcher_pitch * LAUNCHER_RAISE_RAD
	if _launcher:
		_launcher.rotation.x = launcher_pitch * LAUNCHER_RAISE_RAD + _recoil * 0.12


## Where its sounds come from: its spot on the map at its height (a world point, `Audio.play`).
func sound_at() -> Vector3:
	return MapWorld.to_3d(x, z, altitude)


func _sync_visual() -> void:
	var y := altitude - _sink_px / MapWorld.PX_PER_WORLD - lift_drop()
	if kind != "helicopter" and world.water_level(x, z) > 0:
		# Floating or wading, and from that height down as it sinks: the original lowers the hull by the depth sunk
		# (`sub_410AB0` adds the object's height to the sinking hull, not to the wave ring round it).
		y = TerrainView.WATER_Y + 0.05 - _sink_px / MapWorld.PX_PER_WORLD
	position = MapWorld.to_3d(x + net_offset.x, z + net_offset.y, y)
	rotation = Vector3(0, -(heading + net_offset.z), 0)
	_sync_lift_clip()
	if kind == "helicopter" and altitude > 0.0:
		# Bank into turns and pitch with speed, purely cosmetic.
		var fwd_speed := _heli_vel.dot(Vector2(sin(heading), cos(heading)))
		rotation.x = -clampf(fwd_speed * 0.03, -0.25, 0.25)
		rotation.z = clampf(_heli_yaw_rate * 0.25, -0.35, 0.35)
	elif kind != "helicopter":
		rotation.x = -clampf(drive_speed * 0.004, -0.04, 0.04)
	if _turret and not _wrecked_visual:
		_turret.rotation.y = -turret_yaw
	if _rotor and not _wrecked_visual:
		_rotor.rotation.y = _rotor_angle
		if rotor_unfold != _shown_unfold:
			_shown_unfold = rotor_unfold
			Models.set_rotor_unfold(_rotor, rotor_unfold)
	if _rotor and _blur_mat:
		var alpha := clampf((_rotor_speed - 1.5) / 2.5, 0.0, 0.32)
		if _blur_mat.albedo_color.a != alpha:  # the material may be shared: writing the same value would change nothing
			_blur_mat.albedo_color.a = alpha
	if kind == "jeep" and tire_inflation != _shown_floats and not _wrecked_visual:
		_shown_floats = tire_inflation
		Models.set_floats(_model, tire_inflation)
	var dl := 0 if health >= max_health * 0.5 else (1 if health >= max_health * 0.25 else 2)
	if dl > _damage_level and not is_destroyed():
		_add_battle_damage(dl)
	if is_destroyed() and not _wrecked_visual:
		_flashing = false
		_make_wreck_visual()
	if _wrecked_visual and not _wreck_debris and not drowned and altitude <= 0.0 and Time.get_ticks_msec() - _wrecked_at_ms >= int(WRECK_HOLD_SEC * 1000.0):
		_show_wreck_debris()
	elif not is_destroyed():
		# Hit: the whole hull flashes yellow for 10 ticks (the original swaps team cels to yellow).
		var flash := hit_age < HIT_FLASH_SEC
		if flash != _flashing:
			_flashing = flash
			for c in _model.find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				if mi.name != "Blur":
					mi.material_override = _flash_material() if flash else (Models._lamp_mat if mi.name == "Lamps" else null)


var _wrecked_visual := false
## When the burnt hull went up (ms), and whether the flat wreck has replaced it (`_show_wreck_debris`).
var _wrecked_at_ms := 0
var _wreck_debris := false
## Seconds of wreck smoke left.
var _smoke_left := 14.0


## The burnt hull, for the 8 ticks before the wreck proper replaces it (`_show_wreck_debris`), the whole fall of a
## shot-down helicopter and a sinking: charred finish (darkened, not flat black, so the shapes still read), sagging
## hull, turret knocked askew, rotor blades drooped.
func _make_wreck_visual() -> void:
	_wrecked_visual = true
	for c in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.name == "Blur":
			mi.visible = false
			continue
		mi.material_override = _wreck_material()
	_model.scale *= Vector3(1.0, 0.78, 1.0)
	_model.rotation = Vector3(randf_range(-0.08, 0.08), 0, randf_range(-0.1, 0.1))
	if _turret:
		_turret.rotation.y += randf_range(0.6, 1.4)
		_turret.rotation.z = randf_range(-0.25, 0.25)
		_turret.position += Vector3(randf_range(-0.3, 0.3), -0.1, randf_range(-0.3, 0.3))
	if _rotor:
		_rotor.rotation = Vector3(0.25, randf() * TAU, -0.2)
		_rotor.position.y -= 0.3
	_wrecked_at_ms = Time.get_ticks_msec()


## `sub_41B230`: 8 ticks after it went up (a shot-down helicopter: once it has hit the ground) the burnt hull gives
## way to the wreck proper, a burn mark with the twisted pieces lying flat on it (`Models.vehicle_wreck`).
func _show_wreck_debris() -> void:
	_wreck_debris = true
	_model.visible = false
	var mi := MeshInstance3D.new()
	mi.name = "Wreck"
	mi.mesh = Models.vehicle_wreck(kind, team)
	mi.scale = Vector3.ONE * Models.VEHICLE_SCALE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Soot and scorch patches on the hull (and, when badly hurt, more of them and a scorched turret).
func _add_battle_damage(level: int) -> void:
	_damage_level = level
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name) + level
	var k := MeshKit.new()
	var fp: Array = FOOTPRINT[kind].map(func(e: float) -> float: return e / _model.scale.x)  # into the model's units
	var top: float = _model.get_meta("deck", 1.0) + 0.02
	for i in (3 if level == 1 else 4):
		var p := Vector3(rng.randf_range(-0.8, 0.8) * float(fp[2]), top, rng.randf_range(-0.8, 0.8) * float(fp[0]))
		k.blob(p, Vector3(rng.randf_range(0.2, 0.38), 0.03, rng.randf_range(0.18, 0.32)), Color(0.12, 0.11, 0.1), rng.randi(), 0.35)
	if level == 2:
		for i in 3:
			var p := Vector3(rng.randf_range(-1, 1) * float(fp[2]), top + 0.03, rng.randf_range(-1, 1) * float(fp[0]))
			k.box(p, Vector3(0.14, 0.05, 0.1), Color(0.55, 0.22, 0.08), Basis(Vector3.UP, rng.randf() * TAU))  # rust/burn
	var mi := k.instance("Damage%d" % level)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(mi)
	if level == 2 and _turret:
		var t := MeshKit.new()
		t.blob(Vector3(0.2, 0.5, 0.1), Vector3(0.35, 0.04, 0.3), Color(0.12, 0.11, 0.1), rng.randi(), 0.35)
		_turret.add_child(t.instance("TurretScorch"))


static var _flash_mat: StandardMaterial3D


var _lift_clip: ShaderMaterial
var _lift_clipped := false


## While the vehicle rides the bunker lift (up or down), clip it to the shaft opening round it, like the original's
## pit: nothing hangs over the ground round the pad until it is all the way up. And to the gap between the hatch's
## halves, which the original draws over the vehicle: nothing tall stands up through a half sliding across it.
func _sync_lift_clip() -> void:
	var riding := on_lift()
	if riding:
		if _lift_clip == null:
			_lift_clip = ShaderMaterial.new()
			_lift_clip.shader = preload("res://shaders/lift_clip.gdshader")
		var h := Models.SHAFT_HALF
		var gap := clampf(hatch_slide_px() / MapWorld.PX_PER_WORLD, 0.0, h)
		_lift_clip.set_shader_parameter("clip_rect", Vector4(position.x - gap, position.z - h, position.x + gap, position.z + h))
	if riding == _lift_clipped:
		return
	_lift_clipped = riding
	for c in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.name == "Blur":
			mi.visible = not riding
		else:
			mi.material_override = _lift_clip if riding else (Models._lamp_mat if mi.name == "Lamps" else null)


static var _lift_clip_kept: ShaderMaterial


## Makes the hit flash's material (at the start of a match): a material builds its shader the first time it is used,
## which stalls that frame. The same for the lift's clip (`_sync_lift_clip`), whose shader took 13 ms on the first
## ride up of a session; one material keeps it.
static func prepare_materials() -> void:
	_flash_material().get_rid()
	if _lift_clip_kept == null:
		_lift_clip_kept = ShaderMaterial.new()
		_lift_clip_kept.shader = preload("res://shaders/lift_clip.gdshader")
		_lift_clip_kept.get_rid()


static func _flash_material() -> StandardMaterial3D:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.albedo_color = Color(1.0, 0.86, 0.1)
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color(1.0, 0.75, 0.0)
		_flash_mat.emission_energy_multiplier = 0.8
	return _flash_mat


static var _wreck_mat: StandardMaterial3D


static func _wreck_material() -> StandardMaterial3D:
	if _wreck_mat == null:
		# Multiplies the part's own vertex colours down to soot, keeping light/dark faces visible.
		_wreck_mat = MeshKit.material().duplicate() as StandardMaterial3D
		_wreck_mat.albedo_color = Color(0.32, 0.28, 0.25)
		_wreck_mat.roughness = 1.0
	return _wreck_mat


# ── network state ─────────────────────────────────────────────────────────────


func get_state() -> Dictionary:
	return {
		"k": kind, "t": team, "id": deploy_id,
		"p": Vector4(x, z, heading, altitude), "tu": turret_yaw, "v": vel, "ds": drive_speed,
		"h": health, "f": fuel, "a": ammo, "a2": ammo2, "sk": _sink_px, "sw": _skim_frame if skimming else -1.0, "rs": _rotor_speed,
		"fl": carrying_flag, "ti": tires_inflated, "hm": heli_missiles, "dr": drowned, "hy": _heli_yaw_rate, "lw": lowering, "ri": rising, "le": leaving,
		"lp": launcher_pitch, "fo": carrying_own_flag,
		# What a guest needs besides to carry its own vehicle on from here (`set_state`): the helicopter's eased
		# velocity and hover drift (`v` is only what it moved last tick), and how far the jeep's floats have filled.
		"hv": _heli_vel, "hd": _heli_drift, "tn": tire_inflation,
		# The rotor's turn and fold, so a guest sees the blades unfold, and stop along the body before they fold.
		"ra": _rotor_angle, "uf": rotor_unfold,
	}


## The host's word on this vehicle, shown: a guest's picture of a vehicle it doesn't drive itself (the host's, a
## wreck, its own on the lift). One the guest was driving ahead until now eases back to where the host has it.
##
## Snapshots come every other tick, and unevenly on a poor line; a vehicle shown only where each one puts it moves in
## jerks. So it is drawn where it will have got to `ahead` ticks after the snapshot (taken at the host's tick
## `host_tick`), going on at the speed and turn it had: the same snapshot shown again a tick later carries it a tick
## further, and the next one finds it about where it left it. A wreck stays put: the host lets it fall and roll out.
func apply_state(s: Dictionary, dt: float, host_tick: int = -1, ahead: float = 0.0) -> void:
	var p: Vector4 = s["p"]
	var jumped := Vector2(p.x - x, p.y - z).length() > MapWorld.TILE * 2.0
	var was := Vector3(x, z, heading)
	if host_tick != _net_tick:
		var ticks := host_tick - _net_tick
		_net_turn = angle_difference(_net_heading, p.z) / ticks if _net_tick >= 0 and ticks > 0 and not jumped else 0.0
		_net_tick = host_tick
		_net_heading = p.z
	set_state(s)
	# The blades where the host has them, carried on like the rest (not in `set_state`: a guest flying its own
	# helicopter keeps turning its own, which a round trip's jump back would only make flicker).
	_rotor_angle = fposmod(float(s.get("ra", _rotor_angle)) + _rotor_speed / 64.0 * TAU * ahead, TAU)
	if ahead > 0.0 and not is_destroyed():
		if rising > 0.0:
			rising = maxf(0.0, rising - ahead * dt)
			if rising == 0.0:
				leaving = LEAVE_TICKS.get(kind, 0)  # (the host hasn't said so yet: not under its controls)
		elif lowering > 0.0:
			lowering = maxf(0.0, lowering - ahead * dt)
		else:
			x += vel.x * ahead * dt
			z += vel.y * ahead * dt
			heading += _net_turn * ahead
	if predicting and not jumped:
		net_offset += Vector3(was.x - x, was.y - z, angle_difference(heading, was.z))
	elif jumped:
		net_offset = Vector3.ZERO
	predicting = false
	ease_net_offset(dt)
	show_state(dt)
	if jumped:
		reset_physics_interpolation()  # a late snapshot: snap, don't slide across the gap


## Takes the host's state and draws nothing: `apply_state` shows it as it is, a guest's own vehicle plays its
## unanswered inputs on top first (`Game._predict_own`).
func set_state(s: Dictionary) -> void:
	var p: Vector4 = s["p"]
	x = p.x
	z = p.y
	heading = p.z
	altitude = p.w
	turret_yaw = s["tu"]
	vel = s["v"]
	horizontal_speed = vel.length()
	drive_speed = s["ds"]
	_sink_px = s["sk"]
	skimming = float(s.get("sw", -1.0)) >= 0.0
	_skim_frame = maxf(float(s.get("sw", -1.0)), 0.0)
	_rotor_speed = s["rs"]
	rotor_unfold = s.get("uf", 1.0)
	_heli_yaw_rate = s["hy"]
	lowering = s.get("lw", 0.0)
	rising = s.get("ri", 0.0)
	leaving = s.get("le", 0)
	launcher_pitch = s.get("lp", 0.0)
	_heli_vel = s.get("hv", vel)
	_heli_drift = s.get("hd", Vector2.ZERO)
	carrying_flag = s["fl"]
	carrying_own_flag = s.get("fo", false)
	tires_inflated = s["ti"]
	tire_inflation = s.get("tn", 1.0 if tires_inflated else 0.0)
	heli_missiles = s["hm"]
	drowned = s["dr"]
	fuel = s["f"]
	ammo = s["a"]
	ammo2 = s["a2"]
	if s["h"] < health:
		hit_age = 0.0
		hit.emit(health - s["h"])
	health = s["h"]


## Draws the vehicle where its state now puts it, a tick on: rotors, recoil when the host fired, wheels and tracks.
func show_state(dt: float) -> void:
	hit_age += dt
	_turn_rotors(dt * 60.0)
	if not is_destroyed():
		if ammo < _anim_ammo and kind in ["tank", "asv"]:
			_recoil = 1.0  # the host fired: kick the barrel here too
		_animate_parts(dt)
	_sync_visual()


## Lets a correction's offset die away: most of it gone in a sixth of a second.
func ease_net_offset(dt: float) -> void:
	if net_offset == Vector3.ZERO:
		return
	net_offset *= exp(-NET_OFFSET_EASE * dt)
	if absf(net_offset.x) + absf(net_offset.y) < 0.002 and absf(net_offset.z) < 0.001:
		net_offset = Vector3.ZERO


const NET_OFFSET_EASE := 12.0
