## Procedural low-poly models. Vehicles face local −Z (Godot forward); props sit on a 4 wu cell centred at the origin.
## Heights come from the original collision slabs (`topPx` / 8), so silhouettes keep the original proportions.
class_name Models
extends RefCounted

const CONCRETE := Color(0.66, 0.63, 0.57)
const DARK := Color(0.16, 0.16, 0.15)
const METAL := Color(0.42, 0.44, 0.45)
const GLASS := Color(0.32, 0.5, 0.6)
const WINDOW := Color(0.2, 0.27, 0.32)
const WOOD := Color(0.45, 0.31, 0.18)
const LEAF := Color(0.27, 0.52, 0.2)
const SANDBAG := Color(0.7, 0.62, 0.44)
const BRICK := Color(0.6, 0.35, 0.26)
const HAZARD := Color(0.9, 0.72, 0.12)
const LAMP := Color(1.0, 0.95, 0.75)
const RED := Color(0.78, 0.14, 0.12)
## ASV launcher tube, mouth to rear: the pod's length (the original's, 9.75 px).
const ASV_TUBE_LENGTH := 9.75 / 8.0

static var _cache := {}


## Team paint (`TeamPalette`): brown and olive green unless the players picked other colours.
static func team_color(team: int) -> Color:
	return TeamPalette.paint(team)


## Drop every cached mesh (team meshes are keyed by team number, so they go stale when the colours change).
static func forget_meshes() -> void:
	_cache.clear()


static func _rot_y(a: float) -> Basis:
	return Basis(Vector3.UP, a)


static func _rot_x(a: float) -> Basis:
	return Basis(Vector3.RIGHT, a)


static func _rot_z(a: float) -> Basis:
	return Basis(Vector3.BACK, a)


# ── vehicles ──────────────────────────────────────────────────────────────────
# Style: chunky, blocky toy-like models in the team's colour, bevelled and stepped blocks rather than smooth shapes,
# shaded by part so they read from the game camera at a glance: tops a step lighter, sides and lower plates darker,
# fenders and track guards darker still, guns pale against the deck, small red and yellow accents. Dark tracks and
# tyres, little blocky crew figures; the helicopter alone camouflaged. No roundels or markings.


## Node with child meshes; tank/asv carry a "Turret" node, the helicopter "Rotor" and "TailRotor", the jeep "Wheels"
## and "Driver".
static func vehicle(kind: String, team: int) -> Node3D:
	var root := vehicle_scene(kind, team).instantiate() as Node3D
	# The rotor blur fades its own material with the rotor's speed (`Vehicle`): one each.
	var blur := root.find_child("Blur", true, false) as MeshInstance3D
	if blur:
		blur.mesh = blur.mesh.duplicate(true)
	return root


## A vehicle standing empty (the motor pool, the title backdrop): no one at the wheel.
static func park(vehicle: Node3D) -> void:
	var driver := vehicle.get_node_or_null("Driver") as Node3D
	if driver:
		driver.visible = false


## The model `vehicle` copies: built once per kind and team, since building one takes a few milliseconds (a whole
## frame's worth at a deploy) and a copy a fraction of that.
static func vehicle_scene(kind: String, team: int) -> PackedScene:
	var key := "vehicle|%s|%d" % [kind, team]
	if not _cache.has(key):
		var built := _build_vehicle(kind, team)
		for n in built.find_children("*", "", true, false):
			n.owner = built  # (what `pack` keeps)
		var scene := PackedScene.new()
		scene.pack(built)
		built.free()
		_cache[key] = scene
	return _cache[key]


## A vehicle's wreck after the original's (vehicle def +352, the helicopter's +356 once it has hit the ground; cels
## 274–278, 412–416, 606): no longer the vehicle but a burn mark (the original draws its 27 px splash as shadow) with
## twisted, burnt pieces lying flat on it and a few bent panels in the team's colour on top. The original gives the
## tank and the jeep the same picture; ours keeps a hint of each (the tank's tracks and gun, the jeep's wheels). The
## ASV leaves track and pod pieces, the helicopter (27 × 54 px, from its nose back) its boom, rotor blades and red
## fin along its length. In the vehicle's own units: draw it `VEHICLE_SCALE` larger, like the vehicle.
static func vehicle_wreck(kind: String, team: int) -> Mesh:
	var key := "wreck|%s|%d" % [kind, team]
	if _cache.has(key):
		return _cache[key]
	var k := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	var paint := TeamPalette.body(team)
	var burnt := _shade(paint, -3.5)
	var metal := Color("414141")
	var heli := kind == "helicopter"
	var half := Vector2(1.7, 3.4) if heli else Vector2(1.7, 1.7)
	var cz := 1.7 if heli else 0.0
	_burn_mark(k, rng, Vector3(0, 0.045, cz), half)
	_debris(k, rng, Vector3(0, 0.03, cz), half * 0.6, 14, [metal, metal.darkened(0.3), burnt, _shade(paint, -1.5)])
	for i in 9:  # twisted frame members (cel 275's dark bars)
		var a := rng.randf() * TAU
		var p := Vector3(rng.randf_range(-0.7, 0.7), 0.04, cz + rng.randf_range(-0.7, 0.7) * half.y / half.x)
		k.box(p, Vector3(rng.randf_range(0.6, 1.3), 0.06, 0.07), metal, _rot_y(a) * _rot_z(rng.randf_range(-0.15, 0.15)))
	for i in 3:  # bent panels in the team's colour, lying on the pieces (cels 277, 415): an L each
		var p := Vector3(rng.randf_range(-0.8, 0.8), 0.1, cz + rng.randf_range(-0.8, 0.8) * half.y / half.x)
		var b := _rot_y(rng.randf() * TAU) * _rot_x(rng.randf_range(-0.25, 0.25))
		k.box(p, Vector3(0.6, 0.05, 0.16), _shade(paint, -1.0), b)
		k.box(p + b * Vector3(0.24, 0, 0.18), Vector3(0.14, 0.05, 0.4), _shade(paint, -1.5), b)
	match kind:
		"tank", "asv":
			for s in [-1.0, 1.0]:  # a track run, thrown
				var b := _rot_y(rng.randf_range(-0.4, 0.4))
				var c := Vector3(s * 0.85, 0.05, rng.randf_range(-0.3, 0.3))
				k.box(c, Vector3(0.34, 0.08, 1.9), DARK, b)
				for i in 3:
					k.cylinder(c + b * Vector3(s * 0.2, 0.02, -0.6 + i * 0.6), 0.16, 0.16, 0.06, 8, Color("939393").darkened(0.3), b * _rot_z(PI / 2))
			if kind == "tank":  # the gun, lying askew
				var g := _rot_y(rng.randf_range(0.5, 1.0))
				k.box(Vector3(0.2, 0.1, -0.2), Vector3(0.22, 0.2, 1.0), burnt.lightened(0.1), g)
				k.box(Vector3(0.2, 0.1, -0.2) + g * Vector3(0, 0, -0.5), Vector3(0.3, 0.28, 0.1), HAZARD.darkened(0.45), g)
			else:  # the pod's frame and a missile
				k.box(Vector3(-0.1, 0.08, 0.3), Vector3(0.9, 0.12, 1.1), metal, _rot_y(0.4) * _rot_x(0.15))
				k.cylinder(Vector3(0.5, 0.08, -0.5), 0.07, 0.07, 0.55, 8, Color("3a65e2").darkened(0.3), _rot_z(PI / 2) * _rot_x(0.6))
		"jeep":
			var tyre := Color(0.13, 0.12, 0.12)
			for p in [Vector3(-0.8, 0.0, -0.6), Vector3(0.7, 0.0, 0.8)]:  # wheels, thrown flat
				k.cylinder(p, 0.3, 0.3, 0.16, 10, tyre, _rot_x(rng.randf_range(-0.2, 0.2)), Color("3d4060").darkened(0.3))
			for i in 3:
				k.box(Vector3(rng.randf_range(-0.6, 0.6), 0.04, rng.randf_range(-0.6, 0.6)), Vector3(0.22, 0.02, 0.16), Color("d4f6ff"), _rot_y(rng.randf() * TAU))  # windscreen
		"helicopter":
			# The slim boom, broken off and lying askew; its tail with the tall swept fin (red top) and the tailplane
			# with an end plate; the engine fairing; a skid tube; the rotor blades bent; glass from the big nose glazing.
			var boom := _rot_x(PI / 2) * _rot_z(0.08)
			k.taper(Vector3(0.12, 0.09, 0.7), Vector2(0.24, 0.2), Vector2(0.1, 0.09), 2.5, burnt, boom)
			k.taper(Vector3(-0.2, 0.06, 3.2), Vector2(0.06, 0.46), Vector2(0.05, 0.26), 0.6, burnt.lightened(0.05), _rot_z(1.35) * _rot_y(0.2), Vector2(0, 0.2))
			k.box(Vector3(-0.78, 0.06, 3.46), Vector3(0.06, 0.1, 0.24), RED.darkened(0.25), _rot_y(0.2))  # fin top
			k.box(Vector3(0.25, 0.06, 2.45), Vector3(0.9, 0.04, 0.2), _shade(paint, -1.2), _rot_y(0.25))  # tailplane
			k.box(Vector3(0.68, 0.1, 2.55), Vector3(0.04, 0.16, 0.18), _shade(paint, -1.5), _rot_y(0.25))  # its end plate
			k.taper(Vector3(-0.35, 0.05, -0.1), Vector2(0.42, 0.9), Vector2(0.28, 0.66), 0.2, metal.darkened(0.2), _rot_y(0.5) * _rot_z(0.25))  # fairing
			k.box(Vector3(0.7, 0.05, -0.6), Vector3(0.08, 0.08, 1.6), Color("6b6b6b").darkened(0.35), _rot_y(-0.35))  # skid
			for i in 2:  # rotor blades, bent
				var b := _rot_y(rng.randf_range(-0.6, 0.6) + i * 1.6)
				var c := Vector3(rng.randf_range(-0.6, 0.6), 0.05, cz + rng.randf_range(-1.0, 1.0))
				k.box(c, Vector3(0.2, 0.04, 2.4), Color("6b6b6b").darkened(0.2), b * _rot_x(0.06))
				k.box(c + b * Vector3(0, 0.01, 1.0), Vector3(0.21, 0.045, 0.14), RED.darkened(0.3), b)
			for i in 7:
				k.box(Vector3(rng.randf_range(-0.7, 0.7), 0.04, rng.randf_range(-1.8, -0.5)), Vector3(0.22, 0.02, 0.16), Color("c9f3ff"), _rot_y(rng.randf() * TAU))  # glass
			for x in [-0.95, 1.05]:
				k.cylinder(Vector3(x, 0.1, -0.4), 0.1, 0.1, 0.6, 8, Color("828282").darkened(0.3), _rot_x(-PI / 2) * _rot_z(rng.randf_range(-0.5, 0.5)))  # rocket pods
	_cache[key] = k.commit()
	return _cache[key]



## How much larger than its shape data the original shows a vehicle in play: measured on its screen against a road
## tile and its own turret (the tank is about ¾ of a tile across). Applied to the root; wheel `radius` metas are
## scaled to match, so they roll at ground speed.
const VEHICLE_SCALE := 1.3


## The vehicles follow the original's shapes (vehicle def +328, 8 px to a world unit), shown `VEHICLE_SCALE` larger,
## in the team's colour on buildings and vehicles (`TeamPalette.body`). Each root carries `deck`: the height of its
## hull top, in the root's own (unscaled) units.
static func _build_vehicle(kind: String, team: int) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	var paint := TeamPalette.body(team)
	match kind:
		"jeep":
			_jeep(root, paint, team)
		"tank":
			_tank(root, paint, team)
		"asv":
			_asv(root, paint, team)
		"helicopter":
			_heli(root, paint, team)
	root.scale = Vector3.ONE * VEHICLE_SCALE
	for w in root.find_children("*", "Node3D", true, false):
		if w.has_meta("radius"):
			w.set_meta("radius", float(w.get_meta("radius")) * VEHICLE_SCALE)
	return root


## Box with a chamfered top edge: the blocky-but-not-raw look of the references. `c` is the box centre; `top` the
## colour of its top (a shade lighter than `col` unless given).
static func _bevel(k: MeshKit, c: Vector3, size: Vector3, col: Color, b: float = 0.08, basis: Basis = Basis.IDENTITY, top: Variant = null) -> void:
	var base := c - basis * Vector3(0, size.y * 0.5, 0)
	k.taper(base, Vector2(size.x, size.z), Vector2(maxf(size.x - b * 2.0, 0.02), maxf(size.z - b * 2.0, 0.02)), size.y, col, basis, Vector2.ZERO, col.lightened(0.07) if top == null else top)


## A hexagonal cross-section across z: `sec` is [z, belly y, roof y, belly half-width, roof half-width, widest
## half-width, its y]. Points: belly left, belly right, widest right, roof right, roof left, widest left.
static func _hex(sec: Array) -> Array[Vector3]:
	var z: float = sec[0]
	return [Vector3(-sec[3], sec[1], z), Vector3(sec[3], sec[1], z), Vector3(sec[5], sec[6], z),
		Vector3(sec[4], sec[2], z), Vector3(-sec[4], sec[2], z), Vector3(-sec[5], sec[6], z)]


static func _centroid(points: Array) -> Vector3:
	var c := Vector3.ZERO
	for p: Vector3 in points:
		c += p
	return c / points.size()


## A body swept through hexagonal sections (`_hex`), front to back. Each segment between two sections takes its
## entry in `paints`, [belly, lower sides, upper sides, top], so a body reads as lit from above whatever the light; the
## end sections are capped in `front` and `back`.
static func _fuselage(k: MeshKit, sections: Array, paints: Array, front: Color, back: Color) -> void:
	var rings: Array = []
	for s: Array in sections:
		rings.append(_hex(s))
	for j in rings.size() - 1:
		var a: Array = rings[j]
		var b: Array = rings[j + 1]
		var mid := (_centroid(a) + _centroid(b)) * 0.5
		var p: Array = paints[j]
		var face: Array = [p[0], p[1], p[2], p[3], p[2], p[1]]
		for f in 6:
			k.quad(a[f], a[(f + 1) % 6], b[(f + 1) % 6], b[f], face[f], mid)
	for e in [0, rings.size() - 1]:
		var r: Array = rings[e]
		var c := _centroid(r)
		var inside := (c + _centroid(rings[1 if e == 0 else e - 1])) * 0.5
		for f in 6:
			k.tri(c, r[f], r[(f + 1) % 6], front if e == 0 else back, inside)


## Camouflage on a `_fuselage` from section `from` back: patches (`blobs`, polygons in (s, z), s the distance round
## the section from the middle of its roof, +x side positive) painted flush on its faces and wrapping over their
## edges; the belly stays plain. Patch `i` is `colors[i % colors.size()]`.
static func _camo(k: MeshKit, sections: Array, from: int, blobs: Array, colors: Array) -> void:
	for j in range(from, sections.size() - 1):
		var a := _hex(sections[j])
		var b := _hex(sections[j + 1])
		var sa := _round_distance(a)
		var sb := _round_distance(b)
		var za := a[0].z
		var zb := b[0].z
		var mid := (_centroid(a) + _centroid(b)) * 0.5
		for f in range(1, 6):
			var g := (f + 1) % 6
			var face := PackedVector2Array([Vector2(sa[f], za), Vector2(sa[g], za), Vector2(sb[g], zb), Vector2(sb[f], zb)])
			var n := (a[g] - a[f]).cross(b[f] - a[f]).normalized()
			if n.dot((a[f] + a[g] + b[f] + b[g]) * 0.25 - mid) < 0.0:
				n = -n
			for i in blobs.size():
				var lift := 0.01 + 0.006 * (i % colors.size())
				for piece: PackedVector2Array in Geometry2D.intersect_polygons(blobs[i], face):
					var pts: Array[Vector3] = []
					for q in piece:
						var v := (q.y - za) / (zb - za)
						var sl := lerpf(sa[f], sb[f], v)
						var sr := lerpf(sa[g], sb[g], v)
						var u := (q.x - sl) / (sr - sl) if absf(sr - sl) > 0.0001 else 0.5
						pts.append(a[f].lerp(a[g], u).lerp(b[f].lerp(b[g], u), v) + n * lift)
					var tris := Geometry2D.triangulate_polygon(piece)
					for t in range(0, tris.size(), 3):
						k.tri(pts[tris[t]], pts[tris[t + 1]], pts[tris[t + 2]], colors[i % colors.size()], mid)


## How far round a `_hex` section each point is from the middle of its roof (+x side positive, the belly the seam).
static func _round_distance(r: Array[Vector3]) -> Array[float]:
	var s: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	s[3] = r[3].x
	s[2] = s[3] + r[3].distance_to(r[2])
	s[1] = s[2] + r[2].distance_to(r[1])
	s[4] = r[4].x
	s[5] = s[4] - r[4].distance_to(r[5])
	s[0] = s[5] - r[5].distance_to(r[0])
	return s


## An irregular patch round `c`, `r` its radii: eight points at jittered distances.
static func _blob(rng: RandomNumberGenerator, c: Vector2, r: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a0 := rng.randf() * TAU
	for v in 8:
		var a := a0 + TAU * v / 8.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * rng.randf_range(0.65, 1.0))
	return pts


## Blocky crew figure (head and shoulders out of a hatch / in a seat), facing −Z. Cap in the team colour.
static func _crew(k: MeshKit, at: Vector3, team: int, s: float = 1.0, arms: bool = false) -> void:
	var uniform := team_color(team).darkened(0.15)
	var skin := Color(0.9, 0.72, 0.55)
	k.box(at + Vector3(0, 0.0, 0) * s, Vector3(0.36, 0.3, 0.22) * s, uniform)  # torso
	k.box(at + Vector3(0, 0.26, 0) * s, Vector3(0.24, 0.24, 0.22) * s, skin)  # head
	k.box(at + Vector3(0, 0.4, 0.01) * s, Vector3(0.27, 0.07, 0.25) * s, uniform.darkened(0.1))  # cap
	k.box(at + Vector3(0, 0.39, -0.14) * s, Vector3(0.24, 0.03, 0.08) * s, uniform.darkened(0.2))  # peak
	for x in [-0.06, 0.06]:
		k.box(at + Vector3(x, 0.28, -0.115) * s, Vector3(0.03, 0.04, 0.01) * s, Color(0.12, 0.1, 0.08))  # eyes
	if arms:
		for x in [-0.21, 0.21]:
			k.box(at + Vector3(x, -0.02, -0.12) * s, Vector3(0.09, 0.09, 0.26) * s, uniform)


## A wheel as its own node, centred on its axle, so the vehicle can spin it about local x. Chunky dark tyre with
## blocky tread and a team-coloured hub. `side` (−1 left, +1 right) lets skid-steer vehicles turn sides apart.
static func _wheel_node(parent: Node3D, pos: Vector3, r: float, w: float, tyre: Color, hub: Color, seg: int = 10, side: float = 1.0) -> Node3D:
	var k := MeshKit.new()
	var axle := Basis(Vector3.FORWARD, PI / 2)
	k.cylinder(Vector3(-w * 0.5, 0, 0), r, r, w, seg, tyre, axle)
	for i in seg:
		var a := TAU * (i + 0.5) / seg
		k.box(Vector3(0, cos(a) * r, sin(a) * r), Vector3(w * 0.9, 0.06, r * 0.34), tyre.darkened(0.3), Basis(Vector3.RIGHT, -a))
	for sx in [-1.0, 1.0]:
		k.cylinder(Vector3(sx * w * 0.5 - (0.04 if sx > 0 else 0.0), 0, 0), r * 0.62, r * 0.62, 0.04, maxi(seg - 2, 6), hub, axle)  # hub
		k.cylinder(Vector3(sx * (w * 0.5 + 0.04) - 0.03, 0, 0), r * 0.25, r * 0.25, 0.06, 6, hub.darkened(0.3), axle)  # cap
		k.box(Vector3(sx * (w * 0.5 + 0.05), 0, 0), Vector3(0.02, r * 0.9, 0.08), hub.darkened(0.25))  # spoke (shows spin)
	var n := k.instance("Wheel")
	n.position = pos
	n.set_meta("radius", r)
	n.set_meta("side", side)
	parent.add_child(n)
	return n


static var _lamp_mat: StandardMaterial3D


## Head/tail lights as a separate glowing mesh.
static func _lamps(root: Node3D, spots: Array) -> void:
	if _lamp_mat == null:
		_lamp_mat = StandardMaterial3D.new()
		_lamp_mat.vertex_color_use_as_albedo = true
		_lamp_mat.vertex_color_is_srgb = true
		_lamp_mat.emission_enabled = true
		_lamp_mat.emission = Color(1.0, 0.9, 0.65)
		_lamp_mat.emission_energy_multiplier = 1.2
	var k := MeshKit.new()
	for spot in spots:
		k.box(spot[0], spot[1], spot[2])
	var mi := k.instance("Lamps")
	mi.material_override = _lamp_mat
	root.add_child(mi)


## Jeep: a low open body on four chunky wheels (12 px across, 24 px long): a hood with a slatted grille and lamps, a
## tub with door cut-outs and dark canvas seats, a windscreen leaning back toward the driver, a roll bar, a spare
## wheel and red tail lamps at the back, a grey bumper close in front, and a whip aerial.
static func _jeep(root: Node3D, paint: Color, team: int) -> void:
	var k := MeshKit.new()
	var top := _shade(paint, 0.9)
	var trim := _shade(paint, -1.5)
	var sill := _shade(paint, -2.2)
	var steel := Color("828282")
	var canvas := Color("3d3b2e")
	k.box(Vector3(0, 0.3, 0.05), Vector3(0.86, 0.1, 2.1), DARK)  # chassis
	# Tub: full height behind the doors and at the cowl, cut down at the doors.
	_bevel(k, Vector3(0, 0.45, 0.72), Vector3(1.12, 0.3, 0.62), paint, 0.05, Basis.IDENTITY, top)
	_bevel(k, Vector3(0, 0.45, -0.02), Vector3(1.12, 0.3, 0.2), paint, 0.05, Basis.IDENTITY, top)
	k.box(Vector3(0, 0.38, 0.27), Vector3(1.12, 0.16, 0.3), paint, Basis.IDENTITY, top)
	k.box(Vector3(0, 0.62, 0.42), Vector3(0.94, 0.03, 1.1), canvas)  # floor
	_bevel(k, Vector3(0, 0.5, -0.56), Vector3(1.0, 0.4, 0.8), paint, 0.06, Basis.IDENTITY, top)  # hood
	k.box(Vector3(0, 0.705, -0.56), Vector3(0.03, 0.01, 0.66), trim)  # hood hinge line
	k.box(Vector3(0, 0.49, -0.97), Vector3(0.86, 0.34, 0.05), trim)  # grille
	for i in 7:
		k.box(Vector3(-0.27 + i * 0.09, 0.49, -1.0), Vector3(0.035, 0.24, 0.03), DARK)
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.59, 0.32, 0.05), Vector3(0.04, 0.06, 1.95), sill)  # sill
		_bevel(k, Vector3(s * 0.6, 0.62, -0.58), Vector3(0.24, 0.06, 0.72), trim, 0.02, Basis.IDENTITY, _shade(trim, 0.8))  # front fender
		_bevel(k, Vector3(s * 0.6, 0.62, 0.7), Vector3(0.24, 0.06, 0.6), trim, 0.02, Basis.IDENTITY, _shade(trim, 0.8))  # rear fender
		k.box(Vector3(s * 0.4, 0.28, -1.03), Vector3(0.06, 0.06, 0.14), steel)  # bumper arms
	k.box(Vector3(0, 0.28, -1.1), Vector3(1.18, 0.1, 0.07), steel, Basis.IDENTITY, steel.lightened(0.15))  # bumper
	# Windscreen leaning back toward the driver.
	var lean := _rot_x(0.3)
	k.box(Vector3(0, 0.95, -0.12), Vector3(1.0, 0.46, 0.05), trim, lean)
	k.box(Vector3(0, 0.95, -0.14), Vector3(0.86, 0.34, 0.05), Color("b4e6f2"), lean)
	# Seats, steering wheel and driver.
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.26, 0.68, 0.3), Vector3(0.34, 0.1, 0.32), canvas)
		k.box(Vector3(s * 0.26, 0.84, 0.47), Vector3(0.34, 0.3, 0.08), canvas)
	k.box(Vector3(0, 0.68, 0.84), Vector3(0.9, 0.1, 0.28), canvas)  # rear bench
	k.cylinder(Vector3(-0.26, 0.84, 0.0), 0.12, 0.12, 0.04, 8, DARK, _rot_x(-1.0))
	# Roll bar over the back of the seats.
	for s in [-1.0, 1.0]:
		_beam(k, Vector3(s * 0.5, 0.6, 0.58), Vector3(s * 0.5, 1.12, 0.62), 0.06, steel)
	_beam(k, Vector3(-0.53, 1.12, 0.62), Vector3(0.53, 1.12, 0.62), 0.06, steel)
	# Back: tailgate, spare wheel, grey bumper, aerial.
	k.box(Vector3(0, 0.45, 1.04), Vector3(1.0, 0.24, 0.04), trim)
	k.cylinder(Vector3(0.18, 0.58, 1.06), 0.27, 0.27, 0.16, 10, Color(0.2, 0.19, 0.2), _rot_x(PI / 2))
	k.cylinder(Vector3(0.18, 0.58, 1.215), 0.15, 0.15, 0.02, 8, Color("5d6070"), _rot_x(PI / 2))
	k.box(Vector3(0, 0.3, 1.09), Vector3(1.0, 0.1, 0.07), steel)
	k.box(Vector3(-0.48, 0.66, 1.0), Vector3(0.06, 0.1, 0.06), DARK)
	k.box(Vector3(-0.48, 1.06, 1.0), Vector3(0.02, 0.8, 0.02), DARK)
	root.add_child(k.instance("Body"))
	var driver := MeshKit.new()  # its own node, hidden while the jeep stands parked (`park`)
	_crew(driver, Vector3(-0.26, 0.88, 0.26), team, 0.7, true)
	root.add_child(driver.instance("Driver"))
	_lamps(root, [
		[Vector3(-0.32, 0.56, -1.0), Vector3(0.13, 0.12, 0.04), Color("bff4ff")], [Vector3(0.32, 0.56, -1.0), Vector3(0.13, 0.12, 0.04), Color("bff4ff")],
		[Vector3(-0.42, 0.5, 1.065), Vector3(0.1, 0.1, 0.03), RED], [Vector3(0.42, 0.5, 1.065), Vector3(0.1, 0.1, 0.03), RED],
	])
	# Wheels, each on an arm that swings it out and flat as the floats fill (`set_floats`); the front pair sit in
	# steering pivots.
	var wheels := Node3D.new()
	wheels.name = "Wheels"
	root.add_child(wheels)
	var tyre := Color(0.2, 0.19, 0.2)
	var hub := Color("5d6070")
	for sx in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "SteerL" if sx < 0 else "SteerR"
		for z: float in [-0.62, 0.68]:
			var arm := Node3D.new()
			arm.position = Vector3(sx * 0.6, 0.3, z)
			arm.set_meta("rest", arm.position)
			wheels.add_child(arm)
			if z < 0.0:
				arm.add_child(pivot)
			_wheel_node(pivot if z < 0.0 else arm, Vector3.ZERO, 0.3, 0.22, tyre, hub, 10, sx)
	var floats := MeshKit.new()
	for c in FLOAT_AT:
		floats.cylinder(Vector3(c.x, 0, c.y), FLOAT_RADIUS, FLOAT_RADIUS * 0.86, 0.16, 12, tyre.lightened(0.04), Basis.IDENTITY, tyre.lightened(0.1))
		floats.cylinder(Vector3(c.x, 0.15, c.y), FLOAT_RADIUS * 0.5, FLOAT_RADIUS * 0.5, 0.03, 10, tyre.darkened(0.35))
	var rings := floats.instance("Floats")
	rings.visible = false
	root.add_child(rings)
	root.set_meta("deck", 0.62)


