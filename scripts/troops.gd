## Foot soldiers (original MAN, `0x449390`): they pour out of a building the moment a hit leaves it 1 point (its
## damaged stage, `sub_4377F0` → `sub_405210`; a hit that takes it from 2 or more straight to 0 lets nobody out), run
## from the nearest player vehicle, stop to lob grenades back when cornered or at the end of a run, swim across water,
## and die to any hit or any vehicle (or wreck) that touches them (MANCRUSH, a flattened little man and a splat).
##
## Out of a building (`sub_405210`, then his first think `sub_404CF0`): each man starts somewhere in the north-west
## quarter of the building's first volume, facing within 4/64 of a turn of north, and walks out 4 px at a time that way,
## through anything, until no cell's volume holds him. If he then stands in another man, he takes the first of eight
## spots round that man that is clear (`0x449330`); in anything else, or with no spot clear, he is gone. A prison's men
## are the other side's (its class's bit 0x8000).
##
## Think chain (`sub_404BE0` → `off_449320`), a tick at a time, a think that hands over running the next at once
## (`sub_404340`): every 30–119 ticks a man picks the nearest player vehicle of either team. Beyond 256 px he stands
## (`sub_4045D0`); within it he runs AWAY from it (`sub_404610`: heading = angle to it + half a turn, plus rand(5)−2
## steps of 1/64 turn on the run's first tick only). Blocked, he sidesteps by what stopped him (`_run`), and he faces
## the last way he tried. He only throws standing still, and only at an enemy, on land, with grenades left: (a)
## cornered, when he could not move this tick, his arm is all the way up (`_tick_frame`) and it is under 96 px; (b)
## when the run's time is up, one time in three, at 65–95 px. A throw (`sub_404AB0`) waits for the arm to come back
## down to frame 6, then takes the grenade: out of reach by then (over 96 px), it is lost; else he lobs it at the
## vehicle ± rand(d/4) − rand(d/4) px on each axis (`sub_434AA0`). Then he stands 120 + rand(60) ticks (`sub_404BB0`)
## before thinking again. Distances are the original's: whole px, rounded down (`sub_4270B0`).
##
## What stops him (`_meet`): his box (it never turns) against every cell volume that reaches his height, whatever its
## kind (so a planter's bed, a depot's pad, a closed gate's 64 px sensor and a bridge's deck too), other men and an open
## gate's leaves. A vehicle or a wreck kills him instead; a loose flag lets him by.
class_name Troops
extends Node3D

## A sound where it happens (a world point, `Audio.play`).
signal sfx(name: String, at: Vector3)
## A soldier was run over by a vehicle of `team`.
signal crushed(team: int)
## Where a soldier was run over (ground level), for the blood (`Fx.blood`).
signal run_over(at: Vector3)

## Soldiers per building kind, [min, max] (the class's +12 nibbles: n to 2n − 1, `sub_405210`).
const COUNT := {"buildingBarracks": [4, 7], "buildingGeneral": [2, 3], "buildingHospital": [5, 9], "buildingPrison": [3, 5]}
## The original PRISON (class 15, map bytes 160 and 200, filed here under guard towers): its men are the other side's.
const PRISON_SHAPE_COUNT := [4, 7]
const SPEED := 1.5
const RADIUS := 0.55
## The MAN's volume (`0x449140`; swimming `0x449100`, 7 px high): a box that never turns with him (`sub_414790` meets
## two boxes as they lie), ±2 px across and from 1.5 px north of his feet to 0.05 px south, 2 px high. Round his feet
## in wu, x east and z north.
const MAN_LO := Vector2(-2.0, -0.05) / MapWorld.PX_PER_WORLD
const MAN_HI := Vector2(2.0, 1.5) / MapWorld.PX_PER_WORLD
const MAN_TOP := 2.0
const SWIM_TOP := 7.0
## Where a man who comes out standing in another one is tried, round that one (`0x449330`, px, y south).
const PLACE_PX: Array[Vector2] = [Vector2(-4, 0), Vector2(4, 0), Vector2(-4, -3), Vector2(4, -3), Vector2(0, -3),
	Vector2(-4, 1), Vector2(4, 1), Vector2(0, 1)]
