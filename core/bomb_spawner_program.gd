class_name BombSpawnerProgram
## A bomb spawner's sequence (LevelData.Tile.BOMB_SPAWNER, config
## "sequence"): steps it goes through, round and round. Written as text -
## the level file keeps it so, and it can be typed in the editor - or put
## together step by step there (see SpawnerSequenceEditor); parse and
## to_text go between the two.
##
## Steps, one after another, are separated by ";". "&" joins a step to the
## one before it: they start together, and the next step waits for the
## longer of them. Each step ends with how long it takes (its animation, or
## the wait) - "1s", or a random time in a range: "1-3s". Sides are
## U D L R (or all).
##
##   open L R 1s          open hatches
##   open random 2 1s     open 2 sides at random (of the closed ones)...
##   open random 2 of L R U 1s   ...only of these
##   close L R 1s         close hatches (close random 1 1s, close random of
##                        L R 1s: of the open ones)
##   arm kick 1s          what happens to the bombs it puts out: kick, throw
##                        or none - kick and throw may say how far: "arm
##                        kick 3 1s" (3 tiles), "arm kick 2-5 1s" (2 to 5, at
##                        random); none said: by the match's rules
##   arm L R throw 1s     ...only for these hatches (others as they were) -
##                        "arm L kick 1s & arm R throw 1s": each its own
##   arm random 1s        one of kick, throw or none, at random...
##   arm random kick:3 throw 1s  ...only of these (":3": 3 times as likely)
##   arm random kick throw each 1s  "each": picked again for every bomb
##                        (and a distance range rolled again) - else once,
##                        when it arms
##   fire 0.5s            a bomb out of every open hatch (kicked or thrown
##                        as it's armed)
##   fire L R 0.5s        ...out of these, if they're open
##   fire random 1 0.5s   ...out of 1 of the open ones at random ("fire
##                        random 1 of U D 0.5s": of these)
##   fire fuse 1.5 range 4 0.5s  bombs with their own fuse (s) and fire
##                        range this time (else the spawner's)
##   wait 2s              nothing (wait 1-3s: a random while)
##
## e.g. "open L R 1s; arm kick 1s; fire 0.5s; close L R 1s & arm none 1s".
## A step is a Dictionary - see new_step for its keys.

