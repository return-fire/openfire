## Random two-player maps: land shaped by noise round a spine that joins the two bases, so both sides can always drive
## to each other. The map is point-symmetric (team 1's half is team 0's turned 180° about the centre), so neither side
## is favoured.
##
## Every map has a shape and a size, drawn from its seed (`_plan`): an island (land round the straight line between
## the bases), an isthmus (a lobe round each base joined by a narrow neck), a bend (the land swings out to one side
## and back to the other, an S), or an atoll (two arms round a lagoon, so there are two ways across); small, medium
## or large (bunkers 22 to 88 tiles apart). Bigger maps get more flag houses, depots, turrets and outposts.
##
## The coast follows a fine height field: every tile is 4×4 blocks of land, shallow or deep water, and each tile is
## the coast tile from the catalogue whose water samples match its blocks best, so the renderer's shoreline traces
## the noise. The same seed always gives the same map, so everything random here comes from `_rng`, in a fixed
## order. (Online play sends the map's tiles, not its seed: two kinds of processor need not agree to the last tile.)
##
## One-player maps (`generate(seed, 1)`) are the same island made the two-player way, then handed over to the enemy
## the way the shipped one-player maps are built (`_make_solo`): the player keeps a bunker and a small home camp
## with its depots; the other bunker becomes one more enemy flag house, and everything else on the island, the
## player's half included, is the enemy's. Only maps where a jeep can drive from the bunker to every enemy flag
## house are kept, since the flag may hide in any of them.
class_name MapGenerator
extends RefCounted

const COLS := RfmMap.COLS
const ROWS := RfmMap.ROWS
const SUB := 4  # blocks per tile side, as in the tile catalogue's water samples
const N := COLS * SUB
## The shortest land walk between the bunkers, in tiles, for a map to be kept: at least WALK_MIN (the hand-made maps'
## median is about 25), and no more than the spine's length times WALK_STRETCH plus WALK_SLACK (round a town, through
## a ford), or it isn't worth driving.
const WALK_MIN := 20
const WALK_STRETCH := 1.5
const WALK_SLACK := 16.0

## What the land is built round (`_lay_spine`).
enum Shape { ISLAND, ISTHMUS, BEND, ATOLL }
enum Size { SMALL, MEDIUM, LARGE }
const SHAPE_NAMES: Array[String] = ["island", "isthmus", "bend", "atoll"]
const SIZE_NAMES: Array[String] = ["small", "medium", "large"]
## How heavily a map is defended (the "defences" option): its turrets out in the field, along the streets and round
## the outposts are this many times the usual. Gates and wall ends keep their turrets whatever it says (`MapRules`).
enum Defences { LIGHT, NORMAL, HEAVY }
const DEFENCES_NAMES: Array[String] = ["light", "normal", "heavy"]
const DEFENCES_FACTOR := [0.5, 1.0, 1.8]
## Each side's vehicles (the "fleet" option), as jeeps, tanks, helicopters and ASVs: the standard one is what most of
## the original's maps give, and its largest for all but the helicopters.
enum Fleet { SMALL, STANDARD, LARGE }
const FLEET_NAMES: Array[String] = ["small", "standard", "large"]
const FLEETS := [[4, 2, 2, 2], [8, 3, 3, 3], [12, 5, 5, 5]]
## Half the distance between the bunkers, in tiles, per size (the hand-made maps of levels 2 to 4 run from under 20
## apart to nearly 100).
const BASE_REACH := [[11.0, 20.0], [20.0, 31.0], [31.0, 44.0]]
## How far the noise alone can raise land, per size: stray islands round a small map, whole land masses round a
## large one.
const ISLANDS := [[0.05, 0.35], [0.1, 0.42], [0.15, 0.5]]
## Land tiles of an average small map; pieces that scale with the land (`_scaled`) are counted against it.
const LAND_UNIT := 1700.0
## Flag houses beyond a base's own, per size (lowest, highest); a town has one of its own, a fortress three.
const EXTRA_FLAGS := [[0, 1], [1, 2], [1, 3]]
## Depots out in the field, per size (lowest, highest), each beside an outpost.
const FIELD_DEPOTS := [[0, 1], [1, 2], [2, 4]]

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

# Base pieces: team 0's tile and team 1's.
const BUNKER := [57, 77]
const FLAG_HOUSE := [180, 220]
const AMMO := [194, 234]
## Fuel depots by the side their pad is on (`MapWorld.depot_entry`): team 1's is the one facing the other way, since
## its half is team 0's turned round. (The ammo store only comes facing south.)
const FUEL_BY_ENTRY := {
	Vector2i(0, 1): [169, 230], Vector2i(0, -1): [190, 209], Vector2i(1, 0): [189, 210], Vector2i(-1, 0): [170, 229],
}
const TURRET := [174, 214]
const BIG_TURRET := [195, 235]
const TENT := [173, 213]
const OUTPOST := [177, 217]
## Walls by the way they run: BNO_WALL_H lies along x (east–west), BNO_WALL_V along z (the catalogue's
## "straightEW"/"straightNS" names describe the other axis).
const WALL_ALONG_X := [192, 232]
const WALL_ALONG_Y := [172, 212]
## Gates in a wall along x (BNO_GATE_H, across a north–south road) / along y (BNO_GATE_V).
const GATE_IN_X_WALL := [191, 231]
const GATE_IN_Y_WALL := [171, 211]