## The jeep's floats, as the original draws them filling (`sub_4036B0`): the wheels swing out from under the hull until
## they lie flat and draw in again, `dword_447818`'s nine steps of 1/8 a side each: the wheel's top and bottom, [x out,
## z up] px. Over half full the floats show: one square (cel 2074, ±12 px, `dword_4475E0`) with a ring in each corner,
## as large as they are full.
const FLOAT_STEPS := [
	[4.5, 8.0, 4.5, 0.0], [3.75, 7.0, 6.0, 0.0], [3.0, 5.0, 7.5, 0.0], [3.0, 3.0, 8.25, 0.5], [2.25, 2.0, 8.25, 1.0],
	[2.25, 1.0, 8.25, 1.0], [1.5, 1.0, 7.5, 1.0], [1.125, 1.0, 7.125, 1.0], [0.75, 1.0, 6.75, 1.0],
]
const FLOATS_SHOW := 0.5
const FLOAT_RADIUS := 5.0 / 8.0
const FLOAT_AT := [Vector2(-0.875, -0.875), Vector2(0.875, -0.875), Vector2(-0.875, 0.875), Vector2(0.875, 0.875)]


## Shows a jeep's floats `fill` full (0 in, 1 out).
static func set_floats(jeep: Node3D, fill: float) -> void:
	var at := clampf(fill, 0.0, 1.0) * (FLOAT_STEPS.size() - 1)
	var from: Array = FLOAT_STEPS[int(at)]
	var to: Array = FLOAT_STEPS[mini(int(at) + 1, FLOAT_STEPS.size() - 1)]
	var top := Vector2(from[0], from[1]).lerp(Vector2(to[0], to[1]), at - int(at))
	var bottom := Vector2(from[2], from[3]).lerp(Vector2(to[2], to[3]), at - int(at))
	var moved := ((top + bottom) * 0.5 - Vector2(4.5, 4.0)) / 8.0  # from where it stands at rest
	var tilt := atan2(bottom.x - top.x, top.y - bottom.y)
	for arm: Node3D in jeep.get_node("Wheels").get_children():
		var rest: Vector3 = arm.get_meta("rest")
		var out := signf(rest.x)
		arm.position = rest + Vector3(out * moved.x, moved.y, 0)
		arm.rotation.z = out * tilt
	var rings := jeep.get_node("Floats") as Node3D
	rings.visible = fill >= FLOATS_SHOW
	if rings.visible:
		rings.scale = Vector3(fill, fill, fill)


## One track run, `h` tall and `w` wide, centred `x` out from the centre line on side `s` (−1 left, +1 right): a dark
## belt, grey road wheels showing on its outer face, a drive sprocket at the front and an idler at the back, and link
## blocks along the top and bottom (`TrackL` / `TrackR`, run by `Vehicle` between the `top_y` and `bottom_y` meta).
static func _track(k: MeshKit, root: Node3D, s: float, length: float, x: float, wheels: int, h: float, w: float) -> void:
	x *= s
	var r := h * 0.36
	var grey := Color("939393")
	k.box(Vector3(x, h * 0.5, 0), Vector3(w, h * 0.8, length - h * 0.9), DARK)
	k.box(Vector3(x, h * 0.47, -length * 0.5 + h * 0.42), Vector3(w, h * 0.6, h * 0.86), DARK, _rot_x(0.7))
	k.box(Vector3(x, h * 0.47, length * 0.5 - h * 0.42), Vector3(w, h * 0.6, h * 0.86), DARK, _rot_x(-0.7))
	var first := -length * 0.5 + h * 1.1
	var step := (length - h * 2.2) / float(wheels - 1)
	for i in wheels:
		_wheel_node(root, Vector3(x + s * 0.08, r + 0.04, first + i * step), r, w * 0.82, DARK.lightened(0.05), grey, 8, s)
	_wheel_node(root, Vector3(x + s * 0.06, h * 0.58, -length * 0.5 + h * 0.5), r * 0.75, w * 0.8, DARK.lightened(0.05), grey.darkened(0.15), 8, s)  # sprocket
	_wheel_node(root, Vector3(x + s * 0.06, h * 0.58, length * 0.5 - h * 0.5), r * 0.7, w * 0.8, DARK.lightened(0.05), grey.darkened(0.15), 8, s)  # idler
	var links := Node3D.new()
	links.name = "TrackL" if s < 0 else "TrackR"
	links.set_meta("side", s)
	links.set_meta("straight", length - h * 1.2)
	links.set_meta("top_y", h - 0.07)  # under the fender, so the tracks don't show from above
	links.set_meta("bottom_y", 0.03)
	var lk := MeshKit.new()
	lk.box(Vector3.ZERO, Vector3(w + 0.02, 0.04, 0.1), Color(0.13, 0.13, 0.13))
	var link_mesh := lk.commit()
	for i in 16:
		var mi := MeshInstance3D.new()
		mi.mesh = link_mesh
		mi.position = Vector3(x, h - 0.07, 0)
		links.add_child(mi)
	root.add_child(links)


## Tank: a low hull (24 px long, 5 px tall) with a sloped front and back between two tracks, their grey road wheels
## showing, dark fenders over the tracks with stowage boxes and lamps, an engine deck with grilles, and a faceted
## turret (10 × 12 px, 4 px tall) with a commander's cupola, a hatch, a stowage basket and an aerial; its gun is long,
## pale against the deck, with a red band and a yellow muzzle.
static func _tank(root: Node3D, paint: Color, _team: int) -> void:
	var k := MeshKit.new()
	var h := 5.0 * PX
	var length := 24.0 * PX
	var top := _shade(paint, 0.9)
	var side := _shade(paint, -0.6)
	var belly := _shade(paint, -2.0)
	var fender := _shade(paint, -1.4)
	for s in [-1.0, 1.0]:
		_track(k, root, s, length - 0.08, 0.75, 3, h, 0.36)
		_bevel(k, Vector3(s * 0.77, h - 0.02, 0), Vector3(0.5, 0.05, length - 0.36), fender, 0.02, Basis.IDENTITY, _shade(fender, 0.7))  # fender
		k.box(Vector3(s * 0.75, h + 0.02, -length * 0.5 + 0.3), Vector3(0.16, 0.06, 0.16), Color("828282"))  # lamp housing
		for z in [0.35, 0.85]:
			_bevel(k, Vector3(s * 0.8, h + 0.08, z), Vector3(0.3, 0.16, 0.4), _shade(paint, -0.9), 0.03, Basis.IDENTITY, _shade(paint, 0.2))  # stowage boxes
	# Hull: sloped front plate, deck, sloped back plate.
	var hull := [
		[-1.44, 0.14, 0.32, 0.55, 0.52, 0.57, 0.22],
		[-1.0, 0.06, h, 0.55, 0.52, 0.57, 0.3],
		[1.2, 0.06, h, 0.55, 0.52, 0.57, 0.3],
		[1.42, 0.18, 0.5, 0.55, 0.52, 0.57, 0.3],
	]
	_fuselage(k, hull, [[belly, side, side, _shade(paint, 0.4)], [belly, side, side, top], [belly, side, side, side]], side, side)
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.3, 0.3, -1.25), Vector3(0.14, 0.07, 0.03), DARK, _rot_x(-0.95))  # vision slits
		k.box(Vector3(s * 0.32, 0.18, -1.47), Vector3(0.12, 0.08, 0.06), DARK)  # tow hooks
	for i in 4:  # engine grilles
		k.box(Vector3(0, h + 0.01, 0.8 + i * 0.12), Vector3(0.7, 0.02, 0.05), DARK)
	k.box(Vector3(0, h + 0.005, -0.05), Vector3(0.95, 0.02, 0.95), side)  # turret ring
	root.add_child(k.instance("Hull"))
	_lamps(root, [
		[Vector3(-0.75, h + 0.04, -length * 0.5 + 0.21), Vector3(0.1, 0.06, 0.02), LAMP], [Vector3(0.75, h + 0.04, -length * 0.5 + 0.21), Vector3(0.1, 0.06, 0.02), LAMP],
		[Vector3(-0.75, h - 0.02, length * 0.5 - 0.15), Vector3(0.1, 0.05, 0.02), RED], [Vector3(0.75, h - 0.02, length * 0.5 - 0.15), Vector3(0.1, 0.05, 0.02), RED],
	])
	var turret := Node3D.new()
	turret.name = "Turret"
	turret.position = Vector3(0, h, 0)
	var t := MeshKit.new()
	# Faceted turret: low pointed front, flat sides, an overhanging bustle at the back.
	var shell := [
		[-0.78, 0.06, 0.26, 0.34, 0.28, 0.4, 0.15],
		[-0.48, 0.0, 0.5, 0.56, 0.46, 0.6, 0.22],
		[0.45, 0.0, 0.5, 0.56, 0.46, 0.6, 0.22],
		[0.8, 0.07, 0.46, 0.46, 0.4, 0.5, 0.24],
	]
	var lower := _shade(paint, -0.7)
	var tt := _shade(paint, 1.0)
	_fuselage(t, shell, [[belly, lower, paint, _shade(paint, 0.5)], [belly, lower, paint, tt], [belly, lower, paint, tt]], lower, lower)
	# Commander's cupola with a hatch and a machine gun, the loader's hatch, vents.
	t.cylinder(Vector3(0.24, 0.5, 0.18), 0.17, 0.15, 0.09, 8, _shade(paint, -0.3), Basis.IDENTITY, _shade(paint, 0.6))
	t.cylinder(Vector3(0.24, 0.59, 0.18), 0.11, 0.11, 0.02, 8, _shade(paint, -1.5))
	t.box(Vector3(0.24, 0.62, -0.06), Vector3(0.04, 0.04, 0.34), DARK)
	t.box(Vector3(-0.22, 0.51, 0.22), Vector3(0.28, 0.03, 0.3), _shade(paint, -1.2))
	for x in [-0.25, -0.1]:
		t.box(Vector3(x, 0.51, -0.24), Vector3(0.08, 0.03, 0.14), DARK)
	# Stowage basket on the bustle and the aerial.
	t.box(Vector3(0, 0.3, 0.92), Vector3(0.9, 0.26, 0.2), Color("3b3b38"))
	t.box(Vector3(0, 0.44, 0.92), Vector3(0.84, 0.03, 0.16), Color("5c5a4a"))
	t.box(Vector3(-0.38, 0.85, 0.62), Vector3(0.02, 0.7, 0.02), DARK)
	turret.add_child(t.instance("TurretMesh"))
	# The gun, from the turret's front: it reaches past the hull, a lighter shade than the deck so it reads from above.
	var barrel := Node3D.new()
	barrel.name = "Barrel"
	barrel.position = Vector3(0, 2.6 * PX, -0.7)
	var bk := MeshKit.new()
	var tube := _shade(paint, 1.2)
	_bevel(bk, Vector3(0, 0, 0.0), Vector3(0.5, 0.3, 0.24), _shade(paint, -0.5), 0.03)  # mantlet
	bk.taper(Vector3(0, 0, -0.1), Vector2(0.24, 0.22), Vector2(0.2, 0.18), 1.0, tube, _rot_x(-PI / 2), Vector2.ZERO, tube.lightened(0.1))  # tube
	bk.box(Vector3(0, 0, -0.5), Vector3(0.3, 0.27, 0.22), tube.darkened(0.08), Basis.IDENTITY, tube.lightened(0.06))  # fume extractor
	bk.box(Vector3(0, 0, -0.94), Vector3(0.25, 0.23, 0.12), RED)
	bk.box(Vector3(0, 0, -1.16), Vector3(0.34, 0.32, 0.1), HAZARD)  # muzzle
	bk.box(Vector3(0, 0, -1.215), Vector3(0.14, 0.14, 0.02), DARK)  # bore
	barrel.add_child(bk.instance("BarrelMesh"))
	var muzzle := Marker3D.new()  # where a shell's model leaves the gun (`Vehicle._fire`)
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0, -1.22)
	barrel.add_child(muzzle)
	turret.add_child(barrel)
	root.add_child(turret)
	root.set_meta("deck", h)


## ASV: a tall armoured cab (9 px across, 10 px tall) between two tracks under dark guards, its sloped front a dark
## windscreen over a lower plate with lamps, windows and hatches down its sides, ladders at the back, two hatches,
## grab rails and an aerial on the roof, and behind them the missile pod, a flat box 7.5 px across lying on the roof
## that tilts up from its back to fire, three blue missiles in its front.
static func _asv(root: Node3D, paint: Color, _team: int) -> void:
	var k := MeshKit.new()
	var th := 5.0 * PX
	var length := 24.0 * PX
	var top := _shade(paint, 0.9)
	var guard := _shade(paint, -1.4)
	var steel := Color("828282")
	for s in [-1.0, 1.0]:
		_track(k, root, s, length - 0.08, 0.75, 3, th, 0.36)
		_bevel(k, Vector3(s * 0.75, th - 0.02, 0.05), Vector3(0.44, 0.05, length - 0.5), guard, 0.02, Basis.IDENTITY, _shade(guard, 0.7))  # track guard
		k.box(Vector3(s * 0.8, th + 0.04, -0.9), Vector3(0.22, 0.06, 0.24), _shade(paint, -0.8), Basis.IDENTITY, _shade(paint, 0.1))  # guard locker
	k.cylinder(Vector3(0.82, th + 0.08, 0.6), 0.06, 0.06, 0.75, 6, steel, _rot_x(-PI / 2))  # exhaust pipe
	# The box, its side profile swept across (z, height): lower plate, windscreen, roof, back; the roof lighter, the
	# lower plate darker.
	var glass := Color("161c40")
	k.xf = Transform3D(_rot_y(-PI / 2), Vector3.ZERO)
	_extrude(k, [Vector2(-1.22, 0.06), Vector2(1.41, 0.06), Vector2(1.41, 1.25), Vector2(-1.03, 1.25), Vector2(-1.41, 0.625)], -0.5625, 0.5625, paint, _shade(paint, -0.6),
		[_shade(paint, -2.0), _shade(paint, -0.4), top, paint, _shade(paint, -1.0)])
	_on_pitch(k, Vector2(-1.41, 0.625), Vector2(-1.03, 1.25), 0.42, 0.88, -0.36, 0.36, 0.03, glass)  # windscreen
	_on_pitch(k, Vector2(-1.41, 0.625), Vector2(-1.03, 1.25), 0.88, 0.94, -0.42, 0.42, 0.05, _shade(paint, -1.6))  # its visor
	for z in [-0.3, 0.3]:
		_on_pitch(k, Vector2(-1.41, 0.625), Vector2(-1.03, 1.25), 0.1, 0.22, z - 0.07, z + 0.07, 0.04, _shade(paint, -2.0))  # lamps below it
	k.xf = Transform3D.IDENTITY
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.57, 0.95, -0.75), Vector3(0.03, 0.26, 0.38), glass)  # cab windows
		for z in [0.15, 0.6]:
			k.box(Vector3(s * 0.575, 0.9, z), Vector3(0.03, 0.28, 0.3), _shade(paint, -1.2))  # side hatches
			k.box(Vector3(s * 0.59, 0.9, z), Vector3(0.02, 0.06, 0.06), steel)
		k.box(Vector3(s * 0.25, 0.3, -1.33), Vector3(0.14, 0.08, 0.04), DARK)  # tow hooks
		k.box(Vector3(s * 0.25, 0.85, 1.42), Vector3(0.12, 0.5, 0.04), steel)  # ladders
		for i in 3:
			k.box(Vector3(s * 0.25, 0.68 + i * 0.16, 1.45), Vector3(0.14, 0.03, 0.03), DARK)
		_beam(k, Vector3(s * 0.5, 1.29, -0.98), Vector3(s * 0.5, 1.29, -0.5), 0.04, steel)  # roof grab rails
	for x in [-0.25, 0.2]:
		k.box(Vector3(x, 1.265, -0.72), Vector3(0.32, 0.03, 0.3), _shade(paint, -1.0))  # roof hatches
		k.box(Vector3(x, 1.285, -0.72), Vector3(0.12, 0.03, 0.1), _shade(paint, 0.6))
	k.box(Vector3(-0.45, 1.6, 1.25), Vector3(0.02, 0.7, 0.02), DARK)  # aerial
	k.box(Vector3(-0.45, 1.27, 1.25), Vector3(0.08, 0.05, 0.08), DARK)
	root.add_child(k.instance("Hull"))
	_lamps(root, [
		[Vector3(-0.38, 0.42, -1.3), Vector3(0.12, 0.07, 0.02), LAMP], [Vector3(0.38, 0.42, -1.3), Vector3(0.12, 0.07, 0.02), LAMP],
		[Vector3(-0.45, 0.4, 1.42), Vector3(0.1, 0.06, 0.02), RED], [Vector3(0.45, 0.4, 1.42), Vector3(0.1, 0.06, 0.02), RED],
	])
	# The pod turns about its back (6 px behind the middle, 12 px up) to raise its front.
	var turret := Node3D.new()
	turret.name = "Turret"
	turret.position = Vector3(0, 1.25, 7.5 * PX)
	root.add_child(turret)
	var launcher := Node3D.new()
	launcher.name = "Launcher"
	turret.add_child(launcher)
	var l := MeshKit.new()
	var pod_len := ASV_TUBE_LENGTH
	var pod := _shade(paint, -0.6)
	_bevel(l, Vector3(0, 0.12, -pod_len * 0.5), Vector3(0.94, 0.24, pod_len), pod, 0.04, Basis.IDENTITY, _shade(paint, 0.5))  # pod
	for z in [-0.85, -0.4]:
		l.box(Vector3(0, 0.245, z), Vector3(0.7, 0.02, 0.3), _shade(paint, -1.2))  # panels
	l.box(Vector3(0, 0.12, -pod_len - 0.01), Vector3(0.88, 0.2, 0.02), DARK)  # pod face
	var mouths: Array[Vector3] = []
	for i in 3:
		var p := Vector3(-0.27 + i * 0.27, 0.12, -pod_len - 0.01)
		l.cylinder(p, 0.075, 0.075, 0.03, 8, Color("3a65e2"), _rot_x(-PI / 2))
		l.cylinder(p + Vector3(0, 0, -0.03), 0.075, 0.0, 0.16, 8, Color("3f9bd9"), _rot_x(-PI / 2))  # blue missile noses
		mouths.append(p + Vector3(0, 0, -0.1))
	launcher.add_child(l.instance("LauncherMesh"))
	# Tube mouths, fired in turn: where a missile's model starts (`Vehicle._fire`); each marker's +z runs back along
	# its tube, whose rear end (ASV_TUBE_LENGTH back) is where the back-blast comes out.
	for i in mouths.size():
		var m := Marker3D.new()
		m.name = "Tube%d" % i
		m.position = mouths[i]
		launcher.add_child(m)
	root.set_meta("deck", 1.25)


## The main rotor at `height` (before the skid lift) and `z` along the body (forward is −z): a hub, `reach`-long
## blades with red tips ("Blade0", "Blade1", …, each its own node so it can swing round the hub: `set_rotor_unfold`),
## and the motion-blur disc the vehicle fades in with rotor speed. Built unfolded. Each blade sits a blade's
## thickness above the one before, so folded they lie stacked rather than in each other.
static func _heli_rotor(root: Node3D, height: float, reach: float, blades: int = 2, z: float = 0.0) -> void:
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	rotor.position = Vector3(0, height, z)
	var hub := MeshKit.new()
	hub.cylinder(Vector3(0, -0.04, 0), 0.16, 0.12, 0.1, 8, Color("4b4b4b"))
	rotor.add_child(hub.instance("Hub"))
	var r := MeshKit.new()  # one blade, forward from the hub
	r.box(Vector3(0, 0, -reach * 0.5), Vector3(0.22, 0.05, reach), Color("5a5a5a"), Basis.IDENTITY, Color("707070"))
	r.box(Vector3(0, 0, -(reach - 0.2)), Vector3(0.23, 0.06, 0.4), RED)
	var blade := r.commit()
	for i in blades:
		var b := MeshInstance3D.new()
		b.name = "Blade%d" % i
		b.mesh = blade
		b.position.y = i * 0.055
		b.rotation.y = _blade_angle(i, blades, 1.0)
		rotor.add_child(b)
	var disc := MeshInstance3D.new()
	disc.name = "Blur"
	var dm := CylinderMesh.new()
	dm.top_radius = reach
	dm.bottom_radius = reach
	dm.height = 0.02
	dm.radial_segments = 16
	var dmat := StandardMaterial3D.new()
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.1, 0.1, 0.1, 0.0)
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.material = dmat
	disc.mesh = dm
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rotor.add_child(disc)
	root.add_child(rotor)


## Folds or unfolds a helicopter's main rotor (`rotor`, the model's "Rotor" node), 0 folded to 1 spread. Folded, the
## blades lie stacked forward over the nose; unfolding, the first stays put and the others swing round the hub,
## clockwise seen from above, to their places. The original folds the same way: while it unfolds (`sub_41D320`, state
## +88 from 0 to 0x10000) `sub_403B10` draws its one-blade part (`0x448360`, 25.5 px forward of the hub) twice, at
## the hull's heading and at heading + half a turn × the fraction.
static func set_rotor_unfold(rotor: Node3D, unfold: float) -> void:
	var blades := 0
	while rotor.get_node_or_null("Blade%d" % blades):
		blades += 1
	for i in blades:
		(rotor.get_node("Blade%d" % i) as Node3D).rotation.y = _blade_angle(i, blades, unfold)


## Blade `i` of `count` round the hub, `unfold` of the way out from forward (Godot's +y turn is anticlockwise).
static func _blade_angle(i: int, count: int, unfold: float) -> float:
	return -TAU * i / count * clampf(unfold, 0.0, 1.0)


