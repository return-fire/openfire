## The original's two "don't do that" punishments (web `droneSystem.ts`, `submarineSystem.ts`):
## - Drones: sit in the same tile for 6 s (and fewer than 3 enemy turrets are watching) and a gun drone flies in
##   from off screen, homing with inertia, strafing in short bursts. Any proper hit kills one.
## - Submarine: stay out past the map edge for 4 s and it surfaces right there, waits 3 s, fires one heat-seeker
##   locked on you, and dives once that missile is gone.
class_name Hazards
extends Node3D

## A sound where it happens (a world point, `Audio.play`).
signal sfx(name: String, at: Vector3)

const DRONE_IDLE_SPAWN := 6.0
const DRONE_ALTITUDE := 6.25
const DRONE_MAX_SPEED := 11.25
const DRONE_ACCEL := 6.75
const TURN_AHEAD := deg_to_rad(135.0)
const TURN_BEHIND_NEAR := deg_to_rad(67.5)
const TURN_BEHIND_FAR := deg_to_rad(337.5)
const BEHIND_NEAR_DIST := 9.4
const FIRE_MIN := 4.0
const FIRE_MAX := 10.0
const FIRE_CONE := deg_to_rad(5.0)
const FIRE_INTERVAL := 10.0 / 60.0
## Drone def (file 0x508b8): body pitches up to 33.75° at 32768/tick; the barrel slews 19660/tick toward the target
## relative to the body, limited ±28.125°, and `sub_432ED0` fires only once it has arrived.
const BODY_PITCH_MAX := deg_to_rad(33.75)
const BODY_PITCH_RATE := 32768.0 / 0x400000 * TAU * 60.0
const BARREL_PITCH_RATE := 19660.0 / 0x400000 * TAU * 60.0
const BARREL_PITCH_MAX := 327680.0 / 0x400000 * TAU
const SHOT_SPEED_AIR := 45.0
const SHOT_SPEED_GROUND := 26.25
const SHOT_DAMAGE_AIR := 16.0
const SHOT_DAMAGE_GROUND := 0.95 * 16.0
const KILL_DAMAGE := 16.0
const HIT_PAD := 2.0
const HIT_SLOP_Y := 3.5
const MAX_TURRETS_WATCHING := 3
const SCREEN_HALF := Vector2(40, 30)
const SPAWN_HALF := {"tank": Vector2(64, 64), "helicopter": Vector2(64, 64), "jeep": Vector2(32, 32), "asv": Vector2(78, 68)}

const SUB_DWELL := 4.0
const SUB_FIRE_DELAY := 3.0
const SUB_SURFACE_TIME := 1.6
const SUB_MISSILE_SPEED := 22.5
const SUB_MISSILE_PITCH := PI / 3.0
const SUB_MISSILE_TURN := 26214.0 / 0x400000 * TAU * 60.0
const SUB_MISSILE_DAMAGE := 400.0 * 16.0

var world: MapWorld
var projectiles: Projectiles
var fx: Fx
var vehicles: Array = []
var turrets: Turrets
var cap := 0
## Online client: drones and the submarine come from host snapshots.
var remote := false

var _drones: Array[Dictionary] = []
var _idle := {}  # vehicle → {tile, seconds}
var _edge := {}  # vehicle → seconds out of bounds
var _sub: Dictionary = {}
var _next_id := 0
var _engine := AudioStreamPlayer.new()


func setup(p_world: MapWorld, p_projectiles: Projectiles, p_fx: Fx, p_turrets: Turrets, drone_cap: int) -> void:
	world = p_world
	projectiles = p_projectiles
	fx = p_fx
	turrets = p_turrets
	cap = mini(5, drone_cap)
	projectiles.drone_hit = _strike_drone
	add_child(_engine)


func _physics_process(dt: float) -> void:
	if remote:
		_animate(dt)
		return
	_update_drones(dt)
	_spawn_idle_drones(dt)
	_update_submarine(dt)
	_animate(dt)


