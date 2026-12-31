extends Node
## Each match rule does what its row says, on one fighter in the real map.

const OPEN := Vector2(1100, 1020)

var m: Match
var fails := 0


func _ready() -> void:
	Config.opponents = 1
	Match.autoplay = false
	_check("nonsense becomes normal", Rules.clean({"gravity": 7, "boost": "x", "weapon": [], "extra": 1}) == Rules.normal())
	Config.rules = Rules.clean({"minutes": 2, "gravity": 0, "boost": Rules.ENDLESS, "drops": 0, "weapon": "urn", "special": "healing"})
	var me := await _open()
	_check("match length", m.time_left > 115.0 and m.time_left <= 120.0)
	_check("no weapon drops, wax stays", not m.pickups.any(func(p): return Weapons.DEFS.has(p.kind)) and m.pickups.any(func(p): return p.kind == "wax"))
	_check("first weapon", me.slots.size() == 1 and me.slots[0].id == "urn")
	me.slots[0].mag = 0
	me.slots[0].reserve = 0
	await _ticks(2)
	_check("first weapon never runs out for good", me.slots[0].reserve > 0 or me.slots[0].mag > 0)
	var y := me.position.y
	await _move(me, 0, 60)
	_check("no gravity: hovers", absf(me.position.y - y) < 5.0)
	await _move(me, -1, 25)
	_check("flies up", me.position.y < y - 60.0)
	_check("endless boost", me.fuel == 1.0)
	y = me.position.y
	await _move(me, 1, 40)  # it has to stop rising first
	_check("dives", me.position.y > y + 40.0)
	me.health = 50.0
	me.since_hurt = 5.0
	await _ticks(60)
	_check("heals by itself", me.health > 54.0 and me.health < 58.0)
	var shot := Projectile.new()
	shot.setup("pot", me, Vector2.ZERO, Vector2.RIGHT)
	_check("thrown things float too", shot.fall == 0.0)
	shot.free()
	m._on_pot(me, me.muzzle(), Vector2.RIGHT)
	var pot: Projectile = m._lobs[m._lob_id]
	_check("no gravity: a pot thrown flat flies flat", absf(pot.velocity.angle()) < 0.01)
	m.free()

	Config.rules = Rules.clean({"gravity": 200, "boost": 25, "drops": 400, "special": "damage"})
	me = await _open()
	_check("weapons come back four times as fast", m.pickups[0].wait == 5.0)
	await _move(me, 0, 60)
	y = me.position.y
	await _move(me, -1, 30)
	_check("double gravity: still takes off", me.position.y < y - 25.0)
	_check("a quarter of the boost", me.fuel < 1.0 - 0.42 * Fighter.PACE * 4.0 * 0.4)
	me.shield = 0.0
	me.take_damage(20.0, null, "nailer")
	_check("double damage", me.health == 60.0)
	m.free()

	Config.rules = Rules.clean({"special": "reload"})
	me = await _open()
	await _overlap(me)
	await _guns(me)
	await _crouch(me)
	await _pots(me)
	await _bash(me)
	me.slots[0].mag = 0
	await _ticks(45)  # the nailer normally takes 78
	_check("fast reload", me.slots[0].mag == 28)
	m.free()

	Config.rules = Rules.clean({"minutes": Rules.LIMITLESS})
	me = await _open()
	await _ticks(30)
	_check("no limit: the match goes on", m.time_left == INF and not m.over)
	_check("friends hear there is no clock", Wire.read_snapshot(Wire.pack_snapshot(1, m.time_left, m.fighters, m.pickups, {})).time_left == INF)
	m._finish()
	_check("until it is finished", m.over)
	get_tree().paused = false
	m.free()

	Net.mode = Net.Mode.HOST
	Net.roster = [{"peer": 1, "name": "Host"}]
	Net.lineup = [{"peer": 1, "name": "Host"}, {"peer": 77, "name": "Gone"}]
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	var lost := m.fighters[1]
	_check("a friend lost while loading is out, without a bot", lost.gone and not lost.alive and Net.lineup[1].peer == 0 \
		and not lost.get_children().any(func(c): return c is BotBrain))
	lost.kills = 4
	await _ticks(200)
	_check("and stays out, last in the table with their score", not lost.alive and m.ranking()[-1] == lost and lost.kills == 4)
	_check("someone new gets a new place", Net._slot_for("New") == 2)
	_check("whoever comes back gets their own", Net._slot_for("Gone") == 1)
	m.seat(1, "Gone", 78)
	_check("with their score", lost.alive and not lost.gone and lost.kills == 4)
	m.guest_left(78)
	while Net.lineup.size() < Net.CROWD:
		Net.lineup.append({"peer": 90, "name": "Other"})
	_check("a long match uses its empty places again", Net._slot_for("New") == 1)
	m.seat(1, "New", 79)
	_check("starting from nothing", lost.alive and lost.kills == 0 and lost.display_name == "New")
	await _looking_back(lost)
	Net.mode = Net.Mode.OFF
	print("rules: %d failed" % fails)
	get_tree().quit(1 if fails else 0)


