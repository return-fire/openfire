## Explosion record 0x44C628 round a fallen piece: walls, gates, berry and stone planters when they fall and gun towers
## at both stages give the east–west walls west and east of them, and the north–south walls north and south, a broken
## end facing them with fresh hit points (op 5), and blow the gates whose bar they held (op 19). A planter run over, a
## bush planter, or a wall across the line, breaks nothing. An online guest told of a crush does the same. The record
## does it 40 ticks after the piece falls (its clock waits for 11), so a run of gates falls one every 40 ticks, and a
## guest told of the stage changes late ends up with the host's map.
##   Godot --headless --path . -s tests/wall_record_test.gd
extends "res://tests/test_base.gd"

const C := Vector2i(64, 64)
const WALL_V := 172  # north–south
const WALL_H := 192  # east–west
const GATE_H := 191  # held from the west and east
const TOWER := 174
const BERRY := 136
const STONE := 137
const BUSH := 135


func _initialize() -> void:
	TileDb.ensure_loaded()

	# A gun tower with walls on all four sides along their line: both stages break them, the second changes nothing.
	var w := _world({C: TOWER, C + Vector2i(-1, 0): WALL_H, C + Vector2i(1, 0): WALL_H,
		C + Vector2i(0, -1): WALL_V, C + Vector2i(0, 1): WALL_V})
	_hit_walls(w, 3)
	w._set_stage(C.x, C.y, MapWorld.Stage.DAMAGED)
	_ticks(w, MapWorld.RECORD_WAIT_TICKS - 1)
	_check(_ends(w) == [0, 0, 0, 0] and _hits(w) == [3, 3, 3, 3], "tower damaged: the walls stand whole for 39 ticks (%s)" % [_ends(w)])
	_ticks(w, 1)
	_check(_ends(w) == [2, 1, 2, 1], "tower damaged: at the 40th tick wall ends W, E, N, S %s, expected [2, 1, 2, 1]" % [_ends(w)])
	_check(_hits(w) == [0, 0, 0, 0], "tower damaged: the walls' hit points start afresh (%s)" % [_hits(w)])
	_hit_walls(w, 3)
	w._set_stage(C.x, C.y, MapWorld.Stage.DESTROYED)
	_ticks(w, MapWorld.RECORD_WAIT_TICKS)
	_check(_ends(w) == [2, 1, 2, 1], "tower destroyed: wall ends %s, expected [2, 1, 2, 1]" % [_ends(w)])
	_check(_hits(w) == [3, 3, 3, 3], "tower destroyed: walls already broken there keep their damage (%s)" % [_hits(w)])

	# Walls across the line (north–south ones west and east, east–west ones north and south) are left whole.
	w = _world({C: TOWER, C + Vector2i(-1, 0): WALL_V, C + Vector2i(1, 0): WALL_V,
		C + Vector2i(0, -1): WALL_H, C + Vector2i(0, 1): WALL_H})
	w._set_stage(C.x, C.y, MapWorld.Stage.DAMAGED)
	_ticks(w, MapWorld.RECORD_WAIT_TICKS)
	_check(_ends(w) == [0, 0, 0, 0], "tower damaged: walls across the line got ends %s" % [_ends(w)])

	# A wall in a run that falls: the run's walls each side lose the end facing it, and the north–south wall at a
	# junction south of it its north end; one already broken at its far end ends up broken at both.
	w = _world({C: WALL_H, C + Vector2i(-1, 0): WALL_H, C + Vector2i(1, 0): WALL_H, C + Vector2i(0, 1): WALL_V})
	w.wall_ends[w.idx(C.x - 1, C.y)] = 1
	_destroy(w, C)
	_check(w.wall_ends[w.idx(C.x - 1, C.y)] == 3, "wall west of a fallen wall: ends %d, expected 3" % w.wall_ends[w.idx(C.x - 1, C.y)])
	_check(w.wall_ends[w.idx(C.x + 1, C.y)] == 1, "wall east of a fallen wall: ends %d, expected 1" % w.wall_ends[w.idx(C.x + 1, C.y)])
	_check(w.wall_ends[w.idx(C.x, C.y + 1)] == 1, "wall south of a fallen wall: ends %d, expected 1" % w.wall_ends[w.idx(C.x, C.y + 1)])

	# A gate that falls breaks the walls that held it.
	w = _world({C: GATE_H, C + Vector2i(-1, 0): WALL_H, C + Vector2i(1, 0): WALL_H})
	_destroy(w, C)
	var beside := [w.wall_ends[w.idx(C.x - 1, C.y)], w.wall_ends[w.idx(C.x + 1, C.y)]]
	_check(beside == [2, 1], "gate fell: wall ends W, E %s, expected [2, 1]" % [beside])

	# Berry and stone planters shot down break the wall and blow the gate beside them; the bush planter does neither.
	for p in [[BERRY, "berry", true], [STONE, "stone", true], [BUSH, "bush", false]]:
		w = _world({C: p[0], C + Vector2i(-1, 0): WALL_H, C + Vector2i(1, 0): GATE_H})
		_destroy(w, C)
		var broke: bool = w.wall_ends[w.idx(C.x - 1, C.y)] == 2
		var blew: bool = w.cell_stage(C.x + 1, C.y) == MapWorld.Stage.DESTROYED
		_check(broke == p[2] and blew == p[2], "%s planter shot: wall broken %s, gate blown %s, expected %s" % [p[1], broke, blew, p[2]])

	# A berry planter run over by a tank breaks nothing, though the game forgets the crush as soon as it is told.
	w = _world({C: BERRY, C + Vector2i(-1, 0): WALL_H, C + Vector2i(1, 0): GATE_H})
	w.cell_changed.connect(func(col: int, row: int) -> void: w.took_crush(col, row))
	var at := w.cell_center(C.x, C.y)
	var fp: Array = Vehicle.FOOTPRINT["tank"]
	w.crush_under(at.x, at.y, 0.0, fp[0], fp[1], fp[2], "tank")
	_ticks(w, MapWorld.RECORD_WAIT_TICKS)
	_check(w.cell_stage(C.x, C.y) == MapWorld.Stage.DESTROYED, "tank over a planter: stage %d, expected destroyed" % w.cell_stage(C.x, C.y))
	_check(w.wall_ends[w.idx(C.x - 1, C.y)] == 0, "planter run over: wall ends %d, expected 0" % w.wall_ends[w.idx(C.x - 1, C.y)])
	_check(w.cell_stage(C.x + 1, C.y) == MapWorld.Stage.INTACT, "planter run over: gate stage %d, expected intact" % w.cell_stage(C.x + 1, C.y))

	# An online guest: told the planter was run over, it breaks nothing; told it was shot, it does as the host.
	for crushed in [true, false]:
		w = _world({C: BERRY, C + Vector2i(-1, 0): WALL_H, C + Vector2i(1, 0): GATE_H})
		w.set_stage(C.x, C.y, MapWorld.Stage.DESTROYED, crushed)
		_ticks(w, MapWorld.RECORD_WAIT_TICKS)
		var broke: bool = w.wall_ends[w.idx(C.x - 1, C.y)] == 2
		var blew: bool = w.cell_stage(C.x + 1, C.y) == MapWorld.Stage.DESTROYED
		_check(broke != crushed and blew != crushed, "guest, planter %s: wall broken %s, gate blown %s" % ["run over" if crushed else "shot", broke, blew])
		_check(not w.crushed(C.x, C.y), "guest: crush mark kept after the stage change: %s" % w.crushed(C.x, C.y))
	_gate_run()
	_host_and_guest()
	_finish()


