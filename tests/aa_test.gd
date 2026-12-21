## Tank and ASV anti-air, as the original: the barrel takes ~0.25 s to rise before the first AA shot, and the round
## (about 40° up, easing level, capped at 55 px) has a blind zone under a cruising helicopter, whose height it must reach
## first (the step's height span against the heli's altitude…+10 px, `sub_414D20`), with its end point inside the
## helicopter's outline (`Projectiles.round_meets_vehicle`). A tank shell starts 11 px up and connects from ~8 wu ahead,
## an ASV missile starts 25 px up (`Vehicle.AA_MUZZLE`) and connects from ~4 wu; they run out at ~31 and ~26 wu.
##   Godot --headless --path . --fixed-fps 60 -s tests/aa_test.gd
extends SceneTree

const DT := 1.0 / 60.0


func _initialize() -> void:
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]
	var rfm := RfmMap.blank()  # it all happens at sea off the map's edge, so any map will do (CI has none of the original's)
	var failures: Array[String] = []
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	# Open sea off the map edge: nothing in the way.
	var at := Vector2(0, -280)
	var tank := Vehicle.new()
	root.add_child(tank)
	tank.setup("tank", 0, w, stats["tank"], at)
	tank.heading = 0.0
	tank.turret_yaw = 0.0
	var fired := [0.0]
	tank.fired.connect(func(spec: Dictionary) -> void:
		if fired[0] == 0.0:
			fired[0] = -1.0
		proj.spawn(spec))
	# Barrel raise: hold secondary from level, time to the first shot.
	var t := 0.0
	while fired[0] == 0.0 and t < 1.0:
		tank._handle_weapons({"secondary": true}, DT)
		proj._physics_process(DT)
		t += DT
	print("first AA shot after %.2f s (barrel raise %.2f s)" % [t, Vehicle.LAUNCHER_RAISE_SEC])
	if t < Vehicle.LAUNCHER_RAISE_SEC - DT or t > Vehicle.LAUNCHER_RAISE_SEC + 3 * DT:
		failures.append("the first AA shot should wait for the barrel raise (%.2f s), came after %.2f s" % [Vehicle.LAUNCHER_RAISE_SEC, t])
	tank._handle_weapons({})
	proj._shots.clear()
	_blind_zone(proj, w, stats, tank, "tankShellAA", 8, 31, failures)
	var asv := Vehicle.new()
	root.add_child(asv)
	asv.setup("asv", 0, w, stats["asv"], at)
	asv.heading = 0.0
	asv.fired.connect(func(spec: Dictionary) -> void: proj.spawn(spec))
	_blind_zone(proj, w, stats, asv, "asvMissileAA", 4, 26, failures)
	# The ASV's ground missile passes over a tank until it has sunk to its 10 px, and always meets another ASV (12 px).
	_ground_reach(proj, w, stats, asv, "tank", 9, failures)
	_ground_reach(proj, w, stats, asv, "asv", 1, failures)
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)


## One AA round at a hovering helicopter straight ahead at each whole distance: it hits from `near` to `far` wu only.
func _blind_zone(proj: Projectiles, w: MapWorld, stats: Dictionary, gun: Vehicle, weapon: String, near: int, far: int, failures: Array[String]) -> void:
	var hit_at: Array[int] = []
	for dist in range(1, 36):
		var heli := Vehicle.new()
		root.add_child(heli)
		heli.setup("helicopter", 1, w, stats["helicopter"], Vector2(gun.x, gun.z + dist))
		heli.altitude = Vehicle.HELI_CRUISE_ALTITUDE
		heli.health = 9999.0
		proj.vehicles = [gun, heli]
		var hits := [0]
		heli.hit.connect(func(_d: float) -> void: hits[0] += 1)
		gun._fire({"weapon": weapon})
		for i in 120:
			proj._physics_process(DT)
		if hits[0] > 0:
			hit_at.append(dist)
		heli.queue_free()
		proj._shots.clear()
	print("%s hits a cruising heli at %s wu" % [weapon, hit_at])
	if hit_at != Array(range(near, far + 1), TYPE_INT, "", null):
		failures.append("%s should hit a cruising heli from %d to %d wu, hit at %s" % [weapon, near, far, hit_at])


## The ASV's ground missile at a parked `kind` straight ahead at each whole distance up to 24 wu: it hits from `near` wu on.
func _ground_reach(proj: Projectiles, w: MapWorld, stats: Dictionary, asv: Vehicle, kind: String, near: int, failures: Array[String]) -> void:
	var hit_at: Array[int] = []
	for dist in range(3, 25):
		var other := Vehicle.new()
		root.add_child(other)
		other.setup(kind, 1, w, stats[kind], Vector2(asv.x, asv.z + dist))
		proj.vehicles = [asv, other]
		var hits := [0]
		other.hit.connect(func(_d: float) -> void: hits[0] += 1)
		asv._fire({"weapon": "asvMissile"})
		for i in 100:
			proj._physics_process(DT)
		if hits[0] > 0:
			hit_at.append(dist)
		other.queue_free()
		proj._shots.clear()
	print("asvMissile hits a parked %s at %s wu" % [kind, hit_at])
	if hit_at != Array(range(maxi(near, 3), 25), TYPE_INT, "", null):
		failures.append("asvMissile should hit a parked %s from %d wu on, hit at %s" % [kind, near, hit_at])
