## Random maps, laid out the way the original's are: several bases on each side, each a walled block of straight
## streets with a job of its own (`MapBase`: home, fort, barracks, depot, village), joined from gate to gate by
## straight roads, with long walls across the land where the roads pass and a few small islands with a base too.
##
## The land is shaped by noise round a spine that joins the two bunkers, so both sides can always drive to each other,
## and round every base, so each has its ground. A two-player map is point-symmetric (team 1's half is team 0's turned
## 180° about the centre), so neither side is favoured; everything is worked out for team 0's half and mirrored.
##
## Every map has a shape and a size, drawn from its seed (`_plan`): an island (land round the straight line between
## the bunkers), an isthmus (a lobe round each bunker joined by a narrow neck), a bend (the land swings out to one side
## and back to the other, an S), or an atoll (two arms round a lagoon, so there are two ways across); small, medium
## or large (bunkers 30 to 88 tiles apart). Bigger maps get more bases, flag houses, walls and turrets.
##
## The coast follows a fine height field: every tile is 4×4 blocks of land, shallow or deep water, and each tile is
## the coast tile from the catalogue whose water samples match its blocks best, so the renderer's shoreline traces
## the noise. The same seed always gives the same map, so everything random here comes from `_rng`, in a fixed
## order. (Online play sends the map's tiles, not its seed: two kinds of processor need not agree to the last tile.)
##
## One-player maps (`generate(seed, 1)`) are made the same way but not mirrored, as the shipped ones aren't: the player
## has a home base with no flag house, and every other base on the map, on both halves, is the enemy's. Only maps where
## a jeep can drive from the bunker to every enemy flag house are kept, since the flag may hide in any of them.
class_name MapGenerator
extends RefCounted

const COLS := RfmMap.COLS
const ROWS := RfmMap.ROWS
const SUB := 4  # blocks per tile side, as in the tile catalogue's water samples
const N := COLS * SUB
## The shortest land walk between the bunkers, in tiles, for a map to be kept: at least WALK_MIN (the hand-made maps'
## median is about 25), and no more than the spine's length times WALK_STRETCH plus WALK_SLACK (round a base, through
## a ford), or it isn't worth driving.
const WALK_MIN := 20
const WALK_STRETCH := 1.5
const WALK_SLACK := 24.0

## What the land is built round (`_lay_spine`).
enum Shape { ISLAND, ISTHMUS, BEND, ATOLL }
enum Size { SMALL, MEDIUM, LARGE }
const SHAPE_NAMES: Array[String] = ["island", "isthmus", "bend", "atoll"]
const SIZE_NAMES: Array[String] = ["small", "medium", "large"]
## How heavily a map is defended (the "defences" option): turrets out in the field and inside the bases are this many
## times the usual, and walls have them closer together or further apart (WALL_RUN). Gates and wall ends keep their
## turrets whatever it says (`MapRules`).
enum Defences { LIGHT, NORMAL, HEAVY }
const DEFENCES_NAMES: Array[String] = ["light", "normal", "heavy"]
const DEFENCES_FACTOR := [0.5, 1.0, 1.8]
## The longest stretch of wall between two turrets, per defences (lowest, highest; drawn for each base). The
## original's are seldom over five.
const WALL_RUN := [[7, 9], [3, 5], [1, 2]]
## Each side's vehicles (the "fleet" option), as jeeps, tanks, helicopters and ASVs: the standard one is what most of
## the original's maps give, and its largest for all but the helicopters.
enum Fleet { SMALL, STANDARD, LARGE }
const FLEET_NAMES: Array[String] = ["small", "standard", "large"]
const FLEETS := [[4, 2, 2, 2], [8, 3, 3, 3], [12, 5, 5, 5]]
## Half the distance between the bunkers, in tiles, per size (the hand-made maps of levels 2 to 4 run from under 20
## apart to nearly 100).
const BASE_REACH := [[15.0, 21.0], [22.0, 32.0], [31.0, 44.0]]
## How far the noise alone can raise land, per size: stray islands round a small map, whole land masses round a
## large one.
const ISLANDS := [[0.05, 0.3], [0.05, 0.36], [0.1, 0.42]]
## On each half of the map, per size (lowest, highest): bases on the mainland besides home, bases on islands of their
## own, long walls across the land, and posts beside the roads.
const BASES := [[1, 2], [3, 4], [4, 6]]
const ISLETS := [[0, 1], [1, 2], [1, 3]]
const LONG_WALLS := [[0, 1], [1, 2], [2, 3]]
const POSTS := [[1, 3], [2, 5], [4, 7]]
const FIELD_TURRETS := [[2, 4], [3, 6], [5, 9]]
## How far from the spine a mainland base may lie, per shape, so that a neck stays a neck and a lagoon water; an
## island's grows with its size.
const OFF_SPINE := [[18.0, 26.0, 36.0], [0.0, 22.0, 28.0], [0.0, 14.0, 17.0], [9.0, 10.0, 12.0]]
## No base comes closer than this to the middle line (the ford or strait), nor to the edge of the map.
const OFF_MIDDLE := 4.0
const OFF_EDGE := 11
## A mainland road between two bases is no longer than this, as the crow flies.
const LINK_MAX := 34.0

enum Level { LAND, SHALLOW, DEEP }

# Ground and coast tiles (ids from data/tiles.json).
const DEEP_ID := 1
const SHALLOW_IDS := [20, 40, 41, 60, 61, 100, 101]
const COAST_IDS := [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 22, 23, 24, 25, 26, 27, 28, 29,
	30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 82, 83, 102, 103]
const SAND_IDS := [0, 0, 0, 0, 0, 0, 21]
const DARK_SAND_IDS := [42, 43, 62, 63]
const OLIVE_IDS := [46, 47, 66, 67, 84, 85, 88, 104, 105]
## The original's palms (BNO_PALM_1S / _2S). Bytes 138–150 look like palms in the web catalog but have no shape in the
## original (tile class 0): plain ground there.
const PALM_IDS := [121, 123]
const BUSH_IDS := [120, 122, 124, 129, 131, 133]
const BED_IDS := [134, 135, 136, 137]
const ROCK_IDS := [125, 126]
const SEA_ROCK_IDS := [127, 128]
const ROAD_NS := 52
const ROAD_EW := 72
## Bridge ends (`MapWorld`): 49 a bridge's west end and 50 its east end, 69 its north end and 70 its south end; the
## water between them carries the deck.
const BRIDGE_WEST := 49
const BRIDGE_EAST := 50
const BRIDGE_NORTH := 69
const BRIDGE_SOUTH := 70
const BRIDGE_MAX := 9
## Road tiles by which neighbours are road, as a mask of N=1, S=2, W=4, E=8 (the shapes the hand-made maps use).
const ROAD_BY_MASK := {
	0: 52, 1: 52, 2: 52, 3: 52, 4: 72, 8: 72, 12: 72,
	10: 53, 6: 55, 9: 93, 5: 95,  # corners: SE, SW, NE, NW
	14: 54, 11: 73, 7: 75, 13: 94,  # T-junctions: SWE, NSE, NSW, NWE
	15: 74,  # crossroads
}

## Team 0's pieces, as `_set_piece` takes them. Team 1's of the same kind is TEAM_STEP further on, the bunker's
## BUNKER_STEP.
const TEAM_STEP := 40
const BUNKER_STEP := 20
const TURRET := MapBase.TURRET
const BIG_TURRET := MapBase.BIG_TURRET
const GUARD_TOWER := 175
## Walls by the way they run: BNO_WALL_H lies along x (east–west), BNO_WALL_V along z (the catalogue's
## "straightEW"/"straightNS" names describe the other axis). Gates likewise: BNO_GATE_H in a wall along x, across a
## north–south road.
const WALL_ALONG_X := 192
const WALL_ALONG_Y := 172
const GATE_IN_X_WALL := 191
const GATE_IN_Y_WALL := 171
## Which piece a piece looks like turned round by 180°, where that isn't itself: buildings and fuel depots facing the
## other way, guard towers watching the opposite corner.
const TURNED := {
	161: 182, 182: 161, 181: 162, 162: 181, 163: 184, 184: 163, 183: 164, 164: 183, 165: 186, 186: 165, 185: 166, 166: 185,
	187: 168, 168: 187, 169: 190, 190: 169, 189: 170, 170: 189, 175: 197, 197: 175, 176: 196, 196: 176,
}

const SIDES: Array[Vector2i] = MapBase.SIDES

