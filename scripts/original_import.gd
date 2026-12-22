## Brings the player's own Return Fire files into the game, once: maps, sound effects, music, the intro and the victory films,
## read from a `DiscReader` and written under `GamePaths.original_dir()` in the layout the game plays from
## (maps/, sound/wav/, sound/music/, intro/, win*/). It builds a fresh folder next to the old one and swaps it in only when
## everything worked, so a failed or cancelled import leaves the previous copy alone. `run` is meant for a thread;
## the launcher reads `share` and `step` while it works.
class_name OriginalImport
extends RefCounted

const MANIFEST := "original.json"
## 2 added the intro.
const FORMAT := 2
## The oldest copy the game still plays, if without what came later.
const PLAYABLE_FORMAT := 1

## SCORE.WAV holds all the music; the original plays parts of it. Byte offsets into its sound data where the parts
## start and end (RFire.bin `0x449EF0`), and the data size they belong to.
const SCORE_MARKS := [
	0, 0, 14508036, 53567496, 53944328, 54361096, 81390812, 82144480, 82449636, 88747116, 125814868, 154597380,
	156106756, 156445224, 170838104, 170969176, 172968024, 173156440, 207502428, 208939096, 210364504, 215427160,
	216090712, 217147480, 217622636, 222562636,
]
const SCORE_DATA_BYTES := 222709396
## `Audio` music keys → [start mark, end mark, loops]: cues from the original's music table (`0x44A380`, 44 bytes a
## cue: start, resume and end marks, then flags with "play once" in byte 23; each cue's name is in the entry before
## it, at +24). The tank's three cues and the helicopter's two share one cut each, entered at a later mark
## (`seconds_in`).
const MUSIC := {
	"tank": [8, 12, true],  # cues 0–2, "Tank 1–3": Mars, the Bringer of War (from marks 8, 9 or 10)
	"tank_death": [11, 12, false],  # cue 3, "Tank Death": Mars's last bars
	"jeep": [13, 14, true],  # cue 4, "Jeep 1": Flight of the Bumble Bee
	"jeep_death": [22, 23, false],  # cue 5, "Jeep Death" (the bars cue 15, "Death", plays too)
	"asv": [5, 6, true],  # cue 6, "MSV 1": In the Hall of the Mountain King
	"asv_death": [6, 7, false],  # cue 7, "MSV Death"
	"heli": [1, 4, true],  # cues 8–9, "Heli 1–2": Ride of the Valkyries (from marks 1 or 2)
	"heli_death": [3, 4, false],  # cue 10, "HELI Death"
	"discovery": [15, 16, false],  # cue 11, "Flag Discovery": Hallelujah, when a flag house falls
	"flag": [17, 18, false],  # cue 12, "Flag Pickup": the William Tell gallop, once
	"win": [18, 19, true],  # cue 13, "Win": the overture's finale
	"pool": [20, 21, true],  # cue 14, "Bunker": Dies Irae (motor pool and menus)
	"sub": [24, 25, false],  # cue 16, "Sub" (not played yet)
}
## SCORE.WAV's sound data per second (44.1 kHz, 16-bit stereo).
const SCORE_BYTES_PER_SECOND := 44100 * 4


## Seconds into `key`'s cut where the score's `mark` falls: where the original enters a piece at a later mark.
static func seconds_in(key: String, mark: int) -> float:
	return float(SCORE_MARKS[mark] - SCORE_MARKS[MUSIC[key][0]]) / SCORE_BYTES_PER_SECOND
## The flag-house choir (sound "hallelujah", played with the music off): the Hallelujah cue's first seconds, faded.
const CHOIR_SECONDS := 2.0
## Films: disc file → folder. The intro's (`Intro.PARTS`) and the victory films (`VictoryClip.CLIPS`).
const FILMS := {
	"TITLE/TWI.STM": "intro/twi", "TITLE/PROLIFIC.STM": "intro/prolific", "TITLE/RF.STM": "intro/rf",
	"TITLE/WIN1.STM": "win1", "TITLE/WIN2.STM": "win2", "TITLE/WIN3.STM": "win3", "TITLE/WIN.STM": "win",
}
## The intro's stills (`Intro.PARTS`): name → disc files, the first one there wins (GTI's comes in two sizes). They are
## Windows bitmaps under another name.
const STILLS := {
	"emi": ["TITLE/EMI.RFA"], "gti": ["TITLE/GTIH.RFA", "TITLE/GTIL.RFA"], "silent": ["TITLE/SILENT.RFA"],
}

## Progress for the launcher: share done (0–1) and what it is doing.
var share := 0.0
var step := ""
## Counts once done: {maps, sounds, music, films, stills, icons}.
var counts := {}
var error := ""
var cancelled := false
var _reader: DiscReader
var _source := ""
var _mutex := Mutex.new()


