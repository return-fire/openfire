## The 16 px vehicle icons of the fleet lists and the lives row: the original's own (`ArtCar.ICONS`), read from the
## player's imported copy (icons/<name>.png, written by `OriginalImport.import_icons`), else our renders in
## res://assets/vehicles (a copy without ART.CAR, or none yet). Drawn 2× with nearest filtering where they are used.
class_name VehicleIcons
extends RefCounted

const FALLBACK := {
	"jeep": preload("res://assets/vehicles/jeep.png"),
	"heli": preload("res://assets/vehicles/heli.png"),
	"tank": preload("res://assets/vehicles/tank.png"),
	"asv": preload("res://assets/vehicles/asv.png"),
}

static var _loaded := {}
static var _from := ""


## The icon for `kind` ("jeep", "heli" or "helicopter", "tank", "asv"); null for anything else.
static func texture(kind: String) -> Texture2D:
	var key := "heli" if kind == "helicopter" else kind
	if not FALLBACK.has(key):
		return null
	var media := GamePaths.media()
	if media != _from:
		_loaded.clear()
		_from = media
	if not _loaded.has(key):
		var tex: Texture2D = FALLBACK[key]
		var path := media.path_join("icons/%s.png" % key) if media != "" else ""
		if path != "" and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
		_loaded[key] = tex
	return _loaded[key]


static func has(kind: String) -> bool:
	return FALLBACK.has("heli" if kind == "helicopter" else kind)