## His steps out of a building (`sub_404CF0`: four of his run's unit steps). The original takes as many as it needs;
## past the map's edge there is nothing to meet, so OUT_STEPS (more than the map is long) is only a guard.
const OUT_STEP_PX := 4.0
const OUT_STEPS := 2048
## The run: within 256 px of a vehicle; throws at under 96 px (`sub_404610`), and over 64 at the end of a run
## (`dword_449318`).
const SIGHT_PX := 256
const THROW_PX := 96
const THROW_MIN_PX := 64
## 1/64 turn (0x10000 of 0x400000).
const AIM_STEP := TAU / 64.0
## His frame (16.16) moves 0x3333 a tick (`dword_4492FC`) by his pose (`sub_404340`): 0 running, round 0–6; 1
## standing, up to 9 (the arm raised) and held there; 2 throwing, back to 6; 3 swimming, round 10–18; 4 treading
## water, round 18–20. 0x3333 is a hair under 0.2, so 6 → 9 and 9 → 6 take 16 ticks.
const FRAME_STEP := 0x3333
const F6 := 0x60000
const F9 := 0x90000
const F10 := 0xA0000
const F18 := 0x120000
const F20 := 0x140000
enum Pose { RUN, STAND, THROW, SWIM, TREAD }
const GRENADE_BAG := [0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4]
const DEATH_SHOW := 0.7
const OFFSCREEN_DESPAWN := 2.0
const SCREEN_HALF := Vector2(40, 30)

var world: MapWorld
var projectiles: Projectiles
var vehicles: Array = []
## Wrecks still lying where they fell (`Game`): a man who touches one dies as under a vehicle (it is still one,
## `sub_4044F0`), but nobody is credited.
var wrecks: Array = []
## Online client: soldiers come from host snapshots.
var remote := false
var _troops: Array[Dictionary] = []
var _spawned := {}  # cell index → true, so a building only empties once
## Buildings whose men are still inside, [col, row, team, how many]: they come out on the troops' next tick (`_let_out`).
var _inside: Array = []
var _next_id := 0
## The soldiers' clock, in ticks (the original's `dword_45FE20`): their thinks wait for it.
var _now := 0
static var _meshes := {}


func setup(p_world: MapWorld, p_projectiles: Projectiles) -> void:
	world = p_world
	projectiles = p_projectiles
	world.cell_changed.connect(_on_cell_changed)
	projectiles.impact.connect(_on_impact)
	projectiles.blast_tick.connect(_on_blast)


func _on_cell_changed(col: int, row: int) -> void:
	if remote or world.cell_stage(col, row) != MapWorld.Stage.DAMAGED:
		return
	var i := world.idx(col, row)
	if _spawned.has(i):
		return
	_spawned[i] = true
	var t := world.tile_info(col, row)
	var range_: Array = COUNT.get(t.get("item"), [])
	var team := world.cell_owner(col, row)
	if str(t.get("shape", "")).begins_with("BNO_PRISON"):
		range_ = PRISON_SHAPE_COUNT
		team = 1 - team
	if range_.is_empty():
		return
	_inside.append([col, row, team, randi_range(range_[0], range_[1])])


## The men of the buildings hit since the last tick come out. The original makes them inside the building in the hit
## (`sub_405210`) and each walks out on his first think, a tick later (`sub_404CF0`): so the shot that lets them out
## has burst before any of them stands outside.
func _let_out() -> void:
	var waiting := _inside
	_inside = []
	for b: Array in waiting:
		_pour_out(b[0], b[1], b[2], b[3])


## `sub_405210`: each man somewhere in the north-west quarter of the building's first volume (x from its west edge on
## for half its width, y from its centre line up to its north edge, in whole px), then out of it (`_come_out`).
func _pour_out(col: int, row: int, team: int, n: int) -> void:
	var vols := VolumeDb.shape(world.stage_shape_at(col, row, MapWorld.Stage.INTACT))
	var c := world.cell_center(col, row)
	for k in n:
		var p := c
		if not vols.is_empty():
			var v: Dictionary = vols[0]
			var off: Vector2 = v["off"] * MapWorld.PX_PER_WORLD  # px, x east, z north
			var west := float(v["lo"].x) * MapWorld.PX_PER_WORLD
			var width := int((float(v["hi"].x) - float(v["lo"].x)) * MapWorld.PX_PER_WORLD) >> 1
			var north := float(v["hi"].y) * MapWorld.PX_PER_WORLD  # the box's north edge (its y south's min, negated)
			var x := west + (randi() % width if width > 0 else 0)
			var up := int(north * 65536.0)
			var y := float((randi() % up if up > 0 else 0) >> 16)
			p = c + (off + Vector2(x, y)) / MapWorld.PX_PER_WORLD
		var t := _spawn(p, team, (randi() % 8 - 4) * AIM_STEP)
		if not _come_out(t):
			(t["node"] as Node).queue_free()
			_troops.erase(t)


