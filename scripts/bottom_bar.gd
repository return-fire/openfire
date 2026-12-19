## The in-game console along the bottom of a player's view. It follows the original's layout in our own low-poly
## style: a steel rail across the top over low-poly camouflage side panels, and a raised centre console on a plinth
## that holds the radar plate (hinged on the left) and the gauge plate (fuel and ammo wells, LEDs, the jeep beacon).
## Armour is the radar's damage dot. The jeep has no radar: its plate shows the dash dial from its console art
## (tile 1944) instead. Everything is drawn here; no original art.
##
## It stays lit and in place between the match and the motor pool, as the original's does: only the view above it
## fades. In the pool the bay shows the pool's screen (`PoolScreen`); as the lift starts up with a vehicle its plates
## slide up over that, dark and empty, and once it is up on its pad the radar comes on and the gauges fill. Back in the
## pool the radar goes dark and the plates drop out of the way.
class_name BottomBar
extends Control

const METAL := Color(0.44, 0.47, 0.57)
const METAL_LIGHT := Color(0.66, 0.7, 0.8)
const METAL_DARK := Color(0.28, 0.3, 0.38)
const OUTLINE := Color(0.12, 0.13, 0.18)
const WELL := Color(0.07, 0.08, 0.12)
## Camouflage bands, dark to light: olive drab, olive, khaki, earth.
const CAMO := [Color(0.25, 0.29, 0.16), Color(0.36, 0.4, 0.21), Color(0.52, 0.45, 0.29), Color(0.42, 0.3, 0.19)]
## Design sizes at scale 1 (hotseat); solo draws everything 144 / 128 larger.
const DESIGN_H := 128.0
const RAIL := 18.0
const PLINTH := 12.0
const CONSOLE_TOP := 22.0
const CONSOLE_H := 86.0
const CONSOLE_W := 452.0
const HOUSING_PAD := 24.0
## The plates' slide in the original's px (its bay is 55 high), a tick: up as a vehicle leaves (`sub_415360`), down as
## the pool takes over (`sub_415440`). Steady, both ways.
const SLIDE_PX := 55.0
const SLIDE_UP := 0.8
const SLIDE_DOWN := 1.1
## A gauge moves to its level at 0.6 px a tick (`sub_415550`, `sub_415720`; the jeep's grenades 0.6 of one,
## `sub_415F50`), along the original's bar, this many px long.
const GAUGE_RATE := 0.6
const GAUGE_PX := {
	"tank": {"fuel": 39.0, "ammo": 39.0}, "jeep": {"fuel": 35.0, "ammo": 16.0},
	"asv": {"fuel": 44.0, "ammo": 44.0, "ammo2": 44.0}, "helicopter": {"fuel": 24.0, "ammo": 48.0, "ammo2": 25.0},
}

var radar := Minimap.new()
var _dial := JeepDial.new()
var _name: Label
var _rows := {}  # key -> {row, bar, slot, weapon}
var _leds: Array[Led] = []
var _beacon := Beacon.new()
var _grenades := GrenadeSlots.new()
var _s := 1.0
var _console := Control.new()
var _camo: ArrayMesh
var _camo_size := Vector2.ZERO
## The radar and gauge plates; they slide up out of the console bay when a vehicle leaves the bunker.
var _plates: HBoxContainer
## How far down the plates are (0 up, `SLIDE_PX` out of sight) and whether they are to be up.
var _down := SLIDE_PX
var _up := false
## The motor pool's screen, behind the plates.
var screen := PoolScreen.new()
## Whose dashboard the plates show, whether it is on (its vehicle up on the pad), and each gauge's level as shown and
## as it should be.
var _dash := ""
var _on := false
var _shown := {}
var _want := {}
## The helicopter's weapon not in use is dimmed: the gauge's key.
var _dimmed := ""
var _team := 0


