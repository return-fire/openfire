## A bunker window (`Art/1pBScrH.rfa`): a riveted gunmetal frame round a black rounded screen, with an optional name
## tab on its top edge. Put the content in `content` (a VBoxContainer inside the screen).
class_name Bunker
extends PanelContainer

var tab := ""
var screen := PanelContainer.new()
var content := VBoxContainer.new()


func _init(tab_text: String = "", margin_h: float = 20, margin_v: float = 16) -> void:
	tab = tab_text.to_upper()
	add_theme_stylebox_override("panel", Kit.frame_style())
	screen.add_theme_stylebox_override("panel", Kit.screen_style(margin_h, margin_v))
	add_child(screen)
	content.add_theme_constant_override("separation", 8)
	screen.add_child(content)


func _draw() -> void:
	for c in [Vector2(6, 6), Vector2(size.x - 6, 6), Vector2(6, size.y - 6), Vector2(size.x - 6, size.y - 6)]:
		draw_circle(c, 2.8, Color8(58, 66, 88))
		draw_circle(c - Vector2(0.5, 0.5), 1.4, Color8(223, 228, 242))
	if tab != "":
		var font := _tab_font()
		var px := 15
		var w := font.get_string_size(tab, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 24
		var r := Rect2(22, -15, w, 22)
		var s := StyleBoxFlat.new()
		s.bg_color = Color8(111, 123, 160)
		s.border_color = Color8(76, 86, 112)
		s.border_width_bottom = 2
		s.set_corner_radius_all(4)
		draw_style_box(s, r)
		draw_string(font, Vector2(r.position.x + 12, r.position.y + 16), tab, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color8(233, 236, 245))


static var _spaced: FontVariation


## The tab's caps, spaced out a little (Oswald, +2 px a letter).
static func _tab_font() -> FontVariation:
	if _spaced == null:
		_spaced = FontVariation.new()
		_spaced.base_font = Kit.heading_font()
		_spaced.spacing_glyph = 2
	return _spaced


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
