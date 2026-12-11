## Building and vegetation collision volumes from RFire.bin (shape +8 lists, tiles.json `volumes`): the shapes keep
## x east / y south, vehicles meet the volumes (not the cell), and a fast tank crushes every bush that would have
## stopped a slow one.
##   Godot --headless --path . -s tests/volume_test.gd
extends "res://tests/test_base.gd"

## A blank map with `id` at cell (10, 10), centre (−212, 212).
func _world(id: int) -> MapWorld:
	var rfm := RfmMap.blank()
	rfm.set_tile(10, 10, id)
	var w := MapWorld.new()
	w.load_rfm(rfm)
	return w


func _blocked(w: MapWorld, kind: String, dx: float, dz: float, heading: float, team: int = -1, crushing: bool = false) -> bool:
	var c := w.cell_center(10, 10)
	var fp: Array = Vehicle.FOOTPRINT[kind]
	return w.rect_blocked(c.x + dx, c.y + dz, heading, fp[0], fp[1], fp[2], kind, team, crushing)


func _init() -> void:
	verbose = false


func _initialize() -> void:
	TileDb.ensure_loaded()
	# BNO_WTOWER_NE (175): ±6.5 px box at (−9.5, −9.5) px, i.e. the north-west corner.
	var w := _world(175)
	var box := Rect2(w.cell_box_center(10, 10) - w.cell_center(10, 10) - w.cell_box(10, 10), w.cell_box(10, 10) * 2.0)
	_check(box.position.is_equal_approx(Vector2(-2.0, 0.375)) and box.size.is_equal_approx(Vector2(1.625, 1.625)), "WTOWER_NE box %s" % box)
	# Hospital W (168): x −0.5…15.5 px. A tank (±7.5 px wide) facing north just west of it passes, a little east is stopped.
	w = _world(168)
	_check(not _blocked(w, "tank", -8.5 / 8.0, 0.0, 0.0), "tank west of the hospital W body is blocked")
	_check(_blocked(w, "tank", -7.5 / 8.0, 0.0, 0.0), "tank touching the hospital W body passes")
	# Fuel N (190): octagon 5 px south of the centre; the pump pad 12 px north is open.
	w = _world(190)
	_check(not _blocked(w, "jeep", 0.0, 1.5 + 7.5 / 8.0, 0.0), "jeep on the fuel N pad is blocked")
	_check(_blocked(w, "jeep", 0.0, 0.3 + 7.5 / 8.0, PI), "jeep inside the fuel N octagon passes")
	# Gate H (191): ±16 × ±1 px bar; an enemy tank's nose (11.25 px) stops at the bar.
	w = _world(191)
	_check(not _blocked(w, "tank", 0.0, -12.5 / 8.0, 0.0), "tank short of the gate bar is blocked")
	_check(_blocked(w, "tank", 0.0, -12.0 / 8.0, 0.0), "tank into the gate bar passes")
	_check(w.cell_box(10, 10).y >= MapWorld.GATE_ROUND_HALF, "rounds see the gate bar thinner than GATE_ROUND_HALF")
	# Walls are kept as ported: ±10 px thick.
	w = _world(172)
	_check(w.cell_box(10, 10).is_equal_approx(Vector2(MapWorld.WALL_HALF_THICK, 2.0)), "wall box changed: %s" % w.cell_box(10, 10))
	# Bush 2 (122): ±3.75 px. Every slow-tank pose it stops, a fast tank crushes; a tank beside it keeps it.
	var fp: Array = Vehicle.FOOTPRINT["tank"]
	var stopped := 0
	for bush in [120, 122, 133, 135]:
		# One world per bush (a map load is 30 ms; 10,000 of them made this test take five minutes): each pose puts
		# the bush back first.
		w = _world(bush)
		for ix in range(-12, 13):
			for iz in range(-12, 13):
				for heading in [0.0, 0.4, PI / 4.0, 1.2]:
					w.set_stage(10, 10, MapWorld.Stage.INTACT)
					w.took_crush(10, 10)
					var dx := ix * 0.25
					var dz := iz * 0.25
					if not _blocked(w, "tank", dx, dz, heading):
						continue
					stopped += 1
					_check(not _blocked(w, "tank", dx, dz, heading, -1, true), "fast tank stopped by bush %d" % bush)
					var c := w.cell_center(10, 10)
					w.crush_under(c.x + dx, c.y + dz, heading, fp[0], fp[1], fp[2], "tank")
					_check(w.cell_stage(10, 10) == MapWorld.Stage.DESTROYED, "bush %d at (%.2f, %.2f) blocks but isn't crushed" % [bush, dx, dz])
	_check(stopped > 100, "only %d blocked poses" % stopped)
	w = _world(122)
	var c := w.cell_center(10, 10)
	w.crush_under(c.x - 12.0 / 8.0, c.y, 0.0, fp[0], fp[1], fp[2], "tank")
	_check(w.cell_stage(10, 10) == MapWorld.Stage.INTACT, "tank beside bush 2 crushed it")
	w.crush_under(c.x, c.y, 0.0, Vehicle.FOOTPRINT["jeep"][0], Vehicle.FOOTPRINT["jeep"][1], Vehicle.FOOTPRINT["jeep"][2], "jeep")
	_check(w.cell_stage(10, 10) == MapWorld.Stage.INTACT, "jeep crushed a bush")
	# Tents (173, ±8 × ±6 px): the jeep crushes them too (`sub_402CD0`).
	w = _world(173)
	_check(not _blocked(w, "jeep", 0.0, 0.0, 0.0, -1, true), "fast jeep stopped by a tent")
	c = w.cell_center(10, 10)
	w.crush_under(c.x, c.y, 0.0, Vehicle.FOOTPRINT["jeep"][0], Vehicle.FOOTPRINT["jeep"][1], Vehicle.FOOTPRINT["jeep"][2], "jeep")
	_check(w.cell_stage(10, 10) == MapWorld.Stage.DESTROYED, "jeep did not crush a tent")
	for f in failures.slice(0, 20):
		printerr(f)
	print("volume checks failed: %d" % failures.size())
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
