## A small steel plate for choices and tabs (levels, skill, ceasefire, Hall of Fame tables): red italic lettering;
## "on" (pressed, in a group) and focused chips get the warm edge. Use `Chip.row` for a set where one is on.
class_name Chip
extends Button

var label := ""
var font_px := 16
var swatch := Color.TRANSPARENT


func _init(text: String = "", px: int = 16) -> void:
	label = text.to_upper()
	font_px = px
	flat = true
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for s in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())
	var font := Kit.plate_font()
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	custom_minimum_size = Vector2(maxf(36.0, w + 28.0), 36)
	toggled.connect(func(_on: bool) -> void: queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


## A row of chips, one of them on (`selected`, -1 none); `changed` gets the index pressed. Returns the HBoxContainer;
## its chips are its children in order.
static func row(texts: Array, selected: int, changed: Callable, px: int = 16, sep: int = 6) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", sep)
	var group := ButtonGroup.new()
	for i in texts.size():
		var c := Chip.new(str(texts[i]), px)
		c.button_group = group
		c.button_pressed = i == selected
		c.pressed.connect(changed.bind(i))
		box.add_child(c)
	return box


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_texture_rect(Kit.steel(Vector2i(int(size.x), int(size.y))), r, false)
	if swatch.a > 0.0:
		draw_rect(r.grow(-4), swatch)
	draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), Color(1, 1, 1, 0.5), 1.0)
	draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), Color(0, 0, 0, 0.35), 1.0)
	var on := button_pressed
	var hot := has_focus() or is_hovered()
	if on or hot:
		draw_rect(r.grow(-1), Color(Kit.GLOW, 0.9 if on else 0.6), false, 2.0)
	if label != "":
		var font := Kit.plate_font()
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		var pos := Vector2((size.x - w) / 2.0, (size.y + font.get_ascent(font_px) - font.get_descent(font_px)) / 2.0)
		var col := Kit.RED_LIT if on or hot else Kit.RED
		if disabled:
			col = Kit.GREY_PLATE
		draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, col)
