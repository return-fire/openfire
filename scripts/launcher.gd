## The launcher, shown on every start in a small portrait window like the 1996 CD's autorun (`Art/autorun.rfa`): the
## box art on top, then one brushed-steel sheet cut into plates (`Art/BtnsEng.rfa`: red italic lettering, the hotkey
## letter underlined, brighter red when lit; `SteelPlate`, `Kit`), then a status line with a lamp. UNINSTALL's place is LOCATE.
##
## PLAY waits until the player's Return Fire files are in. LOCATE takes the CD, a copy of it, a disc image or a zip
## (system file picker, or dropped on the window) and `OriginalImport` copies what the game needs, on a thread, while a
## bunker-style screen (`Art/1pBScrH.rfa`'s frame) ticks off what it found. HELP shows where the files come from.
## A copy passed in (`recomp_path`, `--game`) is read at once and PLAY follows by itself. Recomp Launcher reads the copy
## in its own setup step (`Prepare`) and passes `--play` (`recomp_play`): with the files in, PLAY follows at once.
##
## The status line ends in this copy's version. When `Updater` finds a newer release, the lamp turns amber ("0.2.0 IS
## OUT, PRESS U"); U (or a click on the status line) opens the bunker screen with its notes, and there U downloads it,
## swaps the files and restarts, S skips that version, Esc keeps it for later. When the update can't go in by itself
## (a read-only folder, a run from source), U opens the release page instead.
class_name Launcher
extends Control

signal play
signal configure
signal quit

## Logical size; the window is this times the screen's scale.
const SIZE := Vector2i(470, 700)
const ART_H := 420.0
const STATUS_H := 40.0
const PAD := 6.0
const BOXART := preload("res://assets/launcher/boxart.jpg")
const LOGO := preload("res://assets/logo.svg")
## Where HELP sends players without a CD: the European release's disc image (`dumps` in recomplauncher.json).
const DISC_IMAGE_PAGE := "https://archive.org/details/ReturnFireEuropeEnFrDeEsIt"

const AMBER := Kit.AMBER
const LAMP := {"red": Color8(255, 74, 58), "amber": Color8(255, 176, 46), "green": Color8(95, 224, 90)}

enum State { MISSING, HELP, READING, READY, WRONG, UPDATE, UPDATING }

## A copy of the game passed in (`--game=<path>`): read straight away, then PLAY on its own.
var recomp_path := ""
## Started by Recomp Launcher after its setup step read the copy (`--play`): PLAY on its own once the files are in.
var recomp_play := false
var state := State.MISSING
## The plates by name: play, configure, locate, help, quit.
var plates := {}

var _art: Control
var _panel: PanelContainer
var _text: RichTextLabel
var _bar: ProgressBar
var _lamp: Control
var _status: Label
var _lamp_color := "red"
var _thread: Thread
var _importer: OriginalImport
var _found := {}
var _source := ""
var _base := State.MISSING
var _error := ""
var _updater: Updater
## The newer release `Updater` found ({} when none), why it can't install by itself ("" when it can), and the last
## update's error.
var _update := {}
var _update_why := ""
var _update_error := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()
	_build()
	get_window().files_dropped.connect(_on_files_dropped)
	_base = State.READY if GamePaths.has_media() else State.MISSING
	_set_state(_base)
	_updater = Updater.new()
	add_child(_updater)
	_updater.found.connect(_on_update_found)
	_updater.progress.connect(_on_update_progress)
	_updater.failed.connect(_on_update_failed)
	_updater.installed.connect(_on_update_installed)
	_updater.check()
	# What the last update left beside the program, once that program has had time to close.
	get_tree().create_timer(5.0).timeout.connect(Updater.clean_up)
	if recomp_path != "":
		var m := OriginalImport.manifest()
		if GamePaths.media() == GamePaths.original_dir() and str(m.get("source", "")) == recomp_path:
			play.emit.call_deferred()
		else:
			locate(recomp_path)
	elif recomp_play and _base == State.READY:
		play.emit.call_deferred()
	elif _base == State.MISSING and OS.has_feature("template"):
		# An exported game copied into the original's own folder (or next to it) finds the files by itself.
		var here := OS.get_executable_path().get_base_dir()
		for dir in [here, here.get_base_dir()]:
			if DirAccess.dir_exists_absolute(dir.path_join("WORLDS")) or DirAccess.dir_exists_absolute(dir.path_join("Worlds")):
				locate(dir)
				break


