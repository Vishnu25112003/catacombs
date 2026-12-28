class_name Look
extends RefCounted
## Shared colours, type, carved styles and drawing helpers.

const DEEP := Color("12262b")
const WALL := Color("1b373b")
const STONE := Color("2f4a4a")
const LIME := Color("9db8a0")
const WAX := Color("f2e3b6")
const WAX_SHADE := Color("d0b67c")
const FLAME := Color("ffb13d")
const WINE := Color("8e2f4a")
const INK := Color("2a1610")
const HURT := Color("ff8f78")
const TINTS: Array[Color] = [Color("ffb13d"), Color("6fd3e8"), Color("e87aa6"), Color("a5e06a"),
	Color("b79bff"), Color("ff7a4f"), Color("f4f0dc"), Color("4fe0b0")]

const LIP := 8.0
const STONE_TEX := preload("res://assets/stone.jpg")
const PLATES := {
	"panel": preload("res://assets/art/plate_panel.png"),
	"stone": preload("res://assets/art/plate_stone.png"),
	"stone_hot": preload("res://assets/art/plate_stone_hot.png"),
	"stone_down": preload("res://assets/art/plate_stone_down.png"),
	"wax": preload("res://assets/art/plate_wax.png"),
	"ember": preload("res://assets/art/plate_ember.png"),
	"ember_hot": preload("res://assets/art/plate_ember_hot.png"),
	"off": preload("res://assets/art/plate_off.png"),
	"field": preload("res://assets/art/plate_field.png"),
	"focus": preload("res://assets/ui/focus.svg"),
}
const FLAME_BODY := preload("res://assets/art/flame_body.png")
const FLAME_CORE := preload("res://assets/art/flame_core.png")
const FLAME_FRAMES := 12
const CANDLE := preload("res://assets/art/candle.png")
const LEDGE := preload("res://assets/art/ledge.png")
const POT := preload("res://assets/art/gun_pot.png")
const ICONS := {
	"swords": preload("res://assets/icons/swords.svg"), "person": preload("res://assets/icons/person.svg"),
	"cog": preload("res://assets/icons/cog.svg"), "sound": preload("res://assets/icons/sound.svg"),
	"mute": preload("res://assets/icons/mute.svg"), "reload": preload("res://assets/icons/reload.svg"),
	"door": preload("res://assets/icons/door.svg"), "wifi": preload("res://assets/icons/wifi.svg"),
	"hourglass": preload("res://assets/icons/hourglass.svg"), "laurel": preload("res://assets/icons/laurel.svg"),
	"skull": preload("res://assets/icons/skull.svg"),
}

static var TITLE: Font = _weight(preload("res://fonts/GrenzeGotisch.ttf"), 650)
static var TEXT: Font = _weight(preload("res://fonts/Grenze.ttf"), 550)
static var _glow: GradientTexture2D
static var _theme: Theme
static var _panel: PlateBox


## A colour for each fighter; past the painted eight, hues that stay far apart.
static func tint(i: int) -> Color:
	return TINTS[i] if i < TINTS.size() else Color.from_hsv(fmod(i * 0.618, 1.0), 0.45, 1.0)


static func _weight(base: Font, wght: int) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = base
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): wght}
	return v


static func glow() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.4, Color(1, 1, 1, 0.32))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow


# --- drawing -------------------------------------------------------------

static var _noise: NoiseTexture2D


## Seamless drifting noise for fog and water.
static func noise() -> NoiseTexture2D:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.012
		noise.seed = 9
		var fog := NoiseTexture2D.new()
		fog.width = 256
		fog.height = 256
		fog.seamless = true
		fog.noise = noise
		_noise = fog
	return _noise


## A rectangle shaded from left to right.
static func quad(on: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	on.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([left, right, right, left]))


## A rectangle shaded from top to bottom.
static func drop(on: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	on.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))


