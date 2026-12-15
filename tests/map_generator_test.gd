## Random maps (`MapGenerator`): the same seed gives the same map; every shape, size and fortress layout turns up;
## both sides get the same base, turned round, piece for piece; a road joins the bunkers; every gate has a turret
## either side and every wall ends in turrets; each fortress's road runs unbroken from its bunker to its gate; every
## depot's pad is open ground; and nothing stands on a bridge or in the water that isn't made for it. The player's
## options (a size, a shape, the defences, the fleet, no helicopters) give a map of that kind, and none of them the
## map the seed always gave. One-player maps (`generate(seed, 1)`): the player has the only bunker and no flag house, the enemy has
## the flag houses and turrets, the same rules hold, and a jeep can drive from the bunker to every enemy flag house.
##   Godot --headless --path . -s tests/map_generator_test.gd
extends "res://tests/test_base.gd"

## Map fingerprints (first 16 hex digits of the SHA-256 of the map file) for fixed seeds: a seed is a map's name
## ("Random map 12" in the list, `--map=random:12`), so a change to the generator must not move a map by accident. A
## deliberate change to the maps updates these. If they differ between machines (they were taken on Apple silicon,
## and the tests also run on x86-64), a sum has come out a last bit apart: the generator's own are kept to plain
## arithmetic for that (`MapGenerator._length`), the noise is the engine's.
## The seeds between them cover every shape: 1 an island, 5 an atoll, 13 an isthmus, 18 a bend.
const FINGERPRINTS := {
	"1/2": "184621144eb22cd0", "5/2": "7717004f92eaf9e7", "13/2": "111a7b6c20ca74e3", "18/2": "1c6c00c851156b0a",
	"24/2": "a62580427a5878c9",
	"3/1": "f0d27cdcac4884d8", "7/1": "ba9c81994f5bc0e1", "21/1": "1a69bb4084c65478",
}
## Seeds checked rule by rule: every shape and size, a town and each fortress layout among them.
const SAMPLE := [1, 2, 3, 5, 6, 7, 11, 12, 13, 17, 18, 22, 24]


static func _fingerprint(m: RfmMap) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(m.to_bytes())
	return ctx.finish().hex_encode().substr(0, 16)


