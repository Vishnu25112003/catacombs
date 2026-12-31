extends Node
## Rooms on the same Wi-Fi (found by themselves) or online: joined by code, from the public list,
## or the playground, an endless match anyone drops into.
## The host owns the match; guests send inputs only.

signal roster_changed
signal games_changed
signal world_changed
signal closed(reason: String)

enum Mode { OFF, HOST, GUEST }

const PORT := 27431
const FIND_PORT := 27432
const VERSION := 13
const MAX_PLAYERS := 64  # what "unlimited" means in practice; relay/worker.js allows one less, the guests
const CROWD := 16        # above this, updates are sent less often
## Mobile data, VPN and virtual links: never search these for games.
const NOT_HOME := ["rmnet", "r_rmnet", "v4-rmnet", "ccmni", "pdp", "clat", "tun", "ppp", "ipsec", "docker", "br-", "veth", "virbr", "lo"]
const CODE_LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  # as in relay/worker.js
const CODE_LENGTH := 5
const LIST_EVERY := 8.0      # seconds between looks at the public rooms
const ANNOUNCE_EVERY := 20.0  # relay/worker.js forgets a room after 50
const PLAYGROUND := {"minutes": Rules.LIMITLESS, "players": 16}
const TRIES := 4
## Strangers see one of these and a number, never what someone typed. relay/worker.js has the same list.
const ALIASES := ["Tallow", "Sconce", "Wickett", "Vesper", "Ember", "Taper", "Cinder", "Moth", "Beacon", "Lantern", "Beeswax", "Flicker"]
const OLD_VERSION := "Your versions of Catacombs don't match. Install the same one on both phones."
const FULL := "That game is full."
const ENDED := "The host ended the game."  # as RelayPeer.REASONS says it
const LOST := "Connection lost. Check your Wi-Fi."
const PATIENCE_MS := 20000  # a phone call stops a game for this long before its place is given up
const ASK := "CATACOMBS?"
const ANSWER := "CATACOMBS!"

var mode := Mode.OFF
var roster: Array = []   # [{peer, name}], host first
var lineup: Array = []   # fighters of the current match: [{peer, name}], peer 0 has left
var rules := Rules.normal()  # the host's choice, for everyone in the room
var playing := false
var arena: Node2D        # the Match; naming that type here would load all its art before the first screen
var games := {}          # address -> {name, players, open, seen}
var message := ""
var public := false      # our room is in the list everyone sees
var playground := false
var strangers := false   # we joined from the public list, so only ALIASES are shown
var alias := "%s %d" % [ALIASES.pick_random(), randi_range(10, 99)]  # what strangers call us, until the game closes
var world := {"rooms": [], "playground": 0}  # what the relay lists
var code := ""           # of the online room we are in, or "" on Wi-Fi
var relay := "wss://catacombs-rooms.catacombs-play.workers.dev"  # where relay/worker.js runs

var _finder: PacketPeerUDP
var _responder: PacketPeerUDP
var _find_wait := 0.0
var _joining := 0.0
var _room := 0           # tells rooms apart when hosts share a name
var _sharing := false
var _announce_wait := 0.0
var _list_wait := 0.0
var _http: HTTPRequest  # only while the list is on screen
var _tries := 0
var _again := 0          # changes whenever a pending move to another playground is called off
var back := Callable()   # joins the room we just lost touch with
var _way_in := Callable()   # joins the room we are in
var _returning := false
var _closing: ENetMultiplayerPeer  # the room we just ended
var _strangers := {}     # connected peers that have not said hello yet


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _drop(message if message != "" else "Couldn't reach that game. Check you're both on the same Wi-Fi."))
	multiplayer.server_disconnected.connect(func(): _drop(message if message != "" else LOST))


func online() -> bool:
	return mode != Mode.OFF


func hosting() -> bool:
	return mode == Mode.HOST


