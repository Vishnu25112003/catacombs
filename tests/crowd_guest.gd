extends "res://scripts/autoload/net.gd"
## A guest without a screen: speaks the real messages, wanders about and counts what it is sent.

var seen := 0
var ended := false
var _seq := 0
var _way := Vector2.RIGHT


func _physics_process(_delta: float) -> void:
	if not playing:
		return
	_seq += 1
	if _seq % 40 == 0:
		_way = Vector2([-1.0, 1.0].pick_random(), [-1.0, 0.0].pick_random())
	if _seq % input_gap() == 0:
		var i := Intent.new()
		i.move = _way
		i.aim = Vector2(_way.x, 0)
		i.fire = _seq % 240 < 30
		var n := mini(4, input_gap() + 2)
		var b := PackedByteArray()
		b.resize(9)  # no moment to judge shots by
		b.encode_u32(0, _seq)
		b[4] = n
		for k in n:
			b.append_array(Wire.pack_intent(i))
		guest_input.rpc_id(1, b)


@rpc("authority", "reliable")
func _begin(list: Array, chosen: Dictionary) -> void:
	lineup = list
	rules = Rules.clean(chosen)
	playing = true


@rpc("authority", "unreliable")
func snapshot(b: PackedByteArray) -> void:
	seen += int(Wire.read_snapshot(b).get("fighters", []).size() == lineup.size())


@rpc("authority", "reliable", "call_remote", 2)
func finished(_kills: PackedInt32Array, _deaths: PackedInt32Array) -> void:
	playing = false
	ended = true
