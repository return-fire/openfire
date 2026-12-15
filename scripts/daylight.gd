## The day-night cycle: the light of a match moving through a day while it is played. Morning, noon, a long
## afternoon, dusk, a moonlit night and dawn, a whole day in ten minutes.
##
## Only the look changes, and the night is moonlit so that nothing in it is hidden: each player has it on or off for
## themselves (Configure → Screen, "Time of day"), online too, and nothing of it goes over the line. A match without
## it has no `Daylight` at all and is lit as `Scenery` says.
##
## The day is laid out in seconds (`KEYS`) as changes to the scenery's own light, so it works in every scenery and at
## noon is exactly that scenery. There is one light in the sky, the match's sun: at sunset it fades out at the horizon,
## turns to where the moon rises while it is dark, and fades in again as the moon (a second light would cost a second
## set of shadows). What is drawn without light (falling snow, track marks) and the sea, whose blue would glow under a
## blue moon, take the hour's `shade`.
class_name Daylight
extends Node

const DAY := "day"
const CYCLE := "cycle"
## A whole day, in seconds of play.
const DAY_SECONDS := 600.0
## Where the scenery's own sun stands (degrees round the sky): the cycle passes through it at noon.
const NOON_YAW := -35.0
## How low a light is when it rises and sets (degrees below the horizontal): lower than this its shadows run to the
## edge of the world.
const HORIZON := -10.0
## The second of the day at which the light is the scenery's own.
const NOON := 120.0

