class_name Player
extends CharacterBody2D
## A player: movement, bomb placement, abilities and curses.
##
## Controls come from the Input Map (Project Settings > Input Map):
##   p1_up / p1_down / p1_left / p1_right / p1_bomb  (arrows + Space/Enter)
##   p2_up / p2_down / p2_left / p2_right / p2_bomb  (WASD + Tab)
##
## In SNAP/SMOOTH movement modes the player steps tile by tile with a cooldown.
## In FREE mode it moves continuously and is kept out of walls by clamping.

## Emitted when the player wants to drop a bomb at grid_pos.
## The game decides what happens (see Game._on_player_bomb_placed).
signal bomb_placed(grid_pos: Vector2i)

## Emitted when the player is killed (explosion or hole).
signal died(player: Player)

## Player identifier for input mapping and color assignment.
enum PlayerNumber { PLAYER_1, PLAYER_2 }

## Types of curses (negative power-ups).
enum CurseType { NONE, SPEED, INVERT, BOMBS }

const COLORS := {
	1: Color(0.2, 0.7, 0.3, 1.0),
	2: Color(0.3, 0.5, 1.0, 1.0),
}
const COLOR_NAMES := {
	1: "Green",
	2: "Blue",
}

## Speed curse: cooldown multiplier (tiny = uncontrollably fast).
const CURSE_SPEED_MULTIPLIER := 0.0625
## Bombs curse: seconds between automatic bomb drops.
const CURSE_BOMBS_INTERVAL := 0.05
## Sliding on ice is this much faster (cooldown multiplier).
const ICE_SLIDE_MULTIPLIER := 0.5
## FREE mode: how far off-axis (fraction of a tile) corner correction still helps.
const CORNER_CORRECTION_RATIO := 0.4

## Which player this is (determines controls, color and shape).
@export var player_number: PlayerNumber = PlayerNumber.PLAYER_1

# =============================================================================
# STATE
# =============================================================================

## Max bombs this player can have on the field at once.
var max_bombs := 1
## Explosion reach of this player's bombs, in tiles.
var bomb_range := 1
## Number of this player's bombs currently on the field.
var current_bombs := 0
var has_kick := false
var has_throw := false
## Movement cooldown multiplier (lower = faster, stacks multiplicatively).
var speed_multiplier := 1.0

## Current grid cell (the logical position used for all game rules).
var grid_pos := Vector2i.ZERO
## Last movement direction - used as throw direction.
var facing_direction := Vector2i.DOWN
var is_alive := true
var player_color: Color = Color.WHITE
## The arena this player moves in. Set by the game before the round starts.
var arena: Arena = null

var active_curse: CurseType = CurseType.NONE
var _curse_timer := 0.0
var _curse_bomb_timer := 0.0

var is_sliding := false
var _slide_direction := Vector2i.ZERO

## Movement cooldown remaining.
var _move_timer := 0.0
## SMOOTH mode: visual speed in px/s (so the sprite arrives as the cooldown ends).
var _smooth_speed := 0.0
## Input action names for this player, e.g. "p1_up".
var _actions := {}

@onready var _sprite: PlayerSprite = $Sprite
@onready var _collision_shape: CollisionShape2D = $CollisionShape2D

# =============================================================================
# LIFECYCLE
# =============================================================================

func _ready() -> void:
	grid_pos = Grid.world_to_grid(position)
	_smooth_speed = float(Grid.TILE_SIZE) / GameSettings.player_move_cooldown
	_apply_hitbox_size()


func _process(delta: float) -> void:
	if not is_alive:
		return

	_move_timer = maxf(0.0, _move_timer - delta)
	_tick_curse(delta)

	if GameSettings.movement_mode == GameSettings.MovementMode.FREE:
		_handle_free_movement(delta)
	else:
		_handle_grid_movement()

	if _is_bomb_just_pressed():
		use_bomb_action()

	_handle_curse_effects(delta)

	if GameSettings.movement_mode == GameSettings.MovementMode.SMOOTH and _smooth_speed > 0.0:
		position = position.move_toward(Grid.grid_to_world(grid_pos), _smooth_speed * delta)

	_sprite.look(facing_direction)


# =============================================================================
# PUBLIC API
# =============================================================================

## 1-based id (Player 1 = 1). Used for colors, names, input actions and scores.
func get_player_id() -> int:
	return int(player_number) + 1


func get_color_name() -> String:
	return COLOR_NAMES.get(get_player_id(), "Unknown")


## Places the player on a cell (sets both the logical and visual position).
func spawn_at(cell: Vector2i) -> void:
	grid_pos = cell
	position = Grid.grid_to_world(cell)


