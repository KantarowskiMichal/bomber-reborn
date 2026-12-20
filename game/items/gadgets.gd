class_name Gadgets
extends Node2D
## What players' items leave about in the arena (see ItemUser): land
## mines, decoys, smoke clouds, portal pads, orbital strikes on their way,
## swap rays, shockwaves and curse grenades in flight. A child of the Arena.
##
## The host decides everything and tells clients (Arena.report ->
## apply_event); decoys' whereabouts come with snapshots.

var arena: Arena
## Land mines by cell.
var _mines: Dictionary = {}  # Vector2i -> LandMine
var _decoys: Array[Decoy] = []
## Client: where snapshots put decoys we hadn't been told about yet.
var _early_decoys := EarlyRecords.new()
## Decoys' ids (see SnapshotCodec): 1 to 65535, then round again.
var _next_decoy_id := 1
## Portal pairs: the pads of each (an id -> cells), for taking them away.
var _portals: Dictionary = {}  # int -> Array[Vector2i]


func _process(_delta: float) -> void:
	if not arena or not arena.authority or arena.finishing:
		return
	_check_mines()
	for decoy in decoys():
		if arena.is_burning(decoy.cell):
			pop_decoy(decoy)


# =============================================================================
# LAND MINES
# =============================================================================

## Host: a mine on `cell`, `owner`'s - its fire reaching
## GameSettings.item_mine_range, or (0) as far as the owner's own fire does
## now. False if there's one there already.
func place_mine(cell: Vector2i, owner: Player) -> bool:
	if _mines.has(cell) or not arena.is_tile_walkable(cell) or arena.is_hole(cell):
		return false
	_add_mine(cell, owner.get_player_id(), owner.player_color)
	_mines[cell].fire_range = GameSettings.item_mine_range if GameSettings.item_mine_range > 0 \
		else owner.get_bomb_range()
	Arena.play_sound_in(arena, &"mine_place")
	arena.report("mine", { "cell": cell, "owner": owner.get_player_id(), "color": owner.player_color })
	return true


func _add_mine(cell: Vector2i, owner_id: int, color: Color) -> void:
	var mine := LandMine.new()
	mine.setup(arena, cell, owner_id, color)
	add_child(mine)
	_mines[cell] = mine


func mine_at(cell: Vector2i) -> LandMine:
	return _mines.get(cell)


## Host: someone steps on a mine - anyone but its owner (and them too, once
## they've stepped off it, with GameSettings.item_mine_hurts_owner) - or
## fire reaches it: it goes off. Ghosts float over them.
func _check_mines() -> void:
	for cell: Vector2i in _mines.keys():
		var mine: LandMine = _mines[cell]
		var owner_on := false
		var trigger := arena.is_burning(cell)
		for player in arena.players:
			if not is_instance_valid(player) or not player.is_alive or player.is_ghost() or player.grid_pos != cell:
				continue
			if player.get_player_id() == mine.owner_id:
				owner_on = true
				if mine.armed_for_owner and GameSettings.item_mine_hurts_owner:
					trigger = true
			else:
				trigger = true
		if not owner_on:
			mine.armed_for_owner = true
		if trigger:
			_detonate_mine(cell)


func _detonate_mine(cell: Vector2i) -> void:
	var reach: int = _mines[cell].fire_range
	Arena.play_sound_in(arena, &"mine_click")
	_remove_mine(cell)
	arena.report("mine_gone", { "cell": cell })
	arena.explode_at(cell, reach)


func _remove_mine(cell: Vector2i) -> void:
	var mine: LandMine = _mines.get(cell)
	_mines.erase(cell)
	if is_instance_valid(mine):
		mine.queue_free()


# =============================================================================
# DECOYS
# =============================================================================

## The decoys about (the snail and chompers go for them like players).
func decoys() -> Array[Decoy]:
	var result: Array[Decoy] = []
	for decoy in _decoys:
		if is_instance_valid(decoy) and not decoy.is_queued_for_deletion():
			result.append(decoy)
	return result


