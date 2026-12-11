## Credits: the title menu's small Credits button opens the Credits screen, its text shows the menu font and the
## Godot Engine licence, and Back returns to the title.
##   Godot --headless --path godot -s tests/credits_test.gd
extends SceneTree

var failures: Array[String] = []


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("FAIL  " + what)
		failures.append(what)


func _initialize() -> void:
	var main: Node = load("res://scripts/main.gd").new()
	root.add_child(main)
	await process_frame
	var button := _button(main, "CREDITS")
	_check(button != null, "the title menu has a Credits button")
	if button:
		button.pressed.emit()
		await process_frame
		var label := _find(main, func(n: Node) -> bool: return n is RichTextLabel and n.is_visible_in_tree()) as RichTextLabel
		_check(label != null, "the Credits button opens a screen with the credits text")
		if label:
			var shown := label.get_parsed_text()
			_check(shown.contains("Oswald") and shown.contains("Open Font License"), "the font is credited")
			_check(shown.contains(Engine.get_license_text().strip_edges().split("\n")[0]), "the Godot Engine licence is shown")
		var back := _button(main, "BACK")
		_check(back != null, "the Credits screen has a Back button")
		if back:
			back.pressed.emit()
			await process_frame
			_check(_button(main, "CREDITS") != null, "Back returns to the title menu")

	main.queue_free()
	await process_frame
	for f in failures:
		printerr(f)
	print("OK" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)


## The visible button labelled `text` (menu buttons are in caps).
func _button(from: Node, text: String) -> Button:
	return _find(from, func(n: Node) -> bool: return n is Button and n.text == text and n.is_visible_in_tree() and not n.is_queued_for_deletion()) as Button


func _find(from: Node, match_: Callable) -> Node:
	if match_.call(from):
		return from
	for c in from.get_children():
		var hit := _find(c, match_)
		if hit:
			return hit
	return null