## The tail rotor (two blades, red tips) at `pos`, on the left of the fin.
static func _heli_tail_rotor(root: Node3D, pos: Vector3, span: float = 0.7) -> void:
	var tail := Node3D.new()
	tail.name = "TailRotor"
	tail.position = pos
	var tr := MeshKit.new()
	for i in 2:
		tr.box(Vector3.ZERO, Vector3(0.03, span, 0.1), Color("5a5a5a"), _rot_x(PI / 2 * i))
		for e in [-1.0, 1.0]:
			tr.box(Vector3(0, span * 0.43 * e, 0).rotated(Vector3.RIGHT, PI / 2 * i), Vector3(0.04, 0.1, 0.11), RED, _rot_x(PI / 2 * i))
	tail.add_child(tr.instance("TailBlades"))
	root.add_child(tail)


## Rocket-pod markers: where a missile's back-blast comes out, left and right.
static func _heli_racks(root: Node3D, x: float, y: float, z: float) -> void:
	for s in [-1.0, 1.0]:
		var rack := Marker3D.new()
		rack.name = "RackL" if s < 0 else "RackR"
		rack.position = Vector3(s * x, y, z)
		root.add_child(rack)


## Lifts everything built so far by `lift` and stands it on skids `half_width` out, from `front` to `back` (z).
static func _heli_skids(root: Node3D, lift: float, half_width: float, front: float, back: float, steel: Color) -> void:
	for c in root.get_children():
		(c as Node3D).position.y += lift
	var sk := MeshKit.new()
	var length := back - front
	for s in [-1.0, 1.0]:
		sk.box(Vector3(s * half_width, 0.045, (front + back) * 0.5), Vector3(0.08, 0.08, length), steel, Basis.IDENTITY, Color("8a8a8a"))
		sk.box(Vector3(s * half_width, 0.08, front - 0.02), Vector3(0.08, 0.08, 0.18), steel, _rot_x(-0.6))  # upturned toe
		for z in [front + length * 0.22, front + length * 0.78]:
			sk.box(Vector3(s * (half_width - 0.08), lift * 0.5 + 0.05, z), Vector3(0.06, lift + 0.08, 0.07), steel, _rot_z(s * 0.35))
	root.add_child(sk.instance("Skids"))


## Helicopter: a light observation helicopter, our own design. A rounded nose glazed down to the chin and back along the upper sides to the
## door frame, rear cabin windows, the underside sweeping up from the cabin into a high, slender boom, a streamlined
## engine fairing on the roof with an exhaust stack and a tall mast, a tailplane with end plates halfway down the boom,
## a tall swept fin with a small one below and the tail rotor at its top, the classic's stub wings with two pods a side.
static func _heli(root: Node3D, paint: Color, _team: int) -> void:
	var k := MeshKit.new()
	var top := _shade(paint, 0.9)
	var belly := _shade(paint, -1.8)
	var frame := _shade(paint, -2.2)
	var glass := Color("5a9cb0")
	var glass_top := Color("8fcadb")
	var window := Color("2a3a44")
	var steel := Color("6b6b6b")
	var cowl := _shade(paint, -0.5)
	# Body sections nose to tail [z, belly y, roof y, belly half-width, roof half-width, widest half-width, its y].
	var body := [
		[-1.85, 0.30, 0.44, 0.08, 0.06, 0.12, 0.36],
		[-1.62, 0.10, 0.70, 0.20, 0.14, 0.27, 0.38],
		[-1.25, 0.03, 0.92, 0.31, 0.23, 0.39, 0.45],
		[-0.80, 0.02, 1.00, 0.34, 0.26, 0.42, 0.49],
		[-0.15, 0.04, 1.00, 0.34, 0.26, 0.42, 0.50],
		[0.30, 0.24, 0.98, 0.27, 0.23, 0.33, 0.60],
		[0.80, 0.58, 0.90, 0.11, 0.10, 0.13, 0.74],
		[3.25, 0.68, 0.80, 0.05, 0.045, 0.06, 0.74],
	]
	var hull := [belly, paint, paint, top]
	_fuselage(k, body, [[belly, glass, glass, glass_top], [belly, glass, glass, glass_top], [belly, paint, glass, top], hull, hull, hull, hull], glass, paint)
	# Frames: round the windscreen's back edge, and the door frame behind the side glazing.
	for j in [2, 3]:
		var ring := _hex(body[j])
		for f in ([2, 3, 4] if j == 2 else [1, 2, 4, 5]):
			_beam(k, ring[f] * Vector3(1.04, 1.0, 1.0) + Vector3(0, 0.012, 0), ring[(f + 1) % 6] * Vector3(1.04, 1.0, 1.0) + Vector3(0, 0.012, 0), 0.045, frame)
	# Rear cabin windows, flush on each side.
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.415, 0.66, -0.48), Vector3(0.02, 0.24, 0.46), window)
		k.box(Vector3(s * 0.418, 0.4, -0.15), Vector3(0.02, 0.5, 0.035), frame)  # back edge of the door
	# Engine fairing on the roof: a streamlined hump, intakes on its sides, an exhaust stack at its back.
	k.taper(Vector3(0, 0.98, -0.25), Vector2(0.44, 1.05), Vector2(0.3, 0.8), 0.24, cowl, Basis.IDENTITY, Vector2(0, 0.12), _shade(cowl, 0.9))
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.2, 1.1, -0.45), Vector3(0.03, 0.1, 0.22), DARK)  # intake
	k.cylinder(Vector3(0, 1.16, 0.28), 0.07, 0.08, 0.22, 6, Color("4b4b4b"), _rot_x(PI / 2 - 0.5), DARK)  # exhaust
	# Tall mast from the fairing to the hub.
	k.cylinder(Vector3(0, 1.2, HELI_ROTOR_Z), 0.12, 0.1, 0.06, 8, _shade(cowl, -0.6))  # collar
	k.cylinder(Vector3(0, 1.24, HELI_ROTOR_Z), 0.055, 0.05, 0.3, 6, steel)  # shaft
	# Tailplane halfway down the boom with small end plates; tall swept fin, a small fin below.
	k.box(Vector3(0, 0.75, 2.35), Vector3(1.0, 0.04, 0.22), paint, Basis.IDENTITY, top)
	for s in [-1.0, 1.0]:
		k.taper(Vector3(s * 0.5, 0.66, 2.36), Vector2(0.03, 0.22), Vector2(0.03, 0.16), 0.2, paint, Basis.IDENTITY, Vector2(0, 0.04), top)
		k.box(Vector3(s * 0.5, 0.86, 2.4), Vector3(0.035, 0.03, 0.17), RED)
	k.taper(Vector3(0, 0.78, 3.0), Vector2(0.06, 0.48), Vector2(0.05, 0.26), 0.62, paint, Basis.IDENTITY, Vector2(0, 0.24), top)
	k.taper(Vector3(0, 1.4, 3.24), Vector2(0.05, 0.26), Vector2(0.045, 0.2), 0.1, RED, Basis.IDENTITY, Vector2(0, 0.03))
	k.taper(Vector3(0, 0.7, 3.06), Vector2(0.05, 0.34), Vector2(0.04, 0.18), 0.3, paint, _rot_x(PI), Vector2(0, -0.1))
	# The classic's stub wings, two rocket pods a side; a gun under the chin.
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.74, 0.38, -0.45), Vector3(0.8, 0.06, 0.42), cowl, _rot_z(s * -0.06), _shade(cowl, 0.9))
		for x in [0.9, 1.17]:
			var px: float = s * x
			k.cylinder(Vector3(px, 0.24, -0.2), 0.1, 0.1, 0.7, 8, Color("828282"), _rot_x(-PI / 2), DARK)
			k.cylinder(Vector3(px, 0.24, -0.73), 0.105, 0.105, 0.1, 8, RED, _rot_x(-PI / 2))
			k.cylinder(Vector3(px, 0.24, -0.89), 0.1, 0.05, 0.08, 8, HAZARD, _rot_x(-PI / 2))
			k.box(Vector3(px, 0.32, -0.45), Vector3(0.04, 0.08, 0.2), steel)  # pylon
	k.cylinder(Vector3(0, 0.02, -1.4), 0.09, 0.08, 0.08, 8, frame)
	k.box(Vector3(0, -0.01, -1.6), Vector3(0.05, 0.05, 0.36), DARK)
	root.add_child(k.instance("Body"))
	_heli_racks(root, 1.03, 0.24, -0.2)
	_heli_rotor(root, 1.58, 26.0 * PX, 2, HELI_ROTOR_Z)
	_heli_tail_rotor(root, Vector3(-0.09, 1.14, 3.22), 0.65)
	_heli_skids(root, 0.26, 0.5, -1.45, 0.55, steel)
	root.set_meta("deck", 1.0 + 0.26)


## Where the helicopter's rotor stands along its body (forward is −z): over the front of the cabin.
const HELI_ROTOR_Z := -0.42


# ── props ─────────────────────────────────────────────────────────────────────


## Mesh for a cell's shape in a damage stage (0 intact, 1 damaged, 2 destroyed), cached per key. Null = nothing drawn.
static func prop_mesh(tile: Dictionary, stage: int, col: int, row: int, ends: int = 0) -> Mesh:
	var shape = tile.get("shape")
	var item = tile.get("item")
	if shape == null and item == null:
		return null
	var team := int(tile.get("team")) if tile.get("team") != null else int(tile.get("owner")) if tile.get("owner") != null else 0
	var variant := (col * 7 + row * 13) % 4
	var key := "%s|%s|%d|%d|%d|%d" % [shape, item, stage, team, variant, ends]
	if _cache.has(key):
		return _cache[key]
	var k := MeshKit.new()
	# The scenery's snow lies on what stands, not on what has just been blown up, nor on the bunker's pad, whose
	# hazard stripes say where home is (`Scenery.use` drops these meshes when the scenery changes).
	k.snow = Scenery.number("snow") if stage != 2 and item != "bunker" else 0.0
	k.snow_color = Scenery.color("snow_color")
	_build_prop(k, str(shape) if shape != null else "", str(item) if item != null else "", stage, team, variant, tile, ends)
	var mesh := k.commit()
	_cache[key] = mesh
	return mesh


static func _height(tile: Dictionary, fallback: float) -> float:
	var top = tile.get("topPx")
	return fallback if top == null else float(top) / 8.0


static func _build_prop(k: MeshKit, shape: String, item: String, stage: int, team: int, variant: int, tile: Dictionary, ends: int = 0) -> void:
	var paint := team_color(team)
	var destroyed := stage == 2
	var damaged := stage == 1
	if item == "bunker":
		_bunker_pad(k, paint)
		return
	if shape.begins_with("BNO_PALM") or (item == "palm" and shape == ""):
		tree(k, variant, destroyed, _height(tile, 2.6), shape == "BNO_PALM_2S")
		return
	if shape == "BNO_TREE_S":
		_tree(k, variant, destroyed)
		return
	if shape == "BNO_CACTUS":
		if Scenery.text("tree") == "pine":
			_bush(k, variant, destroyed, true)  # no cactus where firs grow: a low bush, which crushes the same
		elif not destroyed:
			_cactus(k, variant)
		return
	if item == "bush":
		_bush(k, variant, destroyed, shape == "BNO_BUSH_2S")
		return
	if item == "rock":
		_rocks(k, variant, shape.ends_with("T"))
		return
	if item == "bed":
		_planter(k, shape, variant, destroyed)
		return
	if item == "road" or shape.begins_with("BNO_BRIGE"):
		return
	if destroyed and item == "buildingTent":
		_tent_wreck(k, _shade(TeamPalette.body(team), -3.0), shape.ends_with("_V"), variant)
		return
	if destroyed:
		_wreckage(k, item, shape, variant, TeamPalette.body(team))
		return
	var h := _height(tile, 2.0)
	if damaged:
		var dh = tile.get("damagedTopPx")
		h = float(dh) / 8.0 if dh != null else h * 0.6
	var brick := TeamPalette.body(team)
	match item:
		"wall":
			_wall(k, shape.ends_with("_H"), h, paint, damaged, variant, ends)
		"gate":
			_gate(k, shape.ends_with("_H"), h, paint)
		"turret":
			_gun_tower(k, brick, damaged, shape == "BNO_LARGE_TOWER")
		"flagBuilding":
			_flag_building(k, h, paint, damaged)
		"fuelDepot":
			_fuel_depot(k, paint, shape)
		"ammoDepot":
			_ammo_depot(k, brick)
		"buildingTent":
			_tent(k, brick, shape.ends_with("_V"))
		"buildingGuardTower":
			if WATCH_TOWER_AT.has(shape):
				var at: Vector2 = WATCH_TOWER_AT[shape]
				_watch_tower(k, brick, Vector3(at.x, 0, at.y) * PX)
			else:
				_prison(k, brick, damaged)
		_:
			if shape.begins_with("BNO_FACT"):
				_factory(k, brick, shape, damaged)
			elif shape.begins_with("BNO_BNKR"):
				_barracks(k, brick, shape, damaged)
			elif shape == "BNO_OUTPOST":
				_outpost(k, brick, damaged)
			elif shape.begins_with("BNO_HOSP"):
				_hospital(k, brick, shape, damaged)
			else:
				_house(k, brick, shape, damaged)  # BNO_BLDG_*, and painted building tiles with no shape
	if damaged and not item in ["wall", "gate", "turret", "flagBuilding"]:  # those have their own damaged shapes
		_damage_marks(k, shape, variant)


# ── nature ────────────────────────────────────────────────────────────────────


## Which way a shot palm falls (a pivot yaw: the top swings to (sin, 0, cos)): along the trunk its destroyed model leaves
## lying, so the falling palm lands where the wreck will be (`TerrainView._topple`).
static func palm_fall_yaw(col: int, row: int) -> float:
	var a := _palm_log_yaw((col * 7 + row * 13) % 4)  # the variant, as `prop_mesh` picks it
	return atan2(cos(a), -sin(a))  # `_log` lays it along (cos a, 0, −sin a)


static func _palm_log_yaw(variant: int) -> float:
	return variant * 1.6 - 0.35


## What stands where the map has a palm, in the scenery in use (`Scenery`): a palm or a pine, `h` tall, two from one
## foot when `double`; `destroyed`: what is left of it on the ground. The map's tile, what it blocks and how it falls
## are the palm's in every scenery.
static func tree(k: MeshKit, variant: int, destroyed: bool, h: float, double: bool = false) -> void:
	if Scenery.text("tree") == "pine":
		_pine(k, variant, destroyed, h, double)
	else:
		_palm(k, variant, destroyed, h, double)


## A fir in the pine's blocky build (`_tree`): a square trunk and four shrinking tiers, each turned a little, as tall
## as the palm it stands in for; `double` is two smaller ones side by side. Felled: the stump, the trunk lying where
## the palm's would (`_palm_log_yaw`), its tiers flat along it.
static func _pine(k: MeshKit, variant: int, destroyed: bool, h: float, double: bool = false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 13 + 5
	var trunk := WOOD.darkened(0.12)
	var green := Scenery.color("pine")
	if destroyed:
		var a := _palm_log_yaw(variant)
		k.xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.8), Vector3.ZERO)  # stays inside its cell
		_bevel(k, Vector3(0, 0.2, 0), Vector3(0.42, 0.4, 0.42), trunk, 0.03)
		_splinters(k, Vector3(0, 0.4, 0), 0.42, rng)
		var from := Vector3(0.35, 0.18, 0.15)
		var lying := _rot_y(a) * _rot_z(-PI / 2)
		_log(k, from, a, 2.1, 0.17, 0.08, 5, trunk)
		_splinters(k, from, 0.36, rng, _rot_y(a) * _rot_z(PI / 2))
		for i in 4:
			var w := (1.5 - i * 0.3) * (0.75 if double else 1.0)
			var at := from + lying * Vector3(0, 0.55 + i * 0.42, 0) + Vector3(0, 0.05, 0)
			_bevel(k, at, Vector3(w, 0.36, w * 0.5), green.lightened(i * 0.04 + rng.randf_range(-0.04, 0.04)), 0.08, lying * _rot_y(i * 0.3))
		k.xf = Transform3D.IDENTITY
		return
	var count := 2 if double else 1
	for j in count:
		var s := (h / 2.9) * (1.0 if not double else 0.78 - j * 0.1)
		var at := Vector3.ZERO if not double else _rot_y(variant * 1.7 + 0.4 + PI * j) * Vector3(0.5, 0, 0)
		var turn := variant * 0.4 + j * 0.9
		_bevel(k, at + Vector3(0, 0.35 * s, 0), Vector3(0.3, 0.7, 0.3) * s, trunk, 0.04)
		for i in 4:
			var w := (1.8 - i * 0.4) * s
			_bevel(k, at + Vector3(0, (0.75 + i * 0.5) * s, 0), Vector3(w, 0.52 * s, w), green.lightened(i * 0.05), 0.12 * s, _rot_y(turn + i * 0.35))
		_bevel(k, at + Vector3(0, 2.8 * s, 0), Vector3(0.3, 0.34, 0.3) * s, green.lightened(0.2), 0.05)


## A palm: one curved ringed trunk under a crown of drooping fronds, or (`double`, the original's BNO_PALM_2S, which
## falls to BNO_DEST_TREE_D) a short trunk that forks into two, each with a smaller crown. Destroyed: the stump and
## the trunk (or both trunks) lying beside it with the crown flat on the sand.
static func _palm(k: MeshKit, variant: int, destroyed: bool, h: float, double: bool = false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 13 + 5
	var trunk := WOOD.lightened(0.08)
	if destroyed:
		# Snapped: a splintered stump, the trunk lying beside it, the crown flat on the sand with burnt tips.
		var a := _palm_log_yaw(variant)
		k.xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.8), Vector3.ZERO)  # stays inside its cell
		_bevel(k, Vector3(0, 0.24, 0), Vector3(0.5, 0.48, 0.5), trunk, 0.03)
		_splinters(k, Vector3(0, 0.46, 0), 0.5, rng)
		var from := Vector3(0.35, 0.2, 0.15)
		if double:
			# The two trunks lying in a V from the fork, each with its own crown.
			for j in 2:
				var aj := a + j * 0.95
				var fj := from + _rot_y(aj) * Vector3(0, 0, 0.12 * (j * 2 - 1))
				var endj := _log(k, fj, aj, 1.55 - j * 0.25, 0.16, 0.1, 4, trunk)
				_ground_crown(k, endj + _rot_y(aj) * Vector3(0.2, -0.06, 0), 6, rng, 0.3, 0.75)
			_splinters(k, from, 0.4, rng, _rot_y(a) * _rot_z(PI / 2))
		else:
			var end := _log(k, from, a, 2.0, 0.2, 0.13, 5, trunk)
			_splinters(k, from, 0.4, rng, _rot_y(a) * _rot_z(PI / 2))
			_ground_crown(k, end + _rot_y(a) * Vector3(0.25, -0.06, 0), 7, rng, 0.3)
		k.xf = Transform3D.IDENTITY
		return
	var dir := _rot_y(variant * 1.7 + 0.4)
	var step := 0.05 + variant * 0.012
	if not double:
		_palm_crown(k, _palm_trunk(k, Vector3.ZERO, dir, 0.0, step, h, 6, 0.24, 0.13, trunk), rng, 7, 1.0, variant)
		return
	# Forked: a short shared trunk, then two that lean apart (the second a little shorter), each with a crown.
	var fork := _palm_trunk(k, Vector3.ZERO, dir, 0.0, step, h * 0.32, 2, 0.24, 0.19, trunk)
	for j in 2:
		var yaw := dir * _rot_y(PI * j + 0.5)
		var top := _palm_trunk(k, fork, yaw, 0.34, step + 0.06, h * (0.78 - j * 0.16), 4, 0.17, 0.1, trunk)
		_palm_crown(k, top, rng, 6, 0.7, variant + j)


## A ringed palm trunk from `from`: `segs` blocky segments, radius `r0` to `r1`, each leaning `step` further over
## (round the x axis of `yaw`, starting at `lean`). Returns its top.
static func _palm_trunk(k: MeshKit, from: Vector3, yaw: Basis, lean: float, step: float, h: float, segs: int, r0: float, r1: float, trunk: Color) -> Vector3:
	var p := from
	for i in segs:
		lean += step
		var b := yaw * _rot_x(lean)
		var seg_h := h / segs
		var ra := lerpf(r0, r1, float(i) / segs)
		var rb := lerpf(r0, r1, float(i + 1) / segs)
		_bevel(k, p + b * Vector3(0, seg_h * 0.5, 0), Vector3((ra + rb), seg_h * 1.02, (ra + rb)), trunk.darkened(0.08 * (i % 2)), 0.03, b)  # blocky trunk segment
		p += b * Vector3(0, seg_h, 0)
	return p


## A palm crown at `top`: `fronds` drooping two-piece fronds and three coconuts, scaled by `s`.
static func _palm_crown(k: MeshKit, top: Vector3, rng: RandomNumberGenerator, fronds: int, s: float, variant: int) -> void:
	for i in fronds:
		var a := TAU * i / fronds + rng.randf_range(-0.2, 0.2)
		var yaw := _rot_y(a)
		var green := LEAF.lightened(rng.randf_range(-0.05, 0.12))
		var inner := yaw * _rot_x(0.2)
		k.taper(top, Vector2(0.12, 0.08) * s, Vector2(0.7, 0.05) * s, 0.06 * s, green, inner * _rot_x(-PI / 2), Vector2(0, 0))
		k.box(top + inner * Vector3(0, 0, -0.55 * s), Vector3(0.6 * s, 0.05, 1.1 * s), green, inner)
		var outer := yaw * _rot_x(-0.75)
		var tip := top + inner * Vector3(0, 0, -1.1 * s)
		k.box(tip + outer * Vector3(0, 0, -0.45 * s), Vector3(0.42 * s, 0.05, 0.95 * s), green.darkened(0.08), outer)
	for i in 3:
		k.blob(top + _rot_y(TAU * i / 3.0) * Vector3(0.18 * s, -0.15 * s, 0), Vector3.ONE * 0.13 * s, Color(0.35, 0.24, 0.12), variant + i, 0.1)


## Log lying along yaw `a` from `from`, in ringed segments like a standing trunk. Returns its far end.
static func _log(k: MeshKit, from: Vector3, a: float, length: float, r0: float, r1: float, segs: int, color: Color) -> Vector3:
	var basis := _rot_y(a) * _rot_z(-PI / 2)
	var d := basis * Vector3.UP
	var seg := length / segs
	for i in segs:
		var r := lerpf(r0, r1, (i + 0.5) / segs)
		_bevel(k, from + d * seg * (i + 0.5) + Vector3(0, r - r0, 0), Vector3(r * 2, seg * 1.02, r * 2), color.darkened(0.08 * (i % 2)), 0.03, basis)
	return from + d * length


## Pale fresh-wood splinters round a break at `at`, pointing along `basis.y`.
static func _splinters(k: MeshKit, at: Vector3, r: float, rng: RandomNumberGenerator, basis: Basis = Basis.IDENTITY) -> void:
	for i in 5:
		var a := TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
		k.taper(at + basis * Vector3(cos(a) * r * 0.55, 0, sin(a) * r * 0.55), Vector2(0.11, 0.09), Vector2(0.02, 0.02), rng.randf_range(0.12, 0.3), WOOD.lightened(0.35), basis * _rot_z(rng.randf_range(-0.3, 0.3)))


## A palm crown lying flat round `c`: the standing palm's two-piece fronds (scaled by `s`), a share with burnt outer
## halves.
static func _ground_crown(k: MeshKit, c: Vector3, n: int, rng: RandomNumberGenerator, burnt: float, s: float = 1.0) -> void:
	for i in n:
		var yaw := _rot_y(TAU * i / n + rng.randf_range(-0.25, 0.25))
		var green := LEAF.lightened(rng.randf_range(-0.05, 0.1))
		var outer := green.darkened(0.1)
		if rng.randf() < burnt:
			outer = Color(0.42, 0.32, 0.14).lerp(Color(0.16, 0.13, 0.1), rng.randf_range(0.0, 0.6))
		var b := yaw * _rot_x(rng.randf_range(0.0, 0.12))
		k.box(c + b * Vector3(0, 0, -0.6 * s), Vector3(0.62 * s, 0.05, 1.15 * s), green, b)
		var b2 := yaw * _rot_y(rng.randf_range(-0.35, 0.35)) * _rot_x(-0.04)
		k.box(c + b * Vector3(0, 0, -1.15 * s) + b2 * Vector3(0, 0, -0.42 * s), Vector3(0.42 * s, 0.05, 0.9 * s), outer, b2)
	for i in 3:
		k.blob(c + _rot_y(TAU * i / 3.0 + 0.4) * Vector3(0.3 * s, 0.02, 0), Vector3.ONE * 0.13 * s, Color(0.35, 0.24, 0.12), 40 + i, 0.1)


