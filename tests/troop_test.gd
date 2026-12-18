## Soldiers (MAN, `0x449390`), a tick at a time as the original's (`sub_404340`):
## - the run (`sub_404610`): away from the nearest vehicle, no throw while running;
## - what stops a man: every cell volume he reaches, the planter's bed, a depot's pad, a closed gate's 64 px sensor and a
##   bridge's deck included (each cell's handler leaves him to his own, `sub_4044D0`, which blocks); a palm's crown is
##   above him; an open gate lets him between its leaves; his box never turns and touching counts;
## - his sidesteps by what stopped him, the second one reading the bounds of whatever the first one met
##   (`dword_482374`);
## - the arm: cornered, he throws once his frame is up at 9 (16 ticks from 6), the grenade leaving when it is back at 6
##   (16 more); a grenade whose vehicle has gone out of reach by then is lost; never at his own side;
## - contact: a wreck kills him as a vehicle does, with no credit; a tracer meets his box as it lies;
## - the map's edge does not stop him (`sub_426B70`), and the water under him is read every tick;
## - out of a building (`sub_405210` → `sub_404CF0`): a tick after the hit, from its north-west quarter, walked out north
##   until clear however far, a prison's men (either side's) the other side's.
##   Godot --headless --path . -s tests/troop_test.gd
extends "res://tests/test_base.gd"

var w: MapWorld
var rfm: RfmMap
var troops: Troops
var proj: Projectiles
var jeep: Vehicle
var land := 0


func _init() -> void:
	verbose = false


func _initialize() -> void:
	TileDb.ensure_loaded()
	seed(5)
	rfm = RfmMap.blank()
	w = MapWorld.new()
	for id in 256:  # plain dry land, nothing on it
		rfm.tiles.fill(id)
		w.load_rfm(rfm)
		if w.water_level(0.0, 0.0) == 0 and w.solid_class(64, 64) == "" and w.tile_info(64, 64).get("item") == null:
			land = id
			break
	var fx := Fx.new()
	root.add_child(fx)
	proj = Projectiles.new()
	root.add_child(proj)
	proj.setup(w, fx)
	troops = Troops.new()
	root.add_child(troops)
	troops.set_physics_process(false)
	troops.setup(w, proj)
	jeep = Vehicle.new()
	jeep.kind = "jeep"
	jeep.team = 0
	jeep.health = 10.0
	troops.vehicles = [jeep]

	_run_and_throw()
	_what_stops_a_man()
	_sidesteps()
	_contact()
	_coming_out()

	troops._troops.clear()
	troops.vehicles = []
	jeep.free()
	_finish()


## `n` ticks of one man.
func _tick(t: Dictionary, n := 1) -> void:
	for i in n:
		troops._now += 1
		troops._tick_man(t)


## A fresh man at `p` (wu) and nobody else.
func _alone(p: Vector2, team := 1) -> Dictionary:
	troops._troops.clear()
	return troops._spawn(p, team, 0.0)


## A fresh man at `p` running from the jeep, with none of a run's first-tick jitter (`Troops._rethink`).
func _fleeing(p: Vector2) -> Dictionary:
	var t := _alone(p)
	t["target"] = jeep
	t["mode"] = "flee"
	t["until"] = troops._now + 100
	return t


## Put tile `id` at (col, row) (land everywhere else round it).
func _put(col: int, row: int, id: int) -> void:
	rfm.set_tile(col, row, id)
	w.load_rfm(rfm)


func _px(v: Vector2) -> Vector2:
	return v / MapWorld.PX_PER_WORLD


