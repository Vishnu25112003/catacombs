extends Control
## The first screen. The candle from the app icon keeps watch while the game loads, and a row of
## candles is lit as the parts arrive. The menu then fades in behind it.

const ICON := preload("res://icon.png")
const RING := preload("res://assets/art/disc.png")
const TITLE := preload("res://assets/art/title.png")
const NIGHT := Color("1a120e")  # as boot_splash/bg_color and assets/app_icon/background.png, so nothing flashes
const ART := "res://assets/art/"
const SCENES := ["res://scenes/menu.tscn", "res://scenes/friends.tscn", "res://scenes/match.tscn"]
const RADIUS := 160.0
const CANDLES := 11
const HEIGHTS := [44, 58, 40, 66, 50, 74, 48, 62, 38, 56, 46]
const FIRST := 0.5     # seconds until the first candle may light
const SHORTEST := 3.0  # seconds the row takes at least, so it is seen on a fast phone
const HOLD := 0.6      # seconds with every candle lit, before the menu

static var kept := []  # everything loaded here stays, so matches open without a wait

var shown := 0.0
var _left: Array[String] = []
var _parts := 0
var _t := 0.0
var _lit := []         # when each candle caught fire
var _dark := ColorRect.new()
var _art := Control.new()
var _row := Control.new()
var _icon := TextureRect.new()
var _alive := ShaderMaterial.new()
var _done := false


func _ready() -> void:
	accessibility_name = "Loading Catacombs"
	Sfx.music("menu")
	add_child(CryptBackdrop.new())
	_dark.color = NIGHT
	_alive.shader = preload("res://shaders/emblem.gdshader")
	_icon.texture = ICON
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.material = _alive
	_art.draw.connect(_paint)
	_row.draw.connect(_paint_row)
	for c: Control in [_dark, _row, _art, _icon]:
		add_child(c)
		c.set_anchors_and_offsets_preset(PRESET_FULL_RECT if c != _icon else PRESET_TOP_LEFT)
		c.mouse_filter = MOUSE_FILTER_IGNORE
	for file in ResourceLoader.list_directory(ART):
		_left.append(ART + file)
	_left.append_array(SCENES)
	_parts = _left.size()
	for path in _left:
		ResourceLoader.load_threaded_request(path)
	_place()


func _process(delta: float) -> void:
	_t += minf(delta, 0.1)  # a slow frame must not skip the show
	for path in _left.duplicate():
		var state := ResourceLoader.load_threaded_get_status(path)
		if state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_left.erase(path)  # one that failed is tried again where it is used
			if state == ResourceLoader.THREAD_LOAD_LOADED:
				kept.append(ResourceLoader.load_threaded_get(path))
	shown = clampf(minf(1.0 - _left.size() / float(_parts), (_t - FIRST) / SHORTEST), shown, 1.0)
	while _lit.size() < floori(shown * CANDLES + 0.001):
		_lit.append(_t)
	_place()
	if not _done and shown >= 1.0 and _t - _lit[-1] > HOLD:
		_done = true
		_open_menu()


## The icon starts in the middle, where the phone showed it, then rises to make room.
func _place() -> void:
	var rise := smoothstep(0.15, 0.7, _t) if Config.shake else 1.0
	var r := RADIUS * 0.8
	_icon.size = Vector2(r, r) * 2.0
	_icon.position = Vector2(size.x * 0.5, lerpf(size.y * 0.5, size.y * 0.5 - 172.0, rise)) - _icon.size * 0.5
	_alive.set_shader_parameter("time", _t)
	_alive.set_shader_parameter("open", clampf(absf(fmod(_t, 1.7) - 1.3) / 0.09, 0.0, 1.0))
	_dark.color.a = 1.0 - 0.75 * smoothstep(0.15, 0.9, _t)
	_row.modulate.a = smoothstep(0.3, 0.7, _t)
	_row.position.y = (1.0 - _row.modulate.a) * 40.0 if Config.shake else 0.0
	_art.queue_redraw()
	_row.queue_redraw()


func _paint() -> void:
	var seen := smoothstep(0.5, 0.95, _t)
	var mid := size * 0.5
	var at := _icon.position + _icon.size * 0.5
	var halo := RADIUS * 2.3 * (0.96 + 0.05 * sin(_t * 7.0) * sin(_t * 2.9))
	_art.draw_texture_rect(Look.glow(), Rect2(at - Vector2(halo, halo), Vector2(halo, halo) * 2.0), false, Color(1.0, 0.62, 0.25, 0.45 * seen))
	_art.draw_texture_rect(RING, Rect2(at - Vector2(RADIUS, RADIUS), Vector2(RADIUS, RADIUS) * 2.0), false)
	var wide := 420.0
	_art.draw_texture_rect(TITLE, Rect2(mid.x - wide * 0.5, mid.y + 2.0, wide, wide * TITLE.get_height() / TITLE.get_width()), false, Color(Color.WHITE, seen))


func _paint_row() -> void:
	var mid := size * 0.5
	var foot := mid.y + 262.0
	Look.ledge(_row, Vector2(mid.x - 340.0, foot), 680.0)
	for i in CANDLES:
		var lit := i < _lit.size()
		var flare := exp(-(_t - _lit[i]) * 5.0) if lit else 0.0
		Look.candle(_row, Vector2(mid.x + (i - (CANDLES - 1) * 0.5) * 57.0, foot), 30.0, HEIGHTS[i], lit, Look.FLAME, _t + i * 1.7, 2.6 + 3.0 * flare)
	Look.text(_row, Vector2(mid.x, foot + 62.0), "Lighting the candles, %d%%" % roundi(shown * 100.0), 28, Look.WAX, 0.5)


func _open_menu() -> void:
	var menu: Node = load(SCENES[0]).instantiate()
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	move_to_front()
	for i in 2:  # let the menu's first, slow frame pass unseen
		await get_tree().process_frame
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, 0.45)
	fade.tween_callback(queue_free)
