class_name CryptMap
extends Node2D
## The Drowned Ossuary: an original layout. A flooded well splits two uneven
## wings; the bell platform in the shaft is the exposed shortcut between them.

const SIZE := Vector2(3600, 2000)
const WATER := Rect2(1500, 1770, 600, 90)
const CELL := 80

const SOLIDS: Array[Rect2] = [
	# shell
	Rect2(0, 0, 3600, 80), Rect2(0, 1920, 3600, 80),
	Rect2(0, 80, 80, 1840), Rect2(3520, 80, 80, 1840),
	# west wing
	Rect2(80, 620, 820, 60), Rect2(1100, 620, 380, 60),
	Rect2(300, 1080, 1000, 60), Rect2(1000, 1140, 60, 240),
	Rect2(80, 1500, 620, 420), Rect2(700, 1760, 800, 160),
	Rect2(900, 1680, 160, 80), Rect2(520, 340, 220, 40),
	# well
	Rect2(1500, 1860, 600, 60), Rect2(1680, 900, 240, 40), Rect2(1720, 1420, 160, 40),
	# east wing
	Rect2(2120, 760, 360, 60), Rect2(2700, 560, 820, 60),
	Rect2(2300, 1060, 900, 60), Rect2(2740, 1120, 60, 200),
	Rect2(2100, 1700, 600, 220), Rect2(2700, 1560, 820, 360),
	Rect2(2360, 1620, 160, 80), Rect2(2240, 380, 220, 40),
]

## Wall candles. art/build_art.py bakes their light, so run its room job after a change.
const LAMPS: Array[Vector2] = [
	Vector2(317, 435), Vector2(790, 435), Vector2(1263, 435), Vector2(2810, 435), Vector2(3283, 435),
	Vector2(317, 855), Vector2(790, 855), Vector2(1263, 855), Vector2(2810, 855), Vector2(3283, 855),
	Vector2(317, 1345), Vector2(790, 1345), Vector2(1263, 1345), Vector2(2337, 1345), Vector2(3283, 1345),
	Vector2(790, 1625), Vector2(1263, 1625),
]

const SPAWNS: Array[Vector2] = [
	Vector2(200, 560), Vector2(1240, 560), Vector2(480, 1020), Vector2(240, 1440),
	Vector2(1280, 1700), Vector2(1800, 840), Vector2(2280, 700), Vector2(3320, 500),
	Vector2(2920, 1000), Vector2(3300, 1500), Vector2(2200, 1640),
]

const PICKUPS := [
	{"kind": "scatter", "pos": Vector2(630, 300)}, {"kind": "taper", "pos": Vector2(3400, 520)},
	{"kind": "bellows", "pos": Vector2(980, 1640)}, {"kind": "urn", "pos": Vector2(1800, 860)},
	{"kind": "scatter", "pos": Vector2(2440, 1580)}, {"kind": "taper", "pos": Vector2(160, 1460)},
	{"kind": "wax", "pos": Vector2(700, 1040)}, {"kind": "wax", "pos": Vector2(2350, 340)},
	{"kind": "wax", "pos": Vector2(3100, 1520)}, {"kind": "wax", "pos": Vector2(1800, 1380)},
	{"kind": "pots", "pos": Vector2(1200, 580)}, {"kind": "pots", "pos": Vector2(2560, 1020)},
]

var nav := AStarGrid2D.new()


func _ready() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	for r in SOLIDS:
		var cs := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = r.size
		cs.shape = shape
		cs.position = r.get_center()
		body.add_child(cs)
	add_child(body)
	_build_nav()


func _build_nav() -> void:
	nav.region = Rect2i(0, 0, int(SIZE.x) / CELL, int(SIZE.y) / CELL)
	nav.cell_size = Vector2(CELL, CELL)
	nav.offset = Vector2(CELL, CELL) * 0.5
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	for x in nav.region.size.x:
		for y in nav.region.size.y:
			var id := Vector2i(x, y)
			if not is_open(nav.get_point_position(id), 30.0):
				nav.set_point_solid(id)


static func is_open(p: Vector2, margin := 0.0) -> bool:
	for r in SOLIDS:
		if r.grow(margin).has_point(p):
			return false
	return true


## Height of the first floor under a point.
static func floor_below(p: Vector2) -> float:
	var y := SIZE.y
	for r in SOLIDS:
		if p.x >= r.position.x and p.x <= r.end.x and r.position.y >= p.y:
			y = minf(y, r.position.y)
	return y


## Nearest walkable cell, searching outward in rings.
func open_cell(p: Vector2) -> Vector2i:
	var c := Vector2i((p / CELL).floor()).clamp(Vector2i.ZERO, nav.region.size - Vector2i.ONE)
	for ring in 5:
		var best := Vector2i(-1, -1)
		var best_d := INF
		for x in range(c.x - ring, c.x + ring + 1):
			for y in range(c.y - ring, c.y + ring + 1):
				var id := Vector2i(x, y)
				if nav.is_in_boundsv(id) and not nav.is_point_solid(id):
					var d := nav.get_point_position(id).distance_squared_to(p)
					if d < best_d:
						best_d = d
						best = id
		if best.x >= 0:
			return best
	return c


func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	return nav.get_point_path(open_cell(from), open_cell(to))
