extends TestCase
## The Audio autoload: every sound has its files, the once-per-frame and gap
## rules, menu sound priority, volumes, and the game events that play sounds.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

## Sounds that started since the test began, in order.
var _heard: Array[StringName] = []
## Their volumes, in dB.
var _volumes: Array[float] = []
var _saved_volumes: Array[int] = []


func before_each() -> void:
	_heard.clear()
	_volumes.clear()
	Audio.played.connect(_on_played)
	_saved_volumes = [GameSettings.master_volume, GameSettings.music_volume, GameSettings.sfx_volume]


func after_each() -> void:
	Audio.played.disconnect(_on_played)
	GameSettings.master_volume = _saved_volumes[0]
	GameSettings.music_volume = _saved_volumes[1]
	GameSettings.sfx_volume = _saved_volumes[2]
	Audio.stop_music(false)


func _on_played(sound: StringName, volume_db: float) -> void:
	_heard.append(sound)
	_volumes.append(volume_db)


## Lets every sound's gap (and any chain reaction) from earlier tests run
## out, then starts listening.
func _fresh_start() -> void:
	await wait_seconds(0.2)
	_heard.clear()
	_volumes.clear()


# --- Files ---------------------------------------------------------------------

func test_every_sound_has_its_files() -> void:
	for sound: StringName in Audio.SOUNDS:
		for path in Audio.sound_paths(sound):
			assert_true(ResourceLoader.exists(path), path)
		assert_true(Audio.has_sound(sound), sound)


func test_every_music_track_exists() -> void:
	for track in Audio.MUSIC:
		assert_true(ResourceLoader.exists(Audio.MUSIC_DIR + "%s.ogg" % track), track)
	for track in Audio.BATTLE_MUSIC:
		assert_has(Audio.MUSIC, track)


func test_every_powerup_and_curse_has_its_own_pickup_sound() -> void:
	var sounds := {}
	for type: Powerup.Type in Powerup.Type.values():
		var sound := Powerup.pickup_sound(type)
		assert_true(Audio.SOUNDS.has(sound), sound)
		sounds[sound] = true
	assert_eq(sounds.size(), Powerup.Type.size(), "no two types share a sound")


# --- Playing -------------------------------------------------------------------

func test_sound_plays_at_most_once_per_frame() -> void:
	await _fresh_start()
	assert_true(Audio.play(&"bomb_deflect"))
	assert_false(Audio.play(&"bomb_deflect"), "same frame")
	await get_tree().process_frame
	assert_true(Audio.play(&"bomb_deflect"), "next frame")


func test_gap_between_plays() -> void:
	await _fresh_start()
	assert_true(Audio.play(&"bomb_place"))
	await get_tree().process_frame
	assert_false(Audio.play(&"bomb_place"), "inside its gap")
	await wait_seconds(Audio.SOUNDS[&"bomb_place"]["gap"] + 0.02)
	assert_true(Audio.play(&"bomb_place"))


func test_single_explosion_is_a_normal_boom() -> void:
	await _fresh_start()
	Audio.play_explosion(Audio.play)
	assert_eq(_heard, [&"explosion"] as Array[StringName])


func test_chain_reaction_builds_into_a_bigger_blast() -> void:
	await _fresh_start()
	Audio.play_explosion(Audio.play)  # the first bomb: normal boom
	for i in 3:  # three more, a frame apart, like a chain
		await get_tree().process_frame
		Audio.play_explosion(Audio.play)
	await get_tree().process_frame
	assert_eq(_heard, [&"explosion", &"explosion_chain", &"explosion_chain"] as Array[StringName],
		"chain boom at 2 and at 4 bombs")
	assert_true(_volumes[2] > _volumes[1], "louder as the chain grows")


func test_bombs_exploding_in_the_same_frame_join_the_chain() -> void:
	await _fresh_start()
	for i in 4:
		Audio.play_explosion(Audio.play)
	await get_tree().process_frame
	assert_eq(_heard, [&"explosion", &"explosion_chain"] as Array[StringName])
	assert_almost_eq(_volumes[1], Audio.SOUNDS[&"explosion_chain"]["volume"] + Audio.CHAIN_LEVELS[1][1],
		0.0001, "the 4-bomb level, not the 2-bomb one")


func test_new_chain_after_a_pause() -> void:
	await _fresh_start()
	Audio.play_explosion(Audio.play)
	await wait_seconds(Audio.CHAIN_WINDOW + 0.05)
	Audio.play_explosion(Audio.play)
	assert_eq(_heard, [&"explosion", &"explosion"] as Array[StringName])


func test_unknown_sound_is_skipped() -> void:
	assert_false(Audio.play(&"__no_such_sound__"))


