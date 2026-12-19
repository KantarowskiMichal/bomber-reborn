class_name SendPacer
extends RefCounted
## When to send what's sent unreliably and only matters while it's new (a
## snapshot, a client's controls - see GameSync): each time there's a chance
## to send, should_send says whether to. Something new always goes; then
## the same `repeats` times more (one may be lost), and after that only
## every `idle_interval` seconds - while nothing changes (paused, say),
## almost nothing goes out.

var repeats: int
var idle_interval: float
var _last := PackedByteArray()
var _repeats_left := 0
var _since_sent := 0.0


func _init(repeat_count: int, idle_seconds: float) -> void:
	repeats = repeat_count
	idle_interval = idle_seconds


## Another `delta` seconds went by.
func advance(delta: float) -> void:
	_since_sent += delta


## Whether to send `message` now (if so, it counts as sent).
func should_send(message: PackedByteArray) -> bool:
	if message != _last:
		_last = message
		_repeats_left = repeats
	elif _repeats_left > 0:
		_repeats_left -= 1
	elif _since_sent < idle_interval:
		return false
	_since_sent = 0.0
	return true


## The next message goes, changed or not (e.g. someone new to send it to).
func send_next() -> void:
	_last = PackedByteArray()
