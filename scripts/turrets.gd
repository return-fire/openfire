## Map turrets (`updateEnemyMissiles`, original AI `0x4189A0`): wake when an enemy is on screen, track, fire missiles.
## Each shot (`sub_418C00`) first fires a TRACER (weapon 3, `sub_433FF0`): an instant ray along the gun's current yaw
## and pitch, 16 swept steps of 32 px from the muzzle, that ends at the first step touching anything. A step that
## touches a map cell of the turret's own team (`sub_4341C0`) cancels the missile and retries after 30 ticks;
## anything else (an enemy or neutral cell, any vehicle, another tower's gun object: `sub_434160`), the ground or
## the end of the ray lets the missile (weapon 4) go, next shot after 60 ticks. The missile is an ordinary round
## (`sub_433ED0` / `sub_433F60`): it damages every structure it meets, its own side's included. So friendly fire
## happens where the tracer can't see it: past a target that drives on (the ray stopped at the vehicle), and on the
## guns of the side's own intact towers (objects, never a veto).
class_name Turrets
extends Node3D

const RANGE := 6.0 * MapWorld.TILE
## `sub_418C00`: next shot 60 ticks after a missile, 30 after the tracer met the turret's own side.
const FIRE_INTERVAL := 1.0
const TRACER_RETRY := 0.5
## `sub_433FF0`: (speed 0x60000 × life 0x5A) >> 21 = 16 moves of the 32 px vector (0, −0x200000, 0).
const TRACER_STEPS := 16
const TRACER_STEP := 32.0 / 8.0
## Points tested along each swept step (the tracer's volume `0x444AA0` is swept, type 4, `sub_414D20`).
## `sub_4187C0`: (0, −15, 24.5) px; the large tower's gun 29.5 px (see `Models.LARGE_TOWER_LIFT`).
const MUZZLE_Y := 24.5 / 8.0
const MUZZLE_REACH := 15.0 / 8.0
const AIM_SPEED := 1.18
const PITCH_MAX := deg_to_rad(33.75)
const WAKE_MAX := 4.25
const OFFSCREEN_RESET := 5.0
## Same 40×30 wu "on screen" box the remake uses for troops, drones and turrets.
const SCREEN_HALF := Vector2(40, 30)

var world: MapWorld
var projectiles: Projectiles
var vehicles: Array = []
## Wrecks (they stop the tracer like any object), and whether a drone is at a point (`Hazards.drone_at`).
var wrecks: Array = []
var drone_at: Callable
## Whether a tracer move (from, to) meets a soldier (`Troops.round_meets`) or a flag lying free
## (`Game.flag_meets_round`): objects too, so they let the gun fire.
var troops_meet: Callable
var flag_meets: Callable
var _turrets: Array[Turret] = []


## One map turret: where it is and whose, its aim, and its timers and counts.
class Turret:
	var cell: Vector2i
	var owner: int
	var pos: Vector2
	var head: Node3D
	var muzzle_y: float
	var yaw := 0.0
	var pitch := 0.0
	var cooldown := 0.0
	var wake := INF  # seconds to waking; INF asleep
	var offscreen := 0.0
	var kick := 0.0  # recoil, 1 just fired, easing to 0
	var rest := Vector3.INF  # the head's resting position, kept from its first recoil
	var vetoes := 0  # shots its tracer held back
	var missiles := 0  # missiles fired
var _pitch_speed := Projectiles.units_per_tick_to_rad_per_sec(2621)
## Turret indices by coarse square (BUCKET wu), to find the turrets a vehicle could wake without testing them all.
const BUCKET := 32.0
var _buckets := {}  # Vector2i → Array[int]
## Turrets whose wake has started (wake != INF): they run every tick until they go back to sleep.
var _awake := {}
var _by_cell := {}  # Vector2i → turret index


func setup(p_world: MapWorld, p_projectiles: Projectiles) -> void:
	world = p_world
	projectiles = p_projectiles
	for cell in world.turrets:
		var team := world.cell_owner(cell.x, cell.y)
		var c := world.cell_center(cell.x, cell.y)
		var lift := Models.LARGE_TOWER_LIFT if world.tile_info(cell.x, cell.y).get("shape") == "BNO_LARGE_TOWER" else 0.0
		var head := Models.turret_head(team)
		head.position = MapWorld.to_3d(c.x, c.y, Models.TURRET_HEAD_Y + lift)
		add_child(head)
		var yaw := randf() * TAU
		_by_cell[cell] = _turrets.size()
		var b := Vector2i(floori(c.x / BUCKET), floori(c.y / BUCKET))
		if not _buckets.has(b):
			_buckets[b] = [] as Array[int]
		(_buckets[b] as Array[int]).append(_turrets.size())
		var t := Turret.new()
		t.cell = cell
		t.owner = team
		t.pos = c
		t.yaw = yaw
		t.head = head
		t.muzzle_y = MUZZLE_Y + lift
		_turrets.append(t)
		head.rotation.y = -yaw
	world.cell_changed.connect(_on_cell_changed)


