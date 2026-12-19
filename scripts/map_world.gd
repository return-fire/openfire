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

## Original structure damage per hit: a cell loses max(1, damage >> 16) hit points (`sub_4377F0`, tower guns
## `sub_437720`), the same for every kind of building (no armour or multipliers in the building table). The turret
## missile (weapon 4, 0x18000) and the grenade do 1, the ASV missile (0x20000) 2, the heli missile (0x40000) 4.
const BRIDGE_DECK_HP := 5
const HIT_POINTS := {"shell": 1, "grenade": 1, "missile": 2, "heliMissile": 4, "turretMissile": 1, "blast": 1}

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
## Vegetation and rocks stand a little off their cell's centre, the same way every time a map is played (`sub_4027C0`,
## `sub_402840`): 256 shifts, −12…+12 px on each axis, picked by the cell's col and row & 15 from a table built from
## the sum of the map's tile bytes. Models and collision move together. Off for the editor's tile atlas.
var jitter := true:
	set(on):
		jitter = on
		_forget_polygons()
var _jitter := PackedVector2Array()
## The shapes the original shifts (they carry the `sub_402840` hook), their wrecks staying where they stood. Not the
## pine (`BNO_TREE_S`), planters or tents.
const JITTERED := ["BNO_BUSH_1S", "BNO_BUSH_2S", "BNO_PALM_1S", "BNO_PALM_2S", "BNO_CACTUS", "BNO_ROCK_1S", "BNO_ROCK_2S",
	"BNO_ROCK_1T", "BNO_ROCK_2T"]


static func to_3d(x: float, z: float, y: float = 0.0) -> Vector3:
	return Vector3(x, y, -z)


func load_rfm(map: RfmMap) -> void:
	TileDb.ensure_loaded()
	_ensure_tables()
	_forget_polygons()
	rfm = map
	tiles = map.tiles.duplicate()
	stage.resize(COLS * ROWS)
	stage.fill(0)
	hits.resize(COLS * ROWS)
	hits.fill(0)
	wall_ends.resize(COLS * ROWS)
	wall_ends.fill(0)
	_records.clear()
	gates_open.clear()
	_gates_shut.clear()
	var seed := 0
	for b in map.tiles:
		seed += b
	_jitter = jitter_table(seed)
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


# ── per-tile answers ──────────────────────────────────────────────────────────


## What a cell is depends only on its tile byte and its stage, so the questions asked every tick (solid or not, whose,
## which shape and volumes) are answered once per tile byte from tiles.json and volumes.json and then read from arrays,
## instead of going through the tile's Dictionary and string matches each time. The cells' volumes in world space are
## kept per cell too (`_cell_polygons`), until the cell's stage changes.
const _SOLID_NAMES: Array[String] = ["", "struct", "gate", "palm", "bush", "rock", "tent"]
static var _solid_of := PackedByteArray()  # tile → index in _SOLID_NAMES (standing)
static var _owner_of := PackedInt32Array()  # tile → owning team, −1 for none
static var _jittered_of := PackedByteArray()  # tile → 1 when its shape stands off the centre (JITTERED)
static var _shape_of: Array[String] = []  # stage · 256 + tile → `stage_shape`
static var _round_vols: Array = []  # stage · 256 + tile → VolumeDb volumes of that shape (rounds, blasts)
static var _move_vols: Array = []  # stage · 256 + tile → Array[PackedVector2Array] round the centre (`cell_volumes`)
static var _brige_axis_of := PackedByteArray()  # tile → Span of a BNO_BRIGE_H / _V shape, NONE for anything else
static var _brige_shape_of := PackedByteArray()  # tile → 1 when its shape is any BNO_BRIGE (a destroyed one too)
static var _water_of: Array = []  # tile → its water squares (the tile data's own array), or all land
static var _road_of := PackedByteArray()  # tile → 1 for a road tile (item "road": roads and bridge ends)
var _move_polys := {}  # cell → [stage, Array[PackedVector2Array]] in world x, z
var _round_polys := {}  # cell → [stage, polygons, their bounds] for `_round_vols`


