## The console's screen while a player is in the motor pool, laid out as the original's (`sub_414E50`): a dark grid
## with the chosen vehicle's icon and how many are left, the ammo it comes out with, and a gamepad whose two buttons
## are wired to what they do there: the arrow up (take it out) and the globe (the map). It sits in the console bay
## behind the vehicle's plates (`BottomBar`), which slide up over it. Drawn here; no original art.
class_name PoolScreen
extends Control

## The design's height; everything below is in these units, scaled to the bay.
const DESIGN := Vector2(242, 46)
const GLASS := Color("1b1c3c")
const GRID := Color("3c4068")
const DIGIT := Color("e0141c")
const WIRE := Color("ffe95a")
const PAD := Color("3a3c44")
## Which of a digit's seven segments are lit: top, top left, top right, middle, bottom left, bottom right, bottom.
const SEGMENTS := ["1110111", "0010010", "1011101", "1011011", "0111010", "1101011", "1101111", "1010010", "1111111", "1111011"]
## The round each vehicle's weapons fire (Projectiles weapon keys; "mine" for the ASV's mines), by stats label.
const AMMO_MODELS := {
	"jeep": {"Grenades": "grenade"},
	"tank": {"Shells": "tankShell"},
	"helicopter": {"Shells": "heliShell", "Missiles": "heliMissile"},
	"asv": {"Missiles": "asvMissile", "Mines": "mine"},
}

var team := 0
var stats := {}
var kind := ""
## How many of `kind` are left.
var left := 0
## [weapon key, rounds] for each of `kind`'s weapons.
var ammo: Array = []
var _icons: Array[Control] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_place_icons)


func show_vehicle(p_kind: String, p_left: int) -> void:
	if p_kind == kind and p_left == left:
		return
	left = p_left
	if p_kind != kind:
		kind = p_kind
		# The rounds are 3D viewports: rebuilt only when the vehicle changes.
		for icon in _icons:
			icon.queue_free()
		_icons.clear()
		ammo.clear()
		var st: Dictionary = stats.get(kind, {})
		for pre: String in ["primary", "secondary"]:
			var label: Variant = st.get(pre + "AmmoLabel")
			if label == null:
				continue
			var weapon: String = AMMO_MODELS.get(kind, {}).get(str(label), "tankShell")
			ammo.append([weapon, int(st[pre + "AmmoMax"])])
			var icon := AmmoModel.new(weapon, team, Vector2(48, 28), 0.9)
			_icons.append(icon)
			add_child(icon)
		_place_icons()
	queue_redraw()


func _unit() -> float:
	return minf(size.x / DESIGN.x, size.y / DESIGN.y)


## A design point in this control.
func _at(x: float, y: float) -> Vector2:
	return (size - DESIGN * _unit()) * 0.5 + Vector2(x, y) * _unit()


func _place_icons() -> void:
	var k := _unit()
	for i in _icons.size():
		_icons[i].position = _at(14 + i * 64, 26)
		_icons[i].size = Vector2(26, 15) * k
	queue_redraw()


func _draw() -> void:
	var k := _unit()
	BottomBar.bevel(self, Rect2(Vector2.ZERO, size), k, BottomBar.METAL_DARK, false)
	var glass := Rect2(Vector2.ZERO, size).grow(-3.0 * k)
	var tube := StyleBoxFlat.new()
	tube.bg_color = GLASS
	tube.set_corner_radius_all(int(9 * k))
	tube.border_color = BottomBar.OUTLINE
	tube.set_border_width_all(int(maxf(1.0, k)))
	draw_style_box(tube, glass)
	var step := 6.0 * k
	var corner := 3.0 * k  # the lines stop short of the glass's rounded corners
	var x := glass.position.x + step
	while x < glass.end.x - 1.0:
		var near := minf(x - glass.position.x, glass.end.x - x)
		var dy := corner if near < 9.0 * k else k
		draw_line(Vector2(x, glass.position.y + dy), Vector2(x, glass.end.y - dy), GRID, maxf(1.0, 0.5 * k))
		x += step
	var y := glass.position.y + step
	while y < glass.end.y - 1.0:
		var near := minf(y - glass.position.y, glass.end.y - y)
		var dx := corner if near < 9.0 * k else k
		draw_line(Vector2(glass.position.x + dx, y), Vector2(glass.end.x - dx, y), GRID, maxf(1.0, 0.5 * k))
		y += step
	for c: Vector2 in [Vector2(3, 3), Vector2(size.x / k - 3, 3), Vector2(3, size.y / k - 3), Vector2(size.x / k - 3, size.y / k - 3)]:
		BottomBar.bolt(self, c * k, 1.8 * k)
	var tex := VehicleIcons.texture(kind)
	if tex:
		draw_texture_rect(tex, Rect2(_at(17, 4), Vector2(20, 20) * k), false)
	_number(left, 44, 7, k)
	for i in ammo.size():
		_number(ammo[i][1], 42 + i * 64, 28, k)
	_gamepad(k)


