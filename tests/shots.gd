extends Node
## Saves screenshots. Usage: godot res://tests/shots.tscn -- <output dir>

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Config.rules = Rules.normal()
	var out := OS.get_cmdline_user_args()[0]
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	await _snap(out + "/menu.png", 0.6)
	for id in ["setup", "settings", "keys"]:
		menu.open(id)
		await _snap(out + "/%s.png" % id, 0.4)
	menu._read("Privacy", FileAccess.get_file_as_string(TextPage.PRIVACY))
	await _snap(out + "/privacy.png", 0.4)
	menu._back()
	menu._read("Credits and licences", TextPage.licences())
	await _snap(out + "/licences.png", 0.6)
	menu._back()
	menu._edit_controls()
	await _snap(out + "/controls.png", 0.3)
	menu._editor.finish()
	menu.open("setup")
	menu._edit_rules()
	await _snap(out + "/rules_solo.png", 0.4)
	menu.queue_free()
	Net.message = ""
	var friends: Node = load("res://scenes/friends.tscn").instantiate()
	add_child(friends)
	Net.games = {"192.168.1.20": {"name": "Asha", "players": 3, "max": 8, "open": true, "room": 1, "seen": 0.0},
		"192.168.1.21": {"name": "Asha", "players": 1, "max": 4, "open": true, "room": 2, "seen": 0.0}}
	friends._fill_games()
	await _snap(out + "/friends.png", 0.4)
	friends.world = true
	Net.world = {"playground": 7, "rooms": [
		{"code": "K7MP2", "name": "Ember 41", "players": 3, "max": 8, "minutes": 10, "playing": true},
		{"code": "K7MP3", "name": "Moth 73", "players": 5, "max": 0, "minutes": 0, "playing": true},
		{"code": "K7MP4", "name": "Sconce 18", "players": 1, "max": 16, "minutes": 30, "playing": false}]}
	friends._show_choose()
	Net.stop_browsing()
	await _snap(out + "/world.png", 0.4)
	friends.world = false
	Net.mode = Net.Mode.HOST
	Net.roster = [{"peer": 1, "name": "Nika"}, {"peer": 2, "name": "Asha"}, {"peer": 3, "name": "Wanderer 2"}]
	friends._show_lobby()
	Net.rules = (Rules.clean({"gravity": 25, "boost": Rules.ENDLESS, "weapon": "taper", "players": 6}))
	await _snap(out + "/lobby.png", 0.4)
	friends._edit_rules()
	await _snap(out + "/rules.png", 0.4)
	friends._rules.finish()
	for i in range(4, 24):
		Net.roster.append({"peer": i, "name": "Friend %d" % i})
	Net.rules.players = Rules.UNLIMITED
	friends._refresh()
	await _snap(out + "/lobby_crowd.png", 0.4)
	Net.code = "K7MPQ"
	friends._show_lobby()
	await _snap(out + "/lobby_online.png", 0.4)
	Net.code = ""
	Net.mode = Net.Mode.OFF
	friends.queue_free()
	Match.autoplay = true
	var m: Match = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _snap(out + "/play1.png", 5.0)
	m.touch.in_use = true
	m.time_left = INF
	await _snap(out + "/play2.png", 5.0)
	for f: Fighter in m.fighters:  # everyone still, side by side: standing, crouching and hurt
		f.process_mode = Node.PROCESS_MODE_PAUSABLE
		for c in f.get_children():
			if c is BotBrain:
				c.set_physics_process(false)
		f.respawn(Vector2(420 + f.id * 130, 1040))
		f.shield = 0.0
		f.intent.move = Vector2(0, 1 if f.id in [0, 2, 4] else 0)
		f.intent.fire = false
	m._waiting.clear()
	await get_tree().create_timer(0.9).timeout
	for f: Fighter in m.fighters:
		if f.id < 4:
			f.take_damage(36.0, null, "nailer")
	await _snap(out + "/health.png", 0.2)
	for level in [2, 4, 7]:
		m.me.zoom = level
		await _snap(out + "/zoom%d.png" % level, 1.0)
	m.me.zoom = 1
	await get_tree().create_timer(1.0).timeout
	await _film(m, out + "/motion.png")
	await _swing(m, out + "/swing.png")
	for by in [1, 0]:  # killed by someone, then by our own firepot
		m.me.respawn(Vector2(520, 1040))
		m._waiting.clear()
		m.me.shield = 0.0
		m.me.take_damage(500.0, m.fighters[by], ["pot", "snuffer"][by])
		await _snap(out + "/death%d.png" % by, 0.3)
	m._pause()
	await _snap(out + "/pause.png", 0.3)
	m._edit_controls()
	await _snap(out + "/pause_controls.png", 0.3)
	m._resume()
	get_window().size = Vector2i(1560, 720)
	await _snap(out + "/wide.png", 0.5)
	get_window().size = Vector2i(1280, 720)
	m._camera.limit_left = -10000
	m._camera.zoom = Vector2.ONE * 0.35
	m.set_physics_process(false)
	m._camera.position = CryptMap.SIZE * 0.5
	m.hud.visible = false
	m.touch.visible = false
	await _snap(out + "/map.png", 0.3)
	m.hud.visible = true
	m._finish()
	await _snap(out + "/end.png", 0.3)
	m.free()
	get_tree().paused = false
	Config.opponents = 23
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await _snap(out + "/play_crowd.png", 3.0)
	m._finish()
	await _snap(out + "/end_crowd.png", 0.3)
	get_tree().quit()


