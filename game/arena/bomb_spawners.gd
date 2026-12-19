class_name BombSpawners
extends RefCounted
## Bomb spawners (LevelData.Tile.BOMB_SPAWNER): blocks - a wall to
## everything, only superbomb fire breaks one - each going through its
## sequence (config "sequence", see BombSpawnerProgram) once the round is
## on, round and round. Their bombs' fire range and fuse are their own
## (config "custom") or the match's (GameSettings.bomb_spawner_*). One whose
## sequence can't be read just stands there. The host runs them (update) and
## tells clients each step ("spawner" - see apply_event). Part of the Arena:
## its tile nodes are the arena's children.

const LOG_TAG := "Arena"
## Bombs out of a spawner: no player's.
const BOMB_COLOR := Color(0.55, 0.28, 0.1, 1.0)
## Shortest a step of a spawner's sequence takes (so one with no time at
## all can't go round and round in one frame).
const MIN_STEP := 0.05

var arena: Arena
## The round is on: spawners go through their sequences (host - see start).
var running := false
## Each spawner: cell -> { node, groups, index, left, open, arms, range, fuse }.
var _spawners: Dictionary = {}


func _init(owner: Arena) -> void:
	arena = owner


## A bomb spawner from the level at `pos`.
func place(pos: Vector2i, config: Dictionary) -> void:
	config = LevelData.default_config(LevelData.Tile.BOMB_SPAWNER).merged(config, true)
	var custom: bool = config["custom"]
	var program := BombSpawnerProgram.parse(config["sequence"])
	if program["error"] != "":
		Log.warn(LOG_TAG, "Bomb spawner at %s: can't read its sequence (%s)" % [pos, program["error"]])
	var node := BombSpawnerTile.new()
	node.position = Grid.grid_to_world_corner(pos)
	arena.add_child(node)
	_spawners[pos] = {
		"node": node,
		"groups": BombSpawnerProgram.groups(program["steps"]),
		"index": 0,
		"left": 0.0,
		"open": [],
		# Per hatch: how it's armed ({ action, choices, tiles, tiles_max,
		# each } - see BombSpawnerProgram.resolve and pick_arm).
		"arms": {},
		"range": int(config["range"]) if custom else GameSettings.bomb_spawner_range,
		"fuse": float(config["fuse"]) if custom else GameSettings.bomb_spawner_fuse,
	}
	arena.grid[pos.x][pos.y] = Arena.CellType.HARD_BLOCK


## A bomb spawner is at `pos`.
func has(pos: Vector2i) -> bool:
	return _spawners.has(pos)


## The hatches of the spawner at `pos` that are open (of BombSpawnerProgram.SIDES).
func open_sides(pos: Vector2i) -> Array:
	return (_spawners[pos]["open"] as Array).duplicate() if _spawners.has(pos) else []


## How the hatch `side` of the spawner at `pos` is armed ({} if it isn't).
func arm_of(pos: Vector2i, side: String) -> Dictionary:
	return _spawners[pos]["arms"].get(side, {}) if _spawners.has(pos) else {}


## The spawner at `pos` goes (superbomb fire broke it, or it fell away).
func remove(pos: Vector2i) -> void:
	if not _spawners.has(pos):
		return
	var node: BombSpawnerTile = _spawners[pos]["node"]
	_spawners.erase(pos)
	if is_instance_valid(node):
		node.queue_free()


## The round is on: bomb spawners start their sequences.
func start() -> void:
	running = true


## A spawner wired to a channel (see Wiring) as the channel is now
## (`active`; `first`: as the round is built): wire mode "round", it goes
## once round its sequence each time the channel comes on; else it runs
## only while active.
func wire(pos: Vector2i, mode: String, active: bool, first: bool) -> void:
	if not _spawners.has(pos):
		return
	var spawner: Dictionary = _spawners[pos]
	if mode == "round":
		spawner["rounds"] = true
		if first:
			spawner["paused"] = true
		elif active:
			spawner["paused"] = false
			spawner["index"] = 0
			spawner["left"] = 0.0
	else:
		spawner["paused"] = not active