## Fortress layouts round the bunker at (0, 0), facing +y (towards the other side once rotated; `_turn` rotates them
## in 90° steps, and wall tiles swap their axis on a quarter turn). "wall_ew" runs across the front, "wall_ns" from
## front to back. The gate sits where the main street leaves (its turrets go either side of it, `MapRules`), and a
## turret ends every stretch of wall. Nothing but the gate stands on x = 0, where the streets run.
##
## The front wall: one wall across the front, the rest of the yard open.
const FRONT_WALL := [
	["flag", -5, -4], ["flag", 5, -3], ["flag", -2, 5],
	["ammo", 3, 2], ["fuel", -3, 1],
	["turret", -6, 7], ["turret", 6, 7], ["turret", -6, -6], ["turret", 6, -6], ["big", 0, -7],
	["tent", 2, -3], ["tent", 3, -3], ["outpost", -2, -3],
	["wall_ew", -5, 7], ["wall_ew", -4, 7], ["wall_ew", -3, 7], ["wall_ew", -2, 7], ["gate", 0, 7],
	["wall_ew", 2, 7], ["wall_ew", 3, 7], ["wall_ew", 4, 7], ["wall_ew", 5, 7],
]
## The bastion: the front wall with a wing down each side as far as the bunker, open at the back.
const BASTION := [
	["flag", -4, -4], ["flag", 4, -3], ["flag", -3, 4],
	["ammo", 3, 3], ["fuel", -3, 1],
	["turret", -6, 7], ["turret", 6, 7], ["turret", -6, 0], ["turret", 6, 0], ["turret", -6, -6], ["turret", 6, -6],
	["big", 0, -7],
	["tent", 2, -3], ["tent", 3, -3], ["outpost", -2, -3],
	["wall_ew", -5, 7], ["wall_ew", -4, 7], ["wall_ew", -3, 7], ["wall_ew", -2, 7], ["gate", 0, 7],
	["wall_ew", 2, 7], ["wall_ew", 3, 7], ["wall_ew", 4, 7], ["wall_ew", 5, 7],
	["wall_ns", -6, 1], ["wall_ns", -6, 2], ["wall_ns", -6, 3], ["wall_ns", -6, 4], ["wall_ns", -6, 5], ["wall_ns", -6, 6],
	["wall_ns", 6, 1], ["wall_ns", 6, 2], ["wall_ns", 6, 3], ["wall_ns", 6, 4], ["wall_ns", 6, 5], ["wall_ns", 6, 6],
]
## The citadel: walled all round, the gate the only way in that isn't shot open.
const CITADEL := [
	["flag", -4, -4], ["flag", 4, -3], ["flag", -3, 4],
	["ammo", 3, 3], ["fuel", -3, 1],
	["turret", -6, 7], ["turret", 6, 7], ["turret", -6, -7], ["turret", 6, -7], ["big", 3, -5],
	["tent", 2, -3], ["tent", -2, -5], ["outpost", -2, -3],
	["wall_ew", -5, 7], ["wall_ew", -4, 7], ["wall_ew", -3, 7], ["wall_ew", -2, 7], ["gate", 0, 7],
	["wall_ew", 2, 7], ["wall_ew", 3, 7], ["wall_ew", 4, 7], ["wall_ew", 5, 7],
	["wall_ew", -5, -7], ["wall_ew", -4, -7], ["wall_ew", -3, -7], ["wall_ew", -2, -7], ["wall_ew", -1, -7], ["wall_ew", 0, -7],
	["wall_ew", 1, -7], ["wall_ew", 2, -7], ["wall_ew", 3, -7], ["wall_ew", 4, -7], ["wall_ew", 5, -7],
	["wall_ns", -6, -6], ["wall_ns", -6, -5], ["wall_ns", -6, -4], ["wall_ns", -6, -3], ["wall_ns", -6, -2], ["wall_ns", -6, -1],
	["wall_ns", -6, 0], ["wall_ns", -6, 1], ["wall_ns", -6, 2], ["wall_ns", -6, 3], ["wall_ns", -6, 4], ["wall_ns", -6, 5], ["wall_ns", -6, 6],
	["wall_ns", 6, -6], ["wall_ns", 6, -5], ["wall_ns", 6, -4], ["wall_ns", 6, -3], ["wall_ns", 6, -2], ["wall_ns", 6, -1],
	["wall_ns", 6, 0], ["wall_ns", 6, 1], ["wall_ns", 6, 2], ["wall_ns", 6, 3], ["wall_ns", 6, 4], ["wall_ns", 6, 5], ["wall_ns", 6, 6],
]
const LAYOUTS := [FRONT_WALL, BASTION, CITADEL]
const LAYOUT_NAMES: Array[String] = ["front wall", "bastion", "citadel"]

# Field pieces: a guard tower and a general building, for team 0 and team 1.
const GUARD_TOWER := [175, 215]
const FIELD_BUILDING := [182, 222]

## A base is either a fortress (one of LAYOUTS: a walled yard with one gate) or a town (`town`: no walls round the
## bunker). Either way it sits on a street network (`_lay_streets`) lined with buildings and turrets (`_line_streets`),
## which is how the hand-made bases are built: blocks of mixed buildings along the streets, turrets at the corners
## and the street ends, forest up to the edge of town.
const TOWN_BUILDINGS := [[182, 222], [173, 213], [186, 226], [175, 215], [167, 227]]  # general, tent, barracks, guard tower, hospital
## How far from the bunker the town proper reaches; beyond it the streets run on into the field with the odd outpost.
const TOWN_REACH := 14.0

var _rng := RandomNumberGenerator.new()
## What `_plan` drew for this map, and the map itself (`make`).
var shape := Shape.ISLAND
var size := Size.SMALL
var town := false  # a town round the bunker; otherwise a fortress, laid out as LAYOUTS[layout]
var layout := 0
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
var _quarter := 0  # the quarter turn that points team 0's base along the land (`_facing`)
var _streets: Array[Vector2i] = []  # team 0's street cells (team 1's are their mirrors)
var _street_ends: Array = []  # [cell, direction] where a team 0 street stops short of the water or its length
var _main_street: Array[Vector2i] = []  # team 0's main street, from the bunker out
var _levels := PackedByteArray()  # N×N blocks
## Per tile, what `_shape_land` found: the one level all its blocks have (Level), or MIXED when they differ (or may), so
## `_cut_channel` and `_pick_ground_tiles` only look at the blocks of tiles that need it.
var _tile_level := PackedByteArray()
const MIXED := 255
var _tiles := PackedByteArray()
var _reserved := PackedByteArray()  # tiles kept clear of props (bases, roads, depot pads)
var _bases: Array[Vector2i] = []
var _land := 0  # tiles of dry land (`_pick_ground_tiles`)
## The spine (`_lay_spine`): how long the way along it is from base to base, and the point team 0's base faces.
var _spine_len := 0.0
var _toward := Vector2.ZERO
# The channel that splits the land between the bases (`_cut_channel`), along the line through the centre across
# `_dir` (base 0 → base 1): whether there is one at all, and where on that line the land crosses it: `_ford_at`
# tiles from the centre, on both sides (0: one crossing, in the middle; an atoll has one on each arm).
var _has_channel := false
var _strait := false  # a wider channel with no ford, crossed by bridges (`_lay_bridges`) instead
var _dir := Vector2.RIGHT
var _ford_at := 0.0
var _deck := PackedByteArray()  # water tiles under a bridge deck
var _bridgeheads: Array[Vector2i] = []  # team 0's ends of the bridges
var _depots_left := 0  # field depots still to place (`_place_field_buildings`)
var _solo := false  # a one-player map (`_make_solo`)


## A random map for `players` (1 or 2); null if no attempt made a playable one. `options` as for `make`.
static func generate(seed_value: int, players: int = 2, options: Dictionary = {}) -> RfmMap:
	var g := make(seed_value, players, options)
	return g.map if g != null else null


