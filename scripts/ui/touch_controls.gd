class_name TouchControls
extends Control
## Twin sticks and five buttons, placed by Config.controls. They never move during play: a
## touch on or just around a stick counts from the stick's centre, and one elsewhere does nothing
## until it slides onto a stick. Pushing the aim stick past its inner ring fires, and so does a tap.

const REACH := 78.0
const GRAB := 1.6  # how far out a stick can be caught, in its own radii
const STICKS := ["move", "aim"]
const BUTTONS := ["pot", "swap", "reload", "bash", "zoom"]
const PAUSE_CORNER := Vector2(110, 100)
const FIRE_AT := 0.7  # how far the aim stick goes before the gun fires
const BEHIND := 0.35  # how solid a control is with a fighter behind it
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
var _drawn := {}  # control -> what it showed when last drawn; drawing costs weak phones more than checking
var _faces := {}  # control -> the node it is drawn on, so each can fade alone


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	in_use = OS.has_feature("mobile")
	_insets = Config.side_insets(size)
	for id: String in STICKS + BUTTONS:
		var face := Node2D.new()
		face.draw.connect(_paint.bind(face, id))
		add_child(face)
		_faces[id] = face
	for id in Config.unplaced:
		_find_room(id)
	Config.unplaced.clear()


## Puts a control the saved layout does not know in the free place nearest to its usual one.
func _find_room(id: String) -> void:
	var usual := place(id)
	var spots: Array[Vector2] = [usual]
	for x in range(50, int(size.x), 20):
		for y in range(320, int(size.y), 20):  # below the top board and the list of kills
			spots.append(_fit(id, Vector2(x, y)))
	spots.sort_custom(func(a, b): return a.distance_squared_to(usual) < b.distance_squared_to(usual))
	for at in spots:
		if (STICKS + BUTTONS).all(func(o): return o == id or at.distance_to(place(o)) >= radius(o) + radius(id) + 4.0):
			put(id, at)
			return


func _notification(what: int) -> void:
	# Android may never report the lift if another window takes the touch.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		clear()


func held(button: String) -> bool:
	return _fingers.values().any(func(d): return d.role == button)


func firing() -> bool:
	return aim.length() > FIRE_AT or Time.get_ticks_msec() < _tap_until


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


func _process(delta: float) -> void:
	_insets = Config.side_insets(size)
	var people := Fighter.on_screen(get_tree())
	for id: String in _faces:
		var face: Node2D = _faces[id]
		face.visible = in_use or editing
		var box := Rect2(place(id), Vector2.ZERO).grow(radius(id))
		var solid := 0.8 if _fingers.is_empty() or not held(id) else 1.0
		if editing:
			solid = 1.0
		elif people.any(func(r): return r.intersects(box)):
			solid = BEHIND
		face.modulate.a = move_toward(face.modulate.a, solid, delta * 5.0)
		var looks := _looks(id)
		if looks != _drawn.get(id):
			_drawn[id] = looks
			face.queue_redraw()
	if editing:
		queue_redraw()


## Everything that changes how a control is drawn.
func _looks(id: String) -> Array:
	var out := [place(id), Config.controls[id].z, held(id), editing]
	match id:
		"move": out.append(move)
		"aim": out.append(aim)
	if player and id in BUTTONS:
		out.append_array([player.pots, player.slots.size(), player.active, player.zoom, player.reload_left if id == "reload" else 0.0])
		if player.slots.size() > 1:
			out.append(player.slots[1 - player.active].id)
	return out


func _paint(on: Node2D, id: String) -> void:
	if id in STICKS:
		_stick(on, id, move if id == "move" else aim, Look.LIME if id == "move" else Look.FLAME)
		return
	var usable := editing
	if player:
		usable = player.pots > 0 if id == "pot" else (player.slots.size() > 1 if id == "swap" else true)
	on.draw_set_transform(place(id) + Vector2(0, 2 if held(id) else 0), 0.0, Vector2.ONE * Config.controls[id].z)
	_button(on, id, usable)


