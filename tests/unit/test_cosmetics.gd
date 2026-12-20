extends TestCase
## Outfits (Cosmetics): an item in each slot - the shape too. Blessings put
## their own items on over the player's, in the same slots, while they last.
## And the characters players make (Characters): a name and an outfit,
## saved.

const TMP_PATH := "user://test_tmp_characters.cfg"
const PlayerScene := preload("res://game/player/player.tscn")


func after_each() -> void:
	if FileAccess.file_exists(TMP_PATH):
		DirAccess.remove_absolute(TMP_PATH)


func _outfit(changes: Dictionary) -> Dictionary:
	var outfit := Cosmetics.default_outfit()
	outfit.merge(changes, true)
	return outfit


func test_players_pick_only_their_own_items() -> void:
	for slot in Cosmetics.SLOTS:
		assert_true(Cosmetics.choices(slot).size() >= 5, slot)
	assert_false("drill" in Cosmetics.choices("hand"), "a blessing's")
	assert_false("ghost" in Cosmetics.choices("shape"))
	assert_true("none" in Cosmetics.choices("hat"))
	assert_false("none" in Cosmetics.choices("shape"), "a body has a shape")


func test_outfits_from_outside_are_cleaned() -> void:
	var cleaned := Cosmetics.clean({ "shape": "ghost", "hat": "crown", "eyes": "laser_eyes", "hand": 7 })
	assert_eq(cleaned, _outfit({ "hat": "crown" }), "only what players can pick")
	assert_eq(Cosmetics.clean("junk"), Cosmetics.default_outfit())


func test_blessings_put_their_items_on_over_the_players() -> void:
	var mine := _outfit({ "shape": "star", "hat": "top_hat", "eyes": "shades", "hand": "balloon" })
	var sapper := Cosmetics.wearing(mine, [Player.BlessingType.SAPPER])
	assert_eq(sapper["hat"], "bomb_helmet")
	assert_eq(sapper["eyes"], "bomb_visor")
	assert_eq(sapper["body"], "bomb_suit")
	assert_eq(sapper["hand"], "pliers")
	assert_eq(sapper["shape"], "star", "their own shape still")
	var ghost := Cosmetics.wearing(mine, [Player.BlessingType.GHOST])
	assert_eq([ghost["shape"], ghost["eyes"], ghost["hat"]], ["ghost", "ghost_face", "top_hat"], "a ghost in a top hat")
	assert_eq(Cosmetics.wearing(mine, [Player.BlessingType.FRENZY]), mine, "frenzy wears nothing")
	assert_eq(Cosmetics.wearing(mine, []), mine, "over: their own again")


func test_a_chomper_wears_nothing_but_its_ball() -> void:
	var mine := _outfit({ "shape": "star", "hat": "crown", "eyes": "shades", "body": "cape", "hand": "flag" })
	assert_eq(Cosmetics.wearing(mine, [Player.BlessingType.CHOMP]),
		{ "shape": "chomper", "hat": "none", "eyes": "none", "body": "none", "hand": "none" })


func test_hand_items_are_mirrored_facing_left() -> void:
	var sprite: PlayerSprite = add_temp(PlayerSprite.new())
	sprite.look(Vector2i.LEFT)
	assert_eq(sprite._hand_layer.scale.x, -1.0)
	sprite.look(Vector2i.UP)
	assert_eq(sprite._hand_layer.scale.x, -1.0, "facing up: still the way they last went")
	sprite.look(Vector2i.RIGHT)
	assert_eq(sprite._hand_layer.scale.x, 1.0)


func test_the_newest_blessing_wins_a_slot() -> void:
	var both := Cosmetics.wearing(Cosmetics.default_outfit(), [Player.BlessingType.PIERCE, Player.BlessingType.MAGNET])
	assert_eq(both["hand"], "magnet")


func test_a_player_shows_their_blessings_items() -> void:
	var player: Player = add_temp(PlayerScene.instantiate())
	player.set_outfit(_outfit({ "hand": "flag" }))
	player.apply_blessing(Player.BlessingType.PIERCE)
	player._show_state()
	var sprite: PlayerSprite = player.get_node("Sprite")
	assert_eq(sprite._wearing["hand"], "drill")
	player.end_blessing(Player.BlessingType.PIERCE)
	player._show_state()
	assert_eq(sprite._wearing["hand"], "flag", "their own back")


