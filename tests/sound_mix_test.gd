## The original's sound mixer (`SoundMix`), by numbers worked out by hand from RFire.bin's formulas (`sub_40EDE0`,
## `sub_40E870`, `sub_40E9F0`): gain by distance, volume and pan, the shared level, the voice limit, sounds no ear hears,
## a sound that drifts out of earshot, and the channel that is taken back from it. It checks the port against the
## formulas only: none of it has been heard next to the original. `Audio`'s one-sided copies of a sample are checked
## too, and (with the sound files here) that its players follow the mix; and the gate's clunk as its leaves meet.
## First the records themselves (`SoundMix.RECORDS`) and the engine loops (`Game.ENGINE`): each record names a file, a
## volume (1…0x7FFF) and priorities, the later no higher; the engines, rotor and hum loop and nothing else does; an
## engine runs at its low rate parked and at its high rate at 1 px/tick (7.5 wu/s, `sub_41D8C0`). With the original's
## files present, every file the records name is there.
##   Godot --headless --path . -s tests/sound_mix_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	_records()
	_distance()
	_hotseat()
	_shared_level()
	_limits()
	_out_of_earshot()
	_sides()
	await _gate_shut()
	await _audio()
	_finish()


func _records() -> void:
	var bad := []
	for key in SoundMix.RECORDS:
		var r: Array = SoundMix.RECORDS[key]
		if not (r[0] is String) or int(r[1]) < 1 or int(r[1]) > SoundMix.BUDGET or int(r[3]) > int(r[2]) or int(r[4]) < 0:
			bad.append(key)
	_check(bad.is_empty(), "every record names a file, a volume of 1…0x7FFF and a later priority no higher (wrong: %s)" % [bad])
	var loops := SoundMix.RECORDS.keys().filter(func(key: String) -> bool: return bool(SoundMix.RECORDS[key][5]))
	loops.sort()
	_check(loops == ["DRONE", "HELI", "JEEPIDLE", "TREAD"], "only the engines, the rotor and the hum loop (%s)" % [loops])
	var v := Vehicle.new()
	for kind in ["tank", "asv", "jeep"]:
		var e: Array = Game.ENGINE[kind]
		v.kind = kind
		v.horizontal_speed = 0.0
		var parked := Game.engine_pitch(v) * 11025.0
		v.horizontal_speed = 7.5
		var full := Game.engine_pitch(v) * 11025.0
		_check(absf(parked - float(e[1])) <= 0.5 and absf(full - float(e[2])) <= 0.5,
			"%s engine %s: %.0f Hz parked, %.0f Hz at 1 px/tick (want %s / %s)" % [kind, e[0], parked, full, e[1], e[2]])
	v.free()
	if GamePaths.has_media():
		var missing := []
		for key in SoundMix.RECORDS:
			var f: String = SoundMix.RECORDS[key][0]
			if not FileAccess.file_exists(GamePaths.sound_dir().path_join("wav/%s.wav" % f)) and not missing.has(f):
				missing.append(f)
		_check(missing.is_empty(), "every file the records name is among the original's sounds (missing: %s)" % [missing])
	else:
		print("(the original's files aren't here: the sound files weren't checked)")


## One player's ears ten px either side of `at` (px).
func _solo(m: SoundMix, at: Vector3) -> void:
	m.ears = [at - Vector3(SoundMix.EAR_SPREAD_PX, 0, 0), at + Vector3(SoundMix.EAR_SPREAD_PX, 0, 0)]


