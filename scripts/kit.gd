## The 1996 look every menu shares (`art/ui-mockups/`): brushed-steel plates with red italic lettering
## (`Art/BtnsEng.rfa`), riveted gunmetal bunker frames round black screens (`Art/1pBScrH.rfa`), camo side panels and the
## team banners (`Title/BanBH.bmp`). Colours, fonts and the generated textures live here; the pieces are `SteelPlate`,
## `PlateBar`, `Bunker`, `Chip` and `TeamBanner`. Menus are laid out at 1280×720 and scale with the window.
class_name Kit
extends RefCounted

const RED := Color8(139, 20, 32)
const RED_LIT := Color8(226, 36, 45)
const GREY_PLATE := Color(70 / 255.0, 72 / 255.0, 78 / 255.0, 0.55)
const GLOW := Color8(250, 133, 41)
## A screen's main action is a brass plate (`SteelPlate.primary`): brushed brass, light at the top, with a deeper red.
const BRASS_TOP := Color8(214, 172, 88)
const BRASS_BOTTOM := Color8(150, 108, 44)
const BRASS_RED := Color8(120, 10, 18)
const BRASS_RED_LIT := Color8(170, 16, 26)
const AMBER := Color8(245, 184, 56)
const AMBER_SOFT := Color8(255, 217, 138)
const GREEN_OK := Color8(111, 224, 106)
const TEXT := Color8(217, 214, 204)
const TEXT_DIM := Color8(154, 151, 141)
const SCREEN := Color8(5, 6, 8)
const FRAME := Color8(102, 113, 143)
const FRAME_DARK := Color8(76, 86, 112)
## The grey strip under the plates: dark caps text, lighter for the explanation.
const HINT_TEXT := Color8(29, 31, 35)
const HINT_SOFT := Color8(74, 77, 83)
## Team ribbons, brown then green: [face, folds].
const RIBBON := [[Color8(154, 106, 52), Color8(110, 74, 34)], [Color8(63, 143, 58), Color8(43, 101, 39)]]
## Screen height the menus are designed at; PlateBar sits on the bottom of it.
const BAR_H := 108.0

const PLATE_FONT := preload("res://assets/fonts/Exo2-Italic.ttf")
const CREST := preload("res://assets/ui/crest.png")

static var _plate_fonts := {}
static var _badges := {}
static var _mono: SystemFont
static var _steel := {}
static var _camo: ImageTexture


## Exo 2 Italic at weight 800: the plates' lettering. `spacing` (extra px per letter) gives a cached variant, so
## letter-spaced plates never change the font others draw with.
static func plate_font(spacing: int = 0) -> FontVariation:
	if not _plate_fonts.has(spacing):
		var f := FontVariation.new()
		f.base_font = PLATE_FONT
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
		f.spacing_glyph = spacing
		_plate_fonts[spacing] = f
	return _plate_fonts[spacing]


static func heading_font() -> Font:
	return UiTheme.heading_font()


static func mono_font() -> SystemFont:
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "Liberation Mono", "monospace"])
	return _mono


## Brushed steel like the original's plate sheet: grey with broad diagonal light streaks, slightly darker towards the
## bottom. Every row is the same streak profile shifted sideways, so rows are cut from a few precomputed lines (one per
## shade) instead of drawn pixel by pixel. A pixel depends only on its column and on its row counted from the bottom,
## so at one height a narrower sheet is the left part of a wider one: one sheet is kept per height (widths rounded up
## to STEEL_STEP) and each size gets its crop of it. Dragging a window wider used to make and keep a new sheet for every
## width it passed through.
static func steel(px: Vector2i) -> Texture2D:
	px = Vector2i(maxi(px.x, 1), maxi(px.y, 1))
	if _steel_crops.has(px):
		return _steel_crops[px]
	var sheet: ImageTexture = _steel.get(px.y)
	if sheet == null or sheet.get_width() < px.x:
		sheet = _steel_sheet(Vector2i(ceili(px.x / float(STEEL_STEP)) * STEEL_STEP, px.y))
		_steel[px.y] = sheet
	var crop := AtlasTexture.new()
	crop.atlas = sheet
	crop.region = Rect2(0, 0, px.x, px.y)
	crop.filter_clip = true  # never sample the columns past the crop
	_steel_crops[px] = crop
	return crop


const STEEL_STEP := 256
static var _steel_crops := {}  # size → AtlasTexture


static func _steel_sheet(px: Vector2i) -> ImageTexture:
	const SHADES := 12
	const SHIFT := 0.625  # streaks run at 32°: each row is the row above moved this far right
	var length := px.x + int(px.y * SHIFT) + 2
	var lines: Array[PackedByteArray] = []
	for shade in SHADES:
		var base := Color8(166, 169, 174).lerp(Color8(140, 143, 148), float(shade) / (SHADES - 1))
		var line := PackedByteArray()
		line.resize(length * 3)
		for u in length:
			var t := fposmod(u * 0.848, 58.0)
			var c := base
			if t >= 18.0 and t < 30.0:
				c = c.lerp(Color.WHITE, 0.2 * sin((t - 18.0) / 12.0 * PI))
			elif t >= 44.0:
				c = c.lerp(Color.BLACK, 0.08)
			var grain := sin(u * 0.37) * 0.012
			line[u * 3] = clampi(int((c.r + grain) * 255.0), 0, 255)
			line[u * 3 + 1] = clampi(int((c.g + grain) * 255.0), 0, 255)
			line[u * 3 + 2] = clampi(int((c.b + grain) * 255.0), 0, 255)
		lines.append(line)
	var data := PackedByteArray()
	for y in px.y:
		var off := (px.y - 1 - y) * SHIFT
		var line := lines[mini(SHADES - 1, y * SHADES / px.y)]
		data.append_array(line.slice(int(off) * 3, (int(off) + px.x) * 3))
	return ImageTexture.create_from_image(Image.create_from_data(px.x, px.y, false, Image.FORMAT_RGB8, data))


