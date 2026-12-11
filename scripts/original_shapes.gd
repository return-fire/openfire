## The original's low-poly 3D shapes, read from the player's own RFIRE.BIN (never shipped with Open Fire), for the
## old-graphics view. The layout is the one the original draws from (`sub_410AB0` / `sub_410D50` / `sub_410DB0`):
##   building table at 0x44F850: 91 rows of 56 bytes, +4 the name, +8 the first part of the shape;
##   part (72 bytes): +0 draw fn, +4 next part, +20/+24/+28 x/y/z offset, +32 depth bias, +40 position hook,
##     +44 vertex count, +48 vertex list, +52 face count, +56 face list (+60: 8 face orders for turning parts);
##   vertex (12 bytes): x, y, z in 16.16 fixed-point px (32 px a tile, x east, y south, z up);
##   face (32 bytes): cel (an ART.CAR index), flags, cull pair, then the 4 vertex indices.
## Returns shapes as {name: [part, …]}, each part {offset, depth_bias, verts, faces, jitter, draw_fn}, the same layout
## as the web remake's catalog (`original-shapes.json`).
class_name OriginalShapes
extends RefCounted

const BUILDING_TABLE := 0x44F850
const BUILDING_ROWS := 91
const ROW_SIZE := 56
## `sub_4029E0` (bush wrecks) draws 2 faces where the part stores 1.
const TWO_FACE_DRAW := 0x4029E0
## The vegetation position hook (`sub_402840`, `MapWorld.veg_offset`).
const JITTER_HOOK := 0x402840
## Vehicle definitions (tank, jeep, ASV, helicopter): def words 82 (body chain), 83 (skimming copy), 85 (sinking),
## 88 / 89 (wrecks).
const VEHICLE_DEFS := 0x44DD28
const VEHICLE_KINDS := ["tank", "jeep", "asv", "helicopter"]
## The tower guns' head parts (drawn turned by the gun's yaw and pitch before the tower body).
const TURRET_HEADS := {"tower": 0x453E80, "largeTower": 0x453EE0}

var _bin := PackedByteArray()
var _sections: Array[Dictionary] = []


## Reads the PE section table of `bin` (the bytes of RFIRE.BIN). False when it isn't a PE image.
func open(bin: PackedByteArray) -> bool:
	_bin = bin
	_sections.clear()
	if _bin.size() < 0x40 or _bin[0] != 0x4D or _bin[1] != 0x5A:
		return false
	var pe := _bin.decode_u32(0x3C)
	if pe + 0x18 > _bin.size():
		return false
	var image_base := _bin.decode_u32(pe + 0x34)
	var count := _bin.decode_u16(pe + 6)
	var table := pe + 0x18 + _bin.decode_u16(pe + 0x14)
	for i in count:
		var s := table + i * 40
		_sections.append({"va": image_base + _bin.decode_u32(s + 12), "vsize": _bin.decode_u32(s + 8),
			"raw": _bin.decode_u32(s + 20), "raw_size": _bin.decode_u32(s + 16)})
	return not _sections.is_empty()


## File offset of a virtual address, or -1 (outside the image, or in memory the file doesn't hold).
func _offset(va: int) -> int:
	for s in _sections:
		if va >= s["va"] and va < s["va"] + s["vsize"]:
			var d: int = va - s["va"]
			return s["raw"] + d if d < s["raw_size"] else -1
	return -1


func _u32(va: int) -> int:
	var o := _offset(va)
	return _bin.decode_u32(o) if o >= 0 and o + 4 <= _bin.size() else -1


func _i32(va: int) -> Variant:
	var o := _offset(va)
	return _bin.decode_s32(o) if o >= 0 and o + 4 <= _bin.size() else null


func _cstr(va: int) -> String:
	var o := _offset(va)
	if o < 0:
		return ""
	var e := o
	while e < _bin.size() and _bin[e] != 0:
		e += 1
	return _bin.slice(o, e).get_string_from_ascii()


static func _fx(v: int) -> float:
	return v / 65536.0


