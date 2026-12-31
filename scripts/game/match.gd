class_name Match
extends Node2D
## Owns the rules: spawning, damage events, scoring, clock. All state changes
## go through here, which is where a multiplayer host would hold authority.

const NAMES := ["You", "Tallow", "Sconce", "Wickett", "Dreg", "Vesper", "Snuffer", "Moth"]
const RESPAWN := 3.0
const ZOOM := 1.2

## Tests set this so a bot plays the human's fighter.
static var autoplay := false

var fighters: Array[Fighter] = []
var pickups: Array = []
var rules := {}
var time_left := 0.0
var over := false
var me: Fighter
var host_sync: HostSync
var replica: Replica
var map: CryptMap
var fx: Effects
var hud: Hud
var touch: TouchControls
var _shots: Node2D
var _lobs := {}
var _lob_id := 0
var _guest := false
var _camera: Camera2D
var _waiting := {}
var _ui: CanvasLayer
var _panel: Control


func _ready() -> void:
	_guest = Net.mode == Net.Mode.GUEST
	rules = Net.rules if Net.online() else Config.rules
	time_left = INF if rules.minutes == Rules.LIMITLESS else rules.minutes * 60.0
	Sfx.music("match")
	add_child(MapArt.new())
	map = CryptMap.new()
	add_child(map)
	for p in CryptMap.PICKUPS:
		var gun := Weapons.DEFS.has(p.kind)
		if gun and rules.drops == 0:
			continue
		var item := Pickup.new()
		item.kind = p.kind
		item.position = p.pos
		item.live = not _guest
		if gun:
			item.wait = 20.0 * 100.0 / rules.drops
		item.taken.connect(_on_taken)
		add_child(item)
		pickups.append(item)
	_shots = Node2D.new()
	add_child(_shots)
	_build_ui()
	if Net.hosting():
		host_sync = HostSync.new()
		host_sync.arena = self
		add_child(host_sync)
	if Net.online():
		for i in Net.lineup.size():
			_add_fighter(i, Net.lineup[i].name, Net.lineup[i].peer)
	else:
		for i in Config.opponents + 1:
			_add_fighter(i, NAMES[0] if i == 0 else bot_name(i - 1), 1 if i == 0 else 0)
	if _guest:
		replica = Replica.new()
		replica.arena = self
		replica.me = me
		add_child(replica)
	add_child(WaterArt.new())
	fx = Effects.new()
	fx.z_index = 6
	add_child(fx)
	_camera = Camera2D.new()
	_camera.zoom = Vector2.ONE * ZOOM
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = int(CryptMap.SIZE.x)
	_camera.limit_bottom = int(CryptMap.SIZE.y)
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	_camera.position = me.position
	add_child(_camera)
	_camera.make_current()
	if Net.online():
		Net.arena = self
		if host_sync:  # anyone lost while this was loading
			for peer in host_sync.guests.keys():
				if not Net.roster.any(func(p): return p.peer == peer):
					guest_left(peer)
		Net.closed.connect(_on_closed)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui)
	touch = TouchControls.new()
	touch.process_mode = Node.PROCESS_MODE_PAUSABLE
	hud = Hud.new()
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	var pause := TapButton.new()
	pause.theme = Look.theme()
	pause.text = "II"
	pause.accessibility_name = "Pause"
	pause.focus_mode = Control.FOCUS_NONE
	pause.custom_minimum_size = Vector2(66, 74)
	pause.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	var right := Config.side_insets(get_viewport_rect().size).y
	pause.offset_left = -90 - right
	pause.offset_right = -24 - right
	pause.offset_top = 14
	pause.offset_bottom = 88
	pause.pressed.connect(_pause)
	var shade := Vignette.new()
	_ui.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.shade = shade.material
	hud.touch = touch
	_ui.add_child(touch)
	_ui.add_child(hud)
	_ui.add_child(pause)


static func bot_name(i: int) -> String:
	var others := NAMES.size() - 1
	return NAMES[1 + i % others] + ("" if i < others else " %d" % (i / others + 1))


