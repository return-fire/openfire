## The original's films (TITLE/*.STM): serialized AVIFile streams holding Cinepak video and PCM sound
## (`tools/rf-probe/stm2mp4.mjs` documents the layout). `convert` writes the frames as numbered JPEGs and the sound as
## audio.wav, the layout `VictoryClip` plays. Cinepak is decoded here, once, at import: each strip keeps a V1 and a V4
## codebook as small images (one 4×4 or 2×2 tile per entry) and blocks are blitted from them, so the per-pixel work
## stays in the engine.
class_name StmFilm
extends RefCounted

## A grey film (the title's flames) is coloured by the palette for 256-colour screens in the file's header: 256 entries
## of blue, green, red and a spare byte. The first and last ten are Windows' own colours, not part of the ramp.
const PALETTE_AT := 0x594
const SYSTEM_COLOURS := 10

## Header facts of an .STM file: {width, height, fps, frames, rate, channels, bits, align}; empty when it isn't one.
static func info(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 0x1000:
		return {}
	var head := bytes.slice(0, 0x1000)
	var vids := _find(head, "vids")
	var auds := _find(head, "auds")
	if vids < 0:
		return {}
	var bih := vids + 0x8C
	if bytes.decode_u32(bih + 16) != 0x64697663:  # "cvid"
		return {}
	var out := {
		"width": bytes.decode_s32(bih + 4), "height": bytes.decode_s32(bih + 8),
		"fps": float(bytes.decode_u32(vids + 24)) / maxf(1.0, bytes.decode_u32(vids + 20)),
		"frames": bytes.decode_u32(vids + 32),
		"grey": bytes.decode_u16(bih + 14) == 40,  # 32 + 8 bits, as QuickTime counts greys
	}
	if auds >= 0:
		var wf := auds + 0x8C
		if bytes.decode_u16(wf) == 1:
			out["channels"] = bytes.decode_u16(wf + 2)
			out["rate"] = bytes.decode_u32(wf + 4)
			out["align"] = bytes.decode_u16(wf + 12)
			out["bits"] = bytes.decode_u16(wf + 14)
	return out


static func _find(b: PackedByteArray, tag: String) -> int:
	var t := tag.to_ascii_buffer()
	for i in b.size() - 4:
		if b[i] == t[0] and b[i + 1] == t[1] and b[i + 2] == t[2] and b[i + 3] == t[3]:
			return i
	return -1


## Writes out_dir/0001.jpg … and out_dir/audio.wav. `progress` gets the share done (0–1). Returns the frames written,
## or -1 when the file isn't a film this can read.
static func convert(bytes: PackedByteArray, out_dir: String, progress: Callable = Callable(), quality: float = 0.85) -> int:
	var inf := info(bytes)
	if inf.is_empty():
		return -1
	DirAccess.make_dir_recursive_absolute(out_dir)
	var hdr := bytes.decode_u32(0)
	var block := bytes.decode_u32(4)
	var blocks := bytes.decode_u32(8)
	var align: int = inf.get("align", 4)
	var frames := {}
	var audio := PackedByteArray()
	for k in blocks:
		var o := hdr + k * block
		if o + 20 > bytes.size():
			break
		var audio_at := bytes.decode_u32(o + 8)
		var audio_len := bytes.decode_u32(o + 12) * align
		var video_at := bytes.decode_u32(o + 16)
		var video_end := audio_at if audio_at > video_at else block
		var p := o + video_at
		while video_at and p + 18 <= o + video_end and p + 18 <= bytes.size():
			var length := (bytes[p + 9] << 16) | (bytes[p + 10] << 8) | bytes[p + 11]
			if length == 0:
				break
			frames[bytes.decode_u16(p + 6)] = [p + 8, length]
			p += (8 + length + 3) & ~3
		if audio_at:
			audio.append_array(bytes.slice(o + audio_at, o + audio_at + audio_len))
	var decoder := Cinepak.new(inf["width"], inf["height"], palette(bytes) if inf["grey"] else PackedColorArray())
	var order: Array = frames.keys()
	order.sort()
	var written := 0
	for i in order.size():
		var at: Array = frames[order[i]]
		decoder.decode(bytes, at[0], at[1])
		decoder.frame.save_jpg(out_dir.path_join("%04d.jpg" % (written + 1)), quality)
		written += 1
		if progress.is_valid() and i % 8 == 0:
			progress.call(float(i) / order.size())
	if not audio.is_empty() and inf.has("rate"):
		var f := FileAccess.open(out_dir.path_join("audio.wav"), FileAccess.WRITE)
		if f:
			f.store_buffer(wav_header(audio.size(), inf["rate"], inf["channels"], inf["bits"]))
			f.store_buffer(audio)
			f.close()
	return written


## The colour of each grey level in a grey film: the header's palette, with the ramp's ends in place of the system
## colours. Empty (plain greys) when the header has none.
static func palette(bytes: PackedByteArray) -> PackedColorArray:
	var out := PackedColorArray()
	var entries := bytes.slice(PALETTE_AT, PALETTE_AT + 1024)
	if entries.size() < 1024 or entries.count(0) == entries.size():
		return out
	for i in 256:
		var at := clampi(i, SYSTEM_COLOURS, 255 - SYSTEM_COLOURS) * 4
		out.append(Color8(entries[at + 2], entries[at + 1], entries[at]))
	return out


## A 44-byte PCM WAV header for `data_bytes` of sound.
static func wav_header(data_bytes: int, rate: int, channels: int, bits: int) -> PackedByteArray:
	var h := PackedByteArray()
	h.resize(44)
	h.encode_u32(0, 0x46464952)  # RIFF
	h.encode_u32(4, 36 + data_bytes)
	h.encode_u32(8, 0x45564157)  # WAVE
	h.encode_u32(12, 0x20746D66)  # "fmt "
	h.encode_u32(16, 16)
	h.encode_u16(20, 1)
	h.encode_u16(22, channels)
	h.encode_u32(24, rate)
	h.encode_u32(28, rate * channels * bits / 8)
	h.encode_u16(32, channels * bits / 8)
	h.encode_u16(34, bits)
	h.encode_u32(36, 0x61746164)  # data
	h.encode_u32(40, data_bytes)
	return h


## Cinepak ("cvid") frames into `frame`, an RGB image kept between frames (inter frames only redraw changed blocks).
class Cinepak:
	extends RefCounted

	var frame: Image
	var _w := 0
	var _h := 0
	## Per strip: V1 entries as 4×4 tiles (each source pixel doubled), V4 entries as 2×2 tiles.
	var _v1: Array[Image] = []
	var _v4: Array[Image] = []
	## What grey codebooks' levels are drawn as (256 colours); empty: as greys.
	var _palette: PackedColorArray

	func _init(width: int, height: int, palette := PackedColorArray()) -> void:
		_palette = palette
		_w = width
		_h = height
		frame = Image.create(width, height, false, Image.FORMAT_RGB8)

	func _strip(i: int) -> void:
		while _v1.size() <= i:
			_v1.append(Image.create(256 * 4, 4, false, Image.FORMAT_RGB8))
			_v4.append(Image.create(256 * 2, 2, false, Image.FORMAT_RGB8))

	static func _be16(b: PackedByteArray, at: int) -> int:
		return (b[at] << 8) | b[at + 1]

	static func _be24(b: PackedByteArray, at: int) -> int:
		return (b[at] << 16) | (b[at + 1] << 8) | b[at + 2]

	static func _be32(b: PackedByteArray, at: int) -> int:
		return (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3]

	## Decodes the frame at b[at, at + length). False on damaged data (the picture keeps what it had).
	func decode(b: PackedByteArray, at: int, length: int) -> bool:
		var eod := mini(at + length, b.size())
		if at + 10 > eod:
			return false
		var flags := b[at]
		var strips := _be16(b, at + 8)
		var p := at + 10
		var y0 := 0
		for i in strips:
			if p + 12 > eod:
				return false
			_strip(i)
			var y1 := _be16(b, p + 4)
			var y2: int
			if y1 == 0:
				y1 = y0
				y2 = y1 + _be16(b, p + 8)
			else:
				y2 = _be16(b, p + 8)
			var x1 := _be16(b, p + 6)
			var x2 := _be16(b, p + 10)
			var size := _be24(b, p + 1) - 12
			p += 12
			var end := mini(p + maxi(size, 0), eod)
			if i > 0 and not (flags & 1):
				_v1[i].copy_from(_v1[i - 1])
				_v4[i].copy_from(_v4[i - 1])
			if not _decode_strip(b, p, end, i, x1, y1, mini(x2, _w), mini(y2, _h)):
				return false
			p = end
			y0 = y2
		return true

	func _decode_strip(b: PackedByteArray, p: int, end: int, s: int, x1: int, y1: int, x2: int, y2: int) -> bool:
		if x1 >= x2 or y1 >= y2:
			return false
		while p + 4 <= end:
			var id := b[p]
			var size := _be24(b, p + 1) - 4
			p += 4
			var chunk_end := mini(p + maxi(size, 0), end)
			match id:
				0x20, 0x21, 0x24, 0x25:
					_codebook(b, p, chunk_end, id, _v4[s], false)
				0x22, 0x23, 0x26, 0x27:
					_codebook(b, p, chunk_end, id, _v1[s], true)
				0x30, 0x31, 0x32:
					return _vectors(b, p, chunk_end, id, s, x1, y1, x2, y2)
			p = chunk_end
		return false

	## Codebook update: 0x20/0x22 full colour, +1 selective (a 32-bit mask per 32 entries), +4 grey (no U, V).
	func _codebook(b: PackedByteArray, p: int, end: int, id: int, img: Image, v1: bool) -> void:
		var n := 4 if id & 0x04 else 6
		var flag := 0
		var mask := 0
		for e in 256:
			if id & 0x01:
				mask >>= 1
				if mask == 0:
					if p + 4 > end:
						return
					flag = _be32(b, p)
					p += 4
					mask = 0x80000000
				if not (flag & mask):
					continue
			if p + n > end:
				return
			var u := 0
			var v := 0
			if n == 6:
				u = b[p + 4] - 256 if b[p + 4] > 127 else b[p + 4]
				v = b[p + 5] - 256 if b[p + 5] > 127 else b[p + 5]
			for k in 4:
				var y := b[p + k]
				# Truncating halves, as libavcodec does.
				var c := Color8(clampi(y + v * 2, 0, 255), clampi(y - int(u / 2.0) - v, 0, 255), clampi(y + u * 2, 0, 255))
				if n == 4 and not _palette.is_empty():
					c = _palette[y]
				var cx := k % 2
				var cy := k / 2
				if v1:
					img.fill_rect(Rect2i(e * 4 + cx * 2, cy * 2, 2, 2), c)
				else:
					img.set_pixel(e * 2 + cx, cy, c)
			p += n

	## Blocks of 4×4: 0x30 key (each block V1 or V4), 0x31 inter (a skip bit first), 0x32 V1 only.
	func _vectors(b: PackedByteArray, p: int, end: int, id: int, s: int, x1: int, y1: int, x2: int, y2: int) -> bool:
		var flag := 0
		var mask := 0
		var v1img := _v1[s]
		var v4img := _v4[s]
		var y := y1
		while y < y2:
			var x := x1
			while x < x2:
				var coded := true
				if id & 0x01:
					mask >>= 1
					if mask == 0:
						if p + 4 > end:
							return false
						flag = _be32(b, p)
						p += 4
						mask = 0x80000000
					coded = (flag & mask) != 0
				if coded:
					var one := true
					if not (id & 0x02):
						mask >>= 1
						if mask == 0:
							if p + 4 > end:
								return false
							flag = _be32(b, p)
							p += 4
							mask = 0x80000000
						one = not (flag & mask)
					if one:
						if p >= end:
							return false
						frame.blit_rect(v1img, Rect2i(b[p] * 4, 0, 4, 4), Vector2i(x, y))
						p += 1
					else:
						if p + 4 > end:
							return false
						frame.blit_rect(v4img, Rect2i(b[p] * 2, 0, 2, 2), Vector2i(x, y))
						frame.blit_rect(v4img, Rect2i(b[p + 1] * 2, 0, 2, 2), Vector2i(x + 2, y))
						frame.blit_rect(v4img, Rect2i(b[p + 2] * 2, 0, 2, 2), Vector2i(x, y + 2))
						frame.blit_rect(v4img, Rect2i(b[p + 3] * 2, 0, 2, 2), Vector2i(x + 2, y + 2))
						p += 4
				x += 4
			y += 4
		return true
