## Tiny flat-shaded mesh builder for the low-poly look: convex primitives with per-face vertex colours.
## Triangles are wound outward automatically (from each primitive's centre), so callers never think about winding.
class_name MeshKit
extends RefCounted

var _st := SurfaceTool.new()
var _empty := true
## Applied to everything added (set it to build a part in local coordinates, e.g. a wheel or a mirrored side).
var xf := Transform3D.IDENTITY
## Snow lying on what is built (`Scenery`): this share of a face that looks up is `snow_color`, the more the flatter
## it lies. Not on what is at ground level (pads, aprons, stripes: trodden clear). 0: none.
var snow := 0.0
var snow_color := Color.WHITE
const SNOW_CLEAR_BELOW := 0.15

static var _material: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.92
		_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _material


func _init() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st.set_smooth_group(-1)


func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, centre: Vector3) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	centre = xf * centre
	var n := (b - a).cross(c - a)
	if n.dot((a + b + c) / 3.0 - centre) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	if snow > 0.0 and (a.y + b.y + c.y) / 3.0 >= SNOW_CLEAR_BELOW and n.y > 0.0:
		color = color.lerp(snow_color, snow * smoothstep(0.45, 0.8, n.normalized().y))
	# Godot front faces are clockwise.
	_st.set_color(color)
	_st.add_vertex(a)
	_st.add_vertex(c)
	_st.add_vertex(b)
	_empty = false


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, centre: Vector3) -> void:
	tri(a, b, c, color, centre)
	tri(a, c, d, color, centre)


## Box centred at `c`, `size` full extents, rotated by `basis`.
func box(c: Vector3, size: Vector3, color: Color, basis: Basis = Basis.IDENTITY, top_color: Variant = null) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for i in 8:
		var v := Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)
		p.append(c + basis * v)
	var top: Color = color if top_color == null else top_color
	quad(p[0], p[1], p[3], p[2], color.darkened(0.08), c)  # -z
	quad(p[4], p[5], p[7], p[6], color.darkened(0.08), c)  # +z
	quad(p[0], p[4], p[6], p[2], color, c)  # -x
	quad(p[1], p[5], p[7], p[3], color, c)  # +x
	quad(p[2], p[3], p[7], p[6], top, c)  # +y
	quad(p[0], p[1], p[5], p[4], color.darkened(0.3), c)  # -y


## Tapered block: rectangle `bottom` (x, z full sizes) at `base`, rectangle `top` `height` above, shifted by `shift`
## (x, z). The workhorse for sloped hulls, roofs, hoods and anything that should not look like a plain cube.
func taper(base: Vector3, bottom: Vector2, top: Vector2, height: float, color: Color, basis: Basis = Basis.IDENTITY, shift: Vector2 = Vector2.ZERO, top_color: Variant = null) -> void:
	var b := bottom * 0.5
	var t := top * 0.5
	var p: Array[Vector3] = [
		Vector3(-b.x, 0, -b.y), Vector3(b.x, 0, -b.y), Vector3(b.x, 0, b.y), Vector3(-b.x, 0, b.y),
		Vector3(-t.x + shift.x, height, -t.y + shift.y), Vector3(t.x + shift.x, height, -t.y + shift.y),
		Vector3(t.x + shift.x, height, t.y + shift.y), Vector3(-t.x + shift.x, height, t.y + shift.y),
	]
	for i in 8:
		p[i] = base + basis * p[i]
	var c := base + basis * Vector3(shift.x * 0.5, height * 0.5, shift.y * 0.5)
	var top_c: Color = color.lightened(0.06) if top_color == null else top_color
	quad(p[0], p[1], p[5], p[4], color.darkened(0.1), c)
	quad(p[1], p[2], p[6], p[5], color, c)
	quad(p[2], p[3], p[7], p[6], color.darkened(0.04), c)
	quad(p[3], p[0], p[4], p[7], color.darkened(0.14), c)
	if top.x > 0.001 and top.y > 0.001:
		quad(p[4], p[5], p[6], p[7], top_c, c)
	quad(p[0], p[1], p[2], p[3], color.darkened(0.3), c)


