class_name Bridges
extends RefCounted
## Bridges over the void (LevelData.Tile.BRITTLE_BRIDGE / TIMED_BRIDGE):
## floor while one is up, a hole while it's gone (Arena.set_hole). Its
## timing is its own (config "custom") or the match's
## (GameSettings.brittle_bridge_*, timed_bridge_*). The host runs the clocks
## (update) and tells clients ("bridge_crack", "bridge" - see apply_event).
## Whoever is on one when it goes has GameSettings.void_escape_time to get
## off it, as on any tile falling away; bombs on it drop in, pickups are
## lost. Part of the Arena: its tile nodes are the arena's children.

var arena: Arena
## The round is on: bridges' clocks run (see start).
var running := false
## Each bridge: cell -> { kind, up, left, cracking, style, node, ... }.
var _bridges: Dictionary = {}
## Brittle bridges made void for good: cell -> their style (the bridges
## next to them still show their edges broken off there - see link).
var _ruins: Dictionary = {}
## Timed bridges' groups: cell -> the group's cells (see _group_timed).
var _timed_groups: Dictionary = {}


func _init(owner: Arena) -> void:
	arena = owner


## A bridge from the level at `pos`.
func place(pos: Vector2i, tile: int, config: Dictionary) -> void:
	config = LevelData.default_config(tile).merged(config, true)
	var custom: bool = config["custom"]
	var bridge := { "kind": tile, "up": true, "left": -1.0, "cracking": false, "style": config["style"] }
	if tile == LevelData.Tile.BRITTLE_BRIDGE:
		bridge["delay"] = float(config["delay"]) if custom else GameSettings.brittle_bridge_delay
		bridge["regrows"] = bool(config["regrows"]) if custom else GameSettings.brittle_bridge_regrows
		bridge["regrow_time"] = float(config["regrow_time"]) if custom else GameSettings.brittle_bridge_regrow_time
	else:
		var up := maxf(float(config["up_time"]) if custom else GameSettings.timed_bridge_up_time, LevelData.MIN_BRIDGE_PHASE)
		var down := maxf(float(config["down_time"]) if custom else GameSettings.timed_bridge_down_time, LevelData.MIN_BRIDGE_PHASE)
		bridge["up_time"] = up
		bridge["down_time"] = down
		bridge["sideways"] = not bool(config["vertical"])
		# "offset" seconds into its cycle (up, then down) when the round starts.
		var phase := fmod(float(config["offset"]), up + down)
		bridge["phase"] = phase
		bridge["up"] = phase < up
		bridge["left"] = up - phase if phase < up else up + down - phase
	var node := BridgeTile.new()
	node.setup(tile, pos, config["style"])
	bridge["style"] = node.style
	node.position = Grid.grid_to_world_corner(pos)
	arena.add_child(node)
	node.set_state(bridge["up"], bridge["left"])
	bridge["node"] = node
	_bridges[pos] = bridge
	arena.grid[pos.x][pos.y] = Arena.CellType.EMPTY if bridge["up"] else Arena.CellType.HOLE
	if not bridge["up"]:
		arena.set_hole(pos, true)


## A bridge is at `pos` (up or gone).
func has(pos: Vector2i) -> bool:
	return _bridges.has(pos)


## The bridge at `pos` is up (there to walk on); false if gone or none there.
func is_up(pos: Vector2i) -> bool:
	return _bridges.has(pos) and _bridges[pos]["up"]


## The bridge's tile node at `pos` (null: none there).
func tile_at(pos: Vector2i) -> BridgeTile:
	return _bridges[pos]["node"] if _bridges.has(pos) else null


## The bridge at `pos` goes for good (the tile falls away into the void): a
## brittle one leaves its ruin for the bridges next to it.
func remove(pos: Vector2i) -> void:
	if not _bridges.has(pos):
		return
	var bridge: Dictionary = _bridges[pos]
	if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE:
		_ruins[pos] = bridge["style"]
	_bridges.erase(pos)
	arena.set_hole(pos, false)
	if is_instance_valid(bridge["node"]):
		(bridge["node"] as Node).queue_free()
	link()


