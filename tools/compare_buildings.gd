## Side-by-side renders of every building variant the retail maps place, each in its real surroundings: a 5×5 patch
## cut round its first placement on a retail map. Left, the original: every cell's ground texture and every shape
## (`catalog/original-shapes.json`) drawn with the original's own cels, decoded from `Art.car`, unlit like the 1996
## renderer; ground per cell as the original's field chooses it (map byte → ground class, a building's own ground over
## it: flag house pavement, planter beds, depot and hospital grounds, tower plinths, wall and gate footings). Right, ours:
## the same patch on a blank map, built by `TerrainView` and `Turrets` as in a match. Both under the in-game camera angle.
## Writes <out>/<slug>-original.png, <slug>-new.png and index.html (the table; it also shows any near, green and
## damaged renders already in <out>, so run those first). Needs a window, not --headless.
##   Godot --path . -s tools/compare_buildings.gd -- --out=/tmp/buildings [--web=<web project root>] [--bin=<RFIRE.BIN>]
## `--bin`: read the original's shapes from that RFIRE.BIN (`OriginalShapes`) instead of the web catalog.
## `--closeup`: each building alone and near, from the game's angle and from low in front (<slug>-{original,new}-{top,front}.png).
## `--only=<byte,byte…>`: just those variants. `--green`: with `--closeup`, the green team's copy (byte + 40).
## `--stage=1|2`: with `--closeup`, damaged or destroyed (the original's damaged or destroyed shape).
## `--terrain`: the ground instead: for each kind (sand, grass and its edges, shores, shallow and deep water, roads
## and their corners and junctions, bridges, the bunker pad, rocks), the 5 × 5 patch round its first use on a retail
## map, wide and close. Writes <out>/terrain.html.
## `--vehicles`: the four vehicles instead, each alone on sand: the original's hull (vehicle def +328) as the game sets
## it up (the tank's turret and barrel, the ASV's pod, the jeep's wheels) next to ours, from the game camera, the side
## and the front, both teams. Writes <out>/vehicles.html.
extends SceneTree

## Building, facing, map byte (brown team). Facings are the original's own variants (doors on that side).
const VARIANTS := [
	["Flag house", "", 180],
	["Building", "south", 161], ["Building", "west", 162], ["Building", "east", 181], ["Building", "north", 182],
	["Factory", "south", 163], ["Factory", "west", 164], ["Factory", "east", 183], ["Factory", "north", 184],
	["Barracks", "south", 165], ["Barracks", "west", 166], ["Barracks", "east", 185], ["Barracks", "north", 186],
	["Hospital", "south", 167], ["Hospital", "west", 168], ["Hospital", "east", 187],
	["Fuel depot", "south", 169], ["Fuel depot", "west", 170], ["Fuel depot", "east", 189], ["Fuel depot", "north", 190],
	["Ammo depot", "", 194],
	["Outpost", "", 177],
	["Prison with watch towers", "", 160],
	["Tent", "north–south", 173], ["Tent", "east–west", 193],
	["Gun tower", "", 174], ["Large gun tower", "", 195],
	["Wall", "north–south", 172], ["Wall", "east–west", 192],
	["Gate", "north–south", 171], ["Gate", "east–west", 191],
	["Planter", "bush", 135], ["Planter", "berries", 136], ["Planter", "stone", 137],
]
const SIZE := Vector2i(480, 360)
const CENTRE := Vector2i(64, 64)
const RADIUS := 2
const PITCH := 58.0
const FOV := 36.0

