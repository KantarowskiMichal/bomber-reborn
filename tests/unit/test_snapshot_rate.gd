extends TestCase
## The host sends a snapshot SNAPSHOT_RATE times a second - but one just like
## the last only SNAPSHOT_REPEATS times more, then every
## IDLE_SNAPSHOT_INTERVAL seconds (see GameSync).

const TICK := 1.0 / GameSync.SNAPSHOT_RATE


## A session that only keeps what it was given to send.
class KeptSession extends NetSession:
	var sent: Array[PackedByteArray] = []

	func send_snapshot(snapshot: PackedByteArray, _peers: Array[int] = []) -> void:
		sent.append(snapshot)


## A host's sync whose snapshot is whatever the test says.
class FixedSync extends GameSync:
	var next := PackedByteArray([1])

	func make_snapshot() -> PackedByteArray:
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


func test_an_unchanged_snapshot_is_sent_a_few_times_then_seldom() -> void:
	_run(10 * TICK)
	assert_eq(session.sent.size(), 1 + GameSync.SNAPSHOT_REPEATS, "the first, and its repeats")
	_run(1.0)
	assert_eq(session.sent.size(), 1 + GameSync.SNAPSHOT_REPEATS + 2, "then twice a second")


func test_a_change_goes_out_at_once() -> void:
	_run(1.0)
	var before := session.sent.size()
	sync.next = PackedByteArray([2])
	sync._process(TICK)
	assert_eq(session.sent.size(), before + 1)
	assert_eq(session.sent[-1], PackedByteArray([2]))


func test_while_things_change_every_snapshot_goes() -> void:
	for i in 30:
		sync.next = PackedByteArray([i])
		sync._process(TICK)
	assert_eq(session.sent.size(), 30)
