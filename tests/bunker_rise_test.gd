## Coming up out of the bunker and going back down (issue #43), on a map of our own so it runs without the original's
## files. The helicopter stands in the motor pool and rides the lift with its blades folded over the nose, spreads
## them on the pad (`sub_41D320`) before it spins them up, and after landing stops them along the body, whirrs and
## folds them again before the pad takes it down (`sub_41D730`, `sub_41D840`). The camera starts straight down over
## the pad from far off, closes in low on the lift as it rises, stays a while, then eases back out to the follow
## (`sub_437D80`, `sub_437DD0`, `sub_419C30`). A guest sees the host's blades as the host has them. The lift's
## scripts (`MotorPool.SCRIPTS`, run as `sub_40C1B0` does): each bay's hand-over tick, sounds and lift; in a match,
## for the upper row's tank PreRaise at full rate as the empty lift climbs to it from its rest at the lower row, then
## (both rows) PreRaise as the vehicle rolls on and Raise as the lift starts up, each at its script's tick; the pool
## black and its lift still down the shaft at the hand-over, the match fading in; the jeep's engine start on the pad.
## In the pool's cut each vehicle rolls along its own bay's floor onto the lift standing level with it (the lower row's
## jeep and ASV where the lift waits, the upper row's once it has climbed to them), then rides it up; the lift's
## hazard blocks keep inside its platform.
## The pool fades in from black and takes no pick until lit, on its 15th tick (`sub_40BC40`). Going down plays nothing
## and sinks the vehicle 0.3 px a tick (`sub_438040`, `sub_437EF0`); the match fades out from the 55th tick, the pool
## shows on the 69th (`sub_40C500`) with nothing rolling back into a bay, and fades in again.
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


## Each bay's lift script as `sub_40C1B0` runs it (`MotorPool.launch_plan`), worked out by hand from the scripts:
## [the tick the view hands over in, {tick: sound}].
const SCHEDULE := {
	"tank": [184, {1: "PRERAIS_CLIMB", 76: "PRERAIS", 147: "RAISE"}],
	"helicopter": [186, {1: "PRERAIS_CLIMB", 76: "PRERAIS", 149: "RAISE"}],
	"jeep": [146, {1: "PRERAIS", 71: "RAISE"}],
	"asv": [148, {1: "PRERAIS", 73: "RAISE"}],
}


func _plans() -> void:
	for kind in SCHEDULE:
		var p := MotorPool.launch_plan(kind)
		_check(p["ticks"] == SCHEDULE[kind][0] and p["sounds"] == SCHEDULE[kind][1],
			"%s: the script hands over at tick %d (expected %d), sounds %s" % [kind, p["ticks"], SCHEDULE[kind][0], p["sounds"]])
	# The tank: the empty lift reaches the upper row (72 px down) at 76, the tank rolls 35 px onto it by 145, the two
	# rise to 60 px by 170, and the fade (the lift going on up) is black at 184.
	var tank := MotorPool.launch_plan("tank")
	_check(tank["lift"][75] == 72.5 and tank["lift"][76] == 72.0 and tank["roll"][75] == 0.0 and tank["roll"][145] == -35.0
		and tank["lift"][146] == 72.0 and tank["lift"][170] == 59.5 and tank["level"][183] > 0.0 and tank["level"][184] == 0.0,
		"tank: climbs to 72 px by 76, rolls on by 145, rises to 60 px by 170 and fades out by 184")
	# The jeep: no climb, 35 px rolled by 70, up from 110 to 80 px by 130, black at 145, handed over at 146.
	var jeep := MotorPool.launch_plan("jeep")
	_check(jeep["lift"][70] == 110.0 and jeep["roll"][70] == -35.0 and jeep["lift"][130] == 80.0 and jeep["level"][144] > 0.0
		and jeep["level"][145] == 0.0 and jeep["lift"][146] == 72.5, "jeep: rolls on by 70, rises to 80 px by 130 and fades out by 145")


