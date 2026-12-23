## Entry: start menu (title → mode → map), online lobby, then a Game. Command line (after `--`):
##   --mode=solo|hotseat|cpu|host|join  start that mode directly (needs --map, except join); cpu = versus computer
##   --ai=easy|normal|hard  versus computer difficulty (default: the one chosen in the menu, normal at first)
##   --ceasefire=MIN        hotseat, versus computer, host: minutes neither side can hurt the other (default: menu)
##   --map=<id>        map id from data/maps.json, e.g. 1player_l1_rfmap001
##   --ip=<address>    join address (default 127.0.0.1)
##   --vehicle=<kind>  deploy player 1 straight away (jeep, helicopter, tank, asv); --vehicle2 for player 2
##   --launch=<kind>   player 1 picks that vehicle in the motor pool (plays the lift animation)
##   --kill=<s>        destroy player 1's vehicle after s seconds (wreck check)
##   --gallery[=vehicles|closeup] model review sheet (all props in three damage stages, all vehicles, or one team up close)
##   --pause=<s>       open the pause menu after s seconds
##   --focus=<f>       look at a flag building at distance multiplier f (scenery check)
##   --damage=<f>      start player 1's vehicle at that fraction of its armour
##   --poolmap         open the motor pool's map
##   --fps[=<s>]       measure for 5 s (or <s>) after 3 s, vertical sync off: frame rate and slow frames, GPU and
##                     CPU time of each player's view, script time, what was drawn and the load time; then quit
##   --unlock-all      open every level in the map picker (debug builds also have an All levels switch there)
##   --screen=newgame|highscores|achievements|maps|controls|display|settings|online|join|editor|credits|intro  open that menu screen
##   (also solosetup|hotseatsetup|cpusetup|hostsetup: the match setup before the map list)
##   --level=<n>       with a map list screen (maps, hotseatmaps, cpumaps): open that tab (0: ★ Random, -1: Add-ons)
##   --scenery=<key>   play this run in that scenery (tropical, winter), whatever Configure → Screen says
##   --cycle           play this run with the day-night cycle on, whatever Configure → Screen says
##   --time=<seconds>  with the cycle on, and held at that second of its 600 (0 morning, 120 noon, 375 dusk, 480 night)
##   --day-length=<seconds>  with the cycle on, a whole day in that many seconds instead of 600
##   --editor-map=<file.rfm>  with --screen=editor: open that map
##   --zoom=<f>        camera distance multiplier (e.g. 0.3 for a close look)
##   --camera=<style>  play this run with that follow camera (original, open-fire), whatever Configure → Screen says
##   --autoplay        player 1 drives at the enemy flag building (smoke test)
##   --shot=<png>      save a screenshot after --shot-delay seconds (default 4) and quit
##   --screen=launcher show the launcher (it opens by itself on every windowed start without a direct-start switch)
##   --game=<path>     read this Return Fire copy in the launcher, then play
##   --play            Recomp Launcher, after its setup step: the launcher presses PLAY by itself once the files are in
##   --prepare         Recomp Launcher's setup step, run headless: read --game=<path> into the data folder, print
##                     progress lines, quit (`Prepare`)
##   --data=<folder>   keep saves, settings, editor maps and the imported files there instead of the user folder
##   --code=<code>     with --mode=join: join by the host's field radio code (instead of --ip)
##   --no-radio        with --mode=host: no field radio code, the address lobby as before (LAN without the internet)
##   --rendezvous=<url>  another field radio server (a local `wrangler dev`: ws://127.0.0.1:8787)
##   --no-dev-media    ignore res://media (developer files), as an exported game would
##   --net-lag=<ms>[,<jitter ms>[,<loss %>]]  online: what this computer receives comes that late (one way; give it to
##                     both for a round trip of twice that), with that jitter, and that share of inputs and snapshots lost
##   --no-predict      online, joining: draw only what the host sends, without driving your own vehicle ahead of it
extends Node

const PORT := 24680
## Seconds to wait for the other computer's version (`OnlineMatch.hello`); a game from before the check sends none.
const AUTH_SEC := 5.0
## The field radio: the godot-rendezvous service that gives a host a join code (`Rendezvous`; `--rendezvous=<url>` for
## another, like a local `wrangler dev`).
const RENDEZVOUS_SERVER := "wss://godot-rendezvous.productionas.workers.dev"
## Title backdrop: a map of our own from `MapGenerator` (not a shipped level), saved as TITLE_MAP, with the squad
## parked at TITLE_FOCUS (game x, z) and the camera circling it. Picked by eye for open sand with turrets, water and
## palms in view; the focus only fits this map, so change the two together (`title_test` says when it doesn't fit).
const TITLE_FOCUS := Vector2(-46, -66)
## The file is the only copy: it is random map 18 as the generator made it when the backdrop was picked, and the
## generator has grown new shapes since, so that seed gives another island now. For a new backdrop, save one from
## `MapGenerator.generate(seed, 2).to_bytes()` and pick its focus.
const TITLE_MAP := "res://data/title.rfm"
## Only if the file is missing: the map generated in its place (the squad may then stand anywhere).
const TITLE_SEED := 18
## Versus computer skill levels (`Game.ai_difficulty` is the index).
const AI_LEVELS := ["easy", "normal", "hard"]
## Ceasefire choices in minutes (`Game.ceasefire_sec`): a quiet start to lay mines and move your flag.
const CEASEFIRE_MIN := [0, 1, 3, 5, 10]
const VEHICLE_NAMES := {"tank": "Tanks", "jeep": "Jeeps", "asv": "ASVs", "heli": "Helicopters"}
const LAMP_RED := Color8(255, 74, 58)

var _maps: Array = []
var _args := {}
var _game: Game
var _ui := CanvasLayer.new()
var _screen: Control
var _backdrop: Node3D
var _backdrop_cam: Camera3D
var _orbit := 0.0
## How long the last match took to load (`Game.start`), for `--fps`.
var _match_load_ms := 0
## The title map, read once from TITLE_MAP (generated from TITLE_SEED if the file is missing).
var _title_map: RfmMap
## The colours the backdrop's teams were built in: a backdrop kept through a match is rebuilt if they changed.
var _backdrop_palette: Array = []
## The scenery the title backdrop was built in (`Scenery.in_use`): built again when the player picks another.
var _backdrop_scenery := ""
## The title music (the original's drum roll, then Dies Irae over the menus); stops with the menus.
var _menu_audio: Audio
## The map screen's star tab: generated maps (`MapGenerator`), listed as "random:<seed>" (one-player: "random:solo<seed>").
const RANDOM_LEVEL := 0
const RANDOM_PREFIX := "random:"
## The level tab for maps saved from the editor (`MapEditor.user_dir()`).
const CUSTOM_LEVEL := -1
const CUSTOM_PREFIX := "custom:"
var _random_seed := 0
var _random_maps := {}
var _mode := Game.Mode.SOLO
var _level := 1
var _selected: Dictionary = {}
var _status: Label
## The Online screens' lamp beside the status (amber connecting, green in, red failed).
var _status_lamp: MenuParts.Lamp
var _previews := {}
var _pending_map: Dictionary = {}
## Online: the other player's name, from the host's start message.
var _peer_name := ""
## Joining: the host's follow camera pick, for both players' views (`Game.camera_style`).
var _host_camera := ""
## Peers turned away in the version check, so the failed-check signal that follows says nothing more.
var _auth_refused := {}
## The field radio while hosting or joining by code; null otherwise.
var _radio: Rendezvous
## Games on your network: announced while hosting, listened for on the Join screen.
var _beacon: LanBeacon
## The host lobby's box for the code (or, without the field radio, the addresses).
var _host_box: VBoxContainer
## Join by code: the ticked steps under the lamp.
var _steps: VBoxContainer
## Join: the games heard on the network.
var _lan_list: VBoxContainer
## The map editor, kept while a test drive runs so it comes back as it was.
var _editor: MapEditor
var _editor_return := false
## The launcher (every windowed start), and the window CONFIGURE opens the settings in.
var _launcher: Launcher
var _config_window: Window
## The settings over a match (the pause menu's CONFIGURE): a page in the game window itself, above the pause menu.
var _settings_page: SettingsPage
## Where menu screens go: the main window's layer, or the CONFIGURE window while it is open.
var _ui_host: Node


func _ready() -> void:
	name = "Main"
	# Physics interpolation (project setting) draws things that move 60 times a second (vehicles, rounds, troops,
	# drones, turret heads: `Game` turns it on for those) between ticks, so they glide on screens above 60 Hz.
	# Everything else (menus, the title flyover, tweened effects) moves every frame and keeps it off.
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for a in OS.get_cmdline_user_args():
		var parts := a.trim_prefix("--").split("=", true, 1)
		_args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	if _args.has("prepare"):
		_ui.free()  # never shown: no window, no game
		get_tree().quit(Prepare.run(_args.get("game", "")))
		return
	var f := FileAccess.open("res://data/maps.json", FileAccess.READ)
	if f == null:
		push_error("Missing res://data/maps.json — it is part of the repository; restore it from git.")
		return
	_maps = JSON.parse_string(f.get_as_text())["maps"]
	Achievements.backfill()
	RecompAchievements.start(self)
	_maps.sort_custom(func(a, b): return [a["playerMode"], int(a["level"]), a["name"]] < [b["playerMode"], int(b["level"]), b["name"]])
	_ui.layer = 10
	add_child(_ui)
	_ui_host = _ui
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	# Both computers check each other's version before anything else (`OnlineMatch`).
	var sm := multiplayer as SceneMultiplayer
	sm.auth_callback = _on_auth
	sm.auth_timeout = AUTH_SEC
	sm.peer_authenticating.connect(func(id: int) -> void: sm.send_auth(id, OnlineMatch.hello()))
	sm.peer_authentication_failed.connect(_on_auth_failed)
	multiplayer.connected_to_server.connect(func() -> void: _set_status("Connected. Waiting for the host to start…", Kit.GREEN_OK))
	multiplayer.connection_failed.connect(func() -> void: _set_status("Could not connect.", LAMP_RED); _close_peer())
	multiplayer.server_disconnected.connect(func() -> void: _back_to_menu("The host left the game."))

	Progress.unlock_all = _args.has("unlock-all") or (OS.is_debug_build() and bool(Progress.setting("unlock_all", false)))
	var mode_arg: String = _args.get("mode", "solo" if _args.has("map") else "")
	if _wants_launcher(mode_arg):
		_show_launcher()
		if _args.has("shot"):
			_screenshot_later()
		return
	_maps = _available_maps()
	if _args.has("level"):
		_level = int(_args["level"])
	if _args.has("scenery"):
		Scenery.forced = _args["scenery"]
	if _args.has("camera"):
		FollowCamera.forced = FollowCamera.STYLE_ORIGINAL if _args["camera"] == "original" else FollowCamera.STYLE_OPEN_FIRE
	if _args.has("cycle") or _args.has("time") or _args.has("day-length"):
		Daylight.forced = Daylight.CYCLE
		Daylight.held = float(_args["time"]) if _args.has("time") else -1.0
		Daylight.day_seconds = float(_args.get("day-length", Daylight.DAY_SECONDS))
	# Saved screen settings (screenshot runs keep the default 1280×720 window).
	if not _args.has("shot"):
		Display.apply(get_tree().root)
	if _args.has("gallery"):
		var g := Gallery.new()
		g.page = _args["gallery"] if _args["gallery"] in ["vehicles", "closeup"] else "props"
		add_child(g)
	elif _args.get("screen", "") == "achievements":
		_show_high_scores("achievements")
	elif _args.get("screen", "") == "highscores":
		_show_high_scores()
	elif _args.get("screen", "") == "maps":
		_choose_map(Game.Mode.SOLO)
	elif _args.get("screen", "") == "hotseatmaps":
		_choose_map(Game.Mode.HOTSEAT)
	elif _args.get("screen", "").ends_with("setup"):
		_setup_match({"solosetup": Game.Mode.SOLO, "hotseatsetup": Game.Mode.HOTSEAT, "cpusetup": Game.Mode.VS_CPU, "hostsetup": Game.Mode.HOST}.get(_args["screen"], Game.Mode.SOLO))
	elif _args.get("screen", "") == "newgame":
		_show_new_game()
	elif _args.get("screen", "") == "cpumaps":
		_choose_map(Game.Mode.VS_CPU)
	elif _args.get("screen", "") == "controls":
		_show_settings("controls")
	elif _args.get("screen", "") == "editor":
		_show_editor()
		if _args.has("editor-map"):
			_editor.load_file(_args["editor-map"])
	elif _args.get("screen", "") == "online":
		_show_online()
	elif _args.get("screen", "") == "join":
		_show_join()
	elif _args.get("screen", "") == "settings":
		_show_settings()
	elif _args.get("screen", "") == "display":
		_show_settings("screen")
	elif _args.get("screen", "") == "credits":
		_show_credits()
	elif _args.get("screen", "") == "intro":
		_show_intro()
	elif mode_arg == "":
		_show_title()
	else:
		_mode = {"solo": Game.Mode.SOLO, "hotseat": Game.Mode.HOTSEAT, "cpu": Game.Mode.VS_CPU, "host": Game.Mode.HOST, "join": Game.Mode.CLIENT}.get(mode_arg, Game.Mode.SOLO)
		var entry := _map_by_id(_args.get("map", ""))
		match _mode:
			Game.Mode.CLIENT:
				if _args.has("code"):
					_show_join()
					_join_code(_args["code"])
				else:
					_join(_args.get("ip", "127.0.0.1"))
			Game.Mode.HOST:
				_host(entry)
			_:
				_start(entry, _mode)
	if _args.has("shot"):
		_screenshot_later()
	if _args.has("fps"):
		_measure_fps()


## The map-list entry for `id`; an unknown id gives the first map, or {} when `strict`.
func _map_by_id(id: String, strict: bool = false) -> Dictionary:
	if id.begins_with(CUSTOM_PREFIX):
		for e in _custom_entries("2player") + _custom_entries("1player"):
			if e["id"] == id:
				return e
	if id.begins_with(RANDOM_PREFIX):
		# "random:[solo]<seed>[:<option word>…]"
		var parts := id.trim_prefix(RANDOM_PREFIX).split(":")
		var solo := parts[0].begins_with(RANDOM_SOLO)
		return _random_entry(int(parts[0].trim_prefix(RANDOM_SOLO)), "1player" if solo else "2player", MapGenerator.options_from(parts.slice(1)))
	for m in _maps:
		if m["id"] == id:
			return m
	return {} if strict or _maps.is_empty() else _maps[0]


# ── launcher ──────────────────────────────────────────────────────────────────


## The launcher opens on every start with a window, unless the command line goes somewhere directly (a screen, a match,
## the gallery). `--game`, Recomp Launcher's `--play` and `--screen=launcher` always open it; so does a direct start
## without the game files, which couldn't run.
func _wants_launcher(mode_arg: String) -> bool:
	if _args.has("game") or _args.has("play") or _args.get("screen", "") == "launcher":
		return true
	var direct := mode_arg != "" or _args.has("gallery") or _args.has("screen")
	if direct:
		return not GamePaths.has_media() and DisplayServer.get_name() != "headless"
	return DisplayServer.get_name() != "headless"


