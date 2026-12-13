## The original's sound records (`Audio.RECORDS`, `Audio.LOOP_DB`) and engine loops (`Game.ENGINE`): each record
## names a file and a volume no louder than 0 dB; an engine runs at its low rate parked and at its high rate at
## 1 px/tick (7.5 wu/s, `sub_41D8C0`). With the original's files present, every file the records name is there.
##   Godot --headless --path . -s tests/sound_records_test.gd
extends SceneTree


func _initialize() -> void:
	var failures: Array[String] = []
	for key in Audio.RECORDS:
		var r: Array = Audio.RECORDS[key]
		if not (r[0] is String) or float(r[1]) > 0.0:
			failures.append("%s: %s (want a file and a volume ≤ 0 dB)" % [key, r])
	var v := Vehicle.new()
	for kind in ["tank", "asv", "jeep"]:
		var e: Array = Game.ENGINE[kind]
		v.kind = kind
		v.horizontal_speed = 0.0
		var parked := Game.engine_pitch(v)
		v.horizontal_speed = 7.5
		var full := Game.engine_pitch(v)
		print("%-5s engine %s: parked %.0f Hz, 1 px/tick %.0f Hz" % [kind, e[0], parked * 11025.0, full * 11025.0])
		if absf(parked * 11025.0 - float(e[1])) > 0.5 or absf(full * 11025.0 - float(e[2])) > 0.5:
			failures.append("%s engine: %.1f / %.1f Hz (want %s / %s)" % [kind, parked * 11025.0, full * 11025.0, e[1], e[2]])
	v.free()
	if GamePaths.has_media():
		var files := {}
		for key in Audio.RECORDS:
			files[Audio.RECORDS[key][0]] = true
		for key in Audio.LOOP_DB:
			files[key] = true
		for f in files:
			if not FileAccess.file_exists(GamePaths.sound_dir().path_join("wav/%s.wav" % f)):
				failures.append("no wav/%s.wav among the original's sounds" % f)
		print("%d sound files checked" % files.size())
	else:
		print("(the original's files aren't here: the sound files weren't checked)")
	for f in failures:
		printerr(f)
	print("FAIL" if failures else "OK")
	quit(1 if failures else 0)
