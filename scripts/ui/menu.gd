extends Control
## Home, match setup and settings. Only one page exists at a time.

var page := ""
var _holder: MarginContainer
var _count: Label
var _editor: ControlsEditor
var _rules: RulesPage
var _reader: TextPage
var _listening := ""  # the action waiting for a key on the keyboard page
var _key_buttons := {}


func _ready() -> void:
	theme = Look.theme()
	Sfx.music("menu")
	var wall := CryptBackdrop.new()
	wall.picture = preload("res://assets/art/menu.jpg")
	wall.depth = preload("res://assets/art/menu_depth.png")
	add_child(wall)
	add_child(HeroArt.new())
	var insets := Config.side_insets(get_viewport_rect().size)
	_holder = MarginContainer.new()
	add_child(_holder)
	_holder.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_holder.mouse_filter = MOUSE_FILTER_IGNORE
	_holder.add_theme_constant_override("margin_left", 70 + int(insets.x))
	_holder.add_theme_constant_override("margin_right", 40 + int(insets.y))
	_holder.add_theme_constant_override("margin_top", 20)
	_holder.add_theme_constant_override("margin_bottom", 20)
	open("home")


func open(id: String) -> void:
	page = id
	_listening = ""
	for c in _holder.get_children():
		_holder.remove_child(c)
		c.queue_free()
	var content: Control
	match id:
		"setup": content = _setup()
		"settings": content = _settings()
		"keys": content = _keys()
		_: content = _home()
	content.size_flags_horizontal = SIZE_SHRINK_BEGIN
	content.size_flags_vertical = SIZE_SHRINK_CENTER
	_holder.add_child(content)
	Look.reveal(content)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and page != "home":
		_back()


func _back() -> void:
	if _editor:
		_editor.finish()
	elif _rules:
		_rules.finish()
	elif _reader:
		_reader.closed.emit()
	elif page == "home":
		get_tree().quit()
	elif page == "keys":
		Config.save()
		open("settings")
	else:
		Config.save()
		open("home")


func _column(gap: int) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", gap)
	return col


func _home() -> Control:
	var col := _column(16)
	var title := TextureRect.new()
	title.texture = preload("res://assets/art/title.png")
	title.accessibility_name = "Catacombs"
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.custom_minimum_size = Vector2(570, 570.0 * title.texture.get_height() / title.texture.get_width())
	title.size_flags_horizontal = SIZE_SHRINK_BEGIN
	col.add_child(title)
	col.add_child(Look.label("Keep your flame. Put out theirs.", 32, Color("cfe0c8")))
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	col.add_child(gap)
	var first := Look.button("Play against bots", open.bind("setup"), "swords", true)
	for b: Button in [first,
			Look.button("Play worldwide", _rooms.bind(true), "laurel"),
			Look.button("Play with friends", _rooms.bind(false), "wifi"),
			Look.button("Settings", open.bind("settings"), "cog")]:
		b.custom_minimum_size = Vector2(430, 80)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 32)
		b.add_theme_constant_override("icon_max_width", 44)
		b.size_flags_horizontal = SIZE_SHRINK_BEGIN
		col.add_child(b)
	first.grab_focus.call_deferred()
	return col


func _rooms(world: bool) -> void:
	load("res://scripts/ui/friends.gd").world = world
	get_tree().change_scene_to_file("res://scenes/friends.tscn")


func _panel(title: String) -> Array:
	var frame := PanelContainer.new()
	var col := _column(12)
	frame.add_child(col)
	col.add_child(Look.label(title, 58, Look.WAX, Look.TITLE))
	return [frame, col]


func _setup() -> Control:
	var made := _panel("Set up the match")
	var col: VBoxContainer = made[1]
	col.add_theme_constant_override("separation", 7)
	_count = Look.label("", 28)
	col.add_child(_count)
	var row := CandleRow.new()
	row.value = Config.opponents
	row.changed.connect(func(n):
		Config.opponents = n
		_label_count())
	col.add_child(row)
	_label_count()
	col.add_child(_choice("Bots", Config.SKILLS, Config.skill, func(i): Config.skill = i))
	col.add_child(Look.button("Customize match", _edit_rules, "cog"))
	var chosen := Look.label(Rules.summary(Config.rules), 24, Look.LIME)
	chosen.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(chosen)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	col.add_child(foot)
	var start := Look.button("Start match", func():
		Config.save()
		Sfx.play_ui("bell")
		get_tree().change_scene_to_file("res://scenes/match.tscn"), "swords", true)
	start.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(start)
	foot.add_child(Look.button("Back", _back))
	start.grab_focus.call_deferred()
	return made[0]


func _edit_rules() -> void:
	_holder.hide()
	var wall := CryptBackdrop.new()  # hides the candle figure
	add_child(wall)
	_rules = RulesPage.new()
	_rules.rules = Config.rules
	_rules.skip = ["players"]  # the candles above choose that
	_rules.closed.connect(func():
		_rules.queue_free()
		wall.queue_free()
		_rules = null
		_holder.show()
		open("setup"))
	add_child(_rules)


func _label_count() -> void:
	_count.text = "1 opponent" if Config.opponents == 1 else "%d opponents" % Config.opponents