## Host: a fake of `owner` appears right on them (in a puff of smoke) and
## wanders off, for GameSettings.item_decoy_time.
func add_decoy(owner: Player) -> void:
	var id := _next_decoy_id
	_next_decoy_id = _next_decoy_id % 0xFFFF + 1
	_spawn_decoy(id, owner, owner.position)
	arena.report("decoy", { "id": id, "player": owner.get_player_id(), "at": owner.position })
	GameClock.timer(self, GameSettings.item_decoy_time).timeout.connect(func() -> void:
		for decoy in decoys():
			if decoy.decoy_id == id:
				pop_decoy(decoy))


func _spawn_decoy(id: int, owner: Player, at: Vector2) -> void:
	var decoy := Decoy.new()
	decoy.setup(id, arena, owner, at)
	add_child(decoy)
	_decoys.append(decoy)
	_puff(at)


## A decoy is gone (its time's up, or it was caught): a puff of smoke.
func pop_decoy(decoy: Decoy) -> void:
	if not is_instance_valid(decoy) or decoy.is_queued_for_deletion():
		return
	_puff(decoy.position)
	_decoys.erase(decoy)
	decoy.queue_free()
	arena.report("decoy_gone", { "id": decoy.decoy_id })


func _puff(at: Vector2) -> void:
	var puff := SmokePuff.new()
	puff.position = at
	Arena.add_visual_in(arena, puff, self)
	Arena.play_sound_everywhere_in(arena, &"decoy_poof")


# =============================================================================
# SMOKE, SHOCKWAVES, SWAPS, CURSE GRENADES
# =============================================================================

## Host: a cloud of smoke round `cell` (GameSettings.item_smoke_radius,
## item_smoke_time) - whoever's in it can't be seen.
func smoke(cell: Vector2i) -> void:
	var data := { "cell": cell, "radius": GameSettings.item_smoke_radius, "time": GameSettings.item_smoke_time }
	_show_smoke(data)
	arena.report("smoke", data)


func _show_smoke(data: Dictionary) -> void:
	var cloud := SmokeCloud.new()
	cloud.setup(Grid.grid_to_world(data["cell"]), data["radius"], data["time"])
	add_child(cloud)
	Arena.play_sound_everywhere_in(arena, &"smoke_bomb")


## True if `point` (arena px) is hidden in a smoke cloud (see SmokeCloud).
func is_in_smoke(point: Vector2) -> bool:
	for child in get_children():
		if child is SmokeCloud and (child as SmokeCloud).hides(point):
			return true
	return false


## Host: every bomb within GameSettings.item_shockwave_radius of `player`
## is pushed away from them - kicked (where there's room), thrown or lobbed
## (GameSettings.item_shockwave_push).
func shockwave(player: Player) -> void:
	var reach := GameSettings.item_shockwave_radius * Grid.TILE_SIZE
	for bomb in arena.ground_bombs():
		if bomb.is_moving or bomb.position.distance_to(player.position) > reach:
			continue
		var away := Player.to_cardinal(bomb.position - player.position)
		if away == Vector2i.ZERO:
			away = player.facing_direction
		if not arena.has_bomb_at(bomb.grid_pos) or arena.bombs[bomb.grid_pos] != bomb:
			continue  # (one under another: the top one goes)
		match GameSettings.item_shockwave_push:
			GameSettings.ShockwavePush.THROW:
				arena.throw_bomb(bomb.grid_pos, away)
			GameSettings.ShockwavePush.LOB:
				arena.lob_bomb_away(bomb.grid_pos, away, GameSettings.bomb_throw_distance)
			_:
				if arena.can_bomb_move_to(bomb.grid_pos + away):
					arena.kick_bomb(bomb.grid_pos, away)
	_show_shockwave(player.position)
	arena.report("shockwave", { "at": player.position })


func _show_shockwave(at: Vector2) -> void:
	var ring := ShockwaveRing.new()
	ring.setup(at, GameSettings.item_shockwave_radius * Grid.TILE_SIZE)
	Arena.add_visual_in(arena, ring, self)
	Arena.play_sound_everywhere_in(arena, &"shockwave")


