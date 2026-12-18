## The underground motor pool, after the original: a side cut through the ground with a central lift shaft and four
## vehicle bays (helicopter and tank on top, ASV and jeep below), the chosen bay lit, and a metal control panel
## underneath. It fades in from black as it shows and takes a pick only once lit (`sub_40BC40`); a pick runs the bay's
## lift script (`SCRIPTS`): the vehicle rolls onto the lift and rides up as the view fades out.
## One per player view, so hotseat gets a bunker per half.
class_name MotorPool
extends Control

const KINDS := ["jeep", "helicopter", "tank", "asv"]
const NAMES := {"jeep": "JEEP", "helicopter": "HELICOPTER", "tank": "TANK", "asv": "ASV"}
## Bay centre (x, floor y) per kind, as in the original layout.
const BAYS := {"helicopter": Vector2(-6.4, -5.9), "tank": Vector2(6.4, -5.9), "asv": Vector2(-6.4, -11.4), "jeep": Vector2(6.4, -11.4)}
const BAY_SIZE := Vector2(8.0, 4.4)
const SHAFT_HALF := 2.2
const SHAFT_BOTTOM := -12.4
## The lift's platform, as wide as the shaft is between its walls, and the row of hazard blocks along its front edge:
## yellow at both ends, this far in from each side.
const LIFT_WIDTH := SHAFT_HALF * 2 - 0.6
const LIFT_HAZARD_BLOCKS := 7
const LIFT_HAZARD_INSET := 0.05
## The lift script each bay runs from the pick (`unk_449C80` +32: the tank's `0x449BC8`, the jeep's `0x449A80`, the
## ASV's `0x4499F0`, the helicopter's `0x449B10`), step for step: [step, a, b, chain]. `sub_40C1B0` runs the current
## step each tick and moves on once it is done; with a chain of 1 it runs the next one in the same tick. In the
## original's px (the lift's down from the top of the cut, the vehicle's along the floor) and px a tick:
## - "sound" (`sub_40B980`): record `a` (PreRaise at 11000 Hz × 1.0 is PRERAIS_CLIMB, × 0.75 PRERAIS; Raise at × 0.85
##   RAISE: `Audio.RATED`); done at once.
## - "climb" (`sub_40BC00`), "rise" (`sub_40BB60`): the lift up `a` a tick until it is `b` down, the rise carrying
##   the vehicle.
## - "roll" (`sub_40BBB0`): the vehicle `a` a tick along the floor onto the lift; done the tick it would pass `b`,
##   a step it doesn't take.
## - "launch" (`sub_40BA70`): sets the panel's slots for the vehicle going out (`sub_416470`: 5 to 9 cleared, 4 to
##   the vehicle); done at once.
## - "fade" (`sub_40BB00`): the lift on up `a` a tick while the view darkens by `b` / 0x10000 a tick; done at black,
##   and the script with it: it lets the pad's lift go up top (the lift object's hold at +112, which `sub_437E20`
##   waits on; here `Game.deploy` at the hand-over) and the match fades back in (`sub_40C550`,
##   `PlayerView.hide_pool`).
## So the upper row's lift climbs empty for 76 ticks first, every vehicle rolls on for 70 ticks (the tank and the
## jeep, 35 px) or 72 (the ASV and the helicopter, 36), and the lift rises 24 ticks from the upper row or 60 from
## the lower before 15 ticks of fade: the view hands over 184 ticks after the pick for the tank, 186 for the
## helicopter, 146 for the jeep and 148 for the ASV (`launch_plan`).
const SCRIPTS := {
	"tank": [["sound", "PRERAIS_CLIMB", 0, 1], ["climb", 0.5, 72.0, 1], ["sound", "PRERAIS", 0, 1], ["roll", -0.5, -35.0, 0],
		["sound", "RAISE", 0, 1], ["launch", 0, 0, 1], ["rise", 0.5, 60.0, 1], ["fade", 0.5, 4587, 1]],
	"helicopter": [["sound", "PRERAIS_CLIMB", 0, 1], ["climb", 0.5, 72.0, 1], ["sound", "PRERAIS", 0, 1], ["roll", 0.5, 36.0, 0],
		["sound", "RAISE", 0, 1], ["launch", 0, 0, 1], ["rise", 0.5, 60.0, 1], ["fade", 0.5, 4587, 1]],
	"jeep": [["sound", "PRERAIS", 0, 1], ["roll", -0.5, -35.0, 1], ["sound", "RAISE", 0, 1], ["launch", 0, 0, 1],
		["rise", 0.5, 80.0, 0], ["fade", 0.5, 4587, 0]],
	"asv": [["sound", "PRERAIS", 0, 1], ["roll", 0.5, 36.0, 1], ["sound", "RAISE", 0, 1], ["launch", 0, 0, 1],
		["rise", 0.5, 80.0, 0], ["fade", 0.5, 4587, 0]],
}
## The lift waits at the lower row, the jeep's and the ASV's floor, whatever bay is picked (`sub_40C400` puts it 110 px
## down); the upper row's floor is 72 px down.
const REST_PX := 110.0
const UPPER_PX := 72.0
const REST_Y := -11.4
## This cut's units for one of the original's px up or down: its two rows' floors (`BAYS`, −11.4 and −5.9) are the
## original's 38 px apart.
const UNITS_PER_PX := 5.5 / 38.0
## The pool's light as it shows (`sub_40BC40`, out of 0x10000): up 4587 a tick from black, so lit on the 15th, when it
## first takes a pick (`Game.pool_action`).
const LIGHT_STEP := 4587
const LIT := 0x10000
## Rock strata, top to bottom (the reference cutaway): topsoil, ochre clay, banded sandstone, grey shale, dark rock.
const EARTH := [Color(0.42, 0.3, 0.2), Color(0.55, 0.42, 0.24), Color(0.5, 0.34, 0.22), Color(0.6, 0.48, 0.3), Color(0.38, 0.36, 0.34), Color(0.3, 0.27, 0.25)]
const STEEL := Color(0.3, 0.33, 0.36)
## The light in the shade above ground, by day.
const AMBIENT := Color(0.62, 0.66, 0.78)
## Rusty blue-grey shaft lining.
const NAVY := Color(0.2, 0.26, 0.3)
const CONCRETE := Color(0.62, 0.62, 0.6)
const PIPE := Color(0.32, 0.5, 0.3)

