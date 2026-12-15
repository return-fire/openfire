## Looks for a newer Open Fire when the launcher opens, and puts it in on request. The check asks GitHub for the latest
## release of `REPO` (one small request, quietly given up when offline). The update downloads that release's file for
## this system (named as the release workflow packs them: `.github/workflows/release.yml`), checks it against the
## SHA-256 GitHub keeps for it, and unpacks it into a work folder beside the program. Then the running program, and the
## files beside it, move into the work folder (never deleted while running) and the new ones take their places, and the
## new program starts. The next start clears the work folder away (`clean_up`).
##
## There's no check when Recomp Launcher starts the game (`RECOMPLAUNCHER`: it installs every release itself, and two
## updaters on one game fight), with `--no-update-check`, in a game run from source (`--update-check` turns it on there,
## to try the screen; installing stays off), or when the player turned it off (Configure → Updates).
class_name Updater
extends Node

## A newer release than this one: {version, tag, notes (PackedStringArray), page, asset: {name, url, size, digest}}.
signal found(release: Dictionary)
## While installing: `share` 0..1 of the download, then the step ("download", "check", "unpack", "swap").
signal progress(share: float, step: String)
## The update couldn't go in; nothing changed. `why` is for the player.
signal failed(why: String)
## The new files are in place; `restart` starts them.
signal installed

const REPO := "return-fire/openfire"
const LATEST := "https://api.github.com/repos/%s/releases/latest" % REPO
const PAGE := "https://github.com/%s/releases/latest" % REPO
const HEADERS := ["User-Agent: OpenFire-updater", "Accept: application/vnd.github+json", "X-GitHub-Api-Version: 2022-11-28"]
## Progress settings (`Progress.setting`).
const SETTING := "check_updates"
const SKIP_SETTING := "skip_update"
## Each system's file in a release, by the end of its name, and the program inside it.
const ASSET_ENDS := {"Windows": "-Windows-x64.zip", "macOS": "-macOS-universal.zip", "Linux": "-Linux-x64.tar.gz"}
const PROGRAM := {"Windows": "RFire.exe", "macOS": "Open Fire.app", "Linux": "OpenFire.x86_64"}
## The work folder beside the program: the download, the unpacked release ("new") and the replaced files ("old").
const WORK := ".openfire-update"

var _check_http: HTTPRequest
var _http: HTTPRequest
var _thread: Thread
var _release := {}
var _work := ""
## Where this copy was when the update began: once the running program has moved aside, the system reports its new
## place (macOS, and Linux's /proc/self/exe), so the swap and the restart use this.
var _target := {}
var _step := ""


## This copy's version (project.godot's application/config/version).
static func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## `--update-test=<address>`: ask that address instead of GitHub (JSON shaped like GitHub's latest release), and put in
## what it offers without asking, to try an update end to end. "" without it.
static func test_feed() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--update-test="):
			return a.trim_prefix("--update-test=")
	return ""


## Whether to look for updates at all (see the class notes).
static func enabled() -> bool:
	if OS.get_environment("RECOMPLAUNCHER") != "" or DisplayServer.get_name() == "headless":
		return false
	if test_feed() != "":
		return true
	var args := OS.get_cmdline_user_args()
	if "--no-update-check" in args:
		return false
	if not OS.has_feature("template") and not "--update-check" in args:
		return false
	return bool(Progress.setting(SETTING, true))


## Ask GitHub for the latest release; `found` follows if it's newer than this copy and not skipped.
func check() -> void:
	# From source, `--fake-update=<version>` shows the update screen without asking GitHub (for screenshots).
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fake-update=") and not OS.has_feature("template"):
			var v := a.trim_prefix("--fake-update=")
			found.emit.call_deferred({"version": v, "tag": "v" + v, "page": PAGE, "asset": {},
				"notes": PackedStringArray(["What changed, from the release's tag message:", "· a line per change",
					"· another one"])})
			return
	if not enabled() or _check_http:
		return
	_check_http = HTTPRequest.new()
	_check_http.timeout = 15.0
	add_child(_check_http)
	_check_http.request_completed.connect(_on_checked)
	var feed := test_feed()
	if _check_http.request(feed if feed != "" else LATEST, PackedStringArray(HEADERS)) != OK:
		_check_http.queue_free()
		_check_http = null


func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_check_http.queue_free()
	_check_http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return  # offline, or GitHub said no: nothing to tell the player
	var r := parse_release(JSON.parse_string(body.get_string_from_utf8()))
	if r.is_empty() or not newer(r["version"], current_version()):
		return
	if r["version"] == str(Progress.setting(SKIP_SETTING, "")) and test_feed() == "":
		return
	found.emit(r)