func _show_launcher() -> void:
	Display.hold = true
	# CONFIGURE's settings open in a window of their own, like the 1996 setup program (embedding back on at PLAY).
	get_tree().root.gui_embed_subwindows = false
	_launcher_window(true)
	_launcher = Launcher.new()
	_launcher.recomp_path = _args.get("game", "")
	_launcher.recomp_play = _args.has("play")
	_launcher.play.connect(_on_launcher_play)
	_launcher.configure.connect(_open_configure)
	_launcher.quit.connect(func() -> void: get_tree().quit())
	_ui.add_child(_launcher)


## PLAY: close the launcher, grow the window to the saved screen settings, play the intro and open the title menu.
func _on_launcher_play() -> void:
	_close_configure()
	if _launcher:
		_launcher.queue_free()
		_launcher = null
	Display.hold = false
	get_tree().root.gui_embed_subwindows = true
	_launcher_window(false)
	_maps = _available_maps()
	if Intro.wanted():
		_show_intro()
	else:
		_show_title()


## The original's logos and title film, then the title menu.
func _show_intro() -> void:
	var intro := Intro.new()
	intro.finished.connect(_show_title)
	add_child(intro)


## The launcher's small portrait window (its logical size times the screen scale), or back to the game's window.
func _launcher_window(on: bool) -> void:
	var root := get_tree().root
	root.content_scale_size = Launcher.SIZE if on else Vector2i(1280, 720)
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP if on else Window.CONTENT_SCALE_ASPECT_EXPAND
	if DisplayServer.get_name() == "headless":
		root.size = Launcher.SIZE if on else Vector2i(1280, 720)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, on)
	if not on:
		Display.apply(root)
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var size := Vector2(Launcher.SIZE) * _screen_scale()
	size *= minf(1.0, usable.size.y * 0.9 / size.y)
	DisplayServer.window_set_size(Vector2i(size))
	DisplayServer.window_set_position(usable.position + (usable.size - Vector2i(size)) / 2)


## Points to pixels: the screen's scale on macOS and Linux (Wayland), the DPI over 96 on Windows.
static func _screen_scale() -> float:
	if OS.get_name() == "Windows":
		return maxf(1.0, DisplayServer.screen_get_dpi() / 96.0)
	return maxf(1.0, DisplayServer.screen_get_scale())


## The maps whose files are there: a copy of the CD may lack one the list knows (the list comes from the web remake).
func _available_maps() -> Array:
	var all: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))["maps"]
	all.sort_custom(func(a, b): return [a["playerMode"], int(a["level"]), a["name"]] < [b["playerMode"], int(b["level"]), b["name"]])
	return all.filter(func(m: Dictionary) -> bool: return FileAccess.file_exists(GamePaths.map_file(str(m["path"]))))


## CONFIGURE: from the launcher, the settings screen in a window of its own; closing it (or Close) goes back to the
## launcher. Over a match (the pause menu's CONFIGURE) they are a page in the game window instead (`_open_settings_page`):
## a window sized to the screen spilled past a smaller game window, and floated oddly over a fullscreen one.
func _open_configure() -> void:
	if is_instance_valid(_game):
		_open_settings_page()
		return
	if is_instance_valid(_config_window):
		_config_window.grab_focus()
		return
	_config_window = Window.new()
	# Over a paused match too (the pause menu's CONFIGURE): keep it working while the tree is paused.
	_config_window.process_mode = Node.PROCESS_MODE_ALWAYS
	_config_window.title = "Open Fire — Configure"
	var base := Vector2i(1100, 680)
	_config_window.content_scale_size = base
	_config_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	_config_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_config_window.min_size = base / 2
	_config_window.close_requested.connect(_close_configure)
	_config_window.window_input.connect(_on_config_input)
	add_child(_config_window)
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var size := Vector2(base) * _screen_scale()
	size *= minf(1.0, minf(usable.size.x * 0.9 / size.x, usable.size.y * 0.9 / size.y))
	_config_window.size = Vector2i(size)
	_config_window.position = usable.position + (usable.size - Vector2i(size)) / 2
	_ui_host = _config_window
	_settings_back = _close_configure
	_settings_back_label = "Close"
	_show_settings()
	_config_window.show()


func _close_configure() -> void:
	_capture = {}
	if is_instance_valid(_config_window):
		_config_window.queue_free()
	_config_window = null
	_screen = null
	_ui_host = _ui
	_settings_back = Callable()
	_settings_back_label = ""


## The settings over a match, as a page of the game window on the bunker wall (no title flyover, no menu music): the
## same screen as from the title. It stays live while the match is paused; the pause menu hides meanwhile and comes back
## when Back or Esc closes the page.
func _open_settings_page() -> void:
	if is_instance_valid(_settings_page):
		return
	_settings_page = SettingsPage.new()
	_settings_page.on_input = _on_settings_page_input
	add_child(_settings_page)  # after the match, so it sees keys before the pause menu does
	var pause := _game.pause_menu()
	if pause:
		pause.visible = false
	_ui_host = _settings_page
	_settings_back = _close_settings_page
	_settings_back_label = ""
	_settings_back_where = "to the paused match"
	_show_settings()


func _close_settings_page() -> void:
	_capture = {}
	Progress.flush()
	if is_instance_valid(_settings_page):
		_settings_page.queue_free()
	_settings_page = null
	_screen = null
	_ui_host = _ui
	_settings_back = Callable()
	_settings_back_where = ""
	var pause := _game.pause_menu() if is_instance_valid(_game) else null
	if pause:
		pause.visible = true
		pause.plates[1].grab_focus()  # back on CONFIGURE


## Keys on the settings page over a match: Esc goes back to the pause menu; the rest (F11, key rebinding) as in the
## main window, whose own key handling sleeps while the match is paused.
func _on_settings_page_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_ESCAPE and _capture.is_empty():
		get_viewport().set_input_as_handled()
		_close_settings_page.call_deferred()
		return
	_input(event)


## The layer the settings page lives on: above the pause menu (layer 20), awake while the match is paused.
class SettingsPage:
	extends CanvasLayer

	var on_input: Callable

	func _init() -> void:
		layer = 30
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(event: InputEvent) -> void:
		if on_input.is_valid():
			on_input.call(event)


## Keys in the CONFIGURE window (Esc, F11, key rebinding) go through the same handler as the main window's.
func _on_config_input(event: InputEvent) -> void:
	# Esc closes the window (also over a paused match, where the main window's Esc handling is off).
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_ESCAPE and _capture.is_empty():
		_config_window.set_input_as_handled()
		_close_configure.call_deferred()
		return
	_input(event)


# ── screens ───────────────────────────────────────────────────────────────────
# The 1996 kit (`art/ui-mockups/`, `Kit`, `MenuParts`): steel plates along the bottom, bunker windows on a gunmetal
# wall, camo side panels for the Player Selector. Laid out at 1280×720; the window scales them.


func _clear_screen() -> void:
	Progress.flush()  # a name typed on the screen being left
	_detach_editor()
	if _screen:
		_screen.queue_free()
	_screen = Control.new()
	_screen.theme = UiTheme.theme()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_host.add_child(_screen)
	_status = null
	_status_lamp = null


## A menu screen's base. Title and New game show the live flyover; the other screens stand on the bunker wall, with
## camo panels `camo` px wide left and right. Behind the wall the flyover (and the title music) runs on, hidden, so
## the title comes straight back. The CONFIGURE window has the wall only.
func _menu_screen(camo: float = 0.0, flyover: bool = false) -> void:
	var main_window := _ui_host == _ui
	if main_window:
		_ensure_backdrop()
		_backdrop.visible = flyover
	_clear_screen()
	if not (flyover and main_window):
		_screen.add_child(Kit.backdrop(camo))


## The steel sheet of plates along the bottom of a menu screen.
func _plate_bar() -> PlateBar:
	var bar := PlateBar.new()
	_screen.add_child(bar)
	return bar


## A plate on `bar`; `hint` is "Title · what it does" for the strip under it, `hotkey` the underlined letter.
func _plate(bar: PlateBar, text: String, action: Callable, hint: String, hotkey: int = 0) -> SteelPlate:
	var p := bar.add(text, action, hint, 20)
	p.hotkey = hotkey
	MenuParts.named(p, text)
	return p


## A bunker window between the tab row and the plate bar (or from `top`), the full width less the side margins.
func _bunker(tab: String, top: float = MenuParts.TOP) -> Bunker:
	var b := Bunker.new(tab)
	MenuParts.inset(b, MenuParts.SIDE, top, MenuParts.SIDE, MenuParts.BOTTOM)
	_screen.add_child(b)
	return b


