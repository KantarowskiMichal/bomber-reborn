extends TestCase
## A client's controls on the way to the host (InputCodec, GameSync): a
## command each tick, numbered, sent again and again till the host says it
## used it - so a message lost on the way loses nothing - and used once
## each, one a tick, in order (InputQueue).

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


func _commands(helds: Array, bomb_at := -1) -> Array:
	var commands: Array = []
	for i in helds.size():
		commands.append(PlayerInput.new(helds[i], i == bomb_at))
	return commands


## The machine says: in its game `game_number`, the player's commands up to
## number `newest` are `commands` (emoted `emotes` times, the last `emote`).
func _says(game_number: int, newest: int, commands: Array, emotes := 0, emote := 0) -> void:
	sync._on_input_received(PEER, InputCodec.pack(game_number, 0,
		[[player.get_player_id(), emotes, emote, newest, commands]]))


func test_commands_come_out_as_they_went_in() -> void:
	var commands := _commands([Vector2.RIGHT, Vector2.RIGHT, Vector2(0.6, -0.8), Vector2.ZERO], 2)
	var data := InputCodec.pack(9, 1234, [[3, 300, Emotes.Emote.GG, 41, commands]])
	assert_eq(InputCodec.game_of(data), 9)
	assert_eq(InputCodec.snapshot_of(data), 1234)
	var got: Array = InputCodec.unpack(data)[0]
	assert_eq(got.slice(0, 3), [3, 300 & 0xFF, Emotes.Emote.GG], "counts go round at 256")
	var numbers: Array = got[3].map(func(entry: Array) -> int: return entry[0])
	assert_eq(numbers, [38, 39, 40, 41], "numbered back from the newest")
	for i in commands.size():
		var command: PlayerInput = got[3][i][1]
		assert_almost_eq(command.held.x, commands[i].held.x, 0.005)
		assert_almost_eq(command.held.y, commands[i].held.y, 0.005)
		assert_eq(command.bomb, i == 2, "the press on its own tick")


func test_a_held_direction_goes_as_one_run() -> void:
	var many: Array = []
	for i in 60:
		many.append(PlayerInput.new(Vector2.RIGHT))
	var data := InputCodec.pack(1, 0, [[1, 0, 0, 100, many]])
	assert_eq(data.size(), InputCodec.HEADER_BYTES + InputCodec.PLAYER_BYTES + InputCodec.RUN_BYTES,
		"a second of holding right: 3 bytes")
	assert_eq(InputCodec.unpack(data)[0][3].size(), 60)


func test_numbers_go_round() -> void:
	var data := InputCodec.pack(1, 0, [[1, 0, 0, 1, _commands([Vector2.UP, Vector2.UP, Vector2.UP])]])
	var numbers: Array = InputCodec.unpack(data)[0][3].map(func(entry: Array) -> int: return entry[0])
	assert_eq(numbers, [0xFFFF, 0, 1])


func test_full_speed_stays_full_speed() -> void:
	for held: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2(1, 1).normalized()]:
		var data := InputCodec.pack(1, 0, [[1, 0, 0, 1, _commands([held])]])
		var sent: PlayerInput = InputCodec.unpack(data)[0][3][0][1]
		assert_almost_eq(sent.held.length(), 1.0, 0.001, str(held))
		assert_almost_eq(sent.held.angle(), held.angle(), 0.01, str(held))


func test_a_message_cut_short_gives_only_whole_players() -> void:
	var data := InputCodec.pack(1, 0, [[1, 0, 0, 5, _commands([Vector2.ZERO])], [2, 0, 0, 5, _commands([Vector2.UP])]])
	assert_eq(InputCodec.unpack(data.slice(0, data.size() - 1)).size(), 1)
	assert_eq(InputCodec.unpack(PackedByteArray()).size(), 0)
	assert_eq(InputCodec.game_of(PackedByteArray()), -1)
	assert_eq(InputCodec.snapshot_of(PackedByteArray([1])), 0)


func test_presses_since_go_round() -> void:
	assert_eq(InputCodec.presses_since(5, 3), 2)
	assert_eq(InputCodec.presses_since(1, 255), 2)
	assert_eq(InputCodec.presses_since(4, 4), 0)


func test_each_command_is_used_once_however_often_its_sent() -> void:
	_host()
	_says(1, 3, _commands([Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT], 1))
	_says(1, 4, _commands([Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT, Vector2.UP], 1))  # (1 to 3 again)
	assert_eq(player.remote_input.waiting(), 4, "one each")
	var bombs := 0
	for i in 4:
		for command in player.remote_input.take():
			bombs += 1 if command.bomb else 0
	assert_eq(bombs, 1, "said again: still one press")
	assert_eq(player.remote_input.used, 4)


func test_a_tick_uses_one_and_none_waiting_none() -> void:
	_host()
	_says(1, 2, _commands([Vector2.RIGHT, Vector2.UP]))
	assert_eq(player.remote_input.take().size(), 1)
	assert_eq(player.remote_input.take().size(), 1)
	assert_eq(player.remote_input.take().size(), 0, "late: not made up")
	assert_eq(player.remote_input.held, Vector2.UP)


func test_too_many_waiting_go_two_a_tick() -> void:
	_host()
	var helds: Array = []
	helds.resize(InputQueue.CATCH_UP_ABOVE + 2)
	helds.fill(Vector2.RIGHT)
	_says(1, helds.size(), _commands(helds))
	assert_eq(player.remote_input.take().size(), 2, "catching up")
	assert_eq(player.remote_input.waiting(), InputQueue.CATCH_UP_ABOVE)
	assert_eq(player.remote_input.take().size(), 1, "caught up")


func test_an_emote_shows_once() -> void:
	_host()
	_says(1, 1, _commands([Vector2.ZERO]), 1, Emotes.Emote.GG)
	assert_eq(player.emote_index, Emotes.Emote.GG)
	var serial := player.emote_serial
	_says(1, 1, _commands([Vector2.ZERO]), 1, Emotes.Emote.GG)
	assert_eq(player.emote_serial, serial, "said again: not again")


func test_a_new_game_of_theirs_counts_from_nothing() -> void:
	_host()
	_says(1, 500, _commands([Vector2.ZERO]))
	player.remote_input.take()
	_says(2, 1, _commands([Vector2.LEFT], 0))  # back after a dropped connection: a game of its own
	var taken := player.remote_input.take()
	assert_eq(taken.size(), 1, "not taken for an old one")
	assert_true(taken[0].bomb)


func test_only_its_own_players() -> void:
	_host()
	sync._on_input_received(PEER + 1, InputCodec.pack(1, 0, [[player.get_player_id(), 0, 0, 1, _commands([Vector2.LEFT], 0)]]))
	assert_eq(player.remote_input.waiting(), 0)
