## Esc during a match. The original paused on a teal recruiting poster; this keeps the joke in our own words and crest
## (no real Army slogan or seal): "TAKE FIVE, SOLDIER", the crest and "1 (800) OPEN-FIRE", a steel column of plates on
## the right (RESUME, CONFIGURE, LEAVE MATCH; R, C and L press them) and the grey hint strip along the bottom
## (`art/ui-mockups`, pause; laid out at 1280×720). Pauses the game in solo and hotseat; online it only covers your
## screen (the other player keeps playing).
class_name PauseMenu
extends CanvasLayer

signal resumed
signal quit_requested
## CONFIGURE pressed: the settings should open over the paused match (`Game.configure_requested`).
signal configure_requested
## M pressed (the paused game doesn't see keys, so the menu passes it on).
signal music_toggled

const TEAL := Color8(14, 127, 124)
const INK := Color8(243, 239, 226)
## The plate column, in 1280×720 units.
const COLUMN := Rect2(900, 150, 300, 330)
const POSTER := Rect2(80, 60, 760, 520)
const HINT_H := 30.0
const HINT := "Esc resumes · M toggles music"

## False greys CONFIGURE out (nothing to open yet). Set before the menu enters the tree.
var can_configure := true
var plates: Array[SteelPlate] = []


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.theme = UiTheme.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var bg := ColorRect.new()
	bg.color = TEAL
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	# The 1280×720 poster, centred whatever the window's shape.
	var stage := Control.new()
	stage.anchor_left = 0.5
	stage.anchor_right = 0.5
	stage.anchor_top = 0.5
	stage.anchor_bottom = 0.5
	stage.offset_left = -640
	stage.offset_right = 640
	stage.offset_top = -360
	stage.offset_bottom = 360
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stage)
	_build_poster(stage)
	var first := _build_plates(stage)
	root.add_child(hint_strip(HINT, HINT_H, 15))
	first.grab_focus()


func _build_poster(stage: Control) -> void:
	var v := VBoxContainer.new()
	v.position = POSTER.position
	v.size = POSTER.size
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(v)
	var serif := FontVariation.new()
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif", "DejaVu Serif", "serif"])
	sys.font_weight = 700
	serif.base_font = sys
	serif.spacing_glyph = 5  # .12em
	v.add_child(_poster_line("TAKE FIVE, SOLDIER", serif, 46))
	var crest := TextureRect.new()
	crest.texture = Kit.CREST
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.custom_minimum_size = Vector2(300, 300)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(crest)
	v.add_child(_poster_line("1 (800) OPEN-FIRE", serif, 40))


func _poster_line(text: String, font: Font, px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", INK)
	return l


## The steel column: a shadow, the brushed sheet, three plates cut from it. Returns RESUME (focused first).
func _build_plates(stage: Control) -> SteelPlate:
	var shadow := Panel.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color8(140, 143, 148)
	s.set_corner_radius_all(6)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 14
	s.shadow_offset = Vector2(0, 6)
	shadow.add_theme_stylebox_override("panel", s)
	shadow.position = COLUMN.position
	shadow.size = COLUMN.size
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(shadow)
	var sheet := TextureRect.new()
	sheet.texture = Kit.steel(Vector2i(COLUMN.size))
	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.stretch_mode = TextureRect.STRETCH_SCALE
	sheet.position = COLUMN.position
	sheet.size = COLUMN.size
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(sheet)
	var col := VBoxContainer.new()
	col.position = COLUMN.position
	col.size = COLUMN.size
	col.add_theme_constant_override("separation", 0)
	stage.add_child(col)
	for p in [["RESUME", resumed], ["CONFIGURE", configure_requested], ["LEAVE MATCH", quit_requested]]:
		var plate := SteelPlate.new(p[0], 20)
		plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var sig: Signal = p[1]
		plate.pressed.connect(func() -> void: sig.emit())
		col.add_child(plate)
		plates.append(plate)
	plates[0].primary = true  # Resume
	if not can_configure:
		plates[1].set_disabled_state(true)
	return plates[0]


## The grey strip along the bottom of the screen ("Title · explanation", as under a `PlateBar`), `h` tall.
static func hint_strip(text: String, h: float, px: int) -> Control:
	var strip := ColorRect.new()
	strip.color = Color8(132, 135, 141)
	strip.anchor_left = 0.0
	strip.anchor_right = 1.0
	strip.anchor_top = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_top = -h
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := ColorRect.new()
	edge.color = Color(0, 0, 0, 0.35)
	edge.set_anchors_preset(Control.PRESET_TOP_WIDE)
	edge.offset_bottom = 1
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(edge)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", Kit.heading_font())
	label.add_theme_font_override("bold_font", Kit.heading_font())
	label.add_theme_font_size_override("normal_font_size", px)
	label.add_theme_font_size_override("bold_font_size", px)
	label.add_theme_color_override("default_color", Kit.HINT_TEXT)
	label.text = PlateBar._format(text)
	# Centred vertically: the label is one line tall.
	label.anchor_right = 1.0
	label.anchor_top = 0.5
	label.anchor_bottom = 0.5
	label.offset_top = -px * 0.72
	label.offset_bottom = px * 0.72
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	strip.add_child(label)
	return strip


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not visible or k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		resumed.emit()
	elif k.physical_keycode == KEY_M:
		get_viewport().set_input_as_handled()
		music_toggled.emit()
	elif not (k.alt_pressed or k.ctrl_pressed or k.meta_pressed):
		var ch := OS.get_keycode_string(k.keycode).to_upper()
		for p in plates:
			if ch.length() == 1 and not p.disabled and p.key_letter() == ch:
				get_viewport().set_input_as_handled()
				p.grab_focus()
				p.pressed.emit()
				return
