## Jeep floats hold the jeep up from the press (the original's sink checks read the target, state +132, not the
## inflation +128): a jeep in deep water that blows them out doesn't drown while they fill (about a second), and one
## that doesn't drowns.
##   Godot --headless --path . --fixed-fps 60 -s tests/jeep_float_test.gd
extends SceneTree

const DT := 1.0 / 60.0


func _initialize() -> void:
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]
	var rfm := RfmMap.blank()  # it all happens at sea off the map's edge, so any map will do (CI has none of the original's)
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var failures: Array[String] = []
	# Open sea off the map edge.
	var at := Vector2(0, -280)
	if w.water_level(at.x, at.y) != 2:
		failures.append("test spot isn't deep water (level %d)" % w.water_level(at.x, at.y))
	for floats in [true, false]:
		var jeep := Vehicle.new()
		root.add_child(jeep)
		jeep.setup("jeep", 0, w, stats["jeep"], at)
		var mid_fill_ok := true
		for i in 120:
			jeep.tick(DT, {"secondary": floats and i == 0})
			if i == 30 and floats and (jeep.tire_inflation >= 1.0 or jeep.drowned):
				mid_fill_ok = false
		print("floats %-5s: inflation %.2f, drowned %s" % [floats, jeep.tire_inflation, jeep.drowned])
		if floats and (jeep.drowned or not mid_fill_ok):
			failures.append("a jeep that blew its floats out in deep water drowned while they filled")
		if not floats and not jeep.drowned:
			failures.append("a jeep without floats survived two seconds in deep water")
		jeep.queue_free()
	for f in failures:
		printerr(f)
	print("OK" if failures.is_empty() else "FAILED")
	quit(1 if not failures.is_empty() else 0)
