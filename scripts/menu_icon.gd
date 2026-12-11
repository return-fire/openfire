## Small line icons for menu buttons, drawn in code so they scale crisply and take the button's text colour.
## Kinds: solo, hotseat, cpu, online, host, scores, editor, settings, controls, screen, quit, back, star, dice.
class_name MenuIcon
extends Control

var kind := ""
var color := Color.WHITE:
	set(c):
		color = c
		queue_redraw()


func _init(p_kind: String, px: float = 30.0) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(px, px)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := size.x / 24.0  # icons are designed on a 24-unit grid
	var w := 2.0 * s
	var c := color
	match kind:
		"solo":
			_person(Vector2(12, 0) * s, s, c)
		"hotseat":
			_person(Vector2(8, 1) * s, s * 0.85, c.darkened(0.25))
			_person(Vector2(15, 1) * s, s * 0.85, c)
		"cpu":
			# A person facing a chip.
			_person(Vector2(7, 1) * s, s * 0.85, c)
			var chip := Rect2(Vector2(14, 8) * s, Vector2(8, 8) * s)
			draw_rect(chip, c, false, w * 0.8)
			draw_rect(Rect2(Vector2(16.5, 10.5) * s, Vector2(3, 3) * s), c)
			for i in 3:
				var t := (15.6 + i * 2.4) * s
				draw_line(Vector2(t, 6 * s), Vector2(t, 8 * s), c, w * 0.6)
				draw_line(Vector2(t, 16 * s), Vector2(t, 18 * s), c, w * 0.6)
				draw_line(Vector2(12 * s, t), Vector2(14 * s, t), c, w * 0.6)
				draw_line(Vector2(22 * s, t), Vector2(24 * s, t), c, w * 0.6)
		"online":
			var o := Vector2(12, 12) * s
			draw_arc(o, 9 * s, 0, TAU, 40, c, w, true)
			draw_set_transform(o, 0, Vector2(0.45, 1))
			draw_arc(Vector2.ZERO, 9 * s, 0, TAU, 40, c, w / 0.45 * 0.5, true)
			draw_set_transform(Vector2.ZERO)
			draw_line(o + Vector2(-9, 0) * s, o + Vector2(9, 0) * s, c, w, true)
			draw_line(o + Vector2(-7.6, -4.5) * s, o + Vector2(7.6, -4.5) * s, c, w * 0.8, true)
			draw_line(o + Vector2(-7.6, 4.5) * s, o + Vector2(7.6, 4.5) * s, c, w * 0.8, true)
		"scores":
			draw_colored_polygon(_scaled([Vector2(6, 3), Vector2(18, 3), Vector2(17.4, 9), Vector2(15, 13),
				Vector2(12, 14.2), Vector2(9, 13), Vector2(6.6, 9)], s), c)
			draw_arc(Vector2(6, 7) * s, 3 * s, PI * 0.5, PI * 1.5, 12, c, w, true)
			draw_arc(Vector2(18, 7) * s, 3 * s, -PI * 0.5, PI * 0.5, 12, c, w, true)
			draw_rect(Rect2(Vector2(10.8, 14) * s, Vector2(2.4, 4) * s), c)
			draw_rect(Rect2(Vector2(7.5, 18) * s, Vector2(9, 3) * s), c)
		"editor":
			for i in 3:
				for j in 3:
					draw_rect(Rect2(Vector2(3 + i * 5.2, 5 + j * 5.2) * s, Vector2(4.4, 4.4) * s), c * Color(1, 1, 1, 0.55 if (i + j) % 2 else 0.9))
			var a := Vector2(22, 3) * s
			var b := Vector2(11, 14) * s
			draw_line(a, b, c.lightened(0.2), 3.2 * s, true)
			draw_colored_polygon(PackedVector2Array([b + Vector2(-1.6, -1.6) * s, b + Vector2(1.6, 1.6) * s, b + Vector2(-3, 3) * s]), c.lightened(0.2))
		"settings":
			var o := Vector2(12, 12) * s
			var pts := PackedVector2Array()
			for i in 48:
				var t := float(i) / 48.0 * TAU
				var tooth := 1.0 if fmod(float(i), 6.0) < 3.0 else 0.0
				pts.append(o + Vector2(cos(t), sin(t)) * (7.5 + tooth * 2.5) * s)
			draw_colored_polygon(pts, c)
			draw_circle(o, 3.2 * s, Color(0.1, 0.1, 0.09))
		"controls":
			var pad := Rect2(Vector2(2, 7) * s, Vector2(20, 11) * s)
			draw_rect(pad, c, false, w)
			draw_line(Vector2(5.5, 12.5) * s, Vector2(10.5, 12.5) * s, c, w)
			draw_line(Vector2(8, 10) * s, Vector2(8, 15) * s, c, w)
			draw_circle(Vector2(15.5, 11) * s, 1.4 * s, c)
			draw_circle(Vector2(18.5, 14) * s, 1.4 * s, c)
		"screen":
			draw_rect(Rect2(Vector2(2, 4) * s, Vector2(20, 13) * s), c, false, w)
			draw_line(Vector2(12, 17) * s, Vector2(12, 20) * s, c, w)
			draw_line(Vector2(7, 21) * s, Vector2(17, 21) * s, c, w)
		"host":
			var o := Vector2(12, 13) * s
			draw_circle(o, 2.2 * s, c)
			for r in [5.5, 9.5]:
				draw_arc(o, r * s, -PI * 0.8, -PI * 0.2, 16, c, w, true)
			draw_line(o, Vector2(12, 22) * s, c, w)
		"sound":
			draw_colored_polygon(_scaled([Vector2(3, 9), Vector2(7, 9), Vector2(12, 4.5), Vector2(12, 19.5), Vector2(7, 15), Vector2(3, 15)], s), c)
			var o := Vector2(12.5, 12) * s
			for r in [4.5, 8.0]:
				draw_arc(o, r * s, -PI * 0.3, PI * 0.3, 12, c, w, true)
		"lock":
			draw_arc(Vector2(12, 10) * s, 4.5 * s, PI, TAU, 16, c, w, true)
			draw_line(Vector2(7.5, 10) * s, Vector2(7.5, 12) * s, c, w)
			draw_line(Vector2(16.5, 10) * s, Vector2(16.5, 12) * s, c, w)
			draw_rect(Rect2(Vector2(5, 12) * s, Vector2(14, 9) * s), c)
		"star":
			var pts: Array = []
			for i in 10:
				var a := -PI / 2 + i * PI / 5
				pts.append(Vector2(12, 12.6) + Vector2(cos(a), sin(a)) * (10.0 if i % 2 == 0 else 4.2))
			draw_colored_polygon(_scaled(pts, s), c)
		"dice":
			draw_rect(Rect2(Vector2(4, 4) * s, Vector2(16, 16) * s), c, false, w)
			for p in [Vector2(8.5, 8.5), Vector2(12, 12), Vector2(15.5, 15.5)]:
				draw_circle(p * s, 1.6 * s, c)
		"check":
			draw_polyline(_scaled([Vector2(4, 12.5), Vector2(9.5, 18), Vector2(20, 6)], s), c, 2.6 * s, true)
		"play":
			draw_colored_polygon(_scaled([Vector2(7, 4), Vector2(20, 12), Vector2(7, 20)], s), c)
		"quit", "back":
			var q := PackedVector2Array([Vector2(13, 4), Vector2(4, 4), Vector2(4, 20), Vector2(13, 20)])
			for i in q.size():
				q[i] *= s
			draw_polyline(q, c, w, true)
			var y := 12 * s
			var dir := 1.0 if kind == "quit" else -1.0
			var x0 := (9.0 if kind == "quit" else 21.0) * s
			var x1 := (21.0 if kind == "quit" else 9.0) * s
			draw_line(Vector2(x0, y), Vector2(x1, y), c, w, true)
			draw_line(Vector2(x1, y), Vector2(x1 - dir * 4 * s, y - 4 * s), c, w, true)
			draw_line(Vector2(x1, y), Vector2(x1 - dir * 4 * s, y + 4 * s), c, w, true)


func _person(top: Vector2, s: float, c: Color) -> void:
	draw_circle(top + Vector2(0, 7) * s, 4.2 * s, c)
	var body := PackedVector2Array()
	for i in 17:
		var t := PI + float(i) / 16.0 * PI
		body.append(top + Vector2(0, 21) * s + Vector2(cos(t) * 8.0, sin(t) * 7.0) * s)
	draw_colored_polygon(body, c)


static func _scaled(pts: Array, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p * s)
	return out
