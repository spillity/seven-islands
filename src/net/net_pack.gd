class_name NetPack
extends RefCounted
## The words computers use in Online mode: what a packet looks like, packed
## small. Everything read here came from somebody else's computer, so nothing
## is trusted: a short or silly packet reads as `bad`, never as a crash.
##
## A packet is a row of chunks, each a type byte and its fields. One packet a
## tick carries all a player has to say (see Online._send).

const PROTO := 1                   ## change it with any change of the format

enum { PLAYER = 1, VEHICLES, CARS, PEOPLE, SHOT = 10, HIT, RUN_OVER, DOWN, PERSON_HIT, PERSON_FELL, CLAIM, DENY, DENT, CAR_SHOT,
	GAME = 40, GAME_ASK,               ## src/net/games/
	BUMP = 70, MORE }                  ## friends' cars meeting; where I sit and the trip I am on (Chalo)

## Every vehicle that can be drawn or driven, by number. Add at the end only.
const EXTRA_KINDS := ["scooter", "motorbike", "taxi", "hatch", "tempo", "auto", "police_jeep", "team_bus", "car", "bike", "bus"]
const GUNS := ["", "katta", "revolver", "pistol", "donali", "fist",
	"machhar", "dhamaka", "sarkari", "teen_patti", "doorbeen", "ladi", "rocket"]   ## add at the end only
const PARTS := ["body", "head", "legs", "car"]
const REACH := 20000.0             ## m: no place on the map is further out

static var _kinds := PackedStringArray()


static func kinds() -> PackedStringArray:
	if _kinds.is_empty():
		for k: String in EXTRA_KINDS:
			_kinds.append(k)
		for id in VehicleRoster.ids():
			if not _kinds.has(id):
				_kinds.append(id)
	return _kinds


static func kind_no(kind: String) -> int:
	return maxi(kinds().find(kind), 0)


# ------------------------------------------------------------------ writing

class Writer:
	var b := StreamPeerBuffer.new()

	func u8(v: int) -> void: b.put_u8(clampi(v, 0, 255))
	func u16(v: int) -> void: b.put_u16(v & 0xffff)
	func u32(v: int) -> void: b.put_u32(v & 0xffffffff)
	func f32(v: float) -> void: b.put_float(v)
	## -1..1 in a byte
	func unit(v: float) -> void: b.put_8(roundi(clampf(v, -1.0, 1.0) * 127.0))
	func angle(v: float) -> void: b.put_u16(roundi(fposmod(v, TAU) / TAU * 65535.0) & 0xffff)
	## a speed or a push, up to 320 to a centimetre
	func small(v: float) -> void: b.put_16(roundi(clampf(v, -320.0, 320.0) * 100.0))
	func pos(p: Vector3) -> void:
		b.put_float(p.x)
		b.put_16(roundi(clampf(p.y, -320.0, 320.0) * 100.0))
		b.put_float(p.z)
	func vec(v: Vector3) -> void:
		small(v.x)
		small(v.y)
		small(v.z)
	func quat(q: Quaternion) -> void:
		for x: float in [q.x, q.y, q.z, q.w]:
			b.put_16(roundi(clampf(x, -1.0, 1.0) * 32767.0))
	## a chunk of its own, with its length in front
	func chunk(data: PackedByteArray) -> void:
		b.put_u16(data.size())
		b.put_data(data)
	func size() -> int: return b.get_size()
	func bytes() -> PackedByteArray: return b.data_array


# ------------------------------------------------------------------ reading

class Reader:
	var b := StreamPeerBuffer.new()
	var bad := false

	func _init(data: PackedByteArray) -> void:
		b.data_array = data

	var last := 0                 ## the byte read last by u8()

	func left() -> int:
		return b.get_available_bytes()

	func _has(n: int) -> bool:
		if bad or b.get_available_bytes() < n:
			bad = true
		return not bad

	func u8() -> int:
		last = b.get_u8() if _has(1) else 0
		return last
	func u16() -> int: return b.get_u16() if _has(2) else 0
	func u32() -> int: return b.get_u32() if _has(4) else 0
	func f32() -> float: return _sane(b.get_float()) if _has(4) else 0.0
	func unit() -> float: return b.get_8() / 127.0 if _has(1) else 0.0
	func angle() -> float: return b.get_u16() / 65535.0 * TAU if _has(2) else 0.0
	func small() -> float: return b.get_16() / 100.0 if _has(2) else 0.0
	func pos() -> Vector3: return Vector3(f32(), small(), f32())
	func vec() -> Vector3: return Vector3(small(), small(), small())
	func quat() -> Quaternion:
		if not _has(8):
			return Quaternion.IDENTITY
		var q := Quaternion(b.get_16() / 32767.0, b.get_16() / 32767.0, b.get_16() / 32767.0, b.get_16() / 32767.0)
		return q.normalized() if q.length_squared() > 0.5 else Quaternion.IDENTITY
	func chunk() -> Reader:
		var n := u16()
		if not _has(n):
			return Reader.new(PackedByteArray())
		return Reader.new(b.get_data(n)[1])
	func kind() -> String:
		var i := u8()
		var all := NetPack.kinds()
		if i >= all.size():
			bad = true
			return "hatch"
		return all[i]
	func gun() -> String: return NetPack.GUNS[mini(u8(), NetPack.GUNS.size() - 1)]
	func part() -> String: return NetPack.PARTS[mini(u8(), NetPack.PARTS.size() - 1)]

	func _sane(v: float) -> float:
		if not is_finite(v) or absf(v) > NetPack.REACH:
			bad = true
			return 0.0
		return v


## A name as others will see it: one line, no control characters, not long.
static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	return out.left(16).strip_edges()