## Applies starting stats from the settings.
func apply_starting_stats() -> void:
	max_bombs = GameSettings.starting_max_bombs
	bomb_range = GameSettings.starting_bomb_range
	has_kick = GameSettings.starting_has_kick
	has_throw = GameSettings.starting_has_throw


func set_color(color: Color) -> void:
	player_color = color
	_update_shape()


func increment_bomb_count() -> void:
	current_bombs += 1


## Called when one of this player's bombs explodes, freeing up a bomb slot.
func on_bomb_exploded() -> void:
	current_bombs = maxi(0, current_bombs - 1)


func kill() -> void:
	if not is_alive:
		return
	is_alive = false
	visible = false
	Log.info(_tag(), "Killed!")
	died.emit(self)


func apply_curse(curse_type: CurseType) -> void:
	active_curse = curse_type
	_curse_timer = GameSettings.curse_duration
	_curse_bomb_timer = 0.0
	Log.info(_tag(), "Curse applied: %s" % CurseType.keys()[curse_type])


func has_active_curse() -> bool:
	return active_curse != CurseType.NONE


## Tries to step one tile in direction. Kicks a bomb if one is in the way and
## the player can kick. Returns true if the player moved or kicked.
func try_move(direction: Vector2i) -> bool:
	if not arena:
		return false

	facing_direction = direction
	var target := grid_pos + direction

	if has_kick and arena.has_bomb_at(target):
		arena.kick_bomb(target, direction)
		return true

	if arena.is_tile_walkable(target):
		grid_pos = target
		if GameSettings.movement_mode == GameSettings.MovementMode.SNAP:
			position = Grid.grid_to_world(grid_pos)
		_check_tile_effects(direction)
		return true

	_stop_sliding()
	return false


## Bomb button: throw the bomb we're standing on (with throw ability),
## otherwise drop a new bomb if we have one available.
func use_bomb_action() -> void:
	if not arena:
		return
	if has_throw and arena.has_bomb_at(grid_pos):
		arena.throw_bomb(grid_pos, facing_direction)
		return
	if current_bombs >= max_bombs:
		return
	if arena.can_place_bomb(grid_pos):
		bomb_placed.emit(grid_pos)


## Seconds to wait between grid steps, including speed-ups, curses and ice.
func get_move_cooldown() -> float:
	var multiplier := speed_multiplier
	if active_curse == CurseType.SPEED:
		multiplier *= CURSE_SPEED_MULTIPLIER
	if is_sliding:
		multiplier *= ICE_SLIDE_MULTIPLIER
	return GameSettings.player_move_cooldown * multiplier


## Applies the invert curse to an input direction.
func apply_curse_to_direction(direction: Vector2i) -> Vector2i:
	if active_curse == CurseType.INVERT:
		return -direction
	return direction


# =============================================================================
# PRIVATE - INPUT
# =============================================================================

func _action(action_name: String) -> StringName:
	if not _actions.has(action_name):
		_actions[action_name] = StringName("p%d_%s" % [get_player_id(), action_name])
	return _actions[action_name]


## Held direction, or ZERO. If several are held, priority is up > down > left > right.
func _read_input_direction() -> Vector2i:
	var direction := Vector2i.ZERO
	if Input.is_action_pressed(_action("up")):
		direction = Vector2i.UP
	elif Input.is_action_pressed(_action("down")):
		direction = Vector2i.DOWN
	elif Input.is_action_pressed(_action("left")):
		direction = Vector2i.LEFT
	elif Input.is_action_pressed(_action("right")):
		direction = Vector2i.RIGHT
	return apply_curse_to_direction(direction)


func _is_bomb_just_pressed() -> bool:
	return Input.is_action_just_pressed(_action("bomb"))


## While sliding on ice the slide direction overrides input.
func _get_wanted_direction() -> Vector2i:
	if is_sliding and _slide_direction != Vector2i.ZERO:
		return _slide_direction
	return _read_input_direction()


# =============================================================================
# PRIVATE - GRID MOVEMENT (SNAP / SMOOTH)
# =============================================================================

func _handle_grid_movement() -> void:
	if _move_timer > 0:
		return
	var direction := _get_wanted_direction()
	if direction != Vector2i.ZERO and try_move(direction):
		var cooldown := get_move_cooldown()
		_move_timer = cooldown
		_smooth_speed = float(Grid.TILE_SIZE) / cooldown


## Holes kill, ice starts (or continues) a slide, anything else stops it.
func _check_tile_effects(move_direction: Vector2i) -> void:
	if arena.is_hole(grid_pos):
		Log.info(_tag(), "Fell into hole at %s" % grid_pos)
		kill()
		return

	if arena.is_ice(grid_pos):
		is_sliding = true
		_slide_direction = move_direction
	else:
		_stop_sliding()