## The generator that made the map for a seed: its `map`, and what it drew for it (`shape`, `size`, `town`, `layout`).
## Null if no attempt made a playable map.
##
## `options` are the player's picks, each left out for the usual: "size" (a Size) and "shape" (a Shape) take the
## seed's draw out of its hands, "defences" (a Defences) thins the turrets out or thickens them, "fleet" (a Fleet)
## and "helicopters" (false: none) set the vehicles each side gets. A seed with no options gives the map it always
## gave: the draws are all still made, and overridden afterwards.
static func make(seed_value: int, players: int = 2, options: Dictionary = {}) -> MapGenerator:
	for attempt in (12 if players == 2 else 24):
		var g := MapGenerator.new()
		g._solo = players == 1
		g.want_size = clampi(int(options.get("size", -1)), -1, Size.LARGE)
		g.want_shape = clampi(int(options.get("shape", -1)), -1, Shape.ATOLL)
		g.defences = clampi(int(options.get("defences", Defences.NORMAL)), Defences.LIGHT, Defences.HEAVY)
		g.fleet = clampi(int(options.get("fleet", Fleet.STANDARD)), Fleet.SMALL, Fleet.LARGE)
		g.helicopters = bool(options.get("helicopters", true))
		g.map = g._build(seed_value * 31 + attempt)
		if g.map != null:
			g.map.map_name = "Random %d" % seed_value
			g.attempts = attempt + 1
			return g
	return null


## "large atoll, citadel": what a map is, for the map list, the tools and the tests.
func describe() -> String:
	return "%s %s, %s" % [SIZE_NAMES[size], SHAPE_NAMES[shape], "town" if town else LAYOUT_NAMES[layout]]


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
	_reserved.fill(0)
	_deck.resize(COLS * ROWS)
	_deck.fill(0)
	town = _rng.randf() < 0.5
	_plan()
	_place_bases()
	_shape_land()
	_quarter = _facing(_bases[0])
	_pick_ground_tiles()
	if _strait and not _lay_bridges():
		rejected = "no bridge"
		return null
	_lay_streets()
	_build_bases()
	if town and not _place_town():
		rejected = "no room in town"
		return null
	_place_more_flags()
	if not _lay_highway():
		rejected = "no way across"
		return null
	_line_streets()
	if town and _rng.randf() < 0.5:
		_place_town_walls()
	for bunker in _bases:
		_reserve_yard(bunker)
	_place_field_turrets()
	_place_chokepoint_defence()
	_place_field_buildings()
	_close_walls()
	_scatter_props()
	# Reject maps whose bases don't join by land, or join by a walk too short to play or too long to be worth driving.
	var walk := _walk_length()
	if walk < WALK_MIN or walk > _spine_len * WALK_STRETCH + WALK_SLACK:
		rejected = "no way across" if walk < 0 else ("walk of %d too %s" % [walk, "short" if walk < WALK_MIN else "long"])
		return null
	if _solo and not _make_solo():
		rejected = "a flag house out of reach"
		return null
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


## The map's size and shape, and its fortress's layout, drawn from the seed; a size or shape the player asked for
## (`want_size`, `want_shape`) takes the draw's place, after it is made, so the rest of the map's draws stay as they
## were. A small map is an island or an atoll: its bases are too close together for a neck or a bend to show, so
## asking for one of those makes the map at least medium.
func _plan() -> void:
	var roll := _rng.randf()
	size = Size.SMALL if roll < 0.3 else (Size.MEDIUM if roll < 0.7 else Size.LARGE)
	if want_size >= 0:
		size = want_size as Size
	roll = _rng.randf()
	if size == Size.SMALL:
		shape = Shape.ISLAND if roll < 0.65 else Shape.ATOLL
	elif roll < 0.25:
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
	layout = _rng.randi() % LAYOUTS.size()
	_depots_left = _rng.randi_range(FIELD_DEPOTS[size][0], FIELD_DEPOTS[size][1])


## A count that grows with the map's land: `n` on an average small map (LAND_UNIT tiles), never fewer.
func _scaled(n: int) -> int:
	return maxi(n, roundi(n * _land / LAND_UNIT))


## A count of turrets as heavily as the map is to be defended (`defences`), at least `least`.
func _defended(n: int, least: int = 1) -> int:
	return maxi(roundi(n * DEFENCES_FACTOR[defences]), least)


## A chance of a turret, likewise.
func _defended_chance(p: float) -> float:
	return minf(p * DEFENCES_FACTOR[defences], 1.0)


# ── shape ─────────────────────────────────────────────────────────────────────


## The two bunkers, mirrored through the centre, along a random direction and as far apart as the map's size says
## (BASE_REACH; a walk between them that is neither too short nor too long is the gate in `_build`).
func _place_bases() -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(BASE_REACH[size][0], BASE_REACH[size][1])
	var c := Vector2(COLS, ROWS) * 0.5
	var p := c + Vector2(cos(a), sin(a)) * r
	var b0 := Vector2i(roundi(p.x), roundi(p.y))
	_bases = [b0, _mirror(b0)]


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


## Height over the block grid: the spine's stretches, each a ridge that falls away to nothing at its width, widened
## and cut by noise, plus noise islands; solid ground round each bunker; the sea round the edge. Each point is worked
## out once and copied to its mirror, so the two halves are the same to the last block.
func _shape_land() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / (_rng.randf_range(22.0, 34.0) * SUB)
	noise.fractal_octaves = 4
	var a := Vector2(_bases[0]) + Vector2(0.5, 0.5)
	var b := Vector2(_bases[1]) + Vector2(0.5, 0.5)
	var apart := _length(b.x - a.x, b.y - a.y)
	_dir = Vector2((b.x - a.x) / apart, (b.y - a.y) / apart)
	var stretches := _lay_spine(a, b)
	var islands := _rng.randf_range(ISLANDS[size][0], ISLANDS[size][1])  # how far the noise alone can raise land
	# The spine on the tile lattice: the highest ridge at each point, only looked for where a ridge can reach.
	var hs := COLS + 1
	var ridge := PackedFloat32Array()
	ridge.resize(hs * hs)
	ridge.fill(-2.0)
	for st in stretches:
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
	@warning_ignore("integer_division")
	for i in (hn * hn + 1) / 2:
		@warning_ignore("integer_division")
		var y := i / hn
		var x := i % hn
		var px := x * 0.5
		var py := y * 0.5
		var n := (noise.get_noise_2d(px * SUB, py * SUB) + noise.get_noise_2d((COLS - px) * SUB, (ROWS - py) * SUB)) * 0.5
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
		# Bases: solid ground round each bunker.
		v = maxf(v, 1.0 - minf(_length(px - a.x, py - a.y), _length(px - b.x, py - b.y)) / 12.0)
		# Open sea at the edge.
		var edge := minf(minf(px, py), minf(COLS - px, ROWS - py))
		v = minf(v, (edge - 6.0) / 8.0)
		h[i] = v
		h[last - i] = v
	# Blocks: bilinear from the 3 × 3 height samples over their tile, so a tile whose samples are all clearly on one
	# side of both thresholds has that level in every block (the margin of 0.0001 is far wider than any rounding);
	# only the others are worked out block by block. The same levels as working out every block. A tile's mirror gets
	# the same levels, turned round.
	_levels.resize(N * N)
	_levels.fill(Level.DEEP)
	_tile_level.resize(COLS * ROWS)
	@warning_ignore("integer_division")
	for ti in COLS * ROWS / 2:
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
				_levels[N * N - 1 - (y * N + x)] = l
	# An isthmus is a chokepoint already, so it is cut less often.
	_has_channel = _rng.randf() < (0.5 if shape == Shape.ISTHMUS else 0.7)
	_strait = _has_channel and _rng.randf() < 0.4
	if _has_channel:
		_cut_channel()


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
	_land = 0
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
				_land += 1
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