static func _tree(k: MeshKit, variant: int, destroyed: bool) -> void:
	if destroyed:
		_bevel(k, Vector3(0, 0.22, 0), Vector3(0.45, 0.45, 0.45), WOOD, 0.05)
		return
	# Blocky pine: square trunk and four shrinking chamfered tiers, each turned a little.
	_bevel(k, Vector3(0, 0.35, 0), Vector3(0.32, 0.7, 0.32), WOOD, 0.04)
	var green := LEAF.darkened(0.15)
	for i in 4:
		var w := 1.9 - i * 0.42
		_bevel(k, Vector3(0, 0.75 + i * 0.48, 0), Vector3(w, 0.5, w), green.lightened(i * 0.05), 0.12, _rot_y(variant * 0.4 + i * 0.35))
	_bevel(k, Vector3(0, 2.75, 0), Vector3(0.3, 0.3, 0.3), green.lightened(0.22), 0.05)


static func _cactus(k: MeshKit, variant: int) -> void:
	var g := Color(0.33, 0.5, 0.28)
	_bevel(k, Vector3(0, 0.9, 0), Vector3(0.42, 1.8, 0.42), g, 0.06)
	for s in [-1.0, 1.0]:
		var y := 0.7 + (0.3 if s > 0 else 0.0) + variant * 0.05
		_bevel(k, Vector3(s * 0.38, y, 0), Vector3(0.36, 0.22, 0.22), g, 0.04)
		_bevel(k, Vector3(s * 0.56, y + 0.3, 0), Vector3(0.22, 0.6, 0.22), g.lightened(0.04), 0.04)


static func _bush(k: MeshKit, variant: int, destroyed: bool, small: bool) -> void:
	var s := 0.75 if small else 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 5 + (1 if small else 0)
	if destroyed:
		# Flattened: the bush's own leafy blocks pressed low and spread, snapped twigs and loose leaves round it.
		for i in 6:
			var a := TAU * i / 6.0 + rng.randf_range(-0.3, 0.3)
			var r := rng.randf_range(0.15, 0.55) * s
			var w := rng.randf_range(0.45, 0.7) * s
			var hh := rng.randf_range(0.16, 0.3) * s
			_bevel(k, Vector3(cos(a) * r, hh * 0.5, sin(a) * r), Vector3(w * 1.3, hh, w), LEAF.lightened(rng.randf_range(-0.12, 0.06)), 0.05, _rot_y(rng.randf() * TAU) * _rot_x(rng.randf_range(-0.15, 0.15)))
		for i in 4:
			var a := rng.randf() * TAU
			k.box(Vector3(cos(a), 0.0, sin(a)) * 0.7 * s + Vector3(0, 0.06, 0), Vector3(0.05, 0.05, 0.55 * s), WOOD.darkened(0.25), _rot_y(-a))
		for i in 8:
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.8, 1.15) * s
			k.box(Vector3(cos(a) * r, 0.03, sin(a) * r), Vector3(0.17, 0.04, 0.11), LEAF.lightened(rng.randf_range(-0.15, 0.08)), _rot_y(rng.randf() * TAU))
		return
	for i in 4:
		var p := Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * s
		var r := rng.randf_range(0.45, 0.75) * s
		_bevel(k, p + Vector3(0, r * 0.7, 0), Vector3(r * 1.6, r * 1.3, r * 1.6), LEAF.lightened(rng.randf_range(-0.08, 0.1)), r * 0.15, _rot_y(rng.randf() * TAU))  # leafy cube
	if variant % 2 == 0:
		for i in 4:
			k.blob(Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.6, 1.0) * s, rng.randf_range(-0.6, 0.6)), Vector3.ONE * 0.09, Color(0.95, 0.85, 0.3) if variant == 0 else Color(0.9, 0.4, 0.5), i, 0.0)


static func _rocks(k: MeshKit, variant: int, wet: bool) -> void:
	# Chunky boulders: tilted chamfered blocks in grey stone, a big one, two smaller ones and loose chips.
	var c := Color(0.55, 0.53, 0.5)
	var base_y := -0.25 if wet else 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 13 + (7 if wet else 0)
	var parts := [[Vector3(0, 0.45, 0), Vector3(1.9, 1.0, 1.6)], [Vector3(0.9, 0.25, 0.6), Vector3(1.0, 0.6, 0.9)], [Vector3(-0.8, 0.18, 0.7), Vector3(0.7, 0.4, 0.6)]]
	for part in parts:
		var basis := _rot_y(rng.randf() * TAU) * _rot_x(rng.randf_range(-0.25, 0.25)) * _rot_z(rng.randf_range(-0.25, 0.25))
		_bevel(k, part[0] + Vector3(0, base_y, 0), part[1], c.darkened(rng.randf_range(-0.06, 0.12)), 0.15, basis)
	for i in 4:
		k.box(Vector3(-1.2 + i * 0.7, base_y + 0.08, -0.9 + (i % 2) * 1.8), Vector3.ONE * rng.randf_range(0.18, 0.3), c.darkened(0.12), _rot_y(rng.randf() * TAU))
	if not wet and variant % 2 == 1:
		_bevel(k, Vector3(-0.5, 0.15, -0.7), Vector3(0.5, 0.3, 0.5), LEAF.darkened(0.2), 0.08, _rot_y(0.5))  # moss tuft


## Planter after the original's beds (ground cels 94–96, the plant 3 px up on top, cels 122–124): a stepped concrete
## rim round olive moss, and a low dark hedge, four leafy clumps with red flowers, or a round stone in a square basin.
static func _planter(k: MeshKit, shape: String, variant: int, destroyed: bool) -> void:
	var moss := Color("727431")
	for s in [-1.0, 1.0]:
		_bevel(k, Vector3(s * 1.84, 0.11, 0), Vector3(0.32, 0.22, 4.0), STONE, 0.05)  # rim, a step down inside
		_bevel(k, Vector3(0, 0.11, s * 1.84), Vector3(3.36, 0.22, 0.32), STONE, 0.05)
		k.box(Vector3(s * 1.62, 0.08, 0), Vector3(0.14, 0.16, 3.1), VENT)
		k.box(Vector3(0, 0.08, s * 1.62), Vector3(3.1, 0.16, 0.14), VENT)
		k.box(Vector3(s * 1.53, 0.1, 0), Vector3(0.05, 0.06, 3.06), STONE_DARK)  # shadow line
		k.box(Vector3(0, 0.1, s * 1.53), Vector3(3.06, 0.06, 0.05), STONE_DARK)
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 31 + shape.hash()
	k.box(Vector3(0, 0.06, 0), Vector3(3.2, 0.12, 3.2), moss)
	for i in 6:
		k.box(Vector3(rng.randf_range(-1.3, 1.3), 0.125, rng.randf_range(-1.3, 1.3)), Vector3(rng.randf_range(0.2, 0.4), 0.01, rng.randf_range(0.2, 0.4)), Color("66682b"), _rot_y(rng.randf() * TAU))
	if destroyed:
		_planter_wreck(k, shape, rng, moss)
		return
	var greens := [Color("263d0e"), Color("324e13"), Color("4b5d30")]
	match shape:
		"BNO_PLANTER_BUSH":
			k.box(Vector3(0, 0.2, 0), Vector3(1.9, 0.16, 1.9), greens[0])
			for x in 3:
				for z in 3:
					var p := Vector3(-0.6 + x * 0.6 + rng.randf_range(-0.08, 0.08), 0.32, -0.6 + z * 0.6 + rng.randf_range(-0.08, 0.08))
					k.blob(p, Vector3(0.4, 0.14, 0.4), greens[(x + z) % 3], variant * 9 + x * 3 + z, 0.25)
		"BNO_PLANTER_BERRY":
			for q in [Vector2(-0.72, -0.72), Vector2(0.72, -0.72), Vector2(-0.72, 0.72), Vector2(0.72, 0.72)]:
				for l in 7:  # leafy clump
					var a := TAU * l / 7.0 + rng.randf_range(-0.2, 0.2)
					k.box(Vector3(q.x + cos(a) * 0.32, 0.18 + (l % 2) * 0.03, q.y + sin(a) * 0.32), Vector3(0.6, 0.06, 0.22), greens[l % 3], _rot_y(-a))
				k.blob(Vector3(q.x, 0.22, q.y), Vector3(0.3, 0.12, 0.3), greens[1], rng.randi(), 0.2)
				for i in 2:  # flowers on it
					var p := Vector3(q.x + rng.randf_range(-0.4, 0.4), 0.33, q.y + rng.randf_range(-0.4, 0.4))
					k.box(p, Vector3(0.22, 0.08, 0.22), Color("882e2e"), _rot_y(rng.randf() * TAU))
					k.box(p + Vector3(0, 0.05, 0), Vector3(0.12, 0.03, 0.12), Color("f45454"))
		"BNO_PLANTER_STONE":
			k.box(Vector3(0, 0.12, 0), Vector3(1.65, 0.12, 1.65), STONE, Basis.IDENTITY, STONE_PALE)  # basin
			k.box(Vector3(0, 0.125, 0), Vector3(1.3, 0.13, 1.3), STONE, Basis.IDENTITY, VENT)
			k.blob(Vector3(0, 0.38, 0), Vector3(0.36, 0.25, 0.36), STONE_PALE, variant + 5, 0.12)


## Destroyed bed, after the original's BNO_DEST_PLANTER (cel 125): the frame and grass stay, a brown crater of
## dirt is blown out of the middle, torn leaves lie strewn round it, and bits of whatever grew there remain.
static func _planter_wreck(k: MeshKit, shape: String, rng: RandomNumberGenerator, grass: Color) -> void:
	var dirt := Color(0.52, 0.38, 0.24)
	var leaf := Color(0.1, 0.3, 0.23)  # the original's dark teal leaves
	var c := Vector3(rng.randf_range(-0.2, 0.2), 0.13, rng.randf_range(-0.2, 0.2))
	k.blob(c, Vector3(0.78, 0.05, 0.7), dirt, rng.randi(), 0.3)  # crater floor
	for i in 7:  # thrown-up rim of clods
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var r := rng.randf_range(0.6, 0.8)
		k.blob(c + Vector3(cos(a) * r, 0.03, sin(a) * r), Vector3(0.2, 0.08, 0.16), dirt.darkened(rng.randf_range(0.05, 0.2)), rng.randi(), 0.3)
	k.box(c + Vector3(0, 0.03, 0), Vector3(0.36, 0.02, 0.3), dirt.darkened(0.35), _rot_y(rng.randf() * TAU))  # scorch
	for i in 14:  # torn leaves strewn round the crater
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.75, 1.15)
		var p := Vector3(clampf(c.x + cos(a) * r, -1.45, 1.45), 0.14, clampf(c.z + sin(a) * r, -1.45, 1.45))
		var col := leaf.lightened(rng.randf_range(-0.05, 0.12)) if rng.randf() < 0.7 else grass.darkened(0.3)
		k.box(p, Vector3(rng.randf_range(0.14, 0.26), 0.03, rng.randf_range(0.08, 0.14)), col, _rot_y(rng.randf() * TAU) * _rot_x(rng.randf_range(-0.3, 0.3)))
	match shape:
		"BNO_PLANTER_BERRY":
			for i in 5:  # scattered petals
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.5, 1.1)
				k.box(c + Vector3(cos(a) * r, 0.03, sin(a) * r), Vector3(0.1, 0.03, 0.1), RED.darkened(rng.randf_range(0.0, 0.3)), _rot_y(rng.randf() * TAU))
		"BNO_PLANTER_BUSH":
			for i in 3:  # hedge stumps
				var a := rng.randf() * TAU
				k.blob(c + Vector3(cos(a) * 0.95, 0.06, sin(a) * 0.95), Vector3(0.2, 0.12, 0.2), Color(0.2, 0.34, 0.12).darkened(0.2), rng.randi(), 0.3)
		"BNO_PLANTER_STONE":
			for i in 4:  # the stone, broken up
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.3, 0.9)
				k.blob(c + Vector3(cos(a) * r, 0.05, sin(a) * r), Vector3.ONE * rng.randf_range(0.1, 0.18), Color(0.55, 0.55, 0.53), rng.randi(), 0.2)


# ── military structures ───────────────────────────────────────────────────────


## Bunker pad, after the original's hatch (ground cel 90): round the edge a hazard border of chunky stripes, five
## yellow to a side, then a dark band and a raised gunmetal frame round the lift opening, its end bars each with a row
## of six bolts split by the doors' seam; in the middle the lift (two door halves with the lock plate, `pad_door`)
## over the shaft (`bunker_shaft`; the terrain has a hole there, one tile). The opening fills the tile and the frame
## and stripes lie on the ground round it (`PAD_HALF`).
static func _bunker_pad(k: MeshKit, _paint: Color) -> void:
	var steel := Color(0.36, 0.36, 0.37)
	var band := Color(0.2, 0.2, 0.21)
	var base := Color(0.3, 0.3, 0.3)
	# Base: a ring round the opening (the middle is the open shaft).
	var o := SHAFT_HALF
	var ring := PAD_HALF + 0.01 - o
	for side in [-1.0, 1.0]:
		k.box(Vector3(0, 0.08, side * (o + ring * 0.5)), Vector3((PAD_HALF + 0.01) * 2.0, 0.16, ring), base)
		k.box(Vector3(side * (o + ring * 0.5), 0.08, 0), Vector3(ring, 0.16, o * 2.0), base)
	_hazard_border(k, PAD_BAND, PAD_HALF, 0.25, 0.4 * PAD_SCALE)
	# The dark band inside the stripes, laid round like a pinwheel (each strip owns a corner).
	var bw := PAD_BAND - PAD_FRAME
	for a in 4:
		var r := _rot_y(a * PI / 2)
		k.box(r * Vector3(-bw * 0.5, 0.135, PAD_FRAME + bw * 0.5), Vector3(PAD_FRAME * 2.0 + bw, 0.27, bw), band, r)
	# Raised frame round the lift opening: bars across the ends (north, south) and down the sides, bevelled, with a
	# light line where the doors part. The end bars carry the bolts: three a side of the seam, each a light head
	# casting a dark shadow south.
	var w := PAD_FRAME - o  # bar width, the opening's edge to the band
	for side in [-1.0, 1.0]:
		_bevel(k, Vector3(0, 0.26, side * (o + w * 0.5)), Vector3(PAD_FRAME * 2.0, 0.2, w), steel, 0.04)
		_bevel(k, Vector3(side * (o + w * 0.5), 0.26, 0), Vector3(w, 0.18, o * 2.0), steel.darkened(0.08), 0.04)
		k.box(Vector3(0, 0.362, side * (o + w * 0.5)), Vector3(0.05, 0.01, w - 0.08), steel.lightened(0.35))
		for f in [0.25, 0.54, 0.83]:
			for s in [-1.0, 1.0]:
				var at := Vector3(s * f * PAD_FRAME, 0.38, side * (o + w * 0.5) - 0.03)
				k.box(at + Vector3(0, -0.015, 0.075 * PAD_SCALE), Vector3(0.16, 0.01, 0.06) * PAD_SCALE, band)  # shadow
				k.box(at, Vector3(0.14 * PAD_SCALE, 0.04, 0.1 * PAD_SCALE), steel.lightened(0.3))
	# The hatch's halves are separate nodes (`pad_door`) so they can slide apart; underneath is the shaft.


## A square hazard border between half-widths `inner` and `outer`, its top at `top`: dark strips laid round like a
## pinwheel (each owns one corner, so no two overlap and fight over the same pixels), under yellow stripes at 45° drawn
## as one pattern over the whole border (lines x + z = c), so they run on unbroken round the corners. `stripe` is the
## yellow's width along a side, and the dark gaps'.
static func _hazard_border(k: MeshKit, inner: float, outer: float, top: float, stripe: float) -> void:
	var depth := outer - inner
	var y := top + 0.006
	var strips: Array[Rect2] = []
	for a in 4:
		var r := _rot_y(a * PI / 2)
		k.box(r * Vector3((inner - outer) * 0.5, top - 0.05, (inner + outer) * 0.5), Vector3(outer + inner, 0.1, depth), DARK, r)
		var c0 := r * Vector3(-outer, 0, inner)
		var c1 := r * Vector3(inner, 0, outer)
		strips.append(Rect2(Vector2(minf(c0.x, c1.x), minf(c0.z, c1.z)), Vector2(absf(c1.x - c0.x), absf(c1.z - c0.z))))
	var reach := outer * 2.0 + 1.0
	var c := -outer * 2.0 - stripe
	while c < outer * 2.0:
		# The band c ≤ x + z ≤ c + stripe, as a long parallelogram, cut to each strip.
		var band := [Vector2(-reach, c + reach), Vector2(reach, c - reach), Vector2(reach, c + stripe - reach), Vector2(-reach, c + stripe + reach)]
		for s in strips:
			var poly := _clip_axis(_clip_axis(band, 0, s.position.x, s.end.x), 1, s.position.y, s.end.y)
			for i in range(1, poly.size() - 1):
				var p0: Vector2 = poly[0]
				var p1: Vector2 = poly[i]
				var p2: Vector2 = poly[i + 1]
				var mid := (p0 + p1 + p2) / 3.0
				k.tri(Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), HAZARD, Vector3(mid.x, y - 1.0, mid.y))
		c += stripe * 2.0


## A convex polygon of Vector2s cut to lo ≤ p[axis] ≤ hi (axis 0: x, 1: the second coordinate).
static func _clip_axis(poly: Array, axis: int, lo: float, hi: float) -> Array:
	for edge in [[lo, 1.0], [hi, -1.0]]:
		var out := []
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var a_in: bool = (a[axis] - edge[0]) * edge[1] >= 0.0
			var b_in: bool = (b[axis] - edge[0]) * edge[1] >= 0.0
			if a_in:
				out.append(a)
			if a_in != b_in:
				out.append(a.lerp(b, (edge[0] - a[axis]) / (b[axis] - a[axis])))
		poly = out
		if poly.is_empty():
			break
	return poly


## Half-width of the lift opening (inside the steel frame); vehicles riding the lift are clipped to it. Our roads fill
## their tile, so the pad is drawn as much wider than one as the original's is than its road (about 1.3 times, issue
## #43): the opening all but fills the tile, and the frame and the hazard stripes lie outside it.
const SHAFT_HALF := 1.9
## Half-widths of the pad's rings round the opening: the frame's outer edge, the dark band's, the stripes'.
const PAD_FRAME := 2.2
const PAD_BAND := 2.3
const PAD_HALF := 2.58
## The pad's small parts (stripes, bolts, the lock plate) against the original's hatch, which is one tile across.
const PAD_SCALE := PAD_HALF / 2.0
## Depth of the shaft floor below the pad: deeper than the lift's deck starts from (`Vehicle.RISE_DEPTH`, 4.0).
const SHAFT_DEPTH := 4.4


## The lift shaft under a bunker pad, after the original's pit: walls lit grey at the lip and shading darker with
## depth, lip ledges under the frame, guide rails in the corners, and a dark floor. Open at the top; drawn in the
## terrain's hole at the bunker cell.
static func bunker_shaft() -> Mesh:
	if _cache.has("bunker_shaft"):
		return _cache["bunker_shaft"]
	var k := MeshKit.new()
	var o := SHAFT_HALF
	var lip := Color(0.62, 0.61, 0.58)
	var deep := Color(0.13, 0.12, 0.12)
	var bands := 6
	var band_h := SHAFT_DEPTH / bands
	for b in bands:
		var y := 0.17 - band_h * (b + 0.5)
		var c := lip.lerp(deep, pow(float(b) / (bands - 1), 0.8))
		for a in 4:
			var r := _rot_y(a * PI / 2)
			k.box(r * Vector3(0, y, -o - 0.05), Vector3(o * 2.0 + 0.1, band_h + 0.01, 0.1), c.darkened(0.06 * (a % 2)), r)
	for a in 4:
		var r := _rot_y(a * PI / 2)
		k.box(r * Vector3(0, 0.05, -o + 0.06), Vector3(o * 2.0, 0.12, 0.12), lip.lightened(0.1), r)  # lip ledge
		k.box(r * Vector3(-o + 0.12, 0.17 - SHAFT_DEPTH * 0.5, -o + 0.12), Vector3(0.14, SHAFT_DEPTH, 0.14), lip.darkened(0.35), r)  # corner rail
	k.box(Vector3(0, 0.17 - SHAFT_DEPTH, 0), Vector3(o * 2.0 + 0.2, 0.1, o * 2.0 + 0.2), deep.darkened(0.3))  # floor
	_cache["bunker_shaft"] = k.commit()
	return _cache["bunker_shaft"]


## Wall after the original's BNO_WALL_* (cels 844–846): grey stone, 16 px thick at the foot and 6 px at the top,
## 19 px tall, two tall arched niches on each side, a ledge near the foot with a drain under each niche, a coping
## along the top. Broken ends (a gap beside it, or `damaged`) crumble the way the original's BNO_LDMG / RDMG /
## BDMG_WALL do: the top stops 11 px short and the stone slopes down to the tile edge, rubble at its foot.
static func _wall(k: MeshKit, along_x: bool, h: float, _paint: Color, damaged: bool, variant: int, ends: int = 0) -> void:
	var basis := Basis.IDENTITY if along_x else _rot_y(PI / 2)
	k.xf = Transform3D(basis, Vector3.ZERO)
	# Local +x is east for _H walls and north for _V walls; bit 1 = west/north end, 2 = east/south end.
	var low_side := -1.0 if along_x else 1.0  # which local side bit 1 is on
	var a := ends & 1 != 0
	var b := ends & 2 != 0
	var broken_left := (a if low_side < 0 else b) or damaged
	var broken_right := b if low_side < 0 else a
	_wall_body(k, h, 11.0 * PX if broken_left else 0.0, 11.0 * PX if broken_right else 0.0, damaged)
	var rng := RandomNumberGenerator.new()
	rng.seed = variant + ends * 7 + (13 if damaged else 0)
	for side in [-1.0, 1.0]:
		if (side < 0 and not broken_left) or (side > 0 and not broken_right):
			continue
		for i in 5:  # rubble spilled at the broken end
			var s := rng.randf_range(0.22, 0.42)
			k.box(Vector3(side * rng.randf_range(1.2, 2.0), s * 0.4, rng.randf_range(-1.1, 1.1)), Vector3(s, s * 0.8, s * 0.9), STONE.darkened(rng.randf_range(0.0, 0.25)), _rot_y(rng.randf() * TAU))
	k.xf = Transform3D.IDENTITY


## The wall's stone, a tile long along local x: the original's tapered section, the top `cut_left` / `cut_right`
## short where an end is broken (the foot still runs to the tile edge), its details where the stone still stands.
static func _wall_body(k: MeshKit, h: float, cut_left: float, cut_right: float, damaged: bool) -> void:
	var length := 4.02
	var foot := 1.0
	var head := 3.0 * PX
	var top_len := length - cut_left - cut_right
	var stone := STONE.darkened(0.1 if damaged else 0.0)
	k.taper(Vector3.ZERO, Vector2(length, foot * 2.0), Vector2(top_len, head * 2.0), h, stone, Basis.IDENTITY, Vector2((cut_left - cut_right) * 0.5, 0), Color("a3a3a3"))
	var x0 := -length * 0.5 + cut_left
	var x1 := length * 0.5 - cut_right
	var top_mid := (x0 + x1) * 0.5
	k.box(Vector3(top_mid, h - 0.1, 0), Vector3(top_len, 0.2, head * 2.0 + 0.22), STONE, Basis.IDENTITY, Color("a3a3a3"))  # coping
	for side in [-1.0, 1.0]:
		var sb := Basis.IDENTITY if side < 0 else _rot_y(PI)
		_on_slope(k, sb, foot, head, h, Rect2(16, 24, 32, 2), STONE_LIGHT, 0.06, 8.0, Vector2(64, 32))  # ledge
		for x in [-0.75, 0.75]:
			if x - 0.25 < x0 + 0.15 or x + 0.25 > x1 - 0.15:
				continue  # broken away here
			var tu: float = ((-x if side < 0 else x) / 8.0 + 0.5) * 64.0 - 2.0  # the texel column landing at x
			_on_slope(k, sb, foot, head, h, Rect2(tu, 7, 4, 17), STONE_DARK, 0.03, 8.0, Vector2(64, 32))  # niche
			_on_slope(k, sb, foot, head, h, Rect2(tu + 0.5, 6, 3, 1.2), STONE_DARK, 0.03, 8.0, Vector2(64, 32))  # its arch
			_on_slope(k, sb, foot, head, h, Rect2(tu + 0.5, 28, 3, 2), PANE_DARK, 0.04, 8.0, Vector2(64, 32))  # drain
			if side < 0:
				k.box(Vector3(x, h + 0.005, 0), Vector3(0.5, 0.02, 0.24), VENT)  # slot in the coping (cel 844)
	if damaged:
		for i in 3:  # cracks
			_on_slope(k, Basis.IDENTITY, foot, head, h, Rect2(30 + i * 5, 8 + i * 4, 0.8, 10), STONE_DARK.darkened(0.2), 0.035, 8.0, Vector2(64, 32))


