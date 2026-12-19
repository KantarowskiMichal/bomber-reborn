class_name EventCodec
extends RefCounted
## What happens in a round (Arena.report: a bomb placed, a crate broken,
## someone dying...), packed for the clients (see GameSync): the event's
## number - its place in EVENTS - then a byte of its yes/no fields' bits (if
## it has any), then its other fields in the order EVENTS gives them, each
## as small as its type allows. A field the host left out goes as its type's
## nothing (false, 0, an empty list...), as the client reads them anyway.
##
## An event EVENTS doesn't list, or one with a field it doesn't know or of
## another type, goes as it is (OTHER: its name, then Godot's encoding of
## it) - bigger, but just as good. A test checks every report is listed.

## Fields' types, by the letter after a field's name in EVENTS:
## C a tile (Vector2i - a byte an axis, -128 to 127), P a point in the arena
## (Vector2 - ByteWriter.point), D a direction (Vector2, half precision),
## I a whole number (ByteWriter.varint), B yes or no (a bit), T seconds or
## any other fraction (half precision - for showing), K a color (8 bits a
## channel), S text, L a list of tiles, Q a list of points, A anything
## (Godot's encoding).
const EVENTS := {
	"bomb": "id:I cell:C range:I color:K fuse:T owner:I super:B remote:B void:B quiet:B",
	"explosion": "id:I center:C range:I pierce:B super:B mega:B big:B",
	"void_blast": "id:I center:C",
	"bomb_fell": "id:I cell:C",
	"bomb_defused": "id:I",
	"block": "cell:C smashed:B",
	"powerup": "cell:C type:I",
	"powerup_gone": "cell:C",
	"powerup_knock": "cell:C from:P to:C type:I",
	"powerup_magnet": "cell:C player:I",
	"death": "player:I kind:S cell:C wind:D style:I seed:I",
	"respawn": "player:I cell:C",
	"corpse_hit": "player:I style:I seed:I",
	"force_field": "player:I",
	"clone": "source:I cell:C id:I",
	"player_launch": "player:I pad:C target:C",
	"launch": "cell:C",
	"teleport": "from:P to:P bounces:Q player:I bomb:I",
	"void": "cell:C",
	"gas": "cell:C",
	"gas_back": "cells:L",
	"storm": "cell:C warning:T",
	"airdrop": "cell:C type:I",
	"button": "cell:C pressed:B on:B timer:T",
	"channel": "channel:I on:B",
	"gate": "cell:C open:B",
	"vent": "cell:C radius:T interval:T amount:I life:T color:K",
	"vent_puff": "cell:C cells:L",
	"vent_gone": "cell:C",
	"spawner": "cell:C steps:A",
	"bridge_crack": "cell:C time:T",
	"bridge": "cell:C up:B time:T",
	"sky_drop": "kind:I cell:C warning:T",
	"void_hop": "from:C to:C time:T",
	"snail": "at:P",
	"tag": "free:I left:T safe:T",
	"fog": "cell:C",
	"laser": "at:P warning:T",
	"mine": "cell:C owner:I color:K",
	"mine_gone": "cell:C",
	"decoy": "id:I player:I at:P",
	"decoy_gone": "id:I",
	"smoke": "cell:C radius:T time:T",
	"shockwave": "at:P",
	"swap": "a:I b:I time:T",
	"curse_grenade": "from:P player:I type:I",
	"orbital": "cell:C radius:T delay:T",
	"item_missile": "cell:C warning:T",
	"portal": "cell:C id:I color:K",
	"portal_gone": "cell:C",
}
## The number of an event EVENTS doesn't list (or can't pack).
const OTHER := 0xFF
## Events that only show something for a moment (a flash, a ring, a
## launcher firing) and change nothing a client keeps: they go unreliably
## (see NetSession.send_arena_event) - one lost is a moment not shown, and
## doesn't hold up the events after it. (Not a corpse's hit: the body would
## lie there for the rest of the round. Not smoke: it hides players.)
const SHOW_ONLY: Array[String] = ["force_field", "launch", "teleport", "shockwave", "swap"]

## EVENTS read once: name -> [number, [[field, type], ...] (yes/no fields
## first)], and the names by number.
static var _formats: Dictionary = {}
static var _names: Array[String] = []
## Events that went as OTHER, so far (each is logged the first time).
static var unpacked_kinds: Dictionary = {}


## The event `kind` with its `data`, packed.
static func pack(kind: String, data: Dictionary) -> PackedByteArray:
	var format: Array = _format(kind)
	if format.is_empty() or not _fits(format[1], data):
		return _pack_other(kind, data)
	var out := ByteWriter.new()
	out.u8(format[0])
	var bits := 0
	var bit := 0
	for field: Array in format[1]:
		if field[1] == "B":
			if data.get(field[0], false):
				bits |= 1 << bit
			bit += 1
	if bit > 0:
		out.u8(bits)
	for field: Array in format[1]:
		if field[1] != "B":
			_write(out, field[1], data.get(field[0], _nothing(field[1])))
	return out.data()