var slot := 0
var team := 0
var _viewport := SubViewport.new()
var _stage := Node3D.new()
var _camera := Camera3D.new()
var _lift := Node3D.new()
var _vehicles := {}  # kind -> Node3D
## Bay running light: lamps in the row under each bay and seconds per step (the original's 7 lamps, 0.9 s cycle).
const BAY_LEDS := 7
const BAY_LED_STEP := 0.3

var _bay_lights := {}  # kind -> {spot, cone, leds, label}
var _clouds: Array[Node3D] = []
var _environment: Environment
var _sun: DirectionalLight3D
var _lives := {}
var _stats := {}
var _sel := 0
## The kind and team the ammo icons were last built for (`refresh`).
var _ammo_kind := ""
var _ammo_team := -1
var _time := 0.0
## Running launch: {type: "launch", kind, t}
var _anim: Dictionary = {}
## Black over the pool as it fades in and as a launch ends.
var _fade := ColorRect.new()
## How lit the pool is as it fades in (0 black to 1).
var _light := 0.0

var _panel_name: Label
var _panel_lives: Label
var _panel_ammo: HBoxContainer
var _message: Label
var minimap := Minimap.new()


func setup(p_slot: int, p_team: int, stats: Dictionary, world: MapWorld, map_name: String, bindings: Dictionary, solo: bool) -> void:
	slot = p_slot
	team = p_team
	_stats = stats
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var view := SharpView.new(_viewport)  # at the window's real resolution
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.add_child(_stage)
	_build_scene(stats)
	_build_panel(stats, world, map_name, bindings, solo)
	# The end of a launch fades the whole pool out, panel and all (`sub_40BB00`).
	_fade.color = Color.BLACK  # unlit (`_light`)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)


# ── scene ─────────────────────────────────────────────────────────────────────


## The light from above: the sky's colour and the hour's shade (`Daylight`; white by day). The sun over the pool
## dims and takes the shade's colour, less than the land's does: the bays have their own lamps, and what is in
## them has to be read at any hour.
func daylight(sky: Color, shade: Color) -> void:
	if _environment == null:
		return
	var dim := lerpf(1.0, (shade.r + shade.g + shade.b) / 3.0, 0.6)
	var tint := shade.lerp(Color.WHITE, 0.4)
	_environment.background_color = sky
	_environment.ambient_light_color = AMBIENT * tint
	_environment.ambient_light_energy = 0.45 * lerpf(1.0, dim, 0.5)
	_sun.light_color = tint
	_sun.light_energy = 1.1 * dim


func _build_scene(_stats: Dictionary) -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_environment = e
	_stage.add_child(env)
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(25), 0)
	daylight(Scenery.color("pool_sky"), Color.WHITE)
	sun.shadow_enabled = true
	sun.light_angular_distance = 2.5  # soft, diffused shadow edges like the reference renders
	sun.shadow_blur = 1.5
	_stage.add_child(sun)

	_camera.fov = 34
	_stage.add_child(_camera)
	_camera.current = true

	_build_earth()
	_build_shaft()
	for kind in KINDS:
		_build_bay(kind)
	_build_surface()
	_build_clouds()


