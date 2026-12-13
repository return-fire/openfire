## Turret "dumbness" check: a parked enemy is hit, while one driving round a turret at top speed (jeep, tank,
## helicopter) past a turret keeps it swinging and most of its missiles miss. Tracer (`sub_433FF0`): a tank parked
## behind the turret's own structure gets no missiles once the line meets the structure, only 30-tick retries; a
## tank between the turret and that structure lets the missile go, and if it drives on the missile hits the
## structure (friendly fire). A soldier or a flag lying free just short of the structure lets it go too, but not a
## soldier the tracer passes high over.
##   Godot --headless --path . -s tests/turret_test.gd
extends SceneTree

const DT := 1.0 / 60.0
const SECONDS := 30.0
const RADIUS := 12.0


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]
	var media := GamePaths.media()
	var rfm := RfmMap.load_path(media + "/maps/1player/level6/rfmap046.rfm")
	var failures: Array[String] = []
	# Most a vehicle driving past at top speed may be hit (share of missiles fired at it).
	var moving_max := {"jeep": 0.8, "tank": 0.8, "helicopter": 0.2}
	for kind in ["jeep", "tank", "helicopter"]:
		for moving in [false, true]:
			var r := _run(rfm, stats, kind, moving)
			var rate := float(r[0]) / maxf(1.0, float(r[1]))
			print("%-10s %-7s fired %3d  hit %3d  (%.0f%%)" % [kind, "moving" if moving else "parked", r[1], r[0], rate * 100.0])
			if not moving and rate < 0.85:
				failures.append("%s parked: only %.0f%% of missiles hit" % [kind, rate * 100.0])
			if moving and rate > moving_max[kind]:
				failures.append("%s at top speed: %.0f%% of missiles hit" % [kind, rate * 100.0])
	# Tracer: hiding behind the turret's own structure stops its missiles once the line meets the structure.
	var cover := _run_behind(rfm, stats)
	print("tank behind the turret's own structure: missiles %d (last 5 s %d), vetoes %d, tank hit %d, structure damaged %s" % cover)
	if cover[2] < 8 or cover[1] > 0 or cover[3] > 0 or cover[4]:
		failures.append("cover: missiles %d (last 5 s %d), vetoes %d, tank hit %d, damaged %s (want 8+ vetoes, nothing late, no hits)" % cover)
	# Drive-by: the tracer stops at a vehicle in front of the structure; a missile let go then hits the structure.
	var by := _drive_by(rfm, stats)
	print("tracer with the tank in front: blocked %s; without: blocked %s; missile damaged the structure %s" % by)
	if by[0] or not by[1] or not by[2]:
		failures.append("drive-by: blocked with tank %s, without %s, structure damaged %s (want false, true, true)" % by)
	# Soldiers and a flag lying free are objects too: met by the tracer just short of the structure, they let it fire.
	var small := _small_objects(rfm)
	print("tracer low at the structure: blocked %s; soldier there %s; flag there %s; soldier under the high part %s" % small)
	if small != [true, false, false, true]:
		failures.append("small objects: blocked %s, soldier %s, flag %s, soldier overflown %s (want true, false, false, true)" % small)
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)


## Returns [hits, shots fired].
func _run(rfm: RfmMap, stats: Dictionary, kind: String, moving: bool) -> Array:
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	var turrets := Turrets.new()
	root.add_child(turrets)
	turrets.setup(w, proj)
	# Keep a single turret with a clear view of the test spots, awake and facing away.
	var t: Turrets.Turret = turrets._turrets.filter(func(x): return int(x.owner) >= 0 and _open_around(turrets, x))[0]
	turrets._turrets.assign([t])
	t.wake = 0.0
	var c: Vector2 = t.pos
	var car := Vehicle.new()
	root.add_child(car)
	car.setup(kind, 1 - int(t.owner), w, stats[kind], c + Vector2(RADIUS, 0))
	if kind == "helicopter":
		car.altitude = Vehicle.HELI_CRUISE_ALTITUDE
	proj.vehicles = [car]
	turrets.vehicles = [car]
	var hits := [0]
	car.hit.connect(func(_d): hits[0] += 1)
	var fired := 0
	var speed: float = stats[kind]["moveSpeed"]
	var ang := 0.0
	var steps := int(SECONDS / DT)
	for i in steps:
		if moving:
			# Drive past on a road 4 wu to the side, back and forth over ±24 wu.
			ang += speed * DT
			var along := pingpong(ang, 48.0) - 24.0
			var fwd := 1.0 if fmod(ang, 96.0) < 48.0 else -1.0
			car.x = c.x + along
			car.z = c.y + 4.0
			car.heading = atan2(fwd, 0.0)
		car.health = 9999.0
		turrets._physics_process(DT)
		proj._physics_process(DT)
	fired = t.missiles
	for n in [fx, proj, turrets, car]:
		n.free()
	# Missiles still in flight at the end don't count.
	return [hits[0], fired]