## Frame by frame: a run, a jump, its landing, then a fighter shot down in mid-run.
func _film(m: Match, path: String) -> void:
	var me := m.fighters[0]
	var other := m.fighters[1]
	for f: Fighter in m.fighters:
		f.intent.move = Vector2.ZERO
		if f != me and f != other:
			f.respawn(Vector2(3300, 1500))
	me.respawn(Vector2(420, 1040))
	other.respawn(Vector2(620, 1040))
	m._waiting.clear()
	await get_tree().create_timer(0.5).timeout
	other.shield = 0.0
	var frames: Array[Image] = []
	for i in 48:
		me.intent.move = Vector2(1.0 if i < 26 else 0.0, -1.0 if i in range(10, 16) else 0.0)
		me.intent.aim = Vector2.RIGHT
		if i == 24:
			other.take_damage(500.0, me, "nailer", Vector2(260, 0))
		for k in 2:
			await get_tree().physics_frame
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			var who: Fighter = me if i < 24 else other
			var at := Vector2i(who.get_global_transform_with_canvas().origin)
			if i >= 24:
				for b in m._shots.get_children():
					if b is Fallen:
						at = Vector2i(b.get_global_transform_with_canvas().origin)
			frames.append(shot.get_region(Rect2i(at - Vector2i(105, 130), Vector2i(210, 210))))
	var sheet := Image.create(210 * 8, 210 * 3, false, Image.FORMAT_RGB8)
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(0, 0, 210, 210), Vector2i(i % 8, i / 8) * 210)
	sheet.save_png(path)


## Frame by frame: the snuffer to the right, then to the left.
func _swing(m: Match, path: String) -> void:
	var me := m.fighters[0]
	var other := m.fighters[1]
	var sheet := Image.create(260 * 6, 210 * 2, false, Image.FORMAT_RGB8)
	for row in 2:
		var way := 1.0 if row == 0 else -1.0
		me.respawn(Vector2(520, 1040))
		other.respawn(Vector2(520 + 62 * way, 1040))
		me.intent.move = Vector2.ZERO
		me.intent.aim = Vector2(way, 0)
		m._waiting.clear()
		await get_tree().create_timer(0.6).timeout
		other.shield = 0.0
		me.intent.bash = true
		for i in 6:
			await get_tree().physics_frame
			me.intent.bash = i == 0  # held for one step
			await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			var at := Vector2i(me.get_global_transform_with_canvas().origin)
			sheet.blit_rect(shot, Rect2i(at - Vector2i(130, 130), Vector2i(260, 210)), Vector2i(i * 260, row * 210))
			await get_tree().physics_frame
			await get_tree().physics_frame
	sheet.save_png(path)


func _snap(path: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