func _is_hole(x: float, y: float) -> bool:
	if absf(x) < SHAFT_HALF and y > SHAFT_BOTTOM:
		return true
	# Bays: no earth block may reach into the opening (blocks are 1 unit, centred on x, y), so the pods show only
	# concrete and steel inside; the concrete frame in front covers the edge.
	for kind in BAYS:
		var b: Vector2 = BAYS[kind]
		if absf(x - b.x) < BAY_SIZE.x * 0.5 + 0.5 and y > b.y - 0.5 and y < b.y + BAY_SIZE.y + 0.5:
			return true
	return false


## The cut face of the ground: a wall of jittered earth blocks with strata and buried stones, leaving the shaft and
## bays open.
func _build_earth() -> void:
	var k := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Strata boundaries wander a little with x so the layers read as rock bands, not stripes.
	var bounds := [-2.5, -6.0, -9.5, -13.5, -18.0]
	for yi in range(-26, 0):
		for xi in range(-40, 40):
			var x := xi + 0.5
			var y := yi + 0.5
			if _is_hole(x, y):
				continue
			var layer := 0
			for b in bounds:
				if y < b + sin(x * 0.21 + b) * 1.2 + sin(x * 0.07) * 0.8:
					layer += 1
			var c: Color = EARTH[mini(layer, EARTH.size() - 1)].lightened(rng.randf_range(-0.06, 0.06))
			var depth := rng.randf_range(0.0, 0.35)
			k.box(Vector3(x, y, -0.5 - depth), Vector3(1.0, 1.0, 1.0), c)
			if rng.randf() < (0.05 if layer >= 3 else 0.025):
				k.blob(Vector3(x, y, -0.05), Vector3(0.6, 0.4, 0.3), Color(0.55, 0.53, 0.5).darkened(rng.randf_range(0.0, 0.3)), rng.randi(), 0.3)
			if layer == 0 and rng.randf() < 0.05:
				k.box(Vector3(x, y, -0.02), Vector3(0.7, 0.05, 0.05), Color(0.3, 0.22, 0.15), Basis(Vector3.BACK, rng.randf_range(-1, 1)))  # roots
	_stage.add_child(k.instance("Earth"))


