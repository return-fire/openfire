## Own flag (original, web `updateCaptureTheFlag` / `releaseCarriedFlag`): your jeep can pick up your own exposed flag
## and drop it somewhere else. Carrying it is no win and plays no flag music; taking it down the lift or losing the
## jeep hides it again in one of your flag houses. The enemy's jeep can still take it from where it was dropped.
##   Godot --headless --path godot --fixed-fps 60 -s tests/own_flag_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _initialize() -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == "2player_l1_rfmap101")[0]
	var game := Game.new()
	root.add_child(game)
	game.start(entry, Game.Mode.HOTSEAT)
	game.turrets._turrets.clear()
	game.troops.set_physics_process(false)
	game.hazards.set_physics_process(false)
	var seat := game.seats[0]
	var foe := game.seats[1]
	seat.local = false  # drive both from `seat.input`
	foe.local = false
	var flag: Dictionary = game.flags[0]

	# Expose our flag beside the pad and drive onto it.
	game.deploy(seat, "jeep")
	var v := seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	var spot := seat.pad + Vector2(10, 0)
	flag["state"] = "ground"
	flag["pos"] = spot
	v.x = spot.x
	v.z = spot.y
	await physics_frame
	await physics_frame
	_check(flag["state"] == "carried" and flag["carrier"] == seat.slot, "our jeep picks up our own exposed flag")
	_check(v.carrying_own_flag and not v.carrying_flag, "it counts as our own flag, not the enemy's")
	seat.local = true  # music follows local seats
	game._update_music()
	seat.local = false
	_check(game.audio._music_key == "jeep", "jeep music, not flag music, for our own flag (got %s)" % game.audio._music_key)

	# Drop it somewhere else with the third button.
	v.x = spot.x + 20.0
	seat.input = {"tertiary": true}
	await physics_frame
	await physics_frame
	seat.input = {}
	_check(flag["state"] == "ground" and not v.carrying_own_flag, "the third button drops it")
	_check((flag["pos"] as Vector2).distance_to(Vector2(v.x, v.z)) < 4.0, "it lies where the jeep dropped it")

	# The enemy jeep can take it from there.
	game.deploy(foe, "jeep")
	var fv := foe.vehicle
	fv.rising = 0.0
	foe.state = Game.State.DRIVING
	fv.x = flag["pos"].x
	fv.z = flag["pos"].y
	for i in 5:
		await physics_frame
	_check(flag["state"] == "carried" and flag["carrier"] == foe.slot and fv.carrying_flag, "the enemy jeep picks it up from the drop spot")
	fv.take_damage(9999.0, true)
	await physics_frame
	_check(flag["state"] == "ground", "it drops again when the enemy jeep dies")

	# Pick it up again; driving onto our own pad wins nothing.
	for i in 70:
		await physics_frame  # the drop cooldown runs out
	v.x = flag["pos"].x
	v.z = flag["pos"].y
	await physics_frame
	await physics_frame
	_check(v.carrying_own_flag, "picked up again")
	v.x = seat.pad.x
	v.z = seat.pad.y
	seat.pad_armed = true
	await physics_frame
	await physics_frame
	_check(game.result < 0, "our own flag on our pad is no win")

	# Down the lift: hidden again in an intact flag house of ours.
	game._return_to_pool(seat)
	_check(game.result < 0, "taking it down the lift is no win")
	_check(flag["state"] == "hidden" and flag["carrier"] == -1, "down the lift it is hidden again")
	_check((game.world.flag_buildings[0] as Array).has(flag["building"]), "in one of our flag houses")
	_check(not v.carrying_own_flag, "the jeep no longer carries it")

	# Losing the jeep while carrying it also hides it at home.
	for i in 200:
		await physics_frame
		if seat.state == Game.State.POOL:
			break
	game.deploy(seat, "jeep")
	v = seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	flag["state"] = "ground"
	flag["pos"] = seat.pad + Vector2(10, 0)
	v.x = flag["pos"].x
	v.z = flag["pos"].y
	await physics_frame
	await physics_frame
	_check(v.carrying_own_flag, "picked up for the last check")
	v.take_damage(9999.0, true)
	await physics_frame
	_check(flag["state"] == "hidden" and not v.carrying_own_flag, "losing the jeep hides it at home")

	game.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
