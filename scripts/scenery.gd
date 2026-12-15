## The scenery: the colours of the land, the sea and the light, as one set that can be swapped for another. Tropical is
## the game as it was made (sand, palms, a high warm sun); the other sets are the same islands somewhere else.
##
## A scenery only changes how things look. The map, what blocks a vehicle and what a round hits are the same in all
## of them, so each player has their own (Configure → Screen), online too.
##
## Everything that draws the land asks here for its colours: `TerrainView` (the ground, the tufts and pebbles on it,
## the kerbs, the sea), `Models` (the trees, the snow lying on things), `Game` and the title backdrop (the sky, the
## light, the dust, the falling snow), `MotorPool` (the strip of land above the bays). The ground's own colours stay the
## original's tile colours in `TileDb` and `TerrainView._colors`, which the code also reads as facts (a grey sub-cell
## is road, a green one grows tufts): a scenery repaints them only on their way into a mesh (`ground`).
class_name Scenery
extends RefCounted

## What a sub-cell of ground is, for `ground`: it is repainted from that kind's own colour to the scenery's.
enum Ground { SAND, GRASS, ROAD, SEABED }

const TROPICAL := "tropical"
const WINTER := "winter"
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
## - sun, sun_energy, sun_pitch: the match's sun, and how high it stands (degrees below the horizontal; the title
##   backdrop's stands 15° lower in the sky). title_sun: the backdrop's colour. haze: its fog.
## - tree: what stands where the map has a palm ("palm" or "pine"). pine: a pine's green.
## - snow, snow_color: how much of every upward face of what stands on the land is snow (0: none), and its colour.
## - snowfall: whether snow falls (0 or 1).
## - dust: what a vehicle throws up from dry ground, or null for the sand's own tans. track: the marks it leaves.
## - pool_sky: the sky over the motor pool.
## - camouflage: how far a mine is painted towards the ground's colour (0: its own rust and grey), so that it is no
##   easier to spot on snow than it is on sand.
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
		"sun": Color(1.0, 0.96, 0.88), "sun_energy": 1.25, "sun_pitch": -55.0, "title_sun": Color(1.0, 1.0, 1.0),
		"haze": Color(0.55, 0.7, 0.8),
		"tree": "palm", "pine": Color(0.2, 0.4, 0.22),
		"snow": 0.0, "snow_color": Color(0.95, 0.97, 1.0), "snowfall": 0.0,
		"dust": null, "track": Color(0.33, 0.24, 0.15),
		"pool_sky": Color(0.36, 0.67, 0.72), "camouflage": 0.0,
	},
	# Snow on everything, firs for palms, a grey sea under a low pale sun. The roads are swept, so they still show.
	WINTER: {
		"name": "Winter",
		"ground": {Ground.SAND: Color8(236, 240, 247), Ground.GRASS: Color8(206, 218, 214), Ground.ROAD: Color8(112, 118, 128),
			Ground.SEABED: Color8(72, 100, 122)},
		"kerb": Color(0.66, 0.69, 0.74), "tuft_green": Color(0.52, 0.56, 0.42), "tuft_dry": Color(0.66, 0.64, 0.52),
		"pebble": Color(0.5, 0.52, 0.56),
		"gain": 0.86, "speckle": 0.09,
		"shallow": Color(0.4, 0.53, 0.6, 0.62), "deep": Color(0.15, 0.25, 0.34, 0.92), "foam": Color(0.86, 0.92, 0.96, 0.75),
		"sea_floor": Color(0.2, 0.29, 0.37, 1.0),
		"sky": Color(0.3, 0.39, 0.48), "ambient": Color(0.78, 0.84, 0.96), "ambient_energy": 0.68,
		"sun": Color(0.96, 0.96, 1.0), "sun_energy": 1.0, "sun_pitch": -40.0, "title_sun": Color(0.94, 0.96, 1.0),
		"haze": Color(0.76, 0.83, 0.9),
		"tree": "pine", "pine": Color(0.17, 0.36, 0.25),
		"snow": 0.82, "snow_color": Color(0.94, 0.96, 1.0), "snowfall": 1.0,
		"dust": Color(0.93, 0.95, 0.98), "track": Color(0.5, 0.56, 0.66),
		"pool_sky": Color(0.6, 0.69, 0.78), "camouflage": 0.35,
	},
}

## Set for this run from the command line (`--scenery=<key>`): it takes the saved choice's place. "" for none.
static var forced := ""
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


## The scenery the player chose in Configure → Screen (`forced`, if the command line named one). One there isn't
## (a save from another version, a mistyped switch) is Tropical.
static func wanted() -> String:
	var key := forced if forced != "" else str(Progress.setting("scenery", TROPICAL))
	return key if PRESETS.has(key) else TROPICAL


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


static func text(entry: String) -> String:
	return _set[entry]


## A colour of something lying on the ground (a mine) as this scenery camouflages it: painted part of the way to the
## open ground's colour.
static func camouflaged(c: Color) -> Color:
	var share: float = _set["camouflage"]
	if share <= 0.0:
		return c
	return c.lerp(ground(TILE_COLORS[Ground.SAND], Ground.SAND), share)


## Dust thrown up from dry ground: `sand_dust` is the tan it has on sand, whose alpha it keeps.
static func dust(sand_dust: Color) -> Color:
	if _set["dust"] == null:
		return sand_dust
	var to: Color = _set["dust"]
	return Color(to.r, to.g, to.b, sand_dust.a)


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