func _initialize() -> void:
	for key: String in FINGERPRINTS:
		var parts := key.split("/")
		var m := MapGenerator.generate(int(parts[0]), int(parts[1]))
		var got := _fingerprint(m) if m != null else "no map"
		_check(got == FINGERPRINTS[key], "seed %s, %s-player: the same map as before (%s)" % [parts[0], parts[1], got])
	_check(MapGenerator.generate(7).tiles != MapGenerator.generate(8).tiles, "another seed, another map")
	var no_map: Array[int] = []
	var differs: Array[int] = []
	var seen := {}
	var sample_kinds := {}
	for s in range(1, 41):
		var g := MapGenerator.make(s)
		if g == null:
			no_map.append(s)
			continue
		if MapGenerator.generate(s).tiles != g.map.tiles:
			differs.append(s)
		for k in [MapGenerator.SHAPE_NAMES[g.shape], MapGenerator.SIZE_NAMES[g.size], "town" if g.town else MapGenerator.LAYOUT_NAMES[g.layout]]:
			seen[k] = true
			if s in SAMPLE:
				sample_kinds[k] = true
	_check(no_map.is_empty(), "seeds 1–40 all make a map (no map for %s)" % [no_map])
	_check(differs.is_empty(), "seeds 1–40: the same seed gives the same map twice (not %s)" % [differs])
	var kinds: Array = MapGenerator.SHAPE_NAMES + MapGenerator.SIZE_NAMES + MapGenerator.LAYOUT_NAMES + ["town"]
	_check(kinds.all(func(k: String) -> bool: return seen.has(k)), "seeds 1–40 make every shape, size and base (%s)" % [seen.keys()])
	_check(kinds.all(func(k: String) -> bool: return sample_kinds.has(k)), "the seeds checked rule by rule cover them all (%s)" % [sample_kinds.keys()])
	for s in SAMPLE:
		var g := MapGenerator.make(s)
		if g == null:
			_check(false, "seed %d made no map" % s)
			continue
		var m := g.map
		var w := MapWorld.new()
		w.load_rfm(m)
		_check(w.bunkers[0].size() == 1 and w.bunkers[1].size() == 1, "seed %d (%s): one bunker each" % [s, g.describe()])
		_check(_road_joins(m, w), "seed %d: a road runs from bunker to bunker" % s)
		var unpaired := _unpaired(m)
		_check(unpaired.is_empty(), "seed %d: every piece has the other side's at its mirror %s" % [s, unpaired.slice(0, 4)])
		var blocked := _blocked_pads(m, w)
		_check(blocked.is_empty(), "seed %d: every depot's pad is open ground %s" % [s, blocked])
		var longest := Vector2(w.bunkers[0][0]).distance_to(Vector2(w.bunkers[1][0]))
		_check(longest >= 22.0 and longest <= 90.0, "seed %d: bunkers %.0f tiles apart" % [s, longest])
		var counts := [{}, {}]
		var gates := 0
		var bad: Array[String] = []
		for row in RfmMap.ROWS:
			for col in RfmMap.COLS:
				var id := m.tile(col, row)
				var t := TileDb.get_tile(id)
				var owner = t.get("owner")
				if owner != null and t.get("item") != null:
					var k: String = t["item"]
					counts[int(owner)][k] = counts[int(owner)].get(k, 0) + 1
				if MapRules.is_gate(id):
					gates += 1
					for f in MapRules.gate_flanks(Vector2i(col, row), id):
						if m.tile(f.x, f.y) != MapRules.gate_turret(id):
							bad.append("gate at %d,%d lacks a turret at %d,%d" % [col, row, f.x, f.y])
				if MapRules.is_object(id) and MapRules.is_water(id) and t.get("terrain") != "water":
					bad.append("object %d in the water at %d,%d" % [id, col, row])
				if MapRules.is_object(id) and MapRules.is_bridge(id):
					bad.append("object on a bridge at %d,%d" % [col, row])
		bad += MapRules.violations(func(c: Vector2i) -> int: return m.tile(c.x, c.y) if c.x >= 0 and c.y >= 0 and c.x < 128 and c.y < 128 else -1, 128, 128)
		_check(counts[0] == counts[1], "seed %d: both sides get the same pieces" % s)
		for k in ["flagBuilding", "fuelDepot", "ammoDepot"]:
			_check(counts[0].get(k, 0) >= 1, "seed %d: team 0 has a %s" % [s, k])
		_check(bad.is_empty(), "seed %d: rules hold %s" % [s, bad])
		# A fortress has a gate in each base, walls, and a road from the bunker to its gate; a town has no gate.
		if gates == 0:
			continue
		_check(gates == 2, "seed %d: a gate in each base (%d)" % [s, gates])
		_check(counts[0].get("wall", 0) > 0, "seed %d: the bases have walls" % s)
		# The road leaves each bunker and runs unbroken to that base's gate.
		for team in 2:
			var b: Vector2i = w.bunkers[team][0]
			var ok := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var c: Vector2i = b + d
				var steps := 0
				while MapRules.is_road(m.tile(c.x, c.y)) and steps < 40:
					c += d
					steps += 1
				ok = ok or (steps >= 5 and MapRules.is_gate(m.tile(c.x, c.y)))
			_check(ok, "seed %d: team %d's road runs from the bunker to its gate" % [s, team])
	_options()
	_one_player()
	_finish()


