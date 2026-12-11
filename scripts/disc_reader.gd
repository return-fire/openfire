## Reads the files of a Return Fire CD wherever the player keeps them: a folder (the CD itself or a copy of it), a disc
## image (.iso, or .cue/.bin with 2048- or 2352-byte sectors) or a .zip of either. Paths are the disc's own, upper case
## with "/" ("SOUND/SCORE.WAV"), measured from the disc root: the folder that holds WORLDS and SOUND, found however deep
## the copy sits. `open` gives null and `last_error` a reason the launcher can show.
class_name DiscReader
extends RefCounted

## A folder is searched this many levels down for the disc root (a download folder holding "RFIRE US/…" works).
const MAX_DEPTH := 4
## Stop listing a folder after this many files: the player picked something far too big (a whole drive).
const MAX_FILES := 20000
const IMAGE_EXTENSIONS := ["iso", "cue", "bin", "img"]

static var last_error := ""

## What the player picked, for the status line ("RFIRE US.iso").
var label := ""
## The ISO volume name, when there is one ("RFIRE US").
var volume := ""
## Disc path → [where, size]: a folder file's absolute path, or an image extent's first sector, or a zip entry name.
var _entries := {}
var _kind := ""
var _image: FileAccess
var _sector_size := 2048
var _sector_offset := 0
var _zip: ZIPReader
var _zip_cache_name := ""
var _zip_cache := PackedByteArray()
## A disc image that came out of a zip, deleted on close.
var _temp_image := ""


## Opens `path` (folder, image, cue sheet or zip). Null when it holds no Return Fire disc; see `last_error`.
static func open(path: String) -> DiscReader:
	last_error = ""
	var r := DiscReader.new()
	r.label = path.get_file() if path.get_file() != "" else path
	var ok := false
	if DirAccess.dir_exists_absolute(path):
		ok = r._open_folder(path)
	elif FileAccess.file_exists(path):
		match path.get_extension().to_lower():
			"zip":
				ok = r._open_zip(path)
			"cue":
				ok = r._open_cue(path)
			_:
				ok = r._open_image(path)
	else:
		last_error = "Can't find %s." % path
	if not ok:
		r.close()
		return null
	if not r._find_root():
		r.close()
		if last_error == "":
			last_error = "No Return Fire files in %s: no WORLDS or SOUND folder." % r.label
		return null
	return r


func close() -> void:
	if _image:
		_image.close()
		_image = null
	if _zip:
		_zip.close()
		_zip = null
	_zip_cache = PackedByteArray()
	if _temp_image != "":
		DirAccess.remove_absolute(_temp_image)
		_temp_image = ""


func has(path: String) -> bool:
	return _entries.has(path.to_upper())


## Size in bytes; -1 for a zip entry not read yet.
func size_of(path: String) -> int:
	var e: Array = _entries.get(path.to_upper(), [null, -1])
	return int(e[1])