## Host: `a` and `b` trade places - after a beam joins them for
## GameSettings.item_swap_time - and then neither can be hurt for
## item_swap_grace.
func swap(a: Player, b: Player) -> void:
	var data := { "a": a.get_player_id(), "b": b.get_player_id(), "time": GameSettings.item_swap_time }
	_show_swap(data)
	arena.report("swap", data)
	GameClock.timer(self, maxf(GameSettings.item_swap_time, 0.001)).timeout.connect(func() -> void:
		if not is_instance_valid(a) or not is_instance_valid(b) or not a.is_alive or not b.is_alive:
			return
		var a_cell := a.grid_pos
		var b_cell := b.grid_pos
		var a_at := a.position
		var b_at := b.position
		a.spawn_at(b_cell)
		b.spawn_at(a_cell)
		arena.show_teleport(a_at, a.position, a)
		arena.show_teleport(b_at, b.position, b)
		a.make_invulnerable(GameSettings.item_swap_grace)
		b.make_invulnerable(GameSettings.item_swap_grace))


func _show_swap(data: Dictionary) -> void:
	var beam := SwapBeam.new()
	beam.setup(arena.get_player_by_id(data["a"]), arena.get_player_by_id(data["b"]), data["time"])
	Arena.add_visual_in(arena, beam, self)
	Arena.play_sound_everywhere_in(arena, &"swap_ray")


## Host: a random curse (by the curses' weights - see Powerup.roll_curse)
## flies from `thrower` onto `target` - who gets it (unless they can't take
## one, or are gone by the time it lands).
func curse_grenade(thrower: Player, target: Player) -> void:
	var type := Powerup.roll_curse(arena.rng.randf())
	var data := { "from": thrower.position, "player": target.get_player_id(), "type": type }
	_throw_curse(data)
	arena.report("curse_grenade", data)


func _throw_curse(data: Dictionary) -> void:
	var target := arena.get_player_by_id(data["player"])
	if not target:
		return
	var grenade: Powerup = Arena.PowerupScene.instantiate()
	grenade.setup(Grid.world_to_grid(data["from"]), data["type"])
	grenade.position = data["from"]
	add_child(grenade)
	grenade.grid_pos = Arena.NO_EXIT
	Arena.play_sound_in(arena, &"bomb_throw")
	grenade.reached.connect(func(_player: Player) -> void:
		if arena.authority and is_instance_valid(target) and target.is_alive and not target.is_ghost() \
				and target.can_take_curse():
			target.add_curse(Powerup.curse_of(grenade.type))
			Arena.play_sound_in(arena, Powerup.pickup_sound(grenade.type))
		grenade.queue_free(), CONNECT_ONE_SHOT)
	grenade.fly_to_player.call_deferred(target)


# =============================================================================
# ORBITAL STRIKES
# =============================================================================

## Host: after GameSettings.item_orbital_delay (the area marked meanwhile),
## item_orbital_missiles missiles rain down round `cell` - each one's
## crosshair shows item_orbital_warning first, item_orbital_stagger apart.
func orbital(cell: Vector2i) -> void:
	var data := { "cell": cell, "radius": GameSettings.item_orbital_radius, "delay": GameSettings.item_orbital_delay }
	_show_orbital(data)
	arena.report("orbital", data)
	GameClock.timer(self, maxf(GameSettings.item_orbital_delay, 0.001)).timeout.connect(func() -> void:
		var spots := _orbital_spots(cell)
		for i in GameSettings.item_orbital_missiles:
			if spots.is_empty():
				return
			var spot: Vector2i = spots[arena.rng.randi_range(0, spots.size() - 1)]
			_drop_missile(spot, GameSettings.item_orbital_warning + i * GameSettings.item_orbital_stagger))


## The tiles round `cell` the missiles can hit (not walls).
func _orbital_spots(cell: Vector2i) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	var reach := ceili(GameSettings.item_orbital_radius)
	for x in range(cell.x - reach, cell.x + reach + 1):
		for y in range(cell.y - reach, cell.y + reach + 1):
			var spot := Vector2i(x, y)
			if arena.is_in_bounds(spot) and Vector2(spot - cell).length() <= GameSettings.item_orbital_radius + 0.01 \
					and arena.get_cell_type(spot) != Arena.CellType.HARD_BLOCK:
				spots.append(spot)
	return spots