func _distance() -> void:
	var m := SoundMix.new()
	# The vehicle's own reload (0x1111) with the view at rest: its ears 12 px north of it on the ground, 15 px away,
	# inside the 40 px of full gain: 0x1111 / 3 − 2200 = −744, −7.44 dB both sides.
	_solo(m, Vector3(0, -12, 0))
	var v := m.start("RELOAD", Vector3.ZERO)
	m.mix()
	_check(v.gain_left == 0x10000 and v.gain_right == 0x10000 and v.volume_cb == -744 and v.pan_cb == 0,
		"at rest the vehicle's own reload is full: %d / %d, %d cB pan %d" % [v.gain_left, v.gain_right, v.volume_cb, v.pan_cb])
	# The jeep at speed, the camera 250 px back: the ears 250 px up, 250 px off; (424 − 250) / 384 → 29696, level 1979,
	# −15.41 dB.
	_solo(m, Vector3(0, -12, 250))
	m.mix()
	_check(v.gain_left == 29696 and v.level_left == 1979 and v.volume_cb == -1541 and is_equal_approx(v.left_db(), -15.41),
		"pulled back to 250 px it is quieter: gain %d, level %d, %.2f dB" % [v.gain_left, v.level_left, v.left_db()])
	m.end(v)
	# A big explosion 200 px east: the left ear 210 px off (gain 36522, level 3043), the right 190 (39936, 3327). Volume
	# 3327 / 3 − 2200 = −1091, pan 10000 × 284 / 3327 = 853: the right at −10.91 dB, the left 8.53 dB under it.
	_solo(m, Vector3.ZERO)
	v = m.start("EXPLLAR", Vector3(200, 0, 0))
	m.mix()
	_check(v.level_left == 3043 and v.level_right == 3327 and v.volume_cb == -1091 and v.pan_cb == 853,
		"200 px east: levels %d / %d, %d cB pan %d" % [v.level_left, v.level_right, v.volume_cb, v.pan_cb])
	_check(is_equal_approx(v.right_db(), -10.91) and is_equal_approx(v.left_db(), -19.44),
		"…the right speaker %.2f dB, the left %.2f dB" % [v.right_db(), v.left_db()])
	# Flat sounds are full to both: the lift's 0xccc at 3276 / 3 − 2200 = −1108.
	var lift := m.start("PRERAIS")
	m.mix()
	_check(lift.gain_left == 0x10000 and lift.volume_cb == -1108 and lift.pan_cb == 0, "the lift plays flat at −11.08 dB (%d cB)" % lift.volume_cb)
	# A Godot point in px: x east, z south as y, y up as z.
	_check(SoundMix.px(Vector3(1, 2, 3)) == Vector3(8, 24, 16), "world points become px (x, south, up): %s" % SoundMix.px(Vector3(1, 2, 3)))


## Two players: one ear each. Player one's tread, by player one's view, is full on the left and gone on the right.
func _hotseat() -> void:
	var m := SoundMix.new()
	m.ears = [Vector3.ZERO, Vector3(1000, 0, 0)]
	var v := m.start("TREAD", Vector3(0, 12, 0))
	m.mix()
	_check(v.level_left == 0xd55 and v.level_right == 0 and v.volume_cb == -1063 and v.pan_cb == -10000,
		"player one's engine: levels %d / %d, %d cB pan %d" % [v.level_left, v.level_right, v.volume_cb, v.pan_cb])
	_check(is_equal_approx(v.left_db(), -10.63) and v.right_db() <= -100.0, "…left %.2f dB, right %.2f dB" % [v.left_db(), v.right_db()])


## Six full explosions (0x1555 each, 32766 together) use up a speaker's 0x7FFF: a reload that started before them, of
## lower priority (120 against 190), is left 1, which is −22 dB, not silence.
func _shared_level() -> void:
	var m := SoundMix.new()
	_solo(m, Vector3.ZERO)
	var reload := m.start("RELOAD")
	m.mix()
	_check(reload.level_left == 0x1111, "alone, the reload has its own level (%d)" % reload.level_left)
	var booms: Array[SoundMix.Voice] = []
	for i in 6:
		booms.append(m.start("EXPLLAR"))
	m.mix()
	var full := booms.all(func(b: SoundMix.Voice) -> bool: return b.level_left == 0x1555 and b.level_right == 0x1555)
	_check(full and reload.level_left == 1 and reload.level_right == 1 and reload.volume_cb == -2200,
		"under six explosions the reload is turned down to level %d, %d cB" % [reload.level_left, reload.volume_cb])
	_check(m.voices[0].priority == 190 and m.voices[-1] == reload, "the voices run highest priority first")
	# After its 20 clock ticks (40 for the explosions) the reload drops to 120 still; the explosions to 110, under it.
	m.clock += 41 * SoundMix.CLOCK_SEC
	m.mix()
	_check(booms[0].priority == 110 and reload.priority == 120 and reload.level_left == 0x1111,
		"once their hold is over the explosions drop to 110 and the reload (120) has its level back (%d)" % reload.level_left)