## How many fit in the room.
func seats() -> int:
	return MAX_PLAYERS if rules.players == Rules.UNLIMITED else rules.players


func crowded() -> bool:
	return lineup.size() > CROWD


## Ticks between a guest's messages. Online ones are counted against a daily allowance.
func input_gap() -> int:
	return (2 if crowded() else 1) * (1 if code == "" else 2)


func my_id() -> int:
	return multiplayer.get_unique_id()


# --- rooms ---------------------------------------------------------------

func host() -> bool:
	leave()
	if _closing:
		_closing.close()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, MAX_PLAYERS - 1) != OK:
		message = "Couldn't open a room. Another copy may already be hosting on this device."
		return false
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	_become_host(Config.rules)
	_room = randi()
	_responder = PacketPeerUDP.new()
	if _responder.bind(FIND_PORT, "0.0.0.0") != OK:
		leave()
		message = "Couldn't open a room. Another copy may already be hosting on this device."
		return false
	return true


func _become_host(chosen: Dictionary) -> void:
	mode = Mode.HOST
	message = ""
	rules = Rules.clean(chosen)
	roster = [{"peer": 1, "name": alias if public else clean_name(Config.player_name)}]


## The room is ready once roster_changed fires with a code.
func host_online(for_everyone := false) -> bool:
	if not _dial("/host"):
		return false
	public = for_everyone
	_become_host(Config.rules)
	return true


## Drops into an open playground. The relay makes us the host of a new one if there is none.
func play_now(avoid := "") -> bool:
	if not _dial("/play?v=%d&not=%s" % [VERSION, avoid]):
		return false
	mode = Mode.GUEST  # until told otherwise
	playground = true
	strangers = true
	return true


func _open_playground() -> void:
	public = true
	_become_host(PLAYGROUND)
	start_match()


func join_online(raw: String, listed := false) -> bool:
	var typed := raw.to_upper().replace(" ", "").replace("-", "")
	if typed.length() != CODE_LENGTH or Array(typed.split("")).any(func(c): return not CODE_LETTERS.contains(c)):
		message = "A room code has %d letters and numbers, like K7MPQ." % CODE_LENGTH
		return false
	if not _dial("/join/" + typed):
		return false
	code = typed
	strangers = listed
	mode = Mode.GUEST
	_way_in = join_online.bind(typed, listed)
	return true


func _dial(path: String) -> bool:
	leave()
	message = ""
	if relay == "":
		message = "Online rooms aren't switched on in this version yet. Play on the same Wi-Fi for now."
		return false
	var peer := RelayPeer.new()
	peer.opened.connect(func(c):
		code = c
		_joining = 0.0
		if playground:
			_open_playground()
		else:
			roster_changed.emit())
	peer.entered.connect(func(c): code = c)
	var id := peer.get_instance_id()  # not the peer itself, which would keep it alive for ever
	peer.failed.connect(func(reason):
		message = reason
		_drop_online.call_deferred(id, reason))
	if peer.start(relay + path) != OK:
		message = "Couldn't start connecting. Check your internet."
		return false
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	_joining = 20.0
	return true


func join(address: String, port := PORT) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, port) != OK:
		message = "Couldn't start connecting. Check Wi-Fi is on."
		return false
	multiplayer.multiplayer_peer = peer
	mode = Mode.GUEST
	message = ""
	_joining = 7.0
	_way_in = join.bind(address, port)
	return true


## Back into the room we lost. Our place and score are still there.
func rejoin() -> bool:
	var way := back
	if not way.call():
		back = way
		return false
	_returning = true
	return true