func _stop_sliding() -> void:
	is_sliding = false
	_slide_direction = Vector2i.ZERO


# =============================================================================
# PRIVATE - FREE MOVEMENT
# =============================================================================

## Continuous pixel movement. The hitbox is kept clear of walls by
## _clamp_to_walls, and _corner_nudge helps the player slip around corners.
func _handle_free_movement(delta: float) -> void:
	if not arena:
		return

	var direction := _get_wanted_direction()
	if direction == Vector2i.ZERO:
		_stop_sliding()
		return

	facing_direction = direction
	var pixel_speed := float(Grid.TILE_SIZE) / get_move_cooldown()
	var new_position := position + Vector2(direction) * pixel_speed * delta

	# Kick before clamping - check the tile we're heading into.
	var intended_cell := Grid.world_to_grid(new_position)
	if intended_cell != grid_pos and has_kick and arena.has_bomb_at(intended_cell):
		arena.kick_bomb(intended_cell, direction)
		return

	if not arena.is_tile_walkable(grid_pos + direction):
		_stop_sliding()
		new_position += _corner_nudge(direction, pixel_speed, delta)

	new_position = _clamp_to_walls(new_position)

	var new_cell := Grid.world_to_grid(new_position)
	if new_cell != grid_pos and arena.is_tile_walkable(new_cell):
		grid_pos = new_cell
		_check_tile_effects(direction)

	position = new_position


## Perpendicular nudge towards the tile's center line when slightly clipping a corner.
func _corner_nudge(move_dir: Vector2i, speed: float, delta: float) -> Vector2:
	var tile_center := Grid.grid_to_world(grid_pos)
	var threshold := Grid.TILE_SIZE * CORNER_CORRECTION_RATIO
	var nudge := Vector2.ZERO

	if move_dir.x != 0:
		var offset := position.y - tile_center.y
		if absf(offset) < threshold and absf(offset) > 0.5:
			nudge.y = -signf(offset) * speed * delta
	else:
		var offset := position.x - tile_center.x
		if absf(offset) < threshold and absf(offset) > 0.5:
			nudge.x = -signf(offset) * speed * delta
	return nudge


## Keeps the hitbox circle out of any non-walkable tile next to grid_pos.
func _clamp_to_walls(new_pos: Vector2) -> Vector2:
	var r := GameSettings.player_hitbox_size * 0.5
	var ts := float(Grid.TILE_SIZE)
	var result := new_pos

	if not arena.is_tile_walkable(grid_pos + Vector2i.RIGHT):
		result.x = minf(result.x, (grid_pos.x + 1) * ts - r)
	if not arena.is_tile_walkable(grid_pos + Vector2i.LEFT):
		result.x = maxf(result.x, grid_pos.x * ts + r)
	if not arena.is_tile_walkable(grid_pos + Vector2i.DOWN):
		result.y = minf(result.y, (grid_pos.y + 1) * ts - r)
	if not arena.is_tile_walkable(grid_pos + Vector2i.UP):
		result.y = maxf(result.y, grid_pos.y * ts + r)
	return result


# =============================================================================
# PRIVATE - CURSES
# =============================================================================

func _tick_curse(delta: float) -> void:
	if active_curse == CurseType.NONE:
		return
	_curse_timer -= delta
	if _curse_timer <= 0:
		Log.info(_tag(), "Curse expired: %s" % CurseType.keys()[active_curse])
		active_curse = CurseType.NONE
		_curse_timer = 0.0
		_curse_bomb_timer = 0.0


## Bombs curse: press the bomb button automatically every CURSE_BOMBS_INTERVAL.
func _handle_curse_effects(delta: float) -> void:
	if active_curse != CurseType.BOMBS:
		return
	_curse_bomb_timer -= delta
	if _curse_bomb_timer <= 0:
		_curse_bomb_timer = CURSE_BOMBS_INTERVAL
		use_bomb_action()


# =============================================================================
# PRIVATE - VISUALS
# =============================================================================

func _update_shape() -> void:
	if not _sprite:
		return
	_sprite.setup(get_player_id(), GameSettings.player_hitbox_size * 0.5, player_color)


## Syncs the collision circle and the drawn shape with player_hitbox_size.
func _apply_hitbox_size() -> void:
	var circle := CircleShape2D.new()
	circle.radius = GameSettings.player_hitbox_size * 0.5
	_collision_shape.shape = circle
	_update_shape()


func _tag() -> String:
	return "Player%d" % get_player_id()
