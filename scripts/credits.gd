## The About screen's text (title menu → Credits), after the original's "About Return Fire": on the left the 1995 game
## and its team, then this remake's licence notice (GPL-3.0, no warranty, where the source is), on the right its fonts
## and the Godot Engine licence. Every address shows as text too, not
## only as a link.
class_name Credits
extends RefCounted

const FONT_LICENCE := "https://openfontlicense.org"
const GPL_LICENCE := "https://www.gnu.org/licenses/gpl-3.0.html"
const SOURCE := "https://github.com/return-fire/openfire"
const GODOT_LICENCE := "https://godotengine.org/license"
const ORIGINAL_TEAM := [
	"Baron R. K. Von Wolfsheild — creator, designer, producer",
	"William A. Ware — lead programmer",
	"Van Arno — artwork, map creation",
	"Jeffrey Parker — audio and AVI editing",
	"… and the rest of the original team",
]


## The whole screen as BBCode for a RichTextLabel whose bold font is the menu face (`[b]` marks the headings): a
## two-column table, so the licence's length scrolls the page as one.
static func bbcode() -> String:
	var dim := UiTheme.TEXT_DIM.to_html(false)
	var bright := Color8(240, 234, 216).to_html(false)
	var left := PackedStringArray()
	left.append(_heading("Open Fire %s" % Updater.current_version()))
	left.append("[color=#%s]A remake of Return Fire (1995) by Silent Software, Inc.:[/color]" % bright)
	left.append("[color=#%s]%s[/color]\n" % [dim, "\n".join(ORIGINAL_TEAM)])
	left.append(_heading("This remake"))
	left.append("[color=#%s]Made with Godot Engine. The original's maps, sounds, music and films come from your own copy.[/color]\n" % dim)
	left.append(_heading("Licence"))
	left.append("[color=#%s]Open Fire is free software: you can share and change it under the GNU General Public License, version 3. It comes with no warranty. · %s[/color]" % [dim, _link(GPL_LICENCE, GPL_LICENCE)])
	left.append("[color=#%s]Source code: %s[/color]" % [dim, _link(SOURCE, SOURCE)])
	var right := PackedStringArray()
	right.append(_heading("Fonts"))
	right.append("Oswald, copyright 2016 The Oswald Project Authors, SIL Open Font License 1.1 · %s" % _link(FONT_LICENCE, FONT_LICENCE))
	right.append("Exo 2 (the plates' lettering), copyright 2013 The Exo 2 Project Authors, SIL Open Font License 1.1 · %s\n" % _link(FONT_LICENCE, FONT_LICENCE))
	right.append(_heading("Engine"))
	right.append("Made with Godot Engine · %s\n" % _link(GODOT_LICENCE, GODOT_LICENCE))
	right.append("[font_size=14][color=#%s]%s[/color][/font_size]" % [dim, _esc(Engine.get_license_text().strip_edges())])
	return "[table=2][cell expand=1 padding=0,0,30,0]%s[/cell][cell expand=1]%s[/cell][/table]" % ["\n".join(left), "\n".join(right)]


static func _heading(text: String) -> String:
	return "[font_size=24][color=#%s][b]%s[/b][/color][/font_size]" % [UiTheme.ACCENT.to_html(false), text.to_upper()]


## `text` as a link to `url` in the menu's warm colour.
static func _link(text: String, url: String) -> String:
	var safe := url.replace(" ", "%20").replace("\"", "%22").replace("'", "%27").replace("]", "%5D")  # quotes end the tag
	return "[color=#%s][url=%s]%s[/url][/color]" % [UiTheme.MENU_WARM.to_html(false), safe, _esc(text)]


## Square brackets in the text would read as BBCode tags.
static func _esc(text: String) -> String:
	return text.replace("[", "\u0001").replace("]", "[rb]").replace("\u0001", "[lb]")
