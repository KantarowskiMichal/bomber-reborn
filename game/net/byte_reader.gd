class_name ByteReader
extends RefCounted
## Reads back what a ByteWriter packed, in the same order. Reading past the
## end gives zeros and sets `short` - a message cut short is then ignored -
## rather than printing errors.

## Something was read past the end.
var short := false
var _data: PackedByteArray
var _at := 0


func _init(data: PackedByteArray) -> void:
	_data = data


## Bytes not read yet.
func left() -> int:
	return _data.size() - _at


func u8() -> int:
	return _data.decode_u8(_at - 1) if _take(1) else 0


func s8() -> int:
	return _data.decode_s8(_at - 1) if _take(1) else 0


func u16() -> int:
	return _data.decode_u16(_at - 2) if _take(2) else 0


func s16() -> int:
	return _data.decode_s16(_at - 2) if _take(2) else 0


func u32() -> int:
	return _data.decode_u32(_at - 4) if _take(4) else 0


func s32() -> int:
	return _data.decode_s32(_at - 4) if _take(4) else 0


## A whole number (see ByteWriter.varint).
func varint() -> int:
	var value := 0
	var shift := 0
	while shift < 64:
		var byte := u8()
		value |= (byte & 0x7F) << shift
		if byte & 0x80 == 0:
			break
		shift += 7
	return ((value >> 1) & 0x7FFF_FFFF_FFFF_FFFF) ^ -(value & 1)


func color() -> Color:
	return Color.hex(u32())


func half() -> float:
	return _data.decode_half(_at - 2) if _take(2) else 0.0


func f32() -> float:
	return _data.decode_float(_at - 4) if _take(4) else 0.0


## A point in the arena (see ByteWriter.point).
func point() -> Vector2:
	var x := u16()
	var y := u16()
	return Vector2(x, y) / ByteWriter.POINT_UNITS - Vector2.ONE * ByteWriter.POINT_OFFSET


func cell() -> Vector2i:
	var x := s16()
	return Vector2i(x, s16())


## A time on the host's clock (see ByteWriter.time): seconds, INF for FOREVER.
func time() -> float:
	var units := u32()
	return INF if units == ByteWriter.FOREVER else units / ByteWriter.TIME_UNITS


func bytes(count: int) -> PackedByteArray:
	return _data.slice(_at - count, _at) if _take(count) else PackedByteArray()


## Text (see ByteWriter.text).
func text() -> String:
	return bytes(u16()).get_string_from_utf8()


func _take(count: int) -> bool:
	if count > left():
		short = true
		_at = _data.size()
		return false
	_at += count
	return true
