## The plan of one base on a random map (`MapGenerator`), drawn the way the original's maps build theirs: straight
## streets cut a rectangle into blocks, each block has one job (a row of tents, a flag house in its garden, a line of
## fuel depots), and everything in it faces the street beside it. Beside each other, the original's buildings are of
## one kind five times in six. A plan knows nothing of the land: the generator finds room for it, opens gates where
## roads arrive and puts the walls round it.
##
## Tiles are team 0's, as they stand in team 0's base; the generator turns them round for the other side.
class_name MapBase
extends RefCounted

## HOME has the bunker, a flag house and depots; a FORT is a flag house (or two) in a ring road; BARRACKS are rows of
## buildings; a DEPOT has the fuel and ammo; a VILLAGE is an open crossroads with houses along it.
enum Kind { HOME, FORT, BARRACKS, DEPOT, VILLAGE }

## What a plan's cell holds, if not a tile id.
const OPEN := 0  # nothing yet: bare ground
const STREET := -1
const PLANT := -2  # a tree or bush
const BED := -3  # a planter
const CLEAR := -4  # kept open: the ground round the bunker

const SIDES: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]

const BUNKER := 57
const FLAG_HOUSE := 180
const AMMO := 194
const TURRET := 174
const BIG_TURRET := 195
const OUTPOST := 177
## Buildings by the side their front is on, in the order of SIDES (south, east, north, west).
const HOUSE := [161, 181, 182, 162]
const FACTORY := [163, 183, 184, 164]
const BARRACK := [165, 185, 186, 166]
const TENT := [173, 193, 173, 193]
const HOSPITAL := [167, 187, 184, 168]  # there is none facing north: a factory stands in
const FUEL := [169, 189, 190, 170]
## The rows a block can be built of, as often as the original's maps use them.
const ROWS := [HOUSE, HOUSE, HOUSE, HOUSE, FACTORY, FACTORY, TENT, TENT, TENT, TENT, TENT, BARRACK, BARRACK]

var kind := Kind.VILLAGE
var size := Vector2i.ZERO  # inside the walls
var walled := false
var open_side := -1  # a walled base may lack the wall on one side (index into SIDES), if no road comes in there
var flags := 0
var bunker := Vector2i(-1, -1)
## Set by the generator: where the plan's (0, 0) goes on the map, whose it is, which half of the map it is in, and
## whether it stands on an island of its own.
var at := Vector2i.ZERO
var team := 0
var half := 0
var island := false
## The gates opened so far: side (index into SIDES) → the street cell it opens onto.
var gates := {}

var _cells := PackedInt32Array()
var _rng: RandomNumberGenerator
var _mirrored := true  # the map is point-symmetric, so the plan has to work turned round too
var _turrets := 1.0  # how readily turrets are set inside the base (MapGenerator.DEFENCES_FACTOR)


## Draws a plan. `big` (0–2) is the map's size; `with_flag`: false leaves the flag houses out (an island a jeep can't
## reach, the player's own base on a one-player map); `with_bunker`: false gives a HOME without one (the enemy's); `mirrored`: false for a one-player map.
static func draw(rng: RandomNumberGenerator, a_kind: Kind, big: int, turrets: float, with_flag: bool = true, with_bunker: bool = true, mirrored: bool = true) -> MapBase:
	var b := MapBase.new()
	b._mirrored = mirrored
	b._rng = rng
	b.kind = a_kind
	b._turrets = turrets
	match a_kind:
		Kind.HOME:
			b._draw_home(with_flag, with_bunker)
		Kind.FORT:
			b._draw_fort(big, with_flag)
		Kind.BARRACKS:
			b._draw_barracks(big)
		Kind.DEPOT:
			b._draw_depot()
		Kind.VILLAGE:
			b._draw_village()
	var wall_chance: float = [0.65, 0.9, 0.65, 0.5, 0.0][a_kind]
	b.walled = rng.randf() < wall_chance
	var side := rng.randi() % 4
	if rng.randf() < 0.2 and a_kind != Kind.FORT:
		b.open_side = side
	return b


