class_name SnapshotCodec
extends RefCounted
## Packs what an online snapshot says about players and bombs into bytes,
## and reads it back (see GameSync.make_snapshot, on_snapshot). Snapshots
## go unreliably, so they're kept small: one should fit in one network
## packet (~1400 bytes) - one split in several is lost whenever any piece
## of it is.

## The yes/no parts of a player's state, one bit each (see pack_player).
const FLAGS: Array[String] = ["has_kick", "has_throw", "has_radar", "has_pierce", "has_superbomb", "has_max_fire"]
## Their timers (seconds), in order - to a thousandth of a second or so
## (half precision: they're for showing).
const TIMERS: Array[String] = ["poison", "speed_boost_time", "invulnerable_time", "daze_build", "daze_time"]


## Every player's state, one after another: their id, then pack_player.
static func pack_players(players: Array) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	for player: Player in players:
		if is_instance_valid(player):
			out.put_u16(player.get_player_id())
			pack_player(player, out)
	return out.data_array


## A player's state for a snapshot: where they are, which way they face,
## and what the HUD and their look show - their power-ups, curses,
## blessings, items, timers. See apply_player.
static func pack_player(player: Player, out: StreamPeerBuffer) -> void:
	out.put_float(player.position.x)
	out.put_float(player.position.y)
	out.put_16(player.grid_pos.x)
	out.put_16(player.grid_pos.y)
	out.put_8(player.facing_direction.x)
	out.put_8(player.facing_direction.y)
	out.put_u8(clampi(player.max_bombs, 0, 255))
	out.put_u8(clampi(player.bomb_range, 0, 255))
	out.put_16(clampi(player.lives, -32768, 32767))
	var flags := 0
	for i in FLAGS.size():
		if player.get(FLAGS[i]):
			flags |= 1 << i
	out.put_u8(flags)
	for timer: String in TIMERS:
		out.put_half(player.get(timer))
	_put_times(out, player._bomb_reloads)
	_put_table(out, player.curses)
	_put_table(out, player.blessings)
	out.put_u16(player.emote_serial & 0xFFFF)
	out.put_8(player.emote_index)
	var items: Array = player.items.snapshot()  # [held, aim, laser at, uses left, waiting]
	out.put_8(items[0])
	out.put_16(clampi(items[3], -32768, 32767))
	var aim: Vector2 = items[1]
	var laser_at: Vector2 = items[2]
	out.put_u8((1 if aim.is_finite() else 0) | (2 if laser_at.is_finite() else 0))
	if aim.is_finite():
		_put_point(out, aim)
	if laser_at.is_finite():
		_put_point(out, laser_at)
	_put_list(out, items[4])


static func _put_point(out: StreamPeerBuffer, point: Vector2) -> void:
	out.put_float(point.x)
	out.put_float(point.y)


static func _put_times(out: StreamPeerBuffer, times: Array) -> void:
	out.put_u8(mini(times.size(), 255))
	for time: float in times.slice(0, 255):
		out.put_half(time)


## A {kind: seconds} table (curses, blessings).
static func _put_table(out: StreamPeerBuffer, table: Dictionary) -> void:
	out.put_u8(mini(table.size(), 255))
	for kind: int in table.keys().slice(0, 255):
		out.put_u8(kind)
		out.put_half(table[kind])


static func _put_list(out: StreamPeerBuffer, list: Array) -> void:
	out.put_u8(mini(list.size(), 255))
	for entry: int in list.slice(0, 255):
		out.put_8(entry)


## Where every bomb is ({id: [position, height above ground, flying]} - see
## Arena.bomb_snapshot), packed: 14 bytes a bomb.
static func pack_bombs(bombs: Dictionary) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	for id: int in bombs:
		var bomb: Array = bombs[id]
		out.put_u32(id)
		_put_point(out, bomb[0])
		out.put_u16(clampi(roundi(bomb[1]), 0, 0x7FFF) | (0x8000 if bomb[2] else 0))
	return out.data_array


static func unpack_bombs(data: PackedByteArray) -> Dictionary:
	var bombs := {}
	var input := StreamPeerBuffer.new()
	input.data_array = data
	while input.get_available_bytes() >= 14:
		var id := input.get_u32()
		var at := Vector2(input.get_float(), input.get_float())
		var height := input.get_u16()
		bombs[id] = [at, float(height & 0x7FFF), height & 0x8000 != 0]
	return bombs


## Client: every player in `data` (see pack_players) as the host has them;
## find_player: id -> Player (or null: one we don't have - skipped).
static func apply_players(data: PackedByteArray, find_player: Callable) -> void:
	var input := StreamPeerBuffer.new()
	input.data_array = data
	while input.get_available_bytes() > 0:
		var player: Player = find_player.call(input.get_u16())
		var state := _read_player(input)
		if player:
			apply_player(player, state)


## One player's state (see pack_player), read off `input`.
static func _read_player(input: StreamPeerBuffer) -> Dictionary:
	var state := {
		"at": Vector2(input.get_float(), input.get_float()),
		"cell": Vector2i(input.get_16(), input.get_16()),
		"facing": Vector2i(input.get_8(), input.get_8()),
		"max_bombs": input.get_u8(), "bomb_range": input.get_u8(), "lives": input.get_16(),
		"flags": input.get_u8(),
	}
	var timers := []
	for timer in TIMERS:
		timers.append(input.get_half())
	state["timers"] = timers
	var reloads: Array[float] = []
	for i in input.get_u8():
		reloads.append(input.get_half())
	state["reloads"] = reloads
	state["curses"] = _get_table(input)
	state["blessings"] = _get_table(input)
	state["emote_serial"] = input.get_u16()
	state["emote_index"] = input.get_8()
	var held := input.get_8()
	var uses_left := input.get_16()
	var points := input.get_u8()
	var aim := Vector2(input.get_float(), input.get_float()) if points & 1 else Vector2.INF
	var laser_at := Vector2(input.get_float(), input.get_float()) if points & 2 else Vector2.INF
	var waiting: Array = []
	for i in input.get_u8():
		waiting.append(input.get_8())
	state["items"] = [held, aim, laser_at, uses_left, waiting]
	return state


## Client: shows a player as the host has them. Only their lives while they
## wait to respawn; nothing else while they're out.
static func apply_player(player: Player, state: Dictionary) -> void:
	if player.is_respawning:
		player.lives = state["lives"]
	if not player.is_alive:
		return
	player.target_position = state["at"]
	player.grid_pos = state["cell"]
	player.facing_direction = state["facing"]
	player.max_bombs = state["max_bombs"]
	player.bomb_range = state["bomb_range"]
	player.lives = state["lives"]
	for i in FLAGS.size():
		player.set(FLAGS[i], state["flags"] & (1 << i) != 0)
	for i in TIMERS.size():
		player.set(TIMERS[i], state["timers"][i])
	player._bomb_reloads.assign(state["reloads"])
	player.curses = state["curses"]
	player.blessings = state["blessings"]
	if state["emote_serial"] != player.emote_serial & 0xFFFF:
		player.emote_serial = state["emote_serial"]
		player.emote_index = state["emote_index"]
		player.show_emote(player.emote_index)
	player.items.apply_snapshot(state["items"])


static func _get_table(input: StreamPeerBuffer) -> Dictionary:
	var table := {}
	for i in input.get_u8():
		var kind := input.get_u8()
		table[kind] = input.get_half()
	return table
