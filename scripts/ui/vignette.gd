class_name Vignette
extends Control
## The dark corners of a match (shaders/vignette.gdshader). The shader leaves the middle clear, so
## only a frame around it is drawn: filling the whole screen costs weak phones dearly.

const CLEAR := 0.4  # radius of the clear middle, as the shader has it
const SIDES := 32


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	material.shader = preload("res://shaders/vignette.gdshader")


func _draw() -> void:
	for i in SIDES:
		var uv := PackedVector2Array()
		for way in [Vector2.from_angle(TAU * i / SIDES), Vector2.from_angle(TAU * (i + 1) / SIDES)]:
			uv.append(way * CLEAR + Vector2(0.5, 0.5))
			uv.append(way * 0.5 / maxf(absf(way.x), absf(way.y)) + Vector2(0.5, 0.5))
		uv = [uv[0], uv[1], uv[3], uv[2]]
		var at := PackedVector2Array()
		for p in uv:
			at.append(p * size)
		draw_polygon(at, PackedColorArray([Color.WHITE]), uv)
