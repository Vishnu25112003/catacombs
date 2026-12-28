class_name Hud
extends Control
## One board centred along the top: your candle, breath and rounds, then the clock, then the score.

var player: Fighter
var time_left := 0.0
var leader := ""
var respawn_in := 0.0
var _feed: Array[Dictionary] = []
var _t := 0.0
var _end := {}  # who or what killed us last
var shade: ShaderMaterial

const YOU_W := 372.0
const CLOCK_W := 184.0
const GAP := 12.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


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
	_describe()
	for i in range(_feed.size() - 1, -1, -1):
		_feed[i].left -= delta
		if _feed[i].left <= 0.0:
			_feed.remove_at(i)
	queue_redraw()


## Everything here is drawn, so this is all a screen reader gets.
func _describe() -> void:
	var words := "Out for a moment"
	if player.alive and not player.slots.is_empty():
		var slot := player.slots[player.active]
		words = "Health %d. %s, %d rounds. %d firepots" % [ceili(player.health), Weapons.DEFS[slot.id].name, slot.mag, player.pots]
	words += ". %d kills. %s" % [player.kills, leader]
	if accessibility_name != words:
		accessibility_name = words


func _draw() -> void:
	var inset := Config.side_insets(size)
	var score_w := _score_width()
	var row := YOU_W + GAP + CLOCK_W + GAP + score_w
	var left := inset.x + (size.x - inset.x - inset.y - row) * 0.5
	_you(Vector2(left, 14.0))
	_clock(left + YOU_W + GAP + CLOCK_W * 0.5)
	_score(left + row - score_w, score_w)
	for i in _feed.size():
		_feed_row(_feed[i], size.x - inset.y - 24.0, 122.0 + i * 38.0)
	if not player.alive:
		var mid := size * Vector2(0.5, 0.42)
		_death(mid)


## Who killed us and with what, or that we did it ourselves.
func _death(mid: Vector2) -> void:
	var own: bool = _end.get("own", false)
	var title := "Snuffed out"
	if own:
		title = "Your own flame got you"
	elif not _end.is_empty():
		title = "Killed by %s" % _end.by
	var wide := maxf(560.0, 190.0 + Look.TITLE.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x)
	draw_style_box(Look.panel(), Rect2(mid - Vector2(wide * 0.5, 100), Vector2(wide, 196)))
	var x := mid.x - wide * 0.5 + 130.0
	Look.icon(self, "skull", Vector2(x - 62, mid.y - 6), 84.0, player.tint if own or _end.is_empty() else _end.tint)
	Look.text(self, Vector2(x, mid.y - 26), title, 54, Look.WAX, 0.0, Look.TITLE)
	if not _end.is_empty():
		draw_set_transform(Vector2(x + 16, mid.y + 12))
		FighterArt.draw_gun(self, _end.weapon)
		draw_set_transform(Vector2.ZERO)
		var tool: String = Weapons.get_def(_end.weapon).name
		var how := "Your own %s" % tool if own else ("%s, up close" % tool if _end.weapon == "snuffer" else tool)
		Look.text(self, Vector2(x + 86, mid.y + 20), how, 27, Look.WAX)
	Look.text(self, Vector2(x, mid.y + 62), "Relighting in %d" % ceili(respawn_in), 25, Look.LIME)


