## Map editor: paint the 128×128 RFM tile grid with our low-poly tile atlas, edit the header settings, open and save
## .rfm files (byte-compatible with the web editor and RFMedit) and test-drive the map. Works like the web editor in
## `src/map-editor/`.
##
## Mouse: left drag paints · Shift-drag fills a box · Alt-click picks the tile under the cursor · right/middle drag or
## Space-drag pans · wheel zooms. Keys: Ctrl+Z undo, Ctrl+Shift+Z / Ctrl+Y redo, Ctrl+S save, F fit the map, and each
## plate's underlined letter.
##
## Laid out in the 1996 kit (`art/ui-mockups`, screen "editor"): the canvas in a gunmetal ring on the bunker wall, a
## steel column of file plates on the right, the map settings and tile palette in a `Bunker` screen under it, and a
## `PlateBar` with BACK / UNDO / REDO whose grey line carries the mouse help.
class_name MapEditor
extends Control

signal exit_requested
## The current map, to play straight away (the editor keeps its state until it is shown again).
signal test_drive_requested(map: RfmMap)

## Size of one map cell on the canvas at zoom 1.
const TILE_PX := 32
const OVERVIEW_PX := 8
const UNDO_LIMIT := 100
## Layout at 1280×720 (the right side keeps its size; the canvas takes what the window adds).
const MARGIN := 20.0
const SIDE_W := 400.0
## One plate of the file column.
const PLATE_H := 38.0
## Between the column and the settings bunker (its tab sits in it).
const SIDE_GAP := 18.0
## The gunmetal ring round the canvas.
const RING := 6.0
## Width of the labels in the settings' left column.
const LABEL_W := 62.0
const CANVAS_BG := Color8(14, 16, 20)
const HELP := "Drag paints · Shift box fill · Alt pick · right drag pans · wheel zoom · F fit · Ctrl+S save"
## Where "Save" puts new maps by default (maps/ in the data folder); the map lists pick them up from here.
static func user_dir() -> String:
	return GamePaths.data_dir().path_join("maps")

var map: RfmMap
## File the map was opened from or last saved to ("" = never saved).
var path := ""
var dirty := false
var selected := 0

var _atlas: Texture2D
var _rects: Array[Rect2] = []
var _small_atlas: Image
var _names: Array[String] = []
var _paintable: Array[bool] = []
var _undo: Array[PackedByteArray] = []
var _redo: Array[PackedByteArray] = []
var _canvas: MapCanvas
var _file_label: Label
var _hover_label: Label
## Why the last paint left cells alone (`MapRules`); clears on the next paint that breaks no rule.
var _rule_label: Label
var _selected_label: Label
var _selected_icon: TextureRect
var _palette_buttons := {}
var _fields := {}
## The file column's plates by action ("new", "open", "save", "save_as", "test", "random"); their letters are handled
## here, the bar's by `PlateBar`.
var _plates := {}
var _bar: PlateBar
var _undo_plate: SteelPlate
var _redo_plate: SteelPlate
var _dialog: FileDialog
var _confirm: ConfirmationDialog
var _message: AcceptDialog


func _init(p_map: RfmMap = null, p_path: String = "") -> void:
	map = p_map if p_map else RfmMap.blank()
	path = p_path


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()  # also reaches the confirm / message dialogs
	_load_atlas()
	add_child(Kit.wall())
	add_child(_build_canvas())
	add_child(_build_column())
	add_child(_build_settings())
	add_child(_build_bar())
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.filters = PackedStringArray(["*.rfm ; Open Fire maps"])
	_dialog.use_native_dialog = true
	_dialog.file_selected.connect(_on_file_chosen)
	add_child(_dialog)
	_confirm = ConfirmationDialog.new()
	_confirm.dialog_text = "Discard unsaved changes?"
	add_child(_confirm)
	_message = AcceptDialog.new()
	add_child(_message)
	_refresh_all()
	_canvas.fit.call_deferred()


# ── tiles ─────────────────────────────────────────────────────────────────────


## Our own low-poly tiles: the game's models seen from above, rendered by tools/render_editor_tiles.gd into 64 px
## cells, 16 to a row by tile id. The names, and which ids the palette offers, come from data/editor_tiles.json.
const ATLAS_PATH := "res://assets/editor_tiles.png"
const NAMES_PATH := "res://data/editor_tiles.json"
const ATLAS_PX := 64
const ATLAS_COLS := 16
## The rendered tiles are smoothed when scaled.
const FILTER := CanvasItem.TEXTURE_FILTER_LINEAR