## Tells every bridge which way it goes over the void and where the void is
## round it (`is_pit`: void under a cell - see Arena._is_pit), then which
## bridges next to it it joins up with (link).
func connect_tiles(is_pit: Callable) -> void:
	for pos: Vector2i in _bridges:
		if not _bridges[pos].has("sideways"):  # (a timed one is set going one way)
			_bridges[pos]["sideways"] = _crosses_sideways(pos)
	for pos: Vector2i in _bridges:
		(_bridges[pos]["node"] as BridgeTile).set_neighbors(TileConnections.mask_for(pos, is_pit),
			_bridges[pos]["sideways"])
	link()


## Which way a brittle bridge goes over the void (its look doesn't turn -
## this is a guess, for TileConnections only): left-right when the void is
## above or below it (and not at its sides), else along the bridges next
## to it. A timed bridge is set going one way (config "vertical").
func _crosses_sideways(pos: Vector2i) -> bool:
	var void_n_s := _is_plain_void(pos + Vector2i.UP) or _is_plain_void(pos + Vector2i.DOWN)
	var void_e_w := _is_plain_void(pos + Vector2i.LEFT) or _is_plain_void(pos + Vector2i.RIGHT)
	if void_n_s != void_e_w:
		return void_n_s
	var bridge_n_s := _bridges.has(pos + Vector2i.UP) or _bridges.has(pos + Vector2i.DOWN)
	var bridge_e_w := _bridges.has(pos + Vector2i.LEFT) or _bridges.has(pos + Vector2i.RIGHT)
	return not (bridge_n_s and not bridge_e_w)


## Tells the bridges at and around `around` (all of them: none given) which
## bridges next to them they join up with (BridgeTile.set_links): brittle
## ones of the same style (not hover pads) - up now, or fallen, there the
## edge is broken off - and timed ones of the same style going in step.
func link(around = null) -> void:
	var cells: Array = _bridges.keys()
	if around != null:
		cells = []
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var cell: Vector2i = around + Vector2i(dx, dy)
				if _bridges.has(cell):
					cells.append(cell)
	if around == null:
		_group_timed()
	for pos: Vector2i in cells:
		var kin := TileConnections.mask_for(pos, func(cell: Vector2i) -> bool: return joins(pos, cell))
		var links := TileConnections.mask_for(pos, func(cell: Vector2i) -> bool:
			return joins(pos, cell) and _bridges.has(cell) and _bridges[cell]["up"])
		(_bridges[pos]["node"] as BridgeTile).set_links(links, kin)


## Sorts the timed bridges into groups that come and go as one - always
## rectangles - and tells each its group. Bridges go in step with each
## other when they're of the same style, timing and way over
## (_in_step). Across the way over they join in a line; along it, the
## next line joins on only if it spans just the same (a wider or narrower
## one is a bridge of its own).
func _group_timed() -> void:
	_timed_groups.clear()
	# Each bridge's line across the way over: [first, last] along that axis.
	var lines := {}
	for pos: Vector2i in _bridges:
		if _bridges[pos]["kind"] != LevelData.Tile.TIMED_BRIDGE:
			continue
		var across := Vector2i.DOWN if _bridges[pos]["sideways"] else Vector2i.RIGHT
		var first := pos
		while _in_step(first, first - across):
			first -= across
		var last := pos
		while _in_step(last, last + across):
			last += across
		lines[pos] = [first, last]
	for start: Vector2i in lines:
		if _timed_groups.has(start):
			continue
		var along := Vector2i.RIGHT if _bridges[start]["sideways"] else Vector2i.DOWN
		var line: Array = lines[start]
		var first: Vector2i = line[0]
		var last: Vector2i = line[1]
		# The lines on along that span the same (moved along, start to end).
		var from := first
		while _in_step(from, from - along) and _same_span(lines, from, from - along):
			from -= along
		var to := first
		while _in_step(to, to + along) and _same_span(lines, to, to + along):
			to += along
		var box := Rect2i(from, Vector2i.ONE).expand(to + (last - first) + Vector2i.ONE)
		for x in range(box.position.x, box.end.x):
			for y in range(box.position.y, box.end.y):
				_timed_groups[Vector2i(x, y)] = box
	for pos: Vector2i in _timed_groups:
		(_bridges[pos]["node"] as BridgeTile).set_group(_timed_groups[pos])


