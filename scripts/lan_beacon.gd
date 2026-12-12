## Games on your network. A host announces its game once a second by UDP broadcast on PORT: who hosts, the map, and
## how to join (its field radio code, or for a host without the field radio, its address). The Join screen listens
## and lists what it hears, by host name; a game not heard from for FORGET_SEC drops off. Only Open Fire games of this
## version are listed: the version check would turn the others away anyway.
class_name LanBeacon
extends Node

## Games heard: [{name, map, code, address, port}], sorted by name.
signal games_changed(games: Array)

## The port announcements go to (the match itself uses Main.PORT, 24680).
const PORT := 24681
const EVERY_SEC := 1.0
const FORGET_SEC := 3.5
const GAME := "openfire"

## What this host announces; {} while only listening.
var announce := {}
## Where announcements go: the network's broadcast address (tests set 127.0.0.1).
var target := "255.255.255.255"

var _udp := PacketPeerUDP.new()
var _listening := false
var _next_at := 0.0
## Address → {game entry, heard (ticks msec)}.
var _heard := {}


## Starts listening for games on the network. False when the port is taken (another Open Fire on this computer).
func listen() -> bool:
	_listening = _udp.bind(PORT) == OK
	return _listening


## Announces `info` ({name, map, code, port}) until freed or `announce` is cleared.
func start_announcing(info: Dictionary) -> void:
	announce = info
	_udp.set_broadcast_enabled(true)
	_next_at = 0.0


func _exit_tree() -> void:
	_udp.close()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not announce.is_empty() and now / 1000.0 >= _next_at:
		_next_at = now / 1000.0 + EVERY_SEC
		_udp.set_dest_address(target, PORT)
		var msg := announce.duplicate()
		msg["game"] = GAME
		msg["version"] = Updater.current_version()
		_udp.put_packet(JSON.stringify(msg).to_utf8_buffer())
	if not _listening:
		return
	var changed := false
	while _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		var from := _udp.get_packet_ip()
		var game := parse(bytes, from)
		if game.is_empty():
			continue
		changed = changed or not _heard.has(from) or _heard[from]["game"] != game
		_heard[from] = {"game": game, "heard": now}
	for addr: String in _heard.keys():
		if now - int(_heard[addr]["heard"]) > FORGET_SEC * 1000.0:
			_heard.erase(addr)
			changed = true
	if changed:
		games_changed.emit(games())


## The games heard now, sorted by host name.
func games() -> Array:
	var out := _heard.values().map(func(h: Dictionary) -> Dictionary: return h["game"])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return out


## One announcement as a game entry ({} when it isn't an Open Fire game of this version).
static func parse(bytes: PackedByteArray, from: String) -> Dictionary:
	var json := JSON.new()
	if bytes.size() > 1024 or json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	if d.get("game") != GAME or str(d.get("version", "")) != Updater.current_version():
		return {}
	return {"name": str(d.get("name", "")).left(24), "map": str(d.get("map", "")).left(40), "code": str(d.get("code", "")).left(12),
		"address": from, "port": int(d.get("port", 24680))}