## A guest sees others late: its shots count against where they were on its screen, but only up to a limit.
func _looking_back(guest: Fighter) -> void:
	var target := m.me
	target.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	target.process_mode = Node.PROCESS_MODE_DISABLED
	target.shield = 0.0
	guest.respawn(OPEN)
	await _ticks(70)  # landed
	var spot := guest.position + Vector2(200, 0)
	var g: Dictionary = m.host_sync.guests[79]
	var shoot := func(lag: int) -> bool:
		target.position = spot
		target.health = 100.0
		await _ticks(HostSync.MAX_LAG + 2)
		g.shown = m.host_sync._tick - g.ack - lag
		target.position = spot + Vector2(0, -140)  # gone, as far as the host knows
		m._fire(guest, "nailer", guest.muzzle(), PackedFloat32Array([0.0]))
		await _ticks(12)
		return target.health < 100.0
	_check("a guest hits what it saw", await shoot.call(11))
	_check("someone without delay does not", not await shoot.call(0))
	g.shown = m.host_sync._tick - g.ack - 500
	_check("nobody looks back further than the limit", m.host_sync.lag_of(guest) == HostSync.MAX_LAG and m.host_sync.lag_of(target) == 0)
	guest.view_offset = Vector2(0, -50)  # drawn elsewhere than it is
	m.show_shot(guest.id, "nailer", guest.muzzle(), PackedFloat32Array([0.0]), 0, false)
	var shot: Projectile = m._shots.get_child(-1)
	_check("a shot leaves the gun as it is drawn", shot.position.distance_to(guest.muzzle() + guest.view_offset) < 1.0)
	await _ticks(8)
	_check("and joins its true path", is_instance_valid(shot) and absf(shot.position.y - guest.muzzle().y) < 4.0)
	guest.view_offset = Vector2.ZERO


## Zoom levels, and shots from a barrel that is in a wall.
func _guns(me: Fighter) -> void:
	_check("each gun has its own strongest zoom", Weapons.DEFS.keys().map(func(id): return Weapons.DEFS[id].zoom) == [4, 2, 7, 2, 3])
	me.intent.aim = Vector2.RIGHT
	var seen := []
	for level in range(1, 8):
		me.zoom = level
		await _ticks(60)
		seen.append((m.get_viewport_rect().size / m._camera.zoom).x)
		_check("at %dx we stay in view" % level, Rect2(Vector2.ZERO, m.get_viewport_rect().size).has_point(me.get_global_transform_with_canvas().origin))
	_check("each level shows more of the map %s" % [seen], range(6).all(func(i): return seen[i + 1] > seen[i] * 1.05))
	var view := m.get_viewport_rect().size / m._camera.zoom
	_check("7x shows the whole map and nothing outside it", view.x <= CryptMap.SIZE.x + 1.0 and view.y <= CryptMap.SIZE.y + 1.0 and maxf(view.x / CryptMap.SIZE.x, view.y / CryptMap.SIZE.y) > 0.98)
	me.zoom = 1
	await _ticks(60)
	me.slots[0] = me._fresh("nailer")
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(60, 200)
	wall.add_child(shape)
	wall.position = me.position + Vector2(55, 0)  # its face 25 away, the barrel 40 long
	m.add_child(wall)
	await _ticks(2)
	var from := m._clear(me.position, me.muzzle())
	_check("a barrel in a wall shoots from the wall, on our side", from.x > me.position.x + 15.0 and from.x < me.position.x + 25.0)
	wall.free()
	await _ticks(30)


