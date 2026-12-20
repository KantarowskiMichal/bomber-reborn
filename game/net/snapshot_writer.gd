class_name SnapshotWriter
extends RefCounted
## Host: writes each machine's snapshots (see SnapshotCodec), with only what
## that machine may not have. Each half of a player's record, each bomb and
## decoy, and sudden death's state, is a record of its own: once it changes,
## it goes in every snapshot to a machine until the machine says it got one
## with it in (confirm) - then not again until it changes. A machine always
## takes the newest snapshot it gets (older ones are dropped on the way), so
## from then on it has it as it is.
##
## Which of the machine's own players' commands have been used (the inputs
## part - see SnapshotCodec.pack_inputs) goes with any snapshot that goes
## anyway; with nothing else, once those have moved on, at most every
## INPUTS_INTERVAL (the machine only needs it to stop sending them again -
## and what it showed of its players needs no fixing while nothing changes).
##
## Each tick: take_stock() of the round, then snapshot_for() each machine.

## Seconds between snapshots that only say which commands were used.
const INPUTS_INTERVAL := 0.25

## A machine: the snapshots it's been sent, and what it may not have.
class Machine:
	## The next snapshot's number (1 to 0xFFFF, then 1 again: 0 is none).
	var next := 1
	## The newest it's said it got (0: none yet), and the newest sent.
	var confirmed := 0
	var sent := 0
	## Each record as it was last sent: key -> bytes.
	var known: Dictionary = {}
	## The records it may not have as they are: key -> the first snapshot
	## it went in as that.
	var unconfirmed: Dictionary = {}
	## The inputs part last sent, and when (the host's time).
	var inputs_sent := PackedByteArray()
	var inputs_at := -INF

## Which a record is: the top bits of its key (see _key) - the rest, the id.
enum Of { FAST, SLOW, BOMB, DECOY, SUDDEN_DEATH }
const ID_BITS := 16

var _round := 0
var _time := 0.0
## Each record as it is now (key -> bytes), in the order they go.
var _now: Dictionary = {}
var _machines: Dictionary = {}  # peer -> Machine


## Notes the round as it is now (`now`: the host's time, see
## GameSync._stamp_time): every record, ready to go.
func take_stock(round_seed: int, now: float, players: Array, bombs: Dictionary, decoys: Dictionary,
		sudden_death: Dictionary) -> void:
	_round = round_seed
	_time = now
	_now = {}
	for player: Player in players:
		if is_instance_valid(player):
			var id := player.get_player_id()
			_now[_key(Of.FAST, id)] = SnapshotCodec.pack_fast(player)
			_now[_key(Of.SLOW, id)] = SnapshotCodec.pack_slow(player, now)
	for id: int in bombs:
		_now[_key(Of.BOMB, id)] = SnapshotCodec.bomb_record(id & 0xFFFF, bombs[id])
	for id: int in decoys:
		_now[_key(Of.DECOY, id)] = SnapshotCodec.decoy_record(id & 0xFFFF, decoys[id])
	_now[_key(Of.SUDDEN_DEATH, 0)] = SnapshotCodec.pack_sudden_death(sudden_death)


## The next snapshot for `peer` (see take_stock): what it may not have, and
## `inputs` (its own players' commands used - see SnapshotCodec.pack_inputs)
## as the class says - an empty one if there's nothing (nothing to send).
func snapshot_for(peer: int, inputs := {}) -> PackedByteArray:
	var machine: Machine = _machines.get_or_add(peer, Machine.new())
	var number := machine.next
	for key: int in machine.known.keys():
		if not _now.has(key):  # gone: forgotten (back again, it's new)
			machine.known.erase(key)
			machine.unconfirmed.erase(key)
	for key: int in _now:
		if machine.known.get(key) != _now[key]:
			machine.known[key] = _now[key]
			machine.unconfirmed[key] = number
	var inputs_part := SnapshotCodec.pack_inputs(inputs) if not inputs.is_empty() else PackedByteArray()
	var with_inputs := not inputs_part.is_empty() and (not machine.unconfirmed.is_empty()
		or (inputs_part != machine.inputs_sent and _time - machine.inputs_at >= INPUTS_INTERVAL))
	if machine.unconfirmed.is_empty() and not with_inputs:
		return PackedByteArray()
	machine.next = number % 0xFFFF + 1
	machine.sent = number
	var parts := _parts(machine.unconfirmed)
	if with_inputs:
		parts[SnapshotCodec.Part.INPUTS] = inputs_part
		machine.inputs_sent = inputs_part
		machine.inputs_at = _time
	return SnapshotCodec.join(_round, number, parts)


## `peer` says it got snapshot `number`: what that had, it has (from then
## on, nothing older can reach it). A number that wasn't sent since its last
## is ignored.
func confirm(peer: int, number: int) -> void:
	var machine: Machine = _machines.get(peer)
	if not machine or number == 0 or not _is_after(number, machine.confirmed) \
			or _is_after(number, machine.sent):
		return
	machine.confirmed = number
	for key: int in machine.unconfirmed.keys():
		if not _is_after(machine.unconfirmed[key], number):
			machine.unconfirmed.erase(key)


## Forgets every machine but `peers` (gone - back after a dropped connection,
## a machine is new: it gets everything again).
func keep_only(peers: Array[int]) -> void:
	for peer: int in _machines.keys():
		if peer not in peers:
			_machines.erase(peer)


## The parts of a snapshot with `keys` in (see SnapshotCodec.join): players
## (each with the halves there are), bombs, decoys, sudden death.
func _parts(keys: Dictionary) -> Array:
	var parts: Array = []
	parts.resize(SnapshotCodec.PARTS)
	for key: int in _now:
		if not keys.has(key):
			continue
		var of := key >> ID_BITS
		var id := key & ((1 << ID_BITS) - 1)
		var part := SnapshotCodec.Part.PLAYERS
		var record: PackedByteArray = _now[key]
		match of:
			Of.FAST:
				var slow_key := _key(Of.SLOW, id)
				record = SnapshotCodec.player_record(id, record,
					_now[slow_key] if keys.has(slow_key) else PackedByteArray())
			Of.SLOW:
				if keys.has(_key(Of.FAST, id)):
					continue  # (went with the fast half)
				record = SnapshotCodec.player_record(id, PackedByteArray(), record)
			Of.BOMB:
				part = SnapshotCodec.Part.BOMBS
			Of.DECOY:
				part = SnapshotCodec.Part.DECOYS
			Of.SUDDEN_DEATH:
				part = SnapshotCodec.Part.SUDDEN_DEATH
		if parts[part] == null:
			parts[part] = PackedByteArray()
		parts[part].append_array(record)
	return parts


static func _key(of: Of, id: int) -> int:
	return (of << ID_BITS) | (id & ((1 << ID_BITS) - 1))


## Whether snapshot number `a` came after `b` (numbers go round at 0xFFFF;
## 0 is before all).
static func _is_after(a: int, b: int) -> bool:
	if b == 0:
		return a != 0
	return a != 0 and (a - b + 0xFFFF) % 0xFFFF < 0x8000 and a != b
