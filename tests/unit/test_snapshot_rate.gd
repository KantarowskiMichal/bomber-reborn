extends TestCase
## The host sends each machine a snapshot SNAPSHOT_RATE times a second - one
## on the host's own machine, every tick - when there's anything in it (see
## GameSync, SnapshotWriter).

const TICK := 1.0 / 60.0
const FAR := 2
const NEAR := 3


## A session that only keeps what it was given to send: each snapshot, who
## to, and the time it was stamped with.
class KeptSession extends NetSession:
	var sent: Array[PackedByteArray] = []
	var to: Array[int] = []
	var times: Array[float] = []
	var kept_machines: Array[int] = [FAR]

	func send_snapshot(snapshot: PackedByteArray, peers: Array[int] = []) -> void:
		for peer in peers:
			sent.append(SnapshotCodec.unstamped(snapshot))
			to.append(peer)
			times.append(SnapshotCodec.time_of(snapshot))

	func connected_machines() -> Array[int]:
		return kept_machines

	func is_on_this_machine(peer: int) -> bool:
		return peer == NEAR

	func flush() -> void:
		pass


## A host's sync whose snapshot is whatever the test says (empty: nothing to
## send).
class FixedSync extends GameSync:
	var next := PackedByteArray([1])

	func take_stock() -> void:
		pass

	func snapshot_for(_peer: int) -> PackedByteArray:
		return next


var sync: FixedSync
var session: KeptSession


func before_each() -> void:
	super.before_each()
	session = KeptSession.new()
	sync = FixedSync.new()
	sync.session = session


func after_each() -> void:
	sync.free()
	session.free()


func _run(seconds: float) -> void:
	for i in roundi(seconds / TICK):
		sync._process(TICK)


func test_a_machine_far_away_gets_one_snapshot_rate_times_a_second() -> void:
	_run(1.0)
	session.sent.clear()
	_run(1.0)
	assert_eq(session.sent.size(), roundi(GameSync.SNAPSHOT_RATE))


func test_with_nothing_in_it_none_goes() -> void:
	sync.next = PackedByteArray()
	_run(1.0)
	assert_eq(session.sent.size(), 0)


func test_one_on_this_machine_gets_one_every_tick() -> void:
	session.kept_machines = [FAR, NEAR]
	_run(1.0)
	session.to.clear()
	_run(1.0)
	assert_eq(session.to.count(NEAR), 60)
	assert_eq(session.to.count(FAR), roundi(GameSync.SNAPSHOT_RATE))


func test_each_says_when_it_is_from() -> void:
	for i in 3:
		sync._process(1.0 / GameSync.SNAPSHOT_RATE)
	assert_eq(session.times.size(), 3)
	for i in 3:
		assert_almost_eq(session.times[i], (i + 1) / GameSync.SNAPSHOT_RATE, 0.001, "seconds of play")