static func ellipse(at: Vector2, radius: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 24:
		pts.append(at + Vector2.from_angle(TAU * i / 24.0) * radius)
	return pts


## Twelve painted frames: a tinted body with a pale core over it.
static func flame(on: CanvasItem, base: Vector2, height: float, tint: Color, time: float) -> void:
	if height < 2.0:
		return
	var step := Vector2(FLAME_BODY.get_width() / float(FLAME_FRAMES), FLAME_BODY.get_height())
	var from := Rect2(Vector2(step.x * (int(time * 16.0) % FLAME_FRAMES), 0), step)
	var to := Rect2(base - Vector2(height * 0.32, height), Vector2(height * 0.64, height))
	on.draw_texture_rect_region(FLAME_BODY, to, from, tint)
	on.draw_texture_rect_region(FLAME_CORE, to, from)


## A standing candle, cropped to height. `base` is the middle of its foot.
static func candle(on: CanvasItem, base: Vector2, w: float, h: float, lit: bool, tint: Color, time: float, halo := 5.4) -> void:
	var k := w / 20.0  # the art's candle is 20 units wide with 5 units of wick above the wax
	var top := base + Vector2(0, -h)
	if lit:
		var r := w * halo
		on.draw_texture_rect(glow(), Rect2(top - Vector2(r, r * 1.35), Vector2(r, r) * 2.0), false, Color(tint, 0.42))
	var px := CANDLE.get_width() / 27.0
	on.draw_texture_rect_region(CANDLE, Rect2(top - Vector2(13.5, 5.0) * k, Vector2(27.0 * k, h + 5.0 * k)),
		Rect2(0, 0, CANDLE.get_width(), (h / k + 5.0) * px), Color.WHITE if lit else Color(0.36, 0.5, 0.5))
	if lit:
		flame(on, top + Vector2(0, -w * 0.02), w * 1.7, tint, time)


## Worn capstones along `width`, repeating every 256 units at scale 1.
static func ledge(on: CanvasItem, at: Vector2, width: float, k := 1.0) -> void:
	var px := LEDGE.get_width() / 256.0
	var x := 0.0
	while x < width:
		var part := minf(256.0 * k, width - x)
		on.draw_texture_rect_region(LEDGE, Rect2(at.x + x, at.y - 3.0 * k, part, 22.0 * k), Rect2(0, 0, part / k * px, 22.0 * px))
		x += part


## A soft shadow on the floor under something at `at` in the map, drawn by a node standing there.
static func shadow(on: CanvasItem, at: Vector2, wide: float) -> void:
	var drop := CryptMap.floor_below(at) - at.y
	var near := clampf(1.0 - drop / 420.0, 0.0, 1.0)
	if near > 0.0:
		var half := Vector2(wide, wide * 0.36) * (1.5 - 0.5 * near)
		on.draw_texture_rect(glow(), Rect2(Vector2(0, drop - 2.0) - half, half * 2.0), false, Color(0, 0, 0, near))


## What is left, then the part just lost in pale wax until it drains away. Both from 0 to 1.
static func health(on: CanvasItem, r: Rect2, now: float, before: float) -> void:
	on.draw_rect(r.grow(2.0), Color("07120f"))
	on.draw_rect(r, Color("1d3438"))
	var tint := FLAME if now > 0.3 else Color("f0513a")
	on.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(before, 0.0, 1.0), r.size.y)), Color("fff1cf"))
	drop(on, Rect2(r.position, Vector2(r.size.x * clampf(now, 0.0, 1.0), r.size.y)), tint.lightened(0.2), tint.darkened(0.3))


static func icon(on: CanvasItem, id: String, centre: Vector2, px: float, tint: Color) -> void:
	on.draw_texture_rect(ICONS[id], Rect2(centre - Vector2(px, px) * 0.5, Vector2(px, px)), false, tint)


static func firepot(on: CanvasItem, centre: Vector2, px: float, lit: bool, time := 0.0) -> void:
	var k := px / 30.0
	on.draw_texture_rect(POT, Rect2(centre - Vector2(28, 17) * k, Vector2(70, 36) * k), false, Color.WHITE if lit else Color(0.4, 0.5, 0.5, 0.55))
	if lit:
		flame(on, centre + Vector2(1, -11) * k, 15.0 * k, FLAME, time)


