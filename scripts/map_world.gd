## Game-logic view of an RFM map: tile state, damage, driving surface, water and blocking.
## World units follow the web remake: 4 wu per tile, x east, z north, map centred on 0.
## Godot space is (x, y, -z), see `to_3d`.
class_name MapWorld
extends RefCounted

signal cell_changed(col: int, row: int)

const COLS := 128
const ROWS := 128
const TILE := 4.0
const HALF := 256.0
const PX_PER_WORLD := 8.0

enum Stage { INTACT, DAMAGED, DESTROYED }
enum Span { NONE, EW, NS }

## Original structure damage per hit (`STRUCTURE_HIT_POINTS`).
const BRIDGE_DECK_HP := 5
const HIT_POINTS := {"shell": 1, "grenade": 1, "missile": 2, "heliMissile": 4}

## Straight wall half thickness (10 px), see `cell_box`.
const WALL_HALF_THICK := 10.0 / 8.0
## Collision half-extents (wu) per solid class, always inside the 4 wu cell so a one-tile road between two
## buildings stays open (see `cell_box`, which also thins walls and gates along their axis).
const SOLID_HALF := {"struct": 1.9, "gate": 1.9, "palm": 0.35, "bush": 0.55, "rock": 0.85, "tent": 1.4}

var rfm: RfmMap
var tiles := PackedByteArray()
var stage := PackedByteArray()
var hits := PackedInt32Array()
var span := PackedByteArray()
## Wall end damage bits (original explosion script 0x44C628): 1 = west/north end broken, 2 = east/south end.
var wall_ends := PackedByteArray()

var bunkers: Array = [[], []]
var flag_buildings: Array = [[], []]
var turrets: Array[Vector2i] = []
var gates: Array[Vector2i] = []
var depots: Array = []  # [{cell, kind, owner}]


static func to_3d(x: float, z: float, y: float = 0.0) -> Vector3:
	return Vector3(x, y, -z)


func load_rfm(map: RfmMap) -> void:
	TileDb.ensure_loaded()
	rfm = map
	tiles = map.tiles.duplicate()
	stage.resize(COLS * ROWS)
	stage.fill(0)
	hits.resize(COLS * ROWS)
	hits.fill(0)
	wall_ends.resize(COLS * ROWS)
	wall_ends.fill(0)
	_compute_spans()
	for row in ROWS:
		for col in COLS:
			var t := tile_info(col, row)
			var item = t.get("item")
			var owner = t.get("owner")
			var cell := Vector2i(col, row)
			match item:
				"bunker":
					bunkers[int(owner)].append(cell)
				"flagBuilding":
					flag_buildings[int(owner)].append(cell)
				"turret":
					turrets.append(cell)
				"gate":
					gates.append(cell)
				"fuelDepot", "ammoDepot":
					depots.append({"cell": cell, "kind": item, "owner": int(owner)})


func idx(col: int, row: int) -> int:
	return row * COLS + col


func in_map(col: int, row: int) -> bool:
	return col >= 0 and row >= 0 and col < COLS and row < ROWS


func tile_id(col: int, row: int) -> int:
	return tiles[idx(col, row)] if in_map(col, row) else 1


func tile_info(col: int, row: int) -> Dictionary:
	if not in_map(col, row):
		return {"terrain": "water"}  # the open sea round the map
	return TileDb.get_tile(tiles[idx(col, row)])


func cell_stage(col: int, row: int) -> int:
	return stage[idx(col, row)] if in_map(col, row) else Stage.INTACT


func cell_at(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x + HALF) / TILE), floori((HALF - z) / TILE))


func cell_center(col: int, row: int) -> Vector2:
	return Vector2((col + 0.5) * TILE - HALF, HALF - (row + 0.5) * TILE)


## Vehicles may go a little way out into the open sea round the map (where the submarine lives).
const OFF_MAP_MARGIN := 40.0


func clamp_xz(p: Vector2) -> Vector2:
	var m := HALF + OFF_MAP_MARGIN
	return Vector2(clampf(p.x, -m, m), clampf(p.y, -m, m))


# ── bridges ───────────────────────────────────────────────────────────────────


## Bridge ends are typed: 49 is a bridge's west end and 50 its east end, 69 the north end and 70 the south end.
## A span runs from an opening end to the next closing one, so two bridges on one row or column don't get a deck
## over the water between them.
const BRIDGE_OPEN_EW := 49
const BRIDGE_CLOSE_EW := 50
const BRIDGE_OPEN_NS := 69
const BRIDGE_CLOSE_NS := 70


