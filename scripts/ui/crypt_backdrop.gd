class_name CryptBackdrop
extends Control
## The lit wall behind every menu, with embers rising in front of it.

const PLAIN := preload("res://assets/art/backdrop.jpg")

var picture: Texture2D = PLAIN  # any other must have the same shape
var depth: Texture2D
var _mat := ShaderMaterial.new()
var _wall := TextureRect.new()
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_mat.shader = preload("res://shaders/crypt_wall.gdshader")
	_mat.set_shader_parameter("noise", Look.noise())
	_wall.texture = picture
	if depth:
		_mat.set_shader_parameter("depth", depth)
	_wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wall.show_behind_parent = true
	_wall.mouse_filter = MOUSE_FILTER_IGNORE
	_wall.material = _mat
	add_child(_wall)
	clip_contents = true
	resized.connect(_fit)
	_fit()


## Where the picture goes so it fills `area`, keeping its right edge and foot in view.
static func cover(area: Vector2) -> Rect2:
	var ratio := PLAIN.get_width() / float(PLAIN.get_height())
	var tall := maxf(area.y, area.x / ratio)
	return Rect2(area - Vector2(tall * ratio, tall), Vector2(tall * ratio, tall))


func _fit() -> void:
	var r := cover(size)
	_wall.position = r.position
	_wall.size = r.size
	_mat.set_shader_parameter("size", size)


## A slow look around: near things in the menu picture shift against far ones.
## Fractions of the picture, still when screen movement is turned off.
static func sway() -> Vector2:
	var t := Time.get_ticks_msec() / 1000.0
	return Vector2(sin(t * 0.55), sin(t * 0.37) * 0.6) * 0.008 if Config.shake else Vector2.ZERO


func _process(delta: float) -> void:
	_t += delta
	_mat.set_shader_parameter("sway", sway())
	queue_redraw()


func _draw() -> void:
	for i in 26:
		var pace := 0.03 + fmod(i * 0.37, 1.0) * 0.05
		var k := fmod(_t * pace + i * 0.618, 1.0)
		var x := fmod(i * 0.381, 1.0) * size.x + sin(_t * 0.6 + i) * 26.0
		var a := sin(k * PI) * 0.75
		draw_circle(Vector2(x, size.y * (1.05 - k * 1.1)), 1.2 + fmod(i * 0.7, 1.0) * 1.8, Color(1.0, 0.66, 0.3, a))
