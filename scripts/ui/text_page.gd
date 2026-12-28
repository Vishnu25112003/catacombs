class_name TextPage
extends MarginContainer
## A long text to read, such as the privacy policy. Covers the screen it opens on.

signal closed

const PRIVACY := "res://legal/privacy.txt"
const STEP := 120

var title := ""
var text := ""
var _scroll := ScrollContainer.new()


## What the makers of the engine, fonts, icons, textures and sounds ask to be shown.
static func licences() -> String:
	var out := PackedStringArray([
		"Icons by Lorc and Delapouite, game-icons.net, CC BY 3.0, https://creativecommons.org/licenses/by/3.0/. Backgrounds removed and resized.",
		"Stone textures by Poly Haven, CC0. Sounds and music from OpenGameArt.org, CC0.",
		"Grenze and Grenze Gotisch typefaces by Omnibus-Type:\n\n" + FileAccess.get_file_as_string("res://fonts/OFL-Grenze.txt"),
		FileAccess.get_file_as_string("res://fonts/OFL-GrenzeGotisch.txt"),
		"This game uses Godot Engine, available under the following licence:\n\n" + Engine.get_license_text(),
		"Godot Engine includes these works:"])
	for work: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in work.parts:
			out.append("%s\n(c) %s\nLicence: %s" % [work.name, "\n(c) ".join(part.copyright), part.license])
	var full := Engine.get_license_info()
	for id: String in full:
		out.append("%s\n\n%s" % [id, full[id]])
	return "\n\n".join(out)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Look.theme()
	var inset := Config.side_insets(get_viewport_rect().size)
	add_theme_constant_override("margin_left", 60 + int(inset.x))
	add_theme_constant_override("margin_right", 60 + int(inset.y))
	add_theme_constant_override("margin_top", 20)
	add_theme_constant_override("margin_bottom", 24)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var head := Look.label(title, 62, Look.WAX, Look.TITLE)
	head.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(head)
	var back := Look.button("Back", closed.emit, "door")
	back.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(back)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(frame)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	_scroll.add_child(body)
	for part in text.split("\n\n", false):  # one label each, as a single huge one is slow to draw
		var l := Look.label(part, 25)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(l)
	back.grab_focus.call_deferred()
	Look.reveal(self)


## There is nothing else to move to, so up and down scroll.
func _input(event: InputEvent) -> void:
	for way: Array in [["ui_down", STEP], ["ui_up", -STEP]]:
		if event.is_action_pressed(way[0], true):
			_scroll.scroll_vertical += way[1]
			get_viewport().set_input_as_handled()
