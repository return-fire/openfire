## Renders a MapWorld: faceted terrain from the tile colours/water masks, the sea, bridge decks and props. The colours
## are the scenery's (`Scenery`): the tiles' own in Tropical, repainted on their way into the meshes in the others.
class_name TerrainView
extends Node3D

## A gate's leaves have come together, at its world point: the original's GateClose (`sub_418F70`).
signal gate_shut(at: Vector3)

const SUBS_PER_TILE := 2
const CHUNK_SUBS := 32
const LAND_Y := 0.0
const SHALLOW_Y := -0.7
const DEEP_Y := -1.5
const WATER_Y := -0.28
const SAND := Color8(183, 137, 92)
## Ground under palms and bushes on grass (tiles 129–132): the plain grass tile's (88) average.
const GRASS := Color8(118, 124, 51)
## Every road sub-cell's colour: a straight road's average, so bends and junctions match the straights instead of
## showing their own colour blocks.
const ROAD_COLOR := Color8(144, 134, 122)

var world: MapWorld
var _props := {}  # cell index -> MeshInstance3D
var _decks := {}  # cell index -> MeshInstance3D
var _broken := {}  # destroyed bridge cells that have thrown their planks (once)
var _stubs := {}  # destroyed bridge cell → its stubs (`_rebuild_stubs`)
## Bunker pads: cell index -> {doors (the hatch's two halves), deck (the lift's), clip, pos, slide, down, team, lit}
## (`set_pad_lift`, `set_pad_lit`).
var _pads := {}
## Palms and trees that sway in the wind: cell index -> MeshInstance3D.
var _swaying := {}
## The same trees by map chunk (`SWAY_CHUNK` cells square): chunk → {cell index → MeshInstance3D}, so only the trees
## near a match camera are animated (a map can hold thousands).
var _sway_chunks := {}
const SWAY_CHUNK := 8
## Chunks round each camera that sway (±3 chunks = ±24 cells, well past the edge of a player's view).
const SWAY_REACH := 3
## Gates: cell index -> {node, leaves, open (wanted), angle (0 shut … 1 open)}.
var _booms := {}
var _wave := 0.0
var _heights := PackedFloat32Array()
var _colors := PackedColorArray()
## Open land the clutter may grow on (no roads, props or water).
var _open := PackedByteArray()
## Road sub-cells: every land sub-cell of a road or gate tile (`_compute_subcells`); bridge ends test their colour.
var _road := PackedByteArray()
var _n := 0
## Whether the scenery in use repaints the ground (`_shown`); in Tropical the tiles' own colours go in as they are.
var _repaint := false
## Per map cell, from its tile (`_compute_subcells`): 1 for a bunker pad, a road tile, and anything `_refresh_cell` has
## to look at (a shape or item; spans are added from the world), so the build loops never ask the tile again.
var _bunker_cell := PackedByteArray()
var _road_cell := PackedByteArray()
var _busy_cell := PackedByteArray()


## Materials of the sea surface and floor, which get the bunker shaft openings cut out.
var _hole_mats: Array[ShaderMaterial] = []
## The sea's three materials (`shade_sea`): the bottom, the water over the map, the water beyond it.
var _sea_floor_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _outer_sea_mat: StandardMaterial3D

static var _grain: ImageTexture
static var _ground_mat: ShaderMaterial


## The ground's and the water's fine grain (`terrain.gdshader`): one value per original texel, 64 across.
static func grain() -> ImageTexture:
	if _grain == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1996
		var img := Image.create(64, 64, false, Image.FORMAT_L8)
		for y in 64:
			for x in 64:
				var v := clampf(0.5 + rng.randfn(0.0, 0.2), 0.0, 1.0)
				img.set_pixel(x, y, Color(v, v, v))
		_grain = ImageTexture.create_from_image(img)
	return _grain


## The ground's material, shared by every map's chunks, toned as the scenery in use says.
static func ground_material() -> ShaderMaterial:
	if _ground_mat == null:
		_ground_mat = ShaderMaterial.new()
		_ground_mat.shader = preload("res://shaders/terrain.gdshader")
		_ground_mat.set_shader_parameter("grain", grain())
	_ground_mat.set_shader_parameter("gain", Scenery.number("gain"))
	_ground_mat.set_shader_parameter("speckle", Scenery.number("speckle"))
	return _ground_mat


func build(w: MapWorld) -> void:
	world = w
	_n = MapWorld.COLS * SUBS_PER_TILE
	_repaint = Scenery.repaints_ground()
	_compute_subcells()
	_build_chunks()
	_build_kerbs()
	_build_sea()
	_build_clutter()
	for i in MapWorld.COLS * MapWorld.ROWS:
		if _busy_cell[i] == 1 or world.span[i] != MapWorld.Span.NONE:  # an empty cell has nothing to set up
			@warning_ignore("integer_division")
			_refresh_cell(i % MapWorld.COLS, i / MapWorld.COLS)
	world.cell_changed.connect(_refresh_cell)
	# The sea surface and floor lie across the bunker shafts: cut the openings out of both.
	var holes: Array[Vector4] = []
	var h := MapWorld.TILE * 0.5
	for p in _pads.values():
		var c: Vector3 = p["pos"]
		if holes.size() < 8:
			holes.append(Vector4(c.x - h, c.z - h, c.x + h, c.z + h))
	var packed: Array[Vector4] = holes.duplicate()
	packed.resize(8)
	for m in _hole_mats:
		m.set_shader_parameter("holes", packed)
		m.set_shader_parameter("hole_count", holes.size())


# ── terrain ───────────────────────────────────────────────────────────────────