## The bits of a GitHub release (the API's JSON) the launcher needs; {} for a draft, a pre-release or anything else.
static func parse_release(json: Variant, os_name: String = OS.get_name()) -> Dictionary:
	if not json is Dictionary or json.get("draft", false) or json.get("prerelease", false):
		return {}
	var tag := str(json.get("tag_name", ""))
	if not tag.begins_with("v"):
		return {}
	return {
		"version": tag.trim_prefix("v"),
		"tag": tag,
		"notes": notes_lines(str(json.get("body", ""))),
		"page": str(json.get("html_url", PAGE)),
		"asset": pick_asset(json.get("assets", []), os_name),
	}


## The release's file for `os_name`, as {name, url, size, digest} ({} when there's none).
static func pick_asset(assets: Variant, os_name: String = OS.get_name()) -> Dictionary:
	var ends: String = ASSET_ENDS.get(os_name, "")
	if ends == "" or not assets is Array:
		return {}
	for a in assets:
		var name := str(a.get("name", "")) if a is Dictionary else ""
		if name.begins_with("OpenFire-") and name.ends_with(ends):
			return {"name": name, "url": str(a.get("browser_download_url", "")), "size": int(a.get("size", 0)),
				"digest": str(a.get("digest", "") if a.get("digest") != null else "")}
	return {}


## Whether version `a` is newer than `b`: 0.10.0 beats 0.9.2, and 1.0.0 beats 1.0.0-beta.2. A leading "v" is ignored.
static func newer(a: String, b: String) -> bool:
	return _compare(a, b) > 0


static func _compare(a: String, b: String) -> int:
	var pa := _parse(a)
	var pb := _parse(b)
	var ca: Array = pa[0]
	var cb: Array = pb[0]
	for i in maxi(ca.size(), cb.size()):
		var x: int = ca[i] if i < ca.size() else 0
		var y: int = cb[i] if i < cb.size() else 0
		if x != y:
			return 1 if x > y else -1
	var ra: String = pa[1]
	var rb: String = pb[1]
	if ra == rb:
		return 0
	if ra == "":
		return 1  # a release is newer than its own pre-releases
	if rb == "":
		return -1
	var xa := ra.split(".")
	var xb := rb.split(".")
	for i in mini(xa.size(), xb.size()):
		if xa[i] == xb[i]:
			continue
		if xa[i].is_valid_int() and xb[i].is_valid_int():
			return 1 if xa[i].to_int() > xb[i].to_int() else -1
		return 1 if xa[i] > xb[i] else -1
	return 1 if xa.size() > xb.size() else -1


## [[major, minor, patch…], pre-release] from "v1.2.3-beta.1+build".
static func _parse(v: String) -> Array:
	var s := v.strip_edges().trim_prefix("v").get_slice("+", 0)
	var pre := s.get_slice("-", 1) if s.contains("-") else ""
	var core: Array = []
	for part in s.get_slice("-", 0).split("."):
		core.append(part.to_int())
	return [core, pre]


## A few plain lines from the release notes for the update screen: the tag's message (what the release workflow puts
## first), or, without one, the titles of the merged changes under "What's Changed". Pictures are left out (the
## screen is text); a version before this one shows a picture's line as text, so the notes keep pictures under a
## heading of their own, which every version skips (docs/DEVELOPMENT.md → Releases).
static func notes_lines(body: String, most: int = 6) -> PackedStringArray:
	var head := PackedStringArray()
	var changes := PackedStringArray()
	var section := "head"
	for raw in body.replace("\r", "").split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("#"):
			section = "changes" if line.to_lower().contains("what's changed") else "other"
			continue
		if line.begins_with("**You need"):
			section = "other"
		if line == "" or line.begins_with("**Full Changelog**") or line.begins_with("!["):
			continue
		if section == "head":
			head.append(_plain(line))
		elif section == "changes" and (line.begins_with("* ") or line.begins_with("- ")):
			changes.append(_plain(line))
	var lines := head if not head.is_empty() else changes
	return lines.slice(0, most)


## A Markdown line as plain text: bullets as "·", links as their words, no "by @who in <link>" credit, no ** or `.
static func _plain(line: String) -> String:
	var s := line
	if s.begins_with("* ") or s.begins_with("- "):
		s = "· " + s.substr(2)
	var credit := RegEx.create_from_string("\\s+by @\\S+ in https?://\\S+$")
	s = credit.sub(s, "")
	var link := RegEx.create_from_string("\\[([^\\]]+)\\]\\([^)]*\\)")
	s = link.sub(s, "$1", true)
	return s.replace("**", "").replace("__", "").replace("`", "").strip_edges()


# ── installing ────────────────────────────────────────────────────────────────