static func _ensure_tables() -> void:
	if not _solid_of.is_empty():
		return
	TileDb.ensure_loaded()
	_solid_of.resize(256)
	_owner_of.resize(256)
	_jittered_of.resize(256)
	_shape_of.resize(256 * 3)
	_round_vols.resize(256 * 3)
	_move_vols.resize(256 * 3)
	_brige_axis_of.resize(256)
	_brige_shape_of.resize(256)
	_water_of.resize(256)
	_road_of.resize(256)
	for id in 256:
		var t := TileDb.get_tile(id)
		var shape = t.get("shape")
		_brige_axis_of[id] = Span.EW if shape == "BNO_BRIGE_H" else Span.NS if shape == "BNO_BRIGE_V" else Span.NONE
		_brige_shape_of[id] = 1 if str(t.get("shape", "")).begins_with("BNO_BRIGE") else 0
		var w: Array = t.get("water", [])
		_water_of[id] = _even_water(0) if w.is_empty() else w
		_road_of[id] = 1 if t.get("item") == "road" else 0
		_solid_of[id] = _SOLID_NAMES.find(_solid_name(t))
		var o = t.get("owner")
		_owner_of[id] = -1 if o == null else int(o)
		_jittered_of[id] = 1 if str(t.get("shape", "")) in JITTERED else 0
		for st in 3:
			_shape_of[st * 256 + id] = _shape_name(t, st)
			_round_vols[st * 256 + id] = VolumeDb.shape(_shape_name(t, st))
			_move_vols[st * 256 + id] = _local_volumes(t, st)


func _forget_polygons() -> void:
	_move_polys.clear()
	_round_polys.clear()


## The original's vegetation shift table for a map whose tile bytes add up to `seed` (`sub_4027C0`): MSVC's rand
## (state × 214013 + 2531011; rand = state >> 16 & 0x7FFF), n-sided picks as (n × 2·rand) >> 16, four per entry (dx, dy
## in px on −12…+12, then two values nothing uses). Entries are (dx, dy) px, x east, y south.
static func jitter_table(seed: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(256)
	var state := seed & 0xFFFFFFFF
	for i in 256:
		var picks := PackedInt32Array()
		for n in [25, 25, 11, 256]:
			state = (state * 214013 + 2531011) & 0xFFFFFFFF
			picks.append((n * 2 * ((state >> 16) & 0x7FFF)) >> 16)
		out[i] = Vector2(picks[0] - 12, picks[1] - 12)
	return out


## How far (wu, x east, z north) a cell's plant or rock stands off its centre; zero for anything else.
func veg_offset(col: int, row: int) -> Vector2:
	if not jitter or _jitter.is_empty() or not in_map(col, row) or _jittered_of[tiles[row * COLS + col]] == 0:
		return Vector2.ZERO
	var e := _jitter[(row & 15) * 16 + (col & 15)]
	return Vector2(e.x, -e.y) / PX_PER_WORLD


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
	if not in_map(col, row):
		return Span.NONE
	var i := row * COLS + col
	if stage[i] == Stage.DESTROYED:
		return Span.NONE
	if span[i] != Span.NONE:
		return span[i]
	return _brige_axis_of[tiles[i]]


## A road tile (a road or a bridge end, item "road"), whatever stands on it.
func road_tile(col: int, row: int) -> bool:
	return in_map(col, row) and _road_of[tiles[row * COLS + col]] == 1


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
	var i := row * COLS + col
	if span[i] != Span.NONE or _brige_shape_of[tiles[i]] == 1:
		# Destroyed span: the sea underneath.
		if stage[i] == Stage.DESTROYED:
			return _even_water(2)
	return _water_of[tiles[i]]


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
	if not in_map(col, row):
		return ""
	var i := row * COLS + col
	if stage[i] == Stage.DESTROYED:
		return ""
	return _SOLID_NAMES[_solid_of[tiles[i]]]


## A standing cell's solid class from its tile's data (`_ensure_tables`).
static func _solid_name(t: Dictionary) -> String:
	var item = t.get("item")
	var shape = t.get("shape")
	match item:
		null, "road", "bunker", "buildingPaint":
			# Painted cells (bytes 178/179/188/198/199/218/219/228) are plain ground in the original: tile class 0,
			# no building, nothing to hit or destroy (`0x450C70`).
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
	return _owner_of[tiles[row * COLS + col]] if in_map(col, row) else -1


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
## Vegetation and rocks are shifted off the centre as the original's are (`veg_offset`), as their models are.
## The returned array is kept for the cell (until its stage changes): read it, never change it.
func cell_volumes(col: int, row: int) -> Array[PackedVector2Array]:
	var i := idx(col, row)
	var st := stage[i]
	var rec: Array = _move_polys.get(i, [])
	if rec.is_empty() or rec[0] != st:
		var c := cell_center(col, row) + veg_offset(col, row)
		var out: Array[PackedVector2Array] = []
		for local: PackedVector2Array in _move_vols[st * 256 + tiles[i]]:
			var poly := PackedVector2Array()
			for p in local:
				poly.append(c + p)
			out.append(poly)
		rec = [st, out]
		_move_polys[i] = rec
	return rec[1]


## A tile's volumes at a stage round its cell's centre (`cell_volumes`, before the centre and shift are added).
static func _local_volumes(t: Dictionary, st: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var vols = t.get("damagedVolumes") if st == Stage.DAMAGED else t.get("volumes")
	if vols == null:
		vols = t.get("volumes")
	if t.get("item") == "wall" or vols == null:
		var h := _legacy_box(t, st)
		out.append(PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]))
		return out
	for v in vols:
		var poly := PackedVector2Array()
		for i in range(0, (v as Array).size(), 2):
			poly.append(Vector2(float(v[i]), float(v[i + 1])))
		out.append(poly)
	return out


