## The menus' bottom strip, after the original's grey "PRESS 'F2' TO BEGIN" bar: one steel sheet of `SteelPlate`s (equal
## widths, ← → move between them) and a grey line under it that explains the lit plate ("Title · what it does").
## A plate's underlined letter presses it. Anchor it to the bottom of a full-screen control; it is `Kit.BAR_H` tall.
class_name PlateBar
extends Control

signal lit(plate: SteelPlate)

const ROW_H := 78.0
const HINT_H := 30.0

var plates: Array[SteelPlate] = []
var _row := HBoxContainer.new()
var _steel := TextureRect.new()
var _hint := RichTextLabel.new()
var _fixed_hint := ""
var _corner := Label.new()


func _init() -> void:
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_top = -Kit.BAR_H
	mouse_filter = Control.MOUSE_FILTER_PASS
	_steel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_steel.stretch_mode = TextureRect.STRETCH_SCALE
	_steel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_steel)
	_row.add_theme_constant_override("separation", 0)
	add_child(_row)
	var strip := ColorRect.new()
	strip.name = "Strip"
	strip.color = Color8(132, 135, 141)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("normal_font", Kit.heading_font())
	_hint.add_theme_font_override("bold_font", Kit.heading_font())
	_hint.add_theme_font_size_override("normal_font_size", 15)
	_hint.add_theme_font_size_override("bold_font_size", 15)
	_hint.add_theme_color_override("default_color", Kit.HINT_TEXT)
	add_child(_hint)
	_corner.name = "Corner"
	_corner.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_corner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner.add_theme_font_override("font", Kit.heading_font())
	_corner.add_theme_font_size_override("font_size", 13)
	_corner.add_theme_color_override("font_color", Kit.HINT_SOFT)
	add_child(_corner)
	resized.connect(_layout)


## Adds a plate; `description` is "Title · what it does" for the strip. Returns it (disable it with
## `set_disabled_state`).
func add(text: String, action: Callable, description: String = "", px: int = 22) -> SteelPlate:
	var p := SteelPlate.new(text, px)
	p.description = description
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = 1.0
	p.pressed.connect(action)
	p.focus_entered.connect(func() -> void:
		_show_hint(p)
		lit.emit(p))
	_row.add_child(p)
	plates.append(p)
	_layout()
	return p


## Small text at the strip's right end, dimmer than the hint (the title's version).
func set_corner(text: String) -> void:
	_corner.text = text


## Fixed text for the strip instead of the lit plate's description ("" goes back to the descriptions).
func set_hint(text: String) -> void:
	_fixed_hint = text
	_hint.text = _format(text)


func focus_plate(i: int = 0) -> void:
	if i >= 0 and i < plates.size() and not plates[i].disabled:
		plates[i].grab_focus.call_deferred()


func _show_hint(p: SteelPlate) -> void:
	if _fixed_hint == "":
		_hint.text = _format(p.description if p.description != "" else p.label.capitalize())


## "Title · rest": the title in the strip's dark caps, the rest lighter.
static func _format(text: String) -> String:
	var at := text.find(" · ")
	var head := text if at < 0 else text.substr(0, at)
	var rest := "" if at < 0 else text.substr(at)
	return "[center][b]%s[/b][color=#%s]%s[/color][/center]" % [head.to_upper().replace("[", "[lb]"), Kit.HINT_SOFT.to_html(false), rest.to_upper().replace("[", "[lb]")]


func _layout() -> void:
	_steel.position = Vector2.ZERO
	_steel.size = Vector2(size.x, ROW_H)
	_steel.texture = Kit.steel(Vector2i(maxi(1, int(size.x)), int(ROW_H)))
	_row.position = Vector2.ZERO
	_row.size = Vector2(size.x, ROW_H)
	var strip := get_node("Strip") as ColorRect
	strip.position = Vector2(0, ROW_H)
	strip.size = Vector2(size.x, HINT_H)
	_hint.position = Vector2(0, ROW_H + 5)
	_hint.size = Vector2(size.x, HINT_H - 5)
	_corner.position = Vector2(size.x - 214, ROW_H)
	_corner.size = Vector2(200, HINT_H)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.alt_pressed or k.ctrl_pressed or k.meta_pressed or not is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var ch := OS.get_keycode_string(k.keycode).to_upper()
	if ch.length() != 1:
		return
	for p in plates:
		if not p.disabled and p.key_letter() == ch:
			accept_event()
			p.grab_focus()
			p.pressed.emit()
			return
