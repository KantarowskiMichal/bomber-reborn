extends TestCase
## GameClock: game logic on a server's fixed tick - and ReplicaMotion, how a
## client shows what the host moves.


## A node that counts its _process calls and their time.
class Counter extends Node:
	var calls := 0
	var time := 0.0
	var order: Array

	func _init(log_to: Array = []) -> void:
		order = log_to

	func _process(delta: float) -> void:
		calls += 1
		time += delta
		order.append(name)


var world: Node
var clock: GameClock


func before_each() -> void:
	world = add_temp(Node.new())
	clock = GameClock.new(world)


func after_each() -> void:
	clock.stop()
	super.after_each()


func test_its_nodes_run_on_its_ticks_not_godots_frames() -> void:
	var counter := Counter.new()
	world.add_child(counter)
	assert_false(counter.is_processing())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(counter.calls, 0, "not a frame at a time")
	clock.step(0.25)
	clock.step(0.25)
	assert_eq(counter.calls, 2)
	assert_almost_eq(counter.time, 0.5, 0.0001)


func test_in_the_order_godot_would() -> void:
	var order := []
	var parent := Counter.new(order)
	parent.name = "Parent"
	var second := Counter.new(order)
	second.name = "Second"
	var child := Counter.new(order)
	child.name = "Child"
	world.add_child(parent)
	world.add_child(second)
	parent.add_child(child)  # (added last, runs second)
	clock.step(0.1)
	assert_eq(order, [&"Parent", &"Child", &"Second"])


func test_not_while_paused_or_stopped_or_gone() -> void:
	var paused := Counter.new()
	var always := Counter.new()
	always.process_mode = Node.PROCESS_MODE_ALWAYS
	var stopped := Counter.new()
	var gone := Counter.new()
	for node in [paused, always, stopped, gone]:
		world.add_child(node)
	GameClock.stop_processing(stopped)
	gone.free()
	get_tree().paused = true
	clock.step(0.1)
	get_tree().paused = false
	assert_eq(paused.calls, 0)
	assert_eq(always.calls, 1)
	clock.step(0.1)
	assert_eq(paused.calls, 1)
	assert_eq(stopped.calls, 0)


func test_elsewhere_godot_runs_it() -> void:
	var counter := add_temp(Counter.new())
	assert_true(counter.is_processing())
	assert_false(GameClock.is_fixed(counter))
	await get_tree().process_frame
	assert_true(counter.calls > 0)


