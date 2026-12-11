## What the tests share: a list of failed checks, `_check` to add to it, `_finish` to report and quit with the right
## exit code, and `_map_entry` for a map by id. A test starts `extends "res://tests/test_base.gd"`; one with thousands
## of checks sets `verbose = false` (only failures are printed).
extends SceneTree

var failures: Array[String] = []
## Print every check ("ok" or "FAIL"); off, only the failures.
var verbose := true


func _check(ok: bool, what: String) -> void:
	if verbose:
		print("%s  %s" % ["ok  " if ok else "FAIL", what])
	elif not ok:
		print("FAIL  " + what)
	if not ok:
		failures.append(what)


## The failures to stderr, then OK or FAIL, and quit (exit code 1 on a failure).
func _finish() -> void:
	for f in failures.slice(0, 40):
		printerr(f)
	print("OK" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)


## A shipped map's entry in data/maps.json by id ({} when it isn't there).
static func _map_entry(id: String) -> Dictionary:
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	for m in maps:
		if m["id"] == id:
			return m
	return {}
