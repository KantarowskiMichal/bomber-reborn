class_name ReplicaMotion
extends RefCounted
## How an online client shows something the host moves - a player, a bomb,
## a decoy: from where it's shown toward where the host last said it is.
##
## With a clock (Arena.replica_clock - every online client has one): each
## place the host said is kept with the host's time it was there (the
## snapshot's), and it's shown where it was at the clock's time - between
## the two places around then: smooth at any frame rate however the
## snapshots fall between frames, a little behind (see ReplicaClock).
## Without one (a test): it glides there (GLIDE_RATE).
##
## `stepped`: for what's one thing or another (a bomb flying or sliding -
## 0 or 1 an axis), not somewhere in between: it's what it was at the
## clock's time, not a blend.

## How quickly a glide catches up (per second).
const GLIDE_RATE := 18.0
## Places kept (the newest last).
const KEPT := 12
## How long a leap takes (s) - next to nothing.
const LEAP_TIME := 0.001

var stepped := false
## A move from where the host last said further than this (px) is a leap -
## through a warp or teleporter, round the arena's edge: shown at the time
## it happened, not slid across.
var leap := INF

var _times: Array[float] = []
var _places: Array[Vector2] = []
## The host's place, as last seen (INF: none yet).
var _to := Vector2.INF


func _init(is_stepped := false) -> void:
	stepped = is_stepped


## Where to show it this frame: `shown` where it's shown now, `target`
## where the host says it is, `delta` the frame's seconds.
func step(arena: Arena, shown: Vector2, target: Vector2, delta: float) -> Vector2:
	var clock: ReplicaClock = arena.replica_clock if arena else null
	if clock == null:
		_to = target
		_times.clear()
		return target if stepped else shown.lerp(target, 1.0 - exp(-GLIDE_RATE * delta))
	if _times.is_empty():
		_to = Vector2.INF  # (a clock now, and none before: from here)
	if _to == Vector2.INF:
		jump(target, clock)
	elif target != _to:
		var at := clock.latest
		if _times[-1] < at - clock.interval * 1.5:
			_keep(at - clock.interval, _to)  # (it stood there until just before)
		if _to.distance_to(target) > leap:
			_keep(at - LEAP_TIME, _to)  # (there till it leapt)
		_keep(at, target)
		_to = target
	return _at(clock.now(delta))


## It's at `target` now, no getting there (e.g. a respawn).
func jump(target: Vector2, clock: ReplicaClock = null) -> void:
	_to = target
	_times = [clock.latest if clock else 0.0]
	_places = [target]


## The newest place the host said (INF: none yet).
func latest_place() -> Vector2:
	return _to


func _keep(time: float, place: Vector2) -> void:
	_times.append(time)
	_places.append(place)
	if _times.size() > KEPT:
		_times.remove_at(0)
		_places.remove_at(0)


func _at(time: float) -> Vector2:
	if time <= _times[0]:
		return _places[0]
	for i in range(1, _times.size()):
		if time <= _times[i]:
			if stepped:
				return _places[i - 1] if time < _times[i] else _places[i]
			var span := _times[i] - _times[i - 1]
			return _places[i - 1].lerp(_places[i], (time - _times[i - 1]) / span if span > 0.0 else 1.0)
	return _places[-1]
