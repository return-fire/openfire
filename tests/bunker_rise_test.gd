## Coming up out of the bunker and going back down (issue #43), on a map of our own so it runs without the original's
## files. The helicopter stands in the motor pool and rides the lift with its blades folded over the nose, spreads
## them on the pad (`sub_41D320`) before it spins them up, and after landing stops them along the body, whirrs and
## folds them again before the pad takes it down (`sub_41D730`, `sub_41D840`). The camera starts straight down over
## the pad from far off, closes in low on the lift as it rises, stays a while, then eases back out to the follow
## (`sub_437D80`, `sub_437DD0`, `sub_419C30`). A guest sees the host's blades as the host has them. The lift's
## scripts (`MotorPool.SCRIPTS`, run as `sub_40C1B0` does): each bay's hand-over tick, sounds and lift; in a match,
## for the upper row's tank PreRaise at full rate as the empty lift climbs to it from its rest at the lower row, then
## (both rows) PreRaise as the vehicle rolls on and Raise as the lift starts up, each at its script's tick; the pool
## black and its lift still down the shaft at the hand-over, the match fading in; off the pad, the jeep's
## engine starting for 98 ticks first, the tank and the ASV at once and by themselves.
## In the pool's cut each vehicle rolls along its own bay's floor onto the lift standing level with it (the lower row's
## jeep and ASV where the lift waits, the upper row's once it has climbed to them), then rides it up; the lift's
## hazard blocks keep inside its platform.
## In the match the pad is the original's lift object: the hatch's two halves slide apart to the sides 0.3 px a tick
## (`sub_437940`), out of sight after the 60th; the deck, the hatch over again in one piece, carries the vehicle up
## from a tile down at 0.3 px a tick (`sub_437E20`, `sub_437E50`) and is the shut hatch the tick it is up, the 107th.
## Going down it sinks with the vehicle and the halves slide back in over it from the 10th tick, to shut on the 70th
## (`sub_438040`, `sub_437EF0`). The pad is not lit on the lift.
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
			sounds[k % 1000 if k >= 1000 else k] = at[k]
		_check(sounds == plan["sounds"], "%s: the lift's sounds at the script's ticks (%s, expected %s)" % [kind, sounds, plan["sounds"]])
		_check(t - first + 1 == plan["ticks"], "%s: the vehicle is on the pad at the script's tick %d (at %d)" % [kind, plan["ticks"], t - first + 1])
		_check(dark > 0.9 and top < -2.0, "%s: by then the pool is black (%.2f) and its lift still well down the shaft (%.1f)" % [kind, dark, top])
		var view_fade := seat.view.get("_fade") as ColorRect
		_check(view_fade.color.a > 0.8, "%s: the match comes in from black (%.2f)" % [kind, view_fade.color.a])
		await _ticks(20)
		_check(view_fade.color.a == 0.0, "%s: …and is fully lit 15 ticks on (%.2f)" % [kind, view_fade.color.a])
		var on_pad := ears.heard.slice(ears.heard.rfind("RAISE") + 1)
		_check(seat.state == Game.State.DRIVING and ears.heard.count("RAISE") == 1 and on_pad.is_empty(),
			"%s: on the lift no second Raise, nor an engine yet (%s)" % [kind, on_pad])
		await _ticks(Vehicle.RISE_TICKS + 10)
		_check(ears.heard.slice(ears.heard.rfind("RAISE") + 1).count("JEEPSTAR") == (1 if kind == "jeep" else 0),
			"%s: up, %s" % [kind, "its engine starts" if kind == "jeep" else "no start sound"])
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


## How far the pad's hatch halves stand apart from shut, in px each (−1 when the two differ), and whether they show.
func _hatch(pad: Dictionary) -> Dictionary:
	var doors: Array = pad["doors"]
	var shut := Models.SHAFT_HALF * 0.5
	var west := ((pad["pos"] as Vector3).x - (doors[0] as Node3D).position.x - shut) * MapWorld.PX_PER_WORLD
	var east := ((doors[1] as Node3D).position.x - (pad["pos"] as Vector3).x - shut) * MapWorld.PX_PER_WORLD
	var level := (doors[0] as Node3D).position.y == (doors[1] as Node3D).position.y and (doors[0] as Node3D).rotation == Vector3.ZERO
	return {
		"px": west if absf(west - east) < 0.0001 and level else -1.0,
		"shown": (doors[0] as Node3D).visible and (doors[1] as Node3D).visible,
		"hidden": not (doors[0] as Node3D).visible and not (doors[1] as Node3D).visible,
		"clipped": (doors[0] as MeshInstance3D).material_override == pad["clip"] and (doors[1] as MeshInstance3D).material_override == pad["clip"],
		"plain": (doors[0] as MeshInstance3D).material_override == null and (doors[1] as MeshInstance3D).material_override == null,
	}


