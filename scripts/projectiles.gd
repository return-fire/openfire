## Rounds, missiles, grenades and mines, with the original weapon table (`weaponEffects.ts`).
class_name Projectiles
extends Node3D

signal sfx(name: String)
## A shot from `team` finished off a structure (match stats).
## A structure (wall, building, turret, palm…) at `cell` destroyed by `team`'s fire.
signal structure_destroyed(team: int, cell: Vector2i)
## A round or grenade burst at `at`; troops within `reach` of it die unless it was their own side's.
signal impact(at: Vector3, team: int, reach: float)
## A team's mine destroyed an enemy vehicle (achievements).
signal mine_kill(team: int)
## Each tick of a mine blast: centre and current half-size of its damage square.
signal blast_tick(at: Vector2, half: float)

const SHOT_SPEED := 22.5
const ASV_MISSILE_SPEED := 17.25
const AA_PITCH := deg_to_rad(40.0)
const AA_MAX_Y := 55.0 / 8.0
const GRENADE_LOB := deg_to_rad(67.5)
const GRENADE_GRAVITY := 11.25
const TURRET_MISSILE_SPEED := 30.0
const TURRET_MISSILE_LIFE := 2.5
const TURRET_MISSILE_DAMAGE := 1.5 * 16.0
const MINE_ARM_SEC := 2.6
const MINE_TRIGGER := 2.95


static func units_per_tick_to_rad_per_sec(units: float) -> float:
	return units / 0x400000 * TAU * 60.0


## weapon → speed, life, damage, struct class, flags
const DEFS := {
	"tankShell": {"speed": SHOT_SPEED, "life": 80.0 / 60, "damage": 16.0, "class": "shell", "ground": true},
	"tankShellAA": {"speed": SHOT_SPEED, "life": 80.0 / 60, "damage": 16.0, "class": "shell", "aa": 0x2666, "radius": 2.2},
	"asvMissile": {"speed": ASV_MISSILE_SPEED, "life": 90.0 / 60, "damage": 32.0, "class": "missile", "ground": true, "missile": true},
	"asvMissileAA": {"speed": ASV_MISSILE_SPEED, "life": 90.0 / 60, "damage": 32.0, "class": "missile", "aa": 0x1c28, "missile": true, "radius": 2.8},
	"heliShell": {"speed": SHOT_SPEED, "life": 80.0 / 60, "damage": 16.0, "class": "shell", "ground": true, "down": true},
	"heliShellAA": {"speed": SHOT_SPEED, "life": 80.0 / 60, "damage": 16.0, "class": "shell", "air_only": true, "radius": 2.2},
	"heliMissile": {"speed": SHOT_SPEED, "life": 100.0 / 60, "damage": 64.0, "class": "heliMissile", "ground": true, "dive": 0x6666, "missile": true},
	"heliMissileAA": {"speed": SHOT_SPEED, "life": 100.0 / 60, "damage": 64.0, "class": "heliMissile", "air_only": true, "missile": true, "radius": 2.8},
	"grenade": {"life": 0.0, "damage": 24.0, "class": "grenade", "ground": true},
	"droneShot": {"speed": 26.25, "life": 1.2, "damage": 15.2, "class": "shell", "ground": true},
	"turretMissile": {"speed": TURRET_MISSILE_SPEED, "life": TURRET_MISSILE_LIFE, "damage": TURRET_MISSILE_DAMAGE, "class": "missile", "missile": true, "hostile": true},
}

var world: MapWorld
var fx: Fx
var vehicles: Array = []  # Array[Vehicle], filled by the game
var _shots: Array[Dictionary] = []
var _mines: Array[Dictionary] = []
var _next_id := 0
## Hazards sets this: (pos, reach, damage) -> bool, true when a round struck a drone.
var drone_hit: Callable
## Online client: shots are drawn from host snapshots, nothing is simulated.
var remote := false
## How long a missile's model takes to blend from the launcher tube it left onto the shot's real path.
const TUBE_BLEND_SEC := 0.2

var _remote_nodes := {}  # id -> MeshInstance3D
var _remote_trail := {}


func setup(p_world: MapWorld, p_fx: Fx) -> void:
	world = p_world
	fx = p_fx