## peer is who controls it: a player's network id, or 0 for a bot (online: someone who left).
func _add_fighter(i: int, title: String, peer: int) -> void:
	var f := Fighter.new()
	var mine := peer == (Net.my_id() if Net.online() else 1)
	f.id = i
	f.rules = rules
	f.display_name = title
	f.tint = Look.tint(i)
	f.remote = _guest
	f.is_human = mine and not autoplay
	f.shot_fired.connect(_on_shot)
	f.pot_thrown.connect(_on_pot)
	f.bashed.connect(_on_bash)
	f.hurt.connect(_on_hurt)
	f.died.connect(_on_died)
	add_child(f)
	fighters.append(f)
	f.respawn(_spawn_point())
	var art := FighterArt.new()
	art.f = f
	art.show_name = not mine
	f.add_child(art)
	if mine:
		me = f
		hud.player = f
		touch.player = f
	if f.is_human:
		var h := HumanInput.new()
		h.me = f
		h.touch = touch
		f.add_child(h)
	elif mine or not Net.online():
		_give_bot(f)
	elif peer == 0:
		f.leave()
	elif host_sync:
		host_sync.add_guest(peer, f)


func _give_bot(f: Fighter) -> void:
	var b := BotBrain.new()
	b.me = f
	b.map = map
	b.pickups = pickups
	b.skill = Config.skill
	f.add_child(b)


## A friend dropped out mid-match.
func guest_left(peer: int) -> void:
	if not host_sync or not host_sync.guests.has(peer) or over:
		return
	var f: Fighter = host_sync.guests[peer].fighter
	host_sync.guests.erase(peer)
	Net.lineup[f.id].peer = 0
	f.intent = Intent.new()
	_waiting.erase(f)
	show_left(f.id)
	Net.left.rpc(f.id)


## Someone joined mid-match, as one more fighter or in a place that was left. Net._slot_for chose it.
func seat(slot: int, title: String, peer: int) -> void:
	if slot == fighters.size():
		var after := fighters[-1].get_index() + 1
		_add_fighter(slot, title, peer)
		move_child(fighters[slot], after)  # drawn with the others, under the water and smoke
		if replica:
			replica.forget()
	else:
		var f := fighters[slot]
		var back := f.display_name == title
		f.display_name = title
		f.gone = false
		if host_sync:
			if not back:
				f.kills = 0
				f.deaths = 0
			f.respawn(_spawn_point())
			f.reset_physics_interpolation()
			host_sync.add_guest(peer, f)
	hud.note("%s joined" % title, fighters[slot].tint)


func show_left(slot: int) -> void:
	var f := fighters[slot]
	f.leave()
	hud.note("%s left" % f.display_name, f.tint)


## The spawn furthest from any living fighter, with a little variety.
func _spawn_point() -> Vector2:
	var best := CryptMap.SPAWNS[0]
	var best_score := -INF
	for s in CryptMap.SPAWNS:
		var near := 1600.0
		for f in fighters:
			if f.alive:
				near = minf(near, f.position.distance_to(s))
		var score := near + randf() * 250.0
		if score > best_score:
			best_score = score
			best = s
	if fighters.size() > CryptMap.SPAWNS.size():  # or a crowd would appear inside each other
		var aside := best + Vector2(randf_range(-90.0, 90.0), 0.0)
		if CryptMap.is_open(aside, 36.0):
			return aside
	return best


func _physics_process(delta: float) -> void:
	if over:
		return
	time_left -= delta
	var reach := _reach()
	if me.alive:
		var goal := me.position + me.view_offset + me.intent.aim * 110.0 * reach
		_camera.position = _camera.position.lerp(goal, 1.0 - exp(-7.0 * delta))
	_camera.zoom = _camera.zoom.lerp(Vector2.ONE * ZOOM / reach, 1.0 - exp(-10.0 * delta))
	for f: Fighter in _waiting.keys():
		_waiting[f] = maxf(0.0, _waiting[f] - delta)
		if _waiting[f] <= 0.0 and not _guest:
			_waiting.erase(f)
			f.respawn(_spawn_point())
			f.reset_physics_interpolation()
	if time_left <= 0.0 and not _guest:
		_finish()


