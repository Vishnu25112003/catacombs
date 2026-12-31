class_name FighterArt
extends Node2D
## A candle-headed crypt wanderer. The flame on its head is its health.

## Nine frames turning from left to right, framed by FRAME in game units around the fighter.
const BODY := preload("res://assets/art/fighter_body.png")
const CLOAK := preload("res://assets/art/fighter_cloak.png")
const TURNS := 9
const FEET := 33.0
const FRAME := Rect2(-34, -54, 68, 84)
const TURN_TIME := 0.16
const BOOT := preload("res://assets/art/fighter_boot.png")
const HAND := preload("res://assets/art/fighter_hand.png")
const GUNS := {
	"nailer": preload("res://assets/art/gun_nailer.png"), "scatter": preload("res://assets/art/gun_scatter.png"),
	"taper": preload("res://assets/art/gun_taper.png"), "bellows": preload("res://assets/art/gun_bellows.png"),
	"urn": preload("res://assets/art/gun_urn.png"), "pot": preload("res://assets/art/gun_pot.png"),
	"snuffer": preload("res://assets/art/gun_snuffer.png"),
}

const SWING := 0.26  # seconds, from raised to brought down
const STRIDE := 0.05  # radians of the walk cycle for each pixel covered

var f: Fighter
var show_name := true
## How close another name may come, across and up, before the higher one makes room.
const NAME_GAP := Vector2(150, 30)
static var _lifts := {}  # fighter -> how far its name is raised, worked out once a frame for everyone
static var _lifts_at := -1
var _t := 0.0
var _walk := 0.0
var _glow: Sprite2D
var _jet: AudioStreamPlayer2D
var _turn := 1.0  # -1 faces left, 1 right
var _low := 0.0  # 1 when fully crouched
var _lean := 0.0
var _sway := 0.0  # the flame trails behind the body
var _run := 0.0  # 0 still, 1 at full speed
var _give := 0.0  # knees bending after a landing, stretching in a jump
var _give_speed := 0.0
var _was_grounded := true
var _was_wet := false
var _fell := 0.0


func _ready() -> void:
	_glow = Sprite2D.new()
	_glow.texture = Look.glow()
	_glow.show_behind_parent = true
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.position = Vector2(0, -46)
	add_child(_glow)
	_jet = Sfx.voice()
	_jet.stream = Sfx.JET
	_jet.volume_db = -60.0
	add_child(_jet)


func _process(delta: float) -> void:
	_t += delta
	_turn = move_toward(_turn, 1.0 if f.intent.aim.x >= 0.0 else -1.0, delta * 2.0 / TURN_TIME)
	_low = move_toward(_low, 1.0 if f.crouching else 0.0, delta / 0.09)
	_move(delta)
	_hum(delta)
	_glow.position.y = _y(-46.0)
	var life := f.health / Fighter.MAX_HEALTH
	_glow.scale = Vector2.ONE * (1.4 + 1.8 * life)
	_glow.modulate = Color(f.tint, 0.2 + 0.25 * life)
	queue_redraw()


## Weight: leaning into speed, bending on landing, a flame that lags behind.
func _move(delta: float) -> void:
	var speed := f.velocity.x / Fighter.PACE
	_run = lerpf(_run, clampf(absf(f.velocity.x) / Fighter.RUN_SPEED, 0.0, 1.0) if f.grounded else 0.0, 1.0 - exp(-14.0 * delta))
	var before := floori(_walk / PI)
	if f.grounded:
		_walk += f.velocity.x * delta * STRIDE
	if floori(_walk / PI) != before and _run > 0.3 and f.alive:
		Sfx.play_at("step", global_position, -6.0 if f.crouching else 0.0)
	var want := clampf(speed / (1500.0 if f.grounded else 1100.0), -0.3, 0.3)
	want -= _turn * 0.16 * maxf(0.0, 1.0 - f.since_hurt / 0.16)  # flinches back when hit
	want -= _turn * 0.07 * maxf(0.0, 1.0 - f.since_shot / 0.1)
	want += _turn * 0.3 * maxf(0.0, 1.0 - f.since_bash / SWING)  # throws its weight into a swing
	_lean = lerpf(_lean, want, 1.0 - exp(-16.0 * delta))
	_sway = lerpf(_sway, clampf(-speed / 520.0, -0.75, 0.75), 1.0 - exp(-9.0 * delta))
	if f.grounded and not _was_grounded and f.alive:
		if _fell > 260.0:
			_give_speed += _fell / 95.0
			Sfx.play_at("land", global_position, lerpf(-8.0, 2.0, clampf(_fell / 820.0, 0.0, 1.0)))
	elif not f.grounded and _was_grounded and f.velocity.y < -60.0 * Fighter.PACE:
		_give_speed -= 2.2
	_was_grounded = f.grounded
	if not f.grounded:
		_fell = f.velocity.y / Fighter.PACE
	var dt := minf(delta, 0.033)
	_give_speed += (-_give * 420.0 - _give_speed * 24.0) * dt
	_give = clampf(_give + _give_speed * dt, -0.12, 0.26)
	var wet := CryptMap.WATER.has_point(global_position + Vector2(0, 20))
	if wet and not _was_wet and f.alive:
		Sfx.play_at("splash", global_position)
	_was_wet = wet