func _show_orbital(data: Dictionary) -> void:
	var marker := OrbitalMarker.new()
	marker.setup(Grid.grid_to_world(data["cell"]), data["radius"] * Grid.TILE_SIZE, data["delay"])
	Arena.add_visual_in(arena, marker, self)
	Arena.play_sound_everywhere_in(arena, &"orbital_lock")


## Host: a missile onto `cell` (its crosshair shows `warning` seconds).
func _drop_missile(cell: Vector2i, warning: float) -> void:
	var drop := _show_missile(cell, warning)
	drop.landed.connect(func(_drop: SkyDrop) -> void:
		if not arena.finishing:
			arena.explode_at(cell, GameSettings.item_orbital_range))
	arena.report("item_missile", { "cell": cell, "warning": warning })


func _show_missile(cell: Vector2i, warning: float) -> SkyDrop:
	var drop := SkyDrop.new()
	drop.setup(SkyDrop.Kind.MISSILE, cell, warning)
	add_child(drop)
	return drop


# =============================================================================
# PORTALS
# =============================================================================

## Host: a portal pad on `cell` (pads with the same id lead to each other).
## The second of a pair (`complete`) - both go after GameSettings.item_portal_time.
func place_portal(cell: Vector2i, id: int, color: Color, complete: bool) -> void:
	_add_portal(cell, id, color)
	arena.report("portal", { "cell": cell, "id": id, "color": color })
	if complete and GameSettings.item_portal_time > 0.0:
		GameClock.timer(self, GameSettings.item_portal_time).timeout.connect(func() -> void:
			for pad: Vector2i in _portals.get(id, []):
				arena.remove_portal(pad)
				arena.report("portal_gone", { "cell": pad })
			_portals.erase(id))


func _add_portal(cell: Vector2i, id: int, color: Color) -> void:
	arena.add_portal(cell, id, color)
	(_portals.get_or_add(id, []) as Array).append(cell)
	Arena.play_sound_everywhere_in(arena, &"portal_place")


# =============================================================================
# ONLINE
# =============================================================================

## Client: what the host says happened. True if it was one of ours.
func apply_event(kind: String, data: Dictionary) -> bool:
	match kind:
		"mine":
			_add_mine(data["cell"], data["owner"], data["color"])
		"mine_gone":
			_remove_mine(data["cell"])
		"decoy":
			var owner := arena.get_player_by_id(data["player"])
			if owner:
				_spawn_decoy(data["id"], owner, data["at"])
				var early: Variant = _early_decoys.take(data["id"])
				if early != null:
					apply_snapshot({ data["id"]: early })
		"decoy_gone":
			for decoy in decoys():
				if decoy.decoy_id == data["id"]:
					_puff(decoy.position)
					_decoys.erase(decoy)
					decoy.queue_free()
		"smoke":
			_show_smoke(data)
		"shockwave":
			_show_shockwave(data["at"])
		"swap":
			_show_swap(data)
		"curse_grenade":
			_throw_curse(data)
		"orbital":
			_show_orbital(data)
		"item_missile":
			_show_missile(data["cell"], data["warning"])
		"portal":
			_add_portal(data["cell"], data["id"], data["color"])
		"portal_gone":
			arena.remove_portal(data["cell"])
		_:
			return false
	return true


## Host: where the decoys are (and which way they look), for clients.
func snapshot() -> Dictionary:
	var result := {}
	for decoy in decoys():
		result[decoy.decoy_id] = [decoy.position, decoy.facing]
	return result


## Client: moves the decoys to where the host says (one we haven't been told
## about yet: when we are - see EarlyRecords).
func apply_snapshot(data: Dictionary) -> void:
	var known := {}
	for decoy in decoys():
		known[decoy.decoy_id] = true
		if data.has(decoy.decoy_id):
			decoy.target_position = data[decoy.decoy_id][0]
			decoy.look(data[decoy.decoy_id][1])
	for id: int in data:
		if not known.has(id):
			_early_decoys.keep(id, data[id])
