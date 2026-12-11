## The front-end menus' building blocks on top of the 1996 kit (`Kit`, `SteelPlate`, `PlateBar`, `Bunker`, `Chip`,
## `TeamBanner`): placing pieces in the mockups' 1280×720 units (`art/ui-mockups/build.py`), tab rows, tables with
## faint rules, name fields, keycap buttons, map-list rows, medal cells, the team banner in a picked colour and a lamp.
class_name MenuParts
extends RefCounted

## Mockup layout: tab chips along the top, bunker windows from y 92 down to 20 px above the plate bar, 40 px from the
## sides.
const SIDE := 40.0
const TABS_Y := 32.0
const TOP := 92.0
const BOTTOM := Kit.BAR_H + 20.0
## Body text colours inside the black screens.
const NAME_TEXT := Color8(240, 234, 216)
const FIGURE := Color8(201, 197, 184)
const OFF_TEXT := Color8(125, 122, 114)
const ALERT := Color8(255, 106, 80)
const LAMP_OFF := Color8(70, 72, 78)

static var _caps := {}
static var _grey: ShaderMaterial


## Anchors and offsets in one go (offsets in design px, as `Control.offset_*`).
static func anchor(c: Control, a_left: float, a_top: float, a_right: float, a_bottom: float,
		left: float, top: float, right: float, bottom: float) -> Control:
	c.anchor_left = a_left
	c.anchor_top = a_top
	c.anchor_right = a_right
	c.anchor_bottom = a_bottom
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom
	return c


## Fills the screen but for these margins.
static func inset(c: Control, left: float, top: float, right: float, bottom: float) -> Control:
	return anchor(c, 0, 0, 1, 1, left, top, -right, -bottom)


## A kit button (plate, chip, row) also carries its words as `text`, drawn clear: the plates draw their own lettering,
## and the text keeps a name for screen readers and tests.
static func named(b: Button, text: String) -> void:
	b.text = text.to_upper()
	b.clip_text = true
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color",
			"font_disabled_color", "font_outline_color"]:
		b.add_theme_color_override(k, Color.TRANSPARENT)
	b.add_theme_constant_override("outline_size", 0)


## Oswald caps with extra letter spacing (table heads, captions on steel).
static func caps_font(spacing: int) -> FontVariation:
	if not _caps.has(spacing):
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/Oswald.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500}
		f.spacing_glyph = spacing
		_caps[spacing] = f
	return _caps[spacing]


## A row of chips, one of them on; `changed` gets the index. Each chip carries its words (`named`) and the focus key
## `<key>:<index>` when `key` is given (screens refocus it after a rebuild).
static func chips(texts: Array, selected: int, changed: Callable, px: int = 16, key: String = "") -> HBoxContainer:
	var row := Chip.row(texts, selected, changed, px)
	for i in row.get_child_count():
		var c := row.get_child(i) as Chip
		named(c, str(texts[i]))
		if key != "":
			c.set_meta("focus_key", "%s:%d" % [key, i])
	return row


## The tab chips along the top of a screen (Hall of Fame tables, Configure sections, Online).
static func tabs(texts: Array, selected: int, changed: Callable) -> HBoxContainer:
	var row := chips(texts, selected, changed, 17, "tab")
	row.position = Vector2(SIDE, TABS_Y)
	return row


## A dim caps caption above a control on a bunker screen ("TEAM COLOUR").
static func caption(text: String, px: int = 15) -> Label:
	return Kit.text(text.to_upper(), px, Kit.TEXT_DIM)