## This copy's folder and its program (the .app on macOS): {dir, program}, or {} when it can't be told. Ask before
## anything moves: afterwards it names where the running program went.
static func install_target() -> Dictionary:
	var exe := OS.get_executable_path().replace("\\", "/")
	if OS.get_name() == "macOS":
		var app := exe.get_base_dir().get_base_dir().get_base_dir()
		return {"dir": app.get_base_dir(), "program": app} if app.ends_with(".app") else {}
	return {"dir": exe.get_base_dir(), "program": exe}


## Why `release` can't go in by itself ("" when it can): the launcher then offers the download page instead.
static func cant_install(release: Dictionary) -> String:
	if not OS.has_feature("template"):
		return "This copy runs from source: pull the new version instead."
	if (release.get("asset", {}) as Dictionary).is_empty():
		return "There's no download for this system in it."
	var t := install_target()
	if t.is_empty():
		return "Open Fire can't tell where it's installed."
	if str(t["program"]).contains("/%s/" % WORK):
		return "This is the copy an update replaced. Start Open Fire from its own folder."
	if OS.get_name() == "macOS" and str(t["program"]).contains("/AppTranslocation/"):
		return "macOS runs this copy from a temporary place. Move Open Fire into Applications and start it from there."
	var probe := str(t["dir"]).path_join(".openfire-write-test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return "Open Fire's folder is read-only for you."
	f.close()
	DirAccess.remove_absolute(probe)
	return ""


## Download `release`, check it and put it in place: `progress` as it goes, then `installed` or `failed`.
func install(release: Dictionary) -> void:
	var why := cant_install(release)
	if why != "":
		failed.emit(why)
		return
	cancel()
	_release = release
	_target = install_target()
	_work = str(_target["dir"]).path_join(WORK)
	remove_tree(_work)
	DirAccess.make_dir_recursive_absolute(_work.path_join("new"))
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 900.0
	_http.download_file = _work.path_join(str(release["asset"]["name"]))
	add_child(_http)
	_http.request_completed.connect(_on_downloaded)
	_step = "download"
	if _http.request(str(release["asset"]["url"]), PackedStringArray(["User-Agent: OpenFire-updater"])) != OK:
		_fail("The download didn't start.")


## Stop a download that's under way (nothing has been replaced yet).
func cancel() -> void:
	if _step == "download" and _http:
		_http.cancel_request()
		_http.queue_free()
		_http = null
		remove_tree(_work)
		_step = ""


## True from the download until `installed` or `failed`.
func busy() -> bool:
	return _step != ""


func _process(_dt: float) -> void:
	if _step == "download" and _http:
		var size := maxi(1, _http.get_body_size() if _http.get_body_size() > 0 else int(_release["asset"].get("size", 0)))
		progress.emit(clampf(float(_http.get_downloaded_bytes()) / size, 0.0, 1.0), "download")
	elif _thread and not _thread.is_alive():
		var err: String = _thread.wait_to_finish()
		_thread = null
		if err != "":
			_fail(err)
			return
		_step = "swap"
		progress.emit(1.0, "swap")
		err = swap(_work, str(_target["dir"]), str(_target["program"]), PROGRAM.get(OS.get_name(), ""))
		if err != "":
			# The work folder stays: if a file couldn't be moved back, the only copy of it is in there.
			_step = ""
			failed.emit(err)
			return
		_step = ""
		installed.emit()


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_http.queue_free()
	_http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("The download failed (%s)." % (("HTTP %d" % code) if result == HTTPRequest.RESULT_SUCCESS else "no connection"))
		return
	_step = "check"
	progress.emit(1.0, "check")
	_thread = Thread.new()
	_thread.start(check_and_unpack.bind(_work.path_join(str(_release["asset"]["name"])), str(_release["asset"]["digest"]),
		_work.path_join("new"), PROGRAM.get(OS.get_name(), "")))


func _fail(why: String) -> void:
	_step = ""
	remove_tree(_work)
	failed.emit(why)


## Worker thread: the SHA-256 against GitHub's ("sha256:<hex>"), then unpack into `into`, which must then hold
## `program_name`. "" or what went wrong.
static func check_and_unpack(file: String, digest: String, into: String, program_name: String) -> String:
	if digest.begins_with("sha256:") and sha256(file) != digest.trim_prefix("sha256:").to_lower():
		return "The download is damaged (its checksum doesn't match)."
	var err := unpack(file, into)
	if err != "":
		return err
	var program := into.path_join(program_name)
	if program_name == "" or not (FileAccess.file_exists(program) or DirAccess.dir_exists_absolute(program)):
		return "The download doesn't hold %s." % (program_name if program_name != "" else "the game")
	return ""


## The file's SHA-256 as lowercase hex.
static func sha256(file: String) -> String:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	while f.get_position() < f.get_length():
		ctx.update(f.get_buffer(1 << 20))
	return ctx.finish().hex_encode()


## Unpack a release file into `into`: a .zip through Godot on Windows (no file modes to keep there), the system's own
## ditto (macOS, keeps the app's modes and links) or tar (Linux). "" or what went wrong.
static func unpack(file: String, into: String) -> String:
	DirAccess.make_dir_recursive_absolute(into)
	var out := []
	if file.ends_with(".tar.gz"):
		return "" if OS.execute("tar", ["-xzf", file, "-C", into], out, true) == 0 else "Couldn't unpack the download: %s" % "".join(out).strip_edges()
	if OS.get_name() == "macOS":
		return "" if OS.execute("/usr/bin/ditto", ["-x", "-k", file, into], out, true) == 0 else "Couldn't unpack the download: %s" % "".join(out).strip_edges()
	var zip := ZIPReader.new()
	if zip.open(file) != OK:
		return "Couldn't open the download."
	for path in zip.get_files():
		if path.begins_with("/") or path.contains("..") or path.contains(":"):
			zip.close()
			return "The download holds a file outside its folder: %s" % path
		var to := into.path_join(path)
		if path.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(to)
			continue
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		var f := FileAccess.open(to, FileAccess.WRITE)
		if f == null:
			zip.close()
			return "Couldn't write %s." % path
		f.store_buffer(zip.read_file(path))
		f.close()
	zip.close()
	return ""


## Move each file or folder unpacked into `work`/new into `dir`, the one it replaces into `work`/old (the running
## program included: moving it is allowed, deleting it isn't). The release's program (`program_name`) replaces
## `program`, which keeps the name the player gave it (RFire.exe renamed to Open Fire.exe, say). On a failure everything
## moved goes back. "" or what went wrong.
static func swap(work: String, dir: String, program: String, program_name: String) -> String:
	var new_dir := work.path_join("new")
	var old_dir := work.path_join("old")
	DirAccess.make_dir_recursive_absolute(old_dir)
	var d := DirAccess.open(new_dir)
	if d == null:
		return "The unpacked update is missing."
	d.include_hidden = true
	var names := Array(d.get_files()) + Array(d.get_directories())
	var done := []
	for n: String in names:
		var target := program if n == program_name else dir.path_join(n)
		var had := FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target)
		if had and DirAccess.rename_absolute(target, old_dir.path_join(n)) != OK:
			_undo(done, new_dir, old_dir)
			return "Couldn't move the old %s out of the way." % target.get_file()
		if DirAccess.rename_absolute(new_dir.path_join(n), target) != OK:
			if had:
				DirAccess.rename_absolute(old_dir.path_join(n), target)
			_undo(done, new_dir, old_dir)
			return "Couldn't put the new %s in place." % n
		if n == program_name and FileAccess.file_exists(target) and OS.get_name() != "Windows":
			FileAccess.set_unix_permissions(target, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER
				| FileAccess.UNIX_EXECUTE_OWNER | FileAccess.UNIX_READ_GROUP | FileAccess.UNIX_EXECUTE_GROUP
				| FileAccess.UNIX_READ_OTHER | FileAccess.UNIX_EXECUTE_OTHER)
		done.append([n, target, had])
	return ""


