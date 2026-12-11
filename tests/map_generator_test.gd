## Random maps (`MapGenerator`): the same seed gives the same map; both sides get the same base, turned round;
## the bases are joined by land; every gate has a turret either side and every wall ends in turrets; each base's
## road runs unbroken from its bunker to its gate; and nothing stands on a bridge or in the water that isn't made
## for it. One-player maps (`generate(seed, 1)`): the player has the only bunker and no flag house, the enemy has
## the flag houses and turrets, the same rules hold, and a jeep can drive from the bunker to every enemy flag house.
##   Godot --headless --path . -s tests/map_generator_test.gd
extends "res://tests/test_base.gd"

## Map fingerprints (first 16 hex digits of the SHA-256 of the map file) for fixed seeds: online play sends only the
## seed, so a change to the generator must not move a map, or two players on different versions play different fields.
## A deliberate change to the maps updates these (and `data/title.rfm`, see `title_test`).
const FINGERPRINTS := {
	"1/2": "e480eed0ffa3ed1a", "7/2": "75318366c376cfc6", "18/2": "bfa453e485d0ed0b", "33/2": "3b827d6f92f48639",
	"3/1": "8035d205cad95031", "7/1": "6ce5aca966ee03ac", "21/1": "a6837a231df24386",
}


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
	_check(MapGenerator.generate(7).tiles == MapGenerator.generate(7).tiles, "same seed, same map")
	_check(MapGenerator.generate(7).tiles != MapGenerator.generate(8).tiles, "another seed, another map")
	var no_map: Array[int] = []
	for s in range(1, 41):
		if MapGenerator.generate(s) == null:
			no_map.append(s)
	_check(no_map.is_empty(), "seeds 1–40 all make a map (no map for %s)" % [no_map])
	for s in [1, 2, 3, 4, 5, 6, 11, 12, 13, 14]:
		var m := MapGenerator.generate(s)
		if m == null:
			_check(false, "seed %d made no map" % s)
			continue
		var w := MapWorld.new()
		w.load_rfm(m)
		_check(w.bunkers[0].size() == 1 and w.bunkers[1].size() == 1, "seed %d: one bunker each" % s)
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
	_one_player()
	_finish()


func _one_player() -> void:
	_check(MapGenerator.generate(7, 1).tiles == MapGenerator.generate(7, 1).tiles, "1p: same seed, same map")
	_check(MapGenerator.generate(7, 1).tiles != MapGenerator.generate(7).tiles, "1p: not the two-player map")
	var no_map: Array[int] = []
	for s in range(1, 41):
		if MapGenerator.generate(s, 1) == null:
			no_map.append(s)
	_check(no_map.is_empty(), "1p: seeds 1–40 all make a map (no map for %s)" % [no_map])
	for s in [1, 2, 3, 4, 5, 6, 11, 12, 13, 14]:
		var m := MapGenerator.generate(s, 1)
		if m == null:
			continue
		_check(not m.multiplayer, "1p seed %d: a one-player header" % s)
		var w := MapWorld.new()
		w.load_rfm(m)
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
