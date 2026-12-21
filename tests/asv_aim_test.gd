## The ASV's launcher is fixed: it points and fires where the hull does (`sub_41C1E0` only raises it, `sub_41BF70` fires
## along the heading), whatever the turret keys say; only the tank's turret turns (`sub_41BEB0`). So the computer turns
## the whole ASV to aim (and the helicopter's guns are as fixed): standing side on to an enemy tank in reach, it swings round and hits it.
##   Godot --headless --path . --fixed-fps 60 -s tests/asv_aim_test.gd
extends "res://tests/test_base.gd"

const DT := 1.0 / 60.0


func _initialize() -> void:
	seed(1)
	TileDb.ensure_loaded()
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.VS_CPU)
	game.set_physics_process(false)
	game.hazards.set_physics_process(false)
	game.troops.set_physics_process(false)
	await process_frame
	var w := game.world
	var me: Game.Seat = game.seats[0]
	var seat: Game.Seat = game.seats[1]

	game.deploy(me, "tank")
	game.deploy(seat, "asv")
	var tank := me.vehicle
	var asv := seat.vehicle
	for v: Vehicle in [tank, asv]:
		v.rising = 0.0
		v.leaving = 0
		v.heading = 0.0
	tank.x = w.cell_center(60, 64).x
	tank.z = w.cell_center(60, 64).y
	asv.x = tank.x + 12.0
	asv.z = tank.z
	for i in 30:
		tank.tick(DT, {"turret": 1.0})
		asv.tick(DT, {"turret": 1.0})
	_check(tank.turret_yaw > 0.5, "the turret keys turn the tank's turret (%.2f)" % tank.turret_yaw)
	var bore: Vector2 = asv.muzzle()["dir"]
	_check(asv.turret_yaw == 0.0 and bore.is_equal_approx(Vector2(0, 1)), "…and leave the ASV's launcher straight ahead (%.2f, %s)" % [asv.turret_yaw, bore])

	var heli := Vehicle.new()
	root.add_child(heli)
	heli.setup("helicopter", 0, w, game.vehicle_stats["helicopter"], Vector2(tank.x, tank.z + 40.0))
	heli.altitude = Vehicle.HELI_CRUISE_ALTITUDE
	heli.heading = 0.0
	for i in 30:
		heli.tick(DT, {"turret": 1.0})
	_check(heli.turret_yaw == 0.0, "…and the helicopter's guns too (%.2f)" % heli.turret_yaw)
	heli.queue_free()

	# The computer's ASV, side on to the tank, 12 wu off.
	var ai := seat.ai
	seat.state = Game.State.DRIVING
	seat.pad_armed = true
	ai.prepare()
	var hits := [0]
	tank.hit.connect(func(_d: float) -> void: hits[0] += 1)
	game.set_physics_process(true)
	for i in 60 * 6:
		await physics_frame
		tank.health = tank.max_health
	_check(asv.turret_yaw == 0.0 and absf(angle_difference(asv.heading, -PI / 2)) < 0.2, "the computer turns the whole ASV to its target (heading %.2f)" % asv.heading)
	_check(hits[0] > 0, "…and hits it (%d)" % hits[0])
	game.queue_free()
	await process_frame
	_finish()
