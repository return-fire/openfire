## Tells Recomp Launcher about medals, for its Recomp Achievements (unlocks, Beaten and Mastered, Ranked points on
## recomplauncher.com). The launcher starts the game with RL_SESSION naming a local channel: a Unix socket on macOS and
## Linux, a named pipe on Windows. Both sides send one JSON object per line, in the Recomp Achievements format
## (version 1: github.com/elripalda/RecompAchievements, docs/SPEC.md). This sends `hello` at the start of every
## connection, then an `event` for each medal won, named by its `Achievements.LIST` id. The achievement list on
## recomplauncher.com maps those names to its achievements, and the launcher keeps each unlock once. A new best time
## sends leaderboard times (`lboard`, milliseconds): board N is level N's single-player maps added up, sent once each
## is won, and CAMPAIGN_BOARD all of them. Only times beaten during a launcher session go, so they can count as Ranked.
## `now_playing` sets the "Now playing" line on the player's recomplauncher.com profile (`presence`), sent when it
## changes and at most every `presence_gap` seconds, and again after a reconnect.
##
## Medals the player already had when the game started go once, marked `earlier`: kept, never Ranked. Lines wait until
## they're sent, and a dropped channel is looked for again every RETRY_SEC. The launcher answers `hello` with `quiet`,
## because it shows the unlock itself, so the game's own pop-up stays away (`Achievements.quiet`). On Windows the pipe
## is only written to (Godot can't read one without stalling), so a connection there counts as `quiet` straight away,
## as the launcher sends it to every game that says hello. Without RL_SESSION (any start outside the launcher, or with
## achievements off there), nothing is sent.
class_name RecompAchievements
extends Node

## Off until Recomp Launcher keeps a second pipe instance waiting. Godot's FileAccess.open looks at a path
## (GetFileAttributesW) before opening it, and on a pipe that look connects and leaves at once. It uses up the one
## instance the launcher keeps waiting (the next is made only once a client connects), so the open itself finds
## none, every time. With two waiting it gets in: .github/pipe-check (a stand-in launcher) shows both cases.
const WINDOWS_PIPE := false
## The game's id on recomplauncher.com (the launcher only notes a mismatch).
const GAME := "openfire"
## The leaderboard for every single-player map's best time added up; boards 1–9 are the levels.
const CAMPAIGN_BOARD := 10
const SDK_VERSION := 1
const RETRY_SEC := 2.0

## The reporter running now (null outside Recomp Launcher), for `now_playing`.
static var _running: RecompAchievements

## The channel RL_SESSION names.
var session := ""
## Seconds between "Now playing" lines at the most (the format asks for about 5).
var presence_gap := 5.0
var _presence := "In the menus"
var _presence_sent := ""
var _presence_at := -INF
## `hello` for the connection now open, until it's sent.
var _greeting := PackedByteArray()
## Event lines not yet sent, oldest first.
var _queue: Array[PackedByteArray] = []
## Bytes of the line going out now that the channel already took.
var _sent := 0
var _uds: StreamPeerUDS
var _pipe: FileAccess
## The socket finished connecting and its `hello` is queued.
var _uds_up := false
var _inbox := PackedByteArray()
var _retry_at := 0.0


## Starts reporting under `parent` when the launcher gave a channel; null otherwise.
static func start(parent: Node) -> RecompAchievements:
	var s := OS.get_environment("RL_SESSION")
	# "tcp:<port>:<key>" is the Android launcher's channel; Open Fire has no Android build.
	if s == "" or s.begins_with("tcp:") or (OS.get_name() == "Windows" and not WINDOWS_PIPE):
		return null
	var r := RecompAchievements.new()
	r.session = s
	parent.add_child(r)
	return r


## What the player is doing, in a few words ("Training · Level 3 · <map>"), for their profile's "Now playing" line.
## Nothing happens outside Recomp Launcher.
static func now_playing(text: String) -> void:
	if _running:
		_running._presence = text


func _ready() -> void:
	name = "RecompAchievements"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_running = self
	for id: String in Achievements.LIST:
		if Achievements.is_unlocked(id):
			_queue.append(_line({"t": "event", "name": id, "earlier": true, "frame": Engine.get_process_frames()}))
	Achievements.on_unlocked.append(_on_unlocked)
	Progress.on_best.append(_on_best)
	_open()
	_flush()


func _exit_tree() -> void:
	Achievements.on_unlocked.erase(_on_unlocked)
	Progress.on_best.erase(_on_best)
	if _running == self:
		_running = null
	_close()