## Walls (RFire.bin `0x454148` H, `0x454628` V: ±10 px thick across the tile, kept as ported) and cells without
## volume data.
static func _legacy_box(t: Dictionary, st: int) -> Vector2:
	if t.get("item") == "wall":
		return Vector2(2.0, WALL_HALF_THICK) if str(t.get("shape", "")).ends_with("_H") else Vector2(WALL_HALF_THICK, 2.0)
	var h: float = SOLID_HALF.get("" if st == Stage.DESTROYED else _solid_name(t), 1.9)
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
	return _corners_meet_polygon(_rect_corners(c, f, r, half_len, side), poly)


static func _rect_corners(c: Vector2, f: Vector2, r: Vector2, half_len: float, side: float) -> PackedVector2Array:
	return PackedVector2Array([c + f * half_len + r * side, c + f * half_len - r * side, c - f * half_len - r * side, c - f * half_len + r * side])


static func _corners_meet_polygon(corners: PackedVector2Array, poly: PackedVector2Array) -> bool:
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
	return rect_blocker(x, z, heading, front, back, side, kind, team, crushing).x >= 0


## The cell that stops that rectangle, or (−1, −1). Of several, the one the original's move test meets first
## (`sub_426080`, `sub_426270`): the vehicle's own cell, the ones west and east of it, then the row north of it and
## the row south, each middle, west, east.
func rect_blocker(x: float, z: float, heading: float, front: float, back: float, side: float, kind: String, team: int, crushing: bool) -> Vector2i:
	var f := Vector2(sin(heading), cos(heading))
	var r := Vector2(cos(heading), -sin(heading))
	var half_len := (front + back) * 0.5
	var c := Vector2(x, z) + f * (front - back) * 0.5
	var ext := Vector2(absf(f.x) * half_len + absf(r.x) * side, absf(f.y) * half_len + absf(r.y) * side)
	var lo := cell_at(c.x - ext.x, c.y + ext.y)
	var hi := cell_at(c.x + ext.x, c.y - ext.y)
	var corners := _rect_corners(c, f, r, half_len, side)
	var own := cell_at(x, z)
	var first := Vector2i(-1, -1)
	var first_rank := 9
	# One cell further out: a shifted plant or rock reaches into the next cell (the original tests 3 × 3).
	for row in range(lo.y - 1, hi.y + 2):
		for col in range(lo.x - 1, hi.x + 2):
			if not cell_blocks(col, row, kind, team, crushing):
				continue
			var rank := (0 if row == own.y else (3 if row < own.y else 6)) + (0 if col == own.x else (1 if col < own.x else 2))
			if rank >= first_rank:
				continue
			for poly in cell_volumes(col, row):
				if _corners_meet_polygon(corners, poly):
					first = Vector2i(col, row)
					first_rank = rank
					break
	return first


