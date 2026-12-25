class_name PlateBox
extends StyleBox
## A nine-slice plate whose art is drawn at higher resolution than its size on
## screen, which StyleBoxTexture cannot do. Art is 96 units square, corners 24.

const CORNER := 24.0

var texture: Texture2D
## The slab's visible thickness below its face, and how far it is pushed in.
var lip := 0.0
var sink := 0.0


func _draw(item: RID, rect: Rect2) -> void:
	rect.size.y -= lip
	if lip > sink:
		_slab(item, Rect2(rect.position + Vector2(0, lip), rect.size), Color(0.34, 0.33, 0.32))
	_slab(item, Rect2(rect.position + Vector2(0, sink), rect.size), Color.WHITE)


func _slab(item: RID, rect: Rect2, tint: Color) -> void:
	var k := texture.get_width() / 96.0
	var c := minf(CORNER, minf(rect.size.x, rect.size.y) * 0.5)
	var xs := [rect.position.x, rect.position.x + c, rect.end.x - c, rect.end.x]
	var ys := [rect.position.y, rect.position.y + c, rect.end.y - c, rect.end.y]
	var cut := [0.0, CORNER * k, (96.0 - CORNER) * k, 96.0 * k]
	for i in 3:
		for j in 3:
			var to := Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			if to.has_area():
				texture.draw_rect_region(item, to, Rect2(cut[i], cut[j], cut[i + 1] - cut[i], cut[j + 1] - cut[j]), tint)
