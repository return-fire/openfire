## Online, the joining player's own vehicle (`Game._predict_own`): a host and a guest in this one process, on open
## sand, joined over a line with a 150 ms round trip, 25 ms of jitter and 2 % loss (`Game.net_lag_ms`), each kind of
## vehicle in turn.
## - Coming up out of the bunker, the guest's camera frames the lift, and a helicopter's blades come up folded and
##   spread, as on the host's screen (`bunker_rise_test`).
## - The vehicle moves on the guest's screen within two ticks of the key going down, not a round trip later (which is
##   what it does with the prediction off: that is checked too, so the test can tell the two apart).
## - Driving and turning, the host's corrections stay small: the guest's copy and the host's do the same thing.
## - Once the keys are let go, the guest has the vehicle where the host has it.
## - The host's own picture of the guest's vehicle follows the same inputs.
## - The host's vehicle, which the guest only draws from snapshots that come every other tick: it moves every tick on
##   the guest's screen, not every other one.
## - The line goes dead for two seconds with the throttle down: neither side drives on alone (the guest's vehicle
##   stops where the host last had it, the host's copy rolls to a stop), and when the line is back the two agree
##   again and the guest drives ahead as before.
## - The host's follow camera pick (Open Fire's or the original's) goes for the guest's view too, and changes with it.
## - A gun tower shot down on the host: 40 ticks later the gate it held falls, then the next gate, then the wall after
##   them breaks; the guest, told of each stage change over the line, runs the same records and ends with the same map.
## - The guest's jeep goes down the lift on the host: the guest's view fades to black from about the 55th tick, as the
##   host's would (`Game.LOWER_FADE_TICK`), then its motor pool comes in from black and lights (`MotorPool.is_lit`).
##   Up and down, the guest's own pad shows the lift as the host's does (`Game._update_hatch`): the deck level under
##   its jeep and the hatch's halves slid aside for it on every tick, the pad shut with no deck in between and after.
##   Godot --headless --path . --fixed-fps 60 -s tests/guest_prediction_test.gd
extends "res://tests/test_base.gd"

const PORT := 24697
## One way, in milliseconds: a round trip of 150.
const LAG := 75.0
const JITTER := 25.0
const LOSS := 2.0

var _host: Game
var _guest: Game
var _sides: Array[Node] = []
## What the guest "holds down" this tick.
var _keys := {}


func _initialize() -> void:
	verbose = false
	seed(1996)
	await process_frame  # the root is in the tree from here on: the two sides need their paths
	for kind in ["tank", "jeep", "asv", "helicopter"]:
		await _drive(kind, true)
	await _drive("tank", false)
	await _watch_host()
	await _silence()
	await _camera()
	await _walls()
	await _going_down()
	await _lost()
	_finish()