func _compute_spans() -> void:
	span.resize(COLS * ROWS)
	span.fill(Span.NONE)
	for row in ROWS:
		var open := -1
		for col in COLS:
			var id := tile_id(col, row)
			if id == BRIDGE_OPEN_EW:
				open = col
			elif id == BRIDGE_CLOSE_EW and open >= 0:
				for c in range(open + 1, col):
					if TileDb.get_tile(tile_id(c, row)).get("bridgeDeckEligible", false):
						span[idx(c, row)] = Span.EW
				open = -1
	for col in COLS:
		var open := -1
		for row in ROWS:
			var id := tile_id(col, row)
			if id == BRIDGE_OPEN_NS:
				open = row
			elif id == BRIDGE_CLOSE_NS and open >= 0:
				for r in range(open + 1, row):
					if span[idx(col, r)] == Span.NONE and TileDb.get_tile(tile_id(col, r)).get("bridgeDeckEligible", false):
						span[idx(col, r)] = Span.NS
				open = -1


## Deck axis for a cell carrying an intact bridge (span or BRIGE tile), else NONE.
func bridge_axis(col: int, row: int) -> int:
	if not in_map(col, row) or stage[idx(col, row)] == Stage.DESTROYED:
		return Span.NONE
	if span[idx(col, row)] != Span.NONE:
		return span[idx(col, row)]
	var shape = tile_info(col, row).get("shape")
	if shape == "BNO_BRIGE_H":
		return Span.EW
	if shape == "BNO_BRIGE_V":
		return Span.NS
	return Span.NONE


# ── surface & water ───────────────────────────────────────────────────────────


## `sub_4381B0`: 0 land, 1 shallow, 2 deep. Off the map is open sea.
func water_level(x: float, z: float) -> int:
	var c := cell_at(x, z)
	var centre := cell_center(c.x, c.y)
	return int(cell_water(c.x, c.y)[water_square(x - centre.x, z - centre.y)])


## The water levels of `water_level` over a whole cell: `TileDb.sub` rows of as many squares, from its north-west
## corner (see `water_square`). For callers that need many points of one cell, as the AI's path costs do, it looks
## the tile up once. Shared with the tile data: read it, never change it.
func cell_water(col: int, row: int) -> Array:
	if not in_map(col, row):
		return _even_water(2)
	if bridge_axis(col, row) != Span.NONE:
		return _even_water(0)
	var t := tile_info(col, row)
	if span[idx(col, row)] != Span.NONE or str(t.get("shape", "")).begins_with("BNO_BRIGE"):
		# Destroyed span: the sea underneath.
		if stage[idx(col, row)] == Stage.DESTROYED:
			return _even_water(2)
	var w: Array = t.get("water", [])
	return _even_water(0) if w.is_empty() else w


## Which square of `cell_water` holds the point `dx` east and `dz` north of the cell's centre.
static func water_square(dx: float, dz: float) -> int:
	var n := TileDb.sub
	var sx := clampi(floori((dx + TILE * 0.5) / TILE * n), 0, n - 1)
	var sy := clampi(floori((TILE * 0.5 - dz) / TILE * n), 0, n - 1)
	return sy * n + sx


## `cell_water` of a cell all at one level, per level.
static var _even := [[], [], []]


static func _even_water(level: int) -> Array:
	if (_even[level] as Array).size() != TileDb.sub * TileDb.sub:
		var a := []
		a.resize(TileDb.sub * TileDb.sub)
		a.fill(level)
		a.make_read_only()
		_even[level] = a
	return _even[level]


## "road" | "bridge" | "sand" | "water"
func surface(x: float, z: float) -> String:
	var c := cell_at(x, z)
	if not in_map(c.x, c.y):
		return "water"
	if bridge_axis(c.x, c.y) != Span.NONE:
		return "bridge"
	var t := tile_info(c.x, c.y)
	if t.get("item") == "road":
		return "bridge" if t.get("variant") == "BW" else "road"
	return "water" if water_level(x, z) > 0 else "sand"


