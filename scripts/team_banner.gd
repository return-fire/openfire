## A team's banner, after the original's (`Title/BanBH.bmp`, `BanGH.bmp`): a ribbon with swallow-tail ends in the
## team's picked colour (`TeamPalette`; brown and green use the original ribbons) and the crest (a gold shield with a
## flag inside laurels) in the middle. `dim` greys it (the loser).
class_name TeamBanner
extends Control

var team := 0
var dim := false


func _init(p_team: int = 0) -> void:
	team = p_team
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(300, 130)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var preset: int = TeamPalette.chosen()[clampi(team, 0, 1)]
	var face: Color
	var fold: Color
	if preset < Kit.RIBBON.size():
		face = Kit.RIBBON[preset][0]
		fold = Kit.RIBBON[preset][1]
	else:
		var p: Dictionary = TeamPalette.PRESETS[preset]
		face = (p["paint"] as Color).lerp(p["ui"], 0.45)
		fold = face.darkened(0.3)
	if dim:
		face = Color(face.get_luminance(), face.get_luminance(), face.get_luminance()).darkened(0.25)
		fold = Color(fold.get_luminance(), fold.get_luminance(), fold.get_luminance()).darkened(0.25)
	# Ribbon in a 360×104 frame, scaled to the control (as in the mockups).
	var sx := w / 360.0
	var sy := h / 104.0
	var pts := func(a: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in a:
			out.append(Vector2(p[0] * sx, p[1] * sy))
		return out
	draw_colored_polygon(pts.call([[0, 34], [70, 34], [70, 92], [0, 92], [22, 63]]), fold)
	draw_colored_polygon(pts.call([[360, 34], [290, 34], [290, 92], [360, 92], [338, 63]]), fold)
	draw_colored_polygon(pts.call([[70, 34], [82, 24], [82, 82], [70, 92]]), Color(0, 0, 0, 0.4))
	draw_colored_polygon(pts.call([[290, 34], [278, 24], [278, 82], [290, 92]]), Color(0, 0, 0, 0.4))
	draw_rect(Rect2(82 * sx, 24 * sy, 196 * sx, 58 * sy), face)
	draw_rect(Rect2(82 * sx, 24 * sy, 196 * sx, 8 * sy), Color(1, 1, 1, 0.18))
	# The crest, as tall as the banner, centred.
	var side := h
	var crest_rect := Rect2((w - side) / 2.0, 0, side, side)
	draw_texture_rect(Kit.CREST, crest_rect, false, Color(0.6, 0.6, 0.6) if dim else Color.WHITE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
