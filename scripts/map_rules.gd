## Placement rules shared by the map generator and the map editor:
## - No buildings or other objects on roads, bridges or water. (A gate is the exception on a road: it belongs
##   across one. Objects made for the water, like sea rocks, may go in water.)
## - Every gate has a turret on each side, along its wall's line.
## - Every wall ends in a turret at both ends (the first cell past each end of a straight run of wall).
## Map-wide checks take `tile_at`: Callable(cell: Vector2i) -> int, the tile id there or -1 off the map.
class_name MapRules
extends RefCounted

const TURRET := [174, 214]


static func is_object(id: int) -> bool:
	var item = TileDb.get_tile(id).get("item")
	return item != null and item != "road"


static func is_gate(id: int) -> bool:
	return TileDb.get_tile(id).get("item") == "gate"


static func is_road(id: int) -> bool:
	return TileDb.get_tile(id).get("item") == "road"


static func is_bridge(id: int) -> bool:
	var t := TileDb.get_tile(id)
	return t.get("terrain") == "bridge" or str(t.get("shape", "")).begins_with("BNO_BRIGE")


## Water of any depth, shallow beach included.
static func is_water(id: int) -> bool:
	var t := TileDb.get_tile(id)
	var water: Array = t.get("water", [])
	return t.get("terrain") == "water" or (not water.is_empty() and water.max() > 0)


## Why `new_id` may not replace `current_id` ("" = it may).
static func placement_problem(current_id: int, new_id: int) -> String:
	if not is_object(new_id):
		return ""
	var for_water: bool = TileDb.get_tile(new_id).get("terrain") == "water"
	if is_bridge(current_id):
		return "No objects on bridges"
	if is_road(current_id) and not is_gate(new_id):
		return "No objects on roads (a gate may go across one)"
	if is_water(current_id) and not for_water:
		return "No objects in the water"
	return ""


## The two cells beside a gate along its wall's line. BNO_GATE_H sits on a north–south road, so its wall runs
## east–west; BNO_GATE_V the other way round.
static func gate_flanks(cell: Vector2i, gate_id: int) -> Array[Vector2i]:
	if str(TileDb.get_tile(gate_id).get("shape", "")).ends_with("_H"):
		return [cell + Vector2i(-1, 0), cell + Vector2i(1, 0)]
	return [cell + Vector2i(0, -1), cell + Vector2i(0, 1)]


## The turret that guards a gate: the gate owner's.
static func gate_turret(gate_id: int) -> int:
	var owner = TileDb.get_tile(gate_id).get("owner")
	return TURRET[clampi(int(owner) if owner != null else 0, 0, 1)]


static func is_wall(id: int) -> bool:
	return TileDb.get_tile(id).get("item") == "wall"


static func is_turret(id: int) -> bool:
	return TileDb.get_tile(id).get("item") == "turret"


## The way a wall tile runs: BNO_WALL_H along x, BNO_WALL_V along y.
static func wall_axis(id: int) -> Vector2i:
	return Vector2i(1, 0) if str(TileDb.get_tile(id).get("shape", "")).ends_with("_H") else Vector2i(0, 1)


static func _same_wall(a: int, b: int) -> bool:
	return is_wall(a) and is_wall(b) and wall_axis(a) == wall_axis(b)


## The cells just past both ends of the straight run of wall through `cell` (which holds wall tile `id`).
static func wall_ends(tile_at: Callable, cell: Vector2i, id: int) -> Array[Vector2i]:
	var axis := wall_axis(id)
	var out: Array[Vector2i] = []
	for dir in [-1, 1]:
		var c: Vector2i = cell + axis * dir
		while _same_wall(id, int(tile_at.call(c))):
			c += axis * dir
		out.append(c)
	return out


## The turret that closes a wall: the wall owner's.
static func wall_turret(wall_id: int) -> int:
	var owner = TileDb.get_tile(wall_id).get("owner")
	return TURRET[clampi(int(owner) if owner != null else 0, 0, 1)]


## What needs the turret at `cell`: "gate" (it stands beside one), and the axis of each wall it ends
## ("x" / "y"). Empty when it isn't a turret or nothing needs it.
static func turret_needed_by(tile_at: Callable, cell: Vector2i) -> Array[String]:
	var out: Array[String] = []
	if not is_turret(int(tile_at.call(cell))):
		return out
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = cell + d
		var id := int(tile_at.call(n))
		if is_gate(id) and cell in gate_flanks(n, id) and not "gate" in out:
			out.append("gate")
		if is_wall(id) and wall_axis(id) == Vector2i(absi(d.x), absi(d.y)):
			var axis := "x" if d.y == 0 else "y"
			if not axis in out:
				out.append(axis)
	return out


## Every rule broken on a whole map, as messages (empty = none).
static func violations(tile_at: Callable, cols: int, rows: int) -> Array[String]:
	var out: Array[String] = []
	for row in rows:
		for col in cols:
			var cell := Vector2i(col, row)
			var id := int(tile_at.call(cell))
			if is_gate(id):
				for f in gate_flanks(cell, id):
					if not is_turret(int(tile_at.call(f))):
						out.append("gate at %d,%d has no turret at %d,%d" % [col, row, f.x, f.y])
			if is_wall(id):
				for e in wall_ends(tile_at, cell, id):
					if not is_turret(int(tile_at.call(e))):
						out.append("wall at %d,%d ends without a turret at %d,%d" % [col, row, e.x, e.y])
	return out