## Host: each spawner, when its step's time is up, takes its next step (and
## any joined to it): every random choice made, clients told, done.
func update(delta: float) -> void:
	if not running or _spawners.is_empty():
		return
	for pos: Vector2i in _spawners.keys():
		var spawner: Dictionary = _spawners[pos]
		var groups: Array = spawner["groups"]
		if groups.is_empty() or spawner.get("paused", false):
			continue
		spawner["left"] -= delta
		var guard := 0
		while spawner["left"] <= 0.0 and guard < 16 and _spawners.has(pos):
			guard += 1
			var resolved: Array = []
			var open: Array = (spawner["open"] as Array).duplicate()
			var longest := MIN_STEP
			for step: Dictionary in groups[spawner["index"]]:
				var done := BombSpawnerProgram.resolve(step, open, arena.rng)
				resolved.append(done)
				longest = maxf(longest, done["time"])
				for side: String in done["sides"]:
					if done["type"] == "open" and side not in open:
						open.append(side)
					elif done["type"] == "close":
						open.erase(side)
			spawner["index"] = (spawner["index"] + 1) % groups.size()
			spawner["left"] += longest
			if spawner.get("rounds", false) and spawner["index"] == 0:
				spawner["paused"] = true  # (once round, till its channel comes on again)
			arena.report("spawner", { "cell": pos, "steps": resolved })
			_apply_steps(pos, resolved)


## Client: shows the host's spawner taking its steps ("spawner").
func apply_event(data: Dictionary) -> void:
	if _spawners.has(data["cell"]):
		_apply_steps(data["cell"], data["steps"])


## The spawner at `pos` takes these steps (BombSpawnerProgram.resolve):
## hatches open and close, it arms - and on the host, fires.
func _apply_steps(pos: Vector2i, steps: Array) -> void:
	var spawner: Dictionary = _spawners[pos]
	var node: BombSpawnerTile = spawner["node"]
	for step: Dictionary in steps:
		node.show_step(step)
		if step["type"] in ["open", "close"] and not (step["sides"] as Array).is_empty():
			Arena.play_sound_everywhere_in(arena, &"spawner_hatch")
		elif step["type"] == "arm" and _arm_changes(spawner, step):
			Arena.play_sound_everywhere_in(arena, &"spawner_arm")
		match step["type"]:
			"open":
				for side: String in step["sides"]:
					if side not in spawner["open"]:
						spawner["open"].append(side)
			"close":
				for side: String in step["sides"]:
					spawner["open"].erase(side)
			"arm":
				for side: String in step["sides"]:
					spawner["arms"][side] = { "action": step["action"], "choices": step.get("choices", {}),
						"tiles": step["tiles"], "tiles_max": step.get("tiles_max", step["tiles"]),
						"each": step.get("each", false) }
			"fire":
				if arena.authority:
					_fire(pos, step)


## The arm step changes how some hatch of the spawner is armed.
func _arm_changes(spawner: Dictionary, step: Dictionary) -> bool:
	for side: String in step["sides"]:
		var arm: Dictionary = spawner["arms"].get(side, { "action": "none" })
		if arm["action"] != step["action"] or arm.get("each", false) != step.get("each", false):
			return true
	return false


## Host: a bomb out of each hatch the fire step (resolved) fires out of, of
## the spawner at `pos`, onto the tile next to it - where a bomb could be
## put (not on a wall, crate, hole or another bomb; a player standing there
## gets it under them) - then kicked or thrown away from the spawner, as
## that hatch is armed (one that picks for every bomb picks now). Its fire
## range and fuse: the step's, else the spawner's.
func _fire(pos: Vector2i, step: Dictionary) -> void:
	var spawner: Dictionary = _spawners[pos]
	var fire_range: int = step.get("range", 0) if int(step.get("range", 0)) > 0 else spawner["range"]
	var fuse: float = step.get("fuse", 0.0) if float(step.get("fuse", 0.0)) > 0.0 else spawner["fuse"]
	for side: String in step["sides"]:
		var direction: Vector2i = BombSpawnerProgram.SIDE_DIRECTIONS[side]
		var cell := pos + direction
		if not arena.can_place_bomb(cell):
			continue
		if not arena.place_bomb(cell, fire_range, BOMB_COLOR, fuse):
			continue
		var arm: Dictionary = spawner["arms"].get(side, { "action": "none", "tiles": 0 })
		if arm.get("each", false):
			arm = BombSpawnerProgram.pick_arm(arm, arena.rng)
		var tiles: int = arm["tiles"]
		match arm["action"]:
			"kick":
				if arena.can_bomb_move_to(cell + direction):
					arena.kick_bomb(cell, direction, tiles if tiles > 0 else GameSettings.kick_distance)
			"throw":
				arena.throw_bomb(cell, direction, tiles)
