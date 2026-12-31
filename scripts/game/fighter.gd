class_name Fighter
extends CharacterBody2D
## Simulation only: consumes an Intent, emits events. Drawing is in FighterArt.

signal shot_fired(fighter: Fighter, weapon: String, origin: Vector2, dir: Vector2)
signal pot_thrown(fighter: Fighter, origin: Vector2, dir: Vector2)
signal bashed(fighter: Fighter)
signal hurt(fighter: Fighter, amount: float)
signal died(victim: Fighter, killer: Fighter, weapon: String)

const MAX_HEALTH := 100.0
## How fast everyone moves. Speeds follow it and pulls follow its square, so the same jumps
## and flights reach the same places, only sooner or later.
const PACE := 0.7
const RUN_SPEED := 330.0 * PACE
const AIR_SPEED := 390.0 * PACE
const GRAVITY := 1500.0 * PACE * PACE
const LIFT := 2500.0 * PACE * PACE
const MAX_RISE := 460.0 * PACE
const MAX_FALL := 820.0 * PACE
const MAX_POTS := 3
const HEIGHT := 66.0
const RADIUS := 19.0
const LOW := 22.0  # how much shorter a crouch makes us
const CROUCH_DAMAGE := 0.5
## Swinging on the move: a push the way we are going, then this much faster for some ticks.
const DASH_PUSH := 200.0 * PACE
const DASH_SPEED := 1.6
const DASH_TICKS := 15
const DASH_WAIT := 30

var id := 0
var display_name := ""
var tint := Color.WHITE
var is_human := false
## Left the match. Only the name and score stay.
var gone := false
## True on a guest's device: the host decides everything, Replica applies it.
var remote := false
var grounded := false
var crouching := false:
	set(v):
		if v != crouching:
			crouching = v
			_shape.shape.height = HEIGHT - (LOW if v else 0.0)
			_shape.position.y = LOW * 0.5 if v else 0.0  # the feet stay put
## Where to draw us relative to our true position while a correction fades out.
var view_offset := Vector2.ZERO
## Pushes since HostSync last noted our state.
var shoved := Vector2.ZERO
var intent := Intent.new()
## The zoom level of our own player: higher shows more of the map. It changes only what this screen shows.
var zoom := 1
var rules := Rules.normal()

var health := MAX_HEALTH
var fuel := 1.0
var dash := 0  # ticks until the next one; part of the movement, so guests can predict it
var thrusting := false
var alive := true
var shield := 0.0
var kills := 0
var deaths := 0
var pots := 2
var slots: Array[Dictionary] = []
var active := 0
var reload_left := 0.0
var cooldown := 0.0
var pot_cooldown := 0.0
var bash_cooldown := 0.0
var since_hurt := 99.0
var since_shot := 99.0
var since_bash := 99.0
## For showing damage: recent hits added up, and health as it was before them.
var lost := 0.0
var lost_age := 99.0
var trail := MAX_HEALTH
var _last_health := MAX_HEALTH
var _swap_held := false
var _shape := CollisionShape2D.new()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("fighters")
	var cap := CapsuleShape2D.new()
	cap.radius = RADIUS
	cap.height = HEIGHT
	_shape.shape = cap
	add_child(_shape)


func respawn(at: Vector2) -> void:
	position = at
	velocity = Vector2.ZERO
	health = MAX_HEALTH
	fuel = 1.0
	pots = 2
	slots = [_fresh(rules.weapon)]
	active = 0
	reload_left = 0.0
	cooldown = 0.0
	bash_cooldown = 0.0
	dash = 0
	shield = 1.8
	alive = true
	crouching = false
	visible = true
	collision_layer = 2


func leave() -> void:
	gone = true
	alive = false
	visible = false
	collision_layer = 0


func _fresh(weapon: String) -> Dictionary:
	var d: Dictionary = Weapons.DEFS[weapon]
	return {"id": weapon, "mag": d.mag, "reserve": d.reserve}


func weapon_id() -> String:
	return slots[active].id if not slots.is_empty() else rules.weapon


## The tip of the barrel as FighterArt draws it: from the hand, along the aim.
func muzzle() -> Vector2:
	return hand() + intent.aim * float(Weapons.DEFS[weapon_id()].get("muzzle", 40.0))


func hand() -> Vector2:
	return global_position + Vector2(0, LOW * 0.5 - 4.0 if crouching else -4.0)


