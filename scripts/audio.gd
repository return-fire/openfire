## Plays the game sounds from `GamePaths.sound_dir()`: the player's imported Return Fire files (wav/ effects, music/
## cut from SCORE.WAV by `OriginalImport`), or a developer's res://media (`pnpm godot:data`, with mp3 music). Read raw,
## no import step.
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

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _loop := AudioStreamPlayer.new()
## The music the game asks for, and where in it to start; a piece playing once (`once`) holds it back until done.
var _music_key := ""
var _music_from := 0.0
var _once_key := ""
var music_on: bool = Progress.setting("music", true) and Progress.setting("sound", true)
## False without a window (headless tests and tools), where nothing plays: nothing is audible there, and a sound or
## track still playing when Godot quits is reported as leaked objects at exit (most likely the mixer lets go of a
## stopped stream one mix later, after the engine has shut down). Sounds that end or change during play leak nothing.
var _audible := DisplayServer.get_name() != "headless"


func _ready() -> void:
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music.volume_db = -10.0
	add_child(_music)
	_music.finished.connect(_on_music_finished)
	_loop.volume_db = -8.0
	add_child(_loop)


func _dir() -> String:
	return GamePaths.sound_dir()


func _load(file: String) -> AudioStream:
	if _streams.has(file):
		return _streams[file]
	var path := _dir().path_join(file)
	var stream: AudioStream = null
	if FileAccess.file_exists(path):
		if file.ends_with(".mp3"):
			var mp3 := AudioStreamMP3.new()
			mp3.data = FileAccess.get_file_as_bytes(path)
			mp3.loop = true
			stream = mp3
		else:
			stream = _read_wav(FileAccess.get_file_as_bytes(path))
	_streams[file] = stream
	return stream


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


## Sound records that reuse another sample at their own rate and volume (decoded from the original's effect scripts,
## web `weaponSfx.ts`).
const VARIANTS := {
	# Object hit (`0x44D380`): MetalHit1–4 at random, all MetalHi at rates 1, 1, 0.8 and 1.3.
	"METALHIT": ["METALHI", [1.0, 1.0, 0.8, 1.3], -5.0],
	# SmallBoom: Boom at twice its rate and ~0.55 of its volume (0xCCC vs 0x1777).
	"SMALLBOOM": ["BOOM", [2.0], -9.2],
}


func play(sound: String, volume_db: float = -4.0) -> void:
	if sound == "hallelujah" and music_on and has_music("discovery"):
		once("discovery")  # the original plays the flag house's Hallelujah as music, in full; the choir is for music off
		return
	if not _audible or not Progress.setting("sound", true):
		return
	var pitch := 1.0
	if VARIANTS.has(sound):
		var v: Array = VARIANTS[sound]
		pitch = (v[1] as Array).pick_random()
		volume_db = v[2]
		sound = v[0]
	var s := _load("wav/%s.wav" % sound)
	if s == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = s
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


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
	var own := "music:" + key  # a developer file can serve two keys, one looping and one not
	if not _streams.has(own):
		var s := _load(MUSIC[key])
		if s is AudioStreamMP3:
			s = s.duplicate()
			(s as AudioStreamMP3).loop = not key in ONCE
		_streams[own] = s
	return _streams[own]


func toggle_music() -> void:
	music_on = not music_on
	Progress.set_setting("music", music_on)
	_once_key = ""
	if music_on:
		_play(_music_key, _music_from)
	else:
		_music.stop()


## Sample frames in `s`, whatever its format (HELI.wav is 8-bit mono, where a frame is one byte).
static func frame_count(s: AudioStreamWAV) -> int:
	return int(round(s.get_length() * s.mix_rate))


func loop(sound: String) -> void:
	if sound == "" or not _audible or not Progress.setting("sound", true):
		_loop.stop()
		return
	var s := _load("wav/%s.wav" % sound) as AudioStreamWAV
	if s == null:
		return
	if _loop.stream != s:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = Audio.frame_count(s)
		_loop.stream = s
	if not _loop.playing:
		_loop.play()