# ── drones ────────────────────────────────────────────────────────────────────


## A target that still exists and is not a wreck (vehicles are freed when they go back into the bunker).
static func _valid(o: Variant) -> Vehicle:
	if o == null or not is_instance_valid(o):
		return null
	var v := o as Vehicle
	return null if v.is_destroyed() else v


func _spawn_idle_drones(dt: float) -> void:
	for key in _idle.keys():
		if not is_instance_valid(key):
			_idle.erase(key)
	for key in _edge.keys():
		if not is_instance_valid(key):
			_edge.erase(key)
	if cap <= 0:
		return
	for v in vehicles:
		var veh := _valid(v)
		if veh == null:
			continue
		var tile := world.cell_at(veh.x, veh.z)
		var rec: Dictionary = _idle.get(veh, {"tile": tile, "sec": 0.0})
		# The timer only resets on entering a new tile; turning on the spot still counts as idle.
		if rec["tile"] != tile:
			rec = {"tile": tile, "sec": 0.0}
		rec["sec"] += dt
		_idle[veh] = rec
		if rec["sec"] < DRONE_IDLE_SPAWN:
			continue
		rec["sec"] = 0.0
		# The cap counts only the drones already after this vehicle.
		if _drones.filter(func(d): return d.get("target") == veh).size() >= cap:
			continue
		if turrets.enemy_turrets_near(veh, SCREEN_HALF) >= MAX_TURRETS_WATCHING:
			continue
		_spawn_drone(veh)


## `sub_433400` / `sub_4336E0`: a random side of the target's spawn box, but never inside another player's box
## (tried side by side; no spawn if all four are covered).
func _spawn_drone(target: Vehicle) -> void:
	var h: Vector2 = SPAWN_HALF[target.kind]
	var first := randi() % 4
	var p := Vector2.INF
	for i in 4:
		var side := (first + i) % 4
		var t := randf_range(-1.0, 1.0)
		var c := Vector2(target.x, target.z) + Vector2(
			-h.x if side == 0 else (h.x if side == 1 else t * h.x),
			-h.y if side == 2 else (h.y if side == 3 else t * h.y))
		if not vehicles.any(func(o): return _valid(o) != null and o != target and _in_spawn_box(c, o)):
			p = c
			break
	if p == Vector2.INF:
		return
	_next_id += 1
	var node := Models.drone()
	add_child(node)
	_drones.append({
		"id": _next_id, "pos": p, "heading": atan2(target.x - p.x, target.z - p.y), "vel": Vector2.ZERO,
		"team": 1 - target.team, "target": target, "cooldown": FIRE_INTERVAL, "barrel": 1.0, "pitch": 0.0, "barrel_pitch": 0.0, "offscreen": 0.0,
		"node": node,
	})


static func _in_spawn_box(p: Vector2, v: Vehicle) -> bool:
	var h: Vector2 = SPAWN_HALF[v.kind]
	return absf(p.x - v.x) < h.x and absf(p.y - v.z) < h.y


