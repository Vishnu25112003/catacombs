extends Node
## Bots play a whole match headless; fails if nobody fights, someone leaves the
## map, a spawn or pickup is unreachable, or the match never ends.

var m: Match
var trail := {}
var ticks := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(3)
	Config.opponents = 7
	Config.rules = Rules.normal()
	Config.rules.minutes = 3
	for a in OS.get_cmdline_user_args():  # such as gravity=0
		var part := a.split("=")
		Config.rules[part[0]] = int(part[1]) if part[1].is_valid_int() else part[1]
	assert(Config.rules == Rules.clean(Config.rules))
	Match.autoplay = true
	Engine.time_scale = 6.0
	Engine.physics_ticks_per_second = 360
	Engine.max_physics_steps_per_frame = 60
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	var bad := 0
	for s in CryptMap.SPAWNS:
		for p in CryptMap.PICKUPS:
			if m.map.route(s, p.pos).is_empty():
				bad += 1
				print("NO ROUTE ", s, " -> ", p)
		if not CryptMap.is_open(s, 20.0):
			bad += 1
			print("SPAWN IN STONE ", s)
	if bad:
		get_tree().quit(1)


func _physics_process(_d: float) -> void:
	ticks += 1
	for f in m.fighters:
		if not Rect2(Vector2.ZERO, CryptMap.SIZE).has_point(f.position):
			print("ESCAPED ", f.display_name, f.position)
			get_tree().quit(1)
		if ticks % 60 == 0:
			var c := Vector2i(f.position / 400.0)
			trail[c] = trail.get(c, 0) + 1
	if m.over:
		var total := 0
		for f in m.ranking():
			total += f.kills
			print("%s kills=%d deaths=%d" % [f.display_name, f.kills, f.deaths])
		print(Rules.summary(Config.rules))
		print("total=%d zones_visited=%d of 45" % [total, trail.size()])
		get_tree().quit(0 if total >= 10 else 1)
	elif ticks > 60 * 400:
		print("TIMED OUT")
		get_tree().quit(1)