## What of a cell a foot soldier's box (`Troops.man_box`, world x, z, as high as `top` px) meets, as the original's move
## test does (`sub_425E50` → `sub_414BF0` → `sub_414790`): its shape's volumes at its stage, in their order, every one
## that reaches the man's height (his mask, 0xFF, takes every class: so the planter's bed, a depot's pad, a gate's
## 64 px sensor and a bridge's deck too; only palm and tree crowns are above him). Each stops him: every cell's
## handler leaves a man to his own (`sub_4044D0`), which blocks. A gate's cell is nothing to him while its gate
## object lives (`gates_open`; its leaves are an object, `gate_leaves`). A standing bridge span is the deck: the
## original's loader puts the bridge class (74 / 75, BNO_BRIGE_H / _V) on every cell between a bridge's two ends
## (`sub_4278B0`), and its one volume, the deck (class 0x40, the whole cell, −50…0.5 px), has no handler of its own.
## {} when nothing meets; else the first volume met, as his sidestep reads it (`sub_404610`, the record's offset and
## box, `dword_482374` +20…+40): {anchor (the cell's centre without a plant's shift, `sub_4373B0`, plus the volume's
## offset), lo, hi (its bounds round that)}.
func man_cell_hit(col: int, row: int, box: Rect2, top: float) -> Dictionary:
	if not in_map(col, row):
		return {}
	var i := row * COLS + col
	var st := stage[i]
	if st != Stage.DESTROYED and _solid_of[tiles[i]] == _GATE and gates_open.has(Vector2i(col, row)):
		return {}
	if st != Stage.DESTROYED and span[i] != Span.NONE:
		var half := Vector2(TILE, TILE) * 0.5
		var c := cell_center(col, row)
		if box.intersects(Rect2(c - half, half * 2.0), true):
			return {"anchor": c, "lo": -half, "hi": half}
	var vols: Array = _round_vols[st * 256 + tiles[i]]
	if vols.is_empty():
		return {}
	var rec := _cell_polygons(col, row, i, st, vols)
	var corners := PackedVector2Array()
	for k in vols.size():
		var v: Dictionary = vols[k]
		if int(v["cls"]) & 0xFF == 0 or float(v["zhi"]) < 0.0 or float(v["zlo"]) > top:
			continue
		if not box.intersects(rec[2][k], true):
			continue
		if not v["box"]:
			if corners.is_empty():
				corners = PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
			if not _corners_meet_polygon(corners, rec[1][k]):
				continue
		return {"anchor": cell_center(col, row) + v["off"], "lo": v["lo"], "hi": v["hi"]}
	return {}


## Gates whose gate object lives (cell → true): the original makes the object when the gate's side's vehicle meets its
## sensor (`sub_4191D0`, which takes the class, and so every volume, off the cell) and drops it once the leaves have
## slid shut and stayed shut 60 ticks (`sub_418F70`; `sub_4190E0` then puts the class back, sensor and all, whoever
## stands there: a man inside the sensor's 64 px is held until the gate next opens). So for `GATE_OBJECT_TICKS` after
## a gate shuts it is still open to men. `Game._update_gates` says when one opens or shuts and ticks the count.
var gates_open := {}
var _gates_shut := {}  # cell → ticks until its gate object goes
## 30 ticks for the leaves to slide the 15 px shut, half a px a tick, and 60 more before the object goes.
const GATE_OBJECT_TICKS := 90


func gate_opened(cell: Vector2i) -> void:
	gates_open[cell] = true
	_gates_shut.erase(cell)


func gate_shut(cell: Vector2i) -> void:
	if gates_open.has(cell):
		_gates_shut[cell] = GATE_OBJECT_TICKS


## Once a tick: the gate objects whose time is up go.
func tick_gates() -> void:
	for cell: Vector2i in _gates_shut.keys():
		_gates_shut[cell] -= 1
		if _gates_shut[cell] <= 0:
			_gates_shut.erase(cell)
			gates_open.erase(cell)