# ── bases and roads ───────────────────────────────────────────────────────────


## Turn (dx, dy) by `quarter` × 90°.
static func _turn(d: Vector2i, quarter: int) -> Vector2i:
	match quarter % 4:
		1:
			return Vector2i(-d.y, d.x)
		2:
			return Vector2i(-d.x, -d.y)
		3:
			return Vector2i(d.y, -d.x)
	return d


## Which quarter turn points a base's +y along the land towards the other side (`_toward`: the map centre, or a point
## a little way along a bent spine).
func _facing(base: Vector2i) -> int:
	var to := _toward - Vector2(base)
	if absf(to.x) > absf(to.y):
		return 3 if to.x > 0 else 1  # +y turned to +x / −x
	return 0 if to.y > 0 else 2


func _build_bases() -> void:
	# The fuel depot's pad faces the main street (in every layout the depot stands to its left, at −x).
	var fuel: Array = FUEL_BY_ENTRY[_turn(Vector2i(1, 0), _quarter)]
	for team in 2:
		var bunker := _bases[team]
		var quarter := _quarter if team == 0 else (_quarter + 2) % 4
		_put(bunker, BUNKER[team])
		if town:
			continue
		for piece in LAYOUTS[layout]:
			var at := bunker + _turn(Vector2i(piece[1], piece[2]), quarter)
			var kind: String = piece[0]
			var id: int
			match kind:
				"flag": id = FLAG_HOUSE[team]
				"ammo": id = AMMO[team]
				"fuel": id = fuel[team]
				"turret": id = TURRET[team]
				"big": id = BIG_TURRET[team]
				"tent": id = TENT[team]
				"outpost": id = OUTPOST[team]
				"wall_ew": id = (WALL_ALONG_X if quarter % 2 == 0 else WALL_ALONG_Y)[team]
				"wall_ns": id = (WALL_ALONG_Y if quarter % 2 == 0 else WALL_ALONG_X)[team]
				"gate": id = (GATE_IN_X_WALL if quarter % 2 == 0 else GATE_IN_Y_WALL)[team]
			if kind == "gate":
				_place_gate(at, id)
			elif _place(at, id):
				_reserve(at + _pad_side(id))


## The cell a depot's pad opens onto, from the depot's own (`MapWorld.depot_entry`, in cells: rows run south); ZERO
## for anything else.
static func _pad_side(id: int) -> Vector2i:
	var t := TileDb.get_tile(id)
	match t.get("item"):
		"ammoDepot":
			return Vector2i(0, 1)
		"fuelDepot":
			for e: Vector2i in FUEL_BY_ENTRY:
				if id in FUEL_BY_ENTRY[e]:
					return e if id == FUEL_BY_ENTRY[e][0] else -e
	return Vector2i.ZERO


## Keeps the yard round a bunker clear of trees.
func _reserve_yard(bunker: Vector2i) -> void:
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			_reserve(bunker + Vector2i(dx, dy))


## A town: the flag house, fuel and ammo beside the street near the bunker (the buildings and turrets come with
## `_line_streets`). Returns false if one of the three can't be placed.
func _place_town() -> bool:
	for kind in ["flag", "fuel", "ammo"]:
		if not _place_at_bunker(kind, 2.0, 6.0, true, 300) and not _place_at_bunker(kind, 2.0, 7.0, false, 300):
			return false
	return true


## More flag houses on a bigger map (EXTRA_FLAGS), so the flag has places to hide and be moved to: beside a street
## where they fit, out past the yard of a fortress, each with a turret by it.
func _place_more_flags() -> void:
	var want := _rng.randi_range(EXTRA_FLAGS[size][0], EXTRA_FLAGS[size][1])
	var near := 5.0 if town else 11.0
	for i in want:
		if not _place_at_bunker("flag", near, near + 8.0, true, 200):
			_place_at_bunker("flag", near, near + 10.0, false, 200)


## Tries `attempts` cells at a distance from team 0's bunker between `r_min` and `r_max`, optionally only beside a road,
## and places the first "flag" house (one of the extra ones with a turret beside it), "fuel" or "ammo" depot that
## fits, with the other side's at its mirror.
func _place_at_bunker(kind: String, r_min: float, r_max: float, beside_road: bool, attempts: int) -> bool:
	var b := _bases[0]
	var reach := int(r_max)
	for attempt in attempts:
		var c := b + Vector2i(_rng.randi_range(-reach, reach), _rng.randi_range(-reach, reach))
		var d := Vector2(c - b).length()
		if d < r_min or d > r_max or (not town and _in_yard(c, b)):
			continue
		if beside_road and not _beside_road(c):
			continue
		if kind != "flag":
			if _place_depot(c, kind == "fuel"):
				return true
		elif _place_pair(c, FLAG_HOUSE):
			if r_min > 2.0:  # one of the extra ones: guarded
				for step in SIDES:
					if not _beside_road(c + step) and _place_pair(c + step, TURRET):
						break
			return true
	return false


const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## A fuel or ammo depot at `c` and the other side's at its mirror, each with its pad on open ground kept clear for
## good: a fuel depot's towards a road where there is one (the other side's faces the other way, as its half is turned
## round); the ammo store's is always to the south. False, and nothing placed, when no pad is free.
func _place_depot(c: Vector2i, fuel: bool) -> bool:
	var m := _mirror(c)
	var mine := Vector2(c).distance_to(Vector2(_bases[0])) < Vector2(c).distance_to(Vector2(_bases[1]))
	var sides: Array[Vector2i] = [Vector2i(0, 1)]
	if fuel:
		sides = []
		for e in SIDES:
			if MapRules.is_road(_tile_at(c + e)):
				sides.append(e)
		for e in SIDES:
			if not e in sides:
				sides.append(e)
	for e in sides:
		var em := -e if fuel else e
		if not _pad_free(c + e) or not _pad_free(m + em) or c + e == m:
			continue
		# The pair is listed by team 0's pad side; `_place_pair` gives the nearer team its own tile.
		var ids: Array = AMMO if not fuel else FUEL_BY_ENTRY[e if mine else -e]
		if _place_pair(c, ids):
			_reserve(c + e)
			_reserve(m + em)
			return true
	return false