## The base's rectangle on the map, walls included.
func rect() -> Rect2i:
	return Rect2i(at - Vector2i.ONE, size + Vector2i(2, 2))


## The rectangle nothing else may use: the walls and one cell round them, where the roads come in.
func zone() -> Rect2i:
	return rect().grow(1)


func centre() -> Vector2i:
	return at + size / 2


func cell(c: Vector2i) -> int:
	return _cells[c.y * size.x + c.x] if _inside(c) else OPEN


## The street cell inside `side` a gate there opens onto: the one nearest the middle of that side.
func gate_cell(side: int) -> Vector2i:
	if gates.has(side):
		return gates[side]
	var d := SIDES[side]
	var best := Vector2i(-1, -1)
	var best_off := 1 << 20
	for i in (size.x if d.x == 0 else size.y):
		var c := Vector2i(i, size.y - 1 if d.y > 0 else 0) if d.x == 0 else Vector2i(size.x - 1 if d.x > 0 else 0, i)
		var off := absi(2 * i + 1 - (size.x if d.x == 0 else size.y))
		if cell(c) == STREET and off < best_off:
			best = c
			best_off = off
	return best


## Where a road comes to the gate on `side`: the cell outside it, on the map.
func exit(side: int) -> Vector2i:
	return at + gate_cell(side) + SIDES[side] * 2


# ── plans ─────────────────────────────────────────────────────────────────────


## Four blocks in a ring road: the bunker's and the flag house's garden on one side of the middle street, depots and
## a block of buildings on the other.
func _draw_home(with_flag: bool, with_bunker: bool) -> void:
	var yard := 3 if _rng.randf() < 0.6 else 5
	var garden := _rng.randi_range(5, 7)
	var deep := 3 if _rng.randf() < 0.7 else 5
	var turn := _rng.randf() < 0.5
	var flip_x := _rng.randf() < 0.5
	var flip_y := _rng.randf() < 0.5
	var across := [garden, yard] if flip_x else [yard, garden]
	var down := [2, deep] if flip_y else [deep, 2]
	_streets([0, 1 + across[0], 2 + across[0] + across[1]], [0, 1 + down[0], 2 + down[0] + down[1]], turn)
	var home := Vector2i(1 if flip_x else 0, 1 if flip_y else 0)
	var depots_by_bunker := _rng.randf() < 0.5
	for i in 2:
		for j in 2:
			var x: int = 1 + (across[0] + 1) * i
			var y: int = 1 + (down[0] + 1) * j
			var block := Rect2i(x, y, across[i], down[j])
			if turn:
				block = Rect2i(y, x, down[j], across[i])
			if j == home.y and i == home.x:
				if with_bunker:
					_bunker(block)
				else:
					_garden(block, true)
			elif j == home.y:
				_garden(block, with_flag)
			elif (i == home.x) == depots_by_bunker:
				_depots(block, 3)
			else:
				_rows(block)


## A flag house in a garden with a ring road round it; sometimes two side by side, or a row of buildings behind.
func _draw_fort(big: int, with_flag: bool) -> void:
	var w := 5 if _rng.randf() < 0.5 else 7
	var h := 3 if _rng.randf() < 0.4 else 5
	var twin := _rng.randf() < 0.15 * big
	var wing := _rng.randf() < 0.4
	var turn := _rng.randf() < 0.5
	var xs := [0, w + 1]
	if twin:
		xs.append(2 * w + 2)
	var ys := [0, h + 1]
	if wing and not twin:
		ys.append(h + 4)
	for b in _streets(xs, ys, turn):
		if (b.size.x if not turn else b.size.y) == w and (b.size.y if not turn else b.size.x) == h:
			_garden(b, with_flag)
		else:
			_rows(b)


