class_name EarlyRecords
extends RefCounted
## Client: snapshot records (see SnapshotCodec) of things we haven't been
## told about yet - a bomb, a decoy. Snapshots and events don't wait for
## each other, so a snapshot can come before the event that brings the
## thing; and once we've said we got the snapshot, the host doesn't send the
## record again until it changes (see SnapshotWriter). So it's kept here, for
## when the thing comes (take) - for KEEP_MS, after which it's long gone.

const KEEP_MS := 3000

var _records: Dictionary = {}  # id -> [record, when (ms)]


## Keeps `record` of `id` (the newest wins).
func keep(id: int, record: Variant) -> void:
	var now := Time.get_ticks_msec()
	for old: int in _records.keys():
		if now - _records[old][1] > KEEP_MS:
			_records.erase(old)
	_records[id] = [record, now]


## The record kept of `id` (it's let go), or null.
func take(id: int) -> Variant:
	var entry: Array = _records.get(id, [])
	_records.erase(id)
	return entry[0] if not entry.is_empty() else null


func forget(id: int) -> void:
	_records.erase(id)