func spawn(spec: Dictionary) -> void:
	var weapon: String = spec["weapon"]
	if weapon == "mine":
		_place_mine(spec)
		return
	var d: Dictionary = DEFS[weapon]
	var origin: Vector3 = spec["origin"]
	var dir: Vector2 = spec["dir"]
	_next_id += 1
	var shot := {
		"id": _next_id,
		"weapon": weapon,
		"pos": origin,
		"vel": Vector3.ZERO,
		"gravity": 0.0,
		"life": d["life"],
		"damage": d["damage"],
		"class": d["class"],
		"team": spec.get("team", -1),
		"ground": d.get("ground", false),
		"air_only": d.get("air_only", false),
		# Anti-air rounds fly free of the ground and use the original's vehicle hit test (`_aerial_hits`).
		"radius": d.get("radius", 0.0),
		"pitch": 0.0,
		"pitch_decay": 0.0,
		"pitch_dive": 0.0,
		"speed": d.get("speed", 0.0),
		"dir": dir,
		"missile": d.get("missile", false),
		"trail": 0.0,
		"shooter": spec.get("shooter"),
		# A turret's missile leaves over its own tower: that cell never stops it.
		"ignore_cell": spec.get("ignore_cell", Vector2i(-1, -1)),
	}
	if d.has("aa"):
		shot["pitch"] = AA_PITCH
		shot["pitch_decay"] = units_per_tick_to_rad_per_sec(d["aa"])
	elif d.get("down", false):
		shot["pitch"] = -AA_PITCH
	elif d.has("dive"):
		shot["pitch_dive"] = units_per_tick_to_rad_per_sec(d["dive"])
	if spec.has("visual_from"):
		# Godot-space gap from the shot to the tube its model leaves from (ASV), faded out over TUBE_BLEND_SEC.
		shot["vis_off"] = (spec["visual_from"] as Vector3) - MapWorld.to_3d(origin.x, origin.z, origin.y)
		shot["vis_t"] = 0.0
	if spec.has("exhaust"):
		shot["exhaust"] = spec["exhaust"]
		shot["vis_t"] = 0.0
	if spec.has("pitch"):
		shot["pitch"] = spec["pitch"]
	if spec.has("speed"):
		shot["speed"] = spec["speed"]
	if spec.has("damage"):
		shot["damage"] = spec["damage"]
	if weapon == "grenade":
		var target: Vector2 = spec.get("target", Vector2(origin.x, origin.z) + dir * 7.0)
		var dist := maxf(1.0, target.distance_to(Vector2(origin.x, origin.z)))
		var aim := (target - Vector2(origin.x, origin.z)).normalized()
		var v := sqrt(dist * GRENADE_GRAVITY / sin(2.0 * GRENADE_LOB))
		var vy := v * sin(GRENADE_LOB)
		shot["vel"] = Vector3(aim.x * v * cos(GRENADE_LOB), vy, aim.y * v * cos(GRENADE_LOB))
		shot["gravity"] = GRENADE_GRAVITY
		shot["life"] = 2.0 * vy / GRENADE_GRAVITY + 0.5
		sfx.emit("THROW%d" % (randi() % 3 + 1))
		_launch_fx(weapon, origin, dir, true)
	else:
		shot["carrier"] = spec.get("carrier_vel", Vector2.ZERO)
		_update_velocity(shot)
		sfx.emit("MISSILE" if shot["missile"] else "CANNON")
		_launch_fx(weapon, origin + _game_offset(shot), dir, true, shot.get("exhaust", []))
	shot["node"] = _make_visual(shot)
	_shots.append(shot)


## Firing effects at the muzzle (world units). `flash` false when the host already sent the flash over the network.
## `exhaust`: [rear point, outward direction] in Godot space where the launcher's back-blast comes out; without it
## the smoke puffs just behind the muzzle.
func _launch_fx(weapon: String, origin: Vector3, dir: Vector2, flash: bool, exhaust: Array = []) -> void:
	var at := MapWorld.to_3d(origin.x, origin.z, origin.y)
	var back := Vector3(-dir.x, 0, dir.y) * 1.2  # behind the launcher, Godot space
	var missile: bool = DEFS.get(weapon, {}).get("missile", false)
	if weapon == "grenade":
		fx.puff(at, 0.25, Color(0.85, 0.8, 0.7, 0.5), 0.4)
		return
	if flash and (missile or weapon.begins_with("tankShell") or weapon.begins_with("heliShell")):
		fx.muzzle_flash(at)
	if missile and not exhaust.is_empty():
		fx.backblast(exhaust[0], exhaust[1])
	elif missile:
		fx.puff(at + back, 0.5, Color(0.85, 0.85, 0.82, 0.75), 0.8)
		fx.puff(at + back * 1.6, 0.4, Color(0.75, 0.75, 0.72, 0.6), 1.0)
	elif weapon.begins_with("heliShell"):
		fx.casing(at, Vector3(dir.y, 0, dir.x))


func _update_velocity(shot: Dictionary) -> void:
	var p: float = shot["pitch"]
	var dir: Vector2 = shot["dir"]
	var s: float = shot["speed"]
	var carrier: Vector2 = shot.get("carrier", Vector2.ZERO)
	shot["vel"] = Vector3(dir.x * s * cos(p) + carrier.x, s * sin(p), dir.y * s * cos(p) + carrier.y)