func _hum(delta: float) -> void:
	var on := f.thrusting and f.alive and Sfx.near(global_position)
	if on and not _jet.playing:
		_jet.play(randf() * 2.0)
	if _jet.playing:
		_jet.volume_db = move_toward(_jet.volume_db, -10.0 if on else -60.0, delta * (500.0 if on else 220.0))
		if not on and _jet.volume_db <= -55.0:
			_jet.stop()


func _physics_process(_delta: float) -> void:
	position = f.view_offset


func _draw() -> void:
	Look.shadow(self, global_position, 44.0)
	var way := 1.0 if _turn >= 0.0 else -1.0
	for side in [PI, 0.0]:
		var far: bool = side == PI
		var swing := sin(_walk + side)
		var foot := Vector2(swing * 13.0 * _run, -maxf(0.0, cos(_walk + side)) * 9.0 * _run)
		var tip := swing * 0.35 * _run * signf(f.velocity.x)
		if not f.grounded:  # legs trail behind in the air
			foot = Vector2((4.0 if far else -5.0) * _turn - f.velocity.x / Fighter.PACE * 0.018, clampf(f.velocity.y / Fighter.PACE * -0.008, -5.0, 4.0))
			tip = 0.3 * _turn
		elif _run < 0.1:
			foot.x = -5.0 if far else 5.0
		draw_set_transform(foot + Vector2(0, 14.0 if far else 18.0), tip, Vector2(way, 1))
		draw_texture_rect(BOOT, Rect2(-8, 0, 18, 15), false, Color(0.6, 0.6, 0.6) if far else Color.WHITE)
	if f.thrusting:
		draw_set_transform(Vector2(-_turn * 14.0, 15).rotated(_lean), _lean, Vector2(1, -1))
		Look.flame(self, Vector2.ZERO, 38.0 + 6.0 * sin(_t * 45.0), Look.FLAME, _t * 2.0)
	var body := _squash() * Transform2D(_lean, Vector2.ZERO)
	draw_set_transform_matrix(body)
	draw_figure(self, f.tint, _turn, Color(1.8, 1.6, 1.5) if f.since_hurt < 0.1 else Color.WHITE)
	draw_set_transform_matrix(body * Transform2D(Vector2(1, 0), Vector2(-_sway, 1), Vector2(-_sway * 42.0, 0)))
	Look.flame(self, Vector2(0, -42), 12.0 + 28.0 * f.health / Fighter.MAX_HEALTH, f.tint, _t + f.id)
	_gun()
	_snuffer()
	draw_set_transform(Vector2.ZERO)
	if f.shield > 0.0:
		draw_arc(Vector2(0, -8), 48.0, 0, TAU, 40, Color(f.tint, 0.35 + 0.3 * sin(_t * 12.0)), 3.0)
	draw_set_transform(Vector2(0, _y(-84.0)), 0.0, Vector2.ONE * label_scale(self))  # labels keep their size when zoomed
	var lift := _name_lift()
	if f.health < Fighter.MAX_HEALTH or f.trail > f.health:
		Look.health(self, Rect2(-30, -8.0 - lift, 60, 7), f.health / Fighter.MAX_HEALTH, f.trail / Fighter.MAX_HEALTH)
	if show_name:
		Look.text(self, Vector2(0, -14.0 - lift), f.display_name, 19, f.tint, 0.5)
	if f.lost_age < 0.9 and f.lost >= 0.5:
		var t := f.lost_age / 0.9
		Look.text(self, Vector2(38, -26.0 * ease(t, 0.4)), "-%d" % ceili(f.lost), 27, Color(Look.HURT, minf(1.0, (1.0 - t) * 3.0)))


## What to draw labels at, so that they stay readable when the view shows more of the map.
static func label_scale(on: CanvasItem) -> float:
	return Match.ZOOM / on.get_viewport().get_canvas_transform().get_scale().x


## Fighters standing close stack their names, lowest place first, so none is written over another.
func _name_lift() -> float:
	if _lifts_at != Engine.get_process_frames():
		_lifts_at = Engine.get_process_frames()
		_lifts = {}
		var gap := NAME_GAP * label_scale(self)
		var set_down: Array[Vector2] = []
		for o: Fighter in get_tree().get_nodes_in_group("fighters"):
			if not o.visible:
				continue
			var from := o.position + o.view_offset
			var at := from
			var near := set_down.filter(func(p): return absf(p.x - from.x) < gap.x)
			near.sort_custom(func(p, q): return p.y > q.y)
			for p in near:  # from the lowest up, so one pass is enough
				if absf(p.y - at.y) < gap.y:
					at.y = p.y - gap.y
			set_down.append(at)
			_lifts[o] = (from.y - at.y) / label_scale(self)
	return _lifts.get(f, 0.0)