## Gate frame after the original's BNO_GATE_* (cels 853–857): two stone posts at the tile edges, 8 px thick, 20 px
## wide at the foot and 10 px at the top, 19 px tall, standing out into the neighbours (walls or gun towers), each
## with a dark slot the leaves slide into, and the rail between them. The leaves are separate nodes (`gate_leaf`).
static func _gate(k: MeshKit, along_x: bool, _h: float, _paint: Color) -> void:
	k.xf = Transform3D(Basis.IDENTITY if along_x else _rot_y(PI / 2), Vector3.ZERO)
	k.box(Vector3(0, 0.05, 0), Vector3(4.02, 0.1, 1.2), STONE.darkened(0.1))
	k.box(Vector3(0, 0.11, 0), Vector3(3.9, 0.02, 0.2), DARK)  # rail slot
	var h := 19.0 * PX
	for s in [-1.0, 1.0]:
		k.taper(Vector3(s * 2.5, 0, 0), Vector2(1.0, 2.5), Vector2(1.0, 1.25), h, STONE, Basis.IDENTITY, Vector2.ZERO, VENT)
		k.box(Vector3(s * 2.0, h * 0.42, 0), Vector3(0.06, h * 0.84, 0.5), Color("202020"))  # slot (cel 856)
		k.box(Vector3(s * 2.0, h * 0.86, 0), Vector3(0.05, 0.12, 0.9), STONE_DARK)
	k.xf = Transform3D.IDENTITY


## One gate leaf after the original's (cel 859, 16 px wide, 16 px tall, 3 px thick): a dark steel door with two
## team-coloured panels and a lock bar on its inner (+x) edge, half a tile along local x. It reaches
## `GATE_LEAF_REACH` past the tile edge on its outer (−x) end, into the post's slot, so a shut gate meets it without
## a gap; the right leaf is turned round. Its origin is at the tile edge, so that it can draw in there
## (`TerrainView.GATE_SLIDE_PX`).
const GATE_LEAF_REACH := 0.6


static func gate_leaf(h: float, team: int) -> Mesh:
	var key := "gate_leaf|%.2f|%d" % [h, team]
	if not _cache.has(key):
		var k := MeshKit.new()
		var brick := TeamPalette.body(team)
		var length := 1.98 + GATE_LEAF_REACH
		var thick := 3.0 * PX
		k.xf = Transform3D(Basis.IDENTITY, Vector3(1.0, 0, 0))
		k.box(Vector3(-GATE_LEAF_REACH * 0.5, h * 0.5, 0), Vector3(length, h, thick), Color("525252"), Basis.IDENTITY, VENT)
		# Texel rect on the 16 × 16 face → a slab on both faces.
		var on_face := func(r: Rect2, color: Color, proud: float) -> void:
			var x := -0.99 + (r.position.x + r.end.x) * 0.5 / 16.0 * 1.98
			var y := h * (1.0 - (r.position.y + r.end.y) * 0.5 / 16.0)
			k.box(Vector3(x, y, 0), Vector3(r.size.x / 16.0 * 1.98, r.size.y / 16.0 * h, thick + proud * 2.0), color)
		for r in [Rect2(2, 2.5, 9.5, 5), Rect2(2, 8.5, 9.5, 5.5)]:
			on_face.call(r, _shade(brick, -2.0), 0.03)  # team panels
			on_face.call(Rect2(r.position.x + 2, r.position.y + 2, r.size.x - 4, 1), PANE_DARK, 0.05)
		on_face.call(Rect2(12.5, 1, 3, 14), STONE, 0.03)  # lock bar
		for y in [6.0, 9.0]:
			on_face.call(Rect2(13.2, y, 1.6, 1), STONE_LIGHT, 0.05)
		_cache[key] = k.commit()
	return _cache[key]


## The lamps on the tops of a gate's two posts, lit blue while it is open (the original swaps the top's cel 857 for
## 858, `sub_437170`).
static func gate_lamps() -> Mesh:
	if not _cache.has("gate_lamps"):
		var k := MeshKit.new()
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(s * 2.5, 19.0 * PX + 0.02, 0), Vector3(0.62, 0.05, 0.72), Color("2470b0"))
			k.box(Vector3(s * 2.5, 19.0 * PX + 0.05, 0), Vector3(0.3, 0.05, 0.36), Color("50e8ff"))
		_cache["gate_lamps"] = k.commit()
	return _cache["gate_lamps"]


## The gun tower's top (BNO_TOWER, 24 px) and the seat of its rotating head (the original's turret head, 24.5 px).
const TURRET_BASE_H := 24.0 / 8.0
const TURRET_HEAD_Y := 24.5 / 8.0
## BNO_LARGE_TOWER's top part sits at 29.5 px instead of BNO_TOWER's 24.5 (shapes `0x453EE0` / `0x453E80`), and its
## gun object fires from that height (`sub_418E30` picks def `0x44DBE0` for building type 50).
const LARGE_TOWER_LIFT := 5.0 / 8.0


## After the original's BNO_FLAG: a pale cracked-stone bunker with steeply sloped walls (26 × 24 px at the foot,
## 16 × 14 px at 23 px up) and a low team-coloured pyramid roof (apex 30 px). A team-coloured skirt runs round the
## foot, a grey ladder strip runs up the middle of each wall, and the front (+z) has a framed team-coloured door.
## No flag on top: the flag is hidden inside. Damaged: the walls broken off lower, no roof.
static func _flag_building(k: MeshKit, h: float, paint: Color, damaged: bool) -> void:
	var stone := Color(0.71, 0.7, 0.67)
	var crack := stone.darkened(0.28)
	var full := 3.75  # intact height (topPx 30 / 8); the damaged stage keeps the intact slope, just lower
	var body := full * 23.0 / 30.0
	var walls := h if damaged else body
	var foot := Vector2(3.25, 3.0)
	var inset := 0.625  # each wall leans in this far over `body`
	var skirt := 0.36
	k.taper(Vector3.ZERO, foot, _flag_wall_size(foot, inset, body, skirt), skirt, paint.darkened(0.08))
	var rim := _flag_wall_size(foot, inset, body, walls)
	k.taper(Vector3(0, skirt, 0), _flag_wall_size(foot, inset, body, skirt), rim, walls - skirt, stone, Basis.IDENTITY, Vector2.ZERO, stone.darkened(0.12) if damaged else stone)
	var slope := atan2(inset, body)
	var slant := 1.0 / cos(slope)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for a in 4:
		# Face frame: x across the wall, y up its slant, −z out of it; origin on the wall at the skirt's top.
		var half_d: float = (foot.y if a % 2 == 0 else foot.x) * 0.5 - inset * (skirt / body)
		var b := _rot_y(a * PI / 2)
		k.xf = Transform3D(b * _rot_x(slope), b * Vector3(0, skirt, -half_d))
		var run := (walls - skirt) * slant  # wall length up the slant
		var from := 1.0 if a == 2 else 0.0  # on the front the ladder starts above the door
		var length := run - from - (0.0 if damaged else 0.05)
		if length > 0.2:
			k.box(Vector3(0, from + length * 0.5, -0.01), Vector3(0.56, length, 0.04), stone.darkened(0.42))  # ladder recess
			for r in int(length / 0.2):
				k.box(Vector3(0, from + 0.12 + r * 0.2, -0.04), Vector3(0.46, 0.07, 0.04), METAL.lightened(0.22))  # rungs
		for c in 3:  # hairline cracks, like the original's marbled stone
			var u := rng.randf_range(0.55, 1.2) * (1.0 if rng.randf() < 0.5 else -1.0)
			var v := rng.randf_range(0.2, maxf(run - 0.4, 0.3))
			k.box(Vector3(u, v, -0.005), Vector3(0.035, rng.randf_range(0.3, 0.6), 0.02), crack, _rot_z(rng.randf_range(-0.7, 0.7)))
		k.xf = Transform3D.IDENTITY
	# Door: a stone frame standing out of the front wall, team-coloured door, grey step.
	var door_z := foot.y * 0.5 - inset * (0.55 / body)
	k.box(Vector3(0, 0.6, door_z), Vector3(0.86, 1.2, 0.34), stone.darkened(0.08))
	k.box(Vector3(0, 0.55, door_z + 0.17), Vector3(0.6, 0.98, 0.03), paint.darkened(0.1))
	k.box(Vector3(0, 1.1, door_z + 0.18), Vector3(0.66, 0.06, 0.03), stone.darkened(0.42))  # lintel shadow
	k.box(Vector3(0.18, 0.55, door_z + 0.195), Vector3(0.06, 0.06, 0.03), METAL.lightened(0.3))  # handle
	k.box(Vector3(0, 0.05, door_z + 0.3), Vector3(0.9, 0.1, 0.3), CONCRETE.darkened(0.15))  # step
	if damaged:
		# Broken wall tops: jagged stone teeth round the rim.
		for i in 7:
			var t := TAU * i / 7.0 + 0.3
			var p := Vector3(cos(t) * rim.x * 0.42, walls + 0.12, sin(t) * rim.y * 0.42)
			k.box(p, Vector3(0.45, rng.randf_range(0.15, 0.45), 0.35), stone.darkened(rng.randf_range(0.08, 0.25)), _rot_y(-t) * _rot_z(rng.randf_range(-0.3, 0.3)))
		return
	# Roof: a light team-coloured rim, then the low pyramid to the apex.
	k.box(Vector3(0, body + 0.05, 0), Vector3(rim.x + 0.12, 0.1, rim.y + 0.12), paint.lightened(0.12))
	k.taper(Vector3(0, body + 0.1, 0), rim + Vector2.ONE * 0.08, Vector2.ZERO, full - body - 0.1, paint)


## Flag building wall footprint (x, z full sizes) at height `y`: the walls lean in `inset` over `body`.
static func _flag_wall_size(foot: Vector2, inset: float, body: float, y: float) -> Vector2:
	return foot - Vector2.ONE * inset * 2.0 * (y / body)


## Half-width of a depot's pad: narrower than the tile, so sand shows either side and the pad reads as the side to
## park on.
const DEPOT_PAD_HALF := 1.3


## The pad in front of a depot: concrete out to the tile edge on the entry side, sand either side of it, with a band of
## yellow and grey stripes along the edge.
static func _depot_pad(k: MeshKit, ground: Color = CONCRETE.darkened(0.08)) -> void:
	var z0 := -2.0
	var z1 := -2.0 + MapWorld.DEPOT_PAD
	k.box(Vector3(0, 0.04, (z0 + z1) * 0.5), Vector3(DEPOT_PAD_HALF * 2.0, 0.08, z1 - z0), ground)
	var a := z0 + 0.12
	var b := z0 + 0.66
	var edge := DEPOT_PAD_HALF - 0.15
	k.box(Vector3(0, 0.085, (a + b) * 0.5), Vector3(edge * 2.0, 0.01, b - a), STONE)
	var x := -edge
	while x < edge + 0.3:
		var p := [Vector3(x, 0.092, b), Vector3(x + 0.22, 0.092, b), Vector3(x - 0.08, 0.092, a), Vector3(x - 0.3, 0.092, a)]
		for i in 4:
			p[i].x = clampf(p[i].x, -edge, edge)
		if p[1].x - p[0].x > 0.001 or p[2].x - p[3].x > 0.001:
			k.quad(p[3], p[2], p[1], p[0], HAZARD, Vector3(x, -1.0, (a + b) * 0.5))
		x += 0.44


## Basis that turns a model built facing local −z (north) to face a depot's entry side.
static func _entry_basis(shape: String) -> Basis:
	if shape.ends_with("_E"):
		return _rot_y(-PI / 2)
	if shape.ends_with("_W"):
		return _rot_y(PI / 2)
	if shape.ends_with("_N"):
		return Basis.IDENTITY
	return _rot_y(PI)


## Fuel depot after the original (BNO_FUEL_*: tank radius 10 px, 19 px tall, 5 px back): a tall round tank on
## the back of the tile, a grey pump frame with heavy bolted posts between it and the striped pad on the entry
## side, and a team band round the middle third of the tank (side cels 1028–1038).
static func _fuel_depot(k: MeshKit, paint: Color, shape: String) -> void:
	k.xf = Transform3D(_entry_basis(shape), Vector3.ZERO)
	k.box(Vector3(0, 0.03, 0.4), Vector3(3.9, 0.06, 3.1), CONCRETE.darkened(0.15))  # base slab
	var steel := Color(0.55, 0.56, 0.57)
	var tz := 5.0 / 8.0
	var r := 10.0 / 8.0
	var th := 1.75
	var top := 0.2 + th
	var dome := 19.0 / 8.0 - top
	k.cylinder(Vector3(0, 0.06, tz), r + 0.12, r + 0.12, 0.16, 14, paint)  # team rim ring (the original's coloured outline)
	k.cylinder(Vector3(0, 0.2, tz), r, r, th, 14, steel)
	k.cylinder(Vector3(0, 0.2 + th * 0.36, tz), r + 0.02, r + 0.02, th * 0.3, 14, paint)  # team band
	for i in 8:  # plate seams
		var a := TAU * i / 8.0
		k.box(Vector3(cos(a) * (r + 0.01), 0.2 + th * 0.5, tz + sin(a) * (r + 0.01)), Vector3(0.05, th, 0.05), steel.darkened(0.25), _rot_y(-a))
	k.cylinder(Vector3(0, top, tz), r, r * 0.6, dome, 14, steel.lightened(0.06))  # dome
	# Cross of seams on the roof, like the original's top view (cel 1040), with a cap in the middle (1041).
	for b in [Basis.IDENTITY, _rot_y(PI / 2)]:
		k.box(Vector3(0, top + dome * 0.55, tz), Vector3(r * 1.5, 0.05, 0.12), steel.darkened(0.25), b)
	k.cylinder(Vector3(0, top + dome, tz), 0.26, 0.26, 0.12, 8, Color(0.25, 0.3, 0.55))  # filler cap
	for s in [-0.14, 0.14]:  # ladder
		k.box(Vector3(r + 0.08, 0.2 + th * 0.5, tz + s), Vector3(0.05, th + 0.2, 0.05), DARK)
	for i in 9:
		k.box(Vector3(r + 0.08, 0.4 + i * (th - 0.2) / 8.0, tz), Vector3(0.05, 0.04, 0.3), DARK)
	# Pump frame: crossbeam between two bolted posts, pump in the middle, hose to the pad.
	var pz := -2.0 + MapWorld.DEPOT_PAD + 0.25
	for side in [-1.0, 1.0]:
		_bevel(k, Vector3(side * 1.45, 0.45, pz), Vector3(0.55, 0.9, 0.5), steel.darkened(0.2), 0.04)
		for b in 4:
			k.box(Vector3(side * 1.45 + (0.15 if b % 2 else -0.15), 0.92, pz + (0.13 if b < 2 else -0.13)), Vector3(0.08, 0.05, 0.08), DARK)  # bolts
	k.box(Vector3(0, 0.62, pz), Vector3(2.4, 0.18, 0.22), steel.darkened(0.1))  # crossbeam
	_bevel(k, Vector3(0, 0.45, pz), Vector3(0.6, 0.9, 0.4), Color(0.3, 0.35, 0.6), 0.04)  # pump (blue, like the original)
	k.box(Vector3(0, 0.62, pz - 0.21), Vector3(0.3, 0.2, 0.02), Color(0.85, 0.85, 0.75))  # gauge
	k.box(Vector3(0, 0.3, (pz + tz - r) * 0.5), Vector3(0.12, 0.12, tz - r - pz + 0.1), METAL)  # pipe to tank
	k.cylinder(Vector3(0.25, 0.25, pz - 0.2), 0.06, 0.06, 0.5, 6, DARK, _rot_x(PI / 2))  # nozzle hose
	_depot_pad(k)
	k.xf = Transform3D.IDENTITY


## Ammo depot after the original's BNO_AMMO (28 × 22 px, 15 px to the roof, 5 px north of the tile centre, cels
## 1048–1056): an open shed, a team-coloured tarp on four posts over a concrete floor, a back wall of planks with a
## slot in it, crates along the sides and at the front, and the striped pad on the south side.
static func _ammo_depot(k: MeshKit, brick: Color) -> void:
	k.xf = Transform3D(_rot_y(PI), Vector3.ZERO)  # built with the entry north, turned to face south
	var ground := STONE.lightened(0.12)
	var w := 28.0 * PX
	var d := 22.0 * PX
	var cz := 5.0 * PX
	var front := cz - d * 0.5
	var back := cz + d * 0.5
	var eave := 1.59
	k.box(Vector3(0, 0.03, cz), Vector3(w + 0.1, 0.06, d), ground)
	# The tarp: a thick hem and a low peak, like the original's folds (cel 1048).
	k.box(Vector3(0, eave + 0.135, cz), Vector3(w, 0.27, d), _shade(brick, -1.0), Basis.IDENTITY, brick)
	k.taper(Vector3(0, eave + 0.27, cz), Vector2(w, d), Vector2(w * 0.5, d * 0.4), 0.08, brick, Basis.IDENTITY, Vector2.ZERO, _shade(brick, 0.25))
	for x in [-1.0, 1.0]:
		for z in [front + 0.07, back - 0.07]:
			k.box(Vector3(x * (w * 0.5 - 0.07), eave * 0.5, z), Vector3(0.14, eave, 0.14), Color("6c4b22"))  # posts
	# The back wall (cel 1054): planks below, team-coloured boards above with a slot through them.
	var wz := back - 0.1
	var inner := w - 0.28
	k.box(Vector3(0, 0.42, wz), Vector3(inner, 0.84, 0.08), PLANK)
	for y in [0.28, 0.56]:
		k.box(Vector3(0, y, wz - 0.045), Vector3(inner, 0.04, 0.02), Color("573c1d"))  # seams
	var boards := _shade(brick, -2.0)
	k.box(Vector3(0, 0.985, wz), Vector3(inner, 0.29, 0.08), boards)
	k.box(Vector3(0, 1.46, wz), Vector3(inner, 0.26, 0.08), boards)
	for x in [-1.0, 1.0]:
		k.box(Vector3(x * (inner * 0.25 + 0.22), 1.23, wz), Vector3(inner * 0.5 - 0.44, 0.2, 0.08), boards)
	# Crates: two at the front, three down each side (cels 1050–1056).
	for x in [-0.9, 0.9]:
		_crate(k, Vector3(x, 0.06, front + 0.38), Vector3(0.62, 0.66, 0.55))
	for x in [-1.0, 1.0]:
		for z in [0.3, 0.85, 1.4]:
			_crate(k, Vector3(x * 1.42, 0.06, front + z), Vector3(0.44, 0.6, 0.5))
	_depot_pad(k, ground)
	k.xf = Transform3D.IDENTITY


