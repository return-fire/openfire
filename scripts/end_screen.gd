## Match result, after the original's victory screen (`art/ui-mockups`, victory; laid out at 1280×720): the team banner
## (`TeamBanner`: the winner's, or after a defeat your own side's in grey), VICTORY / DEFEAT in the plates' lettering,
## how the match ended, and a DEBRIEF bunker with each player's tally, the match time and the medals earned in the match.
## Along the bottom a `PlateBar`: CONTINUE (offered after a win, lit first), HALL OF FAME and MENU.
class_name EndScreen
extends CanvasLayer

signal closed
## Continue pressed (offered after a win): on to the map selector with the next map.
signal continued
## HALL OF FAME pressed.
signal hall_of_fame

const GOLD := Color8(245, 201, 90)
const GOLD_SHADOW := Color8(58, 42, 8)
const NUMBER := Color8(201, 197, 184)
const BANNER := Rect2(390, 18, 500, 210)
const TITLE_Y := 222.0
const SUBTITLE_Y := 312.0
const DEBRIEF := Rect2(340, 360, 600, 226)
## The debrief's lowest edge (the plate bar starts at 612).
const DEBRIEF_BOTTOM := 600.0
## Plate hotkeys wait this long, so a key still held from the match (H is player 1's fire) doesn't press one.
const HOTKEY_DELAY := 0.8

## Set before `setup`. The banner's team: the winner's, or after a defeat the local (losing) side's, greyed.
var banner_team := 0
var defeat := false
## Achievement ids unlocked during the match (`Achievements.match_unlocks`), shown with their badges.
var medals: Array = []
## False greys HALL OF FAME out (nothing to open it yet).
var hall_of_fame_offered := true
var bar: PlateBar
var _banner: TeamBanner
var _title_label: Label
var _subtitle: Label
var _debrief_box: Bunker


