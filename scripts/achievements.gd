## Achievements: definitions, unlocking, running counters (saved in Progress) and the pop-up when one unlocks.
## Each id is stable so it can map 1:1 onto a Steam achievement later; `on_unlocked` is where that call would go.
class_name Achievements
extends RefCounted

## id → {title, text, icon (a symbol name; the badge drawn is `assets/badges/<id>.svg`), stat + goal for counters}.
## Order is the display order.
const LIST := {
	"first_win": {"title": "Flag Bearer", "text": "Bring an enemy flag home for the first time.", "icon": "scores"},
	"level_1": {"title": "Basic Training", "text": "Win every single-player map in level 1.", "icon": "solo"},
	"level_2": {"title": "Corporal", "text": "Win every single-player map in level 2.", "icon": "solo"},
	"level_3": {"title": "Sergeant", "text": "Win every single-player map in level 3.", "icon": "solo"},
	"level_4": {"title": "Lieutenant", "text": "Win every single-player map in level 4.", "icon": "solo"},
	"level_5": {"title": "Captain", "text": "Win every single-player map in level 5.", "icon": "solo"},
	"level_6": {"title": "Major", "text": "Win every single-player map in level 6.", "icon": "solo"},
	"level_7": {"title": "Colonel", "text": "Win every single-player map in level 7.", "icon": "solo"},
	"level_8": {"title": "Brigadier", "text": "Win every single-player map in level 8.", "icon": "solo"},
	"level_9": {"title": "General", "text": "Win every single-player map in level 9.", "icon": "solo"},
	"campaign": {"title": "Grand Campaign", "text": "Win every single-player map in every level.", "icon": "scores"},
	"last_jeep": {"title": "Last Jeep Standing", "text": "Win with your final jeep, none left in reserve.", "icon": "solo"},
	"flawless": {"title": "Untouchable", "text": "Win a match without losing a single vehicle.", "icon": "check"},
	"blitz": {"title": "Blitz", "text": "Win a map in under three minutes.", "icon": "play"},
	"combined_arms": {"title": "Combined Arms", "text": "Use all four vehicles in one winning match.", "icon": "settings"},
	"turrets_50": {"title": "Turret Buster", "text": "Destroy 50 enemy turrets.", "icon": "host", "stat": "turrets", "goal": 50},
	"turrets_100": {"title": "Turret Wrecker", "text": "Destroy 100 enemy turrets.", "icon": "host", "stat": "turrets", "goal": 100},
	"turrets_200": {"title": "Turret Demolisher", "text": "Destroy 200 enemy turrets.", "icon": "host", "stat": "turrets", "goal": 200},
	"demolition": {"title": "Demolition Crew", "text": "Destroy 500 enemy structures.", "icon": "editor", "stat": "structures", "goal": 500},
	"road_rage": {"title": "Road Rage", "text": "Run over 25 soldiers.", "icon": "controls", "stat": "crushed", "goal": 25},
	"hotseat_win": {"title": "Bragging Rights", "text": "Win a hotseat match.", "icon": "hotseat"},
	"online_win": {"title": "Long-Distance Victory", "text": "Win an online match.", "icon": "online"},
	"cpu_easy": {"title": "Sparring Partner", "text": "Beat the computer on Easy.", "icon": "cpu"},
	"cpu_normal": {"title": "Fair Fight", "text": "Beat the computer on Normal.", "icon": "cpu"},
	"cpu_hard": {"title": "Machine Breaker", "text": "Beat the computer on Hard.", "icon": "cpu"},
	"moving_day": {"title": "Moving Day", "text": "Win after carrying your own flag to a new hiding place.", "icon": "check"},
	"minefield": {"title": "Minefield", "text": "Destroy 5 enemy vehicles with your mines.", "icon": "host", "stat": "mine_kills", "goal": 5},
}
const BLITZ_SECONDS := 180.0
## The medal toast's card, in 1280×720 units.
const TOAST_SIZE := Vector2(390, 104)

## Called with the id after an achievement unlocks (hook for Steam, analytics…; `RecompAchievements` uses it).
static var on_unlocked: Array[Callable] = []
## Recomp Launcher shows unlocks itself (`RecompAchievements`): no pop-up of our own.
static var quiet := false
static var _maps: Array = []
## Ids unlocked since `begin_match`, in order (the end screen's new medals).
static var _match_unlocks: Array[String] = []