## Flattened tent, after the original's BNO_DEST_TENT (cel 901): the canvas crumpled flat in a ragged heap, a pole
## broken across it, and bright red splashes round it.
static func _tent_wreck(k: MeshKit, canvas: Color, vertical: bool, variant: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 17 + 3
	k.xf = Transform3D(Basis.IDENTITY if vertical else _rot_y(PI / 2), Vector3.ZERO)
	for i in 7:  # red splashes round the canvas
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var d := rng.randf_range(0.75, 1.25)
		var red := Color(0.86, 0.04, 0.04) if i % 2 == 0 else Color(0.55, 0.03, 0.02)
		k.box(Vector3(cos(a) * d, 0.03, sin(a) * d * 1.1), Vector3(rng.randf_range(0.16, 0.32), 0.02, rng.randf_range(0.12, 0.24)), red, _rot_y(rng.randf() * TAU))
	for i in 3:  # the canvas, crumpled flat
		var c := Vector3(rng.randf_range(-0.2, 0.2), 0.03 + i * 0.02, rng.randf_range(-0.25, 0.25))
		k.blob(c, Vector3(0.85 - i * 0.2, 0.025, 1.0 - i * 0.25), canvas.lightened(0.07 * i), rng.randi(), 0.6)
	_beam(k, Vector3(-0.5, 0.12, -0.7), Vector3(0.45, 0.1, 0.8), 0.06, WOOD.darkened(0.3))  # broken pole
	_beam(k, Vector3(0.5, 0.06, -0.9), Vector3(0.8, 0.05, -0.3), 0.05, WOOD.darkened(0.3))
	k.xf = Transform3D.IDENTITY


## Square beam from `a` to `b`.
static func _beam(k: MeshKit, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var z := (b - a).normalized()
	var x := z.cross(Vector3.UP)
	x = Vector3.RIGHT if x.length() < 0.01 else x.normalized()
	k.box((a + b) * 0.5, Vector3(thick, thick, a.distance_to(b)), color, Basis(x, z.cross(x), z))


# ── buildings after the original's shapes ─────────────────────────────────────
# Sizes are the original's, in px (`PX`: 8 px to a world unit, 32 to a tile). Details follow its textures, placed by
# texel on each face (`_on_wall`, `_on_roof`), in the team's colour on buildings and vehicles (`TeamPalette.body`)
# and the original's greys.

const PX := 1.0 / 8.0
const STONE := Color("737373")
const STONE_PALE := Color("828282")
const STONE_LIGHT := Color("939393")
const STONE_DARK := Color("4b4b4b")
const PANE := Color("868b9f")  # blue-grey glass and lamps
const PANE_DARK := Color("313131")  # unlit window
const PIPE := Color("636884")
const VENT := Color("626262")
const SHEET := Color("dedede")  # barracks roof steel
const SHEET_GREY := Color("b4b4b4")
const SHEET_BLUE := Color("9c9fae")
const CRATE := Color("775e44")
const PLANK := Color("805b26")
const GRAVEL_EDGE := Color("856247")


## A step along the original's team ramp from its mid shade (brown #874d30, green #446b11): positive is lighter.
static func _shade(c: Color, step: float) -> Color:
	return c.lightened(0.09 * step) if step > 0.0 else c.darkened(0.11 * -step)


## The original's darker, yellower team shade on factory and outpost bands (#61441f for brown, #324e13 for green).
static func _olive(c: Color) -> Color:
	return Color(c.r * 0.72, c.g * 0.88, c.b * 0.62)


## The facing letter of a shape name (BNO_BLDG_S → "S"), or `fallback`.
static func _facing(shape: String, fallback: String) -> String:
	var f := shape.substr(shape.rfind("_") + 1)
	return f if f in ["N", "S", "E", "W"] else fallback


## Turns something built on the north (−z) side to side `f`.
static func _side_basis(f: String) -> Basis:
	return _rot_y({"N": 0.0, "S": PI, "E": -PI / 2, "W": PI / 2}[f])


## A slab on a wall, placed by texel rect on the original's texture for it (`tex` texels over the wall's `size`, width
## × height from the ground): the wall faces local −z `face` out from the centre and `b` turns it to its side. The
## original lays textures left to right seen from outside, except on north faces (`mirror`).
static func _on_wall(k: MeshKit, b: Basis, face: float, size: Vector2, r: Rect2, color: Color, proud: float, mirror := false, tex := Vector2(32, 32)) -> void:
	var u := ((r.position.x + r.end.x) * 0.5 / tex.x - 0.5) * size.x
	var y0 := size.y * (1.0 - r.end.y / tex.y)
	var y1 := size.y * (1.0 - r.position.y / tex.y)
	k.box(b * Vector3(u if mirror else -u, (y0 + y1) * 0.5, -face - proud * 0.5), Vector3(r.size.x / tex.x * size.x, y1 - y0, proud), color, b)


## A window or door on a wall (as `_on_wall`): a `frame` `border` texels wide round an `inner` panel set back in it.
static func _framed(k: MeshKit, b: Basis, face: float, size: Vector2, r: Rect2, frame: Color, inner: Color, mirror := false, border := 1.0, tex := Vector2(32, 32)) -> void:
	var t := border
	for bar in [Rect2(r.position.x, r.position.y, r.size.x, t), Rect2(r.position.x, r.end.y - t, r.size.x, t),
			Rect2(r.position.x, r.position.y + t, t, r.size.y - t * 2.0), Rect2(r.end.x - t, r.position.y + t, t, r.size.y - t * 2.0)]:
		_on_wall(k, b, face, size, bar, frame, 0.07, mirror, tex)
	_on_wall(k, b, face, size, r.grow(-t), inner, 0.025, mirror, tex)


## A block on a roof `y` up, placed by texel rect on the original's roof texture (32 texels over `w`, texture top to
## the north). `turned` lays it the way the original's east and west facings do: texture top to the east, its left
## edge to the south.
static func _on_roof(k: MeshKit, w: float, r: Rect2, y: float, h: float, color: Color, turned: bool, top: Variant = null) -> void:
	var cu := ((r.position.x + r.end.x) / 64.0 - 0.5) * w
	var cv := ((r.position.y + r.end.y) / 64.0 - 0.5) * w
	var su := r.size.x / 32.0 * w
	var sv := r.size.y / 32.0 * w
	if turned:
		k.box(Vector3(-cv, y + h * 0.5, -cu), Vector3(sv, h, su), color, Basis.IDENTITY, top)
	else:
		k.box(Vector3(cu, y + h * 0.5, cv), Vector3(su, h, sv), color, Basis.IDENTITY, top)


## A low parapet round the edge of a `w`-square roof `y` up.
static func _parapet(k: MeshKit, w: float, y: float, color: Color) -> void:
	for side in 4:
		var b := _rot_y(side * PI / 2)
		k.box(b * Vector3(0.06, y + 0.05, -w * 0.5 + 0.06), Vector3(w - 0.12, 0.1, 0.12), color, b)


## The gravel round a house (cel 1065): an earth edge, then stones out to 39 px.
static func _gravel_ring(k: MeshKit, half: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1065
	for side in 4:
		var b := _rot_y(side * PI / 2)
		k.box(b * Vector3(0.06, 0.012, -half - 0.06), Vector3(half * 2.0 + 0.12, 0.024, 0.12), GRAVEL_EDGE, b)
		var x := -half - 0.1
		while x < half + 0.3:
			var s := rng.randf_range(0.13, 0.22)
			k.box(b * Vector3(x, s * 0.22, -half - rng.randf_range(0.2, 0.34)), Vector3(s, s * 0.45, s * 0.85), STONE.darkened(rng.randf_range(-0.15, 0.4)), b * _rot_y(rng.randf_range(-0.6, 0.6)))
			x += rng.randf_range(0.3, 0.42)


## The concrete apron round a factory (cel 1064): a dark band out to 39 px with an earth line against the walls.
static func _apron(k: MeshKit, half: float) -> void:
	for side in 4:
		var b := _rot_y(side * PI / 2)
		k.box(b * Vector3(0.2, 0.012, -half - 0.2), Vector3(half * 2.0 + 0.4, 0.024, 0.4), STONE_DARK, b)
		k.box(b * Vector3(0, 0.018, -half - 0.03), Vector3(half * 2.0, 0.024, 0.06), GRAVEL_EDGE, b)


## House after the original's BNO_BLDG_* (32.5 px square, 15 px tall, cels 909–925, gravel 1065): a flat-roofed
## brick block filling its tile. The door wall is on the facing side and the others have four tall windows, except
## an air conditioner on the west wall of south facings and the east wall of north ones. The roof changes with the
## facing: two vents piped to a skylight (south, east), two tanks (north), a raised grey deck (west).
static func _house(k: MeshKit, brick: Color, shape: String, damaged: bool) -> void:
	var f := _facing(shape, "N")
	var w := 32.5 * PX
	var h := 15.0 * PX
	var half := w * 0.5
	var size := Vector2(w, h)
	var tex := Vector2(32, 16)
	k.xf = Transform3D(Basis.IDENTITY, Vector3(0.25, 0, 0.25) * PX)
	_gravel_ring(k, half)
	var wall := _shade(brick, -1.0).darkened(0.12 if damaged else 0.0)
	k.box(Vector3(0, h * 0.5, 0), Vector3(w, h, w), wall, Basis.IDENTITY, Color("61441f"))  # roof: brown for both teams
	_parapet(k, w, h, brick)
	var frame := _shade(brick, 0.5)
	var window := func(b: Basis, m: bool, x: float) -> void:
		_framed(k, b, half, size, Rect2(x, 4, 4, 7.5), frame, PANE_DARK, m, 1.0, tex)
		_on_wall(k, b, half, size, Rect2(x - 0.5, 11.5, 5, 0.9), _shade(brick, 1.5), 0.1, m, tex)  # sill
	for side in ["N", "E", "S", "W"]:
		var b := _side_basis(side)
		var m: bool = side == "N"
		_on_wall(k, b, half, size, Rect2(0, 0.6, 32, 1.8), _shade(brick, -2.5), 0.03, m, tex)  # dark band under the eaves
		if side == f:
			_framed(k, b, half, size, Rect2(4, 3.5, 8, 11), _shade(brick, -3.0), Color("573c1d"), m, 1.0, tex)
			_on_wall(k, b, half, size, Rect2(6.5, 5.5, 3, 1), PANE_DARK, 0.05, m, tex)  # door light
			_on_wall(k, b, half, size, Rect2(9, 9, 1, 1.5), STONE_LIGHT, 0.06, m, tex)  # handle
			_on_wall(k, b, half, size, Rect2(3, 14.6, 10, 1.4), STONE_PALE, 0.3, m, tex)  # step
			window.call(b, m, 17.0)
			window.call(b, m, 24.0)
		elif (f == "S" and side == "W") or (f == "N" and side == "E"):
			window.call(b, m, 3.5)
			window.call(b, m, 24.5)
			_on_wall(k, b, half, size, Rect2(11, 9, 10, 7), STONE, 0.4, m, tex)  # air conditioner
			for x in [12.2, 16.2]:
				_on_wall(k, b, half, size, Rect2(x, 10.3, 3.6, 3.6), PANE_DARK, 0.42, m, tex)  # fans
			_on_wall(k, b, half, size, Rect2(17.5, 3, 1.6, 6), PANE, 0.16, m, tex)  # exhaust pipe
		else:
			for i in 4:
				window.call(b, m, 3.5 + i * 7.0)
	# The roof (cels 909 / 911 / 913, west / north / south and east).
	var turned := f == "E" or f == "W"
	match f:
		"N":
			for z in [9.5, 16.5]:
				k.wheel(Vector3((15.5 / 32.0 - 0.5) * w, h + 0.27, (z / 32.0 - 0.5) * w), 0.23, 1.65, STONE_PALE, STONE, 8)  # tanks
			_on_roof(k, w, Rect2(15, 11, 2, 3), h, 0.45, VENT, false)
			for r in [Rect2(6, 9, 1.4, 17), Rect2(6, 9, 3, 1.4), Rect2(24.6, 16, 1.4, 10), Rect2(22, 16, 4, 1.4)]:
				_on_roof(k, w, r, h, 0.14, VENT, false)  # pipes
			for p in [Vector2(16, 3.5), Vector2(21, 3.5), Vector2(26, 3.5), Vector2(10, 22.5), Vector2(15, 22.5), Vector2(20, 22.5)]:
				_on_roof(k, w, Rect2(p, Vector2(1.6, 1.6)), h, 0.08, PANE, false)  # roof lights
		"W":
			_on_roof(k, w, Rect2(1, 1, 30, 22), h, 0.28, STONE, turned, STONE_PALE)  # deck
			_on_roof(k, w, Rect2(4, 4, 24, 16), h, 0.3, STONE_PALE, turned, STONE)
			for x in [10.0, 17.0]:
				_on_roof(k, w, Rect2(x, 8, 5, 5), h + 0.3, 0.1, brick, turned, _shade(brick, 1.0))  # hatches
			for i in 5:
				_on_roof(k, w, Rect2(4 + i * 5.6, 26, 1.6, 1.6), h, 0.08, PANE, turned)
		_:
			for x in [5.0, 17.0]:
				_on_roof(k, w, Rect2(x, 5, 8, 12), h, 0.3, VENT, turned)  # vents
				_on_roof(k, w, Rect2(x + 1.5, 6.5, 5, 9), h, 0.32, STONE_PALE, turned)
				_on_roof(k, w, Rect2(x + 3, 8, 2, 6), h, 0.34, STONE_DARK, turned)
			for r in [Rect2(8.4, 17, 1.6, 4.5), Rect2(20, 17, 1.6, 4.5), Rect2(8.4, 20, 13.2, 1.6)]:
				_on_roof(k, w, r, h, 0.16, VENT, turned)  # pipes
			_on_roof(k, w, Rect2(13, 21, 5, 5), h, 0.2, STONE, turned, PANE)  # skylight
			for x in [5.5, 24.5]:
				_on_roof(k, w, Rect2(x, 24.5, 2, 2), h, 0.08, PANE, turned)
	k.xf = Transform3D.IDENTITY


## Factory after the original's BNO_FACT_* (32.5 px square, 20 px tall, cels 938–950, apron 1064): a two-storey
## concrete block with a team-coloured band between the floors. The door wall has a stair tower on its left; as in
## the original it is on the facing side for east and west facings and the opposite side for north and south. The
## other walls have two big windows up and small panes down. Roof: two raised team-coloured panels (south), the
## same with skylights (north, west), or a pipe running to a hatch (east).
static func _factory(k: MeshKit, brick: Color, shape: String, damaged: bool) -> void:
	var f := _facing(shape, "S")
	var door: String = {"N": "S", "S": "N", "E": "E", "W": "W"}[f]
	var w := 32.5 * PX
	var h := 20.0 * PX
	var half := w * 0.5
	var size := Vector2(w, h)
	k.xf = Transform3D(Basis.IDENTITY, Vector3(0.25, 0, 0.25) * PX)
	_apron(k, half)
	k.box(Vector3(0, h * 0.5, 0), Vector3(w, h, w), STONE.darkened(0.12 if damaged else 0.0), Basis.IDENTITY, STONE)
	_parapet(k, w, h, STONE_LIGHT)
	var band := _olive(brick)
	var mark := _shade(brick, 0.8)
	for side in ["N", "E", "S", "W"]:
		var b := _side_basis(side)
		var m: bool = side == "N"
		if side == door:
			var t := half + 0.16  # the tower's face
			_on_wall(k, b, half, size, Rect2(0.5, 1, 10, 31), STONE.darkened(0.06), 0.16, m)  # stair tower
			_framed(k, b, t, size, Rect2(2.5, 3, 6, 6), STONE_PALE, PANE_DARK, m, 1.2)
			_on_wall(k, b, t, size, Rect2(4.5, 12.5, 2, 1.6), PANE, 0.06, m)  # lamp
			_framed(k, b, t, size, Rect2(2.5, 17, 6, 15), STONE_PALE, _shade(brick, -1.0), m, 1.0)
			_on_wall(k, b, t, size, Rect2(6.6, 24, 0.8, 1.5), STONE_LIGHT, 0.06, m)  # handle
			_framed(k, b, half, size, Rect2(13, 2.5, 16, 8), STONE_PALE, PANE_DARK, m, 2.0)
			_on_wall(k, b, half, size, Rect2(10.5, 12.5, 21.5, 5), band, 0.04, m)
			for x in [15.0, 25.0]:
				_on_wall(k, b, half, size, Rect2(x, 14, 3, 2), mark, 0.07, m)
			_framed(k, b, half, size, Rect2(13, 19.5, 17, 11), STONE_PALE, STONE, m, 1.5)
			_on_wall(k, b, half, size, Rect2(22.5, 22, 2.5, 5), PANE, 0.06, m)
		else:
			for x in [2.0, 18.0]:
				_framed(k, b, half, size, Rect2(x, 2.5, 12, 8), STONE_PALE, PANE_DARK, m, 2.0)
				_framed(k, b, half, size, Rect2(x, 19.5, 12, 11), STONE_PALE, STONE, m, 1.5)
			_on_wall(k, b, half, size, Rect2(0, 12.5, 32, 5), band, 0.04, m)
			for x in [4.0, 14.5, 25.0]:
				_on_wall(k, b, half, size, Rect2(x, 14, 3, 2), mark, 0.07, m)
			for x in [6.5, 14.75, 23.5]:
				_on_wall(k, b, half, size, Rect2(x, 22, 2.5, 5), PANE, 0.06, m)
	# The roof (cels 938 / 940 / 942).
	var turned := f == "E" or f == "W"
	if f == "E":
		for r in [Rect2(4.5, 21.5, 8.5, 6.5), Rect2(18, 21.5, 11, 6.5)]:
			_on_roof(k, w, r, h, 0.12, STONE_PALE, turned)
		for r in [Rect2(7, 8.5, 2, 17), Rect2(7, 23.5, 15.5, 2), Rect2(20.5, 17, 2, 8.5)]:
			_on_roof(k, w, r, h, 0.2, PIPE, turned)  # pipe
		_on_roof(k, w, Rect2(14, 6, 12, 13), h, 0.26, _shade(brick, -1.0), turned, brick)  # hatch
		_on_roof(k, w, Rect2(17, 9, 6, 6), h + 0.26, 0.06, STONE, turned, PANE)
	else:
		for x in [3.0, 17.0]:
			_on_roof(k, w, Rect2(x, 3, 12, 26), h, 0.2, _shade(brick, -1.0), turned, brick)  # panels
			_on_roof(k, w, Rect2(x + 1.5, 4.5, 9, 23), h + 0.2, 0.04, _shade(brick, 0.6), turned)
			if f != "S":
				for y in [7.0, 19.0]:
					_on_roof(k, w, Rect2(x + 3, y, 6, 6), h + 0.2, 0.12, STONE, turned, PANE)  # skylights
	k.xf = Transform3D.IDENTITY


## The barracks' arch (BNO_BNKR_*, 30 px wide and 18 px tall, averaged over the original's slightly lopsided one):
## points up one side as (out from the middle, height).
const ARCH: Array[Vector2] = [Vector2(1.875, 0), Vector2(1.875, 0.75), Vector2(1.5625, 1.375), Vector2(1.0, 2.0), Vector2(0.4375, 2.25)]


## A slab lying on strip `i` of the barracks' arch (ARCH[i] to ARCH[i + 1]) on side `s` (±1 in x): it covers
## fractions `t0`..`t1` up the strip and `z0`..`z1` along the hut.
static func _on_arch(k: MeshKit, i: int, s: float, t0: float, t1: float, z0: float, z1: float, proud: float, color: Color) -> void:
	var a := Vector2(ARCH[i].x * s, ARCH[i].y)
	var b := Vector2(ARCH[i + 1].x * s, ARCH[i + 1].y)
	var t := (b - a).normalized()
	var n := Vector2(s * absf(t.y), absf(t.x))
	var mid := a.lerp(b, (t0 + t1) * 0.5) + n * proud * 0.5
	k.box(Vector3(mid.x, mid.y, (z0 + z1) * 0.5), Vector3(z1 - z0, a.distance_to(b) * (t1 - t0), proud), color, Basis(Vector3(0, 0, 1), Vector3(t.x, t.y, 0), Vector3(n.x, n.y, 0)))


## Barracks after the original's BNO_BNKR_* (30 × 31 px, 18 px tall, cels 997–1009): a Quonset hut. Its arch is
## team-coloured low down, then a row of windows, then pale sheet steel with vents along the ridge; the gables are
## team-coloured brick, the door end on the facing side (a lamp over the door, a window either side, a step), the
## other end with three windows.
static func _barracks(k: MeshKit, brick: Color, shape: String, damaged: bool) -> void:
	k.xf = Transform3D(_side_basis(_facing(shape, "S")), Vector3.ZERO)  # built with the door at the north end
	var half_len := 31.0 * PX * 0.5
	var low := brick.darkened(0.12 if damaged else 0.0)
	var inside := Vector3(0, 1.0, 0)
	# Each strip from the ground up, with the height (0–1) where its upper colour starts.
	var strips := [[low, low, 1.0], [low, SHEET_BLUE, 0.56], [SHEET_BLUE, SHEET_GREY, 0.5], [SHEET_GREY, SHEET_GREY, 1.0]]
	for s in [-1.0, 1.0]:
		for i in strips.size():
			var a := Vector2(ARCH[i].x * s, ARCH[i].y)
			var b := Vector2(ARCH[i + 1].x * s, ARCH[i + 1].y)
			var c := a.lerp(b, strips[i][2])
			for part in [[a, c, strips[i][0]], [c, b, strips[i][1]]]:
				var p: Vector2 = part[0]
				var q: Vector2 = part[1]
				if p.distance_to(q) > 0.001:
					k.quad(Vector3(p.x, p.y, -half_len), Vector3(q.x, q.y, -half_len), Vector3(q.x, q.y, half_len), Vector3(p.x, p.y, half_len), part[2], inside)
		for z in [-0.97, -0.06, 0.85]:
			_on_arch(k, 1, s, 0.62, 0.94, z - 0.24, z + 0.24, 0.03, PANE_DARK)  # windows (cel 1007)
		for z in [-1.45, -0.48, 0.48, 1.45]:
			_on_arch(k, 2, s, 0.06, 0.32, z - 0.14, z + 0.14, 0.05, PIPE)  # vents (cel 1005)
	var r := ARCH[ARCH.size() - 1]
	k.quad(Vector3(-r.x, r.y, -half_len), Vector3(r.x, r.y, -half_len), Vector3(r.x, r.y, half_len), Vector3(-r.x, r.y, half_len), SHEET, inside)
	for z in [-1.45, -0.48, 0.48, 1.45]:
		k.box(Vector3(0, r.y + 0.05, z), Vector3(0.3, 0.1, 0.24), SHEET_BLUE)  # ridge vents (cel 1001)
	# Gables, set 1 px in under the arch.
	var g := half_len - PX
	var gable := _shade(brick, -0.5).darkened(0.12 if damaged else 0.0)
	var poly: Array[Vector2] = []
	for i in range(ARCH.size() - 1, -1, -1):
		poly.append(Vector2(-ARCH[i].x, ARCH[i].y))
	poly.append_array(ARCH)
	for end in [-1.0, 1.0]:
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			k.tri(Vector3(0, 0.9, end * g), Vector3(a.x, a.y, end * g), Vector3(b.x, b.y, end * g), gable, inside)
	var size := Vector2(31.0 * PX, 31.0 * PX)
	var front := Basis.IDENTITY
	_framed(k, front, g, size, Rect2(13, 22, 6, 8.5), _shade(brick, -3.0), _shade(brick, -1.5), false, 0.7)  # door (cel 997)
	_on_wall(k, front, g, size, Rect2(16.3, 25.5, 1, 1.2), STONE_LIGHT, 0.05)
	_on_wall(k, front, g, size, Rect2(15.6, 15.5, 0.8, 2), PANE_DARK, 0.05)  # lamp
	_on_wall(k, front, g, size, Rect2(15, 17.5, 2, 2.5), STONE, 0.14)
	_on_wall(k, front, g, size, Rect2(15.3, 19.5, 1.4, 0.8), PANE, 0.16)
	_on_wall(k, front, g, size, Rect2(10.5, 30, 11, 2), STONE_LIGHT, 0.3)  # step
	for x in [4.5, 21.5]:
		_framed(k, front, g, size, Rect2(x, 23, 6, 4.5), _shade(brick, 0.6), PANE_DARK, false, 0.8)
	for x in [5.0, 13.25, 21.5]:
		_framed(k, _rot_y(PI), g, size, Rect2(x, 23, 5.5, 4.5), _shade(brick, 0.6), PANE_DARK, false, 0.8)  # cel 999
	k.xf = Transform3D.IDENTITY


## A wooden crate on the ground at `c`: a dark lid in a light rim and a dark grip band round it (the original's
## depot crates).
static func _crate(k: MeshKit, c: Vector3, size: Vector3) -> void:
	k.box(c + Vector3(0, size.y * 0.5, 0), size, CRATE, Basis.IDENTITY, Color("5d4d4d"))
	k.box(c + Vector3(0, size.y * 0.55, 0), Vector3(size.x + 0.02, size.y * 0.16, size.z + 0.02), Color("414141"))
	k.box(c + Vector3(0, size.y - 0.03, 0), Vector3(size.x + 0.03, 0.06, size.z + 0.03), Color("a07f54"))  # lid rim
	k.box(c + Vector3(0, size.y + 0.01, 0), Vector3(size.x - 0.1, 0.02, size.z - 0.1), Color("5d4d4d"))  # lid


## A prism: the convex polygon `poly` (x, height) swept along z from `z0` to `z1`, its ends in `end_color`.
static func _extrude(k: MeshKit, poly: Array, z0: float, z1: float, color: Color, end_color: Color, faces: Array = []) -> void:
	var c := Vector2.ZERO
	for p: Vector2 in poly:
		c += p
	c /= poly.size()
	var centre := Vector3(c.x, c.y, (z0 + z1) * 0.5)
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var col: Color = faces[i] if i < faces.size() else color
		k.quad(Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z1), Vector3(a.x, a.y, z1), col, centre)
		for z in [z0, z1]:
			k.tri(Vector3(c.x, c.y, z), Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), end_color, centre)


## A slab lying on the slope from `a` to `b` (x, height), `z0`..`z1` long: it covers fractions `t0`..`t1` of the slope,
## `proud` thick on its upper side.
static func _on_pitch(k: MeshKit, a: Vector2, b: Vector2, t0: float, t1: float, z0: float, z1: float, proud: float, color: Color) -> void:
	var t := (b - a).normalized()
	var n := Vector2(-t.y, t.x) if t.x > 0.0 else Vector2(t.y, -t.x)
	var mid := a.lerp(b, (t0 + t1) * 0.5) + n * proud * 0.5
	k.box(Vector3(mid.x, mid.y, (z0 + z1) * 0.5), Vector3(a.distance_to(b) * (t1 - t0), proud, z1 - z0), color, Basis(Vector3(t.x, t.y, 0), Vector3(n.x, n.y, 0), Vector3(0, 0, 1)))


## Hospital after the original's BNO_HOSP_* (32 × 18 px, 7.5 px back from the tile centre, cels 1012–1026, yard
## 100): a brick house in the team's colour under a lopsided blue-grey slate roof (ridge 2 px off the middle, eaves 11
## and 9 px up) with an orange cross on white on its long slope, a door and two windows with green sills on the
## front, and a concrete yard before it. The east facing is the south one mirrored, the west one turned.
static func _hospital(k: MeshKit, brick: Color, shape: String, damaged: bool) -> void:
	var turn: Basis = {"S": Basis.IDENTITY, "W": _rot_y(-PI / 2), "E": Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(1, 0, 0))}[_facing(shape, "S")]
	k.xf = Transform3D(turn, Vector3.ZERO)  # built facing south (+z)
	# The yard (cel 100): concrete, darker under the house, a step down to the front, a white kerb along the back.
	k.box(Vector3(0, 0.015, -0.66), Vector3(4.0, 0.03, 2.68), STONE)
	k.box(Vector3(0, 0.012, 1.34), Vector3(4.0, 0.024, 1.32), STONE_PALE)
	k.box(Vector3(0, 0.02, -1.97), Vector3(4.0, 0.04, 0.06), SHEET)
	var rng := RandomNumberGenerator.new()
	rng.seed = 100
	for i in 7:
		k.box(Vector3(rng.randf_range(-1.8, 1.8), 0.026, rng.randf_range(0.8, 1.9)), Vector3(0.1, 0.01, 0.1), STONE_LIGHT)
	k.xf = Transform3D(turn, turn * Vector3(0, 0, -7.5 * PX))
	var hd := 9.0 * PX
	var ridge := Vector2(-2.0, 14.0) * PX
	var west := Vector2(-17.0, 11.0) * PX
	var east := Vector2(17.0, 9.0) * PX
	var wall := _shade(brick, -1.0).darkened(0.12 if damaged else 0.0)
	var top_w := lerpf(west.y, ridge.y, 1.0 / 15.0)
	var top_e := lerpf(ridge.y, east.y, 18.0 / 19.0)
	_extrude(k, [Vector2(-2, 0), Vector2(2, 0), Vector2(2, top_e), ridge, Vector2(-2, top_w)], -hd, hd, wall, wall)
	# Slate roof, 1 px over the walls all round (cels 1025, 1024).
	var slate := PIPE
	var over := 10.0 * PX
	_on_pitch(k, west, ridge, 0, 1, -over, over, 0.08, slate)
	_on_pitch(k, ridge, east, 0, 1, -over, over, 0.08, slate)
	for t in [0.2, 0.4, 0.6, 0.8]:
		_on_pitch(k, west, ridge, t - 0.025, t + 0.025, -over, over, 0.11, Color("535978"))  # seams
	for t in [0.06, 0.14, 0.86, 0.94]:
		_on_pitch(k, ridge, east, t - 0.015, t + 0.015, -over, over, 0.11, Color("535978"))
	_on_pitch(k, ridge, east, 0.22, 0.78, -6.25 * PX, 6.25 * PX, 0.1, SHEET_GREY)  # the cross on white
	_on_pitch(k, ridge, east, 0.22, 0.78, -1.5 * PX, 1.5 * PX, 0.12, Color("aa6b44"))
	_on_pitch(k, ridge, east, 0.42, 0.58, -6.25 * PX, 6.25 * PX, 0.12, Color("aa6b44"))
	# Walls (cels 1016 front, 1012 sides; the back as the east facing's three windows).
	var sill := Color("434e2e")
	var frame := _shade(brick, -2.5)
	var front := Vector2(4.0, 16.0 * PX)
	var tex := Vector2(32, 16)
	var s := _rot_y(PI)
	_framed(k, s, hd, front, Rect2(6, 8, 5.5, 8), sill, Color("68493c"), false, 0.7, tex)  # door
	_on_wall(k, s, hd, front, Rect2(9.8, 11.5, 0.8, 1.2), STONE_LIGHT, 0.08, false, tex)
	for x in [16.0, 24.0]:
		_framed(k, s, hd, front, Rect2(x, 7, 5, 5), frame, PANE_DARK, false, 0.8, tex)
		_on_wall(k, s, hd, front, Rect2(x - 0.3, 11.6, 5.6, 1), sill, 0.1, false, tex)
	for x in [5.0, 13.5, 22.0]:
		_framed(k, Basis.IDENTITY, hd, front, Rect2(x, 7, 5, 5), frame, PANE_DARK, true, 0.8, tex)
		_on_wall(k, Basis.IDENTITY, hd, front, Rect2(x - 0.3, 11.6, 5.6, 1), sill, 0.1, true, tex)
	var side := Vector2(2.0 * hd, 16.0 * PX)
	for f in ["E", "W"]:
		for x in [2.0, 9.0]:
			_framed(k, _side_basis(f), 2.0, side, Rect2(x, 7, 5, 5), frame, PANE_DARK, false, 0.8, Vector2(16, 16))
			_on_wall(k, _side_basis(f), 2.0, side, Rect2(x - 0.3, 11.6, 5.6, 1), sill, 0.1, false, Vector2(16, 16))
	k.xf = Transform3D.IDENTITY


