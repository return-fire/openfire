## The original's death screen, low-poly: the view washes to black and a skull in an army helmet (the other side's
## colours: the enemy laughing at you)
## chatters at you, with a row of the lost vehicle type's hulls underneath, lost ones crossed out from the right.
## It covers the player's whole view, console included (`PlayerView` keeps it above the console column; in two-player
## that is the player's half). Timing from the web remake (`ui/deathOverlay.ts`): 0.5 s hold, then a 0.83 s fade, here
## to full black (the agreed mockup), so the screen is black from 1.33 s until the motor pool returns at 4.67 s
## (`Game.DEATH_TO_POOL`). Skull and hulls sit straight on the wash, no panel, no text.
class_name DeathOverlay
extends Control

const HOLD := 0.5
const FADE := 0.833

var team := 0
var _wash := ColorRect.new()
var _viewport := SubViewport.new()
var _skull := Node3D.new()
var _jaw := Node3D.new()
var _row := HBoxContainer.new()
var _title: Label
var _time := 0.0
var _laugh := 0.0


func setup(p_team: int) -> void:
	team = p_team
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_wash.color = Color(0, 0, 0, 0)
	_wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wash)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	center.add_child(v)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(220, 220)
	svc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	svc.add_child(_viewport)
	v.add_child(svc)
	_title = UiTheme.label("", 22, Color(0.95, 0.9, 0.8), 6)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 6)
	v.add_child(_row)
	_build_skull()


func _build_skull() -> void:
	var stage := Node3D.new()
	_viewport.add_child(stage)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(deg_to_rad(-35), deg_to_rad(-30), 0)
	light.light_energy = 1.4
	stage.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.55, 0.5)
	env.environment.ambient_light_energy = 0.6
	stage.add_child(env)
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(0, 0.3, 6.2)
	stage.add_child(cam)
	cam.current = true

	var bone := Color(0.9, 0.86, 0.74)
	var socket := Color(0.08, 0.06, 0.05)
	var k := MeshKit.new()
	k.blob(Vector3(0, 0.35, 0), Vector3(1.05, 1.0, 1.0), bone, 3, 0.06)  # cranium
	k.taper(Vector3(0, -0.55, 0.15), Vector2(1.3, 1.1), Vector2(1.6, 1.3), 0.6, bone)  # cheekbones
	for s in [-1.0, 1.0]:
		k.blob(Vector3(s * 0.38, 0.05, 0.82), Vector3(0.26, 0.24, 0.12), socket, 7, 0.1)  # eye sockets
	k.taper(Vector3(0, -0.3, 0.9), Vector2(0.22, 0.08), Vector2(0.04, 0.04), 0.25, socket, Basis(Vector3.RIGHT, -0.2))  # nose
	for i in 6:
		k.box(Vector3(-0.38 + i * 0.152, -0.6, 0.72), Vector3(0.12, 0.18, 0.08), Color(0.97, 0.95, 0.88))  # upper teeth
	# Army helmet in the winning side's colours (brown dies → green skull), tipped back a little.
	var paint := Models.team_color(1 - team)
	var helmet := Basis(Vector3.RIGHT, -0.18)
	k.cylinder(Vector3(0, 0.55, -0.05), 1.15, 0.65, 0.75, 12, paint, helmet, paint.lightened(0.08))
	k.cylinder(Vector3(0, 0.5, -0.05), 1.35, 1.3, 0.08, 12, paint.darkened(0.2), helmet)  # brim
	k.box(Vector3(0, 0.62, 0.95), Vector3(0.5, 0.18, 0.05), Color(0.95, 0.85, 0.3), helmet)  # badge
	_skull.add_child(k.instance("Skull"))
	_jaw.position = Vector3(0, -0.62, 0.0)
	var j := MeshKit.new()
	j.taper(Vector3(0, -0.45, 0.25), Vector2(1.1, 0.9), Vector2(1.3, 1.0), 0.4, bone)
	for i in 6:
		j.box(Vector3(-0.38 + i * 0.152, -0.02, 0.68), Vector3(0.12, 0.16, 0.08), Color(0.97, 0.95, 0.88))  # lower teeth
	_jaw.add_child(j.instance("Jaw"))
	_skull.add_child(_jaw)
	stage.add_child(_skull)


## Start the death screen for a lost `kind`: `total` hulls in the starting pool, `lost` of them gone.
func show_death(kind: String, total: int, lost: int) -> void:
	visible = true
	_time = 0.0
	_laugh = 0.0
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_title.text = ""  # skull and hulls only, no text
	for c in _row.get_children():
		c.queue_free()
	var shown := mini(total, 12)
	for i in shown:
		var icon := LifeIcon.new()
		icon.kind = kind
		icon.lost = i >= shown - lost
		icon.custom_minimum_size = Vector2(36, 34)
		_row.add_child(icon)


func laugh() -> void:
	_laugh = 1.6


func hide_death() -> void:
	visible = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(dt: float) -> void:
	if not visible:
		return
	_time += dt
	# 0.5 s hold, then fade to full black over 50 ticks.
	_wash.color.a = clampf((_time - HOLD) / FADE, 0.0, 1.0)
	modulate.a = 1.0
	_skull.scale = Vector3.ONE * clampf(_time * 3.0, 0.0, 1.0)
	_skull.rotation.y = sin(_time * 1.3) * 0.35
	if _laugh > 0.0:
		_laugh -= dt
		_jaw.rotation.x = 0.25 + sin(_time * 38.0) * 0.22  # cackle
		_skull.rotation.x = sin(_time * 19.0) * 0.08
		_skull.position.y = absf(sin(_time * 19.0)) * 0.12
	else:
		_jaw.rotation.x = lerpf(_jaw.rotation.x, 0.05, 1.0 - exp(-8.0 * dt))
		_skull.rotation.x = 0.0
		_skull.position.y = 0.0


## Vehicle badge for the lives row: the same vehicle icon as the map picker's fleet list (`VehicleIcons`, 16 px at
## 2×); lost ones are greyed and get a red cross.
class LifeIcon:
	extends Control

	var kind := "jeep"
	var lost := false

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var tex := VehicleIcons.texture(kind) if VehicleIcons.has(kind) else VehicleIcons.texture("jeep")
		var px := tex.get_size() * 2.0
		var at := ((size - px) * 0.5).floor()
		draw_texture_rect(tex, Rect2(at, px), false, Color(0.45, 0.47, 0.55, 0.8) if lost else Color.WHITE)
		if lost:
			draw_line(r.position + Vector2(3, 3), r.end - Vector2(3, 3), Color(1, 0.15, 0.1), 3.0)
			draw_line(Vector2(r.end.x - 3, r.position.y + 3), Vector2(r.position.x + 3, r.end.y - 3), Color(1, 0.15, 0.1), 3.0)
