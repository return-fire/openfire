## The update check (`Updater`) and the launcher's update screen: versions order the way people read them, each system
## gets its own file from a release, the notes come out as plain lines, a download is checked, unpacked and swapped in
## (and a swap that can't finish puts everything back), and the launcher's lamp, U, S and Esc do what the screen says.
## The title shows the version in its corner. Works on scratch folders only; never touches the network.
##   Godot --headless --path . -s tests/updater_test.gd
extends "res://tests/test_base.gd"

var _dir := OS.get_user_data_dir().path_join("updater-test")


func _initialize() -> void:
	Updater.remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir.path_join("data"))
	GamePaths.data_override = _dir.path_join("data")
	GamePaths.dev_media = false
	GamePaths.refresh()
	_versions()
	_assets()
	_notes()
	_files()
	_run.call_deferred()


func _versions() -> void:
	_check(Updater.newer("0.2.0", "0.1.0"), "0.2.0 is newer than 0.1.0")
	_check(Updater.newer("0.10.0", "0.9.2"), "0.10.0 is newer than 0.9.2 (numbers, not text)")
	_check(Updater.newer("v1.0.0", "0.9"), "a leading v is ignored, and a missing part counts as 0")
	_check(not Updater.newer("0.1.0", "0.1.0"), "the same version isn't newer")
	_check(not Updater.newer("0.1.0", "0.2.0"), "an older one isn't newer")
	_check(Updater.newer("1.0.0", "1.0.0-beta.2"), "a release is newer than its own pre-release")
	_check(Updater.newer("1.0.0-beta.10", "1.0.0-beta.9"), "pre-releases count up by number")
	_check(not Updater.newer("1.0.0-beta.2", "1.0.0"), "a pre-release isn't newer than its release")
	_check(Updater.current_version() == str(ProjectSettings.get_setting("application/config/version")), "the version is project.godot's")


func _release_json() -> Dictionary:
	var assets := []
	for n in ["OpenFire-v0.2.0-Windows-x64.zip", "OpenFire-v0.2.0-macOS-universal.zip", "OpenFire-v0.2.0-Linux-x64.tar.gz"]:
		assets.append({"name": n, "browser_download_url": "https://example.invalid/" + n, "size": 1000, "digest": "sha256:ab"})
	return {"tag_name": "v0.2.0", "draft": false, "prerelease": false, "html_url": "https://example.invalid/page",
		"body": "", "assets": assets}


func _assets() -> void:
	var json := _release_json()
	_check(Updater.pick_asset(json["assets"], "Windows").get("name") == "OpenFire-v0.2.0-Windows-x64.zip", "Windows gets the Windows zip")
	_check(Updater.pick_asset(json["assets"], "macOS").get("name") == "OpenFire-v0.2.0-macOS-universal.zip", "macOS gets the app's zip")
	_check(Updater.pick_asset(json["assets"], "Linux").get("name") == "OpenFire-v0.2.0-Linux-x64.tar.gz", "Linux gets the tarball")
	_check(Updater.pick_asset(json["assets"], "Android").is_empty(), "a system without a build gets nothing")
	_check(Updater.pick_asset(json["assets"], "macOS").get("digest") == "sha256:ab", "the asset keeps GitHub's checksum")
	var r := Updater.parse_release(json, "Linux")
	_check(r.get("version") == "0.2.0" and r.get("page") == "https://example.invalid/page", "a release reads as version and page")
	json["prerelease"] = true
	_check(Updater.parse_release(json).is_empty(), "a pre-release is never offered")
	json["prerelease"] = false
	json["draft"] = true
	_check(Updater.parse_release(json).is_empty(), "nor a draft")
	_check(Updater.parse_release(null).is_empty() and Updater.parse_release({"tag_name": "nightly"}).is_empty(), "nor anything that isn't a release")


