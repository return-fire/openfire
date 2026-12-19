## The console between the motor pool and the match, by numbers read live from the original in DxWnd (2026-12-19): its
## slot 4 (`sub_415360`, `sub_415440`) and the gauges (`sub_415550`, `sub_415720`, `sub_415F50`).
##   Godot --headless --path . --fixed-fps 60 -s tests/console_test.gd
extends "res://tests/test_base.gd"

## The tick of each bay's script its dashboard starts up in: the one the Raise sounds in.
const LAUNCH := {"tank": 147, "helicopter": 149, "jeep": 71, "asv": 73}


func _initialize() -> void:
	TileDb.ensure_loaded()
	for kind: String in LAUNCH:
		_check(MotorPool.launch_plan(kind)["launch"] == LAUNCH[kind], "%s: its dashboard starts up at tick %d" % [kind, LAUNCH[kind]])
	for kind: String in LAUNCH:
		await _up_and_down(kind)
	_finish()


func _up_and_down(kind: String) -> void:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.input_source = func(_seat: Game.Seat) -> Dictionary: return {}
	var seat: Game.Seat = game.seats[0]
	var view := seat.view
	var bar := view.bar
	for i in 20:
		await physics_frame
	seat.sel = Game.KINDS.find(kind)
	await _ticks(2)
	var st: Dictionary = game.vehicle_stats[kind]
	var rounds: Array = bar.screen.ammo.map(func(a: Array) -> int: return a[1])
	var expected := [int(st["primaryAmmoMax"])] + ([int(st["secondaryAmmoMax"])] if st.get("secondaryAmmoLabel") != null else [])
	_check(bar.screen.visible and bar.screen.kind == kind and bar.screen.left == int(seat.lives[kind]) and rounds == expected,
		"%s: the pool's screen shows it, %d left, rounds %s" % [kind, bar.screen.left, rounds])
	_check(not bar._plates.visible, "%s: no dashboard in the pool" % kind)
	var console := bar.get_global_rect()
	_check(not view.pool.get_global_rect().intersects(console) and not view._fade.get_global_rect().intersects(console),
		"%s: the pool and the fades leave the console alone" % kind)

	game.pool_action(seat, "pick", Game.KINDS.find(kind))
	var from := -1
	var top := -1
	var lit_early := 0
	var t := 0
	while t < 600 and not (seat.vehicle and seat.vehicle.rising <= 0.0):
		await physics_frame
		t += 1
		if from < 0 and bar._down < BottomBar.SLIDE_PX:
			from = t
		if top < 0 and bar._down == 0.0:
			top = t
		if seat.vehicle == null or seat.vehicle.rising > 0.0:
			lit_early += int(bar.radar.modulate.a > 0.0 or bar._shown["fuel"] > 0.0 or bar._beacon.state != "off")
	_check(absi(from - LAUNCH[kind]) <= 3, "%s: the dashboard starts up with the lift (tick %d)" % [kind, from])
	_check(absi(top - from - 68) <= 2, "%s: and takes 69 ticks to the top (%d)" % [kind, top - from])
	_check(lit_early <= 1, "%s: dark and empty until it is up (%d ticks lit)" % [kind, lit_early])
	var px: float = BottomBar.GAUGE_PX[kind]["fuel"]
	await _ticks(20)
	_check(bar.radar.modulate.a == 1.0 and absf(bar._shown["fuel"] - 0.6 * 20.0 / px) < 0.06, "%s: then the radar is on and the fuel fills 0.6 px a tick (%.2f)" % [kind, bar._shown["fuel"]])
	await _ticks(80)
	_check(absf(bar._shown["fuel"] - seat.vehicle.fuel / seat.vehicle.max_fuel) < 0.01 and bar._shown["ammo"] == 1.0, "%s: to the vehicle's own levels" % kind)

	game._enter_pool(seat, "")
	await _ticks(2)
	_check(bar.radar.modulate.a == 0.0 and bar._plates.visible, "%s: back in the pool the radar is dark, the dashboard on its way down" % kind)
	var down := 2
	while down < 120 and bar._plates.visible:
		await physics_frame
		down += 1
	_check(absi(down - 50) <= 3, "%s: out of sight in 50 ticks (%d)" % [kind, down])
	game.queue_free()
	await process_frame


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
