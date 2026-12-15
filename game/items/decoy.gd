class_name Decoy
extends Node2D
## A decoy (the item - see Gadgets): a fake of a player - their shape,
## color and outfit - that wanders round the arena on its own. The snail
## and chompers go for it like a player (and it pops when caught, or burnt).
##
## The host walks it about, as the players move (GameSettings.movement_mode):
## tile to tile - or, in free movement, like a player holding keys down
## (see _roam); clients are told where it is.
##
## Above it, the owner's HUD (PlayerHud), like theirs. Its owner sees it
## see-through (OWN_ALPHA) - unless they share the screen with others, who'd
## then tell it apart too (see is_seen_through).

## Free movement: a sideways drift (a diagonal held for a moment) starts
## this often (per second, about) and lasts this long (s).
const DRIFT_RATE := 0.6
const DRIFT_TIME := Vector2(0.2, 0.8)
## Free movement: moving less than this share of its speed, it's stuck -
## it tries another way.
const STUCK_SHARE := 0.2
## How see-through its owner sees it (see is_seen_through).
const OWN_ALPHA := 0.45

var decoy_id := 0
## The tile it's on (where it would burn).
var cell := Vector2i.ZERO
var facing := Vector2i.DOWN
## Client: where the host says it is (it glides there).
var target_position := Vector2.INF

var _arena: Arena
var _sprite: PlayerSprite
var _look := Node2D.new()
var _next := Vector2i(-1, -1)
## Who it's a fake of (its speed, with GameSettings.item_decoy_speed 0).
var _owner: Player
var _owner_speed := 0.0
## Free movement: the way it heads, a sideways drift on top (and for how
## much longer), and the tile it last chose its way on.
var _heading := Vector2i.DOWN
var _drift := Vector2.ZERO
var _drift_left := 0.0
var _chosen_on := Vector2i(-1, -1)


func setup(id: int, arena: Arena, owner: Player, at: Vector2) -> void:
	decoy_id = id
	_arena = arena
	position = at
	cell = Grid.world_to_grid(at)
	facing = owner.facing_direction
	_heading = facing
	_owner = owner
	_owner_speed = owner.get_speed()
	z_index = 10  # with the players
	_sprite = PlayerSprite.new()
	_look.name = "Look"
	add_child(_look)  # (see-through to its owner: the sprite sets its own modulate)
	_look.add_child(_sprite)
	_sprite.setup(owner.outfit, GameSettings.player_hitbox_size * 0.5, owner.player_color)
	_sprite.look(facing)
	var hud := PlayerHud.new()
	hud.name = "Hud"
	hud.player = owner
	add_child(hud)
	if is_seen_through():
		_look.modulate.a = OWN_ALPHA


## Its owner plays on this machine, with nobody else on its screen: only
## they see it (see-through), so they can tell it from themselves.
func is_seen_through() -> bool:
	if not is_instance_valid(_owner) or not _owner.is_local():
		return false
	for other in _arena.players:
		if is_instance_valid(other) and other.root() != _owner.root() and other.is_local():
			return false
	return true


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
	if GameSettings.movement_mode == GameSettings.MovementMode.FREE:
		_roam(delta)
	else:
		_wander(delta)


## Its speed (tiles/s): GameSettings.item_decoy_speed - or, at 0, its
## owner's (as fast as they are now; once they're gone, as they last were).
func speed() -> float:
	if GameSettings.item_decoy_speed > 0.0:
		return GameSettings.item_decoy_speed
	if is_instance_valid(_owner) and _owner.is_alive:
		_owner_speed = _owner.get_speed()
	return _owner_speed


## Host, grid movement: walks on, a tile at a time - mostly straight on,
## turning now and then, never into a wall, bomb, hole or fire.
func _wander(delta: float) -> void:
	if _next.x < 0:
		_next = _pick_next()
		if _next.x < 0:
			return  # boxed in: stands there
	var target := Grid.grid_to_world(_next)
	position = position.move_toward(target, speed() * Grid.TILE_SIZE * delta)
	if position.distance_to(target) < 0.5:
		cell = _next
		_next = Vector2i(-1, -1)


func _pick_next() -> Vector2i:
	var way := _pick_way(facing, false)
	if way == Vector2i.ZERO:
		return Vector2i(-1, -1)
	look(way)
	return cell + way


