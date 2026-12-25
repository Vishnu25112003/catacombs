class_name HeroArt
extends Control
## The live flame on the wanderer rendered into the menu's wall.

const WICK := Vector2(0.8121, 0.2147)  # fraction of the picture; printed by build_art.py
const WICK_NEAR := 0.60  # how near the wick is in menu_depth.png

var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var wall := CryptBackdrop.cover(size)
	var wick := wall.position + (WICK - CryptBackdrop.sway() * (WICK_NEAR - 0.5)) * wall.size
	var tall := wall.size.y
	var r := tall * 0.42 * (0.97 + 0.05 * sin(_t * 7.0) * sin(_t * 2.9))
	draw_texture_rect(Look.glow(), Rect2(wick - Vector2(r, r * 1.15), Vector2(r, r) * 2.0), false, Color(1.0, 0.62, 0.25, 0.4))
	Look.flame(self, wick + Vector2(0, tall * 0.02), tall * 0.17, Look.FLAME, _t)
