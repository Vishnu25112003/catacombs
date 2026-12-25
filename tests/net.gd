extends Node
## Several real processes play one match, over UDP or through the online relay.
## Roles: host | guest <where> | quitter <where> (leaves midway) | late <where> (joins mid-match)
##   | wrong <where> (types a code nobody has). <where> is a UDP port, or a relay address:
##   the host then writes its room code to the file named last, and the others read it there.

const LENGTH := 22.0

var role := ""
var fails := 0
var _reason := ""
var _code_file := ""


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	role = args[0]
	if args.size() > 2:
		Net.relay = args[1]
		_code_file = args[2]
	Match.autoplay = true
	Config.player_name = role
	Config.rules = Rules.normal()
	Net.closed.connect(func(r): _reason = r)
	# Outlive the scene changes that Net makes.
	get_tree().set_deferred("current_scene", null)
	await get_tree().process_frame
	await get_tree().process_frame
	match role:
		"host": await _host()
		"late": await _late()
		"wrong": await _wrong()
		_: await _guest(args[1])
	Net.leave()
	print("%s done, %d failed" % [role, fails])
	await _wait(0.3)
	get_tree().quit(1 if fails else 0)


func _host() -> void:
	if _code_file == "":
		_check("opens a room", Net.host())
	else:
		_check("starts an online room", Net.host_online())
		await _until(func(): return Net.code != "", 20.0)
		_check("gets a room code", Net.code.length() == Net.CODE_LENGTH)
		FileAccess.open(_code_file, FileAccess.WRITE).store_string(Net.code)
	await _until(func(): return Net.roster.size() == 4, 22.0)
	_check("three friends joined", Net.roster.size() == 4)
	_check("same names are told apart", Net.roster.filter(func(p): return p.name.begins_with("guest")).map(func(p): return p.name).size() == 2 \
		and Net.roster[1].name != Net.roster[2].name)
	Net.set_rules({"players": 2, "gravity": 50, "boost": 200, "weapon": "scatter", "special": "nonsense"})
	_check("a smaller room keeps everyone in it", Net.rules.players == 4)
	_check("unknown rules become normal", Net.rules.special == "none")
	var chosen := Net.rules.duplicate()
	chosen.players = Rules.UNLIMITED
	Net.set_rules(chosen)
	Net.start_match()
	await _until(func(): return Net.arena != null, 5.0)
	var m: Match = Net.arena
	m.time_left = LENGTH
	var falls := [0]
	var hits := [0, 0]  # hits, and shots by guests
	for f in m.fighters:
		f.died.connect(func(_a = null, _b = null, _c = null): falls[0] += 1)
		f.hurt.connect(func(_who, _much): hits[0] += 1)
		if f != m.me:
			f.shot_fired.connect(func(_a, _b, _c, _d): hits[1] += 1)
	_check("only people are in the match", m.fighters.size() == 4 and Net.lineup.all(func(p): return p.peer != 0))
	await _until(func(): return m.fighters.any(func(f): return f.gone), LENGTH)
	_check("the friend who left is out, and no bot takes over", m.fighters.any(func(f): return f.gone and f.display_name == "quitter" and not f.alive) \
		and m.fighters.filter(func(f): return f.get_children().any(func(c): return c is BotBrain)).size() == 1)  # our own, by autoplay
	await _until(func(): return m.over, LENGTH + 8.0)
	_check("match ended", m.over)
	_check("the latecomer got a new place", m.fighters.size() == 5 and m.fighters.any(func(f): return f.display_name == "late"))
	_check("people fought (%d deaths, %d hits, guests fired %d times)" % [falls[0], hits[0], hits[1]], hits[0] >= 1 and hits[1] >= 3)
	print("RESULT ", m.fighters.map(func(f): return [f.kills, f.deaths]))
	await _wait(2.0)


## Types the code the way a person might: small letters and a dash.
func _join_by_code() -> void:
	await _until(func(): return FileAccess.get_file_as_string(_code_file).length() == Net.CODE_LENGTH, 22.0)
	var typed := FileAccess.get_file_as_string(_code_file).to_lower()
	_check("takes the code", Net.join_online(typed.insert(3, "-")))


