## Radar / tactical map, drawn the way the web remake does (`ui/tacticalMap.ts`): one pixel per tile, dark-blue
## land on lighter-blue sea, intact walls and turrets in team colours, a thin cross on each flag house, a ring on
## each bunker, vehicles as small squares (the helicopter as a plus), a flag icon for an exposed flag, and the
## damage dot in the middle after a hit. In the console it shows a 33-tile window round your vehicle; in the motor
## pool the whole map.
class_name Minimap
extends Control

const WATER := Color("03619a")
const LAND := Color("104d82")
# Team colours (walls, turrets, vehicles, the exposed-flag icon) come from `TeamPalette`; by default the original's
# brown and green, with the brown team's flag orange and the green team's white.
const RADIUS_TILES := 16

## Markers set by the game: [{pos: Vector2 (world), type: vehicle|heli|bunker|flag, team: int}]
var markers: Array = []
## Console radar: window round `center`; otherwise the whole map.
var radar_style := false
var zoom_tiles := 0.0
var center := Vector2.ZERO
## Radar arrow (`radarArrow.ts`): world position of the other player's vehicle; an arrow at the radar edge points
## to it while it is off the radar. Vector2.INF = none.
var arrow_target := Vector2.INF
## Damage dot frame 0–15 (bigger = less armour), -1 when not showing.
var damage_frame := -1
var texture: ImageTexture
var _image: Image
var _world: MapWorld


static func cell_color(w: MapWorld, col: int, row: int) -> Color:
	var t := w.tile_info(col, row)
	var intact := w.cell_stage(col, row) != MapWorld.Stage.DESTROYED
	var team := w.cell_owner(col, row)
	var item = t.get("item")
	if intact and team >= 0:
		if item == "wall" or item == "gate":
			return TeamPalette.wall(team)
		if item == "turret":
			return TeamPalette.turret(team)
	if w.bridge_axis(col, row) != MapWorld.Span.NONE:
		return LAND
	if t.get("terrain") == "water":
		return WATER
	# Same as w.water_level() at the cell centre, without the position round trip: a destroyed span is open sea,
	# otherwise the tile's water sample under its centre.
	var i := w.idx(col, row)
	if (w.span[i] != MapWorld.Span.NONE or str(t.get("shape", "")).begins_with("BNO_BRIGE")) and w.stage[i] == MapWorld.Stage.DESTROYED:
		return WATER
	var water: Array = t.get("water", [])
	var n := TileDb.sub
	@warning_ignore("integer_division")
	return WATER if not water.is_empty() and int(water[(n / 2) * n + n / 2]) >= 2 else LAND


## Map preview in natural colours (the tiles' own sand, sea, roads) with structures marked in team colours.
static func preview_image(w: MapWorld) -> Image:
	var img := Image.create(MapWorld.COLS, MapWorld.ROWS, false, Image.FORMAT_RGBA8)
	for row in MapWorld.ROWS:
		for col in MapWorld.COLS:
			var t := w.tile_info(col, row)
			var c := TileDb.average_color(w.tile_id(col, row))
			var item = t.get("item")
			if Scenery.repaints_ground():
				# The land as the player's scenery paints it (a tile's average, by what most of it is).
				var kind := Scenery.Ground.SEABED if t.get("terrain") == "water" else (Scenery.Ground.ROAD if item == "road" else
					(Scenery.Ground.GRASS if c.g > c.r * 0.98 else Scenery.Ground.SAND))
				c = Scenery.ground(c, kind)
			if item in ["palm", "bush", "bed"]:
				c = Color(0.3, 0.5, 0.22)
			elif item != null and item != "road" and t.get("terrain") != "water":
				var o := w.cell_owner(col, row)
				c = Models.team_color(o).lightened(0.15) if o >= 0 else c.darkened(0.25)
			img.set_pixel(col, row, c)
	return img


## Radar colours of every cell. Each view builds several minimaps of the same world, so the image is made once and
## copied; one world is kept, and its image is dropped as soon as any cell changes.
static var _cached_world := 0
static var _cached_image: Image


static func map_image(w: MapWorld) -> Image:
	var key := w.get_instance_id()
	if _cached_world != key or _cached_image == null:
		var img := Image.create(MapWorld.COLS, MapWorld.ROWS, false, Image.FORMAT_RGBA8)
		for row in MapWorld.ROWS:
			for col in MapWorld.COLS:
				img.set_pixel(col, row, cell_color(w, col, row))
		_cached_world = key
		_cached_image = img
		w.cell_changed.connect(func(_c: int, _r: int) -> void:
			if _cached_world == key:
				_cached_image = null, CONNECT_ONE_SHOT)
	return _cached_image.duplicate()


func build(w: MapWorld) -> void:
	_world = w
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	_image = map_image(w)
	texture = ImageTexture.create_from_image(_image)
	w.cell_changed.connect(_on_cell_changed)
	queue_redraw()


func _on_cell_changed(col: int, row: int) -> void:
	_image.set_pixel(col, row, cell_color(_world, col, row))
	texture.update(_image)
	_cells_changed += 1  # a flag house may have fallen: its cross goes


## What the last drawing showed (`refresh`), and how many cells had changed by then.
var _drawn := []
var _cells_changed := 0


## Redraw only when something it shows has changed: the markers, the radar's window, the off-screen arrow, the damage
## dot, a found flag's blink, a flag house falling. Called every frame by the views instead of `queue_redraw`.
func refresh() -> void:
	var blink := false
	for m in markers:
		if m.get("type") == "flag":  # only a found flag blinks
			blink = fmod(Time.get_ticks_msec() / 1000.0, 0.6) >= 0.35
			break
	var now := [markers, center if radar_style else Vector2.ZERO, arrow_target, damage_frame, size, blink, _cells_changed]
	if now != _drawn:
		_drawn = now.duplicate(true)
		queue_redraw()


