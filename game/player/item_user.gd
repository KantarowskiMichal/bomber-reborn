class_name ItemUser
extends Node2D
## A player's items (see Player.ItemType): the one they hold - picked up
## from a crate's drop - and its use, with the interact button (see
## interact). With GameSettings.item_capacity, they can carry more: the
## others wait (`waiting`), oldest first, and the next is held once the one
## in hand is used up (GameSettings.item_uses each). Most go off at once;
## some take more:
## - aiming (orbital strike, teleport): a crosshair the movement keys move
##   about smoothly, at the item's own speed whatever the player's
##   (item_orbital_aim_speed, item_teleport_aim_speed; the player stands
##   still) -
##   the tile it's on is the one it's for; interact again fires, the bomb
##   button cancels (the item's kept), and after GameSettings.item_aim_time
##   it fires wherever the crosshair is,
## - the laser: a beam from the sky (LaserBeam) that strikes where they
##   stand and burns item_laser_time seconds, steered with the movement keys
##   (the player stands still) - but it drifts like on ice, only more so
##   (item_laser_speed, item_laser_grip), so it can be dodged; interact
##   again stops it,
## - the remote bomb: placed, then interact again sets it off,
## - portals: one pad, then interact again for the other.
##
## The host does it all; clients are told what shows (the crosshair, the
## laser - see snapshot). Drawn over everything: the crosshair and laser are
## in arena coordinates, wherever the player is.

const AIM_COLOR := Color(1.0, 0.85, 0.3)
const BAD_AIM_COLOR := Color(1.0, 0.25, 0.25)
const GOOD_AIM_COLOR := Color(0.4, 1.0, 0.5)

var player: Player
## The item they hold (NONE: their hands are free), and how many more
## times it can be used.
var held := Player.ItemType.NONE
var uses_left := 0
## The items they carry besides, waiting their turn: [ItemType, uses left]
## each, oldest first.
var waiting: Array = []
## The items they had when they died, but one in use (an item out there -
## a remote bomb, a portal - stays theirs): see
## GameSettings.item_drop_on_death.
var dropped: Array[Player.ItemType] = []
## Aiming: where the crosshair is (arena px); INF when not aiming.
var aim := Vector2.INF
## The laser: where its beam strikes (arena px); INF when it's off.
var laser_pos := Vector2.INF

var _aim_left := 0.0
var _laser_left := 0.0
var _laser_velocity := Vector2.ZERO
## Seconds until the beam is on (it warns first).
var _laser_warmup := 0.0
## The laser's beam (drawn in the arena's coordinates, like this node).
var _beam: LaserBeam = null
## The remote bomb out there (the item stays held until it goes off).
var _remote_bomb: Bomb = null
## Portals: the first pad placed (and the pair's id), waiting for the second.
var _first_portal := Vector2i(-1, -1)
var _portal_id := 0
var _time := 0.0


func _ready() -> void:
	GameClock.shown_only(self)
	top_level = true
	z_as_relative = false
	z_index = 26


func _process(delta: float) -> void:
	_time += delta
	global_position = player.arena.global_position if player.arena else Vector2.ZERO
	queue_redraw()


# =============================================================================
# HOLDING
# =============================================================================

## Picks up an item: held, if their hands are free; else carried, waiting
## its turn - or, with no room (is_full), instead of the one held.
func take(item: Player.ItemType) -> void:
	var uses := maxi(GameSettings.item_uses, 1)
	if held != Player.ItemType.NONE and not is_full():
		waiting.append([item, uses])
		return
	held = item
	uses_left = uses
	aim = Vector2.INF
	_stop_laser()
	_first_portal = Vector2i(-1, -1)
	_remote_bomb = null


## No room for another item: as many as GameSettings.item_capacity.
func is_full() -> bool:
	return held != Player.ItemType.NONE and 1 + waiting.size() >= maxi(GameSettings.item_capacity, 1)


