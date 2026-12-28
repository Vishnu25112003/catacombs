class_name TouchControls
extends Control
## Twin sticks and four buttons, placed by Config.controls. They never move during play: a
## touch on or just around a stick counts from the stick's centre, and one elsewhere does nothing
## until it slides onto a stick. Pushing the aim stick past its inner ring fires, and so does a tap.

const REACH := 78.0
const GRAB := 1.6  # how far out a stick can be caught, in its own radii
const STICKS := ["move", "aim"]
const BUTTONS := ["pot", "swap", "reload", "bash"]
const PAUSE_CORNER := Vector2(110, 100)
const TAP_MS := 250
const TAP_SLIP := 18.0
const DISC := preload("res://assets/art/disc.png")
const KNOB := preload("res://assets/art/knob.png")

var in_use := false
var locked := false
var move := Vector2.ZERO
var aim := Vector2.ZERO
var player: Fighter
## While arranging, nothing is played: controls are only drawn, with one picked out.
var editing := false
var picked := "aim"
var _fingers := {}  # touch index -> role, at, start, since; the newest finger on a role wins
var _insets := Vector2.ZERO
var _tap_until := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	in_use = OS.has_feature("mobile")
	_insets = Config.side_insets(size)


func _notification(what: int) -> void:
	# Android may never report the lift if another window takes the touch.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		clear()


func held(button: String) -> bool:
	return _fingers.values().any(func(d): return d.role == button)


func firing() -> bool:
	return aim.length() > 0.6 or Time.get_ticks_msec() < _tap_until


func clear() -> void:
	_fingers.clear()
	_tap_until = 0
	_update()


func radius(id: String) -> float:
	return (REACH + 8.0 if id in STICKS else 42.0) * Config.controls[id].z


## Centre of a control, always wholly on screen and clear of the pause button, which takes any touch in its corner.
func place(id: String) -> Vector2:
	var c: Vector3 = Config.controls[id]
	return _fit(id, Vector2(c.x + (_insets.x if c.x >= 0.0 else size.x - _insets.y), size.y - c.y))


func put(id: String, at: Vector2) -> void:
	at = _fit(id, at)
	var left := at.x < size.x * 0.5
	Config.controls[id] = Vector3(at.x - _insets.x if left else at.x - size.x + _insets.y, size.y - at.y, Config.controls[id].z)


func _fit(id: String, at: Vector2) -> Vector2:
	var r := radius(id)
	at = at.clamp(Vector2(_insets.x + r, r), Vector2(size.x - _insets.y - r, size.y - r).max(Vector2(_insets.x + r, r)))
	if at.x + r > size.x - _insets.y - PAUSE_CORNER.x and at.y - r < PAUSE_CORNER.y:
		at.y = minf(PAUSE_CORNER.y + r, size.y - r)
	return at


## The control under a point, judged by how deep inside it the point is.
func control_at(at: Vector2, ids: Array, slack := 1.15) -> String:
	var best := ""
	var best_d := slack
	for id: String in ids:
		var d := at.distance_to(place(id)) / radius(id)
		if d < best_d:
			best_d = d
			best = id
	return best


func _input(event: InputEvent) -> void:
	if locked or editing:
		return
	if event is InputEventScreenTouch:
		in_use = true
		if event.pressed:
			_press(event.index, event.position)
		else:
			_lift(event.index)
		_update()
	elif event is InputEventScreenDrag:
		if not _fingers.has(event.index):
			_press(event.index, event.position)  # it was down before play resumed
		else:
			var finger: Dictionary = _fingers[event.index]
			finger.at = event.position
			if finger.role == "":
				finger.role = control_at(event.position, STICKS, GRAB)
		_update()
	elif event is InputEventKey and event.pressed and not OS.has_feature("mobile"):
		in_use = false


func _press(index: int, at: Vector2) -> void:
	_fingers.erase(index)
	if at.x > size.x - _insets.y - PAUSE_CORNER.x and at.y < PAUSE_CORNER.y:
		return
	var role := control_at(at, BUTTONS)
	if role == "":
		role = control_at(at, STICKS, GRAB)
	_fingers[index] = {"role": role, "at": at, "start": at, "since": Time.get_ticks_msec()}


func _lift(index: int) -> void:
	var d: Dictionary = _fingers.get(index, {})
	_fingers.erase(index)
	if d.get("role", "") == "aim" and Time.get_ticks_msec() - d.since < TAP_MS and d.at.distance_to(d.start) < TAP_SLIP:
		_tap_until = Time.get_ticks_msec() + 100