## A tower holding the first of three gates in a row (each holding the next by its bar): they fall one every 40 ticks.
func _gate_run() -> void:
	var w := _world({C: TOWER, C + Vector2i(1, 0): GATE_H, C + Vector2i(2, 0): GATE_H, C + Vector2i(3, 0): GATE_H})
	w._set_stage(C.x, C.y, MapWorld.Stage.DAMAGED)
	var fell := []
	for t in 4 * MapWorld.RECORD_WAIT_TICKS:
		w.tick()
		for k in range(1, 4):
			if w.cell_stage(C.x + k, C.y) == MapWorld.Stage.DESTROYED and fell.size() < k:
				fell.append(t + 1)
	_check(fell == [40, 80, 120], "a run of gates falls one every 40 ticks (at %s)" % [fell])


## The host shoots down a tower beside walls and a run of gates; an online guest hears of each stage change 7 ticks
## later (`Game.net_cell` → `set_stage`) and runs the records itself: both end with the same map.
func _host_and_guest() -> void:
	var cells := {C: TOWER, C + Vector2i(-1, 0): WALL_H, C + Vector2i(0, -1): WALL_V, C + Vector2i(0, 1): WALL_V,
		C + Vector2i(1, 0): GATE_H, C + Vector2i(2, 0): GATE_H, C + Vector2i(3, 0): WALL_H}
	var host := _world(cells)
	var guest := _world(cells)
	var mail := []  # [tick due, col, row, stage, crushed]
	var now := [0]
	var post := func(col: int, row: int) -> void:
		mail.append([now[0] + 7, col, row, host.cell_stage(col, row), host.crushed(col, row)])
	host.cell_changed.connect(post)
	while host.cell_stage(C.x, C.y) != MapWorld.Stage.DESTROYED:
		host.damage_cell(C.x, C.y, "shell")
	for t in 300:
		now[0] = t + 1
		host.tick()
		guest.tick()
		while not mail.is_empty() and int(mail[0][0]) <= now[0]:
			var m: Array = mail.pop_front()
			guest.set_stage(m[1], m[2], m[3], m[4])
	_check(host.stage == guest.stage and host.wall_ends == guest.wall_ends,
		"host and a guest told 7 ticks late end with the same map (stages equal %s, wall ends equal %s)" % [host.stage == guest.stage, host.wall_ends == guest.wall_ends])
	_check(host.cell_stage(C.x + 2, C.y) == MapWorld.Stage.DESTROYED and host.wall_ends[host.idx(C.x + 3, C.y)] == 1,
		"…the gate run fell and broke the west end of the wall after it")
	host.cell_changed.disconnect(post)


