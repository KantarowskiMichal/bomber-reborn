extends TestCase
## Emotes and idle dances (see Emotes, EmoteWheel, EmoteBubble, Player.emote).

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")

var arena: Arena
var player: Player


func before_each() -> void:
	super.before_each()
	GameSettings.movement_mode = GameSettings.MovementMode.SNAP
	arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#######", "#.....#", "#.....#", "#.....#", "#######"]))
	player = PlayerScene.instantiate()
	player.player_id = 1
	player.arena = arena
	add_temp(player)
	player.spawn_at(Vector2i(2, 2))
	arena.register_player(player)
	player.apply_starting_stats()


func after_each() -> void:
	for action_name in ["kb_arrows_emote", "kb_arrows_right", "kb_arrows_up"]:
		Input.action_release(action_name)
	super.after_each()


# --- The wheel ------------------------------------------------------------------

func test_slices_go_clockwise_from_the_top() -> void:
	assert_eq(Emotes.slice_for(Vector2.UP), 0)
	assert_eq(Emotes.slice_for(Vector2(1, -1)), 1)
	assert_eq(Emotes.slice_for(Vector2.RIGHT), 2)
	assert_eq(Emotes.slice_for(Vector2.DOWN), 4)
	assert_eq(Emotes.slice_for(Vector2.LEFT), 6)
	assert_eq(Emotes.slice_for(Vector2(-1, -1)), 7)
	assert_eq(Emotes.slice_for(Vector2.ZERO), -1, "not pointing anywhere")
	for slice in Emotes.COUNT:
		assert_eq(Emotes.slice_for(Emotes.slice_direction(slice)), slice)


func test_every_emote_has_a_name() -> void:
	assert_eq(Emotes.NAMES.size(), Emotes.COUNT)


func test_keyboard_wheel_picks_with_the_movement_keys_and_sends_on_letting_go() -> void:
	player.device = "kb_arrows"
	var wheel: EmoteWheel = player.get_node("EmoteWheel")
	Input.action_press("kb_arrows_emote")
	assert_eq(wheel.tick(), -1, "open, nothing picked yet")
	assert_true(wheel.is_open and wheel.visible)
	Input.action_press("kb_arrows_right")
	assert_eq(wheel.tick(), -1)
	assert_eq(wheel.picked, 2)
	assert_true(wheel.holds_still(), "the movement keys are the wheel's")
	var raw := player.read_raw_input()
	assert_eq(raw[0], Vector2.ZERO, "no walking while picking")
	assert_eq(raw[1], Vector2i.ZERO)
	Input.action_release("kb_arrows_emote")
	assert_eq(wheel.tick(), 2, "sent on letting go")
	assert_false(wheel.is_open)
	assert_false(wheel.holds_still())


func test_letting_go_without_pointing_sends_nothing() -> void:
	player.device = "kb_arrows"
	var wheel: EmoteWheel = player.get_node("EmoteWheel")
	Input.action_press("kb_arrows_emote")
	wheel.tick()
	Input.action_release("kb_arrows_emote")
	assert_eq(wheel.tick(), -1)


# --- Emoting ---------------------------------------------------------------------

func test_an_emote_shows_over_their_head_and_counts() -> void:
	player.emote(Emotes.Emote.LOVE)
	assert_eq(player.shown_emote(), Emotes.Emote.LOVE)
	assert_eq(player.emote_index, Emotes.Emote.LOVE)
	assert_eq(player.emote_serial, 1)
	player.emote(Emotes.Emote.GG)
	assert_eq(player.emote_serial, 2, "clients see the count go up (GameSync)")


func test_the_bubble_goes_after_a_while() -> void:
	player.emote(Emotes.Emote.CRY)
	var bubble: EmoteBubble = player.get_node("EmoteBubble")
	bubble._process(Emotes.DURATION + 0.1)
	assert_eq(player.shown_emote(), -1)
	assert_false(bubble.visible)


func test_the_dead_dont_emote() -> void:
	player.is_alive = false
	player.emote(Emotes.Emote.TAUNT)
	assert_eq(player.emote_serial, 0)


func test_no_such_emote() -> void:
	player.emote(Emotes.COUNT)
	player.emote(-1)
	assert_eq(player.emote_serial, 0)


func test_a_clients_pick_goes_to_the_host_once() -> void:
	player._outgoing_emote = Emotes.Emote.WOW
	assert_eq(player.read_raw_input()[4], Emotes.Emote.WOW)
	assert_eq(player.read_raw_input()[4], -1)


func test_poses_are_offset_rotation_and_scale() -> void:
	var poses := [Emotes.reaction_pose(Emotes.Emote.COOL, 0.5), Emotes.dance_pose(Emotes.Dance.SPIN, 0.5)]
	for pose: Array in poses:
		assert_eq(pose.size(), 3, "offset, rotation, scale")


# --- Dancing ---------------------------------------------------------------------

func test_standing_still_a_while_they_dance() -> void:
	player._tick_idle(0.0)
	player._tick_idle(Player.IDLE_DANCE_DELAY - 0.5)
	assert_false(player.is_dancing(), "not yet")
	player._tick_idle(1.0)
	assert_true(player.is_dancing())


func test_moving_stops_the_dance() -> void:
	player._tick_idle(0.0)
	player._tick_idle(Player.IDLE_DANCE_DELAY + 1.0)
	assert_true(player.is_dancing())
	player.position += Vector2(4, 0)
	player._tick_idle(0.016)
	assert_false(player.is_dancing())


func test_a_bomb_or_an_emote_stops_the_dance() -> void:
	player._tick_idle(0.0)
	player._tick_idle(Player.IDLE_DANCE_DELAY + 1.0)
	player.use_bomb_action()
	assert_false(player.is_dancing())
	player._tick_idle(Player.IDLE_DANCE_DELAY + 1.0)
	assert_true(player.is_dancing())
	player.emote(Emotes.Emote.LAUGH)
	assert_false(player.is_dancing())


func test_no_dancing_while_poisoned() -> void:
	player.poison = 0.5
	player._tick_idle(0.0)
	player._tick_idle(Player.IDLE_DANCE_DELAY + 1.0)
	assert_false(player.is_dancing())
