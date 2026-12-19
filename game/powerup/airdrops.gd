class_name Airdrops
extends Node2D
## Pickups dropped in by parachute (ParachuteDrop): every so often during
## the round (GameSettings.airdrop_interval, give or take
## airdrop_randomness) onto a random free tile - and wherever an item calls
## them in (call_in, see ItemUser's supply drop). What's in each is rolled
## as crates roll theirs (Powerup.roll_airdrop). A child of the Arena.
##
## The host decides everything and tells clients ("airdrop" - see
## Arena.report -> apply_event); the pickup it leaves comes as any other.

var arena: Arena
## Counting down to the next timed drop (host) - only once the round runs
## (start).
var _running := false
var _next_drop := 0.0
## Cells a drop is coming down on.
var _incoming: Dictionary = {}  # Vector2i -> ParachuteDrop


## Host: the round is on - the timed drops start (if there are any).
func start() -> void:
	_running = true
	_schedule()


func _schedule() -> void:
	var spread := GameSettings.airdrop_randomness
	_next_drop = maxf(GameSettings.airdrop_interval + arena.rng.randf_range(-spread, spread), 1.0)


func _process(delta: float) -> void:
	if not _running or not arena or not arena.authority or arena.finishing \
			or GameSettings.airdrop_interval <= 0.0:
		return
	_next_drop -= delta
	if _next_drop > 0.0:
		return
	_schedule()
	var spots := landing_spots()
	if not spots.is_empty():
		call_in(spots[arena.rng.randi_range(0, spots.size() - 1)])


## Every tile a drop can come down on: where a knocked-away pickup could
## (Arena.powerup_landing_spots - free, not in fire) with no drop already
## on its way there.
func landing_spots() -> Array[Vector2i]:
	return arena.powerup_landing_spots(Arena.NO_EXIT).filter(func(cell: Vector2i) -> bool:
		return not _incoming.has(cell))


## Host: up to `count` drops on the free tiles nearest `cell` (nearest
## first; not `cell` itself) - see call_in. Returns where they're coming.
func call_in_near(cell: Vector2i, count: int) -> Array[Vector2i]:
	var spots := landing_spots().filter(func(spot: Vector2i) -> bool: return spot != cell)
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := Vector2(a - cell).length_squared()
		var db := Vector2(b - cell).length_squared()
		return da < db if da != db else (a.y < b.y if a.y != b.y else a.x < b.x))
	var picked: Array[Vector2i] = []
	for spot: Vector2i in spots.slice(0, count):
		call_in(spot)
		picked.append(spot)
	return picked


## Host: a drop on its way down onto `cell`, with a pickup rolled by the
## rules (or `type`).
func call_in(cell: Vector2i, type := -1) -> void:
	if type < 0:
		type = Powerup.roll_airdrop(arena.rng.randf())
	_show(cell, type as Powerup.Type)
	Arena.play_sound_in(arena, &"airdrop_incoming")
	arena.report("airdrop", { "cell": cell, "type": type })


## Client: the host says a drop is coming.
func apply_event(data: Dictionary) -> void:
	_show(data["cell"], data["type"])


func _show(cell: Vector2i, type: Powerup.Type) -> void:
	var drop := ParachuteDrop.new()
	drop.setup(cell, type)
	drop.landed.connect(_on_landed)
	_incoming[cell] = drop
	add_child(drop)


## Down: the pickup lies there (host) - or, if something else took the
## tile meanwhile, on the nearest free one; nowhere: it's lost.
func _on_landed(drop: ParachuteDrop) -> void:
	if _incoming.get(drop.cell) == drop:
		_incoming.erase(drop.cell)
	Arena.play_sound_in(arena, &"airdrop_land")
	if not arena.authority or arena.finishing:
		return
	var cell := drop.cell
	if not arena.can_pickup_land(cell) or arena.is_burning(cell):
		cell = arena._pick_landing_spot_near(drop.cell, Arena.NO_EXIT, 1.5)
		if cell == Arena.NO_EXIT:
			return
	arena.spawn_powerup(cell, drop.type)


## Drops still on their way down.
func incoming() -> Array[ParachuteDrop]:
	var result: Array[ParachuteDrop] = []
	for drop: Variant in _incoming.values():
		if is_instance_valid(drop):
			result.append(drop)
	return result
