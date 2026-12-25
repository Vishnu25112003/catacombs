class_name WaterArt
extends ColorRect

const LIP := 8.0  # room above the water line for waves


func _ready() -> void:
	z_index = 5
	mouse_filter = MOUSE_FILTER_IGNORE
	position = CryptMap.WATER.position - Vector2(0, LIP)
	size = CryptMap.WATER.size + Vector2(0, LIP + 8.0)  # tucks behind the floor's lip
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/water.gdshader")
	paint.set_shader_parameter("stone", Look.STONE_TEX)
	paint.set_shader_parameter("noise", Look.noise())
	paint.set_shader_parameter("size", size)
	material = paint
