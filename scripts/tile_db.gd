## Per-RFM-byte facts exported from the web remake (`pnpm godot:data` → data/tiles.json).
class_name TileDb
extends RefCounted

const PATH := "res://data/tiles.json"

static var tiles: Array = []
static var sub: int = 4


static func ensure_loaded() -> void:
	if not tiles.is_empty():
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_error("Missing %s — run `pnpm godot:data` in the web project." % PATH)
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	sub = int(data.get("sub", 4))
	tiles = data["tiles"]


static func get_tile(id: int) -> Dictionary:
	ensure_loaded()
	if id < 0 or id >= tiles.size():
		return {}
	return tiles[id]


## Average colour of one SUB×SUB block (row-major from north-west); null colours fall back to sand.
static func block_color(id: int, bx: int, by: int) -> Color:
	var t := get_tile(id)
	var cols = t.get("colors")
	if cols == null:
		return Color8(183, 137, 92)
	var c: Array = cols[by * sub + bx]
	return Color8(int(c[0]), int(c[1]), int(c[2]))


static func block_wet(id: int, bx: int, by: int) -> float:
	var t := get_tile(id)
	var w = t.get("wet")
	if w == null:
		return 1.0 if t.get("terrain", "sand") == "water" else 0.0
	return float(w[by * sub + bx])


static func average_color(id: int) -> Color:
	var t := get_tile(id)
	var cols = t.get("colors")
	if cols == null:
		return Color8(150, 150, 150)
	var acc := Vector3.ZERO
	for c in cols:
		acc += Vector3(c[0], c[1], c[2])
	acc /= float(cols.size()) * 255.0
	return Color(acc.x, acc.y, acc.z)
