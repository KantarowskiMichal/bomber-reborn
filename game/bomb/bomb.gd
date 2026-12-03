class_name Bomb
extends Area2D
## A bomb: explodes when its fuse runs out, can be kicked (slides) or thrown (flies).
##
## The bomb only knows its own movement; the Arena owns the grid and is told
## about every step through the `moved` signal.
## Chain reactions: an Explosion touching a bomb calls trigger_explosion().

## Emitted when the bomb explodes (fuse expired or chain reaction).
signal exploded(grid_pos: Vector2i, explosion_range: int)

## Emitted every time a kicked or thrown bomb enters a new tile.
signal moved(old_pos: Vector2i, new_pos: Vector2i)

const LOG_TAG := "Bomb"
## Tilt while airborne, so thrown bombs are visibly "in the air".
const FLYING_ROTATION_DEGREES := 45.0
## Visual pulse: how much the bomb swells, and how fast (seconds per beat).
const PULSE_SCALE := 1.12
const PULSE_PERIOD := 0.45

## Seconds until the bomb explodes.
var fuse_time: float = GameSettings.bomb_fuse_time
## How many tiles the explosion spreads in each direction.
var explosion_range := 2
var grid_pos := Vector2i.ZERO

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
var _tween: Tween = null
## Seconds until the current one-tile move is finished (game time, the same
## in every movement mode - in SNAP the sprite jumps but the move still "takes"
## this long). The Arena waits for it before a conveyor pushes the bomb.
var _move_time_left := 0.0
var _color := Arena.DEFAULT_BOMB_COLOR

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _glow: Sprite2D = %Glow
@onready var _visual: Node2D = %Visual
@onready var _spark: Sprite2D = %Spark


func _ready() -> void:
	_glow.modulate = _color
	get_tree().create_timer(fuse_time, false).timeout.connect(_on_fuse_expired)
	_start_pulse()


func _process(delta: float) -> void:
	_move_time_left = maxf(0.0, _move_time_left - delta)
	# Flickering fuse spark. (Not randf(): that would change the game's
	# random sequence, e.g. which power-ups drop.)
	var t := Time.get_ticks_msec() * 0.001
	_spark.scale = Vector2.ONE * (1.0 + 0.25 * sin(t * 37.0) + 0.15 * sin(t * 23.0))


# =============================================================================
# PUBLIC API
# =============================================================================

func setup(pos: Vector2i, range_value: int = 2) -> void:
	grid_pos = pos
	explosion_range = range_value
	position = Grid.grid_to_world(pos)


## Tints the glow under the bomb (the owner's color).
## Safe to call before the bomb is in the scene tree.
func set_color(color: Color) -> void:
	_color = color
	if _glow:
		_glow.modulate = color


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
	_fly_direction = direction
	_fly_tiles_remaining = GameSettings.bomb_throw_distance
	is_flying = true
	rotation_degrees = FLYING_ROTATION_DEGREES
	_continue_flying()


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
			_step_to(behind, delay)
			_after(delay, _land)
			return

	is_flying = false
	_fly_direction = Vector2i.ZERO
	rotation_degrees = 0.0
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


## Loops a gentle swell so the bomb looks alive. The tween belongs to this
## node, so it pauses with the game and dies with the bomb.
func _start_pulse() -> void:
	var tween := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_visual, "scale", Vector2.ONE * PULSE_SCALE, PULSE_PERIOD * 0.5)
	tween.tween_property(_visual, "scale", Vector2.ONE, PULSE_PERIOD * 0.5)


func _is_other_bomb_at(cell: Vector2i) -> bool:
	return _arena.has_bomb_at(cell) and _arena.bombs[cell] != self


func _after(seconds: float, callback: Callable) -> void:
	get_tree().create_timer(seconds, false).timeout.connect(callback)


func _on_fuse_expired() -> void:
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
