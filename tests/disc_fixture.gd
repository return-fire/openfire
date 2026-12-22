## A small made-up Return Fire disc for the launcher and import tests: two maps, two sounds, a SCORE.WAV that isn't the
## real one (so music is skipped), a two-frame film (a victory's, and the intro's last) and one intro still, as a folder, an ISO 9660 image (2048- or raw 2352-byte
## sectors) or a zip. No real game files needed.
extends RefCounted

const MAP_BYTES := 16746


## Disc path → bytes. Names in mixed case, as copies off a CD often are.
static func files() -> Dictionary:
	var map := PackedByteArray()
	map.resize(MAP_BYTES)
	for i in map.size():
		map[i] = i % 251
	return {
		"RFIRE.BIN": "not the real one".to_ascii_buffer(),
		"WORLDS/1PLAYER/LEVEL1/RFMAP001.RFM": map,
		"WORLDS/2PLAYER/LEVEL1/RFMAP101.RFM": map.slice(0),
		"SOUND/BEACON.SDT": wav(11025, 1, 8, 400),
		"SOUND/Ding.sdt": wav(11025, 1, 8, 200),
		"SOUND/SCORE.WAV": wav(44100, 2, 16, 1000),
		"TITLE/WIN1.STM": film(),
		"TITLE/rf.stm": film(),
		"TITLE/SILENT.RFA": still(),
		"ART/Art.car": art_car(),
	}


## A made-up intro still: a 4 × 4 Windows bitmap, 24-bit, all (200, 100, 50).
static func still() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(54 + 4 * 12)
	b.encode_u16(0, 0x4D42)  # "BM"
	b.encode_u32(2, b.size())
	b.encode_u32(10, 54)
	b.encode_u32(14, 40)
	b.encode_s32(18, 4)
	b.encode_s32(22, 4)
	b.encode_u16(26, 1)
	b.encode_u16(28, 24)
	b.encode_u32(34, 48)
	for i in 16:
		b[54 + i * 3] = 50
		b[55 + i * 3] = 100
		b[56 + i * 3] = 200
	return b


## A made-up Art.car (`ArtCar`): only the vehicle icon entries filled, each 16 × 16 of `icon_index` over a palette
## whose colour 0 is clear.
static func art_car() -> PackedByteArray:
	var car := PackedByteArray()
	var pixels_at := ArtCar.PALETTE + 1024
	car.resize(pixels_at + ArtCar.ICONS.size() * 256)
	car.encode_u32(0, 0x41424343)  # "CCBA"
	for i in 256:
		var p := ArtCar.PALETTE + i * 4
		car[p] = i
		car[p + 1] = 255 - i
		car[p + 2] = (i * 7) % 256
		car[p + 3] = 1 if i == 0 else 4
	var n := 0
	for icon: String in ArtCar.ICONS:
		var entry := ArtCar.ENTRY_TABLE + int(ArtCar.ICONS[icon]) * ArtCar.ENTRY_SIZE
		var at := pixels_at + n * 256
		car.encode_s32(entry + 8, at)
		car.encode_s32(entry + 60, 16)
		car.encode_s32(entry + 64, 16)
		for y in 16:
			for x in 16:
				car[at + y * 16 + x] = icon_index(n, x, y)
		n += 1
	return car


## The fixture's palette index at (x, y) of icon `n` (0 = clear).
static func icon_index(n: int, x: int, y: int) -> int:
	return 0 if (x + y + n) % 4 == 0 else 1 + (x * 16 + y + n * 3) % 200


## Writes `files()` under `dir`/`sub` (a nested copy: the reader finds the root itself). Returns `dir`.
static func write_folder(dir: String, sub: String = "Return Fire CD") -> String:
	for path: String in files():
		var p := dir.path_join(sub).path_join(path)
		DirAccess.make_dir_recursive_absolute(p.get_base_dir())
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_buffer(files()[path])
		f.close()
	return dir


