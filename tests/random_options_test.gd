## The ★ Random tab's options (`Main._choose_map`): a set of chips each for the size, the shape, the defences, the
## fleet and the helicopters; a pick is saved with the settings and makes the map again from the same seed, of that
## kind and by those rules; a small map has no isthmus or bend to pick, and the other way round; a map's id says its
## options, so a map can be asked for by it again (`--map=random:12:large:atoll`); a map made easier than the usual
## earns no medals, and the tab says so.
##   Godot --headless --path . -s tests/random_options_test.gd
extends "res://tests/test_base.gd"

const KEYS := ["random_size", "random_shape", "random_defences", "random_fleet", "random_helicopters"]

var _main: Node


func _initialize() -> void:
	verbose = false
	var main_script: GDScript = load("res://scripts/main.gd")
	_main = main_script.new()
	root.add_child(_main)
	await process_frame
	var saved := {}
	for k: String in KEYS:
		saved[k] = Progress.setting(k, null)
	_reset()
	_main.set("_level", 0)
	_main.set("_random_seed", 12)
	_main.call("_choose_map", Game.Mode.VS_CPU)
	await process_frame

	var plain: Dictionary = _main.get("_selected")
	_check(plain.get("id") == "random:12" and (plain["rfm"] as RfmMap).tiles == MapGenerator.generate(12).tiles,
		"nothing picked: random map 12 as the seed makes it (%s)" % plain.get("id"))
	for key in ["size:0", "size:3", "shape:0", "shape:4", "defences:0", "defences:2", "fleet:0", "fleet:2", "helicopters:0", "helicopters:1"]:
		_check(_chip(key) != null, "the tab has the chip %s" % key)
	_check(_chip("size:0").button_pressed and _chip("shape:0").button_pressed and _chip("defences:1").button_pressed
		and _chip("fleet:1").button_pressed and _chip("helicopters:0").button_pressed, "the usual is on: any, any, normal, standard, on")

	# Large: the same seed, another map, and the id says so.
	await _press("size:3")
	var large: Dictionary = _main.get("_selected")
	_check(large.get("id") == "random:12:large" and str(large.get("kind", "")).begins_with("large "), "LARGE makes it large: %s, %s" % [large.get("id"), large.get("kind")])
	_check(int(Progress.setting("random_size", -1)) == MapGenerator.Size.LARGE and _chip("size:3").button_pressed, "the pick is saved and its chip on")
	_check(_main.get("_random_seed") == 12, "the seed stays")

	# Small: no isthmus or bend to pick; a bend: no small.
	await _press("size:1")
	_check(_chip("shape:2").disabled and _chip("shape:3").disabled and not _chip("shape:1").disabled and not _chip("shape:4").disabled,
		"SMALL greys out ISTHMUS and BEND")
	await _press("size:0")
	await _press("shape:3")
	var bend: Dictionary = _main.get("_selected")
	_check(_chip("size:1").disabled and not _chip("size:2").disabled, "BEND greys out SMALL")
	_check(bend.get("id") == "random:12:bend" and " bend" in str(bend.get("kind", "")) and not str(bend.get("kind", "")).begins_with("small"),
		"BEND makes a bend, not a small one: %s" % bend.get("kind"))
	await _press("shape:0")

	# Defences, fleet, helicopters.
	var normal_turrets := _turrets(_main.get("_selected")["rfm"])
	await _press("defences:2")
	var heavy: Dictionary = _main.get("_selected")
	_check(heavy.get("id") == "random:12:heavy" and _turrets(heavy["rfm"]) > normal_turrets, "HEAVY has more turrets (%d to %d)" % [_turrets(heavy["rfm"]), normal_turrets])
	await _press("defences:1")
	await _press("fleet:2")
	await _press("helicopters:1")
	var rules: Dictionary = _main.get("_selected")
	var m: RfmMap = rules["rfm"]
	_check(rules.get("id") == "random:12:large-fleet:no-helicopters" and [m.jeep_lives, m.tank_lives, m.helicopter_lives, m.asv_lives] == [12, 5, 0, 5],
		"a LARGE fleet with helicopters OFF: %s, %s" % [rules.get("id"), [m.jeep_lives, m.tank_lives, m.helicopter_lives, m.asv_lives]])
	_check(m.tiles == (plain["rfm"] as RfmMap).tiles, "and the land is the seed's own")
	_check(_chip("helicopters:1").has_focus(), "the chip pressed keeps the focus when the tab is built again")

	# Another map keeps the picks.
	(_tagged(_main, "reroll") as BaseButton).pressed.emit()
	await process_frame
	var another: Dictionary = _main.get("_selected")
	_check(str(another.get("id", "")).ends_with(":large-fleet:no-helicopters") and another.get("id") != rules.get("id"), "ANOTHER MAP keeps the picks: %s" % another.get("id"))

	# A map asked for by its id.
	var by_id: Dictionary = _main.call("_map_by_id", "random:12:large:atoll:heavy:no-helicopters")
	_check(by_id.get("kind", "").begins_with("large atoll") and (by_id["rfm"] as RfmMap).helicopter_lives == 0, "an id with its options gives that map: %s" % by_id.get("kind"))
	var solo: Dictionary = _main.call("_map_by_id", "random:solo12:small")
	_check(solo.get("playerMode") == "1player" and str(solo.get("kind", "")).begins_with("small ") and not (solo["rfm"] as RfmMap).multiplayer, "a one-player id too: %s" % solo.get("kind"))
	var old: Dictionary = _main.call("_map_by_id", "random:12")
	_check((old["rfm"] as RfmMap).tiles == MapGenerator.generate(12).tiles, "a plain id is the plain map")

	# Medals: not on a map made easier than the usual, and the tab says so.
	_check(Game.medals_count("random:12") and Game.medals_count("random:solo12:large:atoll:heavy:small-fleet:no-helicopters")
		and Game.medals_count("2player_l1_rfmap101"), "medals count on a plain random map, a harder one and a shipped map")
	_check(not Game.medals_count("random:12:light") and not Game.medals_count("random:12:large-fleet")
		and not Game.medals_count("random:solo12:small:light:no-helicopters") and not Game.medals_count("custom:mine.rfm"),
		"but not with light defences or a large fleet, nor on a map from the editor")
	_check(_says(_main, "no medals"), "the tab says no medals while the large fleet is picked")
	await _press("fleet:1")
	_check(not _says(_main, "no medals"), "and no longer once the fleet is standard again")
	await _press("defences:0")
	_check(_says(_main, "no medals"), "nor does it with light defences")
	await _press("defences:1")

	# A pair saved that doesn't fit lets go of the size.
	Progress.set_setting("random_size", MapGenerator.Size.SMALL)
	Progress.set_setting("random_shape", MapGenerator.Shape.ISTHMUS)
	var o: Dictionary = load("res://scripts/main.gd").call("_random_options")
	_check(o["size"] == -1 and o["shape"] == MapGenerator.Shape.ISTHMUS, "a saved small isthmus becomes any size")

	for k: String in KEYS:
		if saved[k] == null:
			Progress.set_setting(k, _usual(k))
		else:
			Progress.set_setting(k, saved[k])
	_main.queue_free()
	await process_frame
	_finish()