## Open ground a depot's pad can lie on: dry land with nothing standing on it (a road will do).
func _pad_free(c: Vector2i) -> bool:
	var id := _tile_at(c)
	return id >= 0 and _is_land(c.x, c.y) and not MapRules.is_object(id) and not _in_lane(c)


func _beside_road(c: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := _tile_at(c + d)
		if n >= 0 and MapRules.is_road(n):
			return true
	return false


# ── bridges ───────────────────────────────────────────────────────────────────


## Two bridges over the strait, one the mirror of the other, a few tiles either side of the centre (on an atoll, one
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
		for pair in [[ends[0], ends[1]], [_mirror(ends[1]), _mirror(ends[0])]]:
			_put(pair[0], low)
			_put(pair[1], high)
			var c: Vector2i = pair[0] + axis
			while c != pair[1]:
				_deck[c.y * COLS + c.x] = 1
				_reserve(c)
				c += axis
		for e in [ends[0], ends[1], _mirror(ends[1]), _mirror(ends[0])]:
			var out: Vector2i = axis * (-1 if (e == ends[0] or e == _mirror(ends[1])) else 1)
			var c: Vector2i = e + out
			var n := 0
			while n < 4 and _is_land(c.x, c.y) and not _reserved[c.y * COLS + c.x]:
				_put(c, ROAD_NS if axis.x == 0 else ROAD_EW)
				c += out
				n += 1
		_bridgeheads = [ends[0], _mirror(ends[1])]
		return true
	return false


# ── streets ───────────────────────────────────────────────────────────────────


## Team 0's streets, mirrored for team 1: the main street from the bunker towards the other side (through the gate
## of a fortress), as far as the land goes and short of the other base's yard; sometimes a back street the other
## way; one to three cross streets; and sometimes a side street from the end of one of them, which closes a block.
## Then every road tile is set to the straight, corner, T or crossroads that fits its neighbours.
func _lay_streets() -> void:
	_lay_street(Vector2i(0, 1), Vector2i(0, 1), 30)
	_main_street = _streets.duplicate()
	if _rng.randf() < 0.5:
		_lay_street(Vector2i(0, -1), Vector2i(0, -1), _rng.randi_range(3, 5 if not town else 7))
	var crossings := _rng.randi_range(1, 3) if town else _rng.randi_range(0, 2)
	var alongs: Array[int] = []
	for i in crossings:
		var along := _rng.randi_range(2, 11) if town else _rng.randi_range(9, 15)
		var clash := false
		for a in alongs:
			clash = clash or absi(a - along) < 3
		if clash:
			continue
		alongs.append(along)
		var ends: Array = []
		for side in [-1, 1]:
			var n := _lay_street(Vector2i(side, along), Vector2i(side, 0), _rng.randi_range(3, 9))
			if n > 0:
				ends.append(Vector2i(side * n, along))
		# A side street from one end of the cross street, parallel to the main one.
		if not ends.is_empty() and _rng.randf() < 0.4:
			var from: Vector2i = ends[_rng.randi() % ends.size()]
			var dy := -1 if _rng.randf() < 0.5 else 1
			_lay_street(from + Vector2i(0, dy), Vector2i(0, dy), _rng.randi_range(3, 8))
	_fix_road_tiles()


## The road from base to base: from the end of each main street, by the shortest way over open ground, to where the
## land crosses the middle (a ford, a bridge, or just the halfway line), so a jeep can always drive across however
## thick the trees grow. Team 0's half is laid with its mirror. Where the way over is to one side of the centre (a
## bridge, an arm of an atoll), its mirror is a second way over, and a second leg runs to that one too. Returns
## false when there is no way across at all.
func _lay_highway() -> bool:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, COLS, ROWS)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.update()
	grid.fill_solid_region(grid.region, true)
	# Open ground, roads, gates and bridges. Costs are halves and quarters, which add up without rounding, so the
	# way found is the same on every machine: roads are cheap (use the streets there are), the beach costs double
	# (the road keeps a tile back from the water where it can) and the yards four times.
	var dry := PackedByteArray()  # 1: dry land, 2: a bridge or its deck
	dry.resize(COLS * ROWS)
	var open: Array[Vector2i] = []  # every cell the road may cross
	for row in ROWS:
		for col in COLS:
			var i := row * COLS + col
			if _deck[i]:
				dry[i] = 2
			elif _tile_level[i] == Level.DEEP or _tile_level[i] == Level.SHALLOW:
				continue
			elif MapRules.is_bridge(_tiles[i]):
				dry[i] = 2
			elif _is_land(col, row):
				dry[i] = 1
	for row in ROWS:
		for col in COLS:
			var i := row * COLS + col
			if dry[i] == 0:
				continue
			var c := Vector2i(col, row)
			var item = TileDb.get_tile(_tiles[i]).get("item")
			if dry[i] == 2 or item == "road" or item == "gate":
				grid.set_point_weight_scale(c, 0.5)
			elif item != null:
				continue
			elif _in_yard(c, _bases[0]) or _in_yard(c, _bases[1]):
				grid.set_point_weight_scale(c, 4.0)
			elif col == 0 or row == 0 or col == COLS - 1 or row == ROWS - 1 \
					or not (dry[i - 1] and dry[i + 1] and dry[i - COLS] and dry[i + COLS]):
				grid.set_point_weight_scale(c, 2.0)
			grid.set_point_solid(c, false)
			open.append(c)
	# From the last cell of the main street on our side of the middle (the bunker itself without a street).
	var start := _bases[0]
	for c in _main_street:
		if _side(c) >= 0:
			break
		start = c
	grid.set_point_solid(start, false)
	grid.set_point_solid(_mirror(start), false)
	var way := grid.get_id_path(start, _mirror(start))
	var over := -1  # the first cell of the way on the other side
	for k in way.size():
		if _side(way[k]) >= 0:
			over = k
			break
	if over < 1:
		return false
	var road: Array[Vector2i] = []
	for k in over:
		road.append(way[k])
		grid.set_point_weight_scale(way[k], 0.25)
	# The other side's road ends at the mirror of ours; ours has to end beside it, so a second leg runs, on our side
	# only and along the first where it can, to the mirror of the cell the first leg stepped over to.
	var far_end := _mirror(way[over])
	for c in open:
		if _side(c) > 0:
			grid.set_point_solid(c, true)
	grid.set_point_solid(_mirror(start), true)
	grid.set_point_solid(far_end, false)
	var leg := grid.get_id_path(far_end, start)
	if leg.is_empty():
		return false
	road.append_array(leg)
	for c in road:
		var m := _mirror(c)
		if TileDb.get_tile(_tile_at(c)).get("item") == null and TileDb.get_tile(_tile_at(m)).get("item") == null \
				and _is_land(c.x, c.y) and _is_land(m.x, m.y):
			_put(c, ROAD_NS)
			_put(m, ROAD_NS)
	_fix_road_tiles()
	return true