## Tileable camo (olive, brown, dark green, sand) for the side panels; draw it with STRETCH_TILE.
static func camo() -> ImageTexture:
	if _camo:
		return _camo
	var a := FastNoiseLite.new()
	a.seed = 7
	a.frequency = 0.018
	var b := FastNoiseLite.new()
	b.seed = 23
	b.frequency = 0.026
	var ia := a.get_seamless_image(256, 256)
	var ib := b.get_seamless_image(256, 256)
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var va := ia.get_pixel(x, y).r
			var vb := ib.get_pixel(x, y).r
			var c := Color8(124, 106, 60)  # olive
			if va > 0.62:
				c = Color8(91, 74, 42)  # brown
			elif va < 0.36:
				c = Color8(63, 90, 42)  # green
			if vb > 0.7:
				c = Color8(154, 133, 80)  # sand
			img.set_pixel(x, y, c)
	_camo = ImageTexture.create_from_image(img)
	return _camo


## A camo panel (fills its rect, tiled, with a soft dark edge).
static func camo_panel() -> Control:
	var t := TextureRect.new()
	t.texture = camo()
	t.stretch_mode = TextureRect.STRETCH_TILE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var edge := _Edge.new()
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(edge)
	return t


## The bunker wall behind menu screens: gunmetal with a groove every 120 px. Fills its parent.
static func wall() -> Control:
	var w := _Wall.new()
	w.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return w


## An achievement's badge (`assets/badges/<id>.svg`, from `art/ui-mockups/gen_badges.py`), with mipmaps so it stays
## smooth drawn small (use a TextureRect with TEXTURE_FILTER_LINEAR_WITH_MIPMAPS). Null for an unknown id.
static func badge(id: String) -> Texture2D:
	if _badges.has(id):
		return _badges[id]
	var path := "res://assets/badges/%s.svg" % id
	if not ResourceLoader.exists(path):
		return null
	var img := (load(path) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_badges[id] = tex
	return tex


## The bunker frame's gunmetal (outer) style.
static func frame_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = FRAME
	s.border_color = FRAME_DARK
	s.border_width_bottom = 3
	s.border_width_top = 1
	s.border_width_left = 1
	s.border_width_right = 1
	s.set_corner_radius_all(8)
	s.set_content_margin_all(14)
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 4)
	return s


## The black rounded screen inside a bunker frame.
static func screen_style(margin_h: float = 20, margin_v: float = 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = SCREEN
	s.border_color = Color8(43, 50, 69)
	s.set_border_width_all(2)
	s.set_corner_radius_all(18)
	s.content_margin_left = margin_h
	s.content_margin_right = margin_h
	s.content_margin_top = margin_v
	s.content_margin_bottom = margin_v
	return s


## A caps heading in amber (Oswald), as on the bunker screens.
static func heading(text: String, size: int = 24, color: Color = AMBER) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", heading_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Body text for bunker screens (wraps).
static func text(t: String, size: int = 17, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A key as a light keycap (Configure, setup screens).
static func keycap(t: String, size: int = 15) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color8(196, 199, 204)
	s.border_color = Color8(120, 123, 128)
	s.border_width_bottom = 2
	s.set_corner_radius_all(4)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", s)
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(18, 0)
	l.add_theme_font_override("font", heading_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color8(27, 29, 32))
	p.add_child(l)
	return p


## A screen's base: the wall, and camo panels `side` px wide on the left and right (0: none). Fills its parent.
static func backdrop(side: float = 0.0) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(wall())
	if side > 0.0:
		for left in [true, false]:
			var c := camo_panel()
			c.anchor_left = 0.0 if left else 1.0
			c.anchor_right = 0.0 if left else 1.0
			c.anchor_bottom = 1.0
			c.offset_left = 0.0 if left else -side
			c.offset_right = side if left else 0.0
			c.offset_bottom = -BAR_H
			root.add_child(c)
	return root


class _Wall:
	extends Control

	func _draw() -> void:
		var top := Color8(107, 118, 151)
		var bottom := Color8(77, 87, 114)
		var steps := 24
		for i in steps:
			var y0 := size.y * i / steps
			var y1 := size.y * (i + 1) / steps
			draw_rect(Rect2(0, y0, size.x, y1 - y0 + 1), top.lerp(bottom, float(i) / steps))
		var y := 118.0
		while y < size.y:
			draw_rect(Rect2(0, y, size.x, 2), Color(0, 0, 0, 0.28))
			draw_rect(Rect2(0, y + 2, size.x, 2), Color(1, 1, 1, 0.12))
			y += 122.0


class _Edge:
	extends Control

	func _draw() -> void:
		for i in 8:
			var a := 0.06 * (8 - i) / 8.0
			draw_rect(Rect2(Vector2(i * 3, i * 3), size - Vector2(i * 6, i * 6)), Color(0, 0, 0, a), false, 3.0)
