## OriginalImport brings a made-up disc (`disc_fixture.gd`) into a scratch data folder in the game's layout (lower-case
## maps, upper-case sound names, the film's frames), writes the manifest, and GamePaths switches to it; a SCORE.WAV that
## isn't the original's is skipped, not cut up wrong; a failed import leaves the copy in use alone.
## With RF_DISC set to a real Return Fire CD (folder, .iso, .cue or .zip) it imports that too and checks the counts.
##   Godot --headless --path . -s tests/original_import_test.gd
##   RF_DISC="$HOME/Downloads/RFIRE US.iso" Godot --headless --path . -s tests/original_import_test.gd
extends "res://tests/test_base.gd"

const Fixture := preload("res://tests/disc_fixture.gd")

var _dir := OS.get_user_data_dir().path_join("original-import-test")


func _init() -> void:
	verbose = false


func _initialize() -> void:
	OriginalImport._remove_tree(_dir)
	var data := _dir.path_join("data")
	DirAccess.make_dir_recursive_absolute(data)
	GamePaths.data_override = data
	GamePaths.dev_media = false
	GamePaths.refresh()
	var disc := Fixture.write_folder(_dir.path_join("disc"))

	var r := DiscReader.open(disc)
	_check(r != null, "the made-up disc opens")
	if r:
		_check(OriginalImport.survey(r) == {"maps": 2, "sounds": 2, "music": true, "films": 2}, "the survey counts it: %s" % OriginalImport.survey(r))
		var imp := OriginalImport.new(r, disc)
		_check(imp.run(), "the import works (%s)" % imp.error)
		r.close()
		var o := GamePaths.original_dir()
		_check(FileAccess.file_exists(o.path_join("maps/1player/level1/rfmap001.rfm")), "maps land in maps/<mode>/<level>/, lower case")
		_check(FileAccess.get_file_as_bytes(o.path_join("maps/2player/level1/rfmap101.rfm")) == Fixture.files()["WORLDS/2PLAYER/LEVEL1/RFMAP101.RFM"], "map bytes are copied as they are")
		_check(FileAccess.file_exists(o.path_join("sound/wav/BEACON.wav")), "SDT sounds become wav/NAME.wav")
		_check(FileAccess.file_exists(o.path_join("sound/wav/DING.wav")), "a lower-case SDT name comes out upper case")
		_check(not DirAccess.dir_exists_absolute(o.path_join("sound/music")), "a SCORE.WAV that isn't the original's gives no music")
		_check(FileAccess.file_exists(o.path_join("win1/0002.jpg")) and FileAccess.file_exists(o.path_join("win1/audio.wav")), "the victory film is converted")
		_check(FileAccess.file_exists(o.path_join("intro/rf/0002.jpg")) and FileAccess.file_exists(o.path_join("intro/rf/audio.wav")), "and the intro's title film")
		var still := Image.load_from_file(o.path_join("intro/silent.png"))
		_check(still != null and still.get_size() == Vector2i(4, 4) and still.get_pixel(1, 1).is_equal_approx(Color8(200, 100, 50)), "the intro's still becomes a PNG")
		# Vehicle icons from ART/ART.CAR: icons/<name>.png, the fixture's pixels, read back through VehicleIcons.
		for icon: String in ArtCar.ICONS:
			_check(FileAccess.file_exists(o.path_join("icons/%s.png" % icon)), "the %s icon comes from Art.car" % icon)
		var m := OriginalImport.manifest()
		_check(int(m.get("maps", 0)) == 2 and int(m.get("sounds", 0)) == 2 and int(m.get("films", 0)) == 2 and int(m.get("stills", 0)) == 1, "the manifest has the counts: %s" % m)
		_check(str(m.get("source", "")) == disc, "the manifest remembers where the copy came from")
		GamePaths.refresh()
		_check(GamePaths.media() == o, "the game now reads from the imported copy (%s)" % GamePaths.media())
		_check(VictoryClip.dir_for_level(1).begins_with(o), "victory films come from it too")
		var tex := VehicleIcons.texture("helicopter")
		var img := tex.get_image() if tex else null
		_check(img != null and img.get_size() == Vector2i(16, 16), "VehicleIcons reads the imported helicopter icon")
		if img:
			var n := ArtCar.ICONS.keys().find("heli")
			var wrong := 0
			for y in 16:
				for x in 16:
					var i := Fixture.icon_index(n, x, y)
					var want := Color(0, 0, 0, 0) if i == 0 else Color8(i, 255 - i, (i * 7) % 256)
					if not img.get_pixel(x, y).is_equal_approx(want):
						wrong += 1
			_check(wrong == 0, "its pixels are Art.car's, colour 0 clear (%d wrong)" % wrong)
		_check(ArtCar.sprite("not an art file".to_ascii_buffer(), 2161) == null, "ArtCar turns down a file that isn't one")
		_check(int(m.get("icons", 0)) == 4, "the manifest counts the icons: %s" % m)

		# A failed import (nothing to read) keeps the copy that works.
		var empty := _dir.path_join("empty")
		DirAccess.make_dir_recursive_absolute(empty.path_join("WORLDS"))
		var bad := DiscReader.open(empty)
		if bad:
			var imp2 := OriginalImport.new(bad, empty)
			_check(not imp2.run(), "a copy without maps doesn't import")
			_check(imp2.error != "", "and says why")
		_check(FileAccess.file_exists(o.path_join("maps/1player/level1/rfmap001.rfm")), "the earlier copy is still there")
		_check(not DirAccess.dir_exists_absolute(o + ".importing"), "no half-done folder is left behind")

	var real := OS.get_environment("RF_DISC")
	if real != "":
		_real_disc(real)

	GamePaths.data_override = ""
	GamePaths.dev_media = true
	GamePaths.refresh()
	OriginalImport._remove_tree(_dir)
	for f in failures:
		push_error(f)
	print("OK" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)