func leave() -> void:
	stop_finding()
	stop_browsing()
	_again += 1
	public = false
	playground = false
	strangers = false
	if _responder:
		_responder.close()
		_responder = null
	back = Callable()
	_way_in = Callable()
	_returning = false
	if mode != Mode.OFF:
		var wifi := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if hosting() and wifi and wifi.host:  # the relay says this for us online
			_refused.rpc(ENDED)
			wifi.host.flush()
			_closing = wifi  # a moment later, or guests drop the message along with the connection
			get_tree().create_timer(0.3).timeout.connect(wifi.close)
		else:
			multiplayer.multiplayer_peer.close()
		mode = Mode.OFF
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	playing = false
	arena = null
	roster = []
	lineup = []
	_strangers.clear()
	_joining = 0.0
	code = ""


func _drop_online(id: int, reason: String) -> void:
	if multiplayer.multiplayer_peer.get_instance_id() == id:  # a new try may already be under way
		_drop(reason)


func _drop(reason: String) -> void:
	if mode == Mode.OFF:
		return
	var played := not roster.is_empty()
	var lost := code
	var way := _way_in if (played or _returning) and reason != ENDED else Callable()
	_tries = 0 if played else _tries + 1
	var move_on: bool = playground and not hosting() and _tries < TRIES \
		and (played or reason in RelayPeer.REASONS.values() or reason == RelayPeer.SILENT)
	leave()
	back = way if not move_on else Callable()
	message = "The host left. Finding another playground..." if move_on else reason
	closed.emit(message)
	if move_on:
		var turn := _again
		# Not all at once, so that one opens the new playground and the others find it.
		await get_tree().create_timer(randf_range(0.2, 2.5)).timeout
		if turn == _again and mode == Mode.OFF:
			play_now(lost)


## Without waiting for the connection to notice: after one long pause it can take minutes over the next.
func give_up(peer: int) -> void:
	_on_peer_disconnected(peer)
	multiplayer.multiplayer_peer.disconnect_peer(peer)


func lost() -> void:
	_drop.call_deferred(LOST)


static func clean_name(raw: String) -> String:
	var out := ""
	for c in raw.strip_edges().left(12):
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			out += c
	return out if out.strip_edges() != "" else "Wanderer"


static func is_alias(title: String) -> bool:
	var parts := title.split(" ")
	return parts.size() == 2 and parts[0] in ALIASES and parts[1].length() == 2 and parts[1].is_valid_int() and int(parts[1]) >= 10


## A stranger's game could send anything as a name.
func _shown(title: String) -> String:
	return title if not strangers or is_alias(title) else "Wanderer"


## Not the alias someone else in the room already has.
func _free_alias(wanted: String) -> String:
	while not is_alias(wanted) or roster.any(func(p): return p.name == wanted):
		wanted = "%s %d" % [ALIASES.pick_random(), randi_range(10, 99)]
	return wanted


func _wait_longer(peer: int) -> void:
	var wifi := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if wifi:
		wifi.get_peer(peer).set_timeout(32, PATIENCE_MS, PATIENCE_MS * 2)


func _on_peer_connected(peer: int) -> void:
	if hosting():
		_wait_longer(peer)
		_strangers[peer] = 5.0


func _on_connected() -> void:
	_wait_longer(1)
	_hello.rpc_id(1, VERSION, alias if strangers else clean_name(Config.player_name))


func _on_peer_disconnected(peer: int) -> void:
	_strangers.erase(peer)
	if not hosting():
		return
	roster = roster.filter(func(p): return p.peer != peer)
	_share_roster()
	if playing and arena:
		arena.guest_left(peer)


@rpc("any_peer", "reliable")
func _hello(version: int, player_name: String) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not hosting() or not _strangers.has(peer):
		return
	for p in roster:
		if p.name == (player_name if public else clean_name(player_name)) and arena and arena.host_sync and arena.host_sync.silent(p.peer):
			give_up(p.peer)  # their old, dead connection
			break
	var refusal := ""
	if version != VERSION:
		refusal = OLD_VERSION
	elif roster.size() >= seats():
		refusal = FULL
	if refusal != "":
		_refused.rpc_id(peer, refusal)
		_strangers[peer] = 0.5
		return
	_strangers.erase(peer)
	var base := _free_alias(player_name) if public else clean_name(player_name)
	var unique := base
	var n := 2
	while roster.any(func(p): return p.name == unique):
		unique = "%s %d" % [base, n]
		n += 1
	roster.append({"peer": peer, "name": unique})
	_share_roster()
	if playing:
		_seat(peer, unique)


