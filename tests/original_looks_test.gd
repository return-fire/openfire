## Looks checked beside the running original (issue #3): the jeep's floats filling (`sub_4036B0`), the flag it carries
## (`sub_4195A0`, `dword_447F00`), and a gate opening (`sub_418F70`, `sub_437170`).
##   Godot --headless --path . --fixed-fps 60 -s tests/original_looks_test.gd
extends "res://tests/test_base.gd"


func _initialize() -> void:
	TileDb.ensure_loaded()
	var arena := RfmMap.blank()
	arena.multiplayer = true
	arena.map_name = "Arena"
	arena.set_tile(20, 64, 57)
	arena.set_tile(107, 64, 77)
	var gate := -1
	for t in TileDb.tiles:
		if t.get("item") == "gate" and str(t.get("shape")).ends_with("_H") and int(t.get("owner")) == 0:
			gate = int(t["id"])
	arena.set_tile(30, 64, gate)
	var game := Game.new()
	root.add_child(game)
	game.start({"id": "custom:arena", "name": "Arena", "playerMode": "2player", "level": 0, "path": "", "rfm": arena}, Game.Mode.HOTSEAT)
	game.hazards.set_physics_process(false)
	await process_frame
	var seat: Game.Seat = game.seats[0]
	game.deploy(seat, "jeep")
	var v := seat.vehicle
	v.rising = 0.0
	seat.state = Game.State.DRIVING
	_floats(v)
	await _flag(game, v)
	await _gate(game)
	game.queue_free()
	await process_frame
	_finish()


func _floats(v: Vehicle) -> void:
	var wheels := v.find_child("Wheels", true, false)
	var rings := v.find_child("Floats", true, false) as Node3D
	var right: Node3D = null
	for arm: Node3D in wheels.get_children():
		if (arm.get_meta("rest") as Vector3).x > 0.0:
			right = arm
	var rest := right.position
	var at := {}
	for fill: float in [0.0, 0.25, 0.49, 0.5, 1.0]:
		v.tire_inflation = fill
		v._sync_visual()
		at[fill] = [right.position.x - rest.x, right.rotation.z, rings.visible, rings.scale.x]
	_check(wheels.get_child_count() == 4 and at[0.0][0] == 0.0 and at[0.0][1] == 0.0 and not at[0.0][2], "floats in: the wheels upright where they were, no floats")
	# A quarter full is the table's third step: top 3 px out and 5 up, bottom 7.5 out and down on the water.
	_check(absf(at[0.25][0] - 0.75 / 8.0) < 0.001 and absf(at[0.25][1] - atan2(4.5, 5.0)) < 0.001, "a quarter full: the wheels swung out (%.3f wu, %.0f°)" % [at[0.25][0], rad_to_deg(at[0.25][1])])
	_check(not at[0.49][2] and at[0.5][2] and absf(at[0.5][3] - 0.5) < 0.001, "the floats show from half full, half their size")
	_check(at[1.0][3] == 1.0 and at[1.0][0] < 0.0 and at[1.0][1] > deg_to_rad(80.0), "full: at full size, the wheels flat and drawn in (%.0f°)" % rad_to_deg(at[1.0][1]))
	v.tire_inflation = 0.0
	v._sync_visual()
	_check(right.position == rest and not rings.visible, "let out again: back as they were")


func _flag(game: Game, v: Vehicle) -> void:
	var at := game.world.cell_center(40, 80)
	var flag: Dictionary = game.flags[1]
	flag["state"] = "carried"
	flag["carrier"] = 0
	v.carrying_flag = true
	var node: Node3D = flag["node"]
	var mounted := 0
	var facing := 0
	for h in 8:
		v.x = at.x
		v.z = at.y
		v.heading = h * TAU / 8.0
		for i in 180:
			game._place_flag_nodes()
		var off := MapWorld.to_3d(v.x, v.z).direction_to(Vector3(node.position.x, 0, node.position.z))
		var ahead := MapWorld.to_3d(v.x + sin(v.heading), v.z + cos(v.heading)) - MapWorld.to_3d(v.x, v.z)
		mounted += int(absf(off.dot(ahead) + 0.874) < 0.01 and absf(off.dot(ahead.cross(Vector3.UP)) - 0.486) < 0.01)
		facing += int(absf(node.basis.x.z) <= cos(deg_to_rad(25.0)) + 0.001)
	_check(mounted == 8, "a carried flag is on the jeep's right rear corner, whichever way it faces (%d of 8)" % mounted)
	_check(facing == 8, "…its cloth never nearer than 25° to north or south (%d of 8)" % facing)
	var cloth := node.get_node("Cloth") as Node3D
	_check(cloth.position.y < 1.0, "…and low")
	var hanging := _cloth_length(cloth)
	v.drive_speed = 1.0
	for i in 12:
		game._place_flag_nodes()
	var half := _cloth_length(cloth)
	for i in 12:
		game._place_flag_nodes()
	var flying := _cloth_length(cloth)
	_check(hanging < 1.0 and flying > 1.4 and half > hanging and half < flying, "its cloth hangs short on a parked jeep (%.2f wu) and is out in 24 ticks as it drives (%.2f, %.2f)" % [hanging, half, flying])
	v.drive_speed = -1.0
	for i in 36:
		game._place_flag_nodes()
	_check(absf(_cloth_length(cloth) - hanging) < 0.01, "…and furls again in reverse")
	v.drive_speed = 0.0
	flag["state"] = "ground"
	flag["pos"] = at
	game._place_flag_nodes()
	_check(node.get_node("Cloth").position.y == 2.5 and node.get_node("Pole").scale.y == 1.0, "dropped, it is back at its full height")
	_check(cloth.scale == Vector3.ONE and flag["fly"] == 1.0, "…and flying, at its own size")
	flag["state"] = "hidden"
	flag["carrier"] = -1
	v.carrying_flag = false
	await process_frame


## How far a flag's cloth reaches from its pole, along the way it streams.
func _cloth_length(cloth: Node3D) -> float:
	var seg := cloth.get_child(0) as Node3D
	var at := cloth.transform * seg.transform
	while seg.get_child_count() > 1:
		seg = seg.get_child(1) as Node3D
		at = at * seg.transform
	return (at * Vector3(0.26, 0, 0)).x - cloth.position.x


func _gate(game: Game) -> void:
	var b: Dictionary = game.terrain._booms[game.world.idx(30, 64)]
	var leaf := b["leaves"][0] as Node3D
	var edge := leaf.position
	_check(leaf.scale.x == 1.0 and not b["lamps"].visible, "a shut gate: its leaves meet, its lamps are dark")
	game.terrain.set_gate_open(Vector2i(30, 64), true)
	game.terrain.set_process(false)
	game.set_physics_process(false)
	game.terrain._process(0.25)
	_check(b["lamps"].visible and leaf.position == edge and absf(leaf.scale.x - (1.0 - 7.5 / 16.0)) < 0.001, "opening: the lamps lit, the leaves draw in 0.5 px a tick, their outer ends staying (%.2f)" % leaf.scale.x)
	game.terrain._process(0.25)
	_check(absf(leaf.scale.x - 1.0 / 16.0) < 0.001, "open after half a second, 1 px of each leaf left")
	game.terrain.set_gate_open(Vector2i(30, 64), false)
	game.terrain._process(0.49)
	var lit: bool = b["lamps"].visible
	game.terrain._process(0.02)
	_check(lit and not b["lamps"].visible and leaf.scale.x == 1.0, "shut: the lamps go out when the leaves meet")
	await process_frame
