class_name SnapshotCodec
extends RefCounted
## Packs an online snapshot into bytes and reads it back (see
## GameSync.make_snapshot, on_snapshot): the round it's from, then its parts
## - players, bombs, decoys, sudden death - each with its length first.
## Snapshots go unreliably, so they're kept small: one should fit in one
## network packet (~1400 bytes) - one split in several is lost whenever any
## piece of it is.

## The parts of a snapshot, in order.
const PARTS := 4


## Seconds as a snapshot's time is sent (see stamp): ten thousandths.
const STAMP_UNITS := 10000.0


## A snapshot as it's sent: the host's time (`time` seconds, see
## GameSync._stamp_time - its clients on the same machine show things by it,
## see ReplicaClock), then the snapshot (pack_snapshot). Stamped once it's
## known to be sent: the time doesn't count as something changing.
static func stamp(snapshot: PackedByteArray, time: float) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_u32(int(time * STAMP_UNITS) & 0xFFFFFFFF)
	out.put_data(snapshot)
	return out.data_array


## A sent snapshot's time (seconds) - -1.0 if it's cut short.
static func time_of(data: PackedByteArray) -> float:
	return data.decode_u32(0) / STAMP_UNITS if data.size() >= 4 else -1.0


## A sent snapshot's snapshot (for unpack_snapshot).
static func unstamped(data: PackedByteArray) -> PackedByteArray:
	return data.slice(4)


## A whole snapshot: the round (its seed - a late one from the round before
## is told apart by it), then each part.
static func pack_snapshot(round_seed: int, players: Array, bombs: Dictionary, decoys: Dictionary,
		sudden_death: Dictionary) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	out.put_u32(round_seed & 0xFFFFFFFF)
	for part: PackedByteArray in [pack_players(players), pack_bombs(bombs), pack_decoys(decoys),
			pack_sudden_death(sudden_death)]:
		out.put_u16(part.size())
		out.put_data(part)
	return out.data_array


## A snapshot read back: { round, players (bytes - see apply_players), bombs,
## decoys, sudden_death } - {} if it's cut short.
static func unpack_snapshot(data: PackedByteArray) -> Dictionary:
	var input := StreamPeerBuffer.new()
	input.data_array = data
	if input.get_available_bytes() < 4:
		return {}
	var round_seed := input.get_u32()
	var parts: Array[PackedByteArray] = []
	for i in PARTS:
		if input.get_available_bytes() < 2:
			return {}
		var size := input.get_u16()
		if input.get_available_bytes() < size:
			return {}
		parts.append(input.get_data(size)[1] if size > 0 else PackedByteArray())
	return { "round": round_seed, "players": parts[0], "bombs": unpack_bombs(parts[1]),
		"decoys": unpack_decoys(parts[2]), "sudden_death": unpack_sudden_death(parts[3]) }


## The decoys ({id: [position, facing]} - see Gadgets.snapshot): 14 bytes each.
static func pack_decoys(decoys: Dictionary) -> PackedByteArray:
	var out := StreamPeerBuffer.new()
	for id: int in decoys:
		out.put_u32(id)
		_put_point(out, decoys[id][0])
		out.put_8(decoys[id][1].x)
		out.put_8(decoys[id][1].y)
	return out.data_array


static func unpack_decoys(data: PackedByteArray) -> Dictionary:
	var decoys := {}
	var input := StreamPeerBuffer.new()
	input.data_array = data
	while input.get_available_bytes() >= 14:
		var id := input.get_u32()
		var at := Vector2(input.get_float(), input.get_float())
		decoys[id] = [at, Vector2i(input.get_8(), input.get_8())]
	return decoys


## Sudden death's moving parts ({ snail, lasers, tag } - see
## SuddenDeath.snapshot; none: {}, nothing at all): which are there (a byte
## of bits), then the snail, the lasers, tag's state.
static func pack_sudden_death(state: Dictionary) -> PackedByteArray:
	if state.is_empty():
		return PackedByteArray()
	var out := StreamPeerBuffer.new()
	var snail: Vector2 = state.get("snail", Vector2.INF)
	var tag: Array = state.get("tag", [])
	out.put_u8((1 if snail.is_finite() else 0) | (2 if not tag.is_empty() else 0))
	if snail.is_finite():
		_put_point(out, snail)
	var lasers: Array = state.get("lasers", [])
	out.put_u8(mini(lasers.size(), 255))
	for at: Vector2 in lasers.slice(0, 255):
		_put_point(out, at)
	if not tag.is_empty():
		out.put_32(tag[0])
		out.put_float(tag[1])
		out.put_float(tag[2])
	return out.data_array


static func unpack_sudden_death(data: PackedByteArray) -> Dictionary:
	if data.size() < 2:
		return {}
	var input := StreamPeerBuffer.new()
	input.data_array = data
	var parts := input.get_u8()
	var state := { "snail": Vector2.INF, "lasers": [], "tag": [] }
	if parts & 1:
		if input.get_available_bytes() < 8:
			return {}
		state["snail"] = Vector2(input.get_float(), input.get_float())
	if input.get_available_bytes() < 1:
		return {}
	var count := input.get_u8()
	if input.get_available_bytes() < count * 8 + (12 if parts & 2 else 0):
		return {}
	for i in count:
		state["lasers"].append(Vector2(input.get_float(), input.get_float()))
	if parts & 2:
		state["tag"] = [input.get_32(), input.get_float(), input.get_float()]
	return state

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