func _on_cell_changed(col: int, row: int) -> void:
	var i: int = _by_cell.get(Vector2i(col, row), -1)
	if i >= 0 and i < _turrets.size():
		match world.cell_stage(col, row):
			MapWorld.Stage.DAMAGED, MapWorld.Stage.DESTROYED:
				# The gun head is blown off; the damaged base model shows the empty socket.
				(_turrets[i].head as Node3D).visible = false


## Online client: aim comes from host snapshots.
var remote := false
## Ceasefire (`Game.ceasefire_sec`): every turret holds fire.
var truce := false


## Only turrets that are awake, or that some vehicle is close enough to wake, are run, in index order as before (the
## wake draws and missiles come in the same order). The rest are asleep with nothing in sight: running them would only
## add to `offscreen`, which a sleeping turret never reads, and to a cooldown that has been 0 since it fell asleep (it
## sleeps 5 s after losing sight, and a cooldown is at most 1 s).
func _physics_process(dt: float) -> void:
	if remote or truce:
		return
	var todo: Array = _awake.keys()
	var reach := SCREEN_HALF + Vector2.ONE  # a little over, so rounding at the box's edge never drops one
	for v in vehicles:
		var veh := v as Vehicle
		if veh == null or veh.is_destroyed():
			continue
		for by in range(floori((veh.z - reach.y) / BUCKET), floori((veh.z + reach.y) / BUCKET) + 1):
			for bx in range(floori((veh.x - reach.x) / BUCKET), floori((veh.x + reach.x) / BUCKET) + 1):
				var near = _buckets.get(Vector2i(bx, by))
				if near != null:
					todo.append_array(near)
	if todo.is_empty():
		return
	todo.sort()
	var last := -1
	for i: int in todo:
		if i == last or i >= _turrets.size():  # tests empty `_turrets` to switch the guns off
			continue
		last = i
		var t := _turrets[i]
		_think(t, dt)
		if t.wake == INF:
			_awake.erase(i)
		else:
			_awake[i] = true


## One turret's tick: sight, wake, aim and fire.
func _think(t: Turret, dt: float) -> void:
	var cell: Vector2i = t.cell
	if world.cell_stage(cell.x, cell.y) != MapWorld.Stage.INTACT:
		return
	t.cooldown = maxf(0.0, t.cooldown - dt)
	var pos: Vector2 = t.pos
	var seen := false
	for v in vehicles:
		var veh := v as Vehicle
		if veh and not veh.is_destroyed() and veh.team != t.owner and absf(veh.x - pos.x) <= SCREEN_HALF.x and absf(veh.z - pos.y) <= SCREEN_HALF.y:
			seen = true
	t.offscreen = 0.0 if seen else t.offscreen + dt
	if t.offscreen >= OFFSCREEN_RESET:
		t.wake = INF
	if not seen and t.wake == INF:
		return
	if t.wake == INF:
		t.wake = randf() * WAKE_MAX
	if t.wake > 0.0:
		t.wake -= dt
		return
	var target: Vehicle = null
	var best := INF
	for v in vehicles:
		var veh := v as Vehicle
		if veh == null or veh.is_destroyed() or veh.team == t.owner:
			continue
		var d := pos.distance_to(Vector2(veh.x, veh.z))
		if d <= RANGE and d < best:
			best = d
			target = veh
	if target == null:
		return
	var desired := atan2(target.x - pos.x, target.z - pos.y)
	var delta := angle_difference(t.yaw, desired)
	var max_turn := AIM_SPEED * dt
	var on_target := absf(delta) <= max_turn
	t.yaw = desired if on_target else t.yaw + signf(delta) * max_turn
	# Original 0x4189A0: the launcher only tilts toward the target while the yaw is on it, otherwise it eases
	# back to level. A target that keeps the turret swinging gets shots fired level, at launcher height, which
	# fly over ground vehicles: that is what makes fast driving dodge them.
	var target_y := target.altitude if target.kind == "helicopter" else 0.0
	var want_pitch := clampf(atan2(target_y - t.muzzle_y, best), -PITCH_MAX, PITCH_MAX) if on_target else 0.0
	t.pitch = move_toward(t.pitch, want_pitch, _pitch_speed * dt)
	var head: Node3D = t.head
	head.rotation.y = -t.yaw
	t.kick = move_toward(t.kick, 0.0, dt * 4.0)
	# Recoil: the head jolts back along its barrels.
	var yaw_now: float = t.yaw
	var kick: float = t.kick
	var back := Vector3(sin(-yaw_now), 0, cos(-yaw_now)) * kick * 0.35
	if t.rest == Vector3.INF:
		t.rest = head.position
	head.position = t.rest
	head.position += back
	if on_target and t.cooldown <= 0.0:
		var dir := Vector2(sin(t.yaw), cos(t.yaw))
		var pitch: float = t.pitch
		var o := pos + dir * cos(pitch) * MUZZLE_REACH
		var oy: float = t.muzzle_y + sin(pitch) * MUZZLE_REACH
		if tracer_blocked(t, Vector3(o.x, oy, o.y), Vector3(dir.x * cos(pitch), sin(pitch), dir.y * cos(pitch))):
			t.cooldown = TRACER_RETRY
			t.vetoes += 1
			return
		t.cooldown = FIRE_INTERVAL
		t.missiles += 1
		projectiles.spawn({"weapon": "turretMissile", "origin": Vector3(o.x, oy, o.y), "dir": dir, "pitch": pitch, "team": t.owner, "ignore_cell": cell})
		projectiles.fx.muzzle_flash(MapWorld.to_3d(o.x, o.y, oy))
		t.kick = 1.0


