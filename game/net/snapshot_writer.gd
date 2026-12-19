class_name SnapshotWriter
extends RefCounted
## Host: writes a round's snapshots (see SnapshotCodec), leaving out what
## hasn't changed. Each half of a player's record, and each bomb and decoy,
## goes while it's new - changed in the last FRESH_TIME seconds, so in a few
## snapshots in a row, as one may be lost - then not again until it changes.
## A full snapshot has everything: GameSync sends one every so often, for
## whatever a client missed.

## Seconds something goes for after it changed: four snapshots or so at
## GameSync.SNAPSHOT_RATE.
const FRESH_TIME := 0.12

## What each went as last, and when that changed (the host's time):
## id -> [bytes, time] - one table per kind of record.
var _fast: Dictionary = {}
var _slow: Dictionary = {}
var _bombs: Dictionary = {}
var _decoys: Dictionary = {}


## A snapshot at `now` (the host's time, see GameSync._stamp_time): what
## changed lately - or, `full`, everything.
func pack(round_seed: int, now: float, players: Array, bombs: Dictionary, decoys: Dictionary,
		sudden_death: Dictionary, full := false) -> PackedByteArray:
	var fast := {}
	var slow := {}
	var players_part := PackedByteArray()
	for player: Player in players:
		if not is_instance_valid(player):
			continue
		var id := player.get_player_id()
		var fast_bytes := SnapshotCodec.pack_fast(player)
		var slow_bytes := SnapshotCodec.pack_slow(player, now)
		var send_fast := _note(_fast, fast, id, fast_bytes, now) or full
		var send_slow := _note(_slow, slow, id, slow_bytes, now) or full
		if send_fast or send_slow:
			players_part.append_array(SnapshotCodec.player_record(id,
				fast_bytes if send_fast else PackedByteArray(), slow_bytes if send_slow else PackedByteArray()))
	_fast = fast
	_slow = slow
	var bombs_part := _records(bombs, now, full, SnapshotCodec.bomb_record, true)
	var decoys_part := _records(decoys, now, full, SnapshotCodec.decoy_record, false)
	return SnapshotCodec.join(round_seed, [players_part, bombs_part, decoys_part,
		SnapshotCodec.pack_sudden_death(sudden_death)] as Array[PackedByteArray])


## The records of `entries` (id -> what the record says, see `record`) that
## changed lately, or all of them if `full`.
func _records(entries: Dictionary, now: float, full: bool, record: Callable, of_bombs: bool) -> PackedByteArray:
	var old: Dictionary = _bombs if of_bombs else _decoys
	var noted := {}
	var part := PackedByteArray()
	for id: int in entries:
		var bytes: PackedByteArray = record.call(id & 0xFFFF, entries[id])
		if _note(old, noted, id, bytes, now) or full:
			part.append_array(bytes)
	if of_bombs:
		_bombs = noted
	else:
		_decoys = noted
	return part


## Notes in `noted` what `id` goes as now (`bytes`) - from `old`, when it
## last changed - and says whether that's lately. (What isn't noted again is
## gone, and forgotten.)
static func _note(old: Dictionary, noted: Dictionary, id: int, bytes: PackedByteArray, now: float) -> bool:
	var last: Array = old.get(id, [])
	var entry: Array = last if not last.is_empty() and last[0] == bytes else [bytes, now]
	noted[id] = entry
	return now - entry[1] < FRESH_TIME