func _update() -> void:
	move = Vector2.ZERO
	aim = Vector2.ZERO
	for d in _fingers.values():
		if d.role in STICKS:
			var v: Vector2 = ((d.at - place(d.role)) / (REACH * Config.controls[d.role].z)).limit_length(1.0)
			if d.role == "move":
				move = v if v.length() > 0.15 else Vector2.ZERO
			else:
				aim = v


func _process(_delta: float) -> void:
	_insets = Config.side_insets(size)
	queue_redraw()


func _draw() -> void:
	if not in_use and not editing:
		return
	_stick("move", move, Look.LIME)
	_stick("aim", aim, Look.FLAME)
	for b: String in BUTTONS:
		var usable := editing
		if player:
			usable = player.pots > 0 if b == "pot" else (player.slots.size() > 1 if b == "swap" else true)
		draw_set_transform(place(b) + Vector2(0, 2 if held(b) else 0), 0.0, Vector2.ONE * Config.controls[b].z)
		_button(b, usable)
	draw_set_transform(Vector2.ZERO)
	if editing:
		draw_arc(place(picked), radius(picked) + 7.0, 0, TAU, 64, Look.WAX, 4.0, true)


func _button(b: String, usable: bool) -> void:
	var c := Color(Look.WAX, 1.0 if usable else 0.35)
	_disc(Vector2.ZERO, 42.0, Look.FLAME if held(b) else Look.STONE.lightened(0.1))
	match b:
		"pot":
			var left := str(player.pots if player else Fighter.MAX_POTS)
			Look.firepot(self, Vector2.ZERO, 50.0, usable)
			draw_circle(Vector2(32, 28), 15.0, Look.INK)
			draw_circle(Vector2(32, 28), 13.0, Look.FLAME if usable else Look.LIME)
			var w := Look.TEXT.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			draw_string(Look.TEXT, Vector2(32 - w * 0.5, 35), left, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Look.INK)
		"swap":
			if usable and player:
				var k: float = Config.controls[b].z
				draw_set_transform(place(b) + Vector2(-18, 0) * k, -0.3, Vector2(1.05, 1.05) * k)
				FighterArt.draw_gun(self, player.slots[1 - player.active].id)
			else:
				Look.icon(self, "swords", Vector2.ZERO, 46.0, c)
		"bash":
			var k: float = Config.controls[b].z
			draw_set_transform(place(b) + Vector2(-16, 13) * k, -0.75, Vector2(0.95, 0.95) * k)
			FighterArt.draw_gun(self, "snuffer")
		"reload":
			Look.icon(self, "reload", Vector2.ZERO, 46.0, c)
			if player and player.reload_left > 0.0:
				var whole: float = Weapons.DEFS[player.weapon_id()].reload
				draw_arc(Vector2.ZERO, 45.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - player.reload_left / whole), 40, Look.FLAME, 6.0)


func _disc(at: Vector2, r: float, tone: Color, a := 1.0) -> void:
	var half := Vector2(r, r) * 1.06
	draw_texture_rect(DISC, Rect2(at - half, half * 2.0), false, Color(Color.WHITE.lerp(tone, 0.45), a))


func _stick(role: String, v: Vector2, tint: Color) -> void:
	draw_set_transform(place(role), 0.0, Vector2.ONE * Config.controls[role].z)
	_disc(Vector2.ZERO, REACH + 8.0, tint, 0.62)
	for i in 4:
		var way := Vector2.from_angle(PI * 0.5 * i)
		var side := way.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([way * (REACH - 9), way * (REACH - 20) + side, way * (REACH - 20) - side]), Color(tint, 0.7))
	if role == "aim":
		draw_arc(Vector2.ZERO, REACH * 0.6, 0, TAU, 40, Color(tint, 0.45), 2.0)
	var knob := v * REACH
	draw_texture_rect(KNOB, Rect2(knob - Vector2(38, 38), Vector2(76, 76)), false, tint.lightened(0.15))
	if role == "aim":
		for i in 4:
			var way := Vector2.from_angle(PI * 0.5 * i)
			draw_line(knob + way * 7.0, knob + way * 17.0, Look.INK, 3.0)
	else:
		draw_circle(knob, 7.0, Look.INK)
