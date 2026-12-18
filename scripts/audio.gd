## Plays the game sounds from `GamePaths.sound_dir()`: the player's imported Return Fire files (wav/ effects, music/
## cut from SCORE.WAV by `OriginalImport`), or a developer's res://media (with mp3 music). Read raw,
## no import step. The effects go through the original's mixer (`SoundMix`): heard from where they happen by the
## ears of this screen's views (`set_ears`), at most 15 at once, sharing each speaker's level by priority.
class_name Audio
extends Node

## Developer media (res://media/sound) for music keys without an imported cut (sound/music/<key>.res), and the drum
## roll, which the original plays from its own file (SOUND/DRUMS.WAV, kept with the sound effects). The endings have
## no developer copy.
const MUSIC := {
	"jeep": "mp3/7-flight-of-the-bumble-bee.mp3",
	"tank": "mp3/3-mars-the-bringer-of-war.mp3",
	"asv": "mp3/4-in-the-hall-of-the-mountain-king.mp3",
	"heli": "mp3/5-ride-of-the-valkyries.mp3",
	"pool": "mp3/1-dies-irae.mp3",
	"discovery": "mp3/6-hallelujah.mp3",
	"flag": "mp3/8-william-tell-overture.mp3",
	"win": "mp3/8-william-tell-overture.mp3",
	"drums": "wav/Drums.wav",
}
## Keys that play once, not looping: the cuts the original marks "play once" or that end on their own, and the drums.
const ONCE := ["tank_death", "jeep_death", "asv_death", "heli_death", "discovery", "flag", "sub", "drums"]

## Every sound and track read so far, by full path (and "music:<dir>:<key>" for a developer file serving a music key):
## shared by every `Audio`, so a new match reads nothing again. `warm_up` fills it behind the title screen.
static var _streams := {}
static var _warm_thread: Thread
var _music := AudioStreamPlayer.new()
## The original's mixer (`SoundMix`): which sounds play, and how loud on each speaker. Each of its voices plays on a
## pair of players here, one a speaker: the left one plays only the sample's left channel, the right one only its
## right (`_side`), each at that speaker's volume, so the two together give DirectSound's volume and pan.
var mix := SoundMix.new()
var _pairs: Array = []
## The voices playing: voice → [pair, clock when started, seconds to cut it after (0: plays out)].
var _playing := {}
## Loops asked for by key (an engine, a rotor, the drones' hum, `hold`): key → voice; and each loop's rate.
var _held := {}
var _rate := {}
## The music the game asks for, and where in it to start; a piece playing once (`once`) holds it back until done.
var _music_key := ""
var _music_from := 0.0
var _once_key := ""
var music_on: bool = Progress.setting("music", true) and Progress.setting("sound", true)
## False without a window (headless tests and tools), where nothing plays: nothing is audible there, and a sound or
## track still playing when Godot quits is reported as leaked objects at exit (most likely the mixer lets go of a
## stopped stream one mix later, after the engine has shut down). Sounds that end or change during play leak nothing.
var _audible := DisplayServer.get_name() != "headless"


## The players are children from the start, so an `Audio` freed before it ever enters the tree takes them with it.
func _init() -> void:
	_music.volume_db = -10.0
	add_child(_music)
	_music.finished.connect(_on_music_finished)
	for i in SoundMix.VOICES:
		var pair: Array[AudioStreamPlayer] = []
		for side in 2:
			var p := AudioStreamPlayer.new()
			add_child(p)
			pair.append(p)
		_pairs.append(pair)


func _dir() -> String:
	return GamePaths.sound_dir()


func _load(file: String) -> AudioStream:
	var path := _dir().path_join(file)
	if not _streams.has(path):
		_streams[path] = _read_stream(path)
	return _streams[path]


static func _read_stream(path: String) -> AudioStream:
	if not FileAccess.file_exists(path):
		return null
	if path.ends_with(".mp3"):
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(path)
		mp3.loop = true
		return mp3
	if path.ends_with(".res"):
		return ResourceLoader.load(path, "AudioStreamWAV")
	return _read_wav(FileAccess.get_file_as_bytes(path))


## Reads every sound effect and music track into the shared cache on a thread, so a deploy or a flag pickup never
## stalls a frame reading a file (a track took up to 13 ms). Called behind the title screen; reads only what isn't
## cached yet, so calling it again (after an import) costs little. Not without a window (tests, tools).
static func warm_up() -> void:
	if DisplayServer.get_name() == "headless" or not GamePaths.has_media():
		return
	if _warm_thread != null:
		if _warm_thread.is_alive():
			return
		_warm_thread.wait_to_finish()
	var dir := GamePaths.sound_dir()
	var paths: Array[String] = []
	for sub in ["wav", "music"]:
		if DirAccess.dir_exists_absolute(dir.path_join(sub)):
			for f in DirAccess.get_files_at(dir.path_join(sub)):
				if f.get_extension().to_lower() in ["wav", "res"]:
					paths.append(dir.path_join(sub).path_join(f))
	for key in MUSIC:
		paths.append(dir.path_join(MUSIC[key]))
	paths = paths.filter(func(path: String) -> bool: return not _streams.has(path))
	if paths.is_empty():
		return
	_warm_thread = Thread.new()
	_warm_thread.start(_read_all.bind(dir, paths))


