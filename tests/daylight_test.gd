## The day-night cycle (`Daylight`): at noon the light is the scenery's own; the day wraps and never jumps, except the
## light in the sky turning from the sun's place to the moon's while it is out; the split of the ten minutes is the
## one the setting promises (about six of daylight, two of night, a match starting in the morning); the night is
## moonlit, not dark. In a match: Day has no `Daylight` at all, Cycle moves the sun, stops while the match is paused,
## shades the sea, the motor pool's sky and what is drawn without light, and turning it off puts the scenery's light
## back. The player's choice is a setting (Configure → Screen) that a match under way takes at once.
##   Godot --headless --path . -s tests/daylight_test.gd
extends "res://tests/test_base.gd"

## Every quarter of a second of the day.
const STEP := 0.25


func _initialize() -> void:
	await process_frame
	for key: String in Scenery.keys():
		Scenery.use(key)
		_light(key)
	Scenery.use(Scenery.TROPICAL)
	await _match()
	await _setting()
	Scenery.use(Scenery.TROPICAL)
	_finish()


## The timeline itself, in one scenery.
func _light(key: String) -> void:
	var noon := Daylight.look(Daylight.NOON)
	_check(noon["sun"] == Scenery.color("sun") and noon["sun_energy"] == Scenery.number("sun_energy")
		and noon["ambient"] == Scenery.color("ambient") and noon["ambient_energy"] == Scenery.number("ambient_energy")
		and noon["sky"] == Scenery.color("sky") and noon["shade"] == Color.WHITE
		and (noon["sun_rotation"] as Vector3).is_equal_approx(Vector3(deg_to_rad(Scenery.number("sun_pitch")), deg_to_rad(Daylight.NOON_YAW), 0)),
		"%s: at noon the light is the scenery's own" % key)
	var start := Daylight.look(0.0)
	_check(Daylight.phase(0.0) == "day" and start["sun_energy"] >= 0.95 * Scenery.number("sun_energy") and start["shade"] == Color.WHITE
		and start["sky"] == Scenery.color("sky") and start["sun_rotation"].x > noon["sun_rotation"].x,
		"%s: a match starts in the morning: full daylight, the sun not yet as high as at noon" % key)
	_check(_same(Daylight.look(Daylight.DAY_SECONDS), start) and _same(Daylight.look(Daylight.DAY_SECONDS * 3.0 + 77.0), Daylight.look(77.0)),
		"%s: after ten minutes it is the same morning again" % key)

	# No jump anywhere: a quarter of a second changes little. The light in the sky turns far only while it is out.
	var worst_colour := 0.0
	var worst_energy := 0.0
	var worst_turn := 0.0  # degrees the lit sun or moon turns in a step
	var dark_turn := 0.0  # degrees it turns in the steps where it gives no light
	var lowest := 1.0e9  # the least light there ever is on the ground, against noon's
	var noon_light := _ground_light(noon)
	var seconds := {"day": 0.0, "dusk": 0.0, "night": 0.0, "dawn": 0.0}
	var before := Daylight.look(0.0)
	var t := STEP
	while t <= Daylight.DAY_SECONDS:
		var now := Daylight.look(t)
		var lit := minf(before["sun_energy"], now["sun_energy"]) > 0.0
		for e in ["sun", "ambient", "sky", "shade"]:
			if e == "sun" and not lit:
				continue  # a light that is out has no colour to see: it turns from the sun's to the moon's
			var a: Color = before[e]
			var b: Color = now[e]
			worst_colour = maxf(worst_colour, maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
		worst_energy = maxf(worst_energy, maxf(absf(now["sun_energy"] - before["sun_energy"]), absf(now["ambient_energy"] - before["ambient_energy"])))
		var turn := rad_to_deg(_direction(before).angle_to(_direction(now)))
		if lit:
			worst_turn = maxf(worst_turn, turn)
		else:
			dark_turn += turn
		lowest = minf(lowest, _ground_light(now) / noon_light)
		seconds[Daylight.phase(t)] += STEP
		before = now
		t += STEP
	_check(worst_colour < 0.03 and worst_energy < 0.03, "%s: no colour or brightness jumps (%.3f, %.3f a step)" % [key, worst_colour, worst_energy])
	_check(worst_turn < 0.6, "%s: a light that shines turns slowly (%.2f° a step at most)" % [key, worst_turn])
	_check(dark_turn > 100.0, "%s: it changes sides of the sky while it is out (%.0f°)" % [key, dark_turn])
	_check(lowest >= 0.3, "%s: the darkest moment still has %.0f%% of noon's light on the ground" % [key, lowest * 100.0])
	_check(seconds["day"] >= 330.0 and seconds["day"] <= 370.0 and seconds["night"] >= 110.0 and seconds["night"] <= 150.0
		and seconds["dusk"] >= 45.0 and seconds["dusk"] <= 75.0 and seconds["dawn"] >= 45.0 and seconds["dawn"] <= 75.0,
		"%s: about six minutes of daylight, one of dusk, two of night, one of dawn (%s)" % [key, seconds])

	var night := Daylight.look(480.0)
	_check(Daylight.phase(480.0) == "night" and night["sun_energy"] > 0.0 and night["sun"].b > night["sun"].r
		and night["sun_rotation"].x < deg_to_rad(Daylight.HORIZON) and cos(night["sun_rotation"].y) > 0.0,
		"%s: at night a blue moon is up, on the camera's side of the sky" % key)
	_check(night["shade"].get_luminance() < 0.7 and night["sky"].get_luminance() < Scenery.color("sky").get_luminance() * 0.5,
		"%s: and the sky and what is drawn without light are darkened" % key)
	var dusk := Daylight.look(375.0)
	_check(dusk["sun"].r > dusk["sun"].b * 1.5 and dusk["sun_rotation"].x > noon["sun_rotation"].x + deg_to_rad(15.0),
		"%s: at dusk the sun is low and orange" % key)


## How much light falls on open ground in a `look`: the shade's light plus the sun's or the moon's on a flat face.
func _ground_light(now: Dictionary) -> float:
	var down := maxf(0.0, -_direction(now).y)
	return (now["ambient"] as Color).get_luminance() * float(now["ambient_energy"]) + (now["sun"] as Color).get_luminance() * float(now["sun_energy"]) * down


## The way a `look`'s light in the sky shines.
func _direction(now: Dictionary) -> Vector3:
	return Basis.from_euler(now["sun_rotation"]) * Vector3.FORWARD


func _same(a: Dictionary, b: Dictionary) -> bool:
	for e in ["sun", "ambient", "sky", "shade"]:
		if not (a[e] as Color).is_equal_approx(b[e]):
			return false
	return is_equal_approx(a["sun_energy"], b["sun_energy"]) and is_equal_approx(a["ambient_energy"], b["ambient_energy"]) \
		and _direction(a).is_equal_approx(_direction(b))


## An open arena with a bunker each (none of the original's files needed).
func _arena() -> Dictionary:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	return {"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}


## In a match.
func _match() -> void:
	var before = Progress.setting("time_of_day", null)
	Progress.set_setting("time_of_day", Daylight.DAY)
	var game := Game.new()
	root.add_child(game)
	game.start(_arena(), Game.Mode.HOTSEAT)
	await process_frame
	var sun: DirectionalLight3D = game.get("_sun")
	var env: Environment = game.get("_environment")
	var day := [sun.light_color, sun.light_energy, sun.rotation, env.ambient_light_color, env.ambient_light_energy, env.background_color]
	var water: ShaderMaterial = game.terrain.get("_water_mat")
	var deep: Color = water.get_shader_parameter("deep_color")
	var pool: MotorPool = game.seats[0].view.pool
	var pool_env: Environment = pool.get("_environment")
	var pool_sky := pool_env.background_color
	_check(game.daylight == null and game.get_node_or_null("Daylight") == null and Daylight.shade == Color.WHITE,
		"with Day, a match has no cycle at all")
	_check(pool_sky == Scenery.color("pool_sky") and deep == Scenery.color("deep"), "and its sea and the motor pool's sky are the scenery's")
	# What is drawn without light. (Asked of the code that colours it: a headless run keeps no instance colours.)
	var marks: TrackMarks = game.track_marks
	var by_day := marks.ink()
	_check(by_day.is_equal_approx(Color(Scenery.color("track"), 1.0)), "by day a track mark is the scenery's ink")
	var snow := Snowfall.over(game.seats[0].view.camera)
	game.add_child(snow)
	await process_frame
	var flake: StandardMaterial3D = snow.get("_flake")
	_check(flake.albedo_color.is_equal_approx(Color(1, 1, 1, 0.9)), "and a snowflake is white")

	game.set_daylight(true)
	await process_frame
	var cycle: Daylight = game.daylight
	_check(cycle != null and cycle.clock < 1.0 and cycle.pools.size() == 2, "turned on, the cycle starts in the morning, with both players' pools")
	cycle.clock = 480.0
	await process_frame
	await process_frame
	_check(sun.light_color.b > sun.light_color.r and sun.light_energy < float(day[1]) and env.background_color.get_luminance() < (day[5] as Color).get_luminance() * 0.5,
		"at night the match's sun is the moon and its sky is dark")
	var deep_night: Color = water.get_shader_parameter("deep_color")
	_check(deep_night.get_luminance() < deep.get_luminance() * 0.75 and is_equal_approx(deep_night.a, deep.a), "the sea is shaded, as see-through as it was")
	_check(pool_env.background_color.get_luminance() < pool_sky.get_luminance() * 0.5 and (pool.get("_sun") as DirectionalLight3D).light_energy > 0.5,
		"the motor pool's sky is the night's, and its bays are still lit")
	_check(Daylight.shade.get_luminance() < 0.7, "what is drawn without light gets the night's shade")
	var by_night := marks.ink()
	_check(by_night.get_luminance() < by_day.get_luminance() * 0.7 and by_night.get_luminance() > 0.0,
		"at night a track mark is as dark as the night (%s to %s)" % [by_day, by_night])
	_check(flake.albedo_color.get_luminance() < 0.7 and flake.albedo_color.b > flake.albedo_color.r and is_equal_approx(flake.albedo_color.a, 0.9),
		"and a snowflake does not shine (%s)" % flake.albedo_color)

	# The light in the sky turns a step at a time (its shadows would shimmer if they were drawn anew every frame),
	# and is never more than a step and a frame behind where it belongs. Ten times as fast here, to see steps.
	Daylight.day_seconds = Daylight.DAY_SECONDS / 10.0
	cycle.clock = 30.0
	await process_frame
	var turns := 0
	var behind := 0.0
	var was := sun.rotation
	for i in 60:
		await process_frame
		if sun.rotation != was:
			turns += 1
			was = sun.rotation
		var to: Vector3 = Daylight.look(cycle.clock)["sun_rotation"]
		behind = maxf(behind, rad_to_deg(absf(angle_difference(to.x, sun.rotation.x)) + absf(angle_difference(to.y, sun.rotation.y))))
	Daylight.day_seconds = Daylight.DAY_SECONDS
	_check(turns >= 3 and turns <= 40 and behind < Daylight.turn_step + 0.3, "the sun turns in steps: %d in 60 frames, never more than %.2f° behind" % [turns, behind])

	# The clock is the match's: it stands still while the match is paused.
	cycle.clock = 100.0
	paused = true
	for i in 6:
		await process_frame
	_check(is_equal_approx(cycle.clock, 100.0), "the cycle stands still while the match is paused")
	paused = false
	for i in 6:
		await process_frame
	_check(cycle.clock > 100.0, "and goes on with it (%.2f)" % cycle.clock)
	cycle.clock = Daylight.DAY_SECONDS - 0.001
	for i in 4:
		await process_frame
	_check(cycle.clock < 5.0, "after the last second of the day comes the first")

	game.set_daylight(false)
	await process_frame
	var back := [sun.light_color, sun.light_energy, sun.rotation, env.ambient_light_color, env.ambient_light_energy, env.background_color]
	var same := true
	for i in day.size():
		same = same and (is_equal_approx(back[i], day[i]) if day[i] is float else (back[i] as Variant).is_equal_approx(day[i]))
	_check(same and game.daylight == null and Daylight.shade == Color.WHITE and (water.get_shader_parameter("deep_color") as Color).is_equal_approx(deep)
		and pool_env.background_color.is_equal_approx(pool_sky), "turned off, the scenery's own light, sea and pool sky are back at once")
	await process_frame
	_check(marks.ink().is_equal_approx(by_day) and flake.albedo_color.is_equal_approx(Color(1, 1, 1, 0.9)), "and the marks and the snow are their own colours again")
	game.queue_free()
	await process_frame
	Progress.set_setting("time_of_day", before if before != null else Daylight.DAY)


## The player's choice: saved with the settings, overridden by the command line.
func _setting() -> void:
	var before = Progress.setting("time_of_day", null)
	Progress.set_setting("time_of_day", Daylight.DAY)
	_check(not Daylight.wanted(), "the usual time of day is Day")
	Progress.set_setting("time_of_day", "eclipse")
	_check(not Daylight.wanted(), "a saved one there isn't is Day")
	Daylight.forced = Daylight.CYCLE
	_check(Daylight.wanted(), "the command line's takes the saved one's place")
	Daylight.forced = ""
	Progress.set_setting("time_of_day", Daylight.DAY)
	var main: Node = (load("res://scripts/main.gd") as GDScript).new()
	root.add_child(main)
	await process_frame
	main.call("_show_settings", "screen")
	await process_frame
	var chip := _tagged(main, "time_of_day:1")
	_check(chip != null and _tagged(main, "time_of_day:0") != null, "Configure → Screen has the Time of day chips")
	if chip:
		(chip as BaseButton).pressed.emit()
		await process_frame
		_check(Progress.setting("time_of_day", "") == Daylight.CYCLE and Daylight.wanted(), "a pick is saved")
	# Over a match under way (the pause menu's CONFIGURE): the match takes the pick at once, both ways.
	Progress.set_setting("time_of_day", Daylight.DAY)
	main.call("_start", _arena(), Game.Mode.HOTSEAT)
	await process_frame
	var game: Game = main.get("_game")
	_check(game != null and game.daylight == null, "a match started from the menus with Day has no cycle")
	if game:
		main.call("_open_settings_page")
		main.call("_show_settings", "screen")
		await process_frame
		var on := _tagged(main, "time_of_day:1")
		_check(on != null, "the settings over a match have the Time of day chips too")
		if on:
			(on as BaseButton).pressed.emit()
			await process_frame
			_check(game.daylight != null, "picking Cycle there starts the cycle in the match under way")
			var off := _tagged(main, "time_of_day:0")
			if off:
				(off as BaseButton).pressed.emit()
				await process_frame
			_check(game.daylight == null and Progress.setting("time_of_day", "") == Daylight.DAY, "and picking Day ends it")
	main.queue_free()
	await process_frame
	Progress.set_setting("time_of_day", before if before != null else Daylight.DAY)


## The control tagged `key` (`MenuParts.chips`) at or under `from`.
func _tagged(from: Node, key: String) -> Control:
	if from is Control and str(from.get_meta("focus_key", "")) == key and not from.is_queued_for_deletion():
		return from
	for c in from.get_children():
		var found := _tagged(c, key)
		if found:
			return found
	return null
