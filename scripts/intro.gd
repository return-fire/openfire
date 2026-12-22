## The original's opening, between the launcher and the title: the makers' logos and the title film, from the player's
## own copy (`GamePaths.media()`/intro/, written by `OriginalImport`). Order, fades and times are its title script's
## (RFire.bin `0x451C40`: a handler, a file, then hold, fade in and fade out in milliseconds). As there, any key or
## a left click (here a pad button too) skips all of it. A part this copy lacks is left out; Configure → Startup turns
## the whole intro off.
class_name Intro
extends CanvasLayer

signal finished

## Set to true to go straight to the title.
const SKIP_SETTING := "skip_intro"
## Each part's name under intro/ (a film's folder or a still's .png), then seconds of hold (stills), fade in and out.
const PARTS := [
	["emi", 1.0, 1.0, 0.5],
	["gti", 1.5, 1.0, 0.5],
	["twi", 0.0, 0.0, 0.5],
	["prolific", 0.0, 0.0, 0.5],
	["silent", 2.5, 0.5, 0.5],
	["rf", 0.0, 0.0, 0.0],
]
## The script opens on black this long.
const LEAD := 0.5
## Longest step a fade takes at once, so a slow frame (the window growing) doesn't swallow it.
const MAX_STEP := 0.1
## Keys that only modify another (Alt+Enter, a screenshot's Cmd+Shift): they don't skip.
const MODIFIERS := [KEY_ALT, KEY_META, KEY_CTRL, KEY_SHIFT]

enum Phase { LEAD_IN, FADE_IN, HOLD, FADE_OUT }

var _parts: Array = []
var _at := -1
var _phase := Phase.LEAD_IN
var _time := 0.0
var _done := false
## The part's picture on its own background, faded together.
var _stage := ColorRect.new()
var _still := TextureRect.new()
var _film := FilmRect.new()
var _mouse := Input.MOUSE_MODE_VISIBLE


static func dir() -> String:
	return GamePaths.media().path_join("intro")


## The parts of the intro this copy has, in order.
static func parts() -> Array:
	if not GamePaths.has_media():
		return []
	return PARTS.filter(func(p: Array) -> bool:
		return FilmRect.available(dir().path_join(p[0])) or FileAccess.file_exists(_still_path(p[0])))


static func available() -> bool:
	return not parts().is_empty()


## Whether to play it: there is one, and the player hasn't turned it off.
static func wanted() -> bool:
	return not bool(Progress.setting(SKIP_SETTING, false)) and available()


static func _still_path(part: String) -> String:
	return dir().path_join(part + ".png")


func _ready() -> void:
	layer = 30
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.modulate = Color.BLACK
	add_child(_stage)
	_still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for r: Control in [_still, _film]:
		_stage.add_child(r)
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_film.ended.connect(_enter.bind(Phase.FADE_OUT))
	_parts = parts()
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _exit_tree() -> void:
	Input.mouse_mode = _mouse


func _process(dt: float) -> void:
	if _done:
		return
	_time += minf(dt, MAX_STEP)
	match _phase:
		Phase.LEAD_IN:
			if _time >= LEAD:
				_next()
		Phase.FADE_IN:
			var length: float = _parts[_at][2]
			_light(_time / length if length > 0.0 else 1.0)
			if _time >= length:
				_enter(Phase.HOLD)
		Phase.HOLD:
			if _still.visible and _time >= _parts[_at][1]:
				_enter(Phase.FADE_OUT)
		Phase.FADE_OUT:
			var length: float = _parts[_at][3]
			_light(1.0 - _time / length if length > 0.0 else 0.0)
			if _time >= length:
				_next()


func _enter(phase: Phase) -> void:
	_phase = phase
	_time = 0.0


func _light(share: float) -> void:
	var l := clampf(share, 0.0, 1.0)
	_stage.modulate = Color(l, l, l)


## The next part, dark until its fade in; after the last, done.
func _next() -> void:
	_at += 1
	if _at >= _parts.size():
		_finish()
		return
	var part: String = _parts[_at][0]
	var film := dir().path_join(part)
	_film.visible = FilmRect.available(film)
	_still.visible = not _film.visible
	_stage.color = Color.BLACK
	_light(0.0)
	_enter(Phase.FADE_IN)
	if _film.visible:
		_film.texture = null
		_film.play(film, bool(Progress.setting("sound", true)))
		return
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(_still_path(part))) == OK:
		_still.texture = ImageTexture.create_from_image(img)
		_stage.color = img.get_pixel(0, 0)  # GTI's logo is on white: the whole screen, not a 4:3 card


func _unhandled_input(event: InputEvent) -> void:
	var skip := false
	if event is InputEventKey:
		skip = event.pressed and not event.echo and not event.keycode in MODIFIERS
	elif event is InputEventMouseButton:
		skip = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventJoypadButton:
		skip = event.pressed
	if skip and not _done:
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_film.stop()
	finished.emit()
	queue_free()