func _load_atlas() -> void:
	var tex := load(ATLAS_PATH) as Texture2D
	var img := tex.get_image() if tex else null
	if img == null:
		push_error("Missing %s" % ATLAS_PATH)
		img = Image.create(ATLAS_PX * ATLAS_COLS, ATLAS_PX * ATLAS_COLS, false, Image.FORMAT_RGBA8)
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	_atlas = ImageTexture.create_from_image(img)
	_small_atlas = img.duplicate()
	@warning_ignore("integer_division")
	_small_atlas.resize(img.get_width() * OVERVIEW_PX / ATLAS_PX, img.get_height() * OVERVIEW_PX / ATLAS_PX, Image.INTERPOLATE_LANCZOS)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NAMES_PATH))
	var names: Dictionary = parsed.get("names", {}) if parsed is Dictionary else {}
	if names.is_empty():
		push_error("No tile names in %s" % NAMES_PATH)
	_rects.resize(256)
	_names.resize(256)
	_paintable.resize(256)
	for id in 256:
		@warning_ignore("integer_division")
		_rects[id] = Rect2(Vector2(id % ATLAS_COLS, id / ATLAS_COLS) * ATLAS_PX, Vector2(ATLAS_PX, ATLAS_PX))
		_paintable[id] = names.has(str(id))
		_names[id] = _with_team(id, str(names.get(str(id), "Tile %d" % id)))


## Bunkers and structures (ids from 160) get the colour their icon shows. The atlas is rendered with the default team
## colours, and the models paint a tile for its team, else its owner, else team 0, so the unowned houses 188 and 228
## come out brown too.
static func _with_team(id: int, tile_label: String) -> String:
	var tile := TileDb.get_tile(id)
	if tile.get("item") == null or (id < 160 and tile.get("item") != "bunker"):
		return tile_label  # terrain, roads, bridges, plants and rocks carry no team paint
	var team: Variant = tile.get("team") if tile.get("team") != null else tile.get("owner")
	return "%s (%s)" % [tile_label, TeamPalette.PRESETS[TeamPalette.DEFAULT[int(team) if team != null else 0]]["name"]]


func tile_rect(id: int) -> Rect2:
	return _rects[id]


func tile_name(id: int) -> String:
	return _names[id]


func tile_icon(id: int) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = _atlas
	t.region = _rects[id]
	return t


func atlas() -> Texture2D:
	return _atlas


## Blit tile `id` into an overview image at cell (col, row).
func blit_overview(img: Image, col: int, row: int, id: int) -> void:
	var r := _rects[id]
	var s := float(OVERVIEW_PX) / ATLAS_PX
	img.blit_rect(_small_atlas, Rect2i(int(r.position.x * s), int(r.position.y * s), OVERVIEW_PX, OVERVIEW_PX), Vector2i(col, row) * OVERVIEW_PX)


static func is_terrain_tile(id: int) -> bool:
	return id < 160 and TileDb.get_tile(id).get("item") == null


# ── editing ───────────────────────────────────────────────────────────────────


## Start of a stroke or box fill: remember the grid for undo.
func begin_edit() -> void:
	_undo.append(map.tiles.duplicate())
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_update_history()


## Paint the selected tile where the rules allow (`MapRules`): no objects on roads, bridges or water; a gate only
## with room for a turret on each side, which it gets; a wall gets a turret at each open end of its run; and a
## turret a wall or gate needs stays (a wall may still run on through the turret that ends it, which moves along).
## Refused cells are left alone and the status bar says why.
func paint(cells: Array) -> void:
	var changed := false
	var problem := ""
	for c in cells:
		var cell: Vector2i = c
		if map.tile(cell.x, cell.y) == selected:
			continue
		var extra := {}  # cell -> tile the rules add along with this one
		var why := _paint_problem(cell, extra)
		if why != "":
			problem = why
			continue
		_set_cell(cell, selected)
		for e in extra:
			_set_cell(e, extra[e])
		changed = true
	_rule_label.text = problem
	if changed:
		_set_dirty(true)


func _set_cell(cell: Vector2i, id: int) -> void:
	if map.tile(cell.x, cell.y) != id:
		map.set_tile(cell.x, cell.y, id)
		_canvas.cell_changed(cell)