func _compute_subcells() -> void:
	_heights.resize(_n * _n)
	_colors.resize(_n * _n)
	_open.resize(_n * _n)
	_road.resize(_n * _n)
	_bunker_cell.resize(MapWorld.COLS * MapWorld.ROWS)
	_road_cell.resize(MapWorld.COLS * MapWorld.ROWS)
	_busy_cell.resize(MapWorld.COLS * MapWorld.ROWS)
	# A sub-cell's colour and water depend only on the tile id, so work each id out once (`_tile_facts`) instead of once
	# per map cell.
	var per_id := {}
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var id := world.tile_id(col, row)
			if not per_id.has(id):
				per_id[id] = _tile_facts(id)
			var facts: Array = per_id[id]
			var subs: Array = facts[0]
			var on_land_prop: bool = facts[1]
			var ground: Color = facts[2]
			var whole_road: bool = facts[3]
			var is_gate: bool = facts[5]
			var open: bool = facts[4] and world.bridge_axis(col, row) == MapWorld.Span.NONE
			var ci := row * MapWorld.COLS + col
			_bunker_cell[ci] = facts[6]
			_road_cell[ci] = facts[7]
			_busy_cell[ci] = facts[8]
			for sy in SUBS_PER_TILE:
				for sx in SUBS_PER_TILE:
					var sub: Array = subs[sy * SUBS_PER_TILE + sx]
					var color: Color = sub[2]
					var h := LAND_Y
					if on_land_prop and not is_gate:
						color = ground
					elif float(sub[0]) >= 0.5:
						h = DEEP_Y if sub[1] else SHALLOW_Y
					var i := (row * SUBS_PER_TILE + sy) * _n + col * SUBS_PER_TILE + sx
					var road := whole_road and h == LAND_Y
					if road:
						color = ROAD_COLOR
					_road[i] = 1 if road else 0
					_heights[i] = h
					_colors[i] = color
					_open[i] = 1 if open and h == LAND_Y else 0


## What a tile id contributes, the same wherever it is: [its sub-cells (`_tile_subcells`), on-land prop, the ground
## colour under a prop, road all over, no item, gate, bunker (0/1), road item (0/1), has a shape or item (0/1)].
func _tile_facts(id: int) -> Array:
	var t := TileDb.get_tile(id)
	var item = t.get("item")
	var on_land_prop: bool = item != null and item != "road" and item != "buildingPaint" and t.get("terrain") != "water"
	# Props stand on plain ground (their own blocks are mostly the prop): sand, or grass for palms and bushes whose tile is
	# the grass kind.
	var ground := GRASS if item in ["palm", "bush"] and _grass_blocks(t) else SAND
	# A road tile is road all over, so a bend is a clean square corner (the original's bends are a 3×3 block of its 4×4,
	# which at two sub-cells a side left the outer corner sand). A gate stands on a road tile. Bridge ends keep their grey
	# blocks only: the deck's abutment covers the rest.
	var whole_road: bool = (item == "road" and t.get("terrain") != "bridge") or item == "gate"
	return [_tile_subcells(id, t), on_land_prop, ground, whole_road, item == null, item == "gate",
		1 if item == "bunker" else 0, 1 if item == "road" else 0, 1 if item != null or t.get("shape") != null else 0]


## True when most of a tile's colour blocks are greener than red: the grass versions of the palm and bush tiles
## (129–132; the sand ones, 120–124, are sand round the plant). In the original's maps they stand among grass.
static func _grass_blocks(t: Dictionary) -> bool:
	var cols: Array = t.get("colors", [])
	var green := 0
	for c: Array in cols:
		if int(c[1]) > int(c[0]):
			green += 1
	return not cols.is_empty() and green * 2 > cols.size()


## [wet share, any deep water, average colour] for each of a tile's sub-cells (row-major).
func _tile_subcells(id: int, t: Dictionary) -> Array:
	@warning_ignore("integer_division")
	var blocks := TileDb.sub / SUBS_PER_TILE
	# Gates sit on a road tile, like the original (52 north–south, 72 east–west, across the wall's line).
	var ground_id := id
	if t.get("item") == "gate":
		ground_id = 72 if str(t.get("shape", "")).ends_with("_V") else 52
	var water: Array = t.get("water", [])
	var out := []
	for sy in SUBS_PER_TILE:
		for sx in SUBS_PER_TILE:
			var wet := 0.0
			var deep := false
			var c := Vector3.ZERO
			for by in blocks:
				for bx in blocks:
					var gx := sx * blocks + bx
					var gy := sy * blocks + by
					wet += TileDb.block_wet(ground_id, gx, gy)
					var bc := TileDb.block_color(ground_id, gx, gy)
					c += Vector3(bc.r, bc.g, bc.b)
					if not water.is_empty() and int(water[gy * TileDb.sub + gx]) == 2:
						deep = true
			c /= float(blocks * blocks)
			out.append([wet / float(blocks * blocks), deep, Color(c.x, c.y, c.z)])
	return out