## `sub_404CF0`, a man's first think: standing in a cell's volume, he walks out along his heading 4 px at a time,
## nothing stopping him (his flag 0x1000000), until he stands in none. Standing in another man there, he goes to the
## first of `PLACE_PX` round him that is clear; standing in anything else, or with no spot clear, he is gone (false).
func _come_out(t: Dictionary) -> bool:
	var met := _meet(t, t["pos"], MAN_TOP)
	if met.has("cell"):
		var q := float(_units(t["heading"]) >> 16) * AIM_STEP
		var out := Vector2(sin(q), cos(q)) * OUT_STEP_PX / MapWorld.PX_PER_WORLD
		for i in OUT_STEPS:
			t["pos"] += out
			met = _meet(t, t["pos"], MAN_TOP, true)
			if not met["cell"]:
				break
		met = met["object"]
	if not met.has("object"):
		return true
	if not met.has("man"):
		return false
	for o in PLACE_PX:
		var p: Vector2 = met["object"] + Vector2(o.x, -o.y) / MapWorld.PX_PER_WORLD
		if _meet(t, p, MAN_TOP).is_empty():
			t["pos"] = p
			return true
	return false


func _spawn(p: Vector2, team: int, heading: float) -> Dictionary:
	_next_id += 1
	var node := _make_soldier(team)
	add_child(node)
	var t := {
		"id": _next_id, "pos": p, "heading": heading, "team": team, "state": "walk",
		"mode": "rethink", "until": 0, "target": null, "offset": 0.0, "frame": F6, "pose": Pose.RUN,
		"grenades": GRENADE_BAG[randi() % GRENADE_BAG.size()],
		"death": 0.0, "offscreen": 0.0, "anim": randf() * TAU, "node": node,
	}
	_troops.append(t)
	return t


func _physics_process(dt: float) -> void:
	if remote:
		_animate_all(dt)
		return
	_now += 1
	_let_out()
	for i in range(_troops.size() - 1, -1, -1):
		var t := _troops[i]
		if t["state"] == "dying":
			t["death"] += dt
			if t["death"] > DEATH_SHOW + 4.0:
				(t["node"] as Node).queue_free()
				_troops.remove_at(i)
			continue
		_tick_man(t)
		var crusher := _crusher(t)
		if crusher:
			if not crusher.is_destroyed():
				crushed.emit(crusher.team)
			run_over.emit(MapWorld.to_3d(t["pos"].x, t["pos"].y, 0.0))
			_kill(t)
			continue
		# Off every player's screen for 2 s: gone.
		var seen := false
		for v in vehicles:
			var veh := v as Vehicle
			if veh and absf(veh.x - t["pos"].x) <= SCREEN_HALF.x and absf(veh.z - t["pos"].y) <= SCREEN_HALF.y:
				seen = true
		t["offscreen"] = 0.0 if seen else t["offscreen"] + dt
		if t["offscreen"] > OFFSCREEN_DESPAWN:
			(t["node"] as Node).queue_free()
			_troops.remove_at(i)
	_animate_all(dt)


## A tick of one man (`sub_404340`): his think until it settles (one that hands over runs the next at once), then his
## frame (`_tick_frame`).
func _tick_man(t: Dictionary) -> void:
	for i in 8:
		if not _think(t):
			break
	_tick_frame(t)