## `unk_450C70` byte 0 for map bytes 0–239: the ground class the loader writes into a cell (255: none). The field draws
## Art.car cel = class under it (from the web remake, `src/game/originalTileShape.ts`).
const GROUND_CLASS_BY_TILE := [
	0, 2, 4, 5, 6, 7, 8, 9, 16, 17, 18, 19, 24, 25, 28, 29, 40, 41, 44, 45, 1, 3, 10, 11, 12, 13, 14, 15, 20, 21, 22, 23,
	26, 27, 30, 31, 42, 43, 46, 47, 32, 33, 52, 53, 56, 57, 61, 62, 0, 84, 85, 255, 73, 80, 75, 81, 255, 90, 255, 255, 34,
	35, 54, 55, 58, 59, 63, 64, 0, 86, 87, 255, 79, 74, 78, 77, 255, 91, 255, 255, 36, 37, 48, 49, 65, 66, 67, 68, 60,
	255, 255, 255, 255, 82, 76, 83, 255, 255, 255, 255, 38, 39, 50, 51, 69, 70, 71, 72, 255, 255, 255, 255, 255, 255, 255,
	255, 255, 255, 255, 255, 0, 0, 0, 0, 0, 0, 0, 1, 1, 60, 60, 60, 60, 0, 93, 0, 0, 0, 255, 255, 255, 255, 255, 255, 255,
	255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 255, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 255, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255,
]
## Building table byte +16: a building's own ground, written over the cell's class.
const SHAPE_GROUND := {
	"BNO_PLANTER_BUSH": 94, "BNO_PLANTER_BERRY": 95, "BNO_PLANTER_STONE": 96, "BNO_AMMO": 104,
	"BNO_PRISON_S": 103, "BNO_PRISON_E": 103, "BNO_PRISON_W": 103, "BNO_FLAG": 109,
	"BNO_HOSP_S": 100, "BNO_HOSP_E": 100, "BNO_HOSP_W": 100, "BNO_FUEL_S": 101,
	"BNO_GATE_H": 88, "BNO_GATE_V": 89, "BNO_WALL_V": 98, "BNO_WALL_H": 99, "BNO_TOWER": 97, "BNO_LARGE_TOWER": 97,
}
## Byte +16 is 0 (sand) for these.
const SAND_SHAPES := ["BNO_BLDG", "BNO_FACT", "BNO_BNKR", "BNO_OUTPOST", "BNO_TENT", "BNO_FUEL_N", "BNO_FUEL_E", "BNO_FUEL_W", "BNO_WTOWER"]
const MESH_MARKER := [0xFF, 0xFF, 0xFF, 0xFF, 0x0D, 0x00, 0x00, 0x00]

var _args := {}
var _web := ""
var _out := ""
var _shapes := {}
var _car := PackedByteArray()
var _palette: Array[Color] = []
var _mats := {}
var _first := {}
var _maps := {}
## Cels the original draws as shadow, not as pictures (`catalog/original-cel-masks.json`, as the web remake does):
## a wreck's burn mark, a destroyed depot's scorch, the shadow masks.
var _mask_cels := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1)
		_args[p[0]] = p[1] if p.size() > 1 else "true"
	_web = str(_args.get("web", ProjectSettings.globalize_path("res://").rstrip("/").get_base_dir()))
	_out = str(_args.get("out", "/tmp/buildings"))
	DirAccess.make_dir_recursive_absolute(_out)
	if _args.has("bin"):
		# The shapes straight from a copy of the original's RFIRE.BIN (`OriginalShapes`), as the old-graphics view
		# will read them, instead of the web remake's catalog.
		var reader := OriginalShapes.new()
		if not reader.open(FileAccess.get_file_as_bytes(str(_args["bin"]))):
			push_error("Not a readable RFIRE.BIN: %s" % _args["bin"])
			quit(1)
			return
		var buildings := {}
		var named := reader.buildings()
		for name in named:
			buildings[name] = OriginalShapes.to_catalog(named[name])
		var vehicles := {}
		var defs := reader.vehicles()
		for kind in defs:
			vehicles[kind] = {}
			for key in defs[kind]:
				vehicles[kind][key] = OriginalShapes.to_catalog(defs[kind][key])
		var heads := {}
		var raw_heads := reader.turret_heads()
		for key in raw_heads:
			heads[key] = OriginalShapes.to_catalog(raw_heads[key])
		_shapes = {"buildings": buildings, "vehicles": vehicles, "turretHeads": heads}
	else:
		_shapes = JSON.parse_string(FileAccess.get_file_as_string(_web.path_join("catalog/original-shapes.json")))
	for p in ["oldgame/Art/Art.car", "art/Art.car", "oldgame/ART/ART.CAR"]:
		if FileAccess.file_exists(_web.path_join(p)):
			_car = FileAccess.get_file_as_bytes(_web.path_join(p))
			break
	if _car.is_empty():
		push_error("Art.car not found under %s (oldgame/Art or art/)" % _web)
		quit(1)
		return
	for i in 256:
		var o := 0x286D0 + i * 4
		_palette.append(Color8(_car[o], _car[o + 1], _car[o + 2], 0 if _car[o + 3] == 1 else 255))
	for c in JSON.parse_string(FileAccess.get_file_as_string(_web.path_join("catalog/original-cel-masks.json"))):
		_mask_cels[int(c)] = true
	TileDb.ensure_loaded()
	_find_placements()
	if _args.has("vehicles"):
		_run_vehicles.call_deferred()
		return
	if _args.has("terrain"):
		_run_terrain.call_deferred()
		return
	_run.call_deferred()