## Fifteen voices; a sixteenth is dropped. A one-shot no ear hears is dropped at once; a loop waits, silent.
func _limits() -> void:
	var m := SoundMix.new()
	_solo(m, Vector3.ZERO)
	for i in SoundMix.VOICES:
		m.start("CLICK")
	m.mix()
	_check(m.start("BOOM") == null, "with %d voices playing a new sound is dropped" % SoundMix.VOICES)
	m = SoundMix.new()
	_solo(m, Vector3.ZERO)
	var far := m.start("BOOM", Vector3(500, 0, 0))
	var hum := m.start("DRONE", Vector3(500, 0, 0))
	m.mix()
	_check(far.ended and not hum.ended and hum.channel < 0 and m.voices.size() == 1,
		"out of earshot (424 px) a one-shot is dropped, a loop waits without a channel")
	hum.at = Vector3(30, 0, 0)
	m.mix()
	_check(hum.channel >= 0 and hum.gain_left == 0x10000, "the loop plays once it comes near")
	# Each ear hears the hum from its own drone (`sub_40EF80`).
	m.ears = [Vector3.ZERO, Vector3(2000, 0, 0)]
	hum.at = Vector3(100, 0, 0)
	hum.at_right = Vector3(2000, 30, 0)
	m.mix()
	_check(hum.gain_left == ((424 - 100) << 16) / 384 and hum.gain_right == 0x10000, "the hum: each ear from its own drone (%d / %d)" % [hum.gain_left, hum.gain_right])


## A sound that was heard and then drifts out of earshot plays on at −22 dB, centred, on the channel it had, until that
## channel comes round to the tail of the list again: then the next new sound takes it and it ends.
func _out_of_earshot() -> void:
	var m := SoundMix.new()
	_solo(m, Vector3.ZERO)
	var gate := m.start("GATEMOVE", Vector3(20, 0, 0))
	m.mix()
	_solo(m, Vector3(1000, 0, 0))
	m.mix()
	_check(not gate.ended and gate.channel >= 0 and gate.volume_cb == -2200 and gate.pan_cb == 0,
		"out of earshot it plays on at %d cB, pan %d" % [gate.volume_cb, gate.pan_cb])
	# Each later sound takes the channel least recently held: the 19 others first, the gate's on the 20th.
	for i in SoundMix.CHANNELS - 1:
		var v := m.start("CLICK", Vector3(1000, 0, 0))
		m.mix()
		m.end(v)
	_check(not gate.ended, "after 19 more sounds it still plays")
	m.start("CLICK", Vector3(1000, 0, 0))
	m.mix()
	_check(gate.ended, "the 20th takes its channel and it ends")


## `Audio`'s one-sided copies: a mono 8-bit sample on the left only, then on the right only, the other side silent.
func _sides() -> void:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_8_BITS
	s.mix_rate = 11025
	s.data = PackedByteArray([10, 20, 30])
	var left := Audio._split(s, false, false)
	var right := Audio._split(s, true, true)
	_check(left.stereo and left.data == PackedByteArray([10, 0, 20, 0, 30, 0]) and left.mix_rate == 11025,
		"the left copy: %s" % left.data)
	_check(right.data == PackedByteArray([0, 10, 0, 20, 0, 30]) and right.loop_mode == AudioStreamWAV.LOOP_FORWARD and right.loop_end == 3,
		"the right copy, looping: %s" % right.data)
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.stereo = true
	s.data = PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8])
	_check(Audio._split(s, true, false).data == PackedByteArray([0, 0, 3, 4, 0, 0, 7, 8]), "a 16-bit stereo sample's right copy keeps its right channel")