## One think. True when it handed over to another, to run now.
func _think(t: Dictionary) -> bool:
	# Vehicles are freed when they go back into the bunker, and casting a freed one is an error: test it first.
	var tgt: Vehicle = t["target"] as Vehicle if is_instance_valid(t["target"]) else null
	if tgt == null or tgt.is_destroyed():
		tgt = null
		t["target"] = null
	match t["mode"]:
		"rethink":
			_rethink(t)
			return true
		"idle":  # `sub_4045D0`
			if t["until"] >= _now:
				t["pose"] = Pose.TREAD if _wet(t) else Pose.STAND
				_set_ground_state(t, "stand")
				return false
		"flee":  # `sub_404610`
			if tgt != null and t["until"] >= _now:
				var swim := _wet(t)
				var to := Vector2(tgt.x, tgt.z) - (t["pos"] as Vector2)
				# The think's jitter goes into the first tick's heading only (`sub_404610` zeroes it after each step).
				var moved := _run(t, atan2(to.x, to.y) + PI + t["offset"])
				t["offset"] = 0.0
				t["pose"] = (Pose.SWIM if swim else Pose.RUN) if moved else (Pose.TREAD if swim else Pose.STAND)
				_set_ground_state(t, "run" if moved else "stand")
				if not moved and tgt.team != t["team"] and t["grenades"] > 0 and t["frame"] == F9 and t["pose"] == Pose.STAND \
						and _px_dist(t["pos"], tgt) < THROW_PX:
					t["mode"] = "windup"
					return true
				return false
			if tgt != null and _can_throw(t, tgt) and randi() % 3 == 0:
				var d := _px_dist(t["pos"], tgt)
				if d < THROW_PX and d > THROW_MIN_PX:
					t["mode"] = "windup"
					return true
		"windup":  # `sub_404AB0`
			if tgt != null:
				t["pose"] = Pose.THROW
				t["state"] = "throw"
				if t["frame"] <= F6:
					return _throw(t, tgt)
				return false
		"stand":  # `sub_404BB0`
			t["pose"] = Pose.STAND
			_set_ground_state(t, "stand")
			if tgt != null and t["until"] >= _now:
				return false
	t["mode"] = "rethink"
	return true


## `sub_404BE0`: the nearest player vehicle of either team; within 256 px run from it for 30–119 ticks, else stand.
func _rethink(t: Dictionary) -> void:
	var best: Vehicle = null
	var best_d := 1 << 30
	for v in vehicles:
		var veh := v as Vehicle
		if veh == null or veh.is_destroyed():
			continue
		var d := _px_dist(t["pos"], veh)
		if d < best_d:
			best_d = d
			best = veh
	t["target"] = best
	t["until"] = _now + 30 + randi() % 90
	if best != null and best_d <= SIGHT_PX:
		t["mode"] = "flee"
		t["offset"] = (randi() % 5 - 2) * AIM_STEP
	else:
		t["mode"] = "idle"


## The original's distance (`sub_4270B0`): whole px apart on each axis, rounded down, then the whole square root.
static func _px_dist(p: Vector2, v: Vehicle) -> int:
	var dx := floori((v.x - p.x) * MapWorld.PX_PER_WORLD)
	var dy := floori((p.y - v.z) * MapWorld.PX_PER_WORLD)  # y south
	return int(sqrt(float(dx * dx + dy * dy)))


func _can_throw(t: Dictionary, tgt: Vehicle) -> bool:
	return tgt.team != t["team"] and t["grenades"] > 0 and t["state"] != "swim"


## The lob (`sub_404AB0` with the arm back down at frame 6): the grenade is taken first, then he stands 120 +
## rand(60) ticks; with the vehicle out of reach by now, it is lost and he thinks again at once (true). Else it goes
## at the vehicle ± rand(d/4) − rand(d/4) whole px on each axis (`sub_434AA0`).
func _throw(t: Dictionary, tgt: Vehicle) -> bool:
	t["grenades"] -= 1
	t["frame"] = F6
	t["mode"] = "stand"
	t["until"] = _now + 120 + randi() % 60
	t["state"] = "stand"
	var d := _px_dist(t["pos"], tgt)
	if d > THROW_PX:
		t["mode"] = "rethink"
		return true
	var pos: Vector2 = t["pos"]
	var q := d >> 2
	var aim := Vector2(tgt.x, tgt.z)
	if q > 0:
		aim += Vector2(randi() % q - randi() % q, -(randi() % q - randi() % q)) / MapWorld.PX_PER_WORLD
	projectiles.spawn({"weapon": "grenade", "origin": Vector3(pos.x, 0.6, pos.y), "dir": (aim - pos).normalized(), "team": t["team"], "target": aim})
	return false