## Every disc path that starts with `prefix` ("WORLDS/") and ends with `suffix` (".RFM"), sorted.
func list(prefix: String = "", suffix: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	var p := prefix.to_upper()
	var e := suffix.to_upper()
	for k: String in _entries:
		if k.begins_with(p) and k.ends_with(e):
			out.append(k)
	out.sort()
	return out


## `length` bytes of `path` from `offset` (all of it by default). Empty when the file is missing.
func read(path: String, offset: int = 0, length: int = -1) -> PackedByteArray:
	var key := path.to_upper()
	if not _entries.has(key):
		return PackedByteArray()
	var where: Variant = _entries[key][0]
	if _kind == "zip" and _zip_cache_name != str(where):
		_zip_cache = _zip.read_file(str(where))
		_zip_cache_name = str(where)
		_entries[key][1] = _zip_cache.size()
	var size: int = _entries[key][1]
	offset = clampi(offset, 0, size)
	if length < 0 or offset + length > size:
		length = size - offset
	if length <= 0:
		return PackedByteArray()
	match _kind:
		"folder":
			var f := FileAccess.open(str(where), FileAccess.READ)
			if f == null:
				return PackedByteArray()
			f.seek(offset)
			var b := f.get_buffer(length)
			f.close()
			return b
		"image":
			return _read_sectors(int(where), offset, length)
		"zip":
			return _zip_cache.slice(offset, offset + length)
	return PackedByteArray()


# ── folders ───────────────────────────────────────────────────────────────────


func _open_folder(path: String) -> bool:
	_kind = "folder"
	var count := [0]
	_list_folder(path.rstrip("/\\"), "", 0, count)
	if _has_disc_root():
		return true
	# No game files: perhaps the download folder, holding the disc image or zip itself.
	for f: String in _entries.keys():
		var abs_path := str(_entries[f][0])
		if abs_path.get_extension().to_lower() in IMAGE_EXTENSIONS + ["zip"] and f.count("/") <= 1:
			var inner := DiscReader.open(abs_path)
			if inner:
				_adopt(inner)
				return true
	_entries.clear()
	return true


func _list_folder(abs_dir: String, rel: String, depth: int, count: Array) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null or count[0] >= MAX_FILES:
		return
	d.include_hidden = false
	for f in d.get_files():
		count[0] += 1
		if count[0] >= MAX_FILES:
			return
		var p := abs_dir.path_join(f)
		_entries[(rel + f).to_upper()] = [p, FileAccess.get_size(p) if FileAccess.file_exists(p) else 0]
	if depth >= MAX_DEPTH:
		return
	for sub in d.get_directories():
		_list_folder(abs_dir.path_join(sub), rel + sub + "/", depth + 1, count)


## Take over another reader's files (a disc image found inside a picked folder).
func _adopt(other: DiscReader) -> void:
	_kind = other._kind
	_entries = other._entries
	_image = other._image
	_sector_size = other._sector_size
	_sector_offset = other._sector_offset
	_zip = other._zip
	_temp_image = other._temp_image
	volume = other.volume
	label = other.label
	other._image = null
	other._zip = null
	other._temp_image = ""


# ── disc images (ISO 9660) ────────────────────────────────────────────────────


func _open_cue(path: String) -> bool:
	var text := FileAccess.get_file_as_string(path)
	for line in text.split("\n"):
		var l := line.strip_edges()
		if l.to_upper().begins_with("FILE "):
			var name := l.substr(5)
			if name.begins_with("\""):
				name = name.substr(1, name.find("\"", 1) - 1)
			else:
				name = name.split(" ")[0]
			var bin := _find_case_insensitive(path.get_base_dir(), name)
			if bin == "":
				last_error = "The cue sheet points at %s, which isn't next to it." % name
				return false
			var ok := _open_image(bin)
			label = path.get_file()
			return ok
	last_error = "%s has no FILE line." % path.get_file()
	return false


static func _find_case_insensitive(dir: String, name: String) -> String:
	if FileAccess.file_exists(dir.path_join(name)):
		return dir.path_join(name)
	var d := DirAccess.open(dir)
	if d:
		for f in d.get_files():
			if f.to_lower() == name.get_file().to_lower():
				return dir.path_join(f)
	return ""


func _open_image(path: String) -> bool:
	_kind = "image"
	_image = FileAccess.open(path, FileAccess.READ)
	if _image == null:
		last_error = "Can't open %s." % path.get_file()
		return false
	# The primary volume descriptor sits in sector 16: plain 2048-byte sectors, or raw 2352-byte ones (mode 1 keeps
	# its data at +16, mode 2 form 1 at +24).
	for layout in [[2048, 0], [2352, 16], [2352, 24]]:
		_sector_size = layout[0]
		_sector_offset = layout[1]
		var pvd := _sector(16)
		if pvd.size() >= 2048 and pvd[0] == 1 and pvd.slice(1, 6).get_string_from_ascii() == "CD001":
			volume = pvd.slice(40, 72).get_string_from_ascii().strip_edges()
			var root := pvd.slice(156, 190)
			_walk(root.decode_u32(2), root.decode_u32(10), "", 0)
			return true
	last_error = "%s isn't a CD image this can read (ISO 9660)." % path.get_file()
	return false


func _sector(n: int) -> PackedByteArray:
	_image.seek(n * _sector_size + _sector_offset)
	return _image.get_buffer(2048)


func _read_sectors(first: int, offset: int, length: int) -> PackedByteArray:
	if _sector_size == 2048:
		_image.seek(first * 2048 + offset)
		return _image.get_buffer(length)
	var out := PackedByteArray()
	var s := first + offset / 2048
	var skip := offset % 2048
	while out.size() < length:
		var chunk := _sector(s).slice(skip)
		skip = 0
		s += 1
		if chunk.is_empty():
			break
		out.append_array(chunk.slice(0, length - out.size()))
	return out


func _walk(extent: int, size: int, path: String, depth: int) -> void:
	if depth > 8:
		return
	var data := PackedByteArray()
	for i in range((size + 2047) / 2048):
		data.append_array(_sector(extent + i))
	data = data.slice(0, size)
	var i := 0
	while i < data.size():
		var ln := data[i]
		if ln == 0:
			i = (i / 2048 + 1) * 2048
			continue
		var rec := data.slice(i, i + ln)
		i += ln
		if rec.size() < 34:
			continue
		var name_len := rec[32]
		var raw := rec.slice(33, 33 + name_len)
		if name_len == 1 and raw[0] <= 1:
			continue  # "." and ".."
		var name := raw.get_string_from_ascii().split(";")[0].trim_suffix(".").to_upper()
		if rec[25] & 2:
			_walk(rec.decode_u32(2), rec.decode_u32(10), path + name + "/", depth + 1)
		else:
			_entries[path + name] = [rec.decode_u32(2), rec.decode_u32(10)]


# ── zip archives ──────────────────────────────────────────────────────────────


func _open_zip(path: String) -> bool:
	_kind = "zip"
	_zip = ZIPReader.new()
	if _zip.open(path) != OK:
		last_error = "%s isn't a zip this can read (7z and rar: unpack them first)." % path.get_file()
		return false
	for f in _zip.get_files():
		if f.ends_with("/"):
			continue
		_entries[f.to_upper()] = [f, -1]
	if _has_disc_root():
		return true  # sizes come with the first read (ZIPReader only hands out whole files)
	# A disc image inside the zip: unpack it next to the user files and read that.
	for k: String in _entries.keys():
		if k.get_extension().to_lower() in ["iso", "bin", "img"]:
			var dest := OS.get_user_data_dir().path_join("disc-from-zip." + k.get_extension().to_lower())
			var f := FileAccess.open(dest, FileAccess.WRITE)
			if f == null:
				continue
			f.store_buffer(_zip.read_file(_entries[k][0]))
			f.close()
			_zip.close()
			_zip = null
			_entries.clear()
			var ok := _open_image(dest)
			_temp_image = dest
			label = path.get_file()
			return ok
	return true


# ── the disc root ─────────────────────────────────────────────────────────────


func _has_disc_root() -> bool:
	for k: String in _entries:
		if k.contains("WORLDS/") or k.contains("SOUND/"):
			return true
	return false


## Re-key every entry relative to the folder that holds WORLDS (or SOUND), however deep the copy sits.
func _find_root() -> bool:
	var prefix := ""
	var found := false
	for marker in ["WORLDS/", "SOUND/"]:
		for k: String in _entries:
			var at := k.find(marker)
			if at >= 0 and (at == 0 or k[at - 1] == "/"):
				prefix = k.substr(0, at)
				found = true
				break
		if found:
			break
	if not found:
		return false
	if prefix == "":
		return true
	var keyed := {}
	for k: String in _entries:
		if k.begins_with(prefix):
			keyed[k.substr(prefix.length())] = _entries[k]
	_entries = keyed
	return true
