## Team colours (`TeamPalette`): brown and green by default, a pick changes models, radar and UI together, picking the
## other side's colour swaps the two, bad input falls back to the defaults, and Training's defences are green (brown
## when you took green).
##   Godot --headless --path godot -s tests/team_palette_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _initialize() -> void:
	var saved_setting = Progress.setting("team_colors", null)
	TeamPalette.use(TeamPalette.DEFAULT)
	_check(Models.team_color(0) == Color(0.42, 0.29, 0.17) and Models.team_color(1) == Color(0.4, 0.46, 0.24), "defaults are the original brown and green")
	_check(TeamPalette.team_name(0) == "Brown" and TeamPalette.team_name(1) == "Green", "default names")
	var before := Models.gate_leaf(2.0, 0)
	TeamPalette.use([3, 4])
	_check(Models.team_color(0) == TeamPalette.PRESETS[3]["paint"], "team 0 paint follows the pick")
	_check(TeamPalette.wall(1) == TeamPalette.PRESETS[4]["wall"] and TeamPalette.ui(1) == TeamPalette.PRESETS[4]["ui"], "radar and UI follow the pick")
	_check(Models.gate_leaf(2.0, 0) != before, "cached team meshes are rebuilt after a change")
	_check(TeamPalette.sanitize([2, 2]) == TeamPalette.DEFAULT, "a clash falls back to the defaults")
	_check(TeamPalette.sanitize([0, 99]) == TeamPalette.DEFAULT and TeamPalette.sanitize([]) == TeamPalette.DEFAULT, "bad input falls back")
	Progress.set_setting("team_colors", [0, 1])
	TeamPalette.save(0, 1)
	_check(TeamPalette.saved() == [1, 0], "taking the other side's colour swaps them")
	TeamPalette.save(1, 5)
	_check(TeamPalette.saved() == [1, 5], "a free colour is just taken")
	_check(TeamPalette.training() == [1, 0], "training: your pick against the defences in brown when you took green")
	Progress.set_setting("team_colors", [0, 5])
	_check(TeamPalette.training() == [0, 1], "training: the defences are green whatever player 2 picked")
	_check(Progress.save_path().get_file() == "progress-script-runs.json", "a script run keeps its own save")
	Progress.set_setting("team_colors", saved_setting if saved_setting != null else [0, 1])
	TeamPalette.use(TeamPalette.DEFAULT)
	for f in failures:
		printerr(f)
	print("OK" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
