class_name ReplicaMotion
extends RefCounted
## How an online client shows something the host moves - a player, a bomb,
## a decoy: from where it's shown toward where the host last said it is.
##
## Far from the host, snapshots come SNAPSHOT_RATE a second, a little late
## and now and then lost: it glides there (GLIDE_RATE).
## On the host's machine (Arena.replica_clock - the host's own client and its
## server): one comes every server tick, with the host's time. Each place
## is kept with the time it was the host's, and it's shown where it was at
## the clock's time - between the two places around then: smooth at any
## frame rate however the snapshots fall between frames, about a tick
## behind (see ReplicaClock).

## How quickly a glide catches up (per second).
const GLIDE_RATE := 18.0
## Places kept (the newest last).
const KEPT := 4

var _times: Array[float] = []
var _places: Array[Vector2] = []
## The host's place, as last seen (INF: none yet).
var _to := Vector2.INF


## Where to show it this frame: `shown` where it's shown now, `target`
## where the host says it is, `delta` the frame's seconds.
func step(arena: Arena, shown: Vector2, target: Vector2, delta: float) -> Vector2:
	var clock: ReplicaClock = arena.replica_clock if arena else null
	if clock == null:
		_to = Vector2.INF
		return shown.lerp(target, 1.0 - exp(-GLIDE_RATE * delta))
	if _to == Vector2.INF:
		jump(target, clock)
	elif target != _to:
		var at := clock.latest
		if _times[-1] < at - clock.tick * 1.5:
			_keep(at - clock.tick, _to)  # (it stood there until just before)
		_keep(at, target)
		_to = target
	return _at(clock.now(delta))


## It's at `target` now, no getting there (e.g. a respawn).
func jump(target: Vector2, clock: ReplicaClock = null) -> void:
	_to = target
	_times = [clock.latest if clock else 0.0]
	_places = [target]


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
			var span := _times[i] - _times[i - 1]
			return _places[i - 1].lerp(_places[i], (time - _times[i - 1]) / span if span > 0.0 else 1.0)
	return _places[-1]
