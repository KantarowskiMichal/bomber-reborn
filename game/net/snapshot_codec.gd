class_name SnapshotCodec
extends RefCounted
## Packs an online snapshot into bytes and reads it back (see GameSync,
## SnapshotWriter): the round it's from (its seed - a late one from the round
## before is told apart by it), its number (each machine's count - the
## machine says which it got, see SnapshotWriter.confirm), which parts are
## there, then those - players, bombs, decoys, sudden death, and the
## commands of the machine's own players the host has used (see pack_inputs)
## - each with its length first. Snapshots go unreliably, so they're kept small: one should
## fit in one network packet (~1400 bytes) - one split in several is lost
## whenever any piece of it is.
##
## A player, bomb or decoy goes as a record: its id, then what it is now.
## A player's record has two halves, each there or not (SnapshotWriter
## leaves out what hasn't changed):
## - fast: where they are, which way they face, where they aim an item, how
##   the mists have them - what changes as they move,
## - slow: power-ups, lives, curses, blessings, items, emotes - what changes
##   now and then. Its timers, which only count down, go as when they end
##   on the host's clock (ByteWriter.time), so they stay the same while they
##   count; a client counts them down itself meanwhile (see Player).
## Points go to an eighth of a pixel (ByteWriter.point), ids in 16 bits.

## The parts of a snapshot, in order: a bit each in its parts byte, set if
## it's there.
enum Part { PLAYERS, BOMBS, DECOYS, SUDDEN_DEATH, INPUTS }
const PARTS := 5
## An entry of the inputs part: its velocity follows, and the host is
## guessing the player's moves (see pack_inputs).
const HAS_VELOCITY := 1
const GUESSING := 2
## Which halves of a player's record are there (its third byte).
const FAST := 1
const SLOW := 2
## The fast half's look byte: which way they face (see _facing_index), then
## what else follows.
const FACING_BITS := 0x0F
const HAS_CELL := 0x10
const HAS_AIM := 0x20
const HAS_LASER := 0x40
const HAS_MISTS := 0x80
## The mists' hold (see Player): their timers go in twentieths of a second
## (up to 12.75 s), poison (0 to 1) in 255ths.
const MIST_TIME_UNITS := 20.0
## The yes/no parts of a player's state, one bit each (see pack_slow); the
## bit after them says an invulnerability timer follows.
const FLAGS: Array[String] = ["has_kick", "has_throw", "has_radar", "has_pierce", "has_superbomb", "has_max_fire"]
const HAS_INVULNERABLE := 1 << 6
## A bomb's record: its height's bits, and whether it's flying or sliding.
const HEIGHT_BITS := 0x3FFF
const BOMB_FLYING := 0x8000
const BOMB_SLIDING := 0x4000


## A snapshot as it's sent: the host's time (`time` seconds, see
## GameSync._stamp_time - what the snapshot's timers count from, and what
## clients on the same machine show things by, see ReplicaClock), then the
## snapshot. Stamped once it's known to be sent: the time doesn't count as
## something changing.
static func stamp(snapshot: PackedByteArray, time: float) -> PackedByteArray:
	var out := ByteWriter.new()
	out.u32(int(time * ByteWriter.TIME_UNITS) & 0xFFFFFFFF)
	out.bytes(snapshot)
	return out.data()


## A sent snapshot's time (seconds) - -1.0 if it's cut short.
static func time_of(data: PackedByteArray) -> float:
	return data.decode_u32(0) / ByteWriter.TIME_UNITS if data.size() >= 4 else -1.0


## A sent snapshot's snapshot (for unpack).
static func unstamped(data: PackedByteArray) -> PackedByteArray:
	return data.slice(4)