## The warm-up thread: reads `paths` into its own dictionary, with each developer music key's own copy of its track
## (`_music_stream`; copying an MP3 parses it again), and hands the lot to the main thread to merge.
static func _read_all(dir: String, paths: Array[String]) -> void:
	var read := {}
	var sides := {"hallelujah": false}  # the files of the records, and whether they loop: their one-sided copies (`_side`)
	for r: Array in SoundMix.RECORDS.values():
		sides[r[0]] = r[5]
	for path in paths:
		read[path] = _read_stream(path)
		var file := path.get_file().get_basename()
		if read[path] is AudioStreamWAV and path.get_base_dir().get_file() == "wav" and sides.has(file):
			for right in [false, true]:
				read[_side_key(path, right, sides[file])] = _split(read[path], right, sides[file])
	for key in MUSIC:
		var base = read.get(dir.path_join(MUSIC[key]))
		if base != null and not FileAccess.file_exists(dir.path_join("music/%s.res" % key)):
			read["music:%s:%s" % [dir, key]] = _music_copy(base, key)
	_merge.call_deferred(read)


## A music key's stream from a developer track: looping, unless the key plays once. The track itself serves, set that
## way; a copy is made only for a key that plays once from a file another key loops (a copy of an MP3 holds all its data
## again: copying every track held about 60 MB twice).
static func _music_copy(s: AudioStream, key: String) -> AudioStream:
	if s is AudioStreamMP3:
		var loop := not key in ONCE
		var shared := false
		for other in MUSIC:
			if other != key and MUSIC[other] == MUSIC[key] and (not other in ONCE) != loop:
				shared = true
		if shared and not loop:
			s = s.duplicate()
		(s as AudioStreamMP3).loop = loop
	return s


static func _merge(read: Dictionary) -> void:
	for path in read:
		if not _streams.has(path):
			_streams[path] = read[path]


## Waits for a warm-up still reading (on quit), so its thread ends before the engine does.
static func finish_warm_up() -> void:
	if _warm_thread != null:
		_warm_thread.wait_to_finish()
		_warm_thread = null


## Tolerant PCM WAV reader: some of the original files carry chunk sizes that run past the end, which Godot's own
## loader complains about. Walks the RIFF chunks, clamps sizes, converts 8-bit unsigned to Godot's signed 8-bit.
static func _read_wav(bytes: PackedByteArray) -> AudioStreamWAV:
	if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var channels := 1
	var rate := 11025
	var bits := 8
	var data := PackedByteArray()
	var pos := 12
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := mini(bytes.decode_u32(pos + 4), bytes.size() - pos - 8)
		var body := pos + 8
		if id == "fmt " and size >= 16:
			channels = bytes.decode_u16(body + 2)
			rate = bytes.decode_u32(body + 4)
			bits = bytes.decode_u16(body + 14)
		elif id == "data":
			data = bytes.slice(body, body + size)
		pos = body + size + (size & 1)
	if data.is_empty():
		return null
	var wav := AudioStreamWAV.new()
	wav.mix_rate = rate
	wav.stereo = channels == 2
	if bits == 8:
		for i in data.size():
			data[i] = data[i] ^ 0x80
		wav.format = AudioStreamWAV.FORMAT_8_BITS
	else:
		wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = data
	return wav


## The sounds the original does play at a set rate, and cuts short, by record (`SoundMix.RECORDS`): the bunker lift's
## (`sub_40B980`, 11000 Hz × the lift script's factor through `sub_42D940`): PreRaise at 1.0 (11000 Hz) stopped after
## 66 ticks while the empty lift climbs to the upper row, PreRaise at 0.75 (8250 Hz) after 46 as the vehicle rolls on,
## Raise at 0.85 (9350 Hz) after 240. [pitch against the file's own 11025 Hz, seconds].
const RATED := {"PRERAIS_CLIMB": [11000.0 / 11025.0, 66.0 / 60.0], "PRERAIS": [8250.0 / 11025.0, 46.0 / 60.0],
	"RAISE": [9350.0 / 11025.0, 240.0 / 60.0]}
## Quieter than this is silence here (DirectSound goes down to −100 dB).
const FLOOR_DB := -80.0