func test_only_most_important_menu_sound_plays() -> void:
	await _fresh_start()
	Audio.play_ui(&"ui_move")
	Audio.play_ui(&"ui_back")
	Audio.play_ui(&"ui_confirm")
	await get_tree().process_frame
	assert_eq(_heard, [&"ui_back"] as Array[StringName])


func test_buttons_click_when_pressed() -> void:
	await _fresh_start()
	var button: Button = add_temp(Button.new())
	button.pressed.emit()
	await get_tree().process_frame
	assert_eq(_heard, [&"ui_confirm"] as Array[StringName])


# --- Music and volume ----------------------------------------------------------

func test_music_plays_and_stops() -> void:
	Audio.play_music(&"menu")
	assert_eq(Audio.current_music(), &"menu")
	Audio.play_battle_music()
	assert_has(Audio.BATTLE_MUSIC, Audio.current_music())
	Audio.stop_music()
	assert_eq(Audio.current_music(), &"")


func test_volume_settings_apply_to_buses() -> void:
	var music_bus := AudioServer.get_bus_index(Audio.MUSIC_BUS)
	var sfx_bus := AudioServer.get_bus_index(Audio.SFX_BUS)
	assert_ne(music_bus, -1)
	assert_ne(sfx_bus, -1)
	GameSettings.music_volume = 50
	assert_almost_eq(AudioServer.get_bus_volume_db(music_bus), linear_to_db(0.25), 0.01)
	assert_false(AudioServer.is_bus_mute(music_bus))
	GameSettings.sfx_volume = 0
	assert_true(AudioServer.is_bus_mute(sfx_bus), "0% mutes")


# --- Game events ---------------------------------------------------------------

func _arena_with_player(rows: Array[String]) -> Array:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(rows))
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(arena.get_player_spawn_cell(0))
	arena.register_player(player)
	return [arena, player]


func test_deflect_has_its_own_sound() -> void:
	var setup := _arena_with_player([".1....", "......"])
	var arena: Arena = setup[0]
	arena.place_bomb(Vector2i(0, 0), 1)
	arena.throw_bomb(Vector2i(0, 0), Vector2i.RIGHT)
	await wait_seconds(GameSettings.bomb_fly_delay * 0.5 + 0.02)  # over the player's tile
	_heard.clear()
	assert_true(arena.deflect_bomb(Vector2i(1, 0), Vector2i.DOWN))
	assert_has(_heard, &"bomb_deflect")


func test_curse_pickup_plays_curse_sound() -> void:
	var setup := _arena_with_player(["1."])
	var arena: Arena = setup[0]
	var powerup := arena.spawn_powerup(Vector2i(1, 0), Powerup.Type.CURSE_INVERT)
	powerup.try_collect(setup[1])
	assert_has(_heard, &"pickup_curse_invert")


func test_falling_into_a_hole_is_not_the_death_sound() -> void:
	var setup := _arena_with_player(["1o"])
	var player: Player = setup[1]
	walk_tile(player, Vector2i.RIGHT)
	assert_false(player.is_alive)
	assert_has(_heard, &"player_fall")
	assert_does_not_have(_heard, &"player_death")


func test_real_chain_reaction_plays_the_chain_boom() -> void:
	await _fresh_start()
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows([".........."]))
	for x in range(1, 7):
		arena.place_bomb(Vector2i(x, 0), 1)
	_heard.clear()
	arena.bombs[Vector2i(1, 0)].trigger_explosion()
	await wait_seconds(0.3)
	assert_eq(_heard.count(&"explosion"), 1, "one boom starts the chain")
	assert_eq(_heard.count(&"explosion_chain"), 2, "then bigger at 2 and 4 bombs")


func test_moving_bombs_count_towards_the_chain() -> void:
	await _fresh_start()
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#.............#"]))
	var still := arena.place_bomb(Vector2i(1, 0), 1)
	var flying := arena.place_bomb(Vector2i(4, 0), 1)
	arena.throw_bomb(Vector2i(4, 0), Vector2i.RIGHT)
	var sliding := arena.place_bomb(Vector2i(8, 0), 1)
	arena.kick_bomb(Vector2i(8, 0), Vector2i.RIGHT)
	var still_2 := arena.place_bomb(Vector2i(12, 0), 1)
	assert_true(flying.is_flying)
	assert_true(sliding.is_moving)
	await get_tree().process_frame
	_heard.clear()
	_volumes.clear()
	for bomb: Bomb in [still, flying, sliding, still_2]:
		bomb.trigger_explosion()
	await get_tree().process_frame
	# 4 bombs in one frame: the boom, plus the chain boom at its 4-bomb level.
	assert_eq(_heard, [&"explosion", &"explosion_chain"] as Array[StringName])
	assert_almost_eq(_volumes[1], Audio.SOUNDS[&"explosion_chain"]["volume"] + Audio.CHAIN_LEVELS[1][1])