## Whether he is in water where he is now, shallow or deep (`sub_4381B0`, read by his think every tick: he may have
## come out of a building over it without a step). Keeps `state` to it.
func _wet(t: Dictionary) -> bool:
	var p: Vector2 = t["pos"]
	var wet := world.water_level(p.x, p.y) > 0
	if wet:
		t["state"] = "swim"
	elif t["state"] == "swim":
		t["state"] = "stand"
	return wet


func _set_ground_state(t: Dictionary, s: String) -> void:
	if t["state"] != "swim":
		t["state"] = s


## His frame for the tick, by his pose (`sub_404340`, after the think).
static func _tick_frame(t: Dictionary) -> void:
	var f: int = t["frame"]
	match t["pose"]:
		Pose.RUN:
			f += FRAME_STEP
			if f >= F6:
				f %= F6
		Pose.STAND:
			f = mini(f + FRAME_STEP, F9)
		Pose.THROW:
			f = maxi(f - FRAME_STEP, F6) if f >= F6 else mini(f + FRAME_STEP, F6)
		Pose.SWIM:
			f += FRAME_STEP
			if f >= F18:
				f -= ((f - F10) >> 19) << 19
			f = maxi(f, F10)
		Pose.TREAD:
			f += FRAME_STEP
			if f >= F20:
				f -= ((f - F18) >> 17) << 17
			f = maxi(f, F18)
	t["frame"] = f


## A tick of the run (`sub_404610`) toward `want`: straight on, else by what stopped him.
## - A cell's volume (`MapWorld.man_cell_hit`): if he is beside its box (outside its x range), north or south,
##   whichever half of the compass `want` is in; then, if he is above or below it (outside its z range), east or west
##   likewise. The box is the volume's, round the cell's centre without a plant's shift (`sub_4373B0`); the second
##   test reads the z range of whatever the first sidestep met, round the first one's centre, as the original reads
##   the last volume met (`dword_482374`).
## - An object (another man, an open gate's leaves): straight away from it, then a quarter turn clockwise of that, then
##   anticlockwise, each only if it is strictly within a quarter turn of `want`.
## Every try turns him first, so cornered he faces the last way he tried. False: he could not move. The compass tests
## are the original's, in whole angle units (`_units`), so a heading on a quarter turn is on it exactly.
func _run(t: Dictionary, want: float) -> bool:
	var hit := _step(t, want)
	if hit.is_empty():
		return true
	var pos: Vector2 = t["pos"]
	var u := _units(want)
	if hit.has("cell"):
		var anchor: Vector2 = hit["anchor"]
		var last := hit
		if pos.x < anchor.x + hit["lo"].x or pos.x > anchor.x + hit["hi"].x:
			var a := _step(t, _angle(0 if u >= 0x300000 or u < 0x100000 else 0x200000))
			if a.is_empty():
				return true
			if a.has("lo"):
				last = a
		if pos.y < anchor.y + last["lo"].y or pos.y > anchor.y + last["hi"].y:
			if _step(t, _angle(0x100000 if u < 0x200000 else 0x300000)).is_empty():
				return true
		return false
	if hit.has("object"):
		var to: Vector2 = hit["object"] - pos
		var away := _units(atan2(to.x, to.y)) + 0x200000
		for h: int in [away, away + 0x100000, away + 0x300000]:
			var off := (u - h) & 0x3FFFFF
			if (off > 0x300000 or off < 0x100000) and _step(t, _angle(h)).is_empty():
				return true
	return false


## An angle in the original's units: a turn is 0x400000, rounded to the nearest and wrapped into one turn.
static func _units(a: float) -> int:
	return int(roundf(a / TAU * 0x400000)) & 0x3FFFFF


static func _angle(u: int) -> float:
	return float(u & 0x3FFFFF) / 0x400000 * TAU


