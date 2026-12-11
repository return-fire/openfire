## Online high-scores tab: the party worker's board JSON turns into display rows; malformed entries are dropped.
##   Godot --headless --path godot -s tests/online_board_test.gd
extends SceneTree


func _initialize() -> void:
	var failures: Array[String] = []
	var main_script: GDScript = load("res://scripts/main.gd")
	var maps := [{"id": "map-a", "name": "Alpha"}]
	var data: Variant = JSON.parse_string('{"entries": [
		{"name": "Ace", "wins": 3, "losses": 1, "kills": 12, "bestTimes": {"map-a": 125000, "map-b": 200000}},
		{"name": "", "wins": 1, "losses": 0, "kills": 0, "bestTimes": {}},
		{"name": "Neg", "wins": -1, "losses": 0, "kills": 0},
		{"name": "Bravo", "wins": 1, "losses": 2, "kills": "x"},
		{"name": "Charlie", "wins": 0, "losses": 1, "kills": 2, "bestTimes": {"map-c": "fast"}},
		"junk"
	]}')
	var rows: Array = main_script.online_board_rows(data, maps)
	if rows.size() != 2:
		failures.append("expected 2 valid rows, got %d" % rows.size())
	else:
		var ace: Dictionary = rows[0]
		if ace["name"] != "Ace" or ace["rank"] != 1 or ace["wins"] != 3 or ace["losses"] != 1 or ace["kills"] != 12:
			failures.append("Ace row wrong: %s" % ace)
		if ace["best"] != "2:05 (Alpha)":
			failures.append("Ace fastest run should be 2:05 on Alpha, got %s" % ace["best"])
		var charlie: Dictionary = rows[1]
		if charlie["rank"] != 2 or charlie["best"] != "—":
			failures.append("Charlie row wrong: %s" % charlie)
	for bad in [null, [], {"error": "x"}, {"entries": "x"}]:
		if not main_script.online_board_rows(bad, maps).is_empty():
			failures.append("non-board %s should give no rows" % [bad])
	if failures.is_empty():
		print("online_board_test: OK")
	else:
		for f in failures:
			push_error(f)
		print("online_board_test: FAILED (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