func _update_drones(dt: float) -> void:
	for i in range(_drones.size() - 1, -1, -1):
		var d := _drones[i]
		var target := _valid(d["target"])
		d["target"] = target
		d["cooldown"] = maxf(0.0, d["cooldown"] - dt)
		var pos: Vector2 = d["pos"]
		if target:
			var to := Vector2(target.x, target.z) - pos
			var delta := angle_difference(d["heading"], atan2(to.x, to.y))
			var behind := absf(delta) > PI / 2
			var rate := TURN_AHEAD if not behind else (TURN_BEHIND_NEAR if to.length() <= BEHIND_NEAR_DIST else TURN_BEHIND_FAR)
			d["heading"] += signf(delta) * minf(absf(delta), rate * dt)
			_try_fire(d, target, to, dt)
		# Ease velocity toward nose × full thrust.
		var want := Vector2(sin(d["heading"]), cos(d["heading"])) * DRONE_MAX_SPEED
		var vel: Vector2 = d["vel"]
		var err := want - vel
		vel += err.normalized() * minf(err.length(), DRONE_ACCEL * dt) if err.length() > 1e-5 else Vector2.ZERO
		d["vel"] = vel
		d["pos"] = pos + vel * dt
		var fwd := vel.dot(Vector2(sin(d["heading"]), cos(d["heading"])))
		d["pitch"] = move_toward(d["pitch"], fwd / DRONE_MAX_SPEED * BODY_PITCH_MAX, BODY_PITCH_RATE * dt)
		# Without a target it flies on and goes once nobody can see it for a second.
		var seen := false
		for v in vehicles:
			var veh := v as Vehicle
			if veh and absf(veh.x - d["pos"].x) <= SCREEN_HALF.x and absf(veh.z - d["pos"].y) <= SCREEN_HALF.y:
				seen = true
		d["offscreen"] = 0.0 if seen or target else d["offscreen"] + dt
		if d["offscreen"] > 1.0:
			(d["node"] as Node).queue_free()
			_drones.remove_at(i)
	# Overlapping drones push apart.
	for a in _drones.size():
		for b in range(a + 1, _drones.size()):
			var pa: Vector2 = _drones[a]["pos"]
			var pb: Vector2 = _drones[b]["pos"]
			var dd := pb - pa
			if dd.length() < 2.0 and dd.length() > 1e-5:
				var push := dd.normalized() * 7.5 * dt
				_drones[a]["pos"] = pa - push
				_drones[b]["pos"] = pb + push
	var nearest := INF
	for d in _drones:
		for v in vehicles:
			var veh := v as Vehicle
			if veh:
				nearest = minf(nearest, (d["pos"] as Vector2).distance_to(Vector2(veh.x, veh.z)))
	_engine_volume(0.0 if _drones.is_empty() else maxf(0.15, 1.0 - nearest / (4.0 * SCREEN_HALF.x)))


func _try_fire(d: Dictionary, target: Vehicle, to: Vector2, dt: float) -> void:
	var dist := to.length()
	var airborne := target.kind == "helicopter"
	var ty := target.altitude if airborne else 0.6
	# Barrel pitch (+ = down) relative to the nose-down body; a target right below is out of its reach.
	var rel := atan2(DRONE_ALTITUDE - ty, dist) - float(d["pitch"])
	var goal := clampf(rel, -BARREL_PITCH_MAX, BARREL_PITCH_MAX)
	d["barrel_pitch"] = move_toward(d["barrel_pitch"], goal, BARREL_PITCH_RATE * dt)
	if d["cooldown"] > 0.0 or d["barrel_pitch"] != goal or absf(rel) > BARREL_PITCH_MAX:
		return
	if dist < FIRE_MIN or dist > FIRE_MAX:
		return
	if absf(angle_difference(d["heading"], atan2(to.x, to.y))) > FIRE_CONE:
		return
	d["cooldown"] = FIRE_INTERVAL
	d["barrel"] = -d["barrel"]
	var h: float = d["heading"]
	var o: Vector2 = d["pos"] + Vector2(cos(h), -sin(h)) * d["barrel"]
	var dir3 := Vector3(target.x - o.x, ty - DRONE_ALTITUDE, target.z - o.y).normalized()
	var flat := Vector2(dir3.x, dir3.z)
	sfx.emit("CANNON", MapWorld.to_3d(o.x, o.y, DRONE_ALTITUDE))
	projectiles.spawn({
		"weapon": "droneShot", "origin": Vector3(o.x, DRONE_ALTITUDE, o.y), "dir": flat.normalized(),
		"pitch": asin(clampf(dir3.y, -1.0, 1.0)), "team": -1, "speed": SHOT_SPEED_AIR if airborne else SHOT_SPEED_GROUND,
		"damage": SHOT_DAMAGE_AIR if airborne else SHOT_DAMAGE_GROUND,
	})


