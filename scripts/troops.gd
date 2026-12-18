## Foot soldiers (original MAN, `0x449390`): they pour out of a building the moment a hit leaves it 1 point (its
## damaged stage, `sub_4377F0` → `sub_405210`; a hit that takes it from 2 or more straight to 0 lets nobody out), run
## from the nearest player vehicle, stop to lob grenades back when cornered or at the end of a run, swim across water,
## and die to any hit or any vehicle that touches them (MANCRUSH, a flattened little man and a splat).
##
## Think chain (`sub_404BE0` → `off_449320`): every 30–120 ticks a man picks the nearest player vehicle of either
## team. Beyond 256 px (32 wu) he stands (`sub_4045D0`); within it he runs AWAY from it (`sub_404610`: heading =
## angle to it + half a turn, plus rand(5)−2 steps of 1/64 turn on the run's first tick only). Blocked, he sidesteps
## by what stopped him (`_run`), and he faces the last way he tried. He only throws standing still, and only at an
## enemy, on land, with grenades left: (a) cornered, when he could not move this tick and it is under 96 px, once his
## arm is up, winding it back 15 ticks; (b) when the run's timer runs out, one time in three, at 64–96 px, at once
## (his arm is already down). A throw (`sub_404AB0`) takes the grenade first: out of reach by then, it is lost; else
## he lobs it at the vehicle ± rand(d/4 px) − rand(d/4 px) on each axis (`sub_434AA0`). Then he stands
## 120 + rand(60) ticks (`sub_404BB0`) before thinking again.
class_name Troops
extends Node3D

## A sound where it happens (a world point, `Audio.play`).
signal sfx(name: String, at: Vector3)
## A soldier was run over by a vehicle of `team`.
signal crushed(team: int)
## Where a soldier was run over (ground level), for the blood (`Fx.blood`).
signal run_over(at: Vector3)

## Soldiers per building kind, [min, max].
const COUNT := {"buildingBarracks": [4, 7], "buildingGeneral": [2, 3], "buildingHospital": [5, 9], "buildingPrison": [3, 5]}
const PRISON_SHAPE_COUNT := [4, 7]  # tile 160, the original PRISON, filed under guard towers
const SPEED := 1.5
const RADIUS := 0.55
## The MAN's volume (`VolumeDb.object("man")`, px): ±2 across, from 1.5 ahead of his feet to 0.05 behind. What his
## steps are tested with (`MapWorld.man_blocker`, and another man's in the way).
const MAN_SIDE := 2.0 / MapWorld.PX_PER_WORLD
const MAN_FRONT := 1.5 / MapWorld.PX_PER_WORLD
const MAN_BACK := 0.05 / MapWorld.PX_PER_WORLD
const SIGHT := 32.0
const GRENADE_MIN := 8.0
const GRENADE_MAX := 12.0
## 1/64 turn (0x10000 of 0x400000).
const AIM_STEP := TAU / 64.0
## Anim frames 0.2 a tick (`dword_4492FC`): standing still, the arm comes up from the run cycle (≤ 6) to frame 9 in
## ~15 ticks before a cornered man can throw, and a throw winds back from 9 to frame 6 in 15 ticks.
const RAISE := 15.0 / 60.0
const WINDUP := 15.0 / 60.0
const GRENADE_BAG := [0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4]
const DEATH_SHOW := 0.7
const OFFSCREEN_DESPAWN := 2.0
const SCREEN_HALF := Vector2(40, 30)

var world: MapWorld
var projectiles: Projectiles
var vehicles: Array = []
## Online client: soldiers come from host snapshots.
var remote := false
var _troops: Array[Dictionary] = []
var _spawned := {}  # cell index → true, so a building only empties once
var _next_id := 0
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
	if t.get("shape") == "BNO_PRISON_S" and t.get("id", 0) == 160:
		range_ = PRISON_SHAPE_COUNT
	if range_.is_empty():
		return
	var team := world.cell_owner(col, row)
	var c := world.cell_center(col, row)
	for n in randi_range(range_[0], range_[1]):
		var a := randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * randf_range(2.2, 4.0)
		_spawn(p, team, a)


func _spawn(p: Vector2, team: int, heading: float) -> void:
	_next_id += 1
	var node := _make_soldier(team)
	add_child(node)
	_troops.append({
		"id": _next_id, "pos": p, "heading": heading, "team": team, "state": "walk",
		"mode": "idle", "timer": 0.0, "target": null, "offset": 0.0, "stuck": 0.0,
		"grenades": GRENADE_BAG[randi() % GRENADE_BAG.size()],
		"death": 0.0, "offscreen": 0.0, "anim": randf() * TAU, "node": node,
	})