## Whether the parked spot and the whole drive-by line are in clear view of turret `t`.
func _open_around(turrets: Turrets, t: Turrets.Turret) -> bool:
	var c: Vector2 = t.pos
	var w := turrets.world
	if _first_blocker(w, t, c + Vector2(RADIUS, 0)) != Vector2i(-1, -1):
		return false
	for i in 25:
		if _first_blocker(w, t, c + Vector2(-24.0 + i * 2.0, 4.0)) != Vector2i(-1, -1):
			return false
	return true


## A turret, one of its own side's walls or buildings up to 4 tiles away that is the first thing on the line, and
## a spot of open ground 4 wu beyond it. Returns {} when the map has none.
func _pick_cover(w: MapWorld, turrets: Turrets) -> Dictionary:
	for t in turrets._turrets:
		if int(t.owner) < 0:
			continue
		var tc: Vector2i = t.cell
		for dr in range(-4, 5):
			for dc in range(-4, 5):
				var wc := tc + Vector2i(dc, dr)
				if (dc == 0 and dr == 0) or not (w.solid_class(wc.x, wc.y) in ["struct", "gate"]) or w.cell_owner(wc.x, wc.y) != int(t.owner):
					continue
				if w.tile_info(wc.x, wc.y).get("item") == "turret":
					continue  # an intact tower is a gun object, never a veto
				var dir: Vector2 = (w.cell_center(wc.x, wc.y) - t.pos).normalized()
				var spot: Vector2 = w.cell_center(wc.x, wc.y) + dir * 4.0
				var sc := w.cell_at(spot.x, spot.y)
				if w.solid_class(sc.x, sc.y) == "" and _first_blocker(w, t, spot) == wc:
					return {"t": t, "spot": spot, "cell": wc}
	return {}


## A tank parked just behind one of the turret's own side's structures. Returns [missiles in 10 s, missiles in the
## last 5 s, tracer vetoes, times the tank was hit, whether the structure was damaged].
func _run_behind(rfm: RfmMap, stats: Dictionary) -> Array:
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	var turrets := Turrets.new()
	root.add_child(turrets)
	turrets.setup(w, proj)
	var pick := _pick_cover(w, turrets)
	if pick.is_empty():
		push_error("no turret with its own structure in front on this map")
		return [-1, -1, -1, -1, true]
	var t: Turrets.Turret = pick["t"]
	var wc: Vector2i = pick["cell"]
	turrets._turrets.assign([t])
	t.wake = 0.0
	var car := Vehicle.new()
	root.add_child(car)
	car.setup("tank", 1 - int(t.owner), w, stats["tank"], pick["spot"])
	proj.vehicles = [car]
	turrets.vehicles = [car]
	var hits := [0]
	car.hit.connect(func(_d): hits[0] += 1)
	var hits_before: int = w.hits[w.idx(wc.x, wc.y)]
	var early := 0
	for i in int(10.0 / DT):
		if i == int(5.0 / DT):
			early = t.missiles
		car.health = 9999.0
		turrets._physics_process(DT)
		proj._physics_process(DT)
	var missiles: int = t.missiles
	var damaged: bool = w.hits[w.idx(wc.x, wc.y)] != hits_before or w.cell_stage(wc.x, wc.y) != MapWorld.Stage.INTACT
	var out := [missiles, missiles - early, t.vetoes, hits[0], damaged]
	for n in [fx, proj, turrets, car]:
		n.free()
	return out


## The same turret and structure, the gun aimed at the spot behind it: the tracer with a tank parked just in front
## of the structure (it stops there: clear), without it (it meets the structure: blocked), and a missile fired down
## that line with nobody in the way. Returns [blocked with tank, blocked without, structure damaged].
func _drive_by(rfm: RfmMap, stats: Dictionary) -> Array:
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	var turrets := Turrets.new()
	root.add_child(turrets)
	turrets.setup(w, proj)
	var pick := _pick_cover(w, turrets)
	if pick.is_empty():
		push_error("no turret with its own structure in front on this map")
		return [true, false, false]
	var t: Turrets.Turret = pick["t"]
	var wc: Vector2i = pick["cell"]
	var pos: Vector2 = t.pos
	var spot: Vector2 = pick["spot"]
	var dir2 := (spot - pos).normalized()
	var muzzle_y: float = t.muzzle_y
	var pitch := atan2(-muzzle_y, pos.distance_to(spot))
	var o := pos + dir2 * cos(pitch) * Turrets.MUZZLE_REACH
	var origin := Vector3(o.x, muzzle_y + sin(pitch) * Turrets.MUZZLE_REACH, o.y)
	var dir := Vector3(dir2.x * cos(pitch), sin(pitch), dir2.y * cos(pitch))
	# A tank (the turret's target) parked on the line just short of the structure.
	var car := Vehicle.new()
	root.add_child(car)
	var front := w.cell_center(wc.x, wc.y) - dir2 * (MapWorld.TILE * 0.5 + 2.5)
	car.setup("tank", 1 - int(t.owner), w, stats["tank"], front)
	car.heading = atan2(dir2.x, dir2.y)
	turrets.vehicles = [car]
	var with_tank := turrets.tracer_blocked(t, origin, dir)
	turrets.vehicles = []
	var without := turrets.tracer_blocked(t, origin, dir)
	# The tank drove on after the tracer cleared the shot: the missile meets the structure.
	proj.vehicles = []
	var hits_before: int = w.hits[w.idx(wc.x, wc.y)]
	proj.spawn({"weapon": "turretMissile", "origin": origin, "dir": dir2, "pitch": pitch, "team": t.owner, "ignore_cell": t.cell})
	for i in 120:
		proj._physics_process(DT)
	var damaged: bool = w.hits[w.idx(wc.x, wc.y)] != hits_before or w.cell_stage(wc.x, wc.y) != MapWorld.Stage.INTACT
	var out := [with_tank, without, damaged]
	for n in [fx, proj, turrets, car]:
		n.free()
	return out