func _build_shaft() -> void:
	var k := MeshKit.new()
	var depth := 7.0
	var h := -SHAFT_BOTTOM
	k.box(Vector3(0, SHAFT_BOTTOM + h * 0.5, -depth), Vector3(SHAFT_HALF * 2, h, 0.4), NAVY)  # back wall
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * (SHAFT_HALF - 0.6), SHAFT_BOTTOM + h * 0.5, -depth + 0.25), Vector3(0.9, h, 0.15), NAVY.lightened(0.08))
	k.box(Vector3(0, SHAFT_BOTTOM + h * 0.5, -depth + 0.3), Vector3(0.35, h, 0.3), STEEL)  # rail
	for i in int(h / 1.6):
		k.box(Vector3(0, SHAFT_BOTTOM + i * 1.6 + 0.8, -depth + 0.22), Vector3(SHAFT_HALF * 2 - 0.2, 0.06, 0.06), Color(0.45, 0.28, 0.18))  # rusty seams
	for sx in [-0.55, 0.55]:
		k.box(Vector3(sx, SHAFT_BOTTOM + h * 0.5, -depth + 0.62), Vector3(0.06, h, 0.06), STEEL.lightened(0.1))  # ladder rails
	k.cylinder(Vector3(0.9, -4.0, -depth + 0.4), 0.45, 0.45, 0.15, 10, STEEL.darkened(0.1), Basis(Vector3.RIGHT, PI / 2))  # winch gear
	k.cylinder(Vector3(0.9, -4.0, -depth + 0.5), 0.15, 0.15, 0.1, 6, Models.HAZARD, Basis(Vector3.RIGHT, PI / 2))
	for i in int(h / 0.8):
		k.box(Vector3(0, SHAFT_BOTTOM + i * 0.8 + 0.4, -depth + 0.48), Vector3(0.5, 0.12, 0.12), STEEL.lightened(0.15))
	# Side walls, open where the bays join the shaft.
	var spans: Array[Vector2] = [Vector2(SHAFT_BOTTOM, -11.4), Vector2(-11.4 + BAY_SIZE.y, -5.9), Vector2(-5.9 + BAY_SIZE.y, 0.0)]
	for sp in spans:
		for sx in [-1.0, 1.0]:
			# Inner face at 1.9 so nothing behind the earth face shows past the shaft edge.
			k.box(Vector3(sx * (SHAFT_HALF - 0.05), (sp.x + sp.y) * 0.5, -depth * 0.5), Vector3(0.5, sp.y - sp.x + 0.4, depth), NAVY.darkened(0.2))
	for b in [-11.4, -5.9]:
		for sx in [-1.0, 1.0]:
			k.box(Vector3(sx * (SHAFT_HALF + 1.0), b - 0.2, -depth * 0.5), Vector3(2.0, 0.4, depth), STEEL)  # floor bridge into the bay
			k.box(Vector3(sx * (SHAFT_HALF + 1.0), b + BAY_SIZE.y + 0.2, -depth * 0.5), Vector3(2.0, 0.4, depth), NAVY.darkened(0.3))
			k.box(Vector3(sx * (SHAFT_HALF + 1.0), b + BAY_SIZE.y * 0.5, -6.1), Vector3(2.0, BAY_SIZE.y, 0.3), NAVY.darkened(0.25))
	k.box(Vector3(0, SHAFT_BOTTOM - 0.3, -depth * 0.5), Vector3(SHAFT_HALF * 2 + 0.6, 0.6, depth), STEEL.darkened(0.2))  # pit
	k.cylinder(Vector3(0, SHAFT_BOTTOM - 3.0, -depth * 0.5), 0.45, 0.45, 2.8, 8, STEEL)  # ram
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * (SHAFT_HALF + 0.15), SHAFT_BOTTOM * 0.5, -0.2), Vector3(0.3, -SHAFT_BOTTOM, 0.5), STEEL)  # frame
	# Hazard doors at the surface, folded open.
	for i in 10:
		var c := Models.HAZARD if i % 2 == 0 else Models.DARK
		k.box(Vector3(-SHAFT_HALF + 0.22 + i * 0.44, 0.08, -0.3), Vector3(0.44, 0.16, 0.6), c)
	_stage.add_child(k.instance("Shaft"))

	var p := MeshKit.new()
	p.box(Vector3(0, -0.12, -3.5), Vector3(LIFT_WIDTH, 0.24, 7.0), STEEL.lightened(0.1))
	# Hazard blocks along its front edge, a gap between each as wide as a block: the row keeps inside the platform, clear
	# of the shaft's walls and frame beside it.
	var block := (LIFT_WIDTH - LIFT_HAZARD_INSET * 2.0) / (LIFT_HAZARD_BLOCKS * 2 - 1)
	for i in LIFT_HAZARD_BLOCKS:
		p.box(Vector3(_lift_block_x(i), 0.01, -0.2), Vector3(block, 0.03, 0.3), Models.HAZARD if i % 2 == 0 else Models.DARK)
	p.box(Vector3(0, -0.6, -6.6), Vector3(0.8, 0.8, 0.6), STEEL)
	_lift.add_child(p.instance("Platform"))
	_lift.position = Vector3(0, REST_Y, 0)
	_stage.add_child(_lift)