## Wheel / drum lying along local x: radius, width, rim colour band on both faces.
func wheel(centre: Vector3, r: float, width: float, tyre: Color, hub: Color, seg: int = 10) -> void:
	var side := Basis(Vector3.FORWARD, PI / 2)
	cylinder(centre - Vector3(width * 0.5, 0, 0), r, r, width, seg, tyre, side)
	@warning_ignore("integer_division")
	cylinder(centre - Vector3(width * 0.5 + 0.02, 0, 0), r * 0.55, r * 0.55, width + 0.04, seg / 2 + 2, hub, side)


## Frustum / cylinder / cone along `basis.y`, base centre `base`.
func cylinder(base: Vector3, r0: float, r1: float, height: float, seg: int, color: Color, basis: Basis = Basis.IDENTITY, cap_color: Variant = null) -> void:
	var centre := base + basis * Vector3(0, height * 0.5, 0)
	var top_c := base + basis * Vector3(0, height, 0)
	var cap: Color = color if cap_color == null else cap_color
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var b0 := base + basis * Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := base + basis * Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := base + basis * Vector3(cos(a0) * r1, height, sin(a0) * r1)
		var t1 := base + basis * Vector3(cos(a1) * r1, height, sin(a1) * r1)
		if r1 > 0.001:
			quad(b0, b1, t1, t0, color, centre)
			tri(t0, t1, top_c, cap, centre)
		else:
			tri(b0, b1, top_c, color, centre)
		tri(b0, b1, base, color.darkened(0.3), centre)


## Roof prism: ridge along local x, `size` = (length, height, depth).
func prism(base: Vector3, size: Vector3, color: Color, basis: Basis = Basis.IDENTITY) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var a := base + basis * Vector3(-hx, 0, -hz)
	var b := base + basis * Vector3(hx, 0, -hz)
	var c := base + basis * Vector3(hx, 0, hz)
	var d := base + basis * Vector3(-hx, 0, hz)
	var r0 := base + basis * Vector3(-hx, size.y, 0)
	var r1 := base + basis * Vector3(hx, size.y, 0)
	var centre := base + basis * Vector3(0, size.y * 0.35, 0)
	quad(a, b, r1, r0, color.darkened(0.22), centre)
	quad(d, c, r1, r0, color.lightened(0.04), centre)
	tri(a, d, r0, color.darkened(0.2), centre)
	tri(b, c, r1, color.darkened(0.2), centre)


## Lumpy low-poly blob (octahedron subdivided once, jittered): rocks, bushes, smoke-free canopies.
func blob(c: Vector3, radius: Vector3, color: Color, seed_value: int, jitter: float = 0.18) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var dirs := [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	var faces := [[0, 2, 4], [0, 4, 3], [0, 3, 5], [0, 5, 2], [1, 4, 2], [1, 3, 4], [1, 5, 3], [1, 2, 5]]
	var cache := {}
	var point := func(v: Vector3) -> Vector3:
		var key := v.normalized().snappedf(0.001)
		if not cache.has(key):
			var s := 1.0 + rng.randf_range(-jitter, jitter)
			cache[key] = c + key * radius * s
		return cache[key]
	for f in faces:
		var a: Vector3 = dirs[f[0]]
		var b: Vector3 = dirs[f[1]]
		var d: Vector3 = dirs[f[2]]
		var ab := (a + b).normalized()
		var bd := (b + d).normalized()
		var da := (d + a).normalized()
		for t in [[a, ab, da], [ab, b, bd], [da, bd, d], [ab, bd, da]]:
			var col := color.lightened(rng.randf_range(-0.06, 0.08))
			tri(point.call(t[0]), point.call(t[1]), point.call(t[2]), col, c)


func commit() -> ArrayMesh:
	if _empty:
		return null
	_st.generate_normals()
	var mesh := _st.commit()
	mesh.surface_set_material(0, material())
	return mesh


func instance(name: String = "Mesh") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = commit()
	return mi
