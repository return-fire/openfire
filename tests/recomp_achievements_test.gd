## Recomp Launcher's achievements channel (`RecompAchievements`), with this test as the launcher on a Unix socket: no
## channel without RL_SESSION; `hello` first; medals from before go once, marked earlier; a medal won now goes as an
## event; `quiet` stops the game's own pop-up; a dropped channel is found again, with `hello` first and what was won
## meanwhile after it; a new best time sends its level's board once the level is won, and the campaign board once
## every single-player map is; the "Now playing" line goes when it changes, and again after a reconnect. macOS and
## Linux only (Windows uses a named pipe, which this can't stand in for).
##   Godot --headless --path . -s tests/recomp_achievements_test.gd
extends "res://tests/test_base.gd"

var _dir := OS.get_user_data_dir().path_join("recomp-achievements-test")
## Kept short: a socket path has to fit in about 100 bytes.
var _sock := "/tmp/openfire-rl-%d.sock" % OS.get_process_id()
var _server := UDSServer.new()
var _peer: StreamPeerUDS
var _got := PackedByteArray()


func _initialize() -> void:
	_list()
	if OS.get_name() == "Windows":
		print("skipped: Windows uses a named pipe")
		_finish()
		return
	Updater.remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir)
	GamePaths.data_override = _dir
	Achievements.unlock("first_win", true)
	_run.call_deferred()


func _run() -> void:
	OS.unset_environment("RL_SESSION")
	_check(RecompAchievements.start(root) == null, "no RL_SESSION: nothing starts")
	OS.set_environment("RL_SESSION", "tcp:5000:abc")
	_check(RecompAchievements.start(root) == null, "the Android launcher's TCP channel is left alone")

	DirAccess.remove_absolute(_sock)
	_check(_server.listen(_sock) == OK, "the stand-in launcher listens on " + _sock)
	OS.set_environment("RL_SESSION", _sock)
	var r := RecompAchievements.start(root)
	_check(r != null and r.session == _sock, "with RL_SESSION it starts, on that channel")
	r.presence_gap = 0.2
	await _accept()
	var lines := await _lines(2)
	var hello: Dictionary = lines[0] if lines.size() > 0 else {}
	_check(hello.get("t") == "hello" and hello.get("sdk") == 1 and hello.get("game") == "openfire"
		and hello.get("version") == Updater.current_version() and hello.get("console") == "" and hello.get("memory") == false,
		"hello comes first: sdk 1, game openfire, this version, no console memory")
	var had: Dictionary = lines[1] if lines.size() > 1 else {}
	_check(had.get("t") == "event" and had.get("name") == "first_win" and had.get("earlier") == true,
		"a medal from before goes as an earlier event")
	var said := await _line_where(func(m: Dictionary) -> bool: return m.get("t") == "presence")
	_check(said.get("text") == "In the menus", "Now playing starts as In the menus: %s" % said)
	RecompAchievements.now_playing("Training · Level 1 · Test map")
	said = await _line_where(func(m: Dictionary) -> bool: return m.get("t") == "presence")
	_check(said.get("text") == "Training · Level 1 · Test map", "a new Now playing line goes: %s" % said)

	_check(not Achievements.quiet, "the game's own pop-up is on until the launcher says quiet")
	_peer.put_data('{"t":"quiet"}\n'.to_utf8_buffer())
	await _until(func() -> bool: return Achievements.quiet)
	_check(Achievements.quiet, "quiet from the launcher turns the game's own pop-up off")

	Achievements.unlock("blitz")
	var won := await _line_where(func(m: Dictionary) -> bool: return m.get("t") == "event")
	_check(won.get("t") == "event" and won.get("name") == "blitz" and not won.has("earlier") and won.get("frame", -1) >= 0,
		"a medal won now goes as an event, not earlier")

	# The launcher drops the channel; a medal won meanwhile waits for the next one.
	_peer.disconnect_from_host()
	_peer = null
	await _until(func() -> bool: return not r.is_open())
	_check(not r.is_open(), "a dropped channel is noticed")
	Achievements.unlock("flawless")
	_check(r.pending() == 1, "a medal won while it's down waits")
	await _accept()
	lines = await _lines(2)
	_check(lines.size() == 2 and lines[0].get("t") == "hello" and lines[1].get("name") == "flawless",
		"it connects again: hello first, then the medal that waited")
	_check(lines.size() == 2 and not lines.any(func(m: Dictionary) -> bool: return m.get("earlier", false)),
		"earlier medals aren't sent twice")
	said = await _line_where(func(m: Dictionary) -> bool: return m.get("t") == "presence")
	_check(said.get("text") == "Training · Level 1 · Test map", "the new connection hears Now playing again: %s" % said)

	# Leaderboards. Level 1 has one single-player map: its first win completes the level.
	var solo: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"].filter(
		func(m: Dictionary) -> bool: return m["playerMode"] == "1player")
	var first: Dictionary = solo.filter(func(m: Dictionary) -> bool: return int(m["level"]) == 1)[0]
	Progress.record_win(first["id"], 95.5)
	var board := await _line_where(func(m: Dictionary) -> bool: return m.get("t") == "lboard")
	_check(board.get("id") == 1 and board.get("value") == 95500, "a new best that completes level 1 sends board 1 in ms: %s" % board)
	_check(not Progress.record_win(first["id"], 100.0), "a slower win isn't a new best")
	for m: Dictionary in solo:
		if m != first:
			Progress.record_win(m["id"], 60.0)
	board = await _line_where(func(m: Dictionary) -> bool: return m.get("t") == "lboard" and m.get("id") == RecompAchievements.CAMPAIGN_BOARD)
	_check(board.get("value") == roundi((95.5 + 60.0 * (solo.size() - 1)) * 1000.0),
		"winning the last single-player map sends the campaign board, all best times added up: %s" % board)
	Progress.record_win(first["id"], 90.0)
	lines = await _lines(2)
	_check(lines.size() == 2 and lines[0].get("id") == 1 and lines[0].get("value") == 90000 and lines[1].get("id") == RecompAchievements.CAMPAIGN_BOARD,
		"a better time sends its level's board and the campaign board again")

	r.queue_free()
	_server.stop()
	DirAccess.remove_absolute(_sock)
	Updater.remove_tree(_dir)
	_finish()