## A whole snapshot: the round, its number (1 to 0xFFFF), then the parts
## (one for each Part, in order - null where it isn't there; see
## SnapshotWriter).
static func join(round_seed: int, number: int, parts: Array) -> PackedByteArray:
	var out := ByteWriter.new()
	out.u32(round_seed & 0xFFFFFFFF)
	out.u16(number)
	var there := 0
	for i in PARTS:
		if parts[i] != null:
			there |= 1 << i
	out.u8(there)
	for part: Variant in parts:
		if part != null:
			out.u16((part as PackedByteArray).size())
			out.bytes(part)
	return out.data()


## A snapshot read back: { round, number, players: [[id, fast ({} if it's
## not there), slow (same)], ...], bombs: {id: [position, height, flying,
## sliding]},
## decoys: {id: [position, facing]}, sudden_death (see pack_sudden_death;
## {} if it isn't there either), inputs (see pack_inputs) } - {} if it's cut
## short.
static func unpack(data: PackedByteArray) -> Dictionary:
	var input := ByteReader.new(data)
	var round_seed := input.u32()
	var number := input.u16()
	var there := input.u8()
	var parts: Array[PackedByteArray] = []
	for i in PARTS:
		parts.append(input.bytes(input.u16()) if there & (1 << i) else PackedByteArray())
	if input.short or input.left() > 0:
		return {}
	var read: Array = [_read_players(parts[Part.PLAYERS]), _read_bombs(parts[Part.BOMBS]),
		_read_decoys(parts[Part.DECOYS]), _read_sudden_death(parts[Part.SUDDEN_DEATH]),
		_read_inputs(parts[Part.INPUTS])]
	if read.has(null):
		return {}  # (a part didn't add up)
	return { "round": round_seed, "number": number, "players": read[0], "bombs": read[1], "decoys": read[2],
		"sudden_death": read[3], "inputs": read[4] }


## The commands of a machine's own players the host has used (see
## InputQueue): {id: [the newest used (its number), their velocity -
## Vector2.INF if it doesn't count, whether the host is guessing their moves
## meanwhile]} - for the machine to check what it showed (see
## Player.predict) - not while the host guesses (see Player._guess_step):
## where it has them then is no answer to their commands. Their velocity
## only counts on ice (it eases from one tick to the next): only then does
## it go (half precision).
static func pack_inputs(inputs: Dictionary) -> PackedByteArray:
	var out := ByteWriter.new()
	for id: int in inputs:
		var velocity: Vector2 = inputs[id][1]
		var guessing: bool = inputs[id].size() > 2 and inputs[id][2]
		out.u8(id)
		out.u16(inputs[id][0] & 0xFFFF)
		out.u8((HAS_VELOCITY if velocity.is_finite() else 0) | (GUESSING if guessing else 0))
		if velocity.is_finite():
			out.half(velocity.x)
			out.half(velocity.y)
	return out.data()


static func _read_inputs(data: PackedByteArray) -> Variant:
	var inputs := {}
	var input := ByteReader.new(data)
	while input.left() > 0:
		var id := input.u8()
		var used := input.u16()
		var velocity := Vector2.INF
		var flags := input.u8()
		if flags & HAS_VELOCITY:
			velocity = Vector2(input.half(), input.half())
		inputs[id] = [used, velocity, flags & GUESSING != 0]
	return null if input.short else inputs


# =============================================================================
# PLAYERS
# =============================================================================

## A player's record: their id, which halves follow, then those (either
## can be empty: not there).
static func player_record(id: int, fast: PackedByteArray, slow: PackedByteArray) -> PackedByteArray:
	var out := ByteWriter.new()
	out.u16(id)
	out.u8((FAST if not fast.is_empty() else 0) | (SLOW if not slow.is_empty() else 0))
	out.bytes(fast)
	out.bytes(slow)
	return out.data()