func setup(world: MapWorld, compact: bool) -> void:
	_s = (128.0 if compact else 144.0) / DESIGN_H
	var s := _s
	custom_minimum_size = Vector2(0, DESIGN_H * s)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

	_console.anchor_left = 0.5
	_console.anchor_right = 0.5
	_console.offset_left = -CONSOLE_W * s * 0.5
	_console.offset_right = CONSOLE_W * s * 0.5
	_console.offset_top = CONSOLE_TOP * s
	_console.offset_bottom = (CONSOLE_TOP + CONSOLE_H) * s
	_console.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_console.clip_contents = true
	add_child(_console)
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_console.add_child(screen)
	var row := HBoxContainer.new()
	_plates = row
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", int(8 * s))
	_console.add_child(row)

	# Radar plate: hinges on the left, a trim slider on the right, the screen in a recessed well.
	var radar_plate := Plate.new()
	radar_plate.s = s
	radar_plate.hinges = true
	radar_plate.slider = true
	radar_plate.add_theme_stylebox_override("panel", _margins(17, 6, 16, 6))
	var radar_well := Well.new()
	radar_well.s = s
	radar_well.add_theme_stylebox_override("panel", _margins(2, 2, 2, 2))
	radar.radar_style = true
	radar.zoom_tiles = 36.0
	var rs := (CONSOLE_H - 16.0) * s
	radar.custom_minimum_size = Vector2(rs * 1.25, rs)
	radar_well.add_child(radar)
	# The jeep's console (tile 1944) has a round dial where the others have the radar; its radar element (type 8,
	# `sub_416100`) only lights the beacon lamp, so the jeep never sees the map.
	_dial.custom_minimum_size = radar.custom_minimum_size
	_dial.visible = false
	radar_well.add_child(_dial)
	radar_plate.add_child(radar_well)
	row.add_child(radar_plate)
	radar.build(world)

	# Gauge plate: an engraved name, the beacon and LEDs, then one well per gauge.
	var gauges := Plate.new()
	gauges.s = s
	gauges.add_theme_stylebox_override("panel", _margins(8, 5, 8, 6))
	gauges.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(4 * s))
	gauges.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(4 * s))
	head.custom_minimum_size = Vector2(0, 14 * s)
	_name = UiTheme.label("", int(13 * s), OUTLINE.lightened(0.1))
	_name.add_theme_font_override("font", UiTheme.heading_font())
	_name.add_theme_color_override("font_shadow_color", METAL_LIGHT)
	_name.add_theme_constant_override("shadow_offset_x", 0)
	_name.add_theme_constant_override("shadow_offset_y", 1)
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	_beacon.custom_minimum_size = Vector2(14, 14) * s
	_beacon.tooltip_text = "Jeep beacon: green = facing the exposed enemy flag, red = facing your bunker"
	head.add_child(_beacon)
	for i in 3:
		var led := Led.new()
		led.custom_minimum_size = Vector2(7, 14) * s
		head.add_child(led)
		_leds.append(led)
	v.add_child(head)
	# The gauge rows sit centred in the space under the name.
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", int(5 * s))
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(rows)
	# Fuel and ammo only: armour shows as the damage dot on the radar, like the original.
	for key in ["fuel", "ammo", "ammo2"]:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", int(5 * s))
		# Each row shows a small turning model (jerrycan for fuel, the actual round for ammo) in its own well.
		var slot_well := Well.new()
		slot_well.s = s
		slot_well.add_theme_stylebox_override("panel", _margins(1, 1, 1, 1))
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(32, 14) * s
		slot_well.add_child(slot)
		r.add_child(slot_well)
		var bar := SegBar.new()
		bar.s = s
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 16 * s)
		r.add_child(bar)
		rows.add_child(r)
		_rows[key] = {"row": r, "bar": bar, "slot": slot, "weapon": ""}
	_grenades.custom_minimum_size = Vector2(0, 36 * s)
	_grenades.visible = false
	rows.add_child(_grenades)
	row.add_child(gauges)
	_switch_off()


func _margins(l: float, t: float, r: float, b: float) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = l * _s
	sb.content_margin_top = t * _s
	sb.content_margin_right = r * _s
	sb.content_margin_bottom = b * _s
	return sb


