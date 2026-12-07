extends TestCase
## What happens to curses lying on the floor: a cursed player touching one
## (GameSettings.curse_when_cursed - stack, leave, replace, knock away,
## replace and knock the old one away) and an explosion hitting one
## (curse_when_blasted - destroyed, not affected, knocked away). Knocked
## away, a curse flies in an arc to a random free tile.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

const CURSE_CELL := Vector2i(2, 1)

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	GameSettings.explosion_duration = 0.2


func _build(rows: Array[String] = ["#######", "#.....#", "#.....#", "#######"]) -> void:
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)


## A curse lying at CURSE_CELL, no longer immune.
func _curse_on_floor(type := Powerup.Type.CURSE_SPEED) -> Powerup:
	var powerup := arena.spawn_powerup(CURSE_CELL, type)
	powerup._is_immune = false
	return powerup


## The cursed player (INVERT) touches the curse at CURSE_CELL.
func _touch(powerup: Powerup) -> void:
	player.apply_curse(Player.CurseType.INVERT)
	arena._offer_powerup(player, powerup)


## Waits until no power-up is in the air.
func _until_landed() -> bool:
	for i in 200:
		if arena._flying_powerups.is_empty():
			return true
		await get_tree().process_frame
	return false


func _lying_curses() -> Array:
	return arena.powerups.values().filter(func(p: Powerup) -> bool: return Powerup.is_curse(p.type))


# --- A cursed player touches a curse ---------------------------------------------------

func test_cursed_player_leaves_a_curse() -> void:
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.IGNORE
	_build()
	var curse := _curse_on_floor()
	_touch(curse)
	assert_eq(player.curses.keys(), [Player.CurseType.INVERT])
	assert_eq(arena.powerups.get(CURSE_CELL), curse, "still lying there")


func test_cursed_player_stacks_a_curse() -> void:
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.STACK
	GameSettings.curse_duration = 10.0
	_build()
	_touch(_curse_on_floor())
	assert_eq(player.curses.keys(), [Player.CurseType.INVERT, Player.CurseType.SPEED], "both at once")
	assert_true(player.has_curse(Player.CurseType.SPEED) and player.has_curse(Player.CurseType.INVERT))
	assert_eq(player.active_curse, Player.CurseType.SPEED, "the newest shows")
	assert_false(arena.powerups.has(CURSE_CELL), "taken")
	assert_almost_eq(player.get_speed(), GameSettings.curse_speed, 0.01, "the speed curse works...")
	assert_eq(player.apply_curse_to_direction(Vector2.UP), Vector2.DOWN, "...and so does the invert one")


func test_the_same_curse_stacked_lasts_longer() -> void:
	GameSettings.curse_duration = 10.0
	_build()
	player.apply_curse(Player.CurseType.SPEED)
	player._tick_curse(4.0)
	player.add_curse(Player.CurseType.SPEED)
	assert_almost_eq(player.get_curse_time_left(), 16.0, 0.01, "6 left + 10 more")


func test_stacked_curses_wear_off_one_by_one() -> void:
	GameSettings.curse_duration = 10.0
	_build()
	player.apply_curse(Player.CurseType.INVERT)
	player._tick_curse(5.0)
	player.add_curse(Player.CurseType.SPEED)
	player._tick_curse(5.5)
	assert_eq(player.curses.keys(), [Player.CurseType.SPEED], "the older one is over")
	player._tick_curse(5.0)
	assert_false(player.has_active_curse())


func test_cursed_player_replaces_their_curse() -> void:
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.REPLACE
	_build()
	_touch(_curse_on_floor())
	assert_eq(player.curses.keys(), [Player.CurseType.SPEED])
	assert_true(_lying_curses().is_empty(), "the old one is just gone")
	assert_true(arena._flying_powerups.is_empty())


