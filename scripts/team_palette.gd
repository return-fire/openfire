## Team colour sets players pick from in match setup. Team 0 defaults to brown and team 1 to olive green, as in the
## original. Each set carries every shade a team shows: the matte model paint, the brighter UI tint, the radar's
## walls, turrets and vehicles (all readable on the radar's blue), the radar's exposed-flag icon, the flag cloth and,
## for brown and green, the original's colour on buildings and vehicles (`body`).
## The game reads the sets of the current match through the static functions below; `use()` switches them.
class_name TeamPalette
extends RefCounted

const PRESETS := [
	{"name": "Brown", "paint": Color(0.42, 0.29, 0.17), "ui": Color(0.86, 0.6, 0.32), "wall": Color("be8a5d"),
		"turret": Color("e1ae8c"), "vehicle": Color("f0d1c3"), "flag": Color8(252, 106, 0), "cloth": Color(0.52, 0.28, 0.1),
		"body": Color("874d30")},
	{"name": "Green", "paint": Color(0.4, 0.46, 0.24), "ui": Color(0.52, 0.72, 0.36), "wall": Color("3c9a0b"),
		"turret": Color("77dc30"), "vehicle": Color("7eff5e"), "flag": Color.WHITE, "cloth": Color(0.2, 0.55, 0.15),
		"body": Color("446b11")},
	{"name": "Gold", "paint": Color("a07a24"), "ui": Color(1.0, 0.82, 0.3), "wall": Color("d9a91c"),
		"turret": Color("f2cc55"), "vehicle": Color("fff1b0"), "flag": Color("ffe14d"), "cloth": Color(0.85, 0.64, 0.12)},
	{"name": "Blue", "paint": Color(0.2, 0.28, 0.46), "ui": Color(0.48, 0.64, 0.96), "wall": Color("6ec8ff"),
		"turret": Color("a8e0ff"), "vehicle": Color("e0f6ff"), "flag": Color("00f0ff"), "cloth": Color(0.15, 0.3, 0.72)},
	{"name": "Red", "paint": Color("a2362f"), "ui": Color(0.93, 0.42, 0.37), "wall": Color("d0463c"),
		"turret": Color("f07a6e"), "vehicle": Color("ffb8ad"), "flag": Color("ff2a2a"), "cloth": Color(0.72, 0.12, 0.1)},
	{"name": "Pink", "paint": Color("b0507e"), "ui": Color(0.96, 0.56, 0.76), "wall": Color("e0609e"),
		"turret": Color("f09ac4"), "vehicle": Color("ffd6ea"), "flag": Color("ffd23f"), "cloth": Color(0.85, 0.3, 0.55)},
	{"name": "Black", "paint": Color(0.16, 0.17, 0.18), "ui": Color(0.66, 0.67, 0.7), "wall": Color("2a2c30"),
		"turret": Color("5c6068"), "vehicle": Color("b4bac4"), "flag": Color("c84dff"), "cloth": Color(0.11, 0.11, 0.12)},
	{"name": "Purple", "paint": Color(0.36, 0.22, 0.46), "ui": Color(0.76, 0.56, 0.96), "wall": Color("a463e0"),
		"turret": Color("c99af0"), "vehicle": Color("f0dcff"), "flag": Color("ff4dff"), "cloth": Color(0.46, 0.18, 0.64)},
]
## Preset index per team when nobody has picked: brown, green.
const DEFAULT := [0, 1]

static var _chosen: Array = DEFAULT.duplicate()


static func preset(team: int) -> Dictionary:
	return PRESETS[_chosen[clampi(team, 0, 1)]]


static func paint(team: int) -> Color:
	return preset(team)["paint"]


static func ui(team: int) -> Color:
	return preset(team)["ui"]


## The team colour on buildings and vehicles: the original's own ramps for brown and green (their mid shades), the
## model paint for the other sets.
static func body(team: int) -> Color:
	return preset(team).get("body", paint(team))


static func wall(team: int) -> Color:
	return preset(team)["wall"]


static func turret(team: int) -> Color:
	return preset(team)["turret"]


static func vehicle(team: int) -> Color:
	return preset(team)["vehicle"]


static func flag(team: int) -> Color:
	return preset(team)["flag"]


static func cloth(team: int) -> Color:
	return preset(team)["cloth"]


static func team_name(team: int) -> String:
	return preset(team)["name"]


## The preset indices in play, [team 0, team 1].
static func chosen() -> Array:
	return _chosen.duplicate()


## `choice`: preset indices [team 0, team 1]. Anything invalid or a clash falls back to the defaults. Team meshes are
## cached by team number, so they are dropped when the colours change.
static func use(choice: Array) -> void:
	var next := sanitize(choice)
	if next == _chosen:
		return
	_chosen = next
	Models.forget_meshes()
	Troops.forget_meshes()
	Projectiles.forget_meshes()


static func sanitize(choice: Array) -> Array:
	if choice.size() != 2:
		return DEFAULT.duplicate()
	var out := []
	for i in 2:
		var v = choice[i]
		if not (v is int or v is float) or int(v) < 0 or int(v) >= PRESETS.size():
			return DEFAULT.duplicate()
		out.append(int(v))
	return out if out[0] != out[1] else DEFAULT.duplicate()


## The players' saved picks, [player 1, player 2].
static func saved() -> Array:
	return sanitize(Progress.setting("team_colors", DEFAULT) as Array)


## Training's colours: your pick, and the island's defences in the original green (brown if you took green). Training
## shows only your own colour, so player 2's pick from other modes never shows up there.
static func training() -> Array:
	var p1: int = saved()[0]
	return [p1, DEFAULT[1] if p1 != DEFAULT[1] else DEFAULT[0]]


## Save `slot`'s pick. Taking the other player's colour swaps the two, so the sides never match.
static func save(slot: int, index: int) -> void:
	var picks := saved()
	var other := 1 - slot
	if picks[other] == index:
		picks[other] = picks[slot]
	picks[slot] = index
	Progress.set_setting("team_colors", picks)
	use(picks)