## Plays `sound`'s record (`SoundMix.RECORDS`) where it happens: `at` is a world point, heard by each ear by its
## distance (`set_ears`), or null for a flat sound, full on both speakers (the bunker, the beacon, the laugh). A sound
## asked for while all 15 voices play, or that no ear can hear, is dropped, as in the original.
func play(sound: String, at: Variant = null) -> void:
	if sound == "hallelujah" and music_on and has_music("discovery"):
		once("discovery")  # the original plays the flag house's Hallelujah as music, in full; the choir is for music off
		return
	if not _audible or not is_inside_tree() or not Progress.setting("sound", true):
		return
	if mix.start(sound, SoundMix.px(at) if at != null else null) == null:
		return
	mix.mix()
	_apply()


## Keeps the loop `sound` going for `key` (an engine, a rotor, the drones' hum) at the world point `at` and rate
## `pitch`, started if it isn't playing; "" stops it. `at_right`: a source of its own for the right ear (the drones'
## hum, `sub_40EF80`). A loop asked for while every voice plays waits for one.
func hold(key: String, sound: String, at: Variant = null, pitch: float = 1.0, at_right: Variant = null) -> void:
	var v: SoundMix.Voice = _held.get(key)
	var off: bool = sound == "" or not _audible or not is_inside_tree() or not Progress.setting("sound", true)
	if v != null and (off or v.ended or v.record != sound):
		_stop(v)
		_held.erase(key)
		v = null
	if off:
		return
	var here: Variant = SoundMix.px(at) if at != null else null
	var right: Variant = SoundMix.px(at_right) if at_right != null else null
	if v == null:
		v = mix.start(sound, here, right)
		if v == null:
			return
		_held[key] = v
	v.at = here
	v.at_right = right
	_rate[v] = maxf(pitch, 0.01)
	if _playing.has(v):
		for p in _pairs[_playing[v][0]]:
			p.pitch_scale = _rate[v]


## Whether the loop `key` is going (`hold`).
func is_holding(key: String) -> bool:
	return _held.has(key)


## Where the ears are, in px (`SoundMix.px`, z the height): one player's view hears with two, ten px either side of
## its point; two players' views with one each, the left player's on the left speaker (`sub_40F2A0`, `sub_40F2E0`).
## Null: nothing heard on that side.
func set_ears(left: Variant, right: Variant) -> void:
	mix.ears = [left, right]


func _process(dt: float) -> void:
	mix.clock += dt
	if mix.voices.is_empty() and _playing.is_empty():
		return
	for v: SoundMix.Voice in _playing.keys():
		var p: AudioStreamPlayer = _pairs[_playing[v][0]][0]
		var cut: float = _playing[v][2]
		if (not v.loops and not p.playing) or (cut > 0.0 and mix.clock - float(_playing[v][1]) >= cut):
			_stop(v)
	mix.mix()
	_apply()


## Ends `v` and stops its players.
func _stop(v: SoundMix.Voice) -> void:
	mix.end(v)
	_release(v)
	_rate.erase(v)


func _release(v: SoundMix.Voice) -> void:
	if _playing.has(v):
		for p in _pairs[_playing[v][0]]:
			p.stop()
		_playing.erase(v)


## Brings the players in line with the mix: a voice that lost its channel (or ended) stops, one that has a channel
## plays, each speaker at its volume.
func _apply() -> void:
	for v: SoundMix.Voice in _playing.keys():
		if v.ended or v.channel < 0:
			_release(v)
	for v in mix.voices:
		if v.channel < 0:
			continue
		if not _playing.has(v) and not _begin(v):
			continue
		var pair: Array = _pairs[_playing[v][0]]
		pair[0].volume_db = maxf(v.left_db(), FLOOR_DB)
		pair[1].volume_db = maxf(v.right_db(), FLOOR_DB)
	for key in _held.keys():
		if (_held[key] as SoundMix.Voice).ended:
			_held.erase(key)


## Starts `v` on a free pair of players. False (and the voice ended) when its file isn't there.
func _begin(v: SoundMix.Voice) -> bool:
	var path := _dir().path_join("wav/%s.wav" % v.file)
	var s := _load("wav/%s.wav" % v.file) as AudioStreamWAV
	var free := -1
	var used := {}
	for w in _playing:
		used[_playing[w][0]] = true
	for i in _pairs.size():
		if not used.has(i):
			free = i
			break
	if s == null or free < 0:
		_stop(v)
		return false
	var pitch: float = RATED[v.record][0] if RATED.has(v.record) else _rate.get(v, 1.0)
	var pair: Array = _pairs[free]
	for side in 2:
		var p: AudioStreamPlayer = pair[side]
		p.stream = _side(path, s, side == 1, v.loops)
		p.pitch_scale = pitch
		p.volume_db = FLOOR_DB
		p.play()
	_playing[v] = [free, mix.clock, RATED[v.record][1] if RATED.has(v.record) else 0.0]
	return true