func _run_and_throw() -> void:
	# Open ground, 10 wu from an enemy jeep: he runs straight away and throws nothing while running.
	jeep.x = 0.0
	jeep.z = 0.0
	var t := _alone(Vector2(0.0, 10.0))
	t["grenades"] = 4
	_tick(t, 28)  # under the shortest run (30 ticks)
	var p: Vector2 = t["pos"]
	_check(p.y > 10.5 and absf(p.x) < 0.3, "he did not run away from the jeep: %s" % p)
	_check(t["grenades"] == 4 and t["mode"] == "flee", "he threw while running (%s, %d left)" % [t["mode"], t["grenades"]])
	_check(t["state"] == "run" and t["pose"] == Troops.Pose.RUN, "state %s, pose %d" % [t["state"], t["pose"]])

	# Cornered from his first tick (a house west of him and one north, his box a tenth of a px off each; the jeep 7 wu
	# south-east of him, 79 px): he stands, his arm comes up from frame 6 to 9 in 16 ticks, on the 17th he starts the
	# throw, his arm comes over in 16 more and on the 33rd the grenade goes. He faces the way he last tried, not the jeep.
	_put(69, 64, 182)
	_put(70, 63, 182)
	var corner := w.cell_center(70, 64) + _px(Vector2(-17.0 + 2.1, 17.0 - 1.6))  # the faces are 17 px off his cell's centre
	jeep.x = corner.x + 7.0
	jeep.z = corner.y - 7.0
	t = _fleeing(corner)
	t["grenades"] = 4
	var shots := proj._shots.size()
	var windup_at := -1
	var thrown_at := -1
	var thrown_facing := 0.0
	for i in range(1, 61):
		_tick(t)
		if windup_at < 0 and t["mode"] == "windup":
			windup_at = i
		if thrown_at < 0 and t["grenades"] < 4:
			thrown_at = i
			thrown_facing = t["heading"]
	_check(t["pos"] == corner, "the cornered man moved (%s)" % (t["pos"] - corner))
	_check(windup_at == 17, "he started the throw on tick %d, not 17 (his arm up at frame 9 after 16)" % windup_at)
	_check(thrown_at == 33, "the grenade went on tick %d, not 33 (his arm back at frame 6 after 16 more)" % thrown_at)
	_check(proj._shots.size() == shots + 1, "%d grenades flew, expected 1" % (proj._shots.size() - shots))
	var to_jeep := Vector2(jeep.x, jeep.z) - corner
	_check(absf(angle_difference(thrown_facing, atan2(to_jeep.x, to_jeep.y))) > PI * 0.5, "he threw facing the jeep, not the way he last tried (%.0f°)" % rad_to_deg(thrown_facing))
	_check(t["grenades"] == 3 and t["mode"] == "stand", "after the throw: %d left, %s (expected 3, stand)" % [t["grenades"], t["mode"]])
	_check(t["frame"] == Troops.F9, "standing after the throw his arm is up again by tick 60 (frame %x)" % t["frame"])

	# A throw that starts while he is running (the end of a run: his frame is under 6) goes at once.
	jeep.x = 0.0
	jeep.z = 0.0
	t = _alone(Vector2(0.0, 10.0))
	t["grenades"] = 4
	t["target"] = jeep
	t["mode"] = "windup"
	t["frame"] = 0x20000
	shots = proj._shots.size()
	_tick(t)
	_check(t["grenades"] == 3 and proj._shots.size() == shots + 1, "a running man's throw waited (%d left)" % t["grenades"])

	# Winding up, the jeep gets out of reach (20 wu, 160 px): the grenade is gone all the same, nothing flies, and he
	# thinks again.
	t = _alone(Vector2(0.0, 20.0))
	t["grenades"] = 4
	t["target"] = jeep
	t["mode"] = "windup"
	shots = proj._shots.size()
	_tick(t)
	_check(t["grenades"] == 3 and proj._shots.size() == shots and t["mode"] == "flee", "out of reach at the throw: grenade lost, none thrown, he runs again (%d left, %s)" % [t["grenades"], t["mode"]])

	# His own side's jeep: cornered the same, he never throws.
	jeep.x = corner.x + 7.0
	jeep.z = corner.y - 7.0
	jeep.team = 1
	t = _alone(corner)
	t["grenades"] = 4
	_tick(t, 300)
	_check(t["grenades"] == 4 and t["pos"] == corner, "threw at his own side's jeep (%d left, moved %s)" % [t["grenades"], t["pos"] - corner])
	jeep.team = 0
	_put(69, 64, land)
	_put(70, 63, land)
	jeep.x = 0.0
	jeep.z = 0.0

	# The map's edge does not stop him: running north off row 0 he goes on, over the open sea, swimming.
	var edge := w.cell_center(64, 0) + Vector2(0.0, 1.9)
	jeep.x = edge.x
	jeep.z = edge.y - 8.0
	t = _fleeing(edge)
	_tick(t, 20)
	_check(is_equal_approx(t["pos"].y, edge.y + 20 * Troops.SPEED / 60.0) and t["state"] == "swim" and t["pose"] == Troops.Pose.SWIM, "the map's edge stopped him (moved %s, %s)" % [t["pos"] - edge, t["state"]])
	jeep.x = 0.0
	jeep.z = 0.0

	# The jeep he runs from drives back into its bunker, which frees it: he lets it go and looks again.
	var gone := Vehicle.new()
	gone.kind = "jeep"
	gone.team = 0
	gone.health = 10.0
	troops.vehicles = [gone]
	t = _alone(Vector2(0.0, 10.0))
	_tick(t)
	_check(t["target"] == gone and t["mode"] == "flee", "he did not run from the jeep (%s)" % t["mode"])
	troops.vehicles = []
	gone.free()
	_tick(t)
	_check(typeof(t["target"]) == TYPE_NIL and t["mode"] == "idle", "he held on to the freed jeep (%s)" % t["mode"])
	troops.vehicles = [jeep]


