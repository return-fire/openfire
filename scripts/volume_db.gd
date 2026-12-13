## The original's collision volumes per shape and per vehicle (data/volumes.json, from RFire.bin's shape +8 lists and
## vehicle definitions). Outlines come back in world units around the cell centre (x east, z north: the data's px
## y runs south), heights stay in px, as the original tests them.
class_name VolumeDb
extends RefCounted

const PATH := "res://data/volumes.json"

static var _shapes := {}
static var _vehicles := {}
static var _objects := {}
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:
		push_error("Missing or unreadable %s." % PATH)
		return
	for name in data["shapes"]:
		var list: Array = []
		for v in data["shapes"][name]:
			list.append(_volume(v))
		_shapes[name] = list
	for kind in data["vehicles"]:
		_vehicles[kind] = _volume(data["vehicles"][kind][0])
	for name in data.get("objects", {}):
		_objects[name] = _volume(data["objects"][name][0])


## One volume: {poly (wu, x east / z north, around the centre), zlo, zhi (px), cls, mask, role}.
static func _volume(v: Dictionary) -> Dictionary:
	var off := Vector2(float(v["offset"][0]), float(v["offset"][1]))
	var pts: Array = []
	if v.has("box"):
		var b: Array = v["box"]
		pts = [[b[0], b[1]], [b[2], b[1]], [b[2], b[3]], [b[0], b[3]]]
	else:
		pts = v["poly"]
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(Vector2(off.x + float(p[0]), -(off.y + float(p[1]))) / MapWorld.PX_PER_WORLD)
	return {"poly": poly, "zlo": float(v["z"][0]), "zhi": float(v["z"][1]), "cls": int(v.get("class", 1)),
		"mask": int(v.get("mask", 255)), "role": str(v.get("role", "solid"))}


## The volumes of a map shape (`BNO_…`), or [] when it has none.
static func shape(name: String) -> Array:
	_load()
	return _shapes.get(name, [])


## A vehicle kind's collision volume: its outline (wu, forward along +z at heading 0) and its height slab (px).
static func vehicle(kind: String) -> Dictionary:
	_load()
	return _vehicles.get(kind, {})


## A map object's volume, like a vehicle's: "man" (a foot soldier) or "flag" (the flag object lying free).
static func object(name: String) -> Dictionary:
	_load()
	return _objects.get(name, {})