## The way to go from `cell`: on the way it faces, mostly
## (GameSettings.item_decoy_straightness), else any open one - back the way
## it came only if `avoid_back` allows nothing else. ZERO if there's none.
func _pick_way(ahead: Vector2i, avoid_back: bool) -> Vector2i:
	var ways: Array[Vector2i] = []
	for direction in Grid.DIRECTIONS:
		if not _is_blocked(cell + direction):
			ways.append(direction)
	if ways.is_empty():
		return Vector2i.ZERO
	if ahead in ways and _arena.rng.randf() * 100.0 < GameSettings.item_decoy_straightness:
		return ahead
	if avoid_back and ways.size() > 1:
		ways.erase(-ahead)
	return ways[_arena.rng.randi_range(0, ways.size() - 1)]


## A tile it won't go into: one nobody can walk on, a hole, a bomb or fire.
func _is_blocked(at: Vector2i) -> bool:
	return not _arena.is_tile_walkable(at) or _arena.is_hole(at) or _arena.has_bomb_at(at) \
		or _arena.is_burning(at)


## Host, free movement: moves like a player holding keys down - on the way
## it heads, now and then drifting sideways a while (a diagonal), sliding
## along walls and round corners - so it's seldom in the middle of a tile.
## On each new tile it may turn (see _pick_way); stuck, it tries another way.
func _roam(delta: float) -> void:
	if cell != _chosen_on:
		_chosen_on = cell
		var way := _pick_way(_heading, true)
		if way != Vector2i.ZERO:
			_heading = way
	_drift_left -= delta
	if _drift_left <= 0.0:
		_drift = Vector2.ZERO
		if _arena.rng.randf() < DRIFT_RATE * 0.1:  # (a try every 0.1 s)
			var side := Vector2(_heading).orthogonal() * (1.0 if _arena.rng.randf() < 0.5 else -1.0)
			_drift = side
			_drift_left = _arena.rng.randf_range(DRIFT_TIME.x, DRIFT_TIME.y)
		else:
			_drift_left = 0.1
	var motion := (Vector2(_heading) + _drift).normalized() * speed() * Grid.TILE_SIZE * delta
	var before := position
	_slide(Vector2(motion.x, 0.0))
	_slide(Vector2(0.0, motion.y))
	look(_heading)
	if before.distance_to(position) >= motion.length() * STUCK_SHARE:
		return
	# Stuck: a wall ahead - another way; or not lined up with the way on -
	# sideways, towards the middle of the tile, as a player would.
	_drift = Vector2.ZERO
	if _is_blocked(cell + _heading):
		var way := _pick_way(_heading, true)
		if way != Vector2i.ZERO:
			_heading = way
		return
	var off := (position - Grid.grid_to_world(cell)) * Vector2(_heading).orthogonal().abs()
	_slide(-off.limit_length(motion.length()))


## Free movement along one axis: kept out of blocked tiles round its own
## (the sides, then their corners - which rounds it into a corridor it's
## not quite lined up with, as players are).
func _slide(motion: Vector2) -> void:
	if motion == Vector2.ZERO:
		return
	var r := GameSettings.player_hitbox_size * 0.5
	var ts := float(Grid.TILE_SIZE)
	var next := position + motion
	if _is_blocked(cell + Vector2i.RIGHT):
		next.x = minf(next.x, (cell.x + 1) * ts - r)
	if _is_blocked(cell + Vector2i.LEFT):
		next.x = maxf(next.x, cell.x * ts + r)
	if _is_blocked(cell + Vector2i.DOWN):
		next.y = minf(next.y, (cell.y + 1) * ts - r)
	if _is_blocked(cell + Vector2i.UP):
		next.y = maxf(next.y, cell.y * ts + r)
	for diagonal: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		if not _is_blocked(cell + diagonal):
			continue
		var corner := Grid.grid_to_world(cell) + Vector2(diagonal) * ts * 0.5
		var offset := next - corner
		if offset.length() > 0.0 and offset.length() < r:
			next = corner + offset.normalized() * r
	position = next
	var now := Grid.world_to_grid(position)
	if now != cell and not _is_blocked(now):
		cell = now