## How much more of the map a zoomed view shows. The last of the seven levels fits the whole map, and the others are even steps to it.
func _reach() -> float:
	var whole := CryptMap.SIZE * ZOOM / get_viewport_rect().size
	return lerpf(1.0, maxf(1.0, minf(whole.x, whole.y)), (me.zoom - 1) / 6.0)


func _process(_delta: float) -> void:
	var s := fx.shake * fx.shake * 16.0 if Config.shake else 0.0
	_camera.offset = Vector2(randf_range(-s, s), randf_range(-s, s))
	hud.time_left = time_left
	hud.respawn_in = _waiting.get(me, 0.0)
	var top := ranking()[0]
	if Net.online() and fighters.all(func(f): return f == me or f.gone):
		hud.leader = "Waiting for players"
		return
	if replica and replica.quiet > 2.0:
		hud.leader = "Waiting for the host"
		return
	hud.leader = "You lead" if top == me else "%s leads with %d" % [top.display_name, top.kills]


func ranking() -> Array[Fighter]:
	var list := fighters.duplicate()
	list.sort_custom(func(a, b):
		if a.gone != b.gone:
			return b.gone
		if a.kills != b.kills:
			return a.kills > b.kills
		return a.deaths < b.deaths if a.deaths != b.deaths else a.id < b.id)
	return list


func _on_shot(f: Fighter, weapon: String, origin: Vector2, dir: Vector2) -> void:
	var d: Dictionary = Weapons.DEFS[weapon]
	var angles := PackedFloat32Array()
	for i in d.pellets:
		angles.append(dir.angle() + randf_range(-d.spread, d.spread))
	_fire(f, weapon, origin, angles)


func _on_pot(f: Fighter, origin: Vector2, dir: Vector2) -> void:
	# Lifted a little so it arcs onto what you aim at. Less gravity means less arc to make up;
	# with none, any lift would carry it away from the aim forever.
	var lift := 0.25 * minf(f.rules.gravity, 100.0) / 100.0
	_fire(f, "pot", origin, PackedFloat32Array([(dir + Vector2(0, -lift)).angle()]))


func _on_bash(f: Fighter) -> void:
	show_bash(f.id)
	if Net.hosting():
		Net.bash.rpc(f.id)
	var hit := f.in_reach()
	if hit:
		hit.take_damage(Weapons.melee_damage(f.gap_to(hit)), f, "snuffer", (f.intent.aim + Vector2.UP * 0.4) * Weapons.SNUFFER.push)


func show_bash(slot: int) -> void:
	var f := fighters[slot]
	f.since_bash = 0.0
	Sfx.play_at(Weapons.SNUFFER.sound, f.position)


func _fire(f: Fighter, weapon: String, origin: Vector2, angles: PackedFloat32Array) -> void:
	origin = _clear(f.position, origin)
	if Weapons.get_def(weapon).has("splash"):
		_lob_id += 1
		show_shot(f.id, weapon, origin, angles, _lob_id, true)
		if Net.hosting():
			Net.lob.rpc(f.id, weapon, origin, angles, _lob_id)
	else:
		show_shot(f.id, weapon, origin, angles, 0, true)
		if Net.hosting():
			Net.shot.rpc(f.id, weapon, origin, angles)


## The gun's tip, or where the gun meets a wall, so nobody shoots through one.
func _clear(body: Vector2, tip: Vector2) -> Vector2:
	var hit := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(body, tip, 1))
	return tip if hit.is_empty() else hit.position.move_toward(body, 3.0)


