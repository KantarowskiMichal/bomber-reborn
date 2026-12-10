extends TestCase
## Death animations for players killed by explosions: which one is picked
## (weights from the settings), and that every one plays and cleans up.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const SettingsScene := preload("res://ui/settings_menu/settings_menu.tscn")

var _heard: Array[StringName] = []


func before_each() -> void:
	_heard.clear()
	Audio.played.connect(_on_played)


func after_each() -> void:
	Audio.played.disconnect(_on_played)


func _on_played(sound: StringName, _volume_db: float) -> void:
	_heard.append(sound)


func _set_weights(dust: int, ghost: int, shatter: int, melt: int, blast_off: int, launch := 0, gore := 0) -> void:
	GameSettings.death_weight_dust = dust
	GameSettings.death_weight_ghost = ghost
	GameSettings.death_weight_shatter = shatter
	GameSettings.death_weight_melt = melt
	GameSettings.death_weight_blast_off = blast_off
	GameSettings.death_weight_launch = launch
	GameSettings.death_weight_gore = gore


# --- Picking ---------------------------------------------------------------------

func test_every_style_has_a_setting() -> void:
	for style: DeathEffect.Style in DeathEffect.Style.values():
		var key: String = DeathEffect.STYLE_SETTINGS[style]
		assert_true(GameSettings.DEFAULTS.has(key), key)


func test_only_style_with_weight_is_picked() -> void:
	_set_weights(0, 0, 0, 7, 0)
	for i in 20:
		assert_eq(DeathEffect.pick_style(), DeathEffect.Style.MELT)


func test_weights_split_the_chances() -> void:
	_set_weights(1, 3, 0, 0, 0)  # dust 25%, ghost 75%
	assert_eq(DeathEffect.pick_style(0.0), DeathEffect.Style.DUST)
	assert_eq(DeathEffect.pick_style(0.24), DeathEffect.Style.DUST)
	assert_eq(DeathEffect.pick_style(0.26), DeathEffect.Style.GHOST)
	assert_eq(DeathEffect.pick_style(0.999), DeathEffect.Style.GHOST)


func test_all_weights_zero_means_dust() -> void:
	_set_weights(0, 0, 0, 0, 0)
	assert_eq(DeathEffect.pick_style(), DeathEffect.Style.DUST)


func test_default_weights_give_every_style_a_chance() -> void:
	var seen := {}
	for i in 200:
		seen[DeathEffect.pick_style()] = true
	assert_eq(seen.size(), DeathEffect.Style.size())


# --- Playing -----------------------------------------------------------------------

func test_every_style_plays_its_own_sound_and_cleans_up() -> void:
	GameSettings.explosion_duration = 0.1
	var sounds := {}
	for style: DeathEffect.Style in DeathEffect.Style.values():
		if style == DeathEffect.Style.GORE:
			continue  # the body stays - see the gore tests
		var arena: Arena = add_temp(ArenaScene.instantiate())
		arena.build(level_from_rows([".....", "....."]))
		var player: Player = PlayerScene.instantiate()
		player.arena = arena
		add_temp(player)
		player.spawn_at(Vector2i(2, 1))
		arena._create_explosion(Vector2i(2, 0), 1)
		var effect := DeathEffect.create(style, player, arena, Vector2i(2, 1), arena.get_blast_direction(Vector2i(2, 1)))
		arena.add_effect(effect)
		_heard.clear()
		await wait_seconds(0.1 + DeathEffect.AFTER_FIRE_DELAY + 0.1)
		assert_false(effect.is_scorched(), "%s: animation started" % style)
		assert_eq(_heard.size(), 1, "%s: one sound" % style)
		if not _heard.is_empty():
			sounds[_heard[0]] = true
		await wait_seconds(minf(effect._finale_duration(), 3.0) + 0.1)
		assert_false(is_instance_valid(effect), "%s: gone afterwards" % style)
	assert_eq(sounds.size(), DeathEffect.Style.size() - 1, "each style sounds different")


func test_blast_off_stays_inside_the_arena() -> void:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["....."]))
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(4, 0))  # right edge, blown further right
	var effect := DeathEffect.create(DeathEffect.Style.BLAST_OFF, player, arena, Vector2i(4, 0), Vector2.RIGHT)
	var landing: Vector2 = effect.position + effect._flight_position(BlastOffEffect.FLIGHT_TIME)
	assert_true(Rect2(Vector2.ZERO, arena.get_pixel_size()).has_point(landing), str(landing))
	effect.free()


func test_launch_flies_with_the_blast_until_off_screen() -> void:
	GameSettings.explosion_duration = 0.1
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows([".....", "....."]))
	var player: Player = PlayerScene.instantiate()
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(2, 1))
	arena._create_explosion(Vector2i(2, 0), 1)  # the bomb is above: flies down
	var effect := DeathEffect.create(DeathEffect.Style.LAUNCH, player, arena, Vector2i(2, 1), arena.get_blast_direction(Vector2i(2, 1)))
	arena.add_effect(effect)
	assert_eq(effect._flight_position(0.5).normalized(), Vector2.DOWN, "in the blast's direction")
	await wait_seconds(0.1 + DeathEffect.AFTER_FIRE_DELAY + 0.2)
	assert_true(is_instance_valid(effect), "still flying across the screen")
	await wait_seconds(2.5)
	assert_false(is_instance_valid(effect), "gone once off the screen")


# --- Settings menu -------------------------------------------------------------------

func test_settings_show_each_chance_as_a_percentage() -> void:
	_set_weights(10, 30, 0, 60, 0)
	GameSettings.show_advanced_settings = true  # the chances are advanced options
	SceneRouter._settings_request = { "menu": SettingsCatalog.MATCH, "return_to": SceneRouter.MAIN_MENU }
	var menu: Control = add_temp(SettingsScene.instantiate())
	menu.show_tab(2)  # Players
	GameSettings.show_advanced_settings = false
	var labels: Dictionary = menu._share_labels["death"]
	assert_eq(labels["death_weight_dust"].text, "10%")
	assert_eq(labels["death_weight_ghost"].text, "30%")
	assert_eq(labels["death_weight_shatter"].text, "0%")
	assert_eq(labels["death_weight_melt"].text, "60%")
	GameSettings.death_weight_shatter = 100
	menu._refresh_shares("death")
	assert_eq(labels["death_weight_shatter"].text, "50%")
	assert_eq(labels["death_weight_melt"].text, "30%")