## The options a player can set for a random map (`MapGenerator.make`).
func _options() -> void:
	var plain := MapGenerator.generate(7)
	_check(MapGenerator.generate(7, 2, {}).tiles == plain.tiles
		and MapGenerator.generate(7, 2, {"size": -1, "shape": -1, "defences": MapGenerator.Defences.NORMAL, "fleet": MapGenerator.Fleet.STANDARD, "helicopters": true}).tiles == plain.tiles,
		"options: none, or all at the usual, is the seed's own map")
	# A size and a shape asked for are the ones made, whatever the seed drew.
	var wrong: Array[String] = []
	for s in range(1, 9):
		for a_size in MapGenerator.SIZE_NAMES.size():
			for a_shape in MapGenerator.SHAPE_NAMES.size():
				if not MapGenerator.fits(a_size, a_shape):
					continue
				var g := MapGenerator.make(s, 2, {"size": a_size, "shape": a_shape})
				if g == null or g.size != a_size or g.shape != a_shape:
					wrong.append("seed %d, %s %s: %s" % [s, MapGenerator.SIZE_NAMES[a_size], MapGenerator.SHAPE_NAMES[a_shape], g.describe() if g else "no map"])
	_check(wrong.is_empty(), "options: a size and a shape asked for are the ones made %s" % [wrong.slice(0, 3)])
	# A neck or a bend needs room: never on a small map, asked for or not.
	var cramped: Array[String] = []
	for s in range(1, 21):
		for o in [{"shape": MapGenerator.Shape.BEND}, {"shape": MapGenerator.Shape.ISTHMUS}, {"size": MapGenerator.Size.SMALL},
				{"size": MapGenerator.Size.SMALL, "shape": MapGenerator.Shape.BEND}]:
			var g := MapGenerator.make(s, 2, o)
			if g == null or not MapGenerator.fits(g.size, g.shape):
				cramped.append("seed %d %s" % [s, o])
	_check(cramped.is_empty(), "options: no small isthmus or bend comes out of any of them %s" % [cramped.slice(0, 3)])
	_check(not MapGenerator.fits(MapGenerator.Size.SMALL, MapGenerator.Shape.BEND) and MapGenerator.fits(-1, MapGenerator.Shape.BEND)
		and MapGenerator.fits(MapGenerator.Size.SMALL, MapGenerator.Shape.ATOLL), "options: `fits` says which pairs go together")
	# Defences: fewer turrets, the usual, more; the rules hold at both ends.
	var turrets := [0, 0, 0]
	var broken: Array[String] = []
	for s in range(1, 11):
		for d in 3:
			var m := MapGenerator.generate(s, 2, {"defences": d})
			for id in m.tiles:
				if MapRules.is_turret(id):
					turrets[d] += 1
			broken += MapRules.violations(func(c: Vector2i) -> int: return m.tile(c.x, c.y) if c.x >= 0 and c.y >= 0 and c.x < 128 and c.y < 128 else -1, 128, 128)
			if not _unpaired(m).is_empty():
				broken.append("seed %d, defences %d: a piece without its mirror" % [s, d])
	_check(turrets[0] * 1.25 < turrets[1] and turrets[1] * 1.25 < turrets[2], "options: light, normal and heavy defences have ever more turrets %s" % [turrets])
	_check(broken.is_empty(), "options: gates and walls keep their turrets, and the sides stay alike, however defended %s" % [broken.slice(0, 3)])
	# The fleet and the helicopters are the match's rules, in the map's header; the land is the seed's own.
	var big := MapGenerator.generate(7, 2, {"fleet": MapGenerator.Fleet.LARGE, "helicopters": false})
	var small := MapGenerator.generate(7, 2, {"fleet": MapGenerator.Fleet.SMALL})
	_check(big.tiles == plain.tiles and small.tiles == plain.tiles, "options: the fleet changes no tile")
	_check([plain.jeep_lives, plain.tank_lives, plain.helicopter_lives, plain.asv_lives] == [8, 3, 3, 3], "options: the standard fleet is 8 jeeps and 3 of the rest")
	_check([big.jeep_lives, big.tank_lives, big.helicopter_lives, big.asv_lives] == [12, 5, 0, 5], "options: a large fleet without helicopters")
	_check([small.jeep_lives, small.tank_lives, small.helicopter_lives, small.asv_lives] == [4, 2, 2, 2], "options: a small fleet")
	var back := RfmMap.parse(big.to_bytes())
	_check(back != null and back.helicopter_lives == 0 and back.jeep_lives == 12, "options: the rules survive the map file (how they reach an online guest)")
	# The words an id carries.
	_check(MapGenerator.option_words({}).is_empty() and MapGenerator.option_words({"size": -1, "shape": -1, "defences": 1, "fleet": 1, "helicopters": true}).is_empty(),
		"options: the usual has no words")
	var all := {"size": MapGenerator.Size.LARGE, "shape": MapGenerator.Shape.ATOLL, "defences": MapGenerator.Defences.HEAVY, "fleet": MapGenerator.Fleet.SMALL, "helicopters": false}
	var words := MapGenerator.option_words(all)
	_check(":".join(words) == "large:atoll:heavy:small-fleet:no-helicopters", "options: as words: %s" % ":".join(words))
	_check(MapGenerator.options_from(words) == all, "options: and back from the words")
	_check(MapGenerator.options_from(PackedStringArray(["nonsense", "small"])) == {"size": MapGenerator.Size.SMALL}, "options: words it doesn't know are passed over")