## The tracer (weapon 3, `sub_418C00`, class `0x453550`): 16 moves of 32 px along the gun's yaw and pitch, each tested
## like a round's (`MapWorld.round_hits_all` for cells along the move, objects at its end). A move that meets a cell of
## the gun's own side (team bits (cell >> 14) & 3, `sub_4341C0`: walls, buildings, depots, damaged or inactive towers)
## holds the shot (retry in 30 ticks), even if it met something else in the same move. Anything else met first lets it
## fire: an enemy or neutral cell, any object (vehicles of both sides, since the own-vehicle test in `sub_434160` can
## never match; wrecks, drones, soldiers, a flag lying free, other active guns, whose intact tower cell stands for
## them). The tracer's volume (class 4, mask 0x43) meets all of those. So does reaching the end or going below
## ground. Its own tower is skipped (`sub_433F60`).
func tracer_blocked(t: Turret, origin: Vector3, dir: Vector3) -> bool:
	var own_team: int = t.owner
	var p := origin
	for step in TRACER_STEPS:
		var q := origin + dir * TRACER_STEP * (step + 1)
		var own := false
		var other := false
		for hit in world.round_hits_all(p, q, t.cell):
			var cell: Vector2i = hit["cell"]
			var gun: bool = world.tile_info(cell.x, cell.y).get("item") == "turret" and world.cell_stage(cell.x, cell.y) == MapWorld.Stage.INTACT
			if not gun and own_team >= 0 and world.cell_owner(cell.x, cell.y) == own_team:
				own = true
			else:
				other = true
		for v in vehicles + wrecks:
			if v and Projectiles.round_meets_vehicle(p, q, v as Vehicle):
				other = true
		if drone_at.is_valid() and drone_at.call(q):
			other = true
		if (troops_meet.is_valid() and troops_meet.call(p, q)) or (flag_meets.is_valid() and flag_meets.call(p, q)):
			other = true
		if own:
			return true
		if other or q.y < 0.0:
			return false
		p = q
	return false


## Yaws quantised to one byte each (1.4° steps) to keep snapshots inside one packet.
func export_state() -> PackedByteArray:
	var out := PackedByteArray()
	for t in _turrets:
		out.append(int(round(wrapf(t.yaw, 0.0, TAU) / TAU * 255.0)) % 256)
	return out


func apply_state(yaws: PackedByteArray) -> void:
	for i in mini(yaws.size(), _turrets.size()):
		var yaw := yaws[i] / 255.0 * TAU
		_turrets[i].yaw = yaw
		var head: Node3D = _turrets[i].head
		head.rotation.y = lerp_angle(head.rotation.y, -yaw, 0.5)


## Intact enemy turrets (of `v`'s opponents) within a box round it: the drone spawn rule.
func enemy_turrets_near(v: Vehicle, half: Vector2) -> int:
	var n := 0
	for t in _turrets:
		var cell: Vector2i = t.cell
		if t.owner == v.team or world.cell_stage(cell.x, cell.y) != MapWorld.Stage.INTACT:
			continue
		var p: Vector2 = t.pos
		if absf(p.x - v.x) <= half.x and absf(p.y - v.z) <= half.y:
			n += 1
	return n