## Prison after the original's BNO_PRISON_S (cels 863–870, ground 103): a cell block 16 × 22 px and 15 px tall,
## 7.5 px west and 4.5 px north of the tile centre, on a concrete pad: brick above with four barred windows a side,
## concrete below, a door in a concrete frame to the south and a corrugated roof over it; and a watch tower on the
## tile's north-east corner.
static func _prison(k: MeshKit, brick: Color, damaged: bool) -> void:
	k.xf = Transform3D(Basis.IDENTITY, Vector3(-7.5, 0, -4.5) * PX)
	k.box(Vector3(-0.0625, 0.012, 0.1875), Vector3(2.0, 0.024, 3.25), STONE_PALE)  # pad (cel 103)
	var hx := 1.0
	var hz := 11.0 * PX
	var h := 15.0 * PX
	var mid := h * 8.0 / 16.0
	var wall := _shade(brick, -1.0).darkened(0.12 if damaged else 0.0)
	k.box(Vector3(0, mid * 0.5, 0), Vector3(hx * 2.0, mid, hz * 2.0), VENT.darkened(0.12 if damaged else 0.0))
	k.box(Vector3(0, (mid + h) * 0.5, 0), Vector3(hx * 2.0, h - mid, hz * 2.0), wall)
	k.box(Vector3(0, mid, 0), Vector3(hx * 2.0 + 0.06, 0.07, hz * 2.0 + 0.06), STONE_LIGHT)  # ledge
	var tex := Vector2(32, 16)
	for f in ["E", "W", "N"]:
		var b := _side_basis(f)
		var face := hx if f != "N" else hz
		var size := Vector2(hz * 2.0 if f != "N" else hx * 2.0, h)
		var xs: Array = [3.75, 11.25, 18.75, 26.25] if f != "N" else [9.0, 20.0]
		for x in xs:
			_on_wall(k, b, face, size, Rect2(x, 2, 3, 3), PANE_DARK, 0.03, false, tex)  # barred window
			_on_wall(k, b, face, size, Rect2(x + 1.2, 2, 0.6, 3), Color("414141"), 0.05, false, tex)
			_on_wall(k, b, face, size, Rect2(x, 11, 3, 0.7), STONE_DARK, 0.03, false, tex)  # bolt cross
			_on_wall(k, b, face, size, Rect2(x + 1.15, 10, 0.7, 2.7), STONE_DARK, 0.03, false, tex)
	var s := _rot_y(PI)
	var front := Vector2(hx * 2.0, h)
	var ftex := Vector2(16, 16)
	_on_wall(k, s, hz, front, Rect2(0, 3, 16, 13), VENT, 0.02, false, ftex)  # concrete
	_on_wall(k, s, hz, front, Rect2(2.5, 4, 11, 12), STONE_LIGHT, 0.05, false, ftex)  # door frame
	_on_wall(k, s, hz, front, Rect2(4, 5.5, 8, 10.5), STONE, 0.06, false, ftex)
	_on_wall(k, s, hz, front, Rect2(5, 6.5, 6, 9.5), Color("432e18"), 0.08, false, ftex)
	_on_wall(k, s, hz, front, Rect2(9.3, 11, 0.8, 1.2), STONE_LIGHT, 0.1, false, ftex)
	# Corrugated roof (cel 869), 2 px over the door.
	var rz := PX
	k.box(Vector3(0, h + 0.04, rz), Vector3(hx * 2.0 + 0.06, 0.08, hz * 2.0 + 2.0 * PX), Color("747991"))
	for i in 5:
		k.box(Vector3(0, h + 0.1, -hz + 0.3 + i * (hz * 2.0 - 0.35) / 4.0), Vector3(hx * 2.0 + 0.06, 0.05, 0.1), PANE)
	k.xf = Transform3D.IDENTITY
	_watch_tower(k, brick, Vector3(9.5, 0, -9.5) * PX)


## Where a watch tower stands in its tile, by shape (the original's offsets; the prison's own is north-east).
const WATCH_TOWER_AT := {"BNO_WTOWER_NE": Vector2(-9.5, -9.5), "BNO_WTOWER_NW": Vector2(9.5, -9.5), "BNO_WTOWER_SE": Vector2(-9.5, 9.5), "BNO_WTOWER_SW": Vector2(9.5, 9.5)}


## Watch tower after the original's BNO_WTOWER_* (13 px square, 31 px tall, cels 871–877): a brick cab in the team's
## colour with two windows a side on dark X-braced stilts, under a corrugated roof that overhangs to the south. `at`
## is its offset from the tile centre.
static func _watch_tower(k: MeshKit, brick: Color, at: Vector3) -> void:
	k.xf = Transform3D(Basis.IDENTITY, at)
	var half := 6.5 * PX
	var h := 31.0 * PX
	var cab := 18.4 * PX
	var leg := 1.8 * PX
	var wood := _shade(brick, -4.5)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			k.box(Vector3(x * (half - leg * 0.5), cab * 0.5, z * (half - leg * 0.5)), Vector3(leg, cab, leg), wood)
	for side in 4:
		var b := _rot_y(side * PI / 2)
		for s in [-1.0, 1.0]:
			_beam(k, b * Vector3(-s * (half - leg), 0.2, -half + 0.04), b * Vector3(s * (half - leg), cab - 0.12, -half + 0.04), 0.09, wood)
		k.box(b * Vector3(0, cab * 0.5, -half + 0.02), Vector3(0.14, 0.14, 0.1), STONE_DARK, b)  # bolt where they cross
		k.box(b * Vector3(0, cab - 0.06, -half + 0.05), Vector3(half * 2.0, 0.12, 0.1), wood, b)
	k.box(Vector3(0, (cab + h) * 0.5, 0), Vector3(half * 2.0, h - cab, half * 2.0), _shade(brick, -1.0))
	var size := Vector2(half * 2.0, h)
	var tex := Vector2(16, 32)
	for f in ["N", "E", "S", "W"]:
		var b := _side_basis(f)
		_on_wall(k, b, half, size, Rect2(0, 0, 16, 1.6), _shade(brick, -2.5), 0.03, false, tex)
		for x in [3.0, 9.0]:
			_on_wall(k, b, half, size, Rect2(x, 3, 4, 5), PANE_DARK, 0.03, false, tex)
			_on_wall(k, b, half, size, Rect2(x - 0.3, 8, 4.6, 0.9), Color("414141"), 0.07, false, tex)
	# Corrugated roof (cel 877), 1.5 px over the south side.
	var rz := 0.75 * PX
	var rl := 14.5 * PX
	k.box(Vector3(0, h + 0.04, rz), Vector3(half * 2.0 + 0.08, 0.08, rl), Color("747991"))
	for i in 4:
		k.box(Vector3(-half + 0.22 + i * (half * 2.0 - 0.44) / 3.0, h + 0.1, rz), Vector3(0.09, 0.05, rl), PANE)
	k.xf = Transform3D.IDENTITY


## A flat ragged splash of scorched ground `half` across round `at` (the original draws its burn marks as shadow,
## the ground showing through; ours is the sand darkened). Lay it a little above the sand's bumps.
static func _burn_mark(k: MeshKit, rng: RandomNumberGenerator, at: Vector3, half: Vector2) -> void:
	var scorch := Color(0.22, 0.17, 0.12)
	var rim: Array[Vector3] = []
	for i in 28:
		var a := TAU * i / 28.0
		var r := rng.randf_range(0.55, 1.0) if i % 2 == 0 else rng.randf_range(0.3, 0.55)
		rim.append(at + Vector3(cos(a) * half.x * r, 0, sin(a) * half.y * r))
	for i in rim.size():
		k.tri(at, rim[i], rim[(i + 1) % rim.size()], scorch.darkened(0.15 if i % 3 == 0 else 0.0), at - Vector3(0, 1, 0))


## A low scatter of `n` broken pieces round `at`, within `half` (x, z), lying flat: planks, bricks and chips in
## `colors`.
static func _debris(k: MeshKit, rng: RandomNumberGenerator, at: Vector3, half: Vector2, n: int, colors: Array) -> void:
	for i in n:
		var c: Color = colors[rng.randi() % colors.size()]
		var p := at + Vector3(rng.randf_range(-half.x, half.x), 0, rng.randf_range(-half.y, half.y))
		var turn := _rot_y(rng.randf() * TAU) * _rot_x(rng.randf_range(-0.15, 0.15))
		match rng.randi() % 3:
			0:  # plank
				k.box(p + Vector3(0, 0.035, 0), Vector3(rng.randf_range(0.4, 0.9), 0.05, rng.randf_range(0.08, 0.14)), c, turn)
			1:  # brick or block
				var s := rng.randf_range(0.14, 0.3)
				k.box(p + Vector3(0, s * 0.25, 0), Vector3(s, s * 0.5, s * rng.randf_range(0.6, 1.0)), c, turn)
			_:  # flat chip
				var s := rng.randf_range(0.2, 0.42)
				k.box(p + Vector3(0, 0.02, 0), Vector3(s, 0.03, s * rng.randf_range(0.4, 0.8)), c, turn)


## Blocky stones heaped within `half` of the centre, highest in the middle (a gun tower's or a wall's remains).
static func _stone_heap(k: MeshKit, rng: RandomNumberGenerator, half: Vector2, n: int, rise: float) -> void:
	for i in n:
		var p := Vector3(rng.randf_range(-half.x, half.x), 0, rng.randf_range(-half.y, half.y))
		var mound := clampf(1.0 - maxf(absf(p.x) / half.x, absf(p.z) / half.y), 0.0, 1.0)
		var s := rng.randf_range(0.22, 0.42)
		var c: Color = [STONE_PALE, STONE, STONE_LIGHT, STONE_DARK][rng.randi() % 4]
		k.box(p + Vector3(0, s * 0.3 + mound * rise, 0), Vector3(s, s * 0.6, s * rng.randf_range(0.7, 1.0)), c, _rot_y(rng.randf() * TAU) * _rot_x(rng.randf_range(-0.3, 0.3)))


## A broken wall line along local x from `x0` to `x1` at `z`: low stubs of uneven height with gaps.
static func _foundation(k: MeshKit, rng: RandomNumberGenerator, x0: float, x1: float, z: float, color: Color) -> void:
	var x := x0
	while x < x1 - 0.1:
		var l := minf(rng.randf_range(0.3, 0.8), x1 - x)
		if rng.randf() < 0.78:
			var h := rng.randf_range(0.08, 0.3)
			k.box(Vector3(x + l * 0.5, h * 0.5, z), Vector3(l, h, 0.18), color.darkened(rng.randf_range(0.0, 0.15)))
		x += l + rng.randf_range(0.0, 0.15)


## The hospital's turn for its facing (the east one is the south one mirrored, as in the original).
static func _hospital_turn(shape: String) -> Basis:
	return {"S": Basis.IDENTITY, "W": _rot_y(-PI / 2), "E": Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(1, 0, 0))}[_facing(shape, "S")]