## The lines across the way over through `a` and `b` span just the same.
func _same_span(lines: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var at: Array = lines[a]
	var next: Array = lines[b]
	return at[0] - a == next[0] - b and at[1] - a == next[1] - b


## Timed bridges at `a` and `b` (both there) go in step: the same style,
## timing and way over - and wired alike.
func _in_step(a: Vector2i, b: Vector2i) -> bool:
	if not _bridges.has(a) or not _bridges.has(b):
		return false
	var bridge: Dictionary = _bridges[a]
	var other: Dictionary = _bridges[b]
	return bridge["kind"] == LevelData.Tile.TIMED_BRIDGE and other["kind"] == LevelData.Tile.TIMED_BRIDGE \
		and bridge["style"] == other["style"] and bridge["sideways"] == other["sideways"] \
		and is_equal_approx(bridge["up_time"], other["up_time"]) and is_equal_approx(bridge["down_time"], other["down_time"]) \
		and is_equal_approx(bridge["phase"], other["phase"]) \
		and arena.wiring.signature(a) == arena.wiring.signature(b)


## The bridge at `pos` joins up with the one (or the brittle one's ruin) at `cell`.
func joins(pos: Vector2i, cell: Vector2i) -> bool:
	var bridge: Dictionary = _bridges[pos]
	if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE:
		if bridge["style"] == "hover":
			return false
		if _ruins.has(cell):
			return _ruins[cell] == bridge["style"]
	if not _bridges.has(cell):
		return false
	var other: Dictionary = _bridges[cell]
	if other["kind"] != bridge["kind"] or other["style"] != bridge["style"]:
		return false
	if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE:
		return true
	return _timed_groups.has(pos) and _timed_groups.get(cell) == _timed_groups[pos]


## Void there that isn't a bridge (gone just now).
func _is_plain_void(pos: Vector2i) -> bool:
	return arena.is_hole(pos) and not _bridges.has(pos)


## The round is on: bridges' clocks start (every machine - clients' only
## for the looks).
func start() -> void:
	running = true
	for bridge: Dictionary in _bridges.values():
		(bridge["node"] as BridgeTile).run()


## Host: runs the bridges' clocks. A brittle bridge someone (not a ghost,
## not up in the air) stands on starts to give way; one cracking or gone
## counts down to falling or growing back; a timed one to its next change.
func update(delta: float) -> void:
	if not running or _bridges.is_empty():
		return
	for pos: Vector2i in _bridges.keys():
		var bridge: Dictionary = _bridges[pos]
		if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE and bridge["up"] and not bridge["cracking"] \
				and arena.has_grounded_player_at(pos):
			arena.report("bridge_crack", { "cell": pos, "time": bridge["delay"] })
			crack(pos, bridge["delay"])
		if bridge["left"] < 0.0 or bridge.get("paused", false):
			continue
		bridge["left"] -= delta
		if bridge["left"] > 0.0:
			continue
		var over: float = -bridge["left"]  # (into the next phase already)
		if bridge["kind"] == LevelData.Tile.TIMED_BRIDGE:
			if bridge["up"]:
				_set_up(pos, false, maxf(bridge["down_time"] - over, 0.01))
			else:
				_set_up(pos, true, maxf(bridge["up_time"] - over, 0.01))
		elif bridge["up"]:
			_set_up(pos, false, bridge["regrow_time"] if bridge["regrows"] else -1.0)
		else:
			_set_up(pos, true, -1.0)


## Host: the bridge at `pos` goes (up false) or comes back, changing again
## in `left` seconds (-1: not by itself). Tells clients.
func _set_up(pos: Vector2i, up: bool, left: float) -> void:
	arena.report("bridge", { "cell": pos, "up": up, "time": left })
	if up:
		raise(pos, left)
	else:
		drop(pos, left)


## A brittle bridge starts to give way: it goes in `time` seconds.
func crack(pos: Vector2i, time: float) -> void:
	var bridge: Dictionary = _bridges[pos]
	bridge["cracking"] = true
	bridge["left"] = time
	(bridge["node"] as BridgeTile).crack(time)
	Arena.play_sound_everywhere_in(arena, &"bridge_creak")


## The bridge at `pos` falls away into the void: a hole now - back in
## `back_in` seconds (-1: never). On the host, bombs on it drop in and
## whoever stands there has a moment to step off (see Arena.send_into_void).
func drop(pos: Vector2i, back_in: float) -> void:
	var bridge: Dictionary = _bridges[pos]
	bridge["up"] = false
	bridge["cracking"] = false
	bridge["left"] = back_in
	(bridge["node"] as BridgeTile).collapse(back_in)
	link(pos)
	Arena.play_sound_everywhere_in(arena, &"void_crumble" if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE else &"bridge_phase_out")
	arena.lose_powerup(pos)
	arena.clear_stains(pos)
	arena.set_hole(pos, true)
	if arena.get_cell_type(pos) != Arena.CellType.BOMB:
		arena.grid[pos.x][pos.y] = Arena.CellType.HOLE
	if arena.authority:
		arena.send_into_void(pos)


## The bridge at `pos` is back - going again in `left` seconds (-1: not by
## itself).
func raise(pos: Vector2i, left: float) -> void:
	var bridge: Dictionary = _bridges[pos]
	bridge["up"] = true
	bridge["cracking"] = false
	bridge["left"] = left
	(bridge["node"] as BridgeTile).restore(left)
	link(pos)
	Arena.play_sound_everywhere_in(arena, &"bridge_phase_in" if bridge["kind"] == LevelData.Tile.TIMED_BRIDGE else &"bomb_land")
	arena.set_hole(pos, false)
	if arena.get_cell_type(pos) == Arena.CellType.HOLE:
		arena.grid[pos.x][pos.y] = Arena.CellType.EMPTY


## A timed bridge wired to a channel (see Wiring) as the channel is now
## (`active`): with wire mode "cycle" its clock runs only while active;
## "up" / "down", it's up (down) while active and the other way while not -
## `at_once` as the round is built (nothing told), else the host changes it.
func wire(pos: Vector2i, mode: String, active: bool, at_once: bool) -> void:
	if not _bridges.has(pos):
		return
	var bridge: Dictionary = _bridges[pos]
	if mode == "cycle":
		bridge["paused"] = not active
		return
	var up := active if mode == "up" else not active
	if at_once:
		bridge["up"] = up
		bridge["left"] = -1.0
		(bridge["node"] as BridgeTile).set_state(up, -1.0)
		arena.grid[pos.x][pos.y] = Arena.CellType.EMPTY if up else Arena.CellType.HOLE
		arena.set_hole(pos, not up)
	elif arena.authority and bridge["up"] != up:
		_set_up(pos, up, -1.0)


## Client: shows what the host's bridges did ("bridge_crack", "bridge").
func apply_event(kind: String, data: Dictionary) -> void:
	var pos: Vector2i = data["cell"]
	if not _bridges.has(pos):
		return
	match kind:
		"bridge_crack":
			crack(pos, data["time"])
		"bridge":
			if data["up"]:
				raise(pos, data["time"])
			else:
				drop(pos, data["time"])