## The dashboard for `kind`, its gauges empty and its radar dark until it is up (`update_vehicle`).
func _set_dash(kind: String, team: int) -> void:
	if _dash == kind and _team == team:
		return
	_dash = kind
	_team = team
	_name.text = MotorPool.NAMES[kind]
	var jeep := kind == "jeep"
	radar.visible = not jeep
	_dial.visible = jeep
	# The jeep shows its grenades one by one (16 slots, 8 × 2) instead of a bar, as the original does.
	(_rows["ammo"]["row"] as Control).visible = not jeep
	_grenades.visible = jeep
	_grenades.team = team
	(_rows["ammo2"]["row"] as Control).visible = (GAUGE_PX[kind] as Dictionary).has("ammo2")


## Dark and empty: the radar off, the gauges at nothing, the lamps out.
func _switch_off() -> void:
	_on = false
	radar.modulate.a = 0.0
	_dial.target = 0.0
	for key in _rows:
		_shown[key] = 0.0
		_want[key] = 0.0
	for led in _leds:
		led.set_lit(led.color, false)
	set_beacon("off")
	if _dash != "":
		_draw_gauges()


func update_vehicle(v: Vehicle) -> void:
	_set_dash(v.kind, v.team)
	var up := v.rising <= 0.0
	if not up:
		if _on or _shown.is_empty():
			_switch_off()
		return
	if not _on:
		_on = true
		radar.modulate.a = 1.0
	var name_text: String = MotorPool.NAMES[v.kind]
	if v.kind == "helicopter":
		name_text += "  " + ("MISSILES" if v.heli_missiles else "SHELLS")
	elif v.kind == "jeep" and v.tires_inflated:
		name_text += "  FLOATS"
	_name.text = name_text
	if v.kind == "jeep":
		_dial.target = clampf(v.horizontal_speed / maxf(v.move_speed * 1.2, 0.001), 0.0, 1.0)  # 1.2: the road's cap
	_dimmed = ("ammo" if v.heli_missiles else "ammo2") if v.kind == "helicopter" else ""
	_want["fuel"] = v.fuel / maxf(v.max_fuel, 0.001)
	_want["ammo"] = v.ammo / maxf(float(v.stats["primaryAmmoMax"]), 1.0)
	var max2 := float(v.stats["secondaryAmmoMax"])
	(_rows["ammo2"]["row"] as Control).visible = max2 > 0.0
	_want["ammo2"] = v.ammo2 / max2 if max2 > 0.0 else 0.0
	# Damage dot (`bottomHudChrome.ts`): shown for 73 ticks after a hit, bigger the less armour is left.
	radar.damage_frame = -1
	if v.hit_age < Vehicle.DAMAGE_DOT_SEC:
		radar.damage_frame = damage_frame(v.health, v.max_health)
	# LEDs: flag carried, low fuel, helicopter missile mode.
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.3
	_leds[0].set_lit(Color(0.3, 1.0, 0.35), v.carrying_flag or v.carrying_own_flag)
	_leds[1].set_lit(Color(1.0, 0.2, 0.12), v.fuel < v.max_fuel / 8.0 and blink)
	_leds[2].set_lit(Color(1.0, 0.8, 0.2), v.kind == "helicopter" and v.heli_missiles)
	radar.center = Vector2(v.x, v.z)


func _process(dt: float) -> void:
	_tick(dt * 60.0)


## `ticks` of the plates' slide and of the gauges moving to their levels.
func _tick(ticks: float) -> void:
	_down = move_toward(_down, 0.0 if _up else SLIDE_PX, (SLIDE_UP if _up else SLIDE_DOWN) * ticks)
	_plates.position.y = _down / SLIDE_PX * (_console.size.y + 2.0)
	_plates.visible = _down < SLIDE_PX
	screen.visible = _down > 0.0
	if _on:
		var px: Dictionary = GAUGE_PX[_dash]
		for key in _want:
			_shown[key] = move_toward(_shown.get(key, 0.0), _want[key], GAUGE_RATE * ticks / float(px.get(key, 44.0)))
		_draw_gauges()