func _going_down() -> void:
	if not await _join():
		_check(false, "host and guest link up (going down)")
		return
	var seat_h := _host.seats[1]
	var seat_g := _guest.seats[1]
	_keys = {}
	_host.turrets._turrets.clear()
	_host.troops.set_physics_process(false)
	_host.hazards.set_physics_process(false)
	_host.deploy(seat_h, "jeep")
	var cell := _guest.world.cell_at(seat_g.pad.x, seat_g.pad.y)
	var pad: Dictionary = (_guest.terrain.get("_pads") as Dictionary)[_guest.world.idx(cell.x, cell.y)]
	var up := 0
	var up_shown := 0
	var waited := 0
	while waited < 60 * 10 and not (seat_g.vehicle and seat_g.state == Game.State.DRIVING and seat_g.vehicle.rising <= 0.0
			and seat_h.vehicle.rising <= 0.0):
		await physics_frame
		waited += 1
		if seat_g.vehicle and seat_g.vehicle.rising > 0.0:
			up += 1
			up_shown += int(_on_lift_deck(pad, seat_g.vehicle))
	if seat_g.vehicle == null:
		_check(false, "going down: the guest has its jeep")
		await _leave()
		return
	_check(up > 60 and up_shown == up, "coming up: the guest's pad has the deck under its jeep and the hatch aside for it on every tick (%d of %d)" % [up_shown, up])
	_check(_pad_shut(pad), "coming up: once up, the guest's pad is the shut hatch, no deck")
	var down := 0
	var down_shown := 0
	_host._return_to_pool(seat_h)
	var dark_at := -1
	var pool_at := -1
	var pool_dark := 0.0
	var lit_at_once := true
	var pool := seat_g.view.pool
	for i in range(1, 160):
		await physics_frame
		if is_instance_valid(seat_g.vehicle) and seat_g.vehicle.lowering > 0.0:
			down += 1
			down_shown += int(_on_lift_deck(pad, seat_g.vehicle))
		if dark_at < 0 and seat_g.view.get("_dark"):
			dark_at = i
		if pool_at < 0 and pool.visible:
			pool_at = i
			pool_dark = (pool.get("_fade") as ColorRect).color.a
			lit_at_once = pool.is_lit()
		if pool_at > 0 and i >= pool_at + 20:
			break
	_check(dark_at >= Game.LOWER_FADE_TICK and dark_at <= Game.LOWER_FADE_TICK + 6 and pool_at > dark_at,
		"going down: the guest's view fades out from tick %d (at %d), then its pool shows (at %d)" % [Game.LOWER_FADE_TICK, dark_at, pool_at])
	_check(pool_dark > 0.8 and not lit_at_once and pool.is_lit(), "going down: the guest's pool comes in from black (%.2f) and lights" % pool_dark)
	_check(down > 40 and down_shown == down, "going down: the guest's pad has the deck under its jeep and the hatch aside for it on every tick (%d of %d)" % [down_shown, down])
	_check(_pad_shut(pad), "going down: with the jeep in the pool, the guest's pad is the shut hatch, no deck")
	await _leave()


## The pad's deck is level under `v` on the lift, and its hatch's halves stand as far aside as `v` has them.
func _on_lift_deck(pad: Dictionary, v: Vehicle) -> bool:
	var deck := pad["deck"] as Node3D
	var west := (pad["doors"] as Array)[0] as Node3D
	var aside := ((pad["pos"] as Vector3).x - west.position.x - Models.SHAFT_HALF * 0.5) * MapWorld.PX_PER_WORLD
	return deck.visible and absf(deck.position.y - 0.2 - v.position.y) < 0.0001 and absf(aside - v.hatch_slide_px()) < 0.001


func _pad_shut(pad: Dictionary) -> bool:
	var west := (pad["doors"] as Array)[0] as Node3D
	return not (pad["deck"] as Node3D).visible and west.visible and absf((pad["pos"] as Vector3).x - west.position.x - Models.SHAFT_HALF * 0.5) < 0.0001


