## Recomp Launcher's setup step (`Prepare`) on a made-up disc (`disc_fixture.gd`), into a scratch data folder: a folder
## that isn't Return Fire is refused with a wrong-input line; without a copy and nothing read yet, it asks for one; a
## copy is read with progress lines that only go up, ending at 1, and a stopped run's leftovers go first; run again
## (a new release), or without the copy (keeps_copy), it's already built; a different copy is read again; files of an
## older format are read again with the copy and will do without it.
##   Godot --headless --path . -s tests/prepare_test.gd
extends "res://tests/test_base.gd"

const Fixture := preload("res://tests/disc_fixture.gd")

var _dir := OS.get_user_data_dir().path_join("prepare-test")


func _initialize() -> void:
	OriginalImport._remove_tree(_dir)
	var data := _dir.path_join("data")
	DirAccess.make_dir_recursive_absolute(data)
	GamePaths.data_override = data
	GamePaths.dev_media = false
	GamePaths.refresh()

	var empty := _dir.path_join("not a disc")
	DirAccess.make_dir_recursive_absolute(empty)
	var r := _run(empty)
	_check(r[0] != 0 and r[1].any(func(l: String) -> bool: return l.begins_with("wrong-input game ")),
		"a folder that isn't Return Fire: wrong-input game, and a failed exit: %s" % [r])

	r = _run("")
	_check(r[0] != 0 and not r[1].is_empty() and not r[1][-1].begins_with("progress"),
		"no copy and nothing read yet: it fails, saying why last: %s" % [r])

	var disc := Fixture.write_folder(_dir.path_join("disc"))
	DirAccess.make_dir_recursive_absolute(GamePaths.original_dir() + ".importing")
	r = _run(disc)
	var shares: Array = r[1].filter(func(l: String) -> bool: return l.begins_with("progress ")).map(
		func(l: String) -> float: return float(l.split(" ")[1]))
	_check(r[0] == 0, "the copy is read: exit 0 (%s)" % [r])
	_check(shares.size() >= 2 and shares[0] == 0.0 and shares[-1] == 1.0, "progress starts at 0 and ends at 1: %s" % [shares])
	var up := true
	for i in range(1, shares.size()):
		up = up and shares[i] >= shares[i - 1]
	_check(up, "progress only goes up")
	_check(r[1].all(func(l: String) -> bool: return l.begins_with("progress ") and l.split(" ", false).size() >= 3),
		"every line is progress <share> <text>")
	_check(str(OriginalImport.manifest().get("source")) == disc and GamePaths.has_media(), "the files are in, from that copy")
	_check(not DirAccess.dir_exists_absolute(GamePaths.original_dir() + ".importing"), "a stopped run's leftovers are gone")

	r = _run(disc)
	_check(r == [0, ["progress 1 Already built"]], "the same copy again (a new release): already built")
	r = _run("")
	_check(r == [0, ["progress 1 Already built"]], "no copy (keeps_copy) with the files in: already built")

	var path := GamePaths.original_dir().path_join(OriginalImport.MANIFEST)
	var old := OriginalImport.manifest()
	old["format"] = OriginalImport.PLAYABLE_FORMAT
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(old))
	r = _run("")
	_check(r == [0, ["progress 1 Already built"]], "an older format without the copy: still plays")
	r = _run(disc)
	_check(r[0] == 0 and r[1].size() > 1 and int(OriginalImport.manifest()["format"]) == OriginalImport.FORMAT, "with the copy it is read again")

	var other := Fixture.write_folder(_dir.path_join("other disc"))
	r = _run(other)
	_check(r[0] == 0 and r[1].size() > 1 and str(OriginalImport.manifest().get("source")) == other, "a different copy is read again")

	OriginalImport._remove_tree(_dir)
	_finish()


## [exit code, printed lines] of a setup step run.
func _run(source: String) -> Array:
	var lines: Array[String] = []
	var code := Prepare.run(source, func(l: String) -> void: lines.append(l))
	return [code, lines]