## `MapWorld.man_cell_hit` for a man with his feet `at_px` px (x east, y SOUTH, as the original's) off the centre of
## (col, row).
func _hits(col: int, row: int, at_px: Vector2, top := Troops.MAN_TOP) -> Dictionary:
	var p := w.cell_center(col, row) + _px(Vector2(at_px.x, -at_px.y))
	return w.man_cell_hit(col, row, Troops.man_box(p), top)


func _what_stops_a_man() -> void:
	var col := 70
	var row := 64
	# A house (BNO_BLDG_N, −16…15 px): his box (±2 px) touching its east face counts (17 px off), a hair further does not.
	_put(col, row, 182)
	_check(not _hits(col, row, Vector2(17.0, 0.0)).is_empty(), "his box touching the house's face did not count")
	_check(_hits(col, row, Vector2(17.01, 0.0)).is_empty(), "the house stopped him clear of it")
	var hit := _hits(col, row, Vector2(17.0, 0.0))
	_check(hit.get("anchor") == w.cell_center(col, row) and hit.get("hi") == _px(Vector2(15, 16)), "the house's bounds as he reads them: %s" % hit)

	# The planter (BNO_PLANTER_BUSH): its bed, ±16 px and 1 px high, stops him, not only the bush (±6).
	_put(col, row, 135)
	_check(not _hits(col, row, Vector2(12.0, 0.0)).is_empty(), "the planter's bed let him on")
	_check(_hits(col, row, Vector2(18.5, 0.0)).is_empty(), "the planter stopped him off its bed")

	# A closed gate (BNO_GATE_H): its sensor, ±32 px, stops him half a cell short of it, on either side.
	_put(col, row, 191)
	var gate := Vector2i(col, row)
	_check(not _hits(col, row, Vector2(0.0, -30.0)).is_empty() and not _hits(col, row, Vector2(0.0, 31.0)).is_empty(), "a closed gate's sensor let him near")
	_check(_hits(col, row, Vector2(0.0, 33.6)).is_empty(), "a closed gate stopped him past its sensor")
	# Open: the cell is nothing to him; its two leaves, slid 15 px apart, are objects, and between them he walks through.
	w.gate_opened(gate)
	_check(_hits(col, row, Vector2(0.0, 0.0)).is_empty(), "an open gate's cell stopped him")
	var t := _alone(w.cell_center(col, row))
	_check(troops._meet(t, t["pos"], Troops.MAN_TOP).is_empty(), "between an open gate's leaves he is stopped")
	var leaf := troops._meet(t, w.cell_center(col, row) + _px(Vector2(14.0, 0.0)), Troops.MAN_TOP)
	_check(leaf.get("object") == w.cell_center(col, row) and not leaf.has("cell"), "an open gate's leaf is not in his way at 14 px: %s" % leaf)
	# Shut, its gate object lives 90 ticks more (the leaves' slide and 60 ticks shut): only then is the sensor back, and
	# a man still inside it cannot take a step.
	w.gate_shut(gate)
	for i in MapWorld.GATE_OBJECT_TICKS - 1:
		w.tick_gates()
	_check(_hits(col, row, Vector2(0.0, 20.0)).is_empty(), "the sensor was back before the gate object went")
	w.tick_gates()
	_check(not _hits(col, row, Vector2(0.0, 20.0)).is_empty(), "the sensor did not come back with the gate object gone")
	jeep.x = w.cell_center(col, row).x
	jeep.z = w.cell_center(col, row).y + 8.0
	t = _fleeing(w.cell_center(col, row) + _px(Vector2(0.0, -20.0)))
	_tick(t, 30)
	_check(t["pos"] == w.cell_center(col, row) + _px(Vector2(0.0, -20.0)), "a man inside a shut gate's sensor moved")

	# A bridge (BNO_BRIGE_H): its deck stops him, walking or swimming under it.
	_put(col, row, 48)
	_check(not _hits(col, row, Vector2.ZERO).is_empty() and not _hits(col, row, Vector2.ZERO, Troops.SWIM_TOP).is_empty(), "a bridge's deck let him on")
	_put(col, row, land)
	# A bridge as the maps have them: its two ends (49, 50) with water between. Every cell between is the deck, as the
	# original's loader makes it; the ends are road. Shot down, a span is open water again.
	var water := 1
	rfm.set_tile(col - 2, row, 49)
	for k in range(col - 1, col + 2):
		rfm.set_tile(k, row, water)
	rfm.set_tile(col + 2, row, 50)
	w.load_rfm(rfm)
	_check(w.bridge_axis(col, row) == MapWorld.Span.EW, "no span between the bridge's ends")
	for k in range(col - 1, col + 2):
		_check(not _hits(k, row, Vector2(9.0, -7.0)).is_empty() and not _hits(k, row, Vector2(9.0, -7.0), Troops.SWIM_TOP).is_empty(), "the span at column %d let him on" % k)
	hit = _hits(col, row, Vector2(17.5, 0.0))
	_check(hit.get("anchor") == w.cell_center(col, row) and hit.get("hi") == _px(Vector2(16, 16)), "the span's bounds as he reads them: %s" % hit)
	_check(_hits(col - 2, row, Vector2.ZERO).is_empty() and _hits(col + 2, row, Vector2.ZERO).is_empty(), "a bridge's end stopped him")
	# Running east along the road onto it, he never gets on the deck: he goes round it.
	var end_c := w.cell_center(col - 2, row)
	jeep.x = end_c.x - 8.0
	jeep.z = end_c.y
	var runner := _fleeing(end_c)
	var on_deck := 0
	for i in 300:
		_tick(runner)
		var at := w.cell_at(runner["pos"].x, runner["pos"].y)
		if w.bridge_axis(at.x, at.y) != MapWorld.Span.NONE:
			on_deck += 1
	_check(on_deck == 0 and runner["pos"].x > end_c.x + 1.0, "he ran onto the bridge (%d ticks on its deck, at %s px off its west end)" % [on_deck, (runner["pos"] - end_c) * MapWorld.PX_PER_WORLD])
	jeep.x = 0.0
	jeep.z = 0.0
	w.set_stage(col, row, MapWorld.Stage.DESTROYED)
	_check(_hits(col, row, Vector2.ZERO).is_empty(), "a span shot down stopped him")
	for k in range(col - 2, col + 3):
		rfm.set_tile(k, row, land)
	w.load_rfm(rfm)

	# Depots: a fuel depot's pump pad (±3 px, 12 px north) and the ammo store's pad (16 × 12 px, south) stop him.
	_put(col, row, 190)
	hit = _hits(col, row, Vector2(0.0, -12.0))
	_check(hit.get("anchor") == w.cell_center(col, row) + _px(Vector2(0, 12)), "a fuel depot's pad let him on: %s" % hit)
	_put(col, row, 194)
	_check(not _hits(col, row, Vector2(0.0, 12.0)).is_empty(), "the ammo store's pad let him on")

	# A palm: the trunk (±2 px) stops him; the crown (18 px up) is over his head.
	_put(col, row, 121)
	var trunk := w.veg_offset(col, row) * MapWorld.PX_PER_WORLD * Vector2(1, -1)
	_check(not _hits(col, row, trunk + Vector2(3.5, 0.0)).is_empty(), "a palm's trunk let him through")
	_check(_hits(col, row, trunk + Vector2(4.5, 0.0)).is_empty(), "a palm's crown stopped him")
	_put(col, row, land)

	# His box never turns: head on into a house's east face, running west, he is beside it, so he goes north along it
	# (the half of the compass his heading is in) at a full step a tick.
	_put(col, row, 182)
	var house := w.cell_center(col, row)
	var start := house + _px(Vector2(17.1, 5.0))
	jeep.x = house.x + 8.0
	jeep.z = start.y
	t = _fleeing(start)
	_tick(t, 20)
	var moved: Vector2 = t["pos"] - start
	_check(absf(moved.x) < 0.001 and is_equal_approx(moved.y, 20 * Troops.SPEED / 60.0) and is_equal_approx(t["heading"], 0.0), "head on into the house he does not slide north along it (moved %s, facing %.0f°)" % [moved, rad_to_deg(t["heading"])])
	# Running south into its north face (16 px north; his box reaches 0.05 px behind his feet), he is above it, so he
	# goes west along it (a heading due south is in the western half).
	start = house + _px(Vector2(0.0, 16.2))
	jeep.x = start.x
	jeep.z = start.y + 8.0
	t = _fleeing(start)
	_tick(t, 20)
	moved = t["pos"] - start
	_check(is_equal_approx(moved.x, -20 * Troops.SPEED / 60.0) and absf(moved.y) < 0.001, "on top of the house he does not go west along it (moved %s)" % moved)
	_put(col, row, land)


