class_name TapButton
extends Button
## A button that also answers just outside its edge: about 48 dp tall to a thumb on a small phone.

const EDGE := 8.0


func _has_point(at: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(EDGE).has_point(at)
