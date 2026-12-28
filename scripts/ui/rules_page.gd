class_name RulesPage
extends MarginContainer
## One row for each match rule, with less and more buttons. Covers the screen it opens on.

signal changed
signal closed

var rules := {}
var skip: Array[String] = []
var _rows := {}  # option id -> [less, value label, more]


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Look.theme()
	var inset := Config.side_insets(get_viewport_rect().size)
	add_theme_constant_override("margin_left", 40 + int(inset.x))
	add_theme_constant_override("margin_right", 40 + int(inset.y))
	add_theme_constant_override("margin_top", 16)
	add_theme_constant_override("margin_bottom", 20)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	col.add_child(top)
	var title := Look.label("Customize match", 62, Look.WAX, Look.TITLE)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(title)
	var done := Look.button("Done", finish, "", true)
	for b: Button in [Look.button("Back to normal", _reset), done]:
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		top.add_child(b)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = SIZE_EXPAND | SIZE_SHRINK_CENTER
	col.add_child(frame)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 44)
	grid.add_theme_constant_override("v_separation", 22)
	frame.add_child(grid)
	for id: String in Rules.OPTIONS:
		if id not in skip:
			grid.add_child(_row(id))
	refresh()
	done.grab_focus.call_deferred()
	Look.reveal(self)


func finish() -> void:
	Config.save()
	closed.emit()


func _row(id: String) -> HBoxContainer:
	var option: Dictionary = Rules.OPTIONS[id]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	words.add_child(Look.label(option.title, 30))
	words.add_child(Look.label(option.hint, 20, Look.LIME))
	row.add_child(words)
	var value := Look.label("", 28)
	value.custom_minimum_size.x = 166
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.size_flags_vertical = SIZE_SHRINK_CENTER
	var less := Look.button("<", _step.bind(id, -1))
	var more := Look.button(">", _step.bind(id, 1))
	less.accessibility_name = "%s, previous" % option.title
	more.accessibility_name = "%s, next" % option.title
	for c: Control in [less, value, more]:
		row.add_child(c)
	for b: Button in [less, more]:
		b.custom_minimum_size = Vector2(70, 80)
	_rows[id] = [less, value, more]
	return row


func _step(id: String, by: int) -> void:
	var values: Array = Rules.OPTIONS[id].values
	rules[id] = values[clampi(values.find(rules[id]) + by, 0, values.size() - 1)]
	changed.emit()
	refresh()


func _reset() -> void:
	for id in _rows:
		rules[id] = Rules.OPTIONS[id].normal
	changed.emit()
	refresh()


func refresh() -> void:
	for id in _rows:
		var option: Dictionary = Rules.OPTIONS[id]
		_rows[id][0].disabled = rules[id] == option.values[0]
		_rows[id][1].text = Rules.text(id, rules[id])
		_rows[id][1].add_theme_color_override("font_color", Look.WAX if rules[id] == option.normal else Look.FLAME)
		_rows[id][2].disabled = rules[id] == option.values[-1]