## One step of the run on heading `h`, turning him to it first (`sub_404A50`; the step's direction is the original's
## table's, `h` rounded down to 1/64 turn). {} once he has moved; else what stopped him (`_meet`). The map's edge does
## not stop him: the original's move (`sub_426B70`) files him under the cell kept for everything off the map and goes
## on, so he swims out over the open sea until nobody has seen him for 2 s.
func _step(t: Dictionary, h: float) -> Dictionary:
	t["heading"] = h
	var q := float(_units(h) >> 16) * AIM_STEP
	var pos: Vector2 = t["pos"]
	var next := pos + Vector2(sin(q), cos(q)) * SPEED / 60.0
	var hit := _meet(t, next, SWIM_TOP if t["state"] == "swim" else MAN_TOP)
	if not hit.is_empty():
		return hit
	t["pos"] = next
	if world.water_level(next.x, next.y) > 0:
		t["state"] = "swim"
	elif t["state"] == "swim":
		t["state"] = "run"
	return {}


## His box at `p` (`MAN_LO`, `MAN_HI`) in world x, z.
static func man_box(p: Vector2) -> Rect2:
	return Rect2(p + MAN_LO, MAN_HI - MAN_LO)


## What `t`'s box at `p` meets, scanned as the original's move test does (`sub_426080` → `sub_426270` → `sub_425E50`):
## the 3 × 3 cells round him, his own row first (centre, west, east), then the row north, then the row south; in each
## its volumes (`MapWorld.man_cell_hit`: every one that reaches his height stops him, since each cell's handler leaves
## a man to his own, `sub_4044D0`, which blocks), then the objects standing in it: other men and an open gate's leaves
## (`sub_4044F0`). A vehicle or a wreck is no obstacle: it kills him (`_crusher`); a flag lying free lets him by
## (`sub_419980`). {} when clear; else {cell: true, anchor, lo, hi} or {object: its position, lo, hi, man?}.
## `through` (his way out of a building, `_come_out`): nothing stops him; {cell: whether any cell's volume held him,
## object: the last object met, or {}}.
func _meet(t: Dictionary, p: Vector2, top: float, through := false) -> Dictionary:
	var box := man_box(p)
	var c := world.cell_at(p.x, p.y)
	var men := {}  # cell → the men there his box meets
	for o in _troops:
		if o == t or o["state"] == "dying":
			continue
		var op: Vector2 = o["pos"]
		if box.intersects(man_box(op), true):
			var oc := world.cell_at(op.x, op.y)
			if not men.has(oc):
				men[oc] = []
			men[oc].append({"object": op, "lo": MAN_LO, "hi": MAN_HI, "man": o})
	var any_cell := false
	var last := {}
	for dr: int in [0, -1, 1]:
		for dc: int in [0, -1, 1]:
			var cell := Vector2i(c.x + dc, c.y + dr)
			var hit := world.man_cell_hit(cell.x, cell.y, box, top)
			if not hit.is_empty():
				if not through:
					hit["cell"] = true
					return hit
				any_cell = true
			var objects: Array = men.get(cell, [])
			for leaf: Dictionary in world.gate_leaves(cell.x, cell.y):
				if box.intersects(leaf["rect"], true):
					objects.append({"object": leaf["at"], "lo": leaf["lo"], "hi": leaf["hi"]})
			for o: Dictionary in objects:
				if not through:
					return o
				last = o
	if through:
		return {"cell": any_cell, "object": last}
	return {}


## The ground vehicle or wreck running this soldier over, or null.
func _crusher(t: Dictionary) -> Vehicle:
	var pos: Vector2 = t["pos"]
	for v in vehicles + wrecks:
		if not is_instance_valid(v):
			continue
		var veh := v as Vehicle
		if veh == null or veh.is_airborne():
			continue
		if pos.distance_to(Vector2(veh.x, veh.z)) < RADIUS + veh.radius:
			return veh
	return null


func _kill(t: Dictionary) -> void:
	if t["state"] == "dying":
		return
	t["state"] = "dying"
	t["death"] = 0.0
	sfx.emit("MANCRUSH", MapWorld.to_3d(t["pos"].x, t["pos"].y))
	var node: Node3D = t["node"]
	node.scale = Vector3(1.4, 0.12, 1.4)  # flattened
	node.rotation.z = randf_range(-0.3, 0.3)
	var splat := MeshInstance3D.new()
	# A few splat shapes, built once each, instead of a new mesh per man (the draw still takes one `randi`, as before).
	var shape := randi() % SPLAT_SHAPES
	if not _splats.has(shape):
		var k := MeshKit.new()
		k.blob(Vector3.ZERO, Vector3(0.6, 0.03, 0.5), Color(0.55, 0.06, 0.05), shape, 0.35)
		_splats[shape] = k.commit()
	splat.mesh = _splats[shape]
	splat.position = node.position + Vector3(0, 0.02, 0)
	splat.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # tweened every frame
	add_child(splat)
	var tw := create_tween()
	tw.tween_interval(DEATH_SHOW + 2.5)
	tw.tween_property(splat, "scale", Vector3(0.01, 1, 0.01), 1.5)
	tw.tween_callback(splat.queue_free)