static func wav(rate: int, channels: int, bits: int, frames: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(frames * channels * bits / 8)
	for i in data.size():
		data[i] = (i * 7) % 256
	var out := StmFilm.wav_header(data.size(), rate, channels, bits)
	out.append_array(data)
	return out


# ── ISO 9660 ──────────────────────────────────────────────────────────────────


## A disc image of `files()` with volume name RFIRE TEST; `raw` gives 2352-byte mode 1 sectors.
static func iso(raw: bool = false) -> PackedByteArray:
	var all := files()
	var dirs := {"": []}
	for path: String in all:
		var parts := path.to_upper().split("/")
		var at := ""
		for i in parts.size() - 1:
			var child := (at + "/" if at != "" else "") + parts[i]
			if not dirs.has(child):
				dirs[child] = []
				dirs[at].append([parts[i], child, true])
			at = child
		dirs[at].append([parts[-1], path, false])
	# Sectors: 16 PVD, 17 terminator, then one per folder, then the files.
	var next := 18
	var dir_sector := {}
	for d: String in dirs:
		dir_sector[d] = next
		next += 1
	var file_sector := {}
	for path: String in all:
		file_sector[path] = next
		next += maxi(1, (all[path].size() + 2047) / 2048)
	var img := PackedByteArray()
	img.resize(next * 2048)
	var pvd := PackedByteArray()
	pvd.resize(2048)
	pvd[0] = 1
	for i in 5:
		pvd[1 + i] = "CD001".unicode_at(i)
	pvd[6] = 1
	var vol := "RFIRE TEST".rpad(32)
	for i in 32:
		pvd[40 + i] = vol.unicode_at(i)
	var root := _record(PackedByteArray([0]), dir_sector[""], 2048, true)
	for i in root.size():
		pvd[156 + i] = root[i]
	_put(img, 16, pvd)
	var term := PackedByteArray()
	term.resize(2048)
	term[0] = 255
	_put(img, 17, term)
	for d: String in dirs:
		var block := PackedByteArray()
		block.append_array(_record(PackedByteArray([0]), dir_sector[d], 2048, true))  # "."
		block.append_array(_record(PackedByteArray([1]), dir_sector[d], 2048, true))  # ".."
		for e: Array in dirs[d]:
			if e[2]:
				block.append_array(_record(str(e[0]).to_ascii_buffer(), dir_sector[e[1]], 2048, true))
			else:
				block.append_array(_record((str(e[0]) + ";1").to_ascii_buffer(), file_sector[e[1]], all[e[1]].size(), false))
		_put(img, dir_sector[d], block)
	for path: String in all:
		_put(img, file_sector[path], all[path])
	if not raw:
		return img
	var out := PackedByteArray()
	for s in next:
		var sector := PackedByteArray([0, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0, 0, 2, 0, 1])
		sector.append_array(img.slice(s * 2048, s * 2048 + 2048))
		sector.resize(2352)
		out.append_array(sector)
	return out


static func _put(img: PackedByteArray, sector: int, bytes: PackedByteArray) -> void:
	for i in bytes.size():
		img[sector * 2048 + i] = bytes[i]


static func _record(raw: PackedByteArray, extent: int, size: int, dir: bool) -> PackedByteArray:
	var ln := 33 + raw.size() + (1 if raw.size() % 2 == 0 else 0)
	var r := PackedByteArray()
	r.resize(ln)
	r[0] = ln
	r.encode_u32(2, extent)
	r.encode_u32(10, size)
	r[25] = 2 if dir else 0
	r[32] = raw.size()
	for i in raw.size():
		r[33 + i] = raw[i]
	return r


# ── a two-frame Cinepak film in an .STM container ────────────────────────────


## Frame 1 (key): an 8×4 picture, block 0 V1 entry 1, block 1 V4 entries 0, 1, 1, 0. Frame 2 (inter): block 0 kept,
## block 1 becomes V1 entry 0. Codebooks: V1 0 = grey 100, V1 1 = 10/20/30/40; V4 0 = 200/0/0/200, V4 1 = Y 50
## U 20 V −10 (RGB 30, 50, 90).
static func cinepak_frames() -> Array[PackedByteArray]:
	var v1 := _chunk(0x22, PackedByteArray([100, 100, 100, 100, 0, 0, 10, 20, 30, 40, 0, 0]))
	var v4 := _chunk(0x20, PackedByteArray([200, 0, 0, 200, 0, 0, 50, 50, 50, 50, 20, 256 - 10]))
	var key := _chunk(0x30, PackedByteArray([0x40, 0, 0, 0, 1, 0, 1, 1, 0]))
	var inter := _chunk(0x31, PackedByteArray([0x40, 0, 0, 0, 0]))
	var a := PackedByteArray()
	a.append_array(v1)
	a.append_array(v4)
	a.append_array(key)
	return [_frame(_strip(0x10, a)), _frame(_strip(0x11, inter))]


static func _be(n: int, bytes: int) -> PackedByteArray:
	var out := PackedByteArray()
	for i in bytes:
		out.append((n >> (8 * (bytes - 1 - i))) & 255)
	return out


static func _chunk(id: int, body: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray([id])
	out.append_array(_be(body.size() + 4, 3))
	out.append_array(body)
	return out


static func _strip(id: int, chunks: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray([id])
	out.append_array(_be(chunks.size() + 12, 3))
	out.append_array(_be(0, 2))  # y1 0: relative to the strip before
	out.append_array(_be(0, 2))  # x1
	out.append_array(_be(4, 2))  # height
	out.append_array(_be(8, 2))  # x2
	out.append_array(chunks)
	return out


static func _frame(strip: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray([0])
	out.append_array(_be(strip.size() + 10, 3))
	out.append_array(_be(8, 2))
	out.append_array(_be(4, 2))
	out.append_array(_be(1, 2))
	out.append_array(strip)
	return out


## The two frames in an .STM container at 15 fps with a little 22 kHz stereo sound.
static func film() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(0x1000 + 0x1000)
	b.encode_u32(0, 0x1000)
	b.encode_u32(4, 0x1000)
	b.encode_u32(8, 1)
	_ascii(b, 0x0C, "auds")
	var wf := 0x0C + 0x8C
	b.encode_u16(wf, 1)
	b.encode_u16(wf + 2, 2)
	b.encode_u32(wf + 4, 22050)
	b.encode_u32(wf + 8, 22050 * 4)
	b.encode_u16(wf + 12, 4)
	b.encode_u16(wf + 14, 16)
	_ascii(b, 0xB8, "vids")
	b.encode_u32(0xB8 + 20, 1)
	b.encode_u32(0xB8 + 24, 15)
	b.encode_u32(0xB8 + 32, 2)
	var bih := 0xB8 + 0x8C
	b.encode_u32(bih, 40)
	b.encode_s32(bih + 4, 8)
	b.encode_s32(bih + 8, 4)
	_ascii(b, bih + 16, "cvid")
	var block := 0x1000
	var p := block + 0x20
	b.encode_u32(block + 16, 0x20)
	var frames := cinepak_frames()
	for i in frames.size():
		b.encode_u16(p + 6, i)
		for k in frames[i].size():
			b[p + 8 + k] = frames[i][k]
		p += (8 + frames[i].size() + 3) & ~3
	var audio_at := p - block
	b.encode_u32(block + 8, audio_at)
	b.encode_u32(block + 12, 100)  # 100 frames of 4 bytes
	return b


static func _ascii(b: PackedByteArray, at: int, s: String) -> void:
	for i in s.length():
		b[at + i] = s.unicode_at(i)
