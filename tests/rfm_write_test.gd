## RFM writer: the header matches the web editor's byte for byte, and every retail map survives save → load with
## its tiles and settings intact.
##   Godot --headless --path . -s tests/rfm_write_test.gd
extends SceneTree

const FIELDS := ["multiplayer", "author", "map_name", "difficulty", "jeep_lives", "helicopter_lives", "tank_lives",
	"asv_lives", "drones", "mines"]


func _initialize() -> void:
	if preload("res://tests/needs_original.gd").skip(self):
		return
	var failures: Array[String] = []
	# Same input as the fixture, which was written by `createMapHeaderBytes` (src/game/maps/rfmHeader.ts).
	var m := RfmMap.blank()
	m.multiplayer = true
	m.author = "Test Author"
	m.map_name = "Fixture Island"
	m.difficulty = 7
	m.asv_lives = 2
	m.helicopter_lives = 4
	m.jeep_lives = 6
	m.tank_lives = 1
	m.drones = 3
	m.mines = 10
	var web := FileAccess.get_file_as_bytes("res://tests/fixtures/header_web.bin")
	if m.header_bytes() != web:
		failures.append("header differs from the web editor's (%d vs %d bytes)" % [m.header_bytes().size(), web.size()])
	if m.to_bytes().size() != 16746:
		failures.append("saved map is %d bytes, want 16746" % m.to_bytes().size())

	# A name as long as the editor allows, or longer, must not overrun the VHCL / LEVL tags.
	var long := RfmMap.blank()
	long.map_name = "N".repeat(300)
	long.jeep_lives = 5
	long.tank_lives = 7
	long.difficulty = 4
	var lb := RfmMap.parse(long.to_bytes())
	if lb == null or lb.jeep_lives != 5 or lb.tank_lives != 7 or lb.difficulty != 4 or lb.map_name.length() != RfmMap.MAX_NAME:
		failures.append("a long name corrupts the header")

	var media := GamePaths.media()
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var checked := 0
	for entry in maps:
		var a := RfmMap.load_path(media + str(entry["path"]))
		var b := RfmMap.parse(a.to_bytes())
		if b == null or b.tiles != a.tiles:
			failures.append("%s: tiles changed" % entry["id"])
			continue
		for f in FIELDS:
			# Retail maps without a VHCL chunk read back with defaults, which the writer then stores explicitly.
			if a.get(f) != b.get(f):
				failures.append("%s: %s %s → %s" % [entry["id"], f, a.get(f), b.get(f)])
		checked += 1
	print("round-tripped %d maps" % checked)
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