func _crouch(me: Fighter) -> void:
	await _ticks(40)
	me.shield = 0.0
	me.take_damage(20.0, null, "nailer")
	_check("standing takes a whole hit", me.health == 80.0)
	var feet := me.position.y
	me.intent.move = Vector2(0, 1)
	await _ticks(5)
	me.take_damage(20.0, null, "nailer")
	_check("crouching takes half", me.crouching and me.health == 70.0)
	await _ticks(1)
	_check("the loss is shown", me.lost == 30.0 and me.trail > me.health)
	var over := PhysicsRayQueryParameters2D.create(me.position + Vector2(-60, -24), me.position + Vector2(60, -24), 2)
	_check("shots pass over a crouch", me.get_world_2d().direct_space_state.intersect_ray(over).is_empty())
	var sent := Wire.read_snapshot(Wire.pack_snapshot(1, 1.0, m.fighters, m.pickups, {}))
	_check("friends see the crouch", sent.fighters[0].crouching and not sent.fighters[1].crouching)
	var x := me.position.x
	me.intent.move = Vector2(1, 1)
	await _ticks(20)
	_check("creeps along slowly", me.crouching and me.position.x - x > 15.0 and me.position.x - x < 60.0)
	me.intent.move = Vector2.ZERO
	await _ticks(60)
	_check("stands up where it was", not me.crouching and absf(me.position.y - feet) < 1.0)
	_check("the pale part drains away", me.trail == me.health)


func _pots(me: Fighter) -> void:
	var pile: Pickup = m.pickups.filter(func(p): return p.kind == "pots")[0]
	me.respawn(pile.position)
	me.pots = 2
	await _ticks(5)
	_check("room for one firepot takes one, the other stays", me.pots == 3 and pile.count == 1)
	var sent := Wire.read_snapshot(Wire.pack_snapshot(1, 1.0, m.fighters, m.pickups, {}))
	_check("friends see the one left", sent.piles >> m.pickups.find(pile) * 2 & 3 == 1)
	me.position = OPEN
	var other := m.fighters[1]
	other.pots = 0
	other.process_mode = Node.PROCESS_MODE_INHERIT
	other.get_children().filter(func(c): return c is BotBrain)[0].free()
	other.respawn(pile.position)
	other.pots = 0
	await _ticks(5)
	_check("another player takes the one left", other.pots == 1 and pile.count == 0)
	pile._left = 0.0
	other.pots = 0
	other.position = pile.position
	other.velocity = Vector2.ZERO
	await _ticks(5)
	_check("a full pile gives two, never three", other.pots == 2 and pile.count == 0)
	other.process_mode = Node.PROCESS_MODE_DISABLED
	other.position = Vector2(3300, 1500)


func _bash(me: Fighter) -> void:
	var other := m.fighters[1]
	me.respawn(OPEN)
	await _ticks(40)
	me.intent.aim = Vector2.RIGHT
	var spot := me.position
	var swing := func(at: Vector2) -> float:
		other.respawn(at)
		other.shield = 0.0
		me.position = spot
		me.velocity = Vector2.ZERO
		await _ticks(35)  # past the wait between swings
		me.intent.bash = true
		await _ticks(1)
		me.intent.bash = false
		await _ticks(2)
		return 100.0 - other.health
	me.slots[0].mag = 0
	var near: float = await swing.call(spot + Vector2(50, 0))
	_check("a swing hurts someone close, even while reloading", near > 50.0 and near < 100.0 and me.reload_left > 0.0)
	var far: float = await swing.call(spot + Vector2(80, 0))
	_check("less from further away (%d, then %d)" % [near, far], far >= 20.0 and far < near - 20.0)
	_check("and shoves them away", other.velocity.x > 100.0)
	_check("not someone behind", await swing.call(spot - Vector2(60, 0)) == 0.0)
	_check("nor out of reach", await swing.call(spot + Vector2(140, 0)) == 0.0)
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(4, 200)
	wall.add_child(shape)
	wall.position = spot + Vector2(42, 0)
	m.add_child(wall)
	_check("nor through a wall", await swing.call(spot + Vector2(66, 0)) == 0.0)
	wall.free()
	me.kills = 0
	m.hud._end = {}
	_check("touching: the first to swing kills, on any side", await swing.call(spot - Vector2(38, 0)) == 100.0 and not other.alive and me.kills == 1)
	other.respawn(spot + Vector2(36, 0))
	other.shield = 0.0
	other.crouching = true
	other.take_damage(Weapons.melee_damage(me.gap_to(other)), me, "snuffer")
	_check("crouching does not save you from that", not other.alive)
	await _dash(me, spot)
	_ends(me, other)
	var i := Intent.new()
	i.bash = true
	var back := Intent.new()
	Wire.read_intent(Wire.pack_intent(i), 0, back)
	_check("a friend's swing reaches the host", back.bash and not back.reload)