## Whether `v` on the lift is cut to the gap between the hatch's halves, each `aside_px` from shut: that wide west
## to east and no wider than the opening, the opening north to south.
func _between_halves(v: Vehicle, aside_px: float) -> bool:
	var rect: Vector4 = (v.get("_lift_clip") as ShaderMaterial).get_shader_parameter("clip_rect")
	var gap := minf(aside_px / MapWorld.PX_PER_WORLD, Models.SHAFT_HALF)
	return rect.is_equal_approx(Vector4(v.position.x - gap, v.position.z - Models.SHAFT_HALF, v.position.x + gap, v.position.z + Models.SHAFT_HALF))


## The lift in a match (`Game._update_hatch`, `TerrainView.set_pad_lift`), against the original's lift object. At
## rest the pad is shut and shows no deck; the deck is the hatch's two halves in one piece. Up: the deck is level
## under the vehicle on every tick, from 32 px down at 19660 / 0x10000 px a tick (`sub_437E20`, `sub_437E50`), so up
## on the 107th; the halves slide apart that much a tick too (`sub_437B80` counts the ticks), shown only over the
## opening, and are out of sight after the 60th (`sub_437940`: while 19660 × the count is under 1179648); on the
## tick the lift is up the pad is the shut hatch again and the deck gone. Down: the deck is at the top with the
## halves out of sight on the first tick, sinks the same rate under the vehicle, and the halves come back on the
## 10th tick (the count runs down from 70, `sub_438040`), 3 px apart each on the 60th; shut, and no deck, once the
## vehicle is in the pool. The pad is not lit on the lift either way (nor does a fire button take a vehicle down
## before the lift is up), and the vehicle shows only between the halves, which the original draws over it
## (`Vehicle._sync_lift_clip`).
func _lift_deck() -> void:
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	await process_frame
	var seat: Game.Seat = game.seats[0]
	var cell := game.world.cell_at(seat.pad.x, seat.pad.y)
	var pad: Dictionary = (game.terrain.get("_pads") as Dictionary)[game.world.idx(cell.x, cell.y)]
	var deck := pad["deck"] as MeshInstance3D
	var rate := 19660.0 / 65536.0
	var at_rest := _hatch(pad)
	_check(not deck.visible and at_rest["shown"] and absf(at_rest["px"]) < 0.0001 and at_rest["plain"], "at rest the pad is shut and shows no deck")
	var halves := AABB()
	var faces := 0
	for side: float in [-1.0, 1.0]:
		var half := Models.pad_door(seat.team, side)
		var box := half.get_aabb()
		box.position.x += side * Models.SHAFT_HALF * 0.5
		halves = box if side < 0.0 else halves.merge(box)
		faces += half.get_faces().size()
	_check(deck.mesh.get_aabb().is_equal_approx(halves) and deck.mesh.get_faces().size() == faces and is_equal_approx(halves.size.x, Models.SHAFT_HALF * 2.0),
		"the deck is the hatch's two halves in one piece, the opening across (%s)" % deck.mesh.get_aabb())
	var rect: Vector4 = (pad["clip"] as ShaderMaterial).get_shader_parameter("clip_rect")
	var mid: Vector3 = pad["pos"]
	_check(rect.is_equal_approx(Vector4(mid.x - Models.SHAFT_HALF, mid.z - Models.SHAFT_HALF, mid.x + Models.SHAFT_HALF, mid.z + Models.SHAFT_HALF)),
		"a sliding half is cut to the opening (%s)" % rect)

	game.deploy(seat, "jeep")
	var v := seat.vehicle
	await physics_frame  # before the ride's first tick
	var ticks := 0
	var level := 0
	var on_rate := 0
	var slid := 0
	var last_seen := 0
	var lit := 0
	var between := 0
	var refused := false
	var first := {}
	while ticks < 200:
		await physics_frame
		if not is_instance_valid(v) or v.rising == 0.0:
			break
		ticks += 1
		var down_px := -v.position.y * MapWorld.PX_PER_WORLD
		var h := _hatch(pad)
		if ticks == 1:
			first = {"down": down_px, "px": h["px"], "shown": h["shown"]}
		if deck.visible and absf(deck.position.y - 0.2 - v.position.y) < 0.0001:
			level += 1
		if absf(down_px - (32.0 - ticks * rate)) < 0.001:
			on_rate += 1
		if absf(h["px"] - ticks * rate) < 0.001 and h["clipped"] and (h["shown"] if ticks <= 60 else h["hidden"]):
			slid += 1
		if h["shown"]:
			last_seen = ticks
		if pad["lit"]:
			lit += 1
		between += int(_between_halves(v, h["px"]))
		if ticks == 50:
			refused = not game._pad_request(seat, {"primary": true}) and seat.state == Game.State.DRIVING and v.lowering == 0.0
			seat.fire_held = false
	_check(is_instance_valid(v) and refused, "up: a fire button does not take the jeep back down before the lift is up")
	if not is_instance_valid(v):
		game.queue_free()
		await process_frame
		return
	_check(first.get("shown", false) and absf(first["px"] - rate) < 0.001 and absf(first["down"] - (32.0 - rate)) < 0.001,
		"up: at the hand-over the hatch is shut over the deck, a tile down (%.2f px apart, %.1f px down)" % [first.get("px", -1.0), first.get("down", -1.0)])
	_check(ticks == 106 and level == ticks and on_rate == ticks, "up: the deck is level under the jeep on every tick, 0.3 px a tick (%d and %d of %d)" % [level, on_rate, ticks])
	_check(slid == ticks and last_seen == 60, "up: the halves slide apart 0.3 px a tick, cut to the opening, in sight until the 60th tick (%d of %d, last %d)" % [slid, ticks, last_seen])
	_check(lit == 0, "up: the pad is not lit on the lift (%d ticks)" % lit)
	_check(between == ticks, "up: the jeep shows only between the halves, never past the opening (%d of %d)" % [between, ticks])
	var up := _hatch(pad)
	_check(v.rising == 0.0 and v.position.y == 0.0 and not deck.visible and up["shown"] and absf(up["px"]) < 0.0001 and up["plain"],
		"up: on the 107th tick the lift is up, the pad the shut hatch and the deck gone (%.2f px apart)" % up["px"])
	# Off the pad: 98 ticks standing while its engine starts, then half its top speed (`sub_41C370`, `sub_41C390`).
	var at := Vector2(v.x, v.z)
	var stood := 0
	lit = int(pad["lit"])
	refused = true
	game.input_source = func(_s: Game.Seat) -> Dictionary: return {"throttle": 1.0, "primary": stood % 10 == 5}
	while stood < 300:
		await physics_frame
		if Vector2(v.x, v.z) != at:
			break
		stood += 1
		lit += int(pad["lit"])
		refused = refused and seat.state == Game.State.DRIVING and v.engine_on() == (stood >= 98)
	game.input_source = Callable()
	_check(stood == 98 and v.drive_speed >= v.move_speed / 2.0, "up: the jeep stands 98 ticks, then rolls off at half its top speed (%d, %.1f wu/s)" % [stood, v.drive_speed])
	_check(refused and lit == 0, "up: until then no controls, no pad light (%d ticks), its engine's loop from the last of them" % lit)

	await _ticks(30)
	game._return_to_pool(seat)
	ticks = 0
	level = 0
	on_rate = 0
	slid = 0
	lit = 0
	between = 0
	var first_seen := 0
	var at_60 := -1.0
	while ticks < 200:
		await physics_frame
		if seat.state != Game.State.LOWERING:
			break
		ticks += 1
		var down_px := -v.position.y * MapWorld.PX_PER_WORLD
		var h := _hatch(pad)
		if deck.visible and absf(deck.position.y - 0.2 - v.position.y) < 0.0001:
			level += 1
		if ticks == seat.lower_tick and absf(down_px - ticks * rate) < 0.001:
			on_rate += 1
		if absf(h["px"] - (70 - ticks) * rate) < 0.001 and h["clipped"] and (h["shown"] if ticks >= 10 else h["hidden"]):
			slid += 1
		if h["shown"] and first_seen == 0:
			first_seen = ticks
		if ticks == 60:
			at_60 = h["px"]
		if pad["lit"]:
			lit += 1
		between += int(_between_halves(v, h["px"]))
	_check(ticks == Game.LOWER_POOL_TICK - 1 and level == ticks and on_rate == ticks, "down: the deck is level under the jeep on every tick, 0.3 px a tick (%d and %d of %d)" % [level, on_rate, ticks])
	_check(slid == ticks and first_seen == 10, "down: the halves are out of sight until the 10th tick, then slide in 0.3 px a tick (%d of %d, first %d)" % [slid, ticks, first_seen])
	_check(absf(at_60 - 3.0) < 0.001, "down: 3 px apart each on the 60th tick (%.2f)" % at_60)
	_check(lit == 0, "down: the pad is not lit on the lift (%d ticks)" % lit)
	_check(between == ticks, "down: the jeep shows only between the halves, never past the opening (%d of %d)" % [between, ticks])
	var below := _hatch(pad)
	_check(not deck.visible and below["shown"] and absf(below["px"]) < 0.0001 and below["plain"], "down: the pad is shut and the deck gone once the vehicle is in the pool")
	game.queue_free()
	await process_frame


