## Gates go with the piece holding their bar (original record 0x44C628, op 19): on every map, knocking a turret beside a
## gate down one stage destroys that gate (40 ticks later), and a turret in the gate's passage does not.
##   Godot --headless --path . -s tests/gate_blast_test.gd
extends SceneTree


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var checked := 0
	var failures: Array[String] = []
	for entry in maps:
		var rfm := RfmMap.load_path(GamePaths.media() + str(entry["path"]))
		if rfm == null:
			continue
		var w := MapWorld.new()
		w.load_rfm(rfm)
		for g in w.gates:
			var bar_ew := str(w.tile_info(g.x, g.y).get("shape", "")) == "BNO_GATE_H"
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var c: Vector2i = g + d
				if not w.in_map(c.x, c.y) or w.tile_info(c.x, c.y).get("item") != "turret":
					continue
				if w.stage[w.idx(g.x, g.y)] == MapWorld.Stage.DESTROYED:
					continue
				checked += 1
				w._set_stage(c.x, c.y, MapWorld.Stage.DAMAGED)
				for t in MapWorld.RECORD_WAIT_TICKS:
					w.tick()  # the record blows the gate 40 ticks after the turret falls
				var blown: bool = w.stage[w.idx(g.x, g.y)] == MapWorld.Stage.DESTROYED
				if blown != (bar_ew == (d.y == 0)):
					failures.append("%s gate %s turret %s: blown=%s" % [entry["id"], g, c, blown])
	for f in failures.slice(0, 20):
		printerr(f)
	print("gate/turret pairs checked: %d, failures: %d" % [checked, failures.size()])
	print("FAIL" if failures or checked == 0 else "OK")
	quit(1 if failures or checked == 0 else 0)