func _tile_at(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= RfmMap.COLS or c.y >= RfmMap.ROWS:
		return -1
	return map.tile(c.x, c.y)


## Why the selected tile can't go at `cell` ("" = it can); fills `extra` with the turrets it brings.
func _paint_problem(cell: Vector2i, extra: Dictionary) -> String:
	var why := MapRules.placement_problem(map.tile(cell.x, cell.y), selected)
	if why != "":
		return why
	var needed := MapRules.turret_needed_by(_tile_at, cell)
	if not needed.is_empty():
		var along := ("x" if MapRules.wall_axis(selected) == Vector2i(1, 0) else "y") if MapRules.is_wall(selected) else ""
		if needed != [along]:
			return "That turret %s" % ("guards a gate" if "gate" in needed else "ends a wall")
	if MapRules.is_gate(selected):
		var turret := MapRules.gate_turret(selected)
		var flanks := MapRules.gate_flanks(cell, selected)
		var line := flanks[1] - flanks[0]
		for f in flanks:
			# Dropping a gate into a wall: its turrets take the wall cells either side.
			var in_line := MapRules.is_wall(_tile_at(f)) and MapRules.wall_axis(_tile_at(f)) * 2 == line
			var reason := "" if in_line else _turret_spot_problem(f, turret)
			if reason != "":
				return "A gate needs a turret on each side: %s" % reason
			extra[f] = turret
	if MapRules.is_wall(selected):
		# The run as it will be with this cell painted.
		var after := func(c: Vector2i) -> int: return selected if c == cell else _tile_at(c)
		var turret := MapRules.wall_turret(selected)
		for e in MapRules.wall_ends(after, cell, selected):
			if MapRules.is_turret(_tile_at(e)):
				continue
			var reason := _turret_spot_problem(e, turret)
			if reason != "":
				return "A wall must end in a turret: %s" % reason
			extra[e] = turret
	return ""


## Why a turret the rules add can't go at `c` ("" = it can): off the map, on a road, bridge or water, or where
## something else already stands (a turret there already will do).
func _turret_spot_problem(c: Vector2i, turret: int) -> String:
	var id := _tile_at(c)
	if id < 0:
		return "no room at the map edge"
	if MapRules.is_turret(id):
		return ""
	var why := MapRules.placement_problem(id, turret)
	if why != "":
		return why.to_lower()
	if MapRules.is_object(id):
		return "something already stands at %d, %d" % [c.x, c.y]
	return ""


## Replace the tiles with a generated island (`MapGenerator`), one- or two-player as the Players field says. The
## header stays as set; the whole fill is one undo step.
func random_map() -> void:
	var m := MapGenerator.generate(randi_range(1, 999999), 2 if map.multiplayer else 1)
	if m == null:
		_rule_label.text = "No map came out of that seed; try again"
		return
	begin_edit()
	map.tiles = m.tiles
	_rule_label.text = ""
	_canvas.rebuild()
	_set_dirty(true)


func pick(cell: Vector2i) -> void:
	select_tile(map.tile(cell.x, cell.y))


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(map.tiles.duplicate())
	map.tiles = _undo.pop_back()
	_canvas.rebuild()
	_set_dirty(true)
	_update_history()


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(map.tiles.duplicate())
	map.tiles = _redo.pop_back()
	_canvas.rebuild()
	_set_dirty(true)
	_update_history()


func select_tile(id: int) -> void:
	if _palette_buttons.has(selected):
		(_palette_buttons[selected] as Button).button_pressed = false
	selected = id
	if _palette_buttons.has(id):
		(_palette_buttons[id] as Button).button_pressed = true
	_selected_icon.texture = tile_icon(id)
	_selected_label.text = "%s  (%d)" % [tile_name(id), id]


func show_hover(cell: Vector2i) -> void:
	if cell.x < 0:
		_hover_label.text = ""
		return
	var id := map.tile(cell.x, cell.y)
	_hover_label.text = "col %d, row %d   ·   %s (%d)" % [cell.x, cell.y, tile_name(id), id]


func _set_dirty(on: bool) -> void:
	dirty = on
	_file_label.text = ("%s%s" % [path.get_file() if path != "" else "Untitled map", "  •" if dirty else ""])


# ── layout ────────────────────────────────────────────────────────────────────


## The canvas in a gunmetal ring, with a status strip under it: the file, the cell under the mouse, and why the last
## paint was refused.
func _build_canvas() -> Control:
	var frame := PanelContainer.new()
	frame.anchor_right = 1.0
	frame.anchor_bottom = 1.0
	frame.offset_left = MARGIN - RING
	frame.offset_top = MARGIN - RING
	frame.offset_right = -(SIDE_W + MARGIN * 2.0) + RING
	frame.offset_bottom = -(Kit.BAR_H + 12.0) + RING
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color8(61, 70, 96)
	ring.set_corner_radius_all(10)
	ring.set_content_margin_all(RING)
	ring.shadow_color = Color(0, 0, 0, 0.45)
	ring.shadow_size = 8
	ring.shadow_offset = Vector2(0, 4)
	frame.add_theme_stylebox_override("panel", ring)
	# The screen inside the ring rounds the canvas's corners off (it clips its children to its own shape).
	var screen := PanelContainer.new()
	var inner := StyleBoxFlat.new()
	inner.bg_color = CANVAS_BG
	inner.set_corner_radius_all(6)
	screen.add_theme_stylebox_override("panel", inner)
	screen.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	frame.add_child(screen)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	screen.add_child(v)
	_canvas = MapCanvas.new(self)
	_canvas.texture_filter = FILTER
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Leaving the plates for the canvas puts them out, so Space (pan) can't press the one last lit.
	_canvas.mouse_entered.connect(func() -> void:
		if get_viewport().gui_get_focus_owner() is BaseButton:
			_canvas.grab_focus())
	v.add_child(_canvas)
	var status := PanelContainer.new()
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color8(8, 9, 12)
	strip.border_color = Color(1, 1, 1, 0.08)
	strip.border_width_top = 1
	strip.content_margin_left = 12
	strip.content_margin_right = 12
	strip.content_margin_top = 3
	strip.content_margin_bottom = 3
	status.add_theme_stylebox_override("panel", strip)
	v.add_child(status)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 16)
	status.add_child(srow)
	_file_label = _status_label(Kit.AMBER)
	srow.add_child(_file_label)
	_hover_label = _status_label(Kit.TEXT)
	_hover_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hover_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	srow.add_child(_hover_label)
	_rule_label = _status_label(Color8(255, 106, 80))
	srow.add_child(_rule_label)
	return frame


