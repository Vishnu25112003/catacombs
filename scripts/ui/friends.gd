extends Control
## Create or join a room, then wait in the lobby. Opens on one of two pages: friends (the same Wi-Fi,
## or online by code) or the world (the playground and the public rooms).

static var world := false

var _body: Control
var _random: Button
var _crowd: Label
var _list: VBoxContainer
var _note: Label
var _status: Label
var _start: Button
var _custom: Button
var _in_lobby := false
var _rules: RulesPage
var _summary: Label


func _ready() -> void:
	theme = Look.theme()
	Sfx.music("menu")
	add_child(CryptBackdrop.new())
	Net.closed.connect(func(_r): _show_choose())
	Net.roster_changed.connect(_on_roster)
	Net.games_changed.connect(_fill_games)
	Net.world_changed.connect(_fill_world)
	if Net.online() and not Net.roster.is_empty():
		_show_lobby()
	else:
		_show_choose()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	if _rules:
		_rules.finish()
		return
	Net.leave()
	if _in_lobby:
		_show_choose()
	else:
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _page(title: String, back: String) -> VBoxContainer:
	if _body:
		remove_child(_body)
		_body.queue_free()
	if _rules:
		_rules.queue_free()
		_rules = null
	var inset := Config.side_insets(get_viewport_rect().size)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 60 + int(inset.x))
	pad.add_theme_constant_override("margin_right", 60 + int(inset.y))
	pad.add_theme_constant_override("margin_top", 20)
	pad.add_theme_constant_override("margin_bottom", 24)
	add_child(pad)
	pad.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	Look.reveal(pad)
	_body = pad
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	pad.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var h := _label(title, Look.WAX, 68)
	h.add_theme_font_override("font", Look.TITLE)
	h.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(h)
	var b := Look.button(back, _go_back, "door")
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(b)
	return col


func _show_choose() -> void:
	_in_lobby = false
	var col := _page("Play worldwide" if world else "Play with friends", "Back")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	col.add_child(top)
	if world:
		var known := _label("Strangers see you as %s." % Net.alias, Look.WAX, 26)
		known.custom_minimum_size.y = 68
		known.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(known)
	else:
		top.add_child(_label("Your name", Look.WAX, 26))
		var who := LineEdit.new()
		who.max_length = 12
		who.placeholder_text = "Wanderer"
		who.text = Config.player_name
		who.accessibility_name = "Your name"
		who.custom_minimum_size = Vector2(260, 68)
		who.text_changed.connect(func(t): Config.player_name = t)
		top.add_child(who)
	_note = _label("", Look.LIME, 26)
	_note.size_flags_horizontal = SIZE_EXPAND_FILL
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(_note)
	if Net.message != "":
		_say(Net.message)
	if Net.back.is_valid():
		var again := Look.button("Rejoin", func(): _enter(Net.rejoin()), "", true)
		top.add_child(again)
		again.grab_focus.call_deferred()
	if world:
		_show_world(col)
		return
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 24)
	col.add_child(halves)

	var near := _half(halves, "Same Wi-Fi", _button("Create room", func(): _open(Net.host())))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	near.add_child(scroll)
	scroll.add_child(_list)

	var far := _half(halves, "Online", _button("Create online room", func(): _open(Net.host_online())))
	far.add_child(_label("Got a room code from a friend?", Look.LIME, 24))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	far.add_child(row)
	var typed := LineEdit.new()
	typed.placeholder_text = "Room code"
	typed.accessibility_name = "Room code"
	typed.max_length = Net.CODE_LENGTH + 2
	typed.custom_minimum_size.y = 68
	typed.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(typed)
	row.add_child(_button("Join", func(): _enter(Net.join_online(typed.text))))
	typed.text_submitted.connect(func(t): _enter(Net.join_online(t)))
	Net.start_finding()
	_fill_games()


func _show_world(col: VBoxContainer) -> void:
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 24)
	col.add_child(halves)
	var ground := _half(halves, "Playground", Look.button("Play now", func(): _enter(Net.play_now()), "swords", true))
	ground.add_child(_wrapped("One endless match with no clock. Drop in and leave whenever you like."))
	_crowd = _wrapped("")
	ground.add_child(_crowd)
	var rooms := _half(halves, "Public rooms", _button("Create public room", func(): _open(Net.host_online(true))))
	_random = _button("Join a random room", func(): _enter(Net.join_online(Net.world.rooms.pick_random().code, true)))
	rooms.add_child(_random)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 250
	rooms.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	Net.start_browsing()
	_fill_world()


func _fill_world() -> void:
	if _in_lobby or not world or not is_instance_valid(_list):
		return
	var held := get_viewport().gui_get_focus_owner()
	var held_code: String = held.get_meta("code", "") if held else ""
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var n: int = Net.world.playground
	_crowd.text = "Nobody is there yet. Start it, and others can join you." if n == 0 \
		else ("1 person is playing now." if n == 1 else "%d people are playing now." % n)
	_random.disabled = Net.world.rooms.is_empty()
	if _random.disabled:
		_list.add_child(_wrapped("Couldn't load the rooms. Check your internet." if Net.world.has("failed") else "No public rooms right now. Create one and it shows up here for everyone."))
	for r: Dictionary in Net.world.rooms:
		var b := _button("%s, %d%s, %s%s" % [r.name, r.players, "" if r.max == Rules.UNLIMITED else " of %d" % r.max,
			Rules.text("minutes", r.minutes).to_lower(), ", playing" if r.playing else ""], func(): _enter(Net.join_online(r.code, true)))
		b.set_meta("code", r.code)
		b.icon = Look.ICONS.person
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_list.add_child(b)
		if r.code == held_code:
			b.grab_focus()
	if held_code != "" and get_viewport().gui_get_focus_owner() == null:
		_random.grab_focus() if not _random.disabled else (_body.find_children("*", "Button", true, false)[0] as Button).grab_focus()