## Every item they carry: the one held first.
func all_items() -> Array[Player.ItemType]:
	var result: Array[Player.ItemType] = []
	if held != Player.ItemType.NONE:
		result.append(held)
	for entry: Array in waiting:
		result.append(entry[0])
	return result


func is_aiming() -> bool:
	return aim != Vector2.INF


func is_lasering() -> bool:
	return laser_pos != Vector2.INF


## Aiming or steering the laser: the player stands still (see Player).
func holds_still() -> bool:
	return is_aiming() or is_lasering()


## Using the item they hold, part way (aiming, its laser on, its remote
## bomb out, one portal down): they can't swap it for another meanwhile.
func is_busy() -> bool:
	return holds_still() or is_instance_valid(_remote_bomb) or _first_portal.x >= 0


## Used: one use fewer - with none left it's gone, and the next one waiting
## is held.
func _done() -> void:
	uses_left -= 1
	if uses_left <= 0:
		held = Player.ItemType.NONE
		if not waiting.is_empty():
			var next: Array = waiting.pop_front()
			held = next[0]
			uses_left = next[1]
	aim = Vector2.INF
	_stop_laser()
	_first_portal = Vector2i(-1, -1)
	_remote_bomb = null
	queue_redraw()


func _fail() -> void:
	Arena.play_sound_in(player.arena, &"ui_error")


# =============================================================================
# USING
# =============================================================================

## Interact button: uses the item - or carries on with it (fires what's
## aimed, stops the laser, sets off the remote bomb, places the second
## portal).
## An EMP can switch items off (GameSettings.curse_emp_blessings_items):
## nothing new can be used then.
func interact() -> void:
	var arena := player.arena
	if not arena:
		return
	if player.is_emp_switched_off() and not is_busy():
		if held != Player.ItemType.NONE:
			_fail()
		return
	if is_aiming():
		_fire_aimed(false)
		return
	if is_lasering():
		_done()
		return
	var cell := player.grid_pos
	match held:
		Player.ItemType.NONE:
			return
		Player.ItemType.MEGA_BOMB:
			if not arena.can_place_bomb(cell):
				_fail()
				return
			var bomb := arena.place_bomb(cell, maxi(arena.width, arena.height), player.player_color,
				GameSettings.item_mega_bomb_fuse, &"bomb_place", player.get_player_id(), true)
			bomb.pierce = true
			bomb.mega = true
			_done()
		Player.ItemType.VOID_BOMB:
			if not arena.can_place_bomb(cell):
				_fail()
				return
			arena.place_bomb(cell, 1, player.player_color, -1.0, &"bomb_place", player.get_player_id(),
				false, false, true)
			_done()
		Player.ItemType.LASER:
			_start_laser(player.position)
			_laser_left = GameSettings.item_laser_time + GameSettings.item_laser_warning
			Arena.play_sound_in(player.arena, &"laser_charge")
		Player.ItemType.ORBITAL, Player.ItemType.TELEPORT:
			aim = player.position
			_aim_left = GameSettings.item_aim_time
			Arena.play_sound_in(player.arena, &"item_aim")
		Player.ItemType.PANIC:
			var target := arena.blink_target(player)
			if target == Arena.NO_EXIT:
				_fail()
				return
			Arena.play_sound_in(player.arena, &"panic_alarm")
			player.blink_to(target)
			player.make_invulnerable(GameSettings.item_panic_grace)
			_done()
		Player.ItemType.REMOTE_BOMB:
			if is_instance_valid(_remote_bomb) and not _remote_bomb.has_exploded():
				Arena.play_sound_in(player.arena, &"remote_beep")
				_remote_bomb.trigger_explosion()
				_done()
			elif arena.can_place_bomb(cell):
				var reach := GameSettings.item_remote_bomb_range if GameSettings.item_remote_bomb_range > 0 \
					else player.get_bomb_range()
				_remote_bomb = arena.place_bomb(cell, reach, player.player_color, -1.0,
					&"bomb_place", player.get_player_id(), false, true)
				if _remote_bomb and GameSettings.item_remote_bomb_fuse > 0.0:
					_remote_bomb.light_fuse(GameSettings.item_remote_bomb_fuse)  # (still theirs to set off sooner)
			else:
				_fail()
		Player.ItemType.MINE:
			if arena.gadgets.place_mine(cell, player):
				_done()
			else:
				_fail()
		Player.ItemType.SWAP:
			var other := swap_target()
			if other == null:
				_fail()
				return
			arena.gadgets.swap(player, other)
			_done()
		Player.ItemType.SHOCKWAVE:
			arena.gadgets.shockwave(player)
			_done()
		Player.ItemType.CURSE_GRENADE:
			var victim := _nearest_other()
			if victim == null:
				_fail()
				return
			arena.gadgets.curse_grenade(player, victim)
			_done()
		Player.ItemType.DECOY:
			arena.gadgets.add_decoy(player)
			_done()
		Player.ItemType.PORTAL:
			if not arena.can_place_portal(cell) or cell == _first_portal:
				_fail()
				return
			if _first_portal.x < 0:
				_portal_id = arena.new_portal_id()
				arena.gadgets.place_portal(cell, _portal_id, player.player_color, false)
				_first_portal = cell
			else:
				arena.gadgets.place_portal(cell, _portal_id, player.player_color, true)
				player.mark_arrived(cell)  # (standing on it: not sent through at once)
				_done()
		Player.ItemType.SMOKE:
			arena.gadgets.smoke(cell)
			_done()
		Player.ItemType.SUPPLY_DROP:
			if arena.airdrops.call_in_near(cell, maxi(GameSettings.item_supply_drop_count, 1)).is_empty():
				_fail()
				return
			Arena.play_sound_in(player.arena, &"supply_flare")
			_done()
		Player.ItemType.GAS_VENT:
			if arena.vents.place_item_vent(cell, player.player_color):
				_done()
			else:
				_fail()