## Messages ("The host left the game.") on a line just above the plate bar.
func _status_line() -> Label:
	var l := MenuParts.line("", 18, MenuParts.ALERT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	MenuParts.anchor(l, 0, 1, 1, 1, MenuParts.SIDE, -Kit.BAR_H - 44, -MenuParts.SIDE, -Kit.BAR_H - 10)
	_screen.add_child(l)
	return l


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## After a rebuild (a colour picked, a key rebound, another level), the control tagged with this focus key (meta
## "focus_key") gets the focus back, so keyboard and pad keep their place.
var _focus_after := ""


## Focus `fallback`, or the control `_focus_after` names when the screen has it.
func _focus(fallback: Control) -> void:
	var hit: Control = _tagged(_screen, _focus_after) if _focus_after != "" else null
	_focus_after = ""
	var target: Control = hit if hit else fallback
	if target:
		target.grab_focus.call_deferred()


func _tagged(from: Node, key: String) -> Control:
	if from is Control and str(from.get_meta("focus_key", "")) == key and (from as Control).focus_mode != Control.FOCUS_NONE:
		return from
	for c in from.get_children():
		var hit := _tagged(c, key)
		if hit:
			return hit
	return null


## ↑ ↓ and the page keys on `on` (a plate holding the focus) scroll `bar`, for keyboard and pad.
func _scroll_keys(e: InputEvent, bar: ScrollBar, on: Control) -> void:
	var steps := {"ui_up": -60.0, "ui_down": 60.0, "ui_page_up": -bar.page, "ui_page_down": bar.page}
	for action: String in steps:
		if e.is_action_pressed(action, true):
			bar.value += steps[action]
			on.accept_event()


func _exit_tree() -> void:
	Audio.finish_warm_up()
	Progress.flush()
	if _backdrop and not _backdrop.is_inside_tree():
		_backdrop.free()  # parked: nothing else would free it


func _ensure_backdrop() -> void:
	if _menu_audio == null:
		# Title music: the original's drum roll (DRUMS.WAV), then Dies Irae over the menus; gone with the flyover.
		_menu_audio = Audio.new()
		_menu_audio.name = "MenuAudio"
		add_child(_menu_audio)
		_menu_audio.music("pool")
		_menu_audio.once("drums")
		Audio.warm_up()  # read every sound and track while the menus show, so the match never waits on a file
	if _backdrop and (not _backdrop.is_inside_tree() or _backdrop_scenery != Scenery.wanted()):
		# Kept through the match or the editor (`_park_backdrop`): back in, unless the team colours or the scenery
		# changed since (the scenery can change while it shows, in Configure).
		if _backdrop_palette == TeamPalette.chosen() and _backdrop_scenery == Scenery.wanted():
			add_child(_backdrop)
			_backdrop_cam.current = true
		else:
			_backdrop.free()
			_backdrop = null
			_backdrop_cam = null
			_title_heli = null
	if _backdrop:
		return
	_backdrop = Node3D.new()
	_backdrop.name = "Backdrop"
	add_child(_backdrop)
	_backdrop_palette = TeamPalette.chosen()
	Scenery.use(Scenery.wanted())
	_backdrop_scenery = Scenery.in_use()
	if not ShaderWarmup.done and DisplayServer.get_name() != "headless":
		ShaderWarmup.done = true
		_backdrop.add_child(ShaderWarmup.new())  # build the match's shaders while the menus show
	if _title_map == null:
		_title_map = RfmMap.load_path(TITLE_MAP) if FileAccess.file_exists(TITLE_MAP) else null
	if _title_map == null:
		_title_map = MapGenerator.generate(TITLE_SEED, 2)
	var w := MapWorld.new()
	w.load_rfm(_title_map)
	var tv := TerrainView.new()
	_backdrop.add_child(tv)
	tv.build(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Scenery.color("sky")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Scenery.color("ambient")
	env.environment.ambient_light_energy = Scenery.number("ambient_energy")
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Scenery.color("haze")
	env.environment.fog_density = 0.0012
	env.environment.fog_sky_affect = 0.0
	_backdrop.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(Scenery.number("sun_pitch") + 15.0), deg_to_rad(-35), 0)  # lower than a match's
	sun.light_energy = Scenery.number("sun_energy")
	sun.light_color = Scenery.color("title_sun")
	sun.shadow_enabled = true
	sun.light_angular_distance = 2.5  # soft, diffused shadow edges like the reference renders
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 160.0
	_backdrop.add_child(sun)
	_backdrop_cam = Camera3D.new()
	_backdrop_cam.fov = 40
	_backdrop.add_child(_backdrop_cam)
	_backdrop_cam.current = true
	if Scenery.number("snowfall") > 0.0:
		_backdrop.add_child(Snowfall.over(_backdrop_cam))
	# The turret heads, holding fire as in a ceasefire (`Turrets.truce`): nothing shoots on the title screen.
	var turrets := Turrets.new()
	turrets.name = "Turrets"
	turrets.truce = true
	_backdrop.add_child(turrets)
	turrets.setup(w, null)
	_place_title_squad(w)


## A squad parked on the title map for the flyover to circle: the four vehicles in player 1 brown, facing outward, with the
## helicopter hovering, on open sand near the camera focus.
func _place_title_squad(w: MapWorld) -> void:
	var focus := TITLE_FOCUS
	var spots: Array[Vector2] = []
	for r in range(2, 30):
		for a in 24:
			var p := focus + Vector2(cos(TAU * a / 24.0), sin(TAU * a / 24.0)) * r
			var c := w.cell_at(p.x, p.y)
			if w.solid_class(c.x, c.y) == "" and w.water_level(p.x, p.y) == 0 and w.tile_info(c.x, c.y).get("item") == null:
				var free := true
				for q in spots:
					if q.distance_to(p) < 6.0:
						free = false
				if free:
					spots.append(p)
			if spots.size() >= 4:
				break
		if spots.size() >= 4:
			break
	var kinds := ["tank", "asv", "jeep", "helicopter"]
	for i in spots.size():
		var v := Models.vehicle(kinds[i], 0)
		Models.park(v)
		var p: Vector2 = spots[i]
		v.position = MapWorld.to_3d(p.x, p.y, 6.0 if kinds[i] == "helicopter" else 0.0)
		v.rotation.y = -atan2(p.x - focus.x, p.y - focus.y) + PI
		_backdrop.add_child(v)
		if kinds[i] == "helicopter":
			_title_heli = v


var _title_heli: Node3D


func _process(dt: float) -> void:
	if _backdrop_cam and _backdrop_cam.is_inside_tree():
		_orbit += dt * 0.05
		if is_instance_valid(_title_heli):
			var r := _title_heli.get_node_or_null("Rotor") as Node3D
			if r:
				r.rotate_y(dt * 25.0)
			_title_heli.position.y = 6.0 + sin(_orbit * 20.0) * 0.3
		var focus := MapWorld.to_3d(TITLE_FOCUS.x, TITLE_FOCUS.y)
		_backdrop_cam.position = focus + Vector3(sin(_orbit) * 30, 15, cos(_orbit) * 30)
		# Aim left of the squad so it sits right of centre, clear of the logo top left.
		var to_focus := (focus - _backdrop_cam.position) * Vector3(1, 0, 1)
		var left := Vector3(to_focus.z, 0, -to_focus.x).normalized()
		_backdrop_cam.look_at(focus + left * 9.0, Vector3.UP)


## A match or the editor takes the screen: the title music stops, and the flyover leaves the tree but is kept, so the
## menus come back without building it again (it took nearly half a second). Out of the tree it neither draws nor runs.
func _park_backdrop() -> void:
	if _menu_audio:
		_menu_audio.queue_free()
		_menu_audio = null
	if _backdrop and _backdrop.is_inside_tree():
		remove_child(_backdrop)


## Title: the live flyover, the logo top left, Credits as a small chip top right, and the menu as the original's grey
## bottom strip ("PRESS 'F2' TO BEGIN") turned into a steel sheet of plates: New game, Hall of fame, Map editor,
## Configure, Quit.
func _show_title() -> void:
	_settings_back = Callable()
	_front_menu(false)


## New game, on the same strip over the flyover: Training (single player), Tournament (two players on one machine, or
## you against the computer) and Online.
func _show_new_game() -> void:
	_front_menu(true)


func _front_menu(new_game: bool) -> void:
	_menu_screen(0.0, true)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/logo.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.position = Vector2(40, 26)
	logo.size = Vector2(240, 155)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(logo)
	var bar := _plate_bar()
	if new_game:
		_plate(bar, "Training", func() -> void: _setup_match(Game.Mode.SOLO), "Training · you alone against the island's defences, level by level")
		_plate(bar, "Tournament", func() -> void: _setup_match(_local_mode()), "Tournament · two players on one machine, or you against the computer", 1)
		_plate(bar, "Online", _show_online, "Online · host a game, or join one over the network", 1)
		_plate(bar, "Back", _show_title, "Back · to the title")
		_screen.set_meta("back", _show_title)  # Esc
	else:
		_plate(bar, "New game", _show_new_game, "New game · training, tournament or online").primary = true
		_plate(bar, "Hall of fame", _show_high_scores, "Hall of fame · best times, the online board and your medals")
		_plate(bar, "Map editor", _show_editor, "Map editor · draw your own island")
		_plate(bar, "Configure", _show_settings, "Configure · controls, screen and sound")
		_plate(bar, "Quit", func() -> void: get_tree().quit(), "Quit · back to the desktop")
		bar.set_corner("v" + Updater.current_version())
		var credits := Chip.new("Credits", 14)
		credits.toggle_mode = false
		MenuParts.named(credits, "Credits")
		credits.pressed.connect(_show_credits)
		MenuParts.anchor(credits, 1, 0, 1, 0, -130, 24, -26, 58)
		_screen.add_child(credits)
	_status = _status_line()
	_focus(bar.plates[0])


## About (the original's "About Return Fire"; the title's Credits chip): the 1995 team, then this remake's fonts and
## the Godot Engine licence (`Credits.bbcode()`). ↑ ↓ and the page keys on Back scroll the text, for keyboard and pad.
func _show_credits() -> void:
	_menu_screen()
	var b := _bunker("About", 30)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.focus_mode = Control.FOCUS_NONE
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.add_theme_color_override("default_color", Kit.TEXT)
	text.add_theme_font_size_override("normal_font_size", 17)
	text.add_theme_font_override("bold_font", Kit.heading_font())
	text.add_theme_constant_override("line_separation", 3)
	text.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	text.text = Credits.bbcode()
	b.content.add_child(text)
	var bar := _plate_bar()
	var back := _plate(bar, "Back", _show_title, "Credits · ↑ ↓ scroll")
	back.gui_input.connect(func(e: InputEvent) -> void: _scroll_keys(e, text.get_v_scroll_bar(), back))
	_screen.set_meta("back", _show_title)  # Esc
	_focus(back)


## Settings opened from the match setup go back there (else to the title).
var _settings_back := Callable()
## The back plate's word when `_settings_back` is set ("" = "Back", to the Player Selector).
var _settings_back_label := ""
## Where that plate goes, for the strip under it ("" = the launcher or the Player Selector, by the label).
var _settings_back_where := ""

const MODE_TITLES := {Game.Mode.SOLO: "Training", Game.Mode.HOTSEAT: "Tournament", Game.Mode.VS_CPU: "Tournament", Game.Mode.HOST: "Online"}


## Tournament is hotseat or versus computer, by the saved player 2 choice (0 player, 1 computer).
func _local_mode() -> int:
	return Game.Mode.VS_CPU if int(Progress.setting("local_opponent", 0)) == 1 else Game.Mode.HOTSEAT


## The Player Selector before the Level Selector. Training (and hosting online): one bunker between wide camo panels,
## like the one-player console frame, with your banner, name, team colour and keys. Tournament: a bunker per team side
## by side, like the two-player console (the second side a player or the computer, with its skill). Hosting and
## Tournament add the ceasefire on a steel strip underneath. Choices are saved, so the next match starts here ready to
## go: Choose map.
func _setup_match(mode: int) -> void:
	_mode = mode
	TeamPalette.use(TeamPalette.saved())
	var local := mode == Game.Mode.HOTSEAT or mode == Game.Mode.VS_CPU
	var host := mode == Game.Mode.HOST
	var back_to: Callable = _show_online if host else _show_new_game
	_menu_screen(70.0 if local else 250.0)
	_screen.set_meta("back", back_to)  # Esc
	var first_field: LineEdit
	if local:
		for slot in 2:
			var b := Bunker.new(TeamPalette.team_name(slot))
			if slot == 0:
				MenuParts.anchor(b, 0, 0, 0.5, 1, 86, 30, -9, -220)
			else:
				MenuParts.anchor(b, 0.5, 0, 1, 1, 9, 30, -86, -220)
			_screen.add_child(b)
			var f := _team_column(b.content, slot, mode)
			if first_field == null:
				first_field = f
		_ceasefire_strip(MenuParts.anchor(MenuParts.SteelPanel.new(), 0, 1, 1, 1, 86, -208, -86, -138))
	else:
		var b := Bunker.new("Player selector · " + MODE_TITLES[mode])
		MenuParts.anchor(b, 0.5, 0, 0.5, 1, -370, 34, 370, -220.0 if host else -126.0)
		_screen.add_child(b)
		var cols := HBoxContainer.new()
		cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cols.add_theme_constant_override("separation", 26)
		b.content.add_child(cols)
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(left)
		first_field = _team_column(left, 0, mode)
		var right := VBoxContainer.new()
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right.add_theme_constant_override("separation", 0)
		cols.add_child(right)
		_keys_table(right)
		if host:
			_ceasefire_strip(MenuParts.anchor(MenuParts.SteelPanel.new(), 0.5, 1, 0.5, 1, -370, -208, 370, -138), true)
	var bar := _plate_bar()
	_plate(bar, "Back", back_to, "Back · to online" if host else "Back · to new game")
	_plate(bar, "Controls", func() -> void:
		_settings_back = func() -> void: _setup_match(mode)
		_show_settings("controls"), "Controls · change the keys", 1)
	var go := _plate(bar, "Choose map", func() -> void: _choose_map(mode), "Choose map · on to the level selector", 7)
	go.primary = true
	if first_field:
		first_field.text_submitted.connect(func(_t: String) -> void: go.grab_focus())
	_focus(go)


## One side in the Player Selector: its banner, heading, name (none for the computer), who plays the second side and
## the computer's skill, and the team colour. Returns the name field (null for the computer).
func _team_column(parent: VBoxContainer, slot: int, mode: int) -> LineEdit:
	var local := mode == Game.Mode.HOTSEAT or mode == Game.Mode.VS_CPU
	var cpu := slot == 1 and mode == Game.Mode.VS_CPU
	parent.add_theme_constant_override("separation", 8)
	parent.add_child(MenuParts.banner(slot, Vector2(270, 120) if local else Vector2(330, 146), not local))
	var title := TeamPalette.team_name(slot)
	if not local:
		title += " · you"
	elif cpu:
		title += " · computer"
	parent.add_child(Kit.heading(title, 24))
	var name_edit: LineEdit
	if not cpu:
		name_edit = MenuParts.field(Progress.player_name(slot), ("Player %d" % (slot + 1)) if local else "Your name")
		name_edit.max_length = 16
		name_edit.set_meta("focus_key", "name:%d" % slot)
		name_edit.text_changed.connect(func(t: String) -> void: Progress.set_player_name(slot, t, false))
		parent.add_child(name_edit)
	if slot == 1:
		# Who plays the second side: a second player on this machine or the computer.
		var by := 1 if cpu else 0
		parent.add_child(MenuParts.caption("Played by"))
		parent.add_child(MenuParts.chips(["Player", "Computer"], by, func(i: int) -> void:
			if i == by:
				return
			Progress.set_setting("local_opponent", i)
			_focus_after = "by:%d" % i
			_setup_match(_local_mode()), 16, "by"))
		if cpu:
			parent.add_child(MenuParts.caption("Skill"))
			var skill := MenuParts.chips(AI_LEVELS, clampi(int(Progress.setting("ai_difficulty", 1)), 0, AI_LEVELS.size() - 1),
				func(i: int) -> void: Progress.set_setting("ai_difficulty", i))
			for c in skill.get_children():
				(c as Control).tooltip_text = "Skill changes the computer's aim, reactions and how often it attacks."
			parent.add_child(skill)
	parent.add_child(MenuParts.caption("Team colour"))
	parent.add_child(_swatches(slot))
	if local and not cpu:
		parent.add_child(Kit.text("Keys: %s · %s" % [_keys_line(slot, ["forward", "left", "back", "right"]), _keys_line(slot, ["primary", "secondary", "tertiary"])], 14, Kit.TEXT_DIM))
	return name_edit


## `slot`'s keys for `actions` in a short line: "W A S D", "Num 8 4 5 6".
func _keys_line(slot: int, actions: Array) -> String:
	var names: Array = actions.map(func(a: String) -> String: return _key_name(Bindings.main_key(slot, a)))
	if names.all(func(n: String) -> bool: return n.begins_with("Num ")):
		return "Num " + " ".join(names.map(func(n: String) -> String: return n.trim_prefix("Num ")))
	return " ".join(names)


## The team colour as a row of swatches. Taking the other side's colour swaps the two (`TeamPalette.save`); the
## screen is rebuilt so both banners show it.
func _swatches(slot: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	var picked: int = TeamPalette.saved()[slot]
	for i in TeamPalette.PRESETS.size():
		var preset: Dictionary = TeamPalette.PRESETS[i]
		var c := Chip.new("", 16)
		c.swatch = (preset["paint"] as Color).lightened(0.15)
		c.custom_minimum_size = Vector2(34, 36)
		c.button_group = group
		c.button_pressed = i == picked
		c.tooltip_text = str(preset["name"])
		MenuParts.named(c, str(preset["name"]))
		c.set_meta("focus_key", "colour:%d:%d" % [slot, i])
		c.pressed.connect(func() -> void:
			if i == TeamPalette.saved()[slot]:
				return
			TeamPalette.save(slot, i)
			_focus_after = "colour:%d:%d" % [slot, i]
			_setup_match(_mode))
		row.add_child(c)
	return row


## Player 1's keys as keycaps (Training, hosting).
func _keys_table(parent: VBoxContainer) -> void:
	parent.add_child(Kit.heading("Controls", 24))
	parent.add_child(_gap(6))
	var ratios := [1.0, 2.0]
	parent.add_child(MenuParts.table_row(["Action", "Keys"], ratios, true))
	for item in [["Drive", ["forward", "left", "back", "right"]], ["Turret", ["turret_left", "turret_right"]],
			["Primary fire", ["primary"]], ["Secondary", ["secondary"]], ["Third action", ["tertiary"]]]:
		var names: Array = (item[1] as Array).map(func(a: String) -> String: return _key_name(Bindings.main_key(0, a)))
		parent.add_child(MenuParts.table_row([MenuParts.line(str(item[0]), 17), MenuParts.keycaps(names)], ratios, false, 5))
	parent.add_child(_gap(8))
	parent.add_child(Kit.text("Alone you can also use the arrows and Space / Shift / Ctrl. Pads work too: left stick drives, right stick aims, A / B / X fire.", 14, Kit.TEXT_DIM))


## The ceasefire choice on a steel strip (Tournament and hosting): minutes neither side can hurt the other. A `narrow`
## strip keeps the explanation for its tooltip.
func _ceasefire_strip(strip: Control, narrow: bool = false) -> void:
	_screen.add_child(strip)
	var row := HBoxContainer.new()
	MenuParts.inset(row, 18, 0, 18, 0)
	row.add_theme_constant_override("separation", 16)
	strip.add_child(row)
	row.add_child(MenuParts.line("CEASEFIRE", 20, Kit.HINT_TEXT, MenuParts.caps_font(2)))
	var names: Array = CEASEFIRE_MIN.map(func(m: int) -> String: return "Off" if m == 0 else "%d min" % m)
	var choice := MenuParts.chips(names, maxi(0, CEASEFIRE_MIN.find(int(Progress.setting("ceasefire_min", 0)))),
		func(i: int) -> void: Progress.set_setting("ceasefire_min", CEASEFIRE_MIN[i]), 16, "ceasefire")
	choice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(choice)
	var why := "No harm across sides until it ends: time to lay mines and move your flag."
	if narrow:
		strip.tooltip_text = why
		return
	var l := Kit.text(why, 14, Kit.HINT_SOFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)


## Short key label for the setup screen: "Num 8", "Num −" instead of "Kp 8", "Kp Subtract".
static func _key_name(key: int) -> String:
	var n := OS.get_keycode_string(key)
	for pair in [["Kp Subtract", "Num −"], ["Kp Add", "Num +"], ["Kp Multiply", "Num ×"], ["Kp Divide", "Num ÷"], ["Kp Enter", "Num Enter"], ["Kp Period", "Num ."], ["Kp ", "Num "]]:
		n = n.replace(pair[0], pair[1])
	return n


## A generated map as a map-list entry. Its id says everything that makes it: the seed, "solo" before it for a
## one-player map (the player's bunker and the enemy's flag), and after it a word for each option that isn't the usual
## ("random:12", "random:solo12", "random:12:large:atoll:heavy"; `MapGenerator.option_words`). `kind` is what the
## generator made of it ("large atoll, 12 bases").
const RANDOM_SOLO := "solo"


func _random_entry(seed_value: int, player_mode: String, options: Dictionary = {}) -> Dictionary:
	var solo := player_mode == "1player"
	var id := RANDOM_PREFIX + (RANDOM_SOLO if solo else "") + str(seed_value)
	for word in MapGenerator.option_words(options):
		id += ":" + word
	if _random_maps.has(id):
		return _random_maps[id]
	var made := MapGenerator.make(seed_value, 1 if solo else 2, options)
	var e := {"id": id, "name": "Random map %d" % seed_value, "playerMode": player_mode, "level": RANDOM_LEVEL,
		"path": "", "rfm": made.map if made else null, "kind": made.describe() if made else ""}
	_random_maps = {id: e}  # keep only the latest
	return e


## The player's picks on the ★ Random tab, kept with the settings: the map (a size and a shape, −1 for any, and how
## heavily defended) and the match's rules (each side's fleet, and whether it has helicopters). A pair that doesn't
## fit (a small map has no room for a neck or a bend) lets go of the size.
static func _random_options() -> Dictionary:
	var o := {"size": clampi(int(Progress.setting("random_size", -1)), -1, MapGenerator.Size.LARGE),
		"shape": clampi(int(Progress.setting("random_shape", -1)), -1, MapGenerator.Shape.ATOLL),
		"defences": clampi(int(Progress.setting("random_defences", MapGenerator.Defences.NORMAL)), 0, MapGenerator.Defences.HEAVY),
		"fleet": clampi(int(Progress.setting("random_fleet", MapGenerator.Fleet.STANDARD)), 0, MapGenerator.Fleet.LARGE),
		"helicopters": bool(Progress.setting("random_helicopters", true))}
	if not MapGenerator.fits(o["size"], o["shape"]):
		o["size"] = -1
	return o


## Maps saved from the editor for this player mode, as map-list entries (loaded now, sorted by name).
func _custom_entries(player_mode: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(MapEditor.user_dir())
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.to_lower().ends_with(".rfm"):
			continue
		var m := RfmMap.load_path(MapEditor.user_dir().path_join(file))
		if m == null or ("2player" if m.multiplayer else "1player") != player_mode:
			continue
		var title := m.map_name if m.map_name.strip_edges() != "" else file.get_basename()
		var id := CUSTOM_PREFIX + file
		# Reuse the entry already picked, so the selection survives a rebuild of the list.
		if _selected.get("id", "") == id:
			out.append(_selected)
			continue
		out.append({"id": id, "name": title, "playerMode": player_mode, "level": CUSTOM_LEVEL, "path": "", "rfm": m})
	out.sort_custom(func(a, b): return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return out


static func _new_random_seed() -> int:
	return randi_range(1, 999999)


## The Level Selector (the original had this dialog: Level 1–9 and Add-ons, here the maps saved from the editor; ★
## makes a random map). The level's maps in one bunker screen, won ones last with a tick and the best time; the radar
## preview (click for a bigger one) and the fleet in another. ↑ ↓ pick a map, ← → change level, Enter or a second
## click on the picked map starts it.
func _choose_map(mode: int) -> void:
	_mode = mode
	var player_mode := "1player" if mode == Game.Mode.SOLO else "2player"
	var host := mode == Game.Mode.HOST
	var levels := _levels_of(player_mode)
	# A host can pick a saved map too: it goes to the guest with the match (`OnlineMatch`).
	var custom: Array = _custom_entries(player_mode)
	if _level == CUSTOM_LEVEL and custom.is_empty():
		_level = levels[0]
	if _level not in [RANDOM_LEVEL, CUSTOM_LEVEL] and (not levels.has(_level) or not Progress.level_unlocked(_maps, player_mode, _level)):
		_level = levels[0]
	_menu_screen()
	var back := func() -> void: _setup_match(mode)
	_screen.set_meta("back", back)  # Esc

	# The tabs: ★ random, the levels (locked ones greyed), Add-ons.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	tabs.position = Vector2(MenuParts.SIDE, MenuParts.TABS_Y)
	_screen.add_child(tabs)
	var open_tabs: Array[int] = []
	var group := ButtonGroup.new()
	var all_tabs: Array[int] = [RANDOM_LEVEL]
	all_tabs.append_array(levels)
	all_tabs.append(CUSTOM_LEVEL)
	for id in all_tabs:
		var text := str(id)
		var open := true
		var tip := ""
		if id == RANDOM_LEVEL:
			text = "★ Random"
			tip = "A random map, made for you now"
		elif id == CUSTOM_LEVEL:
			text = "Add-ons"
			open = not custom.is_empty()
			if host:
				tip = "Online games use the original's maps only"
			else:
				tip = "Your maps, saved from the map editor" if open else "Maps you save in the map editor show up here"
		else:
			if id == levels[0]:
				text = "Level %d" % id
			open = Progress.level_unlocked(_maps, player_mode, id)
			tip = "" if open else "Win every map in level %d to open this level" % (id - 1)
		var c := Chip.new(text, 17)
		MenuParts.named(c, text)
		c.button_group = group
		c.button_pressed = id == _level
		c.tooltip_text = tip
		c.set_meta("focus_key", "level:%d" % id)
		if open:
			open_tabs.append(id)
		else:
			c.disabled = true
			c.focus_mode = Control.FOCUS_NONE
		c.pressed.connect(func() -> void:
			if id != _level:
				_level = id
				_focus_after = "level:%d" % id
				_choose_map(mode))
		tabs.add_child(c)
	# Debug builds: open every campaign level without winning the ones before it. Saved, so it stays on.
	if OS.is_debug_build():
		var all := Chip.new("All levels", 14)
		MenuParts.named(all, "All levels")
		all.button_pressed = Progress.unlock_all
		all.tooltip_text = "Debug: open every level. Saved on this machine; a release build ignores it."
		all.set_meta("focus_key", "all-levels")
		all.toggled.connect(func(on: bool) -> void:
			Progress.set_unlock_all(on)
			_focus_after = "all-levels"
			_choose_map(mode))
		MenuParts.anchor(all, 1, 0, 1, 0, -150, MenuParts.TABS_Y, -MenuParts.SIDE, MenuParts.TABS_Y + 36)
		_screen.add_child(all)

	var entries: Array = _maps.filter(func(m) -> bool: return m["playerMode"] == player_mode and int(m["level"]) == _level)
	var tab_title := "Level %d · %d %s" % [_level, entries.size(), "map" if entries.size() == 1 else "maps"]
	if _level == RANDOM_LEVEL:
		if _random_seed == 0:
			_random_seed = _new_random_seed()
		entries = [_random_entry(_random_seed, player_mode, _random_options())]
		_selected = entries[0]
		tab_title = "★ Random map"
	elif _level == CUSTOM_LEVEL:
		entries = custom
		tab_title = "Add-ons · %d %s" % [entries.size(), "map" if entries.size() == 1 else "maps"]
	# Won maps go to the bottom, so the ones still to beat come first (each group keeps its order).
	entries = entries.filter(func(m) -> bool: return Progress.best(m["id"]) < 0.0) \
			+ entries.filter(func(m) -> bool: return Progress.best(m["id"]) >= 0.0)
	var level_name := "★ Random" if _level == RANDOM_LEVEL else ("Add-ons" if _level == CUSTOM_LEVEL else "Level %d" % _level)

	# Left: the maps.
	var list_box := Bunker.new(tab_title)
	MenuParts.anchor(list_box, 0, 0, 0, 1, MenuParts.SIDE, MenuParts.TOP, MenuParts.SIDE + 520, -MenuParts.BOTTOM)
	_screen.add_child(list_box)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	list_box.content.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 2)
	scroll.add_child(rows)
	var row_buttons: Array = []
	var option_chips: Array = []  # the ★ Random tab's option chips, each with its hint: [chip, hint]
	for m in entries:
		var t := Progress.best(m["id"])
		var r := MenuParts.ListRow.new(str(m["name"]), "✓" if t >= 0.0 else "·", Kit.GREEN_OK if t >= 0.0 else Kit.TEXT_DIM,
			"" if _level == RANDOM_LEVEL else Progress.format_time(t))
		rows.add_child(r)
		row_buttons.append(r)
	if _level == RANDOM_LEVEL:
		rows.add_child(_gap(8))
		var reroll := Chip.new("Another map", 16)
		reroll.toggle_mode = false
		MenuParts.named(reroll, "Another map")
		reroll.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		reroll.set_meta("focus_key", "reroll")
		reroll.pressed.connect(func() -> void:
			_random_seed = _new_random_seed()
			_focus_after = "reroll"
			_choose_map(mode))
		rows.add_child(reroll)
		# What kind of map to make, and by what rules to play it: one chip of each set is on, and a pick makes the map
		# again from the same seed. The sets are captioned like the Player Selector's (PLAYED BY, SKILL).
		var picks := _random_options()
		var sizes: Array = ["Any"]
		sizes.append_array(MapGenerator.SIZE_NAMES)
		var shapes: Array = ["Any"]
		shapes.append_array(MapGenerator.SHAPE_NAMES)
		var option_set := func(key: String, caption: String, names: Array, on: int, pick: Callable, hint: String) -> VBoxContainer:
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 3)
			box.add_child(MenuParts.caption(caption))
			var chips := MenuParts.chips(names, on, func(i: int) -> void:
				pick.call(i)
				_focus_after = "%s:%d" % [key, i]
				_choose_map(mode), 15, key)
			for chip in chips.get_children():
				option_chips.append([chip, hint])
			box.add_child(chips)
			return box
		var size_set: VBoxContainer = option_set.call("size", "Size", sizes, int(picks["size"]) + 1,
			func(i: int) -> void: Progress.set_setting("random_size", i - 1), "Size · how far apart the bunkers are")
		var shape_set: VBoxContainer = option_set.call("shape", "Shape", shapes, int(picks["shape"]) + 1,
			func(i: int) -> void: Progress.set_setting("random_shape", i - 1), "Shape · the lie of the land")
		var defences_set: VBoxContainer = option_set.call("defences", "Defences", MapGenerator.DEFENCES_NAMES, int(picks["defences"]),
			func(i: int) -> void: Progress.set_setting("random_defences", i), "Defences · how many turrets guard the map")
		var fleet_set: VBoxContainer = option_set.call("fleet", "Fleet", MapGenerator.FLEET_NAMES, int(picks["fleet"]),
			func(i: int) -> void: Progress.set_setting("random_fleet", i), "Fleet · the vehicles each side has")
		var heli_set: VBoxContainer = option_set.call("helicopters", "Helicopters", ["On", "Off"], 0 if picks["helicopters"] else 1,
			func(i: int) -> void: Progress.set_setting("random_helicopters", i == 0), "Helicopters · off: nobody flies")
		# A small map has no room for a neck or a bend: with one picked, the other is out.
		for pair in [[size_set, "size"], [shape_set, "shape"]]:
			var chips := (pair[0] as VBoxContainer).get_child(1)
			for i in chips.get_child_count():
				var fits := MapGenerator.fits(i - 1, picks["shape"]) if pair[1] == "size" else MapGenerator.fits(picks["size"], i - 1)
				if not fits:
					var chip := chips.get_child(i) as Chip
					chip.disabled = true
					chip.focus_mode = Control.FOCUS_NONE
					chip.tooltip_text = "A small map has no room for an isthmus or a bend"
		rows.add_child(_gap(6))
		rows.add_child(size_set)
		rows.add_child(_gap(4))
		rows.add_child(shape_set)
		rows.add_child(_gap(4))
		var pair_row := HBoxContainer.new()
		pair_row.add_theme_constant_override("separation", 28)
		pair_row.add_child(defences_set)
		pair_row.add_child(heli_set)
		rows.add_child(pair_row)
		rows.add_child(_gap(4))
		rows.add_child(fleet_set)
		rows.add_child(_gap(8))
		var blurb := "The same for both sides: each half is the other turned round."
		if player_mode == "1player":
			blurb = "Held by the enemy: find their flag and bring it home."
		rows.add_child(Kit.text(blurb, 14, Kit.TEXT_DIM))

	# Right: the radar picture and the numbers.
	var map_box := Bunker.new("Map")
	MenuParts.anchor(map_box, 0, 0, 1, 1, 580, MenuParts.TOP, -MenuParts.SIDE, -MenuParts.BOTTOM)
	_screen.add_child(map_box)
	var side := HBoxContainer.new()
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 18)
	map_box.content.add_child(side)
	var img := TextureRect.new()
	img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.custom_minimum_size = Vector2(360, 360)
	img.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	img.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	img.tooltip_text = "Click for a bigger map"
	img.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and img.texture:
			_show_map_zoom(img.texture))
	side.add_child(img)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	side.add_child(info)
	var title := Kit.heading("", 24)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(title)
	info.add_child(_gap(6))
	var figures := {}
	var ratios := [1.7, 1.0]
	for key in ["best", "tank", "jeep", "heli", "asv", "turrets"]:
		var name_cell: Control
		if VehicleIcons.has(key):
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			var icon := TextureRect.new()
			icon.texture = VehicleIcons.texture(key)
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.custom_minimum_size = Vector2(24, 24)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(icon)
			h.add_child(MenuParts.line(VEHICLE_NAMES[key], 16))
			name_cell = h
		else:
			name_cell = MenuParts.line("Best time" if key == "best" else "Turrets", 16)
		var fig := MenuParts.figure("", 15)
		figures[key] = fig
		info.add_child(MenuParts.table_row([name_cell, fig], ratios, false, 5))
	info.add_child(_gap(10))
	var by := Kit.text("", 14, Kit.TEXT)
	info.add_child(by)
	var note := "Locked levels open as you win the one before."
	if _level == RANDOM_LEVEL:
		note = "Random maps keep no best times."
		if MapGenerator.eased(_random_options()):
			note += " Light defences or a large fleet: no medals either."
	elif _level == CUSTOM_LEVEL:
		note = "Maps you saved from the map editor."
	info.add_child(Kit.text(note, 14, Kit.TEXT_DIM))

	var bar := _plate_bar()
	_plate(bar, "Back", back, "Back · to the player selector")
	var go := _plate(bar, "Host game" if host else "Start", func() -> void:
		if _selected.is_empty():
			return
		if host:
			_host(_selected)
		else:
			_start(_selected, mode), "Start · play the map")
	go.primary = true
	var verb := "host" if host else "start"
	var map_hint := [""]  # the hint line of the map picked (an array: the lambdas below write it)

	var select := func(i: int) -> void:
		_selected = entries[i]
		for j in row_buttons.size():
			row_buttons[j].selected = j == i
		var p := _preview(_selected)
		img.texture = p["texture"]
		title.text = str(_selected["name"]).to_upper()
		figures["best"].text = "—" if _level == RANDOM_LEVEL else Progress.format_time(Progress.best(_selected["id"]))
		for kind in ["tank", "jeep", "heli", "asv"]:
			figures[kind].text = str(p["vehicles"].get(kind, 0))
		figures["turrets"].text = str(p["turrets"])
		by.text = ("By %s" % p["author"]) if p["author"] != "" else ""
		if _level == RANDOM_LEVEL:
			var kind := str(_selected.get("kind", ""))  # what the generator made of it
			by.text = kind.left(1).to_upper() + kind.substr(1)
		by.visible = by.text != ""
		map_hint[0] = "%s · %s · ↑ ↓ map   ← → level   ↵ %s" % [level_name, _selected["name"], verb]
		bar.set_hint(map_hint[0])
	# An option chip says what it sets while it has the focus; the map's own line comes back after.
	for pair in option_chips:
		var chip: Chip = pair[0]
		chip.focus_entered.connect(func() -> void: bar.set_hint("%s   ← → choose   ↵ pick" % pair[1]))
		chip.focus_exited.connect(func() -> void: bar.set_hint(map_hint[0]))
	for i in row_buttons.size():
		var r: MenuParts.ListRow = row_buttons[i]
		# Keyboard and pad: moving onto a map picks it, Enter starts it. Mouse: a click picks, a click on the picked
		# map starts it (the focus a click brings arrives in the same frame as its press).
		r.focus_entered.connect(func() -> void:
			r.set_meta("focused_at", Engine.get_process_frames())
			if _selected != entries[i]:
				select.call(i))
		r.button_down.connect(func() -> void: r.set_meta("armed", int(r.get_meta("focused_at", -1)) != Engine.get_process_frames()))
		r.pressed.connect(func() -> void:
			if r.get_meta("armed", false):
				go.pressed.emit()
			else:
				select.call(i))
		r.gui_input.connect(func(e: InputEvent) -> void:
			for dir in [-1, 1]:
				if e.is_action_pressed("ui_left" if dir < 0 else "ui_right"):
					r.accept_event()
					var at := open_tabs.find(_level)
					var next := clampi(at + dir, 0, open_tabs.size() - 1)
					if next != at:
						_level = open_tabs[next]
						_choose_map(mode)
					return)
	if not entries.is_empty():
		var idx := maxi(0, entries.find(_selected))
		select.call(idx)
		_focus(row_buttons[idx])
	else:
		_focus(go)