func _sub_height(x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= _n or y >= _n:
		return DEEP_Y
	return _heights[y * _n + x]






## Terrain mesh in CHUNK_SUBS² chunks: two flat-shaded triangles per sub-cell, alternating diagonals. Vertex
## heights are computed once for the whole grid and the arrays filled directly (no SurfaceTool per vertex, no call
## per triangle: this runs for 32,000 sub-cells).
func _build_chunks() -> void:
	var nv := _n + 1
	var corners := PackedVector3Array()
	corners.resize(nv * nv)
	var size := MapWorld.TILE / SUBS_PER_TILE
	for vy in nv:
		for vx in nv:
			# `_vertex_height`, inlined.
			var a := DEEP_Y if vx < 1 or vy < 1 or vx > _n or vy > _n else _heights[(vy - 1) * _n + vx - 1]
			var b := DEEP_Y if vx >= _n or vy < 1 else _heights[(vy - 1) * _n + vx]
			var c := DEEP_Y if vx < 1 or vy >= _n else _heights[vy * _n + vx - 1]
			var d := DEEP_Y if vx >= _n or vy >= _n else _heights[vy * _n + vx]
			var h := (a + b + c + d) * 0.25
			if a == LAND_Y and b == LAND_Y and c == LAND_Y and d == LAND_Y:
				h += (float(hash(Vector2i(vx, vy)) % 1000) / 1000.0 - 0.5) * 0.08
			elif h > LAND_Y - 0.01:
				h = LAND_Y
			corners[vy * nv + vx] = Vector3(vx * size - MapWorld.HALF, h, vy * size - MapWorld.HALF)
	@warning_ignore("integer_division")
	var chunks := _n / CHUNK_SUBS
	var per_chunk := CHUNK_SUBS * CHUNK_SUBS * 6
	for cy in chunks:
		for cx in chunks:
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			verts.resize(per_chunk)
			normals.resize(per_chunk)
			colors.resize(per_chunk)
			var i := 0
			for y in range(cy * CHUNK_SUBS, (cy + 1) * CHUNK_SUBS):
				for x in range(cx * CHUNK_SUBS, (cx + 1) * CHUNK_SUBS):
					var col := _shown(x, y)
					var p00 := corners[y * nv + x]
					# Bunker cells get a hole for the lift shaft (`Models.bunker_shaft`); degenerate triangles keep the
					# arrays their fixed size.
					@warning_ignore("integer_division")
					if _bunker_cell[(y / SUBS_PER_TILE) * MapWorld.COLS + x / SUBS_PER_TILE] == 1:
						var flat := Plane(p00, p00, p00).normal
						for k in 6:
							verts[i + k] = p00
							normals[i + k] = flat
							colors[i + k] = col
						i += 6
						continue
					var dark := col.darkened(0.04)
					var p10 := corners[y * nv + x + 1]
					var p01 := corners[(y + 1) * nv + x]
					var p11 := corners[(y + 1) * nv + x + 1]
					# Clockwise seen from above (+y) is Godot's front face. The flat normal is Plane(a, b, c)'s (what
					# SurfaceTool.generate_normals gave): (a − c) × (a − b), normalised.
					var even := (x + y) % 2 == 0
					var a := p00
					var b := p10
					var c := p11 if even else p01
					var d := p00 if even else p10
					var e := p11
					var f := p01
					var n1 := (a - c).cross(a - b).normalized()
					var n2 := (d - f).cross(d - e).normalized()
					verts[i] = a
					verts[i + 1] = b
					verts[i + 2] = c
					verts[i + 3] = d
					verts[i + 4] = e
					verts[i + 5] = f
					for k in 3:
						normals[i + k] = n1
						colors[i + k] = col
						normals[i + 3 + k] = n2
						colors[i + 3 + k] = dark
					i += 6
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, ground_material())
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cy]
			mi.mesh = mesh
			add_child(mi)


## A sub-cell's colour as it is drawn: the tile's own (`_colors`), repainted by the scenery in use for the kind of
## ground it is. `_colors` itself is never repainted: its greys and greens are how roads and grass are told apart.
func _shown(x: int, y: int) -> Color:
	var c := _colors[y * _n + x]
	if not _repaint:
		return c
	if _heights[y * _n + x] != LAND_Y:
		return Scenery.ground(c, Scenery.Ground.SEABED)
	if _is_road(x, y):
		return Scenery.ground(c, Scenery.Ground.ROAD)
	return Scenery.ground(c, Scenery.Ground.GRASS if _is_green(c) else Scenery.Ground.SAND)


## Whether a tile colour is grass (greener than it is red), which grows tufts where sand has pebbles.
static func _is_green(c: Color) -> bool:
	return c.g > c.r * 0.98


## A road sub-cell: on a road tile, greyish (the road's own grey is about 0.15 saturated, sand 0.5, and a corner
## tile's sub-cells half sand about 0.3), on dry land.
func _is_road(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= _n or y >= _n or _heights[y * _n + x] != LAND_Y:
		return false
	if _road[y * _n + x] == 1:
		return true
	# Bridge ends: only their grey sub-cells.
	@warning_ignore("integer_division")
	if _road_cell[(y / SUBS_PER_TILE) * MapWorld.COLS + x / SUBS_PER_TILE] == 0:
		return false
	return _colors[y * _n + x].s < 0.24


## Raised kerbs along the roads' edges, where a road meets open land: the original's road tiles have a kerb there,
## kept a little lighter than the road so it reads without standing out. One mesh for the map.
func _build_kerbs() -> void:
	var k := MeshKit.new()
	var size := MapWorld.TILE / SUBS_PER_TILE
	var kerb := Scenery.color("kerb")
	var count := 0
	# `_is_road` once per sub-cell (the edge test asks each up to five times).
	var road := PackedByteArray()
	road.resize(_n * _n)
	for y in _n:
		for x in _n:
			road[y * _n + x] = 1 if _is_road(x, y) else 0
	for y in _n:
		for x in _n:
			if road[y * _n + x] == 0:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx := x + d.x
				var ny := y + d.y
				if nx < 0 or ny < 0 or nx >= _n or ny >= _n or road[ny * _n + nx] == 1 or _heights[ny * _n + nx] != LAND_Y:
					continue
				if _depot_pad_faces(nx, ny, d):
					continue  # the road runs on onto the depot's pad
				var c := Vector3((x + 0.5 + d.x * 0.5) * size - MapWorld.HALF - d.x * 0.07, 0.03, (y + 0.5 + d.y * 0.5) * size - MapWorld.HALF - d.y * 0.07)
				var along_x := d.y != 0
				k.box(c, Vector3(size if along_x else 0.14, 0.08, 0.14 if along_x else size), kerb, Basis.IDENTITY, kerb.lightened(0.06))
				count += 1
	if count > 0:
		var kerbs := k.instance("Kerbs")
		# 0.08 wu tall: their shadow was a 1–2 px line beside them, for 92,000 shadow triangles a frame.
		kerbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(kerbs)


## True when sub-cell (x, y) is on a depot tile whose pad faces the sub-cell one `step` back (the road leading in).
func _depot_pad_faces(x: int, y: int, step: Vector2i) -> bool:
	@warning_ignore("integer_division")
	var e := world.depot_entry(x / SUBS_PER_TILE, y / SUBS_PER_TILE)  # x east, z north; the grid's y runs south
	return e != Vector2.ZERO and Vector2i(roundi(-e.x), roundi(e.y)) == step




## Colours the sea: the scenery's own colours through `shade` (white: as they are; `Daylight` darkens them for the
## night, when the water's blue under a blue moon would glow).
func shade_sea(shade: Color) -> void:
	if _water_mat == null:
		return
	var deep := Scenery.color("deep") * Color(shade, 1.0)
	_sea_floor_mat.set_shader_parameter("albedo", Scenery.color("sea_floor") * Color(shade, 1.0))
	_water_mat.set_shader_parameter("shallow_color", Scenery.color("shallow") * Color(shade, 1.0))
	_water_mat.set_shader_parameter("deep_color", deep)
	_water_mat.set_shader_parameter("foam_color", Scenery.color("foam") * Color(shade, 1.0))
	_outer_sea_mat.albedo_color = Color(deep.r, deep.g, deep.b)


func _build_sea() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(3000, 3000)
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = preload("res://shaders/sea_floor.gdshader")
	floor_mesh.material = floor_mat
	_hole_mats.append(floor_mat)
	_sea_floor_mat = floor_mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "SeaFloor"
	floor_mi.mesh = floor_mesh
	floor_mi.position.y = DEEP_Y - 0.05
	add_child(floor_mi)

	# Waves need vertices: a subdivided sheet over the map, a flat one beyond it.
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/water.gdshader")
	mat.set_shader_parameter("grain", grain())
	_hole_mats.append(mat)
	_water_mat = mat
	var water := PlaneMesh.new()
	water.size = Vector2(MapWorld.HALF * 2 + 80, MapWorld.HALF * 2 + 80)
	water.subdivide_width = 220
	water.subdivide_depth = 220
	water.material = mat
	var wmi := MeshInstance3D.new()
	wmi.name = "Water"
	wmi.mesh = water
	wmi.position.y = WATER_Y
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wmi)
	var outer_mat := StandardMaterial3D.new()  # the water's deep colour, out to the horizon
	outer_mat.roughness = 0.2
	_outer_sea_mat = outer_mat
	shade_sea(Color.WHITE)
	for i in 4:
		var strip := PlaneMesh.new()
		var long := MapWorld.HALF * 2 + 80 + 2400
		strip.size = Vector2(long, 1200) if i < 2 else Vector2(1200, MapWorld.HALF * 2 + 80)
		strip.material = outer_mat
		var smi := MeshInstance3D.new()
		smi.mesh = strip
		var off := MapWorld.HALF + 40 + 600
		smi.position = [Vector3(0, WATER_Y, -off), Vector3(0, WATER_Y, off), Vector3(-off, WATER_Y, 0), Vector3(off, WATER_Y, 0)][i]
		add_child(smi)