## Rows of buildings back to back, a street between each two and one down the middle.
func _draw_barracks(big: int) -> void:
	var rows := _rng.randi_range(1, 2 if big == 0 else 3)
	var half_width := _rng.randi_range(3, 5)
	var ring := _rng.randf() < 0.5
	var turn := _rng.randf() < 0.5
	var ys := []
	for i in rows + 1:
		ys.append(i * 3)
	var xs := [0, half_width + 1, 2 * half_width + 2] if ring else [half_width]
	var blocks := _streets(xs, ys, turn, Vector2i(0 if ring else 2 * half_width + 1, 0))
	var yard := _rng.randi() % blocks.size() if _rng.randf() < 0.35 and rows > 1 else -1
	for i in blocks.size():
		if i == yard:
			_yard(blocks[i])
		else:
			_rows(blocks[i])


## Two rows of depots between two streets, often with a block of buildings or a yard beyond.
func _draw_depot() -> void:
	var w := _rng.randi_range(5, 8)
	var second := _rng.randf() < 0.5
	var turn := _rng.randf() < 0.5
	var ys := [0, 3]
	if second:
		ys.append(6)
	var blocks := _streets([0, w + 1], ys, turn)
	_depots(blocks[0], 5)
	if second:
		if _rng.randf() < 0.3:
			_yard(blocks[1])
		else:
			_rows(blocks[1])


## One or two streets across a long one, houses along them, and trees behind the houses.
func _draw_village() -> void:
	var w := _rng.randi_range(6, 10)
	var h := _rng.randi_range(5, 9)
	var ys := [_rng.randi_range(1, 2), h - 2] if h >= 7 and _rng.randf() < 0.6 else [_rng.randi_range(1, h - 2)]
	for b in _streets([_rng.randi_range(2, w - 3)], ys, _rng.randf() < 0.5, Vector2i(w, h)):
		if mini(b.size.x, b.size.y) == 2 and _rng.randf() < 0.2:
			_depots(b, 2)
		else:
			_rows(b)


# ── blocks ────────────────────────────────────────────────────────────────────


## Lays the streets at `xs` and `ys` (each the whole way across; `turn` swaps the two) and returns the blocks between
## them. The base ends at the outermost streets unless `wanted` makes it wider or deeper.
func _streets(xs: Array, ys: Array, turn: bool, wanted: Vector2i = Vector2i.ZERO) -> Array[Rect2i]:
	size = Vector2i(maxi(int(xs.back()) + 1, wanted.x), maxi(int(ys.back()) + 1, wanted.y))
	if turn:
		size = Vector2i(size.y, size.x)
		var swap := xs
		xs = ys
		ys = swap
	_cells.resize(size.x * size.y)
	_cells.fill(OPEN)
	for x in xs:
		for y in size.y:
			_lay(Vector2i(x, y), STREET)
	for y in ys:
		for x in size.x:
			_lay(Vector2i(x, y), STREET)
	var out: Array[Rect2i] = []
	var ex: Array = [-1] + xs + [size.x]
	var ey: Array = [-1] + ys + [size.y]
	for j in ey.size() - 1:
		for i in ex.size() - 1:
			var r := Rect2i(ex[i] + 1, ey[j] + 1, ex[i + 1] - ex[i] - 1, ey[j + 1] - ey[j] - 1)
			if r.size.x > 0 and r.size.y > 0:
				out.append(r)
	return out


## Buildings of one kind along the block's streets, each facing its street; trees where no street reaches. Now and then
## a guard tower on a corner or a hospital among them.
func _rows(r: Rect2i) -> void:
	var row: Array = ROWS[_rng.randi() % ROWS.size()]
	var full := _rng.randf_range(0.7, 1.0)
	var odd := _rng.randi() % (r.size.x * r.size.y) if _rng.randf() < 0.35 else -1
	var odd_is_tower := _rng.randf() < 0.6
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var side := _street_side(c)
			var there := _rng.randf() < full
			var plant := _rng.randf() < 0.45
			var mixed := _rng.randf() < 0.5
			if cell(c) != OPEN:
				pass
			elif side < 0:
				_lay(c, PLANT if plant else OPEN)
			elif n == odd:
				# (A guard tower looks out over the corner it stands on; team 0's face the four diagonals.)
				_lay(c, [196, 175, 176, 197][side] if odd_is_tower else HOSPITAL[side])
			elif there:
				# (Houses and factories go together in the original, one among the other.)
				_lay(c, HOUSE[side] if row == FACTORY and mixed else row[side])
			n += 1