## Squared px (`sub_4270E0`: whole pixels, +y south) from `at` to the nearest drone of `team`, or INF without one.
## The original keeps this per side for the follow camera (`dword_452CF8`, in the drones' tick `sub_432DA0`).
func nearest_drone_px2(team: int, at: Vector2) -> float:
	var best := INF
	for d in _drones:
		if d.get("team", -1) != team:
			continue
		var p: Vector2 = d["pos"]
		var gap := Vector2(p.x, -p.y) * MapWorld.PX_PER_WORLD - at
		best = minf(best, floorf(gap.x) * floorf(gap.x) + floorf(gap.y) * floorf(gap.y))
	return best


## The drone nearest to `v` of those that are after it ({} without one): `pos` and `vel`, game x, z.
func drone_after(v: Vehicle) -> Dictionary:
	var best := {}
	var best_d := INF
	for d in _drones:
		if d.get("target") != v:
			continue
		var gap := (d["pos"] as Vector2).distance_squared_to(Vector2(v.x, v.z))
		if gap < best_d:
			best_d = gap
			best = d
	return best


## Projectiles call this for every round in flight: a hit of 1.0 (16) or more kills the drone it passes.
## A drone's volume holds `pos` (game x, height, z in wu): ±8 px across, −4…+6 px round its height (class `0x4533D8`).
## For the turret's tracer, which any object makes fire.
func drone_at(pos: Vector3) -> bool:
	for d in _drones:
		var p: Vector2 = d["pos"]
		var dy := (pos.y - DRONE_ALTITUDE) * MapWorld.PX_PER_WORLD
		if absf(pos.x - p.x) <= 1.0 and absf(pos.z - p.y) <= 1.0 and dy >= -4.0 and dy <= 6.0:
			return true
	return false


func _strike_drone(pos: Vector3, reach: float, damage: float) -> bool:
	for i in range(_drones.size() - 1, -1, -1):
		var d := _drones[i]
		if (d["pos"] as Vector2).distance_to(Vector2(pos.x, pos.z)) > reach + HIT_PAD or absf(pos.y - DRONE_ALTITUDE) > HIT_SLOP_Y:
			continue
		if damage >= KILL_DAMAGE:
			var p: Vector2 = d["pos"]
			fx.explosion(MapWorld.to_3d(p.x, p.y, DRONE_ALTITUDE), 1.2)
			sfx.emit("EXPLDEB", MapWorld.to_3d(p.x, p.y, DRONE_ALTITUDE))
			(d["node"] as Node).queue_free()
			_drones.remove_at(i)
		return true
	return false