## Up the lift and back down, for a tank and a jeep, by what the seat is asked to hear and when, counted from the
## first sound (the script's first tick); and the views' fades.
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
		var pool := seat.view.pool
		var pool_fade := pool.get("_fade") as ColorRect
		_check(pool_fade.color.a > 0.8, "%s: the pool comes in from black (%.2f)" % [kind, pool_fade.color.a])
		var map_key := InputEventKey.new()
		map_key.physical_keycode = (seat.bindings["secondary"] as Array)[0]
		map_key.pressed = true
		var overlay := pool.get("_map_overlay") as Control
		game._unhandled_input(map_key)
		_check(not overlay.visible, "%s: nor the map before then" % kind)
		var lit_in := await _refused_until_lit(game, seat, kind)
		_check(lit_in == 15, "%s: the pool takes no pick until lit, on its 15th tick (%d)" % [kind, lit_in])
		await process_frame
		_check(pool_fade.color.a < 0.1, "%s: …by when it shows lit (%.2f)" % [kind, pool_fade.color.a])
		game._unhandled_input(map_key)
		var map_shown := overlay.visible
		game._unhandled_input(map_key)
		_check(map_shown and not overlay.visible, "%s: then the map comes and goes" % kind)
		game.pool_action(seat, "pick", Game.KINDS.find(kind))
		var plan := MotorPool.launch_plan(kind)
		var at := {}
		var first := -1
		var dark := 0.0
		var top := -INF
		var t := 0
		while seat.state == Game.State.LAUNCHING and t < 400:
			await physics_frame
			t += 1
			if ears.heard.size() > at.size() and first < 0:
				first = t
			for s in ears.heard.slice(at.size()):
				at[t - first + 1 + at.size() * 1000] = s  # two in one tick would share a key
			if seat.state == Game.State.LAUNCHING:  # the pool, still up
				dark = (pool.get("_fade") as ColorRect).color.a
				top = maxf(top, (pool.get("_lift") as Node3D).position.y)
		var sounds := {}
		for k in at:
			if at[k] != "JEEPSTAR":
				sounds[k % 1000 if k >= 1000 else k] = at[k]
		_check(sounds == plan["sounds"], "%s: the lift's sounds at the script's ticks (%s, expected %s)" % [kind, sounds, plan["sounds"]])
		_check(t - first + 1 == plan["ticks"], "%s: the vehicle is on the pad at the script's tick %d (at %d)" % [kind, plan["ticks"], t - first + 1])
		_check(dark > 0.9 and top < -2.0, "%s: by then the pool is black (%.2f) and its lift still well down the shaft (%.1f)" % [kind, dark, top])
		var view_fade := seat.view.get("_fade") as ColorRect
		_check(view_fade.color.a > 0.8, "%s: the match comes in from black (%.2f)" % [kind, view_fade.color.a])
		await _ticks(20)
		_check(view_fade.color.a == 0.0, "%s: …and is fully lit 15 ticks on (%.2f)" % [kind, view_fade.color.a])
		var on_pad := ears.heard.slice(ears.heard.rfind("RAISE") + 1)
		_check(seat.state == Game.State.DRIVING and ears.heard.count("RAISE") == 1 and on_pad.has("JEEPSTAR") == (kind == "jeep"),
			"%s: on the pad no second Raise%s (%s)" % [kind, "; the jeep's engine starts" if kind == "jeep" else "", on_pad])
		await _ticks(int(Vehicle.RISE_TIME * 60.0) + 10)
		var before := ears.heard.size()
		var v := seat.vehicle
		game._return_to_pool(seat)
		var ys: Array[float] = []
		var fade_at := -1
		var pool_at := -1
		var dark_then := 0.0
		for i in range(1, 80):
			await physics_frame
			if seat.state == Game.State.LOWERING:
				ys.append(v.position.y)
			if fade_at < 0 and seat.view.get("_dark"):
				fade_at = i
			if pool_at < 0 and seat.state == Game.State.POOL:
				pool_at = i
				dark_then = view_fade.color.a
				_check(pool.visible and (pool.get("_anim") as Dictionary).is_empty() and pool_fade.color.a > 0.8 and seat.pool_light == 0,
					"%s: the pool shows dark, nothing rolling back into a bay (alpha %.2f, light %d)" % [kind, pool_fade.color.a, seat.pool_light])
				break
		_check(not ears.heard.slice(before).has("PRERAIS") and not ears.heard.slice(before).has("RAISE"), "%s: going down plays no lift sound (%s)" % [kind, ears.heard.slice(before)])
		var step := (ys[0] - ys[50]) / 50.0
		_check(absf(step - 19660.0 / 65536.0 / MapWorld.PX_PER_WORLD) < 0.0005 and absf((ys[10] - ys[11]) - step) < 0.0005,
			"%s: it sinks a steady 0.3 px a tick (%.4f a tick)" % [kind, step * MapWorld.PX_PER_WORLD])
		_check(fade_at == Game.LOWER_FADE_TICK and pool_at == Game.LOWER_POOL_TICK and dark_then > 0.85,
			"%s: the match fades out from tick 55 and the pool shows on 69 (%d, %d; %.2f dark)" % [kind, fade_at, pool_at, dark_then])
		var again := await _refused_until_lit(game, seat, kind)
		_check(again == 15, "%s: back in the pool, no pick until it is lit again (%d)" % [kind, again])
		game.queue_free()
		await process_frame