## Someone who left and came back gets their own place, with its score. Others get a new one,
## until the match has a crowd's worth of places; then they take over one that was left.
func _slot_for(title: String) -> int:
	var empty := range(lineup.size()).filter(func(i): return lineup[i].peer == 0)
	for i in empty:
		if lineup[i].name == title:
			return i
	return empty[0] if lineup.size() >= CROWD and not empty.is_empty() else lineup.size()


func _seat(peer: int, title: String) -> void:
	var slot := _slot_for(title)
	_place(slot, title, peer)
	for p in roster:
		if p.peer != 1 and p.peer != peer:
			_joined.rpc_id(p.peer, slot, title, peer)
	_begin.rpc_id(peer, lineup, rules)


func _place(slot: int, title: String, peer: int) -> void:
	if slot == lineup.size():
		lineup.append({})
	lineup[slot] = {"peer": peer, "name": title}
	if arena:
		arena.seat(slot, title, peer)


## Travels with _begin, so nobody hears of a newcomer before the line-up they join.
@rpc("authority", "reliable")
func _joined(slot: int, title: String, peer: int) -> void:
	if playing and slot >= 0 and slot <= lineup.size() and slot < MAX_PLAYERS:
		_place(slot, _shown(clean_name(title)), peer)


@rpc("authority", "reliable")
func _refused(reason: String) -> void:
	message = reason if reason in [OLD_VERSION, FULL, ENDED] else "The host turned you away."
	_drop.call_deferred(message)


func _share_roster() -> void:
	if not _sharing:
		_sharing = true
		_send_roster.call_deferred()  # once, however many come or go together
	_announce_wait = minf(_announce_wait, 0.5)
	roster_changed.emit()


func _send_roster() -> void:
	_sharing = false
	if hosting():
		for p in roster:
			if p.peer != 1:
				_roster.rpc_id(p.peer, roster, rules)


func set_rules(chosen: Dictionary) -> void:
	rules = Rules.clean(chosen)
	if seats() < roster.size():  # nobody is thrown out
		var fits: Array = Rules.OPTIONS.players.values.filter(func(n): return n >= roster.size())
		rules.players = fits[0] if not fits.is_empty() else Rules.UNLIMITED
	_share_roster()


@rpc("authority", "reliable")
func _roster(list: Array, chosen: Dictionary) -> void:
	_joining = 0.0
	roster = _tidy(list)
	rules = Rules.clean(chosen)
	roster_changed.emit()


# --- match ---------------------------------------------------------------

## A public match may start with nobody else: others find it and drop in.
func can_start() -> bool:
	return hosting() and (public or roster.size() > 1)


func start_match() -> void:
	if not can_start():
		return
	lineup = roster.duplicate(true)
	playing = true
	_announce_wait = 0.0
	for p in roster:
		if p.peer != 1:
			_begin.rpc_id(p.peer, lineup, rules)
	get_tree().change_scene_to_file("res://scenes/match.tscn")


@rpc("authority", "reliable")
func _begin(list: Array, chosen: Dictionary) -> void:
	lineup = _tidy(list)
	if not lineup.any(func(p): return p.peer == my_id()):
		return _drop.call_deferred("That game sent something this version can't read.")
	_joining = 0.0
	rules = Rules.clean(chosen)
	playing = true
	arena = null
	get_tree().change_scene_to_file("res://scenes/match.tscn")


## In a public room the host is a stranger, so what it sends is checked before use.
func _tidy(list: Array) -> Array:
	var out := []
	for p in list.slice(0, MAX_PLAYERS):
		if p is Dictionary and p.get("peer") is int and p.get("name") is String:
			out.append({"peer": p.peer, "name": _shown(p.name.left(20))})
	return out


