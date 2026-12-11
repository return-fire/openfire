## Where the game's files live. The original's maps, sounds, music and films are the player's own: the launcher
## (`Launcher`, `OriginalImport`) copies them from their Return Fire CD into original/ under the data folder. A
## developer checkout can use res://media instead, filled by `pnpm godot:data` in the web project; exports leave it out.
##
## The data folder is user:// (saves, settings, editor maps, the imported files), unless Recomp Launcher hands over its
## own (`RECOMPLAUNCHER_DATA`) or the command line names one (`--data=<folder>`).
class_name GamePaths
extends RefCounted

const DEV_MEDIA := "res://media"

## Tests point this at a scratch folder so they never touch the player's files.
static var data_override := ""
## Whether res://media counts (off with `--no-dev-media`, and in tests of the no-files case).
static var dev_media := not "--no-dev-media" in OS.get_cmdline_user_args()
## Script runs (the tests, `-s`) keep the full developer set even after the player imported a copy, which may lack a
## map the list knows.
static var _scripted := "-s" in OS.get_cmdline_args() or "--script" in OS.get_cmdline_args()
static var _media := ""


## True for script runs (the tests and tools, `-s`).
static func script_run() -> bool:
	return _scripted


static func data_dir() -> String:
	if data_override != "":
		return data_override
	var env := OS.get_environment("RECOMPLAUNCHER_DATA")
	if env != "":
		return env
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="):
			return a.trim_prefix("--data=")
	return "user://"


## The player's imported copy of the original files.
static func original_dir() -> String:
	return data_dir().path_join("original")


## True once the player's files are in (or a developer checkout has res://media).
static func has_media() -> bool:
	return media() != ""


## The folder the game reads maps, sounds and films from: the imported copy, else res://media, else "" (none yet).
static func media() -> String:
	if _media == "":
		var dev := dev_media and DirAccess.dir_exists_absolute(DEV_MEDIA.path_join("maps"))
		if dev and _scripted:
			_media = DEV_MEDIA
		elif FileAccess.file_exists(original_dir().path_join(OriginalImport.MANIFEST)):
			_media = original_dir()
		elif dev:
			_media = DEV_MEDIA
	return _media


## Look again after an import (or in tests, after changing `data_override`).
static func refresh() -> void:
	_media = ""


static func sound_dir() -> String:
	return media().path_join("sound")


static func maps_dir() -> String:
	return media().path_join("maps")


## A map file from data/maps.json's `path` (e.g. "/maps/1player/level1/rfmap001.rfm").
static func map_file(path: String) -> String:
	return media() + path


static func load_map(path: String) -> RfmMap:
	return RfmMap.load_path(map_file(path))