func _physics_process(delta: float) -> void:
	since_hurt += delta
	since_shot += delta
	since_bash += delta
	_note_loss(delta)
	if remote or not alive:
		return
	shield = maxf(0.0, shield - delta)
	if rules.special == "healing" and since_hurt > 3.0:
		health = minf(MAX_HEALTH, health + 6.0 * delta)
	step_move(delta)
	_use_weapons(delta)


func _note_loss(delta: float) -> void:
	lost_age += delta
	if health < _last_health:
		lost = _last_health - health + (lost if lost_age < 0.5 else 0.0)
		lost_age = 0.0
	_last_health = health
	trail = maxf(health, trail - (70.0 * delta if lost_age > 0.35 else 0.0))


func step_move(delta: float) -> void:
	# Pulling down while standing; in the air, low gravity uses the same pull to dive.
	crouching = grounded and intent.move.y > 0.5 and intent.move.y >= absf(intent.move.x)
	var fall: float = GRAVITY * rules.gravity / 100.0
	var wet := CryptMap.WATER.has_point(position + Vector2(0, 20))
	dash = maxi(0, dash - 1)
	if intent.bash and dash == 0 and not crouching and intent.move.length() > 0.3:
		dash = DASH_WAIT
		velocity += intent.move.limit_length() * DASH_PUSH
	var rush := DASH_SPEED if dash > DASH_WAIT - DASH_TICKS else 1.0
	var target := intent.move.x * rush * (RUN_SPEED if grounded else AIR_SPEED) * (0.55 if wet else 1.0) * (0.4 if crouching else 1.0)
	velocity.x = move_toward(velocity.x, target, (3200.0 if grounded else 1500.0) * PACE * delta)
	thrusting = intent.move.y < -0.3 and fuel > 0.0
	if thrusting:
		if rules.boost != Rules.ENDLESS:
			fuel = maxf(0.0, fuel - 0.42 * PACE * delta * 100.0 / rules.boost)
		velocity.y -= maxf(LIFT, fall + 500.0 * PACE * PACE) * absf(intent.move.y) * delta  # can always take off
	else:
		fuel = minf(1.0, fuel + (0.75 if grounded else 0.22) * PACE * delta * maxf(1.0, rules.boost / 100.0))
		if fall < GRAVITY and intent.move.y > 0.3:
			velocity.y += LIFT * (1.0 - fall / GRAVITY) * intent.move.y * delta
		elif fall == 0.0:
			velocity.y = move_toward(velocity.y, 0.0, 900.0 * PACE * PACE * delta)  # hover instead of drifting off
	velocity.y += fall * delta
	velocity.y = clampf(velocity.y, -MAX_RISE * rush, MAX_FALL * (0.35 if wet else 1.0))
	move_and_slide()
	grounded = is_on_floor()
	_separate()


## A soft nudge out of anyone we stand inside, so two fighters never share one spot. Walls still stop it.
func _separate() -> void:
	for f: Fighter in get_tree().get_nodes_in_group("fighters"):
		var dx := position.x - f.position.x
		var overlap := RADIUS * 2.0 - absf(dx)
		if f != self and f.alive and overlap > 0.0 and absf(position.y - f.position.y) < HEIGHT:
			move_and_collide(Vector2((signf(dx) if dx != 0.0 else signf(id - f.id)) * overlap * 0.1, 0.0))


func _shove(by: Vector2) -> void:
	velocity += by * PACE
	shoved += by * PACE