## First placement of every byte on the retail maps (media/maps), as [map path, col, row].
func _find_placements() -> void:
	var want := {}
	for v in VARIANTS + TERRAIN:
		want[int(v[2])] = true
	var files := _rfm_files(GamePaths.maps_dir())
	files.sort()
	for f in files:
		var m := RfmMap.load_path(f)
		if m == null:
			continue
		for i in m.tiles.size():
			var b := m.tiles[i]
			if want.has(b) and not _first.has(b):
				var col := i % RfmMap.COLS
				var row := i / RfmMap.COLS
				if col >= RADIUS + 1 and row >= RADIUS + 1 and col < RfmMap.COLS - RADIUS - 1 and row < RfmMap.ROWS - RADIUS - 1:
					_first[b] = [f, col, row]
					_maps[f] = m


func _rfm_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".rfm"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_rfm_files(dir.path_join(d)))
	return out


func _run() -> void:
	var rows := PackedStringArray()
	for v in VARIANTS:
		var b := int(v[2])
		var name := str(v[0]) + (" · " + str(v[1]) if str(v[1]) != "" else "")
		var slug := "%d-%s" % [b, str(v[0]).to_lower().replace(" ", "-")]
		if _args.has("only") and not str(b) in str(_args["only"]).split(","):
			continue
		if not _first.has(b):
			print("not on any retail map: ", name)
			continue
		var at: Array = _first[b]
		if _args.has("closeup"):
			var alone := [[0, 0, b]]
			if b == 160:  # the prison is the hut and its towers
				alone = [[0, 0, 175], [1, 0, 160], [0, 1, 196], [1, 1, 197]]
			if _args.has("green"):
				for t in alone:
					t[2] += 40 if int(t[2]) >= 160 and int(t[2]) < 200 else 0
				slug += "-green"
			if _args.has("stage"):
				slug += "-stage" + str(_args["stage"])
			var aim := Vector2(0.5, 0.5) if b == 160 else Vector2.ZERO  # the prison: the middle of its 2 × 2
			var reach := 3.0 if b == 160 else 2.4 if b == 174 or b == 195 else 1.7
			for view in [["top", PITCH, 1.0], ["front", 22.0, 0.85]]:
				await _shot(_original(alone), _out.path_join("%s-original-%s.png" % [slug, view[0]]), view[1], view[2] * reach, aim)
				await _shot(_ours(alone), _out.path_join("%s-new-%s.png" % [slug, view[0]]), view[1], view[2] * reach, aim)
			print("rendered ", name)
			continue
		var patch := _patch(_maps[at[0]], int(at[1]), int(at[2]))
		await _shot(_original(patch), _out.path_join(slug + "-original.png"))
		await _shot(_ours(patch), _out.path_join(slug + "-new.png"))
		var tile := TileDb.get_tile(b)
		var views := [["In place", ""], ["Near, game camera", "-%s-top"], ["Near, front", "-%s-front"], ["Green team, near", "-green-%s-front"], ["Damaged, near", "-stage1-%s-front"], ["Damaged, game camera", "-stage1-%s-top"], ["Destroyed, game camera", "-stage2-%s-top"]]
		var cells := PackedStringArray()
		for view in views:
			var o := slug + (str(view[1]) % "original" if str(view[1]) != "" else "-original") + ".png"
			var n := slug + (str(view[1]) % "new" if str(view[1]) != "" else "-new") + ".png"
			if FileAccess.file_exists(_out.path_join(o)):
				cells.append("<div class=lab>%s</div><img src=\"%s\"><img src=\"%s\">" % [view[0], o, n])
		rows.append("<section><h3>%s <small>byte %d · %s · first on %s (%d, %d) · ours: %s</small></h3><div class=grid><div></div><div class=col>Original</div><div class=col>Open Fire</div>%s</div></section>" % [
			name, b, str(tile.get("shape", "")), str(at[0]).get_file(), int(at[1]), int(at[2]), str(tile.get("item", "")), "".join(cells)])
		print("rendered ", name)
	if _args.has("closeup"):
		quit()  # the near renders only; the table is written by a run without --closeup
		return
	var page := "<!doctype html><meta charset=utf-8><title>Buildings: original and Open Fire</title><style>body{font:14px system-ui;background:#16181c;color:#ddd;margin:16px}h3{margin:28px 0 8px}small{color:#999;font-weight:normal}.grid{display:grid;grid-template-columns:120px minmax(0,420px) minmax(0,420px);gap:6px;align-items:center}.lab{color:#aaa}.col{color:#999;font-size:12px;text-transform:uppercase}img{width:100%%;border-radius:6px}</style><h1>Buildings: the original and Open Fire</h1>%s" % "".join(rows)
	var f := FileAccess.open(_out.path_join("index.html"), FileAccess.WRITE)
	f.store_string(page)
	f.close()
	print("wrote ", _out.path_join("index.html"))
	quit()


