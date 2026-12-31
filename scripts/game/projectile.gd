class_name Projectile
extends Node2D
## Swept by raycast each tick so fast shots cannot tunnel through walls.

signal burst(at: Vector2, radius: float)
signal struck(at: Vector2, hit_fighter: bool)

var weapon := "nailer"
var shooter: Fighter
var velocity := Vector2.ZERO
var bounces := 0
var age := 0.0
var fall := 0.0
var def := {}
## False on guests: draws the shot but never hurts anyone.
var live := true
## A guest aims at others as they were this many ticks ago, so the host tests its shots against that.
var lag := 0
var past: HostSync
## It leaves the gun where this screen shows it, then eases onto its true path.
var view_offset := Vector2.ZERO
var _at := Vector2.ZERO


func setup(p_weapon: String, p_shooter: Fighter, at: Vector2, dir: Vector2, shift := Vector2.ZERO) -> void:
	weapon = p_weapon
	shooter = p_shooter
	def = Weapons.get_def(weapon)
	fall = def.get("gravity", 0.0) * shooter.rules.gravity / 100.0
	_at = at
	view_offset = shift
	position = at + shift
	velocity = dir * float(def.speed)
	bounces = def.get("bounces", 0)


func _physics_process(delta: float) -> void:
	age += delta
	view_offset *= 0.7
	if age >= def.ttl:
		_finish(_at, null)
		return
	velocity.y += fall * delta
	var to := _at + velocity * delta
	var hit := _sweep(to)
	if hit.is_empty():
		_at = to
	elif hit.collider is Fighter:
		_finish(hit.position, hit.collider)
	elif bounces > 0 and hit.normal != Vector2.ZERO:
		bounces -= 1
		_at = hit.position + hit.normal * 3.0
		velocity = velocity.bounce(hit.normal) * 0.55
		Sfx.play_at("clink", _at)
	else:
		_finish(hit.position, null)
	position = _at + view_offset
	queue_redraw()


## The first thing on the way to `to`: walls as they are, fighters as the shooter saw them.
func _sweep(to: Vector2) -> Dictionary:
	var space := get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(_at, to, 3 if lag == 0 else 1)
	q.hit_from_inside = true
	var own: Array[RID] = []
	if is_instance_valid(shooter):
		own.append(shooter.get_rid())
	q.exclude = own
	var hit := space.intersect_ray(q)
	if lag == 0:
		return hit
	q.collision_mask = 2
	for f: Fighter in get_tree().get_nodes_in_group("fighters"):
		var was := past.was(f, lag)
		if f == shooter or not f.alive or Geometry2D.get_closest_point_to_segment(was, _at, to).distance_to(was) > Fighter.HEIGHT:
			continue
		var moved := was - f.position
		q.from = _at - moved
		q.to = to - moved
		q.exclude = own
		var h := space.intersect_ray(q)
		while not h.is_empty() and h.collider != f:  # someone else stands there now
			q.exclude = q.exclude + [h.rid]
			h = space.intersect_ray(q)
		if not h.is_empty():
			h.position += moved
			if hit.is_empty() or _at.distance_to(h.position) < _at.distance_to(hit.position):
				hit = h
	return hit


func _finish(at: Vector2, target: Fighter) -> void:
	set_physics_process(false)
	var from: Fighter = shooter if is_instance_valid(shooter) else null
	if def.has("splash"):
		if live:
			_explode(at, from)
			burst.emit(at, def.splash)
	else:
		if target and live:
			target.take_damage(def.damage, from, weapon, velocity.normalized() * def.damage * 4.0)
		if target or age < def.ttl:
			struck.emit(at, target != null)
	queue_free()


func _explode(at: Vector2, from: Fighter) -> void:
	var space := get_world_2d().direct_space_state
	for f: Fighter in get_tree().get_nodes_in_group("fighters"):
		var gap := f.global_position - at
		if not f.alive or gap.length() > def.splash + 20.0:
			continue
		var start := at - velocity.normalized() * 4.0
		if not space.intersect_ray(PhysicsRayQueryParameters2D.create(start, f.global_position, 1)).is_empty():
			continue
		var power := clampf(1.15 - gap.length() / def.splash, 0.2, 1.0)
		f.take_damage(def.damage * power * (0.5 if f == from else 1.0), from, weapon,
			(gap.normalized() + Vector2.UP * 0.4) * 520.0 * power)


func _draw() -> void:
	var dir := velocity.normalized()
	if def.get("flame", false):
		var t: float = age / def.ttl
		var r := lerpf(9.0, 32.0, t)
		draw_texture_rect(Effects.SMOKE, Rect2(-r, -r, r * 2.0, r * 2.0), false, Color(1.0, lerpf(0.85, 0.3, t), 0.2, 0.9 * (1.0 - t)))
	elif def.has("splash"):
		Look.firepot(self, Vector2.ZERO, 27.0, true, age)
	else:
		var tail := 70.0 if weapon == "taper" else 20.0
		draw_line(-dir * tail, Vector2.ZERO, Color(1.0, 0.86, 0.55, 0.45), 5.0)
		draw_line(-dir * tail * 0.5, Vector2.ZERO, Color("fff3d0"), 2.5)