func _exit_tree() -> void:
	if _importer:
		_importer.cancelled = true
	if _thread and _thread.is_started():
		_thread.wait_to_finish()


# ── layout ────────────────────────────────────────────────────────────────────


func _build() -> void:
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color8(125, 128, 134)
	fs.border_color = Color8(76, 79, 84)
	fs.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", fs)
	add_child(frame)

	# Box art, the logo over its sky, and a shade for the panel states.
	_art = Control.new()
	_art.clip_contents = true
	_art.position = Vector2(PAD, PAD)
	_art.size = Vector2(SIZE.x - PAD * 2, ART_H)
	add_child(_art)
	var art_w := _art.size.x
	var box := TextureRect.new()
	box.texture = BOXART
	box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	box.stretch_mode = TextureRect.STRETCH_SCALE
	var side := maxf(art_w, ART_H)
	box.size = Vector2(side, side)
	box.position = Vector2((art_w - side) * 0.62, (ART_H - side) * 0.76)
	_art.add_child(box)
	var sky := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0.04, 0.055, 0.08, 0.55))
	g.gradient.set_color(1, Color(0.04, 0.055, 0.08, 0.0))
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(0, 1)
	sky.texture = g
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.size = Vector2(art_w, ART_H * 0.3)
	_art.add_child(sky)
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.texture = LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.size = Vector2(170, 110)
	logo.position = Vector2((art_w - 170) / 2.0, 10)
	_art.add_child(logo)
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.02, 0.025, 0.03, 0.72)
	shade.size = _art.size
	shade.visible = false
	_art.add_child(shade)

	# The bunker-style screen for help, progress and errors.
	_panel = PanelContainer.new()
	_panel.position = Vector2(14, 14)
	_panel.size = Vector2(art_w - 28, ART_H - 28)
	_panel.add_theme_stylebox_override("panel", _bunker_frame())
	_panel.visible = false
	_art.add_child(_panel)
	var rivets := _Rivets.new()
	rivets.set_anchors_preset(Control.PRESET_FULL_RECT)
	rivets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(rivets)
	var screen := PanelContainer.new()
	var ss := StyleBoxFlat.new()
	ss.bg_color = Color8(5, 6, 8)
	ss.border_color = Color8(43, 50, 69)
	ss.set_border_width_all(2)
	ss.set_corner_radius_all(16)
	ss.content_margin_left = 18
	ss.content_margin_right = 18
	ss.content_margin_top = 14
	ss.content_margin_bottom = 14
	screen.add_theme_stylebox_override("panel", ss)
	_panel.add_child(screen)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	screen.add_child(col)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.focus_mode = Control.FOCUS_NONE
	_text.add_theme_color_override("default_color", Color8(217, 214, 204))
	_text.add_theme_font_size_override("normal_font_size", 16)
	_text.add_theme_font_size_override("bold_font_size", 16)
	_text.add_theme_font_size_override("mono_font_size", 15)
	_text.add_theme_font_override("mono_font", Kit.mono_font())
	_text.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	col.add_child(_text)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 12)
	_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color8(26, 29, 36)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMBER
	fill.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("background", bg)
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.visible = false
	col.add_child(_bar)

	# The steel sheet: PLAY across the top, then CONFIGURE · LOCATE and HELP · QUIT.
	var sheet_top := PAD + ART_H
	var sheet_h := SIZE.y - PAD - STATUS_H - sheet_top
	var sheet := TextureRect.new()
	sheet.texture = Kit.steel(Vector2i(SIZE.x - int(PAD) * 2, int(sheet_h)))
	sheet.position = Vector2(PAD, sheet_top)
	sheet.size = Vector2(SIZE.x - PAD * 2, sheet_h)
	add_child(sheet)
	var row_h := sheet_h / 3.25
	var half := (SIZE.x - PAD * 2) / 2.0
	var layout := [
		["play", "PLAY", Rect2(0, 0, half * 2, row_h * 1.25), 44, true],
		["configure", "CONFIGURE", Rect2(0, row_h * 1.25, half, row_h), 27, false],
		["locate", "LOCATE", Rect2(half, row_h * 1.25, half, row_h), 27, false],
		["help", "HELP", Rect2(0, row_h * 2.25, half, row_h), 27, true],
		["quit", "QUIT", Rect2(half, row_h * 2.25, half, row_h), 27, true],
	]
	for l in layout:
		var p := SteelPlate.new(l[1], l[3])
		p.name = str(l[0]).capitalize()
		p.wide = l[4]
		var r: Rect2 = l[2]
		p.position = sheet.position + r.position
		p.size = r.size
		p.pressed.connect(_on_plate.bind(l[0]))
		p.primary = l[0] == "play"
		add_child(p)
		plates[l[0]] = p

	# Status line with its lamp.
	var bar := Panel.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color8(36, 38, 43)
	bar.add_theme_stylebox_override("panel", bs)
	bar.position = Vector2(PAD, SIZE.y - PAD - STATUS_H)
	bar.size = Vector2(SIZE.x - PAD * 2, STATUS_H)
	add_child(bar)
	_lamp = _Lamp.new()
	_lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lamp.position = Vector2(14, (STATUS_H - 12) / 2.0)
	_lamp.size = Vector2(12, 12)
	bar.add_child(_lamp)
	bar.gui_input.connect(_on_status_input)
	_status = Label.new()
	_status.name = "Status"
	_status.position = Vector2(34, 0)
	_status.size = Vector2(bar.size.x - 44 - 64, STATUS_H)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var sf := FontVariation.new()
	sf.base_font = UiTheme.heading_font()
	sf.spacing_glyph = 1
	_status.add_theme_font_override("font", sf)
	_status.add_theme_font_size_override("font_size", 15)
	_status.add_theme_color_override("font_color", Color8(216, 211, 196))
	bar.add_child(_status)
	var version := Label.new()
	version.name = "Version"
	version.text = "v" + Updater.current_version()
	version.position = Vector2(bar.size.x - 14 - 60, 0)
	version.size = Vector2(60, STATUS_H)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	version.add_theme_font_override("font", sf)
	version.add_theme_font_size_override("font_size", 13)
	version.add_theme_color_override("font_color", Color8(128, 125, 116))
	bar.add_child(version)