## The map preview full screen, at the largest whole-number scale that fits. A click or Esc closes it.
func _show_map_zoom(tex: Texture2D) -> void:
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.8)
	shade.focus_mode = Control.FOCUS_ALL
	_screen.add_child(shade)
	var view := get_viewport().get_visible_rect().size
	var k := maxi(1, floori((minf(view.x, view.y) - 64.0) / tex.get_height()))
	var big := TextureRect.new()
	big.texture = tex
	big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_SCALE
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.size = tex.get_size() * k
	big.position = ((view - big.size) * 0.5).floor()
	shade.add_child(big)
	shade.gui_input.connect(func(e: InputEvent) -> void:
		var close: bool = (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed and e.is_action("ui_cancel"))
		if close:
			shade.accept_event()
			shade.queue_free())
	shade.grab_focus()


## A map's radar picture (bases in the team colours), its fleet, turret count and author (only a real one: many maps
## store "Unknown"). Cached per map, team colours and scenery (the picture's land is the scenery's).
func _preview(entry: Dictionary) -> Dictionary:
	var key := "%s|%s|%s" % [entry["id"], TeamPalette.chosen(), Scenery.in_use()]
	if _previews.has(key):
		return _previews[key]
	var rfm: RfmMap = entry["rfm"] if entry.has("rfm") else GamePaths.load_map(str(entry["path"]))
	var out := {"texture": null, "vehicles": {}, "turrets": 0, "author": ""}
	if rfm:
		var w := MapWorld.new()
		w.load_rfm(rfm)
		out["texture"] = ImageTexture.create_from_image(Minimap.preview_image(w))
		var author := rfm.author.strip_edges()
		if author != "" and author.to_lower() != "unknown":
			out["author"] = author
		out["turrets"] = w.turrets.size()
		out["vehicles"] = {"tank": rfm.tank_lives, "jeep": rfm.jeep_lives, "asv": rfm.asv_lives, "heli": rfm.helicopter_lives}
	_previews[key] = out
	return out


