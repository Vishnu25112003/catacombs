class_name Fallen
extends Node2D
## What is left when a candle goes out: the figure topples, hits the floor, smokes and fades. Only for show.

const STAYS := 2.6
const LYING := 14.0  # its middle above the floor

var tint := Color.WHITE
var gun := "nailer"
var velocity := Vector2.ZERO
var facing := 1.0
var _gun_at := Vector2(18, 0)
var _gun_speed := Vector2.ZERO
var _gun_turn := 0.0
var _age := 0.0
var _down := false
var _spin := 0.0


func _ready() -> void:
	velocity = velocity.limit_length(420.0 * Fighter.PACE) + Vector2(0, -150) * Fighter.PACE
	_spin = -facing if absf(velocity.x) < 40.0 else signf(velocity.x)  # falls backwards, or the way it was knocked
	_gun_speed = Vector2(facing * 130.0, -190.0) * Fighter.PACE


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > STAYS:
		queue_free()
		return
	var floor_y := CryptMap.floor_below(position)
	velocity.y += Fighter.GRAVITY * delta
	velocity.x = move_toward(velocity.x, 0.0, (900.0 if _down else 120.0) * delta)
	var step := velocity * delta
	if not CryptMap.is_open(position + Vector2(step.x + signf(step.x) * 20.0, 0)):
		step.x = 0.0
		velocity.x = 0.0
	position += step
	rotation = move_toward(rotation, _spin * PI * 0.5, delta * (5.0 if _down else 3.2))
	if position.y > floor_y - LYING:
		position.y = floor_y - LYING
		if not _down:
			_down = true
			Sfx.play_at("fall", position)
		velocity.y = -velocity.y * 0.22 if velocity.y > 160.0 else 0.0
	_gun_speed.y += Fighter.GRAVITY * delta
	_gun_at += _gun_speed * delta
	if position.y + _gun_at.y > floor_y - 6.0:
		_gun_at.y = floor_y - 6.0 - position.y
		_gun_speed = Vector2(_gun_speed.x * 0.4, -_gun_speed.y * 0.3) if _gun_speed.y > 90.0 else Vector2.ZERO
		_gun_turn = lerp_angle(_gun_turn, roundf(_gun_turn / PI) * PI, 1.0 - exp(-16.0 * delta))
	else:
		_gun_turn += facing * 7.0 * delta
	queue_redraw()


func _draw() -> void:
	var fade := clampf((STAYS - _age) / 0.7, 0.0, 1.0)
	draw_set_transform(Vector2.ZERO, -rotation)
	Look.shadow(self, global_position, 46.0 * fade)
	draw_set_transform(Vector2(0, -8))
	FighterArt.draw_figure(self, tint, facing, Color(0.72, 0.72, 0.76, fade))
	if _age < 0.12:  # the flame goes out
		Look.flame(self, Vector2(0, -42), 22.0 * (1.0 - _age / 0.12), tint, _age)
	draw_set_transform(_gun_at.rotated(-rotation), _gun_turn - rotation, Vector2(1, facing))
	draw_texture_rect(FighterArt.GUNS[gun], Rect2(-35, -18, 70, 36), false, Color(1, 1, 1, fade))
	draw_set_transform(Vector2.ZERO)
	# A thread of smoke from the wick, straight up however the body lies.
	var wick := Vector2(0, -50)
	for i in 6:
		var t := fmod(_age * 0.9 + i / 6.0, 1.0)
		var up := Vector2(sin(_age * 3.0 + i) * 5.0 * t, -58.0 * t).rotated(-rotation)
		var r := 5.0 + 13.0 * t
		draw_texture_rect(Effects.SMOKE, Rect2(wick + up - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.75, 0.78, 0.76, 0.35 * (1.0 - t) * fade))