const _GATE := 2  # "gate" in `_SOLID_NAMES`
## An open gate's leaves are where `sub_418F70` has slid them fully apart (15 px each way): Open Fire's gate logic opens
## and shuts at once, so the slide is not followed, and the leaves stay apart for a man until the gate object is gone.
const GATE_LEAF_OPEN_PX := 15.0


## An open gate's two leaves (the gate object, def `0x44DC30`, the leaves of `0x454EE8` / `0x4553B0`: ±1 px thick, 16 px
## along, from 16 px off the centre plus how far open): for each, its bounds in world x, z (rect), the object's
## position (at, the cell's centre) and the leaf's box round its own offset (lo, hi). [] for anything else.
func gate_leaves(col: int, row: int) -> Array:
	if not gates_open.has(Vector2i(col, row)) or not in_map(col, row):
		return []
	var i := row * COLS + col
	if stage[i] == Stage.DESTROYED or _solid_of[tiles[i]] != _GATE:
		return []
	var c := cell_center(col, row)
	var along_x := _shape_of[tiles[i]] == "BNO_GATE_H"
	var out := []
	for sgn: float in [-1.0, 1.0]:
		var off := (16.0 + GATE_LEAF_OPEN_PX) * sgn
		# px round the leaf's offset, along the gate: from 1 px past its centre's side to 16 px out, as the template's.
		var a := Vector2(-1.0, 16.0) if sgn < 0.0 else Vector2(-16.0, 1.0)
		var lo := Vector2(a.x, -1.0) if along_x else Vector2(-1.0, -a.y)
		var hi := Vector2(a.y, 1.0) if along_x else Vector2(1.0, -a.x)
		var at := Vector2(off, 0.0) if along_x else Vector2(0.0, -off)
		lo /= PX_PER_WORLD
		hi /= PX_PER_WORLD
		at /= PX_PER_WORLD
		out.append({"rect": Rect2(c + at + lo, hi - lo), "at": c, "lo": lo, "hi": hi})
	return out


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


## Whether the cell was destroyed by being run over, its destruction not played yet (`took_crush` forgets it).
func crushed(col: int, row: int) -> bool:
	return _crushed.has(idx(col, row))


func crush_under(x: float, z: float, heading: float, front: float, back: float, side: float, kind: String) -> void:
	var f := Vector2(sin(heading), cos(heading))
	var r := Vector2(cos(heading), -sin(heading))
	var half_len := (front + back) * 0.5
	var c := Vector2(x, z) + f * (front - back) * 0.5
	var ext := Vector2(absf(f.x) * half_len + absf(r.x) * side, absf(f.y) * half_len + absf(r.y) * side)
	var lo := cell_at(c.x - ext.x, c.y + ext.y)
	var hi := cell_at(c.x + ext.x, c.y - ext.y)
	var corners := _rect_corners(c, f, r, half_len, side)
	# One cell further out: a shifted plant or rock reaches into the next cell (the original tests 3 × 3).
	for row in range(lo.y - 1, hi.y + 2):
		for col in range(lo.x - 1, hi.x + 2):
			var sc := solid_class(col, row)
			if not (sc == "tent" or (sc == "bush" and kind != "jeep")):
				continue
			for poly in cell_volumes(col, row):
				if _corners_meet_polygon(corners, poly):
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


## The velocity (wu/s, x east, z north) of the shell or missile that last hit a bridge span, for its planks
## (`sub_402FD0`); read once by `take_span_push`.
var _span_push := {}


func note_span_push(col: int, row: int, velocity: Vector2) -> void:
	_span_push[idx(col, row)] = velocity


func take_span_push(col: int, row: int) -> Vector2:
	var v: Vector2 = _span_push.get(idx(col, row), Vector2.ZERO)
	_span_push.erase(idx(col, row))
	return v


## The shape a cell shows now: intact, damaged or destroyed ("" for none).
func stage_shape(col: int, row: int) -> String:
	if not in_map(col, row):
		return ""
	var i := row * COLS + col
	return _shape_of[stage[i] * 256 + tiles[i]]