func _status_label(color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", Kit.heading_font())
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", color)
	return l


## The file column: one steel sheet cut into plates, each pressed by its underlined letter.
func _build_column() -> Control:
	var rows := [
		["new", "New", 0, func() -> void: _guard(_new_map), "Start an empty map."],
		["open", "Open", 0, func() -> void: _guard(_open_dialog), "Open an .rfm map file."],
		["save", "Save", 0, save, "Save the map (Ctrl+S); asks for a file the first time."],
		["save_as", "Save as", 5, _save_dialog, "Save the map to a new file."],
		["test", "Test drive", 0, func() -> void: test_drive_requested.emit(_copy_map()),
			"Play this map now (single player). You come back here afterwards."],
		["random", "Random map", 7, random_map,
			"Fill the map with a new generated island for the Players setting (Ctrl+Z undoes it)."],
	]
	var col := Control.new()
	col.anchor_left = 1.0
	col.anchor_right = 1.0
	col.offset_left = -(SIDE_W + MARGIN)
	col.offset_right = -MARGIN
	col.offset_top = MARGIN
	col.offset_bottom = MARGIN + PLATE_H * rows.size()
	var shadow := Panel.new()
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color8(60, 62, 66)
	sh.set_corner_radius_all(4)
	sh.shadow_color = Color(0, 0, 0, 0.45)
	sh.shadow_size = 10
	sh.shadow_offset = Vector2(0, 5)
	shadow.add_theme_stylebox_override("panel", sh)
	shadow.set_anchors_preset(Control.PRESET_FULL_RECT)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(shadow)
	var sheet := TextureRect.new()
	sheet.texture = Kit.steel(Vector2i(int(SIDE_W), int(PLATE_H * rows.size())))
	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.stretch_mode = TextureRect.STRETCH_SCALE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sheet)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 0)
	col.add_child(v)
	for r in rows:
		var p := SteelPlate.new(r[1], 16)
		p.hotkey = r[2]
		p.tooltip_text = r[4]
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		p.pressed.connect(r[3])
		v.add_child(p)
		_plates[r[0]] = p
	return col