## Which half of the map a cell is in: negative for team 0's, positive for team 1's, 0 on the line between them. In
## whole numbers (the cell's centre in half tiles against the line from bunker to bunker), so every machine agrees
## about the cells on the line itself.
func _side(c: Vector2i) -> int:
	var d := _bases[1] - _bases[0]
	return (2 * c.x + 1 - COLS) * d.x + (2 * c.y + 1 - ROWS) * d.y


## Lays a street from `start` (base coordinates: the bunker at the origin, +y towards the centre) in `dir`, for up to
## `max_len` tiles, stopping at water, at the other base's yard, or where a street mustn't go. Each tile is laid
## with its mirror. Returns how many tiles were laid.
func _lay_street(start: Vector2i, dir: Vector2i, max_len: int) -> int:
	var b := _bases[0]
	var other := _bases[1]
	var n := 0
	var local := start
	while n < max_len:
		if not _street_ok(local):
			break
		var c := b + _turn(local, _quarter)
		var m := _mirror(c)
		if not _is_land(c.x, c.y) or not _is_land(m.x, m.y) or _in_yard(c, other) or c == m:
			break
		var id := ROAD_NS if _turn(dir, _quarter).x == 0 else ROAD_EW
		if not MapRules.is_road(_tile_at(c)):
			_put(c, id)
			_put(m, id)
		if not _streets.has(c):
			_streets.append(c)
		n += 1
		local += dir
	if n > 0:
		_street_ends.append([b + _turn(local - dir, _quarter), _turn(dir, _quarter)])
	return n


## Where a street may run, in base coordinates: a fortress's yard is only crossed by the main street (its pieces
## and wall must not be paved over), and off the main street no street strays far from the bunker.
func _street_ok(local: Vector2i) -> bool:
	if local.x == 0:
		return true
	if not town and absi(local.x) <= 7 and local.y >= -8 and local.y <= 8:
		return false
	return Vector2(local).length() <= 18.0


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


## Buildings and turrets along team 0's streets (mirrored for team 1): thick near the bunker, thinning out along the
## streets into the field, now and then two rows deep so the town has blocks. Turrets stand at the street ends.
func _line_streets() -> void:
	var b := _bases[0]
	var turret_share := _defended_chance(_rng.randf_range(0.15, 0.3))
	var near := _rng.randf_range(0.6, 0.85)
	var cells := _streets.duplicate()
	for i in cells.size():  # a random order, so what fills up first varies
		var j := _rng.randi_range(i, cells.size() - 1)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	for s in cells:
		var d := Vector2(s - b).length()
		var p := near if d <= 8.0 else (near * 0.6 if d <= TOWN_REACH else 0.1)
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c: Vector2i = s + step
			if Vector2(c - b).length() < 2.0 or MapRules.is_road(_tile_at(c)) or _rng.randf() > p:
				continue
			if _place_pair(c, _pick_town_piece(turret_share)) and d <= TOWN_REACH and _rng.randf() < 0.4:
				var back: Vector2i = c + step
				if not MapRules.is_road(_tile_at(back)):
					_place_pair(back, _pick_town_piece(turret_share * 0.5))
	for e in _street_ends:
		var c: Vector2i = e[0] + e[1]
		if _rng.randf() < _defended_chance(0.6):
			_place_pair(c, TURRET if _rng.randf() < 0.8 else BIG_TURRET)


func _pick_town_piece(turret_share: float) -> Array:
	var roll := _rng.randf()
	if roll < turret_share * 0.8:
		return TURRET
	if roll < turret_share:
		return BIG_TURRET
	return TOWN_BUILDINGS[_rng.randi() % TOWN_BUILDINGS.size()]


## One or two short wall runs in a town, mirrored; `_close_walls` ends them in turrets or takes them down.
func _place_town_walls() -> void:
	var b := _bases[0]
	for run in _rng.randi_range(1, 2):
		for attempt in 60:
			var c := b + Vector2i(_rng.randi_range(-11, 11), _rng.randi_range(-11, 11))
			var d := Vector2(c - b).length()
			if d < 4.0 or d > 11.0:
				continue
			var axis := Vector2i(1, 0) if _rng.randf() < 0.5 else Vector2i(0, 1)
			var ids: Array = WALL_ALONG_X if axis.x == 1 else WALL_ALONG_Y
			var length := _rng.randi_range(3, 6)
			var fits := true
			for i in range(-1, length + 1):  # room for the end turrets too
				var w := c + axis * i
				var m := _mirror(w)
				fits = fits and _is_land(w.x, w.y) and _is_land(m.x, m.y) and not _reserved[w.y * COLS + w.x] and not _reserved[m.y * COLS + m.x] and not _in_lane(w)
			if not fits:
				continue
			for i in length:
				_place_pair(c + axis * i, ids)
			break


## Turrets out in the field, mirrored: on land, away from both bunkers' yards, a few tiles apart; more of them the
## more land there is.
func _place_field_turrets() -> void:
	var want := _defended(_scaled(_rng.randi_range(6, 12)), 2)
	var placed: Array[Vector2i] = []
	for attempt in 400 + want * 20:
		if placed.size() >= want:
			break
		var c := Vector2i(_rng.randi_range(4, COLS - 5), _rng.randi_range(4, ROWS - 5))
		var m := _mirror(c)
		if c == m or not _is_land(c.x, c.y) or not _is_land(m.x, m.y) or _reserved[c.y * COLS + c.x] or _reserved[m.y * COLS + m.x] or _in_lane(c):
			continue
		var near_bunker := false
		for base in _bases:
			near_bunker = near_bunker or Vector2(c).distance_to(Vector2(base)) < 13.0
		var crowded := false
		for p in placed:
			crowded = crowded or Vector2(c).distance_to(Vector2(p)) < 6.0
		if near_bunker or crowded:
			continue
		# The side whose bunker is nearer owns it, so each team defends its own half.
		var team := 0 if Vector2(c).distance_to(Vector2(_bases[0])) < Vector2(c).distance_to(Vector2(_bases[1])) else 1
		var id: int = (BIG_TURRET if _rng.randf() < 0.3 else TURRET)[team]
		var mirrored: int = (BIG_TURRET if id in BIG_TURRET else TURRET)[1 - team]
		if not _allowed(c, id) or not _allowed(m, mirrored):
			continue
		_put(c, id)
		_put(m, mirrored)
		placed.append(c)
		placed.append(m)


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
				if c != head and _place_pair(c, GUARD_TOWER if placed == 0 else TURRET):
					placed += 1
		return
	var perp := Vector2(-_dir.y, _dir.x)
	var mid := Vector2(COLS, ROWS) * 0.5
	var placed := 0
	for attempt in 200:
		if placed >= 2:
			break
		var along := (-1.0 if _rng.randf() < 0.5 else 1.0) * _rng.randf_range(2.5, 4.5)
		var across := _ford_at + _rng.randf_range(-3.0, 3.0)  # its mirror guards an atoll's other ford
		var p := mid + _dir * along + perp * across
		if _place_pair(Vector2i(roundi(p.x), roundi(p.y)), GUARD_TOWER):
			placed += 1