func _draw_gauges() -> void:
	# The round each weapon fires (Projectiles weapon keys; "mine" for the ASV's mines).
	var labels := {"jeep": ["grenade", ""], "helicopter": ["heliShell", "heliMissile"], "tank": ["tankShell", ""], "asv": ["asvMissile", "mine"]}
	var l: Array = labels[_dash]
	_set_gauge("fuel", "fuel", _shown["fuel"], _fuel_color(_shown["fuel"]))
	if _dash == "jeep":
		var n := int(ceil(_shown["ammo"] * 16.0 - 0.001))
		if _grenades.count != n:
			_grenades.count = n
			_grenades.queue_redraw()
	else:
		_set_gauge("ammo", l[0], _shown["ammo"], _ammo_color(_shown["ammo"], _dimmed == "ammo"), _team)
	if l[1] != "":
		_set_gauge("ammo2", l[1], _shown["ammo2"], _ammo_color(_shown["ammo2"], _dimmed == "ammo2"), _team)


## `icon`: what the row's model shows: "fuel" (a jerrycan) or the weapon key of the round.
func _set_gauge(key: String, icon: String, ratio: float, color: Color, team: int = 0) -> void:
	var r: Dictionary = _rows[key]
	var slot: Control = r["slot"]
	if r["weapon"] != "%s|%d" % [icon, team]:
		r["weapon"] = "%s|%d" % [icon, team]
		for c in slot.get_children():
			c.queue_free()
		var model := AmmoModel.new(icon, team, slot.custom_minimum_size, 1.0)
		model.set_anchors_preset(Control.PRESET_FULL_RECT)
		slot.add_child(model)
	var bar: SegBar = r["bar"]
	var level := clampf(ratio, 0.0, 1.0)
	if bar.ratio != level or bar.color != color:  # redrawn only when it changes, not every frame
		bar.ratio = level
		bar.color = color
		bar.queue_redraw()


## Original fuel colours (`originalGauges.ts`): yellow ≥ 3/8, orange ≥ 1/4, deep orange ≥ 1/8, red ≥ 1/16, then a
## dark-red/red blink every 32 ticks.
static func _fuel_color(f: float) -> Color:
	if f >= 3.0 / 8.0:
		return Color("ffd600")
	if f >= 0.25:
		return Color("ff8c00")
	if f >= 0.125:
		return Color("ff4a00")
	if f >= 1.0 / 16.0:
		return Color("ff0000")
	@warning_ignore("integer_division")
	return Color("ff0000") if (Time.get_ticks_msec() / 533) % 2 == 0 else Color("840000")


## Ammo: yellow ≥ 1/4, deep orange ≥ 1/16, else red; the unselected helicopter weapon is dimmed.
static func _ammo_color(f: float, dimmed: bool) -> Color:
	var c := Color("ffd600") if f >= 0.25 else (Color("ff4a00") if f >= 1.0 / 16.0 else Color("ff0000"))
	if dimmed:
		c = Color("846b00") if f >= 0.25 else (Color("842900") if f >= 1.0 / 16.0 else Color("840000"))
	return c