static func _bunker_frame() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color8(102, 113, 143)
	s.border_color = Color8(76, 86, 112)
	s.border_width_bottom = 3
	s.border_width_top = 1
	s.border_width_left = 1
	s.border_width_right = 1
	s.set_corner_radius_all(6)
	s.set_content_margin_all(12)
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 6
	return s


# ── states ────────────────────────────────────────────────────────────────────


func _set_state(s: State) -> void:
	state = s
	var panel := s in [State.HELP, State.READING, State.WRONG, State.UPDATE, State.UPDATING]
	_panel.visible = panel
	_art.get_node("Shade").visible = panel
	_art.get_node("Logo").visible = not panel
	_bar.visible = s in [State.READING, State.UPDATING]
	var busy := s in [State.READING, State.UPDATING]
	var have := GamePaths.has_media()
	(plates["play"] as SteelPlate).disabled = busy or not have
	for k in ["configure", "locate", "help", "quit"]:
		(plates[k] as SteelPlate).disabled = busy
	match s:
		State.MISSING:
			_lamp_set("red", "No game files — press L to locate")
			_focus("locate")
		State.READY:
			if not _update.is_empty():
				_lamp_set("amber", "%s is out, press U" % _update["version"])
			elif Updater.updated_from() != "":
				_lamp_set("green", "Updated to %s · %s ready" % [Updater.current_version(), _copy_name()])
			else:
				_lamp_set("green", "%s · ready" % _copy_name())
			_focus("play")
		State.UPDATE:
			_text.text = _update_text()
			_lamp_set("amber", "%s is out" % _update["version"])
		State.UPDATING:
			_bar.value = 0.0
			_text.text = _updating_text(0.0, "download")
			_lamp_set("amber", "Downloading %s…" % _update["version"])
		State.HELP:
			_text.text = _help_text()
			_focus("help")
		State.WRONG:
			_text.text = "[font_size=24][color=#%s]THAT ISN'T RETURN FIRE[/color][/font_size]\n%s\n\n[color=#9a978d]Pick the CD itself, a copy of its files, or the disc image (.iso, .cue). Open Fire reads the PC release (1996); 3DO and PlayStation discs hold other files.[/color]" % [AMBER.to_html(false), _error]
			_lamp_set("red", "Not Return Fire — try again")
			_focus("locate")
		State.READING:
			_lamp_set("amber", "Started from Recomp Launcher" if recomp_path != "" and _source == recomp_path else "Reading your copy…")
	for p: SteelPlate in plates.values():
		p.queue_redraw()


