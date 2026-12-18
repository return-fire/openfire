## The original's sound mixer, ported from RFire.bin: the voices (`sub_40F4D0`, `sub_40ECA0`), their gains by distance
## to the ears (`sub_40EDE0`, the drone hum's `sub_40EF80`), the priority order (`sub_40E690`, `sub_40E6D0`), the
## channels (`sub_40E870`) and the levels each pass (`sub_40E9F0`) that become DirectSound volume and pan
## (`sub_42D940`). Read from the code, not heard: nothing here was compared with the original by ear.
##
## Everything is in the original's units: px (32 a tile; x east, y south, z up), gains out of 0x10000, levels out of
## 0x7FFF, volume and pan in DirectSound's hundredths of a decibel. `Audio` plays what this decides.
##
## A pass, as the original runs every field frame (sound command 2):
## - every voice's gain to each ear is worked out again, and the voices sorted by priority (a record's own, dropping to
##   its later one after its hold), the quieter first among equals;
## - from the top, each voice an ear can hear holds a channel (20 of them; 15 voices, so all fit). A voice without one
##   takes the channel at the list's tail: the one held least recently, playing or not. Any voice still on that channel
##   is cut there: a one-shot ends, a loop waits for another;
## - a one-shot that no ear could hear when it started is dropped without playing;
## - each speaker has 0x7FFF to share: voices in priority order take their record's volume × gain from what is left, so
##   when many play at once the lowest are turned down. A level of 0 is still −22 dB, not silence, so a voice that has
##   moved out of earshot plays on faintly in the middle until it ends or loses its channel.
class_name SoundMix
extends RefCounted

## Voices (`sub_40F4D0`): a sound asked for while all are in use is dropped (`sub_40ECA0`).
const VOICES := 15
## DirectSound buffers (`sub_40F4D0`), handed out by `sub_40E870`.
const CHANNELS := 20
## What each speaker's voices share every pass (`dword_48C37C`, `dword_48C35C`).
const BUDGET := 0x7FFF
## Gain by distance (`sub_40EDE0`): full within 424 − 384 = 40 px, nothing from 424 px (13¼ tiles) out.
const REACH_PX := 424
const FADE_PX := 384
## One player's two ears, this far west and east of the view's point (`dword_44A0D0`, 10.0 in 16.16).
const EAR_SPREAD_PX := 10.0
## The sound clock (`sub_408E60`: timeGetTime() >> 4) ticks every 16 ms; records' holds count its ticks.
const CLOCK_SEC := 0.016
## Silence, in hundredths of a decibel (DirectSound's floor).
const SILENT := -10000