func _build_bay(kind: String) -> void:
	var b: Vector2 = BAYS[kind]
	var depth := 6.0
	var k := MeshKit.new()
	var wall := CONCRETE.darkened(0.1)
	var cx := b.x
	var floor_y := b.y
	var top := b.y + BAY_SIZE.y
	k.box(Vector3(cx, floor_y + BAY_SIZE.y * 0.5, -depth), Vector3(BAY_SIZE.x, BAY_SIZE.y, 0.3), wall.darkened(0.25))  # back
	for i in 3:
		k.box(Vector3(cx - 2.6 + i * 2.6, floor_y + BAY_SIZE.y * 0.55, -depth + 0.2), Vector3(2.2, BAY_SIZE.y * 0.6, 0.1), wall.darkened(0.12))  # panels
	k.box(Vector3(cx, floor_y - 0.2, -depth * 0.5), Vector3(BAY_SIZE.x, 0.4, depth), STEEL)  # floor
	for i in 7:
		k.box(Vector3(cx - 3.3 + i * 1.1, floor_y + 0.01, -depth * 0.5), Vector3(0.06, 0.02, depth - 0.4), STEEL.darkened(0.3))  # grating
	k.box(Vector3(cx, top + 0.2, -depth * 0.5), Vector3(BAY_SIZE.x, 0.4, depth), wall.darkened(0.35))  # ceiling
	var outer := signf(cx) * (absf(cx) + BAY_SIZE.x * 0.5)
	k.box(Vector3(outer, floor_y + BAY_SIZE.y * 0.5, -depth * 0.5), Vector3(0.3, BAY_SIZE.y, depth), wall.darkened(0.15))  # end wall
	# Thick concrete frame around the opening (the reference's cast bunker walls).
	k.box(Vector3(cx, floor_y - 0.35, -0.2), Vector3(BAY_SIZE.x + 0.6, 0.7, 0.6), CONCRETE)
	k.box(Vector3(cx, top + 0.3, -0.2), Vector3(BAY_SIZE.x + 0.6, 0.6, 0.6), CONCRETE)
	k.box(Vector3(outer + signf(cx) * 0.35, floor_y + BAY_SIZE.y * 0.5, -0.2), Vector3(0.9, BAY_SIZE.y + 1.2, 0.6), CONCRETE)
	for i in BAY_LEDS:  # lamp sockets for the running light
		k.box(Vector3(_led_x(cx, i), floor_y - 0.35, 0.12), Vector3(0.5, 0.25, 0.05), CONCRETE.darkened(0.2))
	# Green pipes along the back wall and down the end wall, with a junction box.
	k.cylinder(Vector3(cx - BAY_SIZE.x * 0.5 + 0.3, top - 0.35, -depth + 0.35), 0.09, 0.09, BAY_SIZE.x - 0.6, 6, PIPE, Basis(Vector3.BACK, -PI / 2))
	k.cylinder(Vector3(outer - signf(cx) * 0.4, floor_y, -depth + 0.35), 0.09, 0.09, BAY_SIZE.y - 0.3, 6, PIPE)
	k.box(Vector3(outer - signf(cx) * 0.6, floor_y + 1.6, -depth + 0.4), Vector3(0.4, 0.55, 0.15), CONCRETE.darkened(0.35))
	k.box(Vector3(cx - signf(cx) * 2.2, floor_y + 1.4, -depth + 0.35), Vector3(1.0, 0.7, 0.1), Color(0.25, 0.27, 0.28))  # tool board
	k.cylinder(Vector3(cx, top - 0.05, -depth * 0.5), 0.5, 0.3, 0.12, 8, Models.LAMP, Basis(Vector3.RIGHT, PI))  # lamp
	_stage.add_child(k.instance("Bay_" + kind))

	var omni := OmniLight3D.new()
	omni.position = Vector3(cx, top - 0.6, -2.5)
	omni.omni_range = 6.0
	omni.light_energy = 0.7
	omni.light_color = Color(0.85, 0.88, 1.0)
	_stage.add_child(omni)
	var spot := SpotLight3D.new()
	spot.position = Vector3(cx, top - 0.2, -3.0)
	spot.rotation.x = -PI / 2
	spot.spot_range = 6.0
	spot.spot_angle = 40
	spot.light_energy = 6.0
	spot.light_color = Color(1.0, 0.92, 0.75)
	spot.shadow_enabled = true
	_stage.add_child(spot)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.3
	cm.bottom_radius = 2.6
	cm.height = BAY_SIZE.y - 0.3
	cm.radial_segments = 10
	var cone_mat := StandardMaterial3D.new()
	cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cone_mat.albedo_color = Color(1.0, 0.95, 0.75, 0.12)
	cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.material = cone_mat
	cone.mesh = cm
	cone.position = Vector3(cx, floor_y + cm.height * 0.5, -3.0)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stage.add_child(cone)
	var leds: Array[MeshInstance3D] = []
	for i in BAY_LEDS:
		var led := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.36, 0.16, 0.06)
		var led_mat := StandardMaterial3D.new()
		led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		led_mat.albedo_color = Color(0.3, 0.05, 0.05)
		lm.material = led_mat
		led.mesh = lm
		led.position = Vector3(_led_x(cx, i), floor_y - 0.35, 0.16)
		_stage.add_child(led)
		leds.append(led)
	var v := Models.vehicle(kind, team)
	Models.park(v)
	var rotor := v.get_node_or_null("Rotor") as Node3D
	if rotor:
		Models.set_rotor_unfold(rotor, 0.0)  # stowed with its blades folded, as it comes up on the pad
	v.position = Vector3(cx, floor_y, -3.0)
	v.rotation.y = -PI / 2 if cx < 0 else PI / 2
	_stage.add_child(v)
	_vehicles[kind] = v
	_bay_lights[kind] = {"spot": spot, "cone": cone, "leds": leds}


func _build_surface() -> void:
	var k := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for xi in range(-40, 40):
		var x := xi + 0.5
		if absf(x) < SHAFT_HALF + 0.2:
			continue
		var h := 0.3 + rng.randf_range(0.0, 0.25)
		k.box(Vector3(x, h * 0.5, -0.5), Vector3(1.0, h, 1.0), Scenery.ground(Color(0.78, 0.6, 0.38), Scenery.Ground.SAND).lightened(rng.randf_range(-0.05, 0.05)), Basis.IDENTITY, Scenery.ground(Color(0.42, 0.55, 0.26), Scenery.Ground.GRASS).lightened(rng.randf_range(-0.05, 0.08)))
	k.box(Vector3(0, 0.1, -24), Vector3(90, 0.3, 46), Color(0.8, 0.64, 0.42), Basis.IDENTITY, Scenery.ground(Color(0.8, 0.66, 0.44), Scenery.Ground.SAND))  # ground beyond the cut
	_stage.add_child(k.instance("Surface"))
	for i in 9:
		var x := rng.randf_range(-30, 30)
		if absf(x) < 6:
			continue
		var m := MeshKit.new()
		m.snow = Scenery.number("snow")
		m.snow_color = Scenery.color("snow_color")
		if i % 3 == 0:
			Models._bush(m, i % 4, false, false)
		else:
			Models.tree(m, i % 4, false, 2.6)
		var mi := m.instance("Plant")
		mi.position = Vector3(x, 0.4, rng.randf_range(-10, -2))
		_stage.add_child(mi)