## Shots: anything from the other side within reach kills (own-team rounds pass through).
func _on_impact(at: Vector3, team: int, reach: float) -> void:
	for t in _troops:
		if t["state"] == "dying" or (team >= 0 and t["team"] == team):
			continue
		if Vector2(at.x, at.z).distance_to(t["pos"]) < reach + RADIUS:
			_kill(t)


## Whether a round's move meets a living soldier's volume (the original MAN's: 4 × 1.5 px, 0–2 px high), for the
## turrets' tracer (`Turrets.tracer_blocked`), which any object makes fire. His box does not turn with him for a round
## either (`sub_414790` → `sub_4145E0` takes no heading).
func round_meets(from: Vector3, to: Vector3) -> bool:
	var vol := VolumeDb.object("man")
	if vol.is_empty():
		return false
	for t in _troops:
		if t["state"] != "dying" and Projectiles.round_meets_volume(from, to, t["pos"], 0.0, vol):
			return true
	return false


## Mine blasts hit everyone in the square, whatever the team.
func _on_blast(at: Vector2, half: float) -> void:
	for t in _troops:
		var p: Vector2 = t["pos"]
		if t["state"] != "dying" and absf(p.x - at.x) < half and absf(p.y - at.y) < half:
			_kill(t)


# ── visuals ───────────────────────────────────────────────────────────────────


## Drop the cached soldier meshes (they are built in the team colours; `TeamPalette.use`).
## Blood splat shapes (`_kill`): SPLAT_SHAPES seeds, each built the first time it is drawn.
const SPLAT_SHAPES := 6
static var _splats := {}


static func forget_meshes() -> void:
	_meshes.clear()


func _make_soldier(team: int) -> Node3D:
	if not _meshes.has(team):
		var paint := Models.team_color(team)
		var skin := Color(0.88, 0.7, 0.53)
		var body := MeshKit.new()
		body.taper(Vector3(0, 0.44, 0), Vector2(0.36, 0.24), Vector2(0.42, 0.26), 0.42, paint)  # torso
		body.box(Vector3(0, 0.5, 0), Vector3(0.38, 0.06, 0.27), Models.DARK.lightened(0.2))  # belt
		body.box(Vector3(0, 0.66, 0.17), Vector3(0.3, 0.32, 0.14), paint.darkened(0.3))  # backpack
		body.box(Vector3(0, 0.9, 0), Vector3(0.11, 0.06, 0.11), skin)  # neck
		body.blob(Vector3(0, 1.0, 0), Vector3(0.12, 0.12, 0.12), skin, 4, 0.05)  # head
		body.cylinder(Vector3(0, 1.03, 0), 0.17, 0.11, 0.12, 8, paint.darkened(0.2), Basis.IDENTITY, paint.darkened(0.1))  # helmet
		body.cylinder(Vector3(0, 1.02, 0), 0.19, 0.19, 0.02, 8, paint.darkened(0.3))  # brim
		body.box(Vector3(0.08, 0.72, -0.18), Vector3(0.06, 0.06, 0.5), Models.DARK, Basis(Vector3.UP, 0.4))  # rifle
		var leg := MeshKit.new()
		leg.box(Vector3(0, -0.18, 0), Vector3(0.13, 0.36, 0.15), paint.darkened(0.35))
		leg.box(Vector3(0, -0.4, -0.03), Vector3(0.14, 0.09, 0.2), Models.DARK)  # boot
		var arm := MeshKit.new()
		arm.box(Vector3(0, -0.14, 0), Vector3(0.1, 0.3, 0.11), paint.darkened(0.08))
		arm.box(Vector3(0, -0.31, 0), Vector3(0.08, 0.07, 0.08), skin)  # hand
		_meshes[team] = [body.commit(), leg.commit(), arm.commit()]
	var m: Array = _meshes[team]
	var root := Node3D.new()
	var b := MeshInstance3D.new()
	b.mesh = m[0]
	root.add_child(b)
	for s in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		leg.name = "LegL" if s < 0 else "LegR"
		leg.mesh = m[1]
		leg.position = Vector3(s * 0.1, 0.45, 0)
		root.add_child(leg)
		var arm := MeshInstance3D.new()
		arm.name = "ArmL" if s < 0 else "ArmR"
		arm.mesh = m[2]
		arm.position = Vector3(s * 0.26, 0.84, 0)
		root.add_child(arm)
	root.scale = Vector3.ONE * 1.5
	return root


