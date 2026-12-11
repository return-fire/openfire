## Tank anti-air, as the original: the barrel takes ~0.25 s to rise before the first AA shot, and the shell (40° up,
## easing level, capped at 55 px) has a blind zone under a cruising helicopter: it only reaches the helicopter's
## height ~10.7 wu out (the step's height span against the heli's altitude…+10 px, `sub_414D20`), and runs out at
## ~28.6 wu; the round's end point must be inside the helicopter's outline (`Projectiles.round_meets_vehicle`), so it
## connects from ~11 wu to ~28 wu ahead.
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
	# Blind zone: one AA shell at a hovering helicopter straight ahead at each distance.
	var results := {}
	for dist in [4.0, 6.0, 10.0, 12.0, 16.0, 22.0, 27.0, 34.0]:
		var heli := Vehicle.new()
		root.add_child(heli)
		heli.setup("helicopter", 1, w, stats["helicopter"], at + Vector2(0, dist))
		heli.altitude = Vehicle.HELI_CRUISE_ALTITUDE
		heli.health = 9999.0
		proj.vehicles = [tank, heli]
		var hits := [0]
		heli.hit.connect(func(_d: float) -> void: hits[0] += 1)
		tank._cooldown = 0.0
		tank._fire({"weapon": "tankShellAA"})
		for i in 120:
			proj._physics_process(DT)
		results[dist] = hits[0] > 0
		heli.queue_free()
		proj._shots.clear()
	print("hit a cruising heli at: ", results)
	for dist in results:
		var want: bool = dist >= 10.7 and dist <= 28.6
		if results[dist] != want:
			failures.append("AA shell at %.0f wu: %s (want %s)" % [dist, "hit" if results[dist] else "miss", "hit" if want else "miss"])
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
