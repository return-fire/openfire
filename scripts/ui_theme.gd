## Shared UI look for menus, motor pool and HUD: dark olive panels, sand text, amber accents. No Win98 chrome.
class_name UiTheme
extends RefCounted

const PANEL := Color(0.11, 0.13, 0.11, 0.94)
const PANEL_LIGHT := Color(0.17, 0.2, 0.16, 0.96)
const ACCENT := Color(0.96, 0.72, 0.22)
const ACCENT_DIM := Color(0.62, 0.48, 0.18)
const TEXT := Color(0.94, 0.91, 0.82)
const TEXT_DIM := Color(0.66, 0.66, 0.58)
const DANGER := Color(0.88, 0.3, 0.22)
const OK := Color(0.45, 0.8, 0.35)

static var _theme: Theme


static func box(color: Color, border: Color = Color.TRANSPARENT, border_w: int = 0, radius: int = 6, margin: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.anti_aliasing = true
	return sb


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 0)

	t.set_stylebox("normal", "Button", box(PANEL_LIGHT, Color(1, 1, 1, 0.08), 1, 6, 14))
	t.set_stylebox("hover", "Button", box(PANEL_LIGHT.lightened(0.08), ACCENT_DIM, 1, 6, 14))
	t.set_stylebox("pressed", "Button", box(ACCENT_DIM, ACCENT, 1, 6, 14))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, ACCENT, 2, 6, 14))
	t.set_stylebox("disabled", "Button", box(PANEL, Color.TRANSPARENT, 0, 6, 14))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", ACCENT)
	t.set_color("font_focus_color", "Button", ACCENT)
	t.set_color("font_pressed_color", "Button", Color.BLACK)
	t.set_color("font_disabled_color", "Button", TEXT_DIM.darkened(0.3))
	t.set_font_size("font_size", "Button", 20)

	t.set_stylebox("panel", "PanelContainer", box(PANEL, Color(1, 1, 1, 0.06), 1, 8, 16))

	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.12), 1, 6, 10))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0.35), ACCENT, 1, 6, 10))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_font_size("font_size", "LineEdit", 20)

	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.1), 1, 3, 0))
	t.set_stylebox("fill", "ProgressBar", box(OK, Color.TRANSPARENT, 0, 3, 0))
	_theme = t
	return t


static func label(text: String, size: int = 18, color: Color = TEXT, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
	return l


static var _heading_font: FontVariation

## Oswald (SIL OFL, assets/fonts) at medium weight: the condensed caps face of the menu buttons.
static func heading_font() -> Font:
	if _heading_font == null:
		_heading_font = FontVariation.new()
		_heading_font.base_font = load("res://assets/fonts/Oswald.ttf")
		_heading_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 500}
	return _heading_font


# ── fields (dropdowns, line edits, spin boxes, key buttons) ───────────────────

const MENU_WARM := Color(1.0, 0.8, 0.45)
const MENU_GLOW := Color(0.98, 0.52, 0.16)


## Dropdowns, line edits, spin boxes and key buttons in the menu look (caps face, dark fill, orange focus).
static func style_field(c: Control, font_size: int = 18) -> void:
	if c is SpinBox:
		style_field((c as SpinBox).get_line_edit(), font_size)
		return
	c.add_theme_font_override("font", heading_font())
	c.add_theme_font_size_override("font_size", font_size)
	var normal := box(Color(0.03, 0.03, 0.03, 0.7), Color(1, 1, 1, 0.2), 1, 6, 8)
	var lit := box(Color(0.1, 0.07, 0.04, 0.8), MENU_GLOW, 2, 6, 8)
	for st in ["normal", "read_only"]:
		c.add_theme_stylebox_override(st, normal)
	for st in ["hover", "focus", "pressed", "hover_pressed"]:
		c.add_theme_stylebox_override(st, lit)
	c.add_theme_stylebox_override("disabled", box(Color(0.03, 0.03, 0.03, 0.35), Color(1, 1, 1, 0.06), 1, 6, 8))
	for st in ["font_color", "font_pressed_color"]:
		c.add_theme_color_override(st, TEXT)
	for st in ["font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		c.add_theme_color_override(st, MENU_WARM)
	c.add_theme_color_override("font_disabled_color", TEXT_DIM.darkened(0.3))


