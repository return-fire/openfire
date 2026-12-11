## Reads sprites from the original's ART/ART.CAR (the player's own copy, brought in by `OriginalImport`): a "CCBA"
## file of 68-byte sprite entries from 0x10 (+8: pixel data offset, +60/+64: width, height), 8-bit pixels row by
## row, and a 256-colour RGBA palette at 0x286D0 whose alpha byte is 1 for clear.
class_name ArtCar
extends RefCounted

const PATH := "ART/ART.CAR"
const ENTRY_TABLE := 0x10
const ENTRY_SIZE := 68
const PALETTE := 0x286D0
## The vehicle icons the original shows in its fleet lists, 16 px square: game icon name → sprite.
const ICONS := {"jeep": 2161, "heli": 2162, "tank": 2163, "asv": 2164}


## Sprite `index` of `car` as an image, null when the file isn't Art.car or the entry doesn't hold a bitmap.
static func sprite(car: PackedByteArray, index: int) -> Image:
	if car.size() < PALETTE + 1024 or car.slice(0, 4).get_string_from_ascii() != "CCBA":
		return null
	var entry := ENTRY_TABLE + index * ENTRY_SIZE
	if index < 0 or entry + ENTRY_SIZE > car.size():
		return null
	var at := car.decode_s32(entry + 8)
	var w := car.decode_s32(entry + 60)
	var h := car.decode_s32(entry + 64)
	if w <= 0 or h <= 0 or w > 1024 or h > 1024 or at < 0 or at + w * h > car.size():
		return null
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var p := PALETTE + car[at + y * w + x] * 4
			if car[p + 3] != 1:
				img.set_pixel(x, y, Color8(car[p], car[p + 1], car[p + 2]))
	return img