## The tracer pitched down so that the first step meeting the turret's own structure ends 1 px above the ground, so it
## is held there. Returns whether it is held [with nothing else on the line, with a soldier at the step end before
## (the move to the structure starts low enough to reach his 0–2 px), with a flag lying there instead, with a soldier
## at the first step end, which it passes high over].
func _small_objects(rfm: RfmMap) -> Array:
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	var turrets := Turrets.new()
	root.add_child(turrets)
	turrets.setup(w, proj)
	var troops := Troops.new()
	root.add_child(troops)
	troops.setup(w, proj)
	var out := [false, true, true, false]
	var pick := _pick_cover(w, turrets)
	if pick.is_empty():
		push_error("no turret with its own structure in front on this map")
	else:
		var t: Turrets.Turret = pick["t"]
		var wc: Vector2i = pick["cell"]
		var dir2 := (pick["spot"] - t.pos as Vector2).normalized()
		var origin := Vector3.ZERO
		var dir := Vector3.ZERO
		var short := Vector3.INF
		# Step end s at 1 px: sin(pitch) · (MUZZLE_REACH + (s + 1) · TRACER_STEP) = 1 px − muzzle height. The first s
		# whose move is the first to meet the structure.
		for s in range(2, Turrets.TRACER_STEPS):
			var sp := (1.0 / MapWorld.PX_PER_WORLD - t.muzzle_y) / (Turrets.MUZZLE_REACH + (s + 1) * Turrets.TRACER_STEP)
			var pitch := asin(clampf(sp, -1.0, 1.0))
			var o: Vector2 = t.pos + dir2 * cos(pitch) * Turrets.MUZZLE_REACH
			origin = Vector3(o.x, t.muzzle_y + sin(pitch) * Turrets.MUZZLE_REACH, o.y)
			dir = Vector3(dir2.x * cos(pitch), sin(pitch), dir2.y * cos(pitch))
			var p := origin + dir * Turrets.TRACER_STEP * s
			var q := origin + dir * Turrets.TRACER_STEP * (s + 1)
			if w.round_hits_all(p, q, t.cell).any(func(h: Dictionary) -> bool: return h["cell"] == wc):
				short = p
				break
		if short == Vector3.INF:
			push_error("no pitch puts a step end 1 px up at the structure")
			short = origin
		var first := origin + dir * Turrets.TRACER_STEP
		out[0] = turrets.tracer_blocked(t, origin, dir)
		turrets.troops_meet = troops.round_meets
		troops._spawn(Vector2(short.x, short.z), 1 - int(t.owner), 0.0)
		out[1] = turrets.tracer_blocked(t, origin, dir)
		troops._troops.clear()
		var flag_at := Vector2(short.x, short.z)
		turrets.flag_meets = func(a: Vector3, b: Vector3) -> bool:
			return Projectiles.round_meets_volume(a, b, flag_at, 0.0, VolumeDb.object("flag"))
		out[2] = turrets.tracer_blocked(t, origin, dir)
		turrets.flag_meets = Callable()
		troops._spawn(Vector2(first.x, first.z), 1 - int(t.owner), 0.0)
		out[3] = turrets.tracer_blocked(t, origin, dir)
	for n in [fx, proj, turrets, troops]:
		n.free()
	return out


## First wall, gate, building or turret cell on the line from turret `t` to `spot`, or (−1, −1).
func _first_blocker(w: MapWorld, t: Turrets.Turret, spot: Vector2) -> Vector2i:
	var from: Vector2 = t.pos
	var steps := maxi(6, int(ceil(from.distance_to(spot) / 1.4)))
	for i in range(1, steps):
		var p := from.lerp(spot, float(i) / steps)
		for dr in range(-1, 2):
			for dc in range(-1, 2):
				var c := w.cell_at(p.x, p.y) + Vector2i(dc, dr)
				if c == t.cell or not (w.solid_class(c.x, c.y) in ["struct", "gate"]):
					continue
				var h := w.cell_box(c.x, c.y)
				var centre := w.cell_box_center(c.x, c.y)
				var q := Vector2(clampf(p.x, centre.x - h.x, centre.x + h.x), clampf(p.y, centre.y - h.y, centre.y + h.y))
				if p.distance_to(q) <= 0.7:
					return c
	return Vector2i(-1, -1)