static func text(on: CanvasItem, at: Vector2, s: String, px: int, tint: Color, align := 0.0, font: Font = null) -> float:
	var f := font if font else TEXT
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := at - Vector2(w * align, 0)
	on.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(DEEP, tint.a * 0.9))
	on.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
	return w


# --- controls ------------------------------------------------------------

## Plates with a lip stand proud of the screen, and sink towards it when pressed.
static func plate(id: String, pad := Vector2(26, 12), lip := 0.0, sink := 0.0) -> PlateBox:
	var s := PlateBox.new()
	s.texture = PLATES[id]
	s.lip = lip
	s.sink = sink
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y + sink
	s.content_margin_bottom = pad.y + lip - sink
	return s


static func panel() -> PlateBox:
	if _panel == null:
		_panel = plate("panel", Vector2(34, 26), LIP)
	return _panel


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = TEXT
	t.default_font_size = 28
	t.set_color("font_color", "Label", WAX)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("shadow_offset_y", "Label", 2)
	for kind in ["font", "icon"]:
		for state in (["", "hover_", "focus_"] if kind == "font" else ["normal_", "hover_", "focus_"]):
			t.set_color("%s_%scolor" % [kind, state], "Button", WAX)
		for state in ["pressed_", "hover_pressed_"]:
			t.set_color("%s_%scolor" % [kind, state], "Button", INK)
		t.set_color("%s_disabled_color" % kind, "Button", Color("86a095"))
	t.set_constant("icon_max_width", "Button", 34)
	t.set_constant("h_separation", "Button", 14)
	t.set_stylebox("normal", "Button", plate("stone", Vector2(26, 12), LIP))
	t.set_stylebox("hover", "Button", plate("stone_hot", Vector2(26, 12), LIP))
	t.set_stylebox("pressed", "Button", plate("wax", Vector2(26, 12), LIP, 5.0))
	t.set_stylebox("hover_pressed", "Button", plate("wax", Vector2(26, 12), LIP, 5.0))
	t.set_stylebox("disabled", "Button", plate("off", Vector2(26, 12), LIP))
	t.set_stylebox("focus", "Button", plate("focus"))
	t.set_stylebox("panel", "PanelContainer", panel())
	t.set_stylebox("normal", "LineEdit", plate("field", Vector2(24, 12)))
	t.set_stylebox("focus", "LineEdit", plate("focus", Vector2(24, 12)))
	t.set_color("font_color", "LineEdit", WAX)
	t.set_color("font_placeholder_color", "LineEdit", Color("86a095"))
	t.set_color("caret_color", "LineEdit", FLAME)
	_theme = t
	return t


static func button(label: String, action: Callable, icon_id := "", main := false) -> Button:
	var b := TapButton.new()
	b.text = label
	b.custom_minimum_size = Vector2(0, 80)
	if icon_id != "":
		b.icon = ICONS[icon_id]
	if main:
		primary(b)
	b.pressed.connect(func(): Sfx.play_ui("tap"))
	b.pressed.connect(action)
	return b


static func primary(b: Button) -> void:
	b.add_theme_stylebox_override("normal", plate("ember", Vector2(26, 12), LIP))
	b.add_theme_stylebox_override("hover", plate("ember_hot", Vector2(26, 12), LIP))
	b.add_theme_stylebox_override("pressed", plate("ember", Vector2(26, 12), LIP, 5.0))
	for state in ["", "hover_", "focus_"]:
		b.add_theme_color_override("font_%scolor" % state, INK)
	for state in ["normal_", "hover_", "focus_"]:
		b.add_theme_color_override("icon_%scolor" % state, INK)


static func label(s: String, px := 28, tint := WAX, font: Font = null) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", tint)
	if font:
		l.add_theme_font_override("font", font)
	return l


## Fades a freshly opened screen in; the content is usable immediately.
static func reveal(c: Control) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
