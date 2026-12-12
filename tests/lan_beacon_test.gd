## Games on your network (`LanBeacon`): an announcement reads as a game entry, while another game's, another version's
## or an oversized one doesn't; a host announcing over localhost is heard with its name, map, code and address, and
## drops off the list a while after it stops.
##   Godot --headless --path . -s tests/lan_beacon_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	var me := Updater.current_version()
	var good := JSON.stringify({"game": "openfire", "version": me, "name": "Petter", "map": "The Catwalk", "code": "K7QXPM", "port": 24680}).to_utf8_buffer()
	_check(LanBeacon.parse(good, "192.168.1.20") == {"name": "Petter", "map": "The Catwalk", "code": "K7QXPM", "address": "192.168.1.20", "port": 24680},
		"an announcement reads as a game, with the sender's address")
	_check(LanBeacon.parse(JSON.stringify({"game": "othergame", "version": me}).to_utf8_buffer(), "1.2.3.4").is_empty(), "another game's isn't listed")
	_check(LanBeacon.parse(JSON.stringify({"game": "openfire", "version": "0.0.1"}).to_utf8_buffer(), "1.2.3.4").is_empty(), "nor another version's")
	_check(LanBeacon.parse(("x".repeat(2000)).to_utf8_buffer(), "1.2.3.4").is_empty() and LanBeacon.parse("{".to_utf8_buffer(), "1.2.3.4").is_empty(),
		"nor an oversized or broken one")
	_run.call_deferred()


func _run() -> void:
	var listener := LanBeacon.new()
	root.add_child(listener)
	_check(listener.listen(), "the listener takes the port")
	var heard: Array = []
	listener.games_changed.connect(func(games: Array) -> void: heard.assign(games))
	var host := LanBeacon.new()
	host.target = "127.0.0.1"
	root.add_child(host)
	host.start_announcing({"name": "Petter", "map": "Random map 12", "code": "K7QXPM", "port": 24680})
	await _until(func() -> bool: return not heard.is_empty())
	_check(heard.size() == 1 and heard[0]["name"] == "Petter" and heard[0]["code"] == "K7QXPM" and heard[0]["address"] == "127.0.0.1",
		"a host announcing is heard: %s" % [heard])
	host.queue_free()
	await _until(func() -> bool: return heard.is_empty(), 8000)
	_check(heard.is_empty(), "and drops off a while after it stops")
	listener.queue_free()
	_finish()


func _until(done: Callable, msec: int = 5000) -> void:
	var end := Time.get_ticks_msec() + msec
	while not done.call() and Time.get_ticks_msec() < end:
		await process_frame
