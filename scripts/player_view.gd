## One player's screen: 3D view of the shared world through their own camera, the bottom console (radar and
## gauges), messages and their motor pool. Solo and online use one; hotseat puts two side by side.
class_name PlayerView
extends Control

var slot := 0
var team := 0
var camera := FollowCamera.new()
var pool := MotorPool.new()
var viewport := SubViewport.new()

var bar := BottomBar.new()
var death := DeathOverlay.new()
## Black over the match as it goes down to the motor pool (`fade_out`) and as the pool hands back (`_fade_in`).
var _fade := ColorRect.new()
var _fade_tween: Tween
var _dark := false
## The radar in the bottom console (the game sets its markers).
var minimap: Minimap
var _name_tag: Label


func setup(p_slot: int, p_team: int, world: MapWorld, stats: Dictionary, map_name: String, bindings: Dictionary, solo: bool) -> void:
	slot = p_slot
	team = p_team
	theme = UiTheme.theme()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true

	# 3D view above, the original-style console below it.
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var view := SharpView.new(viewport)  # rendered at the window's real resolution, not the 1280×720 canvas
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(view)
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.audio_listener_enable_3d = false
	viewport.scaling_3d_scale = Display.scale_3d()
	viewport.add_to_group(Display.SCALED_GROUP)
	viewport.add_child(camera)
	camera.current = true

	var stripe := ColorRect.new()
	stripe.color = TeamPalette.ui(team)
	stripe.set_anchors_preset(Control.PRESET_TOP_WIDE)
	stripe.custom_minimum_size = Vector2(0, 4)
	stripe.visible = not solo
	add_child(stripe)
	# Player name tag in the team colour (top left), for hotseat and online.
	_name_tag = UiTheme.label("", 16, TeamPalette.ui(team), 5)
	_name_tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_name_tag.position = Vector2(12, 8)
	_name_tag.visible = not solo
	add_child(_name_tag)

	column.add_child(bar)
	bar.setup(world, not solo)
	minimap = bar.radar

	# The fade over the match as the pool comes and goes: the view only, the console stays lit as in the original.
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.offset_bottom = -bar.custom_minimum_size.y
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	# The death wash is a full-rect sibling drawn after the column, so it blacks out the 3D view and the console
	# together (this player's half in two-player); the motor pool comes after it and covers it once it is back.
	add_child(death)
	death.setup(team)
	add_child(pool)
	pool.setup(slot, team, stats, world, solo)
	pool.offset_bottom = -bar.custom_minimum_size.y
	pool.launched.connect(func(kind: String) -> void: bar.raise(kind, team))
	bar.screen.team = team
	bar.screen.stats = stats
	pool.visibility_changed.connect(_pool_shown)
	_pool_shown()


## The pool covers the whole 3D view at once (it fades in from black, not over the match), so the match underneath stops
## rendering while it is up: 4–15 ms of GPU a frame back, per player in hotseat. It renders again on the frame the pool
## goes.
func _pool_shown() -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if pool.visible else SubViewport.UPDATE_WHEN_PARENT_VISIBLE


func show_pool(lives: Dictionary, sel: int, message: String) -> void:
	pool.set_map_markers(minimap.markers)
	if not pool.visible:
		pool.set_active(true)
		bar.retract()
	pool.refresh(lives, sel, message)
	bar.screen.show_vehicle(MotorPool.KINDS[sel], int(lives.get(MotorPool.KINDS[sel], 0)))


func hide_pool() -> void:
	if pool.visible:
		pool.set_active(false)
		_fade_in()


## Going down the lift the match fades to black before the pool shows (`sub_40C500`: 4587 / 0x10000 a tick, so 15
## ticks). Once only: it stays dark until the pool has come and gone (`hide_pool`).
func fade_out() -> void:
	if _dark:
		return
	_dark = true
	if _fade_tween:
		_fade_tween.kill()
	if not is_inside_tree():
		_fade.color.a = 1.0
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 1.0, 15.0 / 60.0)


## As the pool goes, the match fades in from black, as the original's does after the lift script has faded the pool
## out (`sub_40C550`: 4587 / 0x10000 a tick, so 15 ticks).
func _fade_in() -> void:
	_dark = false
	if _fade_tween:
		_fade_tween.kill()
	_fade.color.a = 1.0
	if not is_inside_tree():
		_fade.color.a = 0.0
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 0.0, 15.0 / 60.0)


func update_vehicle(v: Vehicle) -> void:
	if v != null:
		bar.raise(v.kind, v.team)  # already up from the lift, unless it came without one
		bar.update_vehicle(v)


func _process(_dt: float) -> void:
	minimap.refresh()


func set_player_name(n: String) -> void:
	if _name_tag:
		_name_tag.text = n


func show_name_tag(on: bool) -> void:
	if _name_tag:
		_name_tag.visible = on