## The settings bunker: chips for the map's settings and the two halves of the palette, and the tile being painted.
func _build_settings() -> Control:
	var b := Bunker.new("Settings", 14, 12)
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = -(SIDE_W + MARGIN)
	b.offset_right = -MARGIN
	b.offset_top = MARGIN + PLATE_H * _plates.size() + SIDE_GAP
	b.offset_bottom = -(Kit.BAR_H + 12.0)
	b.content.add_theme_constant_override("separation", 10)
	var terrain: Array[int] = []
	var structures: Array[int] = []
	for id in 238:
		if _paintable[id]:
			(terrain if is_terrain_tile(id) else structures).append(id)
	var pages: Array[Control] = [_map_page(), _palette(terrain), _palette(structures)]
	b.content.add_child(Chip.row(["Map", "Terrain", "Structures"], 0, func(i: int) -> void:
		for j in pages.size():
			pages[j].visible = j == i, 15))
	for i in pages.size():
		pages[i].size_flags_vertical = Control.SIZE_EXPAND_FILL
		pages[i].visible = i == 0
		b.content.add_child(pages[i])
	# The tile being painted (the mockup's "Tile" row), under every page.
	var sel := HBoxContainer.new()
	sel.add_theme_constant_override("separation", 10)
	b.content.add_child(sel)
	var tag := _field_label("Tile")
	tag.custom_minimum_size = Vector2(LABEL_W, 0)
	sel.add_child(tag)
	_selected_icon = TextureRect.new()
	_selected_icon.custom_minimum_size = Vector2(32, 32)
	_selected_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_selected_icon.texture_filter = FILTER
	sel.add_child(_selected_icon)
	_selected_label = Label.new()
	_selected_label.add_theme_font_override("font", Kit.heading_font())
	_selected_label.add_theme_font_size_override("font_size", 17)
	_selected_label.add_theme_color_override("font_color", Kit.TEXT)
	_selected_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_selected_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sel.add_child(_selected_label)
	return b


## Name, author, players and difficulty, then the vehicle, drone and mine counts.
func _map_page() -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	scroll.add_child(v)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	_fields["map_name"] = _line_field(grid, "Name", "map_name", RfmMap.MAX_NAME)
	_fields["author"] = _line_field(grid, "Author", "author", 40)
	var players_label := _field_label("Players")
	players_label.custom_minimum_size = Vector2(LABEL_W, 0)
	grid.add_child(players_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	grid.add_child(row)
	var players := Chip.row(["1", "2"], 0, func(i: int) -> void:
		if map.multiplayer != (i == 1):
			map.multiplayer = i == 1
			_set_dirty(true), 15)
	(players.get_child(0) as Control).tooltip_text = "One player against the computer."
	(players.get_child(1) as Control).tooltip_text = "Two players."
	row.add_child(players)
	_fields["multiplayer"] = players
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	_fields["difficulty"] = _spin_field(row, "Difficulty", 1, 9, "Original level difficulty 1–9 (turret fire, drones).")
	(_fields["difficulty"] as Control).size_flags_horizontal = Control.SIZE_FILL
	var counts := GridContainer.new()
	counts.columns = 6
	counts.add_theme_constant_override("h_separation", 8)
	counts.add_theme_constant_override("v_separation", 8)
	v.add_child(counts)
	_fields["jeep_lives"] = _spin_field(counts, "Jeeps", 0, 199)
	_fields["helicopter_lives"] = _spin_field(counts, "Helis", 0, 199)
	_fields["tank_lives"] = _spin_field(counts, "Tanks", 0, 199)
	_fields["asv_lives"] = _spin_field(counts, "ASVs", 0, 199)
	_fields["drones"] = _spin_field(counts, "Drones", 0, 5, "Enemy drones per team.")
	_fields["mines"] = _spin_field(counts, "Mines", 0, 255, "Random field mines; 255 = the game's default.")
	return scroll


func _palette(ids: Array[int]) -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	scroll.add_child(grid)
	var normal := UiTheme.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 2, 4, 1)
	var hover := UiTheme.box(Color(1, 1, 1, 0.06), Color(Kit.GLOW, 0.6), 2, 4, 1)
	var on := UiTheme.box(Color(0.32, 0.16, 0.05, 0.6), Kit.GLOW, 2, 4, 1)
	on.shadow_color = Color(Kit.GLOW, 0.45)
	on.shadow_size = 5
	for id in ids:
		var b := Button.new()
		b.toggle_mode = true
		b.icon = tile_icon(id)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(44, 44)
		b.texture_filter = FILTER
		b.tooltip_text = "%s (%d)" % [tile_name(id), id]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.pressed.connect(select_tile.bind(id))
		grid.add_child(b)
		_palette_buttons[id] = b
	return scroll


## BACK / UNDO / REDO, and the mouse help in the grey line.
func _build_bar() -> Control:
	_bar = PlateBar.new()
	_bar.add("Back", func() -> void: _guard(func() -> void: exit_requested.emit()), "Back · to the main menu", 16)
	_undo_plate = _bar.add("Undo", undo, "Undo · Ctrl+Z", 16)
	_redo_plate = _bar.add("Redo", redo, "Redo · Ctrl+Shift+Z", 16)
	_undo_plate.tooltip_text = "Undo the last stroke (Ctrl+Z)."
	_redo_plate.tooltip_text = "Redo it (Ctrl+Shift+Z)."
	_bar.set_hint(HELP)
	return _bar


