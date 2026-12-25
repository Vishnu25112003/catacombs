extends Node
## A full room. Roles: host <relay or lan> <code file> | guests <relay or lan> <code file>.
## The guests are one process holding all but two of the players; tests/net.gd plays the last one.

const LENGTH := 22.0

var fails := 0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	Config.rules = Rules.clean({"gravity": 50, "boost": 200, "weapon": "scatter"})
	Match.autoplay = true
	get_tree().set_deferred("current_scene", null)
	await get_tree().process_frame
	await get_tree().process_frame
	if args[0] == "host":
		await _host(args[1], args[2])
	else:
		await _guests(args[1], args[2])
	get_tree().quit(1 if fails else 0)


func _host(where: String, code_file: String) -> void:
	if where == "lan":
		_check("opens a room", Net.host())
	else:
		Net.relay = where
		Net.host_online()
		await _until(func(): return Net.code != "", 10.0)
		FileAccess.open(code_file, FileAccess.WRITE).store_string(Net.code)
	await _until(func(): return Net.roster.size() == Net.MAX_PLAYERS, 25.0)
	_check("%d players are in the room" % Net.roster.size(), Net.roster.size() == Net.MAX_PLAYERS)
	Net.start_match()
	await _until(func(): return Net.arena != null, 5.0)
	var m: Match = Net.arena
	m.time_left = LENGTH
	var work := PackedFloat64Array()
	var began := Time.get_ticks_msec()
	while not m.over and Time.get_ticks_msec() - began < (LENGTH + 10.0) * 1000.0:
		await get_tree().physics_frame
		work.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	work.sort()
	print("host physics: middle %.1f ms, worst 5%% %.1f ms, %d ticks" % [work[work.size() / 2], work[int(work.size() * 0.95)], work.size()])
	_check("match ended on time", m.over and Time.get_ticks_msec() - began < (LENGTH + 3.0) * 1000.0)
	_check("nobody dropped out", not m.fighters.any(func(f): return f.gone))
	print("RESULT ", m.fighters.map(func(f): return [f.kills, f.deaths]))
	await _wait(3.0)
	Net.leave()


func _guests(where: String, code_file: String) -> void:
	var code := ""
	if where != "lan":
		await _until(func(): return FileAccess.get_file_as_string(code_file).length() == Net.CODE_LENGTH, 15.0)
		code = FileAccess.get_file_as_string(code_file)
	var all: Array[Node] = []
	for i in Net.MAX_PLAYERS - 2:
		var home := Node.new()
		home.name = "G%d" % i
		get_tree().root.add_child(home)
		get_tree().set_multiplayer(SceneMultiplayer.new(), home.get_path())
		var g: Node = load("res://tests/crowd_guest.gd").new()
		g.name = "Net"
		home.add_child(g)
		all.append(g)
		if where == "lan":
			g.join("127.0.0.1")
		else:
			g.relay = where
			g.join_online(code)
		await _wait(0.05)
	await _until(func(): return all.all(func(g): return g.ended), LENGTH + 40.0)
	var counts := all.map(func(g): return g.seen)
	print("updates per guest: fewest %d, most %d" % [counts.min(), counts.max()])
	_check("every guest saw the end", all.all(func(g): return g.ended))
	_check("updates reached everyone", counts.min() > 15 * LENGTH * 0.8)


func _check(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", "crowd: ", what)
	fails += int(not good)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _until(done: Callable, limit: float) -> void:
	var end := Time.get_ticks_msec() + limit * 1000.0
	while not done.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
