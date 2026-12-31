class_name Replica
extends Node
## Guest only. Moves our own fighter at once and corrects it against the host;
## shows everyone else slightly in the past so their motion is smooth: further
## back the more unevenly the updates arrive.

const LONGEST_WAIT := 18.0  # ticks; further back, and people are no longer where you aim
const GUESS := 15.0         # ticks a fighter is carried on when updates stop

var arena: Match
var me: Fighter
var corrections := 0.0
var correction_count := 0
var snapshots_seen := 0
var _pending: Array[Array] = []
var _seq := 0
var _snaps: Array[Dictionary] = []
var _fresh := false
var _clock := -1.0
var _guessed := false
var quiet := 0.0  # seconds since the last update
var _awake := 0.0  # when we last ran
var _slept := false  # the phone stopped us, for a call say, and we have not heard from the host since
var _late: Array[int] = []  # our tick minus the host's, for the last few seconds of updates


func receive(b: PackedByteArray) -> void:
	var s := Wire.read_snapshot(b)
	if s.is_empty() or s.fighters.size() != arena.fighters.size():
		return
	if not _snaps.is_empty() and s.tick <= _snaps[-1].tick:
		return
	_snaps.append(s)
	if _snaps.size() > 30:
		_snaps.pop_front()
	_late.append(_seq - s.tick)
	if _late.size() > 150:
		_late.pop_front()
	snapshots_seen += 1
	quiet = 0.0
	_slept = false
	_fresh = true


## Someone joined: older snapshots do not know them.
func forget() -> void:
	_snaps.clear()
	_fresh = false
	_clock = -1.0


func _physics_process(delta: float) -> void:
	if arena.over or not Net.online():
		return
	quiet += delta
	var now := Time.get_unix_time_from_system()
	_slept = _slept or (_awake > 0.0 and now - _awake > 5.0)
	_awake = now
	# After a stop the host may have given up on us; do not sit out the whole wait to find out.
	if snapshots_seen > 0 and quiet > (3.0 if _slept else Net.PATIENCE_MS / 1000.0):
		return Net.lost()
	var mine := Wire.pack_intent(me.intent)
	me.view_offset *= 0.85
	var news := _fresh
	if news:
		_fresh = false
		_reconcile(delta)
	Wire.read_intent(mine, 0, me.intent)
	_seq += 1
	_pending.append([_seq, mine])
	if _pending.size() > 120:
		_pending.pop_front()
	if _seq % Net.input_gap() == 0:
		_send()
	if me.alive:
		me.step_move(delta)
	_show_others(news)


## Repeats the last few inputs, so one lost packet costs nothing.
func _send() -> void:
	var recent := _pending.slice(-mini(4, Net.input_gap() + 2))
	var b := PackedByteArray()
	b.resize(9)
	b.encode_u32(0, _seq)
	b[4] = recent.size()
	b.encode_u32(5, maxi(0, int(_clock)))  # the moment we see the others in, for the host to judge our shots by
	for p in recent:
		b.append_array(p[1])
	Net.guest_input.rpc_id(1, b)


func _reconcile(delta: float) -> void:
	var s: Dictionary = _snaps[-1]
	arena.time_left = s.time_left
	for i in arena.pickups.size():
		arena.pickups[i].count = s.piles >> i * 2 & 3
	var st: Dictionary = s.fighters[me.id]
	var seen := me.position + me.view_offset
	var was_alive := me.alive
	_apply(me, st)
	if st.guessed and was_alive and me.alive:
		return  # the host has yet to hear what we did; our own idea of where we are is better
	me.position = st.pos
	me.velocity = st.vel
	me.fuel = st.fuel
	me.grounded = st.grounded
	me.dash = st.dash
	while not _pending.is_empty() and _pending[0][0] <= st.ack:
		_pending.pop_front()
	if not me.alive:
		return
	for p in _pending:
		Wire.read_intent(p[1], 0, me.intent)
		me.step_move(delta)
	var gap := seen - me.position
	if was_alive:
		corrections += gap.length()
		correction_count += 1
	if was_alive and gap.length() < 140.0:
		me.view_offset = gap
	else:
		me.view_offset = Vector2.ZERO
		me.reset_physics_interpolation()


func _show_others(news: bool) -> void:
	if _snaps.is_empty():
		return
	# From our own ticks, not the newest update, so the motion runs on while updates are held up.
	var late := _late.duplicate()
	late.sort()
	var usual: float = late[int(late.size() * 0.9)] - late[0] + 3.0
	var goal: float = _seq - late[0] - clampf(usual, 10.0 if Net.crowded() else 6.0, LONGEST_WAIT)
	if _clock < 0.0 or absf(goal - _clock) > 60.0:
		_clock = goal
	else:
		_clock += 1.0 + clampf((goal - _clock) * 0.05, -0.3, 0.3)
	var a: Dictionary = _snaps[0]
	var b: Dictionary = _snaps[0]
	for s in _snaps:
		b = s
		if s.tick > _clock:
			break
		a = s
	var ahead := clampf(_clock - b.tick, 0.0, GUESS) / Engine.physics_ticks_per_second
	var k := clampf((_clock - a.tick) / maxf(1.0, b.tick - a.tick), 0.0, 1.0)
	for f in arena.fighters:
		if f == me:
			continue
		var from: Dictionary = a.fighters[f.id]
		var to: Dictionary = b.fighters[f.id]
		var seen := f.position + f.view_offset
		var revived: bool = from.alive and not f.alive
		_apply(f, from)
		var jumped: bool = from.pos.distance_to(to.pos) > 250.0
		f.position = from.pos if jumped else from.pos.lerp(to.pos, k)
		if ahead > 0.0:
			var on: Vector2 = to.vel * ahead
			for way in [on, Vector2(on.x, 0.0), Vector2(0.0, on.y)]:  # along a wall or floor if not through it
				if CryptMap.is_open(to.pos + way, 20.0):
					f.position = to.pos + way
					break
		f.view_offset *= 0.9
		if news and _guessed and f.alive and not revived and seen.distance_to(f.position) < 250.0:
			f.view_offset = seen - f.position  # a guess was a little off: glide, don't leap
		f.velocity = from.vel
		f.thrusting = from.thrusting
		f.grounded = from.grounded
		f.fuel = from.fuel
		f.intent.aim = Vector2.from_angle(lerp_angle(from.angle, to.angle, k))
		if revived:
			f.view_offset = Vector2.ZERO
			f.reset_physics_interpolation()
	_guessed = ahead > 0.0


func _apply(f: Fighter, st: Dictionary) -> void:
	if st.alive and f.alive and st.health < f.health - 0.5:
		f.since_hurt = 0.0
		f.hurt.emit(f, f.health - st.health)
	if st.alive and f.alive:
		if st.reload > 0.0 and f.reload_left <= 0.0:
			Sfx.play_at(Weapons.DEFS[st.slots[st.active].id].reload_sound, f.position)
		elif st.active != f.active and st.slots.size() == f.slots.size():
			Sfx.play_at("swap", f.position)
	f.health = st.health
	f.shield = st.shield
	f.reload_left = st.reload
	f.kills = st.kills
	f.deaths = st.deaths
	f.pots = st.pots
	f.slots = st.slots
	f.active = st.active
	f.alive = st.alive
	f.crouching = st.crouching
	f.visible = st.alive
	f.collision_layer = 2 if st.alive else 0
