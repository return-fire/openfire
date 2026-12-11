## Wrecks (original `sub_41B750`, web `Game.ts`): a destroyed vehicle stays on the map, blocking, until 720 ticks
## (12 s) after it was destroyed, then goes; a drowned one leaves no wreck at all.
##   Godot --headless --path . --fixed-fps 60 -s tests/wreck_test.gd
extends SceneTree


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var entry: Dictionary = entries.filter(func(m) -> bool: return m["id"] == "1player_l1_rfmap001")[0]
	var failures: Array[String] = []
	for drowned in [false, true]:
		var game := Game.new()
		root.add_child(game)
		game.start(entry, Game.Mode.SOLO)
		game.turrets._turrets.clear()
		game.troops.set_physics_process(false)
		game.hazards.set_physics_process(false)
		var seat := game.seats[0]
		game.deploy(seat, "tank")
		var v := seat.vehicle
		v.rising = 0.0
		v.drowned = drowned
		v.take_damage(9999.0, true)
		var at_10 := -1
		var at_12_5 := -1
		for i in int(60 * 12.5):
			await physics_frame
			if i == 60 * 10:
				at_10 = game.wrecks.size()
		at_12_5 = game.wrecks.size()
		var label := "drowned" if drowned else "wreck"
		print("%-8s wrecks at 10 s: %d, at 12.5 s: %d" % [label, at_10, at_12_5])
		if not drowned and at_10 != 1:
			failures.append("a wreck should still be there 10 s after the vehicle was destroyed")
		if at_12_5 != 0:
			failures.append("%s: nothing should be left 12.5 s after the vehicle was destroyed" % label)
		if drowned and at_10 != 0:
			failures.append("a drowned vehicle should leave no wreck")
		game.queue_free()
		await process_frame
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