## The tank and the ASV don't wait on the pad: made by the lift, they drive straight on at full throttle for 15 ticks
## whatever is pressed (`sub_41BE80`, `sub_41C1B0`), then answer.
func _roll_off(kind: String) -> void:
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	var keys := {"throttle": -1.0, "steer": 1.0, "primary": true}
	game.input_source = func(_s: Game.Seat) -> Dictionary: return keys
	await process_frame
	var seat: Game.Seat = game.seats[0]
	game.deploy(seat, kind)
	var v := seat.vehicle
	var fired := [0]
	v.fired.connect(func(_s: Dictionary) -> void: fired[0] += 1)
	var facing := v.heading
	await physics_frame
	var waited := 0
	while waited < 200 and v.drive_speed == 0.0:
		await physics_frame
		waited += 1
	var on := 1
	var speed := v.drive_speed
	var rising := true
	for i in 30:
		await physics_frame
		if v.drive_speed <= speed and not is_equal_approx(v.drive_speed, v.move_speed):
			break
		rising = rising and v.heading == facing and fired[0] == 0 and seat.state == Game.State.DRIVING
		speed = v.drive_speed
		on += 1
	_check(waited == 108 and on == 15 and rising, "%s: off by itself on the 108th tick, straight on for 15 whatever is pressed (%d, %d)" % [kind, waited, on])
	game.queue_free()
	await process_frame