func _draw() -> void:
	var s := _s
	var w := size.x
	var h := size.y
	var rail := RAIL * s
	if _camo == null or _camo_size != size:
		_camo = _camo_mesh(size, rail, s)
		_camo_size = size
	draw_mesh(_camo, null)
	# The rail casts a shadow onto the camouflage.
	draw_rect(Rect2(0, rail, w, 5 * s), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(0, rail + 5 * s, w, 3 * s), Color(0, 0, 0, 0.12))
	var con := Rect2(_console.position, _console.size)
	var hx0 := con.position.x - HOUSING_PAD * s
	var hx1 := con.end.x + HOUSING_PAD * s
	# Rail with a long recessed groove and a pair of bolts beside the housing on each side.
	bevel(self, Rect2(-2, 0, w + 4, rail), s, METAL, false)
	var groove_y := rail * 0.32
	var groove_h := rail * 0.36
	if hx0 - 52 * s > 28 * s:
		bevel(self, Rect2(12 * s, groove_y, hx0 - 64 * s, groove_h), s, WELL, true)
		bevel(self, Rect2(hx1 + 52 * s, groove_y, w - 64 * s - hx1, groove_h), s, WELL, true)
	for x in [hx0 - 38 * s, hx0 - 24 * s, hx1 + 24 * s, hx1 + 38 * s]:
		bolt(self, Vector2(x, rail * 0.5), 4.0 * s)
	# Housing: shadow on the camouflage, a raised body, a capped top with vents, pillar grooves and a plinth.
	draw_rect(Rect2(hx1, rail, 8 * s, h - rail), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(hx0 - 4 * s, rail, 4 * s, h - rail), Color(0, 0, 0, 0.12))
	bevel(self, Rect2(hx0, 0, hx1 - hx0, h + 2), s, METAL, false)
	var cap := Rect2(hx0 + 10 * s, 0, hx1 - hx0 - 20 * s, rail + 1 * s)
	bevel(self, cap, s, METAL.lightened(0.04), false)
	var vents := 4
	var vent_gap := 10.0 * s
	var vent_w := (cap.size.x - vent_gap * (vents + 1)) / vents
	for i in vents:
		bevel(self, Rect2(cap.position.x + vent_gap + i * (vent_w + vent_gap), groove_y, vent_w, groove_h), s, WELL, true)
	var groove_len := h - rail - PLINTH * s - 12 * s
	for x in [hx0 + 7 * s, hx1 - 10 * s]:
		draw_rect(Rect2(x, rail + 6 * s, 2 * s, groove_len), METAL_DARK)
		draw_rect(Rect2(x + 2 * s, rail + 6 * s, 1 * s, groove_len), METAL_LIGHT.darkened(0.1))
	var recess := con.grow(5 * s)
	bevel(self, recess, s, METAL_DARK.darkened(0.15), true)
	var plinth := Rect2(hx0 - 12 * s, h - PLINTH * s, hx1 - hx0 + 24 * s, PLINTH * s + 2)
	bevel(self, plinth, s, METAL.lightened(0.07), false)
	draw_rect(Rect2(plinth.position.x + 3 * s, plinth.position.y + 4 * s, plinth.size.x - 6 * s, 1 * s), METAL_DARK.lightened(0.1))
	for x in [plinth.position.x + 7 * s, plinth.end.x - 7 * s]:
		bolt(self, Vector2(x, plinth.position.y + PLINTH * s * 0.55), 2.6 * s)


## Steel slab with bevelled edges: raised (lit top and left, shaded bottom and right) or sunk (the reverse), with a
## dark outline.
static func bevel(ci: CanvasItem, r: Rect2, s: float, fill: Color, sunk: bool) -> void:
	var e := maxf(1.0, round(2.0 * s))
	ci.draw_rect(r, OUTLINE)
	var inner := r.grow(-1)
	ci.draw_rect(inner, fill)
	var hi := Color(0.04, 0.05, 0.08) if sunk else METAL_LIGHT
	var lo := METAL_LIGHT.darkened(0.08) if sunk else METAL_DARK
	ci.draw_rect(Rect2(inner.position.x, inner.end.y - e, inner.size.x, e), lo)
	ci.draw_rect(Rect2(inner.end.x - e, inner.position.y, e, inner.size.y), lo)
	ci.draw_rect(Rect2(inner.position, Vector2(inner.size.x, e)), hi)
	ci.draw_rect(Rect2(inner.position, Vector2(e, inner.size.y)), hi)


## Slotted round-head bolt.
static func bolt(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, OUTLINE)
	ci.draw_circle(c, r * 0.8, METAL_DARK.lightened(0.1))
	ci.draw_circle(c - Vector2(r, r) * 0.15, r * 0.55, METAL_LIGHT)
	ci.draw_line(c + Vector2(-r, r) * 0.45, c + Vector2(r, -r) * 0.45, OUTLINE, maxf(1.0, r * 0.28))