func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 9:
		var k := MeshKit.new()
		for j in 4:
			k.blob(Vector3(j * 1.6 - 2.4, rng.randf_range(0, 0.5), 0), Vector3(1.5, 0.6, 0.8) * rng.randf_range(0.8, 1.3), Color(0.92, 0.95, 0.97), rng.randi(), 0.15)
		var c := k.instance("Cloud")
		c.position = Vector3(rng.randf_range(-40, 40), rng.randf_range(4.5, 9.0), rng.randf_range(-40, -25))
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stage.add_child(c)
		_clouds.append(c)


# ── control panel ─────────────────────────────────────────────────────────────


func _build_panel(_stats: Dictionary, world: MapWorld, map_name: String, _bindings: Dictionary, solo: bool) -> void:
	var holder := MarginContainer.new()
	holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_constant_override("margin_bottom", 14)
	holder.add_theme_constant_override("margin_left", 14)
	holder.add_theme_constant_override("margin_right", 14)
	add_child(holder)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := UiTheme.box(Color(0.3, 0.32, 0.4, 0.97), Color(0.62, 0.65, 0.75), 2, 6, 14)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 8
	panel.add_theme_stylebox_override("panel", sb)
	holder.add_child(panel)
	var inner := PanelContainer.new()
	inner.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.13, 0.2), Color(0.05, 0.05, 0.08), 2, 14, 12))
	panel.add_child(inner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22 if solo else 14)
	inner.add_child(row)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	var who := "%s · %s team" % [map_name, TeamPalette.team_name(team)] if not solo else map_name
	left.add_child(UiTheme.label(who, 13, Color(0.6, 0.64, 0.8)))
	_panel_name = UiTheme.label("", 24, Color(0.55, 0.75, 1.0))
	left.add_child(_panel_name)
	# Ammo the vehicle comes out with: a small turning model of each round, with its count.
	_panel_ammo = HBoxContainer.new()
	_panel_ammo.add_theme_constant_override("separation", 6)
	left.add_child(_panel_ammo)
	left.custom_minimum_size = Vector2(190 if solo else 150, 0)
	row.add_child(left)

	_panel_lives = UiTheme.label("0", 54 if solo else 44, Color(1.0, 0.18, 0.12), 4)
	_panel_lives.add_theme_color_override("font_outline_color", Color(0.25, 0.0, 0.0))
	_panel_lives.custom_minimum_size = Vector2(56, 0)
	_panel_lives.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_panel_lives)

	var mm := 96.0 if solo else 78.0
	minimap.custom_minimum_size = Vector2(mm, mm)
	row.add_child(minimap)
	minimap.build(world)

	_build_map_overlay(world)
	_message = UiTheme.label("", 20 if solo else 16, Color(1, 0.92, 0.6), 6)
	_message.visible = false  # no on-screen text, as in the original
	_message.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_message.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_message.offset_top = 14
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_message)


var _map_overlay: PanelContainer
var _map: Minimap


## Whole-map view over the bunker (secondary key), like the remake's motor pool map dialog.
func _build_map_overlay(world: MapWorld) -> void:
	_map_overlay = PanelContainer.new()
	_map_overlay.add_theme_stylebox_override("panel", UiTheme.box(Color(0.3, 0.32, 0.4, 0.97), Color(0.62, 0.65, 0.75), 2, 6, 14))
	_map_overlay.set_anchors_preset(Control.PRESET_CENTER)
	_map_overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_map_overlay.grow_vertical = Control.GROW_DIRECTION_BOTH
	_map_overlay.visible = false
	_map = Minimap.new()
	_map.custom_minimum_size = Vector2(360, 360)
	_map_overlay.add_child(_map)
	add_child(_map_overlay)
	_map.build(world)


func toggle_map() -> void:
	_map_overlay.visible = not _map_overlay.visible


## Faded in, so it shows the map (`toggle_map`) as `sub_40BC40` does only once lit. The view's own light, so a guest
## has it too; the host's pick waits on `Game.Seat.pool_light`, which is in step with it.
func is_lit() -> bool:
	return _light >= 1.0


## Markers for the overview map (bunkers, flags), set by the view each frame.
func set_map_markers(m: Array) -> void:
	_map.markers = m
	minimap.markers = m
	minimap.refresh()  # redrawn when the markers change or a found flag blinks
	if _map_overlay.visible:
		_map.queue_redraw()