## The figure without its flame, gun and boots.
static func draw_figure(on: CanvasItem, tint: Color, turn: float, shade: Color) -> void:
	var cell := Vector2(BODY.get_width() / float(TURNS), BODY.get_height())
	var from := Rect2(Vector2(cell.x * roundi((turn + 1.0) * 0.5 * (TURNS - 1)), 0), cell)
	on.draw_texture_rect_region(CLOAK, FRAME, from, Color(tint.darkened(0.12), shade.a))
	on.draw_texture_rect_region(BODY, FRAME, from, shade)


## Presses the whole figure towards its feet: a crouch, a landing, each step, and a slow breath at rest.
func _squash() -> Transform2D:
	var press := 0.3 * _low + _give + 0.045 * _run * absf(sin(_walk)) + 0.012 * sin(_t * 2.4) * (1.0 - _run)
	return Transform2D(Vector2(1.0 + press * 0.35, 0), Vector2(0, 1.0 - press), Vector2(0, FEET * press))


func _y(standing: float) -> float:
	return (_squash() * Vector2(0, standing)).y


func _gun() -> void:
	var a := f.intent.aim.angle()
	var flip := -1.0 if absf(a) > PI * 0.5 else 1.0
	var kick := pow(maxf(0.0, 1.0 - f.since_shot / 0.16), 2.0)
	if f.weapon_id() == "bellows":
		kick *= 0.2
	# The muzzle climbs only once the round is out, so the flash and the shot leave along the aim.
	var tilt := -0.22 * kick * clampf(f.since_shot / 0.05, 0.0, 1.0)
	if f.reload_left > 0.0:  # lowered, and shaken as the rounds go in
		tilt = 0.5 + 0.07 * sin(_t * 19.0)
	if f.since_bash < SWING:  # held low, out of the way
		tilt = 0.9
	# Held where Fighter.hand() is, not swung out with the lean, so shots start at the barrel in flight too.
	var hold := Vector2(0, -4.0 + Fighter.LOW * 0.5 * _low + 33.0 * maxf(0.0, _give))
	draw_set_transform(hold - f.intent.aim * 9.0 * kick, a + tilt * flip, Vector2(1, flip))
	draw_gun(self, f.weapon_id())
	draw_texture_rect(HAND, Rect2(1, -1, 13, 13), false)
	if f.since_shot < 0.05 and f.weapon_id() != "bellows":
		var r := 26.0 * (1.0 - f.since_shot * 8.0)
		var tip := float(Weapons.DEFS[f.weapon_id()].get("muzzle", 40.0)) - 2.0
		draw_texture_rect(Look.glow(), Rect2(Vector2(tip + 8.0, 0) - Vector2(r, r) * 1.6, Vector2(r, r) * 3.2), false, Color(1.0, 0.75, 0.35, 0.9))
		draw_colored_polygon(PackedVector2Array([Vector2(tip, -4), Vector2(tip + r * 1.7, 0), Vector2(tip, 5)]), Color(1.0, 0.95, 0.75))


## Swung overhead in the other hand: quick through the middle, with a pale trail behind the bell.
func _snuffer() -> void:
	if f.since_bash >= SWING:
		return
	var a := f.intent.aim.angle()
	var flip := -1.0 if absf(a) > PI * 0.5 else 1.0
	var turn := lerpf(-1.9, 0.6, ease(minf(1.0, f.since_bash / (SWING * 0.75)), 0.6))
	var fade := clampf((SWING - f.since_bash) / (SWING * 0.4), 0.0, 1.0)
	draw_set_transform(Vector2(0, -8.0 + Fighter.LOW * 0.5 * _low), a, Vector2(1, flip))
	draw_arc(Vector2.ZERO, 62.0, maxf(-1.9, turn - 1.3), turn, 16, Color(Look.WAX, 0.3 * fade), 13.0)
	draw_set_transform_matrix(Transform2D(a + turn * flip, Vector2(1.15, 1.15 * flip), 0.0, Vector2(0, -8.0 + Fighter.LOW * 0.5 * _low) + Vector2.from_angle(a + turn * flip) * 14.0))
	draw_gun(self, "snuffer")
	draw_texture_rect(HAND, Rect2(-5, -5, 13, 13), false)


static func draw_gun(on: CanvasItem, id: String) -> void:
	on.draw_texture_rect(GUNS[id], Rect2(-14, -16, 70, 36), false)
