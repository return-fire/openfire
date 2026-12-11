## Music as the original plays it (`Audio`, `Game._update_music`, `OriginalImport.MUSIC`): each vehicle its own piece
## (the helicopter Ride of the Valkyries), the tank's and helicopter's later entry points, a piece played once (the
## Hallelujah when a flag house falls, the title's drum roll) holding back the next until it is done, and once-only
## pieces not looping. Headless runs play nothing, so the player is made audible here and its choices checked.
##   Godot --headless --path godot -s tests/music_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures.append(what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := Audio.new()
	root.add_child(a)
	a._audible = true
	a.music_on = true
	_check(Game.VEHICLE_MUSIC["helicopter"] == "heli" and Audio.has_music("heli"), "the helicopter has its own piece: Ride of the Valkyries")
	_check(absf(OriginalImport.seconds_in("heli", 2) - 82.25) < 0.05, "Heli 2 enters the Valkyries at 82 s")
	_check(absf(OriginalImport.seconds_in("tank", 9) - 35.7) < 0.05 and absf(OriginalImport.seconds_in("tank", 10) - 245.83) < 0.05, "Tank 2 and 3 enter Mars at 36 s and 246 s")
	a.music("pool")
	var pool := a._music.stream
	a.play("hallelujah")
	_check(a._once_key == "discovery" and a._music.stream != pool, "a flag house falling plays the Hallelujah as music")
	a.music("heli", 5.0)
	_check(a._music_key == "heli" and a._once_key == "discovery", "music asked for meanwhile waits for the Hallelujah")
	a._on_music_finished()
	_check(a._once_key == "" and a._music.stream == a._music_stream("heli"), "then the waiting music plays")
	for key in ["discovery", "flag", "drums"]:
		var s := a._music_stream(key)
		var loops := (s as AudioStreamMP3).loop if s is AudioStreamMP3 else (s as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED
		_check(s != null and not loops, "%s plays once" % key)
	_check((a._music_stream("pool") as AudioStreamMP3).loop, "the motor pool music loops")
	a.music("pool")
	a.once("drums")
	_check(a._once_key == "drums" and a._music_key == "pool", "the title: the drum roll first, Dies Irae after")
	a.once("tank_death")
	_check(a._once_key == "drums", "an ending with no cut (developer files) leaves the music alone")
	a.music_on = false
	a.play("hallelujah")
	_check(a._once_key == "drums", "with the music off the choir sound stands in for the Hallelujah")
	a._music.stop()
	for i in 3:
		await process_frame  # let the mixer drop the stopped stream before quitting
	a.queue_free()
	for f in failures:
		printerr(f)
	print("OK" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