## `driveSpeedMultiplier`.
static func drive_speed_multiplier(surf: String, jeep_tires_inflated: bool = false) -> float:
	if surf == "water":
		return 0.25 if jeep_tires_inflated else 0.75
	if jeep_tires_inflated:
		return 655.0 / 65536.0
	return 1.2 if surf == "road" or surf == "bridge" else 1.0


## `getRoadAssistTargetYaw`: road / bridge axis nearest the current heading, else NAN.
func road_assist_yaw(x: float, z: float, yaw: float) -> float:
	var c := cell_at(x, z)
	if not in_map(c.x, c.y):
		return NAN
	var axis := bridge_axis(c.x, c.y)
	var t := tile_info(c.x, c.y)
	if axis == Span.NONE and t.get("item") == "road":
		match t.get("variant"):
			"NS":
				return _nearest_yaw(yaw, [0.0, PI])
			"EW":
				return _nearest_yaw(yaw, [PI / 2, -PI / 2])
			"X":
				return _nearest_yaw(yaw, [0.0, PI / 2, PI, -PI / 2])
			"BW":
				axis = Span.NS if t.get("bridgeEnd") == "NS" else Span.EW
	if axis == Span.EW:
		return _nearest_yaw(yaw, [PI / 2, -PI / 2])
	if axis == Span.NS:
		return _nearest_yaw(yaw, [0.0, PI])
	return NAN


static func _nearest_yaw(current: float, candidates: Array) -> float:
	var best: float = candidates[0]
	for c in candidates:
		if absf(angle_difference(current, c)) < absf(angle_difference(current, best)):
			best = c
	return best


# ── solids ────────────────────────────────────────────────────────────────────


## Collision class of a cell right now: "", struct, gate, palm, bush, rock, tent.
func solid_class(col: int, row: int) -> String:
	if not in_map(col, row) or stage[idx(col, row)] == Stage.DESTROYED:
		return ""
	var t := tile_info(col, row)
	var item = t.get("item")
	var shape = t.get("shape")
	match item:
		null, "road", "bunker":
			return ""
		"bed":
			# Like a bush: blocks the jeep, tanks and ASVs crush it, a hit destroys it (`objectGameplayCatalog` bed).
			return "palm" if shape == "BNO_TREE_S" else "bush"
		"palm":
			return "palm"
		"bush":
			return "palm" if shape == "BNO_TREE_S" else "bush"
		"rock":
			return "rock"
		"gate":
			return "gate"
		"buildingTent":
			return "tent"
		_:
			return "struct"


func cell_owner(col: int, row: int) -> int:
	var o = tile_info(col, row).get("owner")
	return -1 if o == null else int(o)


## Whether a ground vehicle of `kind` (team `team`) is stopped by this cell. `crushing`: moving forward fast.
func cell_blocks(col: int, row: int, kind: String, team: int, crushing: bool) -> bool:
	match solid_class(col, row):
		"":
			return false
		"struct":
			return true
		"gate":
			return cell_owner(col, row) != team
		"palm":
			return true
		"bush":
			return kind == "jeep" or not crushing  # `sub_4028C0`
		"tent":
			return not crushing  # `sub_402CD0`: crushed by the jeep too
		"rock":
			return kind == "jeep"
	return false


## Depots are driven onto from one side: a hazard-striped pad along that edge is open ground. Fuel depots face
## the way their tile says (BNO_FUEL_N/S/E/W, the side the original's pump and striped pad are on); ammo depots
## face south, like the original's ammo store. Returns the entry direction (x east, z north), or ZERO.
const DEPOT_PAD := 1.25


func depot_entry(col: int, row: int) -> Vector2:
	var t := tile_info(col, row)
	match t.get("item"):
		"ammoDepot":
			return Vector2(0, -1)
		"fuelDepot":
			var shape := str(t.get("shape", ""))
			if shape.ends_with("_N"):
				return Vector2(0, 1)
			if shape.ends_with("_E"):
				return Vector2(1, 0)
			if shape.ends_with("_W"):
				return Vector2(-1, 0)
			return Vector2(0, -1)
	return Vector2.ZERO


