extends TestCase
## The hidden debug menu (~) and what it shows.

const ArenaScene := preload("res://game/arena/arena.tscn")


func after_each() -> void:
	if DebugMenu.is_open():
		DebugMenu.toggle()


func _console_key() -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_QUOTELEFT
	key.pressed = true
	return key


func test_the_console_key_opens_and_closes_it() -> void:
	assert_false(DebugMenu.is_open(), "hidden")
	DebugMenu._input(_console_key())
	assert_true(DebugMenu.is_open())
	DebugMenu._input(_console_key())
	assert_false(DebugMenu.is_open())


func test_the_bomb_tile_option_is_a_setting() -> void:
	DebugMenu.toggle()
	DebugMenu._bomb_cells.button_pressed = true
	assert_true(GameSettings.debug_bomb_cells)
	DebugMenu._bomb_cells.button_pressed = false
	assert_false(GameSettings.debug_bomb_cells)


func test_bombs_tint_the_tile_they_count_as_being_on() -> void:
	GameSettings.bomb_move_delay = 0.4
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#######", "#.....#", "#######"]))
	var bomb := arena.place_bomb(Vector2i(1, 1), 1)
	var marker: CellMarker = bomb.get_node("CellMarker")
	await get_tree().process_frame
	assert_false(marker.visible, "off unless asked for")
	GameSettings.debug_bomb_cells = true
	arena.kick_bomb(Vector2i(1, 1), Vector2i.RIGHT)
	await wait_seconds(0.1)
	assert_true(marker.visible)
	assert_eq(marker.position, Grid.grid_to_world_corner(Vector2i(1, 1)), "still its tile early in the step")
	await wait_seconds(0.2)
	assert_eq(marker.position, Grid.grid_to_world_corner(Vector2i(2, 1)), "the next one past halfway")


func test_invincible_players_survive_fire_and_holes() -> void:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#####", "#..o#", "#####"]))
	var player: Player = preload("res://game/player/player.tscn").instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	DebugMenu.toggle()
	DebugMenu._invincible.button_pressed = true
	assert_true(GameSettings.debug_invincible)
	arena._create_explosion(Vector2i(1, 1), 1)
	arena._process(0.0)
	assert_true(player.is_alive, "fire doesn't kill")
	player.grid_pos = Vector2i(3, 1)
	assert_false(player.fall_if_on_hole(), "nor does a hole")
	assert_true(player.is_alive)
	DebugMenu._invincible.button_pressed = false
	player.grid_pos = Vector2i(1, 1)  # back in the fire
	arena._process(0.0)
	assert_false(player.is_alive, "back to normal when it's off")


# --- Starting sudden death ------------------------------------------------------------

func test_the_fps_counter_is_a_setting_shown_with_the_menu_closed() -> void:
	assert_eq(DebugMenu.fps_text(), "", "hidden by default")
	DebugMenu.toggle()
	DebugMenu._show_fps.button_pressed = true
	assert_true(GameSettings.debug_show_fps)
	DebugMenu.toggle()
	assert_false(DebugMenu.is_open())
	assert_true(DebugMenu.fps_text().ends_with(" FPS"), DebugMenu.fps_text())
	DebugMenu.toggle()
	DebugMenu._show_fps.button_pressed = false
	assert_eq(DebugMenu.fps_text(), "")


func test_the_network_stats_are_a_setting_measured_only_while_shown() -> void:
	assert_eq(DebugMenu.net_text(), "", "hidden by default")
	assert_false(Net.stats.enabled, "not measuring")
	DebugMenu.toggle()
	DebugMenu._show_net.button_pressed = true
	assert_true(GameSettings.debug_show_net)
	assert_true(Net.stats.enabled, "measuring")
	DebugMenu.toggle()
	assert_true(DebugMenu.net_text().begins_with("NET  offline"), DebugMenu.net_text())
	DebugMenu.toggle()
	DebugMenu._show_net.button_pressed = false
	assert_eq(DebugMenu.net_text(), "")
	assert_false(Net.stats.enabled, "stopped")
	DebugMenu.toggle()


func test_every_sudden_death_can_be_picked() -> void:
	assert_eq(DebugMenu._scenario.item_count, SuddenDeath.Scenario.size())
	DebugMenu.toggle()
	assert_true(DebugMenu._start_button.disabled, "not in the menus: there's no round")


func test_the_picked_sudden_death_starts_now() -> void:
	GameSettings.sudden_death_time = 0.0  # (off this round - it starts anyway)
	var game: Game = add_temp(preload("res://game/game.tscn").instantiate())
	assert_eq(game.debug_start_sudden_death(SuddenDeath.Scenario.LASER), "")
	var sudden: SuddenDeath = game.get_node("Arena/SuddenDeath")
	assert_eq(sudden.scenario, SuddenDeath.Scenario.LASER)
	assert_eq(sudden._lasers.size(), 1, "the beam is on its way")
	assert_ne(game.debug_start_sudden_death(SuddenDeath.Scenario.SNAIL), "", "once a round")


func test_the_console_key_types_in_a_text_box_instead() -> void:
	var box: LineEdit = add_temp(LineEdit.new())
	box.grab_focus()
	DebugMenu._input(_console_key())
	assert_false(DebugMenu.is_open(), "typing, not opening")
	box.release_focus()
	DebugMenu._input(_console_key())
	assert_true(DebugMenu.is_open(), "opens once nothing is being typed")
	DebugMenu.toggle()