func _process(_delta: float) -> void:
	if _uds:
		_uds.poll()
		match _uds.get_status():
			StreamPeerSocket.STATUS_CONNECTED:
				if not _uds_up:
					_uds_up = true
					_greeting = _line(_hello())
				_read()
			StreamPeerSocket.STATUS_ERROR, StreamPeerSocket.STATUS_NONE:
				_close()
	if _pipe == null and _uds == null and Time.get_ticks_msec() / 1000.0 >= _retry_at:
		_open()
	_say()
	_flush()


## The "Now playing" line, live only: it goes while a channel is open, when it changed, once per `presence_gap`.
func _say() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if is_open() and _presence != _presence_sent and now - _presence_at >= presence_gap:
		_queue.append(_line({"t": "presence", "text": _presence}))
		_presence_sent = _presence
		_presence_at = now


## True while a channel is open and taking lines.
func is_open() -> bool:
	return _pipe != null or _uds_up


## Lines still waiting, `hello` included.
func pending() -> int:
	return _queue.size() + (0 if _greeting.is_empty() else 1)


func _on_unlocked(id: String) -> void:
	_queue.append(_line({"t": "event", "name": id, "frame": Engine.get_process_frames()}))
	_flush()


func _on_best(map_id: String) -> void:
	var level := Achievements.solo_level(map_id)
	if level == 0:
		return
	for board: int in [level, CAMPAIGN_BOARD]:
		var seconds := Achievements.solo_time(level if board == level else 0)
		if seconds >= 0.0:
			_queue.append(_line({"t": "lboard", "id": board, "value": roundi(seconds * 1000.0), "frame": Engine.get_process_frames()}))
	_flush()


func _hello() -> Dictionary:
	return {"t": "hello", "sdk": SDK_VERSION, "console": "", "memory": false, "game": GAME, "version": Updater.current_version()}


static func _line(msg: Dictionary) -> PackedByteArray:
	return (JSON.stringify(msg) + "\n").to_utf8_buffer()


func _open() -> void:
	_retry_at = Time.get_ticks_msec() / 1000.0 + RETRY_SEC
	_sent = 0  # a line cut off by a dropped channel goes again, whole
	if OS.get_name() == "Windows":
		# As \\?\pipe\<name>: the same pipe as \\.\pipe\<name>, but Godot's path clean-up keeps it (it drops the "."
		# and would open a network share called pipe).
		_pipe = FileAccess.open("\\\\?\\pipe\\" + session.trim_prefix("\\\\.\\pipe\\"), FileAccess.READ_WRITE)
		if _pipe:
			_greeting = _line(_hello())
			Achievements.quiet = true
		return
	_uds = StreamPeerUDS.new()
	# With the launcher gone (closed, or the game outlived it), Godot would log a failed connection every RETRY_SEC.
	var errors_on := Engine.print_error_messages
	Engine.print_error_messages = false
	var err := _uds.connect_to_host(session)
	Engine.print_error_messages = errors_on
	if err != OK:
		_uds = null


func _close() -> void:
	_presence_sent = ""  # the next connection hears it again
	if _uds:
		_uds.disconnect_from_host()
	_uds = null
	_uds_up = false
	_pipe = null
	_greeting = PackedByteArray()
	_inbox.clear()


## Sends what the channel takes now; the rest waits for the next frame (or the next connection).
func _flush() -> void:
	while is_open():
		var line := _greeting if not _greeting.is_empty() else (_queue[0] if not _queue.is_empty() else PackedByteArray())
		if line.is_empty():
			return
		var took := _write(line.slice(_sent))
		if took < 0:
			_close()
			return
		_sent += took
		if _sent < line.size():
			return
		_sent = 0
		if not _greeting.is_empty():
			_greeting = PackedByteArray()
		else:
			_queue.pop_front()


## How many bytes the channel took (the socket never waits, so it may be fewer), or -1 when it's broken.
func _write(bytes: PackedByteArray) -> int:
	if _pipe:
		_pipe.store_buffer(bytes)
		_pipe.flush()
		return bytes.size() if _pipe.get_error() == OK else -1
	var r: Array = _uds.put_partial_data(bytes)
	return int(r[1]) if r[0] == OK else -1


## The launcher's lines. Only `quiet` matters to an events-only game: `list` (memory rules) and `peek` (the memory
## viewer) are for console recomps.
func _read() -> void:
	var n := _uds.get_available_bytes()
	if n <= 0:
		return
	var r: Array = _uds.get_partial_data(n)
	if r[0] != OK:
		_close()
		return
	_inbox.append_array(r[1])
	var at := _inbox.find(10)
	while at >= 0:
		var msg = JSON.parse_string(_inbox.slice(0, at).get_string_from_utf8())
		_inbox = _inbox.slice(at + 1)
		if msg is Dictionary and msg.get("t") == "quiet":
			Achievements.quiet = true
		at = _inbox.find(10)