## How far we get in half a second, with and without a swing at the start.
func _dash(me: Fighter, spot: Vector2) -> void:
	var got := {}
	for way in [Vector2.RIGHT, Vector2(1, -0.6), Vector2.ZERO]:
		for bash in [false, true]:
			me.respawn(spot)
			me.intent.move = way
			await _ticks(20)
			var from := me.position
			me.intent.bash = bash
			await _ticks(1)
			me.intent.bash = false
			await _ticks(29)
			got[[way, bash]] = me.position.distance_to(from)
	me.intent.move = Vector2.ZERO
	for way in [Vector2.RIGHT, Vector2(1, -0.6)]:
		var more: float = got[[way, true]] - got[[way, false]]
		_check("a swing carries you further when %s (+%d px)" % ["running" if way.y == 0.0 else "flying", more], more > 25.0 and more < 90.0)
	_check("but not when standing", got[[Vector2.ZERO, true]] < 1.0)
	me.dash = 23
	_check("a guest hears how far into it they are", Wire.read_snapshot(Wire.pack_snapshot(1, 1.0, m.fighters, m.pickups, {})).fighters[0].dash == 23)


## The panel and the messages say who did it.
func _ends(me: Fighter, other: Fighter) -> void:
	for by in [other, me]:
		me.respawn(OPEN)
		me.shield = 0.0
		me.take_damage(500.0, by, "pot")
		_check("told %s" % ("we did it ourselves" if by == me else "who killed us"), m.hud._end.own == (by == me) and m.hud._end.by == by.display_name and m.hud._end.weapon == "pot")
	_check("so does everyone", m.hud._feed[-1].text == "You died by your own Firepot")
	me.respawn(OPEN)
	m._waiting.clear()


func _open() -> Fighter:
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	m.fighters[1].process_mode = Node.PROCESS_MODE_DISABLED
	m.fighters[1].position = Vector2(3300, 1500)
	var me := m.fighters[0]
	me.get_children().filter(func(c): return c is HumanInput)[0].free()
	me.respawn(OPEN)
	await _ticks(2)
	return me


## Two fighters dropped on one spot: their bodies ease apart and their names stack.
func _overlap(me: Fighter) -> void:
	var other := m.fighters[1]
	other.position = me.position + Vector2(3, 0)
	await _ticks(1)
	var art: FighterArt = other.get_children().filter(func(c): return c is FighterArt)[0]
	_check("names of fighters side by side stack", art._name_lift() > 0.0)
	var row := [me.position, me.position + Vector2(60, 0), me.position + Vector2(100, -35), me.position + Vector2(-70, 10)]
	for i in 2:
		var more := Fighter.new()  # four in a row
		more.id = 2 + i
		more.process_mode = Node.PROCESS_MODE_DISABLED
		m.add_child(more)
	var all := get_tree().get_nodes_in_group("fighters")
	for i in 4:
		all[i].position = row[i]
	FighterArt._lifts_at = -1
	art._name_lift()
	var ys := range(4).map(func(i): return row[i].y - FighterArt._lifts[all[i]])
	_check("four names close together never touch", range(4).all(func(i): return range(i).all(func(j): return absf(ys[i] - ys[j]) >= 29.9 or absf(row[i].x - row[j].x) >= 150.0)))
	for i in 2:
		all[2 + i].free()
	me.position = row[0]
	other.position = me.position + Vector2(3, 0)
	await _ticks(40)
	_check("bodies in one spot ease apart (%d px)" % absf(other.position.x - me.position.x), absf(other.position.x - me.position.x) >= Fighter.RADIUS * 2.0 - 1.0)
	other.position = Vector2(3300, 1500)
	me.respawn(OPEN)
	await _ticks(2)


func _move(me: Fighter, y: float, ticks: int) -> void:
	me.intent.move = Vector2(0, y)
	await _ticks(ticks)
	me.intent.move = Vector2.ZERO


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", what)
	fails += int(not good)
