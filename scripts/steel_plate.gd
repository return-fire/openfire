## A plate cut from the steel sheet (`Art/BtnsEng.rfa`): bevelled edges, a screw in each corner, heavy red italic
## lettering with the hotkey letter underlined. Lit (brighter red, warm edge) when focused; hovering focuses it.
## Engraved grey when disabled. Draws no steel itself: it sits on a steel texture (`PlateBar`, `Launcher`, a column).
## A screen's main action is `primary`: a brass plate in the steel sheet, so it stands out.
class_name SteelPlate
extends Button

## The lettering, in capitals.
var label := ""
## Letter-spaced like the original's P L A Y, H E L P, Q U I T (short words).
var wide := false
var font_px := 24
## Which letter is underlined and pressed by its key (-1: none).
var hotkey := 0
## Shown in the strip under a `PlateBar` while this plate is lit: "Title · what it does".
var description := ""
## The screen's main action (Choose map, Start, PLAY, Resume, Continue): drawn as brass instead of steel.
var primary := false:
	set(on):
		primary = on
		queue_redraw()


func _init(text: String = "", px: int = 24) -> void:
	label = text.to_upper()
	font_px = px
	wide = label.length() <= 5
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for s in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(func() -> void:
		if not disabled:
			grab_focus())


## The hotkey's letter ("" without one).
func key_letter() -> String:
	return label.substr(hotkey, 1) if hotkey >= 0 and hotkey < label.length() else ""


func lit() -> bool:
	return not disabled and has_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


func set_disabled_state(off: bool) -> void:
	disabled = off
	focus_mode = Control.FOCUS_NONE if off else Control.FOCUS_ALL
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var brass := primary and not disabled
	if brass:
		_draw_brass()
	if lit():
		draw_rect(r, Color(1, 1, 1, 0.1))
	# Bevel: light top-left, dark bottom-right, so neighbouring plates read as cut apart.
	draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), Color(1, 1, 1, 0.38), 1.0)
	draw_line(Vector2(0.5, 0), Vector2(0.5, size.y), Color(1, 1, 1, 0.3), 1.0)
	draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), Color(0, 0, 0, 0.32), 1.0)
	draw_line(Vector2(size.x - 0.5, 0), Vector2(size.x - 0.5, size.y), Color(0, 0, 0, 0.28), 1.0)
	var inset := 10.0 if size.y > 40 else 6.0
	for c in [Vector2(inset, inset), Vector2(size.x - inset, inset), Vector2(inset, size.y - inset), Vector2(size.x - inset, size.y - inset)]:
		draw_circle(c, 2.8, Color8(110, 78, 30) if brass else Color8(93, 98, 108))
		draw_circle(c - Vector2(0.5, 0.5), 1.5, Color8(255, 236, 180) if brass else Color8(238, 240, 244))
	if lit():
		draw_rect(r.grow(-1), Color(Kit.GLOW, 0.9), false, 2.0)
		draw_rect(r.grow(-4), Color(Kit.GLOW, 0.25), false, 4.0)
	var spacing := int(font_px * (0.32 if wide else 0.04))
	var font := Kit.plate_font(spacing)
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x - spacing
	var asc := font.get_ascent(font_px)
	var desc := font.get_descent(font_px)
	var pos := Vector2((size.x - w) / 2.0, (size.y + asc - desc) / 2.0)
	var col := Kit.RED_LIT if lit() else Kit.RED
	if brass:
		col = Kit.BRASS_RED_LIT if lit() else Kit.BRASS_RED
	if disabled:
		col = Kit.GREY_PLATE
		draw_string(font, pos + Vector2(0, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, Color(1, 1, 1, 0.35))
	elif lit():
		draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, 8, Color(1, 0.9, 0.6, 0.25) if brass else Color(1, 0.3, 0.2, 0.18))
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, col)
	if hotkey >= 0 and hotkey < label.length():
		var before := font.get_string_size(label.left(hotkey), HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x if hotkey > 0 else 0.0
		var letter := font.get_string_size(label.substr(hotkey, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x - spacing
		var uy := pos.y + desc * 0.6 + 2.0
		var slant := font_px * 0.12
		draw_line(Vector2(pos.x + before - slant * 0.5, uy), Vector2(pos.x + before + letter - slant * 0.5, uy), col, maxf(2.0, font_px / 11.0))


## The brass face: light at the top to dark at the bottom, brushed with faint diagonal streaks kept inside the plate;
## a little brighter while lit.
func _draw_brass() -> void:
	const STEPS := 24
	var lift := 0.08 if lit() else 0.0
	for i in STEPS:
		var y0 := size.y * i / STEPS
		draw_rect(Rect2(0, y0, size.x, size.y / STEPS + 1), Kit.BRASS_TOP.lerp(Kit.BRASS_BOTTOM, float(i) / (STEPS - 1)).lightened(lift))
	var run := size.y * 0.6
	for x in range(0, int(size.x - run), 46):
		draw_line(Vector2(x + 6, size.y - 2), Vector2(x + 2 + run, 2), Color(1, 1, 1, 0.08), 10.0)
