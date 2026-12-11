## Depot pads: on every map, a tank can pull its nose onto each depot's striped pad (not blocked there), is
## blocked a little further in, and only counts as "on the pad" on the entry side.
##   Godot --headless --path . -s tests/depot_test.gd
extends SceneTree


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var media := GamePaths.media()
	var fp: Array = Vehicle.FOOTPRINT["tank"]
	var checked := 0
	var failures: Array[String] = []
	for entry in maps:
		var rfm := RfmMap.load_path(media + str(entry["path"]))
		if rfm == null:
			continue
		var w := MapWorld.new()
		w.load_rfm(rfm)
		for d in w.depots:
			var cell: Vector2i = d["cell"]
			var e := w.depot_entry(cell.x, cell.y)
			var c := w.cell_center(cell.x, cell.y)
			var heading := atan2(-e.x, -e.y)  # facing into the depot
			# Nose half-way across the pad.
			var on_pad := c + e * (2.0 - MapWorld.DEPOT_PAD * 0.5 + float(fp[0]))
			# The tile in front may itself be blocked (a building next door): then the pad can't be reached; skip.
			var front := w.cell_at(c.x + e.x * 4.0, c.y + e.y * 4.0)
			if w.cell_blocks(front.x, front.y, "tank", -1, false):
				continue
			checked += 1
			if w.rect_blocked(on_pad.x, on_pad.y, heading, fp[0], fp[1], fp[2], "tank", -1, false):
				failures.append("%s depot %s: tank with its nose on the pad is blocked" % [entry["id"], cell])
			# The body starts past the pad; the original's ammo store only fills the north half of its cell (y −10…0 px,
			# `catalog/original-volumes.json`), so there the nose has to cross the centre line.
			var body_edge := 0.0 if d["kind"] == "ammoDepot" else 2.0 - MapWorld.DEPOT_PAD
			var inside := c + e * (body_edge - 0.4 + float(fp[0]))
			if not w.rect_blocked(inside.x, inside.y, heading, fp[0], fp[1], fp[2], "tank", -1, false):
				failures.append("%s depot %s: tank drives into the depot body" % [entry["id"], cell])
	for f in failures.slice(0, 20):
		printerr(f)
	print("depots checked: %d, failures: %d" % [checked, failures.size()])
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