## Hall of Fame (the original's name for the high scores, with its Training and Tournament lists): the best winning
## time on each map, the online board, and the medals. ← → on Back switch tables, ↑ ↓ scroll them.
var _scores_mode := "1player"
const HALL_TABS := ["1player", "2player", "online", "achievements"]


func _show_high_scores(mode: String = "") -> void:
	if mode != "":
		_scores_mode = mode
	var at := maxi(0, HALL_TABS.find(_scores_mode))
	_scores_mode = HALL_TABS[at]
	_menu_screen()
	_screen.set_meta("back", _show_title)  # Esc
	var names := ["Training", "Tournament", "Online", "Medals %d/%d" % [Achievements.unlocked_count(), Achievements.LIST.size()]]
	_screen.add_child(MenuParts.tabs(names, at, func(i: int) -> void:
		if HALL_TABS[i] != _scores_mode:
			_focus_after = "tab:%d" % i
			_show_high_scores(HALL_TABS[i])))
	var b := _bunker("Medals" if _scores_mode == "achievements" else "Hall of fame · " + names[at])
	var bar := _plate_bar()
	var hint := "Best winning time on each map · ← → tables"
	if _scores_mode == "online":
		hint = "Online board · lobby matches on returnfire.cc (direct-IP games don't count) · ← → tables"
	elif _scores_mode == "achievements":
		hint = "Medals · %d of %d earned · ← → tables" % [Achievements.unlocked_count(), Achievements.LIST.size()]
	var back := _plate(bar, "Back", _show_title, hint)
	var scroll: ScrollContainer
	match _scores_mode:
		"achievements":
			_medals(b.content, bar)
		"online":
			scroll = _online_table(b.content)
		_:
			scroll = _times_table(b.content)
	back.gui_input.connect(func(e: InputEvent) -> void:
		for dir in [-1, 1]:
			if e.is_action_pressed("ui_left" if dir < 0 else "ui_right"):
				back.accept_event()
				_show_high_scores(HALL_TABS[posmod(at + dir, HALL_TABS.size())])
				return
		if scroll:
			_scroll_keys(e, scroll.get_v_scroll_bar(), back))
	_focus(back)


## Rows under a table's head that scroll; returns the scroll container and its rows.
func _table_body(parent: VBoxContainer) -> Array:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 0)
	scroll.add_child(rows)
	return [scroll, rows]


## Training or Tournament: every map of that mode, level by level, with its best winning time.
func _times_table(parent: VBoxContainer) -> ScrollContainer:
	var ratios := [1.0, 2.4, 1.6, 0.95]
	parent.add_child(MenuParts.table_row(["Level", "Map", "Best time", "Won"], ratios, true))
	var body := _table_body(parent)
	for m in _maps:
		if m["playerMode"] != _scores_mode:
			continue
		var t := Progress.best(m["id"])
		var won := t >= 0.0
		(body[1] as VBoxContainer).add_child(MenuParts.table_row([MenuParts.figure(str(int(m["level"]))), MenuParts.line(str(m["name"])),
			MenuParts.figure(Progress.format_time(t), 15, Kit.AMBER if won else MenuParts.FIGURE),
			MenuParts.line("✓" if won else "", 18, Kit.GREEN_OK)], ratios))
	return body[0]


## The online board: rank, name, wins, losses, kills and the fastest win, fetched when the tab opens.
func _online_table(parent: VBoxContainer) -> ScrollContainer:
	var ratios := [0.5, 2.4, 0.8, 0.8, 0.8, 2.4]
	parent.add_child(MenuParts.table_row(["#", "Name", "Won", "Lost", "Kills", "Fastest win"], ratios, true))
	var body := _table_body(parent)
	var status := Kit.text("Loading the online board…", 18, Kit.TEXT_DIM)
	(body[1] as VBoxContainer).add_child(_gap(8))
	(body[1] as VBoxContainer).add_child(status)
	_load_online_board(body[1], status, ratios)
	return body[0]


## The medals: every achievement's badge, earned ones in colour; the lit one's story goes in the strip under the plates.
func _medals(parent: VBoxContainer, bar: PlateBar) -> void:
	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	for id: String in Achievements.LIST:
		var a: Dictionary = Achievements.LIST[id]
		var got := Achievements.is_unlocked(id)
		var progress := ""
		var state := "won" if got else "not yet"
		if a.has("goal") and not got:
			var have := mini(Achievements.stat(str(a["stat"])), int(a["goal"]))
			progress = "%d / %d" % [have, int(a["goal"])]
			state = "%d of %d" % [have, int(a["goal"])]
		var cell := MenuParts.MedalCell.new(id, str(a["title"]), got, progress)
		cell.set_meta("focus_key", "medal:" + id)
		var line := "%s · %s · %s" % [a["title"], state, str(a["text"]).trim_suffix(".")]
		cell.focus_entered.connect(func() -> void: bar.set_hint(line))
		cell.focus_exited.connect(func() -> void: bar.set_hint(""))
		grid.add_child(cell)


## The web build's party worker keeps the online board; Godot's own online play is direct IP with no server.
const ONLINE_BOARD_URL := "https://return-fire-party.productionas.workers.dev/api/leaderboard?limit=50"


## Online tab: fetch the board over HTTPS and fill `rows` (under a head with column `ratios`); `status` says loading,
## empty or failed.
func _load_online_board(rows: VBoxContainer, status: Label, ratios: Array) -> void:
	var http := HTTPRequest.new()
	http.timeout = 10.0
	rows.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		# Switching tabs frees the screen before the reply lands.
		if not is_instance_valid(rows):
			return
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			status.text = "Could not load the online board. Check your connection and try again."
			return
		var list := online_board_rows(JSON.parse_string(body.get_string_from_utf8()), _maps)
		if list.is_empty():
			status.text = "No online matches recorded yet."
			return
		status.queue_free()
		for r in list:
			rows.add_child(MenuParts.table_row([MenuParts.figure("%d" % r["rank"]), MenuParts.line(str(r["name"])),
				MenuParts.figure("%d" % r["wins"], 15, Kit.GREEN_OK), MenuParts.figure("%d" % r["losses"]),
				MenuParts.figure("%d" % r["kills"]), MenuParts.figure(str(r["best"]), 15, Kit.TEXT_DIM)], ratios)))
	if http.request(ONLINE_BOARD_URL) != OK:
		status.text = "Could not load the online board."
		http.queue_free()


## Board JSON (`{"entries": [...]}`) to display rows; malformed entries are dropped. Pure, for the tests.
static func online_board_rows(data: Variant, maps: Array) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not (data is Dictionary) or not (data.get("entries") is Array):
		return rows
	for e in data["entries"]:
		if not (e is Dictionary) or not (e.get("name") is String) or str(e["name"]).strip_edges() == "":
			continue
		var ok := true
		for k in ["wins", "losses", "kills"]:
			if not (e.get(k) is float or e.get(k) is int) or float(e[k]) < 0.0:
				ok = false
		if not ok:
			continue
		var best := ""
		var best_ms := -1.0
		var times: Variant = e.get("bestTimes")
		if times is Dictionary:
			for map_id in times:
				var ms: Variant = times[map_id]
				if (ms is float or ms is int) and float(ms) > 0.0 and (best_ms < 0.0 or float(ms) < best_ms):
					best_ms = float(ms)
					best = str(map_id)
		var map_name := best
		for m in maps:
			if str(m.get("id", "")) == best:
				map_name = str(m.get("name", best))
		rows.append({"rank": rows.size() + 1, "name": str(e["name"]).left(64), "wins": int(e["wins"]),
			"losses": int(e["losses"]), "kills": int(e["kills"]),
			"best": "%s (%s)" % [Progress.format_time(best_ms / 1000.0), map_name] if best_ms > 0.0 else "—"})
		if rows.size() >= 100:
			break
	return rows


## Online, as two tabs: Host game (your side, the ceasefire and the map; then the lobby shows this computer's
## addresses in the "field radio" screen, its lamp amber until the other player is in) and Join game (an address).
func _show_online() -> void:
	var parts := _online_frame(0, "Setup", _show_new_game)
	var radio: VBoxContainer = parts[0]
	radio.add_child(Kit.heading("Host a game", 24))
	radio.add_child(Kit.text("You pick your side, the ceasefire and the map. The field radio then gives you a short code for the other player to type in.", 17))
	radio.add_child(_gap(10))
	radio.add_child(Kit.text("On the same network they'll find your game in their list, and without the internet you can give them this computer's address instead.", 15, Kit.TEXT_DIM))
	_match_summary(parts[1], {})
	var go := _plate(parts[2], "Host game", func() -> void: _setup_match(Game.Mode.HOST), "Host game · your side and the ceasefire, then the map")
	go.primary = true
	_focus(go)


