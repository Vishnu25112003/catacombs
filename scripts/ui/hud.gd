class_name Hud
extends Control
## Boards along the top: your candle, breath and rounds in the middle, the clock on the left, the score on the right.

var player: Fighter
var time_left := 0.0
var leader := ""
var respawn_in := 0.0
var _feed: Array[Dictionary] = []
var _t := 0.0
var _end := {}  # who or what killed us last
var shade: ShaderMaterial
var touch: TouchControls
var _spot := Vector2.ZERO
var _spot_for := []  # what _spot was worked out for
var _drawn := [[], [], [], []]  # what each board and the messages showed when last drawn; drawing costs weak phones more than checking
var _boards: Array[Node2D] = []  # you, clock and score, each fading alone when someone is behind it

const YOU_W := 372.0
const CLOCK_W := 184.0
const GAP := 12.0
const PAUSE := 90.0  # what the pause button takes from the right edge
const FEED := Vector2i(330, 152)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in 3:
		var board := Node2D.new()
		board.draw.connect(_paint.bind(board, i))
		add_child(board)
		_boards.append(board)


func note(text: String, tint: Color) -> void:
	_feed.append({"text": text, "tint": tint, "left": 4.5})
	if _feed.size() > 4:
		_feed.pop_front()


func kill(killer: Fighter, victim: Fighter, weapon: String) -> void:
	note("", killer.tint)
	_feed[-1].merge({"from": killer.display_name, "to": victim.display_name, "to_tint": victim.tint, "weapon": weapon})


## We died. Killed by ourselves if the killer is us.
func fell(killer: Fighter, weapon: String) -> void:
	_end = {"own": killer == player, "by": killer.display_name, "tint": killer.tint, "weapon": weapon}


func _process(delta: float) -> void:
	_t += delta
	if player.alive and respawn_in <= 0.0:
		_end = {}
	if shade:
		var hurt := 1.0 - clampf(player.since_hurt / 0.45, 0.0, 1.0) if player.alive else 0.5
		if player.alive and player.health < 30.0:
			hurt = maxf(hurt, 0.35)
		shade.set_shader_parameter("hurt", hurt)
	for i in range(_feed.size() - 1, -1, -1):
		_feed[i].left -= delta
		if _feed[i].left <= 0.0:
			_feed.remove_at(i)
	var people := Fighter.on_screen(get_tree())
	var at := _places()
	for i in 3:
		var hides := people.any(func(r): return r.intersects(at[i]))
		_boards[i].modulate.a = move_toward(_boards[i].modulate.a, TouchControls.BEHIND if hides else 1.0, delta * 5.0)
	var tick := int(_t * 16.0)  # the flames' own pace
	var now := [[at[0], tick], [at[1], ceili(time_left) if time_left != INF else -1], [at[2], player.kills, leader],
		[size, ceili(respawn_in), player.alive, _feed.map(func(row): return [row.text, minf(1.0, snappedf(row.left, 0.05))]), _feed_spot()]]
	for i in 4:
		if now[i] != _drawn[i]:
			_drawn[i] = now[i]
			(_boards[i] if i < 3 else self).queue_redraw()
			if i == 0 or i == 2:
				_describe()


## Everything here is drawn, so this is all a screen reader gets.
func _describe() -> void:
	var words := "Out for a moment"
	if player.alive and not player.slots.is_empty():
		var slot := player.slots[player.active]
		words = ("Zoom %dx. " % player.zoom if player.zoom > 1 else "") + "Health %d. %s, %d rounds. %d firepots" % [ceili(player.health), Weapons.DEFS[slot.id].name, slot.mag, player.pots]
	words += ". %d kills. %s" % [player.kills, leader]
	if accessibility_name != words:
		accessibility_name = words


func _places() -> Array[Rect2]:
	var inset := Config.side_insets(size)
	var score_w := _score_width()
	var left := (size.x + inset.x - inset.y - YOU_W) * 0.5
	left = minf(left, size.x - inset.y - PAUSE - GAP * 2.0 - score_w - YOU_W)  # a long name must not reach the pause button
	return [Rect2(left, 14, YOU_W, 126), Rect2(left - GAP - CLOCK_W, 14, CLOCK_W, 74), Rect2(left + YOU_W + GAP, 14, score_w, 92)]


func _paint(on: Node2D, i: int) -> void:
	var r := _places()[i]
	match i:
		0: _you(on, r.position)
		1: _clock(on, r.get_center().x)
		2: _score(on, r.position.x, r.size.x)


