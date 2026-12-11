## DiscReader reads the same made-up disc (`disc_fixture.gd`) from a nested folder copy, an ISO image with 2048-byte
## sectors, a raw 2352-byte image through a cue sheet whose case doesn't match, a zip, and a zip holding an image; it
## refuses a folder without the game's files and says why.
##   Godot --headless --path godot -s tests/disc_reader_test.gd
extends SceneTree

const Fixture := preload("res://tests/disc_fixture.gd")

var failures: Array[String] = []
var _dir := OS.get_user_data_dir().path_join("disc-reader-test")


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("FAIL  " + what)
		failures.append(what)


func _initialize() -> void:
	OriginalImport._remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir)
	var files := Fixture.files()

	Fixture.write_folder(_dir.path_join("folder"))
	_done(_same(DiscReader.open(_dir.path_join("folder")), files, "folder copy"))

	_save("disc.iso", Fixture.iso(false))
	var iso := DiscReader.open(_dir.path_join("disc.iso"))
	_same(iso, files, "ISO image")
	if iso:
		_check(iso.volume == "RFIRE TEST", "the volume name is read (%s)" % iso.volume)
		var score := files["SOUND/SCORE.WAV"] as PackedByteArray
		_check(iso.read("SOUND/SCORE.WAV", 2000, 100) == score.slice(2000, 2100), "a range inside a file reads right")
		iso.close()

	_save("game.bin", Fixture.iso(true))
	FileAccess.open(_dir.path_join("game.cue"), FileAccess.WRITE).store_string("FILE \"GAME.BIN\" BINARY\n  TRACK 01 MODE1/2352\n    INDEX 01 00:00:00\n")
	var cue := DiscReader.open(_dir.path_join("game.cue"))
	_same(cue, files, "raw image through a cue sheet")
	if cue:
		var score := files["SOUND/SCORE.WAV"] as PackedByteArray
		_check(cue.read("SOUND/SCORE.WAV", 2040, 20) == score.slice(2040, 2060), "a range across a raw sector edge reads right")
		cue.close()

	var zp := ZIPPacker.new()
	zp.open(_dir.path_join("copy.zip"))
	for path: String in files:
		zp.start_file("Return Fire/" + path)
		zp.write_file(files[path])
		zp.close_file()
	zp.close()
	_done(_same(DiscReader.open(_dir.path_join("copy.zip")), files, "zip of the files"))

	zp = ZIPPacker.new()
	zp.open(_dir.path_join("image.zip"))
	zp.start_file("RFIRE US.iso")
	zp.write_file(Fixture.iso(false))
	zp.close_file()
	zp.close()
	_done(_same(DiscReader.open(_dir.path_join("image.zip")), files, "zip holding a disc image"))

	# The download folder holding only the image is fine too.
	DirAccess.make_dir_recursive_absolute(_dir.path_join("downloads"))
	DirAccess.copy_absolute(_dir.path_join("disc.iso"), _dir.path_join("downloads/RFIRE US.iso"))
	_done(_same(DiscReader.open(_dir.path_join("downloads")), files, "a folder holding the image"))

	DirAccess.make_dir_recursive_absolute(_dir.path_join("empty/Photos"))
	var none := DiscReader.open(_dir.path_join("empty"))
	_check(none == null, "a folder without the game is refused")
	_check(DiscReader.last_error.contains("WORLDS"), "and the reason names what was missing (%s)" % DiscReader.last_error)

	OriginalImport._remove_tree(_dir)
	for f in failures:
		push_error(f)
	print("OK" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)


func _save(name: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(_dir.path_join(name), FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _done(r: DiscReader) -> void:
	if r:
		r.close()


func _same(r: DiscReader, files: Dictionary, what: String) -> DiscReader:
	_check(r != null, "%s opens (%s)" % [what, DiscReader.last_error])
	if r == null:
		return null
	var want := PackedStringArray()
	for p: String in files:
		want.append(p.to_upper())
	want.sort()
	_check(r.list() == want, "%s lists the disc's files from its root: %s" % [what, r.list()])
	for p: String in files:
		_check(r.read(p.to_lower()) == files[p], "%s reads %s whatever the case" % [what, p])
	_check(r.list("WORLDS/", ".rfm").size() == 2, "%s lists the maps by folder and extension" % what)
	return r