## Whether roads, gates and bridges alone lead from one bunker to the other.
func _road_joins(m: RfmMap, w: MapWorld) -> bool:
	var start: Vector2i = w.bunkers[0][0]
	var goal: Vector2i = w.bunkers[1][0]
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n == goal:
				return true
			if n.x < 0 or n.y < 0 or n.x >= 128 or n.y >= 128 or seen.has(n):
				continue
			var id := m.tile(n.x, n.y)
			if MapRules.is_road(id) or MapRules.is_gate(id) or MapRules.is_bridge(id) or w.span[n.y * 128 + n.x] != MapWorld.Span.NONE:
				seen[n] = true
				queue.append(n)
	return false


## Pieces without the other side's piece of the same kind at the cell turned 180° about the centre.
func _unpaired(m: RfmMap) -> Array[String]:
	var out: Array[String] = []
	for row in RfmMap.ROWS:
		for col in RfmMap.COLS:
			var t := TileDb.get_tile(m.tile(col, row))
			if t.get("owner") == null or t.get("item") == null:
				continue
			var o := TileDb.get_tile(m.tile(127 - col, 127 - row))
			if o.get("item") != t["item"] or o.get("owner") == null or int(o["owner"]) != 1 - int(t["owner"]):
				out.append("%s at %d,%d" % [t["item"], col, row])
	return out


## Depots whose pad (the cell `MapWorld.depot_entry` points at; rows run south) has something on it or is water, and
## fuel depots whose mirror doesn't face the other way.
func _blocked_pads(m: RfmMap, w: MapWorld) -> Array[String]:
	var out: Array[String] = []
	for d in w.depots:
		var cell: Vector2i = d["cell"]
		var e := w.depot_entry(cell.x, cell.y)
		var pad := cell + Vector2i(int(e.x), -int(e.y))
		var id := m.tile(pad.x, pad.y)
		if MapRules.is_object(id) or MapRules.is_water(id) or MapRules.is_bridge(id):
			out.append("%s at %s" % [d["kind"], cell])
		if d["kind"] == "fuelDepot" and m.multiplayer and w.depot_entry(127 - cell.x, 127 - cell.y) != -e:
			out.append("fuel at %s: its mirror faces the same way" % cell)
	return out