## The original's sound records (24 bytes each: the table at `0x456AE0` and the loops before it at `0x456660`), by the
## name the game plays: [file, volume (+16), priority (+8), priority after the hold (+9), hold in clock ticks (+10),
## loops (+11 bit 0)]. One file can serve several records: Click is GClick and HeliClick, Servo is the ASV's Reload
## and the Servo, Missle is Missle (ASV and turret missiles) and LargeMissle (helicopter and submarine missiles, weapon
## table `0x453610` +0x30). On PC every record plays at its file's own rate (`sub_42CF00` sets only volume and pan; the
## record's rate never reaches DirectSound), the bunker lift's sounds apart (`Audio.RATED`).
const RECORDS := {
	"BUTTON": ["BUTTON", 0x1111, 150, 140, 10, false],
	"BOOM": ["BOOM", 0x1777, 199, 150, 60, false],
	"SMALLBOOM": ["BOOM", 0xccc, 180, 140, 10, false],
	"BUBBLES": ["BUBBLES", 0x1555, 200, 100, 20, false],
	"MISSILE": ["MISSILE", 0x1111, 180, 140, 20, false],
	"LARGEMISSILE": ["MISSILE", 0x1555, 180, 140, 20, false],
	"GATEMOVE": ["GATEMOVE", 0x1555, 150, 100, 20, false],
	"GATECLOSE": ["CLICK", 0x1555, 150, 100, 20, false],  # as the leaves meet (`sub_418F70`)
	"CLICK": ["CLICK", 0x1111, 150, 140, 20, false],
	"RELOAD": ["SERVO", 0x1111, 120, 120, 20, false],
	"DING": ["DING", 0x1111, 120, 120, 20, false],
	"FUELWARN": ["FUELWARN", 0x1111, 120, 120, 20, false],
	"BUSHCRUS": ["BUSHCRUS", 0x1111, 120, 110, 20, false],
	"EXPLLAR": ["EXPLLAR", 0x1555, 190, 110, 40, false],
	"EXPLDEB": ["EXPLDEB", 0x1111, 190, 110, 40, false],
	"EXPLLOW": ["EXPLLOW", 0x1111, 190, 110, 40, false],
	"MANCRUSH": ["MANCRUSH", 0x1111, 120, 110, 10, false],
	"CANNON": ["CANNON", 0x1555, 180, 140, 10, false],
	"THROW1": ["THROW1", 0x1555, 150, 100, 20, false],
	"THROW2": ["THROW2", 0x1555, 150, 100, 20, false],
	"THROW3": ["THROW3", 0x1555, 150, 100, 20, false],
	"LAUGH": ["LAUGH", 0x2ccc, 200, 200, 10, false],
	"RAISE": ["RAISE", 0xccc, 150, 140, 60, false],
	"PRERAIS": ["PRERAIS", 0xccc, 150, 140, 60, false],
	"PRERAIS_CLIMB": ["PRERAIS", 0xccc, 150, 140, 60, false],  # the same record, at the upper row's climb rate (`Audio.RATED`)
	"SERVO": ["SERVO", 0x1555, 200, 150, 30, false],
	"SPLASH": ["SPLASH", 0x1111, 180, 150, 20, false],
	"METALHIT": ["METALHI", 0xeee, 180, 150, 20, false],
	"MISSILEU": ["MISSILEU", 0x1333, 180, 150, 20, false],  # Concrete Hit and Dirt Hit, the big hits
	"CONCRETE": ["CONCRETE", 0xccc, 180, 150, 20, false],  # SmConcrete Hit
	"SMCONCRETE": ["CONCRETE", 0xccc, 180, 150, 20, false],
	"DIRTHIT": ["DIRTHIT", 0xccc, 180, 150, 20, false],  # SmDirt Hit
	"SMDIRT": ["DIRTHIT", 0xccc, 180, 150, 20, false],
	"JEEPSTAR": ["JEEPSTAR", 0x2000, 180, 150, 60, false],
	"BEACON": ["BEACON", 0xaaa, 150, 140, 20, false],  # DumbDirect
	"TIREIN": ["TIREIN", 0x1555, 150, 140, 20, false],
	"TIREOUT": ["TIREOUT", 0x1555, 150, 140, 20, false],
	"OUTAMMO": ["OUTAMMO", 0x1111, 150, 140, 20, false],
	# The loops (`0x456660`…): the engines (tread for the tank and the ASV, JeepIdle for the jeep; `sub_41D8C0` sets
	# their rate), the helicopter's rotor (`sub_41D910`) and the drones' hum (`sub_433400`, its gains `sub_40EF80`).
	"TREAD": ["TREAD", 0xd55, 210, 100, 10, true],
	"JEEPIDLE": ["JEEPIDLE", 0xccc, 210, 100, 10, true],
	"HELI": ["HELI", 0x10a3, 210, 100, 10, true],
	"DRONE": ["DRONE", 0x1111, 210, 150, 20, true],
}
## A sound with no record of the original's (the flag house's choir with the music off): its own file, at about −4 dB.
const NO_RECORD := [0x1518, 150, 150, 20]


## One playing sound (`sub_40ECA0`'s 88-byte voice).
class Voice:
	extends RefCounted
	var record: String
	var file: String
	var volume: int
	var priority: int
	var later: int
	## When the priority drops to `later` (the clock, in seconds).
	var drops_at: float
	var loops: bool
	## Where it plays in px (x east, y south, z up), or null: flat, full to both speakers.
	var at: Variant = null
	## The right ear's own source in px, for the drones' hum (`sub_40EF80`: each ear hears the drone nearest its own
	## view). Null: `at`.
	var at_right: Variant = null
	## Gains to the left and right ear, out of 0x10000.
	var gain_left := 0
	var gain_right := 0
	## The channel it holds (`CHANNELS`), or -1: none, so it is silent.
	var channel := -1
	## Not through a pass yet: a one-shot no ear hears is dropped in its first.
	var fresh := true
	## Ended or dropped: its voice is free again.
	var ended := false
	## This pass's levels (out of 0x7FFF) and what they come to (hundredths of a dB).
	var level_left := 0
	var level_right := 0
	var volume_cb := SILENT
	var pan_cb := 0


	## What each speaker plays at, in dB, as DirectSound applies volume and pan: the louder side at the volume, the
	## other turned down by the pan.
	func left_db() -> float:
		return (volume_cb - maxi(pan_cb, 0)) / 100.0


	func right_db() -> float:
		return (volume_cb + mini(pan_cb, 0)) / 100.0


var voices: Array[Voice] = []
## The channels, front first: `_list` holds the channel numbers in list order, `_held` which voice each is bound to.
var _list: Array[int] = []
var _held: Array = []
## Each ear in px (Vector3, z its height), or null: no ear, nothing heard there. Left then right.
var ears: Array = [null, null]
## Each ear's share (out of 1): the original turns a view's ear down with its screen fade (view +224).
var ear_gain: Array[float] = [1.0, 1.0]
## The sound clock, in seconds.
var clock := 0.0


func _init() -> void:
	_held.resize(CHANNELS)
	# `sub_40F4D0` adds channels 1–20 each at the list's head, so the first handed out (from the tail) is channel 1.
	for c in CHANNELS:
		_list.push_front(c)


## A Godot world point (x east, y up, z south) in px.
static func px(at: Vector3) -> Vector3:
	return Vector3(at.x, at.z, at.y) * MapWorld.PX_PER_WORLD