func _show_join() -> void:
	_mode = Game.Mode.CLIENT
	var parts := _online_frame(1, "How it links", _show_new_game)
	var radio: VBoxContainer = parts[0]
	radio.add_child(Kit.heading("Join a game", 24))
	radio.add_child(_gap(2))
	radio.add_child(MenuParts.caption("The host's code", 16))
	var code := MenuParts.field(_args.get("code", ""), "K7Q-XPM", 34)
	code.custom_minimum_size = Vector2(260, 60)
	code.max_length = 9
	code.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	code.text_changed.connect(func(t: String) -> void:
		var tidy := t.to_upper()
		if tidy != t:
			var at := code.caret_column
			code.text = tidy
			code.caret_column = at)
	radio.add_child(code)
	radio.add_child(MenuParts.caption("Or an address on your network", 14))
	var ip := MenuParts.field(_args.get("ip", ""), "192.168.1.20", 18)
	ip.custom_minimum_size = Vector2(260, 38)
	ip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	radio.add_child(ip)
	radio.add_child(_gap(6))
	radio.add_child(MenuParts.caption("Games on your network", 16))
	_lan_list = VBoxContainer.new()
	_lan_list.add_theme_constant_override("separation", 2)
	radio.add_child(_lan_list)
	_show_lan_games([])
	radio.add_child(_gap(6))
	var lamp_row := HBoxContainer.new()
	lamp_row.add_theme_constant_override("separation", 10)
	_status_lamp = MenuParts.Lamp.new()
	lamp_row.add_child(_status_lamp)
	_status = Kit.text("Not connected.", 20, Kit.TEXT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lamp_row.add_child(_status)
	radio.add_child(lamp_row)
	_steps = VBoxContainer.new()
	radio.add_child(_steps)
	var how: VBoxContainer = parts[1]
	how.add_child(Kit.heading("How it links", 24))
	how.add_child(Kit.text("The field radio finds the host by its code, then links your two computers directly. When a router won't let that through, the match goes via the relay instead: a little more delay, and it always works.", 16))
	how.add_child(_gap(8))
	how.add_child(Kit.text("No port forwarding needed. An address links the two computers on your own network, without the field radio.", 14, Kit.TEXT_DIM))
	how.add_child(_gap(14))
	how.add_child(MenuParts.caption("Your name", 16))
	var name_edit := MenuParts.field(Progress.player_name(0), "Your name")
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(300, 42)
	name_edit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	name_edit.text_changed.connect(func(t: String) -> void: Progress.set_player_name(0, t, false))
	how.add_child(name_edit)
	var connect := func() -> void:
		if code.text.strip_edges() != "":
			_join_code(code.text)
		elif ip.text.strip_edges() != "":
			_join(ip.text.strip_edges())
		else:
			_set_status("Type the host's code, or an address on your network.", Kit.AMBER)
	_plate(parts[2], "Connect", connect, "Connect · to the host's code or address").primary = true
	(parts[2] as PlateBar).set_hint("Join game · type the code, or ↑ ↓ pick a game on your network · Enter connects")
	code.text_submitted.connect(func(_t: String) -> void: connect.call())
	ip.text_submitted.connect(func(_t: String) -> void: connect.call())
	_beacon = LanBeacon.new()
	add_child(_beacon)
	_beacon.listen()
	_beacon.games_changed.connect(_show_lan_games)
	_focus(code)


## The games heard on the network, one row each (host · map, and its code or address); picking one joins it.
func _show_lan_games(games: Array) -> void:
	if not is_instance_valid(_lan_list):
		return
	for c in _lan_list.get_children():
		c.queue_free()
	if games.is_empty():
		_lan_list.add_child(Kit.text("None heard yet.", 15, Kit.TEXT_DIM))
		return
	for g: Dictionary in games:
		var code := str(g["code"])
		var right := _format_code(code) if code != "" else str(g["address"])
		var row := MenuParts.ListRow.new("%s · %s" % [g["name"], g["map"]], "·", Kit.TEXT_DIM, right)
		row.pressed.connect(func() -> void:
			if code != "":
				_join_code(code)
			else:
				_join(str(g["address"])))
		_lan_list.add_child(row)


## "K7QXPM" as players read it: "K7Q · XPM".
static func _format_code(code: String) -> String:
	return "%s · %s" % [code.left(3), code.substr(3)] if code.length() == 6 else code


## The Online screen's frame: Host game / Join game tabs, the "field radio" bunker on the left, a narrower one on the
## right, and the plate bar with Back (to `back_to`, closing any connection). Returns [radio, side, bar].
func _online_frame(tab: int, side_tab: String, back_to: Callable) -> Array:
	_menu_screen()
	var leave := func() -> void:
		_close_peer()
		back_to.call()
	_screen.set_meta("back", leave)  # Esc
	_screen.add_child(MenuParts.tabs(["Host game", "Join game"], tab, func(i: int) -> void:
		if i == tab:
			return
		_close_peer()
		_pending_map = {}
		_focus_after = "tab:%d" % i
		if i == 0:
			_show_online()
		else:
			_show_join()))
	var radio := Bunker.new("Field radio")
	MenuParts.anchor(radio, 0, 0, 1, 1, MenuParts.SIDE, MenuParts.TOP, -480, -MenuParts.BOTTOM)
	_screen.add_child(radio)
	var side := Bunker.new(side_tab)
	MenuParts.anchor(side, 1, 0, 1, 1, -460, MenuParts.TOP, -MenuParts.SIDE, -MenuParts.BOTTOM)
	_screen.add_child(side)
	var bar := _plate_bar()
	_plate(bar, "Back", leave, "Back · to online" if back_to == _show_online else "Back · to new game")
	return [radio.content, side.content, bar]


## This computer's LAN addresses for the other player, with the port.
func _addresses(parent: VBoxContainer) -> void:
	var addresses: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
			addresses.append(a)
	if addresses.is_empty():
		addresses.append("127.0.0.1")
	parent.add_child(MenuParts.caption("Give the other player one of these", 16))
	for a in addresses:
		parent.add_child(MenuParts.figure(a, 24, MenuParts.NAME_TEXT))
	parent.add_child(MenuParts.figure("port %d (UDP)" % PORT, 15, Kit.TEXT_DIM))
	parent.add_child(_gap(14))
	parent.add_child(Kit.text("Same network, or forward the port on your router for play over the internet. Let Open Fire through the firewall when asked.", 14, Kit.TEXT_DIM))


## The match as hosted: map (once picked), you, your side's colour and the ceasefire.
func _match_summary(parent: VBoxContainer, entry: Dictionary) -> void:
	TeamPalette.use(TeamPalette.saved())
	parent.add_child(Kit.heading("Match", 24))
	parent.add_child(_gap(6))
	var minutes := int(Progress.setting("ceasefire_min", 0))
	var lines := [["Map", str(entry.get("name", "Picked next"))], ["You", Progress.player_name(0)],
		["Your side", TeamPalette.team_name(0)], ["They play", TeamPalette.team_name(1)],
		["Ceasefire", "Off" if minutes == 0 else "%d min" % minutes]]
	for l in lines:
		parent.add_child(MenuParts.table_row([MenuParts.line(l[0], 16), MenuParts.line(l[1], 16)], [1.0, 1.4], false, 5))


## Map editor (full screen, no backdrop). It survives test drives: `_detach_editor` keeps it out of screen clean-up.
func _show_editor() -> void:
	_clear_screen()
	_park_backdrop()
	RecompAchievements.now_playing("Building a map")
	if _editor == null:
		_editor = MapEditor.new()
		_editor.exit_requested.connect(func() -> void:
			_detach_editor()
			_editor.queue_free()
			_editor = null
			RecompAchievements.now_playing("In the menus")
			_show_title())
		_editor.test_drive_requested.connect(func(m: RfmMap) -> void:
			_editor_return = true
			var title := m.map_name if m.map_name.strip_edges() != "" else "Untitled map"
			_start({"id": "custom:" + title, "name": title, "path": "", "rfm": m,
				"playerMode": "2player" if m.multiplayer else "1player", "level": 0}, Game.Mode.SOLO))
	_screen.add_child(_editor)


func _detach_editor() -> void:
	if _editor and _editor.get_parent():
		_editor.get_parent().remove_child(_editor)


## Configure (the original's "Return Fire Configuration"): Controls, Screen and Sound tabs (Debug in a debug build),
## the chosen one in a bunker screen. The same screen opens in the launcher's CONFIGURE window (Close there).
const SETTINGS_SECTIONS := [["controls", "Controls"], ["screen", "Screen"], ["sound", "Sound"], ["startup", "Startup"]]
var _settings_section := "controls"


func _show_settings(section: String = "") -> void:
	if section != "":
		_settings_section = section
	_capture = {}
	var sections := SETTINGS_SECTIONS.duplicate()
	if OS.is_debug_build():
		sections.append(["debug", "Debug"])
	var keys: Array = sections.map(func(s: Array) -> String: return s[0])
	var at := maxi(0, keys.find(_settings_section))
	_settings_section = keys[at]
	_menu_screen()
	_screen.set_meta("display", _settings_section == "screen")
	var tabs := MenuParts.tabs(sections.map(func(s: Array) -> String: return s[1]), at, func(i: int) -> void:
		if keys[i] != _settings_section:
			_focus_after = "tab:%d" % i
			_show_settings(keys[i]))
	_screen.add_child(tabs)
	var b := _bunker("Configuration · " + str(sections[at][1]))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	b.content.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	scroll.add_child(v)
	var bar := _plate_bar()
	var back_to: Callable = _settings_back if _settings_back.is_valid() else _show_title
	var word := "Back"
	var where := "to the title"
	if _settings_back.is_valid():
		word = _settings_back_label if _settings_back_label != "" else "Back"
		where = "back to the launcher" if _settings_back_label != "" else "to the player selector"
		if _settings_back_where != "":
			where = _settings_back_where
	_plate(bar, word, back_to, "%s · %s" % [word, where])
	_screen.set_meta("back", back_to)  # Esc
	match _settings_section:
		"controls":
			_build_controls(v)
			_plate(bar, "Defaults", func() -> void:
				Bindings.reset()
				_focus_after = "tab:0"
				_show_settings("controls"), "Defaults · every key back as it came")
			bar.set_hint("Click a key, then press the new one · Esc cancels")
		"screen":
			_build_display(v)
			bar.set_hint("Screen · F11 or Alt+Enter toggles fullscreen at any time")
		"startup":
			_build_startup(v)
			bar.set_hint("Startup · Open Fire %s" % Updater.current_version())
		"debug":
			_build_debug(v)
			bar.set_hint("Debug · saved on this machine; a release build ignores it")
		_:
			_build_sound(v)
			bar.set_hint("Sound · takes effect from the next match")
	_focus(tabs.get_child(at))


## A Configure row: the setting's name, then its control (chips, a list), with a faint rule under it.
func _setting(v: VBoxContainer, label: String, control: Control, tip: String = "") -> void:
	var cell := HBoxContainer.new()
	cell.add_child(control)
	var row := MenuParts.table_row([MenuParts.line(label, 19), cell], [1.0, 2.2], false, 9)
	row.tooltip_text = tip
	v.add_child(row)


## On / Off as two chips; `changed` gets true for On.
func _on_off(on: bool, changed: Callable, key: String) -> HBoxContainer:
	return MenuParts.chips(["On", "Off"], 0 if on else 1, func(i: int) -> void: changed.call(i == 0), 16, key)


## Rebinding in progress: {slot, action, button} while waiting for a key press.
var _capture: Dictionary = {}

const ACTION_NAMES := {
	"forward": "Forward", "back": "Reverse", "left": "Turn left", "right": "Turn right",
	"turret_left": "Turret / strafe left", "turret_right": "Turret / strafe right",
	"primary": "Primary fire", "secondary": "Secondary fire", "tertiary": "Third action",
}


## Every action's key for player 1 and player 2 as keycaps; click one, then press the new key (Esc cancels).
func _build_controls(v: VBoxContainer) -> void:
	var ratios := [1.9, 1.0, 1.6]
	v.add_child(MenuParts.table_row(["Action", "Player 1", "Player 2 (tournament)"], ratios, true))
	for action in Bindings.ACTIONS:
		var cells: Array = [MenuParts.line(ACTION_NAMES[action], 18)]
		for slot in 2:
			var b := MenuParts.keycap_button(_key_name(Bindings.main_key(slot, action)))
			b.set_meta("focus_key", "bind:%d:%s" % [slot, action])
			b.pressed.connect(func() -> void:
				_capture = {"slot": slot, "action": action, "button": b}
				b.text = "PRESS A KEY…")
			var cell := HBoxContainer.new()
			cell.add_child(b)
			cells.append(cell)
		v.add_child(MenuParts.table_row(cells, ratios, false, 3))
	v.add_child(_gap(8))
	_status = MenuParts.line("", 16, MenuParts.ALERT)
	v.add_child(_status)
	v.add_child(Kit.text("Alone (training, online) player 1 can also use the arrows and Space / Shift / Ctrl. Player 2 also has the numpad set.\nPads: left stick or d-pad drive · right stick turret (heli: strafe) · A / B / X fire · Start pause; motor pool: d-pad, A deploys, B map.", 14, Kit.TEXT_DIM))


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k := event as InputEventKey
	# Not in the launcher: its window stays small, and a stray F11 there shouldn't change the saved screen mode.
	if _capture.is_empty() and _launcher == null and (k.physical_keycode == KEY_F11 or (k.physical_keycode == KEY_ENTER and k.alt_pressed)):
		_handled()
		Display.toggle_fullscreen(get_tree().root)
		if _screen and _screen.has_meta("display"):
			_show_settings("screen")
		return
	if _capture.is_empty() and k.physical_keycode == KEY_ESCAPE and _game == null and is_instance_valid(_screen) and _screen.has_meta("back"):
		_handled()
		(_screen.get_meta("back") as Callable).call()
		return
	if _capture.is_empty():
		return
	_handled()
	var key := (event as InputEventKey).physical_keycode
	var b: Button = _capture["button"]
	if key == KEY_ESCAPE:
		b.text = _key_name(Bindings.main_key(_capture["slot"], _capture["action"]))
		_capture = {}
		return
	var err := Bindings.rebind(_capture["slot"], _capture["action"], key)
	_focus_after = "bind:%d:%s" % [_capture["slot"], _capture["action"]]
	_capture = {}
	_show_settings("controls")
	if err != "":
		_set_status(err)


## Mark the key handled in the main window and, while it is open, the CONFIGURE window.
func _handled() -> void:
	get_viewport().set_input_as_handled()
	if is_instance_valid(_config_window):
		_config_window.set_input_as_handled()


## Screen settings: window mode, window size, 3D resolution, shadows, vsync, and the look: scenery, time of day, camera.
func _build_display(v: VBoxContainer) -> void:
	var root := get_tree().root
	var mode_words := {"windowed": "Windowed", "fullscreen": "Fullscreen", "exclusive": "Exclusive"}
	var pick_mode := func(i: int) -> void:
		Display.set_mode(Display.MODES[i], root)
		_focus_after = "mode:%d" % i
		_show_settings.call_deferred("screen")
	var modes := MenuParts.chips(Display.MODES.map(func(m: String) -> String: return mode_words[m]), Display.MODES.find(Display.mode()), pick_mode, 16, "mode")
	for i in modes.get_child_count():
		(modes.get_child(i) as Control).tooltip_text = Display.MODE_NAMES[Display.MODES[i]]
	_setting(v, "Display mode", modes)
	var sizes := OptionButton.new()
	var size_list: Array = Display.sizes_for_screen()
	for s in size_list:
		sizes.add_item("%d × %d" % [s.x, s.y])
	sizes.select(size_list.find(Display.window_size()))
	sizes.disabled = Display.mode() != "windowed"
	sizes.custom_minimum_size = Vector2(240, 38)
	sizes.item_selected.connect(func(i: int) -> void: Display.set_window_size(size_list[i], root))
	UiTheme.style_field(sizes)
	var scales := "Menus and the console scale with the window."
	_setting(v, "Window size", sizes, ("Fullscreen uses the screen's own resolution; lower the 3D resolution for speed. " + scales) if sizes.disabled else scales)
	var nearest := 0
	for i in Display.SCALES.size():
		if absf(Display.SCALES[i] - Display.render_scale()) < absf(Display.SCALES[nearest] - Display.render_scale()):
			nearest = i
	_setting(v, "3D resolution", MenuParts.chips(Display.SCALES.map(func(f: float) -> String: return "%d%%" % roundi(f * 100.0)), nearest,
		func(i: int) -> void: Display.set_render_scale(Display.SCALES[i], root), 16, "scale"),
		"Below 100% draws the battlefield smaller and stretches it: for slower machines.")
	_setting(v, "Shadows", MenuParts.chips(Display.SHADOWS.map(func(s: String) -> String: return Display.SHADOW_NAMES[s]),
		Display.SHADOWS.find(Display.shadows()), func(i: int) -> void: Display.set_shadows(Display.SHADOWS[i], root), 16, "shadows"),
		"Medium and Low have softer edges, drawn more simply: for slower machines.")
	_setting(v, "Vertical sync", _on_off(Display.vsync(), func(on: bool) -> void: Display.set_vsync(on, root), "vsync"))
	# The scenery: the title's backdrop takes it at once; a match under way keeps the one it was built in.
	var sceneries: Array = Scenery.keys()
	_setting(v, "Scenery", MenuParts.chips(sceneries.map(func(k: String) -> String: return Scenery.title(k)), sceneries.find(Scenery.wanted()),
		func(i: int) -> void:
			Progress.set_setting("scenery", sceneries[i])
			if _game == null:
				_ensure_backdrop(), 16, "scenery"),
		"The look of the land, yours alone: the map and the rules are the same in all of them. From the next match.")
	# The day-night cycle: light only, so a match under way takes it at once.
	_setting(v, "Time of day", MenuParts.chips(["Day", "Cycle"], 1 if Daylight.wanted() else 0,
		func(i: int) -> void:
			Progress.set_setting("time_of_day", Daylight.CYCLE if i == 1 else Daylight.DAY)
			if _game:
				_game.set_daylight(Daylight.wanted()), 16, "time_of_day"),
		"Cycle: dusk, a moonlit night and dawn pass over the match, a day in ten minutes. Yours alone, and nothing is hidden at night.")
	# The follow camera, Open Fire's or the original's: a match under way takes it at once. One pick for both players,
	# since Open Fire's is the easier: in two-player on one computer, and online the host's (`Game.camera_style`), so
	# over a match the guest's chips show the host's and can't be changed.
	var guest := _game != null and _game.mode == Game.Mode.CLIENT
	var original := (_game.camera_style if guest else FollowCamera.style_wanted()) == FollowCamera.STYLE_ORIGINAL
	var cameras := MenuParts.chips(["Open Fire", "Original"], 1 if original else 0,
		func(i: int) -> void:
			Progress.set_setting(FollowCamera.STYLE_SETTING, FollowCamera.STYLE_ORIGINAL if i == 1 else FollowCamera.STYLE_OPEN_FIRE),
		16, "camera")
	if guest:
		for c in cameras.get_children():
			(c as BaseButton).disabled = true
	_setting(v, "Camera", cameras, "The host's pick, for both players in this match." if guest else
		"Original: the 1996 game's camera. Close in at 45° when still; at speed it pulls back and tilts to 70°, and it never looks ahead. One pick for both players; online, the host's.")
	# Eight rows fill a 720-line window: what used to be a note under them is in the rows' tips (F11 is in the footer).


func _build_sound(v: VBoxContainer) -> void:
	_setting(v, "Sound effects", _on_off(bool(Progress.setting("sound", true)), func(on: bool) -> void: Progress.set_setting("sound", on), "sound"))
	_setting(v, "Music", _on_off(bool(Progress.setting("music", true)), func(on: bool) -> void: Progress.set_setting("music", on), "music"))
	v.add_child(_gap(12))
	v.add_child(Kit.text("Takes effect from the next match.", 14, Kit.TEXT_DIM))


## What happens on start: the intro (`Intro`), and whether the launcher looks for a newer release (`Updater`).
func _build_startup(v: VBoxContainer) -> void:
	# The intro plays between the launcher and the title. A copy read before there was one lacks it.
	var intro := MenuParts.chips(["Play", "Skip"], 1 if bool(Progress.setting(Intro.SKIP_SETTING, false)) else 0,
		func(i: int) -> void: Progress.set_setting(Intro.SKIP_SETTING, i == 1), 16, "intro")
	if not Intro.available():
		for c in intro.get_children():
			(c as BaseButton).disabled = true
	_setting(v, "Intro", intro, "The original's logos and title film, when the game starts. Any key skips them too.")
	_setting(v, "Version", MenuParts.line(Updater.current_version(), 19))
	_setting(v, "Check for updates", _on_off(bool(Progress.setting(Updater.SETTING, true)),
		func(on: bool) -> void: Progress.set_setting(Updater.SETTING, on), "check_updates"),
		"When the launcher opens, ask GitHub whether a newer Open Fire is out.")
	v.add_child(_gap(12))
	if not Intro.available():
		v.add_child(Kit.text("The intro isn't among the files read from your copy. Press LOCATE in the launcher and pick the copy again to bring it in.", 14, Kit.TEXT_DIM))
	var note := "When the launcher opens, it asks GitHub whether a newer Open Fire is out, and offers to put it in. Nothing about you or your games is sent."
	if OS.get_environment("RECOMPLAUNCHER") != "":
		note = "Recomp Launcher keeps this copy up to date, so the game doesn't check by itself."
	elif not OS.has_feature("template"):
		note = "This copy runs from source: it doesn't check (pull the new version instead)."
	v.add_child(Kit.text(note, 14, Kit.TEXT_DIM))


func _build_debug(v: VBoxContainer) -> void:
	_setting(v, "All levels", _on_off(Progress.unlock_all, func(on: bool) -> void: Progress.set_unlock_all(on), "unlock"),
		"Open every campaign level in the level selector.")
	v.add_child(_gap(12))
	v.add_child(Kit.text("Editor and debug builds only. Saved on this machine; a release build ignores it.", 14, Kit.TEXT_DIM))


## A message in the screen's status line; `lamp` (when given) colours the Online lamp beside it.
func _set_status(text: String, lamp: Color = Color.TRANSPARENT) -> void:
	if _status:
		_status.text = text
	if _status_lamp and lamp.a > 0.0:
		_status_lamp.color = lamp


# ── matches ───────────────────────────────────────────────────────────────────


## Start a match on `entry`; false (and back to the menu with a message) when its map can't be loaded.
func _start(entry: Dictionary, mode: int) -> bool:
	Progress.flush()
	_detach_editor()
	if _screen:
		_screen.queue_free()
		_screen = null
	_park_backdrop()
	# Team colours: your own picks (Training: yours against the defences' green), except online, where the joining
	# player plays in the host's.
	if mode == Game.Mode.SOLO:
		TeamPalette.use(TeamPalette.training())
	elif mode != Game.Mode.CLIENT:
		TeamPalette.use(TeamPalette.saved())
	Scenery.use(Scenery.wanted())  # the player's scenery, for everything the match builds
	_game = Game.new()
	_game.name = "Game"
	if _args.has("net-lag"):
		var lag: PackedStringArray = _args["net-lag"].split(",")
		Game.net_lag_ms = float(lag[0])
		Game.net_jitter_ms = float(lag[1]) if lag.size() > 1 else 0.0
		Game.net_loss = float(lag[2]) if lag.size() > 2 else 0.0
	Game.predict_guest = not _args.has("no-predict")
	_game.autoplay = _args.has("autoplay")
	_game.camera_style = _host_camera if mode == Game.Mode.CLIENT else ""
	_game.ai_difficulty = AI_LEVELS.find(_args["ai"]) if _args.has("ai") and _args["ai"] in AI_LEVELS else clampi(int(Progress.setting("ai_difficulty", 1)), 0, 2)
	if _args.get("autoplay", "true") != "true":
		_game.autoplay_mode = _args["autoplay"]
	if mode in [Game.Mode.HOTSEAT, Game.Mode.VS_CPU, Game.Mode.HOST]:
		_game.ceasefire_sec = 60.0 * float(_args.get("ceasefire", Progress.setting("ceasefire_min", 0)))
	add_child(_game)
	# Names before start, so the views can show them: hotseat both saved names; online your own for your seat.
	match mode:
		Game.Mode.HOTSEAT:
			_game.names = [Progress.player_name(0), Progress.player_name(1)]
		Game.Mode.HOST:
			_game.names = [Progress.player_name(0), "Player 2"]
		Game.Mode.CLIENT:
			_game.names = [_peer_name if _peer_name != "" else "Player 1", Progress.player_name(0)]
		Game.Mode.VS_CPU:
			_game.names = [Progress.player_name(0), "Computer"]
		_:
			_game.names = [Progress.player_name(0), "Player 2"]
	var load_from := Time.get_ticks_msec()
	if not _game.start(entry, mode):
		_back_to_menu("Could not load the map %s." % entry.get("name", entry.get("id", "")))
		return false
	_match_load_ms = Time.get_ticks_msec() - load_from
	RecompAchievements.now_playing(_now_playing(entry, mode))
	_game.exit_to_menu.connect(func() -> void: _back_to_menu(""))
	_game.continue_requested.connect(func() -> void: _continue_after(entry, mode))
	# Pause → CONFIGURE: the settings in a window over the paused match. Victory → HALL OF FAME.
	_game.configure_requested.connect(_open_configure)
	_game.hall_of_fame_requested.connect(_hall_of_fame_after)
	if _args.has("vehicle"):
		var local_seat: Game.Seat = _game.seats[1] if mode == Game.Mode.CLIENT else _game.seats[0]
		var kind_index: int = Game.KINDS.find(_args["vehicle"])
		if mode == Game.Mode.CLIENT:
			# Once the host's pool for us has faded in and takes a pick (`MotorPool.LIT`, 15 ticks).
			get_tree().create_timer(0.4).timeout.connect(func() -> void:
				if is_instance_valid(_game):
					_game.pool_action(local_seat, "pick", kind_index))
		else:
			_game.deploy(local_seat, _args["vehicle"])
	if _args.has("vehicle2") and _game.seats.size() > 1 and mode in [Game.Mode.HOTSEAT, Game.Mode.VS_CPU]:
		_game.deploy(_game.seats[1], _args["vehicle2"])
	if _args.has("poolmap"):
		_game.seats[0].view.pool.toggle_map()
	if _args.has("damage"):
		var dv: Vehicle = _game.seats[0].vehicle
		if dv:
			dv.health = dv.max_health * float(_args["damage"])
	if _args.has("kill"):
		get_tree().create_timer(float(_args["kill"])).timeout.connect(func() -> void:
			var v: Vehicle = _game.seats[0].vehicle
			if v:
				v.take_damage(9999.0, true))
	if _args.has("focus"):
		# Point player 1's camera at their own flag building (scenery checks).
		var fb: Array = _game.world.flag_buildings[0] if not _game.world.flag_buildings[0].is_empty() else _game.world.flag_buildings[1]
		if not fb.is_empty():
			var c := _game.world.cell_center(fb[0].x, fb[0].y)
			if _game.seats[0].vehicle == null:
				_game.deploy(_game.seats[0], "jeep")
			var cam: FollowCamera = _game.seats[0].view.camera
			cam.hold = true
			cam.distance *= float(_args["focus"])
			cam.snap_to(MapWorld.to_3d(c.x, c.y))
	if _args.has("pause"):
		get_tree().create_timer(float(_args["pause"])).timeout.connect(func() -> void: _game._open_pause())
	if _args.has("launch"):
		var launch_seat: Game.Seat = _game.seats[0]
		var launch_index: int = Game.KINDS.find(_args["launch"])
		# The pick as soon as the pool has faded in and takes one (`MotorPool.LIT`).
		var pick_when_lit := func() -> void:
			while is_instance_valid(_game) and launch_seat.pool_light < MotorPool.LIT:
				await get_tree().physics_frame
			if is_instance_valid(_game):
				_game.pool_action(launch_seat, "pick", launch_index)
		pick_when_lit.call()
	if _args.has("zoom"):
		for seat in _game.seats:
			if seat.view:
				seat.view.camera.distance *= float(_args["zoom"])
	return true


## Recomp Launcher's "Now playing" line for a match on `entry` (`RecompAchievements.now_playing`).
func _now_playing(entry: Dictionary, mode: int) -> String:
	if _editor_return:
		return "Test-driving a map"
	var level := int(entry.get("level", 0))
	var where := "Random map" if level == RANDOM_LEVEL else ("Custom map" if level == CUSTOM_LEVEL else "Level %d · %s" % [level, entry.get("name", "")])
	match mode:
		Game.Mode.SOLO:
			return "Training · " + where
		Game.Mode.HOTSEAT:
			return "Tournament, two players · " + where
		Game.Mode.VS_CPU:
			return "Tournament vs the computer (%s) · %s" % [str(AI_LEVELS[_game.ai_difficulty]).capitalize(), where]
	return "Online · " + where


## Leaves the finished match: the game freed and the per-match vehicle picks forgotten; `restore` also closes an online
## link and puts back your own team colours (an online guest played in the host's). A test drive goes back to the
## editor, whichever button closed the end screen: true then, and the caller has nothing more to show.
func _leave_match(restore: bool) -> bool:
	if is_instance_valid(_settings_page):
		_close_settings_page()  # the match ended (the other player left) with the settings open over it
	if restore:
		_close_peer()
		TeamPalette.use(TeamPalette.saved())
	if _game:
		_game.queue_free()
		_game = null
	RecompAchievements.now_playing("In the menus")
	_args.erase("vehicle")
	_args.erase("vehicle2")
	if _editor_return:
		_editor_return = false
		_show_editor.call_deferred()
		return true
	return false


## The levels the shipped maps of a player mode ("1player" / "2player") come in, lowest first.
func _levels_of(player_mode: String) -> Array[int]:
	var levels: Array[int] = []
	for m in _maps:
		if m["playerMode"] == player_mode and not levels.has(int(m["level"])):
			levels.append(int(m["level"]))
	levels.sort()
	return levels


func _back_to_menu(reason: String) -> void:
	if not _leave_match(true):
		_show_title.call_deferred()
	if reason != "":
		(func() -> void: _set_status(reason)).call_deferred()


## Continue after a win: the map selector for the same mode, on the next map still to beat after `entry` (level
## by level, in list order, in the levels now open), or simply the next one when every open map is won.
## Victory → HALL OF FAME: leave the match for the Hall of Fame (a test drive goes back to the editor as usual).
func _hall_of_fame_after() -> void:
	if not _leave_match(true):
		_show_high_scores.call_deferred()


func _continue_after(entry: Dictionary, mode: int) -> void:
	if _leave_match(false):
		return
	if str(entry["id"]).begins_with(CUSTOM_PREFIX):
		_selected = entry
		_level = CUSTOM_LEVEL
		_choose_map.call_deferred(mode)
		return
	if str(entry["id"]).begins_with(RANDOM_PREFIX):
		# After a random map, Continue offers a new one.
		_random_seed = _new_random_seed()
		_level = RANDOM_LEVEL
		_choose_map.call_deferred(mode)
		return
	var player_mode := "1player" if mode == Game.Mode.SOLO else "2player"
	var levels := _levels_of(player_mode)
	var by_level: Array = []  # every map of this mode, level by level, each level in the list's order
	for lvl in levels:
		by_level += _maps.filter(func(m) -> bool: return m["playerMode"] == player_mode and int(m["level"]) == lvl)
	var at := by_level.find(entry)
	var next: Dictionary = {}
	for pass_unwon in [true, false]:
		for step in range(1, by_level.size() + 1):
			var m: Dictionary = by_level[(at + step) % by_level.size()]
			if not Progress.level_unlocked(_maps, player_mode, int(m["level"])):
				continue
			if pass_unwon and Progress.best(m["id"]) >= 0.0:
				continue
			next = m
			break
		if not next.is_empty():
			break
	if next.is_empty():
		next = entry
	_selected = next
	_level = int(next["level"])
	_choose_map.call_deferred(mode)


func _close_peer() -> void:
	_stop_radio()
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


# ── online ────────────────────────────────────────────────────────────────────


## Host: the lobby (the "field radio" screen, the lamp amber until the other player is in; the match then starts by
## itself). The field radio gives a code for the other player; without it (no internet, or no WebRTC library in this
## copy) the port opens and the lobby shows this computer's addresses instead. Either way the game is announced on the
## network.
func _host(entry: Dictionary) -> void:
	_close_peer()
	_pending_map = entry
	var parts := _online_frame(0, "Setup", _show_online)
	var radio: VBoxContainer = parts[0]
	radio.add_child(Kit.heading("Hosting · %s" % entry["name"], 24))
	var wait := HBoxContainer.new()
	wait.add_theme_constant_override("separation", 10)
	_status_lamp = MenuParts.Lamp.new()
	_status_lamp.color = Kit.AMBER
	wait.add_child(_status_lamp)
	_status = Kit.text("Reaching the field radio…", 20, Kit.TEXT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wait.add_child(_status)
	radio.add_child(wait)
	radio.add_child(_gap(10))
	_host_box = VBoxContainer.new()
	radio.add_child(_host_box)
	_match_summary(parts[1], entry)
	var bar: PlateBar = parts[2]
	var copy := _plate(bar, "Copy code", func() -> void:
		if _radio and _radio.code != "":
			DisplayServer.clipboard_set(_format_code(_radio.code))
			_set_status("Code copied. Waiting for a player…", Kit.AMBER), "Copy code · to paste in a chat")
	copy.set_disabled_state(true)
	var start := _plate(bar, "Start", func() -> void: pass, "Start · the match starts as soon as the other player is in")
	start.primary = true
	start.set_disabled_state(true)
	bar.set_hint("Host game · the match starts as soon as the other player is in")
	_focus(bar.plates[0])
	if _args.has("no-radio") or not Rendezvous.available():
		_host_by_address(entry, "" if _args.has("no-radio") else "This copy has no WebRTC library, so no code: give the other player one of these addresses.")
		return
	_radio = _new_radio()
	_radio.code_ready.connect(func(code: String) -> void:
		print("Hosting with field radio code %s" % code)
		for c in _host_box.get_children():
			c.queue_free()
		_host_box.add_child(MenuParts.caption("Give the other player this code", 16))
		var big := Kit.heading(_format_code(code), 64)
		big.add_theme_font_override("font", Kit.plate_font(8))
		_host_box.add_child(big)
		_host_box.add_child(Kit.text("Six letters and digits · good for typing, a chat message or Discord", 15, Kit.TEXT_DIM))
		_host_box.add_child(_gap(18))
		_host_box.add_child(Kit.text("Same network? They'll find you under GAMES ON YOUR NETWORK.", 14, Kit.TEXT_DIM))
		copy.set_disabled_state(false)
		bar.set_hint("Host game · C copies the code · the match starts as soon as the other player is in")
		_set_status("Waiting for a player…", Kit.AMBER)
		_announce(entry, code))
	_radio.failed.connect(func(why: String, _detail: Dictionary) -> void:
		if why in ["unreachable", "closed", "timeout", "no-webrtc"]:
			_host_by_address(entry, "The field radio can't be reached, so no code: give the other player one of these addresses.")
		else:
			_set_status(_radio_problem(why, _detail), LAMP_RED))
	_radio.host(2)


## The lobby without the field radio: the port opens for an address, as before codes.
func _host_by_address(entry: Dictionary, note: String) -> void:
	if _radio:
		_radio.queue_free()
		_radio = null
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)
	if err != OK:
		_set_status("Could not open port %d (error %d)." % [PORT, err], LAMP_RED)
		return
	multiplayer.multiplayer_peer = peer
	if is_instance_valid(_host_box):
		for c in _host_box.get_children():
			c.queue_free()
		if note != "":
			_host_box.add_child(Kit.text(note, 15, Kit.AMBER_SOFT))
			_host_box.add_child(_gap(8))
		_addresses(_host_box)
	_set_status("Waiting for a player…", Kit.AMBER)
	_announce(entry, "")


## Tells the network about the hosted game (`LanBeacon`).
func _announce(entry: Dictionary, code: String) -> void:
	if _beacon:
		_beacon.queue_free()
	_beacon = LanBeacon.new()
	add_child(_beacon)
	_beacon.start_announcing({"name": Progress.player_name(0), "map": str(entry.get("name", "")), "code": code, "port": PORT})


## Join by the host's code: the field radio finds the host, then links the two computers (directly, or via the relay).
## Each step is ticked off under the lamp; a problem says why.
func _join_code(typed: String) -> void:
	if _radio:
		_radio.queue_free()
		_radio = null
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(_steps):
		for c in _steps.get_children():
			c.queue_free()
	if not Rendezvous.available():
		_set_status(_radio_problem("no-webrtc", {}), LAMP_RED)
		return
	_radio = _new_radio()
	_radio.step.connect(_on_join_step)
	_radio.failed.connect(func(why: String, detail: Dictionary) -> void: _set_status(_radio_problem(why, detail), LAMP_RED))
	_radio.join(typed)
	_set_status("Reaching the field radio…", Kit.AMBER)


func _on_join_step(step: String, _id: int) -> void:
	match step:
		"found":
			_tick("Field radio reached")
			_tick("Host found: %s" % _format_code(_radio.code))
			_set_status("Linking…", Kit.AMBER)
		"linked":
			_tick("Linked")


func _tick(text: String) -> void:
	if is_instance_valid(_steps):
		var l := Kit.text("✓  " + text, 17, Kit.TEXT)
		_steps.add_child(l)


## What went wrong with the field radio, for the player.
func _radio_problem(why: String, detail: Dictionary) -> String:
	match why:
		"no-room":
			return "No game with that code. Check it with the host."
		"version":
			return "The host runs Open Fire %s and you have %s. You both need the same version." % [detail.get("host_version", "?"), Updater.current_version()]
		"full":
			return "That game already has its players."
		"closed":
			return "The host closed the game."
		"timeout":
			return "Couldn't link to the host. Try again, or ask for their address on your network."
		"no-webrtc":
			return "This copy can't join by code (its WebRTC library is missing). Use the host's address instead."
	return "The field radio can't be reached. Check your connection, or use the host's address on your network."


func _new_radio() -> Rendezvous:
	var r := Rendezvous.new()
	r.server = _args.get("rendezvous", RENDEZVOUS_SERVER)
	r.game = "openfire"
	r.version = Updater.current_version()
	add_child(r)
	return r


## The field radio and the network announcements go (the match, once started, keeps its link).
func _stop_radio() -> void:
	if _radio:
		_radio.close()
		_radio.queue_free()
		_radio = null
	if _beacon:
		_beacon.queue_free()
		_beacon = null


func _join(address: String) -> void:
	_close_peer()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address if address != "" else "127.0.0.1", PORT)
	if err != OK:
		_set_status("Could not start a connection (error %d)." % err, LAMP_RED)
		return
	multiplayer.multiplayer_peer = peer
	if _screen == null:
		_show_join()
	_set_status("Connecting to %s…" % address, Kit.AMBER)