## Left alone, the tank rolls off as logged live in DxWnd (2026-12-19): 0.75 px a tick after 15 ticks, then coasting to a
## stand 16.87 px from the middle of the pad, 45 ticks after the lift is up.
func _coast_off() -> void:
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.input_source = func(_s: Game.Seat) -> Dictionary: return {}
	await process_frame
	var seat: Game.Seat = game.seats[0]
	game.deploy(seat, "tank")
	var v := seat.vehicle
	while v.rising > 0.0:
		await physics_frame
	var from := Vector2(v.x, v.z)
	var fastest := 0.0
	var ticks := 0
	while ticks == 0 or (v.drive_speed > 0.0 and ticks < 100):
		await physics_frame
		ticks += 1
		fastest = maxf(fastest, v.drive_speed / Vehicle.PX_PER_TICK)
	var off := Vector2(v.x, v.z).distance_to(from) * MapWorld.PX_PER_WORLD
	_check(ticks == 45 and absf(fastest - 0.75) < 0.01 and absf(off - 16.87) < 0.1, "the tank left alone rolls off as logged: %.2f px a tick, %.2f px, still on the %dth tick" % [fastest, off, ticks])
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
	await _lift_deck()
	await _roll_off("tank")
	await _roll_off("asv")
	await _coast_off()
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
	await _ticks(Vehicle.RISE_TICKS - 2)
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
