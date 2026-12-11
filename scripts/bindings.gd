## Keyboard layout per player (physical keys). P1 matches the web remake; P2 has the remake's numpad set plus a
## laptop-friendly alternative on the right-hand side of the main keyboard.
class_name Bindings
extends RefCounted

const P1 := {
	"forward": [KEY_W], "back": [KEY_S], "left": [KEY_A], "right": [KEY_D],
	"turret_left": [KEY_Q], "turret_right": [KEY_E],
	"heli_left": [KEY_Z], "heli_right": [KEY_X],
	"primary": [KEY_H], "secondary": [KEY_J], "tertiary": [KEY_K],
}
## Extra keys for player 1 when nobody else shares the keyboard.
const P1_SOLO := {
	"forward": [KEY_UP], "back": [KEY_DOWN], "left": [KEY_LEFT], "right": [KEY_RIGHT],
	"heli_left": [KEY_BRACKETLEFT], "heli_right": [KEY_BRACKETRIGHT],
	"primary": [KEY_SPACE], "secondary": [KEY_SHIFT], "tertiary": [KEY_CTRL],
}
const P2 := {
	"forward": [KEY_KP_8, KEY_UP], "back": [KEY_KP_5, KEY_DOWN], "left": [KEY_KP_4, KEY_LEFT], "right": [KEY_KP_6, KEY_RIGHT],
	"turret_left": [KEY_KP_7, KEY_COMMA], "turret_right": [KEY_KP_9, KEY_PERIOD],
	"heli_left": [KEY_KP_1, KEY_SEMICOLON], "heli_right": [KEY_KP_3, KEY_APOSTROPHE],
	"primary": [KEY_KP_SUBTRACT, KEY_SLASH], "secondary": [KEY_KP_ADD, KEY_BACKSLASH], "tertiary": [KEY_KP_ENTER, KEY_ENTER],
}


const ACTIONS := ["forward", "back", "left", "right", "turret_left", "turret_right", "heli_left", "heli_right", "primary", "secondary", "tertiary"]


## Default layout with the player's saved remaps applied: a remap replaces the action's main (first) key.
static func defaults(slot: int) -> Dictionary:
	return P2 if slot == 1 else P1


## A key is never bound to two of a player's actions: an alternate (or solo extra) key that is another action's main
## key, or already taken by an earlier action, is dropped (rebinding primary to Space must not also fire tertiary).
static func for_slot(slot: int, solo: bool) -> Dictionary:
	var base := defaults(slot)
	var saved_all = Progress.setting("keys", {})
	var saved = saved_all.get(str(slot), {}) if saved_all is Dictionary else {}
	if not saved is Dictionary:
		saved = {}
	var mains := {}
	for k in base:
		mains[k] = int(saved[k]) if saved.has(k) and (saved[k] is int or saved[k] is float) else int(base[k][0])
	var used := {}
	for k in mains:
		used[mains[k]] = true
	var out := {}
	for k in ACTIONS:
		if not base.has(k):
			continue
		var keys: Array = [mains[k]]
		var alts: Array = (base[k] as Array).slice(1)
		if slot == 0 and solo:
			alts += P1_SOLO.get(k, [])
		for alt in alts:
			if not used.has(alt):
				used[alt] = true
				keys.append(alt)
		out[k] = keys
	return out


## Main (rebindable) key of an action for a player.
static func main_key(slot: int, action: String) -> int:
	return int(for_slot(slot, false)[action][0])


## Remap a player's action to `key`. If that player already uses the key for another action, the two swap.
## Returns "" on success, or why it was refused (the key belongs to the other player).
static func rebind(slot: int, action: String, key: int) -> String:
	var all: Dictionary = Progress.setting("keys", {}).duplicate(true)
	var mine: Dictionary = all.get(str(slot), {})
	var other := for_slot(1 - slot, false)
	for a in other:
		if key in other[a]:
			return "%s is already player %d's %s" % [OS.get_keycode_string(key), 2 - slot, a.replace("_", " ")]
	var old := main_key(slot, action)
	var current := for_slot(slot, false)
	for a in current:
		if a != action and int(current[a][0]) == key:
			mine[a] = old  # swap
	mine[action] = key
	all[str(slot)] = mine
	Progress.set_setting("keys", all)
	return ""