func _choice(title: String, names: Array, current: int, picked: Callable) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var l := Look.label(title, 28, Look.LIME)
	l.custom_minimum_size.x = 110
	box.add_child(l)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := Look.button(names[i], picked.bind(i))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == current
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		box.add_child(b)
	return box


func _settings() -> Control:
	var made := _panel("Settings")
	var col: VBoxContainer = made[1]
	var sound := _switch("Sound", "sound", Config.sound, func(on): Config.sound = on)
	sound.toggled.connect(func(on): sound.icon = Look.ICONS["sound" if on else "mute"])
	var sounds := HBoxContainer.new()
	sounds.add_theme_constant_override("separation", 12)
	col.add_child(sounds)
	sounds.add_child(sound)
	var music := _switch("Music", "sound", Config.music, func(on): Config.music = on)
	music.toggled.connect(func(on): music.icon = Look.ICONS["sound" if on else "mute"])
	sounds.add_child(music)
	for b: Button in [sound, music]:
		b.custom_minimum_size.x = 270  # the same whether it says on or off
	var feel := HBoxContainer.new()
	feel.add_theme_constant_override("separation", 12)
	col.add_child(feel)
	feel.add_child(_switch("Screen movement", "swords", Config.shake, func(on): Config.shake = on))
	feel.add_child(_switch("Touch aim help", "swords", Config.aim_help, func(on): Config.aim_help = on))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for b: Button in [Look.button("Touch controls", _edit_controls, "cog"), Look.button("Keyboard", open.bind("keys"), "cog")]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(b)
	col.add_child(row)
	var papers := HBoxContainer.new()
	papers.add_theme_constant_override("separation", 12)
	col.add_child(papers)
	papers.add_child(Look.button("Privacy", func(): _read("Privacy", FileAccess.get_file_as_string(TextPage.PRIVACY))))
	papers.add_child(Look.button("Credits and licences", func(): _read("Credits and licences", TextPage.licences())))
	for b: Button in papers.get_children():
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_child(Look.button("Back", _back))
	sound.grab_focus.call_deferred()
	return made[0]


const KEY_NAMES := {
	"left": "Move left", "right": "Move right", "up": "Fly up", "down": "Crouch and dive", "fire": "Fire",
	"pot": "Throw firepot", "swap": "Swap weapon", "reload": "Reload", "bash": "Candle snuffer", "zoom": "Zoom",
}
const MOUSE_NAMES := {"fire": "Left mouse", "pot": "Right mouse"}


func _keys() -> Control:
	var made := _panel("Keyboard controls")
	var col: VBoxContainer = made[1]
	col.add_child(Look.label("Pick an action, then press its new key. Esc cancels.", 24, Look.LIME))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)
	_listening = ""
	_key_buttons = {}
	for id in Config.KEYS:
		grid.add_child(Look.label(KEY_NAMES[id], 26))
		var b := Look.button("", _listen.bind(id))
		b.custom_minimum_size = Vector2(230, 68)  # five rows have to fit on the screen
		b.accessibility_name = KEY_NAMES[id]
		grid.add_child(b)
		_key_buttons[id] = b
	_show_keys()
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	foot.add_child(Look.button("Reset keys", func():
		Config.keys = Config.KEYS.duplicate(true)
		_listening = ""
		_show_keys()))
	foot.add_child(Look.button("Back", _back))
	col.add_child(foot)
	_key_buttons.left.grab_focus.call_deferred()
	return made[0]


func _listen(id: String) -> void:
	_listening = id
	_show_keys()


func _show_keys() -> void:
	for id in _key_buttons:
		var names: Array = Config.keys[id].map(func(k): return OS.get_keycode_string(k))
		if MOUSE_NAMES.has(id):
			names.append(MOUSE_NAMES[id])
		_key_buttons[id].text = "Press a key..." if id == _listening else (" / ".join(names) if not names.is_empty() else "None")


## While an action waits for its key, every key goes to it, before buttons can act on it.
func _input(event: InputEvent) -> void:
	if _listening == "" or not (event is InputEventKey and event.pressed and not event.echo):
		return
	get_viewport().set_input_as_handled()
	if event.physical_keycode != KEY_ESCAPE and event.physical_keycode != KEY_NONE:
		Config.bind_key(_listening, event.physical_keycode)
		Config.save()
	_listening = ""
	_show_keys()


func _edit_controls() -> void:
	_holder.hide()
	_editor = ControlsEditor.new()
	_editor.closed.connect(func():
		_editor.queue_free()
		_editor = null
		_holder.show()
		open("settings"))
	add_child(_editor)


func _read(title: String, text: String) -> void:
	_holder.hide()
	var wall := CryptBackdrop.new()  # hides the candle figure
	add_child(wall)
	_reader = TextPage.new()
	_reader.title = title
	_reader.text = text
	_reader.closed.connect(func():
		_reader.queue_free()
		wall.queue_free()
		_reader = null
		_holder.show()
		open("settings"))
	add_child(_reader)


func _switch(title: String, icon_id: String, on: bool, changed: Callable) -> Button:
	var b := Look.button("", func(): pass, icon_id)
	b.toggle_mode = true
	b.button_pressed = on
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text = "%s %s" % [title, "on" if on else "off"]
	b.toggled.connect(func(v):
		changed.call(v)
		b.text = "%s %s" % [title, "on" if v else "off"]
		Config.save())
	return b