## Two seconds with nothing getting through either way, the guest's throttle held down all the while.
func _silence() -> void:
	Game.net_lag_ms = LAG
	Game.net_jitter_ms = JITTER
	Game.net_loss = LOSS
	if not await _join():
		_check(false, "the dead line: the two sides link")
		return
	var seat_h := _host.seats[1]
	var seat_g := _guest.seats[1]
	_keys = {}
	_host.turrets._turrets.clear()
	_host.troops.set_physics_process(false)
	_host.hazards.set_physics_process(false)
	_host.deploy(seat_h, "tank")
	var waited := 0
	while waited < 60 * 20 and not (seat_g.vehicle and seat_g.state == Game.State.DRIVING and seat_g.vehicle.rising <= 0.0 and seat_g.vehicle.leaving == 0):
		await physics_frame
		waited += 1
	if seat_g.vehicle == null:
		_check(false, "the dead line: the guest has its tank")
		await _leave()
		return
	var v := seat_g.vehicle
	var hv := seat_h.vehicle
	_keys = {"throttle": 1.0, "steer": 0.3, "turret": 0.0, "strafe": 0.0}
	for i in 60:
		await physics_frame
	_check(v.predicting and v.horizontal_speed > 2.0, "the dead line: the guest is driving its tank ahead before it")
	Game.net_loss = 100.0
	var at := Vector3.ZERO
	var host_at := Vector2.ZERO
	for i in 120:
		await physics_frame
		if i == 89:
			at = v.position
			host_at = Vector2(hv.x, hv.z)
	var crept := v.position.distance_to(at)
	_check(not v.predicting and crept < 0.05, "the dead line: the guest's tank has stopped (moved %.3f wu in its last half second)" % crept)
	var rolled := Vector2(hv.x, hv.z).distance_to(host_at)
	_check(rolled < 0.05, "the dead line: the host's copy has rolled to a stop too (%.3f wu)" % rolled)
	Game.net_loss = LOSS
	var worst := 0.0
	var last := v.position
	for i in 120:
		await physics_frame
		worst = maxf(worst, v.position.distance_to(last))
		last = v.position
	_check(v.predicting and v.horizontal_speed > 2.0, "the line is back: the guest drives its tank ahead again")
	_keys = {"throttle": 0.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
	for i in 60 * 3:
		await physics_frame
	var apart := Vector2(v.x, v.z).distance_to(Vector2(hv.x, hv.z))
	_check(apart < 0.02, "the line is back: at rest the two agree (%.3f wu apart)" % apart)
	print("a line dead for 2 s: the guest's tank stopped, the host's rolled out; back on, its biggest step on screen was %.2f wu" % worst)
	await _leave()


## The host out in a helicopter, flown in a wide turn over the open map, seen from the guest: how evenly does it move
## there?
func _watch_host() -> void:
	Game.net_lag_ms = LAG
	Game.net_jitter_ms = JITTER
	Game.net_loss = LOSS
	if not await _join():
		_check(false, "watching the host: the two sides link")
		return
	_host.turrets._turrets.clear()
	_host.troops.set_physics_process(false)
	_host.hazards.set_physics_process(false)
	_host.input_source = func(_seat: Game.Seat) -> Dictionary: return {"throttle": 1.0, "steer": 0.15, "turret": 0.0, "strafe": 0.0}
	_host.deploy(_host.seats[0], "helicopter")
	var seat := _guest.seats[0]
	# Up and at speed for a second: the stretch watched is then a steady flight.
	var waited := 0
	var steady := 0
	while waited < 60 * 30 and steady < 60:
		await physics_frame
		waited += 1
		steady = steady + 1 if seat.vehicle and seat.vehicle.horizontal_speed > 5.0 else 0
	_check(steady >= 60, "the guest sees the host's helicopter fly off")
	if seat.vehicle == null:
		await _leave()
		return
	var v := seat.vehicle
	var last := Vector2(v.x, v.z)
	var steps := PackedFloat32Array()
	for i in 180:
		await physics_frame
		if seat.vehicle != v:
			break
		var now := Vector2(v.x, v.z)
		if v.horizontal_speed > 5.0:
			steps.append(now.distance_to(last))
		last = now
	var sorted := steps.duplicate()
	sorted.sort()
	var middle: float = sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	var still := 0
	var leaps := 0
	for d in steps:
		if d < middle * 0.25:
			still += 1
		elif d > middle * 2.5:
			leaps += 1
	_check(steps.size() > 60, "the host's helicopter was watched at speed (%d ticks)" % steps.size())
	_check(still * 10 < steps.size(), "it moves every tick on the guest's screen (stood still on %d of %d)" % [still, steps.size()])
	_check(leaps * 10 < steps.size(), "and doesn't leap to catch up (%d of %d)" % [leaps, steps.size()])
	print("the host's helicopter on the guest's screen: %.3f wu a tick; stood still %d and leapt %d of %d ticks" % [middle, still, leaps, steps.size()])
	await _leave()


## A match on a generated map with the guest out in `kind`, the keys worked through a set drive.
func _drive(kind: String, predict: bool) -> void:
	Game.predict_guest = predict
	Game.net_lag_ms = LAG
	Game.net_jitter_ms = JITTER
	Game.net_loss = LOSS
	if not await _join():
		_check(false, "%s: the two sides link" % kind)
		return
	var what := "%s%s" % [kind, "" if predict else ", prediction off"]
	var seat_h := _host.seats[1]
	var seat_g := _guest.seats[1]
	_keys = {}
	# No turrets, troops or drones: only the driving is looked at.
	_host.turrets._turrets.clear()
	_host.troops.set_physics_process(false)
	_host.hazards.set_physics_process(false)
	_host.deploy(seat_h, kind)
	# Up the lift and off the pad (a helicopter: and up to its height), until the guest has the controls. On the way the guest's camera
	# frames the lift as the host's does, and a helicopter's blades come up folded and spread (`bunker_rise_test`).
	var waited := 0
	var framed := false
	var folded := false
	while waited < 60 * 20 and not (seat_g.vehicle and seat_g.state == Game.State.DRIVING and seat_g.vehicle.rising <= 0.0
			and seat_g.vehicle.leaving == 0 and (kind != "helicopter" or seat_g.vehicle.altitude >= Vehicle.HELI_CRUISE_ALTITUDE)):
		await physics_frame
		waited += 1
		if seat_g.vehicle and seat_g.vehicle.rising > 0.0:
			framed = framed or seat_g.view.camera.is_rising()
			folded = folded or seat_g.vehicle.rotor_unfold == 0.0
	_check(seat_g.vehicle != null, "%s: the guest has its vehicle" % what)
	if seat_g.vehicle == null:
		await _leave()
		return
	_check(framed, "%s: the guest's camera frames its vehicle coming up" % what)
	if kind == "helicopter":
		var blade := seat_g.vehicle._rotor.get_node("Blade1") as Node3D
		_check(folded and seat_g.vehicle.rotor_unfold == 1.0 and is_equal_approx(absf(blade.rotation.y), PI),
			"%s: the guest sees its blades come up folded and spread (blade %.2f)" % [what, blade.rotation.y])
	for i in 40:  # let the lift's own push die out
		await physics_frame
	var v := seat_g.vehicle
	_check(v.predicting == predict, "%s: the guest %s its own vehicle" % [what, "drives" if predict else "only draws"])
	# The key goes down: how many ticks until the guest's own vehicle has moved?
	var from := Vector2(v.x, v.z)
	var heading_from := v.heading
	_keys = {"throttle": 1.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
	var answered := -1
	for i in 40:
		await physics_frame
		if answered < 0 and Vector2(v.x, v.z).distance_to(from) > 0.001:
			answered = i + 1
	if predict:
		_check(answered >= 1 and answered <= 2, "%s: moves within two ticks of the key (%d)" % [what, answered])
	else:
		_check(answered > 6, "%s: moves only after the round trip (%d ticks)" % [what, answered])
	# A drive: straight, a turn each way, straight again. The corrections it takes on the way.
	var worst := 0.0
	var sum := 0.0
	var ticks := 0
	var replayed := 0
	var plan := [[50, 1.0, 0.0], [45, 1.0, 1.0], [30, 1.0, 0.0], [45, 1.0, -1.0], [40, 1.0, 0.0]]
	for leg in plan:
		_keys = {"throttle": leg[1], "steer": leg[2], "turret": 0.0, "strafe": 0.0}
		for i in int(leg[0]):
			await physics_frame
			worst = maxf(worst, _guest.last_correction)
			sum += _guest.last_correction
			replayed = maxi(replayed, _guest.last_replayed)
			ticks += 1
	var far := Vector2(v.x, v.z).distance_to(from)
	_check(far > 6.0 and absf(angle_difference(heading_from, v.heading)) < 3.2, "%s: it drove (%.1f wu)" % [what, far])
	if predict:
		_check(replayed >= 6 and replayed <= 20, "%s: the unanswered inputs are a round trip's worth (%d at most)" % [what, replayed])
		_check(worst < 1.0, "%s: no correction on the way is over 1 wu (worst %.2f)" % [what, worst])
		_check(sum / ticks < 0.03, "%s: the corrections are small (%.3f wu a tick)" % [what, sum / ticks])
	# Keys up: once it has rolled out and the line has caught up, both sides have it in the same place.
	_keys = {"throttle": 0.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
	for i in 60 * 4:
		await physics_frame
	var hv := seat_h.vehicle
	if hv != null:
		var apart := Vector2(v.x, v.z).distance_to(Vector2(hv.x, hv.z))
		# A hovering helicopter wanders (the host's dice), so its two copies are a snapshot apart, not at rest.
		var close := 0.6 if kind == "helicopter" else 0.02
		_check(apart < close and absf(angle_difference(v.heading, hv.heading)) < 0.02,
			"%s: at rest, the guest has it where the host has it (%.3f wu apart)" % [what, apart])
		_check(Vector2(hv.x, hv.z).distance_to(from) > 6.0, "%s: the host saw it drive too" % what)
		_check(v.net_offset.length() < 0.02, "%s: nothing left of the corrections' easing" % what)
	print("%-28s answered in %2d ticks · corrections: worst %.3f wu, mean %.4f wu a tick · replayed up to %d inputs" % [
		what, answered, worst, sum / maxi(ticks, 1), replayed])
	await _leave()


## The host's follow camera pick goes for the guest's view, whatever the guest's own: one pick for both players, since
## Open Fire's camera is the easier.
func _camera() -> void:
	if not await _join():
		_check(false, "host and guest link up (camera)")
		return
	var cam: FollowCamera = null
	for seat in _guest.seats:
		if seat.view:
			cam = seat.view.camera
	FollowCamera.forced = FollowCamera.STYLE_ORIGINAL
	for i in 10:
		await physics_frame
	_check(cam != null and _guest.camera_style == FollowCamera.STYLE_ORIGINAL and cam.is_original(), "the host's pick of the original camera goes for the guest's view")
	FollowCamera.forced = FollowCamera.STYLE_OPEN_FIRE
	for i in 10:
		await physics_frame
	_check(cam != null and _guest.camera_style == FollowCamera.STYLE_OPEN_FIRE and not cam.is_original(), "and back to Open Fire's when the host changes it")
	# The guest's own pick (here Open Fire's) gives way to the host's.
	_guest.set_camera_style(FollowCamera.STYLE_ORIGINAL)
	for i in 3:
		await process_frame
	_check(cam != null and cam.is_original(), "the guest's view goes by the host's pick, not its own")
	FollowCamera.forced = ""
	await _leave()


## A tower holding a run of two gates with a wall after them, shot down on the host over a laggy line: the records
## run through `Game` (`MapWorld.tick` each physics tick) on both sides, and the two maps end alike.
func _walls() -> void:
	var tower := Vector2i(64, 40)
	var cells := {tower: 174, tower + Vector2i(1, 0): 191, tower + Vector2i(2, 0): 191, tower + Vector2i(3, 0): 192}
	if not await _join(cells):
		_check(false, "host and guest link up (walls)")
		return
	Game.net_lag_ms = LAG
	Game.net_jitter_ms = JITTER
	_host.troops.set_physics_process(false)
	_host.hazards.set_physics_process(false)
	var hw := _host.world
	while hw.cell_stage(tower.x, tower.y) != MapWorld.Stage.DESTROYED:
		hw.damage_cell(tower.x, tower.y, "shell")
	var gate := tower + Vector2i(1, 0)
	for i in 30:
		await physics_frame
	_check(hw.cell_stage(gate.x, gate.y) == MapWorld.Stage.INTACT, "half a second after the tower falls its gate still stands")
	for i in 20:
		await physics_frame
	_check(hw.cell_stage(gate.x, gate.y) == MapWorld.Stage.DESTROYED, "by 50 ticks it has fallen (the record waits 40)")
	for i in 120:
		await physics_frame
	var gw := _guest.world
	var wall := tower + Vector2i(3, 0)
	_check(hw.cell_stage(gate.x + 1, gate.y) == MapWorld.Stage.DESTROYED and hw.wall_ends[hw.idx(wall.x, wall.y)] == 1,
		"the next gate falls in turn and the wall after them loses its west end")
	_check(gw.stage == hw.stage and gw.wall_ends == hw.wall_ends, "the guest ends with the host's map (stages %s, wall ends %s)" % [gw.stage == hw.stage, gw.wall_ends == hw.wall_ends])
	await _leave()


## Host and guest games, each under a node with its own multiplayer, linked over this machine; `cells`: map bytes to
## set on the open sand.
## The guest's tank is shot: its camera looks down at the spot, then home to its own bunker at the skull screen.
func _lost() -> void:
	if not await _join():
		_check(false, "host and guest link up (lost)")
		return
	var seat_h := _host.seats[1]
	var seat_g := _guest.seats[1]
	_keys = {}
	_host.turrets._turrets.clear()
	_host.troops.set_physics_process(false)
	_host.hazards.set_physics_process(false)
	_host.deploy(seat_h, "tank")
	var waited := 0
	while waited < 60 * 10 and not (seat_g.vehicle and seat_g.state == Game.State.DRIVING and seat_g.vehicle.rising <= 0.0):
		await physics_frame
		waited += 1
	if seat_g.vehicle == null:
		_check(false, "lost: the guest has its tank")
		await _leave()
		return
	_keys = {"throttle": 1.0}
	for i in 120:
		await physics_frame
	var cam := seat_g.view.camera
	var at := MapWorld.to_3d(seat_g.vehicle.x, seat_g.vehicle.z)
	var pad := MapWorld.to_3d(seat_g.pad.x, seat_g.pad.y)
	seat_h.vehicle.take_damage(9999.0, true)
	var looked := -1
	var home := -1
	var near := false
	for i in range(1, 200):
		await physics_frame
		if looked < 0 and cam.is_leaving():
			looked = i
			near = Vector2(cam._leave_at.x - at.x, cam._leave_at.z - at.z).length() < 2.0
		if home < 0 and cam.is_leaving() and cam._leave_at.distance_to(pad) < 0.001:
			home = i
	_check(looked > 0 and looked < 12 and near and at.distance_to(pad) > 3.0, "lost: the guest's camera looks at where its tank was shot (from tick %d)" % looked)
	_check(home >= 114 and home <= 132, "lost: and home to its own bunker at the skull screen (tick %d)" % home)
	await _leave()


func _join(cells := {}) -> bool:
	# Open sand from edge to edge with a bunker each: nothing to drive into, so what is measured is the line and not
	# the map, and the test needs none of the original's files (it runs on GitHub too).
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	for c in cells:
		arena.set_tile(c.x, c.y, cells[c])
	var entry := {"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}
	for side in 2:
		var node := Node.new()
		node.name = "Host" if side == 0 else "Guest"
		root.add_child(node)
		_sides.append(node)
		var api := SceneMultiplayer.new()
		set_multiplayer(api, node.get_path())
		var peer := ENetMultiplayerPeer.new()
		var err := peer.create_server(PORT, 1) if side == 0 else peer.create_client("127.0.0.1", PORT)
		if err != OK:
			return false
		api.multiplayer_peer = peer
	var waited := 0
	while waited < 600 and (_sides[1].multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED
			or _sides[0].multiplayer.get_peers().is_empty()):
		await process_frame
		waited += 1
	if _sides[0].multiplayer.get_peers().is_empty():
		return false
	# The games go in linked and start at once, as `Main._start` does it.
	var games: Array[Game] = []
	for side in 2:
		var game := Game.new()
		game.name = "Game"
		game.names = ["Host", "Guest"]
		_sides[side].add_child(game)
		game.start(entry, Game.Mode.HOST if side == 0 else Game.Mode.CLIENT)
		games.append(game)
	_host = games[0]
	_guest = games[1]
	_guest.input_source = func(_seat: Game.Seat) -> Dictionary: return _keys.duplicate()
	_host.net_ready = true
	return true


func _leave() -> void:
	# The games first: one still ticking would send to a line already closed.
	_host.free()
	_guest.free()
	for node in _sides:
		node.multiplayer.multiplayer_peer.close()
		node.queue_free()
	_sides.clear()
	Game.net_lag_ms = 0.0
	Game.net_jitter_ms = 0.0
	Game.net_loss = 0.0
	Game.predict_guest = true
	for i in 10:
		await process_frame
