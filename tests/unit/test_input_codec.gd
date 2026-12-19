extends TestCase
## A client's controls on the way to the host (InputCodec, GameSync): 7 bytes
## a player, with presses counted - so a message lost on the way loses no
## press, and a press counts once however often it's said.

const ArenaScene := preload("res://game/arena/arena.tscn")
const PlayerScene := preload("res://game/player/player.tscn")
const PEER := 7

var sync: GameSync
var player: Player


## The host's GameSync, with one player who plays on machine PEER.
func _host() -> void:
	var arena: Arena = add_temp(ArenaScene.instantiate())
	arena.build(level_from_rows(["#######", "#1....#", "#######"]))
	player = PlayerScene.instantiate()
	player.arena = arena
	player.peer = PEER
	add_temp(player)
	player.spawn_at(Vector2i(1, 1))
	arena.register_player(player)
	sync = GameSync.new()
	sync._arena = arena


func after_each() -> void:
	if sync:
		sync.free()
		sync = null
	super.after_each()


## The machine says: in its game `game_number`, the player holds `held` and
## has pressed bomb `bombs` times (and emoted `emotes` times, the last `emote`).
func _says(game_number: int, held: Vector2, bombs: int, emotes := 0, emote := 0) -> PlayerInput:
	sync._on_input_received(PEER, InputCodec.pack(game_number, [[player.get_player_id(), held, bombs, 0, emotes, emote]]))
	return player.remote_input.take()


func test_controls_come_out_as_they_went_in() -> void:
	var data := InputCodec.pack(9, [[3, Vector2(0.6, -0.8), 5, 300, 1, Emotes.Emote.GG]])
	assert_eq(data.size(), 1 + InputCodec.BYTES_PER_PLAYER)
	assert_eq(InputCodec.game_of(data), 9)
	var got: Array = InputCodec.unpack(data)[0]
	assert_eq(got[0], 3)
	assert_almost_eq(got[1].x, 0.6, 0.005)
	assert_almost_eq(got[1].y, -0.8, 0.005)
	assert_eq(got.slice(2), [5, 300 & 0xFF, 1, Emotes.Emote.GG], "counts go round at 256")


func test_full_speed_stays_full_speed() -> void:
	for held: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2(1, 1).normalized()]:
		var sent := PlayerInput.new(InputCodec.unpack(InputCodec.pack(1, [[1, held, 0, 0, 0, 0]]))[0][1])
		assert_almost_eq(sent.held.length(), 1.0, 0.001, str(held))
		assert_almost_eq(sent.held.angle(), held.angle(), 0.01, str(held))


func test_a_message_cut_short_gives_only_whole_players() -> void:
	var data := InputCodec.pack(1, [[1, Vector2.ZERO, 0, 0, 0, 0], [2, Vector2.ZERO, 0, 0, 0, 0]])
	assert_eq(InputCodec.unpack(data.slice(0, data.size() - 1)).size(), 1)
	assert_eq(InputCodec.unpack(PackedByteArray()).size(), 0)
	assert_eq(InputCodec.game_of(PackedByteArray()), -1)


func test_presses_since_go_round() -> void:
	assert_eq(InputCodec.presses_since(5, 3), 2)
	assert_eq(InputCodec.presses_since(1, 255), 2)
	assert_eq(InputCodec.presses_since(4, 4), 0)


func test_the_host_presses_once_for_each_count_that_went_up() -> void:
	_host()
	assert_false(_says(1, Vector2.RIGHT, 0).bomb, "nothing pressed yet")
	assert_eq(player.remote_input.held, Vector2.RIGHT, "but walking")
	assert_true(_says(1, Vector2.RIGHT, 1).bomb, "pressed")
	assert_false(_says(1, Vector2.RIGHT, 1).bomb, "said again: still one press")
	assert_true(_says(1, Vector2.RIGHT, 3).bomb, "the messages between were lost: not the press")


func test_an_emote_shows_once() -> void:
	_host()
	assert_eq(_says(1, Vector2.ZERO, 0, 1, Emotes.Emote.GG).emote, -1, "(shown as it comes, not kept)")
	assert_eq(player.emote_index, Emotes.Emote.GG)
	var serial := player.emote_serial
	_says(1, Vector2.ZERO, 0, 1, Emotes.Emote.GG)
	assert_eq(player.emote_serial, serial, "said again: not again")


func test_a_new_game_of_theirs_counts_from_nothing() -> void:
	_host()
	_says(1, Vector2.ZERO, 200)
	assert_false(_says(2, Vector2.ZERO, 0).bomb, "back after a dropped connection: a game of its own")
	assert_true(_says(2, Vector2.ZERO, 1).bomb)


func test_only_its_own_players() -> void:
	_host()
	sync._on_input_received(PEER + 1, InputCodec.pack(1, [[player.get_player_id(), Vector2.LEFT, 1, 0, 0, 0]]))
	assert_eq(player.remote_input.held, Vector2.ZERO)
	assert_false(player.remote_input.take().bomb)