# ── clutter ───────────────────────────────────────────────────────────────────


## Grass tufts on green ground, pebbles and dry tufts on sand: one MultiMesh each, deterministic per sub-cell.
func _build_clutter() -> void:
	var tuft := MeshKit.new()
	for i in 4:
		var b := Basis(Vector3.UP, i * 1.6) * Basis(Vector3.RIGHT, 0.35)
		tuft.taper(Vector3(0.1 * cos(i * 1.6), 0, 0.1 * sin(i * 1.6)), Vector2(0.16, 0.05), Vector2(0.0, 0.0), 0.45 + 0.1 * (i % 2), Color.WHITE, b)
	var pebble := MeshKit.new()
	pebble.blob(Vector3(0, 0.05, 0), Vector3(0.22, 0.12, 0.18), Color.WHITE, 3, 0.3)
	pebble.blob(Vector3(0.25, 0.03, 0.12), Vector3(0.12, 0.08, 0.1), Color.WHITE.darkened(0.1), 5, 0.3)
	var tufts: Array[Transform3D] = []
	var tuft_colors: Array[Color] = []
	var pebbles: Array[Transform3D] = []
	var pebble_colors: Array[Color] = []
	var size := MapWorld.TILE / SUBS_PER_TILE
	for y in _n:
		for x in _n:
			var i := y * _n + x
			if _open[i] == 0:
				continue
			var hsh := hash(Vector2i(x * 3, y * 7))
			var green := _is_green(_colors[i])
			var c := _shown(x, y)
			var roll := float(hsh % 1000) / 1000.0
			var pos := Vector3((x + 0.2 + float((hsh >> 10) % 60) / 100.0) * size - MapWorld.HALF, 0.0, (y + 0.2 + float((hsh >> 16) % 60) / 100.0) * size - MapWorld.HALF)
			var rot := Basis(Vector3.UP, roll * TAU).scaled(Vector3.ONE * (0.7 + roll * 0.7))
			if green and roll < 0.55:
				tufts.append(Transform3D(rot, pos))
				tuft_colors.append(c.darkened(0.25).lerp(Scenery.color("tuft_green"), 0.4))
			elif not green and roll < 0.06:
				pebbles.append(Transform3D(rot, pos))
				pebble_colors.append(c.darkened(0.35).lerp(Scenery.color("pebble"), 0.5))
			elif not green and roll < 0.1:
				tufts.append(Transform3D(rot.scaled(Vector3(0.8, 0.6, 0.8)), pos))
				tuft_colors.append(Scenery.color("tuft_dry"))
	_add_multimesh("GrassTufts", tuft.commit(), tufts, tuft_colors)
	_add_multimesh("Pebbles", pebble.commit(), pebbles, pebble_colors)
	_build_shore_and_yard_clutter()