## The fast half: where they are and which way they face; their tile, only
## when it isn't the one they're on (moving onto one, say); where they aim
## an item and steer its laser, while they do; the mists' hold on them,
## while there is one.
static func pack_fast(player: Player) -> PackedByteArray:
	var out := ByteWriter.new()
	var aim: Vector2 = player.items.aim
	var laser_at: Vector2 = player.items.laser_pos
	var cell := player.grid_pos != Grid.world_to_grid(ByteWriter.round_point(player.position))
	var mists := player.poison > 0.0 or player.speed_boost_time > 0.0 or player.daze_build > 0.0 \
		or player.daze_time > 0.0
	out.point(player.position)
	out.u8(_facing_index(player.facing_direction) | (HAS_CELL if cell else 0) | (HAS_AIM if aim.is_finite() else 0)
		| (HAS_LASER if laser_at.is_finite() else 0) | (HAS_MISTS if mists else 0))
	if cell:
		out.cell(player.grid_pos)
	if aim.is_finite():
		out.point(aim)
	if laser_at.is_finite():
		out.point(laser_at)
	if mists:
		out.u8(clampi(roundi(player.poison * 255.0), 0, 255))
		for seconds: float in [player.speed_boost_time, player.daze_build, player.daze_time]:
			out.u8(clampi(ceili(seconds * MIST_TIME_UNITS), 0, 255))
	return out.data()


## The slow half (`now`: the host's time, see GameSync._stamp_time): what
## they can do and have, their timers as when they end.
static func pack_slow(player: Player, now: float) -> PackedByteArray:
	var out := ByteWriter.new()
	out.u8(clampi(player.max_bombs, 0, 255))
	out.u8(clampi(player.bomb_range, 0, 255))
	out.s16(clampi(player.lives, -32768, 32767))
	out.f32(player.speed_bonus)  # (exact: a client moves its own players by it - see Player.predict)
	var flags := HAS_INVULNERABLE if player.invulnerable_time > 0.0 else 0
	for i in FLAGS.size():
		if player.get(FLAGS[i]):
			flags |= 1 << i
	out.u8(flags)
	if player.invulnerable_time > 0.0:
		out.time(now + player.invulnerable_time)
	var reloads := player._bomb_reloads.slice(0, 255)
	out.u8(reloads.size())
	for seconds: float in reloads:
		out.time(now + seconds)
	_put_timer_table(out, player.curses, now)
	_put_timer_table(out, player.blessings, now)
	out.u16(player.emote_serial & 0xFFFF)
	out.s8(player.emote_index)
	out.s8(player.items.held)
	out.s16(clampi(player.items.uses_left, -32768, 32767))
	var waiting: Array = player.items.waiting.slice(0, 255)
	out.u8(waiting.size())
	for entry: Array in waiting:
		out.s8(entry[0])
	return out.data()


## A {kind: seconds left} table (curses, blessings), in its order (the last
## is the one that shows).
static func _put_timer_table(out: ByteWriter, table: Dictionary, now: float) -> void:
	var kinds: Array = table.keys().slice(0, 255)
	out.u8(kinds.size())
	for kind: int in kinds:
		out.u8(kind)
		out.time(now + table[kind])


static func _read_players(data: PackedByteArray) -> Variant:
	var records: Array[Array] = []
	var input := ByteReader.new(data)
	while input.left() > 0:
		var id := input.u16()
		var halves := input.u8()
		var fast := _read_fast(input) if halves & FAST else {}
		var slow := _read_slow(input) if halves & SLOW else {}
		records.append([id, fast, slow])
	return null if input.short else records


static func _read_fast(input: ByteReader) -> Dictionary:
	var fast := {}
	fast["at"] = input.point()
	var look := input.u8()
	fast["facing"] = _facing(look & FACING_BITS)
	fast["cell"] = input.cell() if look & HAS_CELL else Grid.world_to_grid(fast["at"])
	fast["aim"] = input.point() if look & HAS_AIM else Vector2.INF
	fast["laser_at"] = input.point() if look & HAS_LASER else Vector2.INF
	var mists := [0.0, 0.0, 0.0, 0.0]
	if look & HAS_MISTS:
		mists[0] = input.u8() / 255.0
		for i in range(1, 4):
			mists[i] = input.u8() / MIST_TIME_UNITS
	fast["mists"] = mists
	return fast