## Outposts out in the field, each pair mirrored, more of them the more land there is: a building, often with a
## turret and a second building beside it; they give cover and something to take on the way. On a bigger map some
## have a depot too (FIELD_DEPOTS: mostly fuel), so the long way round doesn't end with an empty tank.
func _place_field_buildings() -> void:
	var placed: Array[Vector2i] = []
	var want := _scaled(_rng.randi_range(3, 5))
	var far := maxf(26.0, Vector2(_bases[0]).distance_to(Vector2(_bases[1])) * 0.5 + 14.0)
	for attempt in 300 + want * 30:
		if placed.size() >= want:
			break
		var c := Vector2i(_rng.randi_range(6, COLS - 7), _rng.randi_range(6, ROWS - 7))
		var from_centre := Vector2(c).distance_to(Vector2(COLS, ROWS) * 0.5)
		if from_centre < 8.0 or from_centre > far:
			continue
		var crowded := false
		for p in placed:
			crowded = crowded or Vector2(c).distance_to(Vector2(p)) < 8.0
		if crowded or not _place_pair(c, FIELD_BUILDING):
			continue
		placed.append(c)
		var steps := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
		if _rng.randf() < _defended_chance(0.6):
			_place_pair(c + steps[_rng.randi() % steps.size()], TURRET)
		if _rng.randf() < 0.5:
			_place_pair(c + steps[_rng.randi() % steps.size()], TOWN_BUILDINGS[_rng.randi() % TOWN_BUILDINGS.size()])
		if _depots_left > 0 and _place_depot(c + SIDES[_rng.randi() % SIDES.size()] * 2, _rng.randf() < 0.7):
			_depots_left -= 1


## Puts a piece of the team nearer `c` at `c` and its mirror, the other team's piece, at the mirror. Returns false
## (and places nothing) unless both cells are free land, off the fords' lanes, and the rules allow both.
func _place_pair(c: Vector2i, ids: Array) -> bool:
	var m := _mirror(c)
	if c == m or not _is_land(c.x, c.y) or not _is_land(m.x, m.y) or _reserved[c.y * COLS + c.x] or _reserved[m.y * COLS + m.x]:
		return false
	if _in_lane(c) or _in_lane(m):
		return false
	var team := 0 if Vector2(c).distance_to(Vector2(_bases[0])) < Vector2(c).distance_to(Vector2(_bases[1])) else 1
	var mine: int = ids[team]
	var theirs: int = ids[1 - team]
	if not _allowed(c, mine) or not _allowed(m, theirs):
		return false
	_put(c, mine)
	_put(m, theirs)
	return true