func _init(reader: DiscReader, source_path: String) -> void:
	_reader = reader
	_source = source_path


## What a disc holds, before importing: {maps, sounds, music (bool), films}.
static func survey(reader: DiscReader) -> Dictionary:
	var maps := reader.list("WORLDS/", ".RFM").size()
	var sounds := reader.list("SOUND/", ".SDT").size()
	var films := 0
	for f: String in FILMS:
		if reader.has(f):
			films += 1
	return {"maps": maps, "sounds": sounds, "music": reader.has("SOUND/SCORE.WAV"), "films": films}


## The manifest of the copy in use ({} without one).
static func manifest(dir: String = GamePaths.original_dir()) -> Dictionary:
	var text := FileAccess.get_file_as_string(dir.path_join(MANIFEST))
	var data: Variant = JSON.parse_string(text) if text != "" else null
	return data if data is Dictionary else {}


func progress() -> Array:
	_mutex.lock()
	var out := [share, step]
	_mutex.unlock()
	return out


func _report(s: float, text: String = "") -> void:
	_mutex.lock()
	share = clampf(s, 0.0, 1.0)
	if text != "":
		step = text
	_mutex.unlock()


## Does the work; true when the new copy is in place. Safe to call from a thread.
func run() -> bool:
	var final_dir := GamePaths.original_dir()
	var work := final_dir + ".importing"
	_remove_tree(work)
	DirAccess.make_dir_recursive_absolute(work)
	var ok := _import_into(work)
	if ok and not cancelled:
		var old := final_dir + ".old"
		_remove_tree(old)
		if DirAccess.dir_exists_absolute(final_dir):
			DirAccess.rename_absolute(final_dir, old)
		if DirAccess.rename_absolute(work, final_dir) != OK:
			error = "Couldn't move the files into place."
			DirAccess.rename_absolute(old, final_dir)
			ok = false
		_remove_tree(old)
	else:
		_remove_tree(work)
	if ok and not cancelled:
		_report(1.0, "Done")
	return ok and not cancelled


func _import_into(dir: String) -> bool:
	var found := survey(_reader)
	if found["maps"] == 0:
		error = "No maps (WORLDS) on this copy."
		return false
	# Maps: WORLDS/1PLAYER/LEVEL1/RFMAP001.RFM → maps/1player/level1/rfmap001.rfm.
	var maps := 0
	var map_files := _reader.list("WORLDS/", ".RFM")
	for p: String in map_files:
		if cancelled:
			return false
		_report(0.05 * maps / map_files.size(), "Maps")
		if _write(dir.path_join("maps").path_join(p.trim_prefix("WORLDS/").to_lower()), _reader.read(p)):
			maps += 1
	# Sound effects: SOUND/*.SDT are WAVs under another name.
	var sounds := 0
	var sdt := _reader.list("SOUND/", ".SDT")
	for p: String in sdt:
		if cancelled:
			return false
		_report(0.05 + 0.05 * sounds / maxi(1, sdt.size()), "Sounds")
		if _write(dir.path_join("sound/wav/%s.wav" % p.get_file().get_basename()), _reader.read(p)):
			sounds += 1
	if _reader.has("SOUND/DRUMS.WAV"):
		_write(dir.path_join("sound/wav/Drums.wav"), _reader.read("SOUND/DRUMS.WAV"))
	# Music: cut from SCORE.WAV, compressed (QOA) and saved ready to play.
	var music := 0
	if _reader.has("SOUND/SCORE.WAV"):
		music = _import_music(dir)
		if music < 0:
			return false
	# The intro and the victory films.
	var stills := _import_stills(dir)
	var films := 0
	var film_names: Array = FILMS.keys().filter(func(f: String) -> bool: return _reader.has(f))
	for i in film_names.size():
		if cancelled:
			return false
		var f: String = film_names[i]
		var base := 0.7 + 0.3 * i / film_names.size()
		_report(base, "Films")
		var span := 0.3 / film_names.size()
		var n := StmFilm.convert(_reader.read(f), dir.path_join(FILMS[f]), func(s: float) -> void: _report(base + span * s))
		if n > 0:
			films += 1
	var icons := import_icons(_reader, dir)
	counts = {"maps": maps, "sounds": sounds, "music": music, "films": films, "stills": stills, "icons": icons}
	var m := {
		"format": FORMAT, "source": _source, "label": _reader.label, "volume": _reader.volume,
		"imported": int(Time.get_unix_time_from_system()),
	}
	m.merge(counts)
	return _write(dir.path_join(MANIFEST), JSON.stringify(m, "\t").to_utf8_buffer())


