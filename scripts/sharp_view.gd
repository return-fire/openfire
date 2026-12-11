## A SubViewport shown at the window's real resolution. A SubViewportContainer with `stretch` sizes its viewport in
## canvas units: the 1280×720 that the `canvas_items` stretch then scales up. In a bigger window or fullscreen the 3D
## was rendered small and stretched, soft next to the sharp 2D around it. This sizes the viewport in window pixels and
## draws its picture into its own rect. `Display`'s 3D resolution still scales the render on top, to trade sharpness
## for speed.
class_name SharpView
extends TextureRect

var viewport: SubViewport


func _init(p_viewport: SubViewport = null) -> void:
	viewport = p_viewport if p_viewport != null else SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	# A viewport doesn't inherit physics interpolation from above (it falls back to the project setting); what it shows
	# (its camera) moves every frame. Moving things inside switch it back on (`Game`).
	viewport.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(viewport)
	resized.connect(_fit)


func _ready() -> void:
	texture = viewport.get_texture()
	get_tree().root.size_changed.connect(_fit)
	_fit()


## Window pixels per canvas unit here: the root's stretch, times any canvas scaling above this control.
func pixel_scale() -> Vector2:
	return get_tree().root.get_final_transform().get_scale() * get_global_transform_with_canvas().get_scale()


func _fit() -> void:
	if not is_inside_tree():
		return
	var px := (size * pixel_scale()).round()
	viewport.size = Vector2i(maxi(int(px.x), 1), maxi(int(px.y), 1))