func _draw() -> void:
	if editing:
		draw_arc(place(picked), radius(picked) + 7.0, 0, TAU, 64, Look.WAX, 4.0, true)


func _button(on: CanvasItem, b: String, usable: bool) -> void:
	var c := Color(Look.WAX, 1.0 if usable else 0.35)
	_disc(on, Vector2.ZERO, 42.0, Look.FLAME if held(b) else Look.STONE.lightened(0.1))
	match b:
		"pot":
			var left := str(player.pots if player else Fighter.MAX_POTS)
			Look.firepot(on, Vector2.ZERO, 50.0, usable)
			on.draw_circle(Vector2(32, 28), 15.0, Look.INK)
			on.draw_circle(Vector2(32, 28), 13.0, Look.FLAME if usable else Look.LIME)
			var w := Look.TEXT.get_string_size(left, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			on.draw_string(Look.TEXT, Vector2(32 - w * 0.5, 35), left, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Look.INK)
		"swap":
			if usable and player:
				var k: float = Config.controls[b].z
				on.draw_set_transform(place(b) + Vector2(-18, 0) * k, -0.3, Vector2(1.05, 1.05) * k)
				FighterArt.draw_gun(on, player.slots[1 - player.active].id)
			else:
				Look.icon(on, "swords", Vector2.ZERO, 46.0, c)
		"bash":
			var k: float = Config.controls[b].z
			on.draw_set_transform(place(b) + Vector2(-16, 13) * k, -0.75, Vector2(0.95, 0.95) * k)
			FighterArt.draw_gun(on, "snuffer")
		"zoom":
			var near := player.zoom if player else 1
			if near > 1:
				Look.text(on, Vector2(0, 13), "%dx" % near, 38, Look.FLAME, 0.5)
			else:
				on.draw_arc(Vector2(-5, -5), 15.0, 0, TAU, 32, c, 5.0, true)
				on.draw_line(Vector2(6, 6), Vector2(19, 19), c, 7.0, true)
		"reload":
			Look.icon(on, "reload", Vector2.ZERO, 46.0, c)
			if player and player.reload_left > 0.0:
				var whole: float = Weapons.DEFS[player.weapon_id()].reload
				on.draw_arc(Vector2.ZERO, 45.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - player.reload_left / whole), 40, Look.FLAME, 6.0)


func _disc(on: CanvasItem, at: Vector2, r: float, tone: Color, a := 1.0) -> void:
	var half := Vector2(r, r) * 1.06
	on.draw_texture_rect(DISC, Rect2(at - half, half * 2.0), false, Color(Color.WHITE.lerp(tone, 0.45), a))


func _stick(on: CanvasItem, role: String, v: Vector2, tint: Color) -> void:
	on.draw_set_transform(place(role), 0.0, Vector2.ONE * Config.controls[role].z)
	_disc(on, Vector2.ZERO, REACH + 8.0, tint, 0.62)
	for i in 4:
		var way := Vector2.from_angle(PI * 0.5 * i)
		var side := way.orthogonal() * 7.0
		on.draw_colored_polygon(PackedVector2Array([way * (REACH - 9), way * (REACH - 20) + side, way * (REACH - 20) - side]), Color(tint, 0.7))
	if role == "aim":
		on.draw_arc(Vector2.ZERO, REACH * FIRE_AT, 0, TAU, 40, Color(tint, 0.45), 2.0)
	var knob := v * REACH
	on.draw_texture_rect(KNOB, Rect2(knob - Vector2(38, 38), Vector2(76, 76)), false, tint.lightened(0.15))
	if role == "aim":
		for i in 4:
			var way := Vector2.from_angle(PI * 0.5 * i)
			on.draw_line(knob + way * 7.0, knob + way * 17.0, Look.INK, 3.0)
	else:
		on.draw_circle(knob, 7.0, Look.INK)