## The shape a cell's tile shows at `st` (as it stands, damaged or destroyed), whatever stage it is at now.
func stage_shape_at(col: int, row: int, st: int) -> String:
	return _shape_of[st * 256 + tiles[row * COLS + col]] if in_map(col, row) else ""


## The shape a tile shows at a stage (`_ensure_tables`).
static func _shape_name(t: Dictionary, st: int) -> String:
	var s = t.get("shape")
	match st:
		Stage.DAMAGED:
			s = t.get("damagedShape") if t.get("damagedShape") != null else s
		Stage.DESTROYED:
			# A destroyed wall is rubble with nothing to hit (vehicles drive through it too). The data's destroyed
			# shape for walls is the broken-ended piece, which is what the walls *beside* it become
			# (`_break_neighbour_walls`), not the wall that fell.
			s = null if t.get("item") == "wall" else t.get("destroyedShape")
	return "" if s == null else str(s)


## A round's step from `from` to `to` (x, height, z in wu) against the map cells round it, as the original moves its
## rounds (`sub_433BF0` → `sub_426080` → `sub_425E50`): the cells of the 3 × 3 block round the new position, its own
## row first (centre, west, east), then the row north and the row south; the first volume met wins.
## Height (`sub_414D20`): the round spans the new height plus the step's rise or fall again, forward from there, with
## no slack; a volume is met when its zlo…zhi overlaps that (ends included). Plan (`sub_4145E0`): the step's bounds
## overlap the volume's and the new position is inside it or the step crosses one of its edges.
## Every volume counts but the gates' sensor (class 32) and the bridge decks (class 64, `Projectiles`' own test): palm
## crowns, depot pads and planter beds too. Rocks and what's left of a destroyed building (flag house pillars) stop
## the round but take no damage. `ignore` is a cell to pass through (a turret's own tower). Returns {cell, damage} or {}.
func round_hits(from: Vector3, to: Vector3, ignore := Vector2i(-1, -1)) -> Dictionary:
	var hits := _round_scan(from, to, ignore, true)
	return hits[0] if not hits.is_empty() else {}


## Every cell a step meets (one entry per cell), for the turret's tracer.
func round_hits_all(from: Vector3, to: Vector3, ignore := Vector2i(-1, -1)) -> Array:
	return _round_scan(from, to, ignore, false)


func _round_scan(from: Vector3, to: Vector3, ignore: Vector2i, first_only: bool) -> Array:
	var out := []
	var n := to.y * PX_PER_WORLD
	var dz := n - from.y * PX_PER_WORLD
	var lo := minf(n, n + dz)
	var hi := maxf(n, n + dz)
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var step_box := Rect2(a, Vector2.ZERO).expand(b)
	var c := cell_at(to.x, to.z)
	for dr: int in _ROUND_ORDER:
		var row: int = c.y + dr
		if row < 0 or row >= ROWS:
			continue
		for dc: int in _ROUND_ORDER:
			var col: int = c.x + dc
			if col < 0 or col >= COLS or (col == ignore.x and row == ignore.y):
				continue
			var i := row * COLS + col
			var st := stage[i]
			var vols: Array = _round_vols[st * 256 + tiles[i]]
			if vols.is_empty():
				continue
			var rec := _cell_polygons(col, row, i, st, vols)
			var polys: Array = rec[1]
			var boxes: Array = rec[2]
			for k in vols.size():
				var v: Dictionary = vols[k]
				if int(v["cls"]) & (32 | 64) or float(v["zhi"]) < lo or hi < float(v["zlo"]):
					continue
				if not step_box.intersects(boxes[k], true) or not _step_meets(a, b, polys[k]):
					continue
				out.append({"cell": Vector2i(col, row), "damage": st != Stage.DESTROYED and v["role"] != "rock"})
				if first_only:
					return out
				break  # one entry per cell
	return out


## Rows, then columns, of the 3 × 3 block a round tests: its own first, then west / north, then east / south.
const _ROUND_ORDER: Array[int] = [0, -1, 1]