func _guest(where: String) -> void:
	if _code_file != "":
		await _join_by_code()
	elif int(where) == Net.PORT:
		Net.start_finding()
		await _until(func(): return not Net.games.is_empty(), 8.0)
		_check("finds the game by itself", not Net.games.is_empty())
		Net.join(Net.games.keys()[0] if not Net.games.is_empty() else "127.0.0.1")
	else:
		await _wait(1.0)
		Net.join("127.0.0.1", int(where))
	await _until(func(): return Net.arena != null, 40.0)
	_check("enters the match", Net.arena != null)
	if _reason != "":
		print("told: ", _reason)
	if Net.arena == null:
		return
	var m: Match = Net.arena
	_check("plays by the host's rules", m.rules.gravity == 50 and m.me.rules.boost == 200 and m.me.slots[0].id == "scatter")
	if role == "quitter":
		await _wait(6.0)
		return
	var travelled := {}
	var last := {}
	var worst := 0
	var stale := 0
	var began := Time.get_ticks_msec()
	var seen := 0
	var shown := {}   # what the player sees: ticks a moving fighter stood still, and leaps
	var ticks := 0
	var stuck := 0
	var leaps := 0
	var my_leaps := 0
	while not m.over and Time.get_ticks_msec() - began < (LENGTH + 8.0) * 1000.0:
		await get_tree().physics_frame
		stale = stale + 1 if m.replica.snapshots_seen == seen else 0
		seen = m.replica.snapshots_seen
		if seen > 5:
			worst = maxi(worst, stale)
		for f in m.fighters:
			if last.has(f):
				travelled[f] = travelled.get(f, 0.0) + minf(60.0, f.position.distance_to(last[f]))
			last[f] = f.position
			var at: Vector2 = f.position + f.view_offset
			if shown.has(f) and f.alive:
				var step := at.distance_to(shown[f])
				if f == m.me:
					my_leaps += int(step > 40.0 and step < 250.0)
				elif f.velocity.length() > 150.0:
					ticks += 1
					stuck += int(step < 0.5)
					leaps += int(step > 40.0 and step < 250.0)
			if f.alive:
				shown[f] = at
			else:
				shown.erase(f)
	print("%s: others stood still %.1f%% of the time they moved, leapt %d times; we leapt %d times" % [role, 100.0 * stuck / maxf(1.0, ticks), leaps, my_leaps])
	_check("others keep moving through a bad signal", stuck < 0.1 * ticks)
	_check("we are not thrown about", my_leaps <= 2)
	var r := m.replica
	var mean := r.corrections / maxf(1.0, r.correction_count)
	print("%s:%s snapshots=%d longest_gap=%d ticks mean_correction=%.1f px" % [role, where, seen, worst, mean])
	_check("match ended here too", m.over)
	_check("a full snapshot reads back", not Wire.read_snapshot(Wire.pack_snapshot(1, 1.0, m.fighters, m.pickups, {})).is_empty())
	_check("updates kept coming", seen > (15 if Net.crowded() else 25) * LENGTH * 0.8)
	_check("everyone is seen moving", m.fighters.all(func(f): return f.gone or travelled.get(f, 0.0) > 300.0))
	_check("own movement needs little correction", mean < (32.0 if Net.crowded() else 16.0))  # half the updates, so twice the drift in each
	print("RESULT ", m.fighters.map(func(f): return [f.kills, f.deaths]))


func _late() -> void:
	await _wait(13.0)
	if _code_file != "":
		await _join_by_code()
	else:
		Net.join("127.0.0.1")
	await _until(func(): return Net.arena != null, 15.0)
	_check("a latecomer gets into the running match", Net.arena != null)
	if Net.arena == null:
		return
	var m: Match = Net.arena
	await _wait(2.0)
	_check("with the time that is left", m.time_left < LENGTH - 1.0)
	_check("and plays in it", m.me.display_name == "late" and m.replica.snapshots_seen > 25)
	await _until(func(): return m.over, LENGTH + 8.0)
	_check("to the end", m.over)
	print("RESULT ", m.fighters.map(func(f): return [f.kills, f.deaths]))


func _wrong() -> void:
	_check("half a code is refused", not Net.join_online("K7M"))
	_check("letters no code uses are refused", not Net.join_online("K7M0I"))
	Net.join_online("22222")
	await _until(func(): return _reason != "", 21.0)
	_check("a wrong code is explained", _reason.contains("No room has that code"))
	Net.relay = "ws://127.0.0.1:9"
	_reason = ""
	Net.host_online()
	await _until(func(): return _reason != "", 14.0)
	_check("no internet is explained", _reason.contains("internet"))


func _check(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", role, ": ", what)
	fails += int(not good)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _until(done: Callable, limit: float) -> void:
	var end := Time.get_ticks_msec() + limit * 1000.0
	while not done.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