## A one-line label in the menus' caps face.
static func line(text: String, px: int = 18, color: Color = Kit.TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font else Kit.heading_font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## A figure in the screens' monospace (times, addresses, counts).
static func figure(text: String, px: int = 15, color: Color = FIGURE) -> Label:
	return line(text, px, color, Kit.mono_font())


## A table row on a bunker screen: cells side by side at `ratios` of the width, a faint rule underneath. Strings become
## Oswald labels (dim spaced caps in a `header` row).
static func table_row(cells: Array, ratios: Array, header: bool = false, pad_v: float = 6.0) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_width_bottom = 1
	s.border_color = Color(1, 1, 1, 0.12 if header else 0.05)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4 if header else pad_v
	s.content_margin_bottom = 4 if header else pad_v
	p.add_theme_stylebox_override("panel", s)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	for i in cells.size():
		var c: Control
		if cells[i] is Control:
			c = cells[i]
		elif header:
			c = line(str(cells[i]).to_upper(), 14, Kit.TEXT_DIM, caps_font(2))
		else:
			c = line(str(cells[i]))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_stretch_ratio = float(ratios[i]) if i < ratios.size() else 1.0
		if c is Label:
			(c as Label).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # a long name gives way to the columns
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(c)
	return p


## Keys as keycaps in a row (a table cell).
static func keycaps(names: Array, px: int = 15) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	for n in names:
		var k := Kit.keycap(str(n), px)
		k.custom_minimum_size = Vector2(34, 28)
		h.add_child(k)
	return h


## A keycap that is a button (Configure: click it, then press the new key).
static func keycap_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(52, 30)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var cap := func(bg: Color, edge: Color, w: int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = edge
		s.set_border_width_all(w)
		s.border_width_bottom = maxi(w, 2)
		s.set_corner_radius_all(4)
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 2
		s.content_margin_bottom = 2
		return s
	var normal: StyleBoxFlat = cap.call(Color8(196, 199, 204), Color8(120, 123, 128), 0)
	var lit: StyleBoxFlat = cap.call(Color8(214, 217, 221), Kit.GLOW, 2)
	b.add_theme_stylebox_override("normal", normal)
	for st in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, lit)
	b.add_theme_stylebox_override("focus", cap.call(Color.TRANSPARENT, Kit.GLOW, 2))
	(b.get_theme_stylebox("focus") as StyleBoxFlat).draw_center = false
	b.add_theme_font_override("font", Kit.heading_font())
	b.add_theme_font_size_override("font_size", 15)
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, Color8(27, 29, 32))
	return b


## A text field on a black screen: monospace, dark inset, amber caret and edge when focused.
static func field(text: String, placeholder: String = "", px: int = 20) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, 42)
	e.caret_blink = true
	var s := StyleBoxFlat.new()
	s.bg_color = Color8(13, 16, 21)
	s.border_color = Color8(43, 50, 69)
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	e.add_theme_stylebox_override("normal", s)
	var f := s.duplicate() as StyleBoxFlat
	f.draw_center = false
	f.border_color = Kit.AMBER
	f.set_border_width_all(2)
	e.add_theme_stylebox_override("focus", f)
	e.add_theme_font_override("font", Kit.mono_font())
	e.add_theme_font_size_override("font_size", px)
	e.add_theme_color_override("font_color", NAME_TEXT)
	e.add_theme_color_override("font_placeholder_color", Color(Kit.TEXT_DIM, 0.6))
	e.add_theme_color_override("caret_color", Kit.AMBER)
	e.add_theme_constant_override("caret_width", 3)
	e.add_theme_color_override("selection_color", Color(Kit.AMBER, 0.35))
	return e


## The team banner for `slot` in its picked colour: the kit's own ribbon for brown and green, a ribbon in the
## palette's colour otherwise. `fill` stretches it across its column.
static func banner(slot: int, size: Vector2, fill: bool = false) -> TeamBanner:
	var b := TeamBanner.new(slot)
	b.custom_minimum_size = Vector2(0 if fill else size.x, size.y)
	b.size_flags_horizontal = Control.SIZE_FILL if fill else Control.SIZE_SHRINK_BEGIN
	return b


## An achievement's badge (the kit's, with mipmaps).
static func badge(id: String) -> Texture2D:
	return Kit.badge(id)


## Greyed and darkened (a medal not yet earned).
static func grey() -> ShaderMaterial:
	if _grey == null:
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tfloat g = dot(c.rgb, vec3(0.299, 0.587, 0.114));\n\tCOLOR = vec4(vec3(g * 0.42), c.a * COLOR.a);\n}\n"
		_grey = ShaderMaterial.new()
		_grey.shader = sh
	return _grey