func _update_history() -> void:
	if _undo_plate:
		_undo_plate.set_disabled_state(_undo.is_empty())
		_redo_plate.set_disabled_state(_redo.is_empty())


## Settings labels: caps in the bunker screen's dim grey.
func _field_label(text: String, px: int = 15) -> Label:
	var l := Kit.heading(text, px, Kit.TEXT_DIM)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Today's fields, made compact for the bunker screen. While one has the keyboard, the bar's letters stay off.
func _style_field(c: Control) -> void:
	UiTheme.style_field(c, 16)
	var e: LineEdit = (c as SpinBox).get_line_edit() if c is SpinBox else c
	for st in ["normal", "read_only", "focus", "disabled"]:
		var sb := e.get_theme_stylebox(st) as StyleBoxFlat
		if sb:
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			sb.content_margin_left = 8
			sb.content_margin_right = 6
	e.add_theme_constant_override("minimum_character_width", 2)
	e.focus_entered.connect(func() -> void: _bar.set_process_unhandled_key_input(false))
	e.focus_exited.connect(func() -> void: _bar.set_process_unhandled_key_input(true))


func _line_field(grid: GridContainer, label: String, key: String, limit: int) -> LineEdit:
	var l := _field_label(label)
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	grid.add_child(l)
	var e := LineEdit.new()
	e.max_length = limit
	_style_field(e)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text_changed.connect(func(t: String) -> void:
		map.set(key, t)
		_set_dirty(true))
	grid.add_child(e)
	return e


func _spin_field(parent: Control, label: String, lo: int, hi: int, tip: String = "") -> SpinBox:
	var l := _field_label(label, 14)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(l)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.rounded = true
	s.tooltip_text = tip
	_style_field(s)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return s


## Push the map's header values into the fields and redraw everything.
func _refresh_all() -> void:
	(_fields["map_name"] as LineEdit).text = map.map_name
	(_fields["author"] as LineEdit).text = map.author
	((_fields["multiplayer"] as Control).get_child(1 if map.multiplayer else 0) as Chip).button_pressed = true
	for key in ["difficulty", "jeep_lives", "helicopter_lives", "tank_lives", "asv_lives", "drones", "mines"]:
		var s: SpinBox = _fields[key]
		for c in s.value_changed.get_connections():
			s.value_changed.disconnect(c["callable"])
		s.value = map.get(key)
		s.value_changed.connect(func(val: float) -> void:
			map.set(key, int(val))
			_set_dirty(true))
	select_tile(selected)
	_canvas.rebuild()
	_set_dirty(dirty)
	_update_history()


func _copy_map() -> RfmMap:
	return RfmMap.parse(map.to_bytes())


# ── files ─────────────────────────────────────────────────────────────────────


## Run `action` now, or after the player agrees to drop unsaved changes.
func _guard(action: Callable) -> void:
	if not dirty:
		action.call()
		return
	for c in _confirm.confirmed.get_connections():
		_confirm.confirmed.disconnect(c["callable"])
	_confirm.confirmed.connect(action, CONNECT_ONE_SHOT)
	_confirm.popup_centered()


func _new_map() -> void:
	map = RfmMap.blank()
	path = ""
	_undo.clear()
	_redo.clear()
	dirty = false
	_refresh_all()
	_canvas.fit()


func _open_dialog() -> void:
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.title = "Open map"
	_dialog.current_dir = path.get_base_dir() if path != "" else ProjectSettings.globalize_path(GamePaths.maps_dir())
	_dialog.popup_centered_ratio(0.7)


func _save_dialog() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(user_dir()))
	_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_dialog.title = "Save map"
	_dialog.current_dir = path.get_base_dir() if path != "" else ProjectSettings.globalize_path(user_dir())
	_dialog.current_file = path.get_file() if path != "" else default_file_name()
	_dialog.popup_centered_ratio(0.7)


func default_file_name() -> String:
	var base := map.map_name.strip_edges().to_lower().validate_filename().replace(" ", "_")
	return (base if base != "" else "untitled") + ".rfm"


func save() -> void:
	if path == "":
		_save_dialog()
		return
	_write(path)


func load_file(p: String) -> bool:
	var m := RfmMap.load_path(p)
	if m == null:
		_message.dialog_text = "%s is not an Open Fire map (.rfm)." % p.get_file()
		_message.popup_centered()
		return false
	map = m
	path = p
	_undo.clear()
	_redo.clear()
	dirty = false
	_refresh_all()
	_canvas.fit()
	return true


