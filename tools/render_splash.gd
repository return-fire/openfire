## Boot splash: the faceted logo (assets/logo.svg) at 2× → res://assets/splash.png. Runs headless.
##   Godot --headless --path godot -s tools/render_splash.gd
extends SceneTree


func _initialize() -> void:
	var img := Image.new()
	var err := img.load_svg_from_string(FileAccess.get_file_as_string("res://assets/logo.svg"), 1.4)
	if err != OK:
		push_error("could not rasterise logo.svg: %s" % error_string(err))
		quit(1)
		return
	img.save_png(ProjectSettings.globalize_path("res://assets/splash.png"))
	print("wrote res://assets/splash.png %s" % img.get_size())
	quit()
