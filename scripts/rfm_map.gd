## RFM parser: variable header ending in 27 03 27 03, then a 128×128 grid of tile bytes.
## Mirrors `src/game/maps/parseRfm.ts` / `rfmHeader.ts`.
class_name RfmMap
extends RefCounted

const COLS := 128
const ROWS := 128
const MAP_BYTES := COLS * ROWS
static var END_MARKER := PackedByteArray([0x27, 0x03, 0x27, 0x03])
static var TAG_NAME := PackedByteArray([0x4e, 0x41, 0x4d, 0x45])
static var TAG_VHCL := PackedByteArray([0x56, 0x48, 0x43, 0x4c])
static var TAG_LEVL := PackedByteArray([0x4c, 0x45, 0x56, 0x4c])
static var BYTE_ZERO := PackedByteArray([0x00])
## Longest map name the blank header has room for: the name starts at 0x58 and its 4-byte "\0rfm" tail must end
## before the bytes in front of the VHCL tag (0x13E). A longer name would overwrite the tag and lose the counts.
const MAX_NAME := 226

var multiplayer: bool = false
var author: String = ""
var map_name: String = ""
var difficulty: int = 5
var jeep_lives: int = 8
var helicopter_lives: int = 3
var tank_lives: int = 3
var asv_lives: int = 3
var drones: int = 0
var mines: int = 255
## Row-major tile ids: tiles[row * COLS + col].
var tiles := PackedByteArray()


static func find_csa(data: PackedByteArray, needle: PackedByteArray, from_index: int = 0) -> int:
	var n := needle.size()
	var limit := data.size() - n + 1
	var i := from_index
	while i < limit:
		var ok := true
		for j in n:
			if data[i + j] != needle[j]:
				ok = false
				break
		if ok:
			return i
		i += 1
	return -1


static func load_path(path: String) -> RfmMap:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cannot open RFM: %s" % path)
		return null
	return parse(f.get_buffer(f.get_length()))


static func parse(data: PackedByteArray) -> RfmMap:
	var marker := find_csa(data, END_MARKER, 0)
	if marker < 0:
		push_error("Invalid RFM: end-of-header marker not found.")
		return null
	var start := marker + END_MARKER.size()
	if data.size() < start + MAP_BYTES:
		push_error("Invalid RFM: short tile grid.")
		return null
	var m := RfmMap.new()
	m._parse_header(data.slice(0, start))
	m.tiles = data.slice(start, start + MAP_BYTES)
	return m


func tile(col: int, row: int) -> int:
	return tiles[row * COLS + col]


func _parse_header(header: PackedByteArray) -> void:
	multiplayer = header.size() > 0x16 and header[0x16] == 2
	author = _cstring_at(header, 0x17)
	var name_tag := find_csa(header, TAG_NAME, 0)
	if name_tag >= 0:
		map_name = _cstring_at(header, name_tag + 8)
	var levl := find_csa(header, TAG_LEVL, 0)
	if levl >= 0 and levl + 12 <= header.size():
		difficulty = clampi(header.decode_u32(levl + 8), 1, 9)
	drones = [0, 0, 0, 1, 1, 2, 2, 3, 3][difficulty - 1]
	var vhcl := find_csa(header, TAG_VHCL, 0)
	if vhcl >= 0 and vhcl + 14 <= header.size():
		asv_lives = _u8_or(header[vhcl + 8], asv_lives)
		helicopter_lives = _u8_or(header[vhcl + 9], helicopter_lives)
		jeep_lives = _u8_or(header[vhcl + 10], jeep_lives)
		tank_lives = _u8_or(header[vhcl + 11], tank_lives)
		drones = _u8_or(header[vhcl + 12], drones)
		mines = header[vhcl + 13]


static func _u8_or(v: int, fallback: int) -> int:
	return fallback if v == 0xff else v


func _cstring_at(data: PackedByteArray, start: int) -> String:
	if start < 0 or start >= data.size():
		return ""
	var end := find_csa(data, BYTE_ZERO, start)
	if end < 0:
		end = data.size()
	return data.slice(start, end).get_string_from_ascii()


# ── writing ───────────────────────────────────────────────────────────────────

## RFMedit `newmap` header, as written by the web editor (`createMapHeaderBytes` in `src/game/maps/rfmHeader.ts`).
## 362 bytes ending in the 27 03 27 03 marker; with the tile grid a saved map is 16746 bytes.
const BLANK_HEADER_HEX := (
	"57524c00544d00058000800001012e1f8f885320a2740100000000000000000000000000000000000000000000000000" +
	"00000000000000000000000000000000010101000040000084010000000000004e414d450c0100000000000000000000" +
	"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" +
	"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" +
	"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" +
	"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" +
	"000000000000000000000000000000000000000000000000000000000000c61d40005648434c10000000000000000000" +
	"55814c45564c0c000000030000004544544e0c00000027032703"
)


## A blank map: all ground (tile 0), default header values.
static func blank() -> RfmMap:
	var m := RfmMap.new()
	m.tiles.resize(MAP_BYTES)
	m.tiles.fill(0)
	return m


func set_tile(col: int, row: int, id: int) -> void:
	tiles[row * COLS + col] = id


## Printable ASCII only, cut to `limit` characters (what the header has room for).
static func _ascii(s: String, limit: int) -> PackedByteArray:
	var out := PackedByteArray()
	for ch in s:
		var c := ch.unicode_at(0)
		if c >= 0x20 and c <= 0x7e and out.size() < limit:
			out.append(c)
	return out


func header_bytes() -> PackedByteArray:
	var h := BLANK_HEADER_HEX.hex_decode()
	h[0x16] = 2 if multiplayer else 1
	var a := _ascii(author, 40)
	for i in a.size():
		h[0x17 + i] = a[i]
	var n := _ascii(map_name, MAX_NAME)
	for i in n.size():
		h[0x58 + i] = n[i]
	var tail := PackedByteArray([0x00, 0x72, 0x66, 0x6d])  # "\0rfm" after the name, as RFMedit writes it
	for i in 4:
		h[0x58 + n.size() + i] = tail[i]
	var vhcl := find_csa(h, TAG_VHCL, 0)
	var levl := find_csa(h, TAG_LEVL, 0)
	if vhcl < 0 or levl < 0 or vhcl + 13 >= h.size() or levl + 12 > h.size():
		push_error("RfmMap: header tags missing, not writing the map")
		return PackedByteArray()
	h[vhcl + 8] = clampi(asv_lives, 0, 199)
	h[vhcl + 9] = clampi(helicopter_lives, 0, 199)
	h[vhcl + 10] = clampi(jeep_lives, 0, 199)
	h[vhcl + 11] = clampi(tank_lives, 0, 199)
	h[vhcl + 12] = clampi(drones, 0, 5)
	h[vhcl + 13] = clampi(mines, 0, 255)
	h.encode_u32(levl + 8, clampi(difficulty, 1, 9))
	return h


func to_bytes() -> PackedByteArray:
	var out := header_bytes()
	if out.is_empty():
		return out
	out.append_array(tiles)
	return out


func save_path(path: String) -> Error:
	var bytes := to_bytes()
	if bytes.is_empty():
		return ERR_INVALID_DATA
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	f.close()
	return OK