## rows: [{name, color, lost, structures}]. The subtitle's first line goes under the title, any further lines (a new
## best time) into the debrief. `title_color` colours DEFEAT (VICTORY is gold). `can_continue` adds CONTINUE before
## HALL OF FAME, lit first.
func setup(title: String, subtitle: String, title_color: Color, rows: Array, minutes: float, can_continue := false) -> void:
	layer = 15
	var root := Control.new()
	root.theme = UiTheme.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	create_tween().tween_property(shade, "color:a", 0.55, 0.8)
	# The 1280×720 layout, centred whatever the window's shape; the plate bar spans the bottom edge.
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

	_banner = TeamBanner.new(banner_team)
	_banner.dim = defeat
	stage.add_child(_banner)
	var lines := subtitle.split("\n")
	_title_label = _title(title.to_upper(), title_color if defeat else GOLD)
	stage.add_child(_title_label)
	_subtitle = Kit.text(lines[0], 17, Kit.TEXT)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	stage.add_child(_subtitle)
	var notes := Array(lines.slice(1)).filter(func(l: String) -> bool: return l.strip_edges() != "")
	_debrief_box = _debrief(rows, minutes, notes)
	stage.add_child(_debrief_box)
	_layout()
	# The medal row wraps only once it knows its width: lay out again when the debrief's height settles.
	_debrief_box.minimum_size_changed.connect(_layout)

	bar = PlateBar.new()
	root.add_child(bar)
	if can_continue:
		bar.add("CONTINUE", func() -> void: continued.emit(), "Continue · the next map you haven't won").primary = true
	var hof := bar.add("HALL OF FAME", func() -> void: hall_of_fame.emit(), "Hall of Fame · best times and medals")
	hof.set_disabled_state(not hall_of_fame_offered)
	var menu := bar.add("MENU", func() -> void: closed.emit(), "Menu · back to the title menu")
	menu.hotkey = -1  # M toggles the music, as everywhere in a match
	bar.focus_plate(0 if can_continue else bar.plates.size() - 1)
	_hold_hotkeys()

	# Fade in, the title landing a beat later.
	stage.modulate.a = 0.0
	_title_label.scale = Vector2(1.25, 1.25)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(stage, "modulate:a", 1.0, 0.35)
	tw.tween_property(_title_label, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The plates' hotkeys wake up after `HOTKEY_DELAY` (the bar turns them on in its `_ready`, so wait for that).
func _hold_hotkeys() -> void:
	if not bar.is_node_ready():
		bar.ready.connect(_hold_hotkeys, CONNECT_ONE_SHOT)
		return
	bar.set_process_unhandled_key_input(false)
	create_tween().tween_callback(bar.set_process_unhandled_key_input.bind(true)).set_delay(HOTKEY_DELAY)


## Places the pieces as the mockup; a debrief taller than its place (several medals) lifts everything and shortens
## the banner, so the debrief always ends above the plate bar.
func _layout() -> void:
	var h := maxf(DEBRIEF.size.y, _debrief_box.get_combined_minimum_size().y)
	var lift := maxf(0.0, DEBRIEF.position.y + h - DEBRIEF_BOTTOM)
	_banner.position = BANNER.position
	_banner.size = Vector2(BANNER.size.x, maxf(110.0, BANNER.size.y - lift))
	_title_label.position = Vector2(140, TITLE_Y - lift)
	_title_label.size = Vector2(1000, 80)
	_title_label.pivot_offset = _title_label.size / 2.0
	_subtitle.position = Vector2(140, SUBTITLE_Y - lift)
	_subtitle.size = Vector2(1000, 30)
	_debrief_box.position = Vector2(DEBRIEF.position.x, DEBRIEF.position.y - lift)
	_debrief_box.size = Vector2(DEBRIEF.size.x, h)


## VICTORY / DEFEAT: the plates' heavy italic, letter-spaced, with a dark drop and a faint glow; shrinks to fit.
func _title(text: String, color: Color) -> Label:
	var px := 62
	var font := Kit.plate_font()
	font.spacing_glyph = 9  # .14em
	while px > 30 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 960:
		px -= 2
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", GOLD_SHADOW if not defeat else Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_color_override("font_outline_color", Color(color, 0.16))
	l.add_theme_constant_override("outline_size", 14)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _debrief(rows: Array, minutes: float, notes: Array) -> Bunker:
	var b := Bunker.new("DEBRIEF")
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.content.add_theme_constant_override("separation", 6)
	var table := VBoxContainer.new()
	table.add_theme_constant_override("separation", 0)
	b.content.add_child(table)
	var head := _row()
	head.add_child(_cell("", 14, Kit.TEXT_DIM, 0))
	head.add_child(_cell("VEHICLES LOST", 14, Kit.TEXT_DIM, 160, true))
	head.add_child(_cell("STRUCTURES DESTROYED", 14, Kit.TEXT_DIM, 220, true))
	table.add_child(head)
	table.add_child(_rule(0.12))
	for r in rows:
		var row := _row()
		row.custom_minimum_size.y = 36
		var name_cell := _cell(str(r["name"]).to_upper(), 18, r["color"], 0)
		name_cell.clip_text = true
		name_cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(name_cell)
		for key in ["lost", "structures"]:
			var n := Label.new()
			n.text = str(r[key])
			n.custom_minimum_size.x = 160 if key == "lost" else 220
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			n.add_theme_font_override("font", Kit.mono_font())
			n.add_theme_font_size_override("font_size", 15)
			n.add_theme_color_override("font_color", NUMBER)
			row.add_child(n)
		table.add_child(row)
		table.add_child(_rule(0.05))
	# Match time, and the subtitle's extra lines (a new best time) in amber.
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 18)
	foot.add_child(Kit.text("Match time %d:%02d" % [int(minutes), int(fmod(minutes, 1.0) * 60.0)], 15, Kit.TEXT_DIM))
	for n in notes:
		foot.add_child(Kit.text(str(n), 15, Kit.AMBER))
	for c in foot.get_children():
		(c as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	b.content.add_child(foot)
	var earned := medals.filter(func(id) -> bool: return Achievements.LIST.has(str(id)))
	if not earned.is_empty():
		# One medal: "[badge] New medal: Untouchable"; several: "New medals: [badge] A  [badge] B …", wrapping.
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 14)
		flow.add_theme_constant_override("v_separation", 4)
		if earned.size() == 1:
			flow.add_child(_medal(str(earned[0]), "New medal:"))
		else:
			flow.add_child(_middle(Kit.text("New medals:", 15, Kit.TEXT_DIM)))
			for id in earned:
				flow.add_child(_medal(str(id)))
		b.content.add_child(flow)
	return b


## A medal's badge and title (amber), after `prefix` when given.
func _medal(id: String, prefix := "") -> HBoxContainer:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 6)
	var badge := TextureRect.new()
	badge.texture = Kit.badge(id)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.custom_minimum_size = Vector2(36, 46)
	item.add_child(badge)
	if prefix != "":
		item.add_child(_middle(Kit.text(prefix, 15, Kit.TEXT_DIM)))
	item.add_child(_middle(Kit.text(str(Achievements.LIST[id]["title"]), 15, Kit.AMBER)))
	return item


func _row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 0)
	r.custom_minimum_size.y = 28
	return r


## A table cell in Oswald caps; `w` 0 takes the remaining width.
func _cell(text: String, px: int, color: Color, w: float, spaced := false) -> Label:
	var l := Label.new()
	l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if w > 0:
		l.custom_minimum_size.x = w
	else:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var font: Font = Kit.heading_font()
	if spaced:
		var f := FontVariation.new()
		f.base_font = font
		f.spacing_glyph = 2  # .12em
		font = f
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	return l


func _rule(alpha: float) -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, alpha)
	line.custom_minimum_size.y = 1
	return line


func _middle(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l