func _draw() -> void:
	var spot := _feed_spot()
	for i in _feed.size():
		var w := _feed_width(_feed[i])
		_feed_row(_feed[i], spot.x if spot.x > size.x * 0.5 else spot.x + w, spot.y + i * 38.0)
	if not player.alive:
		_death(Vector2(size.x * 0.5, 146.0))


## Where the list of kills goes: its outer edge and top. Usually the top right, or else the nearest place
## on either side that the player's own layout leaves free.
func _feed_spot() -> Vector2:
	var inset := Config.side_insets(size)
	var right := size.x - inset.y - 24.0
	var asked := [size, inset, Config.controls, touch != null and touch.in_use]
	if asked == _spot_for:
		return _spot
	_spot_for = asked.duplicate(true)
	_spot = Vector2(right, 122)
	if asked[3]:
		var taken := Config.CONTROLS.keys().map(func(id): return Rect2(touch.place(id), Vector2.ZERO).grow(touch.radius(id)))
		for y in range(122, int(size.y) - FEED.y, 12):
			for x: float in [right - FEED.x, inset.x + 24.0]:
				if not taken.any(func(r): return r.intersects(Rect2(Vector2(x, y), FEED))):
					_spot = Vector2(right if x > size.x * 0.5 else x, y)
					return _spot
	return _spot


## Who killed us and with what, or that we did it ourselves. Kept under the top board, so the fight stays in view.
func _death(top: Vector2) -> void:
	var own: bool = _end.get("own", false)
	var title := "Snuffed out"
	if own:
		title = "Your own flame got you"
	elif not _end.is_empty():
		title = "Killed by %s" % _end.by
	var wide := maxf(430.0, 100.0 + Look.TITLE.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x)
	draw_style_box(Look.panel(), Rect2(top - Vector2(wide * 0.5, 0), Vector2(wide, 88)))
	var x := top.x - wide * 0.5 + 78.0
	Look.icon(self, "skull", Vector2(x - 36, top.y + 44), 46.0, player.tint if own or _end.is_empty() else _end.tint)
	Look.text(self, Vector2(x, top.y + 40), title, 34, Look.WAX, 0.0, Look.TITLE)
	var after := x
	if not _end.is_empty():
		draw_set_transform(Vector2(x + 10, top.y + 62), 0.0, Vector2(0.8, 0.8))
		FighterArt.draw_gun(self, _end.weapon)
		draw_set_transform(Vector2.ZERO)
		after += 66.0 + Look.text(self, Vector2(x + 58, top.y + 70), Weapons.get_def(_end.weapon).name, 22, Look.WAX) + 14.0
	Look.text(self, Vector2(after, top.y + 70), "Relighting in %d" % ceili(respawn_in), 22, Look.LIME)


## Your candle burns down as you are hurt; breath, rounds and pots beside it.
func _you(on: CanvasItem, at: Vector2) -> void:
	on.draw_style_box(Look.panel(), Rect2(at, Vector2(YOU_W, 126)))
	var life := player.health / Fighter.MAX_HEALTH
	var foot := at + Vector2(52, 98)
	Look.quad(on, Rect2(foot - Vector2(15, 60), Vector2(30, 60)), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.25))
	if player.alive:
		var tint := player.tint if life > 0.3 else Color("ff6a4d")
		Look.candle(on, foot, 28.0, maxf(5.0, 56.0 * life), true, tint, _t)
	Look.ledge(on, foot - Vector2(24, 0), 48.0, 0.45)
	var x := at.x + 94.0
	Look.text(on, Vector2(x, at.y + 46), str(ceili(player.health)), 40, Look.WAX if life > 0.3 else Color("ff9a86"))
	Look.health(on, Rect2(x + 74, at.y + 22, 178, 18), player.health / Fighter.MAX_HEALTH, player.trail / Fighter.MAX_HEALTH)
	_gauge(on, Rect2(x + 74, at.y + 48, 178, 7), player.fuel, Color("8fd0c0") if player.fuel > 0.2 else Look.FLAME)
	if player.crouching and player.alive:  # the death message goes there
		Look.text(on, at + Vector2(YOU_W * 0.5, 152), "Crouching, half damage", 23, Look.WAX, 0.5)
	if player.slots.is_empty():
		return
	var slot := player.slots[player.active]
	var d: Dictionary = Weapons.DEFS[slot.id]
	on.draw_set_transform(Vector2(x + 10, at.y + 78), 0.0, Vector2(1.35, 1.35))
	FighterArt.draw_gun(on, slot.id)
	on.draw_set_transform(Vector2.ZERO)
	if player.reload_left > 0.0:
		_gauge(on, Rect2(x + 92, at.y + 66, 160, 14), 1.0 - player.reload_left / d.reload, Look.FLAME)
		Look.text(on, Vector2(x + 92, at.y + 102), "Reloading", 21, Look.LIME)
		return
	Look.text(on, Vector2(x + 92, at.y + 84), str(slot.mag), 34, Look.WAX if slot.mag > 0 else Look.FLAME)
	Look.text(on, Vector2(x + 98 + Look.TEXT.get_string_size(str(slot.mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x, at.y + 84), "/ %d" % slot.reserve, 23, Look.LIME)
	Look.text(on, Vector2(x + 92, at.y + 105), d.name + ("  %dx" % player.zoom if player.zoom > 1 else ""), 19, Look.LIME)
	for i in Fighter.MAX_POTS:
		Look.firepot(on, Vector2(x + 196 + i * 25, at.y + 76), 30.0, i < player.pots, _t + i)


func _gauge(on: CanvasItem, r: Rect2, fill: float, tint: Color) -> void:
	on.draw_rect(r.grow(3), Color("07120f"))
	on.draw_rect(r, Color("1d3438"))
	if fill > 0.0:
		var full := Rect2(r.position, Vector2(r.size.x * clampf(fill, 0.0, 1.0), r.size.y))
		Look.drop(on, full, tint.lightened(0.3), tint.darkened(0.35))
	for i in range(1, 5):
		var x := r.position.x + r.size.x * i / 5.0
		on.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.35), 2.0)