## The (2·RADIUS+1)² map bytes round (col, row), as [dc, dr, byte].
func _patch(m: RfmMap, col: int, row: int) -> Array:
	var out := []
	for dr in range(-RADIUS, RADIUS + 1):
		for dc in range(-RADIUS, RADIUS + 1):
			out.append([dc, dr, m.tile(col + dc, row + dr)])
	return out


## Renders `content` in its own world from the in-game camera angle, looking at the patch's centre cell.
func _shot(content: Node3D, path: String, pitch: float = PITCH, tiles: float = (RADIUS * 2 + 1) * 1.25, aim_off := Vector2.ZERO) -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(content)
	var c := _cell(CENTRE.x + aim_off.x, CENTRE.y + aim_off.y)
	var cam := Camera3D.new()
	cam.fov = FOV
	var d := tiles * MapWorld.TILE
	var p := deg_to_rad(pitch)
	vp.add_child(cam)
	var aim := c + Vector3(0, 0.8 if pitch < 40.0 else 0.0, 0)
	cam.position = aim + Vector3(0, sin(p) * d, cos(p) * d)
	cam.look_at(aim, Vector3.UP)
	cam.current = true
	for i in 8:
		await process_frame
	vp.get_texture().get_image().save_png(path)
	vp.queue_free()
	await process_frame


func _cell(col: float, row: float) -> Vector3:
	var g := Vector2((col + 0.5) * MapWorld.TILE - MapWorld.HALF, MapWorld.HALF - (row + 0.5) * MapWorld.TILE)
	return MapWorld.to_3d(g.x, g.y)


# ── ours ──────────────────────────────────────────────────────────────────────