## A cell's round volumes (`_round_vols`) in world x, z and their bounds, kept until its stage changes.
func _cell_polygons(col: int, row: int, i: int, st: int, vols: Array) -> Array:
	var rec: Array = _round_polys.get(i, [])
	if rec.is_empty() or rec[0] != st:
		var centre := cell_center(col, row) + veg_offset(col, row)
		var polys: Array[PackedVector2Array] = []
		var boxes: Array[Rect2] = []
		for v in vols:
			var poly := PackedVector2Array()
			var box := Rect2(centre + v["poly"][0], Vector2.ZERO)
			for q in v["poly"]:
				poly.append(centre + q)
				box = box.expand(centre + q)
			polys.append(poly)
			boxes.append(box)
		rec = [st, polys, boxes]
		_round_polys[i] = rec
	return rec


## Cells a mine blast's cube (half-width `half` wu round `centre`, as high as it is wide) overlaps (effect `0x44D870`):
## any volume but the gates' sensor and bridge decks, of a cell that isn't destroyed and isn't a rock.
func blast_cells(centre: Vector2, half: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cube := Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)
	var c := cell_at(centre.x, centre.y)
	var reach := int(ceil(half / TILE)) + 1
	for row in range(c.y - reach, c.y + reach + 1):
		for col in range(c.x - reach, c.x + reach + 1):
			if not in_map(col, row):
				continue
			var i := row * COLS + col
			var st := stage[i]
			if st == Stage.DESTROYED:
				continue
			var vols: Array = _round_vols[st * 256 + tiles[i]]
			if vols.is_empty():
				continue
			var boxes: Array = _cell_polygons(col, row, i, st, vols)[2]
			for k in vols.size():
				var v: Dictionary = vols[k]
				if int(v["cls"]) & (32 | 64) or v["role"] == "rock" or float(v["zlo"]) > half * PX_PER_WORLD:
					continue
				if cube.intersects(boxes[k], true):
					out.append(Vector2i(col, row))
					break
	return out


