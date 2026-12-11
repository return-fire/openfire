## Model review sheet (`-- --gallery[=vehicles|closeup|props]`): every vehicle for both teams and one tile of every prop shape
## in its intact, damaged and destroyed stages, laid out in rows under a fixed camera.
class_name Gallery
extends Node3D

var page := "props"


func _ready() -> void:
	TileDb.ensure_loaded()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.82, 0.68, 0.48)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-35), 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.72, 0.56, 0.38)
	pm.material = gm
	ground.mesh = pm
	add_child(ground)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 30
	if page == "closeup":
		for i in 4:
			var v := Models.vehicle(Game.KINDS[i], 0)
			@warning_ignore("integer_division")
			v.position = Vector3(-4.5 + (i % 2) * 9.0, 0, -3.5 + (i / 2) * 7.5)
			v.rotation.y = 0.7
			add_child(v)
		cam.position = Vector3(0, 17, 13)
		cam.look_at(Vector3(0, 0, 0.3))
		return
	if page == "vehicles":
		for team in 2:
			for i in 4:
				var v := Models.vehicle(Game.KINDS[i], team)
				v.position = Vector3(-10.5 + i * 7.0, 0, -4 + team * 8)
				v.rotation.y = 0.7
				add_child(v)
		cam.position = Vector3(0, 26, 30)
		cam.look_at(Vector3(0, 0, 0))
		return
	# One representative tile per distinct (item, shape).
	var seen := {}
	var ids: Array[int] = []
	for t in TileDb.tiles:
		var key := "%s|%s|%s" % [t.get("item"), t.get("shape"), t.get("owner")]
		if (t.get("item") == null and t.get("shape") == null) or t.get("item") == "road" or seen.has(key):
			continue
		seen[key] = true
		ids.append(int(t["id"]))
	var cols := 12
	for n in ids.size():
		var t := TileDb.get_tile(ids[n])
		for stage in 3:
			var mesh := Models.prop_mesh(t, stage, n, stage)
			if mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			var col := n % cols
			@warning_ignore("integer_division")
			var row := n / cols
			mi.position = Vector3((col - cols * 0.5) * 5.0, 0, row * 15.0 + stage * 4.6 - 30.0)
			add_child(mi)
	cam.position = Vector3(0, 95, 75)
	cam.look_at(Vector3(0, 0, 8))