func _ours(patch: Array) -> Node3D:
	var map := RfmMap.blank()
	for t in patch:
		map.tiles[(CENTRE.y + int(t[1])) * RfmMap.COLS + CENTRE.x + int(t[0])] = int(t[2])
	var w := MapWorld.new()
	w.load_rfm(map)
	if int(_args.get("stage", 0)) > 0:
		for t in patch:
			w.stage[w.idx(CENTRE.x + int(t[0]), CENTRE.y + int(t[1]))] = int(_args["stage"])
	var root3 := Node3D.new()
	var tv := TerrainView.new()
	root3.add_child(tv)
	tv.build(w)
	var turrets := Turrets.new()
	turrets.truce = true
	root3.add_child(turrets)
	turrets.setup(w, null)
	if int(_args.get("stage", 0)) > 0:
		for head in turrets.get_children():
			head.visible = false  # blown off, as in a match
	_light(root3, false)
	return root3


# ── the original ──────────────────────────────────────────────────────────────


func _original(patch: Array) -> Node3D:
	var root3 := Node3D.new()
	# Sand beyond the patch, so the frame's edges aren't empty.
	var far := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	pm.material = _flat(_ground_color(0))
	far.mesh = pm
	far.position = _cell(CENTRE.x, CENTRE.y) - Vector3(0, 0.02, 0)
	root3.add_child(far)
	for t in patch:
		var b := int(t[2])
		var at := _cell(CENTRE.x + int(t[0]), CENTRE.y + int(t[1]))
		var tile := TileDb.get_tile(b)
		var shape := str(tile.get("shape", "")).trim_suffix(".")
		var stage := int(_args.get("stage", 0))
		if stage > 0 and tile.get(["", "damagedShape", "destroyedShape"][stage]) != null:
			shape = str(tile.get(["", "damagedShape", "destroyedShape"][stage]))
		var team := 1 if b >= 200 else 0
		var cls := _ground_class(b, shape)
		if cls >= 0:
			_quad(root3, at, [[-16, -16, 0], [16, -16, 0], [16, 16, 0], [-16, 16, 0]], cls, false)
		if shape != "":
			var parts: Array = _shapes["buildings"].get(shape, _shapes["buildings"].get(shape + ".", []))
			_add_parts(root3, parts, at, team)
			if tile.get("item") == "turret" and stage == 0:
				_add_parts(root3, _shapes["turretHeads"].get("largeTower" if shape == "BNO_LARGE_TOWER" else "tower", []), at, team)
	return root3


## The original field's ground class for a cell: a building's own ground, sand for most buildings, else the byte's.
func _ground_class(b: int, shape: String) -> int:
	if shape != "":
		if SHAPE_GROUND.has(shape):
			return SHAPE_GROUND[shape]
		for s in SAND_SHAPES:
			if shape.begins_with(s):
				return 0
	var c: int = GROUND_CLASS_BY_TILE[b] if b < GROUND_CLASS_BY_TILE.size() else 255
	return -1 if c == 255 else c


func _add_parts(parent: Node3D, parts: Variant, at: Vector3, team: int) -> void:
	if parts is Dictionary:
		parts = [parts]
	for part in parts:
		var off: Array = part.get("offset", [0, 0, 0])
		var verts: Array = part["verts"]
		for face in part["faces"]:
			var flags := int(face["flags"])
			var corners := []
			for k in 4:
				var v: Array = verts[int(face["quad"][k])]
				corners.append([float(v[0]) + float(off[0]), float(v[1]) + float(off[1]), float(v[2]) + float(off[2])])
			var cel := int(face["cel"]) + (team if flags & 8 else 0)
			_quad(parent, at, corners, cel, (flags & 0x10) != 0 or _mask_cels.has(cel))


## One quad: corners in px (x east, y south, z up) round `at`; the cel spans it corner to corner. Shadow faces lie on
## the ground, dark.
func _quad(parent: Node3D, at: Vector3, corners: Array, cel: int, shadow: bool) -> void:
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in [0, 1, 2, 0, 2, 3]:
		var c: Array = corners[k]
		var h := 0.4 if shadow else float(c[2])
		st.set_uv(uv[k])
		st.add_vertex(at + Vector3(float(c[0]), h + 0.08, float(c[1])) / MapWorld.PX_PER_WORLD)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material(cel, shadow)
	parent.add_child(mi)