func test_cursed_player_knocks_a_curse_away() -> void:
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.KNOCK_AWAY
	_build()
	var curse := _curse_on_floor()
	_touch(curse)
	assert_eq(player.curses.keys(), [Player.CurseType.INVERT], "not taken")
	assert_false(arena.powerups.has(CURSE_CELL), "off the floor...")
	assert_true(curse.is_flying(), "...and in the air")
	assert_eq(arena.get_cell_type(CURSE_CELL), Arena.CellType.EMPTY)
	assert_true(await _until_landed())
	assert_false(curse.is_flying())
	assert_ne(curse.grid_pos, CURSE_CELL, "somewhere else")
	assert_eq(arena.powerups.get(curse.grid_pos), curse, "lying there now")
	assert_eq(curse.position, Grid.grid_to_world(curse.grid_pos))


func test_cursed_player_replaces_and_knocks_the_old_one_away() -> void:
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.REPLACE_KNOCK_OLD
	_build()
	_touch(_curse_on_floor())
	assert_eq(player.curses.keys(), [Player.CurseType.SPEED], "the new one")
	assert_eq(arena._flying_powerups.size(), 1, "the old one flies off")
	assert_true(await _until_landed())
	var lying := _lying_curses()
	assert_eq(lying.size(), 1)
	assert_eq((lying[0] as Powerup).type, Powerup.Type.CURSE_INVERT)


func test_a_player_without_a_curse_just_takes_it() -> void:
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.KNOCK_AWAY
	_build()
	arena._offer_powerup(player, _curse_on_floor())
	assert_eq(player.curses.keys(), [Player.CurseType.SPEED])


func test_flying_curses_cant_be_taken_or_burnt() -> void:
	GameSettings.curse_when_cursed = GameSettings.CurseWhenCursed.KNOCK_AWAY
	_build()
	var curse := _curse_on_floor()
	_touch(curse)
	curse.force_destroy()
	curse.collect_curse(player, true)
	assert_true(is_instance_valid(curse) and curse.is_flying(), "untouched up there")
	assert_eq(player.curses.keys(), [Player.CurseType.INVERT])


# --- An explosion hits a curse ---------------------------------------------------------

func test_blasted_curse_is_destroyed() -> void:
	GameSettings.curse_when_blasted = GameSettings.CurseWhenBlasted.DESTROY
	_build()
	_curse_on_floor()
	arena._create_explosion(CURSE_CELL + Vector2i.RIGHT, 1)  # spreads through it
	assert_true(_lying_curses().is_empty())


func test_blasted_curse_is_not_affected() -> void:
	GameSettings.curse_when_blasted = GameSettings.CurseWhenBlasted.UNAFFECTED
	_build()
	var curse := _curse_on_floor()
	arena._create_explosion(CURSE_CELL + Vector2i.RIGHT, 1)  # spreads through it
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_eq(arena.powerups.get(CURSE_CELL), curse)
	assert_false(curse.is_flying())


func test_blasted_curse_is_knocked_away_out_of_the_fire() -> void:
	GameSettings.curse_when_blasted = GameSettings.CurseWhenBlasted.KNOCK_AWAY
	GameSettings.explosion_duration = 3.0
	_build()
	var curse := _curse_on_floor()
	arena._create_explosion(CURSE_CELL + Vector2i.RIGHT, 1)  # spreads through it
	assert_true(curse.is_flying())
	assert_true(await _until_landed())
	assert_eq(arena.powerups.get(curse.grid_pos), curse)
	assert_false(arena.is_burning(curse.grid_pos), "not into the fire")


func test_blast_rules_are_only_for_curses() -> void:
	GameSettings.curse_when_blasted = GameSettings.CurseWhenBlasted.UNAFFECTED
	_build()
	var powerup := arena.spawn_powerup(CURSE_CELL, Powerup.Type.EXTRA_BOMB)
	powerup._is_immune = false
	arena._create_explosion(CURSE_CELL + Vector2i.RIGHT, 1)
	assert_false(arena.powerups.has(CURSE_CELL), "a power-up burns as always")