func _write(p: String) -> void:
	if not p.ends_with(".rfm"):
		p += ".rfm"
	var err := map.save_path(p)
	if err != OK:
		_message.dialog_text = "Could not save %s (%s)." % [p, error_string(err)]
		_message.popup_centered()
		return
	path = p
	_set_dirty(false)


func _on_file_chosen(p: String) -> void:
	if _dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE:
		load_file(p)
	else:
		_write(p)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not k.pressed or k.echo or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var ctrl := k.ctrl_pressed or k.meta_pressed
	match k.keycode:
		KEY_Z when ctrl:
			redo() if k.shift_pressed else undo()
		KEY_Y when ctrl:
			redo()
		KEY_S when ctrl:
			save()
		KEY_F when not ctrl:
			_canvas.fit()
		_:
			if ctrl or k.alt_pressed or not _press_plate_key(k):
				return
	get_viewport().set_input_as_handled()


## A file plate's underlined letter presses it (the bar's own plates are `PlateBar`'s).
func _press_plate_key(k: InputEventKey) -> bool:
	var ch := OS.get_keycode_string(k.keycode).to_upper()
	if ch.length() != 1:
		return false
	for p: SteelPlate in _plates.values():
		if not p.disabled and p.key_letter() == ch:
			p.pressed.emit()
			return true
	return false


## Space pans while held over the canvas: take the keyboard off a lit plate or chip first, or Space would press it.
func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.keycode == KEY_SPACE and k.pressed and get_viewport().gui_get_focus_owner() is BaseButton \
			and _canvas.get_global_rect().has_point(_canvas.get_global_mouse_position()):
		_canvas.grab_focus()