static func _undo(done: Array, new_dir: String, old_dir: String) -> void:
	done.reverse()
	for e in done:
		DirAccess.rename_absolute(e[1], new_dir.path_join(e[0]))
		if e[2]:
			DirAccess.rename_absolute(old_dir.path_join(e[0]), e[1])


## Start the new program (with this one's own arguments, and where it came from), then quit.
func restart() -> void:
	var args := PackedStringArray(["--"])
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--updated-from="):
			args.append(a)
	args.append("--updated-from=" + current_version())
	var program := str((_target if not _target.is_empty() else install_target())["program"])
	if OS.get_name() == "macOS":
		OS.create_process("/usr/bin/open", PackedStringArray(["-n", program, "--args"]) + args)
	else:
		OS.create_process(program, args)
	get_tree().quit()


## The version this copy was updated from (`--updated-from`), "" after a normal start.
static func updated_from() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--updated-from="):
			return a.trim_prefix("--updated-from=")
	return ""


## Remove the work folder a finished update left beside the program. A program that's still closing can't be removed
## on Windows yet; it goes on a later start.
static func clean_up() -> void:
	if not OS.has_feature("template"):
		return
	var t := install_target()
	# Never from inside the work folder: that would delete the program that's running.
	if not t.is_empty() and not str(t["program"]).contains("/%s/" % WORK):
		remove_tree(str(t["dir"]).path_join(WORK))


## Delete a folder and everything in it, hidden files too, without following links out of it.
static func remove_tree(dir: String) -> void:
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		return
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.include_hidden = true
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		if d.is_link(sub):
			d.remove(sub)
		else:
			remove_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)