## Aiming: the bomb button puts it away (still theirs).
func cancel_aim() -> void:
	aim = Vector2.INF
	queue_redraw()


## Host, every frame they're in control: aiming runs out (it fires), the
## laser burns, a remote bomb that went off some other way is done with.
func update(delta: float) -> void:
	if is_aiming():
		_aim_left -= delta
		if _aim_left <= 0.0:
			_fire_aimed(true)
	if is_lasering():
		_laser_left -= delta
		if _laser_warmup > 0.0:
			_laser_warmup -= delta
			if _laser_warmup <= 0.0:
				_beam.warning = 0.0
		if _laser_warmup <= 0.0:
			_burn()
		if _laser_left <= 0.0:
			_done()
	if held == Player.ItemType.REMOTE_BOMB and _remote_bomb != null \
			and (not is_instance_valid(_remote_bomb) or _remote_bomb.has_exploded()):
		_done()  # (fire set it off, or it fell in a hole)


## How fast the crosshair of the item being aimed moves (tiles/s) - its
## own setting, not the player's speed.
func aim_speed() -> float:
	if held == Player.ItemType.TELEPORT:
		return GameSettings.item_teleport_aim_speed
	return GameSettings.item_orbital_aim_speed


## Host: the movement keys move the crosshair - smoothly, at the item's own
## speed (aim_speed) - or push the laser's beam about: it speeds up and slows down
## like a player on ice, only slipperier (GameSettings.item_laser_grip).
func steer(input: Vector2, delta: float) -> void:
	var area := Rect2(Vector2.ZERO, Grid.grid_size_to_world(player.arena.width, player.arena.height))
	if is_aiming():
		steer_aim(input, delta)
	elif is_lasering() and _laser_warmup <= 0.0:
		var wanted := input.limit_length(1.0) * GameSettings.item_laser_speed * Grid.TILE_SIZE
		_laser_velocity = _laser_velocity.lerp(wanted, 1.0 - exp(-GameSettings.item_laser_grip * delta))
		laser_pos += _laser_velocity * delta
		var inside := laser_pos.clamp(area.position + Vector2.ONE * 8.0, area.end - Vector2.ONE * 8.0)
		if not inside.is_equal_approx(laser_pos):
			_laser_velocity = Vector2.ZERO  # (against the edge: it stops)
		laser_pos = inside
		_beam.position = laser_pos


