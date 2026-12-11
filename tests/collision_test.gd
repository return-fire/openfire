## Collision check over every map: on each road tile with solid structures on both sides (a street between
## buildings, walls or trees), every ground vehicle must fit, and must be able to drive through it from two road
## tiles back along the road, both ways, straight and 10° off-line (road assist must line the vehicle up).
##   Godot --headless --path . -s tests/collision_test.gd
extends SceneTree

const KINDS := ["jeep", "tank", "asv"]


func _init() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle-stats.json"))["vehicles"]
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var media := GamePaths.media()
	# One vehicle per kind, reset for every drive (building models each time is slow).
	var cars := {}
	var corridors := 0
	var checks := 0
	var failures: Array[String] = []
	for entry in maps:
		var rfm := RfmMap.load_path(media + str(entry["path"]))
		if rfm == null:
			continue
		var w := MapWorld.new()
		w.load_rfm(rfm)
		for kind in KINDS:
			if cars.has(kind):
				cars[kind].free()
			var car := Vehicle.new()
			root.add_child(car)
			car.setup(kind, -1, w, stats[kind], Vector2.ZERO)
			cars[kind] = car
		for row in range(2, MapWorld.ROWS - 2):
			for col in range(2, MapWorld.COLS - 2):
				var t := w.tile_info(col, row)
				if t.get("item") != "road" or not (t.get("variant") in ["NS", "EW"]):
					continue
				var ns: bool = t.get("variant") == "NS"
				# Neighbours across the road (west/east for a north–south road, north/south for east–west).
				var a := Vector2i(col - 1, row) if ns else Vector2i(col, row - 1)
				var b := Vector2i(col + 1, row) if ns else Vector2i(col, row + 1)
				if not (w.cell_blocks(a.x, a.y, "tank", -1, false) and w.cell_blocks(b.x, b.y, "tank", -1, false)):
					continue
				corridors += 1
				var c := w.cell_center(col, row)
				var axis := Vector2(0, 1) if ns else Vector2(1, 0)
				for kind in KINDS:
					var fp: Array = Vehicle.FOOTPRINT[kind]
					for dir in [1.0, -1.0]:
						var heading: float = atan2(axis.x * dir, axis.y * dir)
						checks += 1
						if w.rect_blocked(c.x, c.y, heading, fp[0], fp[1], fp[2], kind, -1, false):
							failures.append("%s %s (%d,%d) %s: does not fit standing on the road" % [entry["id"], rfm.map_name, col, row, kind])
							continue
						# Only drive where the road itself runs on: the two tiles leading in and the corridor tile must be road
						# (some map roads end at a building or a gate, which is meant to stop you).
						var on_road := true
						for back in [1, 2, -1]:  # two tiles leading in and the tile after (no dead ends)
							var bc: Vector2i = Vector2i(col, row) - Vector2i(int(axis.x * dir), -int(axis.y * dir)) * back
							if w.tile_info(bc.x, bc.y).get("item") != "road":
								on_road = false
						if not on_road:
							continue
						# The two lead-in tiles must run along the street (straight road, junction or bridge the same way). On a cross
						# road, road assist rightly turns a hands-off vehicle onto that road; a player steers into the street instead.
						var along := true
						for back in [1, 2]:
							var lc: Vector2i = Vector2i(col, row) - Vector2i(int(axis.x * dir), -int(axis.y * dir)) * back
							var lp := w.cell_center(lc.x, lc.y)
							var yaw := w.road_assist_yaw(lp.x, lp.y, heading)
							if is_nan(yaw) or absf(angle_difference(yaw, heading)) > 0.01:
								along = false
						if not along:
							continue
						for skew in [0.0, deg_to_rad(10.0)]:
							var start: Vector2 = c - axis * dir * MapWorld.TILE * 2.0
							if w.rect_blocked(start.x, start.y, heading + skew, fp[0], fp[1], fp[2], kind, -1, false):
								continue  # nothing to drive in from (dead end or junction clutter)
							if w.water_level(start.x, start.y) > 0:
								continue
							checks += 1
							var v: Vehicle = cars[kind]
							v.x = start.x
							v.z = start.y
							v.heading = heading + skew
							v.drive_speed = 0.0
							v.fuel = v.max_fuel
							var passed := false
							for i in 240:
								v.tick(1.0 / 60.0, {"throttle": 1.0})
								if (Vector2(v.x, v.z) - c).dot(axis * dir) > 0.5:
									passed = true
									break
							if not passed:
								failures.append("%s %s (%d,%d) %s dir %+d skew %d°: stuck at (%.1f, %.1f)" % [entry["id"], rfm.map_name, col, row, kind, dir, rad_to_deg(skew), v.x - c.x, v.z - c.y])
	print("corridors: %d  checks: %d  failures: %d" % [corridors, checks, failures.size()])
	var by_kind := {}
	for f in failures:
		for k in KINDS:
			if (" %s " % k) in f:
				by_kind[k] = by_kind.get(k, 0) + 1
	print("failures by vehicle: ", by_kind)
	print("straight-line failures: ", failures.filter(func(f: String) -> bool: return "skew 0°" in f or "does not fit" in f).size())
	for f in failures.slice(0, 40):
		print("  FAIL ", f)
	quit(1 if not failures.is_empty() else 0)
