extends Node
## Drives the player's fighter with synthetic fingers, then pauses and resumes.

var m: Match
var failed := false
var _held := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Config.opponents = 1
	Config.rules = Rules.normal()
	_check("music and jet loop", Sfx.MUSIC.values().all(func(s): return s.loop) and Sfx.JET.loop)
	_check("sounds are short and small", Sfx._bank.values().all(func(b): return range(b.streams_count).all(func(i):
		var s: AudioStream = b.get_stream(i)
		if s is AudioStreamOggVorbis:  # the gunshots: compressed, so no raw buffer to keep small
			return s.get_length() > 0.03 and s.get_length() < 3.0 and not s.loop
		# Android crashed on a raw buffer above 60 kB, so they stay well below it.
		return s.get_length() > 0.03 and s.get_length() < 3.0 and s.data.size() < 60000 and s.loop_mode == AudioStreamWAV.LOOP_DISABLED)))
	Match.autoplay = false
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _ticks(5)
	var me := m.fighters[0]
	m.fighters[1].process_mode = Node.PROCESS_MODE_DISABLED
	m.fighters[1].position = Vector2(3300, 1500)
	me.respawn(Vector2(1100, 1020))  # drops anything picked up where it first appeared
	await _ticks(30)
	var view := m.touch.size
	_check("controls fill the screen", view.x >= 1000 and view.y >= 600)
	var x0 := me.position.x
	var left := m.touch.place("move")
	_finger(0, left, true)
	_drag(0, left + Vector2(-80, 0))
	await _ticks(30)
	_check("left stick runs", me.position.x < x0 - 60)
	_drag(0, left + Vector2(10, 80))
	await _ticks(5)
	_check("pulling the stick down crouches", me.crouching)
	var y0 := me.position.y
	_drag(0, left + Vector2(0, -80))
	await _ticks(roundi(25 / Fighter.PACE))
	_check("pushing up flies", me.position.y < y0 - 50 and me.fuel < 1.0)
	var right := m.touch.place("aim")
	_finger(1, right, true)
	_drag(1, right + Vector2(30, 0))
	await _ticks(10)
	_check("gentle aim holds fire", me.slots[0].mag == 28 and me.intent.aim.x > 0.9)
	_drag(1, right + Vector2(80, 0))
	await _ticks(20)
	_check("full aim fires while flying", me.slots[0].mag < 28)
	_finger(1, right + Vector2(80, 0), false)
	_finger(2, m.touch.place("pot"), true)
	await _ticks(5)
	_check("firepot button throws one", me.pots == 1)
	_finger(2, Vector2.ZERO, false)
	_finger(0, Vector2.ZERO, false)
	var pad := m.touch
	_finger(3, pad.place("move") + Vector2(-60, 0), true)
	_check("tapping a stick's arrow works without dragging", pad.move.x < -0.7)
	_finger(4, pad.place("move") + Vector2(60, 0), true)
	_check("a new thumb takes over a stick", pad.move.x > 0.7)
	_finger(4, Vector2.ZERO, false)
	_check("and hands it back", pad.move.x < -0.7)
	_drag(3, pad.place("move") + Vector2(-300, 0))
	_drag(3, pad.place("move") + Vector2(-150, 0))
	_check("a stick stays put when the thumb slides past it", pad.move.x < -0.7)
	_drag(3, pad.place("move"))
	_check("and still centres where it is drawn", pad.move == Vector2.ZERO)
	_finger(3, Vector2.ZERO, false)
	_finger(3, Vector2(pad.size.x * 0.5, 330), true)
	_check("touching empty screen does nothing", pad.move == Vector2.ZERO and pad.aim == Vector2.ZERO)
	_drag(3, pad.place("pot"))
	_check("nor does sliding from there over a button", not pad.held("pot"))
	_drag(3, pad.place("move") + Vector2(60, 0))
	_check("sliding onto a stick takes hold of it", pad.move.x > 0.7)
	_finger(3, Vector2.ZERO, false)
	await _ticks(60)
	var mag: int = me.slots[0].mag
	_finger(5, pad.place("aim"), true)
	_finger(5, Vector2.ZERO, false)
	await _ticks(20)
	_check("tapping the aim stick fires", me.slots[0].mag < mag and not pad.firing())
	_finger(6, pad.place("bash"), true)
	await _ticks(3)
	_check("the bell button swings the snuffer", me.since_bash < 0.2)
	_finger(6, Vector2.ZERO, false)
	Config.controls.pot = Vector3(400, 300, 1.4)
	_finger(6, Vector2(400 + 50, pad.size.y - 300), true)
	_check("a moved, larger button answers in its new place", pad.held("pot"))
	_finger(6, Vector2.ZERO, false)
	pad.put("pot", Vector2(-500, 5000))
	_check("controls cannot be lost off screen", Rect2(Vector2.ZERO, pad.size).encloses(Rect2(pad.place("pot"), Vector2.ZERO).grow(pad.radius("pot") - 0.1)))
	pad.put("pot", Vector2(400, -50))
	_check("controls reach the very top", is_equal_approx(pad.place("pot").y, pad.radius("pot")))
	pad.put("pot", Vector2(pad.size.x, 0))
	_check("but stay clear of the pause button", pad.place("pot").y - pad.radius("pot") >= TouchControls.PAUSE_CORNER.y - 0.1)
	Config.controls = Config.CONTROLS.duplicate()
	m._pause()
	_check("pause stops play and lifts fingers", get_tree().paused and m.touch.move == Vector2.ZERO)
	m._edit_controls()
	var editor: ControlsEditor = m._panel.get_child(1)
	editor._pad.picked = "reload"
	editor._resize(ControlsEditor.STEP)
	_check("controls can be resized mid-match", is_equal_approx(Config.controls.reload.z, 1.1) and not pad.visible)
	for i in 10:
		editor._resize(-ControlsEditor.STEP)
	var small: float = Config.controls.reload.z
	for i in 20:
		editor._resize(ControlsEditor.STEP)
	_check("sizes run from half to double", is_equal_approx(small, 0.5) and is_equal_approx(Config.controls.reload.z, 2.0))
	var from := editor._pad.place("reload")
	editor._gui_input(_mouse(from, true))
	editor._gui_input(_mouse(Vector2(editor.size.x * 0.5, 0)))
	editor._gui_input(_mouse(Vector2(editor.size.x * 0.5, 0), false))
	await get_tree().process_frame
	_check("a control can be dragged to the top", is_equal_approx(editor._pad.place("reload").y, editor._pad.radius("reload")))
	_check("and the bar steps out of its way", editor.bar.position.y > editor.size.y * 0.5)
	editor._reset()
	editor.closed.emit()
	await get_tree().process_frame
	_check("closing the editor returns to the match menu", pad.visible and m._panel.get_child(0).visible)
	m._resume()
	_check("resume restarts play", not get_tree().paused)
	get_tree().quit(1 if failed else 0)


func _check(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", what)
	failed = failed or not good


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _finger(i: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = down
	get_viewport().push_input(e, true)


## Mouse events as the editor gets them; a phone's first finger arrives as these too.
func _mouse(at: Vector2, down := true, motion := true) -> InputEvent:
	if motion and down and _held:
		var mm := InputEventMouseMotion.new()
		mm.position = at
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		return mm
	_held = down
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = down
	mb.position = at
	return mb


func _drag(i: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = at
	get_viewport().push_input(e, true)