## Your candle burns down as you are hurt; breath, rounds and pots beside it.
func _you(at: Vector2) -> void:
	draw_style_box(Look.panel(), Rect2(at, Vector2(YOU_W, 126)))
	var life := player.health / Fighter.MAX_HEALTH
	var foot := at + Vector2(52, 98)
	Look.quad(self, Rect2(foot - Vector2(15, 60), Vector2(30, 60)), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.25))
	if player.alive:
		var tint := player.tint if life > 0.3 else Color("ff6a4d")
		Look.candle(self, foot, 28.0, maxf(5.0, 56.0 * life), true, tint, _t)
	Look.ledge(self, foot - Vector2(24, 0), 48.0, 0.45)
	var x := at.x + 94.0
	Look.text(self, Vector2(x, at.y + 46), str(ceili(player.health)), 40, Look.WAX if life > 0.3 else Color("ff9a86"))
	Look.health(self, Rect2(x + 74, at.y + 22, 178, 18), player.health / Fighter.MAX_HEALTH, player.trail / Fighter.MAX_HEALTH)
	_gauge(Rect2(x + 74, at.y + 48, 178, 7), player.fuel, Color("8fd0c0") if player.fuel > 0.2 else Look.FLAME)
	if player.crouching:
		Look.text(self, at + Vector2(14, 152), "Crouching, half damage", 23, Look.WAX)
	if player.slots.is_empty():
		return
	var slot := player.slots[player.active]
	var d: Dictionary = Weapons.DEFS[slot.id]
	draw_set_transform(Vector2(x + 10, at.y + 78), 0.0, Vector2(1.35, 1.35))
	FighterArt.draw_gun(self, slot.id)
	draw_set_transform(Vector2.ZERO)
	if player.reload_left > 0.0:
		_gauge(Rect2(x + 92, at.y + 66, 160, 14), 1.0 - player.reload_left / d.reload, Look.FLAME)
		Look.text(self, Vector2(x + 92, at.y + 102), "Reloading", 21, Look.LIME)
		return
	Look.text(self, Vector2(x + 92, at.y + 84), str(slot.mag), 34, Look.WAX if slot.mag > 0 else Look.FLAME)
	Look.text(self, Vector2(x + 98 + Look.TEXT.get_string_size(str(slot.mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x, at.y + 84), "/ %d" % slot.reserve, 23, Look.LIME)
	Look.text(self, Vector2(x + 92, at.y + 105), d.name, 19, Look.LIME)
	for i in Fighter.MAX_POTS:
		Look.firepot(self, Vector2(x + 196 + i * 25, at.y + 76), 30.0, i < player.pots, _t + i)


func _gauge(r: Rect2, fill: float, tint: Color) -> void:
	draw_rect(r.grow(3), Color("07120f"))
	draw_rect(r, Color("1d3438"))
	if fill > 0.0:
		var full := Rect2(r.position, Vector2(r.size.x * clampf(fill, 0.0, 1.0), r.size.y))
		Look.drop(self, full, tint.lightened(0.3), tint.darkened(0.35))
	for i in range(1, 5):
		var x := r.position.x + r.size.x * i / 5.0
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.35), 2.0)


func _clock(mid: float) -> void:
	for x in [-58.0, 58.0]:
		for i in 3:
			draw_arc(Vector2(mid + x, 1 + i * 8), 5.0, 0, TAU, 12, Color("7f9793"), 2.5)
	draw_style_box(Look.panel(), Rect2(mid - CLOCK_W * 0.5, 14, CLOCK_W, 74))
	var tint := Look.WAX if time_left > 20.0 else Look.FLAME
	Look.icon(self, "hourglass", Vector2(mid - 52, 47), 34.0, tint)
	if time_left == INF:
		for side in [-1.0, 1.0]:
			draw_arc(Vector2(mid + 24 + side * 11.0, 48), 11.0, 0, TAU, 24, tint, 4.5, true)
		return
	var secs := ceili(maxf(0.0, time_left))
	Look.text(self, Vector2(mid + 20, 60), "%d:%02d" % [secs / 60, secs % 60], 40, tint, 0.5)


func _score_width() -> float:
	return maxf(216.0, 100.0 + Look.TEXT.get_string_size(leader, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x)


func _score(left: float, wide: float) -> void:
	draw_style_box(Look.panel(), Rect2(left, 14, wide, 92))
	Look.icon(self, "skull", Vector2(left + 42, 55), 48.0, player.tint)
	Look.text(self, Vector2(left + 76, 54), str(player.kills), 38, Look.WAX)
	Look.text(self, Vector2(left + 76, 80), leader, 20, Look.LIME)


func _feed_row(row: Dictionary, right: float, y: float) -> void:
	var a := minf(1.0, row.left)
	var px := 23
	if not row.has("weapon"):
		var w := Look.TEXT.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_rect(Rect2(right - w - 28, y, w + 28, 34), Color(0.03, 0.08, 0.09, 0.66 * a))
		draw_rect(Rect2(right - 4, y, 4, 34), Color(row.tint, a))
		Look.text(self, Vector2(right - 14, y + 25), row.text, px, Color(row.tint, a), 1.0)
		return
	var from_w := Look.TEXT.get_string_size(row.from, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var to_w := Look.TEXT.get_string_size(row.to, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var left := right - from_w - to_w - 104.0
	draw_rect(Rect2(left, y, right - left, 34), Color(0.03, 0.08, 0.09, 0.66 * a))
	draw_rect(Rect2(left, y, 4, 34), Color(row.tint, a))
	Look.text(self, Vector2(left + 14, y + 25), row.from, px, Color(row.tint, a))
	if a > 0.6:
		draw_set_transform(Vector2(left + from_w + 32, y + 18), 0.0, Vector2(0.95, 0.95))
		FighterArt.draw_gun(self, row.weapon)
		draw_set_transform(Vector2.ZERO)
	Look.text(self, Vector2(right - 12, y + 25), row.to, px, Color(row.to_tint, a), 1.0)