func _material(cel: int, shadow: bool) -> StandardMaterial3D:
	var key := "%d:%s" % [cel, shadow]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var img := _cel_image(cel)
	if img:
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	else:
		m.albedo_color = Color.MAGENTA
	if shadow:
		m.albedo_color = Color(0, 0, 0, 0.45)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _ground_color(cls: int) -> Color:
	var img := _cel_image(cls)
	if img == null:
		return Color8(201, 166, 104)
	var sum := Color(0, 0, 0)
	for y in img.get_height():
		for x in img.get_width():
			sum += img.get_pixel(x, y)
	return sum / float(img.get_width() * img.get_height())


## An Art.car cel as an image: a palette bitmap, or a shadow mask (white where the mask covers).
func _cel_image(index: int) -> Image:
	var d := 0x10 + index * 68
	if index < 0 or d + 68 > _car.size():
		return null
	var w := _car.decode_s32(d + 60)
	var h := _car.decode_s32(d + 64)
	var base := _car.decode_s32(d + 8)
	if w <= 0 or h <= 0 or w > 512 or h > 512 or base <= 0 or base >= _car.size():
		return null
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var mask := true
	for i in 8:
		if _car[d + 48 + i] != MESH_MARKER[i]:
			mask = false
	if mask:
		for row in h:
			var cur := base + _car.decode_u16(base + 2 * row)
			var edges := []
			while cur < _car.size() and _car[cur] != 0:
				edges.append(w if _car[cur] == 0xFF else (_car[cur] * w) / 256)
				cur += 1
			for i in range(0, edges.size() - 1, 2):
				for x in range(maxi(0, edges[i]), mini(w, edges[i + 1])):
					img.set_pixel(x, row, Color.WHITE)
		return img
	if base + w * h > _car.size():
		return null
	for y in h:
		for x in w:
			img.set_pixel(x, y, _palette[_car[base + y * w + x]])
	return img


func _light(parent: Node3D, _original: bool) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.48, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	parent.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(-35), 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.light_angular_distance = 2.5
	parent.add_child(sun)


# ── vehicles ──────────────────────────────────────────────────────────────────


const VEHICLES := [["Jeep", "jeep"], ["Tank", "tank"], ["ASV", "asv"], ["Helicopter", "helicopter"]]
## `sub_4034B0`: the tank's barrel, template `0x4462E0` plus (0, −5.25, 7), over turret verts 15–21 (as the web remake).
const TANK_BARREL := [[-2.2, -6.75, 0], [0, -6.75, 2], [2.2, -6.75, 0], [-1, -6.75, 1.6], [1, -6.75, 1.6], [1, -6.75, -0.5], [-1, -6.75, -0.5]]
## `sub_4035B0`: the ASV's pod, template `0x4469D0` plus (0, 6, 12), over hull verts 44–51; face 13 shows cel 326.
const ASV_POD := [[-3.75, -8.25, 0], [3.75, -8.25, 0], [3.75, 1.5, 0], [-3.75, 1.5, 0], [-3.75, -6, -1], [3.75, -6, -1], [3.75, 0, -1], [-3.75, 0, -1]]
## Views: name, camera pitch, the vehicle's turn (degrees; 0 faces away from the camera), distance in tiles.
const VEHICLE_VIEWS := [["Game camera", PITCH, 200.0, 1.4], ["Side", 14.0, 90.0, 1.15], ["Front", 14.0, 180.0, 1.15], ["Wreck", PITCH, 200.0, 1.4]]


