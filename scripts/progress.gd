## Saved progress and settings (web `playerProgress.ts`): best winning time per map, level unlocking, and the sound
## and music switches. Stored in progress.json in the data folder (`GamePaths.data_dir`), written through a temporary file and renamed into place, with
## the previous copy kept as progress.json.bak (read when the main file is missing or unreadable).
class_name Progress
extends RefCounted

const SECTIONS := ["best", "settings", "achievements", "stats"]

static var _data := {}
static var _loaded := false
## Changes not written yet (`save_later`); `flush` writes them.
static var _dirty := false
## `--unlock-all`, or the debug "All levels" switch. The switch is saved; a release build ignores that save.
static var unlock_all := false


## Script runs (the tests) keep their own save beside the player's, so a test never touches the player's progress,
## achievements or settings.
static func save_path() -> String:
	return GamePaths.data_dir().path_join("progress-script-runs.json" if GamePaths.script_run() else "progress.json")


## Turn the debug "All levels" switch on or off and remember it.
static func set_unlock_all(on: bool) -> void:
	unlock_all = on
	set_setting("unlock_all", on)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_carry_over_old_save()
	for path in [save_path(), save_path() + ".bak"]:
		var d = _read(path)
		if d is Dictionary:
			_data = d
			break
	# A hand-edited or damaged file may hold a section of the wrong type (`"best": null`); start that one afresh.
	for k in SECTIONS:
		if not _data.get(k) is Dictionary:
			_data[k] = {}


## Godot names the user folder after the game, which was called "Return Fire" until 2026-12-04. On the first start
## without a save of its own, copy the progress and the editor's maps over from that folder (copies: the old folder
## stays as it was).
const OLD_USER_DIR := "Return Fire"


static func _carry_over_old_save() -> void:
	if GamePaths.script_run():
		return
	var here := OS.get_user_data_dir()
	var old := here.get_base_dir().path_join(OLD_USER_DIR)
	if old == here or FileAccess.file_exists(save_path()) or FileAccess.file_exists(save_path() + ".bak") or not DirAccess.dir_exists_absolute(old):
		return
	for file in [save_path().get_file(), save_path().get_file() + ".bak"]:
		if FileAccess.file_exists(old.path_join(file)):
			DirAccess.copy_absolute(old.path_join(file), here.path_join(file))
	var old_maps := old.path_join("maps")
	if DirAccess.dir_exists_absolute(old_maps):
		var maps := ProjectSettings.globalize_path(MapEditor.user_dir())
		DirAccess.make_dir_recursive_absolute(maps)
		for file in DirAccess.get_files_at(old_maps):
			if not FileAccess.file_exists(maps.path_join(file)):
				DirAccess.copy_absolute(old_maps.path_join(file), maps.path_join(file))


static func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	return JSON.parse_string(f.get_as_text()) if f else null


static func _save() -> void:
	_dirty = false
	var tmp := save_path() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_data))
	f.close()
	if f.get_error() != OK:
		return
	var dir := DirAccess.open(save_path().get_base_dir())
	if dir == null:
		return
	var name := save_path().get_file()
	if dir.file_exists(name):
		if dir.file_exists(name + ".bak"):
			dir.remove(name + ".bak")
		dir.rename(name, name + ".bak")
	dir.rename(name + ".tmp", name)


## Note a change to write at the next `flush` (counters that tick up during a match).
static func save_later() -> void:
	_dirty = true


## Write pending changes (`save_later`), e.g. at the end of a match.
static func flush() -> void:
	if _dirty:
		_save()


## Best time in seconds for a map, or -1 when it has not been won.
static func best(map_id: String) -> float:
	_load()
	return float(_data["best"].get(map_id, -1.0))


## Record a win; returns true when it is a new best.
static func record_win(map_id: String, seconds: float) -> bool:
	_load()
	var old := best(map_id)
	if old >= 0.0 and old <= seconds:
		return false
	_data["best"][map_id] = seconds
	_save()
	return true


## Level 1 is always open; a later level opens once every map of the level before it (same player mode) is won.
static func level_unlocked(maps: Array, player_mode: String, level: int) -> bool:
	if unlock_all or level <= 1:
		return true
	for m in maps:
		if m["playerMode"] == player_mode and int(m["level"]) == level - 1 and best(m["id"]) < 0.0:
			return false
	return true


static func setting(key: String, default_value: Variant) -> Variant:
	_load()
	return _data["settings"].get(key, default_value)


static func set_setting(key: String, value: Variant) -> void:
	_load()
	_data["settings"][key] = value
	_save()


static func format_time(seconds: float) -> String:
	if seconds < 0.0:
		return "—"
	@warning_ignore("integer_division")
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


## Player names (hotseat: both; solo/online: your own is index 0).
static func player_name(slot: int) -> String:
	var names: Array = setting("names", ["Player 1", "Player 2"])
	var n := str(names[slot]) if slot < names.size() else ""
	return n if n.strip_edges() != "" else "Player %d" % (slot + 1)


static func set_player_name(slot: int, n: String) -> void:
	var names: Array = setting("names", ["Player 1", "Player 2"]).duplicate()
	while names.size() <= slot:
		names.append("")
	names[slot] = n.strip_edges().left(16)
	set_setting("names", names)


## A saved section (Achievements: "achievements" = unlocked id → unix time, "stats" = running counters).
static func section(key: String) -> Dictionary:
	_load()
	if not _data.has(key):
		_data[key] = {}
	return _data[key]


static func save() -> void:
	_save()
