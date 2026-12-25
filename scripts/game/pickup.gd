class_name Pickup
extends Area2D

signal taken(kind: String, by: Fighter)

const WAIT := {"wax": 14.0, "pots": 16.0}
const PILE := {"pots": 2}  # everything else lies there singly

var kind := "wax"
## How many are left to take. An empty spot fills up again after its wait.
var count := 1
## False on guests, where the host says who took what.
var live := true
var wait := 20.0
var _left := 0.0
var _t := randf() * 5.0


func _ready() -> void:
	count = PILE.get(kind, 1)
	collision_layer = 0
	collision_mask = 2
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 34.0
	cs.shape = c
	add_child(cs)


func _physics_process(delta: float) -> void:
	_t += delta
	if not live:
		pass
	elif count == 0:
		_left -= delta
		if _left <= 0.0:
			count = PILE.get(kind, 1)
	else:
		for b in get_overlapping_bodies():
			var before := count
			while count > 0 and b is Fighter and b.collect(kind):
				count -= 1
			if count < before:
				_left = WAIT.get(kind, wait)
				taken.emit(kind, b)
				break
	queue_redraw()


func _draw() -> void:
	if count == 0:
		draw_arc(Vector2(0, 6), 14.0, 0, TAU, 20, Color(Look.LIME, 0.25), 2.0)
		return
	Look.shadow(self, global_position, 40.0)
	var y := sin(_t * 2.6) * 4.0
	draw_texture_rect(Look.glow(), Rect2(-48, -48 + y, 96, 96), false, Color(Look.WAX, 0.3))
	match kind:
		"wax":
			Look.candle(self, Vector2(0, 17 + y), 18.0, 28.0, true, Look.FLAME, _t)
		"pots":
			for x in ([-10, 10] if count > 1 else [0]):
				Look.firepot(self, Vector2(x, 4 + y), 26.0, true, _t + x)
		_:
			draw_set_transform(Vector2(-18, y), -0.25, Vector2(1.15, 1.15))
			FighterArt.draw_gun(self, kind)