func _run_vehicles() -> void:
	var turret: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_web.path_join("catalog/tank-turret.json")))
	var sections := PackedStringArray()
	for v in VEHICLES:
		var kind := str(v[1])
		var cells := PackedStringArray()
		for team in [0, 1]:
			for view in VEHICLE_VIEWS:
				var slug := "vehicle-%s-%d-%s" % [kind, team, str(view[0]).to_lower().replace(" ", "-")]
				var wreck: bool = view[0] == "Wreck"
				await _shot(_vehicle_original(kind, team, float(view[2]), turret, wreck), _out.path_join(slug + "-original.png"), view[1], view[3] * (1.6 if wreck and kind == "helicopter" else 1.0))
				await _shot(_vehicle_ours(kind, team, float(view[2]), wreck), _out.path_join(slug + "-new.png"), view[1], view[3] * (1.6 if wreck and kind == "helicopter" else 1.0))
				cells.append("<div class=lab>%s%s</div><img src=\"%s-original.png\"><img src=\"%s-new.png\">" % [view[0], ", green" if team == 1 else "", slug, slug])
		sections.append("<section><h3>%s</h3><div class=grid><div></div><div class=col>Original</div><div class=col>Open Fire</div>%s</div></section>" % [v[0], "".join(cells)])
		print("rendered ", v[0])
	var page := "<!doctype html><meta charset=utf-8><title>Vehicles: original and Open Fire</title><style>body{font:14px system-ui;background:#16181c;color:#ddd;margin:16px}h3{margin:28px 0 8px}.grid{display:grid;grid-template-columns:120px minmax(0,420px) minmax(0,420px);gap:6px;align-items:center}.lab{color:#aaa}.col{color:#999;font-size:12px;text-transform:uppercase}img{width:100%%;border-radius:6px}</style><h1>Vehicles: the original and Open Fire</h1>%s" % "".join(sections)
	var f := FileAccess.open(_out.path_join("vehicles.html"), FileAccess.WRITE)
	f.store_string(page)
	f.close()
	print("wrote ", _out.path_join("vehicles.html"))
	quit()


## The original's vehicle on sand, unlit: its hull parts (shadows left out, since they don't turn with it) set up as
## the game draws them standing still, turned `yaw` degrees, `Models.VEHICLE_SCALE` larger as in play. `wreck`: its
## wreck instead (def +352; the helicopter's +356, on the ground).
func _vehicle_original(kind: String, team: int, yaw: float, turret: Dictionary, wreck := false) -> Node3D:
	var root3 := Node3D.new()
	var far := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	pm.material = _flat(_ground_color(0))
	far.mesh = pm
	far.position = _cell(CENTRE.x, CENTRE.y) - Vector3(0, 0.02, 0)
	root3.add_child(far)
	var pivot := Node3D.new()
	pivot.position = _cell(CENTRE.x, CENTRE.y)
	pivot.rotation.y = deg_to_rad(yaw)
	pivot.scale = Vector3.ONE * Models.VEHICLE_SCALE  # as large as the original shows it in play
	root3.add_child(pivot)
	var parts: Array = (_shapes["vehicles"][kind]["def89" if wreck and kind == "helicopter" else "def88" if wreck else "def82"] as Array).duplicate(true)
	if wreck:
		_add_parts(pivot, parts, Vector3.ZERO, team)
		return root3
	if kind == "tank":
		parts.append_array((turret["parts"] as Array).duplicate(true))
	for part in parts:
		var verts: Array = part["verts"]
		if kind == "tank" and verts.size() >= 22:
			for i in TANK_BARREL.size():
				verts[15 + i] = [TANK_BARREL[i][0], TANK_BARREL[i][1] - 5.25, TANK_BARREL[i][2] + 7]
		if kind == "asv" and str(part.get("drawFn", "")) == "4035b0" and verts.size() >= 52:
			for i in ASV_POD.size():
				verts[44 + i] = [ASV_POD[i][0], ASV_POD[i][1] + 6, ASV_POD[i][2] + 12]
			part["faces"][13]["cel"] = 326
		part["faces"] = (part["faces"] as Array).filter(func(fc: Dictionary) -> bool: return int(fc["flags"]) & 0x10 == 0)
	_add_parts(pivot, parts, Vector3.ZERO, team)
	return root3