func _physics_process(dt: float) -> void:
	if remote:
		_animate_all(dt)
		return
	for i in range(_troops.size() - 1, -1, -1):
		var t := _troops[i]
		if t["state"] == "dying":
			t["death"] += dt
			if t["death"] > DEATH_SHOW + 4.0:
				(t["node"] as Node).queue_free()
				_troops.remove_at(i)
			continue
		_think(t, dt)
		var crusher := _crusher(t)
		if crusher:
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


func _think(t: Dictionary, dt: float) -> void:
	t["timer"] -= dt
	# Vehicles are freed when they go back into the bunker, and casting a freed one is an error: test it first.
	var tgt: Vehicle = t["target"] as Vehicle if is_instance_valid(t["target"]) else null
	if tgt == null or tgt.is_destroyed():
		tgt = null
		t["target"] = null
	match t["mode"]:
		"flee":
			if tgt == null:
				_rethink(t)
				return
			var to := Vector2(tgt.x, tgt.z) - (t["pos"] as Vector2)
			var d := to.length()
			if t["timer"] > 0.0:
				# The think's jitter goes into the first tick's heading only (`sub_404610` zeroes it after each step).
				var moved := _run(t, atan2(to.x, to.y) + PI + t["offset"], dt)
				t["offset"] = 0.0
				t["stuck"] = 0.0 if moved else t["stuck"] + dt
				_set_ground_state(t, "run" if moved else "stand")
				if not moved and t["stuck"] >= RAISE and _can_throw(t, tgt) and d < GRENADE_MAX:
					_wind_up(t)
			elif _can_throw(t, tgt) and randi() % 3 == 0 and d > GRENADE_MIN and d < GRENADE_MAX:
				_throw(t, tgt)  # off the run his arm is already down (frame ≤ 6): no wind-up
			else:
				_rethink(t)
		"windup":
			if tgt == null:
				_rethink(t)
			elif t["timer"] <= 0.0:
				_throw(t, tgt)
		_:  # "idle" (no vehicle near) and "stand" (after a throw)
			if t["timer"] <= 0.0 or (t["mode"] == "stand" and tgt == null):
				_rethink(t)


## `sub_404BE0`: the nearest player vehicle of either team; within 32 wu run from it for 30–120 ticks, else stand.
func _rethink(t: Dictionary) -> void:
	var pos: Vector2 = t["pos"]
	var best: Vehicle = null
	var best_d := INF
	for v in vehicles:
		var veh := v as Vehicle
		if veh == null or veh.is_destroyed():
			continue
		var d := pos.distance_to(Vector2(veh.x, veh.z))
		if d < best_d:
			best_d = d
			best = veh
	t["target"] = best
	t["timer"] = randf_range(0.5, 2.0)
	t["stuck"] = 0.0
	if best != null and best_d <= SIGHT:
		t["mode"] = "flee"
		t["offset"] = (randi() % 5 - 2) * AIM_STEP
	else:
		t["mode"] = "idle"
		_set_ground_state(t, "stand")


func _can_throw(t: Dictionary, tgt: Vehicle) -> bool:
	return tgt.team != t["team"] and t["grenades"] > 0 and t["state"] != "swim"


## `sub_404AB0` with the arm up: stop and wind it back. He keeps the heading he has: the original never turns him to
## the vehicle (the lob still goes at it).
func _wind_up(t: Dictionary) -> void:
	t["mode"] = "windup"
	t["timer"] = WINDUP
	t["state"] = "throw"


## The lob (`sub_434AA0`), scattered by up to a quarter of the distance on each axis, then 2–3 s standing. The
## grenade is taken before the range check (`sub_404AB0`): with the vehicle out of reach by now, it is lost and he
## thinks again at once.
func _throw(t: Dictionary, tgt: Vehicle) -> void:
	var pos: Vector2 = t["pos"]
	var aim := Vector2(tgt.x, tgt.z)
	t["grenades"] -= 1
	t["mode"] = "stand"
	t["timer"] = randf_range(2.0, 3.0)
	t["state"] = "stand"
	if pos.distance_to(aim) > GRENADE_MAX:
		_rethink(t)
		return
	var spread := pos.distance_to(aim) * 0.25
	aim += Vector2(randf() - randf(), randf() - randf()) * spread
	projectiles.spawn({"weapon": "grenade", "origin": Vector3(pos.x, 0.6, pos.y), "dir": (aim - pos).normalized(), "team": t["team"], "target": aim})


func _set_ground_state(t: Dictionary, s: String) -> void:
	if t["state"] != "swim":
		t["state"] = s


