## Running over bushes and planters (`MapWorld.crush_under`, original `sub_4028C0`): the cell goes with the crush record
## (a crunch, leaves, no blast or flash), however far the tank's centre is from the cell when its front reaches it,
## not with the explosion of a shot one.
##   Godot --headless --path godot --fixed-fps 60 -s tests/crush_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	for byte in [129, 131, 135, 136, 137]:
		var found := false
		for entry: Dictionary in entries:
			var game := Game.new()
			root.add_child(game)
			game.start(entry, Game.Mode.SOLO)
			game.turrets._turrets.clear()
			var w := game.world
			var cell := Vector2i(-1, -1)
			for row in MapWorld.ROWS:
				for col in MapWorld.COLS:
					if cell.x < 0 and w.tile_id(col, row) == byte:
						cell = Vector2i(col, row)
			if cell.x < 0:
				game.queue_free()
				await process_frame
				continue
			found = true
			var heard: Array[String] = []
			game.fx.played.connect(func(kind: String, _at: Vector3, _s: float) -> void: heard.append(kind))
			# A tank driving east whose front has just reached the cell's collision box: its centre is the box's
			# half-width plus its own front reach west of the cell centre.
			var c := w.cell_center(cell.x, cell.y)
			var half := 0.0
			for p in w.cell_volumes(cell.x, cell.y)[0]:
				half = maxf(half, absf(p.x - c.x))
			var fp: Array = Vehicle.FOOTPRINT["tank"]
			w.crush_under(c.x - half - float(fp[0]) + 0.05, c.y, PI / 2, fp[0], fp[1], fp[2], "tank")
			for i in 3:
				await process_frame
			var shape := str(TileDb.get_tile(byte).get("shape"))
			_check(w.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED and heard.has("building:%s:1" % shape) and not heard.has("building:%s:0" % shape),
				"%s run over from %.1f units away: crushed, not blown up (%s)" % [shape, half + float(fp[0]), heard])
			game.queue_free()
			await process_frame
			break
		if not found:
			print("skip  byte %d is on no map" % byte)
	for f in failures:
		printerr(f)
	print("OK" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