## The quirk: beside a house, running west, his step north blocked by another man, he tests whether to try west by
## the OTHER MAN's bounds (the last volume met) round the house's centre, so 5 px south of its centre line he tries west
## (and faces it), though well within the house's side; on the line he does not.
func _sidesteps() -> void:
	var col := 70
	var row := 64
	_put(col, row, 182)
	var house := w.cell_center(col, row)
	for c: Array in [[5.0, PI * 1.5, "west"], [0.0, 0.0, "north"]]:
		var start := house + _px(Vector2(17.1, -float(c[0])))
		troops._troops.clear()
		var t := troops._spawn(start, 1, 0.0)
		troops._spawn(start + _px(Vector2(0.0, 1.6)), 1, 0.0)  # just north of him
		jeep.x = house.x + 8.0
		jeep.z = start.y
		t["target"] = jeep
		t["mode"] = "flee"
		t["until"] = troops._now + 100
		_tick(t)
		_check(t["pos"] == start and is_equal_approx(t["heading"], c[1]), "%.0f px south of the house's centre line, boxed in, he faces %.0f°, not %s" % [c[0], rad_to_deg(t["heading"]), c[2]])
	_put(col, row, land)

	# Two men, one just behind the other, running the same way: the one behind can't step into him (every way round him
	# is a quarter turn or more off his run) and stands; the one ahead runs on.
	jeep.x = 0.0
	jeep.z = 0.0
	troops._troops.clear()
	var behind := troops._spawn(Vector2(0.0, 10.0), 1, 0.0)
	var ahead := troops._spawn(Vector2(0.0, 10.2), 1, 0.0)
	for m in [behind, ahead]:
		m["target"] = jeep
		m["mode"] = "flee"
		m["until"] = troops._now + 100
	_tick(behind)
	_tick(ahead)
	_check(behind["pos"] == Vector2(0.0, 10.0) and (ahead["pos"] as Vector2).y > 10.2, "the man behind is stopped by the one ahead, who runs on (%s, %s)" % [behind["pos"], ahead["pos"]])


