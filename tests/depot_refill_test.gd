## Depots (`sub_402970` records the depot on a vehicle that comes onto its pad; `sub_41AFA0` fills it up while it stands
## there), on a map of our own so it runs without the original's files. A tank parked on the pad side fills up, not on
## another side; a depot destroyed while it stands there filling goes on filling it until it drives off; a destroyed
## depot fills nothing that comes to it afterwards.
##   Godot --headless --path . --fixed-fps 60 -s tests/depot_refill_test.gd
extends "res://tests/test_base.gd"

const FUEL := Vector2i(40, 60)  # BNO_FUEL_S: pump and pad on the south side
const AMMO := Vector2i(40, 70)  # BNO_AMMO: store on the north half, pad on the south half

var _game: Game


func _initialize() -> void:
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
	_finish()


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
