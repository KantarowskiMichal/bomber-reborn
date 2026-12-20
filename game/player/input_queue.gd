class_name InputQueue
extends RefCounted
## Online, on the host: a player's controls from their own machine, one set
## for each of its ticks (a command: PlayerInput, numbered - see GameSync,
## InputCodec), waiting to be used. Each is used once, in order: one a tick
## (see take), so the player moves here just as their machine showed them
## moving (see Player.predict) - only later. Late ones aren't made up: with
## none waiting the player stands still that tick, and catches up when they
## come (two a tick while more than CATCH_UP_ABOVE wait).

## While more than this many wait, two go each tick.
const CATCH_UP_ABOVE := 3
## At most this many wait; past that the oldest go unused.
const MAX_WAITING := 64

## The newest command used (its number - see GameSync), -1 for none yet:
## the host tells the machine (SnapshotCodec), which goes on from there.
var used := -1
## The direction held in the newest command used.
var held := Vector2.ZERO
## The newest command come (-1 for none yet): older ones coming again (each
## goes a few times, one may be lost) are let go.
var _newest := -1
var _waiting: Array[Array] = []  # [number, PlayerInput], oldest first


## Command `number` came (`controls`): it waits its turn - unless it's one
## we already have.
func add(number: int, controls: PlayerInput) -> void:
	if _newest >= 0 and not is_after(number, _newest):
		return
	_newest = number
	_waiting.append([number, controls])
	if _waiting.size() > MAX_WAITING:
		_waiting.pop_front()


## The next command after the newest come (for controls fed in one at a
## time - a test, a tool).
func push(controls: PlayerInput) -> void:
	add((_newest + 1) & 0xFFFF, controls)


## This tick's commands: none if none wait, two while too many do, else
## one - each used up.
func take() -> Array[PlayerInput]:
	var taken: Array[PlayerInput] = []
	for i in (2 if _waiting.size() > CATCH_UP_ABOVE else mini(_waiting.size(), 1)):
		var entry: Array = _waiting.pop_front()
		used = entry[0]
		held = (entry[1] as PlayerInput).held
		taken.append(entry[1])
	return taken


## Uses up every command waiting, doing nothing with them (the player can't
## act - the countdown, say).
func drop_all() -> void:
	if not _waiting.is_empty():
		used = _waiting[-1][0]
		held = (_waiting[-1][1] as PlayerInput).held
		_waiting.clear()


## Starts over: commands numbered afresh (a new game on the machine, or the
## machine back after a dropped connection).
func reset() -> void:
	used = -1
	held = Vector2.ZERO
	_newest = -1
	_waiting.clear()


## How many wait.
func waiting() -> int:
	return _waiting.size()


## Whether command number `a` comes after `b` (numbers go round at 0xFFFF).
static func is_after(a: int, b: int) -> bool:
	var ahead := (a - b) & 0xFFFF
	return ahead != 0 and ahead < 0x8000