func test_every_item_draws() -> void:
	var canvas: Node2D = add_temp(Node2D.new())
	var ctx := { "r": 18.0, "color": Color.RED, "look": Vector2.DOWN, "time": 0.5, "eyes": Vector2.ZERO, "eye_spacing": 4.0 }
	canvas.draw.connect(func() -> void:
		for slot: String in Cosmetics.ITEMS:
			for item: String in Cosmetics.ITEMS[slot]:
				if slot == "shape":
					assert_true(Cosmetics.shape_points(item, 18.0, Vector2.DOWN, 0.5).size() >= 3, item)
				else:
					Cosmetics.draw_item(canvas, slot, item, ctx))
	canvas.queue_redraw()
	await get_tree().process_frame


# --- Characters ----------------------------------------------------------------

func test_characters_are_made_dressed_and_saved() -> void:
	var mike := Characters.create("  Mike  ")
	assert_eq(mike["name"], "Mike")
	Characters.dress(mike["id"], "hat", "crown")
	Characters.dress(mike["id"], "hat", "drill")  # not a hat
	Characters.dress(mike["id"], "shape", "ghost")  # not for players
	Characters.rename(mike["id"], "Michal")
	assert_eq(Characters.find(mike["id"])["outfit"]["hat"], "crown")
	assert_eq(Characters.find(mike["id"])["outfit"]["shape"], "circle")
	Characters.create()
	assert_eq(Characters.characters[1]["name"], "Character 2")
	assert_eq(Characters.save_characters(TMP_PATH), OK)
	Characters.characters.clear()
	Characters.load_characters(TMP_PATH)
	assert_eq(Characters.characters.size(), 2)
	assert_eq(Characters.find(mike["id"])["name"], "Michal")
	assert_eq(Characters.find(mike["id"])["outfit"]["hat"], "crown")
	Characters.delete(mike["id"])
	assert_true(Characters.find(mike["id"]).is_empty())


func test_broken_character_files_are_repaired() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("characters", "list", [
		{ "id": "a", "name": "Ann", "outfit": { "shape": "star", "hat": "laser" } },
		{ "id": "a", "name": "Twin" },       # the same id
		{ "id": "", "name": "Nobody" },      # the guest's
		{ "name": "No id" },
		"junk",
	])
	cfg.save(TMP_PATH)
	Characters.load_characters(TMP_PATH)
	assert_eq(Characters.characters, [{ "id": "a", "name": "Ann", "outfit": _outfit({ "shape": "star" }) }])


func test_a_guest_is_a_plain_circle_called_by_their_color() -> void:
	assert_eq(Characters.look_of(Characters.GUEST), { "name": "", "outfit": Cosmetics.default_outfit() })


# --- The Characters screen ---------------------------------------------------------

func test_the_characters_screen_makes_and_dresses_characters() -> void:
	var screen: Control = add_temp(load("res://ui/characters/character_screen.tscn").instantiate())
	await get_tree().process_frame
	(screen.find_child("NewButton", true, false) as Button).pressed.emit()
	assert_eq(Characters.characters.size(), 1)
	var id: String = Characters.characters[0]["id"]
	(screen.find_child("hat_next", true, false) as Button).pressed.emit()
	assert_eq(Characters.find(id)["outfit"]["hat"], Cosmetics.choices("hat")[1])
	(screen.find_child("shape_prev", true, false) as Button).pressed.emit()
	assert_eq(Characters.find(id)["outfit"]["shape"], Cosmetics.choices("shape")[Cosmetics.choices("shape").find("circle") - 1])


func test_a_chomper_is_a_horned_beast_not_a_ball_with_a_wedge_cut_out() -> void:
	for look in [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP]:
		for time in [0.0, 0.07, 0.14]:
			var lengths := Array(Cosmetics.shape_points("chomper", 18.0, look, time)).map(
				func(point: Vector2) -> float: return point.length())
			assert_true(lengths.min() >= 18.0 - 0.01, "no mouth cut into its outline")
			assert_true(lengths.max() > 18.0 * 1.3, "horns")


func test_players_a_chomper_can_eat_keep_their_color() -> void:
	var sprite: PlayerSprite = add_temp(PlayerSprite.new())
	sprite.setup(Cosmetics.default_outfit(), 20.0, Color.RED)
	sprite.set_frightened(true)
	sprite._process(0.1)
	assert_eq(sprite._body.modulate, Color.WHITE, "they sweat and tremble instead")