## The bunker with open ground round it and a lane to the street.
func _bunker(r: Rect2i) -> void:
	_clear(r)
	bunker = r.position + r.size / 2
	_lay(bunker, BUNKER)
	_lane(bunker, r)


## A flag house (or, without one, an outpost) in the middle of a planted block, a lane from the street to its door,
## and turrets beside it.
func _garden(r: Rect2i, with_flag: bool) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var roll := _rng.randf()
			_lay(Vector2i(x, y), PLANT if roll < 0.45 else (BED if roll < 0.6 else OPEN))
	var c := r.position + r.size / 2
	_lay(c, FLAG_HOUSE if with_flag else OUTPOST)
	if with_flag:
		flags += 1
	var long := Vector2i(2, 0) if r.size.x >= r.size.y else Vector2i(0, 2)
	var guarded := _rng.randf() < 0.6 * _turrets
	var big := _rng.randf() < 0.4
	if guarded and maxi(r.size.x, r.size.y) >= 5:
		_lay(c + long, BIG_TURRET if big else TURRET)
		_lay(c - long, BIG_TURRET if big else TURRET)
	_lane(c, r)


## Fuel depots along the block's streets with a gap between each two, up to `most`, and an ammo store. Every depot has
## road at its dock, as in the original. The store only opens south, so its south side is paved out to a street; on a
## mirrored map its mirror image opens south too, which is our north, so that side is as well.
func _depots(r: Rect2i, most: int) -> void:
	var docks: Array[Vector2i] = [Vector2i(0, 1)]
	if _mirrored:
		docks.append(Vector2i(0, -1))
	var spots: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if docks.all(func(d: Vector2i) -> bool: return cell(c + d) == STREET or (_inside(c + d) and _street_side(c + d) >= 0)):
				spots.append(c)
	if not spots.is_empty():
		var c := spots[_rng.randi() % spots.size()]
		_lay(c, AMMO)
		for d in docks:
			_lay(c + d, STREET)
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var side := _street_side(c)
			if cell(c) != OPEN or side < 0 or n >= most:
				continue
			var crowded := false
			for d in SIDES:
				crowded = crowded or cell(c + d) in FUEL or cell(c + d) == AMMO
			if not crowded:
				_lay(c, FUEL[side])
				n += 1


## An outpost with open, planted ground round it.
func _yard(r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_lay(Vector2i(x, y), BED if _rng.randf() < 0.3 else OPEN)
	_lay(r.position + r.size / 2, OUTPOST)


func _clear(r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_lay(Vector2i(x, y), CLEAR)


## Paves the shortest straight way from `c` to a street round its block; between equals, the draw decides.
func _lane(c: Vector2i, r: Rect2i) -> void:
	var best := -1
	var best_n := 1 << 20
	var from := _rng.randi() % 4
	for i in 4:
		var side := (from + i) % 4
		var p := c + SIDES[side]
		var n := 0
		while r.has_point(p):
			p += SIDES[side]
			n += 1
		if cell(p) == STREET and n < best_n:
			best = side
			best_n = n
	if best >= 0:
		for i in best_n:
			_lay(c + SIDES[best] * (i + 1), STREET)


## Which side of `c` a street runs along (index into SIDES), or −1.
func _street_side(c: Vector2i) -> int:
	for side in 4:
		if cell(c + SIDES[side]) == STREET:
			return side
	return -1


func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y


func _lay(c: Vector2i, id: int) -> void:
	_cells[c.y * size.x + c.x] = id