static func reset() -> void:
	Progress.set_setting("keys", {})


static func held(b: Dictionary, action: String) -> bool:
	for key in b.get(action, []):
		if Input.is_physical_key_pressed(key):
			return true
	return false


static func matches(b: Dictionary, action: String, event: InputEventKey) -> bool:
	return event.physical_keycode in b.get(action, [])


static func axis(b: Dictionary, neg: String, pos: String) -> float:
	return (1.0 if held(b, pos) else 0.0) - (1.0 if held(b, neg) else 0.0)


## Frame input for a vehicle, in the shape `Vehicle.tick` expects.
static func read(b: Dictionary, heli: bool) -> Dictionary:
	var qe := axis(b, "turret_left", "turret_right")
	return {
		"throttle": axis(b, "back", "forward"),
		"steer": axis(b, "left", "right"),
		"turret": axis(b, "heli_left", "heli_right") if heli else qe,
		"strafe": qe if heli else 0.0,
		"primary": held(b, "primary"),
		"secondary": held(b, "secondary"),
		"tertiary": held(b, "tertiary"),
	}


# ── gamepads ──────────────────────────────────────────────────────────────────
# Left stick / d-pad drive, right stick X turns the turret (heli: strafe), shoulders yaw the helicopter gun.
# A = primary, B = secondary, X or Y = third action.

const DEADZONE := 0.3
## Tests: treat every device as connected (Godot can't fake a plugged-in pad, but accepts simulated pad events).
static var assume_connected := false


static func _pad_ok(device: int) -> bool:
	return device >= 0 and (assume_connected or device in Input.get_connected_joypads())


static func pad_axis(device: int, neg: JoyButton, pos: JoyButton, axis: JoyAxis, invert: bool = false) -> float:
	if not _pad_ok(device):
		return 0.0
	var v := 0.0 if axis == JOY_AXIS_INVALID else Input.get_joy_axis(device, axis) * (-1.0 if invert else 1.0)
	if absf(v) < DEADZONE:
		v = 0.0
	if Input.is_joy_button_pressed(device, pos):
		v = 1.0
	elif Input.is_joy_button_pressed(device, neg):
		v = -1.0
	return v


static func pad_button(device: int, buttons: Array) -> bool:
	if not _pad_ok(device):
		return false
	for b in buttons:
		if Input.is_joy_button_pressed(device, b):
			return true
	return false


## Keyboard input merged with this player's gamepad (`device` −1 = none).
static func read_with_pad(b: Dictionary, heli: bool, device: int) -> Dictionary:
	var input := read(b, heli)
	if not _pad_ok(device):
		return input
	var throttle := pad_axis(device, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, true)
	var steer := pad_axis(device, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X)
	var rx := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
	if absf(rx) < DEADZONE:
		rx = 0.0
	var yaw := pad_axis(device, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_AXIS_INVALID)
	if throttle != 0.0:
		input["throttle"] = throttle
	if steer != 0.0:
		input["steer"] = steer
	if heli:
		if yaw != 0.0:
			input["turret"] = yaw
		if rx != 0.0:
			input["strafe"] = rx
	elif rx != 0.0:
		input["turret"] = rx
	input["primary"] = input["primary"] or pad_button(device, [JOY_BUTTON_A])
	input["secondary"] = input["secondary"] or pad_button(device, [JOY_BUTTON_B])
	input["tertiary"] = input["tertiary"] or pad_button(device, [JOY_BUTTON_X, JOY_BUTTON_Y])
	return input


## Motor pool action for a pad button press: up/down/left/right/deploy/map, or "".
static func pad_pool_action(event: InputEventJoypadButton) -> String:
	match event.button_index:
		JOY_BUTTON_DPAD_UP:
			return "up"
		JOY_BUTTON_DPAD_DOWN:
			return "down"
		JOY_BUTTON_DPAD_LEFT:
			return "left"
		JOY_BUTTON_DPAD_RIGHT:
			return "right"
		JOY_BUTTON_A:
			return "deploy"
		JOY_BUTTON_B:
			return "map"
	return ""