## Low-poly camouflage for the side panels: a jittered triangle grid, each face coloured by a noise band with a
## little flat-shading variation, the same faceted look as the terrain.
static func _camo_mesh(sz: Vector2, top: float, s: float) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 1994
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.009 / s
	noise.fractal_octaves = 2
	var cell := 22.0 * s
	var cols := int(ceil(sz.x / cell)) + 1
	var rows := maxi(1, int(ceil((sz.y - top) / cell)))
	var dy := (sz.y - top) / rows
	var pts: Array[PackedVector2Array] = []
	for j in rows + 1:
		var line := PackedVector2Array()
		for i in cols + 1:
			var p := Vector2(i * cell, top + j * dy)
			if j > 0 and j < rows:
				p.y += (_hash(i, j, 1) - 0.5) * dy * 0.4
			if i > 0 and i < cols:
				p.x += (_hash(i, j, 2) - 0.5) * cell * 0.4
			line.append(p)
		pts.append(line)
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	for j in rows:
		for i in cols:
			var a := pts[j][i]
			var b := pts[j][i + 1]
			var c := pts[j + 1][i]
			var d := pts[j + 1][i + 1]
			var tris := [[a, b, d], [a, d, c]] if _hash(i, j, 3) < 0.5 else [[a, b, c], [b, d, c]]
			for k in 2:
				var t: Array = tris[k]
				var centre: Vector2 = (t[0] + t[1] + t[2]) / 3.0
				var n := noise.get_noise_2d(centre.x, centre.y)
				var band := 0 if n < -0.22 else (1 if n < 0.06 else (2 if n < 0.3 else 3))
				var col: Color = CAMO[band]
				col = col.lightened((_hash(i * 2 + k, j, 4) - 0.5) * 0.14).darkened(0.1)
				for p in t:
					verts.append(p)
					colors.append(col)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _hash(i: int, j: int, k: int) -> float:
	var x := (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
	x = (x ^ (x >> 13)) * 1274126177
	return float((x ^ (x >> 16)) & 0xffff) / 65535.0


## The motor pool takes over: the radar goes dark at once and the plates drop out of the way of its screen, their
## gauges as they were.
func retract() -> void:
	_up = false
	_on = false
	radar.modulate.a = 0.0
	set_beacon("off")


## `kind`'s plates slide up over the pool's screen, dark and empty, as the lift starts up with it (`sub_40BA70`).
func raise(kind: String, team: int) -> void:
	if _up:
		return
	_set_dash(kind, team)
	_switch_off()
	_up = true


## Whether the plates are up, or on their way.
func is_raised() -> bool:
	return _up


## Jeep dash beacon state: "off", "flag", "flag_locked" or "bunker". Out while the dashboard is (`_on`).
func set_beacon(state: String) -> void:
	_beacon.state = state if _on else "off"
	_beacon.queue_redraw()


## Round dash lamp; pulses when locked on the flag.
class Beacon:
	extends Control

	var state := "off"

	func _process(_dt: float) -> void:
		if state == "flag_locked":
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		var col := Color(0.12, 0.12, 0.12)
		match state:
			"flag":
				col = Color(0.25, 1.0, 0.35)
			"flag_locked":
				col = Color(0.6, 1.0, 0.6) if fmod(Time.get_ticks_msec() / 1000.0, 0.25) < 0.125 else Color(0.25, 1.0, 0.35)
			"bunker":
				col = Color(1.0, 0.25, 0.2)
		draw_circle(c, r + 1.5, Color.BLACK)
		draw_circle(c, r, col)
		draw_circle(c - Vector2(r, r) * 0.3, r * 0.3, Color(1, 1, 1, 0.35))


## The jeep's dash dial (tile 1944, left of the console): a white face in a steel bezel with a dotted scale, a blue
## arc, a red needle and two small windows. In the original it's console art and the needle never moves; here it is a
## speedometer, swinging along the dotted scale from rest to the jeep's top speed on a road.
class JeepDial:
	extends Control

	## Speed as a share of the top speed (0…1), set by `BottomBar.update_vehicle`; the needle eases after it.
	var target := 0.0
	var _shown := 0.0

	func _process(dt: float) -> void:
		var next := lerpf(_shown, target, minf(1.0, dt * 8.0))
		if absf(next - _shown) > 0.0005:
			_shown = next
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.47
		var blue := Color("3a8ee0")
		var red := Color("e01010")
		var outline := BottomBar.OUTLINE
		# Bezel: dark rim, steel ring lit from the top left, a thin shadow inside.
		draw_circle(c, r, outline)
		draw_circle(c, r * 0.95, BottomBar.METAL_DARK)
		draw_circle(c - Vector2(r, r) * 0.04, r * 0.91, BottomBar.METAL_LIGHT)
		draw_circle(c, r * 0.84, outline)
		var face := r * 0.8
		draw_circle(c, face, Color("dff2ff"))
		draw_circle(c + Vector2(0, face * 0.06), face * 0.9, Color("f6fbff"))
		# Dotted scale along the top, the blue arc under it.
		for i in 9:
			var a := deg_to_rad(-160.0 + i * 17.5)
			draw_circle(c + Vector2(cos(a), sin(a)) * face * 0.78, maxf(1.0, face * 0.045), blue)
		draw_arc(c + Vector2(0, face * 0.12), face * 0.42, deg_to_rad(-180), 0.0, 16, blue, maxf(1.5, face * 0.09))
		draw_line(c + Vector2(-face * 0.72, face * 0.12), c + Vector2(face * 0.72, face * 0.12), blue, maxf(1.0, face * 0.06))
		# Needle from the hub, just right of centre, along the dotted scale (−160° at rest, −20° flat out).
		var hub := c + Vector2(face * 0.05, face * 0.1)
		var needle := deg_to_rad(-160.0 + 140.0 * clampf(_shown, 0.0, 1.0))
		draw_line(hub, hub + Vector2(cos(needle), sin(needle)) * face * 0.62, red, maxf(2.0, face * 0.11))
		draw_circle(hub, maxf(1.5, face * 0.08), red)
		# Two windows under the arc, each with a red mark.
		for side in [-1.0, 1.0]:
			var w := Rect2(c + Vector2(side * face * 0.36 - face * 0.25, face * 0.32), Vector2(face * 0.5, face * 0.3))
			draw_rect(w, blue, false, maxf(1.0, face * 0.06))
			draw_rect(Rect2(w.position + Vector2(w.size.x * 0.3, w.size.y * 0.2), Vector2(maxf(1.0, face * 0.07), w.size.y * 0.6)), red)


## Jeep grenade rack: 16 recessed cups in two rows of 8, one grenade drawn per round left.
class GrenadeSlots:
	extends Control

	var count := 16
	var team := 0

	func _draw() -> void:
		var body := Color("61441f") if team == 0 else Color("5a5d25")
		var dark := Color("532513") if team == 0 else Color("324e13")
		var step := minf(size.x / 8.0, size.y * 0.5 * 1.25)
		var cup := minf(step - 3.0, size.y * 0.5 - 2.0)
		var k := cup / 14.0
		for i in 16:
			@warning_ignore("integer_division")
			var c := Vector2(step * (i % 8) + step * 0.5, size.y * (0.25 + 0.5 * (i / 8)))
			BottomBar.bevel(self, Rect2(c - Vector2(cup, cup) * 0.5, Vector2(cup, cup)), k, BottomBar.WELL, true)
			if i < count:
				draw_circle(c + Vector2(0, 1) * k, 5.0 * k, dark)
				draw_circle(c + Vector2(0, 0.5) * k, 4.2 * k, body)
				draw_rect(Rect2(c + Vector2(-1.5, -6.0) * k, Vector2(3, 2.5) * k), Color("747991"))  # fuse
				draw_line(c + Vector2(-4, 0) * k, c + Vector2(4, 0) * k, dark, 1.0)


## Segmented gauge in a recessed well: lit cells up to the level, dark glass beyond.
class SegBar:
	extends Control

	var ratio := 1.0
	var color := Color(0.48, 0.78, 0.96)
	var s := 1.0

	func _draw() -> void:
		BottomBar.bevel(self, Rect2(Vector2.ZERO, size), s, Color("102121"), true)
		# One solid fill like the original's bars: whole pixels, `floor(ratio · w + 0.9)` (`originalGauges.ts`).
		var pad := 3.0 * s
		var track := Rect2(pad, pad, size.x - pad * 2.0, size.y - pad * 2.0)
		var fill := floorf(clampf(ratio, 0.0, 1.0) * track.size.x + 0.9)
		if fill <= 0.0:
			return
		draw_rect(Rect2(track.position, Vector2(fill, track.size.y)), color)
		draw_rect(Rect2(track.position, Vector2(fill, maxf(1.0, track.size.y * 0.25))), color.lightened(0.3))
		draw_rect(Rect2(track.position.x, track.end.y - maxf(1.0, s), fill, maxf(1.0, s)), color.darkened(0.25))


## Raised steel plate behind a console module; the radar's has hinges on the left and a trim slider on the right.
class Plate:
	extends PanelContainer

	var s := 1.0
	var hinges := false
	var slider := false

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		BottomBar.bevel(self, r, s, BottomBar.METAL.lightened(0.03), false)
		var inset := 4.0 * s
		for p: Vector2 in [Vector2(inset, inset), Vector2(size.x - inset, inset), Vector2(inset, size.y - inset), Vector2(size.x - inset, size.y - inset)]:
			if hinges and p.x < size.x * 0.5:
				continue
			BottomBar.bolt(self, p, 2.2 * s)
		if hinges:
			for fy in [0.24, 0.76]:
				var cy: float = size.y * fy
				var leaf := Rect2(2 * s, cy - 8 * s, 11 * s, 16 * s)
				BottomBar.bevel(self, leaf, s, BottomBar.METAL_DARK.lightened(0.12), false)
				draw_rect(Rect2(leaf.position.x + 2 * s, cy - 1 * s, leaf.size.x - 4 * s, 2 * s), BottomBar.OUTLINE)
				BottomBar.bolt(self, Vector2(leaf.end.x - 1 * s, cy - 4.5 * s), 2.2 * s)
				BottomBar.bolt(self, Vector2(leaf.end.x - 1 * s, cy + 4.5 * s), 2.2 * s)
		if slider:
			var x := size.x - 8 * s
			var slot := Rect2(x - 1.5 * s, size.y * 0.2, 3 * s, size.y * 0.6)
			BottomBar.bevel(self, slot, s, BottomBar.WELL, true)
			var knob := Rect2(x - 5 * s, size.y * 0.5 - 4 * s, 10 * s, 8 * s)
			BottomBar.bevel(self, knob, s, BottomBar.METAL.lightened(0.08), false)
			draw_rect(Rect2(knob.position.x + 2 * s, knob.get_center().y - 0.5 * s, knob.size.x - 4 * s, 1 * s), BottomBar.OUTLINE)


## Recessed well for a screen or icon.
class Well:
	extends PanelContainer

	var s := 1.0

	func _draw() -> void:
		BottomBar.bevel(self, Rect2(Vector2.ZERO, size), s, BottomBar.WELL, true)


## Small dash lamp in a dark bezel: dim when off, glowing when lit.
class Led:
	extends Control

	var color := Color(0.3, 1.0, 0.35)
	var lit := false

	func set_lit(c: Color, on: bool) -> void:
		if c == color and on == lit:
			return
		color = c
		lit = on
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, BottomBar.OUTLINE)
		var inner := r.grow(-1)
		draw_rect(inner, color if lit else color.darkened(0.78))
		if lit:
			draw_rect(Rect2(inner.position + Vector2(1, 1), Vector2(maxf(1.0, inner.size.x * 0.35), inner.size.y * 0.4)), Color(1, 1, 1, 0.45))


## Damage dot step 0–15 in the original's 16.16 maths (`sub_415910` / `sub_415A70`, web
## `bottomHudDamageFlashFrameIndex`): scale = trunc(16 / max hp · 65536), step = 15 − ((hp · scale) >> 32). The
## truncation matters on exact steps (a tank at half its hit points shows step 8, not 7). Hit points here are 16×
## the original's.
static func damage_frame(health: float, max_health: float) -> int:
	const SCALE := 16.0
	var max_fx := int(round(max_health / SCALE * 65536.0))
	if max_fx <= 0:
		return 15
	var step := int(float(0x100000) / max_fx * 65536.0)
	var hp_fx := int(round(maxf(0.0, health) / SCALE * 65536.0))
	var whole := int(floor(floor(float(hp_fx) * step / 65536.0) / 65536.0))
	return clampi(15 - whole, 0, 15)
