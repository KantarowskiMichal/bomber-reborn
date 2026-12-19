class_name GameClock
extends RefCounted
## The clock game logic runs on.
##
## Where the game is shown (offline, an online client, a test): the frame
## rate, as Godot runs it - each node's _process once a frame, timers and
## tweens as usual.
##
## On a server (GameServer): a fixed tick, Engine.physics_ticks_per_second
## a second, whatever this machine's frame rate - a host drawing 144 frames
## a second, or one stalled for a moment (it catches up, up to
## physics/common/max_physics_steps_per_frame ticks a frame). The server
## makes one for its world and calls step every tick: it runs each of the
## world's nodes' _process itself (Godot doesn't - see _take), in the
## order Godot would, with the tick's length.
##
## Game logic asks for timers, tweens and the next step here (timer, tween,
## next_step), so they keep to the same clock as the _process of the game
## they're in. Its nodes never call set_process(false) to stop for good,
## but stop_processing (set_process is the server's here).

## The meta key marking a server's world (see _init) and a node that has
## stopped for good (see stop_processing).
const FIXED := &"game_clock_fixed"
const STOPPED := &"game_clock_stopped"

## Ticks so far.
var ticks := 0
## Microseconds the last tick's _process calls took (see tools/net_measure).
var last_tick_usec := 0

var _world: Node
## The world's nodes with a _process, in tree order (the order Godot would
## call them in).
var _nodes: Array[Node] = []
var _known: Dictionary = {}  # node -> true


## Runs `world`'s nodes on a fixed tick (it must be in the tree): each node
## added to it from now on.
func _init(world: Node) -> void:
	_world = world
	world.set_meta(FIXED, true)
	world.get_tree().node_added.connect(_on_node_added)


## Stops watching the world (its nodes run as Godot runs them again).
func stop() -> void:
	if is_instance_valid(_world) and _world.is_inside_tree() \
			and _world.get_tree().node_added.is_connected(_on_node_added):
		_world.get_tree().node_added.disconnect(_on_node_added)
	for node in _nodes:
		if is_instance_valid(node) and not node.has_meta(STOPPED):
			node.set_process(true)
	_nodes.clear()
	_known.clear()


## One tick, `delta` seconds long: every node's _process that may run now
## (not paused, not disabled, not stopped) - as Godot would in a frame.
func step(delta: float) -> void:
	ticks += 1
	var start := Time.get_ticks_usec()
	for node in _nodes.duplicate():  # (one freed or added meanwhile: see _forget)
		if is_instance_valid(node) and _known.has(node) and node.can_process() and not node.has_meta(STOPPED):
			node._process(delta)
	last_tick_usec = Time.get_ticks_usec() - start


# =============================================================================
# FOR GAME LOGIC
# =============================================================================

## Whether `node` is on a server's fixed tick (it's in its world).
static func is_fixed(node: Node) -> bool:
	return node.is_inside_tree() and node.get_viewport().has_meta(FIXED)


## A timer on `node`'s clock: `seconds` of the game (stops while paused).
static func timer(node: Node, seconds: float) -> SceneTreeTimer:
	return node.get_tree().create_timer(seconds, false, is_fixed(node))


## A tween of `node`'s, on its clock.
static func tween(node: Node) -> Tween:
	var made := node.create_tween()
	if is_fixed(node):
		made.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	return made


## The next step of `node`'s game: the next frame, or a server's next tick.
static func next_step(node: Node) -> Signal:
	return node.get_tree().physics_frame if is_fixed(node) else node.get_tree().process_frame


## Which step of `node`'s game this is - to tell whether two things happened
## in the same one.
static func step_number(node: Node) -> int:
	return Engine.get_physics_frames() if is_fixed(node) else Engine.get_process_frames()


## `node` only shows things - its _process just animates or draws (call it
## from its _ready): a server's game, which nobody watches, never runs it.
static func shown_only(node: Node) -> void:
	if is_fixed(node):
		stop_processing(node)


## Stops `node`'s _process for good, on either clock.
static func stop_processing(node: Node) -> void:
	node.set_meta(STOPPED, true)
	node.set_process(false)


# =============================================================================
# THE WORLD'S NODES
# =============================================================================

func _on_node_added(node: Node) -> void:
	if not _world.is_ancestor_of(node) or not node.has_method(&"_process"):
		return  # (true only for a script's own _process)
	if node.is_node_ready():
		_take(node)  # (back in the tree)
	else:
		node.ready.connect(_take.bind(node), CONNECT_ONE_SHOT)


## Godot leaves `node`'s _process to us (it turns it on when the node is
## ready - after that, this). Kept in tree order.
func _take(node: Node) -> void:
	node.set_process(false)
	if _known.has(node) or not node.is_inside_tree():
		return
	_known[node] = true
	_nodes.insert(_nodes.bsearch_custom(node, _comes_before), node)
	node.tree_exiting.connect(_forget.bind(node), CONNECT_ONE_SHOT)


func _forget(node: Node) -> void:
	_known.erase(node)
	_nodes.erase(node)


static func _comes_before(a: Node, b: Node) -> bool:
	return b.is_greater_than(a)
