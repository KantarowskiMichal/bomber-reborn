class_name Bomb
extends Area2D
## A bomb: explodes when its fuse runs out, can be kicked (slides) or thrown (flies).
##
## The bomb only knows its own movement; the Arena owns the grid and is told
## about every step through the `moved` signal.
## Chain reactions: an Explosion touching a bomb calls trigger_explosion().
##
## Visuals (all in `_process`, none affect gameplay):
## - a ring in the owner's color,
## - the fuse: the spark burns down the fuse and the bomb pulses faster and
##   flashes red as it nears the end (GameSettings.bomb_fuse_animation),
## - throws: seen from above, the bomb rises along an arc - getting bigger
##   and spinning - while its glow stays on the ground as a shadow; bouncing
##   off another bomb is a small hop, landing a little squash.

## Emitted when the bomb explodes (fuse expired or chain reaction).
signal exploded(grid_pos: Vector2i, explosion_range: int)

## Emitted every time a kicked or thrown bomb enters a new tile.
signal moved(old_pos: Vector2i, new_pos: Vector2i)

const LOG_TAG := "Bomb"
## Steady pulse (fuse animation off): extra size at the peak, and beats/second.
const PULSE_AMOUNT := 0.12
const PULSE_RATE := 2.2
## Fuse animation: beats/second at the start and right before exploding.
const FUSE_PULSE_RATE_START := 1.2
const FUSE_PULSE_RATE_END := 8.0
## Tint at the peak of a warning flash. Values above 1 brighten the dark
## bomb art (a plain red tint would only darken it).
const FUSE_WARNING_COLOR := Color(3.2, 0.7, 0.6)
## Throw arc: peak height in pixels, extra size at the peak, spin speed.
const THROW_ARC_HEIGHT := 30.0
const THROW_EXTRA_SCALE := 0.35
const THROW_SPIN_SPEED := 7.0
## Height of the small hop when bouncing off another bomb.
const BOUNCE_HEIGHT := 12.0
const RING_WIDTH := 3.5
## The fuse in the bomb's art (bomb.svg), relative to the bomb's center:
## a cubic curve from the cap to the tip where the spark starts.
const _FUSE_CURVE: Array[Vector2] = [Vector2(4, -16), Vector2(6, -22), Vector2(10, -24), Vector2(15, -23)]

## Seconds until the bomb explodes.
var fuse_time: float = GameSettings.bomb_fuse_time
## How many tiles the explosion spreads in each direction.
var explosion_range := 2
var grid_pos := Vector2i.ZERO
## Its id within the round, so machines can talk about the same bomb.
var net_id := 0
## Online, on a client, false: the host decides when it goes off and where
## it moves - this one only shows it (gliding to replica_target).
var authority := true
var replica_target := Vector2.ZERO

## True while sliding after a kick.
var is_moving := false
## True while airborne after a throw.
var is_flying := false

var _arena: Arena = null
var _has_exploded := false
var _move_direction := Vector2i.ZERO
var _fly_direction := Vector2i.ZERO
var _fly_tiles_remaining := 0
## Fuse ran out mid-air: explode as soon as we land.
var _explode_on_landing := false
## Bumped when a flight is redirected (deflect): step timers scheduled by
## the old flight see a different value and do nothing.
var _flight_id := 0
var _tween: Tween = null
## Seconds until the current one-tile move is finished (game time, the same
## in every movement mode - in SNAP the sprite jumps but the move still "takes"
## this long). The Arena waits for it before a conveyor pushes the bomb.
var _move_time_left := 0.0
var _color := Arena.DEFAULT_BOMB_COLOR
var _fuse_timer: SceneTreeTimer = null
## Fuse seconds left when frozen (the round is decided - see freeze); -1 = not.
var _frozen_fuse := -1.0
var _pulse_phase := 0.0
## How high above the ground the bomb is drawn (throw arc / bounce).
var _height := 0.0
var _arc_tween: Tween = null
## Extra squash and stretch, animated on landing.
var _squash := Vector2.ONE

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _glow: Sprite2D = %Glow
@onready var _visual: Node2D = %Visual
@onready var _spark: Sprite2D = %Spark
@onready var _body: Sprite2D = %Body
@onready var _ring: Node2D = %Ring
@onready var _glow_scale := _glow.scale