func _notes() -> void:
	var generated := "**You need Return Fire (PC, 1996).** Bring your own copy.\n\nDownload the file for your system.\n\n## What's Changed\n* Menus: the main action is a brass plate by @someone in https://github.com/return-fire/openfire/pull/13\n* Fix the [lift](https://example.invalid) sound by @someone in https://github.com/return-fire/openfire/pull/14\n\n## New Contributors\n* @someone made their first contribution in https://github.com/return-fire/openfire/pull/13\n\n**Full Changelog**: https://github.com/return-fire/openfire/commits/v0.2.0"
	var lines := Updater.notes_lines(generated)
	_check(lines == PackedStringArray(["· Menus: the main action is a brass plate", "· Fix the lift sound"]), "without a tag message, the merged changes, plain: %s" % [lines])
	var tagged := "Faster maps and a new lift sound.\n- Loading takes half as long\n\n" + generated
	lines = Updater.notes_lines(tagged)
	_check(lines == PackedStringArray(["Faster maps and a new lift sound.", "· Loading takes half as long"]), "with a tag message, that message: %s" % [lines])
	_check(Updater.notes_lines("\n".join(range(20).map(func(i: int) -> String: return "line %d" % i))).size() == 6, "at most six lines")
	# Pictures in a tag message go under a heading of their own: the update screen is text, and shows none of it.
	var pictured := "Winter, and day and night.\n- Snow, firs and a grey sea\n\n## Pictures\n\n![Winter on Dawn Crossing](https://raw.githubusercontent.com/return-fire/openfire/v9.9.9/docs/images/winter.jpg)\n\n" + generated
	lines = Updater.notes_lines(pictured)
	_check(lines == PackedStringArray(["Winter, and day and night.", "· Snow, firs and a grey sea"]), "pictures under their own heading stay off the update screen: %s" % [lines])
	lines = Updater.notes_lines(pictured.replace("## Pictures\n\n", ""))
	_check(lines == PackedStringArray(["Winter, and day and night.", "· Snow, firs and a grey sea"]), "and so does a picture without one: %s" % [lines])


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _files() -> void:
	# The checksum GitHub keeps is a SHA-256.
	_write(_dir.path_join("abc.txt"), "abc")
	_check(Updater.sha256(_dir.path_join("abc.txt")) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "SHA-256 of a file")

	# A zip, as the Windows and macOS releases are.
	var zip_path := _dir.path_join("OpenFire-v0.2.0-Windows-x64.zip")
	var zip := ZIPPacker.new()
	zip.open(zip_path)
	for entry in [["RFire.exe", "new program"], ["LICENSE", "new licence"], ["recomplauncher.json", "{}"]]:
		zip.start_file(entry[0])
		zip.write_file((entry[1] as String).to_utf8_buffer())
		zip.close_file()
	zip.close()
	var into := _dir.path_join("zip-out")
	DirAccess.make_dir_recursive_absolute(into)
	_check(Updater.unpack(zip_path, into) == "", "a zip unpacks")
	_check(_read(into.path_join("RFire.exe")) == "new program" and _read(into.path_join("LICENSE")) == "new licence", "with every file in it")

	# The worker thread's whole job: checksum, unpack, and the program must be in there.
	var digest := "sha256:" + Updater.sha256(zip_path)
	var thread := Thread.new()
	thread.start(Updater.check_and_unpack.bind(zip_path, digest, _dir.path_join("thread-out"), "RFire.exe"))
	var err0: String = thread.wait_to_finish()
	_check(err0 == "" and _read(_dir.path_join("thread-out/RFire.exe")) == "new program", "a download whose checksum matches unpacks on a thread: %s" % err0)
	_check(Updater.check_and_unpack(zip_path, "sha256:" + "0".repeat(64), _dir.path_join("bad-out"), "RFire.exe").contains("damaged"), "a checksum that doesn't match stops it")
	_check(Updater.check_and_unpack(zip_path, digest, _dir.path_join("other-out"), "Open Fire.app").contains("doesn't hold"), "so does a download without the program")

	# A tarball, as the Linux release is (the system's tar keeps the program's mode).
	var src := _dir.path_join("tar-src")
	_write(src.path_join("OpenFire.x86_64"), "linux program")
	var tgz := _dir.path_join("OpenFire-v0.2.0-Linux-x64.tar.gz")
	OS.execute("tar", ["-C", src, "-czf", tgz, "OpenFire.x86_64"])
	var tar_out := _dir.path_join("tar-out")
	DirAccess.make_dir_recursive_absolute(tar_out)
	_check(Updater.unpack(tgz, tar_out) == "" and _read(tar_out.path_join("OpenFire.x86_64")) == "linux program", "a tarball unpacks")

	# The swap: the release's program replaces the running one under the player's name for it, the rest by name, and
	# the old files go into the work folder's "old".
	var game := _dir.path_join("game")
	var work := game.path_join(Updater.WORK)
	_write(game.path_join("Open Fire.exe"), "old program")
	_write(game.path_join("LICENSE"), "old licence")
	for n in ["RFire.exe", "LICENSE", "recomplauncher.json"]:
		_write(work.path_join("new").path_join(n), _read(into.path_join(n)))
	var err := Updater.swap(work, game, game.path_join("Open Fire.exe"), "RFire.exe")
	_check(err == "", "the swap goes through: %s" % err)
	_check(_read(game.path_join("Open Fire.exe")) == "new program", "the program is the new one, under the player's name")
	_check(not FileAccess.file_exists(game.path_join("RFire.exe")), "and isn't doubled under the release's name")
	_check(_read(game.path_join("LICENSE")) == "new licence" and FileAccess.file_exists(game.path_join("recomplauncher.json")), "the files beside it are new too")
	_check(_read(work.path_join("old/RFire.exe")) == "old program" and _read(work.path_join("old/LICENSE")) == "old licence", "the old ones wait in the work folder")

	# A swap that can't finish puts everything back. "old/zz" already a folder with something in it: the last move fails.
	Updater.remove_tree(work)
	_write(game.path_join("zz"), "old zz")
	for n in ["RFire.exe", "zz"]:
		_write(work.path_join("new").path_join(n), "newer " + n)
	_write(work.path_join("old/zz/blocker"), "x")
	err = Updater.swap(work, game, game.path_join("Open Fire.exe"), "RFire.exe")
	_check(err != "", "a swap that can't finish says so")
	_check(_read(game.path_join("Open Fire.exe")) == "new program" and _read(game.path_join("zz")) == "old zz", "and leaves the game as it was")
	_check(_read(work.path_join("new/RFire.exe")) == "newer RFire.exe", "with the new files back where they were")

	Updater.remove_tree(work)
	_check(not DirAccess.dir_exists_absolute(work), "the work folder clears away, hidden files and all")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(2)


