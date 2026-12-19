## Where a jeep's grenade goes (`Game._grenade_target`, original `sub_434C00`): for what the jeep last touched.
## - On real maps, driven into a palm, a bush, a house and a wall nose first, tail first and skewed, its
##   grenades wear that cell down whichever way it faces, though nothing near was aimed at.
## - Nothing touched: 6–7.75 wu ahead, −22.5° … +16.9° off its heading, whatever stands ahead.
## - The touch lasts until the next one: driven off but within 7.65 wu it still goes there, further off it doesn't,
##   nor once the cell is destroyed. An enemy on the ground in reach comes first; one on the lift does not count.
## - An enemy's wreck counts once touched as a wreck, its own side's never; a tent that stops it is not a touch.
##   Godot --headless --path . --fixed-fps 60 -s tests/grenade_test.gd
extends "res://tests/test_base.gd"

const RANGE := Game.GRENADE_RANGE
var game: Game
var seat: Game.Seat


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	_run.call_deferred()


func _start(entry: Dictionary) -> void:
	game = Game.new()
	root.add_child(game)
	game.start(entry, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.troops.set_physics_process(false)
	game.turrets._turrets.clear()
	game.set_physics_process(false)
	seat = game.seats[0]


func _jeep(s: Game.Seat) -> Vehicle:
	if s.vehicle:
		s.vehicle.queue_free()
	game.deploy(s, "jeep")
	s.vehicle.rising = 0.0
	return s.vehicle


func _aim(v: Vehicle) -> Vector2:
	var m := v.muzzle()
	return game._grenade_target({"shooter": v, "origin": m["origin"], "dir": m["dir"]})


## Throws one and lets it land.
func _throw(v: Vehicle) -> void:
	v._fire({"weapon": "grenade"})
	for i in 120:
		if game.projectiles._shots.is_empty():
			return
		await physics_frame


## Drives a fresh jeep at the middle of `cell`'s volume from `from` (a direction) until something stops it, its nose
## `turn` off the way it goes (PI: in reverse). Null when another cell stopped it or nothing did.
func _drive_into(cell: Vector2i, from: Vector2, turn: float) -> Vehicle:
	var v := _jeep(seat)
	var w := game.world
	var at := w.cell_box_center(cell.x, cell.y)
	var fp: Array = Vehicle.FOOTPRINT["jeep"]
	v.heading = atan2(-from.x, -from.y) + turn
	var p := at + from * 5.0
	if w.rect_blocked(p.x, p.y, v.heading, fp[0], fp[1], fp[2], "jeep", v.team, false):
		return null
	v.x = p.x
	v.z = p.y
	for i in 100:
		var n := Vector2(v.x, v.z) - from * 0.1
		if not v._can_move_to(n.x, n.y):
			return v if v.touched_cell == cell else null
		v.x = n.x
		v.z = n.y
	return null


func _run() -> void:
	var want := {"palm": "palm", "bush": "bush", "house": "struct", "wall": "struct"}
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	for what: String in want:
		for turn: float in [0.0, PI, PI / 4]:
			var done := false
			for entry: Dictionary in entries.slice(0, 12):
				_start(entry)
				if not seat.has_pad:
					game.queue_free()
					await process_frame
					continue
				var w := game.world
				for i in MapWorld.ROWS * MapWorld.COLS:
					var cell := Vector2i(i % MapWorld.COLS, i / MapWorld.COLS)
					if w.solid_class(cell.x, cell.y) != want[what]:
						continue
					if want[what] == "struct" and (w.tile_info(cell.x, cell.y).get("item") == "wall") != (what == "wall"):
						continue
					if what == "house" and not str(w.tile_info(cell.x, cell.y).get("shape", "")).contains("BLDG"):
						continue
					for d: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
						var v := _drive_into(cell, d, turn)
						if v == null:
							continue
						var aim := _aim(v)
						var mid := w.cell_center(cell.x, cell.y) + w.veg_offset(cell.x, cell.y)
						var stage := w.cell_stage(cell.x, cell.y)
						var throws := 0
						while w.cell_stage(cell.x, cell.y) == stage and throws < 12:
							throws += 1
							await _throw(v)
						_check(aim == mid and w.cell_stage(cell.x, cell.y) > stage,
							"%s touched at %.0f° to the nose: aimed at it, down a stage in %d" % [what, rad_to_deg(absf(angle_difference(v.heading, atan2(mid.x - v.x, mid.y - v.z)))), throws])
						done = true
						break
					if done:
						break
				game.queue_free()
				await process_frame
				if done:
					break
			_check(done, "%s: found one to drive into (%.0f°)" % [what, rad_to_deg(turn)])
	await _rules(_map_entry("2player_l1_rfmap101"))
	await _tent(entries)
	_finish()


func _rules(entry: Dictionary) -> void:
	_start(entry)
	var w := game.world
	var v := _jeep(seat)
	var cell := Vector2i(-1, -1)
	for i in MapWorld.ROWS * MapWorld.COLS:
		if w.solid_class(i % MapWorld.COLS, i / MapWorld.COLS) == "palm":
			cell = Vector2i(i % MapWorld.COLS, i / MapWorld.COLS)
			break
	var mid := w.cell_center(cell.x, cell.y) + w.veg_offset(cell.x, cell.y)

	# Facing it from 5 wu, untouched: no aim.
	v.x = mid.x
	v.z = mid.y - 5.0
	v.heading = 0.0
	var lo := INF
	var hi := -INF
	var left := INF
	var right := -INF
	for i in 2000:
		var to := _aim(v) - Vector2(v.x, v.z)
		lo = minf(lo, to.length())
		hi = maxf(hi, to.length())
		var off := rad_to_deg(atan2(to.x, to.y))
		left = minf(left, off)
		right = maxf(right, off)
	_check(absf(lo - 6.0) < 0.001 and absf(hi - 7.75) < 0.001 and absf(left + 22.5) < 0.01 and absf(right - 16.875) < 0.01,
		"nothing touched: %.2f–%.2f wu ahead, %.1f°…%.1f° off, past the palm in front of it" % [lo, hi, left, right])

	# Touched before, whichever way it faces now.
	v.touched_cell = cell
	v.heading = PI
	_check(_aim(v) == mid, "a touched palm 5 wu behind it")
	v.z = mid.y - RANGE + 0.01
	_check(_aim(v) == mid, "still at 7.64 wu")
	v.z = mid.y - RANGE - 0.01
	_check(_aim(v).distance_to(mid) > RANGE, "not at 7.66 wu")
	v.z = mid.y - 5.0

	# An enemy on the ground comes first; on the lift there is no vehicle yet.
	var foe := _jeep(game.seats[1])
	foe.x = v.x + 6.0
	foe.z = v.z
	_check(_aim(v) == Vector2(foe.x, foe.z), "an enemy in reach comes first")
	foe.rising = 1.0
	_check(_aim(v) == mid, "not one still on its lift")
	foe.rising = 0.0
	foe.x = v.x + 1.0
	foe.health = 0.0
	_check(_aim(v) == mid, "nor its wreck, untouched")
	v.others = [foe]
	v._can_move_to(v.x + 0.1, v.z)
	_check(v.touched_vehicle == foe and _aim(v) == Vector2(foe.x, foe.z), "its wreck once touched, nearer than the palm")
	foe.team = v.team
	_check(_aim(v) == mid, "never its own side's wreck")

	w.set_stage(cell.x, cell.y, MapWorld.Stage.DESTROYED)
	v.touched_vehicle = null
	_check(_aim(v).distance_to(Vector2(v.x, v.z)) < 7.76 and _aim(v) != mid, "a destroyed palm is forgotten")

	game.queue_free()
	await process_frame


## Too slow to crush it, a jeep is stopped by a tent, but its grenades don't take to it.
func _tent(entries: Array) -> void:
	for entry: Dictionary in entries:
		_start(entry)
		for i in MapWorld.ROWS * MapWorld.COLS:
			var cell := Vector2i(i % MapWorld.COLS, i / MapWorld.COLS)
			if not seat.has_pad or game.world.solid_class(cell.x, cell.y) != "tent":
				continue
			var v := _jeep(seat)
			var at := game.world.cell_box_center(cell.x, cell.y)
			_check(not v._can_move_to(at.x, at.y) and v.touched_cell.x < 0, "a tent stops a slow jeep and is not a touch")
			game.queue_free()
			await process_frame
			return
		game.queue_free()
		await process_frame
	_check(false, "a tent on some map")