## A brushed-steel strip (the ceasefire choice under the setup bunkers), bevelled like the plate sheet.
class SteelPanel:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		# A size rounded up to 64 px, so a window being dragged bigger doesn't make a texture every frame.
		var px := Vector2i(ceili(size.x / 64.0) * 64, ceili(size.y / 16.0) * 16)
		draw_texture_rect_region(Kit.steel(px), Rect2(Vector2.ZERO, size), Rect2(Vector2.ZERO, size))
		draw_line(Vector2(0, 1), Vector2(size.x, 1), Color(1, 1, 1, 0.35), 2.0)
		draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), Color(0, 0, 0, 0.35), 2.0)


## A status lamp (Online): amber waiting, green connected, red failed, grey off.
class Lamp:
	extends Control

	var color := LAMP_OFF:
		set(c):
			color = c
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(18, 18)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		if color != LAMP_OFF:
			draw_circle(c, 9.0, Color(color, 0.22))
		draw_circle(c, 5.5, color)


## A map in the Level Selector's list: a mark (✓ won, · not yet), the name, a figure on the right (best time). The
## selected one has the amber wash.
class ListRow:
	extends Button

	var selected := false:
		set(on):
			selected = on
			_restyle()
	var _mark := Label.new()
	var _name := Label.new()
	var _right := Label.new()

	func _init(title: String, mark: String, mark_color: Color, right: String) -> void:
		MenuParts.named(self, title)
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(0, 42)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var h := HBoxContainer.new()
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 12
		h.offset_right = -12
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(h)
		_mark.text = mark
		_mark.custom_minimum_size = Vector2(18, 0)
		_mark.add_theme_font_size_override("font_size", 18)
		_mark.add_theme_color_override("font_color", mark_color)
		_name.text = title
		_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_name.add_theme_font_override("font", Kit.heading_font())
		_name.add_theme_font_size_override("font_size", 19)
		_right.text = right
		_right.add_theme_font_override("font", Kit.mono_font())
		_right.add_theme_font_size_override("font_size", 16)
		_right.add_theme_color_override("font_color", Kit.TEXT_DIM)
		for l in [_mark, _name, _right]:
			(l as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(l)
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		_restyle()

	func _restyle() -> void:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(4)
		if selected:
			s.bg_color = Color(Kit.AMBER, 0.16)
			s.border_color = Color(Kit.AMBER, 0.6)
			s.set_border_width_all(1)
		else:
			s.bg_color = Color.TRANSPARENT
		var hover := s.duplicate() as StyleBoxFlat
		if not selected:
			hover.bg_color = Color(1, 1, 1, 0.05)
		for st in ["normal", "pressed", "disabled"]:
			add_theme_stylebox_override(st, s)
		for st in ["hover", "hover_pressed"]:
			add_theme_stylebox_override(st, hover)
		_name.add_theme_color_override("font_color", Kit.AMBER_SOFT if selected else Kit.TEXT)


## One achievement in the Medals grid: its badge (in colour once earned, grey before) and title; amber when lit.
class MedalCell:
	extends Button

	func _init(id: String, title: String, got: bool, progress: String = "") -> void:
		MenuParts.named(self, title)
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(100, 128)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_entered.connect(grab_focus)
		var lit := StyleBoxFlat.new()
		lit.bg_color = Color(Kit.AMBER, 0.16)
		lit.border_color = Color(Kit.AMBER, 0.7)
		lit.set_border_width_all(1)
		lit.set_corner_radius_all(6)
		for st in ["normal", "pressed", "disabled", "hover", "hover_pressed"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", lit)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_top = 4
		v.offset_bottom = -2
		v.add_theme_constant_override("separation", 2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(v)
		var pic := TextureRect.new()
		pic.texture = MenuParts.badge(id)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.custom_minimum_size = Vector2(0, 68)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not got:
			pic.material = MenuParts.grey()
		v.add_child(pic)
		var name_l := Label.new()
		name_l.text = title.to_upper()
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_l.add_theme_font_override("font", MenuParts.caps_font(1))
		name_l.add_theme_font_size_override("font_size", 13)
		name_l.add_theme_constant_override("line_spacing", -3)
		name_l.add_theme_color_override("font_color", Kit.AMBER_SOFT if got else OFF_TEXT)
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(name_l)
		if progress != "":
			var p := MenuParts.figure(progress, 12, OFF_TEXT)
			p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(p)