## The vehicle icons (`ArtCar.ICONS`) from ART/ART.CAR, as icons/<name>.png under `dir` (`VehicleIcons` reads
## them). Returns how many were written; a copy imported before there were icons gets them by importing it again.
static func import_icons(reader: DiscReader, dir: String) -> int:
	if not reader.has(ArtCar.PATH):
		return 0
	var car := reader.read(ArtCar.PATH)
	var written := 0
	for icon: String in ArtCar.ICONS:
		var img := ArtCar.sprite(car, ArtCar.ICONS[icon])
		if img == null:
			continue
		var path := dir.path_join("icons/%s.png" % icon)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if img.save_png(path) == OK:
			written += 1
	return written


## The intro's stills as intro/<name>.png under `dir`. Returns how many were written.
func _import_stills(dir: String) -> int:
	var written := 0
	for still: String in STILLS:
		for f: String in STILLS[still]:
			if not _reader.has(f):
				continue
			var img := Image.new()
			if img.load_bmp_from_buffer(_reader.read(f)) != OK:
				continue
			DirAccess.make_dir_recursive_absolute(dir.path_join("intro"))
			if img.save_png(dir.path_join("intro/%s.png" % still)) == OK:
				written += 1
				break
	return written


## The music parts the game plays, cut from SCORE.WAV. Returns how many were written, or -1 on a write error.
func _import_music(dir: String) -> int:
	var head := _reader.read("SOUND/SCORE.WAV", 0, 4096)
	var fmt := _wav_format(head)
	if fmt.is_empty() or fmt["data_bytes"] != SCORE_DATA_BYTES:
		push_warning("SCORE.WAV isn't the one these music marks belong to; music skipped.")
		return 0
	var written := 0
	var keys := MUSIC.keys()
	for i in keys.size():
		if cancelled:
			return 0
		var key: String = keys[i]
		_report(0.1 + 0.6 * i / keys.size(), "Music")
		var cue: Array = MUSIC[key]
		var start: int = SCORE_MARKS[cue[0]]
		var end: int = SCORE_MARKS[cue[1]]
		var pcm := _reader.read("SOUND/SCORE.WAV", fmt["data_at"] + start, end - start)
		var stream := _qoa(pcm, fmt)
		if stream == null:
			continue
		if cue[2]:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = pcm.size() / fmt["block"]
		var path := dir.path_join("sound/music/%s.res" % key)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if ResourceSaver.save(stream, path) != OK:
			error = "Couldn't write the music."
			return -1
		written += 1
		if key == "discovery":
			_write(dir.path_join("sound/wav/hallelujah.wav"), _choir(pcm, fmt))
	return written


static func _qoa(pcm: PackedByteArray, fmt: Dictionary) -> AudioStreamWAV:
	var wav := StmFilm.wav_header(pcm.size(), fmt["rate"], fmt["channels"], fmt["bits"])
	wav.append_array(pcm)
	return AudioStreamWAV.load_from_buffer(wav, {"compress/mode": 2})


## The first CHOIR_SECONDS of `pcm` (16-bit), with a short fade, as a WAV file.
static func _choir(pcm: PackedByteArray, fmt: Dictionary) -> PackedByteArray:
	var block: int = fmt["block"]
	var frames := mini(int(CHOIR_SECONDS * fmt["rate"]), pcm.size() / block)
	var cut := pcm.slice(0, frames * block)
	var fade := int(0.3 * fmt["rate"])
	if fmt["bits"] == 16:
		for f in range(maxi(0, frames - fade), frames):
			var g := float(frames - f) / fade
			for c in fmt["channels"]:
				var at: int = f * block + c * 2
				cut.encode_s16(at, int(cut.decode_s16(at) * g))
	var out := StmFilm.wav_header(cut.size(), fmt["rate"], fmt["channels"], fmt["bits"])
	out.append_array(cut)
	return out


## {rate, channels, bits, block, data_at, data_bytes} from a PCM WAV's first bytes; {} when it isn't one.
static func _wav_format(head: PackedByteArray) -> Dictionary:
	if head.size() < 44 or head.slice(0, 4).get_string_from_ascii() != "RIFF":
		return {}
	var out := {}
	var p := 12
	while p + 8 <= head.size():
		var id := head.slice(p, p + 4).get_string_from_ascii()
		var size := head.decode_u32(p + 4)
		if id == "fmt ":
			out["channels"] = head.decode_u16(p + 10)
			out["rate"] = head.decode_u32(p + 12)
			out["block"] = head.decode_u16(p + 20)
			out["bits"] = head.decode_u16(p + 22)
		elif id == "data":
			out["data_at"] = p + 8
			out["data_bytes"] = size
			break
		p += 8 + size + (size & 1)
	return out if out.has("data_at") and out.has("rate") else {}


func _write(path: String, bytes: PackedByteArray) -> bool:
	if bytes.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		error = "Couldn't write %s." % path
		return false
	f.store_buffer(bytes)
	f.close()
	return true


static func _remove_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_remove_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)
