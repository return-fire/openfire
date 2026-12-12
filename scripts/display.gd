## Screen settings: window mode, window size, 3D render scale, shadow quality and vsync. Saved with the other settings
## (`Progress`), applied at start-up and whenever they change. F11 or Alt+Enter toggles fullscreen.
class_name Display
extends RefCounted

const MODES := ["windowed", "fullscreen", "exclusive"]
const MODE_NAMES := {"windowed": "Windowed", "fullscreen": "Fullscreen (borderless)", "exclusive": "Fullscreen (exclusive)"}
## Window sizes offered in windowed mode (only those that fit the screen are listed).
const SIZES := [
	Vector2i(1024, 576), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3200, 1800), Vector2i(3840, 2160),
]
## 3D resolution as a share of the window (the menus and console stay sharp).
const SCALES := [0.5, 0.67, 0.75, 0.85, 1.0]
## Sun shadow softness: the soft shadows' filtering is the biggest share of a frame's GPU time (at 1440p on an M1 Pro,
## 11.7 ms a frame over land with High, 9.7 with Medium, 9.0 with Low). High is the look the game was made with.
const SHADOWS := ["high", "medium", "low"]
const SHADOW_NAMES := {"high": "High", "medium": "Medium", "low": "Low"}
const SHADOW_FILTER := {
	"high": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
	"medium": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
	"low": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
}


static func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Started from Recomp Launcher's Big Picture mode, its controller view for the couch and the Steam Deck: full screen
## this session instead of a window, without changing the saved setting. A mode the player picks wins (`set_mode`).
static var big_picture := OS.get_environment("RECOMPLAUNCHER_MODE") == "bigpicture"


static func mode() -> String:
	var m := str(Progress.setting("window_mode", "windowed"))
	m = m if m in MODES else "windowed"
	return "fullscreen" if big_picture and m == "windowed" else m


static func window_size() -> Vector2i:
	var s: Array = Progress.setting("window_size", [1280, 720])
	return Vector2i(int(s[0]), int(s[1])) if s.size() == 2 else Vector2i(1280, 720)


static func render_scale() -> float:
	return float(Progress.setting("render_scale", 1.0))


static func vsync() -> bool:
	return bool(Progress.setting("vsync", true))


static func shadows() -> String:
	var s := str(Progress.setting("shadows", "high"))
	return s if s in SHADOWS else "high"


## Sizes that fit the current screen's usable area (always at least the smallest).
static func sizes_for_screen() -> Array:
	var out := []
	var usable := Vector2i(99999, 99999) if _headless() else DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	for s in SIZES:
		if s.x <= usable.x and s.y <= usable.y:
			out.append(s)
	if out.is_empty():
		out.append(SIZES[0])
	var own := window_size()
	if own not in out:
		out.append(own)
		out.sort_custom(func(a, b): return a.x * a.y < b.x * b.y)
	return out


static func set_mode(m: String, root: Window) -> void:
	big_picture = false
	Progress.set_setting("window_mode", m)
	apply(root)


static func set_window_size(s: Vector2i, root: Window) -> void:
	Progress.set_setting("window_size", [s.x, s.y])
	apply(root)


static func set_render_scale(f: float, root: Window) -> void:
	Progress.set_setting("render_scale", f)
	apply(root)


static func set_shadows(s: String, root: Window) -> void:
	Progress.set_setting("shadows", s)
	apply(root)


static func set_vsync(on: bool, root: Window) -> void:
	Progress.set_setting("vsync", on)
	apply(root)


static func toggle_fullscreen(root: Window) -> void:
	set_mode("windowed" if mode() != "windowed" else "fullscreen", root)


## Group of the match views' SubViewports: a match renders in those, not the root window, so they take the 3D
## resolution too.
const SCALED_GROUP := "scaled_3d"


static func scale_3d() -> float:
	return clampf(render_scale(), 0.25, 1.0)


## While the launcher is up, changes are saved but wait for PLAY (they would resize the launcher's own window).
static var hold := false


static func apply(root: Window) -> void:
	if hold:
		return
	root.scaling_3d_scale = scale_3d()
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[shadows()])
	if root.is_inside_tree():
		for vp in root.get_tree().get_nodes_in_group(SCALED_GROUP):
			(vp as Viewport).scaling_3d_scale = scale_3d()
	if _headless():
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync() else DisplayServer.VSYNC_DISABLED)
	match mode():
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"exclusive":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var screen := DisplayServer.window_get_current_screen()
			var usable := DisplayServer.screen_get_usable_rect(screen)
			var size := window_size()
			size = Vector2i(mini(size.x, usable.size.x), mini(size.y, usable.size.y))
			DisplayServer.window_set_size(size)
			DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)