static func is_unlocked(id: String) -> bool:
	return Progress.section("achievements").has(id)


static func stat(name: String) -> int:
	return int(Progress.section("stats").get(name, 0))


static func unlocked_count() -> int:
	return Progress.section("achievements").size()


## Unlock once (later calls do nothing) and show the pop-up unless `silent`.
static func unlock(id: String, silent: bool = false) -> void:
	if not LIST.has(id) or is_unlocked(id):
		return
	Progress.section("achievements")[id] = int(Time.get_unix_time_from_system())
	Progress.save()
	_match_unlocks.append(id)
	if not silent:
		_toast(id)
	for cb in on_unlocked:
		cb.call(id)


## A match starts: forget the medals of the one before (`match_unlocks`).
static func begin_match() -> void:
	_match_unlocks.clear()


## Achievements unlocked since `begin_match`, in unlock order.
static func match_unlocks() -> Array[String]:
	return _match_unlocks.duplicate()


## Add to a running counter and unlock every achievement whose goal it reaches.
static func add_stat(name: String, amount: int = 1) -> void:
	var stats := Progress.section("stats")
	stats[name] = int(stats.get(name, 0)) + amount
	Progress.save_later()  # written at the end of the match (`Game`), not on every kill
	for id in LIST:
		var a: Dictionary = LIST[id]
		if a.get("stat", "") == name and int(stats[name]) >= int(a["goal"]):
			unlock(id)


## Single-player levels with a "level_N" achievement (win every map in it).
const LEVELS := 9


## A local player won. `info`: mode ("solo" / "hotseat" / "vs_cpu" / "online"), reason ("flag" / "vehicles"), seconds,
## lives (remaining, including the vehicle in play), lost (vehicles lost), kinds_used (set of kinds deployed),
## ai (versus computer: 0 easy, 1 normal, 2 hard), moved_flag (carried its own flag somewhere and dropped it).
static func record_win(info: Dictionary) -> void:
	var flag: bool = info.get("reason", "") == "flag"
	match info.get("mode", ""):
		"hotseat":
			unlock("hotseat_win")
		"online":
			unlock("online_win")
		"vs_cpu":
			unlock(["cpu_easy", "cpu_normal", "cpu_hard"][clampi(int(info.get("ai", 1)), 0, 2)])
	if info.get("moved_flag", false):
		unlock("moving_day")
	if flag:
		unlock("first_win")
		if int((info.get("lives", {}) as Dictionary).get("jeep", 0)) <= 1:
			unlock("last_jeep")
	if int(info.get("lost", 1)) == 0:
		unlock("flawless")
	if float(info.get("seconds", INF)) < BLITZ_SECONDS:
		unlock("blitz")
	if (info.get("kinds_used", {}) as Dictionary).size() >= 4:
		unlock("combined_arms")
	# Campaign progress from the saved best times (record_win in Progress runs first).
	if info.get("mode", "") == "solo" and flag:
		var maps := _all_maps()
		_unlock_levels(maps.filter(func(m) -> bool: return m["playerMode"] == "1player"), false)


## At start-up: award, without pop-ups, what saved progress already proves (wins from before achievements existed).
static func backfill() -> void:
	var maps := _all_maps().filter(func(m) -> bool: return m["playerMode"] == "1player")
	if not Progress.section("best").is_empty():
		unlock("first_win", true)
	_unlock_levels(maps, true)
	for id in LIST:
		var a: Dictionary = LIST[id]
		if a.has("stat") and stat(str(a["stat"])) >= int(a["goal"]):
			unlock(id, true)


## The level of a shipped single-player map (1–LEVELS), or 0 for any other map.
static func solo_level(map_id: String) -> int:
	for m in _all_maps():
		if m["id"] == map_id and m["playerMode"] == "1player":
			return int(m["level"])
	return 0


## The sum of the best times of `level`'s single-player maps (every level's with 0), in seconds; -1 until each of
## them is won.
static func solo_time(level: int = 0) -> float:
	var total := 0.0
	var maps := 0
	for m in _all_maps():
		if m["playerMode"] != "1player" or (level > 0 and int(m["level"]) != level):
			continue
		var t := Progress.best(m["id"])
		if t < 0.0:
			return -1.0
		total += t
		maps += 1
	return total if maps > 0 else -1.0