# ── state ─────────────────────────────────────────────────────────────────────


## The round each vehicle's weapons fire (Projectiles weapon keys; "mine" for the ASV's mines), by stats label.
const AMMO_MODELS := {
	"jeep": {"Grenades": "grenade"},
	"tank": {"Shells": "tankShell"},
	"helicopter": {"Shells": "heliShell", "Missiles": "heliMissile"},
	"asv": {"Missiles": "asvMissile", "Mines": "mine"},
}


func refresh(lives: Dictionary, sel: int, message: String) -> void:
	_lives = lives
	_sel = sel
	var kind: String = KINDS[sel]
	_panel_name.text = NAMES[kind]
	_panel_lives.text = str(lives.get(kind, 0))
	_message.text = message
	for k in KINDS:
		var n: int = lives.get(k, 0)
		var animating: bool = not _anim.is_empty() and _anim["kind"] == k
		(_vehicles[k] as Node3D).visible = n > 0 or animating
	# The ammo icons are 3D viewports: rebuild them only when the selected kind changes, not every tick.
	if _ammo_kind == kind and _ammo_team == team:
		return
	_ammo_kind = kind
	_ammo_team = team
	for c in _panel_ammo.get_children():
		c.queue_free()
	var st: Dictionary = _stats.get(kind, {})
	for pre in ["primary", "secondary"]:
		var label = st.get(pre + "AmmoLabel")
		if label == null:
			continue
		var weapon: String = AMMO_MODELS.get(kind, {}).get(str(label), "tankShell")
		var icon := AmmoModel.new(weapon, team)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.tooltip_text = str(label)
		_panel_ammo.add_child(icon)
		var n := UiTheme.label(str(int(st[pre + "AmmoMax"])), 15, Color(0.85, 0.88, 0.95))
		n.custom_minimum_size = Vector2(34, 0)
		_panel_ammo.add_child(n)


func play_launch(kind: String) -> void:
	_anim = {"type": "launch", "kind": kind, "t": 0.0}


static var _plans := {}


## `kind`'s launch, tick by tick as `sub_40C1B0` runs its script (`SCRIPTS`), tick 1 the first after the pick:
## "ticks", the one the view hands over in; "sounds", tick → record; and after each tick (index 0 before the first)
## the lift's px down ("lift"), the vehicle's px along the floor ("roll", to "roll_to") and the view's light ("level",
## 1 lit to 0 black); "floor", how far down the bay's floor is: where the lift stands when the roll starts (the lower
## row's bays roll on at once, with the lift where it waits; the upper row's after it has climbed to them).
static func launch_plan(kind: String) -> Dictionary:
	if _plans.has(kind):
		return _plans[kind]
	var steps: Array = SCRIPTS[kind]
	var lift := REST_PX
	var roll := 0.0
	var level := 0x10000
	var plan := {"lift": [lift], "roll": [roll], "level": [1.0], "sounds": {}, "roll_to": 0.0, "floor": lift}
	var i := 0
	var tick := 0
	var ended := false
	while not ended:
		tick += 1
		ended = i >= steps.size()
		while not ended:
			var s: Array = steps[i]
			var done := true
			match s[0]:
				"sound":
					plan["sounds"][tick] = s[1]
				"climb", "rise":
					done = lift - s[1] <= s[2]
					lift = s[2] if done else lift - s[1]
				"roll":
					plan["roll_to"] = s[2]
					if roll == 0.0:
						plan["floor"] = lift  # the bay's floor: the lift is level with it as the vehicle rolls on
					var x: float = roll + s[1]
					done = x > s[2] if s[1] >= 0.0 else x < s[2]
					if not done:
						roll = x
				"fade":
					lift -= s[1]
					level = maxi(level - s[2], 0)
					done = level == 0
			if not done:
				break
			i += 1
			if s[3] == 0:
				break
			ended = i >= steps.size()
		plan["lift"].append(lift)
		plan["roll"].append(roll)
		plan["level"].append(level / float(0x10000))
	plan["ticks"] = tick
	_plans[kind] = plan
	return plan


## The plan's `key` at `tick` (a float: between two ticks, the way from one to the next).
static func _plan_at(plan: Dictionary, key: String, tick: float) -> float:
	var a: Array = plan[key]
	var k := clampi(int(tick), 0, a.size() - 1)
	return lerpf(a[k], a[mini(k + 1, a.size() - 1)], clampf(tick - k, 0.0, 1.0))


## A height in the original's px down from the top of the cut, in this cut's units.
static func _px_to_y(px: float) -> float:
	return REST_Y + (REST_PX - px) * UNITS_PER_PX