## A tick of the run (`sub_404610`) toward `want`: straight on, else by what stopped him.
## - A building, wall, plant or rock (its volume's bounds, `MapWorld.man_blocker`): beside it (outside its x range),
##   north or south, whichever half of the compass `want` is in; then above or below it (outside its z range), east
##   or west likewise.
## - Another soldier: straight away from him, then a quarter turn clockwise of that, then anticlockwise, each only if
##   it is strictly within a quarter turn of `want`.
## Every try turns him first, so cornered he faces the last way he tried. False: he could not move.
func _run(t: Dictionary, want: float, dt: float) -> bool:
	var hit := _step(t, want, dt)
	if hit.is_empty():
		return true
	var pos: Vector2 = t["pos"]
	var w := wrapf(want, 0.0, TAU)
	if hit.has("box"):
		var box: Rect2 = hit["box"]
		if pos.x < box.position.x or pos.x > box.end.x:
			if _step(t, 0.0 if w >= PI * 1.5 or w < PI * 0.5 else PI, dt).is_empty():
				return true
		if pos.y < box.position.y or pos.y > box.end.y:
			if _step(t, PI * 0.5 if w < PI else PI * 1.5, dt).is_empty():
				return true
		return false
	if hit.has("man"):
		var to: Vector2 = hit["man"] - pos
		var away := atan2(to.x, to.y) + PI
		for h: float in [away, away + PI * 0.5, away - PI * 0.5]:
			if absf(angle_difference(h, want)) < PI * 0.5 and _step(t, h, dt).is_empty():
				return true
	return false


## One step of the run on heading `h`, turning him to it first (`sub_404A50`; the step's direction is the original's
## table's, `h` rounded down to 1/64 turn). {} once he has moved; else what stopped him: {"box": Rect2} (a cell's
## volume), {"man": position} (another soldier he would walk into) or {"edge": true} (off the map).
func _step(t: Dictionary, h: float, dt: float) -> Dictionary:
	t["heading"] = h
	var q := floorf(wrapf(h, 0.0, TAU) / AIM_STEP) * AIM_STEP
	var pos: Vector2 = t["pos"]
	var next := pos + Vector2(sin(q), cos(q)) * SPEED * dt
	var c := world.cell_at(next.x, next.y)
	if not world.in_map(c.x, c.y):
		return {"edge": true}
	var box: Variant = world.man_blocker(next.x, next.y, h, MAN_FRONT, MAN_BACK, MAN_SIDE)
	if box != null:
		return {"box": box}
	# Men block men (`sub_4044F0`: any object but a vehicle). Only a step that closes in counts, so two men who came
	# out of a building on top of each other can still part.
	for o in _troops:
		if o == t or o["state"] == "dying":
			continue
		var op: Vector2 = o["pos"]
		if absf(op.x - next.x) < MAN_SIDE * 2.0 and absf(op.y - next.y) < MAN_SIDE * 2.0 and next.distance_to(op) < pos.distance_to(op):
			return {"man": op}
	t["pos"] = next
	if world.water_level(next.x, next.y) > 0:
		t["state"] = "swim"
	elif t["state"] == "swim":
		t["state"] = "run"
	return {}


## The ground vehicle running this soldier over, or null.
func _crusher(t: Dictionary) -> Vehicle:
	var pos: Vector2 = t["pos"]
	for v in vehicles:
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
## turrets' tracer (`Turrets.tracer_blocked`), which any object makes fire.
func round_meets(from: Vector3, to: Vector3) -> bool:
	var vol := VolumeDb.object("man")
	if vol.is_empty():
		return false
	for t in _troops:
		if t["state"] != "dying" and Projectiles.round_meets_volume(from, to, t["pos"], t["heading"], vol):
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
		node.position = MapWorld.to_3d(p.x, p.y, TerrainView.WATER_Y - 0.55 if swim else (0.0 if still else absf(sin(t["anim"])) * 0.05))
		node.rotation.y = -t["heading"]
		var limbs: Array = t.get("limbs", [])
		if limbs.is_empty():  # looked up once per man, not by name every frame
			limbs = [node.get_node("LegL"), node.get_node("LegR"), node.get_node("ArmL"), node.get_node("ArmR")]
			t["limbs"] = limbs
		(limbs[0] as Node3D).rotation.x = swing
		(limbs[1] as Node3D).rotation.x = -swing
		(limbs[2] as Node3D).rotation.x = -swing * (1.6 if swim else 0.8)
		(limbs[3] as Node3D).rotation.x = -2.4 if t["state"] == "throw" else swing * (1.6 if swim else 0.8)  # arm back over the shoulder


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