var _rng := RandomNumberGenerator.new()
## What `_plan` drew for this map, and the map itself (`make`).
var shape := Shape.ISLAND
var size := Size.SMALL
var bases := 0  # how many bases there are on the whole map
var map: RfmMap
## What the player asked for (`make`'s options): a size and a shape, −1 for whatever the seed draws, and how heavily
## defended.
var want_size := -1
var want_shape := -1
var defences := Defences.NORMAL
## The match's rules, which a map carries in its header: how many vehicles each side has, and whether helicopters
## are among them (a dozen of the original's maps have none).
var fleet := Fleet.STANDARD
var helicopters := true
var attempts := 0  # how many tries the seed took
var rejected := ""  # why `_build` gave up on an attempt, for the tools
var _levels := PackedByteArray()  # N×N blocks
## Per tile, what `_shape_land` found: the one level all its blocks have (Level), or MIXED when they differ (or may), so
## `_cut_channel` and `_pick_ground_tiles` only look at the blocks of tiles that need it.
var _tile_level := PackedByteArray()
const MIXED := 255
var _tiles := PackedByteArray()
var _reserved := PackedByteArray()  # tiles kept clear of props (bases, roads, depot pads)
var _zoned := PackedByteArray()  # tiles in a base's zone (`MapBase.zone`)
var _bunkers: Array[Vector2i] = []  # the second is where the enemy's main base stands on a one-player map
## The bases, each half's main one first; on a two-player map team 0's only (team 1's are their mirrors).
var _bases: Array[MapBase] = []
var _links: Array = []  # [base, base]: the roads wanted between mainland bases
## The spine (`_lay_spine`): its stretches, how long the way along it is from bunker to bunker, and the point home
## faces. `_place_bases` adds stretches of its own round and between the bases.
var _stretches: Array = []
var _spine: Array = []
var _spine_len := 0.0
var _toward := Vector2.ZERO
# The channel that splits the land between the bunkers (`_cut_channel`), along the line through the centre across
# `_dir` (bunker 0 → bunker 1): whether there is one at all, and where on that line the land crosses it: `_ford_at`
# tiles from the centre, on both sides (0: one crossing, in the middle; an atoll has one on each arm).
var _has_channel := false
var _strait := false  # a wider channel with no ford, crossed by bridges (`_lay_bridges`) instead
var _dir := Vector2.RIGHT
var _ford_at := 0.0
var _deck := PackedByteArray()  # water tiles under a bridge deck
var _bridgeheads: Array[Vector2i] = []  # team 0's ends of the bridges
var _solo := false  # a one-player map
var _roads: AStarGrid2D  # where roads may run (`_survey`), with `_cost` its weights (INF: nowhere)
var _cost := PackedFloat32Array()
var _joined := PackedByteArray()  # road cells that lead to a main base (a bridge's own approaches don't, yet)


## A random map for `players` (1 or 2); null if no attempt made a playable one. `options` as for `make`.
static func generate(seed_value: int, players: int = 2, options: Dictionary = {}) -> RfmMap:
	var g := make(seed_value, players, options)
	return g.map if g != null else null


## The generator that made the map for a seed: its `map`, and what it drew for it (`shape`, `size`, `bases`). Null if
## no attempt made a playable map.
##
## `options` are the player's picks, each left out for the usual: "size" (a Size) and "shape" (a Shape) take the
## seed's draw out of its hands, "defences" (a Defences) thins the turrets out or thickens them, "fleet" (a Fleet)
## and "helicopters" (false: none) set the vehicles each side gets.
static func make(seed_value: int, players: int = 2, options: Dictionary = {}) -> MapGenerator:
	for attempt in 40:
		var g := MapGenerator.new()
		g._solo = players == 1
		g.want_size = clampi(int(options.get("size", -1)), -1, Size.LARGE)
		g.want_shape = clampi(int(options.get("shape", -1)), -1, Shape.ATOLL)
		g.defences = clampi(int(options.get("defences", Defences.NORMAL)), Defences.LIGHT, Defences.HEAVY)
		g.fleet = clampi(int(options.get("fleet", Fleet.STANDARD)), Fleet.SMALL, Fleet.LARGE)
		g.helicopters = bool(options.get("helicopters", true))
		g.map = g._build(seed_value * 41 + attempt)
		if g.map != null:
			g.map.map_name = "Random %d" % seed_value
			g.attempts = attempt + 1
			return g
	return null


## "large atoll, 12 bases": what a map is, for the map list, the tools and the tests.
func describe() -> String:
	return "%s %s, %d bases" % [SIZE_NAMES[size], SHAPE_NAMES[shape], bases]


## Whether the options make a match easier than the usual: thin defences, or more vehicles to spend. A random map
## made that way earns no medals (`Game.medals_count`).
static func eased(options: Dictionary) -> bool:
	return int(options.get("defences", Defences.NORMAL)) == Defences.LIGHT or int(options.get("fleet", Fleet.STANDARD)) == Fleet.LARGE


## Whether a map of that size can have that shape (−1 for either: any): a small one has no room for a neck or a bend.
static func fits(a_size: int, a_shape: int) -> bool:
	return not (a_size == Size.SMALL and a_shape in [Shape.ISTHMUS, Shape.BEND])