## Every named building shape, as {name: [part, …]}.
func buildings() -> Dictionary:
	var named := {}
	for t in BUILDING_ROWS:
		var row := BUILDING_TABLE + ROW_SIZE * t
		var name := _cstr(_u32(row + 4))
		var first := _u32(row + 8)
		if name == "" or first <= 0:
			continue
		var parts := shape(first)
		if not parts.is_empty() or not named.has(name):  # a second BNO_BRIGE_V row is an empty stub
			named[name] = parts
	return named


## The parts chained from `va` (at most 32).
func shape(va: int) -> Array:
	var parts := []
	var p := va
	for n in 32:
		if p <= 0:
			break
		var part := part_at(p)
		if not part.is_empty():
			parts.append(part)
		p = _u32(p + 4)
	return parts


## One part, or {} when the address doesn't hold a sane one.
func part_at(va: int) -> Dictionary:
	var v_count = _i32(va + 44)
	var f_count = _i32(va + 52)
	if v_count == null or f_count == null or v_count <= 0 or v_count > 256 or f_count < 0 or f_count > 256:
		return {}
	var v_ptr := _u32(va + 48)
	var f_ptr := _u32(va + 56)
	if _u32(va) == TWO_FACE_DRAW:
		f_count = 2
	if f_count == 0:
		# Turning parts (vehicles) carry 8 face orders instead, one per 45° of heading; the faces are all those named.
		var highest := -1
		for k in 8:
			var o := _offset(_u32(va + 60 + 4 * k))
			if o < 0:
				return {}
			var b := o
			while b < _bin.size() and _bin.decode_s8(b) >= 0 and b - o < 64:
				highest = maxi(highest, _bin.decode_s8(b))
				b += 1
		f_count = highest + 1
	var verts := PackedVector3Array()
	for i in v_count:
		var x = _i32(v_ptr + 12 * i)
		if x == null:
			return {}
		verts.append(Vector3(_fx(x), _fx(_i32(v_ptr + 12 * i + 4)), _fx(_i32(v_ptr + 12 * i + 8))))
	var faces := []
	for i in f_count:
		var f := []
		for k in 8:
			var v = _i32(f_ptr + 32 * i + 4 * k)
			if v == null:
				return {}
			f.append(v)
		var quad: Array = f.slice(4)
		for q in quad:
			if q < 0 or q >= v_count:
				return {}
		faces.append({"cel": f[0], "flags": f[1], "cull": [f[2], f[3]], "quad": quad})
	return {"offset": Vector3(_fx(_i32(va + 20)), _fx(_i32(va + 24)), _fx(_i32(va + 28))), "depth_bias": _fx(_i32(va + 32)),
		"draw_fn": _u32(va), "verts": verts, "faces": faces, "jitter": _u32(va + 40) == JITTER_HOOK}


## The vehicles' shapes, as {kind: {"def82": [part, …], …}}.
func vehicles() -> Dictionary:
	var out := {}
	for k in VEHICLE_KINDS.size():
		var def := _u32(VEHICLE_DEFS + 4 * k)
		var shapes := {}
		for i in [82, 83, 85, 88, 89]:
			var parts := shape(_u32(def + 4 * i))
			if not parts.is_empty():
				shapes["def%d" % i] = parts
		out[VEHICLE_KINDS[k]] = shapes
	return out


## The two tower guns' head parts.
func turret_heads() -> Dictionary:
	var out := {}
	for key in TURRET_HEADS:
		out[key] = part_at(TURRET_HEADS[key])
	return out


## `parts` in the web catalog's plain layout (arrays for vectors), for code written against `original-shapes.json`.
static func to_catalog(parts: Variant) -> Variant:
	if parts is Dictionary:
		if parts.is_empty():
			return {}
		var verts := []
		for v in (parts["verts"] as PackedVector3Array):
			verts.append([v.x, v.y, v.z])
		var off: Vector3 = parts["offset"]
		return {"offset": [off.x, off.y, off.z], "depthBias": parts["depth_bias"], "verts": verts, "faces": parts["faces"],
			"jitter": parts["jitter"]}
	var out := []
	for part in parts:
		out.append(to_catalog(part))
	return out