func _real_disc(path: String) -> void:
	var r := DiscReader.open(path)
	_check(r != null, "the real disc opens (%s)" % DiscReader.last_error)
	if r == null:
		return
	var imp := OriginalImport.new(r, path)
	_check(imp.run(), "the real disc imports (%s)" % imp.error)
	r.close()
	_check(imp.counts == {"maps": 204, "sounds": 40, "music": OriginalImport.MUSIC.size(), "films": 7, "stills": 3, "icons": 4}, "all of it comes in: %s" % imp.counts)
	GamePaths.refresh()
	var tank := ResourceLoader.load(GamePaths.sound_dir().path_join("music/tank.res")) as AudioStreamWAV
	_check(tank != null and absf(tank.get_length() - 417.56) < 0.1, "the tank music is Mars, 417.6 s")
	_check(tank != null and tank.loop_mode == AudioStreamWAV.LOOP_FORWARD, "and it loops")
	var found := ResourceLoader.load(GamePaths.sound_dir().path_join("music/discovery.res")) as AudioStreamWAV
	_check(found != null and absf(found.get_length() - 11.33) < 0.1 and found.loop_mode == AudioStreamWAV.LOOP_DISABLED, "the Hallelujah (a flag house falls) is 11.3 s, once")
	var win := ResourceLoader.load(GamePaths.sound_dir().path_join("music/win.res")) as AudioStreamWAV
	_check(win != null and absf(win.get_length() - 8.14) < 0.1 and win.loop_mode == AudioStreamWAV.LOOP_FORWARD, "a win plays the William Tell finale, 8.1 s, looping")
	var heli_end := ResourceLoader.load(GamePaths.sound_dir().path_join("music/heli_death.res")) as AudioStreamWAV
	_check(heli_end != null and absf(heli_end.get_length() - 2.14) < 0.1 and heli_end.loop_mode == AudioStreamWAV.LOOP_DISABLED, "the helicopter's ending is 2.1 s, once")
	_check(FileAccess.file_exists(GamePaths.sound_dir().path_join("wav/Drums.wav")), "the title's drum roll comes in")
	print("real disc: ", imp.counts)
