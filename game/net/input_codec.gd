class_name InputCodec
extends RefCounted
## What a client tells the host about its players' controls (see GameSync):
## which of its games it's from (a byte - see GameSync._game_number), then
## 7 bytes a player: their id, the direction held (a byte an axis), and how
## many times in that game they've pressed bomb, interact and an emote
## (each counting on past 255 back to 0) with the emote last picked.
##
## Counts rather than presses: it's sent unreliably, and any message that
## arrives tells the host of every press before it - one lost on the way
## isn't missed, and doesn't hold up the ones after it (see presses_since).

const BYTES_PER_PLAYER := 7
## The held direction's steps: -AXIS_STEPS to AXIS_STEPS an axis.
const AXIS_STEPS := 127


## `controls`: for each player, [id, held direction, bombs, interacts,
## emotes (the counts), the emote last picked].
static func pack(game_number: int, controls: Array[Array]) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_u8(game_number & 0xFF)
	for entry in controls:
		out.put_u8(entry[0])
		var held: Vector2 = entry[1]
		out.put_8(clampi(roundi(held.x * AXIS_STEPS), -AXIS_STEPS, AXIS_STEPS))
		out.put_8(clampi(roundi(held.y * AXIS_STEPS), -AXIS_STEPS, AXIS_STEPS))
		for i in range(2, 6):
			out.put_u8(entry[i] & 0xFF)
	return out.data_array


## Which of the client's games `data` is from (see pack) - -1 if it's empty.
static func game_of(data: PackedByteArray) -> int:
	return data[0] if not data.is_empty() else -1


## The controls in `data` (see pack) - as many whole players as there are.
static func unpack(data: PackedByteArray) -> Array[Array]:
	var controls: Array[Array] = []
	var input := StreamPeerBuffer.new()
	input.data_array = data
	input.seek(mini(1, data.size()))
	while input.get_available_bytes() >= BYTES_PER_PLAYER:
		var id := input.get_u8()
		var held := Vector2(input.get_8(), input.get_8()) / AXIS_STEPS
		controls.append([id, held, input.get_u8(), input.get_u8(), input.get_u8(), input.get_u8()])
	return controls


## How many presses `count` is past `last` (counts go round at 256).
static func presses_since(count: int, last: int) -> int:
	return (count - last) & 0xFF