## `n` in red lamp digits from (x, y), each 7 wide and 12 high.
func _number(n: int, x: float, y: float, k: float) -> void:
	for ch in str(n):
		var lit: String = SEGMENTS[int(ch)]
		var w := 7.0
		var h := 12.0
		var t := 2.0
		var bars := [Rect2(0, 0, w, t), Rect2(0, 0, t, h * 0.5 + t * 0.5), Rect2(w - t, 0, t, h * 0.5 + t * 0.5), Rect2(0, (h - t) * 0.5, w, t),
			Rect2(0, (h - t) * 0.5, t, h * 0.5 + t * 0.5), Rect2(w - t, (h - t) * 0.5, t, h * 0.5 + t * 0.5), Rect2(0, h - t, w, t)]
		for i in 7:
			if lit[i] == "1":
				var r: Rect2 = bars[i]
				draw_rect(Rect2(_at(x + r.position.x, y + r.position.y), r.size * k), DIGIT)
		x += w + 2.0


## The gamepad: the cross to choose with, and its red and blue buttons wired to the arrow and the globe.
func _gamepad(k: float) -> void:
	var cross := _at(170, 13)
	var buttons := _at(212, 13)
	var red := _at(208, 14)
	var blue := _at(217, 14)
	draw_rect(Rect2(_at(170, 7), Vector2(42, 10) * k), PAD.darkened(0.25))
	for c: Vector2 in [cross, buttons]:
		draw_circle(c, 10.6 * k, BottomBar.OUTLINE)
		draw_circle(c, 10.0 * k, PAD)
		draw_arc(c, 9.4 * k, deg_to_rad(180), deg_to_rad(290), 16, PAD.lightened(0.25), maxf(1.0, 0.8 * k))
	for arm: Vector2 in [Vector2(13, 4.4), Vector2(4.4, 13)]:
		draw_rect(Rect2(cross - arm * 0.5 * k - Vector2.ONE * 0.6 * k, (arm + Vector2.ONE * 1.2) * k), BottomBar.OUTLINE)
	for arm: Vector2 in [Vector2(13, 4.4), Vector2(4.4, 13)]:
		draw_rect(Rect2(cross - arm * 0.5 * k, arm * k), PAD.lightened(0.32))
	var go := Rect2(_at(182, 26), Vector2(17, 16) * k)
	var globe := Rect2(_at(209, 26), Vector2(17, 16) * k)
	draw_line(red, Vector2(go.get_center().x, go.position.y), WIRE, maxf(1.0, 0.8 * k))
	draw_line(blue, Vector2(blue.x, globe.position.y), WIRE, maxf(1.0, 0.8 * k))
	for b: Array in [[red, Color("e8202a")], [blue, Color("2f6bff")]]:
		draw_circle(b[0], 2.8 * k, BottomBar.OUTLINE)
		draw_circle(b[0], 2.1 * k, b[1])
		draw_circle((b[0] as Vector2) - Vector2(0.6, 0.6) * k, 0.7 * k, Color(1, 1, 1, 0.6))
	for r: Array in [[go, Color("f03a10")], [globe, Color("3f9bd9")]]:
		draw_rect(r[0], WIRE)
		draw_rect((r[0] as Rect2).grow(-maxf(1.0, 0.9 * k)), r[1])
	var c := go.get_center()
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5.5) * k, c + Vector2(5.5, 0.5) * k, c + Vector2(2.4, 0.5) * k,
		c + Vector2(2.4, 5) * k, c + Vector2(-2.4, 5) * k, c + Vector2(-2.4, 0.5) * k, c + Vector2(-5.5, 0.5) * k]), WIRE)
	c = globe.get_center()
	var line := Color("12406e")
	var thin := maxf(1.0, 0.7 * k)
	draw_circle(c, 5.6 * k, Color("7cc4f0"))
	draw_arc(c, 5.6 * k, 0, TAU, 28, line, thin)
	draw_line(c + Vector2(-5.6, 0) * k, c + Vector2(5.6, 0) * k, line, thin)
	draw_line(c + Vector2(0, -5.6) * k, c + Vector2(0, 5.6) * k, line, thin)
	for side in [-1.0, 1.0]:
		draw_line(c + Vector2(-4.7, 3.0 * side) * k, c + Vector2(4.7, 3.0 * side) * k, line, thin)
		var meridian := PackedVector2Array()
		for i in 9:
			var a := lerpf(-PI / 2, PI / 2, i / 8.0)
			meridian.append(c + Vector2(cos(a) * 2.9 * side, sin(a) * 5.6) * k)
		draw_polyline(meridian, line, thin)
