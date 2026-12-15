## What two computers agree on before an online match: the same Open Fire version, and the same map.
##
## Version: both sides send `hello` in Godot's authentication step (SceneMultiplayer `auth_callback`), before any RPC,
## and go on only when the other's matches exactly (`check`). An exact match, because RPCs are numbered by name across
## the whole node, so any change to them between versions would call the wrong one. A game from before this check
## sends nothing there and times out.
##
## Map: the host sends the map itself (`payload`: a .rfm is about 36 KB) with its SHA-256, so the guest plays exactly
## the host's island, even one the guest doesn't have: a map from the editor, or a shipped map from another release of
## the CD. A random map is sent the same way, as its tiles, and not as its seed for the guest to generate from: the
## generator's sums could come out a tile apart on another kind of processor. A custom map is kept in the guest's
## maps folder (`keep`) as "<name> (from <host>)", once per checksum, so it can be played or edited again.
class_name OnlineMatch
extends RefCounted

const GAME := "openfire"


## This computer's authentication data.
static func hello() -> PackedByteArray:
	return JSON.stringify({"game": GAME, "version": Updater.current_version()}).to_utf8_buffer()


## "" when the other computer's `hello` matches this one; otherwise why not, for the player.
static func check(data: PackedByteArray) -> String:
	var json := JSON.new()
	var other: Variant = json.data if not data.is_empty() and json.parse(data.get_string_from_utf8()) == OK else null
	if not other is Dictionary or other.get("game") != GAME:
		return "The other computer runs an older Open Fire. You both need the same version (you have %s)." % Updater.current_version()
	var theirs := str(other.get("version", ""))
	if theirs != Updater.current_version():
		return "The other computer runs Open Fire %s and you have %s. You both need the same version." % [theirs, Updater.current_version()]
	return ""


## What the host sends for `entry`: its id, name, player mode and level, and (but for a random map) the map's bytes
## and their SHA-256.
static func payload(entry: Dictionary, map_bytes: PackedByteArray) -> Dictionary:
	var out := {"id": str(entry.get("id", "")), "name": str(entry.get("name", "")),
		"playerMode": str(entry.get("playerMode", "2player")), "level": int(entry.get("level", 0))}
	if not map_bytes.is_empty():
		out["map"] = map_bytes
		out["sha256"] = sha256(map_bytes)
	return out


## The match entry the guest plays from the host's `payload`: the host's own map when it came with one, {} when its
## bytes don't match their checksum or don't read as a map. Without map bytes the guest finds the map itself, by
## its id (a random map's id holds its seed).
static func entry_from(p: Dictionary) -> Dictionary:
	var entry := {"id": str(p.get("id", "")), "name": str(p.get("name", "")), "playerMode": str(p.get("playerMode", "2player")),
		"level": int(p.get("level", 0)), "path": ""}
	if not p.has("map"):
		return entry
	var bytes: PackedByteArray = p["map"]
	if sha256(bytes) != str(p.get("sha256", "")):
		return {}
	var m := RfmMap.parse(bytes)
	if m == null:
		return {}
	entry["rfm"] = m
	return entry


## Keeps a custom map the guest was sent in `dir` (the editor's maps folder), unless a map with the same bytes is
## already there. Returns the file written, or "" when it was already there or couldn't be written.
static func keep(bytes: PackedByteArray, title: String, host: String, dir: String) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var digest := sha256(bytes)
	for f in DirAccess.get_files_at(dir):
		if f.to_lower().ends_with(".rfm") and FileAccess.get_sha256(dir.path_join(f)) == digest:
			return ""
	var base := ("%s (from %s)" % [title, host if host.strip_edges() != "" else "the host"]).validate_filename()
	var path := dir.path_join(base + ".rfm")
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s %d.rfm" % [base, n])
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	return path


static func sha256(bytes: PackedByteArray) -> String:
	if bytes.is_empty():
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()
