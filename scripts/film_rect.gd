## Plays one converted film (`StmFilm.convert`'s layout: numbered JPEGs and audio.wav in a folder) in a rectangle of
## its own, unstretched. `VictoryClip` and `Intro` put it on the screen.
class_name FilmRect
extends TextureRect

## The last frame has been up for its time; it stays on screen.
signal ended

const FPS := 15.0

var _dir := ""
var _frames := PackedStringArray()
var _player := AudioStreamPlayer.new()
var _time := 0.0
var _shown := -1
var _playing := false


## True when `dir` holds a film.
static func available(dir: String) -> bool:
	return FileAccess.file_exists(dir.path_join("0001.jpg"))


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_player)


## Start the film in `dir` from its first frame. Needs to be in the tree.
func play(dir: String, sound: bool = true) -> void:
	stop()
	_dir = dir
	_frames.clear()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".jpg"):
			_frames.append(f)
	_frames.sort()
	_time = 0.0
	_shown = -1
	_playing = true
	var wav := Audio._read_wav(FileAccess.get_file_as_bytes(dir.path_join("audio.wav"))) if sound else null
	if wav:
		_player.stream = wav
		_player.play()


func stop() -> void:
	_playing = false
	_player.stop()


func _process(dt: float) -> void:
	if not _playing:
		return
	_time += dt
	var i := int(_time * FPS)
	if i >= _frames.size():
		_playing = false
		ended.emit()
		return
	if i != _shown:
		_shown = i
		var img := Image.new()  # raw bytes: a developer's frames have the "keep" import
		if img.load_jpg_from_buffer(FileAccess.get_file_as_bytes(_dir.path_join(_frames[i]))) == OK:
			texture = ImageTexture.create_from_image(img)
