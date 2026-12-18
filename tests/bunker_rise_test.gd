## Coming up out of the bunker and going back down (issue #43), on a map of our own so it runs without the original's
## files. The helicopter stands in the motor pool and rides the lift with its blades folded over the nose, spreads
## them on the pad (`sub_41D320`) before it spins them up, and after landing stops them along the body, whirrs and
## folds them again before the pad takes it down (`sub_41D730`, `sub_41D840`). The camera starts straight down over
## the pad from far off, closes in low on the lift as it rises, stays a while, then eases back out to the follow
## (`sub_437D80`, `sub_437DD0`, `sub_419C30`). A guest sees the host's blades as the host has them. The lift's
## sounds (`sub_40B980`): for the upper row's tank, PreRaise at full rate as the empty lift climbs to it from its rest
## at the lower row, then (both rows) PreRaise as the vehicle rolls on, Raise as the lift starts up (not when the vehicle
## reaches the pad), the jeep's engine start on the pad; going down plays nothing (`sub_438040`).
##   Godot --headless --path . --fixed-fps 60 -s tests/bunker_rise_test.gd
extends "res://tests/test_base.gd"


func _arena() -> Dictionary:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	return {"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}


func _blade(rotor: Node3D, i: int) -> float:
	return (rotor.get_node("Blade%d" % i) as Node3D).rotation.y


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


## An `Audio` that only notes what it is asked to play (a headless run plays nothing).
class HeardAudio extends Audio:
	var heard: Array[String] = []

	func play(sound: String, _at: Variant = null) -> void:
		heard.append(sound)


## Up the lift and back down, for a tank and a jeep, by what the seat is asked to hear.
func _lift_sounds() -> void:
	for kind in ["tank", "jeep"]:
		var game := Game.new()
		var ears := HeardAudio.new()
		game.audio.free()  # the game's own, never in the tree
		game.audio = ears
		root.add_child(game)
		game.start(_arena(), Game.Mode.HOTSEAT)
		game.hazards.set_physics_process(false)
		await process_frame
		var seat: Game.Seat = game.seats[0]
		game.pool_action(seat, "pick", Game.KINDS.find(kind))
		var climb := int(round(MotorPool.climb_time(kind) * 60.0))
		_check(climb == (76 if kind == "tank" else 0), "%s: the empty lift climbs to it for %d ticks" % [kind, climb])
		if climb > 0:
			await _ticks(climb - 5)
			_check(ears.heard == ["PRERAIS_CLIMB"], "%s: PreRaise at full rate while the empty lift climbs to the upper row (%s)" % [kind, ears.heard])
			await _ticks(5)
		await _ticks(5)
		_check(ears.heard.slice(1 if climb > 0 else 0) == ["PRERAIS"], "%s: PreRaise as it rolls onto the lift (%s)" % [kind, ears.heard])
		await _ticks(int(MotorPool.ROLL_TIME * 60.0))
		_check(ears.heard.count("RAISE") == 1 and seat.state == Game.State.LAUNCHING, "%s: Raise as the lift starts up, still in the bunker" % kind)
		await _ticks(int((MotorPool.LAUNCH_TIME - MotorPool.ROLL_TIME) * 60.0) + 5)
		var on_pad := ears.heard.slice(ears.heard.rfind("RAISE") + 1)
		_check(seat.state == Game.State.DRIVING and ears.heard.count("RAISE") == 1 and on_pad.has("JEEPSTAR") == (kind == "jeep"),
			"%s: on the pad no second Raise%s (%s)" % [kind, "; the jeep's engine starts" if kind == "jeep" else "", on_pad])
		await _ticks(int(Vehicle.RISE_TIME * 60.0) + 10)
		var before := ears.heard.size()
		game._return_to_pool(seat)
		await _ticks(20)
		_check(not ears.heard.slice(before).has("PRERAIS") and not ears.heard.slice(before).has("RAISE"), "%s: going down plays no lift sound (%s)" % [kind, ears.heard.slice(before)])
		game.queue_free()
		await process_frame


func _initialize() -> void:
	await _lift_sounds()
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	await process_frame
	var seat: Game.Seat = game.seats[0]

	# In the motor pool: folded, and still.
	var stowed: Node3D = (seat.view.pool.get("_vehicles") as Dictionary)["helicopter"]
	var pool_rotor := stowed.get_node("Rotor") as Node3D
	var pool_turn := pool_rotor.rotation.y
	await _ticks(30)
	_check(is_equal_approx(_blade(pool_rotor, 1), _blade(pool_rotor, 0)), "in the motor pool the helicopter's blades are folded together")
	_check(pool_rotor.rotation.y == pool_turn, "and its rotor does not turn")

	# Up on the lift: folded, the camera straight down from far off.
	var cam: FollowCamera = seat.view.camera
	game.deploy(seat, "helicopter")
	var v := seat.vehicle
	var rotor := v.get("_rotor") as Node3D
	await process_frame
	_check(v.rotor_unfold == 0.0 and is_equal_approx(_blade(rotor, 1), _blade(rotor, 0)), "it comes up with the blades folded together")
	_check(is_equal_approx(_blade(rotor, 0), 0.0), "lying forward, over the nose")
	_check(cam.is_rising() and cam.rotation.x < deg_to_rad(-80.0), "the camera looks straight down at the pad (%.0f°)" % rad_to_deg(-cam.rotation.x))
	var start_reach := cam.position.distance_to(MapWorld.to_3d(v.x, v.z))
	_check(start_reach > cam.distance * 1.5, "from much further off than it follows (%.0f against %.0f)" % [start_reach, cam.distance])
	await _ticks(int(Vehicle.RISE_TIME * 60.0) - 2)
	_check(v.rising > 0.0 and v.rotor_unfold == 0.0, "still folded while the lift rises")
	var low_reach := cam.position.distance_to(MapWorld.to_3d(v.x, v.z))
	_check(low_reach < start_reach * 0.6 and cam.rotation.x > deg_to_rad(-70.0), "by the top the camera has closed in and dropped (%.0f, %.0f°)" % [low_reach, rad_to_deg(-cam.rotation.x)])

	# On the pad: the blades spread, then spin.
	await _ticks(2 + int(Vehicle.HELI_UNFOLD_SEC * 30.0))
	_check(v.rising == 0.0 and v.rotor_unfold > 0.3 and v.rotor_unfold < 0.7, "halfway through the unfold (%.2f)" % v.rotor_unfold)
	_check(absf(angle_difference(_blade(rotor, 1), -PI * v.rotor_unfold)) < 0.05, "the second blade swings round clockwise (%.2f)" % _blade(rotor, 1))
	_check(v.rotor_pitch() < 0.4, "the rotor waits for the blades (pitch %.2f)" % v.rotor_pitch())
	await _ticks(int(Vehicle.HELI_UNFOLD_SEC * 30.0) + 45)
	_check(v.rotor_unfold == 1.0 and absf(angle_difference(_blade(rotor, 1), PI)) < 0.01, "then they lie opposite")
	_check(v.rotor_pitch() > 0.4, "and spin up")
	_check(cam.is_rising(), "the camera stays on it a while (180 ticks for a helicopter)")
	await _ticks(400)
	_check(not cam.is_rising(), "then hands back to the follow")
	_check(absf(cam.rotation.x + deg_to_rad(cam.pitch_deg)) < 0.02, "at its resting pitch")

	# What a guest gets: the fold and the turn.
	var state := v.get_state()
	_check(state.has("uf") and state.has("ra"), "the snapshot carries the rotor's fold and turn")
	var shown := Vehicle.new()
	game.add_child(shown)
	shown.setup("helicopter", seat.team, game.world, game.vehicle_stats["helicopter"], seat.pad)
	state["uf"] = 0.25
	state["ra"] = 1.0
	state["rs"] = 0.0
	shown.apply_state(state, 1.0 / 60.0)
	var shown_rotor := shown.get("_rotor") as Node3D
	_check(absf(angle_difference(_blade(shown_rotor, 1), -PI * 0.25)) < 0.01 and is_equal_approx(shown_rotor.rotation.y, 1.0),
		"a guest shows the blades as the host has them")
	shown.queue_free()

	# Landing: stop along the body, whirr, fold, and only then go down.
	await _ticks(int(Vehicle.HELI_TAKEOFF_GROUND_SEC * 60.0))
	while v.altitude < Vehicle.HELI_CRUISE_ALTITUDE:
		await physics_frame
	var servo := [-1.0]
	v.sfx.connect(func(n: String, _at: Vector3) -> void:
		if n == "SERVO" and servo[0] < 0.0:
			servo[0] = v.get("_rotor_angle"))
	v.begin_landing(seat.pad)
	var folding_seen := false
	var down_early := false
	var speed := 4.0
	var speed_at_stop := -1.0
	for i in 900:
		await physics_frame
		if servo[0] >= 0.0 and speed_at_stop < 0.0:
			speed_at_stop = speed
		speed = v.get("_rotor_speed")
		if v.rotor_unfold > 0.0 and v.rotor_unfold < 1.0:
			folding_seen = true
			if seat.state != Game.State.DRIVING:
				down_early = true
		if seat.state != Game.State.DRIVING:
			break
	_check(servo[0] == 0.0, "the blades stop along the body, with the servo's whirr")
	_check(speed_at_stop == 0.5, "having slowed to half a 64th of a turn a tick first (%.2f)" % speed_at_stop)
	_check(folding_seen and not down_early, "and fold before the pad goes down")
	_check(seat.state == Game.State.LOWERING and v.rotor_unfold == 0.0, "it goes down folded")

	game.queue_free()
	await process_frame
	_finish()