func _knows(slot: int, weapon := "pot", shots := 0) -> bool:
	return arena != null and slot >= 0 and slot < arena.fighters.size() and shots <= 16 and not Weapons.get_def(weapon).is_empty()


@rpc("any_peer", "unreliable")
func guest_input(b: PackedByteArray) -> void:
	if hosting() and arena and arena.host_sync:
		arena.host_sync.receive(multiplayer.get_remote_sender_id(), b)


@rpc("authority", "unreliable")
func snapshot(b: PackedByteArray) -> void:
	if arena and arena.replica:
		arena.replica.receive(b)


## Reliable: on weak Wi-Fi a lost shot would hurt people without ever being seen.
@rpc("authority", "reliable", "call_remote", 1)
func shot(slot: int, weapon: String, origin: Vector2, angles: PackedFloat32Array) -> void:
	if _knows(slot, weapon, angles.size()) and Weapons.DEFS.has(weapon):
		arena.show_shot(slot, weapon, origin, angles, 0, false)


@rpc("authority", "unreliable", "call_remote", 1)
func bash(slot: int) -> void:
	if _knows(slot):
		arena.show_bash(slot)


@rpc("authority", "reliable", "call_remote", 2)
func lob(slot: int, weapon: String, origin: Vector2, angles: PackedFloat32Array, id: int) -> void:
	if _knows(slot, weapon, angles.size()):
		arena.show_shot(slot, weapon, origin, angles, id, false)


@rpc("authority", "reliable", "call_remote", 2)
func burst(at: Vector2, radius: float, id: int) -> void:
	if arena:
		arena.show_burst(at, radius, id)


@rpc("authority", "reliable", "call_remote", 2)
func death(victim: int, killer: int, weapon: String) -> void:
	if _knows(victim, weapon) and _knows(killer):
		arena.show_death(victim, killer, weapon)


@rpc("authority", "reliable", "call_remote", 2)
func taken(kind: String, slot: int) -> void:
	if _knows(slot) and arena.pickups.any(func(p): return p.kind == kind):
		arena.show_taken(kind, slot)


@rpc("authority", "reliable", "call_remote", 2)
func left(slot: int) -> void:
	if slot >= 0 and slot < lineup.size():
		lineup[slot].peer = 0
	if _knows(slot):
		arena.show_left(slot)


@rpc("authority", "reliable", "call_remote", 2)
func finished(kills: PackedInt32Array, deaths: PackedInt32Array) -> void:
	playing = false
	if arena:
		arena.show_result(kills, deaths)


# --- the public list ------------------------------------------------------

func start_browsing() -> void:
	stop_browsing()
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	_http.body_size_limit = 65536
	_http.request_completed.connect(_on_list)
	add_child(_http)
	_list_wait = 0.0


func stop_browsing() -> void:
	if _http:
		_http.queue_free()
		_http = null


