extends TestCase
## What happens in a round goes to clients packed (EventCodec): what a client
## unpacks must be what the host reported - and every report the game makes
## must pack small.


## A value of each field type, as the host would report it.
const SAMPLES := {
	"C": Vector2i(12, -1), "P": Vector2(96.5, 1000.125), "D": Vector2(0.5, -0.25), "I": 123456, "B": true,
	"T": 2.5, "K": Color(1, 0, 0.6, 1), "S": "fire",
}


func _sample(type: String) -> Variant:
	match type:
		"L":
			return [Vector2i(1, 2), Vector2i(3, 4)] as Array[Vector2i]
		"Q":
			return PackedVector2Array([Vector2(32, 32), Vector2(96, 160)])
		"A":
			return [{ "type": "open", "sides": ["n"], "time": 0.5 }]
	return SAMPLES[type]


func _round_trip(kind: String, data: Dictionary) -> Array:
	return EventCodec.unpack(EventCodec.pack(kind, data))


func test_every_event_comes_out_as_it_went_in() -> void:
	for kind: String in EventCodec.EVENTS:
		var data := {}
		for spec: String in (EventCodec.EVENTS[kind] as String).split(" "):
			var field := spec.split(":")
			data[field[0]] = _sample(field[1])
		assert_true(EventCodec.packs_small(kind, data), kind)
		var back := _round_trip(kind, data)
		assert_eq(back.size(), 2, kind)
		if back.size() < 2:
			continue
		assert_eq(back[0], kind)
		for key: String in data:
			var value: Variant = data[key]
			if value is Color:
				assert_true((back[1][key] as Color).is_equal_approx(value), "%s %s" % [kind, key])
			else:
				assert_eq(back[1][key], value, "%s %s" % [kind, key])


func test_an_event_is_a_few_bytes() -> void:
	var bomb := { "id": 4021, "cell": Vector2i(14, 9), "range": 3, "color": Color.ORANGE, "fuse": 2.5, "owner": 2,
		"super": false, "remote": false, "void": false }
	var size := EventCodec.pack("bomb", bomb).size()
	assert_true(size <= 14, "%d bytes (Godot's own encoding: %d)" % [size, var_to_bytes(bomb).size()])
	assert_eq(EventCodec.pack("block", { "cell": Vector2i(3, 4), "smashed": false }).size(), 4)


func test_a_field_left_out_comes_back_as_nothing() -> void:
	var back := _round_trip("explosion", { "id": 0, "center": Vector2i(5, 5), "range": 0 })
	assert_eq(back[1]["pierce"], false)
	assert_eq(back[1]["super"], false)
	back = _round_trip("death", { "player": 3, "kind": "left" })
	assert_eq(back[1]["kind"], "left")
	assert_eq(back[1]["cell"], Vector2i.ZERO)


func test_what_doesnt_fit_goes_as_it_is() -> void:
	for event: Array in [
		["nobody_knows", { "cell": Vector2i(1, 1) }],
		["block", { "cell": Vector2i(1, 1), "extra": 5 }],
		["block", { "cell": Vector2(1, 1) }],  # (a point, not a tile)
		["block", { "cell": Vector2i(300, 1) }],  # (beyond a byte)
		["snail", { "at": Vector2(-5000, 0) }],  # (beyond the arena's room)
	]:
		assert_false(EventCodec.packs_small(event[0], event[1]), str(event))
		assert_eq(_round_trip(event[0], event[1]), event, "still comes through")


func test_whole_numbers_of_any_size_come_through() -> void:
	for value: int in [0, 1, -1, 63, 64, -64, -65, 8191, 8192, -8193, 0xFFFF_FFFF, -(1 << 40),
			9223372036854775807, -9223372036854775807 - 1]:
		var out := ByteWriter.new()
		out.varint(value)
		assert_eq(ByteReader.new(out.data()).varint(), value)
	var small := ByteWriter.new()
	small.varint(-63)
	assert_eq(small.size(), 1)


func test_an_event_cut_short_is_ignored() -> void:
	var bytes := EventCodec.pack("powerup_knock", { "cell": Vector2i(1, 2), "from": Vector2(5, 6),
		"to": Vector2i(3, 4), "type": 7 })
	assert_eq(EventCodec.unpack(bytes.slice(0, bytes.size() - 1)), [])
	assert_eq(EventCodec.unpack(PackedByteArray([200])), [], "no such event")
	assert_eq(EventCodec.unpack(PackedByteArray()), [])


func test_every_report_in_the_game_packs_small() -> void:
	var reports := RegEx.create_from_string("(?s)report\\(\"(\\w+)\",\\s*(\\{.*?\\}\\)|\\w+\\))")
	var keys := RegEx.create_from_string("\"(\\w+)\":")
	var found := 0
	for path in _scripts("res://game"):
		var source := FileAccess.get_file_as_string(path)
		for match_ in reports.search_all(source):
			found += 1
			var kind := match_.get_string(1)
			assert_true(EventCodec.EVENTS.has(kind), "%s: \"%s\" isn't in EventCodec.EVENTS" % [path, kind])
			if not EventCodec.EVENTS.has(kind) or not match_.get_string(2).begins_with("{"):
				continue  # (its data is built elsewhere)
			var fields: Array = Array((EventCodec.EVENTS[kind] as String).split(" ")).map(
				func(spec: String) -> String: return spec.split(":")[0])
			for key_match in keys.search_all(match_.get_string(2)):
				assert_has(fields, key_match.get_string(1), "%s: %s's field" % [path, kind])
	assert_true(found > 50, "%d reports found" % found)


func _scripts(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			found.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_scripts(folder.path_join(sub)))
	return found