func _ready() -> void:
	_glow.modulate = _color
	_ring.draw.connect(_draw_ring)
	_fuse_timer = get_tree().create_timer(fuse_time, false)
	_fuse_timer.timeout.connect(_on_fuse_expired)


func _process(delta: float) -> void:
	_move_time_left = maxf(0.0, _move_time_left - delta)
	if not authority:
		position = position.lerp(replica_target, 1.0 - exp(-Player.CATCH_UP_RATE * delta))
	_animate(delta)


## Seconds until it goes off.
func fuse_left() -> float:
	if _frozen_fuse >= 0.0:
		return _frozen_fuse
	return _fuse_timer.time_left if _fuse_timer else fuse_time


## The round is decided: it stops where it is, stops ticking and (out of
## the physics world while disabled) can't be set off.
func freeze() -> void:
	if _frozen_fuse >= 0.0:
		return
	_frozen_fuse = fuse_left()
	if _fuse_timer and _fuse_timer.timeout.is_connected(_on_fuse_expired):
		_fuse_timer.timeout.disconnect(_on_fuse_expired)
	process_mode = Node.PROCESS_MODE_DISABLED


## How high above the ground it's drawn (thrown bombs), for snapshots.
func get_height() -> float:
	return _height


func set_height(height: float) -> void:
	_height = height


# =============================================================================
# PUBLIC API
# =============================================================================

func setup(pos: Vector2i, range_value: int = 2) -> void:
	grid_pos = pos
	explosion_range = range_value
	position = Grid.grid_to_world(pos)


## The owner's color: tints the ring around the bomb and the glow under it.
## Safe to call before the bomb is in the scene tree.
func set_color(color: Color) -> void:
	_color = color
	if _glow:
		_glow.modulate = color
		_ring.queue_redraw()


func get_color() -> Color:
	return _color


## 0 when placed, 1 when the fuse runs out.
func get_fuse_progress() -> float:
	if not _fuse_timer or fuse_time <= 0.0:
		return 0.0
	return clampf(1.0 - fuse_left() / fuse_time, 0.0, 1.0)


## The bomb's solid area in arena coordinates - what free-moving players
## bump into (see Player._collide_with_bombs).
func get_hitbox_rect() -> Rect2:
	var size: Vector2 = (_collision_shape.shape as RectangleShape2D).size
	return Rect2(position - size * 0.5, size)


## True when the bomb is resting in its cell: not kicked, not thrown and
## not in the middle of a one-tile move.
func is_settled() -> bool:
	return not is_moving and not is_flying and _move_time_left <= 0.0


## Explodes immediately (chain reaction).
func trigger_explosion() -> void:
	if _frozen_fuse >= 0.0:
		return  # the round is decided (a chain reaction queued just before)
	_explode()


## Moves to a new cell over `duration` seconds - instantly in SNAP mode,
## animated otherwise.
func move_to_cell(cell: Vector2i, duration: float) -> void:
	grid_pos = cell
	_move_time_left = duration
	var target := Grid.grid_to_world(cell)
	if GameSettings.movement_mode == GameSettings.MovementMode.SNAP:
		position = target
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "position", target, duration)


# =============================================================================
# KICKING (sliding along the ground)
# =============================================================================

## Starts sliding one tile per bomb_move_delay until blocked.
func start_moving(direction: Vector2i, arena: Arena) -> void:
	_arena = arena
	_move_direction = direction
	_continue_moving()


## Stops sliding (e.g. when a conveyor takes over).
func stop_moving() -> void:
	is_moving = false
	_move_direction = Vector2i.ZERO