## The day, from the morning a match starts in. Each key is the light at `at` seconds, read between keys in a
## straight line:
## - sun, energy: the light in the sky, as a tint and a share of the scenery's sun. yaw: where it stands, in degrees
##   round the sky. height: 0 at the horizon, 1 as high as the scenery's sun. The moon crosses the same side of the
##   sky as the sun, behind the camera: from the far side it would light only the faces the player cannot see, and
##   glare off the sea.
## - ambient, ambient_energy: the light in the shade, likewise against the scenery's.
## - sky, sky_share: the sky's own colour at that hour and how much of it shows (the rest is the scenery's sky).
## - shade: what the sea and everything drawn without light is tinted with.
## Daylight lasts to 345, dusk to 404, the night to 544, dawn to 600 (`phase`). Between 400 and 404 and between 540
## and 544 the light is out and turns from the sun's place to the moon's and back; the light in the shade is turned
## up for those seconds, so that the land is no darker then than under the moon.
const KEYS := [
	{"at": 0.0, "sun": Color(1.0, 0.95, 0.88), "energy": 1.0, "yaw": 60.0, "height": 0.6,
		"ambient": Color(1, 1, 1), "ambient_energy": 1.0, "sky": Color(1, 1, 1), "sky_share": 0.0, "shade": Color(1, 1, 1)},
	{"at": NOON, "sun": Color(1, 1, 1), "energy": 1.0, "yaw": NOON_YAW, "height": 1.0,
		"ambient": Color(1, 1, 1), "ambient_energy": 1.0, "sky": Color(1, 1, 1), "sky_share": 0.0, "shade": Color(1, 1, 1)},
	{"at": 290.0, "sun": Color(1.0, 0.96, 0.9), "energy": 1.0, "yaw": -75.0, "height": 0.62,
		"ambient": Color(1, 1, 1), "ambient_energy": 1.0, "sky": Color(1, 1, 1), "sky_share": 0.0, "shade": Color(1, 1, 1)},
	{"at": 345.0, "sun": Color(1.0, 0.82, 0.62), "energy": 1.05, "yaw": -95.0, "height": 0.3,
		"ambient": Color(0.92, 0.86, 0.95), "ambient_energy": 1.05, "sky": Color(0.55, 0.42, 0.5), "sky_share": 0.4, "shade": Color(0.92, 0.85, 0.9)},
	{"at": 375.0, "sun": Color(1.0, 0.62, 0.36), "energy": 1.05, "yaw": -108.0, "height": 0.12,
		"ambient": Color(0.75, 0.67, 0.9), "ambient_energy": 1.1, "sky": Color(0.5, 0.3, 0.42), "sky_share": 0.85, "shade": Color(0.82, 0.68, 0.8)},
	{"at": 400.0, "sun": Color(1.0, 0.55, 0.3), "energy": 0.0, "yaw": -115.0, "height": 0.0,
		"ambient": Color(0.64, 0.63, 0.86), "ambient_energy": 1.7, "sky": Color(0.22, 0.16, 0.3), "sky_share": 0.9, "shade": Color(0.58, 0.55, 0.7)},
	{"at": 404.0, "sun": Color(0.72, 0.8, 1.0), "energy": 0.0, "yaw": 75.0, "height": 0.25,
		"ambient": Color(0.63, 0.65, 0.86), "ambient_energy": 1.7, "sky": Color(0.18, 0.15, 0.28), "sky_share": 0.9, "shade": Color(0.55, 0.54, 0.7)},
	{"at": 425.0, "sun": Color(0.72, 0.8, 1.0), "energy": 0.5, "yaw": 60.0, "height": 0.5,
		"ambient": Color(0.62, 0.66, 0.86), "ambient_energy": 1.0, "sky": Color(0.05, 0.07, 0.16), "sky_share": 0.85, "shade": Color(0.42, 0.46, 0.62)},
	{"at": 480.0, "sun": Color(0.72, 0.8, 1.0), "energy": 0.5, "yaw": 10.0, "height": 0.9,
		"ambient": Color(0.62, 0.66, 0.86), "ambient_energy": 1.0, "sky": Color(0.05, 0.07, 0.16), "sky_share": 0.85, "shade": Color(0.42, 0.46, 0.62)},
	{"at": 522.0, "sun": Color(0.72, 0.8, 1.0), "energy": 0.5, "yaw": -35.0, "height": 0.5,
		"ambient": Color(0.62, 0.66, 0.86), "ambient_energy": 1.0, "sky": Color(0.05, 0.07, 0.16), "sky_share": 0.85, "shade": Color(0.42, 0.46, 0.62)},
	{"at": 540.0, "sun": Color(0.72, 0.8, 1.0), "energy": 0.0, "yaw": -50.0, "height": 0.25,
		"ambient": Color(0.63, 0.65, 0.86), "ambient_energy": 1.7, "sky": Color(0.2, 0.18, 0.32), "sky_share": 0.9, "shade": Color(0.55, 0.54, 0.7)},
	{"at": 544.0, "sun": Color(1.0, 0.6, 0.45), "energy": 0.0, "yaw": 120.0, "height": 0.0,
		"ambient": Color(0.66, 0.63, 0.84), "ambient_energy": 1.7, "sky": Color(0.3, 0.24, 0.38), "sky_share": 0.9, "shade": Color(0.6, 0.57, 0.72)},
	{"at": 568.0, "sun": Color(1.0, 0.72, 0.55), "energy": 0.95, "yaw": 108.0, "height": 0.14,
		"ambient": Color(0.8, 0.74, 0.88), "ambient_energy": 1.05, "sky": Color(0.62, 0.52, 0.62), "sky_share": 0.85, "shade": Color(0.8, 0.74, 0.86)},
	{"at": DAY_SECONDS, "sun": Color(1.0, 0.95, 0.88), "energy": 1.0, "yaw": 60.0, "height": 0.6,
		"ambient": Color(1, 1, 1), "ambient_energy": 1.0, "sky": Color(1, 1, 1), "sky_share": 0.0, "shade": Color(1, 1, 1)},
]

## Set for this run from the command line (`--cycle`, `--time=<seconds>`): it takes the saved choice's place. "" for
## none.
static var forced := ""
## The second of the day the cycle is held at for this run (`--time`), or −1 to let it run.
static var held := -1.0
## A whole day in this many seconds for this run (`--day-length`).
static var day_seconds := DAY_SECONDS
## How far the light in the sky turns at a time, in degrees (`apply`): once or twice a second. Measured on a base
## at High and Low shadows, half a degree leaves a fifth of the flicker that turning every frame makes, and one
## step changes no more of the picture than one such frame did.
static var turn_step := 0.5
## What is drawn without light is tinted with this: white in plain daylight and whenever no cycle runs.
static var shade := Color.WHITE

## The second of the day it is, 0 (the morning a match starts in) to `DAY_SECONDS`.
var clock := 0.0
## What it lights: the match's sun and sky, the land's sea, and the motor pools, whose own sky is the same sky.
var sun: DirectionalLight3D
var environment: Environment
var terrain: TerrainView
var pools: Array[MotorPool] = []
var _applied: Array = []


## Whether the player has the cycle on (`forced`, if the command line said). A saved value there isn't is Day.
static func wanted() -> bool:
	var choice := forced if forced != "" else str(Progress.setting("time_of_day", DAY))
	return choice == CYCLE