## The tile grid: draws the visible tiles (or a cached overview image when zoomed far out), and turns mouse input into
## painting, box fills, picking, panning and zooming.
class MapCanvas:
	extends Control

	var ed: MapEditor
	var zoom := 1.0
	var origin := Vector2.ZERO  # screen position of the map's top-left corner
	var hover := Vector2i(-1, -1)
	var _overview: Image
	var _overview_tex: ImageTexture
	var _overview_dirty := false
	var _panning := false
	var _painting := false
	var _box_start := Vector2i(-1, -1)
	var _last := Vector2i(-1, -1)

	func _init(editor: MapEditor) -> void:
		ed = editor
		clip_contents = true
		focus_mode = Control.FOCUS_CLICK
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func rebuild() -> void:
		_overview = Image.create(RfmMap.COLS * OVERVIEW_PX, RfmMap.ROWS * OVERVIEW_PX, false, Image.FORMAT_RGBA8)
		for row in RfmMap.ROWS:
			for col in RfmMap.COLS:
				ed.blit_overview(_overview, col, row, ed.map.tile(col, row))
		_overview_tex = ImageTexture.create_from_image(_overview)
		queue_redraw()

	func cell_changed(cell: Vector2i) -> void:
		ed.blit_overview(_overview, cell.x, cell.y, ed.map.tile(cell.x, cell.y))
		_overview_dirty = true
		queue_redraw()

	func fit() -> void:
		var full := Vector2(RfmMap.COLS, RfmMap.ROWS) * TILE_PX
		zoom = minf(size.x / full.x, size.y / full.y) * 0.96
		origin = (size - full * zoom) / 2.0
		queue_redraw()

	func _min_zoom() -> float:
		return minf(size.x, size.y) / (RfmMap.COLS * TILE_PX) * 0.5

	func cell_at(p: Vector2) -> Vector2i:
		var c := Vector2i(((p - origin) / (TILE_PX * zoom)).floor())
		if c.x < 0 or c.y < 0 or c.x >= RfmMap.COLS or c.y >= RfmMap.ROWS:
			return Vector2i(-1, -1)
		return c

	func _cell_rect(c: Vector2i) -> Rect2:
		var s := TILE_PX * zoom
		return Rect2(origin + Vector2(c) * s, Vector2(s, s))

	func _draw() -> void:
		var s := TILE_PX * zoom
		var full := Rect2(origin, Vector2(RfmMap.COLS, RfmMap.ROWS) * s)
		draw_rect(full.grow(2), Color(0, 0, 0, 0.6))
		if s < 12.0:
			if _overview_dirty:
				_overview_tex.update(_overview)
				_overview_dirty = false
			draw_texture_rect(_overview_tex, full, false)
		else:
			var tex := ed.atlas()
			var c0 := Vector2i(((-origin) / s).floor()).clamp(Vector2i.ZERO, Vector2i(RfmMap.COLS - 1, RfmMap.ROWS - 1))
			var c1 := Vector2i(((size - origin) / s).floor()).clamp(Vector2i.ZERO, Vector2i(RfmMap.COLS - 1, RfmMap.ROWS - 1))
			for row in range(c0.y, c1.y + 1):
				for col in range(c0.x, c1.x + 1):
					draw_texture_rect_region(tex, Rect2(origin + Vector2(col, row) * s, Vector2(s, s)), ed.tile_rect(ed.map.tile(col, row)))
			if s >= 24.0:
				var line := Color(0, 0, 0, 0.12)
				for col in range(c0.x, c1.x + 2):
					var x := origin.x + col * s
					draw_line(Vector2(x, maxf(full.position.y, 0)), Vector2(x, minf(full.end.y, size.y)), line)
				for row in range(c0.y, c1.y + 2):
					var y := origin.y + row * s
					draw_line(Vector2(maxf(full.position.x, 0), y), Vector2(minf(full.end.x, size.x), y), line)
		# Flag-pair halves: the map's centre lines, faintly.
		draw_line(Vector2(full.position.x + full.size.x / 2, full.position.y), Vector2(full.position.x + full.size.x / 2, full.end.y), Color(1, 1, 1, 0.05))
		if _box_start.x >= 0 and hover.x >= 0:
			var a := Vector2i(mini(_box_start.x, hover.x), mini(_box_start.y, hover.y))
			var b := Vector2i(maxi(_box_start.x, hover.x), maxi(_box_start.y, hover.y))
			var r := Rect2(origin + Vector2(a) * s, Vector2(b - a + Vector2i.ONE) * s)
			draw_rect(r, Color(1, 0.75, 0.25, 0.18))
			draw_rect(r, UiTheme.ACCENT, false, 2.0)
		elif hover.x >= 0:
			var r := _cell_rect(hover)
			draw_texture_rect_region(ed.atlas(), r, ed.tile_rect(ed.selected), Color(1, 1, 1, 0.55))
			draw_rect(r, UiTheme.ACCENT, false, 2.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			match mb.button_index:
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					if mb.pressed:
						_zoom_at(mb.position, 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
				MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
					_panning = mb.pressed
				MOUSE_BUTTON_LEFT:
					if mb.pressed:
						_press(mb)
					else:
						_release(mb)
			accept_event()
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _panning:
				origin += mm.relative
				queue_redraw()
			var c := cell_at(mm.position)
			if c != hover:
				hover = c
				ed.show_hover(c)
				queue_redraw()
			if _painting and c.x >= 0:
				ed.paint(_line(_last if _last.x >= 0 else c, c))
				_last = c
		elif event is InputEventMagnifyGesture:
			_zoom_at((event as InputEventMagnifyGesture).position, (event as InputEventMagnifyGesture).factor)
		elif event is InputEventPanGesture:
			origin -= (event as InputEventPanGesture).delta * 12.0
			queue_redraw()

	func _press(mb: InputEventMouseButton) -> void:
		if Input.is_key_pressed(KEY_SPACE):
			_panning = true
			return
		var c := cell_at(mb.position)
		if c.x < 0:
			return
		if mb.alt_pressed:
			ed.pick(c)
		elif mb.shift_pressed:
			_box_start = c
		else:
			ed.begin_edit()
			_painting = true
			_last = c
			ed.paint([c])

	func _release(_mb: InputEventMouseButton) -> void:
		if _panning:
			_panning = false
			return
		if _box_start.x >= 0:
			var end := hover if hover.x >= 0 else _box_start
			var cells := []
			for row in range(mini(_box_start.y, end.y), maxi(_box_start.y, end.y) + 1):
				for col in range(mini(_box_start.x, end.x), maxi(_box_start.x, end.x) + 1):
					cells.append(Vector2i(col, row))
			ed.begin_edit()
			ed.paint(cells)
			_box_start = Vector2i(-1, -1)
			queue_redraw()
		_painting = false
		_last = Vector2i(-1, -1)

	func _zoom_at(p: Vector2, factor: float) -> void:
		var nz := clampf(zoom * factor, _min_zoom(), 4.0)
		origin = p - (p - origin) * (nz / zoom)
		zoom = nz
		queue_redraw()

	## Cells on the line from a to b (so a fast drag leaves no gaps).
	func _line(a: Vector2i, b: Vector2i) -> Array:
		var out := []
		var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
		for i in n + 1:
			var t := 0.0 if n == 0 else float(i) / n
			out.append(Vector2i(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t))))
		return out

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and not _painting:
			hover = Vector2i(-1, -1)
			ed.show_hover(hover)
			queue_redraw()