func _wrapped(text: String) -> Label:
	var l := _label(text, Look.LIME, 24)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _half(into: Control, title: String, create: Button) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = SIZE_EXPAND_FILL
	frame.size_flags_vertical = SIZE_SHRINK_BEGIN
	into.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	frame.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var name_label := _label(title, Look.WAX, 32)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(name_label)
	head.add_child(create)
	if into.get_child_count() == 1:
		if not Net.back.is_valid():
			create.grab_focus.call_deferred()
	return box


func _open(started: bool) -> void:
	Config.save()
	if not started:
		_fail()
	elif Net.multiplayer.multiplayer_peer is RelayPeer:
		_say("Opening a room...")  # the lobby follows once the code arrives
	else:
		_show_lobby()


func _enter(started: bool) -> void:
	Config.save()
	if started:
		_say("Joining...")
	else:
		_fail()


func _fail() -> void:
	_say(Net.message)
	if world:
		Net.start_browsing()
	else:
		Net.start_finding()


func _fill_games() -> void:
	if _in_lobby or world or not is_instance_valid(_list):
		return
	for c in _list.get_children():
		c.queue_free()
	if Net.games.is_empty():
		_list.add_child(_label("Rooms your friends create show up here.", Look.LIME, 24))
	# One host can answer on several addresses; show each room once.
	var shown := {}
	for a: String in Net.games:
		var g: Dictionary = Net.games[a]
		if shown.has(g.room) or shown.size() >= 4:
			continue
		shown[g.room] = true
		var b := _button("%s's room, %d%s%s" % [g.name, g.players,
			" inside" if g.max == Rules.UNLIMITED else " of %d" % g.max, "" if g.open else ", can't join now"], func(): _enter(Net.join(a)))
		b.disabled = not g.open
		b.icon = Look.ICONS.person
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(b)
	(_list.get_parent() as Control).custom_minimum_size.y = clampf(shown.size() * 88.0 - 8.0, 80.0, 300.0)  # then it scrolls


func _say(text: String) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", Look.FLAME)


func _on_roster() -> void:
	if Net.playground or not is_inside_tree():
		return  # there is no lobby: the match opens by itself
	if not _in_lobby:
		_show_lobby()
	_refresh()


func _show_lobby() -> void:
	_in_lobby = true
	Net.stop_finding()
	Net.stop_browsing()
	var col := _page("Game lobby", "Leave game")
	_status = _label("", Look.LIME, 26)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Net.code == "":
		col.add_child(_status)
	else:
		var share := HBoxContainer.new()
		share.add_theme_constant_override("separation", 20)
		col.add_child(share)
		share.add_child(_label("Room code", Look.WAX, 26))
		share.add_child(_label(Net.code, Look.FLAME, 48))
		var copy := _button("Copy code", func(): DisplayServer.clipboard_set(Net.code))
		copy.pressed.connect(func(): copy.text = "Copied")
		share.add_child(copy)
		_status.size_flags_horizontal = SIZE_EXPAND_FILL
		share.add_child(_status)
	var mid := CenterContainer.new()
	mid.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(mid)
	var shelf := PanelContainer.new()
	shelf.custom_minimum_size.x = minf(1300.0, get_viewport_rect().size.x - 140.0 - inset_total())
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(LobbyRow.new())
	shelf.add_child(scroll)
	mid.add_child(shelf)
	if Net.hosting():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		col.add_child(row)
		_custom = Look.button("Customize", _edit_rules, "cog")
		row.add_child(_custom)
		_summary = _label("", Look.LIME, 22)
		_summary.size_flags_horizontal = SIZE_EXPAND_FILL
		_summary.size_flags_vertical = SIZE_SHRINK_CENTER
		_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(_summary)
		_start = Look.button("Start match", func():
			Sfx.play_ui("bell")
			Net.start_match(), "swords", true)
		_start.custom_minimum_size.x = 220
		row.add_child(_start)
		_custom.grab_focus.call_deferred()
	_refresh()


func _edit_rules() -> void:
	_body.hide()
	_rules = RulesPage.new()
	_rules.rules = Net.rules.duplicate()
	_rules.changed.connect(func():
		Net.set_rules(_rules.rules)
		_rules.rules = Net.rules.duplicate()
		Config.rules = Net.rules.duplicate())
	_rules.closed.connect(func():
		_rules.queue_free()
		_rules = null
		_body.show()
		_start.grab_focus() if not _start.disabled else _custom.grab_focus())
	add_child(_rules)


func inset_total() -> float:
	var i := Config.side_insets(get_viewport_rect().size)
	return i.x + i.y


func _refresh() -> void:
	if not _in_lobby:
		return
	if Net.hosting():
		_status.text = "Friends on this Wi-Fi will see your room and can tap it to join." if Net.code == "" \
			else ("Everyone in the world sees this room and can join, even during the match." if Net.public \
			else "Send this code to your friends. They type it under Online.")
		_summary.text = "%s Match: %s" % ["%d in the room." % Net.roster.size() if Net.can_start() else "Waiting for another player.", Rules.summary(Net.rules)]
		_start.disabled = not Net.can_start()
	else:
		_status.text = "Waiting for %s to start. Match: %s." % [Net.roster[0].name, Rules.summary(Net.rules)]


func _label(text: String, tint: Color, px: int) -> Label:
	return Look.label(text, px, tint)


func _button(text: String, action: Callable) -> Button:
	return Look.button(text, action)