## Rocks along the waterline, and crates and oil drums lying around near buildings.
func _build_shore_and_yard_clutter() -> void:
	var rock := MeshKit.new()
	rock.blob(Vector3(0, 0.1, 0), Vector3(0.55, 0.4, 0.45), Color.WHITE, 21, 0.35)
	rock.blob(Vector3(0.45, 0.0, 0.3), Vector3(0.3, 0.25, 0.28), Color.WHITE.darkened(0.08), 23, 0.35)
	var crate := MeshKit.new()
	crate.box(Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6), Color(0.62, 0.5, 0.32), Basis.IDENTITY, Color(0.68, 0.56, 0.36))
	crate.box(Vector3(0, 0.3, 0), Vector3(0.64, 0.1, 0.64), Color(0.45, 0.35, 0.22))
	crate.box(Vector3(0.75, 0.25, 0.1), Vector3(0.5, 0.5, 0.5), Color(0.58, 0.47, 0.3), Basis(Vector3.UP, 0.4))
	var drum := MeshKit.new()
	drum.cylinder(Vector3.ZERO, 0.28, 0.28, 0.75, 8, Color.WHITE, Basis.IDENTITY, Color.WHITE.darkened(0.15))
	drum.cylinder(Vector3(0, 0.2, 0), 0.29, 0.29, 0.05, 8, Color.WHITE.darkened(0.3))
	drum.cylinder(Vector3(0, 0.5, 0), 0.29, 0.29, 0.05, 8, Color.WHITE.darkened(0.3))
	drum.cylinder(Vector3(0.6, 0.28, 0.15), 0.28, 0.28, 0.75, 8, Color.WHITE.darkened(0.05), Basis(Vector3.FORWARD, PI / 2))  # one on its side
	var rocks: Array[Transform3D] = []
	var rock_colors: Array[Color] = []
	var crates: Array[Transform3D] = []
	var crate_colors: Array[Color] = []
	var drums: Array[Transform3D] = []
	var drum_colors: Array[Color] = []
	var size := MapWorld.TILE / SUBS_PER_TILE
	for y in _n:
		for x in _n:
			var hsh := hash(Vector2i(x * 11 + 3, y * 5 + 1))
			var roll := float(hsh % 1000) / 1000.0
			var pos := Vector3((x + 0.5) * size - MapWorld.HALF, 0.0, (y + 0.5) * size - MapWorld.HALF)
			var rot := Basis(Vector3.UP, roll * TAU).scaled(Vector3.ONE * (0.7 + roll * 0.8))
			var h := _heights[y * _n + x]
			# (`_heights` holds float32: −0.7 isn't exact there, so a plain == never matched and no rock ever grew.)
			if is_equal_approx(h, SHALLOW_Y) and roll < 0.09 and _touches_land(x, y):
				pos.y = SHALLOW_Y + 0.25
				rocks.append(Transform3D(rot, pos))
				rock_colors.append(Color(0.55, 0.53, 0.5).darkened(roll))
			elif _open[y * _n + x] == 1 and roll < 0.07 and _near_structure(floori(x / float(SUBS_PER_TILE)), floori(y / float(SUBS_PER_TILE))):
				if roll < 0.04:
					crates.append(Transform3D(rot, pos))
					crate_colors.append(Color.WHITE)
				else:
					drums.append(Transform3D(rot, pos))
					drum_colors.append([Color(0.55, 0.15, 0.12), Color(0.25, 0.35, 0.22), Color(0.3, 0.35, 0.5)][hsh % 3])
	_add_multimesh("ShoreRocks", rock.commit(), rocks, rock_colors)
	_add_multimesh("Crates", crate.commit(), crates, crate_colors)
	_add_multimesh("Drums", drum.commit(), drums, drum_colors)