## The slow half, its timers still as when they end (see apply_slow).
static func _read_slow(input: ByteReader) -> Dictionary:
	var slow := {}
	slow["max_bombs"] = input.u8()
	slow["bomb_range"] = input.u8()
	slow["lives"] = input.s16()
	slow["speed_bonus"] = input.f32()
	slow["flags"] = input.u8()
	slow["invulnerable_until"] = input.time() if slow["flags"] & HAS_INVULNERABLE else 0.0
	var reloads: Array[float] = []
	for i in input.u8():
		reloads.append(input.time())
	slow["reloads_until"] = reloads
	slow["curses_until"] = _get_timer_table(input)
	slow["blessings_until"] = _get_timer_table(input)
	slow["emote_serial"] = input.u16()
	slow["emote_index"] = input.s8()
	slow["held"] = input.s8()
	slow["uses_left"] = input.s16()
	var waiting: Array = []
	for i in input.u8():
		waiting.append(input.s8())
	slow["waiting"] = waiting
	return slow


static func _get_timer_table(input: ByteReader) -> Dictionary:
	var table := {}
	for i in input.u8():
		var kind := input.u8()
		table[kind] = input.time()
	return table


## Client: shows a player as a record (see unpack) has them, as of `now`
## (the snapshot's time - its timers count from it).
static func apply_record(player: Player, record: Array, now: float) -> void:
	if not record[1].is_empty():
		apply_fast(player, record[1])
	if not record[2].is_empty():
		apply_slow(player, record[2], now)


## Client: where a player is (they glide there - see Player.target_position)
## and the rest of the fast half - nothing while they're out. One of ours we
## move ourselves (Player.predicted) keeps its own tile and way it faces:
## where the host has them is only checked against ours (Player.reconcile).
static func apply_fast(player: Player, fast: Dictionary) -> void:
	if not player.is_alive:
		return
	player.target_position = fast["at"]
	player._host_cell = fast["cell"]
	if not player.predicted:
		player.grid_pos = fast["cell"]
		player.facing_direction = fast["facing"]
	player.poison = fast["mists"][0]
	player.speed_boost_time = fast["mists"][1]
	player.daze_build = fast["mists"][2]
	player.daze_time = fast["mists"][3]
	if player.predicted:
		player.take_host_aim(fast["aim"], fast["laser_at"])  # (our crosshair moves at once: see Player.replay_aim)
	else:
		player.items.apply_aim(fast["aim"], fast["laser_at"])


## Client: the slow half, its timers counted from `now`. Only their lives
## while they wait to respawn; nothing else while they're out.
static func apply_slow(player: Player, slow: Dictionary, now: float) -> void:
	if player.is_respawning:
		player.lives = slow["lives"]
	if not player.is_alive:
		return
	player.max_bombs = slow["max_bombs"]
	player.bomb_range = slow["bomb_range"]
	player.lives = slow["lives"]
	player.speed_bonus = slow["speed_bonus"]
	for i in FLAGS.size():
		player.set(FLAGS[i], slow["flags"] & (1 << i) != 0)
	player.invulnerable_time = _left(slow["invulnerable_until"], now)
	var reloads: Array[float] = []
	for until: float in slow["reloads_until"]:
		reloads.append(_left(until, now))
	player._bomb_reloads = reloads
	player.curses = _left_in(slow["curses_until"], now)
	player.blessings = _left_in(slow["blessings_until"], now)
	if slow["emote_serial"] != player.emote_serial & 0xFFFF:
		player.emote_serial = slow["emote_serial"]
		player.emote_index = slow["emote_index"]
		player.show_emote(player.emote_index)
	player.items.apply_items(slow["held"], slow["uses_left"], slow["waiting"])