const TYPES: Array[String] = ["open", "close", "arm", "fire", "wait"]
const ACTIONS: Array[String] = ["kick", "throw", "none", "random"]
## What an armed hatch can do (what "random" picks from).
const PICKS: Array[String] = ["kick", "throw", "none"]
## Hatches, in the order they're written.
const SIDES: Array[String] = ["U", "D", "L", "R"]
const SIDE_DIRECTIONS := { "U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT }
## How long each step takes when the text doesn't say.
const DEFAULT_TIMES := { "open": 0.5, "close": 0.5, "arm": 0.5, "fire": 0.3, "wait": 1.0 }
const MAX_TIME := 60.0
const MAX_TILES := 30
## Highest weight a random pick can have.
const MAX_WEIGHT := 99
## A fire step's own bombs: fire range and fuse (s) limits.
const MAX_RANGE := 20
const MIN_FUSE := 0.5
const MAX_FUSE := 10.0
## Longest sequence text kept.
const MAX_LENGTH := 2000
## A new spawner's sequence.
const DEFAULT_SEQUENCE := "open L R 1s; arm kick 1s; fire 0.5s; close L R 1s & arm none 1s; wait 2s"


## A step of `type` with everything at its default:
##   type      one of TYPES
##   sides     open / close: the hatches - or, picking at random, the ones
##             it picks from (none: any); arm: the hatches it arms (none:
##             all); fire: the hatches it fires out of (none: every open one)
##             - or, at random, the ones it picks from
##   count     open / close / fire: how many sides at random (0: not random)
##   action    arm: one of ACTIONS
##   choices   arm random: what it picks from: { pick: weight } (empty: all
##             of PICKS alike)
##   tiles     arm kick / throw: how far (0: by the match's rules) - a
##   tiles_max random distance up to tiles_max if that's further
##   each      arm: random picks made again for every bomb
##   fuse      fire: the bombs' own fuse (s) and fire range (0: the spawner's)
##   range
##   time      how long it takes (s) - a random time up to time_max if that's longer
##   time_max
##   together  starts with the step before it
static func new_step(type: String) -> Dictionary:
	var time: float = DEFAULT_TIMES.get(type, 0.5)
	return { "type": type, "sides": [], "count": 0, "action": "kick", "choices": {}, "tiles": 0, "tiles_max": 0,
		"each": false, "fuse": 0.0, "range": 0, "time": time, "time_max": time, "together": false }


## The steps in `text`: { "steps": [...], "error": "" } - or, if it can't be
## read, "error" says why and "at" where (character index in the text).
static func parse(text: String) -> Dictionary:
	var steps: Array = []
	var start := 0
	var together := false
	var i := 0
	while i <= text.length():
		var end := i == text.length()
		var c := "" if end else text[i]
		if end or c == ";" or c == "&":
			var piece := text.substr(start, i - start)
			if piece.strip_edges() == "":
				if c == "&" or (together and piece.strip_edges() == ""):
					return _error("Nothing before or after \"&\"", start)
			else:
				var parsed := _parse_step(piece.strip_edges())
				if parsed.has("error"):
					return _error(parsed["error"], start + piece.length() - piece.strip_edges(true, false).length())
				var step: Dictionary = parsed["step"]
				step["together"] = together and not steps.is_empty()
				steps.append(step)
			together = c == "&"
			start = i + 1
		i += 1
	if steps.is_empty():
		return _error("No steps", 0)
	return { "steps": steps, "error": "" }


static func _error(message: String, at: int) -> Dictionary:
	return { "steps": [], "error": message, "at": maxi(at, 0) }


## One step's text (no ";" or "&"): { "step": ... } or { "error": ... }.
static func _parse_step(text: String) -> Dictionary:
	var words := text.split(" ", false)
	var type := words[0].to_lower()
	if type not in TYPES:
		return { "error": "Unknown step \"%s\" (open, close, arm, fire or wait)" % words[0] }
	var step := new_step(type)
	var rest: Array = []
	for word in Array(words).slice(1):
		rest.append(str(word).to_lower())
	# The time, at the end ("1s", "1-3s"; a wait's may leave out the s).
	if not rest.is_empty():
		var time := _parse_time(rest[-1], type == "wait")
		if not time.is_empty():
			step["time"] = time[0]
			step["time_max"] = time[1]
			rest.pop_back()
		elif type == "wait":
			return { "error": "A wait needs a time, e.g. \"wait 2s\" or \"wait 1-3s\"" }
	elif type == "wait":
		return { "error": "A wait needs a time, e.g. \"wait 2s\" or \"wait 1-3s\"" }
	var error := ""
	match type:
		"open", "close", "fire":
			error = _parse_hatches(step, rest)
		"arm":
			error = _parse_arm(step, rest)
		"wait":
			if not rest.is_empty():
				error = "\"wait\" takes only a time"
	if error != "":
		return { "error": error }
	return { "step": step }


## The sides in `word` ("L", "LR", "all"), or [] if it isn't sides.
static func _sides_in(word: String) -> Array:
	if word == "all":
		return SIDES.duplicate()
	var sides: Array = []
	for letter in word.to_upper():
		if letter not in SIDES:
			return []
		if letter not in sides:
			sides.append(letter)
	return sides


## Takes the sides at the front of `words` off it.
static func _take_sides(words: Array) -> Array:
	var sides: Array = []
	while not words.is_empty() and not _sides_in(words[0]).is_empty():
		for side: String in _sides_in(words.pop_front()):
			if side not in sides:
				sides.append(side)
	return _sorted_sides(sides)


## open / close / fire: sides, or "random [how many] [of sides]" - and a
## fire step's "fuse" and "range". The error ("" if none).
static func _parse_hatches(step: Dictionary, words: Array) -> String:
	var type: String = step["type"]
	if not words.is_empty() and words[0] == "random":
		words.pop_front()
		step["count"] = 1
		if not words.is_empty() and str(words[0]).is_valid_int():
			var count := int(words.pop_front())
			if count < 1 or count > 4:
				return "\"random\" takes how many sides, 1 to 4"
			step["count"] = count
		if not words.is_empty() and words[0] == "of":
			words.pop_front()
			step["sides"] = _take_sides(words)
			if (step["sides"] as Array).is_empty():
				return "\"of\" needs sides to pick from (U, D, L, R)"
	else:
		step["sides"] = _take_sides(words)
	if type == "fire":
		while words.size() >= 2 and words[0] in ["fuse", "range"]:
			var key: String = words.pop_front()
			var value: String = words.pop_front()
			if key == "fuse":
				if not value.is_valid_float() or float(value) < MIN_FUSE or float(value) > MAX_FUSE:
					return "\"fuse\" takes seconds, %s to %s" % [_number(MIN_FUSE), _number(MAX_FUSE)]
				step["fuse"] = float(value)
			else:
				if not value.is_valid_int() or int(value) < 1 or int(value) > MAX_RANGE:
					return "\"range\" takes tiles, 1 to %d" % MAX_RANGE
				step["range"] = int(value)
	if not words.is_empty():
		if _sides_in(words[0]).is_empty() and words[0] not in ["random", "of", "fuse", "range"]:
			return "Unknown side \"%s\" (U, D, L, R or all)" % words[0]
		return "Didn't expect \"%s\" there" % words[0]
	if type != "fire" and step["count"] == 0 and (step["sides"] as Array).is_empty():
		return "\"%s\" needs sides (U, D, L, R, all) or \"random\"" % type
	return ""


## arm: [sides] kick / throw / none / random [picks] [how far] [each]. The
## error ("" if none).
static func _parse_arm(step: Dictionary, words: Array) -> String:
	step["sides"] = _take_sides(words)
	if words.is_empty() or words[0] not in ACTIONS:
		return "\"arm\" takes kick, throw, none or random (after any sides)"
	step["action"] = words.pop_front()
	if step["action"] == "random":
		var choices := {}
		while not words.is_empty():
			var parts := str(words[0]).split(":")
			if parts[0] not in PICKS:
				break
			var weight := 1
			if parts.size() > 1:
				if parts.size() > 2 or not parts[1].is_valid_int() or int(parts[1]) < 1 or int(parts[1]) > MAX_WEIGHT:
					return "A weight goes \"kick:3\" (1 to %d)" % MAX_WEIGHT
				weight = int(parts[1])
			choices[parts[0]] = weight
			words.pop_front()
		step["choices"] = _sorted_choices(choices)
	if not words.is_empty() and words[0] != "each":
		var tiles := _parse_range(words[0])
		if step["action"] == "none" or tiles.is_empty():
			return "After \"%s\": how many tiles (1 to %d, or a range like 2-5), then the time" % [step["action"], MAX_TILES]
		step["tiles"] = tiles[0]
		step["tiles_max"] = tiles[1]
		words.pop_front()
	if not words.is_empty() and words[0] == "each":
		words.pop_front()
		step["each"] = true
	if not words.is_empty():
		return "Too much in \"arm\": \"%s\"" % words[0]
	return ""


## [min, max] whole tiles from "3" or "2-5", or [] if `word` isn't that.
static func _parse_range(word: String) -> Array:
	var parts := word.split("-")
	if parts.size() > 2:
		return []
	for part in parts:
		if not part.is_valid_int() or int(part) < 1 or int(part) > MAX_TILES:
			return []
	return [mini(int(parts[0]), int(parts[-1])), maxi(int(parts[0]), int(parts[-1]))]


## Random picks in PICKS order (the same choices write the same way).
static func _sorted_choices(choices: Dictionary) -> Dictionary:
	var sorted := {}
	for pick in PICKS:
		if choices.has(pick):
			sorted[pick] = int(choices[pick])
	return sorted


## What an "arm random" picks from: { pick: weight }.
static func choices_of(step: Dictionary) -> Dictionary:
	var choices: Dictionary = step.get("choices", {})
	if choices.is_empty():
		return { "kick": 1, "throw": 1, "none": 1 }
	return choices


## [min, max] seconds, or [] if `word` isn't a time.
static func _parse_time(word: String, s_optional: bool) -> Array:
	var lower := word.to_lower()
	if lower.ends_with("s"):
		lower = lower.left(-1)
	elif not s_optional:
		return []
	var parts := lower.split("-")
	if parts.size() > 2 or parts.is_empty():
		return []
	for part in parts:
		if not part.is_valid_float():
			return []
	var low := clampf(float(parts[0]), 0.0, MAX_TIME)
	var high := clampf(float(parts[-1]), 0.0, MAX_TIME)
	return [minf(low, high), maxf(low, high)]


static func _sorted_sides(sides: Array) -> Array:
	return SIDES.filter(func(side: String) -> bool: return side in sides)


## The text for `steps` (as parse reads it).
static func to_text(steps: Array) -> String:
	var text := ""
	for i in steps.size():
		var step: Dictionary = steps[i]
		if i > 0:
			text += " & " if step.get("together", false) else "; "
		text += step_text(step)
	return text


## One step's text, e.g. "open L R 1s".
static func step_text(step: Dictionary) -> String:
	var words: Array[String] = [step["type"]]
	var sides: Array = step.get("sides", [])
	match step["type"]:
		"open", "close", "fire":
			if int(step["count"]) > 0:
				words.append("random")
				words.append(str(step["count"]))
				if not sides.is_empty() and sides.size() < SIDES.size():
					words.append("of")
					words.append_array(_sides_words(sides))
			else:
				words.append_array(_sides_words(sides))
			if step["type"] == "fire":
				if float(step.get("fuse", 0.0)) > 0.0:
					words.append_array(["fuse", _number(step["fuse"])])
				if int(step.get("range", 0)) > 0:
					words.append_array(["range", str(step["range"])])
		"arm":
			words.append_array(_sides_words(sides) if sides.size() < SIDES.size() else [])
			words.append(step["action"])
			if step["action"] == "random":
				var choices: Dictionary = step.get("choices", {})
				for pick: String in choices:
					words.append(pick if int(choices[pick]) == 1 else "%s:%d" % [pick, choices[pick]])
			if step["action"] != "none" and int(step["tiles"]) > 0:
				var tiles := str(step["tiles"])
				if int(step.get("tiles_max", 0)) > int(step["tiles"]):
					tiles += "-%d" % step["tiles_max"]
				words.append(tiles)
			if step.get("each", false):
				words.append("each")
	var time := _number(step["time"])
	if float(step["time_max"]) > float(step["time"]):
		time += "-" + _number(step["time_max"])
	words.append(time + "s")
	return " ".join(words)


static func _sides_words(sides: Array) -> Array[String]:
	var words: Array[String] = []
	if sides.size() == SIDES.size():
		words.append("all")
	else:
		for side: String in sides:
			words.append(side)
	return words


static func _number(value: float) -> String:
	return str(snappedf(value, 0.01)).trim_suffix(".0")


## The sequence's steps, grouped: each group starts together (a step and
## those joined to it with "&").
static func groups(steps: Array) -> Array[Array]:
	var result: Array[Array] = []
	for step: Dictionary in steps:
		if step.get("together", false) and not result.is_empty():
			result[-1].append(step)
		else:
			result.append([step])
	return result


## What a step does this time round, every random choice made (with `rng`):
## { type, sides (the hatches it opens, closes, arms or fires out of),
## action, tiles, time, random (some of it was picked at random) } - an arm
## step that picks for every bomb ("each") keeps action "random", its
## "choices" and "tiles_max" (see pick_arm); a fire step has the bombs'
## "fuse" and "range" (0: the spawner's). `open_sides`: the hatches open now.
static func resolve(step: Dictionary, open_sides: Array, rng: RandomNumberGenerator) -> Dictionary:
	var type: String = step["type"]
	var count := int(step["count"])
	var sides: Array = step.get("sides", [])
	var result := { "type": type, "sides": [], "action": "", "tiles": int(step["tiles"]),
		"time": rng.randf_range(float(step["time"]), float(step["time_max"])),
		"random": count > 0 or float(step["time_max"]) > float(step["time"]) }
	# Picking at random: from the sides given (none given: any).
	var pool := func(from: Array) -> Array:
		return from.filter(func(side: String) -> bool: return sides.is_empty() or side in sides)
	match type:
		"open":
			result["sides"] = sides.duplicate() if count == 0 \
				else _pick(pool.call(SIDES.filter(func(side: String) -> bool: return side not in open_sides)), count, rng)
		"close":
			result["sides"] = sides.duplicate() if count == 0 else _pick(pool.call(open_sides), count, rng)
		"fire":
			result["sides"] = _sorted_sides(pool.call(open_sides)) if count == 0 else _pick(pool.call(open_sides), count, rng)
			result["fuse"] = float(step.get("fuse", 0.0))
			result["range"] = int(step.get("range", 0))
		"arm":
			result["sides"] = SIDES.duplicate() if sides.is_empty() else sides.duplicate()
			var arm := { "action": step["action"], "choices": choices_of(step), "tiles": int(step["tiles"]),
				"tiles_max": maxi(int(step.get("tiles_max", 0)), int(step["tiles"])) }
			if step.get("each", false):
				result["action"] = arm["action"]
				result["choices"] = arm["choices"]
				result["tiles_max"] = arm["tiles_max"]
				result["each"] = true
				result["random"] = result["random"] or arm["action"] == "random" or arm["tiles_max"] > arm["tiles"]
			else:
				var picked := pick_arm(arm, rng)
				result["action"] = picked["action"]
				result["tiles"] = picked["tiles"]
				result["random"] = result["random"] or arm["action"] == "random" or arm["tiles_max"] > arm["tiles"]
				if arm["action"] == "random":
					result["choices"] = arm["choices"]
	return result


## What an armed hatch does with a bomb: { action, tiles } - picked (with
## `rng`) from `arm` ({ action, choices, tiles, tiles_max }).
static func pick_arm(arm: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var action: String = arm.get("action", "none")
	if action == "random":
		var choices: Dictionary = arm.get("choices", {})
		if choices.is_empty():
			choices = choices_of({})
		var total := 0
		for pick: String in choices:
			total += int(choices[pick])
		var roll := rng.randi_range(1, maxi(total, 1))
		action = "none"
		for pick: String in choices:
			roll -= int(choices[pick])
			if roll <= 0:
				action = pick
				break
	var tiles := int(arm.get("tiles", 0))
	var tiles_max := maxi(int(arm.get("tiles_max", 0)), tiles)
	return { "action": action, "tiles": rng.randi_range(tiles, tiles_max) if tiles > 0 else 0 }


## `count` of `from` at random (all, if there are no more), in SIDES order.
static func _pick(from: Array, count: int, rng: RandomNumberGenerator) -> Array:
	var left := from.duplicate()
	var picked: Array = []
	while picked.size() < count and not left.is_empty():
		picked.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return _sorted_sides(picked)
