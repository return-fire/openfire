## Building hit points, as the original's building table has them (`0x44F850` byte 17; a hit takes max(1, damage >> 16)
## off, `sub_4377F0`: a shell 1, an ASV missile 2, a helicopter missile 4). For each building and weapon, the stage
## after every hit: houses, factories, barracks, the prison, hospitals and outposts spend one pool and look damaged at
## 1 point left; depots go in one step; the flag house and gun towers start their damaged stage on fresh hit points.
## Troops come out at the damaged stage only, never from a building that falls to one hit.
##   Godot --headless --path . -s tests/hit_points_test.gd
extends "res://tests/test_base.gd"

const CELL := Vector2i(64, 64)
const STAGE_LETTER := ["I", "D", "X"]  # intact, damaged, destroyed

## [what, map byte, weapon, hits, the stage after each hit]
const CASES := [
	["fuel depot", 169, "shell", 1, "X"],
	["fuel depot (green)", 209, "shell", 1, "X"],
	["fuel depot", 190, "shell", 1, "X"],
	["ammo depot", 194, "shell", 2, "IX"],
	["ammo depot (green)", 234, "shell", 2, "IX"],
	["ammo depot", 194, "missile", 1, "X"],
	["ammo depot", 194, "heliMissile", 1, "X"],
	["house", 161, "shell", 5, "IIIDX"],
	["house (green)", 201, "shell", 5, "IIIDX"],
	["house", 161, "missile", 3, "IDX"],
	["house", 161, "heliMissile", 2, "DX"],
	["house", 161, "grenade", 5, "IIIDX"],
	["factory", 163, "shell", 5, "IIIDX"],
	["factory", 184, "shell", 5, "IIIDX"],
	["barracks", 165, "shell", 5, "IIIDX"],
	["barracks", 186, "missile", 3, "IDX"],
	["prison", 160, "shell", 5, "IIIDX"],
	["prison (green)", 200, "shell", 5, "IIIDX"],
	["hospital", 167, "shell", 3, "IDX"],
	["hospital", 187, "missile", 2, "DX"],
	["hospital", 167, "heliMissile", 1, "X"],
	["outpost", 177, "shell", 2, "DX"],
	["outpost (green)", 217, "shell", 2, "DX"],
	["outpost", 177, "missile", 1, "X"],
	["outpost", 177, "heliMissile", 1, "X"],
	# Unchanged: these matched already.
	["tent", 173, "shell", 1, "X"],
	["guard tower", 175, "shell", 2, "IX"],
	["wall", 172, "shell", 5, "IIIIX"],
	["gate", 171, "shell", 5, "IIIIX"],
	["flag house", 180, "shell", 12, "IIIIIDDDDDDX"],
	["flag house", 180, "heliMissile", 4, "IDDX"],
	["gun tower", 174, "shell", 10, "IIIIDDDDDX"],
	["large gun tower", 195, "missile", 6, "IIDDDX"],
]
## [what, map byte, weapons in order, whether soldiers come out]
const TROOP_CASES := [
	["house, 2 points left", 161, ["shell", "shell", "shell"], false],
	["house, 1 point left", 161, ["shell", "shell", "shell", "shell"], true],
	["barracks, 1 point left", 165, ["heliMissile"], true],
	["outpost, 1 point left", 177, ["shell"], true],
	["outpost, destroyed at one go", 177, ["missile"], false],
	["hospital, destroyed at one go", 167, ["heliMissile"], false],
	["hospital, shelled down", 167, ["shell", "shell", "shell"], true],
]


func _initialize() -> void:
	TileDb.ensure_loaded()
	seed(7)
	for c in CASES:
		var weapons: Array = []
		for n in int(c[3]):
			weapons.append(c[2])
		var got := _stages(int(c[1]), weapons)
		_check(got == c[4], "%s (%d), %d × %s: %s, expected %s" % [c[0], c[1], c[3], c[2], got, c[4]])

	# One pool: three shells and a helicopter missile bring a house down with no damaged stage between.
	var mixed := _stages(161, ["shell", "shell", "shell", "heliMissile"])
	_check(mixed == "IIIX", "house, 3 shells then a heli missile: %s, expected IIIX" % mixed)
	# Two pools: the flag house's damaged stage starts afresh, whatever the hit that brought it there.
	var flag := _stages(180, ["shell", "shell", "shell", "heliMissile", "shell", "shell", "shell", "shell", "shell", "shell"])
	_check(flag == "IIIDDDDDDX", "flag house, 3 shells, a heli missile, 6 shells: %s, expected IIIDDDDDDX" % flag)

	# Troops: out when a hit leaves the building 1 point, and only then.
	for c in TROOP_CASES:
		var n := _troops_after(int(c[1]), c[2])
		_check((n > 0) == c[3], "%s, %s: %d troops, expected %s" % [c[0], ", ".join(c[2]), n, "some" if c[3] else "none"])
	_finish()


## The stage letters after each of `weapons` hits a lone map byte `id` on open ground.
func _stages(id: int, weapons: Array) -> String:
	var w := _world(id)
	var out := ""
	for weapon in weapons:
		w.damage_cell(CELL.x, CELL.y, weapon)
		out += STAGE_LETTER[w.cell_stage(CELL.x, CELL.y)]
	return out


## How many soldiers come out of a lone map byte `id` hit by `weapons`.
func _troops_after(id: int, weapons: Array) -> int:
	var w := _world(id)
	var fx := Fx.new()
	root.add_child(fx)
	var proj := Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	var troops := Troops.new()
	root.add_child(troops)
	troops.set_physics_process(false)
	troops.setup(w, proj)
	for weapon in weapons:
		w.damage_cell(CELL.x, CELL.y, weapon)
	troops._let_out()  # they walk out a tick after the hit
	var n := troops._troops.size()
	for node in [troops, proj, fx]:
		root.remove_child(node)
		node.free()
	return n


func _world(id: int) -> MapWorld:
	var rfm := RfmMap.blank()
	rfm.set_tile(CELL.x, CELL.y, id)
	var w := MapWorld.new()
	w.load_rfm(rfm)
	return w