## Seconds from `now` until `until` - none (0) if it's gone by.
static func _left(until: float, now: float) -> float:
	return maxf(until - now, 0.0)


static func _left_in(table: Dictionary, now: float) -> Dictionary:
	var left := {}
	for kind: int in table:
		left[kind] = _left(table[kind], now)
	return left


## A way to face (each axis -1, 0 or 1) as a number from 0 to 8.
static func _facing_index(facing: Vector2i) -> int:
	return (clampi(facing.x, -1, 1) + 1) * 3 + clampi(facing.y, -1, 1) + 1


static func _facing(index: int) -> Vector2i:
	return Vector2i(index / 3 - 1, index % 3 - 1)


# =============================================================================
# BOMBS, DECOYS, SUDDEN DEATH
# =============================================================================

## A bomb (`bomb`: [position, height above ground, flying, sliding] - see
## Arena.bomb_snapshot): 8 bytes - its height (whole px, up to HEIGHT_BITS)
## and the two yes/nos share 16 bits.
static func bomb_record(id: int, bomb: Array) -> PackedByteArray:
	var out := ByteWriter.new()
	out.u16(id)
	out.point(bomb[0])
	var sliding: bool = bomb.size() > 3 and bomb[3]
	out.u16(clampi(roundi(bomb[1]), 0, HEIGHT_BITS) | (BOMB_FLYING if bomb[2] else 0) | (BOMB_SLIDING if sliding else 0))
	return out.data()


static func _read_bombs(data: PackedByteArray) -> Variant:
	var bombs := {}
	var input := ByteReader.new(data)
	while input.left() > 0:
		var id := input.u16()
		var at := input.point()
		var height := input.u16()
		bombs[id] = [at, float(height & HEIGHT_BITS), height & BOMB_FLYING != 0, height & BOMB_SLIDING != 0]
	return null if input.short else bombs


## A decoy (`decoy`: [position, facing] - see Gadgets.snapshot): 7 bytes.
static func decoy_record(id: int, decoy: Array) -> PackedByteArray:
	var out := ByteWriter.new()
	out.u16(id)
	out.point(decoy[0])
	out.u8(_facing_index(decoy[1]))
	return out.data()


static func _read_decoys(data: PackedByteArray) -> Variant:
	var decoys := {}
	var input := ByteReader.new(data)
	while input.left() > 0:
		var id := input.u16()
		var at := input.point()
		decoys[id] = [at, _facing(input.u8())]
	return null if input.short else decoys


## Sudden death's moving parts ({ snail, lasers, tag } - see
## SuddenDeath.snapshot; none: {}, nothing at all): which are there (a byte
## of bits), then the snail, the lasers, tag's state (who's free, and its
## two timers - for showing, so half precision).
static func pack_sudden_death(state: Dictionary) -> PackedByteArray:
	if state.is_empty():
		return PackedByteArray()
	var out := ByteWriter.new()
	var snail: Vector2 = state.get("snail", Vector2.INF)
	var tag: Array = state.get("tag", [])
	out.u8((1 if snail.is_finite() else 0) | (2 if not tag.is_empty() else 0))
	if snail.is_finite():
		out.point(snail)
	var lasers: Array = state.get("lasers", []).slice(0, 255)
	out.u8(lasers.size())
	for at: Vector2 in lasers:
		out.point(at)
	if not tag.is_empty():
		out.s32(tag[0])
		out.half(tag[1])
		out.half(tag[2])
	return out.data()


static func _read_sudden_death(data: PackedByteArray) -> Variant:
	if data.is_empty():
		return {}
	var input := ByteReader.new(data)
	var parts := input.u8()
	var state := { "snail": input.point() if parts & 1 else Vector2.INF, "lasers": [], "tag": [] }
	for i in input.u8():
		state["lasers"].append(input.point())
	if parts & 2:
		var tag := [input.s32()]
		tag.append(input.half())
		tag.append(input.half())
		state["tag"] = tag
	return null if input.short else state
