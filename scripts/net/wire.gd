class_name Wire
extends RefCounted
## Compact binary formats for the two streams sent many times a second.

const INTENT_BYTES := 5
const FIGHTER_BYTES := 40
const HEADER_BYTES := 13


static func pack_intent(i: Intent) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(INTENT_BYTES)
	b.encode_s8(0, roundi(clampf(i.move.x, -1.0, 1.0) * 127.0))
	b.encode_s8(1, roundi(clampf(i.move.y, -1.0, 1.0) * 127.0))
	b.encode_u16(2, _angle(i.aim))
	b[4] = int(i.fire) | int(i.throw_pot) << 1 | int(i.swap) << 2 | int(i.reload) << 3 | int(i.bash) << 4
	return b


static func read_intent(b: PackedByteArray, at: int, into: Intent) -> void:
	into.move = Vector2(b.decode_s8(at), b.decode_s8(at + 1)) / 127.0
	into.move = into.move.clamp(-Vector2.ONE, Vector2.ONE)
	into.aim = Vector2.from_angle(b.decode_u16(at + 2) / 65536.0 * TAU)
	into.fire = b[at + 4] & 1
	into.throw_pot = b[at + 4] & 2
	into.swap = b[at + 4] & 4
	into.reload = b[at + 4] & 8
	into.bash = b[at + 4] & 16


static func _angle(v: Vector2) -> int:
	return int(fposmod(v.angle(), TAU) / TAU * 65536.0) & 0xffff


static func pack_snapshot(tick: int, time_left: float, fighters: Array[Fighter], pickups: Array, acks: Dictionary, guessed := {}) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	var piles := 0  # two bits for each pickup
	for i in pickups.size():
		piles |= pickups[i].count << i * 2
	s.put_u32(tick)
	s.put_float(time_left)
	s.put_u32(piles)
	s.put_u8(fighters.size())
	var ids := Weapons.DEFS.keys()
	for f in fighters:
		var slot := f.slots[f.active]
		s.put_u8(int(f.alive) | int(f.thrusting) << 1 | int(f.grounded) << 2 | f.active << 3 | int(f.crouching) << 4 | int(guessed.get(f.id, false)) << 5)
		s.put_float(f.position.x)
		s.put_float(f.position.y)
		s.put_float(f.velocity.x)
		s.put_float(f.velocity.y)
		s.put_float(f.fuel)
		s.put_u16(_angle(f.intent.aim))
		s.put_u16(clampi(ceili(f.health * 10.0), 0, 65535))
		s.put_u8(clampi(ceili(f.shield * 50.0), 0, 255))
		s.put_u8(clampi(ceili(f.reload_left * 50.0), 0, 255))
		s.put_u16(f.kills)
		s.put_u16(f.deaths)
		s.put_u8(ids.find(f.slots[0].id))
		s.put_u8(ids.find(f.slots[1].id) if f.slots.size() > 1 else 255)
		s.put_u8(slot.mag)
		s.put_u8(mini(slot.reserve, 255))
		s.put_u8(f.pots | f.dash << 2)  # at most 3 and 30
		s.put_u32(acks.get(f.id, 0))
	return s.data_array


## Returns {} if the packet is malformed.
static func read_snapshot(b: PackedByteArray) -> Dictionary:
	if b.size() < HEADER_BYTES or b.size() != HEADER_BYTES + b[12] * FIGHTER_BYTES:
		return {}
	var s := StreamPeerBuffer.new()
	s.data_array = b
	var out := {"tick": s.get_u32(), "time_left": s.get_float(), "piles": s.get_u32(), "fighters": []}
	var ids := Weapons.DEFS.keys()
	for i in s.get_u8():
		var flags := s.get_u8()
		var st := {"alive": bool(flags & 1), "thrusting": bool(flags & 2), "grounded": bool(flags & 4), "active": flags >> 3 & 1, "crouching": bool(flags & 16), "guessed": bool(flags & 32)}
		st.pos = Vector2(s.get_float(), s.get_float())
		st.vel = Vector2(s.get_float(), s.get_float())
		st.fuel = s.get_float()
		st.angle = s.get_u16() / 65536.0 * TAU
		st.health = s.get_u16() / 10.0
		st.shield = s.get_u8() / 50.0
		st.reload = s.get_u8() / 50.0
		st.kills = s.get_u16()
		st.deaths = s.get_u16()
		var first := s.get_u8()
		var second := s.get_u8()
		var mag := s.get_u8()
		var reserve := s.get_u8()
		var both := s.get_u8()
		st.pots = both & 3
		st.dash = both >> 2
		st.ack = s.get_u32()
		var slots: Array[Dictionary] = []
		for w in [first, second]:
			if w < ids.size():
				slots.append({"id": ids[w], "mag": mag, "reserve": reserve})
		if slots.is_empty():
			return {}
		st.slots = slots
		st.active = mini(st.active, slots.size() - 1)
		out.fighters.append(st)
	return out
