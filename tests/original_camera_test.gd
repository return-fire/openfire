## The original's follow camera (`OriginalCamera`; Configure → Screen → Camera, `--camera=original`), on a map of our
## own so it runs without the original's files. First the camera by itself, against what the web remake logged live in
## DxWnd (the distance and pitch ramps, about 1.6 s out to the far framing, the lift's ease, the 30-tick speed latch),
## then what is read from the code only: a reversing or speeding-up vehicle keeps the framing it had, an enemy drone or
## helicopter near tips the pitch to 70°, and the view trails a moving vehicle by speed² / brake. Then in a two-player
## match: the lift rise, the lens and framing at rest, pulling back and tilting at speed, the flag look, and switching
## back to Open Fire's camera mid-match; each kind's far framing; and the Camera chips in Configure → Screen, from the
## menus and over a match under way.
##   Godot --headless --path . --fixed-fps 60 -s tests/original_camera_test.gd
extends "res://tests/test_base.gd"

var _keys := {"throttle": 0.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}


func _initialize() -> void:
	_axes()
	_latch()
	_trail()
	await _match()
	await _down_the_lift()
	await _lost()
	await _lost_smoothly()
	_home_from_far()
	await _home_gently()
	await _far_framings()
	await _menu()
	_finish()


func _near(a: Array, b: Array, slack: float) -> bool:
	for i in a.size():
		if absf(float(a[i]) - float(b[i])) > slack:
			return false
	return a.size() == b.size()


func _axes() -> void:
	var d := Vector2.ZERO
	var p := Vector2(32.0, 0.0)
	var seen_d: Array = []
	var seen_p: Array = []
	for i in 6:
		d = OriginalCamera.step_axis(d, 100.0, OriginalCamera.DISTANCE_RATE, 1.0)
		p = OriginalCamera.step_axis(p, 50.0, OriginalCamera.PITCH_RATE, 1.0)
		seen_d.append(d.x)
		seen_p.append(p.x)
	_check(_near(seen_d, [0.05, 0.15, 0.30, 0.50, 0.75, 1.05], 0.006), "the distance eases out as logged live (%s)" % [seen_d])
	_check(_near(seen_p, [32.0096, 32.0296, 32.0596, 32.0995, 32.1495, 32.2095], 0.002), "the pitch tilts up as logged live (%s)" % [seen_p])

	d = Vector2.ZERO
	p = Vector2(32.0, 0.0)
	var ticks := 0
	while ticks < 400 and (floorf(p.x) != 50.0 or floorf(d.x) != 100.0):
		d = OriginalCamera.step_axis(d, 100.0, OriginalCamera.DISTANCE_RATE, 1.0)
		p = OriginalCamera.step_axis(p, 50.0, OriginalCamera.PITCH_RATE, 1.0)
		ticks += 1
	_check(ticks / 60.0 > 1.3 and ticks / 60.0 < 1.9, "out to the far framing in %.2f s (logged about 1.6)" % (ticks / 60.0))

	p = Vector2(50.0, 0.0)
	for i in 400:
		p = OriginalCamera.step_axis(p, 32.0, OriginalCamera.PITCH_RATE, 1.0)
	_check(floorf(p.x) == 32.0 and p.x > 32.0 and p.y == 0.0, "it stops once the whole numbers match, a fraction over (%.3f, as the live 32.98)" % p.x)

	# Up the lift: from the jump straight down 250 px out, with the speeds the descent left (as logged after a return).
	var cam := OriginalCamera.new()
	cam.jump(Vector2(2160, 2160), -32.0, 250.0, 64.0)
	cam.distance.y = -1.29
	cam.pitch.y = 0.31
	for i in 31:
		cam.look_at(Vector2(2160, 2160), -22.0, -170.0, 24.0)
		cam.step(1.0)
	_check(cam.distance.x > 155.0 and cam.distance.x < 175.0, "the lift look closes in as logged (250 → %.1f in 31 ticks, logged 164.7)" % cam.distance.x)
	_check(cam.pitch.x > 67.5, "and first tilts on with what the descent left (%.1f, logged peak 68.8)" % cam.pitch.x)

	# Then the follow takes over nearer in than the vehicle's resting distance: out to it on the vehicle's own record.
	var back := OriginalCamera.new()
	back.distance = Vector2(-154.0, 0.0)
	back.aim_distance = -170.0
	for i in 60:
		back.follow_tick("tank", 0.0, INF)
		back.step(1.0)
	_check(back.distance_rate == OriginalCamera.DISTANCE_IN_RATE and back.aim_distance == 0.0, "the follow heads out to the resting distance on the vehicle's record")
	_check(back.distance.x > -110.0 and back.distance.x < -90.0, "at 1 px a tick, as logged (-154 → %.0f in a second, logged about -97)" % back.distance.x)