## Collision volumes of a solid cell, as convex polygons in world x, z: the original shape's volume list (RFire.bin
## shape +8, met by `sub_425E50` → `sub_414BF0` → `sub_414000`; `catalog/original-volumes.json` → tiles.json
## `volumes` / `damagedVolumes`, every role but the passed ones: depot resupply pads and the gate trigger
## (`sub_402970`), planter beds (`sub_4028C0`), palm crowns). Houses, factories, bunkers and towers −16…15 px,
## hospitals ±15 × ±8 px set 7.5 px back, fuel depots a radius-10 octagon 5 px back from the pump pad, the ammo store
## ±15 × ±5 px on its north half, gates the ±16 × ±1 px bar, bushes ±6 / ±3.75, tents ±8 × ±6. Walls keep their box.
## Vegetation isn't jittered here (the original moves it by `sub_402840`; the Godot models aren't either).
func cell_volumes(col: int, row: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var c := cell_center(col, row)
	var t := tile_info(col, row)
	var vols = t.get("damagedVolumes") if stage[idx(col, row)] == Stage.DAMAGED else t.get("volumes")
	if vols == null:
		vols = t.get("volumes")
	if t.get("item") == "wall" or vols == null:
		var h := _legacy_box(col, row)
		out.append(PackedVector2Array([c + Vector2(-h.x, -h.y), c + Vector2(h.x, -h.y), c + Vector2(h.x, h.y), c + Vector2(-h.x, h.y)]))
		return out
	for v in vols:
		var poly := PackedVector2Array()
		for i in range(0, (v as Array).size(), 2):
			poly.append(c + Vector2(float(v[i]), float(v[i + 1])))
		out.append(poly)
	return out


## Walls (RFire.bin `0x454148` H, `0x454628` V: ±10 px thick across the tile, kept as ported) and cells without
## volume data.
func _legacy_box(col: int, row: int) -> Vector2:
	var t := tile_info(col, row)
	if t.get("item") == "wall":
		return Vector2(2.0, WALL_HALF_THICK) if str(t.get("shape", "")).ends_with("_H") else Vector2(WALL_HALF_THICK, 2.0)
	var h: float = SOLID_HALF.get(solid_class(col, row), 1.9)
	return Vector2(h, h)


## A round's point test can't meet a ±1 px gate bar: a shell moves 0.375 wu a frame (the original's round volume is its
## whole move, type 4, `sub_414D20`). Rounds see a gate at least this thick (half, wu), as before.
const GATE_ROUND_HALF := 0.55


## Bounds of a solid cell's volumes: centre (x, z) and half-extents. Gates are at least `GATE_ROUND_HALF` thick.
func _cell_bounds(col: int, row: int) -> Rect2:
	var vols := cell_volumes(col, row)
	if vols.is_empty():
		return Rect2(cell_center(col, row), Vector2.ZERO)
	var r := Rect2(vols[0][0], Vector2.ZERO)
	for poly in vols:
		for p in poly:
			r = r.expand(p)
	if solid_class(col, row) == "gate":
		r = r.grow_individual(maxf(0.0, GATE_ROUND_HALF - r.size.x * 0.5), maxf(0.0, GATE_ROUND_HALF - r.size.y * 0.5), maxf(0.0, GATE_ROUND_HALF - r.size.x * 0.5), maxf(0.0, GATE_ROUND_HALF - r.size.y * 0.5))
	return r


## Centre of a solid cell's collision bounds (see `cell_volumes`).
func cell_box_center(col: int, row: int) -> Vector2:
	return _cell_bounds(col, row).get_center()


## Half-extents (x east, z north) of a solid cell's collision bounds, for rounds and line-of-sight tests. Vehicles
## meet the volumes themselves (`rect_blocked`).
func cell_box(col: int, row: int) -> Vector2:
	return _cell_bounds(col, row).size * 0.5


## The vehicle's turned rectangle (the original's type-3 polygon) meets a convex volume: separating axes.
static func _rect_meets_polygon(c: Vector2, f: Vector2, r: Vector2, half_len: float, side: float, poly: PackedVector2Array) -> bool:
	var corners := PackedVector2Array([c + f * half_len + r * side, c + f * half_len - r * side, c - f * half_len - r * side, c - f * half_len + r * side])
	for shape in [corners, poly]:
		var n: int = shape.size()
		for i in n:
			var e: Vector2 = shape[(i + 1) % n] - shape[i]
			var axis := Vector2(e.y, -e.x)
			if axis == Vector2.ZERO:
				continue
			var a0 := INF
			var a1 := -INF
			for p in corners:
				a0 = minf(a0, p.dot(axis))
				a1 = maxf(a1, p.dot(axis))
			var b0 := INF
			var b1 := -INF
			for p in poly:
				b0 = minf(b0, p.dot(axis))
				b1 = maxf(b1, p.dot(axis))
			if a0 >= b1 or a1 <= b0:
				return false
	return true


## Whether a vehicle footprint is blocked: a rectangle centred at (x, z) turned to `heading`, reaching `front`
## ahead, `back` behind and `side` to each side (the original's per-vehicle collision polygons), against each
## blocking cell's volumes (`sub_414000`).
func rect_blocked(x: float, z: float, heading: float, front: float, back: float, side: float, kind: String, team: int, crushing: bool) -> bool:
	var f := Vector2(sin(heading), cos(heading))
	var r := Vector2(cos(heading), -sin(heading))
	var half_len := (front + back) * 0.5
	var c := Vector2(x, z) + f * (front - back) * 0.5
	var ext := Vector2(absf(f.x) * half_len + absf(r.x) * side, absf(f.y) * half_len + absf(r.y) * side)
	var lo := cell_at(c.x - ext.x, c.y + ext.y)
	var hi := cell_at(c.x + ext.x, c.y - ext.y)
	for row in range(lo.y, hi.y + 1):
		for col in range(lo.x, hi.x + 1):
			if not cell_blocks(col, row, kind, team, crushing):
				continue
			for poly in cell_volumes(col, row):
				if _rect_meets_polygon(c, f, r, half_len, side, poly):
					return true
	return false


## A vehicle moving forward fast flattens what it drives into, inside the original's move test (`sub_425E50` →
## `sub_414BF0` → the cell's handler): bushes, cactus and planters (`sub_4028C0`, not the jeep) and tents
## (`sub_402CD0`, any ground vehicle), when its turned rectangle meets the shape's volume, the same test that would
## have stopped it (`rect_blocked`).
## Cells a vehicle has just run over (`crush_under`): their destruction plays the original's crush record
## (`sub_4028C0`: a crunch and leaves, no blast) instead of the shot one. Read once by `took_crush`.
var _crushed := {}


## Whether the cell was destroyed by being run over (and forget it).
func took_crush(col: int, row: int) -> bool:
	return _crushed.erase(idx(col, row))


func crush_under(x: float, z: float, heading: float, front: float, back: float, side: float, kind: String) -> void:
	var f := Vector2(sin(heading), cos(heading))
	var r := Vector2(cos(heading), -sin(heading))
	var half_len := (front + back) * 0.5
	var c := Vector2(x, z) + f * (front - back) * 0.5
	var ext := Vector2(absf(f.x) * half_len + absf(r.x) * side, absf(f.y) * half_len + absf(r.y) * side)
	var lo := cell_at(c.x - ext.x, c.y + ext.y)
	var hi := cell_at(c.x + ext.x, c.y - ext.y)
	for row in range(lo.y, hi.y + 1):
		for col in range(lo.x, hi.x + 1):
			var sc := solid_class(col, row)
			if not (sc == "tent" or (sc == "bush" and kind != "jeep")):
				continue
			for poly in cell_volumes(col, row):
				if _rect_meets_polygon(c, f, r, half_len, side, poly):
					_crushed[idx(col, row)] = true
					_set_stage(col, row, Stage.DESTROYED)
					break


## Top of the cell's collision slab in world units, or -INF when nothing there can be hit.
func cell_top(col: int, row: int) -> float:
	if solid_class(col, row) == "":
		return -INF
	var t := tile_info(col, row)
	var top = t.get("damagedTopPx") if stage[idx(col, row)] == Stage.DAMAGED else t.get("topPx")
	if top == null:
		top = 5.0 if t.get("item") == "bed" else 16.0
	return float(top) / PX_PER_WORLD


## A round at (x, y, z) meets a structure slab (`roundReachesTop`).
func round_hits_structure(x: float, y: float, z: float) -> Vector2i:
	var c := cell_at(x, z)
	if not in_map(c.x, c.y):
		return Vector2i(-1, -1)
	var sc := solid_class(c.x, c.y)
	if sc == "" or sc == "rock":
		return Vector2i(-1, -1)
	var h := cell_box(c.x, c.y)
	var centre := cell_box_center(c.x, c.y)
	if absf(x - centre.x) > h.x or absf(z - centre.y) > h.y:
		return Vector2i(-1, -1)
	if y * PX_PER_WORLD - 1.5 <= cell_top(c.x, c.y) * PX_PER_WORLD:
		return c
	return Vector2i(-1, -1)


# ── damage ────────────────────────────────────────────────────────────────────


func _hp_for(t: Dictionary, damaged: bool) -> int:
	var v = t.get("hpDamaged") if damaged else t.get("hp")
	if v != null:
		return int(v)
	match t.get("item"):
		"rock", "bunker", null, "road":
			return 0
		"palm", "bush", "buildingTent", "bed":
			return 1
		"fuelDepot", "ammoDepot":
			return 4
		"gate":
			return 5
	return 4


## Applies one weapon hit. Returns true when the cell changed stage.
func damage_cell(col: int, row: int, weapon_class: String) -> bool:
	if not in_map(col, row):
		return false
	var i := idx(col, row)
	if stage[i] == Stage.DESTROYED:
		return false
	var t := tile_info(col, row)
	# Bridge deck over water: 5 hit points, straight to destroyed (`BRIDGE_DECK_HP`); the sea is then open.
	var deck := span[i] != Span.NONE or str(t.get("shape", "")).begins_with("BNO_BRIGE")
	var need := BRIDGE_DECK_HP if deck else _hp_for(t, stage[i] == Stage.DAMAGED)
	if need <= 0:
		return false
	hits[i] += int(HIT_POINTS.get(weapon_class, 1))
	if hits[i] < need:
		return false
	hits[i] = 0
	var single: bool = deck or t.get("singleStep", false) or t.get("item") in ["palm", "bush", "bed", "buildingTent", "gate"]
	if stage[i] == Stage.INTACT and not single:
		_set_stage(col, row, Stage.DAMAGED)
	else:
		_set_stage(col, row, Stage.DESTROYED)
	return true


func _set_stage(col: int, row: int, s: int) -> void:
	stage[idx(col, row)] = s
	cell_changed.emit(col, row)
	var item = tile_info(col, row).get("item")
	if s == Stage.DESTROYED and item == "wall":
		_break_neighbour_walls(col, row)
	if item == "turret" or (s == Stage.DESTROYED and item in ["wall", "gate"]):
		_blow_neighbour_gates(col, row)


## Original explosion record 0x44C628 (walls, gates, planters, gun towers) runs script op 19 (`sub_417E10`) on the
## four neighbours: a cell west/east standing on ground class 88 (BNO_GATE_H) or north/south on 89 (BNO_GATE_V) takes
## 0xFF0000 damage, so the gate whose bar the dead piece held is destroyed outright. Turrets reach the record through
## `sub_418730` on both stages (turret -> wrecked tower -> ruins); a blown gate runs it too, so gate runs chain.
func _blow_neighbour_gates(col: int, row: int) -> void:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = Vector2i(col, row) + d
		if not in_map(c.x, c.y) or stage[idx(c.x, c.y)] == Stage.DESTROYED:
			continue
		var t := tile_info(c.x, c.y)
		if t.get("item") != "gate":
			continue
		var bar_east_west := str(t.get("shape", "")) == "BNO_GATE_H"
		if bar_east_west == (d.y == 0):
			hits[idx(c.x, c.y)] = 0
			_set_stage(c.x, c.y, Stage.DESTROYED)


## A wall that dies leaves the walls beside it in the same run with a broken end facing the gap and fresh hit
## points (`wallNeighbourDamage.ts`). _V walls run north–south (neighbours in the column), _H east–west.
func _break_neighbour_walls(col: int, row: int) -> void:
	var shape = tile_info(col, row).get("shape")
	var vertical := str(shape).ends_with("_V")
	for step in [-1, 1]:
		var c := Vector2i(col, row + step) if vertical else Vector2i(col + step, row)
		if not in_map(c.x, c.y) or stage[idx(c.x, c.y)] == Stage.DESTROYED:
			continue
		if tile_info(c.x, c.y).get("shape") != shape:
			continue
		# The neighbour south/east of the gap loses its low (north/west) end, and vice versa.
		wall_ends[idx(c.x, c.y)] |= 1 if step > 0 else 2
		hits[idx(c.x, c.y)] = 0
		cell_changed.emit(c.x, c.y)


## Online client: apply a stage change decided by the host.
func set_stage(col: int, row: int, s: int) -> void:
	if in_map(col, row) and stage[idx(col, row)] != s:
		hits[idx(col, row)] = 0
		_set_stage(col, row, s)