## A destroyed building, after the original's flat debris pictures (BNO_STD_DEST and the DEST_* shapes): a sparse
## low scatter where a house, factory or barracks stood, the hospital's and the prison's broken foundations, a
## heap of stone where a gun tower stood, bent gate leaves in the rubble, and the depots' pads left in place.
## Vehicles drive over all of it, so nothing stands up.
static func _wreckage(k: MeshKit, item: String, shape: String, variant: int, brick: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 53 + shape.hash()
	var stones := [STONE, STONE_PALE, STONE_DARK]
	match item:
		"turret":  # BNO_DESTROYED_TOWER: 44 px of rubble
			k.box(Vector3(0, 0.01, 0), Vector3(4.0, 0.02, 4.0), STONE.darkened(0.08))
			_stone_heap(k, rng, Vector2(2.1, 2.1), 64, 0.3)
		"wall":
			k.xf = Transform3D(Basis.IDENTITY if shape.ends_with("_H") else _rot_y(PI / 2), Vector3.ZERO)
			_stone_heap(k, rng, Vector2(1.9, 0.7), 24, 0.18)
			k.xf = Transform3D.IDENTITY
		"gate":  # BNO_DEST_GATE: rubble and the leaves, bent
			k.xf = Transform3D(Basis.IDENTITY if shape.ends_with("_H") else _rot_y(PI / 2), Vector3.ZERO)
			_stone_heap(k, rng, Vector2(1.8, 0.8), 14, 0.08)
			for s in [-1.0, 1.0]:
				var b := _rot_y(s * rng.randf_range(0.3, 0.7)) * _rot_x(rng.randf_range(0.15, 0.3))
				k.box(Vector3(s * 0.8, 0.1, rng.randf_range(-0.3, 0.3)), Vector3(1.1, 0.08, 0.7), Color("525252"), b)
				k.box(Vector3(s * 0.8, 0.15, rng.randf_range(-0.3, 0.3)), Vector3(0.7, 0.04, 0.45), _shade(brick, -2.0), b)
			k.box(Vector3(0.2, 0.03, 0.6), Vector3(1.6, 0.05, 0.08), DARK, _rot_y(0.25))  # rail
			k.xf = Transform3D.IDENTITY
		"fuelDepot":  # BNO_DEST_FUEL: the tank's burnt ring and torn plates; the pad stays
			k.xf = Transform3D(_entry_basis(shape), Vector3.ZERO)
			k.box(Vector3(0, 0.03, 0.4), Vector3(3.9, 0.06, 3.1), CONCRETE.darkened(0.15))
			var tz := 5.0 * PX
			_burn_mark(k, rng, Vector3(0, 0.065, tz), Vector2(1.8, 1.6))  # where the tank burnt
			for i in 7:  # its torn plates, thrown
				var a := rng.randf() * TAU
				var d := rng.randf_range(0.3, 1.4)
				k.box(Vector3(cos(a) * d, 0.1, tz + sin(a) * d), Vector3(rng.randf_range(0.3, 0.55), 0.05, rng.randf_range(0.15, 0.3)), Color("828282").darkened(rng.randf_range(0.0, 0.35)), _rot_y(rng.randf() * TAU) * _rot_x(rng.randf_range(-0.5, 0.5)))
			_debris(k, rng, Vector3(0, 0.07, tz), Vector2(1.5, 1.3), 10, [Color("939393"), Color("626262"), _shade(brick, -1.0), Color(0.3, 0.35, 0.6)])
			_depot_pad(k)
			k.xf = Transform3D.IDENTITY
		"ammoDepot":  # BNO_DEST_AMMO: posts down, the tarp in shreds, broken crates; the pad stays
			k.xf = Transform3D(_rot_y(PI), Vector3.ZERO)
			var ground := STONE.lightened(0.12)
			k.box(Vector3(0, 0.03, 5.0 * PX), Vector3(3.6, 0.06, 2.75), ground)
			_debris(k, rng, Vector3(0, 0.06, 0.6), Vector2(1.6, 1.2), 8, [Color("6c4b22"), PLANK, Color("573c1d")])
			_debris(k, rng, Vector3(0, 0.06, 0.6), Vector2(1.5, 1.1), 6, [brick, _shade(brick, -1.0)])
			_debris(k, rng, Vector3(0, 0.06, 0.4), Vector2(1.4, 1.0), 6, [CRATE, Color("5d4d4d")])
			_depot_pad(k, ground)
			k.xf = Transform3D.IDENTITY
		"buildingHospital":  # BNO_DEST_HOSP: the walls' foundations, a roof's slates, the yard
			var turn := _hospital_turn(shape)
			k.xf = Transform3D(turn, Vector3.ZERO)
			k.box(Vector3(0, 0.015, -0.66), Vector3(4.0, 0.03, 2.68), STONE)
			k.box(Vector3(0, 0.012, 1.34), Vector3(4.0, 0.024, 1.32), STONE_PALE)
			k.xf = Transform3D(turn, turn * Vector3(0, 0, -7.5 * PX))
			var hd := 9.0 * PX
			for z in [-hd, hd]:
				_foundation(k, rng, -2.0, 2.0, z, VENT)
			k.xf = Transform3D(turn * _rot_y(PI / 2), turn * Vector3(0, 0, -7.5 * PX))
			for x in [-2.0, 2.0]:
				_foundation(k, rng, -hd, hd, x, VENT)
			k.xf = Transform3D(turn, turn * Vector3(0, 0, -7.5 * PX))
			_debris(k, rng, Vector3.ZERO, Vector2(1.9, 1.3), 10, [PIPE, Color("535978"), STONE])
			for i in 2:
				k.blob(Vector3(rng.randf_range(-1.2, 1.2), 0.12, rng.randf_range(-0.6, 0.6)), Vector3(0.3, 0.14, 0.24), _shade(brick, -1.5), rng.randi(), 0.3)
			k.xf = Transform3D.IDENTITY
		"buildingPrison":  # BNO_DEST_OUTPOST: concrete broken up in a heap
			_debris(k, rng, Vector3.ZERO, Vector2(1.1, 1.1), 22, [STONE, STONE_DARK, PANE_DARK, VENT])
			_debris(k, rng, Vector3.ZERO, Vector2(0.9, 0.9), 4, [_olive(brick), PANE])
		"buildingGuardTower":
			if WATCH_TOWER_AT.has(shape):  # BNO_DEST_WTOWER: the stilts and cab in pieces round where it stood
				var at: Vector2 = WATCH_TOWER_AT[shape]
				_watch_tower_wreck(k, rng, Vector3(at.x, 0, at.y) * PX, brick)
			else:  # BNO_DEST_PRISON: the cell block's foundation, its roof sheets, and the corner tower down
				k.xf = Transform3D(Basis.IDENTITY, Vector3(-7.5, 0, -4.5) * PX)
				k.box(Vector3(-0.0625, 0.012, 0.1875), Vector3(2.0, 0.024, 3.25), STONE_PALE)
				for z in [-11.0 * PX, 11.0 * PX]:
					_foundation(k, rng, -1.0, 1.0, z, VENT)
				k.xf = Transform3D(_rot_y(PI / 2), Vector3(-7.5, 0, -4.5) * PX)
				for x in [-1.0, 1.0]:
					_foundation(k, rng, -11.0 * PX, 11.0 * PX, x, VENT)
				k.xf = Transform3D(Basis.IDENTITY, Vector3(-7.5, 0, -4.5) * PX)
				_debris(k, rng, Vector3.ZERO, Vector2(0.9, 1.2), 6, [Color("747991"), PANE, _shade(brick, -1.0)])
				k.xf = Transform3D.IDENTITY
				_watch_tower_wreck(k, rng, Vector3(9.5, 0, -9.5) * PX, brick)
		"flagBuilding":  # BNO_DEST_FLAG: the bunker's corners left standing low
			var stone := Color(0.71, 0.7, 0.67)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var c := Vector3(sx * 1.45, 0, sz * 1.35)
					var hh := rng.randf_range(0.25, 0.5)
					k.box(c + Vector3(-sx * 0.25, hh * 0.5, 0), Vector3(0.6, hh, 0.22), stone)
					k.box(c + Vector3(0, hh * 0.4, -sz * 0.22), Vector3(0.22, hh * 0.8, 0.5), stone.darkened(0.08))
			_debris(k, rng, Vector3.ZERO, Vector2(1.4, 1.3), 8, [stone, stone.darkened(0.2), _shade(brick, -1.0)])
		_:  # BNO_STD_DEST: houses, factories and barracks
			var colors: Array = [brick, _shade(brick, -1.5), STONE, STONE_DARK, Color("61441f")]
			if shape.begins_with("BNO_FACT"):
				colors = [STONE, STONE_PALE, STONE_DARK, _olive(brick)]
			elif shape.begins_with("BNO_BNKR"):
				colors = [brick, SHEET_GREY, SHEET_BLUE, STONE]
			_debris(k, rng, Vector3.ZERO, Vector2(2.2, 2.2), 16, colors)


## A watch tower fallen at `at`: its stilts and braces lying across each other, bits of its cab and roof.
static func _watch_tower_wreck(k: MeshKit, rng: RandomNumberGenerator, at: Vector3, brick: Color) -> void:
	var wood := _shade(brick, -4.5)
	for i in 6:
		var a := rng.randf() * TAU
		var c := at + Vector3(rng.randf_range(-0.7, 0.7), 0.05, rng.randf_range(-0.7, 0.7))
		k.box(c, Vector3(rng.randf_range(1.0, 1.9), 0.1, 0.12), wood, _rot_y(a) * _rot_z(rng.randf_range(-0.12, 0.12)))
	_debris(k, rng, at, Vector2(0.8, 0.8), 6, [_shade(brick, -1.0), Color("747991"), PANE_DARK])


## A damaged building's scorch: soot spread on its roof where the hit landed. The original shows no change at all;
## this tells a hit building from a whole one without changing its shape. Roofs as [height px, x px, z px, size].
const SOOT_ON := {"BNO_BLDG": [15.0, 0.0, 0.0, 1.0], "BNO_FACT": [20.0, 0.0, 0.0, 1.0], "BNO_BNKR": [18.0, 0.0, 0.0, 0.42], "BNO_OUTPOST": [20.0, 0.0, 0.0, 0.5], "BNO_PRISON_S": [15.0, -7.5, -4.5, 0.6]}


static func _damage_marks(k: MeshKit, shape: String, variant: int) -> void:
	var spot: Array = []
	for prefix in SOOT_ON:
		if shape.begins_with(prefix):
			spot = SOOT_ON[prefix]
	if shape == "":
		spot = SOOT_ON["BNO_BLDG"]
	if spot.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = variant + 101
	var top := Vector3(spot[1] * PX, spot[0] * PX + 0.025, spot[2] * PX)
	var size: float = spot[3]
	for i in 3:
		var p := top + Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * size
		k.blob(p, Vector3(rng.randf_range(0.35, 0.6), 0.015, rng.randf_range(0.3, 0.5)) * size, Color(0.13, 0.12, 0.11).lightened(rng.randf_range(0.0, 0.12)), variant * 3 + i, 0.35)


## Tent after the original's BNO_TENT_* (12 × 16 px, 10 px tall, cels 895–898): a small ridge tent in the team's
## colour with a fold across each side, the ridge along the tile (V: north–south, H: east–west) and the flap open
## at the south or east end.
static func _tent(k: MeshKit, brick: Color, vertical: bool) -> void:
	k.xf = Transform3D(Basis.IDENTITY if vertical else _rot_y(PI / 2), Vector3.ZERO)  # built with the ridge along z
	var hw := 6.0 * PX
	var hl := 8.0 * PX
	var h := 10.0 * PX
	var canvas := _shade(brick, -2.0)
	_extrude(k, [Vector2(-hw, 0), Vector2(hw, 0), Vector2(0, h)], -hl, hl, canvas, _shade(brick, -2.6))
	for s in [-1.0, 1.0]:
		var foot := Vector2(s * hw, 0)
		_on_pitch(k, foot, Vector2(0, h), 0.42, 0.5, -hl + 0.15, hl - 0.15, 0.02, _shade(brick, -0.8))  # fold
		_on_pitch(k, foot, Vector2(0, h), 0.02, 0.07, -hl, hl, 0.03, _shade(brick, -3.0))  # hem
	k.tri(Vector3(-hw * 0.45, 0.01, hl + 0.01), Vector3(hw * 0.45, 0.01, hl + 0.01), Vector3(0, h * 0.62, hl + 0.01), PANE_DARK, Vector3(0, 0.3, 0))  # open flap
	k.box(Vector3(0, h + 0.02, 0), Vector3(0.06, 0.06, hl * 2.0 + 0.14), WOOD.darkened(0.3))  # ridge pole
	k.xf = Transform3D.IDENTITY


## The original's yellower team shade on the gun tower's rim (#8b6527 for brown, #4d790f for green).
static func _gold(c: Color) -> Color:
	return Color(minf(c.r * 1.03, 1.0), minf(c.g * 1.3, 1.0), c.b * 0.8)


## A slab on a sloping face, placed by texel rect on the original's texture for it (`tex` texels; 32 × 32 on a
## tower): the face runs from `foot` out from the centre at the ground to `head` out at height `h`, on the north side,
## and `b` turns it. Its width follows the slope (a pyramid), or is `span` throughout (a wall).
static func _on_slope(k: MeshKit, b: Basis, foot: float, head: float, h: float, r: Rect2, color: Color, proud: float, span := 0.0, tex := Vector2(32, 32)) -> void:
	var up := Vector3(0, h, foot - head).normalized()
	var n := Vector3(0, foot - head, -h).normalized()
	var y := h * (1.0 - (r.position.y + r.end.y) * 0.5 / tex.y)
	var out := lerpf(foot, head, y / h)
	var width := span if span > 0.0 else out * 2.0
	var u := ((r.position.x + r.end.x) * 0.5 / tex.x - 0.5) * width
	var slant := Vector2(h, foot - head).length()
	k.box(b * (Vector3(-u, y, -out) + n * proud * 0.5), Vector3(r.size.x / tex.x * width, r.size.y / tex.y * slant, proud), color, b * Basis(Vector3.RIGHT, up, n))


## Gun tower base after the original's BNO_TOWER and BNO_LARGE_TOWER (cels 832–840, ground 97): a grey concrete
## pyramid from the whole tile up to 18 px square at 24 px (the large one narrower and taller, stopped under its gun
## at 29 px), a team-coloured band and badge at the top of each face, a recessed door and two vents below, and a
## team-coloured rim round the gun ring on top. Damaged (BNO_DMG_TOWER, cels 1932–1937): broken off low and
## jagged, rubble on the stump and round its foot; the gun is gone.
static func _gun_tower(k: MeshKit, brick: Color, damaged: bool, large: bool) -> void:
	var foot := 2.0
	var top := TURRET_BASE_H + (LARGE_TOWER_LIFT if large else 0.0)
	var head := (lerpf(16.0, 6.083, 29.0 / 34.0) if large else 9.0) * PX
	k.box(Vector3(0, 0.01, 0), Vector3(4.0, 0.02, 4.0), STONE.darkened(0.08))  # ground (cel 97)
	if damaged:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1932
		var cut := 1.1
		var w := lerpf(foot, head, cut / top)
		k.taper(Vector3.ZERO, Vector2(foot, foot) * 2.0, Vector2(w, w) * 2.0, cut, STONE_PALE, Basis.IDENTITY, Vector2.ZERO, STONE)
		for side in 4:
			var b := _rot_y(side * PI / 2)
			for i in 4:
				# Jagged teeth of wall left standing along each edge, leaning in with the slope.
				var hh := rng.randf_range(0.2, 0.75)
				var x := -w + 0.3 + i * (w * 2.0 - 0.6) / 3.0
				var out := lerpf(foot, head, (cut + hh * 0.5) / top)
				k.box(b * Vector3(x, cut + hh * 0.5, -out + 0.18), Vector3(rng.randf_range(0.35, 0.6), hh, 0.36), STONE_PALE.darkened(rng.randf_range(0.0, 0.15)), b * _rot_x(-0.26))
		for i in 6:
			k.blob(Vector3(rng.randf_range(-0.8, 0.8), cut + 0.05, rng.randf_range(-0.8, 0.8)), Vector3(0.28, 0.12, 0.24), STONE.darkened(rng.randf_range(0.0, 0.3)), rng.randi(), 0.35)
		for i in 14:
			var a := rng.randf() * TAU
			var r := rng.randf_range(2.0, 2.7)
			k.blob(Vector3(cos(a) * r, 0.06, sin(a) * r), Vector3.ONE * rng.randf_range(0.1, 0.22), STONE.darkened(rng.randf_range(-0.1, 0.35)), rng.randi(), 0.3)
		return
	k.taper(Vector3.ZERO, Vector2(foot, foot) * 2.0, Vector2(head, head) * 2.0, top, STONE_PALE, Basis.IDENTITY, Vector2.ZERO, STONE)
	for side in 4:
		var b := _rot_y(side * PI / 2)
		_on_slope(k, b, foot, head, top, Rect2(0, 0, 32, 2.5), brick, 0.04)  # band
		_on_slope(k, b, foot, head, top, Rect2(12, 2, 8, 6), _shade(brick, -1.0), 0.07)  # badge
		_on_slope(k, b, foot, head, top, Rect2(14.5, 3.5, 3, 2.5), _shade(brick, -3.5), 0.08)
		_on_slope(k, b, foot, head, top, Rect2(11, 12, 10, 15), STONE, 0.06)  # door, set in
		_on_slope(k, b, foot, head, top, Rect2(12.5, 13.5, 7, 12.5), VENT, 0.02)
		for x in [11.5, 18.5]:
			_on_slope(k, b, foot, head, top, Rect2(x, 28, 2, 2), PANE_DARK, 0.04)  # vents
		k.box(b * Vector3(0.12, top + 0.04, -head + 0.12), Vector3(head * 2.0 - 0.24, 0.08, 0.24), _gold(brick), b)  # rim
	k.box(Vector3(0, top + 0.01, 0), Vector3(head * 2.0 - 0.2, 0.02, head * 2.0 - 0.2), STONE.darkened(0.1))
	k.cylinder(Vector3(0, top, 0), 0.72, 0.72, TURRET_HEAD_Y - TURRET_BASE_H, 12, Color("414141"))  # gun ring


## Outpost after the original's BNO_OUTPOST (16 px square, 20 px tall, cels 948–956, roof 877): a small two-storey
## concrete tower with a team-coloured band, two windows up on every side, a big slatted door to the south and a
## corrugated blue-grey roof.
static func _outpost(k: MeshKit, brick: Color, damaged: bool) -> void:
	var w := 16.0 * PX
	var h := 20.0 * PX
	var half := w * 0.5
	var size := Vector2(w, h)
	k.box(Vector3(0, h * 0.5, 0), Vector3(w, h, w), STONE.darkened(0.12 if damaged else 0.0), Basis.IDENTITY, Color("747991"))
	for i in 6:
		k.box(Vector3(-0.8 + i * 0.32, h + 0.03, 0), Vector3(0.12, 0.06, w), PANE)  # corrugations
	var band := _olive(brick)
	var mark := _shade(brick, 0.8)
	for side in ["N", "E", "S", "W"]:
		var b := _side_basis(side)
		var m: bool = side == "N"
		_on_wall(k, b, half, size, Rect2(0, 0, 32, 1.2), STONE_LIGHT, 0.04, m)  # rim
		for x in [3.0, 19.0]:
			_framed(k, b, half, size, Rect2(x, 2.5, 10, 8), STONE_PALE, PANE_DARK, m, 2.0)
		_on_wall(k, b, half, size, Rect2(0, 12, 32, 5), band, 0.04, m)
		if side == "S":
			_on_wall(k, b, half, size, Rect2(8, 13, 16, 19), STONE_PALE, 0.07, m)  # door frame
			_on_wall(k, b, half, size, Rect2(10, 16, 12, 16), _shade(brick, -2.6), 0.09, m)
			for i in 4:
				_on_wall(k, b, half, size, Rect2(10.5, 18 + i * 3.5, 11, 0.8), _shade(brick, -1.0), 0.1, m)  # slats
			for x in [3.0, 26.0]:
				_on_wall(k, b, half, size, Rect2(x, 14, 3, 2), mark, 0.07, m)
				_framed(k, b, half, size, Rect2(x - 0.5, 19, 4, 10), STONE_PALE, PANE_DARK, m, 1.0)
		else:
			for x in [4.0, 14.5, 25.0]:
				_on_wall(k, b, half, size, Rect2(x, 13.5, 3, 2), mark, 0.07, m)
			_framed(k, b, half, size, Rect2(3, 19.5, 26, 11), STONE_PALE, STONE, m, 1.5)
			for x in [8.0, 21.5]:
				_on_wall(k, b, half, size, Rect2(x, 22, 2.5, 5), PANE, 0.06, m)


## Rotating gun head (yaw on the node, its tubes along −Z) after the original's turret head (16 px square, 3.5 px
## tall, cels 847–851): a flat housing in the team's colour with stepped panels on top and a red lamp at its front
## edge, a rack of five rocket tubes lying over the front, and tube ends across the back. Every head shares its team's
## mesh (a big map has 500 turrets).
static func turret_head(team: int) -> Node3D:
	var head := Node3D.new()
	head.name = "TurretHead"
	var mi := MeshInstance3D.new()
	mi.name = "Head"
	mi.mesh = _turret_head_mesh(team)
	head.add_child(mi)
	return head


static func _turret_head_mesh(team: int) -> Mesh:
	var key := "turret_head|%d" % team
	if _cache.has(key):
		return _cache[key]
	var k := MeshKit.new()
	var brick := TeamPalette.body(team)
	var h := 3.5 * PX
	# The housing: the back 13 px, its front sloping in under the tubes (profile across, swept along x).
	k.xf = Transform3D(_rot_y(-PI / 2), Vector3.ZERO)
	_extrude(k, [Vector2(-0.125, 0), Vector2(1.0, 0), Vector2(1.0, h), Vector2(-0.625, h)], -1.0, 1.0, _shade(brick, -1.0), _shade(brick, -1.5))
	k.xf = Transform3D.IDENTITY
	k.box(Vector3(0, h + 0.015, 0.375), Vector3(1.9, 0.03, 1.15), brick, Basis.IDENTITY, _shade(brick, 0.8))  # light frame
	k.box(Vector3(0, h + 0.035, 0.4), Vector3(1.5, 0.03, 0.85), _shade(brick, -1.0))
	k.box(Vector3(0, h + 0.055, 0.42), Vector3(1.0, 0.03, 0.5), _olive(brick))
	k.box(Vector3(0, h + 0.04, -0.19), Vector3(0.26, 0.08, 0.14), RED)  # lamp (the original's red dot)
	k.blob(Vector3(0, h + 0.08, -0.19), Vector3(0.1, 0.05, 0.07), RED.lightened(0.2), 7, 0.0)
	for i in 5:  # rocket tubes over the front, mouths dark
		var x := -0.8 + i * 0.4
		k.cylinder(Vector3(x, h - 0.17, -0.12), 0.17, 0.17, 0.88, 8, STONE_DARK, _rot_x(-PI / 2), Color("202020"))
		k.box(Vector3(x, h - 0.17, -0.55), Vector3(0.36, 0.36, 0.08), VENT)  # band round the rack
	for i in 4:  # tube ends across the back (cel 851)
		k.box(Vector3(-0.6 + i * 0.4, h * 0.5, 1.0), Vector3(0.26, 0.26, 0.04), PANE_DARK)
	_cache[key] = k.commit()
	return _cache[key]


## Bridge deck for one cell, axis EW (along x) or NS.
static func bridge_deck(ew: bool, abutment: bool = false) -> Mesh:
	var key := "deck|%s|%s" % [ew, abutment]
	if _cache.has(key):
		return _cache[key]
	var k := MeshKit.new()
	k.xf = Transform3D(Basis.IDENTITY if ew else _rot_y(PI / 2), Vector3.ZERO)
	for i in 8:
		k.box(Vector3(-1.75 + i * 0.5, 0.0, 0), Vector3(0.48, 0.18, 3.0), WOOD.lightened(0.1 + 0.05 * (i % 2)))  # planks
	for s in [-1.0, 1.0]:
		k.box(Vector3(0, -0.2, s * 1.1), Vector3(4.02, 0.3, 0.3), WOOD.darkened(0.25))  # stringers
		k.box(Vector3(0, 0.55, s * 1.5), Vector3(4.02, 0.1, 0.1), WOOD.darkened(0.15))  # rail
		for x in [-1.5, 0.5]:
			k.box(Vector3(x, 0.3, s * 1.5), Vector3(0.14, 0.6, 0.14), WOOD.darkened(0.3))
	if abutment:
		k.box(Vector3(0, -0.6, 0), Vector3(4.02, 1.0, 3.3), CONCRETE.darkened(0.2))  # abutment over the shore
	else:
		k.box(Vector3(0.5, -1.0, 0), Vector3(0.35, 1.6, 2.4), WOOD.darkened(0.4))  # trestle
	k.box(Vector3(0.5, -0.8, 0), Vector3(0.12, 0.12, 2.6), WOOD.darkened(0.35), _rot_x(0.6))
	var mesh := k.commit()
	_cache[key] = mesh
	return mesh


## What's left of a broken bridge span on one side (`sub_402EA0`: a stub only toward a neighbour that still stands):
## half the deck (its planks, stringers, rail and posts) from the cell's edge on `side` (+1: east for EW, north for
## NS; −1: west or south) to a splintered edge at the middle, two planks hanging into the gap.
static func bridge_stub(ew: bool, side: float) -> Mesh:
	var key := "stub|%s|%d" % [ew, int(side)]
	if _cache.has(key):
		return _cache[key]
	var k := MeshKit.new()
	k.xf = Transform3D(Basis.IDENTITY if ew else _rot_y(PI / 2), Vector3.ZERO)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + int(side) + (10 if ew else 0)
	for i in 3:  # whole planks from the edge in, stopping short of the middle so the break shows
		k.box(Vector3(side * (1.75 - i * 0.5), 0.0, 0), Vector3(0.48, 0.18, 3.0), WOOD.lightened(0.1 + 0.05 * (i % 2)))
	k.box(Vector3(side * 0.42, -0.12, rng.randf_range(-0.6, 0.6)), Vector3(0.44, 0.16, rng.randf_range(1.2, 1.9)), WOOD.lightened(0.1), _rot_z(side * 0.35))  # the broken one, sagging
	for s in [-1.0, 1.0]:
		var reach := rng.randf_range(1.35, 1.6)  # stringers and rail snap at slightly different places
		k.box(Vector3(side * (2.01 - reach * 0.5), -0.2, s * 1.1), Vector3(reach, 0.3, 0.3), WOOD.darkened(0.25))
		k.box(Vector3(side * (2.01 - reach * 0.45), 0.55, s * 1.5), Vector3(reach * 0.9, 0.1, 0.1), WOOD.darkened(0.15))
		k.box(Vector3(side * 1.5, 0.3, s * 1.5), Vector3(0.14, 0.6, 0.14), WOOD.darkened(0.3))  # post
		k.box(Vector3(side * 0.5, -0.6, s * 0.6), Vector3(0.44, 0.14, 0.9), WOOD.darkened(rng.randf_range(0.0, 0.3)), _rot_z(side * rng.randf_range(0.9, 1.3)))  # hanging plank
	if side > 0.0:
		k.box(Vector3(0.5, -1.0, 0), Vector3(0.35, 1.6, 2.4), WOOD.darkened(0.4))  # the cell's trestle stands on this half
		k.box(Vector3(0.5, -0.8, 0), Vector3(0.12, 0.12, 2.6), WOOD.darkened(0.35), _rot_x(0.6))
	var mesh := k.commit()
	_cache[key] = mesh
	return mesh


## Idle-punishment gun drone: a squat flying pod with four ducted rotors ("Rotor*" nodes spin), twin guns and a
## red eye. Faces local −Z.
static func drone() -> Node3D:
	var root := Node3D.new()
	root.name = "Drone"
	var body_mi := MeshInstance3D.new()
	body_mi.name = "Body"
	body_mi.mesh = _drone_mesh()
	root.add_child(body_mi)
	for s in [-1.0, 1.0]:
		for z in [-0.6, 0.6]:
			var rotor := Node3D.new()
			rotor.name = "Rotor"
			rotor.position = Vector3(s * 1.05, 0.04, z * 1.1)
			var blades := MeshInstance3D.new()
			blades.name = "Blades"
			blades.mesh = _drone_blades_mesh()
			rotor.add_child(blades)
			root.add_child(rotor)
	root.scale = Vector3.ONE * 1.2
	return root


## The drone's body and its rotor blades, built once (a drone launched mid-match no longer builds them then).
static func _drone_mesh() -> Mesh:
	if _cache.has("drone"):
		return _cache["drone"]
	var k := MeshKit.new()
	var body := Color(0.32, 0.33, 0.36)
	k.taper(Vector3(0, -0.25, 0), Vector2(1.0, 1.4), Vector2(0.8, 1.0), 0.5, body, Basis.IDENTITY, Vector2(0, 0.1))
	k.cylinder(Vector3(0, 0.25, 0.05), 0.35, 0.25, 0.2, 8, body.lightened(0.1))
	k.blob(Vector3(0, -0.05, -0.7), Vector3(0.18, 0.14, 0.1), Color(1.0, 0.15, 0.1), 2, 0.0)  # eye
	for s in [-1.0, 1.0]:
		k.cylinder(Vector3(s * 0.35, -0.2, -0.5), 0.06, 0.06, 0.7, 6, DARK, _rot_x(-PI / 2))  # guns
		for z in [-0.6, 0.6]:
			k.box(Vector3(s * 0.75, 0.05, z * 0.8), Vector3(0.7, 0.08, 0.12), body.darkened(0.2), _rot_y(s * z))  # arms
			for a in 10:
				var b := _rot_y(TAU * a / 10.0)
				k.box(Vector3(s * 1.05, -0.02, z * 1.1) + b * Vector3(0, 0, 0.42), Vector3(0.27, 0.14, 0.05), body.darkened(0.25), b)  # duct ring
	_cache["drone"] = k.commit()
	return _cache["drone"]


static func _drone_blades_mesh() -> Mesh:
	if _cache.has("drone_blades"):
		return _cache["drone_blades"]
	var r := MeshKit.new()
	r.box(Vector3.ZERO, Vector3(0.75, 0.02, 0.1), DARK.lightened(0.2))
	r.box(Vector3.ZERO, Vector3(0.1, 0.02, 0.75), DARK.lightened(0.2))
	_cache["drone_blades"] = r.commit()
	return _cache["drone_blades"]


## The map submarine: a dark hull with a conning tower and a missile hatch; the hazard raises and lowers it.
static func submarine() -> Node3D:
	var root := Node3D.new()
	root.name = "Submarine"
	var k := MeshKit.new()
	var hull := Color(0.18, 0.2, 0.22)
	k.taper(Vector3(0, 0, 0), Vector2(1.6, 9.0), Vector2(1.4, 8.0), 1.1, hull)
	k.cylinder(Vector3(0, 0.0, -4.5), 0.8, 0.0, 1.6, 8, hull, _rot_x(-PI / 2))  # bow
	k.taper(Vector3(0, 1.1, -0.6), Vector2(0.9, 2.2), Vector2(0.7, 1.6), 1.3, hull.lightened(0.08))  # tower
	k.box(Vector3(0, 1.9, -0.6), Vector3(1.6, 0.08, 0.5), hull)  # planes
	k.box(Vector3(0, 1.15, 1.6), Vector3(0.9, 0.06, 1.0), RED.darkened(0.4))  # hatch
	k.box(Vector3(0, 0.4, 4.4), Vector3(2.4, 0.08, 0.5), hull)  # tail fins
	k.box(Vector3(0, 0.7, 4.4), Vector3(0.08, 1.0, 0.6), hull)
	k.cylinder(Vector3(0, 2.4, -0.9), 0.05, 0.05, 0.9, 5, METAL)  # periscope
	root.add_child(k.instance("Hull"))
	return root


## One half of the bunker pad's hatch (half the opening, its seam side at local +x for the left half, −x for the
## right), with its half of the lock plate. The halves slide apart under the frame for the lift (`TerrainView`).
static func pad_door(team: int, side: float = -1.0, lit: bool = false) -> Mesh:
	var key := "pad_door|%d|%d|%s" % [team, int(side), lit]
	if not _cache.has(key):
		var k := MeshKit.new()
		_hatch_half(k, team, side, lit)
		_cache[key] = k.commit()
	return _cache[key]


## The lift's deck, which carries a vehicle up and down the shaft: the hatch over again, in one piece (the original's
## deck cels 829 and 830 are the hatch's picture, the one face of the record `0x455680` that `sub_437A10` draws at
## the lift's height with the vehicle on it). Up, it lies where the shut hatch does and is it.
static func pad_deck(team: int, lit: bool = false) -> Mesh:
	var key := "pad_deck|%d|%s" % [team, lit]
	if not _cache.has(key):
		var k := MeshKit.new()
		for side: float in [-1.0, 1.0]:
			k.xf = Transform3D(Basis.IDENTITY, Vector3(side * SHAFT_HALF * 0.5, 0, 0))
			_hatch_half(k, team, side, lit)
		_cache[key] = k.commit()
	return _cache[key]


static func _hatch_half(k: MeshKit, team: int, side: float, lit: bool) -> void:
	# One flat plate in the team's colour (half the opening, `SHAFT_HALF` × twice that; no seams, which read as
	# planks in brown), inner edge at local +x for the left half, −x for the right, darker along its outer edges
	# where the frame shades it. A slightly darker shade of the team colour; while the player can go down (`lit`) a
	# light falls on the middle of it, fading to that shade at the frame, and the lock plate shines.
	var paint := team_color(team).darkened(0.12)
	var inner := -side
	var h := SHAFT_HALF
	k.box(Vector3(0, 0.02, 0), Vector3(h, 0.1, h * 2.0), paint.darkened(0.3))
	k.box(Vector3(inner * 0.06, 0.025, 0), Vector3(h - 0.12, 0.1, h * 2.0 - 0.2), paint)
	if lit:
		for i in 4:
			var size := Vector2(h - 0.2, h * 2.0 - 0.36) * (1.0 - i * 0.13)
			k.box(Vector3(inner * (h - size.x) * 0.5, 0.025 + (i + 1) * 0.004, 0), Vector3(size.x, 0.1, size.y), paint.lerp(Color("c8aa78"), (i + 1) * 0.17))
	# The lock plate (14 × 9 px, `PAD_SCALE` times), each half carrying its pieces (pad coordinates shifted to
	# this half's), bolted at the corners; the right half carries the dark line of the seam.
	var steel := Color(0.62, 0.62, 0.63) if lit else Color(0.38, 0.38, 0.39)
	var sc := PAD_SCALE
	var dx := -side * h * 0.5
	for r in (LOCK_PLATE_LEFT if side < 0.0 else LOCK_PLATE_RIGHT):
		k.box(Vector3((r[0] + r[1]) * 0.5 * sc + dx, 0.1, (r[2] + r[3]) * 0.5 * sc), Vector3((r[1] - r[0]) * sc, 0.06, (r[3] - r[2]) * sc), steel.darkened(0.3), Basis.IDENTITY, steel)
	for b in [Vector2(-0.6, -0.33), Vector2(-0.6, 0.33), Vector2(0.6, -0.33), Vector2(0.6, 0.33)]:
		if signf(b.x) == side:
			k.box(Vector3(b.x * sc + dx, 0.135, (b.y + 0.07) * sc), Vector3(0.14, 0.01, 0.05) * sc, steel.darkened(0.5))  # shadow
			k.box(Vector3(b.x * sc + dx, 0.15, b.y * sc), Vector3(0.12 * sc, 0.04, 0.1 * sc), steel.lightened(0.3))
	if side > 0.0:
		for s in LOCK_PLATE_SEAM:
			k.box(Vector3((s[0] + s[1]) * 0.5 * sc + dx, 0.132, (s[2] + s[3]) * 0.5 * sc), Vector3((s[1] - s[0]) * sc + 0.045, 0.006, (s[3] - s[2]) * sc + 0.045), steel.darkened(0.55))


## The lock plate across the closed lift doors, as rectangles [x0, x1, z0, z1] in the pad's coordinates (x east, z
## south): its halves meet along the original's stepped seam, 2 px west of the doors' own seam at the ends and 1.6 px
## east of it in the middle third, so the left door's half reaches a tongue into the right's. The seam's dark line,
## piece by piece, follows.
const LOCK_PLATE_LEFT := [[-0.875, -0.25, -0.58, 0.58], [-0.25, 0.2, -0.2, 0.22]]
const LOCK_PLATE_RIGHT := [[0.2, 0.875, -0.58, 0.58], [-0.25, 0.2, -0.58, -0.2], [-0.25, 0.2, 0.22, 0.58]]
const LOCK_PLATE_SEAM := [[-0.25, -0.25, -0.58, -0.2], [-0.25, 0.2, -0.2, -0.2], [0.2, 0.2, -0.2, 0.22], [-0.25, 0.2, 0.22, 0.22], [-0.25, -0.25, 0.22, 0.58]]