## A wreck under him kills him as a vehicle does, with nobody credited.
func _contact() -> void:
	var t := _alone(Vector2(20.0, 20.0))
	var wreck := Vehicle.new()
	wreck.kind = "jeep"
	wreck.team = 0
	wreck.health = 0.0
	wreck.x = 20.0
	wreck.z = 20.0
	troops.wrecks = [wreck]
	var credited := [0]
	var splats := [0]
	troops.crushed.connect(func(_team: int) -> void: credited[0] += 1)
	troops.run_over.connect(func(_at: Vector3) -> void: splats[0] += 1)
	jeep.x = 0.0
	jeep.z = 0.0
	troops._physics_process(1.0 / 60.0)
	_check(t["state"] == "dying" and splats[0] == 1 and credited[0] == 0, "a wreck did not kill him uncredited (%s, %d splats, %d credited)" % [t["state"], splats[0], credited[0]])
	troops.wrecks = []
	wreck.free()
	for sig: Signal in [troops.crushed, troops.run_over]:
		for c in sig.get_connections():
			sig.disconnect(c["callable"])

	# A turret's tracer meets his box as it lies, whichever way he faces: 1.8 px east of an east-facing man's feet is in
	# it (4 px across), 1.8 px north of them is not (1.5 px).
	t = _alone(Vector2(20.0, 20.0))
	t["heading"] = PI * 0.5
	var low := 1.0 / MapWorld.PX_PER_WORLD
	var east := Vector3(20.0 + 1.8 / MapWorld.PX_PER_WORLD, low, 20.0)
	var north := Vector3(20.0, low, 20.0 + 1.8 / MapWorld.PX_PER_WORLD)
	_check(troops.round_meets(east, east) and not troops.round_meets(north, north), "a tracer met his box turned with him (east %s, north %s)" % [troops.round_meets(east, east), troops.round_meets(north, north)])


