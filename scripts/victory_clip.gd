## Level-end victory film (web `gameEndOverlay.ts` / `gameEndClips.ts`): the original's Win clips, fixed per level,
## played before the result screen. Frames and sound come from the player's disc (`GamePaths.media()`/<clip>/); without
## them the film is skipped. Any key skips it. Shown as the agreed mockup (`art/ui-mockups`, victory film; 1280×720):
## the 4:3 film unstretched in a bunker frame on the wall, camo either side, a grey strip along the bottom.
class_name VictoryClip
extends CanvasLayer

signal finished

## `dword_451BE8`: level (LEVL − 1, clamped 0–9) → clip.
const CLIP_BY_LEVEL := [0, 1, 1, 1, 1, 2, 2, 2, 3, 3]
const CLIPS := ["win1", "win2", "win3", "win"]
const FPS := 15.0
## The bunker frame round the film, centred above the strip.
const FRAME_SIZE := Vector2(928, 584)
const STRIP_H := Kit.BAR_H
const CAMO_W := 160.0

var _dir := ""
var _frames: PackedStringArray
var _rect := TextureRect.new()
var _player := AudioStreamPlayer.new()
var _time := 0.0
var _shown := -1
var _done := false


static func dir_for_level(level: int) -> String:
	var clip: String = CLIPS[CLIP_BY_LEVEL[clampi(level - 1, 0, 9)]]
	return GamePaths.media().path_join(clip)


static func available(level: int) -> bool:
	return DirAccess.dir_exists_absolute(dir_for_level(level)) and not DirAccess.get_files_at(dir_for_level(level)).is_empty()


func setup(level: int) -> void:
	layer = 30
	_dir = dir_for_level(level)
	for f in DirAccess.get_files_at(_dir):
		if f.ends_with(".jpg"):
			_frames.append(f)
	_frames.sort()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.add_child(Kit.backdrop(CAMO_W))  # the wall, camo panels left and right down to the strip
	# The frame, centred in the space above the strip; the film in its black screen, 4:3 and not stretched.
	var area := Control.new()
	area.set_anchors_preset(Control.PRESET_FULL_RECT)
	area.offset_bottom = -STRIP_H
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(area)
	var frame := Bunker.new("", 0, 0)
	frame.anchor_left = 0.5
	frame.anchor_right = 0.5
	frame.anchor_top = 0.5
	frame.anchor_bottom = 0.5
	frame.offset_left = -FRAME_SIZE.x / 2.0
	frame.offset_right = FRAME_SIZE.x / 2.0
	frame.offset_top = -FRAME_SIZE.y / 2.0
	frame.offset_bottom = FRAME_SIZE.y / 2.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(frame)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.content.add_child(_rect)
	root.add_child(PauseMenu.hint_strip("Any key skips · the result follows", STRIP_H, 20))
	add_child(_player)
	var wav := Audio._read_wav(FileAccess.get_file_as_bytes(_dir.path_join("audio.wav")))
	if wav:
		_player.stream = wav
		_player.play()


func _process(dt: float) -> void:
	if _done:
		return
	_time += dt
	var i := int(_time * FPS)
	if i >= _frames.size():
		_finish()
		return
	if i != _shown:
		_shown = i
		var img := Image.new()  # raw bytes: the frames ship as is ("keep" import)
		if img.load_jpg_from_buffer(FileAccess.get_file_as_bytes(_dir.path_join(_frames[i]))) == OK:
			_rect.texture = ImageTexture.create_from_image(img)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and _time > 0.3:
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_player.stop()
	finished.emit()
	queue_free()
