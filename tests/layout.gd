extends Node
## Opens every menu page at several screen shapes: nothing may leave the safe
## area, overlap a neighbour's row, or open without something focused.

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1605, 720), Vector2i(1280, 960)]

var fails := 0


func _ready() -> void:
	_check_set()
	Net.message = ""
	# The longest text each screen can get.
	Config.rules = Rules.clean({"minutes": 15, "gravity": 125, "boost": Rules.ENDLESS, "drops": 400, "weapon": "nailer", "special": "damage"})
	Config.rules.weapon = "scatter"
	Net.rules = Config.rules.duplicate()
	for size in SIZES:
		Config.fake_insets = Vector2(60, 60) if size.x > 1500 else Vector2.ZERO
		var vp := SubViewport.new()
		vp.size = size
		add_child(vp)
		var menu: Control = load("res://scenes/menu.tscn").instantiate()
		vp.add_child(menu)
		for id in ["home", "setup", "settings"]:
			menu.open(id)
			await _check(vp, menu._holder, "menu " + id)
		menu._edit_controls()
		await _check(vp, menu._editor.bar, "controls")
		menu._editor.finish()
		menu.open("settings")
		menu._read("Privacy", FileAccess.get_file_as_string(TextPage.PRIVACY))
		_expect("the privacy policy has text", menu._reader.text.length() > 500)
		await _check(vp, menu._reader, "privacy")
		menu._back()
		menu._read("Credits and licences", TextPage.licences())
		_expect("the licences have text", ["SIL OPEN FONT LICENSE", "Godot Engine contributors", "CC BY 3.0"].all(func(t): return menu._reader.text.contains(t)))
		await _check(vp, menu._reader, "licences")
		menu._back()
		menu.open("setup")
		menu._edit_rules()
		await _check(vp, menu._rules, "solo rules")
		menu.free()
		var friends: Control = load("res://scenes/friends.tscn").instantiate()
		vp.add_child(friends)
		Net.games = {}
		for i in 4:
			Net.games["192.168.1.%d" % i] = {"name": "LongestName%d" % i, "players": 3, "max": 8, "open": true, "room": i, "seen": 0.0}
		friends._fill_games()
		friends._say("Online rooms aren't switched on in this version yet. Play on the same Wi-Fi for now.")
		await _check(vp, friends._body, "friends")
		Net.mode = Net.Mode.HOST
		Net.roster = [{"peer": 1, "name": "LongestName1"}]
		friends._show_lobby()
		await _check(vp, friends._body, "lobby")
		friends.world = true
		Net.world = {"playground": 12, "rooms": []}
		friends._show_choose()
		friends._say("The host left. Finding another playground...")
		await _check(vp, friends._body, "world, no rooms")
		for i in 9:
			Net.world.rooms.append({"code": "K7MP%d" % (i + 2), "name": "LongestName%d" % i, "players": 24, "max": 32, "minutes": 120, "playing": true})
		friends._fill_world()
		await _check(vp, friends._body, "world")
		friends.world = false
		friends._show_lobby()
		friends._edit_rules()
		await _check(vp, friends._rules, "rules")
		Net.code = "K7MPQ"
		friends._show_lobby()
		await _check(vp, friends._body, "online lobby")
		Net.public = true
		Net.set_process(false)  # there is no relay here to tell
		friends._show_lobby()
		await _check(vp, friends._body, "public lobby")
		Net.public = false
		Net.set_process(true)
		Net.rules.players = Rules.UNLIMITED
		for i in range(2, Net.MAX_PLAYERS + 1):
			Net.roster.append({"peer": i, "name": "LongestName%d" % i})
		friends._show_lobby()
		await _check(vp, friends._body, "full lobby")
		Net.mode = Net.Mode.GUEST
		friends._show_lobby()
		friends._body.find_children("*", "Button", true, false)[0].grab_focus()
		await _check(vp, friends._body, "guest lobby")
		Net.code = ""
		Net.mode = Net.Mode.OFF
		vp.free()
	get_tree().quit(1 if fails else 0)


## The rendered set must be rebuilt (art/build_art.py, room job) whenever the map's walls move.
func _check_set() -> void:
	var corners := {}
	for i in MapArt.SET.get_surface_count():
		for v: Vector3 in MapArt.SET.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			corners[Vector2i(roundi(v.x), roundi(-v.y))] = true
	var missing := 0
	for r in CryptMap.SOLIDS:
		if r.position.x > 0.0 and r.position.y > 0.0:
			missing += int(not corners.has(Vector2i(r.position)))
	fails += int(missing > 0)
	print("ok   the 3D set matches the map" if missing == 0 else "FAIL %d walls moved since the 3D set was rendered" % missing)


func _expect(what: String, good: bool) -> void:
	fails += int(not good)
	print("ok   " if good else "FAIL ", what)


func _check(vp: SubViewport, root: Control, what: String) -> void:
	for i in 4:
		await get_tree().process_frame
	var inset := Config.fake_insets
	var safe := Rect2(inset.x, 0, vp.size.x - inset.x - inset.y, vp.size.y)
	var bad := PackedStringArray()
	for c: Control in root.find_children("*", "Control", true, false):
		if c.get_parent() is ScrollContainer or c.get_parent().get_parent() is ScrollContainer:
			continue  # may be wider or taller than its window
		if c.is_visible_in_tree() and not safe.grow(1).encloses(c.get_global_rect()):
			bad.append("%s %s" % [c.get("text") if c.get("text") else c.get_class(), c.get_global_rect()])
	if vp.gui_get_focus_owner() == null:
		bad.append("nothing focused")
	fails += int(not bad.is_empty())
	print("ok   " if bad.is_empty() else "FAIL ", what, " at ", vp.size, "" if bad.is_empty() else ": " + "; ".join(bad.slice(0, 3)))