func _clock(on: CanvasItem, mid: float) -> void:
	for x in [-58.0, 58.0]:
		for i in 3:
			on.draw_arc(Vector2(mid + x, 1 + i * 8), 5.0, 0, TAU, 12, Color("7f9793"), 2.5)
	on.draw_style_box(Look.panel(), Rect2(mid - CLOCK_W * 0.5, 14, CLOCK_W, 74))
	var tint := Look.WAX if time_left > 20.0 else Look.FLAME
	Look.icon(on, "hourglass", Vector2(mid - 52, 47), 34.0, tint)
	if time_left == INF:
		for side in [-1.0, 1.0]:
			on.draw_arc(Vector2(mid + 24 + side * 11.0, 48), 11.0, 0, TAU, 24, tint, 4.5, true)
		return
	var secs := ceili(maxf(0.0, time_left))
	Look.text(on, Vector2(mid + 20, 60), "%d:%02d" % [secs / 60, secs % 60], 40, tint, 0.5)


func _score_width() -> float:
	return maxf(216.0, 100.0 + Look.TEXT.get_string_size(leader, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x)


func _score(on: CanvasItem, left: float, wide: float) -> void:
	on.draw_style_box(Look.panel(), Rect2(left, 14, wide, 92))
	Look.icon(on, "skull", Vector2(left + 42, 55), 48.0, player.tint)
	Look.text(on, Vector2(left + 76, 54), str(player.kills), 38, Look.WAX)
	Look.text(on, Vector2(left + 76, 80), leader, 20, Look.LIME)


func _feed_width(row: Dictionary) -> float:
	var wide := func(t: String) -> float: return Look.TEXT.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
	return wide.call(row.from) + wide.call(row.to) + 104.0 if row.has("weapon") else wide.call(row.text) + 28.0


func _feed_row(row: Dictionary, right: float, y: float) -> void:
	var a := minf(1.0, row.left)
	var px := 23
	if not row.has("weapon"):
		var w := _feed_width(row)
		draw_rect(Rect2(right - w, y, w, 34), Color(0.03, 0.08, 0.09, 0.66 * a))
		draw_rect(Rect2(right - 4, y, 4, 34), Color(row.tint, a))
		Look.text(self, Vector2(right - 14, y + 25), row.text, px, Color(row.tint, a), 1.0)
		return
	var from_w := Look.TEXT.get_string_size(row.from, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var left := right - _feed_width(row)
	draw_rect(Rect2(left, y, right - left, 34), Color(0.03, 0.08, 0.09, 0.66 * a))
	draw_rect(Rect2(left, y, 4, 34), Color(row.tint, a))
	Look.text(self, Vector2(left + 14, y + 25), row.from, px, Color(row.tint, a))
	if a > 0.6:
		draw_set_transform(Vector2(left + from_w + 32, y + 18), 0.0, Vector2(0.95, 0.95))
		FighterArt.draw_gun(self, row.weapon)
		draw_set_transform(Vector2.ZERO)
	Look.text(self, Vector2(right - 12, y + 25), row.to, px, Color(row.to_tint, a), 1.0)
