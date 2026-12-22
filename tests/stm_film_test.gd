## The film converter (`StmFilm`): a hand-made Cinepak key frame decodes to the exact pixels (V1 and V4 blocks, a
## colour codebook entry), an inter frame keeps the skipped block and redraws the other, and a two-frame .STM becomes
## 0001.jpg, 0002.jpg and audio.wav with the right size and sound.
##   Godot --headless --path . -s tests/stm_film_test.gd
extends "res://tests/test_base.gd"

const Fixture := preload("res://tests/disc_fixture.gd")

func _px(img: Image, x: int, y: int, r: int, g: int, b: int, what: String) -> void:
	var c := img.get_pixel(x, y)
	var got := [c.r8, c.g8, c.b8]
	_check(got == [r, g, b], "%s: pixel (%d, %d) is %s, want %s" % [what, x, y, got, [r, g, b]])


func _init() -> void:
	verbose = false


func _initialize() -> void:
	var frames := Fixture.cinepak_frames()
	var d := StmFilm.Cinepak.new(8, 4)
	_check(d.decode(frames[0], 0, frames[0].size()), "the key frame decodes")
	var img := d.frame
	# Block 0, V1 entry 1: each of its four values fills a 2×2 quarter.
	_px(img, 0, 0, 10, 10, 10, "V1 top left")
	_px(img, 3, 1, 20, 20, 20, "V1 top right")
	_px(img, 1, 2, 30, 30, 30, "V1 bottom left")
	_px(img, 2, 3, 40, 40, 40, "V1 bottom right")
	# Block 1, V4 entries 0, 1, 1, 0.
	_px(img, 4, 0, 200, 200, 200, "V4 entry 0, its first pixel")
	_px(img, 5, 0, 0, 0, 0, "V4 entry 0, its second pixel")
	_px(img, 5, 1, 200, 200, 200, "V4 entry 0, its last pixel")
	_px(img, 6, 0, 30, 50, 90, "V4 colour entry (Y 50, U 20, V −10)")
	_px(img, 4, 2, 30, 50, 90, "V4 bottom left")
	_px(img, 7, 3, 200, 200, 200, "V4 bottom right")
	_check(d.decode(frames[1], 0, frames[1].size()), "the inter frame decodes")
	_px(img, 1, 1, 10, 10, 10, "a skipped block keeps its picture")
	_px(img, 5, 1, 100, 100, 100, "the redrawn block takes V1 entry 0")

	var film := Fixture.film()
	var info := StmFilm.info(film)
	_check(info.get("width") == 8 and info.get("height") == 4 and info.get("frames") == 2 and is_equal_approx(info.get("fps", 0.0), 15.0),
		"the film's header is read: %s" % info)
	var out := OS.get_user_data_dir().path_join("stm-film-test")
	OriginalImport._remove_tree(out)
	_check(StmFilm.convert(film, out) == 2, "both frames are written")
	var first := Image.load_from_file(out.path_join("0001.jpg"))
	_check(first != null and first.get_size() == Vector2i(8, 4), "frames keep the film's size")
	_check(FileAccess.file_exists(out.path_join("0002.jpg")), "frames are numbered from 0001")
	var wav := FileAccess.get_file_as_bytes(out.path_join("audio.wav"))
	_check(wav.size() == 44 + 400, "the sound is written as a WAV (%d bytes)" % wav.size())
	_check(wav.size() >= 44 and wav.decode_u32(24) == 22050 and wav.decode_u16(22) == 2, "at the film's rate and channels")
	# A grey film (the title's flames) takes the header's palette; Windows' ten colours at either end stay out of it.
	_check(StmFilm.palette(film).is_empty() and not info["grey"], "a colour film has no palette")
	var grey := film.duplicate()
	grey.encode_u16(0xB8 + 0x8C + 14, 40)
	for n in 256:
		grey[StmFilm.PALETTE_AT + n * 4] = 7
		grey[StmFilm.PALETTE_AT + n * 4 + 1] = n / 2
		grey[StmFilm.PALETTE_AT + n * 4 + 2] = n
	var ramp := StmFilm.palette(grey)
	_check(StmFilm.info(grey)["grey"] and ramp.size() == 256, "40 bits a pixel is a grey film, with a palette")
	_check(ramp[100] == Color8(100, 50, 7), "stored blue, green, red")
	_check(ramp[0] == ramp[10] and ramp[255] == ramp[245], "the system colours give way to the ramp's ends")
	var fire := StmFilm.Cinepak.new(4, 4, ramp)
	fire._strip(0)
	fire._codebook(PackedByteArray([100, 100, 100, 100]), 0, 4, 0x26, fire._v1[0], true)
	_check(fire._v1[0].get_pixel(0, 0) == Color8(100, 50, 7), "a grey block is drawn in it")
	_check(StmFilm.convert(PackedByteArray([1, 2, 3]), out) == -1, "something that isn't a film is refused")
	OriginalImport._remove_tree(out)

	for f in failures:
		push_error(f)
	print("OK" if failures.is_empty() else "FAIL (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)
