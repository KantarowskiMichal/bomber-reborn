class_name ReplicaClock
extends RefCounted
## An online client's clock for showing what the host moves (see
## ReplicaMotion): the host's time as shown here - a little behind the
## newest snapshot's, so there's mostly one beyond it to move towards, and
## running at the frame rate's pace, so what's shown moves smoothly however
## the snapshots fall between frames.
##
## On the host's machine (ReplicaClock.new()): snapshots come every server
## tick with hardly a delay, but fall between this machine's frames
## unevenly - one, none or two a frame. Kept DELAY ticks behind the newest
## one's time (pulled gently: PULL) - about a tick behind the host.
##
## Far from it (ReplicaClock.far()): they come `interval` apart, each a
## little late - some later than others (Wi-Fi bunches them up). Kept
## `delay` behind the host's time as it is now - worked out from how late
## they come: the least late of the last WINDOW seconds is the way here at
## its quickest - `delay` being one interval plus how much later than that
## most of them (JITTER_SHARE) come. So the next one is there before it's
## needed, though now and then one comes too late (then it stands still a
## moment: nothing's guessed). A jump in how late they come (a pause, a
## long stall) starts it afresh.

## On the host's machine: ticks behind the newest snapshot (on average -
## between 0.5 and 1.5 as snapshots come: one is always there to show).
const DELAY := 1.0
## How quickly it's pulled back in step (per second); beyond SNAP_TICKS
## ticks out (a stall, a pause), it jumps.
const PULL := 4.0
const SNAP_TICKS := 4.0
## Far away: seconds of snapshots it goes by, the share of them it waits
## for, a margin on top, and the most it waits behind the host (s).
const WINDOW := 3.0
const JITTER_SHARE := 0.9
const MARGIN := 0.005
const MAX_DELAY := 0.25
## Far away: seconds out at which it jumps rather than being pulled, and a
## jump in how late snapshots come (s) that starts it afresh.
const SNAP_SECONDS := 0.25
const RESTART_JUMP := 0.5

## A server tick's seconds.
var tick := 1.0 / Engine.physics_ticks_per_second
## Seconds between snapshots: a tick on the host's machine.
var interval := tick
## The newest snapshot's time (the host's seconds).
var latest := 0.0
## Far away: how far behind the host's time things are shown (s).
var delay := 0.0
## Far away: this machine's time (s) - for a test to set its own.
var wall_clock := func() -> float: return Time.get_ticks_usec() / 1000000.0

var _far := false
var _time := 0.0
var _frame := -1
var _started := false
## Far away: [when it came (this machine's s), how late (its time less the
## host's)] for each snapshot of the last WINDOW seconds, and the least late.
var _lateness: Array[Vector2] = []
var _quickest := 0.0


## A clock far from the host, snapshots coming `seconds_between` apart.
static func far(seconds_between: float) -> ReplicaClock:
	var clock := ReplicaClock.new()
	clock._far = true
	clock.interval = seconds_between
	clock.delay = seconds_between
	return clock


## A snapshot came, from the host's `time`.
func received(time: float) -> void:
	latest = maxf(latest, time)
	if _far:
		_note_lateness(time)
	if not _started:
		_started = true
		_time = _target()


## The host's time as shown now. Called from a _process with its `delta`:
## the first call in a frame moves it on.
func now(delta: float) -> float:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_time += delta
		var off := _target() - _time
		if absf(off) > (SNAP_SECONDS if _far else tick * SNAP_TICKS):
			_time += off
		else:
			_time += off * minf(delta * PULL, 1.0)
	return _time


## Where it's kept: DELAY ticks behind the newest snapshot - or, far away,
## `delay` behind the host's time now (as near as it can tell).
func _target() -> float:
	if not _far:
		return latest - tick * DELAY
	return wall_clock.call() - _quickest - delay


## Far away: how late the snapshot from the host's `time` came - and from
## the last WINDOW seconds of them, how long to wait (delay).
func _note_lateness(time: float) -> void:
	var now_here: float = wall_clock.call()
	var late := now_here - time
	if not _lateness.is_empty() and late - _quickest > RESTART_JUMP:
		_lateness.clear()  # (a pause, a long stall: how late they come has changed)
		_started = false
	_lateness.append(Vector2(now_here, late))
	while _lateness[0].x < now_here - WINDOW:
		_lateness.pop_front()
	var lates: Array[float] = []
	for entry in _lateness:
		lates.append(entry.y)
	lates.sort()
	_quickest = lates[0]
	var mostly := lates[mini(floori(lates.size() * JITTER_SHARE), lates.size() - 1)] - _quickest
	delay = clampf(interval + mostly + MARGIN, interval, MAX_DELAY)