## Moves the crosshair (while aiming): `input` the way, for `delta` seconds
## - on the host as the player steers, and on their own machine at once
## (see Player.predict).
func steer_aim(input: Vector2, delta: float) -> void:
	if not is_aiming():
		return
	var area := Rect2(Vector2.ZERO, Grid.grid_size_to_world(player.arena.width, player.arena.height))
	aim = (aim + input.limit_length(1.0) * aim_speed() * Grid.TILE_SIZE * delta) \
		.clamp(area.position, area.end - Vector2.ONE)
	queue_redraw()


## Host: the player is out - the laser and aiming stop; a remote bomb out
## there gets a fuse after all.
func on_death() -> void:
	dropped = all_items()
	if is_instance_valid(_remote_bomb) or _first_portal.x >= 0:
		dropped.pop_front()  # (in use)
	if is_instance_valid(_remote_bomb) and not _remote_bomb.has_exploded():
		_remote_bomb.light_fuse(GameSettings.bomb_fuse_time)
	waiting.clear()
	uses_left = 0
	_done()


## Fires what's aimed: the orbital strike, or the jump (only to a tile they
## can stand on - if it's not, nothing happens; when time's up, the item
## is put away).
func _fire_aimed(timed_out: bool) -> void:
	var cell := Grid.world_to_grid(aim)
	match held:
		Player.ItemType.ORBITAL:
			player.arena.gadgets.orbital(cell)
			_done()
		Player.ItemType.TELEPORT:
			if can_teleport_to(cell):
				player.blink_to(cell)
				_done()
			elif timed_out:
				cancel_aim()
			else:
				_fail()


## A tile the teleport can land on: one to stand on, with nothing in the
## way (no wall, crate, bomb or hole).
func can_teleport_to(cell: Vector2i) -> bool:
	var arena := player.arena
	return arena.is_tile_walkable(cell) and not arena.is_hole(cell) and not arena.has_bomb_at(cell)


## Swap ray: the player most nearly in line ahead of them - the way they
## face, not behind them; null if there's none.
func swap_target() -> Player:
	var ahead := Vector2(player.facing_direction)
	var best: Player = null
	var best_off := INF
	var best_along := INF
	for other in player.arena.players:
		if other == player or not is_instance_valid(other) or not other.is_alive or other.is_ghost():
			continue
		var offset := other.position - player.position
		var along := offset.dot(ahead)
		if along <= 1.0:
			continue  # (beside or behind)
		var off := absf(offset.cross(ahead))
		if off < best_off - 0.01 or (absf(off - best_off) <= 0.01 and along < best_along):
			best = other
			best_off = off
			best_along = along
	return best


## The nearest other player (not a ghost), or null.
func _nearest_other() -> Player:
	var best: Player = null
	for other in player.arena.players:
		if other == player or not is_instance_valid(other) or not other.is_alive or other.is_ghost():
			continue
		if best == null or player.position.distance_to(other.position) < player.position.distance_to(best.position):
			best = other
	return best


# =============================================================================
# THE LASER
# =============================================================================

func _start_laser(at: Vector2) -> void:
	laser_pos = at
	_laser_velocity = Vector2.ZERO
	_laser_warmup = GameSettings.item_laser_warning
	if not _beam:
		_beam = LaserBeam.new()
		add_child(_beam)
	_beam.setup(at, GameSettings.item_laser_warning)


