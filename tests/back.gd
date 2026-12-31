extends Node
## A guest's phone stops the game for a while (tests/back.sh does it with signals), as for a call.
## Roles: host | guest | again (the guest, whose game crashed and was opened anew). A short stop keeps the place; after a long one the guest rejoins with its score.

var fails := 0
var told := ""


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var role := OS.get_cmdline_user_args()[0]
	Match.autoplay = true
	Config.player_name = "guest" if role == "again" else role
	Config.rules = Rules.clean({"minutes": 5})
	Net.closed.connect(func(r): told = r)
	get_tree().set_deferred("current_scene", null)
	await get_tree().process_frame
	await get_tree().process_frame
	if role == "host":
		await _host()
	elif role == "again":
		await _again()
	else:
		await _guest()
	print("%s done, %d failed" % [role, fails])
	get_tree().quit(1 if fails else 0)


func _host() -> void:
	_check("opens a room", Net.host())
	await _until(func(): return Net.roster.size() == 2, 20.0)
	Net.start_match()
	await _until(func(): return Net.arena != null, 5.0)
	var guest: Fighter = Net.arena.fighters[1]
	await _until(func(): return guest.gone, 80.0)
	guest.kills = 7
	_check("a long silence gives up the place", guest.gone)
	await _until(func(): return not guest.gone, 40.0)
	_check("the guest is back in its own place", not guest.gone and Net.arena.fighters.size() == 2)
	var old: int = Net.lineup[1].peer
	await _until(func(): return Net.lineup[1].peer not in [0, old], 30.0)
	_check("and again after a crash, though its old connection has not timed out", Net.lineup.size() == 2 and Net.roster.size() == 2)
	await get_tree().create_timer(4.0).timeout
	Net.leave()
	await get_tree().create_timer(0.5).timeout


func _guest() -> void:
	await get_tree().create_timer(1.0).timeout
	Net.join("127.0.0.1")
	await _until(func(): return Net.arena != null, 20.0)
	await get_tree().create_timer(2.0).timeout
	print("READY")
	var began := Time.get_ticks_msec()
	var last := began
	while Time.get_ticks_msec() - last < 5000:  # notices the stop as a jump in time
		await get_tree().process_frame
		if Time.get_ticks_msec() - last > 5000:
			break
		last = Time.get_ticks_msec()
	var seen: int = Net.arena.replica.snapshots_seen
	await get_tree().create_timer(3.0).timeout
	_check("still in the match after a short stop", Net.online() and Net.arena != null and Net.arena.replica.snapshots_seen > seen + 40)
	print("AGAIN")
	await _until(func(): return told != "", 90.0)
	_check("a lost connection is called that (%s)" % told, told == Net.LOST)
	_check("and can be joined again", Net.back.is_valid() and Net.rejoin())
	told = ""
	await _until(func(): return Net.arena != null, 15.0)
	await get_tree().create_timer(1.5).timeout
	_check("back in the match with the score kept", Net.arena != null and Net.arena.me.kills >= 7)
	print("CRASH")
	await get_tree().create_timer(20.0).timeout


func _again() -> void:
	await get_tree().create_timer(1.0).timeout
	Net.join("127.0.0.1")
	await _until(func(): return Net.arena != null, 15.0)
	await get_tree().create_timer(1.5).timeout
	_check("score kept after a crash", Net.arena != null and Net.arena.me.kills >= 7)
	await _until(func(): return told != "", 15.0)
	_check("the host ending it is called that (%s)" % told, told == Net.ENDED and not Net.back.is_valid())


func _check(what: String, good: bool) -> void:
	print("ok   " if good else "FAIL ", what)
	fails += int(not good)


func _until(done: Callable, limit: float) -> void:
	var end := Time.get_ticks_msec() + limit * 1000.0
	while not done.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