func _animate_all(dt: float) -> void:
	for t in _troops:
		var node: Node3D = t["node"]
		var p: Vector2 = t["pos"]
		if t["state"] == "dying":
			node.position = MapWorld.to_3d(p.x, p.y, 0.02)
			continue
		var swim: bool = t["state"] == "swim"
		var still: bool = t["state"] == "stand" or t["state"] == "throw"
		var rate := 14.0 if t["state"] == "run" else 9.0
		t["anim"] += dt * rate
		var swing := 0.0 if still else sin(t["anim"]) * (0.25 if swim else 0.7)
		# The throwing arm: frames 6 → 9 raise it over his shoulder as he stands, 9 → 6 bring it over in the throw
		# (`_tick_frame`). A guest has no frame; it runs one from the state the host sends.
		if remote:
			var pose := Pose.STAND if t["state"] == "stand" else Pose.THROW if t["state"] == "throw" else Pose.RUN
			t["vframe"] = clampi(int(t.get("vframe", F6)) + (FRAME_STEP if pose == Pose.STAND else -FRAME_STEP if pose == Pose.THROW else 0), F6, F9) if pose != Pose.RUN else F6
		var raised := clampf(float(int(t.get("vframe", t.get("frame", F6))) - F6) / float(F9 - F6), 0.0, 1.0) if still else 0.0
		node.position = MapWorld.to_3d(p.x, p.y, TerrainView.WATER_Y - 0.55 if swim else (0.0 if still else absf(sin(t["anim"])) * 0.05))
		node.rotation.y = -t["heading"]
		var limbs: Array = t.get("limbs", [])
		if limbs.is_empty():  # looked up once per man, not by name every frame
			limbs = [node.get_node("LegL"), node.get_node("LegR"), node.get_node("ArmL"), node.get_node("ArmR")]
			t["limbs"] = limbs
		(limbs[0] as Node3D).rotation.x = swing
		(limbs[1] as Node3D).rotation.x = -swing
		(limbs[2] as Node3D).rotation.x = -swing * (1.6 if swim else 0.8)
		(limbs[3] as Node3D).rotation.x = lerpf(swing * (1.6 if swim else 0.8), -2.4, raised)  # up over the shoulder


# ── network ───────────────────────────────────────────────────────────────────


func export_state() -> Array:
	var out: Array = []
	for t in _troops:
		out.append([t["id"], t["pos"], t["heading"], t["team"], t["state"]])
	return out


func apply_state(list: Array) -> void:
	var by_id := {}
	for t in _troops:
		by_id[t["id"]] = t
	var seen := {}
	for e in list:
		var id: int = e[0]
		seen[id] = true
		var t: Dictionary = by_id.get(id, {})
		if t.is_empty():
			t = {"id": id, "anim": randf() * TAU, "node": _make_soldier(e[3]), "team": e[3], "state": "walk"}
			add_child(t["node"])
			_troops.append(t)
		t["pos"] = e[1]
		t["heading"] = e[2]
		if e[4] == "dying" and t["state"] != "dying":
			t["state"] = "walk"
			_kill_visual_only(t)
		elif e[4] != "dying":
			t["state"] = e[4]
	for i in range(_troops.size() - 1, -1, -1):
		if not seen.has(_troops[i]["id"]):
			(_troops[i]["node"] as Node).queue_free()
			_troops.remove_at(i)


func _kill_visual_only(t: Dictionary) -> void:
	var quiet := sfx.get_connections()
	for c in quiet:
		sfx.disconnect(c["callable"])
	_kill(t)
	for c in quiet:
		sfx.connect(c["callable"])