func _tile_at(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= ROWS:
		return -1
	return _tiles[c.y * COLS + c.x]


## `MapRules`: a wall ends in a turret at both ends. A wall that can't be closed is taken down (and its mirror too,
## so the sides stay the same).
func _close_walls() -> void:
	var tile_at := _tile_at
	for row in ROWS:
		for col in COLS:
			var c := Vector2i(col, row)
			var id := _tiles[row * COLS + col]
			if not MapRules.is_wall(id):
				continue
			for e in MapRules.wall_ends(tile_at, c, id):
				if MapRules.is_turret(_tile_at(e)):
					continue
				var t := MapRules.wall_turret(id)
				var m := _mirror(e)
				var mt := MapRules.wall_turret(_tiles[_mirror(c).y * COLS + _mirror(c).x]) if MapRules.is_wall(_tile_at(_mirror(c))) else -1
				if _allowed(e, t) and not MapRules.is_object(_tile_at(e)) and mt >= 0 and _allowed(m, mt) and not MapRules.is_object(_tile_at(m)):
					_put(e, t)
					_put(m, mt)
				else:
					_take_down_wall(c, id)
					_take_down_wall(_mirror(c), _tile_at(_mirror(c)))
					break


func _take_down_wall(c: Vector2i, id: int) -> void:
	if not MapRules.is_wall(id):
		return
	var cells: Array[Vector2i] = [c]
	for dir in [-1, 1]:
		var n: Vector2i = c + MapRules.wall_axis(id) * dir
		while MapRules.is_wall(_tile_at(n)) and MapRules.wall_axis(_tile_at(n)) == MapRules.wall_axis(id):
			cells.append(n)
			n += MapRules.wall_axis(id) * dir
	for w in cells:
		_tiles[w.y * COLS + w.x] = SAND_IDS[0]


func _allowed(c: Vector2i, id: int) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS and _is_land(c.x, c.y) \
		and MapRules.placement_problem(_tiles[c.y * COLS + c.x], id) == ""


## Put an object where the rules allow it (`MapRules`: not on roads, bridges or water).
func _place(c: Vector2i, id: int) -> bool:
	if not _allowed(c, id):
		return false
	_put(c, id)
	return true


## A gate goes on the road, with its owner's turret either side; without room for both turrets the gap stays open.
func _place_gate(c: Vector2i, id: int) -> void:
	var flanks := MapRules.gate_flanks(c, id)
	var turret := MapRules.gate_turret(id)
	var on_road := c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS and MapRules.is_road(_tiles[c.y * COLS + c.x])
	if not on_road or not _allowed(flanks[0], turret) or not _allowed(flanks[1], turret):
		return
	_put(c, id)
	for f in flanks:
		_put(f, turret)


func _put(c: Vector2i, id: int) -> void:
	if c.x < 0 or c.y < 0 or c.x >= COLS or c.y >= ROWS:
		return
	_tiles[c.y * COLS + c.x] = id
	_reserve(c)


## Whether `c` is in the yard round `bunker`: the 8-tile square `_build_bases` keeps clear of trees.
static func _in_yard(c: Vector2i, bunker: Vector2i) -> bool:
	var d := c - bunker
	return absi(d.x) <= 8 and absi(d.y) <= 8


func _reserve(c: Vector2i) -> void:
	if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
		_reserved[c.y * COLS + c.x] = 1


## Palms along the shore, bushes and rocks inland, the odd rock in the shallows; mirrored like the land.
## Cover comes in patches: a noise field sets how thick the trees, bushes and rocks are, so there are groves with open
## ground between them, not a sprinkle (more open ground on a bigger map: the hand-made big maps are a fifth to a
## third trees). The ford lanes stay clear.
func _scatter_props() -> void:
	var forest := FastNoiseLite.new()
	forest.seed = _rng.randi()
	forest.frequency = 1.0 / 7.0
	var thinning := 0.1 * size  # a bigger map has more open ground between its groves
	for row in ROWS:
		for col in COLS:
			var i := row * COLS + col
			var m := _mirror(Vector2i(col, row))
			if m.y * COLS + m.x < i:
				continue  # placed from its mirror
			if _reserved[i] or _reserved[m.y * COLS + m.x] or _in_lane(Vector2i(col, row)):
				continue
			var id := -1
			var roll := _rng.randf()
			if _is_land(col, row):
				var density := clampf((forest.get_noise_2d(col, row) + 0.65 - thinning) * 0.9, 0.0, 0.9)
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
				_tiles[i] = id
				_tiles[m.y * COLS + m.x] = id


# ── one player ────────────────────────────────────────────────────────────────


## How far round the player's bunker the home camp reaches: the yard (`_in_yard`) or this many tiles.
const HOME_REACH := 12.0
## Each team-0 piece the generator places and its team-1 counterpart.
## (A fuel depot stays facing the way it does: 169 → 209 and so on, not the turned-round pairs of FUEL_BY_ENTRY.)
const TEAM_PAIRS := [BUNKER, FLAG_HOUSE, AMMO, [169, 209], [190, 230], [189, 229], [170, 210], TURRET, BIG_TURRET, TENT,
	OUTPOST, WALL_ALONG_X, WALL_ALONG_Y, GATE_IN_X_WALL, GATE_IN_Y_WALL, GUARD_TOWER, FIELD_BUILDING, [186, 226], [167, 227]]
## What the player's flag houses become in the home camp: a general building, barracks, a tent.
const HOME_BUILDINGS := [182, 186, 173]


func _is_home(c: Vector2i) -> bool:
	return _in_yard(c, _bases[0]) or Vector2(c - _bases[0]).length() <= HOME_REACH


static func _enemy_id(id: int) -> int:
	for pair in TEAM_PAIRS:
		if pair[0] == id:
			return pair[1]
	return id


static func _is_fortification(id: int) -> bool:
	return MapRules.is_wall(id) or MapRules.is_gate(id) or MapRules.is_turret(id)


static func _owner(id: int) -> int:
	var o = TileDb.get_tile(id).get("owner")
	return -1 if o == null else int(o)


## Turns the finished two-player island into a one-player map, as the shipped ones are made: the player (team 0)
## keeps the bunker and a home camp round it (its depots, its walls and turrets, but no flag house); the other
## bunker becomes an enemy flag house; every other team-0 piece goes to the enemy, a wall or gate together with the
## turrets that close it, so `MapRules` still holds; and the enemy gets a few more turrets round its flag houses.
## Returns false unless a jeep can reach every enemy flag house from the bunker.
func _make_solo() -> bool:
	var b1 := _bases[1]
	_tiles[b1.y * COLS + b1.x] = FLAG_HOUSE[1]
	# Walls, gates and the turrets beside them change hands as one piece: each 4-connected group of team-0 walls,
	# gates and turrets is home if any of it is.
	var seen := PackedByteArray()
	seen.resize(COLS * ROWS)
	for row in ROWS:
		for col in COLS:
			var id := _tiles[row * COLS + col]
			if seen[row * COLS + col] or _owner(id) != 0 or not MapRules.is_object(id) or id == BUNKER[0]:
				continue
			var group: Array[Vector2i] = [Vector2i(col, row)]
			seen[row * COLS + col] = 1
			if _is_fortification(id):
				var head := 0
				while head < group.size():
					var g: Vector2i = group[head]
					head += 1
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var n: Vector2i = g + d
						var nid := _tile_at(n)
						if nid >= 0 and not seen[n.y * COLS + n.x] and _is_fortification(nid) and _owner(nid) == 0:
							seen[n.y * COLS + n.x] = 1
							group.append(n)
			var home := false
			for g in group:
				home = home or _is_home(g)
			for g in group:
				var gid := _tiles[g.y * COLS + g.x]
				if not home:
					_tiles[g.y * COLS + g.x] = _enemy_id(gid)
				elif gid == FLAG_HOUSE[0]:
					_tiles[g.y * COLS + g.x] = HOME_BUILDINGS[_rng.randi() % HOME_BUILDINGS.size()]
	_reinforce_enemy()
	return _flags_reachable()


## Two to four extra enemy turrets near its flag houses (the shipped one-player maps guard the flag far more than
## the player's side), on open land off the roads.
func _reinforce_enemy() -> void:
	var flags := _cells_with(FLAG_HOUSE[1])
	var want := _defended(_rng.randi_range(2, 4))
	var placed := 0
	for attempt in 200:
		if placed >= want or flags.is_empty():
			break
		var f: Vector2i = flags[_rng.randi() % flags.size()]
		var c := f + Vector2i(_rng.randi_range(-4, 4), _rng.randi_range(-4, 4))
		var at := _tile_at(c)
		if at < 0 or c == f or _is_home(c) or _in_lane(c) or MapRules.is_object(at) or MapRules.is_road(at) or _beside_road(c) \
				or _reserved[c.y * COLS + c.x]:
			continue
		if _place(c, (BIG_TURRET if _rng.randf() < 0.3 else TURRET)[1]):
			placed += 1


func _cells_with(id: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for row in ROWS:
		for col in COLS:
			if _tiles[row * COLS + col] == id:
				out.append(Vector2i(col, row))
	return out


## Whether a jeep can drive from the player's bunker to a cell beside every enemy flag house (the flag can hide in
## any of them and moves between them).
func _flags_reachable() -> bool:
	var reach := _reachable_from(_bases[0])
	for f in _cells_with(FLAG_HOUSE[1]):
		var ok := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = f + d
			ok = ok or (_tile_at(n) >= 0 and reach[n.y * COLS + n.x] >= 0)
		if not ok:
			return false
	return true


## The shortest walk, in tiles, a jeep can drive from one bunker to the other over dry land and round props; −1 if
## there is none.
func _walk_length() -> int:
	var goal := _bases[1]
	return _reachable_from(_bases[0], goal)[goal.y * COLS + goal.x]


## Walking distance from `start` to each tile (−1 where a jeep can't get: water off the bridges, props, buildings),
## over dry land, roads, gates and bridges; `goal` counts as open (it is a bunker), and the search stops there.
func _reachable_from(start: Vector2i, goal: Vector2i = Vector2i(-1, -1)) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(COLS * ROWS)
	dist.fill(-1)
	var queue: Array[Vector2i] = [start]
	dist[start.y * COLS + start.x] = 0
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if c == goal:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= COLS or n.y >= ROWS or dist[n.y * COLS + n.x] >= 0:
				continue
			var t := TileDb.get_tile(_tiles[n.y * COLS + n.x])
			if n == goal or _deck[n.y * COLS + n.x] or MapRules.is_bridge(_tiles[n.y * COLS + n.x]) or (_is_land(n.x, n.y) and t.get("item") in [null, "road", "gate"]):
				dist[n.y * COLS + n.x] = dist[c.y * COLS + c.x] + 1
				queue.append(n)
	return dist
