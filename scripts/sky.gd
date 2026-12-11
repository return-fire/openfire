## Ambient life over the battlefield: chunky low-poly clouds drifting high overhead (their shadows sweep across the
## island) and a few seagulls wheeling over the shoreline. Purely visual; each client runs its own.
class_name SkyLife
extends Node3D

const CLOUDS := 26
const CLOUD_HEIGHT := 34.0
const WIND := Vector3(1.6, 0, 0.6)
const GULLS := 10

var _clouds: Array[Node3D] = []
var _gulls: Array[Dictionary] = []
var _time := 0.0


func build(world: MapWorld) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in CLOUDS:
		var k := MeshKit.new()
		var puffs := rng.randi_range(3, 6)
		for j in puffs:
			var p := Vector3(rng.randf_range(-6, 6), rng.randf_range(-0.6, 1.2), rng.randf_range(-3, 3))
			var r := Vector3(rng.randf_range(3.5, 6.0), rng.randf_range(2.0, 3.2), rng.randf_range(3.0, 4.5))
			k.blob(p, r, Color(0.97, 0.98, 1.0).darkened(rng.randf_range(0.0, 0.06)), rng.randi(), 0.18)
		var c := k.instance("Cloud")
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		c.position = Vector3(rng.randf_range(-300, 300), CLOUD_HEIGHT + rng.randf_range(-4, 6), rng.randf_range(-300, 300))
		c.scale = Vector3.ONE * rng.randf_range(0.8, 1.6)
		add_child(c)
		_clouds.append(c)
	# Gulls circle over shoreline tiles.
	var shore: Array[Vector2] = []
	for row in range(0, MapWorld.ROWS, 3):
		for col in range(0, MapWorld.COLS, 3):
			var t := world.tile_info(col, row)
			var near_sea := false
			for d in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]:
				if world.tile_info(col + d.x, row + d.y).get("terrain") == "water":
					near_sea = true
			if t.get("terrain") == "sand" and near_sea and t.get("item") == null:
				shore.append(world.cell_center(col, row))
	for i in GULLS:
		if shore.is_empty():
			break
		var node := _gull()
		add_child(node)
		_gulls.append({"node": node, "centre": shore[rng.randi() % shore.size()], "r": rng.randf_range(5, 12), "phase": rng.randf() * TAU, "speed": rng.randf_range(0.35, 0.6) * (1 if rng.randf() < 0.5 else -1), "h": rng.randf_range(4.5, 7.5)})


func _gull() -> Node3D:
	var root := Node3D.new()
	var body := MeshKit.new()
	body.box(Vector3.ZERO, Vector3(0.22, 0.18, 0.7), Color(0.96, 0.96, 0.94))
	body.box(Vector3(0, 0.02, -0.4), Vector3(0.08, 0.06, 0.16), Color(0.95, 0.7, 0.2))  # beak
	root.add_child(body.instance("Body"))
	for s in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.name = "WingL" if s < 0 else "WingR"
		var k := MeshKit.new()
		k.taper(Vector3(s * 0.5, 0, 0), Vector2(0.9, 0.35), Vector2(0.9, 0.2), 0.03, Color(0.93, 0.93, 0.92), Basis.IDENTITY, Vector2(0, 0.08))
		k.box(Vector3(s * 0.9, 0.02, 0.02), Vector3(0.22, 0.03, 0.2), Color(0.25, 0.25, 0.27))  # wing tip
		wing.add_child(k.instance("Wing"))
		root.add_child(wing)
	root.scale = Vector3.ONE * 0.75
	return root


func _process(dt: float) -> void:
	_time += dt
	for c in _clouds:
		c.position += WIND * dt
		if c.position.x > 320:
			c.position.x -= 640
		if c.position.z > 320:
			c.position.z -= 640
	for g in _gulls:
		var a: float = g["phase"] + _time * g["speed"]
		var centre: Vector2 = g["centre"]
		var p: Vector2 = centre + Vector2(cos(a), sin(a)) * float(g["r"])
		var node: Node3D = g["node"]
		node.position = MapWorld.to_3d(p.x, p.y, g["h"] + sin(_time * 0.7 + g["phase"]) * 0.6)
		var tangent: Vector2 = Vector2(-sin(a), cos(a)) * signf(g["speed"])
		node.rotation = Vector3(0, -atan2(tangent.x, tangent.y), -signf(g["speed"]) * 0.35)
		var flap := sin(_time * 7.0 + g["phase"]) * 0.45
		if not g.has("wings"):
			g["wings"] = [node.get_node("WingL"), node.get_node("WingR")]
		(g["wings"][0] as Node3D).rotation.z = flap
		(g["wings"][1] as Node3D).rotation.z = -flap