func set_active(active: bool) -> void:
	visible = active
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	_light = 0.0
	_fade.color.a = 1.0 if active else 0.0
	if not active:
		_anim = {}
		_reset_vehicles()
		_lift.position = Vector3(0, REST_Y, 0)  # back at rest when the pool next shows


func _reset_vehicles() -> void:
	for kind in KINDS:
		var b: Vector2 = BAYS[kind]
		var v: Node3D = _vehicles[kind]
		v.position = Vector3(b.x, b.y, -3.0)
		v.rotation.y = -PI / 2 if b.x < 0 else PI / 2


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	_time += dt
	_fit_camera()
	for c in _clouds:
		c.position.x += dt * 0.6
		if c.position.x > 48:
			c.position.x = -48
	var sel_kind: String = KINDS[_sel]
	for kind in KINDS:
		var info: Dictionary = _bay_lights[kind]
		var on: bool = kind == sel_kind and int(_lives.get(kind, 0)) > 0
		(info["spot"] as SpotLight3D).visible = on
		(info["cone"] as Node3D).visible = on
		# The original's running light (tiles 2092 → 2093 → 2091): every third lamp lit, stepping right every 0.3 s.
		var phase := int(_time / BAY_LED_STEP) % 3
		var leds: Array = info["leds"]
		var shown := phase if on else -1
		if info.get("shown", -2) != shown:  # the lamps only change when the light steps or the bay turns on or off
			info["shown"] = shown
			for i in leds.size():
				var lit: bool = on and i % 3 == phase
				((leds[i] as MeshInstance3D).mesh.material as StandardMaterial3D).albedo_color = Color(1.0, 0.15, 0.1) if lit else Color(0.3, 0.05, 0.05)
	_animate(dt)


## The lift waits at the lower row (`REST_Y`), and the pool fades in (`_light`). A launch plays the bay's script
## (`launch_plan`) at the original's steady 0.5 px a tick: the empty lift up to the upper row, the vehicle along the
## floor onto it, the two up together and the view fading out as they go; it stays dark until the match takes over
## (`set_active`).
func _animate(dt: float) -> void:
	if _anim.is_empty():
		_lift.position = _lift.position.lerp(Vector3(0, REST_Y, 0), 1.0 - exp(-5.0 * dt))
		_light = minf(1.0, _light + dt * 60.0 * LIGHT_STEP / float(LIT))
		_fade.color.a = 1.0 - _light
		return
	var kind: String = _anim["kind"]
	var b: Vector2 = BAYS[kind]
	var v: Node3D = _vehicles[kind]
	_anim["t"] += dt
	var plan := launch_plan(kind)
	var tick: float = _anim["t"] * 60.0
	var lift := _plan_at(plan, "lift", tick)
	var along := _plan_at(plan, "roll", tick) / float(plan["roll_to"])
	_lift.position = Vector3(0, _px_to_y(lift), 0)
	# On its bay's floor until the lift, level with it, has it and carries it up.
	v.position = Vector3(b.x * (1.0 - along), _px_to_y(minf(lift, plan["floor"])), -3.0)
	if along >= 1.0:
		v.rotation.y = lerp_angle(v.rotation.y, 0.0, 1.0 - exp(-6.0 * dt))  # turn to face the camera's north
	_fade.color.a = 1.0 - _plan_at(plan, "level", tick)


## Fit the whole cut (shaft, bays, a strip of sky) in whatever shape this player's view has.
func _fit_camera() -> void:
	var sz := _viewport.size
	if sz.y <= 0 or sz == _fitted:
		return
	_fitted = sz
	var aspect := float(sz.x) / float(sz.y)
	# Leave room at the bottom for the control panel.
	var focus := Vector3(0, -7.4, 0)
	var need_h := 22.0
	var need_w := 24.0
	var half := tan(deg_to_rad(_camera.fov) * 0.5)
	var dist := maxf(need_h / (2.0 * half), need_w / (2.0 * half * aspect))
	_camera.position = focus + Vector3(0, 2.0, dist)
	_camera.look_at(focus + Vector3(0, -0.4, 0), Vector3.UP)


## The viewport size the camera was last fitted to (`_fit_camera` runs each frame, works only when it changes).
var _fitted := Vector2i.ZERO


## X of the centre of the lift's hazard block `i`, left to right (`_build_shaft`).
static func _lift_block_x(i: int) -> float:
	var block := (LIFT_WIDTH - LIFT_HAZARD_INSET * 2.0) / (LIFT_HAZARD_BLOCKS * 2 - 1)
	return -LIFT_WIDTH * 0.5 + LIFT_HAZARD_INSET + block * (0.5 + i * 2)


## X of running-light lamp `i` under the bay centred at `cx`, left to right.
static func _led_x(cx: float, i: int) -> float:
	return cx - 3.0 + i * 1.0
