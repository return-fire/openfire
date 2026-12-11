## Credits: the title menu's small Credits button opens the Credits screen, its text shows the menu font, the
## Godot Engine licence and Open Fire's own GPL notice with the source address, and Back returns to the title.
##   Godot --headless --path . -s tests/credits_test.gd
extends "res://tests/test_base.gd"

func _init() -> void:
	verbose = false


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
			_check(shown.contains("GNU General Public License, version 3") and shown.contains("no warranty"), "Open Fire's own licence notice is shown")
			_check(shown.contains(Credits.SOURCE), "the source code address is shown")
		var back := _button(main, "BACK")
		_check(back != null, "the Credits screen has a Back button")
		if back:
			back.pressed.emit()
			await process_frame
			_check(_button(main, "CREDITS") != null, "Back returns to the title menu")

	main.queue_free()
	await process_frame
	_finish()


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
