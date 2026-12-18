## Depots. On a map of our own, so it runs without the original's files (`sub_402970` records the depot on a vehicle
## that comes onto its pad; `sub_41AFA0` fills it up while it stands there): a tank parked on the pad side fills up, not
## on another side; a depot destroyed while it stands there filling goes on filling it until it drives off; a destroyed
## depot fills nothing that comes to it afterwards. With the original's maps here, also their pads: on every map, a
## tank can pull its nose onto each depot's striped pad (not blocked there) and is blocked a little further in.
##   Godot --headless --path . --fixed-fps 60 -s tests/depot_test.gd
extends "res://tests/test_base.gd"

const FUEL := Vector2i(40, 60)  # BNO_FUEL_S: pump and pad on the south side
const AMMO := Vector2i(40, 70)  # BNO_AMMO: store on the north half, pad on the south half

var _game: Game


func _initialize() -> void:
	await _refill()
	_game.queue_free()
	await process_frame
	if GamePaths.has_media():
		_pads()
	else:
		print("(the original's maps aren't here: their depot pads weren't checked)")
	_finish()


func _refill() -> void:
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	arena.set_tile(FUEL.x, FUEL.y, 169)
	arena.set_tile(AMMO.x, AMMO.y, 194)
	_game = Game.new()
	root.add_child(_game)
	_game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	_game.hazards.set_physics_process(false)
	_game.turrets.set_physics_process(false)
	_game.input_source = func(_seat: Game.Seat) -> Dictionary: return {"throttle": 0.0, "steer": 0.0, "turret": 0.0, "strafe": 0.0}
	await process_frame
	var seat: Game.Seat = _game.seats[0]
	_game.deploy(seat, "tank")
	var v := seat.vehicle
	for i in 600:
		if v.rising <= 0.0 and seat.state == Game.State.DRIVING:
			break
		await physics_frame
	var w := _game.world

	# Pad sides: the ammo store fills from the south, not the north; the fuel depot from the south, not the east.
	for c in [["ammo depot, south side", AMMO, Vector2(0, -1), "ammo", true], ["ammo depot, north side", AMMO, Vector2(0, 1), "ammo", false],
			["fuel depot, east side", FUEL, Vector2(1, 0), "fuel", false], ["fuel depot, south side", FUEL, Vector2(0, -1), "fuel", true]]:
		var got: float = await _gain(v, c[1], c[2], c[3])
		_check((got > 1.0) == c[4] and (got == 0.0) != c[4], "%s: %.1f %s in, expected %s" % [c[0], got, c[3], "some" if c[4] else "none"])

	# Destroyed while the tank stands there filling: it goes on filling.
	w.damage_cell(FUEL.x, FUEL.y, "shell")
	_check(w.cell_stage(FUEL.x, FUEL.y) == MapWorld.Stage.DESTROYED, "fuel depot after one shell: stage %d, expected destroyed" % w.cell_stage(FUEL.x, FUEL.y))
	v.fuel = 10.0
	var before := v.fuel
	await _ticks(30)
	_check(v.fuel > before + 1.0, "fuel depot destroyed under the filling tank: fuel %.1f → %.1f, expected it to go on filling" % [before, v.fuel])

	# Off the pad and stopped: the depot is forgotten; back on the wreck, nothing more.
	_park(v, FUEL, Vector2(1, 0))
	await _ticks(5)
	_check(v.depot.is_empty(), "stopped off the pad: depot record %s, expected none" % [v.depot])
	var back: float = await _gain(v, FUEL, Vector2(0, -1), "fuel")
	_check(back == 0.0, "back on the destroyed depot's pad: %.1f fuel in, expected none" % back)


## What flows in over half a second, the tank parked just outside `cell` on its `side` (x east, z north).
func _gain(v: Vehicle, cell: Vector2i, side: Vector2, what: String) -> float:
	_park(v, cell, side)
	v.fuel = 10.0
	v.ammo = 0.0
	v.ammo2 = 0.0
	await _ticks(30)
	return v.fuel - 10.0 if what == "fuel" else v.ammo + v.ammo2


## Stopped just outside `cell` on its `side`, facing it, as a vehicle that drove up to it.
func _park(v: Vehicle, cell: Vector2i, side: Vector2) -> void:
	var c := _game.world.cell_center(cell.x, cell.y)
	var at := c + side * 2.6
	v.x = at.x
	v.z = at.y
	v.heading = atan2(-side.x, -side.y)
	v.drive_speed = 0.0
	v.horizontal_speed = 0.0


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


## Every shipped map's depot pads: the nose fits on the pad, and is stopped a little further in. Only the depots whose
## pad the tank can reach (the tile in front isn't itself blocked) are checked; failures are listed once each.
func _pads() -> void:
	var maps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	var media := GamePaths.media()
	var fp: Array = Vehicle.FOOTPRINT["tank"]
	var checked := 0
	var bad := 0
	for entry in maps:
		var rfm := RfmMap.load_path(media + str(entry["path"]))
		if rfm == null:
			continue
		var w := MapWorld.new()
		w.load_rfm(rfm)
		for d in w.depots:
			var cell: Vector2i = d["cell"]
			var e := w.depot_entry(cell.x, cell.y)
			var c := w.cell_center(cell.x, cell.y)
			var heading := atan2(-e.x, -e.y)  # facing into the depot
			# Nose half-way across the pad.
			var on_pad := c + e * (2.0 - MapWorld.DEPOT_PAD * 0.5 + float(fp[0]))
			# The tile in front may itself be blocked (a building next door): then the pad can't be reached; skip.
			var front := w.cell_at(c.x + e.x * 4.0, c.y + e.y * 4.0)
			if w.cell_blocks(front.x, front.y, "tank", -1, false):
				continue
			checked += 1
			if w.rect_blocked(on_pad.x, on_pad.y, heading, fp[0], fp[1], fp[2], "tank", -1, false):
				bad += 1
				failures.append("%s depot %s: tank with its nose on the pad is blocked" % [entry["id"], cell])
			# The body starts past the pad; the original's ammo store only fills the north half of its cell (y −10…0 px,
			# `catalog/original-volumes.json`), so there the nose has to cross the centre line.
			var body_edge := 0.0 if d["kind"] == "ammoDepot" else 2.0 - MapWorld.DEPOT_PAD
			var inside := c + e * (body_edge - 0.4 + float(fp[0]))
			if not w.rect_blocked(inside.x, inside.y, heading, fp[0], fp[1], fp[2], "tank", -1, false):
				bad += 1
				failures.append("%s depot %s: tank drives into the depot body" % [entry["id"], cell])
	_check(checked > 0 and bad == 0, "every shipped map's depot pads: %d checked, %d wrong" % [checked, bad])