func _continue_moving() -> void:
	if not _arena or _move_direction == Vector2i.ZERO:
		stop_moving()
		return

	var next_pos := grid_pos + _move_direction
	if not _arena.can_bomb_move_to(next_pos):
		if is_moving:
			Audio.play(&"bomb_stop")  # slid into something
		stop_moving()
		return

	is_moving = true
	_step_to(next_pos, GameSettings.bomb_move_delay)
	_after(GameSettings.bomb_move_delay, _continue_moving)


# =============================================================================
# THROWING (flying over things)
# =============================================================================

## Starts flying bomb_throw_distance tiles. Flies over soft blocks and power-ups,
## hops over other bombs (without using up distance), stops at hard blocks.
func start_flying(direction: Vector2i, arena: Arena) -> void:
	_arena = arena
	_flight_id += 1
	_fly_direction = direction
	_fly_tiles_remaining = GameSettings.bomb_throw_distance
	is_flying = true
	_play_arc(THROW_ARC_HEIGHT, _fly_tiles_remaining * GameSettings.bomb_fly_delay)
	_continue_flying()


## Hit back while airborne (a player with throw pressed the bomb button as it
## passed over their tile): starts a fresh full-distance throw from the
## current tile in `direction`. Returns false if the bomb isn't flying.
func deflect(direction: Vector2i) -> bool:
	if not is_flying or direction == Vector2i.ZERO:
		return false
	start_flying(direction, _arena)
	return true


func _continue_flying() -> void:
	if not _arena or _fly_tiles_remaining <= 0:
		_land()
		return

	var next_pos := grid_pos + _fly_direction
	if not _arena.is_in_bounds(next_pos):
		_land()
		return

	var delay := GameSettings.bomb_fly_delay
	match _arena.get_cell_type(next_pos):
		Arena.CellType.HARD_BLOCK:
			_land()
		Arena.CellType.BOMB:
			var after_bomb := next_pos + _fly_direction
			var can_continue := _arena.is_in_bounds(after_bomb) \
				and _arena.get_cell_type(after_bomb) != Arena.CellType.HARD_BLOCK
			if not _is_arc_playing():
				_play_arc(BOUNCE_HEIGHT, delay)  # the throw arc is over: hop over it
			Audio.play(&"bomb_bounce")
			_step_to(next_pos, delay)
			if can_continue:
				# Hop over this bomb - doesn't count towards the throw distance.
				_after(delay, _continue_flying)
			else:
				# Nowhere to go: land on top of it.
				_after(delay, _land)
		_:
			_step_to(next_pos, delay)
			_fly_tiles_remaining -= 1
			_after(delay, _continue_flying)


## Comes down on the current cell. If another bomb is already lying there
## (e.g. one thrown a moment earlier), bounces one more tile onwards instead -
## unless a hard block or the arena edge is behind it, then lands on top.
func _land() -> void:
	if _arena and _fly_direction != Vector2i.ZERO and _is_other_bomb_at(grid_pos):
		var behind := grid_pos + _fly_direction
		if _arena.is_in_bounds(behind) and _arena.get_cell_type(behind) != Arena.CellType.HARD_BLOCK:
			var delay := GameSettings.bomb_fly_delay
			_play_arc(BOUNCE_HEIGHT, delay)
			Audio.play(&"bomb_bounce")
			_step_to(behind, delay)
			_after(delay, _land)
			return

	is_flying = false
	_fly_direction = Vector2i.ZERO
	_play_landing()
	if _arena:
		_arena.on_bomb_landed(grid_pos, self)
	if _explode_on_landing:
		_explode()


# =============================================================================
# PRIVATE
# =============================================================================

func _step_to(next_pos: Vector2i, duration: float) -> void:
	var old_pos := grid_pos
	move_to_cell(next_pos, duration)
	moved.emit(old_pos, next_pos)


# =============================================================================
# PRIVATE - VISUALS
# =============================================================================