## Godot's authentication step: the other computer's `OnlineMatch.hello`. The same version goes on to the match;
## another is turned away with why, on both computers (each makes the same check).
func _on_auth(id: int, data: PackedByteArray) -> void:
	var why := OnlineMatch.check(data)
	if why == "":
		(multiplayer as SceneMultiplayer).complete_auth(id)
		return
	_auth_refused[id] = true
	_refuse_peer.call_deferred(id, why)


func _refuse_peer(id: int, why: String) -> void:
	if multiplayer.is_server():
		multiplayer.multiplayer_peer.disconnect_peer(id)
		_set_status(why, LAMP_RED)  # the host goes on waiting for a player
	else:
		_close_peer()
		_set_status(why, LAMP_RED)


## No version came in time (a game from before the check), or the connection went during the check.
func _on_auth_failed(id: int) -> void:
	if _auth_refused.erase(id):
		return
	var why := "The other computer runs an older Open Fire. You both need the same version (you have %s)." % Updater.current_version()
	if multiplayer.is_server():
		_set_status(why, LAMP_RED)
	else:
		_close_peer()
		_set_status(why, LAMP_RED)


## The bytes the host sends for `entry`: the map file as the host plays it. A random map goes as its tiles too, not as
## its seed for the guest to generate from: the two computers then play the same field whatever their processors make
## of the generator's sums.
func _map_bytes(entry: Dictionary) -> PackedByteArray:
	var id := str(entry.get("id", ""))
	if id.begins_with(CUSTOM_PREFIX):
		return FileAccess.get_file_as_bytes(MapEditor.user_dir().path_join(id.trim_prefix(CUSTOM_PREFIX)))
	if entry.has("rfm"):
		return (entry["rfm"] as RfmMap).to_bytes()
	return FileAccess.get_file_as_bytes(GamePaths.map_file(str(entry.get("path", ""))))


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server() or _pending_map.is_empty():
		return
	rpc_id(id, "net_begin", OnlineMatch.payload(_pending_map, _map_bytes(_pending_map)), Progress.player_name(0), TeamPalette.saved(), FollowCamera.style_wanted())
	_stop_radio()
	_start(_pending_map, Game.Mode.HOST)
	_pending_map = {}


