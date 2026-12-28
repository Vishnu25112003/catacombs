class_name LobbyRow
extends Control
## A candle for each place in the room: one lights for each player.
## Grows wider than its frame in a big room, and scrolls there.

const GAP := 135.0

var _t := 0.0
var _places := 0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_PASS
	custom_minimum_size.y = 230
	size_flags_horizontal = SIZE_EXPAND_FILL


func _process(delta: float) -> void:
	_t += delta
	var filled := Net.roster.size()
	var people := "In the room: " + ", ".join(Net.roster.map(func(p): return p.name))
	if accessibility_name != people:
		accessibility_name = people
	_places = Net.seats() if Net.rules.players != Rules.UNLIMITED else clampi(filled + 1, 8, Net.MAX_PLAYERS)
	custom_minimum_size.x = GAP * _places if _places > 8 else 0.0
	(get_parent() as Control).clip_contents = _places > 8  # otherwise the glow may spill over the frame
	queue_redraw()


func _draw() -> void:
	if _places == 0:
		return
	var gap := size.x / _places
	Look.ledge(self, Vector2(0, 182), size.x, 0.9)
	for i in _places:
		var person := i < Net.roster.size()
		var h: float = 74.0 + [16, 30, 0, 22, 8, 34, 12, 26][i % 8]
		var x := gap * (i + 0.5)
		Look.candle(self, Vector2(x, 181), 44.0, h, person, Look.tint(i), _t + i * 1.7, 5.4 if _places <= 8 else 1.8)
		if person:
			for e in [-3.0, 10.0]:
				draw_colored_polygon(Look.ellipse(Vector2(x + e, 214 - h), Vector2(3.4, 8)), Look.INK)
		var label: String = Net.roster[i].name if person else "Empty"
		Look.text(self, Vector2(x, 226), label, 23, Look.tint(i) if person else Look.LIME, 0.5)