## "level_N" for each level whose single-player maps all have a best time, "campaign" when they all do.
static func _unlock_levels(solo: Array, silent: bool) -> void:
	if solo.is_empty():
		return
	var won := func(m) -> bool: return Progress.best(m["id"]) >= 0.0
	for level in range(1, LEVELS + 1):
		var maps := solo.filter(func(m) -> bool: return int(m["level"]) == level)
		if not maps.is_empty() and maps.all(won):
			unlock("level_%d" % level, silent)
	if solo.all(won):
		unlock("campaign", silent)


static func _all_maps() -> Array:
	if _maps.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps.json"))
		_maps = d["maps"] if d is Dictionary else []
	return _maps


# ── pop-up ────────────────────────────────────────────────────────────────────


## Slide-in card at the top right, on its own layer above menus and the match; stacks if several unlock at once.
static func _toast(id: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or DisplayServer.get_name() == "headless" or quiet:
		return
	var layer := CanvasLayer.new()
	layer.layer = 40
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(layer)
	var stacked := tree.get_nodes_in_group("achievement_toast").size()
	layer.add_to_group("achievement_toast")
	var card := toast_card(id)
	layer.add_child(card)
	var y := 24.0 + stacked * (TOAST_SIZE.y + 8.0)
	var vw := tree.root.get_visible_rect().size.x
	card.position = Vector2(vw + 10.0, y)
	var tw := layer.create_tween()
	tw.tween_property(card, "position:x", vw - TOAST_SIZE.x - 20.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(4.0)
	tw.tween_property(card, "position:x", vw + 10.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(layer.queue_free)
	if bool(Progress.setting("sound", true)):
		var path := GamePaths.sound_dir().path_join("wav/DING.wav")
		if FileAccess.file_exists(path):
			var snd := AudioStreamPlayer.new()
			snd.stream = Audio._read_wav(FileAccess.get_file_as_bytes(path))
			layer.add_child(snd)
			snd.play()


## The medal card (`art/ui-mockups`, medal earned): a small brushed-steel plate with the achievement's own badge,
## MEDAL EARNED in the plates' red italic, its title and what it was for. `TOAST_SIZE`, top left at the origin.
static func toast_card(id: String) -> Control:
	var a: Dictionary = LIST[id]
	var card := Control.new()
	card.size = TOAST_SIZE
	card.custom_minimum_size = TOAST_SIZE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shadow := Panel.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color8(140, 143, 148)
	s.set_corner_radius_all(6)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 12
	s.shadow_offset = Vector2(0, 6)
	shadow.add_theme_stylebox_override("panel", s)
	shadow.set_anchors_preset(Control.PRESET_FULL_RECT)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(shadow)
	var steel := TextureRect.new()
	steel.texture = Kit.steel(Vector2i(TOAST_SIZE))
	steel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	steel.set_anchors_preset(Control.PRESET_FULL_RECT)
	steel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(steel)
	for edge in [[Control.PRESET_TOP_WIDE, Color(1, 1, 1, 0.35)], [Control.PRESET_BOTTOM_WIDE, Color(0, 0, 0, 0.35)]]:
		var line := ColorRect.new()
		line.color = edge[1]
		line.set_anchors_preset(edge[0])
		if edge[0] == Control.PRESET_TOP_WIDE:
			line.offset_bottom = 2
		else:
			line.offset_top = -2
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(line)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var badge := TextureRect.new()
	badge.texture = Kit.badge(id)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.custom_minimum_size = Vector2(64, 88)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	var head := Label.new()
	head.text = "MEDAL EARNED"
	head.add_theme_font_override("font", Kit.plate_font())
	head.add_theme_font_size_override("font_size", 20)
	head.add_theme_color_override("font_color", Kit.RED)
	text.add_child(head)
	var spaced := FontVariation.new()
	spaced.base_font = Kit.heading_font()
	spaced.spacing_glyph = 1  # .06em
	var title := Label.new()
	title.text = str(a["title"]).to_upper()
	title.add_theme_font_override("font", spaced)
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color8(27, 29, 32))
	text.add_child(title)
	var body := Label.new()
	body.text = str(a["text"])
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 13)
	body.add_theme_color_override("font_color", Color8(43, 45, 49))
	text.add_child(body)
	return card
