class_name InputCodec
extends RefCounted
## What a client tells the host about its players' controls (see GameSync):
## which of its games it's from (a byte - see GameSync._game_number), the
## newest snapshot it's got (its number, 0 for none - see
## SnapshotWriter.confirm), then for each of its players: their id, how many
## times in that game they've picked an emote (counting on past 255 back to
## 0) with the emote last picked, and their commands - their controls each
## tick (see InputQueue) - from the oldest the host hasn't said it used to
## the newest: that one's number, then the commands as runs, oldest first.
## A run is a byte - how many ticks (up to MAX_RUN), and whether bomb and
## interact were pressed on its first - and the direction held all along
## (a byte an axis).
##
## It's sent unreliably: each command goes again and again till the host
## says it used it, so one lost on the way isn't missed, and doesn't hold up
## the ones after it. Emotes are counted for the same reason (see
## presses_since).

## The game's number and the snapshot's.
const HEADER_BYTES := 3
## A player's id, emote count, emote, newest command's number and how many
## runs.
const PLAYER_BYTES := 6
const RUN_BYTES := 3
## Ticks in one run at most; a run's byte has bits for the presses above.
const MAX_RUN := 63
const RUN_BOMB := 0x40
const RUN_INTERACT := 0x80
## The held direction's steps: -AXIS_STEPS to AXIS_STEPS an axis.
const AXIS_STEPS := 127
## Commands sent for a player at most (the newest).
const MAX_COMMANDS := 64


## `players`: for each, [id, emote count, emote last picked, the newest
## command's number, the commands (PlayerInput) - oldest first, the newest
## last].
static func pack(game_number: int, snapshot: int, players: Array) -> PackedByteArray:
	var out := ByteWriter.new()
	out.u8(game_number & 0xFF)
	out.u16(snapshot & 0xFFFF)
	for entry: Array in players:
		var commands: Array = entry[4].slice(-MAX_COMMANDS)
		var runs := _runs(commands)
		out.u8(entry[0])
		out.u8(entry[1] & 0xFF)
		out.u8(entry[2] & 0xFF)
		out.u16(entry[3] & 0xFFFF)
		out.u8(runs.size())
		for run: Array in runs:
			var first: PlayerInput = run[1]
			out.u8(run[0] | (RUN_BOMB if first.bomb else 0) | (RUN_INTERACT if first.interact else 0))
			out.s8(clampi(roundi(first.held.x * AXIS_STEPS), -AXIS_STEPS, AXIS_STEPS))
			out.s8(clampi(roundi(first.held.y * AXIS_STEPS), -AXIS_STEPS, AXIS_STEPS))
	return out.data()


## The runs `commands` make: [ticks, the first's controls] each - a press
## starts one.
static func _runs(commands: Array) -> Array[Array]:
	var runs: Array[Array] = []
	for command: PlayerInput in commands:
		var last: Array = runs[-1] if not runs.is_empty() else []
		var held := _sent_held(command.held)
		if not last.is_empty() and last[0] < MAX_RUN and not command.bomb and not command.interact \
				and _sent_held(last[1].held) == held:
			last[0] += 1
		else:
			runs.append([1, command])
	return runs


## `held` as it comes out the other end.
static func _sent_held(held: Vector2) -> Vector2i:
	return Vector2i(clampi(roundi(held.x * AXIS_STEPS), -AXIS_STEPS, AXIS_STEPS),
		clampi(roundi(held.y * AXIS_STEPS), -AXIS_STEPS, AXIS_STEPS))


## Which of the client's games `data` is from (see pack) - -1 if it's empty.
static func game_of(data: PackedByteArray) -> int:
	return data[0] if not data.is_empty() else -1


## The newest snapshot the client had when it sent `data` - 0 for none (or
## if it's cut short).
static func snapshot_of(data: PackedByteArray) -> int:
	return data.decode_u16(1) if data.size() >= HEADER_BYTES else 0


## The players in `data` (see pack) - as many whole ones as there are: [id,
## emote count, emote, commands - [number, PlayerInput] each, oldest first].
static func unpack(data: PackedByteArray) -> Array[Array]:
	var players: Array[Array] = []
	var input := ByteReader.new(data)
	input.bytes(HEADER_BYTES)
	while input.left() >= PLAYER_BYTES:
		var id := input.u8()
		var emotes := input.u8()
		var emote := input.u8()
		var newest := input.u16()
		var runs: Array[Array] = []
		var ticks := 0
		for i in input.u8():
			var bits := input.u8()
			var held := Vector2(input.s8(), input.s8()) / AXIS_STEPS
			runs.append([bits & MAX_RUN, bits, held])
			ticks += bits & MAX_RUN
		if input.short:
			break
		var commands: Array[Array] = []
		var number := newest - ticks
		for run: Array in runs:
			for i in run[0]:
				number += 1
				var first: bool = i == 0
				commands.append([number & 0xFFFF, PlayerInput.new(run[2], first and run[1] & RUN_BOMB != 0,
					first and run[1] & RUN_INTERACT != 0)])
		players.append([id, emotes, emote, commands])
	return players


## How many presses `count` is past `last` (counts go round at 256).
static func presses_since(count: int, last: int) -> int:
	return (count - last) & 0xFF