func _ticks(w: MapWorld, n: int) -> void:
	for i in n:
		w.tick()


## A blank map with these map bytes at these cells.
func _world(cells: Dictionary) -> MapWorld:
	var rfm := RfmMap.blank()
	for c in cells:
		rfm.set_tile(c.x, c.y, cells[c])
	var w := MapWorld.new()
	w.load_rfm(rfm)
	return w


## Shoots `c` down, then waits out its record.
func _destroy(w: MapWorld, c: Vector2i) -> void:
	while w.cell_stage(c.x, c.y) != MapWorld.Stage.DESTROYED:
		w.damage_cell(c.x, c.y, "shell")
	_ticks(w, MapWorld.RECORD_WAIT_TICKS)


## West, east, north and south of C.
func _round() -> Array[Vector2i]:
	return [C + Vector2i(-1, 0), C + Vector2i(1, 0), C + Vector2i(0, -1), C + Vector2i(0, 1)]


func _ends(w: MapWorld) -> Array:
	return _round().map(func(c: Vector2i) -> int: return w.wall_ends[w.idx(c.x, c.y)])


func _hits(w: MapWorld) -> Array:
	return _round().map(func(c: Vector2i) -> int: return w.hits[w.idx(c.x, c.y)])


func _hit_walls(w: MapWorld, n: int) -> void:
	for c in _round():
		for k in n:
			w.damage_cell(c.x, c.y, "shell")
