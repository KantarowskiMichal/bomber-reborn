class_name ByteWriter
extends RefCounted
## Packs what machines send each other into as few bytes as it needs (see
## ByteReader, which reads it back): numbers in the size the caller picks,
## points and times in the units below. Little-endian, like ByteReader.

## Points (positions in the arena, px) go to an eighth of a pixel, as two
## 16-bit numbers counted from POINT_OFFSET px above and left of the arena's
## corner: room for the biggest level (the level editor's MAX_SIZE tiles) and a
## margin round it. A tile's middle stays exact.
const POINT_UNITS := 8.0
const POINT_OFFSET := 1024.0
## Times (the host's time of play, in seconds - see GameSync) go in ten
## thousandths, as 32-bit numbers; FOREVER is a time that never comes (INF).
const TIME_UNITS := 10000.0
const FOREVER := 0xFFFFFFFF

var _out := StreamPeerBuffer.new()


## What's been written.
func data() -> PackedByteArray:
	return _out.data_array


func size() -> int:
	return _out.get_size()


func u8(value: int) -> void:
	_out.put_u8(value)


func s8(value: int) -> void:
	_out.put_8(value)


func u16(value: int) -> void:
	_out.put_u16(value)


func s16(value: int) -> void:
	_out.put_16(value)


func u32(value: int) -> void:
	_out.put_u32(value)


func s32(value: int) -> void:
	_out.put_32(value)


## Any whole number, in as few bytes as it needs: 1 up to +-63, 2 up to
## +-8191, and so on (zigzag: the sign in the lowest bit; then 7 bits a
## byte, the top bit saying another follows).
func varint(value: int) -> void:
	var left := (value << 1) ^ (value >> 63)
	while left & ~0x7F != 0:
		_out.put_u8((left & 0x7F) | 0x80)
		left = (left >> 7) & 0x01FF_FFFF_FFFF_FFFF  # (shifting in zeros, as for an unsigned number)
	_out.put_u8(left)


## A color, 8 bits a channel.
func color(value: Color) -> void:
	_out.put_u32(value.to_rgba32())


## Half precision: about three significant digits.
func half(value: float) -> void:
	_out.put_half(value)


func f32(value: float) -> void:
	_out.put_float(value)


## A point in the arena (see POINT_UNITS) - one outside the room there is
## lands on its edge.
func point(at: Vector2) -> void:
	_out.put_u16(_point_units(at.x))
	_out.put_u16(_point_units(at.y))


## A tile: 16 bits an axis.
func cell(at: Vector2i) -> void:
	_out.put_16(at.x)
	_out.put_16(at.y)


## A time on the host's clock (see TIME_UNITS) - INF goes as FOREVER.
func time(seconds: float) -> void:
	_out.put_u32(FOREVER if is_inf(seconds) else clampi(roundi(seconds * TIME_UNITS), 0, FOREVER - 1))


func bytes(value: PackedByteArray) -> void:
	_out.put_data(value)


## Text: its length in bytes (16 bits), then the text (UTF-8).
func text(value: String) -> void:
	var utf8 := value.to_utf8_buffer()
	_out.put_u16(mini(utf8.size(), 0xFFFF))
	_out.put_data(utf8.slice(0, 0xFFFF))


## `at` as a client reads it back (see point): on an eighth of a pixel.
static func round_point(at: Vector2) -> Vector2:
	return Vector2(_point_units(at.x), _point_units(at.y)) / POINT_UNITS - Vector2.ONE * POINT_OFFSET


static func _point_units(value: float) -> int:
	return clampi(roundi((value + POINT_OFFSET) * POINT_UNITS), 0, 0xFFFF)
