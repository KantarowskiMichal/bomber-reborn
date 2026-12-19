class_name ReplicaClock
extends RefCounted
## An online client whose host is on this machine (see ReplicaMotion): the
## host's time as shown here. Snapshots come every server tick, each with
## the host's time, but fall between this machine's frames unevenly - one,
## none or two a frame. This runs at the frame rate's pace instead, kept
## DELAY ticks behind the newest one's time (pulled gently: PULL), so
## what's shown moves smoothly - about a tick behind the host.

## Ticks behind the newest snapshot (on average - between 0.5 and 1.5 as
## snapshots come: one is always there to show).
const DELAY := 1.0
## How quickly it's pulled back in step (per second); beyond SNAP_TICKS out
## (a stall, a pause), it jumps.
const PULL := 4.0
const SNAP_TICKS := 4.0

## A server tick's seconds.
var tick := 1.0 / Engine.physics_ticks_per_second
## The newest snapshot's time (the host's seconds).
var latest := 0.0

var _time := 0.0
var _frame := -1
var _started := false


## A snapshot came, from the host's `time`.
func received(time: float) -> void:
	latest = maxf(latest, time)
	if not _started:
		_started = true
		_time = latest - tick * DELAY


## The host's time as shown now. Called from a _process with its `delta`:
## the first call in a frame moves it on.
func now(delta: float) -> float:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_time += delta
		var off := latest - tick * DELAY - _time
		if absf(off) > tick * SNAP_TICKS:
			_time += off
		else:
			_time += off * minf(delta * PULL, 1.0)
	return _time