func _touches_land(x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _sub_height(x + d.x, y + d.y) == LAND_Y:
			return true
	return false


func _near_structure(col: int, row: int) -> bool:
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			if world.solid_class(col + dc, row + dr) == "struct":
				return true
	return false


func _add_multimesh(name_: String, mesh: Mesh, xforms: Array[Transform3D], colors: Array[Color]) -> void:
	# MeshKit's material multiplies vertex colour (white here) by the instance colour.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name_
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# ── props & bridges ───────────────────────────────────────────────────────────


func _collapse(mesh: Mesh, pos: Vector3, phase: float) -> void:
	var ghost := MeshInstance3D.new()
	ghost.mesh = mesh
	ghost.position = pos
	add_child(ghost)
	var lean := Vector3(sin(phase) * 0.12, 0, cos(phase * 1.3) * 0.12)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ghost, "position:y", pos.y - 3.2, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(ghost, "rotation", lean, 1.1)
	tw.tween_property(ghost, "scale", Vector3(1.05, 0.7, 1.05), 1.1)
	tw.chain().tween_callback(ghost.queue_free)
	var fx := get_parent().get_node_or_null("Fx") as Fx
	if fx:
		for k in 8:
			var a := TAU * k / 8.0
			fx.puff(pos + Vector3(cos(a) * 2.0, 0.4, sin(a) * 2.0), 0.9, Scenery.dust(Color(0.78, 0.72, 0.62, 0.7)), 1.6)


## Seconds a shot-down tree takes to fall over (`_topple`).
const TOPPLE_SEC := 0.9


## A tree that is shot down falls over: the intact model swings to the ground towards `yaw` (its top ends up along
## (sin, 0, cos)) and dust puffs up where it lands. A palm (`swap`) is then replaced by its destroyed model, which the
## caller keeps hidden until then: its trunk lies the way the palm fell (`Models.palm_fall_yaw`), so the two never show
## together. Anything else bounces, lies a while and fades out.
func _topple(mesh: Mesh, pos: Vector3, yaw: float, swap: bool) -> void:
	var tree := MeshInstance3D.new()
	tree.mesh = mesh
	add_child(tree)
	var pivot := Node3D.new()
	pivot.position = pos
	add_child(pivot)
	tree.reparent(pivot, false)
	pivot.rotation.y = yaw
	var tw := create_tween()
	tw.tween_property(pivot, "rotation:x", PI / 2 * 0.97, TOPPLE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if swap:
		tw.tween_callback(pivot.queue_free)
	else:
		tw.tween_property(pivot, "rotation:x", PI / 2 * 0.88, 0.12).set_ease(Tween.EASE_OUT)  # bounce
		tw.tween_property(pivot, "rotation:x", PI / 2 * 0.97, 0.15).set_ease(Tween.EASE_IN)
		tw.tween_interval(6.0)
		tw.tween_property(pivot, "scale", Vector3(0.01, 0.01, 0.01), 1.5)
		tw.tween_callback(pivot.queue_free)
	var fx := get_parent().get_node_or_null("Fx") as Fx
	if fx:
		_after(TOPPLE_SEC, func() -> void:
			var dir := Vector3(sin(yaw), 0, cos(yaw))
			for k in 4:
				fx.puff(pos + dir * (0.8 + k * 0.6) + Vector3(0, 0.3, 0), 0.5, Scenery.dust(Color(0.85, 0.74, 0.55, 0.6)), 1.0))


func _refresh_cell(col: int, row: int) -> void:
	var i := world.idx(col, row)
	var c := world.cell_center(col, row)
	var pos := MapWorld.to_3d(c.x, c.y)
	var t := world.tile_info(col, row)
	var stage := world.cell_stage(col, row)
	var mesh := Models.prop_mesh(t, stage, col, row, world.wall_ends[i])
	var palm_falls := false
	if _swaying.has(i) and stage == MapWorld.Stage.DESTROYED and is_inside_tree():
		palm_falls = str(t.get("shape")).begins_with("BNO_PALM") or t.get("item") == "palm"
		var yaw := Models.palm_fall_yaw(col, row) if palm_falls else fmod(float(col * 3 + row) * 1.7, TAU)
		_topple((_swaying[i] as MeshInstance3D).mesh, (_swaying[i] as Node3D).position, yaw, palm_falls)
	var mi: MeshInstance3D = _props.get(i)
	# A building, wall or turret that is destroyed collapses: the old model sinks and leans as the rubble appears.
	var cell_item = t.get("item")
	if mi and mi.mesh and mesh != mi.mesh and stage == MapWorld.Stage.DESTROYED and is_inside_tree() \
			and cell_item not in ["palm", "bush", "bed", "rock", "road"] and not _swaying.has(i):
		_collapse(mi.mesh, mi.position, float(col * 5 + row))
	if mesh == null:
		if mi:
			mi.queue_free()
			_props.erase(i)
	else:
		if mi == null:
			mi = MeshInstance3D.new()
			add_child(mi)
			_props[i] = mi
		# Plants and rocks stand off the centre as their collision does (`MapWorld.veg_offset`), wrecks where they stood.
		var off := world.veg_offset(col, row)
		mi.position = pos + Vector3(off.x, 0.0, -off.y)
		mi.mesh = mesh
		if palm_falls:
			# The wreck appears as the falling palm lands (`_topple`), not under it.
			mi.visible = false
			_after(TOPPLE_SEC, func() -> void:
				if is_instance_valid(mi):
					mi.visible = true)
		elif not mi.visible and stage != MapWorld.Stage.DESTROYED:
			mi.visible = true
	var sway_shape = t.get("shape")
	var sways: bool = mi != null and mesh != null and stage != MapWorld.Stage.DESTROYED and (str(sway_shape).begins_with("BNO_PALM") or sway_shape == "BNO_TREE_S" or cell_item == "palm")
	if sways:
		mi.set_meta("phase", float(col * 1.7 + row * 2.3))
		_swaying[i] = mi
		@warning_ignore("integer_division")
		var ck := Vector2i(col / SWAY_CHUNK, row / SWAY_CHUNK)
		if not _sway_chunks.has(ck):
			_sway_chunks[ck] = {}
		_sway_chunks[ck][i] = mi
	elif _swaying.has(i):
		_swaying.erase(i)
		@warning_ignore("integer_division")
		var ck := Vector2i(col / SWAY_CHUNK, row / SWAY_CHUNK)
		if _sway_chunks.has(ck):
			(_sway_chunks[ck] as Dictionary).erase(i)

	if cell_item == "bunker" and not _pads.has(i):
		var team := maxi(world.cell_owner(col, row), 0)
		var shaft := MeshInstance3D.new()
		shaft.mesh = Models.bunker_shaft()
		shaft.position = pos
		add_child(shaft)
		# The hatch's two halves and the lift's deck move in the physics tick (`set_pad_lift`), as the vehicle on the
		# deck does, so they glide between ticks with it.
		var doors := []
		for sgn in [-1.0, 1.0]:
			var d := MeshInstance3D.new()
			d.mesh = Models.pad_door(team, sgn)
			d.position = pos + Vector3(sgn * Models.SHAFT_HALF * 0.5, 0.2, 0)
			d.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
			add_child(d)
			doors.append(d)
		var deck := MeshInstance3D.new()
		deck.mesh = Models.pad_deck(team)
		deck.position = pos + Vector3(0, 0.2, 0)
		deck.visible = false
		deck.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		add_child(deck)
		# A half sliding aside shows only over the opening: the rest of it is under the frame.
		var clip := ShaderMaterial.new()
		clip.shader = preload("res://shaders/lift_clip.gdshader")
		var o := Models.SHAFT_HALF
		clip.set_shader_parameter("clip_rect", Vector4(pos.x - o, pos.z - o, pos.x + o, pos.z + o))
		_pads[i] = {"doors": doors, "deck": deck, "clip": clip, "pos": pos, "slide": 0.0, "down": -1.0, "team": team, "lit": false}

	# Gate leaves on intact gates: two half-walls that slide apart.
	var gate: Dictionary = _booms.get(i, {})
	var wants_gate: bool = t.get("item") == "gate" and stage != MapWorld.Stage.DESTROYED
	if wants_gate and gate.is_empty():
		var along_x := str(t.get("shape", "")).ends_with("_H")
		var h := float(t.get("topPx", 19)) / 8.0
		var holder := Node3D.new()
		holder.position = pos
		holder.rotation.y = 0.0 if along_x else PI / 2
		var leaves: Array = []
		for s in [-1.0, 1.0]:
			var leaf := MeshInstance3D.new()
			leaf.mesh = Models.gate_leaf(maxf(h, 2.0), maxi(world.cell_owner(col, row), 0))
			leaf.position = Vector3(s * 2.0, 0, 0)  # from the tile's edge
			leaf.rotation.y = PI if s > 0.0 else 0.0  # each leaf's long (outer) end into its own neighbour
			holder.add_child(leaf)
			leaves.append(leaf)
		var lamps := MeshInstance3D.new()
		lamps.mesh = Models.gate_lamps()
		lamps.visible = false
		holder.add_child(lamps)
		add_child(holder)
		_booms[i] = {"node": holder, "leaves": leaves, "lamps": lamps, "open": false, "angle": 0.0}
	elif not wants_gate and not gate.is_empty():
		(gate["node"] as Node).queue_free()
		_booms.erase(i)

	# A destroyed bridge span keeps a stub toward each neighbour that still stands (`sub_402F80` → `sub_402EA0`), and
	# throws its planks once (`sub_402FD0`, runs on every peer, like this refresh). Its neighbours' stubs change too.
	if _is_span(col, row) and stage == MapWorld.Stage.DESTROYED:
		var ew := _span_ew(col, row)
		if not _broken.has(i):
			_broken[i] = true
			var fx := get_parent().get_node_or_null("Fx") as Fx
			if fx and is_inside_tree():
				fx.bridge_planks(pos + Vector3(0, 0.05, 0), not ew, world.take_span_push(col, row))
		for d in [Vector2i.ZERO, Vector2i(1, 0) if ew else Vector2i(0, 1), Vector2i(-1, 0) if ew else Vector2i(0, -1)]:
			_rebuild_stubs(col + d.x, row + d.y)

	var axis := world.bridge_axis(col, row)
	# Bridge-end road tiles carry the deck too (on a concrete abutment), so the bridge reaches over the shore and
	# foam onto the road instead of stopping at the waterline.
	var end_axis = t.get("bridgeEnd")
	if axis == MapWorld.Span.NONE and end_axis != null and stage != MapWorld.Stage.DESTROYED:
		axis = MapWorld.Span.EW if end_axis == "EW" else MapWorld.Span.NS
	var deck: MeshInstance3D = _decks.get(i)
	if axis == MapWorld.Span.NONE:
		if deck:
			deck.queue_free()
			_decks.erase(i)
	elif deck == null:
		deck = MeshInstance3D.new()
		deck.mesh = Models.bridge_deck(axis == MapWorld.Span.EW, end_axis != null)
		deck.position = pos + Vector3(0, 0.02, 0)  # one height for every deck tile, so spans and ends line up
		add_child(deck)
		_decks[i] = deck


## A bridge span cell (intact or not).
func _is_span(col: int, row: int) -> bool:
	return world.in_map(col, row) and (world.span[world.idx(col, row)] != MapWorld.Span.NONE or str(world.tile_info(col, row).get("shape", "")).begins_with("BNO_BRIGE"))


func _span_ew(col: int, row: int) -> bool:
	return world.span[world.idx(col, row)] == MapWorld.Span.EW or str(world.tile_info(col, row).get("shape", "")).ends_with("_H")


## Whether the bridge still stands at a cell: an intact span, or a bridge end (`sub_402EA0`'s test).
func _bridge_stands(col: int, row: int) -> bool:
	if not world.in_map(col, row):
		return false
	if world.bridge_axis(col, row) != MapWorld.Span.NONE:
		return true
	return world.tile_info(col, row).get("bridgeEnd") != null and world.cell_stage(col, row) != MapWorld.Stage.DESTROYED


## The stubs a destroyed span shows (`sub_402EA0`): toward each neighbour along the bridge that still stands, both ways
## (cel 163), only the west / north one (164) or only the east / south one (165); none and it's open water.
func _rebuild_stubs(col: int, row: int) -> void:
	var i := world.idx(col, row) if world.in_map(col, row) else -1
	if i < 0:
		return
	var old: Node = _stubs.get(i)
	if old:
		old.queue_free()
		_stubs.erase(i)
	if not _is_span(col, row) or world.cell_stage(col, row) != MapWorld.Stage.DESTROYED:
		return
	var ew := _span_ew(col, row)
	var c := world.cell_center(col, row)
	var holder := Node3D.new()
	holder.position = MapWorld.to_3d(c.x, c.y, 0.02)  # the deck's height, so a stub lines up with what it hangs from
	# +1 is east (EW) or north (NS, row − 1), as `Models.bridge_stub` lays it out.
	for side in [1.0, -1.0]:
		var n := Vector2i(col + int(side), row) if ew else Vector2i(col, row - int(side))
		if _bridge_stands(n.x, n.y):
			var mi := MeshInstance3D.new()
			mi.mesh = Models.bridge_stub(ew, side)
			holder.add_child(mi)
	if holder.get_child_count() == 0:
		holder.free()
		return
	add_child(holder)
	_stubs[i] = holder


## The hatch's halves are out of sight once slid this far apart, in px: `sub_437940` draws them while 0.3 px × the
## lift's count is under 1179648 / 0x10000.
const HATCH_GONE_PX := 18.0
## A part of the lift glides between ticks when it has moved less than this (a tick's travel is 0.04); further, or
## coming into sight, it is there at once.
const LIFT_GLIDE := 0.25


## The lift of the bunker pad at world (x, z), as the original's lift object draws it: the hatch's two halves slid
## `slide_px` apart, each to its side under the frame (`sub_437940`), and the deck `down` below the pad with the
## vehicle on it (`sub_437A10`). No deck for a negative `down`: up, the deck is the shut hatch. Called every tick
## (`Game._update_hatch`).
func set_pad_lift(at: Vector2, slide_px: float, down: float) -> void:
	var c := world.cell_at(at.x, at.y)
	var p: Dictionary = _pads.get(world.idx(c.x, c.y), {})
	if p.is_empty() or (p["slide"] == slide_px and p["down"] == down):
		return
	p["slide"] = slide_px
	p["down"] = down
	var pos: Vector3 = p["pos"]
	_move_lift_part(p["deck"], pos + Vector3(0, 0.2 - maxf(down, 0.0), 0), down >= 0.0)
	var doors: Array = p["doors"]
	var slide := maxf(slide_px, 0.0) / MapWorld.PX_PER_WORLD
	for d in 2:
		var sgn := -1.0 if d == 0 else 1.0
		var door := doors[d] as MeshInstance3D
		door.material_override = p["clip"] if slide > 0.0 else null
		_move_lift_part(door, pos + Vector3(sgn * (Models.SHAFT_HALF * 0.5 + slide), 0.2, 0), slide_px < HATCH_GONE_PX)


func _move_lift_part(part: Node3D, to: Vector3, shown: bool) -> void:
	var jump := not part.visible or part.position.distance_squared_to(to) > LIFT_GLIDE * LIFT_GLIDE
	part.position = to
	part.visible = shown
	if shown and jump:
		part.reset_physics_interpolation()


## Light the bunker pad at world (x, z) (its plates a lighter team shade) while its player can go down, as the
## original does; otherwise they are a darker shade.
func set_pad_lit(at: Vector2, lit: bool) -> void:
	var c := world.cell_at(at.x, at.y)
	var p: Dictionary = _pads.get(world.idx(c.x, c.y), {})
	if p.is_empty() or p["lit"] == lit:
		return
	p["lit"] = lit
	var doors: Array = p["doors"]
	for d in 2:
		(doors[d] as MeshInstance3D).mesh = Models.pad_door(p["team"], -1.0 if d == 0 else 1.0, lit)
	(p["deck"] as MeshInstance3D).mesh = Models.pad_deck(p["team"], lit)


## How far each leaf of an open gate has drawn in, of its 16 px (`sub_418F70`).
const GATE_SLIDE_PX := 15.0


## Raise (true) or lower a gate's barrier. Returns true when that changes what the gate is doing.
func set_gate_open(cell: Vector2i, open: bool) -> bool:
	var b: Dictionary = _booms.get(world.idx(cell.x, cell.y), {})
	if b.is_empty() or b["open"] == open:
		return false
	b["open"] = open
	return true


func _process(dt: float) -> void:
	_wave += dt
	for b in _booms.values():
		# 0.5 px a tick (`sub_418F70`), so half a second each way. Each leaf draws in to its post, its inner edge moving
		# and its outer staying (`sub_437170`: the face gets narrower, nothing comes out behind the post), and the lamps
		# on the posts are lit until the gate is shut.
		var was: float = b["angle"]
		b["angle"] = move_toward(b["angle"], 1.0 if b["open"] else 0.0, dt / 0.5)
		if was > 0.0 and b["angle"] == 0.0:
			gate_shut.emit((b["node"] as Node3D).position)
		var leaves: Array = b["leaves"]
		var width: float = 1.0 - b["angle"] * GATE_SLIDE_PX / 16.0
		for leaf: Node3D in leaves:
			leaf.scale.x = width
		(b["lamps"] as Node3D).visible = b["angle"] > 0.0
	_sway_near_cameras()
	if world and (_warm_next < MapWorld.COLS * MapWorld.ROWS or not _warm_todo.is_empty()):
		_warm_looks()


## The looks the map's structures can still take (damaged, destroyed, a wall's broken ends), built a little each frame
## from the start instead of when a blast first brings that kind of structure down: each look is up to 1.5 ms of mesh
## building, and one blast can bring down several. A map has 100–500 of them (30–160 ms in all), so this is done
## after a second or two of play; `_refresh_cell` still builds any look not reached yet.
var _warm_next := 0  # the next cell whose looks are queued
var _warm_cell := -1  # the cell whose looks are in `_warm_todo`
var _warm_todo: Array[Vector2i] = []  # its looks still to build: (stage, wall ends)
const WARM_USEC := 1000  # a frame's share


func _warm_looks() -> void:
	var stop := Time.get_ticks_usec() + WARM_USEC
	while Time.get_ticks_usec() < stop:
		if _warm_todo.is_empty():
			if _warm_next >= MapWorld.COLS * MapWorld.ROWS:
				return
			_warm_cell = _warm_next
			_warm_next += 1
			@warning_ignore("integer_division")
			var t := world.tile_info(_warm_cell % MapWorld.COLS, _warm_cell / MapWorld.COLS)
			if t.get("shape") == null and t.get("item") == null:
				continue
			var ends := world.wall_ends[_warm_cell]
			# A wall whose neighbour falls gets a broken end towards it (`MapWorld._break_neighbour_walls`).
			var end_sets := [ends, ends | 1, ends | 2, ends | 3] if t.get("item") == "wall" else [ends]
			for e in end_sets:
				for stage in range(world.stage[_warm_cell], MapWorld.Stage.DESTROYED + 1):
					_warm_todo.append(Vector2i(stage, e))
			continue
		var look: Vector2i = _warm_todo.pop_back()
		var col := _warm_cell % MapWorld.COLS
		@warning_ignore("integer_division")
		var row := _warm_cell / MapWorld.COLS
		Models.prop_mesh(world.tile_info(col, row), look.x, col, row, look.y)


func _sway_near_cameras() -> void:
	var chunks := {}
	var cams := get_tree().get_nodes_in_group(FollowCamera.GROUP) if is_inside_tree() else []
	if cams.is_empty():
		chunks = _sway_chunks  # no match camera (title backdrop, tests): all of them
	else:
		var span := SWAY_CHUNK * MapWorld.TILE
		for cam in cams:
			var p := (cam as Node3D).global_position
			# Game x = 3D x, game z = −3D z; cell_center puts column 0 at −HALF and row 0 at +HALF.
			var c0 := Vector2i(floori((p.x + MapWorld.HALF) / span), floori((p.z + MapWorld.HALF) / span))
			for dy in range(-SWAY_REACH, SWAY_REACH + 1):
				for dx in range(-SWAY_REACH, SWAY_REACH + 1):
					var ck := c0 + Vector2i(dx, dy)
					if _sway_chunks.has(ck):
						chunks[ck] = _sway_chunks[ck]
	for ck in chunks:
		for m in (chunks[ck] as Dictionary).values():
			var node := m as Node3D
			var ph: float = node.get_meta("phase")
			node.rotation = Vector3(sin(_wave * 1.3 + ph) * 0.035, 0, cos(_wave * 1.1 + ph * 0.7) * 0.03)


## Run `cb` after `sec` seconds of this node's time: the tween dies with the node (no callback into freed nodes
## after a match ends) and waits while the game is paused.
func _after(sec: float, cb: Callable) -> void:
	create_tween().tween_callback(cb).set_delay(sec)
