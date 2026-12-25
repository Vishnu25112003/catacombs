class_name RelayPeer
extends MultiplayerPeerExtension
## Carries a match through the online relay (relay/worker.js), so phones on
## different networks can play. Everything above it works as it does on Wi-Fi.

signal opened(code: String)   # we are the host of this room
signal entered(code: String)  # we are a guest in it
signal failed(reason: String)

const HOST_ID := 1
const KEEPALIVE := 2.0
const SILENCE := 20.0      # seconds without a word before the other side counts as gone
const BACKLOG := 4096      # bytes waiting to be sent before positions are skipped
const SILENT := "The host stopped answering."
const REASONS := {
	4000: "The host ended the game.",
	4001: "No room has that code. Check it with your friend.",
	4002: "That game is full.",
}

var _socket := WebSocketPeer.new()
var _status := CONNECTION_CONNECTING
var _id := 0
var _inbox: Array[Array] = []   # [peer, bytes]
var _heard := {}                # peer -> msec of its last message
var _target := 0
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0
var _next_keepalive := 0
var _shared := PackedByteArray()  # host only: a message waiting to go to _sharers
var _sharers: Array[int] = []


## The address ends in /host, /join/CODE or /play, where the relay decides whether we host.
func start(url: String) -> Error:
	_socket.heartbeat_interval = 10.0
	return _socket.connect_to_url(url)


func _poll() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	_flush()
	_socket.poll()
	while _socket.get_available_packet_count() > 0:
		var b := _socket.get_packet()
		if _socket.was_string_packet():
			_on_notice(b.get_string_from_utf8())
		else:
			_on_frame(b)
		if _status == CONNECTION_DISCONNECTED:
			return  # a listener closed us
	if _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_fail(REASONS.get(_socket.get_close_code(), "The online connection was lost. Check your internet."))
	elif _status == CONNECTION_CONNECTED:
		_check_silence()


func _on_notice(text: String) -> void:
	if text.begins_with("code ") and _id == 0:
		_id = HOST_ID
		_status = CONNECTION_CONNECTED
		_socket.set_no_delay(true)
		opened.emit(text.substr(5))
	elif text.begins_with("room ") and _id == 0:
		entered.emit(text.substr(5))
	elif text.begins_with("id ") and _id == 0:
		_id = int(text.substr(3))
		_status = CONNECTION_CONNECTED
		_socket.set_no_delay(true)
		_welcome(HOST_ID)
	elif text.begins_with("+") and _id == HOST_ID:
		_welcome(int(text.substr(1)))
	elif text.begins_with("-") and _id == HOST_ID:
		_forget(int(text.substr(1)))


func _on_frame(b: PackedByteArray) -> void:
	var from := HOST_ID
	if _id == HOST_ID:
		if b.size() < 4:
			return
		from = b.decode_u32(0)
		b = b.slice(4)
	if not _heard.has(from):
		return
	_heard[from] = Time.get_ticks_msec()
	if not b.is_empty():  # empty means "still here"
		_inbox.append([from, b])


## Lists our room for everyone, or refreshes what the list says.
func announce(info: Dictionary) -> void:
	if _status == CONNECTION_CONNECTED and _id == HOST_ID:
		_socket.send_text("info " + JSON.stringify(info))


func _check_silence() -> void:
	var now := Time.get_ticks_msec()
	if now >= _next_keepalive:
		_next_keepalive = now + int(KEEPALIVE * 1000.0)
		for peer in _heard:
			_send(peer, PackedByteArray())
	for peer in _heard.keys():
		if now - _heard[peer] > SILENCE * 1000.0:
			if _id == HOST_ID:
				_disconnect_peer(peer, false)
			else:
				_fail(SILENT)
				return


func _welcome(peer: int) -> void:
	_heard[peer] = Time.get_ticks_msec()
	peer_connected.emit(peer)


func _forget(peer: int) -> void:
	if _heard.erase(peer):
		_inbox = _inbox.filter(func(p): return p[0] != peer)
		peer_disconnected.emit(peer)


func _fail(reason: String) -> void:
	_close()
	failed.emit(reason)


func _send(peer: int, b: PackedByteArray) -> Error:
	if _id != HOST_ID:
		return _socket.send(b)
	if _sharers.is_empty() or b != _shared or peer in _sharers:
		_flush()
		_shared = b
	_sharers.append(peer)
	return OK


## The same message for many guests goes up once; the relay copies it out.
func _flush() -> void:
	if _sharers.is_empty():
		return
	var head := PackedByteArray()
	if _sharers.size() == 1:
		head.resize(4)
		head.encode_u32(0, _sharers[0])
	else:
		head.resize(5 + 4 * _sharers.size())
		head[4] = _sharers.size()
		for i in _sharers.size():
			head.encode_u32(5 + 4 * i, _sharers[i])
	_sharers.clear()
	_socket.send(head + _shared)


func _put_packet_script(b: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	# On a slow link an old position is worthless: skip it instead of queueing it.
	if _mode != TRANSFER_MODE_RELIABLE and _socket.get_current_outbound_buffered_amount() > BACKLOG:
		return OK
	if _target > 0:
		return _send(_target, b)
	for peer in _heard:
		if peer != -_target:
			_send(peer, b)
	return OK


func _get_packet_script() -> PackedByteArray:
	return _inbox.pop_front()[1] if not _inbox.is_empty() else PackedByteArray()


func _disconnect_peer(peer: int, force: bool) -> void:
	if _id != HOST_ID or not _heard.has(peer):
		return
	_flush()
	_socket.send_text("-%d" % peer)
	if force:
		_heard.erase(peer)
	else:
		_forget(peer)


func _close() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	_flush()
	_status = CONNECTION_DISCONNECTED
	_inbox.clear()
	_heard.clear()
	_socket.close()
	_socket.poll()  # sends the goodbye now; nobody polls us afterwards


func _get_available_packet_count() -> int: return _inbox.size()
func _get_packet_peer() -> int: return _inbox[0][0] if not _inbox.is_empty() else 0
func _get_packet_channel() -> int: return 0
func _get_packet_mode() -> TransferMode: return TRANSFER_MODE_RELIABLE
func _get_max_packet_size() -> int: return 8000
func _get_connection_status() -> ConnectionStatus: return _status
func _get_unique_id() -> int: return _id
func _is_server() -> bool: return _id == HOST_ID
func _is_server_relay_supported() -> bool: return false
func _set_target_peer(peer: int) -> void: _target = peer
func _set_transfer_mode(mode: TransferMode) -> void: _mode = mode
func _get_transfer_mode() -> TransferMode: return _mode
func _set_transfer_channel(channel: int) -> void: _channel = channel
func _get_transfer_channel() -> int: return _channel