## A gate (Gate H, tile 191) that opens and then shuts: GateClose once its leaves meet, half a second after it starts
## closing (`sub_418F70`), not before, and at the gate.
func _gate_shut() -> void:
	TileDb.ensure_loaded()
	var rfm := RfmMap.blank()
	rfm.set_tile(10, 10, 191)
	var w := MapWorld.new()
	w.load_rfm(rfm)
	var t := TerrainView.new()
	root.add_child(t)
	await process_frame
	t.build(w)
	var heard: Array[Vector3] = []
	t.gate_shut.connect(func(at: Vector3) -> void: heard.append(at))
	var cell := Vector2i(10, 10)
	t.set_gate_open(cell, true)
	for i in 40:
		t._process(1.0 / 60.0)
	t.set_gate_open(cell, false)
	for i in 25:
		t._process(1.0 / 60.0)
	var early := heard.size()
	for i in 10:
		t._process(1.0 / 60.0)
	var c := w.cell_center(10, 10)
	_check(early == 0 and heard.size() == 1 and heard[0].is_equal_approx(MapWorld.to_3d(c.x, c.y)),
		"the gate clunks shut once, as its leaves meet, at the gate (%d early, %s)" % [early, heard])
	t.free()


## `Audio` with its players (made to play here, though a headless run is silent): a near explosion takes a pair, each
## side on its own copy at the mix's volume; one too far is dropped; an engine loop is held at its rate, then stopped;
## the lift's PreRaise plays at the rate and for the time its record asks.
func _audio() -> void:
	if not FileAccess.file_exists(GamePaths.sound_dir().path_join("wav/BOOM.wav")) or not Progress.setting("sound", true):
		print("(no sound files here, or sound is off: Audio's players weren't checked)")
		return
	var a := Audio.new()
	a._audible = true
	root.add_child(a)
	await process_frame
	a.set_ears(Vector3(-10, 0, 0), Vector3(10, 0, 0))
	a.play("BOOM", Vector3(1, 0, 0))  # 8 px east: both ears within 40 px, so full and centred: 0x1777 → −1.98 dB
	var v: SoundMix.Voice = a.mix.voices[0] if a.mix.voices.size() == 1 else null
	var pair: Array = a._pairs[a._playing[v][0]] if v != null and a._playing.has(v) else []
	_check(pair.size() == 2 and pair[0].playing and pair[1].playing, "a near explosion plays on a pair of players")
	if pair.size() == 2:
		var l: AudioStreamWAV = pair[0].stream
		var r: AudioStreamWAV = pair[1].stream
		_check(l.stereo and r.stereo and l.data.size() == r.data.size() and l.data != r.data, "…each on its own side's copy of Boom")
		_check(is_equal_approx(pair[0].volume_db, -1.98) and is_equal_approx(pair[1].volume_db, -1.98),
			"…both at −1.98 dB (%.2f / %.2f)" % [pair[0].volume_db, pair[1].volume_db])
	a.play("BOOM", Vector3(80, 0, 0))  # 640 px off
	_check(a.mix.voices.size() == 1, "an explosion out of earshot is dropped")
	a.hold("engine:0", "TREAD", Vector3(0, 0, 2), 0.5)  # 16 px south
	a._process(1.0 / 60.0)
	var tread: SoundMix.Voice = a._held.get("engine:0")
	_check(tread != null and a._playing.has(tread) and is_equal_approx(a._pairs[a._playing[tread][0]][0].pitch_scale, 0.5),
		"an engine loop is held, playing at its rate")
	a.hold("engine:0", "")
	a._process(1.0 / 60.0)
	_check(tread != null and tread.ended and not a._playing.has(tread) and not a.is_holding("engine:0"), "…and stops when asked")
	# The bunker lift's PreRaise, one record at two rates: full (11000 Hz) as the empty lift climbs, 0.75 as it rolls on.
	for c in [["PRERAIS_CLIMB", 11000.0 / 11025.0, 66.0 / 60.0], ["PRERAIS", 8250.0 / 11025.0, 46.0 / 60.0]]:
		a.play(c[0])
		var lift: SoundMix.Voice = a.mix.voices.back() if not a.mix.voices.is_empty() else null
		var played: bool = lift != null and lift.record == c[0] and a._playing.has(lift)
		_check(played and lift.file == "PRERAIS" and is_equal_approx(a._pairs[a._playing[lift][0]][0].pitch_scale, c[1])
			and is_equal_approx(float(a._playing[lift][2]), c[2]), "%s plays PreRaise at %.3f, cut after %.2f s" % [c[0], c[1], c[2]])
	for w in a._playing.keys():
		a._stop(w)
	await Audio.let_go(self)
	a.free()
	Audio._streams.clear()  # the shared cache would outlive the engine's check for leaks