func _use_weapons(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	pot_cooldown = maxf(0.0, pot_cooldown - delta)
	bash_cooldown = maxf(0.0, bash_cooldown - delta)
	if intent.bash and bash_cooldown <= 0.0:  # even while reloading
		bash_cooldown = Weapons.SNUFFER.rate
		cooldown = maxf(cooldown, 0.25)  # no shooting in mid-swing
		shield = 0.0
		bashed.emit(self)
	if intent.swap and not _swap_held and slots.size() > 1:
		active = 1 - active
		reload_left = 0.0
		cooldown = 0.2
		Sfx.play_at("swap", global_position)
	_swap_held = intent.swap
	var slot := slots[active]
	var d: Dictionary = Weapons.DEFS[slot.id]
	if reload_left > 0.0:
		reload_left -= delta * (2.0 if rules.special == "reload" else 1.0)
		if reload_left <= 0.0:
			var take: int = mini(d.mag - slot.mag, slot.reserve)
			slot.mag += take
			slot.reserve -= take
	elif slot.mag < d.mag and slot.reserve > 0 and (slot.mag == 0 or intent.reload):
		reload_left = d.reload
		Sfx.play_at(d.reload_sound, global_position)
	elif slot.mag == 0 and slot.reserve == 0:
		_discard_empty()
	elif intent.fire and cooldown <= 0.0:
		slot.mag -= 1
		cooldown = d.rate
		since_shot = 0.0
		_shove(-intent.aim * d.kick)
		shield = 0.0
		shot_fired.emit(self, slot.id, muzzle(), intent.aim)
	if intent.throw_pot and pots > 0 and pot_cooldown <= 0.0:
		pots -= 1
		pot_cooldown = 0.9
		pot_thrown.emit(self, muzzle(), intent.aim)


## The first weapon never runs dry for good; found weapons are dropped when spent.
func _discard_empty() -> void:
	if slots[active].id == rules.weapon:
		slots[active].reserve = Weapons.DEFS[rules.weapon].reserve
	else:
		slots.remove_at(active)
		active = 0


## Takes one. Returns true if the item was used, so pickups stay put when not needed.
func collect(kind: String) -> bool:
	if not alive:
		return false
	match kind:
		"wax":
			if health >= MAX_HEALTH:
				return false
			health = minf(MAX_HEALTH, health + 50.0)
		"pots":
			if pots >= MAX_POTS:
				return false
			pots += 1
		_:
			for s in slots:
				if s.id == kind:
					var full: int = Weapons.DEFS[kind].reserve
					if s.reserve >= full:
						return false
					s.reserve = full
					return true
			if slots.size() < 2:
				slots.append(_fresh(kind))
				active = 1
			else:
				var i := active if slots[active].id != rules.weapon else 1 - active
				slots[i] = _fresh(kind)
				active = i
			reload_left = 0.0
	return true


## The space between our body and theirs, 0 when touching.
func gap_to(f: Fighter) -> float:
	var way := (f.global_position + f._shape.position - global_position - _shape.position).abs()
	way.y = maxf(0.0, way.y - (f._shape.shape.height + _shape.shape.height) * 0.5 + RADIUS * 2.0)
	return maxf(0.0, way.length() - RADIUS * 2.0)


## The nearest living fighter a swing would hit: close, in front, and not behind a wall.
func in_reach() -> Fighter:
	var best: Fighter = null
	var best_d: float = Weapons.SNUFFER.reach
	for f: Fighter in get_tree().get_nodes_in_group("fighters"):
		if f == self or not f.alive or gap_to(f) >= best_d:
			continue
		if gap_to(f) > Weapons.SNUFFER.touch and absf((f.global_position - global_position).angle_to(intent.aim)) > Weapons.SNUFFER.width:  # any side when touching
			continue
		if get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, f.global_position, 1)).is_empty():
			best_d = gap_to(f)
			best = f
	return best


## Where to aim to hit someone, if they keep going the way they are.
func lead(f: Fighter) -> Vector2:
	var speed: float = Weapons.DEFS[weapon_id()].speed
	return f.position + f.velocity * (f.position.distance_to(hand()) / speed)


## The living fighter nearest to our aim, within `cone` radians of it, in reach of the gun and in plain sight.
func in_sights(cone: float) -> Fighter:
	var d: Dictionary = Weapons.DEFS[weapon_id()]
	var best: Fighter = null
	for f: Fighter in get_tree().get_nodes_in_group("fighters"):
		if f == self or not f.alive or f.position.distance_to(hand()) > d.speed * d.ttl:
			continue
		var off := minf(absf((f.position - hand()).angle_to(intent.aim)), absf((lead(f) - hand()).angle_to(intent.aim)))
		if off < cone and get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(hand(), f.position, 1)).is_empty():
			cone = off
			best = f
	return best


## Where everyone alive is on the screen, names included, for whatever is drawn over them.
static func on_screen(tree: SceneTree) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for f: Fighter in tree.get_nodes_in_group("fighters"):
		if f.alive:
			var at := f.get_global_transform_with_canvas()
			var k := at.get_scale().x
			out.append(Rect2(at.origin + Vector2(-24, -100) * k, Vector2(48, 133) * k))
	return out


func take_damage(amount: float, from: Fighter, weapon: String, push := Vector2.ZERO) -> void:
	if not alive or shield > 0.0:
		return
	if rules.special == "damage":
		amount *= 2.0
	if crouching:
		amount *= CROUCH_DAMAGE
	_shove(push)
	health -= amount
	since_hurt = 0.0
	hurt.emit(self, amount)
	if health <= 0.0:
		health = 0.0
		alive = false
		visible = false
		collision_layer = 0
		deaths += 1
		died.emit(self, from, weapon)