## The show_* functions run on every device. Only the host's shots are live.
func show_shot(slot: int, weapon: String, origin: Vector2, angles: PackedFloat32Array, id: int, live: bool) -> void:
	var f := fighters[slot]
	var d := Weapons.get_def(weapon)
	# Over a network this screen shows the shooter a little before or after the moment of the shot.
	var shift := _clear(f.position + f.view_offset, f.muzzle() + f.view_offset) - origin
	if shift.length() > 140.0:  # they respawned since
		shift = Vector2.ZERO
	for a in angles:
		var p := Projectile.new()
		p.live = live
		p.setup(weapon, f, origin, Vector2.from_angle(a), shift)
		if live and host_sync and not d.has("splash"):
			p.past = host_sync
			p.lag = host_sync.lag_of(f)
		p.struck.connect(func(at, on_fighter):
			fx.spray(at, 7 if on_fighter else 4, 240.0, Look.WAX if on_fighter else Look.LIME, 0.3, 4.0)
			if not on_fighter and weapon != "bellows":
				Sfx.play_at("stone", at))
		if id > 0:
			_lobs[id] = p
			p.burst.connect(func(at, radius):
				show_burst(at, radius, id)
				if Net.hosting():
					Net.burst.rpc(at, radius, id))
		_shots.add_child(p)
	f.since_shot = 0.0
	Sfx.play_at(d.sound, origin)
	if weapon != "bellows" and weapon != "pot":
		fx.spray(origin + shift, 4, 190.0, Look.FLAME, 0.15, 4.0, 0.0)
	if f == me and d.get("kick", 0.0) > 150.0:
		fx.shake = maxf(fx.shake, 0.45)


func show_burst(at: Vector2, radius: float, id: int) -> void:
	var p: Variant = _lobs.get(id)
	_lobs.erase(id)
	if is_instance_valid(p):
		p.queue_free()
	fx.blast(at, radius)
	Sfx.play_at("boom", at)


func _on_hurt(f: Fighter, amount: float) -> void:
	if f == me:
		fx.shake = maxf(fx.shake, minf(0.7, amount / 45.0))
	Sfx.play_at("flesh", f.position, clampf(linear_to_db(amount / 20.0), -8.0, 3.0))
	if f.alive and f.health > 0.0 and (amount >= 18.0 or randf() < 0.2):
		Sfx.play_at("grunt", f.position)


func _on_died(victim: Fighter, killer: Fighter, weapon: String) -> void:
	if killer == null or killer == victim:
		killer = victim
		victim.kills = maxi(0, victim.kills - 1)
	else:
		killer.kills += 1
	show_death(victim.id, killer.id, weapon)
	if Net.hosting():
		Net.death.rpc(victim.id, killer.id, weapon)


func show_death(victim_slot: int, killer_slot: int, weapon: String) -> void:
	var victim := fighters[victim_slot]
	var killer := fighters[killer_slot]
	_waiting[victim] = RESPAWN
	var at := victim.position + victim.view_offset
	var body := Fallen.new()
	body.position = at
	body.velocity = victim.velocity
	body.tint = victim.tint
	body.gun = victim.weapon_id()
	body.facing = 1.0 if victim.intent.aim.x >= 0.0 else -1.0
	_shots.add_child(body)
	fx.spray(at, 16, 260.0, Look.WAX, 0.6, 5.0)
	fx.spray(at, 14, 110.0, Look.STONE.lightened(0.3), 1.2, 10.0, -140.0)
	Sfx.play_at("death", at)
	var tool: String = Weapons.get_def(weapon).name
	if killer == victim:
		hud.note("%s died by %s own %s" % [victim.display_name, "your" if victim == me else "their", tool], victim.tint)
	else:
		hud.kill(killer, victim, weapon)
	if victim == me:
		hud.fell(killer, weapon)


func _on_taken(kind: String, by: Fighter) -> void:
	show_taken(kind, by.id)
	if Net.hosting():
		Net.taken.rpc(kind, by.id)