## The pool's cut, a launch of each kind played a tick at a time (`MotorPool._animate`): until it is on the lift the
## vehicle stays on its own bay's floor; while it rolls the lift stands level with that floor; once on, it rides the
## lift, which ends well above the bay. And the lift's hazard blocks lie within its platform, the same each side.
func _pool_cut() -> void:
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	await process_frame
	var pool: MotorPool = game.seats[0].view.pool
	var lift := pool.get("_lift") as Node3D
	for kind: String in MotorPool.KINDS:
		var plan := MotorPool.launch_plan(kind)
		var bay: Vector2 = MotorPool.BAYS[kind]
		var lower: bool = kind in ["jeep", "asv"]
		_check(plan["floor"] == (MotorPool.REST_PX if lower else MotorPool.UPPER_PX), "%s: its floor is %.0f px down" % [kind, plan["floor"]])
		var v := (pool.get("_vehicles") as Dictionary)[kind] as Node3D
		pool.call("_reset_vehicles")
		pool.play_launch(kind)
		var off_floor := 0.0
		var lift_off := 0.0
		var off_lift := 0.0
		var rolled := 0
		var rode := 0
		for tick in int(plan["ticks"]):
			pool.call("_animate", 1.0 / 60.0)
			var out := absf(v.position.x)
			if out > 0.01:  # not yet on the lift
				off_floor = maxf(off_floor, absf(v.position.y - bay.y))
				if out < absf(bay.x) - 0.01:  # on its way
					rolled += 1
					lift_off = maxf(lift_off, absf(lift.position.y - bay.y))
			else:
				rode += 1
				off_lift = maxf(off_lift, absf(v.position.y - lift.position.y))
		_check(rolled > 60 and off_floor < 0.01, "%s: it rolls on along its own bay's floor (%d ticks, up to %.2f off it)" % [kind, rolled, off_floor])
		_check(lift_off < 0.01, "%s: the lift stands level with that floor as it rolls on (%.2f off)" % [kind, lift_off])
		# The upper row's ride is the shorter: 12 px of rise and the fade's 7 (the lower row's 30 and 7).
		_check(rode > 30 and off_lift < 0.01 and lift.position.y > bay.y + 2.0, "%s: then it rides the lift up (%d ticks, %.2f off it, %.1f up)" % [kind, rode, off_lift, lift.position.y - bay.y])
		pool.set("_anim", {})
		pool.call("_reset_vehicles")
	var half := MotorPool.LIFT_WIDTH * 0.5
	var block := (MotorPool.LIFT_WIDTH - MotorPool.LIFT_HAZARD_INSET * 2.0) / (MotorPool.LIFT_HAZARD_BLOCKS * 2 - 1)
	var west := MotorPool._lift_block_x(0) - block * 0.5
	var east := MotorPool._lift_block_x(MotorPool.LIFT_HAZARD_BLOCKS - 1) + block * 0.5
	_check(west > -half and east < half and is_equal_approx(west + half, half - east) and half < MotorPool.SHAFT_HALF,
		"the lift's hazard blocks lie within its platform, the same each side (%.2f to %.2f of ±%.2f)" % [west, east, half])
	game.queue_free()
	await process_frame


## Picks `kind` every tick until the pool would take one; at how many of its levels of light it refused (the ticks
## it had shown for before we looked count as refused), or 0 if a pick went through before it was lit.
func _refused_until_lit(game: Game, seat: Game.Seat, kind: String) -> int:
	var levels := {}
	for l in seat.pool_light / MotorPool.LIGHT_STEP:
		levels[l * MotorPool.LIGHT_STEP] = true
	while seat.pool_light < MotorPool.LIT:
		game.pool_action(seat, "pick", Game.KINDS.find(kind))
		if seat.state != Game.State.POOL:
			return 0
		levels[seat.pool_light] = true
		await physics_frame
	return levels.size()


func _initialize() -> void:
	_plans()
	await _lift_sounds()
	await _pool_cut()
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
