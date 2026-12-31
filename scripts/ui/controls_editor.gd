class_name ControlsEditor
extends Control
## Arrange the touch controls: drag one to move it, then make it bigger or smaller.
## Opened from Settings and from the match menu. Changes are kept when it closes.

signal closed

const NAMES := {"move": "Move stick", "aim": "Aim and fire stick", "pot": "Firepot", "swap": "Swap weapon", "reload": "Reload", "bash": "Candle snuffer", "zoom": "Zoom"}
const STEP := 0.1

var bar: PanelContainer
var _pad := TouchControls.new()
var _name: Label
var _smaller: Button
var _bigger: Button
var _grip: Variant = null  # from the picked control's centre to the finger, while dragging


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Look.theme()
	_pad.editing = true
	add_child(_pad)
	bar = PanelContainer.new()
	add_child(bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	bar.add_child(col)
	_name = Look.label("", 24, Look.LIME)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	_smaller = Look.button("Smaller", _resize.bind(-STEP))
	_bigger = Look.button("Bigger", _resize.bind(STEP))
	var done := Look.button("Done", finish, "", true)
	for b: Button in [_smaller, _bigger, Look.button("Reset all", _reset), done]:
		row.add_child(b)
	bar.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE)
	bar.grow_horizontal = GROW_DIRECTION_BOTH
	_show_picked()
	done.grab_focus.call_deferred()


func finish() -> void:
	Config.save()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		finish()


## Touches arrive here as mouse events too, so one path serves both.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var id := _pad.control_at(event.position, Config.CONTROLS.keys()) if event.pressed else ""
		_grip = null
		if id != "":
			_pad.picked = id
			_grip = event.position - _pad.place(id)
			_show_picked()
	elif event is InputEventMouseMotion and _grip != null:
		_pad.put(_pad.picked, event.position - _grip)
		_place_bar()


func _resize(step: float) -> void:
	var spot: Vector3 = Config.controls[_pad.picked]
	spot.z = clampf(snappedf(spot.z + step, STEP), Config.CONTROL_SIZES.x, Config.CONTROL_SIZES.y)
	Config.controls[_pad.picked] = spot
	_show_picked()


func _reset() -> void:
	Config.controls = Config.CONTROLS.duplicate()
	Config.unplaced.clear()
	_show_picked()


## Controls may sit anywhere, so the bar moves to the bottom when one is under it at the top.
func _place_bar() -> void:
	var h := bar.get_combined_minimum_size().y + 20.0
	var half := bar.get_combined_minimum_size().x * 0.5 + 20.0
	var top := Config.CONTROLS.keys().any(func(id):
		var at := _pad.place(id)
		return at.y - _pad.radius(id) < h and absf(at.x - size.x * 0.5) < half + _pad.radius(id))
	bar.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM if top else PRESET_CENTER_TOP, PRESET_MODE_MINSIZE)
	bar.grow_horizontal = GROW_DIRECTION_BOTH
	bar.grow_vertical = GROW_DIRECTION_BEGIN if top else GROW_DIRECTION_END


func _show_picked() -> void:
	var k: float = Config.controls[_pad.picked].z
	_name.text = "Drag a control to move it.  %s: %d%%" % [NAMES[_pad.picked], roundi(k * 100.0)]
	_smaller.disabled = k <= Config.CONTROL_SIZES.x + 0.01
	_bigger.disabled = k >= Config.CONTROL_SIZES.y - 0.01
	_place_bar.call_deferred()