func _stop_laser() -> void:
	laser_pos = Vector2.INF
	if _beam:
		_beam.queue_free()
		_beam = null


## Host: what the beam strikes burns - crates break, bombs go off, players
## (not its owner, ghosts or anyone who can't be hurt) die, decoys pop.
func _burn() -> void:
	var arena := player.arena
	var cell := Grid.world_to_grid(laser_pos)
	if arena.get_cell_type(cell) == Arena.CellType.SOFT_BLOCK:
		arena.burn_block(cell)
	for bomb in arena.bombs_at(cell):
		bomb.trigger_explosion()
	var reach := LaserBeam.REACH + GameSettings.player_hitbox_size * 0.5
	for other in arena.players:
		if other == player or not is_instance_valid(other) or not other.is_alive or other.is_ghost() \
				or other.is_invulnerable() or GameSettings.debug_invincible:
			continue
		if other.position.distance_to(laser_pos) < reach:
			arena.kill_player(other, (other.position - laser_pos).normalized())
	for decoy in arena.gadgets.decoys():
		if decoy.position.distance_to(laser_pos) < reach:
			arena.gadgets.pop_decoy(decoy)


# =============================================================================
# ONLINE
# =============================================================================

## Client: where the host's player aims and steers the laser (INF: they
## don't) - see SnapshotCodec.
func apply_aim(aim_at: Vector2, beam_at: Vector2) -> void:
	aim = aim_at
	if beam_at == Vector2.INF:
		_stop_laser()
	else:
		if not is_lasering():
			_start_laser(beam_at)
		laser_pos = beam_at
		_beam.target_position = beam_at
	queue_redraw()


## Client: what the host's player holds, its uses left, and the items
## waiting after it.
func apply_items(item: int, uses: int, waiting_items: Array) -> void:
	held = item as Player.ItemType
	uses_left = uses
	waiting = waiting_items.map(func(waiting_item: int) -> Array: return [waiting_item, 1])
	queue_redraw()


# =============================================================================
# DRAWING
# =============================================================================

func _draw() -> void:
	if not is_instance_valid(player) or not player.is_alive:
		return
	if is_aiming():
		_draw_crosshair()


## Aiming: the tile it's for, highlighted - for the orbital strike with
## the area it'll hit, for the teleport green where they can land and red
## where they can't - and the crosshair itself, moving smoothly.
func _draw_crosshair() -> void:
	var cell := Grid.world_to_grid(aim)
	var center := Grid.grid_to_world(cell)
	var color := AIM_COLOR
	if held == Player.ItemType.TELEPORT:
		color = GOOD_AIM_COLOR if can_teleport_to(cell) else BAD_AIM_COLOR
	elif held == Player.ItemType.ORBITAL:
		color = BAD_AIM_COLOR
		draw_circle(center, GameSettings.item_orbital_radius * Grid.TILE_SIZE, Color(BAD_AIM_COLOR, 0.12))
		draw_arc(center, GameSettings.item_orbital_radius * Grid.TILE_SIZE, 0.0, TAU, 40, Color(BAD_AIM_COLOR, 0.5), 2.0, true)
	var pulse := 0.5 + 0.5 * sin(_time * 8.0)
	var half := Grid.TILE_SIZE * 0.5 - 2.0
	draw_rect(Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0), Color(color, 0.18 + 0.12 * pulse))
	draw_rect(Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0), Color(color, 0.9), false, 2.5)
	# The crosshair, where it is.
	var size := 14.0
	draw_arc(aim, size, 0.0, TAU, 24, color, 2.5, true)
	for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(aim + side * size * 0.5, aim + side * size * 1.5, color, 2.5, true)
	draw_circle(aim, 2.0, color)
	# The line back to the player.
	draw_dashed_line(player.position, aim, Color(color, 0.35), 1.5, 6.0)