## recomp-achievements.json, the copy of the list pasted into recomplauncher.com: one entry per medal, in step with
## `Achievements.LIST`.
func _list() -> void:
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://recomp-achievements.json"))
	_check(doc is Dictionary and doc.get("format") == 1 and doc.get("game") == RecompAchievements.GAME and doc.get("source") == "events",
		"recomp-achievements.json is an events list for openfire")
	var entries: Array = doc.get("achievements", []) if doc is Dictionary else []
	var events := entries.map(func(a: Dictionary) -> String: return str(a.get("event", "")))
	_check(events == Achievements.LIST.keys(), "it has one entry per medal, named by its id, in the game's order")
	var ids := entries.map(func(a: Dictionary) -> int: return int(a.get("id", 0)))
	_check(ids == range(1, entries.size() + 1), "its achievement ids count up from 1 (never renumber them)")
	var same := not entries.is_empty()
	for a: Dictionary in entries:
		var m: Dictionary = Achievements.LIST.get(a.get("event"), {})
		same = same and m.get("title") == a.get("title") and m.get("text") == a.get("description")
	_check(same, "titles and descriptions are the game's")
	_check(entries.all(func(a: Dictionary) -> bool: return int(a.get("points", 0)) in [5, 10, 25, 50]), "points are 5, 10, 25 or 50")
	_check(entries.any(func(a: Dictionary) -> bool: return a.get("type") == "win"), "one is a win, so the game can be Beaten")
	var boards: Array = doc.get("leaderboards", []) if doc is Dictionary else []
	_check(boards.map(func(b: Dictionary) -> int: return int(b.get("id", 0))) == range(1, RecompAchievements.CAMPAIGN_BOARD + 1),
		"its leaderboards are levels 1-9 and the campaign (10), the ids the game sends")
	_check(boards.all(func(b: Dictionary) -> bool: return b.get("format") == "millisecs" and b.get("lower_is_better") == true),
		"every board is a time in milliseconds, lower is better")


## Waits (up to 5 s) for the game to connect, and takes the connection.
func _accept() -> void:
	await _until(func() -> bool: return _server.is_connection_available())
	_check(_server.is_connection_available(), "the game connects")
	if _server.is_connection_available():
		_peer = _server.take_connection()
		_got.clear()


## The first line the game sends that `fits` ({} if none comes within 5 s).
func _line_where(fits: Callable) -> Dictionary:
	var end := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < end:
		var got := await _lines(1)
		if not got.is_empty() and fits.call(got[0]):
			return got[0]
	return {}


## The next `n` lines the game sent, as dictionaries (fewer if they don't come within 5 s).
func _lines(n: int) -> Array:
	var out := []
	var end := Time.get_ticks_msec() + 5000
	while out.size() < n and Time.get_ticks_msec() < end and _peer:
		_peer.poll()
		var avail := _peer.get_available_bytes()
		if avail > 0:
			_got.append_array(_peer.get_partial_data(avail)[1])
		var at := _got.find(10)
		while at >= 0 and out.size() < n:
			out.append(JSON.parse_string(_got.slice(0, at).get_string_from_utf8()))
			_got = _got.slice(at + 1)
			at = _got.find(10)
		if out.size() < n:
			await process_frame
	return out


func _until(done: Callable) -> void:
	var end := Time.get_ticks_msec() + 5000
	while not done.call() and Time.get_ticks_msec() < end:
		await process_frame