func _latch() -> void:
	var l := OriginalCamera.new()
	for i in 30:
		l.follow_tick("tank", 1.05, INF)
	_check(l.aim_distance == 0.0 and l.aim_pitch == 32.0, "29 ticks at a steady speed: still the resting framing")
	l.follow_tick("tank", 1.05, INF)
	_check(l.aim_distance == 100.0 and l.aim_pitch == 50.0, "the 30th: the tank's far framing, 100 px back at 70°")
	for i in 31:
		l.follow_tick("tank", -0.4, INF)
	_check(l.aim_distance == 0.0 and l.aim_pitch == 32.0, "reversing counts as slow")
	var speed := 0.0
	for i in 80:
		speed += 0.0125
		l.follow_tick("tank", speed, INF)
	_check(l.aim_distance == 0.0 and l.aim_pitch == 32.0, "speeding up for 80 ticks, the speed never holds: it keeps the framing it had")

	var heli := OriginalCamera.new()
	for i in 31:
		heli.follow_tick("helicopter", 0.0, INF)
	_check(heli.aim_distance == 60.0, "the helicopter rests 60 px further out")

	var parked := OriginalCamera.new()
	for i in 31:
		parked.follow_tick("tank", 0.0, INF)
	parked.follow_tick("tank", 0.0, 400.0 * 400.0)
	_check(parked.aim_pitch == 50.0 and parked.aim_distance == 0.0, "an air threat 400 px off tips a parked vehicle's view to 70°")
	parked.follow_tick("tank", 0.0, 600.0 * 600.0)
	_check(parked.aim_pitch == 32.0, "at 600 px it is back to 45°")


func _trail() -> void:
	var t := OriginalCamera.new()
	var at := Vector2.ZERO
	for i in 600:
		at.x += 1.05
		t.aim = at
		t.follow_tick("tank", 1.05, INF)
		t.step(1.0)
	var lag := at.x - t.x.x
	_check(lag > 15.0 and lag < 30.0, "the view trails a tank at speed by %.0f px (1.05² / 0.05 = 22): it never leads" % lag)
	_check(absf(t.x.y - 1.05) < 0.05, "and keeps up with it (%.2f px a tick)" % t.x.y)


