## Title backdrop (`scripts/main.gd`): our generated map TITLE_SEED, not a shipped level, saved as TITLE_MAP; a turret
## head on every turret, holding fire (`Turrets.truce`); and the squad parked on open sand at TITLE_FOCUS, with turrets
## in view. A change to the map generator can move things about, so this says when TITLE_FOCUS no longer fits, and when
## the saved map no longer matches the generator. A match or the editor parks the backdrop; the menus take it back.
##   Godot --headless --path . -s tests/title_test.gd
extends "res://tests/test_base.gd"

const SQUAD := ["Tank", "Asv", "Jeep", "Helicopter"]

func _init() -> void:
	verbose = false


func _initialize() -> void:
	var main_script: GDScript = load("res://scripts/main.gd")
	var seed_value: int = main_script.TITLE_SEED
	var focus: Vector2 = main_script.TITLE_FOCUS
	var generated := MapGenerator.generate(seed_value, 2)
	var saved := RfmMap.load_path(main_script.TITLE_MAP)
	_check(saved != null and saved.to_bytes() == generated.to_bytes(),
		"%s is the map the generator makes from seed %d (save it again if the generator changed)" % [main_script.TITLE_MAP, seed_value])
	var w := MapWorld.new()
	w.load_rfm(generated)
	var main: Node = main_script.new()
	root.add_child(main)
	await process_frame
	var backdrop := main.get("_backdrop") as Node3D
	_check(backdrop != null, "the title menu has its backdrop")
	var near := w.turrets.filter(func(c: Vector2i) -> bool: return w.cell_center(c.x, c.y).distance_to(focus) <= 26.0).size()
	_check(near >= 3, "turrets in view of the squad (%d within 26 wu of the focus)" % near)
	if backdrop:
		var turrets := backdrop.get_node_or_null("Turrets") as Turrets
		_check(turrets != null, "the backdrop has its turrets")
		if turrets:
			_check(not w.turrets.is_empty() and turrets.get_child_count() == w.turrets.size(),
				"a head on each of the map's %d turrets (got %d)" % [w.turrets.size(), turrets.get_child_count()])
			_check(turrets.truce, "the turrets hold fire")
		for n: String in SQUAD:
			var v := backdrop.get_node_or_null(n) as Node3D
			_check(v != null, "the squad has its %s" % n)
			if v:
				var p := Vector2(v.position.x, -v.position.z)
				var c := w.cell_at(p.x, p.y)
				_check(p.distance_to(focus) <= 16.0, "the %s is parked near the focus (%.1f wu away)" % [n, p.distance_to(focus)])
				_check(w.solid_class(c.x, c.y) == "" and w.water_level(p.x, p.y) == 0, "the %s is on open sand" % n)
	# A match or the editor parks it (out of the tree, music stopped); the menu takes the same one back.
	var first_map: RfmMap = main.get("_title_map")
	main.call("_park_backdrop")
	await process_frame
	_check(is_instance_valid(backdrop) and not backdrop.is_inside_tree(), "a match parks the backdrop out of the tree")
	_check(main.get("_menu_audio") == null, "the title music stops for the match")
	main.call("_show_title")
	await process_frame
	var again := main.get("_backdrop") as Node3D
	_check(again == backdrop and again.is_inside_tree(), "the menu takes the parked backdrop back instead of building it again")
	_check((main.get("_backdrop_cam") as Camera3D).current, "its camera is the current one again")
	_check(main.get("_menu_audio") != null, "the title music plays again")
	_check(first_map != null and main.get("_title_map") == first_map, "the title map is read only once")
	# New team colours while it was parked: built again in them.
	main.call("_park_backdrop")
	var colours := TeamPalette.chosen()
	TeamPalette.use([colours[1], colours[0]])
	main.call("_show_title")
	await process_frame
	var rebuilt := main.get("_backdrop") as Node3D
	_check(rebuilt != null and rebuilt != backdrop and rebuilt.is_inside_tree(), "new team colours build the backdrop again")
	if rebuilt:
		var heads := rebuilt.get_node_or_null("Turrets")
		_check(heads != null and heads.get_child_count() == w.turrets.size(), "the rebuilt backdrop has every turret head")
	TeamPalette.use(colours)
	main.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("map %d: %d turrets, %d in view of the squad" % [seed_value, w.turrets.size(), near])
	print("OK" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