## Ours: the match's model on a blank map's sand, lit as in a match, turned `yaw` degrees (`wreck`: its wreck).
func _vehicle_ours(kind: String, team: int, yaw: float, wreck := false) -> Node3D:
	var root3 := _ours([[0, 0, 0]])
	if wreck:
		var mi := MeshInstance3D.new()
		mi.mesh = Models.vehicle_wreck(kind, team)
		mi.scale = Vector3.ONE * Models.VEHICLE_SCALE
		mi.position = _cell(CENTRE.x, CENTRE.y)
		mi.rotation.y = deg_to_rad(yaw)
		root3.add_child(mi)
		return root3
	var model := Models.vehicle(kind, team)
	model.position = _cell(CENTRE.x, CENTRE.y)
	model.rotation.y = deg_to_rad(yaw)
	root3.add_child(model)
	return root3


# ── terrain ───────────────────────────────────────────────────────────────────


## Kind of ground, what, map byte (its ground class in `GROUND_CLASS_BY_TILE`).
const TERRAIN := [
	["Sand", "open", 0], ["Sand", "darker patch", 21], ["Grass", "field", 88], ["Grass", "edge onto sand", 46],
	["Grass", "corner", 84], ["Shore", "straight", 2], ["Shore", "outer corner", 6], ["Shore", "inner corner", 22],
	["Water", "shallow", 20], ["Water", "deep", 1], ["Water", "shallow into deep", 40], ["Road", "straight", 52],
	["Road", "corner", 54], ["Road", "T junction", 75], ["Road", "crossing", 72], ["Bridge", "", 49],
	["Bunker pad", "", 57], ["Rocks", "in water", 127], ["Palms", "on grass", 130],
]


func _run_terrain() -> void:
	var rows := PackedStringArray()
	for v in TERRAIN:
		var b := int(v[2])
		var name := str(v[0]) + (" · " + str(v[1]) if str(v[1]) != "" else "")
		var slug := "terrain-%d" % b
		if not _first.has(b):
			print("not on any retail map: ", name)
			continue
		var at: Array = _first[b]
		var patch := _patch(_maps[at[0]], int(at[1]), int(at[2]))
		await _shot(_original(patch), _out.path_join(slug + "-original.png"))
		await _shot(_ours(patch), _out.path_join(slug + "-new.png"))
		await _shot(_original(patch), _out.path_join(slug + "-original-close.png"), PITCH, 2.2)
		await _shot(_ours(patch), _out.path_join(slug + "-new-close.png"), PITCH, 2.2)
		rows.append("<section><h3>%s <small>byte %d · ground class %d · first on %s (%d, %d)</small></h3><div class=grid><div></div><div class=col>Original</div><div class=col>Open Fire</div><div class=lab>Patch</div><img src=\"%s-original.png\"><img src=\"%s-new.png\"><div class=lab>Close</div><img src=\"%s-original-close.png\"><img src=\"%s-new-close.png\"></div></section>" % [
			name, b, GROUND_CLASS_BY_TILE[b], str(at[0]).get_file(), int(at[1]), int(at[2]), slug, slug, slug, slug])
		print("rendered ", name)
	var page := "<!doctype html><meta charset=utf-8><title>Terrain: original and Open Fire</title><style>body{font:14px system-ui;background:#16181c;color:#ddd;margin:16px}h3{margin:28px 0 8px}small{color:#999;font-weight:normal}.grid{display:grid;grid-template-columns:120px minmax(0,420px) minmax(0,420px);gap:6px;align-items:center}.lab{color:#aaa}.col{color:#999;font-size:12px;text-transform:uppercase}img{width:100%%;border-radius:6px}</style><h1>Terrain: the original and Open Fire</h1>%s" % "".join(rows)
	var f := FileAccess.open(_out.path_join("terrain.html"), FileAccess.WRITE)
	f.store_string(page)
	f.close()
	print("wrote ", _out.path_join("terrain.html"))
	quit()