func _arena() -> Dictionary:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	return {"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


## Where `p` (a Godot position) draws in `cam`'s view, in the original's rows from the middle (x right, y down).
func _rows_from_middle(cam: Camera3D, p: Vector3) -> Vector2:
	var size := cam.get_viewport().get_visible_rect().size
	return (cam.unproject_position(p) - size * 0.5) / size.y * OriginalCamera.PANE_ROWS


func _match() -> void:
	FollowCamera.forced = FollowCamera.STYLE_ORIGINAL
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.turrets.set_physics_process(false)
	game.input_source = func(_seat: Game.Seat) -> Dictionary: return _keys
	await process_frame
	var seat: Game.Seat = game.seats[0]
	var cam: FollowCamera = seat.view.camera
	var orig := cam.original_camera()
	_check(cam.is_original() and cam.pane == 0 and game.seats[1].view.camera.pane == 1, "the original camera in both hotseat panes, left and right")

	# Up the lift: straight down from 250 px out, then in low on the lift, a while on the vehicle, then the follow.
	game.deploy(seat, "tank")
	var v := seat.vehicle
	await process_frame
	_check(cam.is_rising() and cam.rotation.x < deg_to_rad(-85.0), "the lift starts straight down (%.0f°)" % rad_to_deg(-cam.rotation.x))
	var start_reach := cam.position.distance_to(v.position)
	_check(start_reach > 60.0, "from (300 + 250) px out (%.1f units)" % start_reach)
	await _ticks(Vehicle.RISE_TICKS)
	_check(cam.position.distance_to(v.position) < start_reach * 0.6 and cam.rotation.x > deg_to_rad(-75.0), "by the top it has closed in and dropped (%.1f, %.0f°)" % [cam.position.distance_to(v.position), rad_to_deg(-cam.rotation.x)])
	await _ticks(90)
	_check(not cam.is_rising(), "after the tank's 60 ticks on it, the follow")
	await _ticks(400)

	# At rest: 45°, the eye 300 px back, the pane's 149 rows top to bottom, the vehicle below and right of the middle.
	_check(absf(rad_to_deg(-cam.rotation.x) - 45.0) < 1.5, "at rest it looks down at 45° (%.1f°)" % rad_to_deg(-cam.rotation.x))
	_check(floorf(orig.distance.x) == 0.0, "from the focal length's 300 px (%.1f px past it)" % orig.distance.x)
	_check(absf(cam.fov - rad_to_deg(2.0 * atan(74.5 / 300.0))) < 0.01, "through the original's lens (%.2f° top to bottom)" % cam.fov)
	var at := _rows_from_middle(cam, v.position)
	_check(at.y > 6.5 and at.y < 10.5 and at.x > 6.0 and at.x < 10.0, "the tank sits 12 px north-and 8 px west-of-centre's worth off the middle (%.1f right, %.1f down)" % [at.x, at.y])
	var tile := _rows_from_middle(cam, v.position + Vector3(MapWorld.TILE * 0.5, 0, 0)).x - _rows_from_middle(cam, v.position - Vector3(MapWorld.TILE * 0.5, 0, 0)).x
	_check(tile > 30.0 and tile < 36.0, "a tile there is about 32 px across, as in the original (%.1f)" % tile)
	_check(cam.view_origin_px().distance_to(Vector2(v.x, -v.z) * MapWorld.PX_PER_WORLD - Vector2(8, 12)) < 2.0, "the camera point is on the parked tank")

	# Driving: after 30 steady ticks at top speed the far framing; the view eases back and up, trailing the tank.
	_keys = {"throttle": 1.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
	await _ticks(60)
	_check(orig.aim_distance == 100.0 and orig.aim_pitch == 50.0, "at speed the tank's far framing (%.0f px, pitch %.0f)" % [orig.aim_distance, orig.aim_pitch])
	await _ticks(150)
	_check(rad_to_deg(-cam.rotation.x) > 65.0 and orig.distance.x > 90.0, "pulled back and tilted up (%.0f°, %.0f px)" % [rad_to_deg(-cam.rotation.x), orig.distance.x])
	var heading := Vector2(sin(v.heading), -cos(v.heading))
	var ahead := (Vector2(v.x, -v.z) * MapWorld.PX_PER_WORLD - Vector2(orig.x.x, orig.y.x)).dot(heading)
	_check(ahead > 12.0 and ahead < 35.0, "the tank runs %.0f px ahead of the camera point" % ahead)
	_keys = {"throttle": 0.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
	await _ticks(120)
	_check(orig.aim_distance == 0.0 and orig.aim_pitch == 32.0, "stopped, back to the resting framing")

	# An enemy drone near tips the view to 70°; gone, back to 45°.
	var node := Node3D.new()
	game.hazards.add_child(node)
	game.hazards._drones.append({"id": 999, "pos": Vector2(v.x + 20.0, v.z), "heading": 0.0, "vel": Vector2.ZERO, "team": 1,
		"target": game.seats[1].vehicle, "cooldown": 1.0, "barrel": 1.0, "pitch": 0.0, "barrel_pitch": 0.0, "offscreen": 0.0, "node": node})
	await _ticks(2)
	_check(orig.aim_pitch == 50.0, "an enemy drone 20 units off: the view tilts to 70° (pitch %.0f)" % orig.aim_pitch)
	for d in game.hazards._drones.duplicate():
		if d["id"] == 999:
			game.hazards._drones.erase(d)
	node.queue_free()
	await _ticks(2)
	_check(orig.aim_pitch == 32.0, "gone, back to 45°")

	# The flag look runs through the same camera.
	cam.look_at_for(MapWorld.to_3d(v.x + 8.0, v.z + 8.0))
	await _ticks(30)
	_check(orig.aim_distance == FollowCamera.FLAG_LOOK_DISTANCE and orig.aim_pitch == FollowCamera.FLAG_LOOK_PITCH, "the flag look: 150 px in at 33.75°")
	await _ticks(100)
	_check(not cam.is_looking(), "then the follow again")

	# Back to Open Fire's camera mid-match: its lens and its 58°.
	FollowCamera.forced = FollowCamera.STYLE_OPEN_FIRE
	await _ticks(240)
	_check(not cam.is_original() and cam.fov == FollowCamera.FOV, "switched back to Open Fire's camera")
	_check(absf(rad_to_deg(-cam.rotation.x) - cam.pitch_deg) < 0.5, "at its own %.0f° (%.1f°)" % [cam.pitch_deg, rad_to_deg(-cam.rotation.x)])
	_check(cam.position.distance_to(v.position) < FollowCamera.FOLLOW_DISTANCE * 1.2, "back over the tank")
	FollowCamera.forced = ""
	game.queue_free()


## Down the lift (`sub_41A320`): both styles turn to look all but straight down, in close, at where the vehicle stood.
## The original's numbers are those logged live in DxWnd (2026-12-18, a tank from rest): pitch 46.2 and 66.5 px in on
## the 54th tick, pitch 51.6 to 51.9 and 88 to 90 px in as the motor pool takes over, the look 10 px up throughout.
func _down_the_lift() -> void:
	for style in [FollowCamera.STYLE_ORIGINAL, FollowCamera.STYLE_OPEN_FIRE]:
		FollowCamera.forced = style
		var original: bool = style == FollowCamera.STYLE_ORIGINAL
		var game := Game.new()
		root.add_child(game)
		game.start(_arena(), Game.Mode.HOTSEAT)
		game.hazards.set_physics_process(false)
		game.turrets.set_physics_process(false)
		game.input_source = func(_seat: Game.Seat) -> Dictionary: return {}
		await process_frame
		var seat: Game.Seat = game.seats[0]
		game.deploy(seat, "tank")
		var cam: FollowCamera = seat.view.camera
		var orig := cam.original_camera()
		await _ticks(800)
		var rest := cam.position.distance_to(seat.vehicle.position)
		var rest_deg := rad_to_deg(-cam.rotation.x)
		_check(not cam.is_leaving() and not cam.is_rising(), "%s: at rest on the follow" % style)
		game._return_to_pool(seat)
		var pad := MapWorld.to_3d(seat.pad.x, seat.pad.y)
		var off_height := 0
		while seat.lower_tick < 54:
			await physics_frame
			if original and seat.lower_tick > 1 and orig.height != 10.0:
				off_height += 1
		_check(cam.is_leaving(), "%s: the camera is on the lift going down" % style)
		if original:
			_check(off_height == 0, "the look stays 10 px above the ground, not sinking with the deck (off on %d ticks)" % off_height)
			_check(absf(orig.pitch.x - 46.2) < 1.2 and absf(orig.distance.x + 66.5) < 5.0, "as the original on the 54th tick (pitch %.1f, %.1f px)" % [orig.pitch.x, orig.distance.x])
		while seat.state == Game.State.LOWERING:
			await physics_frame
		if original:
			_check(absf(orig.pitch.x - 51.7) < 1.0 and absf(orig.distance.x + 89.0) < 5.0, "and as the pool takes over (pitch %.1f, %.1f px)" % [orig.pitch.x, orig.distance.x])
		var deg := rad_to_deg(-cam.rotation.x)
		var reach := cam.position.distance_to(pad)
		_check(deg > rest_deg + 15.0 and reach < rest * 0.8, "%s: tilted down and closed in (%.0f° from %.0f°, %.1f from %.1f)" % [style, deg, rest_deg, reach, rest])
		await _ticks(30)
		_check(cam.is_leaving() and absf(rad_to_deg(-cam.rotation.x) - deg) < 3.0, "%s: and stays so behind the motor pool" % style)
		# Straight back up: the original's camera keeps the speeds it went down with, so it swings past straight down.
		game.deploy(seat, "tank")
		var top := 0.0
		for i in 60:
			await physics_frame
			top = maxf(top, orig.pitch.x)
		_check(cam.is_rising() and not cam.is_leaving(), "%s: the next vehicle up has the rise framing" % style)
		if original:
			_check(top > 66.0 and top < 71.0, "swinging past straight down first with the speed left over (pitch %.1f)" % top)
		FollowCamera.forced = ""
		game.queue_free()
		await process_frame


## A lost vehicle (`sub_41A320`, then `sub_40C5B0`), as logged live in DxWnd (2026-12-18 and 19): the view turns to
## look down at where it was, 10 px above its height then, and stays there while a wreck rolls on or a helicopter falls;
## at the skull screen (120 ticks, a helicopter 200) it turns home to the bunker.
func _lost() -> void:
	for how in ["shot", "drowned", "helicopter"]:
		for style in [FollowCamera.STYLE_ORIGINAL, FollowCamera.STYLE_OPEN_FIRE]:
			FollowCamera.forced = style
			var original: bool = style == FollowCamera.STYLE_ORIGINAL
			var label := "%s, %s" % [how, style]
			var game := Game.new()
			root.add_child(game)
			game.start(_arena(), Game.Mode.HOTSEAT)
			game.hazards.set_physics_process(false)
			game.turrets.set_physics_process(false)
			var keys := {"throttle": 0.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
			game.input_source = func(_seat: Game.Seat) -> Dictionary: return keys
			await process_frame
			var seat: Game.Seat = game.seats[0]
			game.deploy(seat, "helicopter" if how == "helicopter" else "tank")
			var v := seat.vehicle
			var cam: FollowCamera = seat.view.camera
			var orig := cam.original_camera()
			await _ticks(900)
			keys["throttle"] = 1.0
			await _ticks(90)
			if how == "helicopter":
				v.altitude = 50.0 / MapWorld.PX_PER_WORLD
				await physics_frame
			if how == "drowned":
				v.drowned = true
			# The framing each log started from.
			if original:
				orig.pitch = Vector2(32.0 if how == "helicopter" else 50.0, 0.0)
				orig.distance = Vector2(60.0 if how == "helicopter" else 100.0, 0.0)
			var spot := MapWorld.to_3d(v.x, v.z, v.position.y + 10.0 / MapWorld.PX_PER_WORLD)
			v.take_damage(9999.0, true)
			# Ticks after the hit: pitch, distance. Drowned was logged at one moment only, on the tank's curve.
			var logged := {24: [53.0, 70.0], 48: [58.7, 4.5], 72: [61.7, -48.5], 96: [62.0, -86.9]}
			if how == "helicopter":
				logged = {25: [35.2, 43.8], 50: [44.5, -3.7], 75: [53.5, -56.4], 100: [59.2, -93.4], 125: [61.9, -114.6]}
			var home_at := 200 if how == "helicopter" else 120
			var moved := 0
			var off: Array[String] = []
			for i in range(1, home_at - 3):
				await physics_frame
				if i > 2 and (absf(cam._leave_at.y - spot.y) > 0.06 or cam._leave_at.distance_to(spot) > 0.25):  # a tick of flight
					moved += 1
				if original and logged.has(i):
					var want: Array = logged[i]
					if absf(orig.pitch.x - want[0]) > 1.5 or absf(orig.distance.x - want[1]) > 8.0:
						off.append("tick %d: %.1f, %.1f for %.1f, %.1f" % [i, orig.pitch.x, orig.distance.x, want[0], want[1]])
			_check(cam.is_leaving() and moved == 0, "%s: the look stays 10 px over where it was lost (off on %d ticks)" % [label, moved])
			_check(off.is_empty(), "%s: closing in as logged %s" % [label, off])
			_check(rad_to_deg(-cam.rotation.x) > 80.0, "%s: all but straight down (%.0f°)" % [label, rad_to_deg(-cam.rotation.x)])
			await _ticks(8)
			var pad := MapWorld.to_3d(seat.pad.x, seat.pad.y)
			_check(cam._leave_at.distance_to(pad) < 0.001, "%s: at the skull screen the look is at the bunker" % label)
			var down := rad_to_deg(-cam.rotation.x)
			await _ticks(70)
			_check(rad_to_deg(-cam.rotation.x) < down - 10.0, "%s: and the view turns back up (%.0f° from %.0f°)" % [label, rad_to_deg(-cam.rotation.x), down])
			for i in 600:
				if seat.state == Game.State.POOL:
					break
				await physics_frame
			game.deploy(seat, "tank")
			await _ticks(5)
			_check(cam.is_rising() and not cam.is_leaving(), "%s: the next vehicle up has the rise framing" % label)
			FollowCamera.forced = ""
			game.queue_free()
			await process_frame


## Open Fire's camera glides over every hand-over: no frame jumps as a vehicle is lost (at rest, in the middle of a flag
## look, a helicopter with its wider view), nor as the view turns home.
func _lost_smoothly() -> void:
	FollowCamera.forced = FollowCamera.STYLE_OPEN_FIRE
	for how in ["at rest", "in a flag look", "helicopter"]:
		var game := Game.new()
		root.add_child(game)
		game.start(_arena(), Game.Mode.HOTSEAT)
		game.hazards.set_physics_process(false)
		game.turrets.set_physics_process(false)
		game.input_source = func(_seat: Game.Seat) -> Dictionary: return {}
		await process_frame
		var seat: Game.Seat = game.seats[0]
		game.deploy(seat, "helicopter" if how == "helicopter" else "tank")
		var cam: FollowCamera = seat.view.camera
		await _ticks(900)
		if how == "in a flag look":
			cam.look_at_for(seat.vehicle.position)
			await _ticks(60)
		seat.vehicle.take_damage(9999.0, true)
		# The kill shakes the view, so the framing is compared without its jolt.
		var tilt := cam.rotation.x
		var reach := cam.position.distance_to(cam._focus)
		var worst_tilt := 0.0
		var worst_reach := 0.0
		for i in 190:
			await process_frame
			cam._shake = 0.0
			if i > 0:
				worst_tilt = maxf(worst_tilt, rad_to_deg(absf(cam.rotation.x - tilt)))
				worst_reach = maxf(worst_reach, absf(cam.position.distance_to(cam._focus) - reach))
				tilt = cam.rotation.x
				reach = cam.position.distance_to(cam._focus)
			elif how == "in a flag look":
				worst_tilt = maxf(worst_tilt, rad_to_deg(absf(cam.rotation.x - tilt)))
		_check(worst_tilt < 2.0 and worst_reach < 1.0, "lost %s: the view never jumps (%.2f° and %.2f wu a frame at most)" % [how, worst_tilt, worst_reach])
		game.queue_free()
		await process_frame
	FollowCamera.forced = ""


## The turn home from a tank lost 400 px from its pad, as logged live in DxWnd (2026-12-19): the original's view sweeps
## over the ground, and is about two thirds of the way as the screen goes black. That run drew every third or fourth
## tick, and its camera steps by the ticks a frame took, so this does too.
func _home_from_far() -> void:
	var cam := OriginalCamera.new()
	cam.jump(Vector2(2363.5, 1811.8), 0.0, -119.0, 62.0)
	cam.look_at(Vector2(2160, 2160), 0.0, 0.0, 24.0)
	var live := {15: Vector2(2354.4, 1823.9), 35: Vector2(2317.3, 1875.3), 47: Vector2(2294.1, 1917.4), 60: Vector2(2269.1, 1960.8), 82: Vector2(2228.0, 2024.5)}
	var worst := 0.0
	var last := 0
	for t in [3, 6, 9, 12, 13, 15, 18, 22, 25, 28, 31, 35, 38, 41, 44, 47, 50, 54, 57, 60, 63, 66, 70, 73, 76, 79, 82]:
		cam.step(t - last)
		last = t
		if live.has(t):
			worst = maxf(worst, Vector2(cam.x.x, cam.y.x).distance_to(live[t]))
	_check(worst < 7.0, "home from 400 px off as logged (within %.1f px, under two ticks' way)" % worst)


## Open Fire's camera sweeps home no faster than the original's (4 px a tick an axis), starting from a stand.
func _home_gently() -> void:
	FollowCamera.forced = FollowCamera.STYLE_OPEN_FIRE
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	game.turrets.set_physics_process(false)
	game.input_source = func(_seat: Game.Seat) -> Dictionary: return {}
	await process_frame
	var seat: Game.Seat = game.seats[0]
	game.deploy(seat, "tank")
	var cam: FollowCamera = seat.view.camera
	await _ticks(400)
	var v := seat.vehicle
	v.x += 50.0 if v.x < 0.0 else -50.0
	await _ticks(300)
	v.take_damage(9999.0, true)
	var pad := MapWorld.to_3d(seat.pad.x, seat.pad.y)
	for i in 300:
		if cam._home:
			break
		await process_frame
	var from := cam._focus.distance_to(pad)
	var at := cam._focus
	var fastest := 0.0
	var first := -1.0
	for i in 80:
		await process_frame
		var step := Vector2(cam._focus.x - at.x, cam._focus.z - at.z).length() * MapWorld.PX_PER_WORLD
		first = step if first < 0.0 else first
		fastest = maxf(fastest, step)
		at = cam._focus
	var left := at.distance_to(pad)
	_check(cam._home and from > 45.0 and first < 0.5 and fastest > 2.0 and fastest < 5.7 and left < from * 0.6, "Open Fire's camera home from %.0f wu off: from a stand (%.2f px) at most %.1f px a tick, %.0f wu to go as the screen goes black" % [from, first, fastest, left])
	game.queue_free()
	await process_frame
	FollowCamera.forced = ""


## The jeep, the ASV and the helicopter (in the air) each reach their own far framing at full throttle: their speed
## words settle at top speed, so the latch takes. Driven off the lift at once, after the ease back out from it.
func _far_framings() -> void:
	for kind in ["jeep", "asv", "helicopter"]:
		FollowCamera.forced = FollowCamera.STYLE_ORIGINAL
		var game := Game.new()
		root.add_child(game)
		game.start(_arena(), Game.Mode.HOTSEAT)
		game.hazards.set_physics_process(false)
		game.turrets.set_physics_process(false)
		var keys := {"throttle": 0.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
		game.input_source = func(_seat: Game.Seat) -> Dictionary: return keys
		await process_frame
		var seat: Game.Seat = game.seats[0]
		game.deploy(seat, kind)
		var v := seat.vehicle
		var cam: FollowCamera = seat.view.camera
		var orig := cam.original_camera()
		for i in 1200:
			if not cam.is_rising() and (kind != "helicopter" or v.altitude >= Vehicle.HELI_CRUISE_ALTITUDE):
				break
			await physics_frame
		# Off at once: the view is still in close from the lift, so it first eases back out to the resting distance
		# on the vehicle's own record (about 3 s from 170 px in), then pulls back to the far framing.
		keys["throttle"] = 1.0
		var far: float = OriginalCamera.FAR_DISTANCE[kind]
		var ticks := 0
		while ticks < 900 and orig.aim_distance != far:
			await physics_frame
			ticks += 1
		_check(orig.aim_distance == far and orig.aim_pitch == OriginalCamera.PITCH_FAST, "%s at full throttle: its far framing (%.0f px, pitch %.0f) after %d ticks at %.3f px a tick" % [kind, orig.aim_distance, orig.aim_pitch, ticks, v.drive_speed / Vehicle.PX_PER_TICK])
		FollowCamera.forced = ""
		game.queue_free()
		await process_frame


## Configure → Screen has the Camera chips; picked over a match under way (the pause menu's CONFIGURE), the match's
## camera changes at once, both ways. Joined online, they show the host's pick, locked.
func _menu() -> void:
	var before: Variant = Progress.setting(FollowCamera.STYLE_SETTING, null)
	FollowCamera.forced = ""
	Progress.set_setting(FollowCamera.STYLE_SETTING, FollowCamera.STYLE_OPEN_FIRE)
	var main: Node = (load("res://scripts/main.gd") as GDScript).new()
	root.add_child(main)
	await process_frame
	main.call("_show_settings", "screen")
	await process_frame
	_check(_tagged(main, "camera:0") != null and _tagged(main, "camera:1") != null, "Configure → Screen has the Camera chips")
	main.call("_start", _arena(), Game.Mode.HOTSEAT)
	await process_frame
	var game: Game = main.get("_game")
	_check(game != null, "a match from the menus")
	if game:
		var cam: FollowCamera = game.seats[0].view.camera
		_check(not cam.is_original(), "with Open Fire picked, Open Fire's camera")
		main.call("_open_settings_page")
		main.call("_show_settings", "screen")
		await process_frame
		var on := _tagged(main, "camera:1")
		_check(on != null, "the settings over a match have the Camera chips too")
		if on:
			(on as BaseButton).pressed.emit()
			await process_frame
			await process_frame
			_check(Progress.setting(FollowCamera.STYLE_SETTING, "") == FollowCamera.STYLE_ORIGINAL and cam.is_original(), "picking Original there saves it and switches the match's camera at once")
			var off := _tagged(main, "camera:0")
			if off:
				(off as BaseButton).pressed.emit()
				await process_frame
				await process_frame
			_check(not cam.is_original() and Progress.setting(FollowCamera.STYLE_SETTING, "") == FollowCamera.STYLE_OPEN_FIRE, "and picking Open Fire switches it back")
		# As the guest online: the chips show the host's pick and can't be changed (`Game.camera_style`).
		game.mode = Game.Mode.CLIENT
		game.camera_style = FollowCamera.STYLE_ORIGINAL
		main.call("_show_settings", "screen")
		await process_frame
		var theirs := _tagged(main, "camera:1") as BaseButton
		var mine := _tagged(main, "camera:0") as BaseButton
		_check(theirs != null and mine != null and theirs.disabled and mine.disabled, "joined online, the Camera chips are the host's and locked")
		game.mode = Game.Mode.HOTSEAT
		game.camera_style = ""
	main.queue_free()
	await process_frame
	Progress.set_setting(FollowCamera.STYLE_SETTING, before if before != null else FollowCamera.STYLE_OPEN_FIRE)


## The control tagged `key` (`MenuParts.chips`) at or under `from`.
func _tagged(from: Node, key: String) -> Control:
	if from is Control and str(from.get_meta("focus_key", "")) == key and not from.is_queued_for_deletion():
		return from
	for c in from.get_children():
		var found := _tagged(c, key)
		if found:
			return found
	return null