func test_timers_and_tweens_keep_to_the_clock() -> void:
	var viewport := SubViewport.new()
	world.add_child(viewport)
	var inside := Node.new()
	viewport.add_child(inside)  # (a world of its own, as a server's)
	viewport.set_meta(GameClock.FIXED, true)
	assert_true(GameClock.is_fixed(inside))
	var tween := GameClock.tween(inside)
	tween.tween_interval(10.0)
	var ticked := [false]
	GameClock.timer(inside, 0.0).timeout.connect(func() -> void: ticked[0] = true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(ticked[0], "a timer on the physics clock")
	assert_eq(GameClock.next_step(inside), get_tree().physics_frame)
	assert_eq(GameClock.next_step(self), get_tree().process_frame)
	tween.kill()


func test_far_from_the_host_a_copy_glides() -> void:
	var motion := ReplicaMotion.new()
	var shown := motion.step(null, Vector2.ZERO, Vector2(100, 0), 0.05)
	assert_true(shown.x > 0.0 and shown.x < 100.0, str(shown))


func test_on_the_hosts_machine_it_moves_smoothly_about_a_tick_behind() -> void:
	# The host's player walks 10 px a tick; snapshots come a tick apart but
	# land on frames 0.6 ticks long - one, or none, a frame.
	var arena := Arena.new()
	arena.replica_clock = ReplicaClock.new()
	var tick := arena.replica_clock.tick
	var frame := tick * 0.6
	var motion := ReplicaMotion.new()
	var now := 0.0
	var sent := 0
	var target := Vector2.ZERO
	var shown := Vector2.ZERO
	var moves: Array[float] = []
	for i in 60:
		now += frame
		while sent * tick <= now:
			arena.replica_clock.received(sent * tick)
			target = Vector2(10.0 * sent, 0)
			sent += 1
		await get_tree().process_frame  # (the clock moves on once a frame)
		var was := shown
		shown = motion.step(arena, shown, target, frame)
		if i >= 20:  # (settled)
			moves.append(shown.x - was.x)
			assert_true(target.x - shown.x <= 16.0, "about a tick behind: %.1f" % (target.x - shown.x))
	for move in moves:
		assert_almost_eq(move, 6.0, 1.0, "even steps: %s" % [moves])
	arena.free()


func test_a_jump_is_shown_at_once() -> void:
	var arena := Arena.new()
	arena.replica_clock = ReplicaClock.new()
	arena.replica_clock.received(1.0)
	var motion := ReplicaMotion.new()
	assert_eq(motion.step(arena, Vector2.ZERO, Vector2(5, 0), 0.01), Vector2(5, 0), "the first place: as it is")
	motion.jump(Vector2(300, 0), arena.replica_clock)
	await get_tree().process_frame
	assert_eq(motion.step(arena, Vector2(300, 0), Vector2(300, 0), 0.01), Vector2(300, 0))
	arena.free()


func test_far_from_the_host_it_plays_back_smoothly_however_late_snapshots_come() -> void:
	# 30 snapshots a second, each 20-50 ms on the way (Wi-Fi: some later than
	# others, some bunched up); the host's player walks 3 px a server tick.
	var arena := Arena.new()
	var interval := 1.0 / 30.0
	var clock := ReplicaClock.far(interval)
	arena.replica_clock = clock
	var wall := [0.0]
	clock.wall_clock = func() -> float: return wall[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var arrivals: Array[Vector2] = []  # [when it comes, the host's time]
	for i in 200:
		arrivals.append(Vector2(i * interval + rng.randf_range(0.02, 0.05), i * interval))
	arrivals.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var motion := ReplicaMotion.new()
	var frame := 1.0 / 60.0
	var shown := Vector2.ZERO
	var target := Vector2.ZERO
	var moves: Array[float] = []
	for i in 300:
		wall[0] += frame
		while not arrivals.is_empty() and arrivals[0].x <= wall[0]:
			var host_time := arrivals.pop_front().y as float
			if host_time >= clock.latest:  # (an older one is dropped - see NetSession)
				clock.received(host_time)
				target = Vector2(host_time * 180.0, 0)
		await get_tree().process_frame
		var was := shown
		shown = motion.step(arena, shown, target, frame)
		if i >= 240:  # (settled: 4 s in)
			moves.append(shown.x - was.x)
	for move in moves:
		assert_almost_eq(move, 3.0, 0.75, "even steps: %s" % [moves])
	assert_true(clock.delay < 0.08, "not far behind: %.3f s" % clock.delay)
	arena.free()


func test_far_away_a_pause_starts_the_clock_afresh() -> void:
	var clock := ReplicaClock.far(1.0 / 30.0)
	var wall := [10.0]
	clock.wall_clock = func() -> float: return wall[0]
	clock.received(1.0)
	await get_tree().process_frame
	var before := clock.now(0.0)
	wall[0] += 5.0  # (paused: the host's time stood still)
	clock.received(1.0 + 1.0 / 30.0)
	await get_tree().process_frame
	assert_almost_eq(clock.now(0.0), before + 1.0 / 30.0, 0.01, "on from where it was")


func test_a_leap_is_shown_when_it_happened_not_slid_across() -> void:
	var arena := Arena.new()
	arena.replica_clock = ReplicaClock.new()
	var tick := arena.replica_clock.tick
	var motion := ReplicaMotion.new()
	motion.leap = 64.0
	arena.replica_clock.received(0.0)
	motion.step(arena, Vector2.ZERO, Vector2.ZERO, 0.0)
	var seen: Array[float] = []
	for i in range(1, 12):
		arena.replica_clock.received(i * tick)
		await get_tree().process_frame
		var target := Vector2(500 if i >= 4 else i, 0)
		seen.append(motion.step(arena, Vector2.ZERO, target, tick).x)
	for x in seen:
		assert_true(x <= 4.0 or x == 500.0, "there or here, never between: %s" % [seen])
	assert_eq(seen[-1], 500.0)
	arena.free()