func _focus(name: String) -> void:
	var p := plates[name] as SteelPlate
	if is_inside_tree() and not p.disabled:
		p.grab_focus.call_deferred()


func _lamp_set(color: String, text: String) -> void:
	_lamp_color = color
	(_lamp as _Lamp).color = LAMP[color]
	_lamp.queue_redraw()
	_status.text = text.to_upper()


func _copy_name() -> String:
	if GamePaths.media() == GamePaths.DEV_MEDIA:
		return "Developer files"
	var m := OriginalImport.manifest()
	return str(m.get("volume", "")) if str(m.get("volume", "")) != "" else str(m.get("label", "Return Fire"))


func _help_text() -> String:
	var amber := AMBER.to_html(false)
	return ("[font_size=24][color=#%s]YOU NEED RETURN FIRE[/color][/font_size]\n" % amber
		+ "Open Fire plays the maps, sounds, music and films of [b]Return Fire[/b] (Silent Software, 1996, PC). They aren't included: bring your own copy.\n"
		+ "[ul]the CD, or a copy of its files\na disc image: [b].iso[/b] or [b].cue/.bin[/b]\na [b].zip[/b] holding one of those[/ul]\n"
		+ "Press [b]L[/b] or drop it on this window.\n\n"
		+ "[color=#9a978d]Return Fire isn't sold any more. Second-hand CDs turn up online, and the Internet Archive keeps a [color=#%s][url=%s]disc image[/url][/color]: download its .zip and pick it as it is.[/color]" % [amber, DISC_IMAGE_PAGE])


# ── input ─────────────────────────────────────────────────────────────────────


const HOTKEYS := {KEY_P: "play", KEY_C: "configure", KEY_L: "locate", KEY_H: "help", KEY_Q: "quit"}


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_U and not _update.is_empty() and state not in [State.READING, State.UPDATING]:
			accept_event()
			if state == State.UPDATE:
				_start_update()
			else:
				_open_update()
			return
		if k == KEY_S and state == State.UPDATE:
			accept_event()
			Progress.set_setting(Updater.SKIP_SETTING, _update["version"])
			_update = {}
			_set_state(_base)
			return
		if HOTKEYS.has(k):
			var p := plates[HOTKEYS[k]] as SteelPlate
			if not p.disabled:
				accept_event()
				p.grab_focus()
				_on_plate(HOTKEYS[k])
			return
	if event.is_action_pressed("ui_cancel") and state in [State.HELP, State.WRONG, State.UPDATE]:
		accept_event()
		_set_state(_base)
	elif event.is_action_pressed("ui_cancel") and state == State.UPDATING and _updater.busy():
		accept_event()
		_updater.cancel()
		_update_error = "Download stopped."
		_set_state(State.UPDATE)


func _on_plate(which: String) -> void:
	match which:
		"play":
			if GamePaths.has_media():
				play.emit()
		"configure":
			configure.emit()
		"locate":
			_pick()
		"help":
			_set_state(_base if state == State.HELP else State.HELP)
		"quit":
			quit.emit()


# ── updates ───────────────────────────────────────────────────────────────────


func _on_update_found(release: Dictionary) -> void:
	_update = release
	if state == State.READY:
		_set_state(State.READY)
	if Updater.test_feed() != "":  # `--update-test`: U, U without the keys
		_open_update()
		_start_update()


## A click on the status line opens the update screen while the lamp says there's one.
func _on_status_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b and b.pressed and b.button_index == MOUSE_BUTTON_LEFT and not _update.is_empty() and state not in [State.READING, State.UPDATING]:
		accept_event()
		if state == State.UPDATE:
			_set_state(_base)
		else:
			_open_update()


func _open_update() -> void:
	_update_why = Updater.cant_install(_update)
	_update_error = ""
	_set_state(State.UPDATE)