func _on_peer_disconnected(_id: int) -> void:
	if multiplayer.is_server():
		_back_to_menu("The other player left the game.")


## The host's match: its map (`OnlineMatch.payload`), name, team colours and follow camera (for both players).
@rpc("authority", "call_remote", "reliable")
func net_begin(info: Dictionary, host_name: String = "", colors: Array = [], camera: String = "") -> void:
	_peer_name = host_name
	_host_camera = camera
	TeamPalette.use(colors)
	var entry := OnlineMatch.entry_from(info)
	if not entry.is_empty() and not entry.has("rfm"):
		entry = _map_by_id(entry["id"], true)  # sent without its tiles: our own copy (a random map: from its seed)
	if entry.is_empty():
		# Never fall back to another map: the two players would be on different fields.
		_back_to_menu("The host's map (%s) didn't come through whole." % info.get("name", info.get("id", "")))
		return
	if int(info.get("level", 0)) == CUSTOM_LEVEL and info.has("map"):
		OnlineMatch.keep(info["map"], str(entry["name"]), host_name, MapEditor.user_dir())
	_stop_radio()
	if not _start(entry, Game.Mode.CLIENT):
		return
	rpc_id(1, "net_client_ready", Progress.player_name(0))


@rpc("any_peer", "call_remote", "reliable")
func net_client_ready(client_name: String = "") -> void:
	if _game:
		_game.set_seat_name(1, client_name)
		# Cells destroyed before the client finished loading.
		for row in MapWorld.ROWS:
			for col in MapWorld.COLS:
				var s := _game.world.cell_stage(col, row)
				if s != MapWorld.Stage.INTACT:
					_game.rpc_id(multiplayer.get_remote_sender_id(), "net_cell", col, row, s, false)
		_game.net_ready = true


func _screenshot_later() -> void:
	await get_tree().create_timer(float(_args.get("shot-delay", "4"))).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_args["shot"])
	print("screenshot: ", _args["shot"])
	get_tree().quit()


## `--fps[=<seconds>]`: after 3 s of warm-up, measure for 5 s (or as many as given) with vertical sync off, print
## what a frame costs and quit:
## - the frame rate, the mean frame and the slow ones (the slowest 1 %, the slowest, and how many took over 25 ms);
## - the GPU and CPU time of drawing, per viewport: a match is drawn in each player's own (`PlayerView`), and the
##   window's viewport only copies those to the screen, so the window's alone says next to nothing;
## - the scripts: the slowest `_process` and `_physics_process` step of each second (that is what Godot's monitors
##   hold, not a mean), averaged over the seconds;
## - what was drawn, and how long the match took to load.
## The window has to be in front and in view: the system stops drawing one that isn't.
func _measure_fps() -> void:
	var seconds := float(_args["fps"]) if _args["fps"].is_valid_float() else 5.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var views := {"window": get_viewport().get_viewport_rid()}
	if _game:
		for seat in _game.seats:
			if seat.view:
				views["player %d" % (seat.slot + 1)] = seat.view.viewport.get_viewport_rid()
	for rid: RID in views.values():
		RenderingServer.viewport_set_measure_render_time(rid, true)
	await get_tree().create_timer(3.0).timeout
	var frames := PackedFloat32Array()
	var gpu := {}
	var cpu := {}
	var scripts := {"proc": 0.0, "phys": 0.0}
	var last := Time.get_ticks_usec()
	var t0 := last
	while Time.get_ticks_usec() - t0 < seconds * 1_000_000.0:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		for k: String in views:
			gpu[k] = gpu.get(k, 0.0) + RenderingServer.viewport_get_measured_render_time_gpu(views[k])
			cpu[k] = cpu.get(k, 0.0) + RenderingServer.viewport_get_measured_render_time_cpu(views[k])
		scripts["proc"] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		scripts["phys"] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var n := maxi(frames.size(), 1)
	var mean := (last - t0) / 1000.0 / n
	var sorted := frames.duplicate()
	sorted.sort()
	var slow := 0
	for f in frames:
		if f > 25.0:
			slow += 1
	print("fps: %.1f (%.2f ms a frame; slowest 1 %%: %.2f ms, slowest: %.2f ms, over 25 ms: %d of %d)" % [
		1000.0 / mean, mean, sorted[mini(int(n * 0.99), sorted.size() - 1)] if not sorted.is_empty() else 0.0,
		sorted[-1] if not sorted.is_empty() else 0.0, slow, n])
	var gpu_all := 0.0
	var cpu_all := 0.0
	for k: String in views:
		print("   %-9s gpu %5.2f ms · render cpu %5.2f ms" % [k, gpu[k] / n, cpu[k] / n])
		gpu_all += gpu[k] / n
		cpu_all += cpu[k] / n
	print("   %-9s gpu %5.2f ms · render cpu %5.2f ms" % ["in all", gpu_all, cpu_all])
	print("   scripts: slowest process step %.2f ms · slowest physics step %.2f ms (per second, averaged)" % [scripts["proc"] / n, scripts["phys"] / n])
	print("   drawn: %d draw calls · %d objects · %d primitives · window %s%s" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		DisplayServer.window_get_size(), " · match loaded in %d ms" % _match_load_ms if _match_load_ms > 0 else ""])
	get_tree().quit()
