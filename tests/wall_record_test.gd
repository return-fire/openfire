## Explosion record 0x44C628 round a fallen piece: walls, gates, berry and stone planters when they fall and gun towers
## at both stages give the east–west walls west and east of them, and the north–south walls north and south, a broken
## end facing them with fresh hit points (op 5), and blow the gates whose bar they held (op 19). A planter run over, a
## bush planter, or a wall across the line, breaks nothing. An online guest told of a crush does the same.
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
	_check(_ends(w) == [2, 1, 2, 1], "tower damaged: wall ends W, E, N, S %s, expected [2, 1, 2, 1]" % [_ends(w)])
	_check(_hits(w) == [0, 0, 0, 0], "tower damaged: the walls' hit points start afresh (%s)" % [_hits(w)])
	_hit_walls(w, 3)
	w._set_stage(C.x, C.y, MapWorld.Stage.DESTROYED)
	_check(_ends(w) == [2, 1, 2, 1], "tower destroyed: wall ends %s, expected [2, 1, 2, 1]" % [_ends(w)])
	_check(_hits(w) == [3, 3, 3, 3], "tower destroyed: walls already broken there keep their damage (%s)" % [_hits(w)])

	# Walls across the line (north–south ones west and east, east–west ones north and south) are left whole.
	w = _world({C: TOWER, C + Vector2i(-1, 0): WALL_V, C + Vector2i(1, 0): WALL_V,
		C + Vector2i(0, -1): WALL_H, C + Vector2i(0, 1): WALL_H})
	w._set_stage(C.x, C.y, MapWorld.Stage.DAMAGED)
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
	_check(w.cell_stage(C.x, C.y) == MapWorld.Stage.DESTROYED, "tank over a planter: stage %d, expected destroyed" % w.cell_stage(C.x, C.y))
	_check(w.wall_ends[w.idx(C.x - 1, C.y)] == 0, "planter run over: wall ends %d, expected 0" % w.wall_ends[w.idx(C.x - 1, C.y)])
	_check(w.cell_stage(C.x + 1, C.y) == MapWorld.Stage.INTACT, "planter run over: gate stage %d, expected intact" % w.cell_stage(C.x + 1, C.y))

	# An online guest: told the planter was run over, it breaks nothing; told it was shot, it does as the host.
	for crushed in [true, false]:
		w = _world({C: BERRY, C + Vector2i(-1, 0): WALL_H, C + Vector2i(1, 0): GATE_H})
		w.set_stage(C.x, C.y, MapWorld.Stage.DESTROYED, crushed)
		var broke: bool = w.wall_ends[w.idx(C.x - 1, C.y)] == 2
		var blew: bool = w.cell_stage(C.x + 1, C.y) == MapWorld.Stage.DESTROYED
		_check(broke != crushed and blew != crushed, "guest, planter %s: wall broken %s, gate blown %s" % ["run over" if crushed else "shot", broke, blew])
		_check(not w.crushed(C.x, C.y), "guest: crush mark kept after the stage change: %s" % w.crushed(C.x, C.y))
	_finish()


## A blank map with these map bytes at these cells.
func _world(cells: Dictionary) -> MapWorld:
	var rfm := RfmMap.blank()
	for c in cells:
		rfm.set_tile(c.x, c.y, cells[c])
	var w := MapWorld.new()
	w.load_rfm(rfm)
	return w


func _destroy(w: MapWorld, c: Vector2i) -> void:
	while w.cell_stage(c.x, c.y) != MapWorld.Stage.DESTROYED:
		w.damage_cell(c.x, c.y, "shell")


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