## U on the update screen: download and install, or, when it can't go in by itself, the release page.
func _start_update() -> void:
	if _update_why != "" or _update_error != "":
		OS.shell_open(str(_update.get("page", Updater.PAGE)))
		return
	_set_state(State.UPDATING)
	_updater.install(_update)


func _on_update_progress(share: float, step: String) -> void:
	if state != State.UPDATING:
		return
	_bar.value = share * 100.0
	_text.text = _updating_text(share, step)
	if step == "download":
		_status.text = ("Downloading %s… %d%%" % [_update["version"], roundi(share * 100.0)]).to_upper()
	else:
		_status.text = ("Installing %s…" % _update["version"]).to_upper()


func _on_update_failed(why: String) -> void:
	_update_error = why
	_set_state(State.UPDATE)


func _on_update_installed() -> void:
	_lamp_set("green", "Restarting…")
	_text.text = "[font_size=24][color=#%s]OPEN FIRE %s IS IN[/color][/font_size]\nStarting it now…" % [AMBER.to_html(false), _update["version"]]
	# One frame to show it, then the new program takes over.
	await get_tree().process_frame
	await get_tree().process_frame
	_updater.restart()


## The update screen: the new version, a few lines of its notes, and the keys.
func _update_text() -> String:
	var amber := AMBER.to_html(false)
	var dim := "9a978d"
	var t := "[font_size=24][color=#%s]OPEN FIRE %s IS OUT[/color][/font_size]\n[color=#%s]You have %s.[/color]\n" % [amber, _update["version"], dim, Updater.current_version()]
	var notes: PackedStringArray = _update.get("notes", PackedStringArray())
	if not notes.is_empty():
		var lines := PackedStringArray()
		for n in notes.slice(0, 5):
			lines.append(_clip(n, 80).replace("[", "[lb]"))
		t += "\n" + "\n".join(lines) + "\n"
	var problem := _update_error if _update_error != "" else _update_why
	if problem != "":
		t += "\n[color=#%s]%s[/color]\n" % [LAMP["red"].to_html(false), problem.replace("[", "[lb]")]
	var how := "update and restart" if problem == "" else "open the download page"
	t += "\n[b]U[/b]  %s\n[b]S[/b]  skip %s  ·  [b]Esc[/b]  later" % [how, _update["version"]]
	return t


func _updating_text(share: float, step: String) -> String:
	var amber := AMBER.to_html(false)
	var what := "Downloading… %d%%" % roundi(share * 100.0)
	match step:
		"check":
			what = "Checking the download…"
		"unpack":
			what = "Unpacking…"
		"swap":
			what = "Putting it in place…"
	return "[font_size=24][color=#%s]UPDATING TO %s[/color][/font_size]\n%s\n\n[color=#9a978d]Your saves, settings and imported game files stay as they are. Esc stops the download.[/color]" % [amber, _update["version"], what]


static func _clip(s: String, most: int) -> String:
	return s if s.length() <= most else s.substr(0, most - 1).strip_edges() + "…"


## The system file picker: a folder (the CD, or a copy of it) or a file (.iso, .cue, .bin, .zip).
func _pick() -> void:
	var start := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var filters := PackedStringArray(["*.iso, *.cue, *.bin, *.img, *.zip ; Return Fire CD image or zip"])
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("Locate Return Fire", start, "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_ANY, filters,
			func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
				if ok and not paths.is_empty():
					locate(paths[0]))
		return
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = FileDialog.FILE_MODE_OPEN_ANY
	d.filters = filters
	d.current_dir = start
	d.title = "Locate Return Fire"
	d.use_native_dialog = false
	d.file_selected.connect(locate)
	d.dir_selected.connect(locate)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered_ratio(0.9)


func _on_files_dropped(files: PackedStringArray) -> void:
	if state != State.READING and not files.is_empty():
		locate(files[0])


# ── reading a copy ────────────────────────────────────────────────────────────


## Read the Return Fire copy at `path` and bring its files in (on a thread). Watch `state` for READY or WRONG.
func locate(path: String) -> void:
	if state == State.READING:
		return
	_source = path
	_found = {}
	_importer = null
	_bar.value = 0
	_set_state(State.READING)
	_show_progress(0.0, "")
	_thread = Thread.new()
	_thread.start(_work.bind(path))