func _status(l: Launcher) -> String:
	return (l.find_child("Status", true, false) as Label).text


func _panel_text(l: Launcher) -> String:
	return l._text.get_parsed_text()


func _run() -> void:
	root.content_scale_size = Launcher.SIZE
	var l := Launcher.new()
	root.add_child(l)
	await _frames(3)
	_check((l.find_child("Version", true, false) as Label).text == "v" + Updater.current_version(), "the status line ends in the version")

	# Ready to play, and a newer release turns up.
	l._base = Launcher.State.READY
	l._set_state(Launcher.State.READY)
	var r := Updater.parse_release(_release_json())
	r["notes"] = PackedStringArray(["· Faster maps"])
	l._on_update_found(r)
	_check(_status(l).contains("0.2.0 IS OUT, PRESS U"), "the lamp says a new version is out: %s" % _status(l))
	_check(l._lamp_color == "amber", "in amber")

	await _key(KEY_U)
	_check(l.state == Launcher.State.UPDATE, "U opens the update screen")
	var text := _panel_text(l)
	_check(text.contains("OPEN FIRE 0.2.0 IS OUT") and text.contains("You have " + Updater.current_version()), "it names both versions")
	_check(text.contains("Faster maps"), "and shows the notes")
	_check(text.contains("open the download page"), "from source it offers the download page, not an install: %s" % text)
	await _key(KEY_ESCAPE)
	_check(l.state == Launcher.State.READY and _status(l).contains("PRESS U"), "Esc keeps it for later")

	await _key(KEY_U)
	await _key(KEY_S)
	_check(l.state == Launcher.State.READY and not _status(l).contains("PRESS U"), "S skips it: the lamp is back to ready")
	_check(str(Progress.setting(Updater.SKIP_SETTING, "")) == "0.2.0", "and remembers the skipped version")
	await _key(KEY_U)
	_check(l.state == Launcher.State.READY, "U does nothing once it's skipped")
	l.queue_free()
	await _frames(2)

	# The title shows the version in its corner.
	var main: Node = load("res://scripts/main.gd").new()
	root.add_child(main)
	await _frames(2)
	var corner := main.find_child("Corner", true, false) as Label
	_check(corner != null and corner.text == "v" + Updater.current_version(), "the title's corner shows the version")
	main.queue_free()
	await _frames(2)

	GamePaths.data_override = ""
	GamePaths.dev_media = true
	GamePaths.refresh()
	Updater.remove_tree(_dir)
	_finish()