func _usual(key: String) -> Variant:
	return {"random_size": -1, "random_shape": -1, "random_defences": 1, "random_fleet": 1, "random_helicopters": true}[key]


func _reset() -> void:
	for k: String in KEYS:
		Progress.set_setting(k, _usual(k))


func _press(key: String) -> void:
	var chip := _chip(key)
	if chip == null or chip.disabled:
		_check(false, "the chip %s can be pressed" % key)
		return
	chip.grab_focus()
	chip.pressed.emit()
	await process_frame
	await process_frame


func _chip(key: String) -> Chip:
	return _tagged(_main, key) as Chip


## The control tagged with that focus key (a greyed-out one too).
func _tagged(from: Node, key: String) -> Control:
	if from is Control and str(from.get_meta("focus_key", "")) == key and not from.is_queued_for_deletion():
		return from
	for c in from.get_children():
		var hit := _tagged(c, key)
		if hit:
			return hit
	return null


## Whether a label somewhere under `from` has those words.
func _says(from: Node, words: String) -> bool:
	if from is Label and not from.is_queued_for_deletion() and words in (from as Label).text.to_lower():
		return true
	for c in from.get_children():
		if _says(c, words):
			return true
	return false


func _turrets(m: RfmMap) -> int:
	var n := 0
	for id in m.tiles:
		if MapRules.is_turret(id):
			n += 1
	return n