# --- Where knocked-away curses land ----------------------------------------------------

func test_curses_land_where_a_launchers_bomb_could() -> void:
	_build(["#######", "#.wA.A#", "#>L.o.#", "#######"])
	arena.place_bomb(Vector2i(4, 1), 1)
	arena.spawn_powerup(Vector2i(3, 2), Powerup.Type.KICK)
	var spots := arena.powerup_landing_spots(Vector2i(-1, -1))
	for cell: Vector2i in [Vector2i(2, 1), Vector2i(4, 2), Vector2i(4, 1), Vector2i(3, 2)]:
		assert_false(cell in spots, "not on %s (warp field, hole, bomb, power-up)" % cell)
	for cell: Vector2i in [Vector2i(3, 1), Vector2i(5, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(1, 1)]:
		assert_true(cell in spots, "on %s (pads, belt, launcher, where a player stands)" % cell)
	for cell in spots:
		assert_true(cell in arena.launch_targets(Vector2i(-1, -1)), "the launcher's own rule")


func test_curses_never_land_in_fire() -> void:
	GameSettings.explosion_duration = 3.0
	_build()
	arena._create_explosion(Vector2i(3, 1), 1)
	var spots := arena.powerup_landing_spots(Vector2i(-1, -1))
	for cell in spots:
		assert_false(arena.is_burning(cell))
	assert_true(Vector2i(5, 2) in spots)


func test_a_curse_on_a_pad_or_launcher_just_lies_there() -> void:
	_build(["#######", "#..A.A#", "#.L...#", "#######"])
	var on_pad := arena._new_flying_powerup(Powerup.Type.CURSE_SPEED, player.position)
	arena._fly_powerup(on_pad, Vector2i(3, 1))
	var on_launcher := arena._new_flying_powerup(Powerup.Type.CURSE_BOMBS, player.position)
	arena._fly_powerup(on_launcher, Vector2i(2, 2))
	assert_true(await _until_landed())
	for i in 10:
		await get_tree().process_frame
	assert_eq(arena.powerups.get(Vector2i(3, 1)), on_pad, "not sent to the other pad")
	assert_false(arena.powerups.has(Vector2i(5, 1)))
	assert_eq(arena.powerups.get(Vector2i(2, 2)), on_launcher, "not shot off")
	assert_false(on_launcher.is_flying())


func test_a_client_sees_the_curse_fly_too() -> void:
	_build()
	arena.authority = false
	var curse := arena._add_powerup(CURSE_CELL, Powerup.Type.CURSE_BOMBS)
	arena.apply_event("powerup_knock", { "cell": CURSE_CELL, "from": curse.position,
		"to": Vector2i(5, 2), "type": Powerup.Type.CURSE_BOMBS })
	assert_true(curse.is_flying())
	assert_true(await _until_landed())
	assert_eq(arena.powerups.get(Vector2i(5, 2)), curse)
	# A thrown-off old curse (from a player, not the floor) appears in the air.
	arena.apply_event("powerup_knock", { "cell": Arena.NO_EXIT, "from": player.position,
		"to": Vector2i(4, 2), "type": Powerup.Type.CURSE_SPEED })
	assert_true(await _until_landed())
	assert_eq((arena.powerups.get(Vector2i(4, 2)) as Powerup).type, Powerup.Type.CURSE_SPEED)


func test_a_curse_in_the_middle_of_a_blast_is_knocked_away_too() -> void:
	GameSettings.curse_when_blasted = GameSettings.CurseWhenBlasted.KNOCK_AWAY
	GameSettings.explosion_duration = 3.0
	_build()
	var curse := _curse_on_floor()
	arena._create_explosion(CURSE_CELL, 0)  # right on it: the fire touches it a physics frame later
	for i in 5:
		await get_tree().physics_frame
	assert_true(curse.is_flying() or curse.grid_pos != CURSE_CELL, "knocked away")
