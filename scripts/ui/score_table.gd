class_name ScoreTable
extends VBoxContainer
## The final standings: place, name, kills, deaths. The winner is on an ember plate, you are outlined;
## a player's own colour shows only on their candle.

const WIDE := 760.0
const PLACE := 56.0
const NUMBER := 110.0
const CANDLE := 26.0


func _init(list: Array[Fighter], me: Fighter) -> void:
	add_theme_constant_override("separation", 4)
	size_flags_horizontal = SIZE_EXPAND_FILL
	for i in list.size():
		add_child(_row(i, list[i], list[i] == me))


static func header() -> Control:
	var row := _cells(["", "Player", "Kills", "Deaths"], 21, Look.LIME)
	var gap := Control.new()  # where the rows have a candle
	gap.custom_minimum_size.x = CANDLE
	row.add_child(gap)
	row.move_child(gap, 1)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_theme_constant_override("margin_right", 16)
	pad.add_child(row)
	return pad


func _row(i: int, f: Fighter, mine: bool) -> Control:
	var first := i == 0
	var ink := Look.INK if first else (Look.LIME if f.gone else Look.WAX)
	var title := f.display_name + (" (left)" if f.gone else "")
	if mine and title != "You":
		title += " (you)"
	var row := _cells([str(i + 1), title, str(f.kills), str(f.deaths)], 25, ink)
	var candle := Control.new()
	candle.custom_minimum_size = Vector2(CANDLE, 34)
	candle.draw.connect(func(): Look.candle(candle, Vector2(CANDLE * 0.5, 34), 11.0, 16.0, not f.gone, f.tint, i * 0.3, 0.0))
	row.add_child(candle)
	row.move_child(candle, 1)
	var plate := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Look.FLAME if first else Color(Look.DEEP, 0.75 if i % 2 else 0.45)
	s.set_corner_radius_all(6)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	if mine:
		s.border_color = Look.WAX
		s.set_border_width_all(2)
	plate.add_theme_stylebox_override("panel", s)
	plate.add_child(row)
	return plate


static func _cells(texts: Array, px: int, tint: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = WIDE - 32.0
	row.add_theme_constant_override("separation", 12)
	for i in 4:
		var l := Look.label(texts[i], px, tint)
		if tint == Look.INK:
			l.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		l.custom_minimum_size.x = [PLACE, 0.0, NUMBER, NUMBER][i]
		if i == 1:
			l.size_flags_horizontal = SIZE_EXPAND_FILL
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(l)
	return row