## Out of a building at its damaged stage, a tick after the hit: each from its north-west quarter, walked out north
## until clear of every cell; a barracks' men its own side's, a prison's (map byte 160 or 200) the other's.
func _coming_out() -> void:
	var col := 70
	var row := 64
	for c: Array in [[186, 0, [4, 7]], [226, 1, [4, 7]], [160, 1, [4, 7]], [200, 0, [4, 7]]]:
		troops._troops.clear()
		troops._spawned.clear()
		_put(col, row, c[0])
		w.set_stage(col, row, MapWorld.Stage.DAMAGED)
		_check(troops._troops.is_empty(), "tile %d: men stood outside in the tick of the hit" % c[0])
		troops._let_out()
		var men := troops._troops
		_check(men.size() > 0 and men.size() <= c[2][1], "tile %d let out %d men, expected 1–%d" % [c[0], men.size(), c[2][1]])
		var house := w.cell_center(col, row)
		for t in men:
			var p: Vector2 = t["pos"]
			_check(t["team"] == c[1], "tile %d: a man of team %d" % [c[0], t["team"]])
			_check(troops._meet(t, p, Troops.MAN_TOP).is_empty(), "tile %d: a man left standing in something at %s" % [c[0], (p - house) * MapWorld.PX_PER_WORLD])
			# From the north-west quarter, walked out at most 22.5° off north (and maybe set 4 px off another man).
			_check(p.y > house.y and p.x < house.x + _px(Vector2(8.0, 0.0)).x, "tile %d: a man came out at %s px, not to the north-west" % [c[0], (p - house) * MapWorld.PX_PER_WORLD])
			_check(absf(angle_difference(t["heading"], 0.0)) <= 4 * Troops.AIM_STEP + 1e-6, "tile %d: a man faces %.0f°, not north" % [c[0], rad_to_deg(t["heading"])])
	# However far it is: under 14 rows of bridge decks (448 px) north of a barracks, they walk out past the last one.
	for r in range(row - 14, row):
		for k in range(col - 10, col + 11):
			rfm.set_tile(k, r, 48)
	troops._troops.clear()
	troops._spawned.clear()
	_put(col, row, 186)
	w.set_stage(col, row, MapWorld.Stage.DAMAGED)
	troops._let_out()
	var top := w.cell_center(col, row - 14).y + MapWorld.TILE * 0.5
	_check(not troops._troops.is_empty(), "nobody came out under the bridges")
	for t in troops._troops:
		_check(t["pos"].y > top and troops._meet(t, t["pos"], Troops.MAN_TOP).is_empty(), "a man stopped %.0f px short of the bridges' far side" % ((top - t["pos"].y) * MapWorld.PX_PER_WORLD))
	for r in range(row - 14, row + 1):
		for k in range(col - 10, col + 11):
			rfm.set_tile(k, r, land)
	w.load_rfm(rfm)

	# Water north of the barracks: they come out over it, and with no step taken they are swimming on their next tick.
	for r in range(row - 3, row):
		for k in range(col - 3, col + 4):
			rfm.set_tile(k, r, 1)
	troops._troops.clear()
	troops._spawned.clear()
	_put(col, row, 186)
	w.set_stage(col, row, MapWorld.Stage.DAMAGED)
	troops._let_out()
	troops.vehicles = []  # nobody to run from: they stand where they came out
	var wet := 0
	for t in troops._troops:
		_tick(t)
		if w.water_level(t["pos"].x, t["pos"].y) > 0:
			wet += 1
			_check(t["state"] == "swim" and t["pose"] == Troops.Pose.TREAD, "a man out over water stands on it (%s, pose %d)" % [t["state"], t["pose"]])
	_check(wet > 0, "nobody came out over the water")
	troops.vehicles = [jeep]
	for r in range(row - 3, row + 1):
		for k in range(col - 3, col + 4):
			rfm.set_tile(k, r, land)
	w.load_rfm(rfm)
