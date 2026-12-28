class_name CandleRow
extends Control
## Light a candle for each opponent. Tap, drag, or use left and right.

signal changed(count: int)

const GAP := 70.0
const COUNT := 7

var value := 4
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(GAP * COUNT, 150)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	focus_mode = FOCUS_ALL
	_name_it()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _name_it() -> void:
	accessibility_name = "Opponents, %d of %d. Left and right change it" % [value, COUNT]


func _set_value(v: int) -> void:
	v = clampi(v, 1, COUNT)
	if v != value:
		value = v
		_name_it()
		Sfx.play_ui("tap")
		changed.emit(value)


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_set_value(int(event.position.x / GAP) + 1)
		accept_event()
	elif event.is_action_pressed("ui_left"):
		_set_value(value - 1)
		accept_event()
	elif event.is_action_pressed("ui_right"):
		_set_value(value + 1)
		accept_event()


func _draw() -> void:
	Look.ledge(self, Vector2(0, 132), GAP * COUNT, 0.8)
	for i in COUNT:
		var h: float = 50.0 + [10, 24, 0, 18, 6, 28, 12][i]
		Look.candle(self, Vector2(GAP * (i + 0.5), 131), 30.0, h, i < value, Look.TINTS[i + 1], _t + i * 1.7)
	if has_focus():
		draw_style_box(get_theme_stylebox("focus", "Button"), Rect2(-10, -4, size.x + 20, size.y + 8))