## Starts `record` at `at` (px, or null for flat): its voice, or null when all `VOICES` are in use. A one-shot that no
## ear hears is dropped by the next `mix`, so check `ended` after it.
func start(record: String, at: Variant = null, at_right: Variant = null) -> Voice:
	if voices.size() >= VOICES:
		return null
	var v := Voice.new()
	var r: Array = RECORDS.get(record, [record] + NO_RECORD + [false])
	v.record = record
	v.file = r[0]
	v.volume = r[1]
	v.priority = r[2]
	v.later = r[3]
	v.drops_at = clock + float(r[4]) * CLOCK_SEC
	v.loops = r[5]
	v.at = at
	v.at_right = at_right
	_gains(v)
	voices.append(v)
	return v


## Ends `v` (a one-shot played out, a loop stopped: `sub_40F350`). Its channel is left where it is in the list.
func end(v: Voice) -> void:
	if v.ended:
		return
	v.ended = true
	if v.channel >= 0:
		_held[v.channel] = null
		v.channel = -1
	voices.erase(v)


## A pass (`sub_40E6D0`, `sub_40E870`, `sub_40E9F0`): gains, order, channels, levels. Voices cut or dropped come back
## `ended`.
func mix() -> void:
	for v in voices:
		if v.priority != v.later and v.drops_at < clock:
			v.priority = v.later
		_gains(v)
	_sort()
	# `sub_40E870`: the voices an ear hears, from the top, keep or take a channel.
	var hearing: Array[Voice] = []
	for v in voices:
		if hearing.size() >= CHANNELS:
			break
		if v.gain_left > 0 or v.gain_right > 0:
			if v.channel >= 0:
				_list.erase(v.channel)
			hearing.append(v)
	# Lowest priority first: those without a channel take the tail's; then all go back on at the head, so the highest
	# ends up in front.
	hearing.reverse()
	for v in hearing:
		if v.channel < 0 and not _list.is_empty():
			var c: int = _list.pop_back()
			var was: Voice = _held[c]
			if was != null and was != v:
				was.channel = -1
				if not was.loops:
					end(was)
			_held[c] = v
			v.channel = c
	for v in hearing:
		if v.channel >= 0:
			_list.push_front(v.channel)
	for v in voices.duplicate():
		if v.fresh and not v.loops and v.channel < 0:
			end(v)
		v.fresh = false
	_levels()


## `sub_40EDE0` (and `sub_40EF80` for a voice with a source for each ear): full within 40 px of an ear, falling to
## nothing at 424 px, by the distance in whole px (each axis's difference floored, the root truncated), times the ear's
## share. A flat voice is full to both.
func _gains(v: Voice) -> void:
	if v.at == null and v.at_right == null:
		v.gain_left = 0x10000
		v.gain_right = 0x10000
		return
	v.gain_left = _gain(0, v.at)
	v.gain_right = _gain(1, v.at_right if v.at_right != null else v.at)


func _gain(ear: int, at: Variant) -> int:
	if at == null or ears[ear] == null or ear_gain[ear] <= 0.0:
		return 0
	var from: Vector3 = at
	var to: Vector3 = ears[ear]
	# `sub_427070` floors each axis of (ear − source) in 16.16 before squaring.
	var d := Vector3i((to - from).floor())
	var g := REACH_PX - int(sqrt(float(d.x * d.x + d.y * d.y + d.z * d.z)))
	if g <= 0:
		return 0
	var gain := 0x10000 if g > FADE_PX else (g << 16) / FADE_PX
	if ear_gain[ear] < 1.0:
		gain = int(gain * ear_gain[ear])
	return gain


## The priority list (`sub_40E690`): higher priority first; among equals the quieter (both gains together) first.
## Stable, as the original's list only moves a voice past those it must.
func _sort() -> void:
	var order := {}
	for i in voices.size():
		order[voices[i]] = i
	voices.sort_custom(func(a: Voice, b: Voice) -> bool:
		if a.priority != b.priority:
			return a.priority > b.priority
		var qa := a.gain_left + a.gain_right
		var qb := b.gain_left + b.gain_right
		if qa != qb:
			return qa < qb
		return order[a] < order[b])


## `sub_40E9F0`: down the channel list from the front, each voice takes volume × gain from what its speaker has left;
## then each comes to a DirectSound volume, (louder level) / 3 − 2200, and a pan, 10000 × (right − left) / louder.
## (The first pass after a start sets (louder) / 2 − 3000 instead, `sub_42CF00`, for one field frame; not built.)
func _levels() -> void:
	var left := BUDGET
	var right := BUDGET
	for v in voices:
		v.level_left = 0
		v.level_right = 0
		v.volume_cb = SILENT
		v.pan_cb = 0
	for c in _list:
		var v: Voice = _held[c]
		if v == null:
			continue
		v.level_left = mini((v.volume * v.gain_left) >> 16, left)
		v.level_right = mini((v.volume * v.gain_right) >> 16, right)
		left -= v.level_left
		right -= v.level_right
		var loud := maxi(v.level_left, v.level_right)
		v.volume_cb = mini(loud / 3 - 2200, 0)
		v.pan_cb = 0 if v.level_left == v.level_right else clampi(10000 * (v.level_right - v.level_left) / loud, -10000, 10000)