## World position → tile coordinates (fractional).
static func _tile_of(p: Vector2) -> Vector2:
	return Vector2((p.x + MapWorld.HALF) / MapWorld.TILE, (MapWorld.HALF - p.y) / MapWorld.TILE)


func _draw() -> void:
	if texture == null:
		return
	var src := Rect2(0, 0, MapWorld.COLS, MapWorld.ROWS)
	if radar_style:
		var span_y := RADIUS_TILES * 2.0 + 1.0
		var span := Vector2(span_y * size.x / maxf(size.y, 1.0), span_y)
		src = Rect2(_tile_of(center) - span * 0.5, span)
	draw_rect(Rect2(Vector2.ZERO, size), WATER)
	draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), src)
	var px := size.y / src.size.y  # pixels per tile
	var to_screen := func(tile: Vector2) -> Vector2: return (tile - src.position) * px
	# Flag houses: a thin cross.
	for team in 2:
		for cell in _world.flag_buildings[team]:
			if _world.cell_stage(cell.x, cell.y) == MapWorld.Stage.DESTROYED:
				continue
			var p: Vector2 = to_screen.call(Vector2(cell) + Vector2(0.5, 0.5))
			var arm := maxf(4.0, 0.55 * px)
			draw_line(p - Vector2(arm, 0), p + Vector2(arm, 0), TeamPalette.turret(team), 1.0)
			draw_line(p - Vector2(0, arm), p + Vector2(0, arm), TeamPalette.turret(team), 1.0)
	for m in markers:
		var p: Vector2 = to_screen.call(_tile_of(m["pos"]))
		var team: int = clampi(int(m.get("team", 0)), 0, 1)
		var cell := maxf(px, 2.0)
		match m.get("type", "vehicle"):
			"bunker":
				draw_rect(Rect2(p - Vector2(1.5, 1.5) * cell, Vector2(3, 3) * cell), TeamPalette.turret(team), false, maxf(1.0, cell * 0.9))
			"drone":
				draw_rect(Rect2(p - Vector2(1, 1) * cell, Vector2(2, 2) * cell), Color("ff5a5a"))
			"heli":
				draw_rect(Rect2(p - Vector2(1.5, 0.5) * cell, Vector2(3, 1) * cell), TeamPalette.vehicle(team))
				draw_rect(Rect2(p - Vector2(0.5, 1.5) * cell, Vector2(1, 3) * cell), TeamPalette.vehicle(team))
			"flag":
				# A found (exposed) flag blinks so it is easy to spot: 0.35 s on, 0.25 s off.
				if fmod(Time.get_ticks_msec() / 1000.0, 0.6) >= 0.35:
					continue
				var c: Color = TeamPalette.flag(team)
				draw_rect(Rect2(p + Vector2(-0.5, -9.0) * cell * 0.45, Vector2(2, 9) * cell * 0.45), c)  # pole
				draw_rect(Rect2(p + Vector2(1.5, -9.0) * cell * 0.45, Vector2(5, 4) * cell * 0.45), c)  # banner
			_:
				draw_rect(Rect2(p - Vector2(1.5, 1.5) * cell, Vector2(3, 3) * cell), TeamPalette.vehicle(team))
	if radar_style:
		var step := size.y / 6.0
		var x := 0.0
		while x <= size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.45, 0.8, 1.0, 0.22))
			x += step
		var y := 0.0
		while y <= size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.45, 0.8, 1.0, 0.22))
			y += step
		if arrow_target != Vector2.INF:
			var t := (_tile_of(arrow_target) - src.position) / src.size
			if t.x < 0.0 or t.y < 0.0 or t.x > 1.0 or t.y > 1.0:
				var d := (t - Vector2(0.5, 0.5)).normalized()
				var tip := size * 0.5 + d * (minf(size.x, size.y) * 0.5 - 4.0)
				var side := Vector2(-d.y, d.x)
				draw_colored_polygon(PackedVector2Array([tip, tip - d * 11.0 + side * 6.0, tip - d * 11.0 - side * 6.0]), Color(1.0, 0.35, 0.25))
		if damage_frame >= 0:
			_draw_damage_dot()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6), false, 2.0)


## Damage dot gradient by distance from the centre as a share of the full-size dot: a red core, through orange,
## to a yellow rim. Small dots therefore show only the red/orange middle; yellow comes in as the dot grows.
const DOT_STOPS := [
	[0.0, Color8(237, 0, 0)], [0.06, Color8(237, 0, 0)], [0.16, Color8(255, 54, 0)], [0.3, Color8(252, 106, 0)],
	[0.5, Color8(251, 164, 0)], [0.75, Color8(255, 229, 0)], [1.0, Color8(255, 245, 0)],
]


static func _dot_color(t: float) -> Color:
	for i in range(1, DOT_STOPS.size()):
		if t <= DOT_STOPS[i][0]:
			var a: Array = DOT_STOPS[i - 1]
			var b: Array = DOT_STOPS[i]
			return (a[1] as Color).lerp(b[1], (t - a[0]) / (b[0] - a[0]))
	return DOT_STOPS[-1][1]


## The original's 16 dot sizes grow about evenly from a few pixels to the whole radar: the last step before the
## vehicle is destroyed covers the map window completely (corners included).
func _draw_damage_dot() -> void:
	var c := size * 0.5
	var full := c.length() + 1.0  # reaches the corners
	var smallest := minf(size.x, size.y) * 0.05
	var r := lerpf(smallest, full, damage_frame / 15.0)
	var rings := maxi(6, int(r / 2.0))
	for i in rings:
		var rr := r * (1.0 - float(i) / rings)
		draw_circle(c, rr, _dot_color(rr / full))