func show_taken(kind: String, slot: int) -> void:
	var by := fighters[slot]
	Sfx.play_at("wax" if kind == "wax" else "pickup", by.position)
	if by == me:
		var what: String = {"wax": "Fresh wax, +50 health", "pots": "Firepots picked up"}.get(kind, "")
		hud.note(what if what != "" else "Picked up %s" % Weapons.DEFS[kind].name, Look.WAX)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if is_node_ready():
			_pause()


func _pause() -> void:
	if over or _panel:
		return
	var box := _open_panel("Match menu" if Net.online() else "Paused")
	if Net.online():
		_line(box, "The match carries on while this is open.")
	var resume := _button(box, "Resume", _resume)
	Look.primary(resume)
	_button(box, "Touch controls", _edit_controls)
	if rules.minutes == Rules.LIMITLESS and not _guest and not Net.playground:
		_button(box, "Finish and show scores", _finish)
	_button(box, "Leave playground" if Net.playground else ("End game for everyone" if Net.hosting() else "Leave match"), _leave)
	resume.grab_focus()


## Lives inside the panel, so whatever closes the panel closes it too.
func _edit_controls() -> void:
	var page: Control = _panel.get_child(0)
	page.hide()
	touch.hide()
	var editor := ControlsEditor.new()
	_panel.add_child(editor)
	editor.tree_exited.connect(touch.show)
	editor.closed.connect(func():
		editor.queue_free()
		page.show()
		page.find_children("*", "Button", true, false)[0].grab_focus())


func _resume() -> void:
	_close_panel()


func _close_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	touch.locked = false
	get_tree().paused = false


func _leave() -> void:
	Net.leave()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _finish() -> void:
	if Net.hosting():
		var kills := PackedInt32Array()
		var deaths := PackedInt32Array()
		for f in fighters:
			kills.append(f.kills)
			deaths.append(f.deaths)
		Net.playing = false
		Net._announce_wait = 0.0  # back to waiting, in the public list
		Net.finished.rpc(kills, deaths)
	_show_table()


func show_result(kills: PackedInt32Array, deaths: PackedInt32Array) -> void:
	for f in fighters:
		if f.id < kills.size() and f.id < deaths.size():
			f.kills = kills[f.id]
			f.deaths = deaths[f.id]
	_show_table()


func _show_table() -> void:
	over = true
	_close_panel()
	Sfx.play_ui("bell")
	var list := ranking()
	var box := _open_panel("You kept your flame" if list[0] == me else "%s wins" % list[0].display_name)
	box.add_child(ScoreTable.header())
	var table := ScoreTable.new(list, me)
	if list.size() <= 8:
		box.add_child(table)
	else:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size.y = 330
		scroll.add_child(table)
		box.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var again: Button
	if Net.online():
		again = _button(row, "Back to lobby", func():
			get_tree().change_scene_to_file("res://scenes/friends.tscn"))
		_button(row, "Leave game", _leave)
	else:
		again = _button(row, "Play again", func():
			get_tree().paused = false
			get_tree().reload_current_scene())
		_button(row, "Change match", _leave)
	Look.primary(again)
	again.grab_focus()


func _on_closed(_reason: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/friends.tscn")


func _exit_tree() -> void:
	if Net.arena == self:
		Net.arena = null


func _line(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Look.LIME)
	box.add_child(l)


func _open_panel(heading: String) -> VBoxContainer:
	get_tree().paused = not Net.online()
	touch.clear()
	touch.locked = true
	_panel = ColorRect.new()
	_panel.color = Color(0.02, 0.06, 0.07, 0.72)
	_panel.theme = Look.theme()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_panel)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(mid)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var frame := PanelContainer.new()
	frame.add_child(box)
	mid.add_child(frame)
	Look.reveal(frame)
	var h := Label.new()
	h.text = heading
	h.add_theme_font_override("font", Look.TITLE)
	h.add_theme_font_size_override("font_size", 66)
	box.add_child(h)
	return box


func _button(box: Control, text: String, action: Callable) -> Button:
	var b := Look.button(text, action)
	b.custom_minimum_size = Vector2(380, 80)
	box.add_child(b)
	return b
