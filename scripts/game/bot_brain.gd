class_name BotBrain
extends Node
## Writes an Intent for one fighter: route on the map grid, aim with human-ish error.

## About what a player sees, so nobody is shot from off screen.
const SIGHT := Vector2(740, 420)

var me: Fighter
var map: CryptMap
var pickups: Array = []
## 0 = gentle, 1 = fair, 2 = fierce
var skill := 1

var _think := 0.0
var _target: Fighter
var _sees := false
var _path := PackedVector2Array()
var _step := 0
var _aim := Vector2.RIGHT
var _wobble := 0.0
var _seen_for := 0.0
var _strafe := 1.0
var _resting := false


func _physics_process(delta: float) -> void:
	if not me.alive:
		return
	_think -= delta
	if _think <= 0.0:
		_think = randf_range(0.2, 0.35)
		_decide()
	_steer()
	_shoot(delta)


func _decide() -> void:
	_target = null
	_sees = false
	var best := INF
	for f: Fighter in get_tree().get_nodes_in_group("fighters"):
		if f == me or not f.alive:
			continue
		var d := me.position.distance_to(f.position)
		var gap := (f.position - me.position).abs()
		var clear := gap.x < SIGHT.x and gap.y < SIGHT.y and _clear(f.position)
		var score := d - (1500.0 if clear else 0.0)
		if score < best:
			best = score
			_target = f
			_sees = clear
	var goal := _goal()
	_path = map.route(me.position, goal)
	_step = 1 if _path.size() > 1 else 0
	_wobble = randfn(0.0, [0.16, 0.085, 0.035][skill])
	if randf() < 0.15:
		_strafe = -_strafe


func _goal() -> Vector2:
	var want := ""
	if me.health < 45.0:
		want = "wax"
	elif me.slots.size() < 2 and not _sees:
		want = "weapon"
	if want != "":
		var best := INF
		var pos := Vector2.ZERO
		for p in pickups:
			var fits: bool = p.kind == "wax" if want == "wax" else Weapons.DEFS.has(p.kind)
			var d := me.position.distance_to(p.position)
			if p.count > 0 and fits and d < best:
				best = d
				pos = p.position
		if best < INF:
			return pos
	if _target == null:
		return me.position
	if _sees:
		var span: float = Weapons.DEFS[me.weapon_id()].range * 0.6
		var away := (me.position - _target.position).normalized()
		return _target.position + away * span + Vector2(_strafe * 160.0, -60.0)
	return _target.position


func _steer() -> void:
	me.intent.move = Vector2.ZERO
	while _step < _path.size() and me.position.distance_to(_path[_step]) < 46.0:
		_step += 1
	if _step >= _path.size():
		return
	var gap := _path[_step] - me.position
	if absf(gap.x) > 14.0:
		me.intent.move.x = clampf(gap.x / 60.0, -1.0, 1.0)
	# Land and recover breath instead of hovering on an empty tank.
	if me.fuel < 0.06:
		_resting = true
	elif me.fuel > 0.6:
		_resting = false
	if gap.y < -18.0 and not _resting:
		me.intent.move.y = -1.0
	elif gap.y > 18.0 and not me.grounded:
		me.intent.move.y = 1.0  # dives, in low gravity


func _shoot(delta: float) -> void:
	me.intent.fire = false
	me.intent.throw_pot = false
	me.intent.bash = false
	var slot := me.slots[me.active]
	me.intent.reload = not _sees and slot.mag < Weapons.DEFS[slot.id].mag * 0.5
	if _target == null or not _target.alive or not _sees:
		_seen_for = 0.0
		if absf(me.velocity.x) > 40.0:
			_aim = _aim.slerp(Vector2(signf(me.velocity.x), 0.05).normalized(), 0.1).normalized()
			me.intent.aim = _aim
		return
	_seen_for += delta
	var def: Dictionary = Weapons.DEFS[me.weapon_id()]
	var gap := _target.position - me.position
	var flight: float = gap.length() / def.speed
	var lead: Vector2 = gap + _target.velocity * flight * [0.2, 0.6, 0.95][skill]
	lead.y -= 0.5 * float(def.get("gravity", 0.0)) * me.rules.gravity / 100.0 * flight * flight
	var want: Vector2 = lead.normalized().rotated(_wobble)
	var turn := rotate_toward(_aim.angle(), want.angle(), [4.0, 7.0, 12.0][skill] * delta)
	_aim = Vector2.from_angle(turn)
	me.intent.aim = _aim
	var on_line := absf(_aim.angle_to(want)) < 0.12
	me.intent.fire = on_line and _seen_for > [0.7, 0.4, 0.2][skill] and gap.length() < def.range * 1.15
	me.intent.bash = _seen_for > [0.7, 0.4, 0.2][skill] and me.in_reach() != null
	me.intent.throw_pot = on_line and gap.length() > 260.0 and gap.length() < 620.0 and randf() < 0.2 * delta


func _clear(to: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(me.global_position, to, 1)
	return me.get_world_2d().direct_space_state.intersect_ray(q).is_empty()