## The light at `seconds` into the day, in the scenery in use: {sun, sun_energy, sun_rotation, ambient,
## ambient_energy, sky, shade}, and for another sky than the match's (`sky_of`) the hour's own sky colour and how
## much of it shows {sky_own, sky_share}. At `NOON` it is the scenery's own.
static func look(seconds: float) -> Dictionary:
	var at := fposmod(seconds, DAY_SECONDS)
	var a: Dictionary = KEYS[0]
	var b: Dictionary = KEYS[1]
	for i in KEYS.size() - 1:
		if at >= KEYS[i]["at"] and at <= KEYS[i + 1]["at"]:
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var t: float = (at - a["at"]) / (b["at"] - a["at"])
	var pitch := lerpf(HORIZON, Scenery.number("sun_pitch"), lerpf(a["height"], b["height"], t))
	var sky_share := lerpf(a["sky_share"], b["sky_share"], t)
	# A key in plain daylight has no sky of its own: towards one, the other's colour shows in growing share.
	var sky_own: Color = b["sky"] if a["sky_share"] == 0.0 else (a["sky"] if b["sky_share"] == 0.0 else (a["sky"] as Color).lerp(b["sky"], t))
	return {
		"sun": Scenery.color("sun") * (a["sun"] as Color).lerp(b["sun"], t),
		"sun_energy": Scenery.number("sun_energy") * lerpf(a["energy"], b["energy"], t),
		"sun_rotation": Vector3(deg_to_rad(pitch), deg_to_rad(lerpf(a["yaw"], b["yaw"], t)), 0.0),
		"ambient": Scenery.color("ambient") * (a["ambient"] as Color).lerp(b["ambient"], t),
		"ambient_energy": Scenery.number("ambient_energy") * lerpf(a["ambient_energy"], b["ambient_energy"], t),
		"sky": Scenery.color("sky").lerp(sky_own, sky_share),
		"sky_own": sky_own,
		"sky_share": sky_share,
		"shade": (a["shade"] as Color).lerp(b["shade"], t),
	}


## A sky that is `by_day` in plain daylight, at the hour of `now` (a `look`).
static func sky_of(by_day: Color, now: Dictionary) -> Color:
	return by_day.lerp(now["sky_own"], now["sky_share"])


## What part of the day `seconds` is in: "day", "dusk", "night" or "dawn".
static func phase(seconds: float) -> String:
	var at := fposmod(seconds, DAY_SECONDS)
	if at < 345.0:
		return "day"
	if at < 404.0:
		return "dusk"
	return "night" if at < 544.0 else "dawn"


func _ready() -> void:
	if held >= 0.0:
		clock = held
	apply(true)  # at once: turned on from the pause menu, the match behind it is not running


func _process(dt: float) -> void:
	if held < 0.0:
		clock = fposmod(clock + dt * DAY_SECONDS / maxf(day_seconds, 1.0), DAY_SECONDS)
	apply()


func _exit_tree() -> void:
	shade = Color.WHITE


## Ends the cycle in a match that goes on: the scenery's own light again.
func stop() -> void:
	clock = NOON
	apply(true)
	set_process(false)  # it is still here to the end of this frame
	queue_free()


## Lights everything for the second it is. `exact`: the light in the sky right where it belongs, not up to a step
## behind (`turn_step`).
func apply(exact: bool = false) -> void:
	var now := look(clock)
	shade = now["shade"]
	if is_instance_valid(sun):
		sun.light_color = now["sun"]
		sun.light_energy = now["sun_energy"]
		# The light turns a step at a time: turned every frame, its shadows are drawn anew every frame and their
		# edges shimmer. Its colour and strength change smoothly; while it is out, or held, it stands exactly.
		var to: Vector3 = now["sun_rotation"]
		var off := absf(angle_difference(to.x, sun.rotation.x)) + absf(angle_difference(to.y, sun.rotation.y))
		if exact or held >= 0.0 or now["sun_energy"] <= 0.0 or off >= deg_to_rad(turn_step):
			sun.rotation = to
	if environment:
		environment.ambient_light_color = now["ambient"]
		environment.ambient_light_energy = now["ambient_energy"]
		environment.background_color = now["sky"]
	# The sea and the pools change only while the light does: not at all through the long day.
	var stamp := [shade, now["sky_share"]]
	if stamp == _applied:
		return
	_applied = stamp
	if is_instance_valid(terrain):
		terrain.shade_sea(shade)
	for pool in pools:
		if is_instance_valid(pool):
			pool.daylight(sky_of(Scenery.color("pool_sky"), now), shade)