## The step a → b ends inside `poly` or crosses one of its edges.
static func _step_meets(a: Vector2, b: Vector2, poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(b, poly):
		return true
	for i in poly.size():
		if Geometry2D.segment_intersects_segment(a, b, poly[i], poly[(i + 1) % poly.size()]) != null:
			return true
	return false


# ── damage ────────────────────────────────────────────────────────────────────


## Hit points of the pool a cell at this stage is spending (`data/tiles.json` `hp`, the original building table's
## byte 17). Only the flag house and the gun towers have a second pool (`hpDamaged`): their damaged stage is a type of
## its own in the original, stamped with fresh hit points. 0 = nothing to destroy.
func _hp_for(t: Dictionary, damaged: bool) -> int:
	var v = t.get("hpDamaged") if damaged and t.get("hpDamaged") != null else t.get("hp")
	if v != null:
		return int(v)
	match t.get("item"):
		"rock", "bunker", null, "road", "buildingPaint":
			return 0  # a painted cell is plain ground in the original (tile class 0): nothing to destroy
		"palm", "bush", "buildingTent", "bed":
			return 1
		"gate":
			return 5
	return 4


## Applies one weapon hit. Returns true when the cell changed stage.
## Houses, factories, barracks, the prison, hospitals and outposts spend one pool (`sub_4377F0`): they show their
## damaged look when a hit leaves them 1 point, the moment the original lets their troops out (`sub_405210`), and fall
## at 0. A hit that takes one from 2 or more straight to 0 destroys it with no damaged stage, and no troops. The flag
## house and gun towers start their damaged stage on fresh hit points; damage beyond the stage change is dropped.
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
	var single: bool = deck or t.get("singleStep", false) or t.get("item") in ["palm", "bush", "bed", "buildingTent", "gate"]
	var one_pool: bool = not single and t.get("hpDamaged") == null
	if hits[i] < need:
		if one_pool and stage[i] == Stage.INTACT and need - hits[i] <= 1:
			_set_stage(col, row, Stage.DAMAGED)
			return true
		return false
	hits[i] = 0
	if stage[i] == Stage.INTACT and not single and not one_pool:
		_set_stage(col, row, Stage.DAMAGED)
	else:
		_set_stage(col, row, Stage.DESTROYED)
	return true


func _set_stage(col: int, row: int, s: int) -> void:
	var record := _plays_wall_record(col, row, s)  # before the signal: the game's handler forgets a crush (`took_crush`)
	stage[idx(col, row)] = s
	cell_changed.emit(col, row)
	if record:
		_records.append([_tick + RECORD_WAIT_TICKS, col, row])


## Record 0x44C628 breaks the walls round a fallen piece and blows the gate it held only once its script's clock
## reaches 11 (op 2): the clock starts at 1 on the record's first run (spawned with flag 0x40, `sub_4265D0`; set to
## 0x10000 in `sub_418120`) and steps 0x4000 a tick (record +20), so 40 ticks after the piece falls. A blown gate plays
## the record in turn, so a run of gates falls one every 40 ticks.
const RECORD_WAIT_TICKS := 40
## Records waiting for their ops 5 and 19: [tick due, col, row], due order (`tick`).
var _records: Array = []
var _tick := 0


## One game tick (60 a second), on the host and on an online guest alike (which runs the records of the stage changes
## it is sent): the waiting records whose time has come break the walls and blow the gates beside their cells, as the
## map stands now.
func tick() -> void:
	_tick += 1
	while not _records.is_empty() and int(_records[0][0]) <= _tick:
		var r: Array = _records.pop_front()
		_break_neighbour_walls(r[1], r[2])
		_blow_neighbour_gates(r[1], r[2])


## Whether this stage change plays explosion record 0x44C628 (building table +44, spawned by `sub_4375D0` when the
## type the cell held is destroyed): walls, gates and berry and stone planters when they fall, gun towers at both
## stages (turret -> wrecked tower -> ruins, through `sub_418730`). The bush planter has the vegetation record. A planter
## run over plays its crush record instead (`sub_4028C0` swaps +40 in), which breaks nothing round it.
func _plays_wall_record(col: int, row: int, s: int) -> bool:
	var t := tile_info(col, row)
	match t.get("item"):
		"turret":
			return true
		"wall", "gate":
			return s == Stage.DESTROYED
	return s == Stage.DESTROYED and str(t.get("shape", "")) in ["BNO_PLANTER_BERRY", "BNO_PLANTER_STONE"] \
		and not _crushed.has(idx(col, row))


## Record 0x44C628's op 19 (`sub_417E10`) on the four neighbours: a cell west/east standing on ground class 88
## (BNO_GATE_H) or north/south on 89 (BNO_GATE_V) takes 0xFF0000 damage, so the gate whose bar the dead piece held is
## destroyed outright. A blown gate plays the record too, so gate runs chain.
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


## Record 0x44C628's op 5 lines (`sub_417930`): an east–west wall (BNO_WALL_H) west or east of the cell, or a
## north–south one (BNO_WALL_V) north or south of it, gets a broken end facing the cell (the original stamps
## BNO_LDMG / RDMG_WALL, or BDMG for both ends) with fresh hit points. One already broken at that end is left alone.
func _break_neighbour_walls(col: int, row: int) -> void:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = Vector2i(col, row) + d
		if not in_map(c.x, c.y) or stage[idx(c.x, c.y)] == Stage.DESTROYED:
			continue
		if tile_info(c.x, c.y).get("shape") != ("BNO_WALL_H" if d.y == 0 else "BNO_WALL_V"):
			continue
		# The wall south/east of the cell loses its low (north/west) end, and vice versa.
		var end := 1 if d.x + d.y > 0 else 2
		var j := idx(c.x, c.y)
		if wall_ends[j] & end:
			continue
		wall_ends[j] |= end
		hits[j] = 0
		cell_changed.emit(c.x, c.y)


## Online client: apply a stage change decided by the host. `crushed`: the host's vehicle ran it over, so it breaks
## nothing round it (`_plays_wall_record`).
func set_stage(col: int, row: int, s: int, crushed := false) -> void:
	if in_map(col, row) and stage[idx(col, row)] != s:
		var i := idx(col, row)
		hits[i] = 0
		if crushed:
			_crushed[i] = true
		_set_stage(col, row, s)
		_crushed.erase(i)