## Worker thread: open the copy, then import. Returns "" or what went wrong.
func _work(path: String) -> String:
	var reader := DiscReader.open(path)
	if reader == null:
		return DiscReader.last_error
	var found := OriginalImport.survey(reader)
	var imp := OriginalImport.new(reader, path)
	_set_found.call_deferred(found, imp)
	var ok := imp.run()
	reader.close()
	return "" if ok else (imp.error if imp.error != "" else "Import stopped.")


## The last [percent, step] shown while reading.
var _shown_progress := []


func _set_found(found: Dictionary, imp: OriginalImport) -> void:
	_found = found
	_importer = imp


func _process(_dt: float) -> void:
	if state != State.READING or _thread == null:
		return
	if _importer:
		var p := _importer.progress()
		var shown := [roundi(float(p[0]) * 100.0), p[1]]
		if shown != _shown_progress:  # the text is re-parsed on every change: only when the percentage or step moves
			_shown_progress = shown
			_show_progress(p[0], p[1])
	if _thread.is_alive():
		return
	var err: String = _thread.wait_to_finish()
	_thread = null
	GamePaths.refresh()
	if err == "":
		_base = State.READY
		_set_state(State.READY)
		if recomp_path != "" and _source == recomp_path:
			play.emit()
	else:
		_error = err
		_base = State.READY if GamePaths.has_media() else State.MISSING
		_set_state(State.WRONG)


func _show_progress(share: float, step: String) -> void:
	_bar.value = share * 100.0
	var amber := AMBER.to_html(false)
	var head := "FROM RECOMP LAUNCHER" if recomp_path != "" and _source == recomp_path else "READING %s" % _source.get_file().to_upper()
	if _found.is_empty():
		_text.text = "[font_size=24][color=#%s]%s[/color][/font_size]\nLooking for the game files…" % [amber, head]
	else:
		var order := ["Maps", "Sounds", "Music", "Films"]
		var at := order.find(step)
		var rows := [
			["MAPS", str(_found["maps"])],
			["SOUNDS", str(_found["sounds"])],
			["MUSIC", "%d pieces" % OriginalImport.MUSIC.size() if _found["music"] else "not on this copy"],
			["FILMS", str(_found["films"])],
		]
		var lines := PackedStringArray()
		for i in rows.size():
			# Every row carries a tick (hidden until done) so the rows keep one height whatever font draws it.
			var mark := "[color=#00000000]✓[/color]"
			if at > i or step == "Done":
				mark = "[color=#6fe06a]✓[/color]"
			elif at == i:
				mark = "[color=#%s]…[/color][color=#00000000]✓[/color]" % amber
			lines.append("%s %s %s %s" % [rows[i][0], ".".repeat(16 - rows[i][0].length()), rows[i][1], mark])
		_text.text = "[font_size=24][color=#%s]%s[/color][/font_size]\n[code]%s[/code]\n[color=#9a978d]Copied once, into your user folder. The CD or image isn't needed afterwards.[/color]" % [amber, head, "\n".join(lines)]
	if state == State.READING:
		_status.text = ("Started from Recomp Launcher" if recomp_path != "" and _source == recomp_path else "Reading your copy… %d%%" % roundi(share * 100.0)).to_upper()


# ── drawing helpers ───────────────────────────────────────────────────────────


## The status line's lamp.
class _Lamp:
	extends Control

	var color := Color.RED

	func _draw() -> void:
		var c := size / 2.0
		draw_circle(c, 9.0, Color(color, 0.18))
		draw_circle(c, 6.5, Color(color, 0.35))
		draw_circle(c, 5.0, color)
		draw_circle(c - Vector2(1.5, 1.5), 1.6, Color(1, 1, 1, 0.6))


## A rivet in each corner of the bunker screen's frame.
class _Rivets:
	extends Control

	func _draw() -> void:
		for c in [Vector2(6, 6), Vector2(size.x - 6, 6), Vector2(6, size.y - 6), Vector2(size.x - 6, size.y - 6)]:
			draw_circle(c, 2.8, Color8(58, 66, 88))
			draw_circle(c - Vector2(0.5, 0.5), 1.4, Color8(223, 228, 242))