func _on_list(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var got: Variant = JSON.parse_string(body.get_string_from_utf8()) if status == 200 else null
	if result != HTTPRequest.RESULT_SUCCESS or not got is Dictionary or not got.get("rooms") is Array:
		world = {"rooms": [], "playground": 0, "failed": true}
	else:
		world = {"rooms": [], "playground": int(got.get("playground", 0))}
		for r in got.rooms:
			if r is Dictionary and str(r.get("code", "")).length() == CODE_LENGTH:
				var title := str(r.get("name", ""))
				world.rooms.append({"code": str(r.code), "name": title if is_alias(title) else "Wanderer", "players": int(r.get("players", 1)),
					"max": int(r.get("max", 0)), "minutes": int(r.get("minutes", 0)), "playing": bool(r.get("playing", false))})
	world_changed.emit()


func _announce() -> void:
	multiplayer.multiplayer_peer.announce({"v": VERSION, "name": roster[0].name, "players": roster.size(), "max": rules.players,
		"minutes": rules.minutes, "playing": playing, "playground": playground, "open": roster.size() < seats()})


# --- finding games -------------------------------------------------------

func start_finding() -> void:
	stop_finding()
	_finder = PacketPeerUDP.new()
	_finder.set_broadcast_enabled(true)
	if _finder.bind(0, "0.0.0.0") != OK:
		_finder = null
	_find_wait = 0.0


func stop_finding() -> void:
	if _finder:
		_finder.close()
		_finder = null
	games.clear()


static func home_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for link in IP.get_local_interfaces():
		var link_name := str(link.name).to_lower()
		if NOT_HOME.any(func(n): return link_name.begins_with(n)):
			continue
		for a: String in link.addresses:
			var part := a.split(".")
			if part.size() == 4 and (part[0] == "10" or a.begins_with("192.168.") \
					or (part[0] == "172" and int(part[1]) >= 16 and int(part[1]) <= 31)):
				out.append(a)
	return out


## Many phones drop broadcasts to save power, so also ask each address directly.
func _ask_around() -> void:
	var question := ASK.to_utf8_buffer()
	var targets := ["255.255.255.255", "127.0.0.1"]
	for a in home_addresses():
		var base := a.substr(0, a.rfind(".") + 1)
		for i in range(1, 255):
			targets.append(base + str(i))
	for t in targets:
		_finder.set_dest_address(t, FIND_PORT)
		_finder.put_packet(question)


func _process(delta: float) -> void:
	if _joining > 0.0:
		_joining -= delta
		if _joining <= 0.0:
			_drop("No answer. Check your internet and try again." if multiplayer.multiplayer_peer is RelayPeer \
				else "No answer from that game. Check you're both on the same Wi-Fi.")
	for peer in _strangers.keys():
		_strangers[peer] -= delta
		if _strangers[peer] <= 0.0:
			_strangers.erase(peer)
			multiplayer.multiplayer_peer.disconnect_peer(peer)
	if public and hosting() and code != "":
		_announce_wait -= delta
		if _announce_wait <= 0.0:
			_announce_wait = ANNOUNCE_EVERY
			_announce()
	if _http:
		_list_wait -= delta
		if _list_wait <= 0.0:
			_list_wait = LIST_EVERY
			if _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
				_http.request("http" + relay.trim_prefix("ws") + "/rooms?v=%d" % VERSION)
	if _responder:
		while _responder.get_available_packet_count() > 0:
			var question := _responder.get_packet()
			if question == ASK.to_utf8_buffer():
				_responder.set_dest_address(_responder.get_packet_ip(), _responder.get_packet_port())
				_responder.put_packet((ANSWER + JSON.stringify({"name": roster[0].name, "room": _room,
					"players": roster.size(), "max": rules.players, "open": roster.size() < seats()})).to_utf8_buffer())
	if _finder:
		_find(delta)


func _find(delta: float) -> void:
	var changed := false
	_find_wait -= delta
	if _find_wait <= 0.0:
		_find_wait = 2.5
		_ask_around()
	while _finder.get_available_packet_count() > 0:
		var text := _finder.get_packet().get_string_from_utf8()
		var from := _finder.get_packet_ip()
		if not text.begins_with(ANSWER) or text.length() > 300:
			continue
		var info: Variant = JSON.parse_string(text.substr(ANSWER.length()))
		if info is Dictionary:
			games[from] = {"name": clean_name(str(info.get("name", ""))), "players": int(info.get("players", 1)),
				"max": int(info.get("max", Rules.UNLIMITED)),
				"room": info.get("room", from),
				"open": bool(info.get("open", true)), "seen": 0.0}
			changed = true
	for a in games.keys():
		games[a].seen += delta
		if games[a].seen > 8.0:
			games.erase(a)
			changed = true
	if changed:
		games_changed.emit()