func _engine_volume(v: float) -> void:
	if v <= 0.0 or not Progress.setting("sound", true):
		_engine.stop()
		return
	if _engine.stream == null:
		var a := get_parent().get_node_or_null("Audio")
		_engine.stream = a._load("wav/DRONE.wav") if a else null
		if _engine.stream is AudioStreamWAV:
			(_engine.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(_engine.stream as AudioStreamWAV).loop_end = Audio.frame_count(_engine.stream as AudioStreamWAV)
	_engine.volume_db = linear_to_db(0.5 * v)
	if _engine.stream and not _engine.playing:
		_engine.play()


# ── submarine ─────────────────────────────────────────────────────────────────


func _out_of_bounds(v: Vehicle) -> bool:
	return absf(v.x) > MapWorld.HALF or absf(v.z) > MapWorld.HALF


func _update_submarine(dt: float) -> void:
	if _sub.is_empty():
		for v in vehicles:
			var veh := v as Vehicle
			if veh == null or veh.is_destroyed():
				continue
			_edge[veh] = _edge.get(veh, 0.0) + dt if _out_of_bounds(veh) else 0.0
			if _edge[veh] >= SUB_DWELL:
				_edge[veh] = 0.0
				var node := Models.submarine()
				add_child(node)
				_sub = {"pos": Vector2(veh.x, veh.z) + Vector2(randf_range(-6, 6), randf_range(-6, 6)), "t": 0.0, "phase": "surfacing", "target": veh, "node": node, "missile": {}, "heading": randf() * TAU}
				sfx.emit("BUBBLES", MapWorld.to_3d(_sub["pos"].x, _sub["pos"].y))
				break
		return
	_sub["t"] += dt
	var target := _valid(_sub["target"])
	_sub["target"] = target
	match _sub["phase"]:
		"surfacing":
			if target == null:
				_sub["phase"] = "diving"
				_sub["t"] = 0.0
			elif _sub["t"] >= SUB_SURFACE_TIME + SUB_FIRE_DELAY:
				_launch(target)
				_sub["phase"] = "waiting"
		"waiting":
			if _sub["missile"].is_empty():
				_sub["phase"] = "diving"
				_sub["t"] = 0.0
		"diving":
			if _sub["t"] >= SUB_SURFACE_TIME:
				(_sub["node"] as Node).queue_free()
				_sub = {}
				return
	_tick_missile(dt)


func _launch(target: Vehicle) -> void:
	var p: Vector2 = _sub["pos"]
	var yaw := atan2(target.x - p.x, target.z - p.y)
	var node := MeshInstance3D.new()
	node.mesh = Projectiles.projectile_mesh("turretMissile", 0)
	node.scale = Vector3.ONE * 1.6
	add_child(node)
	_sub["missile"] = {"pos": Vector3(p.x, 1.2, p.y), "yaw": yaw, "pitch": SUB_MISSILE_PITCH, "life": 10.0, "node": node, "trail": 0.0}
	sfx.emit("LARGEMISSILE", MapWorld.to_3d(p.x, p.y, 1.2))  # weapon 10 fires with the LargeMissle record (weapon table `0x453610` +0x30)
	fx.splash(MapWorld.to_3d(p.x, p.y, TerrainView.WATER_Y))


func _tick_missile(dt: float) -> void:
	var m: Dictionary = _sub.get("missile", {})
	if m.is_empty():
		return
	var target := _valid(_sub["target"])
	var pos: Vector3 = m["pos"]
	if target:
		var to := Vector3(target.x, target.altitude + 0.6, target.z) - pos
		m["yaw"] += clampf(angle_difference(m["yaw"], atan2(to.x, to.z)), -SUB_MISSILE_TURN * dt, SUB_MISSILE_TURN * dt)
		var want_pitch := atan2(to.y, Vector2(to.x, to.z).length())
		m["pitch"] = move_toward(m["pitch"], want_pitch, SUB_MISSILE_TURN * 0.5 * dt)
	var dir := Vector3(sin(m["yaw"]) * cos(m["pitch"]), sin(m["pitch"]), cos(m["yaw"]) * cos(m["pitch"]))
	pos += dir * SUB_MISSILE_SPEED * dt
	m["pos"] = pos
	m["life"] -= dt
	m["trail"] -= dt
	if m["trail"] <= 0.0:
		m["trail"] = 0.04
		fx.puff(MapWorld.to_3d(pos.x, pos.z, pos.y), 0.4, Color(0.9, 0.9, 0.88, 0.7), 0.7)
	var node: MeshInstance3D = m["node"]
	node.position = MapWorld.to_3d(pos.x, pos.z, pos.y)
	var gdir := Vector3(dir.x, dir.y, -dir.z)
	node.look_at(node.position + gdir, Vector3.UP if absf(gdir.y) < 0.99 else Vector3.FORWARD)
	# It hits whatever player vehicle it reaches (it is hostile to everyone), or the ground / sea.
	for v in vehicles:
		var veh := v as Vehicle
		if veh and not veh.is_destroyed() and Vector2(pos.x, pos.z).distance_to(Vector2(veh.x, veh.z)) < veh.radius + 0.5 and absf(pos.y - veh.altitude - 0.6) < 1.5:
			veh.take_damage(SUB_MISSILE_DAMAGE, true)
			_end_missile(m, pos)
			return
	if (pos.y <= 0.0 and m["pitch"] < 0.0) or m["life"] <= 0.0:
		_end_missile(m, pos)


func _end_missile(m: Dictionary, pos: Vector3) -> void:
	fx.big_explosion(MapWorld.to_3d(pos.x, pos.z, maxf(pos.y, 0.0)))
	sfx.emit("EXPLLAR", MapWorld.to_3d(pos.x, pos.z, maxf(pos.y, 0.0)))
	(m["node"] as Node).queue_free()
	_sub["missile"] = {}


# ── visuals & network ─────────────────────────────────────────────────────────


func _animate(dt: float) -> void:
	for d in _drones:
		var node: Node3D = d["node"]
		var p: Vector2 = d["pos"]
		node.position = MapWorld.to_3d(p.x, p.y, DRONE_ALTITUDE + sin(Time.get_ticks_msec() / 300.0 + d["id"]) * 0.15)
		node.rotation = Vector3(-d["pitch"], -d["heading"], 0)
		if not d.has("rotors"):
			d["rotors"] = node.find_children("Rotor*", "", true, false)  # once per drone, not every frame
		for r in d["rotors"]:
			(r as Node3D).rotate_y(dt * 40.0)
	if not _sub.is_empty():
		var node: Node3D = _sub["node"]
		var p: Vector2 = _sub["pos"]
		var t: float = _sub["t"]
		var up := clampf(t / SUB_SURFACE_TIME, 0.0, 1.0) if _sub["phase"] != "diving" else 1.0 - clampf(t / SUB_SURFACE_TIME, 0.0, 1.0)
		node.position = MapWorld.to_3d(p.x, p.y, lerpf(-2.6, TerrainView.WATER_Y - 0.35, up))
		node.rotation.y = -_sub["heading"]


func export_state() -> Dictionary:
	var ds: Array = []
	for d in _drones:
		ds.append([d["id"], d["pos"], d["heading"], d["pitch"], d.get("team", -1)])
	var sub: Array = []
	if not _sub.is_empty():
		var m: Dictionary = _sub["missile"]
		sub = [_sub["pos"], _sub["phase"], _sub["t"], _sub["heading"], m["pos"] if not m.is_empty() else null]
	return {"d": ds, "s": sub}


func apply_state(state: Dictionary) -> void:
	var by_id := {}
	for d in _drones:
		by_id[d["id"]] = d
	var seen := {}
	for e in state.get("d", []):
		seen[e[0]] = true
		var d: Dictionary = by_id.get(e[0], {})
		if d.is_empty():
			d = {"id": e[0], "node": Models.drone()}
			add_child(d["node"])
			_drones.append(d)
		d["pos"] = e[1]
		d["heading"] = e[2]
		d["pitch"] = e[3]
		d["team"] = e[4] if e.size() > 4 else -1
	for i in range(_drones.size() - 1, -1, -1):
		if not seen.has(_drones[i]["id"]):
			(_drones[i]["node"] as Node).queue_free()
			_drones.remove_at(i)
	var s: Array = state.get("s", [])
	if s.is_empty():
		if not _sub.is_empty():
			(_sub["node"] as Node).queue_free()
			if _sub.has("mnode"):
				(_sub["mnode"] as Node).queue_free()
			_sub = {}
		return
	if _sub.is_empty():
		_sub = {"node": Models.submarine()}
		add_child(_sub["node"])
	_sub["pos"] = s[0]
	_sub["phase"] = s[1]
	_sub["t"] = s[2]
	_sub["heading"] = s[3]
	if s[4] != null:
		if not _sub.has("mnode"):
			var mn := MeshInstance3D.new()
			mn.mesh = Projectiles.projectile_mesh("turretMissile", 0)
			mn.scale = Vector3.ONE * 1.6
			add_child(mn)
			_sub["mnode"] = mn
		var mp: Vector3 = s[4]
		(_sub["mnode"] as Node3D).position = MapWorld.to_3d(mp.x, mp.z, mp.y)
	elif _sub.has("mnode"):
		(_sub["mnode"] as Node).queue_free()
		_sub.erase("mnode")