## Per-frame visuals: pulse, fuse, height, spin and shadow.
func _animate(delta: float) -> void:
	var progress := get_fuse_progress()
	var fuse_animated := GameSettings.bomb_fuse_animation
	var rate := lerpf(FUSE_PULSE_RATE_START, FUSE_PULSE_RATE_END, progress * progress) \
		if fuse_animated else PULSE_RATE
	_pulse_phase = fmod(_pulse_phase + TAU * rate * delta, TAU)
	var beat := 0.5 + 0.5 * sin(_pulse_phase)
	var amount := lerpf(0.06, 0.16, progress) if fuse_animated else PULSE_AMOUNT
	var lift := _height / THROW_ARC_HEIGHT

	_visual.scale = _squash * (1.0 + amount * beat) * (1.0 + THROW_EXTRA_SCALE * lift)
	_visual.position.y = -_height
	if is_flying:
		_visual.rotation += THROW_SPIN_SPEED * delta
	_glow.scale = _glow_scale * (1.0 - 0.35 * clampf(lift, 0.0, 1.0))

	# Red warning flashes over the last 40% of the fuse.
	var warning := smoothstep(0.6, 1.0, progress) * beat if fuse_animated else 0.0
	_body.modulate = Color.WHITE.lerp(FUSE_WARNING_COLOR, warning)

	# The spark burns from the fuse tip down towards the bomb. Its flicker
	# uses the clock, not randf(), which would change the game's random
	# sequence (e.g. which power-ups drop).
	_spark.position = _fuse_point(1.0 - progress * 0.9 if fuse_animated else 1.0)
	var t := Time.get_ticks_msec() * 0.001
	_spark.scale = Vector2.ONE * (1.0 + 0.25 * sin(t * 37.0) + 0.15 * sin(t * 23.0))


## Point on the fuse: 0 = where it meets the bomb, 1 = its tip.
func _fuse_point(t: float) -> Vector2:
	var p := _FUSE_CURVE
	return p[0].bezier_interpolate(p[1], p[2], p[3], t)


## Ring in the owner's color around the bomb's body (drawn by the Ring node).
func _draw_ring() -> void:
	_ring.draw_arc(Vector2(0, 4), 18.0, 0.0, TAU, 40, _color, RING_WIDTH, true)


## Rises to `peak` pixels and comes back down over `duration` seconds.
func _play_arc(peak: float, duration: float) -> void:
	if _arc_tween:
		_arc_tween.kill()
	_arc_tween = create_tween()
	_arc_tween.tween_method(func(t: float) -> void: _height = peak * sin(PI * t),
		0.0, 1.0, maxf(duration, 0.01))


func _is_arc_playing() -> bool:
	return _arc_tween != null and _arc_tween.is_running()


## Touch-down: drop whatever height is left, stop spinning, squash a little.
func _play_landing() -> void:
	if _arc_tween:
		_arc_tween.kill()
	var tween := create_tween()
	tween.tween_property(self, "_height", 0.0, 0.06)
	tween.parallel().tween_property(_visual, "rotation", roundf(_visual.rotation / TAU) * TAU, 0.08)
	tween.tween_property(self, "_squash", Vector2(1.25, 0.8), 0.05)
	tween.tween_property(self, "_squash", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _is_other_bomb_at(cell: Vector2i) -> bool:
	return _arena.has_bomb_at(cell) and _arena.bombs[cell] != self


func _after(seconds: float, callback: Callable) -> void:
	var flight := _flight_id
	get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if flight == _flight_id:
			callback.call())


func _on_fuse_expired() -> void:
	if not authority:
		return  # the host says when it goes off
	if is_flying:
		_explode_on_landing = true
	else:
		_explode()


func _explode() -> void:
	if _has_exploded:
		return
	_has_exploded = true
	Log.debug(LOG_TAG, "Exploding at %s (range: %d)" % [grid_pos, explosion_range])
	exploded.emit(grid_pos, explosion_range)
	queue_free()
