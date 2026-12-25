class_name Effects
extends Node2D
## Pooled-in-an-array particles: [pos, vel, life, max_life, size, colour, gravity]

const LIMIT := 420
const SMOKE := preload("res://assets/art/smoke.png")

var shake := 0.0
var _bits: Array[Array] = []
var _rings: Array[Array] = []


func spray(at: Vector2, count: int, speed: float, tint: Color, life := 0.4, size := 4.0, gravity := 700.0) -> void:
	for i in count:
		if _bits.size() >= LIMIT:
			return
		var l := life * randf_range(0.5, 1.0)
		_bits.append([at, Vector2.from_angle(randf() * TAU) * speed * randf_range(0.2, 1.0), l, l, size * randf_range(0.5, 1.2), tint, gravity])


func blast(at: Vector2, radius: float) -> void:
	_rings.append([at, radius, 0.28])
	spray(at, 34, 520.0, Look.FLAME, 0.6, 7.0, 300.0)
	spray(at, 16, 170.0, Look.STONE.lightened(0.15), 1.0, 13.0, -120.0)
	shake = minf(1.0, shake + 0.7)


func _process(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 2.2)
	for i in range(_bits.size() - 1, -1, -1):
		var b := _bits[i]
		b[2] -= delta
		if b[2] <= 0.0:
			_bits.remove_at(i)
			continue
		b[1].y += b[6] * delta
		b[0] += b[1] * delta
	for i in range(_rings.size() - 1, -1, -1):
		_rings[i][2] -= delta
		if _rings[i][2] <= 0.0:
			_rings.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for b in _bits:
		var k: float = b[2] / b[3]
		if b[6] < 0.0:  # rising bits are smoke, and spread as they thin out
			var r: float = b[4] * (3.6 - 2.0 * k)
			draw_texture_rect(SMOKE, Rect2(b[0] - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(b[5], k * 0.7))
		else:
			var r: float = b[4] * (0.4 + 0.6 * k)
			draw_line(b[0], b[0] - b[1] * 0.02, Color(b[5], k), r)
	for r in _rings:
		var k: float = r[2] / 0.28
		var wide: float = r[1] * (1.6 - k * 0.6)
		draw_texture_rect(Look.glow(), Rect2(r[0] - Vector2(wide, wide), Vector2(wide, wide) * 2.0), false, Color(1.0, 0.8, 0.45, k))
		draw_arc(r[0], r[1] * (1.0 - k * 0.5), 0, TAU, 40, Color(1, 0.95, 0.8, k), 5.0)
