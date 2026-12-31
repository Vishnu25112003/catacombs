class_name HostSync
extends Node
## Host only. Feeds guests' inputs to their fighters, one per tick, and sends
## the state of the whole match out 30 times a second.
## When a guest's inputs are held up on the way, its fighter carries on with the last one.
## Once the real ones arrive, that stretch is played again with them, so a guest is not pulled about.

const QUEUE_LIMIT := 12
const CUSHION := 4  # inputs kept waiting, so that small delays go unnoticed
const PATIENCE := 30  # ticks without a word before a fighter stops
const MAX_LAG := 15   # ticks a guest's shot may look back; more would hit people well behind cover
const GIVE_UP := 60   # and before what it was meant to do no longer matters

var arena: Match
var guests := {}  # peer id -> see add_guest
var _tick := 0
var _trail: Array[PackedVector2Array] = []  # where everyone was, newest last


func _ready() -> void:
	process_physics_priority = -10  # before any fighter moves


## quiet: ticks since the last message, or -1 before the first. owed: ticks played on a guess since the state in "sure". least: the fewest owed lately.
func add_guest(peer: int, f: Fighter) -> void:
	var still := PackedByteArray()
	still.resize(Wire.INTENT_BYTES)
	guests[peer] = {"fighter": f, "queue": [], "newest": 0, "ack": 0, "idle": 0, "ready": false,
		"last": still, "owed": 0, "least": 0, "sure": [], "quiet": -1}


func receive(peer: int, b: PackedByteArray) -> void:
	if not guests.has(peer) or b.size() < 9 or b[4] > 4 or b.size() != 9 + b[4] * Wire.INTENT_BYTES:
		return
	var g: Dictionary = guests[peer]
	g.quiet = 0
	var newest := b.decode_u32(0)
	if newest > g.newest and b.decode_u32(5) > 0:
		g.shown = b.decode_u32(5) - newest
	for i in b[4]:
		var seq: int = newest - b[4] + 1 + i
		if seq > g.newest:
			g.newest = seq
			g.queue.append([seq, b.slice(9 + i * Wire.INTENT_BYTES, 9 + (i + 1) * Wire.INTENT_BYTES)])
	if g.queue.size() > 120:  # more than any honest delay
		g.queue = g.queue.slice(-QUEUE_LIMIT)


func _physics_process(delta: float) -> void:
	if arena.over:
		return
	_tick += 1
	_trail.append(PackedVector2Array(arena.fighters.map(func(f): return f.position)))
	if _trail.size() > MAX_LAG + 1:
		_trail.pop_front()
	if _tick % (4 if Net.crowded() else 2) == 0 and not guests.is_empty():
		var acks := {}
		var guessed := {}
		for g in guests.values():
			acks[g.fighter.id] = g.ack
			guessed[g.fighter.id] = g.owed > 0
		Net.snapshot.rpc(Wire.pack_snapshot(_tick, arena.time_left, arena.fighters, arena.pickups, acks, guessed))
	for peer in guests.keys():
		var g: Dictionary = guests[peer]
		_feed(g, delta)
		g.quiet += int(g.quiet >= 0)
		if g.quiet * delta * 1000.0 > Net.PATIENCE_MS:
			Net.give_up(peer)


## How far back a guest saw the others when it did what it is doing now. 0 for anyone playing here.
func lag_of(f: Fighter) -> int:
	for g in guests.values():
		if g.fighter == f and g.has("shown"):
			return clampi(_tick - g.ack - g.shown, 0, MAX_LAG)
	return 0


func was(f: Fighter, lag: int) -> Vector2:
	var row := _trail[maxi(0, _trail.size() - 1 - lag)]
	return row[f.id] if f.id < row.size() else f.position


## Nothing heard for a while: they may be back already, on a new connection.
func silent(peer: int) -> bool:
	return guests.has(peer) and guests[peer].idle >= GIVE_UP


func _feed(g: Dictionary, delta: float) -> void:
	var f: Fighter = g.fighter
	f.view_offset *= 0.85
	if not g.ready:
		if g.queue.size() < CUSHION:
			return
		g.ready = true
	if not f.alive:
		g.owed = 0
	var pressed := 0  # buttons in inputs whose tick has passed still count
	if g.owed > 0 and not g.queue.is_empty():
		pressed = _replay(g, delta)
	while g.queue.size() > QUEUE_LIMIT:
		pressed |= _next(g)
	if g.owed == 0 and not g.queue.is_empty():
		_next(g)
	else:
		g.idle += 1
		if g.idle == PATIENCE:
			var still := Intent.new()
			still.aim = f.intent.aim
			g.last = Wire.pack_intent(still)
		elif g.idle == GIVE_UP:
			g.owed = 0
			g.ready = false
			return
		if f.alive:
			if g.owed == 0:
				g.sure = _state(f)
			g.owed += 1
	g.least = mini(g.least, g.owed)
	if _tick % 60 == 0:
		if g.least > 0:  # always behind: take the guess as it is, and so wait a little longer from now on
			g.owed = 0
		g.least = g.owed
	var now: PackedByteArray = g.last.duplicate()
	now[4] |= pressed
	Wire.read_intent(now, 0, f.intent)


## Takes the next input and returns its buttons.
func _next(g: Dictionary) -> int:
	var next: Array = g.queue.pop_front()
	g.ack = next[0]
	g.last = next[1]
	g.idle = 0
	return g.last[4]


func _replay(g: Dictionary, delta: float) -> int:
	var f: Fighter = g.fighter
	var seen := f.position + f.view_offset
	f.position = g.sure[0]
	f.velocity = g.sure[1] + f.shoved
	f.fuel = g.sure[2]
	f.grounded = g.sure[3]
	f.dash = g.sure[4]
	var pressed := 0
	while g.owed > 0 and not g.queue.is_empty():
		pressed |= _next(g)
		Wire.read_intent(g.last, 0, f.intent)
		f.step_move(delta)
		g.owed -= 1
	g.sure = _state(f)
	for i in g.owed:
		f.step_move(delta)
	f.view_offset = seen - f.position
	if f.view_offset.length() > 140.0:
		f.view_offset = Vector2.ZERO
		f.reset_physics_interpolation()
	return pressed


func _state(f: Fighter) -> Array:
	f.shoved = Vector2.ZERO
	return [f.position, f.velocity, f.fuel, f.grounded, f.dash]