## `s` (read from `path`) as a stereo sound with only its `right` (or left) channel, the other silent: a mono sample
## on that side alone. Looping for a loop's record. Made once and kept with the streams.
static func _side(path: String, s: AudioStreamWAV, right: bool, loops: bool) -> AudioStreamWAV:
	var key := _side_key(path, right, loops)
	if not _streams.has(key):
		_streams[key] = _split(s, right, loops)
	return _streams[key]


static func _side_key(path: String, right: bool, loops: bool) -> String:
	return "%s|%s%s" % [path, "R" if right else "L", "~" if loops else ""]


static func _split(s: AudioStreamWAV, right: bool, loops: bool) -> AudioStreamWAV:
	var size := 1 if s.format == AudioStreamWAV.FORMAT_8_BITS else 2
	var step := size * (2 if s.stereo else 1)
	var data := s.data
	var frames := data.size() / step
	var out := PackedByteArray()
	if size == 1 and not s.stereo and frames > 0:
		# 8-bit mono, every effect of the original's: an image one row high, each sample a red pixel, widened to red and
		# green gives each sample a silent byte after it (zero: 8-bit samples are signed); one byte later, before it.
		# The same bytes as the loop below, some 200 times faster (EXPLLAR's 79 000 frames: 0.02 ms, not 3.8).
		var img := Image.create_from_data(frames, 1, false, Image.FORMAT_R8, data)
		img.convert(Image.FORMAT_RG8)
		out = img.get_data()
		if right:
			out = PackedByteArray([0]) + out.slice(0, out.size() - 1)
	else:
		out.resize(frames * size * 2)  # zeros: silence
		var from := size if s.stereo and right else 0
		var to := size if right else 0
		for f in frames:
			for b in size:
				out[f * size * 2 + to + b] = data[f * step + from + b]
	var wav := AudioStreamWAV.new()
	wav.format = s.format
	wav.mix_rate = s.mix_rate
	wav.stereo = true
	wav.data = out
	if loops:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = frames
	return wav


## Plays `key`'s music from `from` seconds in (ignored when it is already the music asked for). A looping piece plays
## until another is asked for; a once-only one plays out and leaves silence. While a piece plays `once`, the request
## waits and plays when it is done.
func music(key: String, from: float = 0.0) -> void:
	if key == _music_key:
		return
	_music_key = key
	_music_from = from
	if _once_key == "":
		_play(key, from)


## Plays `key` through once, holding back the music asked for meanwhile (`music`), which follows it: a vehicle's
## ending when it is lost, the Hallelujah when a flag house falls, the drum roll on the title.
func once(key: String) -> void:
	if not music_on or not _audible or _music_stream(key) == null:
		return
	_once_key = key
	_play(key, 0.0)


func _play(key: String, from: float) -> void:
	_music.stop()
	if not music_on or not _audible:
		return
	var s := _music_stream(key)
	if s:
		_music.stream = s
		_music.play(from if from < s.get_length() else 0.0)


func _on_music_finished() -> void:
	if _once_key != "":
		_once_key = ""
		_play(_music_key, _music_from)


## True when there is a track for `key` (imported music, or developer media).
static func has_music(key: String) -> bool:
	return FileAccess.file_exists(_music_res(key)) or (MUSIC.has(key) and FileAccess.file_exists(GamePaths.sound_dir().path_join(MUSIC[key])))


static func _music_res(key: String) -> String:
	return GamePaths.sound_dir().path_join("music/%s.res" % key)


func _music_stream(key: String) -> AudioStream:
	var res := _music_res(key)
	if FileAccess.file_exists(res):
		if not _streams.has(res):
			_streams[res] = ResourceLoader.load(res, "AudioStreamWAV")
		return _streams[res]
	if not MUSIC.has(key):
		return null
	var own := "music:%s:%s" % [_dir(), key]  # a developer file can serve two keys, one looping and one not
	if not _streams.has(own):
		var s := _load(MUSIC[key])
		_streams[own] = _music_copy(s, key) if s != null else null
	return _streams[own]


func toggle_music() -> void:
	music_on = not music_on
	Progress.set_setting("music", music_on)
	_once_key = ""
	if music_on:
		_play(_music_key, _music_from)
	else:
		_music.stop()


## For tests that make an `Audio` play (headless, with `_audible` set): after stopping everything, waits until the audio
## thread has let go of the stopped sounds (it does so a mix later, in real time, and the main thread frees them the
## frame after), so quitting doesn't report them as leaked.
static func let_go(tree: SceneTree) -> void:
	OS.delay_msec(100)
	for i in 2:
		await tree.process_frame


## Sample frames in `s`, whatever its format (HELI.wav is 8-bit mono, where a frame is one byte).
static func frame_count(s: AudioStreamWAV) -> int:
	return int(round(s.get_length() * s.mix_rate))
