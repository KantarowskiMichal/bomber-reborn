class_name Decoy
extends Node2D
## A decoy (the item - see Gadgets): a fake of a player - their shape,
## color and outfit - that wanders round the arena on its own. The snail
## and chompers go for it like a player (and it pops when caught, or burnt).
##
## The host walks it about, tile to tile; clients are told where it is.

var decoy_id := 0
## The tile it's on (where it would burn).
var cell := Vector2i.ZERO
var facing := Vector2i.DOWN
## Client: where the host says it is (it glides there).
var target_position := Vector2.INF

var _arena: Arena
var _sprite: PlayerSprite
var _next := Vector2i(-1, -1)


func setup(id: int, arena: Arena, owner: Player, at: Vector2) -> void:
	decoy_id = id
	_arena = arena
	position = at
	cell = Grid.world_to_grid(at)
	facing = owner.facing_direction
	z_index = 10  # with the players
	_sprite = PlayerSprite.new()
	add_child(_sprite)
	_sprite.setup(owner.outfit, GameSettings.player_hitbox_size * 0.5, owner.player_color)
	_sprite.look(facing)


func look(direction: Vector2i) -> void:
	facing = direction
	_sprite.look(direction)


func _process(delta: float) -> void:
	if target_position != Vector2.INF:
		position = position.lerp(target_position, 1.0 - exp(-Player.CATCH_UP_RATE * delta))
		cell = Grid.world_to_grid(position)
		return
	if not _arena.authority:
		return
	_wander(delta)


## Host: walks on, a tile at a time (GameSettings.item_decoy_speed) - mostly straight
## on, turning now and then, never into a wall, bomb, hole or fire.
func _wander(delta: float) -> void:
	if _next.x < 0:
		_next = _pick_next()
		if _next.x < 0:
			return  # boxed in: stands there
	var target := Grid.grid_to_world(_next)
	position = position.move_toward(target, GameSettings.item_decoy_speed * Grid.TILE_SIZE * delta)
	if position.distance_to(target) < 0.5:
		cell = _next
		_next = Vector2i(-1, -1)


func _pick_next() -> Vector2i:
	var ways: Array[Vector2i] = []
	for direction in Grid.DIRECTIONS:
		var to: Vector2i = cell + direction
		if _arena.is_tile_walkable(to) and not _arena.is_hole(to) and not _arena.has_bomb_at(to) \
				and not _arena.is_burning(to):
			ways.append(direction)
	if ways.is_empty():
		return Vector2i(-1, -1)
	var way := facing if facing in ways and _arena.rng.randf() < 0.7 else ways[_arena.rng.randi_range(0, ways.size() - 1)]
	look(way)
	return cell + way
