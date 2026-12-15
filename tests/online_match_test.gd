## What two computers agree on before an online match (`OnlineMatch`): the same version goes on, another version or a
## game from before the check is turned away with why; the host's map arrives whole and plays as the host's (a random
## map too, tile for tile); a map whose bytes don't match their checksum is refused; a custom map the guest was sent
## is kept once, under "<name> (from <host>)". Runs on a scratch folder.
##   Godot --headless --path . -s tests/online_match_test.gd
extends "res://tests/test_base.gd"

var _dir := OS.get_user_data_dir().path_join("online-match-test")


func _initialize() -> void:
	Updater.remove_tree(_dir)
	DirAccess.make_dir_recursive_absolute(_dir)

	var me := Updater.current_version()
	_check(OnlineMatch.check(OnlineMatch.hello()) == "", "the same version goes on")
	var other := JSON.stringify({"game": "openfire", "version": "0.0.1"}).to_utf8_buffer()
	_check(OnlineMatch.check(other).contains("0.0.1") and OnlineMatch.check(other).contains(me), "another version is turned away, naming both: %s" % OnlineMatch.check(other))
	_check(OnlineMatch.check(PackedByteArray()).contains("older Open Fire"), "a game from before the check (nothing sent) is turned away")
	_check(OnlineMatch.check("not json".to_utf8_buffer()) != "", "nor anything that isn't a hello")

	var m := MapGenerator.generate(12, 2)
	m.map_name = "Test Island"
	var bytes := m.to_bytes()
	_check(not bytes.is_empty(), "a made-up map writes")
	var entry := {"id": "custom:Test Island.rfm", "name": "Test Island", "playerMode": "2player", "level": -1, "path": "", "rfm": m}
	var p := OnlineMatch.payload(entry, bytes)
	_check(p.get("sha256") == OnlineMatch.sha256(bytes) and p.get("map") == bytes and not p.has("rfm"), "the payload carries the bytes and their SHA-256, not the object")
	var got := OnlineMatch.entry_from(p)
	_check(got.get("id") == entry["id"] and got.get("level") == -1 and got.get("rfm") is RfmMap and (got["rfm"] as RfmMap).map_name == "Test Island",
		"the guest's entry is the host's map")
	var broken := p.duplicate()
	var flipped: PackedByteArray = bytes.duplicate()
	flipped[flipped.size() - 1] ^= 0xFF
	broken["map"] = flipped
	_check(OnlineMatch.entry_from(broken).is_empty(), "bytes that don't match their checksum are refused")
	var random_entry := {"id": "random:12", "name": "Random map 12", "playerMode": "2player", "level": 0}
	var island := MapGenerator.generate(12, 2)
	var r := OnlineMatch.entry_from(OnlineMatch.payload(random_entry, island.to_bytes()))
	_check(r.get("id") == "random:12" and r.get("rfm") is RfmMap and (r["rfm"] as RfmMap).tiles == island.tiles,
		"a random map arrives tile for tile, under its seed's id")
	var bare := OnlineMatch.payload(random_entry, PackedByteArray())
	r = OnlineMatch.entry_from(bare)
	_check(not bare.has("map") and r.get("id") == "random:12" and not r.has("rfm"), "a map sent without its tiles goes by its id alone")

	var maps := _dir.path_join("maps")
	var kept := OnlineMatch.keep(bytes, "Test Island", "Petter", maps)
	_check(kept.get_file() == "Test Island (from Petter).rfm" and FileAccess.get_file_as_bytes(kept) == bytes, "a custom map is kept as <name> (from <host>): %s" % kept)
	_check(OnlineMatch.keep(bytes, "Test Island", "Petter", maps) == "", "the same map again isn't kept twice")
	var m2 := MapGenerator.generate(13, 2)
	m2.map_name = "Test Island"
	var again := OnlineMatch.keep(m2.to_bytes(), "Test Island", "Petter", maps)
	_check(again.get_file() == "Test Island (from Petter) 2.rfm", "another map of the same name gets a number: %s" % again)
	_check(OnlineMatch.keep(bytes, "a/b:c", "", maps).is_empty(), "(already kept, whatever its name)")

	Updater.remove_tree(_dir)
	_finish()