func _one_player() -> void:
	_check(MapGenerator.generate(7, 1).tiles == MapGenerator.generate(7, 1).tiles, "1p: same seed, same map")
	_check(MapGenerator.generate(7, 1).tiles != MapGenerator.generate(7).tiles, "1p: not the two-player map")
	var no_map: Array[int] = []
	for s in range(1, 41):
		if MapGenerator.generate(s, 1) == null:
			no_map.append(s)
	_check(no_map.is_empty(), "1p: seeds 1–40 all make a map (no map for %s)" % [no_map])
	for s in SAMPLE:
		var m := MapGenerator.generate(s, 1)
		if m == null:
			continue
		_check(not m.multiplayer, "1p seed %d: a one-player header" % s)
		var w := MapWorld.new()
		w.load_rfm(m)
		var blocked := _blocked_pads(m, w)
		_check(blocked.is_empty(), "1p seed %d: every depot's pad is open ground %s" % [s, blocked])
		_check(w.bunkers[0].size() == 1 and w.bunkers[1].is_empty(), "1p seed %d: the player's bunker only" % s)
		var counts := [{}, {}]
		var bad: Array[String] = []
		for row in RfmMap.ROWS:
			for col in RfmMap.COLS:
				var id := m.tile(col, row)
				var t := TileDb.get_tile(id)
				var owner = t.get("owner")
				if owner != null and t.get("item") != null:
					var k: String = t["item"]
					counts[int(owner)][k] = counts[int(owner)].get(k, 0) + 1
				if MapRules.is_gate(id):
					for f in MapRules.gate_flanks(Vector2i(col, row), id):
						if m.tile(f.x, f.y) != MapRules.gate_turret(id):
							bad.append("gate at %d,%d lacks its turret at %d,%d" % [col, row, f.x, f.y])
				if MapRules.is_object(id) and MapRules.is_water(id) and t.get("terrain") != "water":
					bad.append("object %d in the water at %d,%d" % [id, col, row])
		bad += MapRules.violations(func(c: Vector2i) -> int: return m.tile(c.x, c.y) if c.x >= 0 and c.y >= 0 and c.x < 128 and c.y < 128 else -1, 128, 128)
		_check(bad.is_empty(), "1p seed %d: rules hold %s" % [s, bad])
		_check(counts[0].get("flagBuilding", 0) == 0, "1p seed %d: the player has no flag house" % s)
		_check(counts[1].get("flagBuilding", 0) >= 2, "1p seed %d: the enemy has flag houses (%d)" % [s, counts[1].get("flagBuilding", 0)])
		_check(counts[1].get("turret", 0) > counts[0].get("turret", 0), "1p seed %d: the enemy has more turrets" % s)
		# Every enemy flag house can be reached by jeep from the bunker: over dry open land, roads, gates and bridges
		# (`MapWorld` spans), worked out here apart from the generator's own walk.
		var start: Vector2i = w.bunkers[0][0]
		var seen := {start: true}
		var queue: Array[Vector2i] = [start]
		var head := 0
		while head < queue.size():
			var c: Vector2i = queue[head]
			head += 1
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if n.x < 0 or n.y < 0 or n.x >= 128 or n.y >= 128 or seen.has(n):
					continue
				var t := TileDb.get_tile(m.tile(n.x, n.y))
				var water: Array = t.get("water", [])
				var dry: bool = t.get("terrain") == "sand" and (water.is_empty() or water.max() == 0) and t.get("item") in [null, "road", "gate"]
				if dry or MapRules.is_bridge(m.tile(n.x, n.y)) or w.span[n.y * 128 + n.x] != MapWorld.Span.NONE:
					seen[n] = true
					queue.append(n)
		var cut_off: Array[Vector2i] = []
		for f in w.flag_buildings[1]:
			var ok := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				ok = ok or seen.has(Vector2i(f) + d)
			if not ok:
				cut_off.append(f)
		_check(cut_off.is_empty(), "1p seed %d: a jeep reaches every enemy flag house (not %s)" % [s, cut_off])