## Projectile models after the original sprites (`tileConfig.ts`): tank shell 1075 (blue-grey round), helicopter
## shell 1881 (small grey ball), ASV missile 1067 (navy with blue stripes), turret / helicopter missile 1070 (red
## with a grey tail), jeep grenade 1779–1802 (a ribbed pineapple in the thrower's team colours, tumbling). Airborne
## shots carry a ground shadow, like the original's shadow sprites.
func _make_visual(shot: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var weapon: String = shot["weapon"]
	mi.mesh = projectile_mesh(weapon, int(shot.get("team", 0)))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	shadow.mesh = _shadow_mesh(weapon)
	shadow.top_level = true
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(shadow)
	_place_visual(mi, shot)
	return mi


static var _projectile_meshes := {}
static var _shadow_meshes := {}


## Drop the cached meshes (grenades are built in the team colours; `TeamPalette.use`).
static func forget_meshes() -> void:
	_projectile_meshes.clear()


static func projectile_mesh(weapon: String, team: int) -> Mesh:
	var kind := weapon.trim_suffix("AA")
	var key := "%s|%d" % [kind, team if kind == "grenade" else 0]
	if _projectile_meshes.has(key):
		return _projectile_meshes[key]
	var k := MeshKit.new()
	var fwd := Basis(Vector3.RIGHT, -PI / 2)  # cylinders point their +y along −z (forward)
	match kind:
		"tankShell":
			var steel := Color("636884")
			k.cylinder(Vector3(0, 0, 0.22), 0.13, 0.13, 0.3, 8, steel, fwd, Color("373c5d"))
			k.cylinder(Vector3(0, 0, -0.08), 0.13, 0.03, 0.2, 8, Color("868b9f"), fwd)  # nose
			k.cylinder(Vector3(0, 0, 0.1), 0.135, 0.135, 0.05, 8, Color("9c9fae"), fwd)  # driving band
		"heliShell":
			k.blob(Vector3.ZERO, Vector3(0.13, 0.13, 0.15), Color("525252"), 3, 0.1)
		"asvMissile":
			var navy := Color("373c5d")
			k.cylinder(Vector3(0, 0, 0.5), 0.09, 0.09, 0.8, 6, navy, fwd)
			k.cylinder(Vector3(0, 0, -0.3), 0.09, 0.0, 0.22, 6, Color("3f9bd9"), fwd)  # nose
			k.cylinder(Vector3(0, 0, 0.1), 0.095, 0.095, 0.12, 6, Color("3a65e2"), fwd)  # stripes
			k.cylinder(Vector3(0, 0, 0.35), 0.095, 0.095, 0.08, 6, Color("0f1daa"), fwd)
			for a in 4:
				var b := Basis(Vector3.FORWARD, a * PI / 2)
				k.box(b * Vector3(0, 0.13, 0.42), Vector3(0.02, 0.14, 0.18), Color("535978"), b)  # fins
		"heliMissile", "turretMissile":
			var red := Color("d30000")
			k.cylinder(Vector3(0, 0, 0.5), 0.09, 0.09, 0.75, 6, red, fwd)
			k.cylinder(Vector3(0, 0, -0.25), 0.09, 0.0, 0.2, 6, Color("f77e7e"), fwd)  # nose
			k.cylinder(Vector3(0, 0, 0.55), 0.07, 0.07, 0.12, 6, Color("636884"), fwd)  # grey tail
			for a in 4:
				var b := Basis(Vector3.FORWARD, a * PI / 2)
				k.box(b * Vector3(0, 0.13, 0.4), Vector3(0.02, 0.15, 0.2), Color("7f1515"), b)  # fins
				k.box(b * Vector3(0, 0.1, -0.05), Vector3(0.015, 0.06, 0.1), Color("7f1515"), b)  # canards
		"droneShot":
			k.cylinder(Vector3(0, 0, 0.2), 0.06, 0.06, 0.35, 5, Color(1.0, 0.9, 0.4), fwd)  # tracer
		"grenade":
			var body := TeamPalette.paint(team).darkened(0.1)
			var dark := body.darkened(0.35)
			k.blob(Vector3.ZERO, Vector3(0.15, 0.17, 0.15), body, 9, 0.12)
			for i in 3:
				k.cylinder(Vector3(0, -0.12 + i * 0.09, 0), 0.155, 0.155, 0.025, 8, dark)  # ribs
			k.box(Vector3(0, 0.19, 0), Vector3(0.06, 0.06, 0.06), Color("747991"))  # fuse
			k.box(Vector3(0.06, 0.17, 0), Vector3(0.12, 0.025, 0.03), Color("747991"), Basis(Vector3.BACK, -0.5))  # lever
		_:
			k.box(Vector3.ZERO, Vector3(0.14, 0.14, 0.5), Color(1, 0.9, 0.6))
	var mesh := k.commit()
	_projectile_meshes[key] = mesh
	return mesh


static func _shadow_mesh(weapon: String) -> Mesh:
	var long := weapon.contains("issile")
	var key := "long" if long else "round"
	if _shadow_meshes.has(key):
		return _shadow_meshes[key]
	var m := CylinderMesh.new()
	m.top_radius = 0.18
	m.bottom_radius = 0.18
	m.height = 0.01
	m.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0, 0, 0, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	_shadow_meshes[key] = m
	return m


## What is left of the shot's tube offset (Godot space): full at launch, gone after TUBE_BLEND_SEC.
static func _visual_offset(shot: Dictionary) -> Vector3:
	if not shot.has("vis_off"):
		return Vector3.ZERO
	return (shot["vis_off"] as Vector3) * (1.0 - smoothstep(0.0, TUBE_BLEND_SEC, shot["vis_t"]))


## The same offset in game coordinates (x, height, z), for effects placed from game positions.
static func _game_offset(shot: Dictionary) -> Vector3:
	var g := _visual_offset(shot)
	return Vector3(g.x, g.y, -g.z)


func _place_visual(mi: MeshInstance3D, shot: Dictionary) -> void:
	var p: Vector3 = shot["pos"]
	var v: Vector3 = shot["vel"]
	mi.position = MapWorld.to_3d(p.x, p.z, p.y) + _visual_offset(shot)
	var gv := Vector3(v.x, v.y, -v.z)
	if gv.length() > 0.01:
		mi.look_at(mi.position + gv, Vector3.UP if absf(gv.normalized().y) < 0.99 else Vector3.FORWARD)
	if shot["weapon"] == "grenade":
		mi.rotate_object_local(Vector3.RIGHT, Time.get_ticks_msec() / 1000.0 * 14.0)  # tumbling
	var shadow := mi.get_node_or_null("Shadow") as Node3D
	if shadow:
		var ground := TerrainView.WATER_Y + 0.02 if world.water_level(p.x, p.z) > 0 else 0.03
		shadow.global_position = Vector3(mi.position.x, ground, mi.position.z)
		var long: bool = str(shot["weapon"]).contains("issile")
		var flat_dir := Vector2(gv.x, gv.z)
		shadow.rotation = Vector3(0, atan2(flat_dir.x, flat_dir.y) if flat_dir.length() > 0.01 else 0.0, 0)
		shadow.scale = Vector3(1.0, 1.0, 3.5 if long else 1.0) * clampf(1.2 - (p.y - 0.5) * 0.08, 0.5, 1.2)
		shadow.visible = p.y > 0.4


func _physics_process(dt: float) -> void:
	if remote:
		return
	for i in range(_shots.size() - 1, -1, -1):
		var s := _shots[i]
		if _step(s, dt):
			(s["node"] as Node).queue_free()
			_shots.remove_at(i)
		else:
			_place_visual(s["node"], s)
	_tick_mines(dt)


## Anti-air rounds against a vehicle, as the remake (`projectileHitsVehicle`, original `sub_414BF0`): the round is a
## disc of `radius` that must overlap the vehicle's collision box (turned to heading + turret, as the remake does),
## and be at the right height: within the helicopter's slab (its altitude to 10 px above, the round ±1.5 px), or for
## a ground vehicle still low enough to meet its hull (10 px, the ASV 12, + 1.5).
func _aerial_hits(pos: Vector3, radius: float, veh: Vehicle) -> bool:
	var fp: Array = Vehicle.FOOTPRINT[veh.kind]
	var yaw := veh.heading + veh.turret_yaw
	var f := Vector2(sin(yaw), cos(yaw))
	var r := Vector2(cos(yaw), -sin(yaw))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in [f * fp[0] + r * fp[2], f * fp[0] - r * fp[2], -f * fp[1] - r * fp[2], -f * fp[1] + r * fp[2]]:
		lo = lo.min(c)
		hi = hi.max(c)
	var d := Vector2(pos.x - veh.x, pos.z - veh.z)
	var nearest := d.clamp(lo, hi)
	if d.distance_to(nearest) > radius:
		return false
	var y_px := pos.y * MapWorld.PX_PER_WORLD
	if veh.kind == "helicopter":
		var heli_px := veh.altitude * MapWorld.PX_PER_WORLD
		return y_px + 1.5 >= heli_px and y_px - 1.5 <= heli_px + 10.0
	return pos.y <= ((12.0 if veh.kind == "asv" else 10.0) + 1.5) / MapWorld.PX_PER_WORLD


## Returns true when the shot is spent.
func _step(s: Dictionary, dt: float) -> bool:
	s["life"] -= dt
	if s["pitch_decay"] > 0.0:
		s["pitch"] = maxf(0.0, s["pitch"] - s["pitch_decay"] * dt)
		_update_velocity(s)
	elif s["pitch_dive"] > 0.0:
		s["pitch"] = maxf(-PI / 2, s["pitch"] - s["pitch_dive"] * dt)
		_update_velocity(s)
	if s["gravity"] > 0.0:
		var v: Vector3 = s["vel"]
		v.y -= s["gravity"] * dt
		s["vel"] = v
	var pos: Vector3 = s["pos"] + s["vel"] * dt
	if s["pitch_decay"] > 0.0:
		pos.y = minf(pos.y, AA_MAX_Y)
	s["pos"] = pos
	if s.has("vis_t"):
		s["vis_t"] += dt
	if s["missile"]:
		s["trail"] -= dt
		if s["trail"] <= 0.0:
			s["trail"] = 0.04
			fx.puff(MapWorld.to_3d(pos.x, pos.z, pos.y) + _visual_offset(s), 0.35, Color(0.85, 0.85, 0.82, 0.7), 0.5)

	# Player rounds that pass a drone hit it (only a full-strength hit brings one down).
	if s["team"] >= 0 and drone_hit.is_valid() and drone_hit.call(pos, 0.6, s["damage"]):
		_explode(s, pos, Impact.OBJECT)
		return true

	# Helicopter air-to-ground missiles set off armed mines they pass low over.
	if s["weapon"] == "heliMissile" and pos.y < 6.0:
		var mi := mine_at(pos.x, pos.z, 1.0)
		if mi >= 0 and _mines[mi]["arm"] <= 0.0 and not (truce and _mines[mi]["team"] >= 0 and _mines[mi]["team"] != s["team"]):
			detonate_mine(mi)
			_explode(s, pos, Impact.GROUND)
			return true

	# Vehicles.
	for v in vehicles:
		var veh := v as Vehicle
		if veh == null or veh.is_destroyed() or veh == s["shooter"]:
			continue
		# A turret missile hits its own side's vehicles too (`sub_433F60` has no team test).
		if s["team"] == veh.team and s["team"] >= 0 and s["weapon"] != "turretMissile":
			continue
		if truce and s["team"] >= 0:
			continue
		if s["air_only"] and not veh.is_airborne():
			continue
		var hit := false
		if s["weapon"] == "turretMissile":
			hit = _turret_missile_hits(pos, veh)
		elif s["radius"] > 0.0:
			hit = _aerial_hits(pos, s["radius"], veh)
		else:
			var vy := veh.altitude + 0.6
			hit = Vector2(pos.x, pos.z).distance_to(Vector2(veh.x, veh.z)) < veh.radius + 0.35 and absf(pos.y - vy) < 1.3
		if hit:
			veh.take_damage(s["damage"])
			_explode(s, pos, Impact.OBJECT)
			return true

	# Structures. The turret missile (weapon 4) is the same object class as every shell (`0x453500`): its cell hit
	# `sub_433ED0` damages whatever map cell it meets, with no team test, so its own side's walls, buildings,
	# trees and towers take it too (friendly fire); `sub_433F60` skips only its own gun. That kill earns nobody a
	# structure. Its tracer (`Turrets.tracer_blocked`) holds the shot when the line meets its own side first.
	var turret_missile: bool = s["weapon"] == "turretMissile"
	if s["ground"] or turret_missile:
		var cell := world.round_hits_structure(pos.x, pos.y, pos.z)
		if cell.x >= 0 and turret_missile and cell == s["ignore_cell"]:
			cell = Vector2i(-1, -1)
		if cell.x >= 0:
			# An intact tower carries its gun object (`sub_418E30`), which takes the round first: the object
			# impact (`sub_434A40`, record 3, MetalHit). Anything else is the map cell (`sub_4349F0`, record 4,
			# SmallBoom). The impact sound plays as well as any stage-change blast.
			var surface := Impact.STRUCTURE
			if world.tile_info(cell.x, cell.y).get("item") == "turret" and world.cell_stage(cell.x, cell.y) == MapWorld.Stage.INTACT:
				surface = Impact.OBJECT
			if _truce_spares(s["team"], cell):
				pass
			elif world.damage_cell(cell.x, cell.y, s["class"]) and world.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED and not turret_missile:
				structure_destroyed.emit(s["team"], cell)
			s["hit_cell"] = cell  # already damaged: the grenade's burst doesn't strike it again
			_explode(s, pos, surface)
			return true

	# Ground / sea.
	if pos.y <= 0.0 and (s["ground"] or s["gravity"] > 0.0 or s["weapon"] == "turretMissile"):
		# A turret missile that has dived past its target bursts harmlessly on the ground.
		_explode(s, Vector3(pos.x, 0.0, pos.z), Impact.GROUND)
		return true
	if s["life"] <= 0.0:
		if s["ground"] and pos.y < 2.0:
			_explode(s, Vector3(pos.x, maxf(pos.y, 0.0), pos.z), Impact.GROUND)
		return true
	return false


## Turret missile vs a vehicle (`projectileHitsVehicle`, not clipped to the ground): a 2.2 wu disk against the
## vehicle's outline, then height: a ground vehicle only while the missile is down at hull height (10 px, ASV 12,
## plus the round's 1.5), a helicopter within its 0–10 px slab.
const TURRET_MISSILE_DISK := 2.2


## During a ceasefire a player's round can't damage the other side's structures.
func _truce_spares(team: int, cell: Vector2i) -> bool:
	if not truce or team < 0:
		return false
	var owner := world.cell_owner(cell.x, cell.y)
	return owner >= 0 and owner != team


func _turret_missile_hits(pos: Vector3, v: Vehicle) -> bool:
	var fp: Array = Vehicle.FOOTPRINT[v.kind]
	var h := v.heading
	var f := Vector2(sin(h), cos(h))
	var r := Vector2(cos(h), -sin(h))
	var d := Vector2(pos.x - v.x, pos.z - v.z)
	var along := clampf(d.dot(f), -float(fp[1]), float(fp[0]))
	var across := clampf(d.dot(r), -float(fp[2]), float(fp[2]))
	if d.distance_to(f * along + r * across) > TURRET_MISSILE_DISK:
		return false
	if v.kind == "helicopter":
		var y_px := pos.y * 8.0
		var heli_px := v.altitude * 8.0
		return y_px + 1.5 >= heli_px and y_px - 1.5 <= heli_px + 10.0
	return pos.y <= ((12.0 if v.kind == "asv" else 10.0) + 1.5) / 8.0


## What a round burst on, which picks its impact record (`sub_4347F0` → `off_453610`): 0 land, 1 water, 2 concrete
## (`sub_433BF0`), 3 object (vehicle, drone, a tower's gun: MetalHit), 4 map structure (SmallBoom).
enum Impact { GROUND, OBJECT, STRUCTURE }


func _explode(s: Dictionary, pos: Vector3, surface: Impact) -> void:
	var hit_vehicle := surface == Impact.OBJECT
	impact.emit(pos, s["team"], 1.6 if s["missile"] or s["weapon"] == "grenade" else 0.9)
	# Rounds bursting on (or just over) a bridge deck damage it, drone shots too: a drone on your tail can break
	# the bridge behind you.
	if not hit_vehicle and pos.y < 1.5 and s["weapon"] != "turretMissile":
		var bc := world.cell_at(pos.x, pos.z)
		if world.bridge_axis(bc.x, bc.y) != MapWorld.Span.NONE:
			# A span that breaks throws its planks (`sub_402FD0`, `TerrainView`), which make their own splashes.
			world.damage_cell(bc.x, bc.y, s["class"])
	var on_water := surface == Impact.GROUND and pos.y <= 0.05 and world.water_level(pos.x, pos.z) > 0
	var at := MapWorld.to_3d(pos.x, pos.z, maxf(pos.y, TerrainView.WATER_Y if on_water else 0.0))
	var big: bool = s["missile"] or s["weapon"] == "grenade"
	if on_water:
		fx.splash(at)
		sfx.emit("SPLASH")
	else:
		fx.explosion(at, 1.2 if big else 0.7)
		if pos.y < 0.3:
			fx.scorch(at, 1.1 if big else 0.6)
		match surface:
			Impact.OBJECT:
				sfx.emit("METALHIT")
			Impact.STRUCTURE:
				sfx.emit("SMALLBOOM")
			_:
				# Shells on a road (classes 0x49–0x53) ring as concrete; missiles and grenades burst the same anywhere.
				sfx.emit("MISSILEU" if big else ("CONCRETE" if world.surface(pos.x, pos.z) == "road" else "DIRTHIT"))
	# A grenade landing on an armed mine just clangs off it.
	if s["weapon"] == "grenade":
		var gm := mine_at(pos.x, pos.z, 0.8)
		if gm >= 0 and _mines[gm]["arm"] <= 0.0:
			sfx.emit("METALHIT")
	# Grenades and missiles also scorch what they land on (bushes, small huts) like the remake's blast disk.
	if s["weapon"] == "grenade" and not on_water:
		var cell := world.cell_at(pos.x, pos.z)
		if cell != s.get("hit_cell", Vector2i(-1, -1)) and world.solid_class(cell.x, cell.y) != "" and not _truce_spares(s["team"], cell):
			if world.damage_cell(cell.x, cell.y, "grenade") and world.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED:
				structure_destroyed.emit(s["team"], cell)


# ── mines ─────────────────────────────────────────────────────────────────────
# Web `weaponEffects.ts`: ASV mines arm in 2.6 s (blinking, BUTTON on each blink), field mines start armed and
# belong to nobody. A vehicle at most 2.5 wu up within 2.95 wu + its size sets one off. The blast lasts 150 ticks,
# 16 damage a tick inside a square that grows 0.5 → 1.5 → 2 → 2.5 wu (one 3.125 flash at tick 24), and it sets off
# other mines inside it. Helicopter missiles below 6 wu detonate mines; grenades only clang off them.

const MINE_LAY_BEHIND := 2.5
const MINE_BLAST_TICKS := 150
const MINE_BLAST_DAMAGE_PER_TICK := 16.0
const MINE_MAX_ALTITUDE := 2.5
const ASV_MINES_PER_MATCH := 30

## Ceasefire (`Game.ceasefire_sec`): player rounds pass through enemy vehicles and burst harmlessly on enemy
## structures; team mines don't go off under the enemy (field mines still do, they belong to nobody). Outside it
## mines go off under anyone, own team included, like the original.
var truce := false

## Mines each team's ASVs may still lay this match.
var asv_mines_left := [ASV_MINES_PER_MATCH, ASV_MINES_PER_MATCH]
var _blasts: Array[Dictionary] = []


func _place_mine(spec: Dictionary) -> void:
	var shooter := spec.get("shooter") as Vehicle
	var team: int = spec.get("team", -1)
	if shooter == null:
		return
	if team >= 0 and asv_mines_left[team] <= 0:
		sfx.emit("OUTAMMO")
		return
	var back := Vector2(sin(shooter.heading), cos(shooter.heading)) * -MINE_LAY_BEHIND
	var at := Vector2(shooter.x, shooter.z) + back
	if world.water_level(at.x, at.y) >= 2:
		return
	if team >= 0:
		asv_mines_left[team] -= 1
	_add_mine(at, team, MINE_ARM_SEC)


func _add_mine(at: Vector2, team: int, arm: float) -> void:
	var node := _mine_visual()
	node.position = MapWorld.to_3d(at.x, at.y, 0.02)
	node.rotation.y = randf() * TAU
	add_child(node)
	_mines.append({"pos": at, "arm": arm, "team": team, "node": node, "blink": 0.0, "lit": false})


## Field mines from the map header (`Game.ts`): random open land tiles, not within 2 tiles of a bunker,
## offset (6–30)/32 inside the tile, armed, hurting both teams. Seeded so online peers agree.
func place_field_mines(count: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var candidates: Array[Vector2i] = []
	for row in range(1, MapWorld.ROWS - 1):
		for col in range(1, MapWorld.COLS - 1):
			var t := world.tile_info(col, row)
			if t.get("item") != null or t.get("shape") != null or t.get("terrain") != "sand":
				continue
			var near_bunker := false
			for team in 2:
				for b in world.bunkers[team]:
					if absi(b.x - col) <= 2 and absi(b.y - row) <= 2:
						near_bunker = true
			if not near_bunker:
				candidates.append(Vector2i(col, row))
	if candidates.is_empty():
		return
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 20 and _mines.size() < 300:
		tries += 1
		var cell := candidates[rng.randi() % candidates.size()]
		var c := world.cell_center(cell.x, cell.y)
		var at := c + Vector2(rng.randf_range(6, 30) / 32.0 - 0.5, rng.randf_range(6, 30) / 32.0 - 0.5) * MapWorld.TILE
		if world.water_level(at.x, at.y) > 0:
			continue
		_add_mine(at, -1, 0.0)
		placed += 1


static var _mine_mesh: Mesh
static var _lamp_on: StandardMaterial3D
static var _lamp_off: StandardMaterial3D


## The mine's body mesh (also used for the motor pool's ammo icons).
static func mine_mesh() -> Mesh:
	if _mine_mesh == null:
		# After the original's sprite: a disc chequered rust-grey and grey, a dark-red ring round the red lamp.
		var k := MeshKit.new()
		var rust := Color("6e3f3a")
		var grey := Color("6a6866")
		var dark_red := Color("7f1515")
		k.cylinder(Vector3.ZERO, 0.5, 0.46, 0.1, 12, rust.darkened(0.25), Basis.IDENTITY, rust)
		for i in 8:  # the chequer: alternate plates round the top
			var a := TAU * (i + 0.5) / 8.0
			k.box(Vector3(cos(a) * 0.3, 0.105, sin(a) * 0.3), Vector3(0.2, 0.025, 0.17), grey if i % 2 == 0 else rust.lightened(0.08), _rot_y(-a))
		k.cylinder(Vector3(0, 0.1, 0), 0.2, 0.17, 0.07, 10, dark_red.darkened(0.2), Basis.IDENTITY, dark_red)
		for i in 4:
			var a := TAU * (i + 0.25) / 4.0
			k.cylinder(Vector3(cos(a) * 0.4, 0.1, sin(a) * 0.4), 0.03, 0.02, 0.1, 4, Models.METAL)  # trigger prongs
		_mine_mesh = k.commit()
	return _mine_mesh


static func _rot_y(a: float) -> Basis:
	return Basis(Vector3.UP, a)


## Makes the mine lamps' materials (at the start of a match): a material builds its shader the first time it is
## used, which stalls that frame.
static func prepare_materials() -> void:
	if _lamp_on == null:
		_lamp_on = StandardMaterial3D.new()
		_lamp_on.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lamp_on.albedo_color = Color("ff3600")
		_lamp_off = StandardMaterial3D.new()
		_lamp_off.albedo_color = Color("5a0d0d")
		_lamp_on.get_rid()
		_lamp_off.get_rid()


func _mine_visual() -> Node3D:
	prepare_materials()
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = mine_mesh()
	root.add_child(body)
	var lamp := MeshInstance3D.new()
	lamp.name = "Lamp"
	var lm := SphereMesh.new()
	lm.radius = 0.07
	lm.height = 0.14
	lm.radial_segments = 6
	lm.rings = 3
	lamp.mesh = lm
	lamp.material_override = _lamp_off
	lamp.position = Vector3(0, 0.18, 0)
	root.add_child(lamp)
	return root


func _tick_mines(dt: float) -> void:
	for i in range(_mines.size() - 1, -1, -1):
		var m := _mines[i]
		if m["arm"] > 0.0:
			m["arm"] -= dt
			# Blink faster as it arms, clicking on each flash.
			var period := lerpf(0.12, 0.5, clampf(m["arm"] / MINE_ARM_SEC, 0.0, 1.0))
			m["blink"] += dt
			if m["blink"] >= period:
				m["blink"] = 0.0
				m["lit"] = not m["lit"]
				if m["lit"]:
					sfx.emit("BUTTON")
			((m["node"] as Node3D).get_node("Lamp") as MeshInstance3D).material_override = _lamp_on if m["lit"] else _lamp_off
			if m["arm"] <= 0.0:
				((m["node"] as Node3D).get_node("Lamp") as MeshInstance3D).material_override = _lamp_off
			continue
		for v in vehicles:
			var veh := v as Vehicle
			if veh == null or veh.is_destroyed() or veh.altitude > MINE_MAX_ALTITUDE:
				continue
			if truce and m["team"] >= 0 and veh.team != m["team"]:
				continue  # a team's mines wait for the ceasefire to end before going off under the enemy
			if Vector2(veh.x, veh.z).distance_to(m["pos"]) < MINE_TRIGGER + veh.radius:
				detonate_mine(i)
				break
	_tick_blasts(dt)


func detonate_mine(i: int) -> void:
	var m := _mines[i]
	var p: Vector2 = m["pos"]
	(m["node"] as Node).queue_free()
	_mines.remove_at(i)
	sfx.emit("EXPLLAR")
	fx.mine_blast(MapWorld.to_3d(p.x, p.y, 0.0))
	_blasts.append({"pos": p, "ticks": 0, "acc": 0.0, "team": m["team"]})
	# The blast also strikes what stands around it, once.
	var c := world.cell_at(p.x, p.y)
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var cc := world.cell_center(c.x + dc, c.y + dr)
			if absf(cc.x - p.x) < 2.5 + 1.9 and absf(cc.y - p.y) < 2.5 + 1.9 and world.solid_class(c.x + dc, c.y + dr) != "":
				if not _truce_spares(m["team"], Vector2i(c.x + dc, c.y + dr)):
					world.damage_cell(c.x + dc, c.y + dr, "missile")


func _blast_half(ticks: int) -> float:
	if ticks == 24:
		return 3.125
	if ticks < 24:
		return 0.5
	if ticks < 48:
		return 1.5
	if ticks < 72:
		return 2.0
	return 2.5


func _tick_blasts(dt: float) -> void:
	for i in range(_blasts.size() - 1, -1, -1):
		var b := _blasts[i]
		b["acc"] += dt * 60.0
		while b["acc"] >= 1.0 and b["ticks"] < MINE_BLAST_TICKS:
			b["acc"] -= 1.0
			b["ticks"] += 1
			var half := _blast_half(b["ticks"])
			var p: Vector2 = b["pos"]
			for v in vehicles:
				var veh := v as Vehicle
				if veh == null or veh.is_destroyed() or veh.altitude > MINE_MAX_ALTITUDE:
					continue
				var team: int = b.get("team", -1)
				if truce and team >= 0 and veh.team != team:
					continue  # a team's blast spares the other side during a ceasefire
				if absf(veh.x - p.x) < half + veh.radius * 0.5 and absf(veh.z - p.y) < half + veh.radius * 0.5:
					veh.take_damage(MINE_BLAST_DAMAGE_PER_TICK)
					if veh.is_destroyed() and team >= 0 and veh.team != team:
						mine_kill.emit(team)
			blast_tick.emit(p, half)
			# Chain reaction.
			for j in range(_mines.size() - 1, -1, -1):
				var q: Vector2 = _mines[j]["pos"]
				if absf(q.x - p.x) < half and absf(q.y - p.y) < half:
					detonate_mine(j)
		if b["ticks"] >= MINE_BLAST_TICKS:
			_blasts.remove_at(i)


## Mine under (x, z) within `r`, else -1.
## Every mine on the map as {pos, team} (team −1: a field mine). All of them show, so the AI may know them too.
func mine_list() -> Array:
	var out: Array = []
	for m in _mines:
		out.append({"pos": m["pos"], "team": m["team"]})
	return out


func mine_at(x: float, z: float, r: float) -> int:
	for i in _mines.size():
		if Vector2(x, z).distance_to(_mines[i]["pos"]) < r:
			return i
	return -1


# ── network ───────────────────────────────────────────────────────────────────


func export_state() -> Dictionary:
	var shots: Array = []
	for s in _shots:
		var entry := [s["id"], s["weapon"], s["pos"], s["vel"], s["team"]]
		if s.has("vis_t") and s["vis_t"] < TUBE_BLEND_SEC:
			# Just launched from a modelled launcher: its tube offset and back-blast, for the client's launch effects.
			entry.append(_visual_offset(s))
			entry.append(s.get("exhaust", []))
		shots.append(entry)
	var mines: Array = []
	for m in _mines:
		mines.append(Vector3(m["pos"].x, m["pos"].y, 1.0 if m.get("lit", false) and m["arm"] > 0.0 else 0.0))
	return {"s": shots, "m": mines}


func apply_state(state: Dictionary, dt: float) -> void:
	var seen := {}
	for entry in state["s"]:
		var id: int = entry[0]
		seen[id] = true
		var shot := {"weapon": entry[1], "pos": entry[2], "vel": entry[3], "team": entry[4] if entry.size() > 4 else 0, "missile": DEFS[entry[1]].get("missile", false)}
		if entry.size() > 5 and entry[5] != Vector3.ZERO:
			shot["vis_off"] = entry[5]  # the host's remaining tube offset, drawn as is
			shot["vis_t"] = 0.0
		var exhaust: Array = entry[6] if entry.size() > 6 else []
		var mi: MeshInstance3D = _remote_nodes.get(id)
		if mi == null:
			mi = _make_visual(shot)
			_remote_nodes[id] = mi
			_remote_trail[id] = 0.0
			var v3: Vector3 = shot["vel"]
			var flat := Vector2(v3.x, v3.z)
			_launch_fx(shot["weapon"], shot["pos"] + _game_offset(shot), flat.normalized() if flat.length() > 0.01 else Vector2.UP, false, exhaust)
		_place_visual(mi, shot)
		if shot["missile"]:
			_remote_trail[id] -= dt
			if _remote_trail[id] <= 0.0:
				_remote_trail[id] = 0.04
				var p: Vector3 = shot["pos"]
				fx.puff(MapWorld.to_3d(p.x, p.z, p.y) + _visual_offset(shot), 0.35, Color(0.85, 0.85, 0.82, 0.7), 0.5)
	for id in _remote_nodes.keys():
		if not seen.has(id):
			(_remote_nodes[id] as Node).queue_free()
			_remote_nodes.erase(id)
			_remote_trail.erase(id)
	var mines: Array = state["m"]
	while _mines.size() < mines.size():
		var mn := _mine_visual()
		add_child(mn)
		_mines.append({"node": mn, "pos": Vector2.ZERO, "arm": 0.0})
	while _mines.size() > mines.size():
		(_mines.pop_back()["node"] as Node).queue_free()
	for i in mines.size():
		var p: Vector3 = mines[i]
		var node := _mines[i]["node"] as Node3D
		node.position = MapWorld.to_3d(p.x, p.y, 0.02)
		(node.get_node("Lamp") as MeshInstance3D).material_override = _lamp_on if p.z > 0.5 else _lamp_off
