## Plays the game sounds from `GamePaths.sound_dir()`: the player's imported Return Fire files (wav/ effects, music/
## cut from SCORE.WAV by `OriginalImport`), or a developer's res://media (with mp3 music). Read raw,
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

## Every sound and track read so far, by full path (and "music:<dir>:<key>" for a developer file serving a music key):
## shared by every `Audio`, so a new match reads nothing again. `warm_up` fills it behind the title screen.
static var _streams := {}
static var _warm_thread: Thread
var _players: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _loop := AudioStreamPlayer.new()
var _engines := {}  # local seat → AudioStreamPlayer (`engine`)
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
	add_child(_loop)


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
	for path in paths:
		read[path] = _read_stream(path)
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


## The original's sound records (24 bytes each, listed by the table at `0x456AE0`): the name the game plays → [file,
## volume dB]. Each record names its sample and its own volume, attenuation vol / 200 − 30 dB capped at 0 (0xCCC →
## −13.6), so one file can play at several volumes: Click is GClick and HeliClick at −8.2, Servo is the ASV's Reload
## at −8.2 and the Servo at −2.7, Missile is Missle (ASV and turret missiles) at −8.2 and LargeMissle (helicopter and
## submarine missiles, weapon table `0x453610` +0x30) at −2.7. On PC every one-shot plays at its file's own rate
## (`sub_42CF00` sets only pan and volume; the record's rate field never reaches DirectSound). A name missing here
## plays its own file at −4 dB.
const RECORDS := {
	"BUTTON": ["BUTTON", -8.2],
	"BOOM": ["BOOM", 0.0],
	"SMALLBOOM": ["BOOM", -13.6],
	"BUBBLES": ["BUBBLES", -2.7],
	"MISSILE": ["MISSILE", -8.2],
	"LARGEMISSILE": ["MISSILE", -2.7],
	"GATEMOVE": ["GATEMOVE", -2.7],
	"CLICK": ["CLICK", -8.2],
	"RELOAD": ["SERVO", -8.2],
	"DING": ["DING", -8.2],
	"FUELWARN": ["FUELWARN", -8.2],
	"BUSHCRUS": ["BUSHCRUS", -8.2],
	"EXPLLAR": ["EXPLLAR", -2.7],
	"EXPLDEB": ["EXPLDEB", -8.2],
	"EXPLLOW": ["EXPLLOW", -8.2],
	"MANCRUSH": ["MANCRUSH", -8.2],
	"CANNON": ["CANNON", -2.7],
	"THROW1": ["THROW1", -2.7],
	"THROW2": ["THROW2", -2.7],
	"THROW3": ["THROW3", -2.7],
	"LAUGH": ["LAUGH", 0.0],
	"RAISE": ["RAISE", -13.6],
	"PRERAIS": ["PRERAIS", -13.6],
	"SERVO": ["SERVO", -2.7],
	"SPLASH": ["SPLASH", -8.2],
	"METALHIT": ["METALHI", -10.9],
	"MISSILEU": ["MISSILEU", -5.4],  # Concrete Hit and Dirt Hit, the big hits
	"CONCRETE": ["CONCRETE", -13.6],  # SmConcrete Hit
	"SMCONCRETE": ["CONCRETE", -13.6],
	"DIRTHIT": ["DIRTHIT", -13.6],  # SmDirt Hit
	"SMDIRT": ["DIRTHIT", -13.6],
	"JEEPSTAR": ["JEEPSTAR", 0.0],
	"BEACON": ["BEACON", -16.4],  # DumbDirect
	"TIREIN": ["TIREIN", -2.7],
	"TIREOUT": ["TIREOUT", -2.7],
	"OUTAMMO": ["OUTAMMO", -8.2],
}
## Looping records, re-pitched every tick: the helicopter's rotor (Heli, `sub_41D910`) and the engines (`sub_41D8C0`:
## tread for the tank and the ASV, JeepIdle for the jeep) → their volume dB.
const LOOP_DB := {"HELI": -8.7, "TREAD": -12.9, "JEEPIDLE": -13.6}
## The sounds the original does play at a set rate, and cuts short: the bunker lift's (`sub_40B980`, 11000 Hz × the
## lift script's factor through `sub_42D940`): PreRaise at 0.75 (8250 Hz) stopped after 46 ticks, Raise at 0.85
## (9350 Hz) after 240. [pitch against the file's own 11025 Hz, seconds].
const RATED := {"PRERAIS": [8250.0 / 11025.0, 46.0 / 60.0], "RAISE": [9350.0 / 11025.0, 240.0 / 60.0]}
var _plays := 0


func play(sound: String, volume_db: float = -4.0) -> void:
	if sound == "hallelujah" and music_on and has_music("discovery"):
		once("discovery")  # the original plays the flag house's Hallelujah as music, in full; the choir is for music off
		return
	if not _audible or not Progress.setting("sound", true):
		return
	var pitch := 1.0
	if RECORDS.has(sound):
		volume_db = RECORDS[sound][1]
		sound = RECORDS[sound][0]
	var cut := 0.0
	if RATED.has(sound):
		pitch = RATED[sound][0]
		cut = RATED[sound][1]
	var s := _load("wav/%s.wav" % sound)
	if s == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = s
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			_plays += 1
			p.set_meta("play", _plays)
			if cut > 0.0:
				var tag := _plays
				get_tree().create_timer(cut).timeout.connect(func() -> void:
					if is_instance_valid(p) and p.get_meta("play", 0) == tag:
						p.stop())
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


## Sample frames in `s`, whatever its format (HELI.wav is 8-bit mono, where a frame is one byte).
static func frame_count(s: AudioStreamWAV) -> int:
	return int(round(s.get_length() * s.mix_rate))


## Plays `sound` looping until another (or "") is asked for. `pitch`: the helicopter's rotor runs its loop at
## 2621 + 2621 × rotor speed Hz (`sub_41D910`), which the game passes in every frame.
func loop(sound: String, pitch: float = 1.0) -> void:
	_keep_looping(_loop, sound, pitch)


## An engine loop for `key` (a local seat), like `loop`: the original starts the vehicle def's +576 record when the
## vehicle comes up (the tread loop for the tank and the ASV; the jeep's start sound, then 98 ticks later its idle
## loop, `sub_41C390`) and sets its rate every tick to low + |speed| × (high − low) Hz (`sub_41D8C0`, def +580 / +584,
## speed in px/tick, no clamp). "" stops it.
func engine(key: int, sound: String, pitch: float = 1.0) -> void:
	if not _engines.has(key):
		if sound == "":
			return
		var p := AudioStreamPlayer.new()
		add_child(p)
		_engines[key] = p
	_keep_looping(_engines[key], sound, pitch)


## Keeps `p` looping `sound` at `pitch` and its record's volume, or stops it for "". The looping samples are only ever
## played this way, so their cached streams are marked to loop.
func _keep_looping(p: AudioStreamPlayer, sound: String, pitch: float) -> void:
	if sound == "" or not _audible or not Progress.setting("sound", true):
		p.stop()
		return
	p.pitch_scale = maxf(pitch, 0.01)
	p.volume_db = LOOP_DB.get(sound, -8.0)
	var s := _load("wav/%s.wav" % sound) as AudioStreamWAV
	if s == null:
		return
	if p.stream != s:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = Audio.frame_count(s)
		p.stream = s
	if not p.playing:
		p.play()
