## The scenery: the colours of the land, the sea and the light, as one set that can be swapped for another. Tropical is
## the game as it was made (sand, palms, a high warm sun); the other sets are the same islands somewhere else.
##
## A scenery only changes how things look. The map, what blocks a vehicle and what a round hits are the same in all
## of them, so each player can have their own, online too.
##
## Everything that draws the land asks here for its colours: `TerrainView` (the ground, the tufts and pebbles on it,
## the kerbs, the sea), `Game` and the title backdrop (the sky and the light). The ground's own colours stay the
## original's tile colours in `TileDb` and `TerrainView._colors`, which the code also reads as facts (a grey sub-cell
## is road, a green one grows tufts): a scenery repaints them only on their way into a mesh (`ground`).
class_name Scenery
extends RefCounted

## What a sub-cell of ground is, for `ground`: it is repainted from that kind's own colour to the scenery's.
enum Ground { SAND, GRASS, ROAD, SEABED }

const TROPICAL := "tropical"
## The colours the original's tiles give each kind of ground, on average: what a scenery's own are measured against,
## so a tile lighter or darker than these stays that much lighter or darker.
const TILE_COLORS := {
	Ground.SAND: Color8(183, 137, 92), Ground.GRASS: Color8(118, 124, 51), Ground.ROAD: Color8(144, 134, 122),
	Ground.SEABED: Color8(60, 130, 150),
}

## The sceneries by key. Each has every entry of Tropical (`scenery_test` checks):
## - name: as the menus show it.
## - ground: its colour for each Ground kind, or null to leave the tiles as the original painted them.
## - kerb: the raised edge of a road. tuft_green, tuft_dry, pebble: what the tufts and pebbles lean towards.
## - gain, speckle: the ground shader's tone and grain (`terrain.gdshader`).
## - shallow, deep, foam: the sea (`water.gdshader`; alpha is how much of the bottom they hide). sea_floor: under it.
## - sky: the colour past the edge of the world. ambient, ambient_energy: the light in the shade.
## - sun, sun_energy: the match's sun. title_sun: the title backdrop's (its own, higher in the sky). haze: its fog.
const PRESETS := {
	TROPICAL: {
		"name": "Tropical",
		"ground": null,
		"kerb": Color(0.4, 0.39, 0.37), "tuft_green": Color(0.3, 0.5, 0.2), "tuft_dry": Color(0.55, 0.5, 0.3),
		"pebble": Color(0.5, 0.48, 0.45),
		"gain": 0.8, "speckle": 0.22,
		"shallow": Color(0.24, 0.56, 0.63, 0.6), "deep": Color(0.13, 0.4, 0.46, 0.9), "foam": Color(0.58, 0.8, 0.78, 0.7),
		"sea_floor": Color(0.2101, 0.4176, 0.4624, 1.0),
		"sky": Color(0.2, 0.48, 0.6), "ambient": Color(0.75, 0.78, 0.85), "ambient_energy": 0.55,
		"sun": Color(1.0, 0.96, 0.88), "sun_energy": 1.25, "title_sun": Color(1.0, 1.0, 1.0), "haze": Color(0.55, 0.7, 0.8),
	},
}

static var _key := TROPICAL
static var _set: Dictionary = PRESETS[TROPICAL]


## Switches to the scenery `key` (an unknown one: Tropical). What is built after this is built in it; meshes cached
## from the one before are dropped. Returns whether it changed.
static func use(key: String) -> bool:
	if not PRESETS.has(key):
		key = TROPICAL
	if key == _key:
		return false
	_key = key
	_set = PRESETS[key]
	Models.forget_meshes()
	return true


static func in_use() -> String:
	return _key


## Whether this scenery repaints the ground at all (Tropical doesn't: the tiles' own colours are its own).
static func repaints_ground() -> bool:
	return _set["ground"] != null


static func keys() -> Array:
	return PRESETS.keys()


static func title(key: String) -> String:
	return str(PRESETS.get(key, PRESETS[TROPICAL])["name"])


## An entry of the scenery in use.
static func color(entry: String) -> Color:
	return _set[entry]


static func number(entry: String) -> float:
	return _set[entry]


## A sub-cell's colour as this scenery paints it: `tile_color` is the original's for that sub-cell, `kind` what it is.
## The scenery's colour for that kind, as much lighter or darker as the tile's is against the original's usual one,
## so the ground keeps its patches and isn't one flat sheet.
static func ground(tile_color: Color, kind: Ground) -> Color:
	if _set["ground"] == null:
		return tile_color
	var to: Color = _set["ground"][kind]
	var usual: Color = TILE_COLORS[kind]
	var shade := clampf(tile_color.get_luminance() / maxf(usual.get_luminance(), 0.01), 0.6, 1.4)
	return Color(clampf(to.r * shade, 0.0, 1.0), clampf(to.g * shade, 0.0, 1.0), clampf(to.b * shade, 0.0, 1.0), tile_color.a)
