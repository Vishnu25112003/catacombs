extends Node
## Strangers meet through the relay. Roles: host (opens a public room and starts) | random (finds it in the
## list and drops in) | first (opens the playground, later leaves it) | drop <n> (nth to drop into the playground).
## Then the relay address.

var role := ""
var fails := 0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	role = args[0]
	Net.relay = args[1]
	Match.autoplay = true
	Config.player_name = role + (args[2] if args.size() > 2 else "")
	Config.rules = Rules.clean({"minutes": Rules.LIMITLESS})
	get_tree().set_deferred("current_scene", null)
	await get_tree().process_frame
	await get_tree().process_frame
	match role:
		"host": await _host()
		"random": await _random()
		_: await _playground(int(args[2]) if args.size() > 2 else 0)
	Net.leave()
	await _wait(0.3)
	get_tree().quit(1 if fails else 0)


func _host() -> void:
	Net.host_online(true)
	await _until(func(): return Net.code != "", 10.0)
	_check("a public match can start with nobody else", Net.can_start())
	Net.start_match()
	await _until(func(): return Net.arena != null and Net.arena.fighters.size() == 2, 20.0)
	_check("a stranger joined the running match", Net.arena.fighters.size() == 2)
	_check("typed names stay private", Net.arena.fighters.all(func(f): return Net.is_alias(f.display_name)))
	await _wait(5.0)
	Net.leave()
	await _wait(1.5)
	Net.start_browsing()
	await Net.world_changed
	_check("a closed room leaves the list", Net.world.rooms.is_empty() and not Net.world.has("failed"))


func _random() -> void:
	Net.start_browsing()
	await _until(func(): return Net.world.rooms.any(func(r): return r.playing), 20.0)
	_check("the public room is listed", Net.world.rooms.size() == 1 and Net.is_alias(Net.world.rooms[0].name) and Net.world.rooms[0].minutes == 0)
	if Net.world.rooms.is_empty():
		return
	Net.join_online(Net.world.rooms.pick_random().code, true)
	await _until(func(): return Net.arena != null, 10.0)
	await _wait(2.0)
	_check("a random room can be played at once", Net.arena != null and Net.arena.time_left == INF and Net.arena.replica.snapshots_seen > 25)


func _playground(nth: int) -> void:
	await _wait(nth * 1.5)
	Net.play_now()
	await _until(func(): return Net.arena != null, 10.0)
	_check("%s is in the playground" % Config.player_name, Net.arena != null)
	if Net.arena == null:
		return
	if role == "first":
		_check("and opened it", Net.hosting())
	var was := Net.code
	if role == "first":
		_check("without bots", Net.lineup.all(func(p): return p.peer != 0))
	await _until(func(): return Net.arena.fighters.size() == 5, 14.0)
	await _wait(1.5)
	_check("all five are in it", Net.arena.fighters.size() == 5 and Net.lineup.all(func(p): return p.peer != 0 and Net.is_alias(p.name)))
	print("SEATS ", Net.arena.fighters.map(func(f): return f.display_name))
	if role == "first":
		await _wait(3.0)
		return
	var seen: int = Net.arena.replica.snapshots_seen
	await _wait(1.0)
	_check("updates carry on after others join", Net.arena != null and Net.arena.replica.snapshots_seen > seen + 15)
	await _until(func(): return Net.code != was and Net.arena != null, 25.0)
	await _until(func(): return Net.roster.size() == 4, 12.0)
	_check("when the host leaves, everyone meets in a new one", Net.code != was and Net.roster.size() == 4)
	print("MOVED ", Net.code)
	await _wait(3.0)


func _check(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", "world, ", role, ": ", what)
	fails += int(not good)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _until(done: Callable, limit: float) -> void:
	var end := Time.get_ticks_msec() + limit * 1000.0
	while not done.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