## An event read back: [kind, data] - [] if it doesn't add up.
static func unpack(bytes: PackedByteArray) -> Array:
	var input := ByteReader.new(bytes)
	var number := input.u8()
	if number == OTHER:
		var kind := input.text()
		var data: Variant = bytes_to_var(input.bytes(input.left())) if not input.short else null
		return [kind, data] if data is Dictionary else []
	_format("")  # (read EVENTS, if not yet)
	if number >= _names.size():
		return []
	var kind := _names[number]
	var fields: Array = _formats[kind][1]
	var data := {}
	var bits := 0
	var has_bits := fields.any(func(field: Array) -> bool: return field[1] == "B")
	if has_bits:
		bits = input.u8()
	var bit := 0
	for field: Array in fields:
		if field[1] == "B":
			data[field[0]] = bits & (1 << bit) != 0
			bit += 1
		else:
			data[field[0]] = _read(input, field[1])
	return [] if input.short or input.left() > 0 else [kind, data]


## Whether an event packs into the small form (else it goes as OTHER).
static func packs_small(kind: String, data: Dictionary) -> bool:
	var format: Array = _format(kind)
	return not format.is_empty() and _fits(format[1], data)


static func _format(kind: String) -> Array:
	if _formats.is_empty():
		for name: String in EVENTS:
			var fields: Array = []
			for spec: String in (EVENTS[name] as String).split(" "):
				fields.append(Array(spec.split(":")))
			# (yes/no fields first, so their bits come before the rest)
			var bools := fields.filter(func(field: Array) -> bool: return field[1] == "B")
			var rest := fields.filter(func(field: Array) -> bool: return field[1] != "B")
			_formats[name] = [_names.size(), bools + rest]
			_names.append(name)
	return _formats.get(kind, [])


## Whether every field of `data` is in `fields`, of the type it says.
static func _fits(fields: Array, data: Dictionary) -> bool:
	if data.size() > fields.size():
		return false
	var found := 0
	for field: Array in fields:
		if data.has(field[0]):
			found += 1
			if not _is_of(field[1], data[field[0]]):
				return false
	return found == data.size()


static func _is_of(type: String, value: Variant) -> bool:
	match type:
		"C":
			return value is Vector2i and _is_small_cell(value)
		"P":
			return value is Vector2 and (value as Vector2).is_finite() \
				and ByteWriter.round_point(value).distance_to(value) < 0.1
		"D":
			return value is Vector2
		"I":
			return value is int
		"B":
			return value is bool
		"T":
			return value is float or value is int
		"K":
			return value is Color
		"S":
			return value is String or value is StringName
		"L":
			return value is Array and (value as Array).size() <= 0xFFFF \
				and (value as Array).all(func(cell: Variant) -> bool: return cell is Vector2i and _is_small_cell(cell))
		"Q":
			return value is PackedVector2Array and (value as PackedVector2Array).size() <= 0xFFFF \
				and Array(value).all(func(at: Vector2) -> bool: return _is_of("P", at))
	return true  # (A: anything)


static func _is_small_cell(cell: Vector2i) -> bool:
	return cell.x >= -128 and cell.x <= 127 and cell.y >= -128 and cell.y <= 127


## What a field the host left out goes as.
static func _nothing(type: String) -> Variant:
	match type:
		"C":
			return Vector2i.ZERO
		"P", "D":
			return Vector2.ZERO
		"I":
			return 0
		"T":
			return 0.0
		"K":
			return Color.WHITE
		"S":
			return ""
		"L":
			return []
		"Q":
			return PackedVector2Array()
	return null


static func _write(out: ByteWriter, type: String, value: Variant) -> void:
	match type:
		"C":
			out.s8(value.x)
			out.s8(value.y)
		"P":
			out.point(value)
		"D":
			out.half(value.x)
			out.half(value.y)
		"I":
			out.varint(value)
		"T":
			out.half(value)
		"K":
			out.color(value)
		"S":
			out.text(value)
		"L":
			out.u16(value.size())
			for cell: Vector2i in value:
				out.s8(cell.x)
				out.s8(cell.y)
		"Q":
			out.u16(value.size())
			for at: Vector2 in value:
				out.point(at)
		_:
			var bytes := var_to_bytes(value)
			out.u16(mini(bytes.size(), 0xFFFF))
			out.bytes(bytes.slice(0, 0xFFFF))


static func _read(input: ByteReader, type: String) -> Variant:
	match type:
		"C":
			var x := input.s8()
			return Vector2i(x, input.s8())
		"P":
			return input.point()
		"D":
			var x := input.half()
			return Vector2(x, input.half())
		"I":
			return input.varint()
		"T":
			return input.half()
		"K":
			return input.color()
		"S":
			return input.text()
		"L":
			var cells: Array[Vector2i] = []
			for i in input.u16():
				var x := input.s8()
				cells.append(Vector2i(x, input.s8()))
			return cells
		"Q":
			var points := PackedVector2Array()
			for i in input.u16():
				points.append(input.point())
			return points
	return bytes_to_var(input.bytes(input.u16()))


static func _pack_other(kind: String, data: Dictionary) -> PackedByteArray:
	if not unpacked_kinds.has(kind):
		Log.warn("EventCodec", "\"%s\" doesn't fit EVENTS - it goes as it is: %s" % [kind, data])
	unpacked_kinds[kind] = unpacked_kinds.get(kind, 0) + 1
	var out := ByteWriter.new()
	out.u8(OTHER)
	out.text(kind)
	out.bytes(var_to_bytes(data))
	return out.data()