## The options as the words a map's id carries after its seed ("random:12:large:atoll:heavy:no-helicopters"), in a
## fixed order, and back again; the usual (any size, any shape, normal defences, the standard fleet with its
## helicopters) has no word.
static func option_words(options: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var a_size := int(options.get("size", -1))
	var a_shape := int(options.get("shape", -1))
	var a_defences := int(options.get("defences", Defences.NORMAL))
	if a_size >= 0 and a_size < SIZE_NAMES.size():
		out.append(SIZE_NAMES[a_size])
	if a_shape >= 0 and a_shape < SHAPE_NAMES.size():
		out.append(SHAPE_NAMES[a_shape])
	if a_defences != Defences.NORMAL and a_defences >= 0 and a_defences < DEFENCES_NAMES.size():
		out.append(DEFENCES_NAMES[a_defences])
	var a_fleet := int(options.get("fleet", Fleet.STANDARD))
	if a_fleet != Fleet.STANDARD and a_fleet >= 0 and a_fleet < FLEET_NAMES.size():
		out.append(FLEET_NAMES[a_fleet] + "-fleet")
	if not bool(options.get("helicopters", true)):
		out.append("no-helicopters")
	return out


static func options_from(words: PackedStringArray) -> Dictionary:
	var out := {}
	for w in words:
		if w in SIZE_NAMES:
			out["size"] = SIZE_NAMES.find(w)
		elif w in SHAPE_NAMES:
			out["shape"] = SHAPE_NAMES.find(w)
		elif w in DEFENCES_NAMES:
			out["defences"] = DEFENCES_NAMES.find(w)
		elif w.ends_with("-fleet") and w.trim_suffix("-fleet") in FLEET_NAMES:
			out["fleet"] = FLEET_NAMES.find(w.trim_suffix("-fleet"))
		elif w == "no-helicopters":
			out["helicopters"] = false
	return out


func _build(s: int) -> RfmMap:
	_rng.seed = s
	_tiles.resize(COLS * ROWS)
	_reserved.resize(COLS * ROWS)
	_zoned.resize(COLS * ROWS)
	_deck.resize(COLS * ROWS)
	_plan()
	_place_bunkers()
	if not _place_bases():
		rejected = "no room for a main base"
		return null
	_shape_land()
	_pick_ground_tiles()
	for b in _bases:
		_claim(b)
	if _strait and not _lay_bridges():
		rejected = "no bridge"
		return null
	if not _build_bases():
		rejected = "a base in the water"
		return null
	_survey()
	if not _lay_highway():
		rejected = "no way across"
		return null
	if not _link_bases():
		rejected = "a flag house without a road"
		return null
	_fix_road_tiles()
	for b in _bases:
		if b.walled:
			_wall_in(b)
	_lay_long_walls()
	_place_chokepoint_defence()
	_place_posts()
	_place_field_turrets()
	_scatter_props()
	# Reject maps whose bunkers don't join by land, or join by a walk too short to play or too long to be worth driving.
	var reach := _reachable_from(_bunkers[0])
	var goal := _bunkers[1]
	var walk := reach[goal.y * COLS + goal.x]
	if walk < WALK_MIN or walk > _spine_len * WALK_STRETCH + WALK_SLACK:
		rejected = "no way across" if walk < 0 else ("walk of %d too %s" % [walk, "short" if walk < WALK_MIN else "long"])
		return null
	if not _flags_reachable(reach):
		rejected = "a flag house out of reach"
		return null
	bases = _bases.size() * (1 if _solo else 2)
	var m := RfmMap.blank()
	m.multiplayer = not _solo
	m.author = "Generator"
	m.difficulty = 3
	m.jeep_lives = FLEETS[fleet][0]
	m.tank_lives = FLEETS[fleet][1]
	m.helicopter_lives = FLEETS[fleet][2] if helicopters else 0
	m.asv_lives = FLEETS[fleet][3]
	m.drones = 0
	m.tiles = _tiles
	return m


## The map's size and shape, drawn from the seed; a size or shape the player asked for (`want_size`, `want_shape`)
## takes the draw's place, after it is made. A small map is an island or an atoll: its bunkers are too close together
## for a neck or a bend to show, so asking for one of those makes the map at least medium.
func _plan() -> void:
	var roll := _rng.randf()
	size = Size.SMALL if roll < 0.3 else (Size.MEDIUM if roll < 0.7 else Size.LARGE)
	if want_size >= 0:
		size = want_size as Size
	roll = _rng.randf()
	if size == Size.SMALL:
		shape = Shape.ISLAND if roll < 0.65 else Shape.ATOLL
	elif roll < 0.3:
		shape = Shape.ISLAND
	elif roll < 0.5:
		shape = Shape.ISTHMUS
	elif roll < 0.8:
		shape = Shape.BEND
	else:
		shape = Shape.ATOLL
	if want_shape >= 0:
		shape = want_shape as Shape
		if not fits(size, shape):
			size = Size.MEDIUM


## One of a pair [lowest, highest].
func _draw(span: Array) -> int:
	return _rng.randi_range(span[0], span[1])


## A count of turrets as heavily as the map is to be defended (`defences`).
func _defended(n: int) -> int:
	return roundi(n * DEFENCES_FACTOR[defences])


# ── shape ─────────────────────────────────────────────────────────────────────


## The two bunkers, mirrored through the centre, along a random direction and as far apart as the map's size says
## (BASE_REACH; a walk between them that is neither too short nor too long is the gate in `_build`), and the spine
## between them.
func _place_bunkers() -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(BASE_REACH[size][0], BASE_REACH[size][1])
	var c := Vector2(COLS, ROWS) * 0.5
	var p := c + Vector2(cos(a), sin(a)) * r
	var b0 := Vector2i(roundi(p.x), roundi(p.y))
	_bunkers = [b0, _mirror(b0)]
	var from := Vector2(_bunkers[0]) + Vector2(0.5, 0.5)
	var to := Vector2(_bunkers[1]) + Vector2(0.5, 0.5)
	var apart := _length(to.x - from.x, to.y - from.y)
	_dir = Vector2((to.x - from.x) / apart, (to.y - from.y) / apart)
	_spine = _lay_spine(from, to)
	_stretches = _spine.duplicate()


static func _mirror(c: Vector2i) -> Vector2i:
	return Vector2i(COLS - 1 - c.x, ROWS - 1 - c.y)


## The spine the land is built round, from base `a` to base `b`: stretches [from, to, width], where width is how far
## from the stretch the land reaches before the noise has its say. The stretches are their own mirror image, so the
## land is too. Also sets how long the way along the spine is, where the fords go and what team 0's base faces.
func _lay_spine(a: Vector2, b: Vector2) -> Array:
	var span := _length(b.x - a.x, b.y - a.y)
	var out: Array = []
	_spine_len = span
	_ford_at = 0.0
	_toward = Vector2(COLS, ROWS) * 0.5
	match shape:
		Shape.ISLAND:
			out.append([a, b, _rng.randf_range(11.0, 18.0)])
		Shape.ISTHMUS:
			# A lobe round each base, small enough to leave ten tiles of neck between them.
			var lobe := minf(_rng.randf_range(11.0, 16.0), (span - 10.0) / 2.6)
			out.append([a, a, lobe])
			out.append([b, b, lobe])
			out.append([a, b, _rng.randf_range(3.5, 5.5)])
		Shape.BEND:
			# An S: out to one side over the first half, to the other over the second.
			var width := _rng.randf_range(8.0, 12.0)
			var swing := span * _rng.randf_range(0.22, 0.38) * (1.0 if _rng.randf() < 0.5 else -1.0)
			var points := PackedVector2Array()
			for i in 13:
				var t := i / 12.0
				points.append(_spine_point(a, b, t, swing * (_arch(t * 2.0) if t < 0.5 else -_arch(t * 2.0 - 1.0))))
			_spine_len = 0.0
			for i in 12:
				out.append([points[i], points[i + 1], width])
				_spine_len += _length(points[i + 1].x - points[i].x, points[i + 1].y - points[i].y)
			_toward = points[2]
		Shape.ATOLL:
			# Two arms round a lagoon: wide enough apart that the middle stays water.
			var width := _rng.randf_range(6.0, 9.0)
			var swing := clampf(span * _rng.randf_range(0.4, 0.65), width * 1.5 + 7.0, 44.0)
			_spine_len = 0.0
			for side in [1.0, -1.0]:
				var points := PackedVector2Array()
				for i in 11:
					var t := i / 10.0
					points.append(_spine_point(a, b, t, swing * side * _arch(t)))
				for i in 10:
					out.append([points[i], points[i + 1], width])
					if side > 0.0:
						_spine_len += _length(points[i + 1].x - points[i].x, points[i + 1].y - points[i].y)
				if side > 0.0:
					_toward = points[3]
			_ford_at = swing
	return out


## The point `t` of the way from `a` to `b`, `out` tiles to the side.
func _spine_point(a: Vector2, b: Vector2, t: float, out: float) -> Vector2:
	return Vector2(a.x + (b.x - a.x) * t - _dir.y * out, a.y + (b.y - a.y) * t + _dir.x * out)


## Lengths and the products that decide which side of a line a point is on are worked out here in plain arithmetic,
## one step at a time, and not with Vector2's own `length`, `dot` and `lerp`: those are compiled code that some
## processors do in fused steps, which can differ in the last bit from one machine to the next, and a last bit decides
## which tiles are land.
static func _length(x: float, y: float) -> float:
	return sqrt(x * x + y * y)


## An arch from 0 at t = 0 up to 1 at the middle and back to 0 at t = 1. A parabola and not a sine: plain arithmetic
## gives the same bits on every machine, a library's sine need not.
static func _arch(t: float) -> float:
	return 4.0 * t * (1.0 - t)


## Height over the block grid: every stretch (`_lay_spine`, `_raise`) a ridge that falls away to nothing at its width,
## widened and cut by noise, plus noise islands; solid ground under each base; the sea round the edge. On a two-player
## map each point is worked out once and copied to its mirror, so the two halves are the same to the last block.
func _shape_land() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / (_rng.randf_range(22.0, 34.0) * SUB)
	noise.fractal_octaves = 3
	var islands := _rng.randf_range(ISLANDS[size][0], ISLANDS[size][1])  # how far the noise alone can raise land
	# The spine on the tile lattice: the highest ridge at each point, only looked for where a ridge can reach.
	var hs := COLS + 1
	var ridge := PackedFloat32Array()
	ridge.resize(hs * hs)
	ridge.fill(-2.0)
	for st in _stretches:
		var p0: Vector2 = st[0]
		var ab: Vector2 = st[1] - p0
		var width: float = st[2]
		var len2 := ab.length_squared()
		var reach := width * 2.0
		var x_lo := maxi(0, floori(minf(p0.x, st[1].x) - reach))
		var x_hi := mini(COLS, ceili(maxf(p0.x, st[1].x) + reach))
		var y_lo := maxi(0, floori(minf(p0.y, st[1].y) - reach))
		var y_hi := mini(ROWS, ceili(maxf(p0.y, st[1].y) + reach))
		for y in range(y_lo, y_hi + 1):
			for x in range(x_lo, x_hi + 1):
				var rx := x - p0.x
				var ry := y - p0.y
				if len2 > 0.0:
					var t := clampf((rx * ab.x + ry * ab.y) / len2, 0.0, 1.0)
					rx -= ab.x * t
					ry -= ab.y * t
				var v := 1.0 - sqrt(rx * rx + ry * ry) / width
				if v > ridge[y * hs + x]:
					ridge[y * hs + x] = v
	# Height at tile resolution ×2, then bilinear to blocks: smooth enough, and a quarter of the noise samples.
	var hn := COLS * 2 + 1
	var h := PackedFloat32Array()
	h.resize(hn * hn)
	var last := hn * hn - 1
	var firm := _firm_ground(hn)
	@warning_ignore("integer_division")
	for i in (hn * hn if _solo else (hn * hn + 1) / 2):
		@warning_ignore("integer_division")
		var y := i / hn
		var x := i % hn
		var px := x * 0.5
		var py := y * 0.5
		var n := noise.get_noise_2d(px * SUB, py * SUB)
		if not _solo:
			n = (n + noise.get_noise_2d((COLS - px) * SUB, (ROWS - py) * SUB)) * 0.5
		# The ridge between lattice points: the mean of the points round it.
		var r0 := (y >> 1) * hs + (x >> 1)
		var r := ridge[r0]
		if x & 1 and y & 1:
			r = (r + ridge[r0 + 1] + ridge[r0 + hs] + ridge[r0 + hs + 1]) * 0.25
		elif x & 1:
			r = (r + ridge[r0 + 1]) * 0.5
		elif y & 1:
			r = (r + ridge[r0 + hs]) * 0.5
		var v := r + n * 1.2
		v = maxf(v, n * 1.6 - 0.8 + islands)
		# Open sea at the edge, along a shore as ragged as any other.
		var edge := minf(minf(px, py), minf(COLS - px, ROWS - py))
		v = minf(v, (edge - 9.0) / 8.0 + n * 0.8)
		v = minf(maxf(v, firm[i]), (edge - 4.0) / 4.0)
		h[i] = v
		if not _solo:
			h[last - i] = v
	# Blocks: bilinear from the 3 × 3 height samples over their tile, so a tile whose samples are all clearly on one
	# side of both thresholds has that level in every block (the margin of 0.0001 is far wider than any rounding);
	# only the others are worked out block by block. The same levels as working out every block. A tile's mirror gets
	# the same levels, turned round.
	_levels.resize(N * N)
	_levels.fill(Level.DEEP)
	_tile_level.resize(COLS * ROWS)
	@warning_ignore("integer_division")
	for ti in (COLS * ROWS if _solo else COLS * ROWS / 2):
		@warning_ignore("integer_division")
		var row := ti / COLS
		var col := ti % COLS
		var i0 := row * 2 * hn + col * 2
		var lo := INF
		var hi := -INF
		for k in [i0, i0 + 1, i0 + 2, i0 + hn, i0 + hn + 1, i0 + hn + 2, i0 + 2 * hn, i0 + 2 * hn + 1, i0 + 2 * hn + 2]:
			lo = minf(lo, h[k])
			hi = maxf(hi, h[k])
		var level := MIXED
		if hi < -0.2201:
			level = Level.DEEP
		elif lo > 0.0001:
			level = Level.LAND
		elif hi < -0.0001 and lo > -0.2199:
			level = Level.SHALLOW
		_tile_level[ti] = level
		if not _solo:
			_tile_level[COLS * ROWS - 1 - ti] = level
		if level == Level.DEEP:
			continue
		for by in SUB:
			var y := row * SUB + by
			for bx in SUB:
				var x := col * SUB + bx
				var l := level
				if level == MIXED:
					var fx := (x + 0.5) / SUB * 2.0
					var fy := (y + 0.5) / SUB * 2.0
					var x0 := mini(int(fx), hn - 2)
					var y0 := mini(int(fy), hn - 2)
					var tx := fx - x0
					var ty := fy - y0
					var v := lerpf(lerpf(h[y0 * hn + x0], h[y0 * hn + x0 + 1], tx), lerpf(h[(y0 + 1) * hn + x0], h[(y0 + 1) * hn + x0 + 1], tx), ty)
					l = Level.LAND if v > 0.0 else (Level.SHALLOW if v > -0.22 else Level.DEEP)
				_levels[y * N + x] = l
				if not _solo:
					_levels[N * N - 1 - (y * N + x)] = l
	# An isthmus is a chokepoint already, so it is cut less often.
	_has_channel = _rng.randf() < (0.5 if shape == Shape.ISTHMUS else 0.7)
	_strait = _has_channel and _rng.randf() < 0.4
	if _has_channel:
		_cut_channel()
	_drown_specks()


## The height that keeps the ground under every base dry whatever the noise does, over `_shape_land`'s lattice of half
## tiles (`hn` a side): land to two tiles and a half past its walls, falling away beyond.
func _firm_ground(hn: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(hn * hn)
	out.fill(-2.0)
	for b in _bases:
		var r := b.rect()
		var rects: Array[Rect2i] = [r]
		if not _solo:
			rects.append(Rect2i(COLS - r.end.x, ROWS - r.end.y, r.size.x, r.size.y))
		for s in rects:
			for y in range(maxi(s.position.y * 2 - 12, 0), mini(s.end.y * 2 + 12, hn - 1) + 1):
				for x in range(maxi(s.position.x * 2 - 12, 0), mini(s.end.x * 2 + 12, hn - 1) + 1):
					var off_x := maxf(maxf(s.position.x - x * 0.5, x * 0.5 - s.end.x), 0.0)
					var off_y := maxf(maxf(s.position.y - y * 0.5, y * 0.5 - s.end.y), 0.0)
					out[y * hn + x] = maxf(out[y * hn + x], (2.6 - _length(off_x, off_y)) / 3.0)
	return out


## Takes away the specks of land the noise leaves in the sea: any scrap without at least a few whole tiles of land
## becomes shallows.
func _drown_specks() -> void:
	var has_land := PackedByteArray()
	has_land.resize(COLS * ROWS)
	for i in COLS * ROWS:
		if _tile_level[i] == Level.LAND:
			has_land[i] = 1
		elif _tile_level[i] == MIXED:
			@warning_ignore("integer_division")
			var from := i / COLS * SUB * N + i % COLS * SUB
			for k in SUB * SUB:
				@warning_ignore("integer_division")
				if _levels[from + k / SUB * N + k % SUB] == Level.LAND:
					has_land[i] = 1
					break
	for i in COLS * ROWS:
		if has_land[i] != 1:
			continue
		var scrap := PackedInt32Array([i])
		has_land[i] = 2
		var whole := 0
		var head := 0
		while head < scrap.size():
			var at := scrap[head]
			head += 1
			whole += 1 if _tile_level[at] == Level.LAND else 0
			for dy in [-COLS, 0, COLS]:
				for dx in [-1, 0, 1]:
					var n: int = at + dy + dx
					if n >= 0 and n < COLS * ROWS and has_land[n] == 1:
						has_land[n] = 2
						scrap.append(n)
		if whole >= 6:
			continue
		for at in scrap:
			_tile_level[at] = MIXED
			@warning_ignore("integer_division")
			var from := at / COLS * SUB * N + at % COLS * SUB
			for k in SUB * SUB:
				@warning_ignore("integer_division")
				var block := from + k / SUB * N + k % SUB
				if _levels[block] == Level.LAND:
					_levels[block] = Level.SHALLOW


## Splits the land across the middle with a channel of shallow water, across the line between the bases, left open
## at a ford where the land crosses it (two tiles of land wide: a narrower gap is coast, which is not walkable), so
## the only land route between the bases runs through a ford. An atoll has a ford on each arm. A strait is wider and
## has no ford: bridges cross it instead, and a jeep that loses them can still float over the shallows.
func _cut_channel() -> void:
	var perp := Vector2(-_dir.y, _dir.x)
	var mid := Vector2(COLS, ROWS) * 0.5
	var half_width := 2.0 if _strait else 0.75
	# Only tiles with land, near the channel's line: a block is at most 0.53 tiles along `_dir` from its tile's centre
	# (0.375 tiles each way), so a tile whose centre is 0.75 further than the channel's half width has nothing to cut.
	for row in ROWS:
		for col in COLS:
			var level := _tile_level[row * COLS + col]
			if level == Level.DEEP or level == Level.SHALLOW:
				continue
			if absf((col + 0.5 - mid.x) * _dir.x + (row + 0.5 - mid.y) * _dir.y) >= half_width + 0.75:
				continue
			_tile_level[row * COLS + col] = MIXED
			for by in SUB:
				var y := row * SUB + by
				for bx in SUB:
					var x := col * SUB + bx
					if _levels[y * N + x] != Level.LAND:
						continue
					var rx := (x + 0.5) / SUB - mid.x
					var ry := (y + 0.5) / SUB - mid.y
					if absf(rx * _dir.x + ry * _dir.y) < half_width \
							and (_strait or absf(absf(rx * perp.x + ry * perp.y) - _ford_at) > 1.0):
						_levels[y * N + x] = Level.SHALLOW


## Whether `c` is on a ford's lane: kept clear of props and field pieces so the ford stays open to vehicles.
func _in_lane(c: Vector2i) -> bool:
	if not _has_channel or _strait:
		return false
	var rx := c.x + 0.5 - COLS * 0.5
	var ry := c.y + 0.5 - ROWS * 0.5
	return absf(rx * _dir.x + ry * _dir.y) < 2.5 and absf(absf(ry * _dir.x - rx * _dir.y) - _ford_at) <= 2.5


# ── tiles ─────────────────────────────────────────────────────────────────────


## Each coast tile's blocks as levels: how it looks (wet share) and how it plays (water samples).
static var _coast_cache: Array = []


static func _coast_patterns() -> Array:
	if not _coast_cache.is_empty():
		return _coast_cache
	for id in COAST_IDS + [DEEP_ID, SHALLOW_IDS[0], 0]:
		var t := TileDb.get_tile(id)
		var water: Array = t.get("water", [])
		var look := PackedByteArray()
		var play := PackedByteArray()
		for i in SUB * SUB:
			var w := int(water[i]) if i < water.size() else 0
			var wet := TileDb.block_wet(id, i % SUB, i / SUB) >= 0.5
			look.append(Level.LAND if not wet else (Level.DEEP if w == 2 else Level.SHALLOW))
			play.append(w)
		_coast_cache.append([id, look, play])
	return _coast_cache


func _pick_ground_tiles() -> void:
	var patches := FastNoiseLite.new()
	patches.seed = _rng.randi()
	patches.frequency = 1.0 / 14.0
	var patterns := _coast_patterns()
	for row in ROWS:
		for col in COLS:
			var level := _tile_level[row * COLS + col]
			var key := 0
			if level == MIXED:
				# Its blocks as one base-3 number (the coast lookup's key); all alike after all, it's that level.
				var first := _levels[row * SUB * N + col * SUB]
				var same := true
				for by in SUB:
					var base := (row * SUB + by) * N + col * SUB
					for bx in SUB:
						var l := _levels[base + bx]
						key = key * 3 + l
						same = same and l == first
				if same:
					level = first
			var id: int
			if level == Level.LAND:
				var p := patches.get_noise_2d(col, row)
				if p > 0.45:
					id = OLIVE_IDS[_rng.randi() % OLIVE_IDS.size()]
				elif p < -0.5:
					id = DARK_SAND_IDS[_rng.randi() % DARK_SAND_IDS.size()]
				else:
					id = SAND_IDS[_rng.randi() % SAND_IDS.size()]
			elif level == Level.DEEP:
				id = DEEP_ID
			elif level == Level.SHALLOW:
				id = SHALLOW_IDS[_rng.randi() % SHALLOW_IDS.size()]
			else:
				id = _best_coast(key, col, row, patterns)
			_tiles[row * COLS + col] = id


## For each block pattern seen (`_pick_ground_tiles`' key), which coast patterns match it at the lowest cost.
static var _best_masks := {}


## The coast tile whose look (and, less, whose water for play) matches this tile's blocks best: the lowest whole-number
## cost (look 2 per level off, play 1), ties between equally good tiles going either way by a random draw per pattern.
## The patterns that share the lowest cost depend only on the blocks, so they are worked out once per pattern of
## blocks; the draws are still made, one per pattern in order, so the generator's random stream doesn't move. (The
## draw used to be added to each cost as up to 0.4; costs are whole numbers, so only the cheapest could ever win.)
func _best_coast(key: int, col: int, row: int, patterns: Array) -> int:
	var mask: PackedByteArray = _best_masks.get(key, PackedByteArray())
	if mask.is_empty():
		var want := PackedByteArray()
		for by in SUB:
			for bx in SUB:
				want.append(_levels[(row * SUB + by) * N + col * SUB + bx])
		var costs := PackedInt32Array()
		var lowest := 1 << 30
		for p in patterns:
			var look: PackedByteArray = p[1]
			var play: PackedByteArray = p[2]
			var cost := 0
			for i in want.size():
				cost += absi(int(want[i]) - int(look[i])) * 2 + absi(int(want[i]) - int(play[i]))
			costs.append(cost)
			lowest = mini(lowest, cost)
		mask.resize(costs.size())
		for i in costs.size():
			mask[i] = 1 if costs[i] == lowest else 0
		_best_masks[key] = mask
	var best_id := 0
	var best := INF
	for i in mask.size():
		var draw := _rng.randf()
		if mask[i] == 1 and draw < best:
			best = draw
			best_id = patterns[i][0]
	return best_id


func _is_land(col: int, row: int) -> bool:
	if col < 0 or row < 0 or col >= COLS or row >= ROWS:
		return false
	var t := TileDb.get_tile(_tiles[row * COLS + col])
	var water: Array = t.get("water", [])
	return t.get("terrain") == "sand" and (water.is_empty() or water.max() == 0)


# ── bases ─────────────────────────────────────────────────────────────────────


## Draws the bases and finds a place for each, before there is any land: the land is then built round them. Home goes
## round its bunker; the others go one by one beside a base already there, most of them straight in line with one of
## its gates, or somewhere along the spine; the last few go out to sea, on islands of their own. A two-player map gets
## its first half only. False when a main base doesn't fit round its bunker.
func _place_bases() -> bool:
	var turrets: float = DEFENCES_FACTOR[defences]
	for half in (2 if _solo else 1):
		var ours := half == 0
		var main: MapBase = null
		for attempt in 40:
			# On a one-player map the player's base has no flag house, and the enemy's has one for a bunker.
			var b := MapBase.draw(_rng, MapBase.Kind.HOME, size, turrets, not (_solo and ours), ours or not _solo, not _solo)
			b.half = half
			b.team = half
			b.at = _bunkers[half] - (b.bunker if b.bunker.x >= 0 else b.size / 2)
			if _fits(b, 4):
				main = b
				break
		if main == null:
			return false
		_add_base(main)
		var mainland: Array[MapBase] = [main]
		for i in _draw(BASES[size]):
			# A fort first, for a second place to hide the flag; not on the player's doorstep, though.
			var kind := MapBase.Kind.FORT
			if i > 0 or (_solo and ours) or (size == Size.SMALL and _rng.randf() < 0.4):
				var roll := _rng.randf()
				kind = MapBase.Kind.FORT if roll < 0.32 else (MapBase.Kind.BARRACKS if roll < 0.58 else (MapBase.Kind.DEPOT if roll < 0.74 else MapBase.Kind.VILLAGE))
			var b := MapBase.draw(_rng, kind, size, turrets, true, true, not _solo)
			b.half = half
			b.team = 1 if _solo else 0
			var parent := _find_room(b, mainland)
			if parent == null:
				continue
			_add_base(b)
			_link(parent, b)
			# Now and then a second road, to the next nearest base: a way round.
			var other := _nearest_base(b, mainland, parent)
			if other != null and _rng.randf() < 0.4 and _apart(b, other) <= LINK_MAX:
				_link(other, b)
			mainland.append(b)
		for i in _draw(ISLETS[size]):
			var roll := _rng.randf()
			var kind := MapBase.Kind.VILLAGE if roll < 0.45 else (MapBase.Kind.DEPOT if roll < 0.75 else MapBase.Kind.BARRACKS)
			var b := MapBase.draw(_rng, kind, Size.SMALL, turrets, false, true, not _solo)
			b.half = half
			b.team = 1 if _solo else 0
			b.island = true
			for attempt in 80:
				b.at = Vector2i(_rng.randi_range(OFF_EDGE, COLS - OFF_EDGE), _rng.randi_range(OFF_EDGE, ROWS - OFF_EDGE))
				if _fits(b, 9) and _off_land(b) >= 10.0:
					_add_base(b)
					break
	return true


## A place on the mainland for `b` among the bases there (`among`): sets its `at` and returns the base it is to be
## joined to, or null if there is none.
func _find_room(b: MapBase, among: Array[MapBase]) -> MapBase:
	var limit: float = OFF_SPINE[shape][size]
	var in_line := 0.35 if shape == Shape.ATOLL else 0.75
	for attempt in 120:
		var parent: MapBase
		if _rng.randf() < in_line:
			parent = among[_rng.randi() % among.size()]
			var side := _rng.randi() % 4
			var d := SIDES[side]
			var gap := _rng.randi_range(5, 9 + 4 * size)
			# Gate opposite gate, so the road between them is one straight line; or a little to one side.
			var from := parent.exit(side) + d * gap
			b.at = Vector2i.ZERO
			b.at = from - b.exit((side + 2) % 4)
			if _rng.randf() < 0.25:
				b.at += Vector2i(d.y, d.x) * _rng.randi_range(-8, 8)
		else:
			var st: Array = _spine[_rng.randi() % _spine.size()]
			var t := _rng.randf()
			var p: Vector2 = st[0]
			var q: Vector2 = st[1]
			b.at = Vector2i(floori(p.x + (q.x - p.x) * t + _rng.randf_range(-limit, limit)), floori(p.y + (q.y - p.y) * t + _rng.randf_range(-limit, limit))) - b.size / 2
		if not _fits(b, 4) or _off_spine(b.centre()) > limit:
			continue
		if parent == null:
			parent = _nearest_base(b, among)
		if _apart(parent, b) > LINK_MAX:
			continue
		return parent
	return null


func _nearest_base(b: MapBase, among: Array[MapBase], but: MapBase = null) -> MapBase:
	var best: MapBase = null
	var best_d := INF
	for o in among:
		var d := _apart(b, o)
		if o != but and d < best_d:
			best_d = d
			best = o
	return best


static func _apart(a: MapBase, b: MapBase) -> float:
	return _length(a.centre().x - b.centre().x, a.centre().y - b.centre().y)


## Whether `b` can stand where it is: off the map's edge, on its own half and clear of the middle, on the lobe of an
## isthmus and not its neck, and at least `gap` tiles from every other base.
func _fits(b: MapBase, gap: int) -> bool:
	var z := b.zone()
	if z.position.x < OFF_EDGE or z.position.y < OFF_EDGE or z.end.x > COLS - OFF_EDGE or z.end.y > ROWS - OFF_EDGE:
		return false
	for corner in [z.position, Vector2i(z.end.x, z.position.y), Vector2i(z.position.x, z.end.y), z.end]:
		if _past_middle(corner, b.half) < OFF_MIDDLE:
			return false
	if shape == Shape.ISTHMUS and not b.island and _past_middle(b.centre(), b.half) < 13.0 and b.kind != MapBase.Kind.HOME:
		return false
	for o in _bases:
		if z.grow(gap - 2).intersects(o.zone()):
			return false
	return true


## How far a corner between tiles lies from the middle line, on `half`'s side of it.
func _past_middle(corner: Vector2i, half: int) -> float:
	var s := (corner.x - COLS * 0.5) * _dir.x + (corner.y - ROWS * 0.5) * _dir.y
	return -s if half == 0 else s


## How far a cell is from the spine.
func _off_spine(c: Vector2i) -> float:
	var best := INF
	for st in _spine:
		best = minf(best, _to_stretch(c, st))
	return best


## How much water there is at least between an island base and the mainland, before the noise has its say.
func _off_land(b: MapBase) -> float:
	var best := INF
	var r := _length(b.size.x, b.size.y) * 0.5
	for st in _stretches:
		best = minf(best, _to_stretch(b.centre(), st) - float(st[2]) - r)
		if not _solo:
			best = minf(best, _to_stretch(_mirror(b.centre()), st) - float(st[2]) - r)
	return best


static func _to_stretch(c: Vector2i, st: Array) -> float:
	var p: Vector2 = st[0]
	var q: Vector2 = st[1]
	var abx := q.x - p.x
	var aby := q.y - p.y
	var rx := c.x + 0.5 - p.x
	var ry := c.y + 0.5 - p.y
	var len2 := abx * abx + aby * aby
	if len2 > 0.0:
		var t := clampf((rx * abx + ry * aby) / len2, 0.0, 1.0)
		rx -= abx * t
		ry -= aby * t
	return _length(rx, ry)


## Takes a base in, and has the land reach some way past it on all sides.
func _add_base(b: MapBase) -> void:
	_bases.append(b)
	# (Off to one side a little, so the shore isn't a ring round the walls.)
	var c := Vector2(b.centre()) + Vector2(_rng.randf_range(-2.5, 3.5), _rng.randf_range(-2.5, 3.5))
	_raise(c, c, _length(b.size.x, b.size.y) * 0.5 + _rng.randf_range(3.5, 8.0))


## Joins two bases by a road, later (`_link_bases`), and by land now.
func _link(a: MapBase, b: MapBase) -> void:
	_links.append([a, b])
	_raise(Vector2(a.centre()), Vector2(b.centre()), _rng.randf_range(5.0, 8.0))


## Adds a stretch to what the land is built round, and its mirror on a two-player map.
func _raise(a: Vector2, b: Vector2, width: float) -> void:
	_stretches.append([a, b, width])
	if not _solo:
		_stretches.append([Vector2(COLS - a.x, ROWS - a.y), Vector2(COLS - b.x, ROWS - b.y), width])


## Marks a base's zone as taken.
func _claim(b: MapBase) -> void:
	var z := b.zone()
	for y in range(z.position.y, z.end.y):
		for x in range(z.position.x, z.end.x):
			for c in _both(Vector2i(x, y)):
				_reserve(c)
				_zoned[c.y * COLS + c.x] = 1


## Puts every base's streets and buildings on the map. The walls wait until the roads have opened the gates
## (`_wall_in`). False if one doesn't stand on dry land after all.
func _build_bases() -> bool:
	for b in _bases:
		var z := b.zone()
		for y in range(z.position.y, z.end.y):
			for x in range(z.position.x, z.end.x):
				for c in _both(Vector2i(x, y)):
					if not _is_land(c.x, c.y):
						return false
		for y in b.size.y:
			for x in b.size.x:
				var c := b.at + Vector2i(x, y)
				var id := b.cell(Vector2i(x, y))
				if id == MapBase.STREET:
					_pave(c)
				elif id == MapBase.PLANT:
					_set_piece(c, (PALM_IDS + BUSH_IDS)[_rng.randi() % (PALM_IDS.size() + BUSH_IDS.size())], b.team)
				elif id == MapBase.BED:
					_set_piece(c, BED_IDS[_rng.randi() % BED_IDS.size()], b.team)
				elif id > 0:
					_set_piece(c, id, b.team)
	return true


## The walls round a base: a turret on every corner, either side of every gate, and along the wall at least every few
## tiles (WALL_RUN), as the original's have. A side with no gate may be left open (`MapBase.open_side`).
func _wall_in(b: MapBase) -> void:
	var r := b.rect()
	var run := _draw(WALL_RUN[defences])
	for side in 4:
		if side == b.open_side and not b.gates.has(side):
			continue
		var d := SIDES[side]
		var along := Vector2i(1, 0) if d.x == 0 else Vector2i(0, 1)
		var from := Vector2i(r.end.x - 1 if d.x > 0 else r.position.x, r.end.y - 1 if d.y > 0 else r.position.y)
		var gate_at: Array[int] = []
		if b.gates.has(side):
			var g: Vector2i = b.at + b.gates[side] + d - from
			gate_at.append(g.x + g.y)
		_lay_wall(from, along, r.size.x if d.x == 0 else r.size.y, gate_at, run, b.team)


## A wall of `length` cells from `from` along x or y, ends included, with gates at the places in `gate_at`: a turret
## at both ends and either side of each gate, and more between them so that no stretch of wall is longer than `run`.
func _lay_wall(from: Vector2i, along: Vector2i, length: int, gate_at: Array[int], run: int, team: int) -> void:
	var turret := PackedByteArray()
	turret.resize(length)
	turret[0] = 1
	turret[length - 1] = 1
	for g in gate_at:
		turret[g - 1] = 1
		turret[g + 1] = 1
	var last := 0
	for i in range(1, length):
		if not turret[i]:
			continue
		var gap := i - last - 1
		if gap > run:
			@warning_ignore("integer_division")
			var parts := (gap + run + 1) / (run + 1)  # stretches of wall, a turret between each two
			for k in range(1, parts):
				@warning_ignore("integer_division")
				turret[last + (gap + 1) * k / parts] = 1
		last = i
	for i in length:
		var c := from + along * i
		if i in gate_at:
			_set_piece(c, GATE_IN_X_WALL if along.x == 1 else GATE_IN_Y_WALL, team)
		elif turret[i]:
			_set_piece(c, TURRET, team)
		else:
			_set_piece(c, WALL_ALONG_X if along.x == 1 else WALL_ALONG_Y, team)


# ── bridges ───────────────────────────────────────────────────────────────────


## Two bridges over the strait (one on a one-player map), one the mirror of the other, a few tiles either side of the centre (on an atoll, one
## on each arm), each with a short approach road at both ends. Returns false if no line across the strait is short
## enough to bridge.
func _lay_bridges() -> bool:
	var axis := Vector2i(1, 0) if absf(_dir.x) >= absf(_dir.y) else Vector2i(0, 1)
	var perp := Vector2(-_dir.y, _dir.x)
	var mid := Vector2(COLS, ROWS) * 0.5
	for attempt in 12:
		# Where along the strait: either side of the centre of an island, close in on a neck, on an arm of an atoll.
		var off := _rng.randf_range(4.0, 10.0)
		if shape == Shape.ISTHMUS:
			off = _rng.randf_range(1.0, 3.5)
		elif shape == Shape.ATOLL:
			off = _ford_at + _rng.randf_range(-3.0, 3.0)
		var p := mid + perp * off * (1.0 if attempt % 2 == 0 else -1.0)
		var at := Vector2i(floori(p.x), floori(p.y))
		if _is_land(at.x, at.y):
			continue
		# Walk each way along the axis to the first land tile with land behind it.
		var ends: Array[Vector2i] = []
		for sign in [-1, 1]:
			var c := at
			for i in BRIDGE_MAX:
				c += axis * sign
				if _is_land(c.x, c.y):
					if _is_land(c.x + axis.x * sign, c.y + axis.y * sign):
						ends.append(c)
					break
		if ends.size() < 2:
			continue
		var span := Vector2i(ends[1] - ends[0]).length() - 1
		if span < 2 or span > BRIDGE_MAX or ends[0] == _mirror(ends[1]):
			continue
		var low := BRIDGE_WEST if axis.x == 1 else BRIDGE_NORTH
		var high := BRIDGE_EAST if axis.x == 1 else BRIDGE_SOUTH
		var spans := [[ends[0], ends[1]]]
		if not _solo:
			spans.append([_mirror(ends[1]), _mirror(ends[0])])
		for pair in spans:
			_put(pair[0], low)
			_put(pair[1], high)
			var c: Vector2i = pair[0] + axis
			while c != pair[1]:
				_deck[c.y * COLS + c.x] = 1
				_reserve(c)
				c += axis
			for end in 2:
				var out: Vector2i = axis * (1 if end == 1 else -1)
				c = pair[end] + out
				for k in 4:
					if not _is_land(c.x, c.y) or _reserved[c.y * COLS + c.x]:
						break
					_put(c, ROAD_NS if axis.x == 0 else ROAD_EW)
					c += out
		_bridgeheads.assign([ends[0], ends[1] if _solo else _mirror(ends[1])])
		return true
	return false


# ── roads ─────────────────────────────────────────────────────────────────────


## Where roads may run and what each cell costs them. Costs are halves and quarters, which add up without rounding, so
## the way found is the same on every machine: roads are cheap (use those there are), the ground beside one dear (join
## it or keep away, never run alongside), and so is the beach (the road keeps a tile back from the water where it can).
func _survey() -> void:
	_roads = AStarGrid2D.new()
	_roads.region = Rect2i(0, 0, COLS, ROWS)
	_roads.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_roads.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_roads.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_roads.update()
	_cost.resize(COLS * ROWS)
	_cost.fill(INF)
	_joined.resize(COLS * ROWS)
	var dry := PackedByteArray()  # 1: dry land, 2: a bridge or its deck
	dry.resize(COLS * ROWS)
	for i in COLS * ROWS:
		if _deck[i]:
			dry[i] = 2
		elif _tile_level[i] == Level.DEEP or _tile_level[i] == Level.SHALLOW:
			continue
		elif MapRules.is_bridge(_tiles[i]):
			dry[i] = 2
		elif _is_land(i % COLS, i / COLS):
			dry[i] = 1
	for row in range(1, ROWS - 1):
		for col in range(1, COLS - 1):
			var i := row * COLS + col
			if dry[i] == 0 or _zoned[i]:
				continue
			if dry[i] == 2 or MapRules.is_road(_tiles[i]):
				_cost[i] = 0.25
			elif not (dry[i - 1] and dry[i + 1] and dry[i - COLS] and dry[i + COLS]):
				_cost[i] = 3.0
			else:
				_cost[i] = 1.0
	for i in COLS * ROWS:
		_set_cost(Vector2i(i % COLS, i / COLS), _cost[i])


func _set_cost(c: Vector2i, cost: float) -> void:
	_cost[c.y * COLS + c.x] = cost
	_roads.set_point_solid(c, cost == INF)
	if cost != INF:
		_roads.set_point_weight_scale(c, cost)


## The road from main base to main base, so a jeep can always drive across however thick the trees grow: from the gate
## of each to where the land crosses the middle (a ford, a bridge, or just the halfway line). On a two-player map only
## our half is laid, with its mirror: where the way over is to one side of the centre (a bridge, an arm of an atoll),
## its mirror is a second way over, and a second leg runs to that one too. False when there is no way across at all.
func _lay_highway() -> bool:
	var home := _bases[0]
	if _solo:
		var there: MapBase = null
		for b in _bases:
			if b.half == 1:
				there = b
				break
		return _join(home, there)
	for side in _sides_towards(Vector2(home.centre()), _toward):
		var start := home.exit(side)
		var end := _mirror(start)
		_set_cost(start, 1.0)
		if _cross_at_centre(home, side):
			return true
		_set_cost(end, 1.0)
		var way := _roads.get_id_path(start, end)
		var over := -1  # the first cell of the way on the other side
		for k in way.size():
			if _side(way[k]) >= 0:
				over = k
				break
		if over < 1:
			_set_cost(start, INF)
			_set_cost(end, INF)
			continue
		# The other side's road ends at the mirror of ours; ours has to end beside it, so a second leg runs, on our side
		# only and along the first where it can, to the mirror of the cell the first leg stepped over to.
		var far_end := _mirror(way[over])
		for i in COLS * ROWS:
			var c := Vector2i(i % COLS, i / COLS)
			if _side(c) > 0 or (_side(c) == 0 and c != far_end):
				_set_cost(c, INF)
		_open_gate(home, side)
		_pave_way(_straighten(way.slice(0, over)))
		var leg := _roads.get_id_path(far_end, start)
		if leg.is_empty():
			return false
		_pave_way(_straighten(_until_road(leg)))
		return true
	return false


## The highway where the way across lies in the very middle: straight to the four cells round the centre, which are
## their own mirror image, so there is one road over and not two side by side. False when they aren't open ground, or
## the way there is much longer than the way across elsewhere.
func _cross_at_centre(home: MapBase, side: int) -> bool:
	@warning_ignore("integer_division")
	var mid := Vector2i(COLS / 2, ROWS / 2)
	var four: Array[Vector2i] = [mid, mid - Vector2i(1, 0), mid - Vector2i(0, 1), mid - Vector2i(1, 1)]
	var near := mid
	for c in four:
		if _cost[c.y * COLS + c.x] > 3.0:
			return false
		if _side(c) < 0 and (_side(near) >= 0 or _far(c, home.exit(side)) < _far(near, home.exit(side))):
			near = c
	var way := _roads.get_id_path(home.exit(side), near)
	if _side(near) >= 0 or way.is_empty() or way.size() > 1.6 * _far(near, home.exit(side)) + 8.0:
		return false
	for c in way:
		if _side(c) >= 0:
			return false
	_open_gate(home, side)
	for i in COLS * ROWS:
		var c := Vector2i(i % COLS, i / COLS)
		if _side(c) >= 0:
			_set_cost(c, INF)
	_pave_way(_straighten(way))
	_pave_way(four)
	return true


static func _far(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## A road for every link between bases. False when a base with a flag house gets none.
func _link_bases() -> bool:
	var joined := {_bases[0]: true}
	for b in _bases:
		if b.half == 1 and b.kind == MapBase.Kind.HOME:
			joined[b] = true
	for link in _links:
		if _join(link[1], link[0]):
			joined[link[1]] = true
	for b in _bases:
		if b.flags > 0 and not joined.has(b):
			return false
	return true


## Lays a road from `a` to `b`, or to the first road on the way there, between the gates that face each other best.
func _join(a: MapBase, b: MapBase) -> bool:
	for from in _sides_towards(Vector2(a.centre()), Vector2(b.centre())):
		for to in _sides_towards(Vector2(b.centre()), Vector2(a.centre())):
			var start := a.exit(from)
			var end := b.exit(to)
			var had := [_cost[start.y * COLS + start.x], _cost[end.y * COLS + end.x]]
			for c in [start, end]:
				if _cost[c.y * COLS + c.x] == INF:
					_set_cost(c, 1.0)
			var way := _roads.get_id_path(start, end)
			# (A road three times as long as the way is far would be a detour, not a road between two bases.)
			if way.is_empty() or (not _solo and way.size() > 3.0 * _apart(a, b) + 10.0):
				_set_cost(start, had[0])
				_set_cost(end, had[1])
				continue
			way = _until_road(way)
			_open_gate(a, from)
			if way.back() == end:
				_open_gate(b, to)
			elif not b.gates.has(to):
				_set_cost(end, had[1])
			_pave_way(_straighten(way))
			return true
	return false


## The four sides of a base (indices into SIDES), the one that faces `to` best first.
func _sides_towards(from: Vector2, to: Vector2) -> Array[int]:
	var x := to.x - from.x
	var y := to.y - from.y
	var across := 1 if x > 0.0 else 3
	var down := 0 if y > 0.0 else 2
	if absf(x) > absf(y):
		return [across, down, (down + 2) % 4, (across + 2) % 4]
	return [down, across, (across + 2) % 4, (down + 2) % 4]


## Opens a gate on that side of a base: the road runs from the street inside through the wall to the cell outside.
func _open_gate(b: MapBase, side: int) -> void:
	if b.gates.has(side):
		return
	b.gates[side] = b.gate_cell(side)
	_pave(b.exit(side) - SIDES[side])
	_pave(b.exit(side))


## The start of a way up to the first road it meets that leads somewhere.
func _until_road(way: Array[Vector2i]) -> Array[Vector2i]:
	for k in range(1, way.size()):
		if _joined[way[k].y * COLS + way[k].x]:
			return way.slice(0, k + 1)
	return way


## The same way with as few corners as open ground allows: from each point it goes straight, or with one corner, to the
## furthest point of the way it can. (The shortest way over a grid is any staircase; the original's roads are
## long straight lines.)
func _straighten(way: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = [way[0]]
	var i := 0
	while i < way.size() - 1:
		var next := i + 1
		var piece: Array[Vector2i] = [way[next]]
		for j in range(way.size() - 1, i + 1, -1):
			var found := _one_corner(way[i], way[j])
			if not found.is_empty():
				piece = found
				next = j
				break
		out.append_array(piece)
		i = next
	return out


## The cells from `a` (left out) to `b` along x and then y, or y and then x, over open ground; empty if neither will do.
func _one_corner(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var d := b - a
	var dx := Vector2i(signi(d.x), 0)
	var dy := Vector2i(0, signi(d.y))
	for x_first in ([true, false] if absi(d.x) >= absi(d.y) else [false, true]):
		var out: Array[Vector2i] = []
		var c := a
		var ok := true
		for leg in ([[dx, absi(d.x)], [dy, absi(d.y)]] if x_first else [[dy, absi(d.y)], [dx, absi(d.x)]]):
			for k in leg[1]:
				c += leg[0]
				out.append(c)
				if c != b and _cost[c.y * COLS + c.x] > 1.0:
					ok = false
					break
			if not ok:
				break
		if ok:
			return out
		if d.x == 0 or d.y == 0:
			break
	return []


func _pave_way(way: Array[Vector2i]) -> void:
	for c in way:
		_pave(c)


## Road at `c` (which way it runs is for `_fix_road_tiles`), and its mirror.
func _pave(c: Vector2i) -> void:
	for m in _both(c):
		if not _is_land(m.x, m.y) or MapRules.is_road(_tile_at(m)) or MapRules.is_object(_tile_at(m)):
			continue
		_put(m, ROAD_NS)
	if _roads == null:
		return
	_joined[c.y * COLS + c.x] = 1
	if _cost[c.y * COLS + c.x] == INF:
		return
	_set_cost(c, 0.25)
	for d in SIDES:
		var n := c + d
		if _cost[n.y * COLS + n.x] == 1.0:
			_set_cost(n, 2.5)


## Which half of the map a cell is in: negative for team 0's, positive for team 1's, 0 on the line between them. In
## whole numbers (the cell's centre in half tiles against the line from bunker to bunker), so every machine agrees
## about the cells on the line itself.
func _side(c: Vector2i) -> int:
	var d := _bunkers[1] - _bunkers[0]
	return (2 * c.x + 1 - COLS) * d.x + (2 * c.y + 1 - ROWS) * d.y


## Sets each road tile to the shape that joins its road neighbours (a gate counts as road).
func _fix_road_tiles() -> void:
	for row in ROWS:
		for col in COLS:
			var level := _tile_level[row * COLS + col]
			if level == Level.DEEP or level == Level.SHALLOW:
				continue  # open water: no road there
			var c := Vector2i(col, row)
			if not MapRules.is_road(_tile_at(c)) or MapRules.is_bridge(_tile_at(c)):
				continue
			var mask := 0
			var bits := [[Vector2i(0, -1), 1], [Vector2i(0, 1), 2], [Vector2i(-1, 0), 4], [Vector2i(1, 0), 8]]
			for bit in bits:
				var t := _tile_at(c + bit[0])
				if t >= 0 and (MapRules.is_road(t) or MapRules.is_gate(t)):
					mask |= bit[1]
			_tiles[row * COLS + col] = ROAD_BY_MASK[mask]


# ── in the field ──────────────────────────────────────────────────────────────


## The straight stretches of road outside the bases, as [cell, the way the road runs], in a random order; on a
## two-player map those on our half.
func _open_road() -> Array:
	var out: Array = []
	for row in range(2, ROWS - 2):
		for col in range(2, COLS - 2):
			var c := Vector2i(col, row)
			var id := _tiles[row * COLS + col]
			if _zoned[row * COLS + col] or not (id == ROAD_NS or id == ROAD_EW) or (not _solo and _side(c) >= 0) or _in_lane(c):
				continue
			out.append([c, Vector2i(0, 1) if id == ROAD_NS else Vector2i(1, 0)])
	for i in range(out.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Array = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## Long walls across the land, each with a gate where a road goes through: from the road out to both sides as far as
## there is open ground, or most of the way.
func _lay_long_walls() -> void:
	var want := _draw(LONG_WALLS[size]) * (2 if _solo else 1)
	var walls := 0
	var laid: Array[Vector2i] = []  # their gates
	for spot in _open_road():
		if walls >= want:
			return
		var c: Vector2i = spot[0]
		var along: Vector2i = Vector2i(spot[1].y, spot[1].x)
		# (The road runs straight for a bit on both sides of the gate, and no two walls stand close together.)
		var ok := _far_from(c, laid, 10.0) and (not _solo or _far_from(c, [_bunkers[0]], 16.0))
		for k in [-2, -1, 1, 2]:
			ok = ok and _tile_at(c + spot[1] * k) == _tile_at(c)
		if not ok:
			continue
		var most := _rng.randi_range(8, 24)
		var gates: Array[int] = []
		var reach := [0, 0]
		for e in 2:
			var step: Vector2i = along * (-1 if e == 0 else 1)
			var n := 0
			while n < most:
				var p := c + step * (n + 1)
				if MapRules.is_road(_tile_at(p)) and n >= 2 and not MapRules.is_road(_tile_at(p + step)) and _free(p + step) and _free(p + step * 2) \
						and _tile_at(p) == _tile_at(c) and not _zoned[p.y * COLS + p.x] and _tile_at(p + spot[1]) == _tile_at(c) and _tile_at(p - spot[1]) == _tile_at(c):
					gates.append(-(n + 1) if e == 0 else n + 1)  # another road the same way: a gate there too
					n += 3
				elif _free(p) and not MapRules.is_object(_tile_at(p + spot[1])) and not MapRules.is_object(_tile_at(p - spot[1])):
					n += 1
				else:
					break
			reach[e] = n
		if reach[0] < 3 or reach[1] < 3 or reach[0] + reach[1] < 9:
			continue
		var gate_at: Array[int] = [reach[0]]
		for g in gates:
			gate_at.append(reach[0] + g)
		_lay_wall(c - along * reach[0], along, reach[0] + reach[1] + 1, gate_at, _draw(WALL_RUN[defences]) + 1, _team_at(c))
		laid.append(c)
		for g in gates:
			laid.append(c + along * g)
		walls += 1


## Guard towers either side of each ford, or at the bridgeheads, each pair mirrored, so the crossing has a defence.
func _place_chokepoint_defence() -> void:
	if not _has_channel:
		return
	if _strait:
		for head in _bridgeheads:
			var placed := 0
			for attempt in 60:
				if placed >= 2:
					break
				var c := head + Vector2i(_rng.randi_range(-3, 3), _rng.randi_range(-3, 3))
				if c != head and _place(c, GUARD_TOWER if placed == 0 else TURRET):
					placed += 1
		return
	var perp := Vector2(-_dir.y, _dir.x)
	var mid := Vector2(COLS, ROWS) * 0.5
	var placed := 0
	for attempt in 200:
		if placed >= (3 if _solo else 2):
			break
		var along := (-1.0 if _rng.randf() < 0.5 else 1.0) * _rng.randf_range(2.5, 4.5)
		var across := _ford_at + _rng.randf_range(-3.0, 3.0)  # its mirror guards an atoll's other ford
		var p := mid + _dir * along + perp * across
		if _place(Vector2i(roundi(p.x), roundi(p.y)), GUARD_TOWER):
			placed += 1


## Posts beside the open road: a short row of buildings of one kind facing it, often with a turret at the end or a fuel
## depot across the road, so the long way round doesn't end with an empty tank.
func _place_posts() -> void:
	var want := _draw(POSTS[size]) * (2 if _solo else 1)
	var placed: Array[Vector2i] = []
	for spot in _open_road():
		if placed.size() >= want:
			return
		var c: Vector2i = spot[0]
		var along: Vector2i = spot[1]
		if not _far_from(c, placed, 9.0) or (_solo and not _far_from(c, [_bunkers[0]], 13.0)):
			continue
		var out := Vector2i(along.y, along.x) * (1 if _rng.randf() < 0.5 else -1)
		var row: Array = MapBase.ROWS[_rng.randi() % MapBase.ROWS.size()]
		var n := _rng.randi_range(2, 4)
		var ok := true
		for i in n + 1:
			ok = ok and _free(c + out + along * i) and MapRules.is_road(_tile_at(c + along * i))
		if not ok:
			continue
		for i in n:
			_place(c + out + along * i, row[SIDES.find(-out)])
		placed.append(c)
		var guarded: bool = _rng.randf() < 0.6 * DEFENCES_FACTOR[defences]
		var fuel := _rng.randf() < 0.35
		if guarded:
			_place(c + out + along * n, TURRET)
		if fuel:
			_place(c - out + along, MapBase.FUEL[SIDES.find(out)])


## Turrets out in the field, a few tiles apart: at the corners and forks of the open roads first, then wherever.
func _place_field_turrets() -> void:
	var want := _defended(_draw(FIELD_TURRETS[size])) * (2 if _solo else 1)
	var placed: Array[Vector2i] = []
	var corners: Array[Vector2i] = []
	for row in range(2, ROWS - 2):
		for col in range(2, COLS - 2):
			var id := _tiles[row * COLS + col]
			if MapRules.is_road(id) and not MapRules.is_bridge(id) and id != ROAD_NS and id != ROAD_EW and not _zoned[row * COLS + col]:
				corners.append(Vector2i(col, row))
	for attempt in 300 + want * 20:
		if placed.size() >= want:
			break
		var c := Vector2i(_rng.randi_range(4, COLS - 5), _rng.randi_range(4, ROWS - 5))
		if attempt < 60 and not corners.is_empty():
			c = corners[_rng.randi() % corners.size()] + Vector2i(1 if _rng.randf() < 0.5 else -1, 1 if _rng.randf() < 0.5 else -1)
		var big := _rng.randf() < 0.3
		if _solo and not _far_from(c, [_bunkers[0]], 16.0):
			continue
		if not _solo and _side(c) > 0:
			c = _mirror(c)
		if _far_from(c, placed, 7.0) and _place(c, BIG_TURRET if big else TURRET):
			placed.append(c)


static func _far_from(c: Vector2i, others: Array[Vector2i], tiles: float) -> bool:
	for o in others:
		if _length(c.x - o.x, c.y - o.y) < tiles:
			return false
	return true


# ── putting things down ───────────────────────────────────────────────────────


## The cell, and on a two-player map its mirror.
func _both(c: Vector2i) -> Array[Vector2i]:
	if _solo:
		return [c]
	return [c, _mirror(c)]


## Whose a piece out in the field at `c` is: on a one-player map all are the enemy's; on a two-player map everything
## is laid on team 0's half and mirrored.
func _team_at(_c: Vector2i) -> int:
	return 1 if _solo else 0


## Dry land with nothing on it, spoken for by nothing, off the fords' lanes, on our half of a two-player map.
func _free(c: Vector2i) -> bool:
	if not _solo and _side(c) >= 0:
		return false
	for m in _both(c):
		if not _is_land(m.x, m.y) or _reserved[m.y * COLS + m.x] or _in_lane(m) or TileDb.get_tile(_tile_at(m)).get("item") != null:
			return false
	return true


## Puts one of team 0's pieces in the field, on the nearer side's half and for whoever owns that; false if there is no
## room. (Asked for on the other half of a two-player map, it goes to the mirror.)
func _place(c: Vector2i, id: int) -> bool:
	if not _solo and _side(c) > 0:
		c = _mirror(c)
		id = TURNED.get(id, id)
	if not _free(c):
		return false
	_set_piece(c, id, _team_at(c))
	return true


## Puts a piece, named by team 0's tile as it stands at `c`, down for `team`; on a two-player map also the other team's,
## turned round, at the mirror. Trees and the like belong to nobody and stay as they are.
func _set_piece(c: Vector2i, id: int, team: int) -> void:
	_put(c, _for_team(id, team))
	if not _solo:
		_put(_mirror(c), _for_team(TURNED.get(id, id), 1 - team))


static func _for_team(id: int, team: int) -> int:
	if id == MapBase.BUNKER:
		return id + BUNKER_STEP * team
	return id + TEAM_STEP * team if id >= 160 else id


func _tile_at(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= ROWS:
		return -1
	return _tiles[c.y * COLS + c.x]


func _put(c: Vector2i, id: int) -> void:
	if c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= ROWS:
		return
	_tiles[c.y * COLS + c.x] = id
	_reserve(c)


func _reserve(c: Vector2i) -> void:
	if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
		_reserved[c.y * COLS + c.x] = 1


## Palms along the shore, bushes and rocks inland, the odd rock in the shallows; on a two-player map mirrored like the
## land. Cover comes in patches: a noise field sets how thick the trees, bushes and rocks are, so there are groves with
## open ground between them, not a sprinkle (more open ground on a bigger map: the hand-made big maps are a fifth to a
## third trees). The ford lanes stay clear.
func _scatter_props() -> void:
	var forest := FastNoiseLite.new()
	forest.seed = _rng.randi()
	forest.frequency = 1.0 / 7.0
	var thinning := 0.1 * size  # a bigger map has more open ground between its groves
	for row in ROWS:
		for col in COLS:
			var i := row * COLS + col
			var cells := _both(Vector2i(col, row))
			var m: Vector2i = cells.back()
			if m.y * COLS + m.x < i:
				continue  # placed from its mirror
			if _reserved[i] or _reserved[m.y * COLS + m.x] or _in_lane(Vector2i(col, row)):
				continue
			var id := -1
			var roll := _rng.randf()
			if _is_land(col, row):
				var density := clampf((forest.get_noise_2d(col, row) + 0.55 - thinning) * 0.9, 0.0, 0.9)
				var shore := not (_is_land(col - 1, row) and _is_land(col + 1, row) and _is_land(col, row - 1) and _is_land(col, row + 1))
				if shore and roll < 0.12:
					id = PALM_IDS[_rng.randi() % PALM_IDS.size()]
				elif roll < density * 0.5:
					id = PALM_IDS[_rng.randi() % PALM_IDS.size()]
				elif roll < density * 0.8:
					id = BUSH_IDS[_rng.randi() % BUSH_IDS.size()]
				elif roll < density * 0.9:
					id = ROCK_IDS[_rng.randi() % ROCK_IDS.size()]
			elif _tiles[i] in SHALLOW_IDS and roll < 0.01:
				id = SEA_ROCK_IDS[_rng.randi() % SEA_ROCK_IDS.size()]
			if id >= 0 and _is_land(m.x, m.y) == _is_land(col, row) and _tiles[m.y * COLS + m.x] in [_tiles[i]] + SAND_IDS + DARK_SAND_IDS + OLIVE_IDS + SHALLOW_IDS:
				for c in cells:
					_tiles[c.y * COLS + c.x] = id


# ── checks ────────────────────────────────────────────────────────────────────


## Whether a jeep can drive from the player's bunker to a cell beside every flag house (the flag can hide in any of
## them and moves between them); `reach` as `_reachable_from` the bunker gives it.
func _flags_reachable(reach: PackedInt32Array) -> bool:
	for i in COLS * ROWS:
		if TileDb.get_tile(_tiles[i]).get("item") != "flagBuilding":
			continue
		if reach[i - 1] < 0 and reach[i + 1] < 0 and reach[i - COLS] < 0 and reach[i + COLS] < 0:
			return false
	return true


## Walking distance from `start` to each tile (−1 where a jeep can't get: water off the bridges, props, buildings),
## over dry land, roads, gates and bridges, and to the other bunker's or main flag house's own tile.
func _reachable_from(start: Vector2i) -> PackedInt32Array:
	var goal := _bunkers[1]
	var dist := PackedInt32Array()
	dist.resize(COLS * ROWS)
	dist.fill(-1)
	var queue: Array[Vector2i] = [start]
	dist[start.y * COLS + start.x] = 0
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d in SIDES:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= COLS or n.y >= ROWS or dist[n.y * COLS + n.x] >= 0:
				continue
			var i := n.y * COLS + n.x
			if n == goal or _deck[i] or MapRules.is_bridge(_tiles[i]) or (_is_land(n.x, n.y) and TileDb.get_tile(_tiles[i]).get("item") in [null, "road", "gate"]):
				dist[i] = dist[c.y * COLS + c.x] + 1
				if n != goal:
					queue.append(n)
	return dist
