class_name SuddenDeath
extends Node2D
## Sudden death: once a round has gone on for GameSettings.sudden_death_time
## seconds, one of these starts - picked at random, weighted by the
## sudden_death_weight_* settings - and keeps getting worse until the round
## is decided:
## - BOMBS: bombs fall from the sky onto open tiles (SkyDrop). They land,
##   then go off after their own fuse (sky_bomb_fuse, sky_bomb_range). One
##   landing on a bomb goes off at once and sets that one off too.
## - MISSILES: the same, but missiles go off as they land (sky_missile_range).
##   Drops come more often (sky_bomb_speedup, sky_missile_speedup) and bigger
##   (sky_bomb_more_every, sky_missile_more_every) - bombs and missiles
##   each have their own settings (see _sky).
## - VOID: a bomb with a face (VoidBouncer) hops round the arena; every tile
##   it lands on falls into the void, faster and faster (void_interval,
##   void_speedup).
## - SNAIL: a snail (Snail) appears on the arena's edge, as far from
##   everyone as it can, and slides after the nearest player - over
##   anything - faster all the time (snail_speed, snail_acceleration). It
##   eats whoever it touches.
## - TAG: one player, picked at random, is free; everyone else is tagged. A
##   tagged player touching the free one passes their tag on (and is free
##   now - they can't be tagged back for tag_back_delay). After tag_time
##   everyone tagged dies. If the free player dies first, someone tagged is
##   picked to be free instead. (Killing everyone else first wins too.) If
##   anyone's still about after that (back on a spare life, say), it starts
##   over: the free player stays free, and the clock goes back to tag_time.
## - FOG: poison mist fills the arena a tile at a time (fog_interval),
##   roughly from the outside in - tiles nearer the edge, and next to the
##   fog, more likely next (fog_variability: how loosely). It takes over any
##   other mist.
## - LASER: a beam from the sky (LaserBeam) appears in the middle of the
##   arena (after a warning, laser_warning_time) and sweeps round, faster
##   and faster (laser_speed, laser_acceleration). Whoever it touches dies.
##   Another one comes every laser_spawn_interval (0: just the one).
##
## Ghosts (Player.BlessingType.GHOST) are safe from the snail and the
## lasers - but not from the end of tag.
##
## A child of the Arena. The host decides everything; on a client it only
## counts down for the HUD and shows what the host says (apply_event). Stops
## when the round is decided (Arena.finishing).

## Started: the Game shows it, and (online) tells the clients.
signal started(scenario: Scenario)

enum Scenario { BOMBS, MISSILES, VOID, SNAIL, TAG, FOG, LASER }

## The GameSettings weight for each scenario.
const SCENARIO_SETTINGS := {
	Scenario.BOMBS: "sudden_death_weight_bombs",
	Scenario.MISSILES: "sudden_death_weight_missiles",
	Scenario.VOID: "sudden_death_weight_void",
	Scenario.SNAIL: "sudden_death_weight_snail",
	Scenario.TAG: "sudden_death_weight_tag",
	Scenario.FOG: "sudden_death_weight_fog",
	Scenario.LASER: "sudden_death_weight_laser",
}
const TITLES := {
	Scenario.BOMBS: "Bombs from the sky!",
	Scenario.MISSILES: "Missile strike!",
	Scenario.VOID: "The arena is falling apart!",
	Scenario.SNAIL: "Here comes the snail!",
	Scenario.TAG: "Tag! Don't be it when time's up!",
	Scenario.FOG: "Deadly fog closes in!",
	Scenario.LASER: "Laser beams!",
}
## However fast it gets, never quicker than this (s).
const MIN_DROP_INTERVAL := 0.2
const MIN_HOP_TIME := 0.15
## The snail's and the lasers' top speed (tiles per second).
const MAX_SNAIL_SPEED := 12.0
const MAX_LASER_SPEED := 14.0

var arena: Arena
var authority := true
## Seconds of play left before it starts (it counts once the round is on).
var time_left := 0.0
## The scenario under way, or -1 before it starts.
var scenario := -1

var _counting := false
## The round was decided: nothing more happens.
var _stopped := false
var _drop_wait := 0.0
var _drop_interval := 0.0
var _per_drop := 1
var _more_wait := 0.0
## Cells a crosshair is on (nothing else is aimed there meanwhile).
var _targeted: Dictionary = {}
var _bouncer: VoidBouncer
var _hop_time := 0.0
var _snail: Snail
var _snail_speed := 0.0
var _tag: TagMarks
var _fog_wait := 0.0
var _lasers: Array[LaserBeam] = []
var _laser_wait := 0.0


func setup(owner_arena: Arena, is_authority: bool) -> void:
	arena = owner_arena
	authority = is_authority
	time_left = GameSettings.sudden_death_time


## True if this round has a sudden death at all (a time is set, and some
## scenario can happen).
static func is_enabled() -> bool:
	return GameSettings.sudden_death_time > 0.0 and pick(0.5) >= 0


## The round is on: the clock runs.
func start_clock() -> void:
	_counting = true


## A scenario, weighted by the settings (roll in 0..1); -1 if all are off.
static func pick(roll: float) -> int:
	var total := 0.0
	for each: Scenario in SCENARIO_SETTINGS:
		total += float(GameSettings.get(SCENARIO_SETTINGS[each]))
	if total <= 0.0:
		return -1
	var target := clampf(roll, 0.0, 0.9999) * total
	for each: Scenario in SCENARIO_SETTINGS:
		var weight := float(GameSettings.get(SCENARIO_SETTINGS[each]))
		target -= weight
		if target < 0.0 and weight > 0.0:
			return each
	var last_first: Array = SCENARIO_SETTINGS.keys()
	last_first.reverse()
	for each: Scenario in last_first:
		if float(GameSettings.get(SCENARIO_SETTINGS[each])) > 0.0:
			return each
	return -1


func _process(delta: float) -> void:
	if arena.finishing:
		if not _stopped:
			_stop()
		return
	if not _counting:
		return
	if scenario < 0:
		time_left = maxf(time_left - delta, 0.0)
		if time_left <= 0.0 and authority:
			var chosen := pick(arena.rng.randf())
			if chosen >= 0:
				begin(chosen)
		return
	if not authority:
		return  # clients show what the host sends
	match scenario:
		Scenario.BOMBS, Scenario.MISSILES:
			_update_drops(delta)
		Scenario.SNAIL:
			_update_snail(delta)
		Scenario.TAG:
			_update_tag()
		Scenario.FOG:
			_update_fog(delta)
		Scenario.LASER:
			_update_lasers(delta)


## Starts `chosen` (on a client: when the host says).
func begin(chosen: int) -> void:
	if scenario >= 0 or _stopped:
		return
	scenario = chosen
	time_left = 0.0
	Arena.play_sound_everywhere_in(arena, &"sudden_death")
	_drop_interval = _sky("interval")
	_drop_wait = 0.6  # a moment to read the banner
	_per_drop = _sky("count")
	_more_wait = _sky("more_every")
	_hop_time = GameSettings.void_interval
	if scenario == Scenario.VOID:
		_bouncer = VoidBouncer.new()
		add_child(_bouncer)
		if authority:
			_bouncer.landed.connect(_on_bouncer_landed)
			_hop_to_next(true)
	elif scenario == Scenario.TAG:
		_tag = TagMarks.new()
		_tag.arena = arena
		add_child(_tag)
		if authority:
			_tag_free(_pick_free(), GameSettings.tag_time, 0.0)
	elif authority and scenario == Scenario.SNAIL:
		_snail_speed = GameSettings.snail_speed
		_spawn_snail(_snail_start())
	elif authority and scenario == Scenario.LASER:
		_spawn_laser()
	_fog_wait = 0.6
	started.emit(scenario)


## The round is decided: crosshairs fade, the bouncer stays put.
func _stop() -> void:
	_stopped = true
	_counting = false
	for child in get_children():
		if child is SkyDrop:
			(child as SkyDrop).cancel()
		elif child is VoidBouncer or child is Snail or child is LaserBeam or child is TagMarks:
			GameClock.stop_processing(child)


## What the host tells clients about sudden death (see apply_event) - the
## Game passes them on.
const EVENTS: Array[String] = ["sudden_death", "sky_drop", "void_hop", "snail", "tag", "fog", "laser"]


## Online, on a client: what the host decided.
func apply_event(kind: String, data: Variant) -> void:
	match kind:
		"sudden_death":
			begin(int(data))
		"sky_drop":
			_show_drop(data["kind"], data["cell"], data["warning"])
		"void_hop":
			if _bouncer:
				_bouncer.hop(data["from"], data["to"], data["time"])
		"snail":
			_spawn_snail(data["at"])
		"tag":
			if _tag:
				_show_tag(data["free"], data["left"], data["safe"])
		"fog":
			arena.fill_mist(data["cell"], LevelData.Tile.POISON_MIST)
		"laser":
			_add_laser(data["at"], data["warning"])


## Host: where the things that move about are, and who's free in tag -
## for clients (see GameSync).
func snapshot() -> Dictionary:
	var lasers: Array = _lasers.map(func(beam: LaserBeam) -> Vector2: return beam.position)
	var tag: Array = [_tag.free_id, _tag.time_left, _tag.safe_left] if _tag else []
	return { "snail": _snail.position if _snail else Vector2.INF, "lasers": lasers, "tag": tag }


## Client: moves them to where the host says (and puts in any it missed -
## having just come back, say).
func apply_snapshot(data: Dictionary) -> void:
	if scenario < 0:
		return
	var snail_at: Vector2 = data.get("snail", Vector2.INF)
	if snail_at != Vector2.INF:
		if not _snail:
			_spawn_snail(snail_at)
		_snail.target_position = snail_at
	var lasers: Array = data.get("lasers", [])
	while _lasers.size() < lasers.size():
		_add_laser(lasers[_lasers.size()], 0.0)
	for i in lasers.size():
		_lasers[i].target_position = lasers[i]
	var tag: Array = data.get("tag", [])
	if _tag and not tag.is_empty():
		_show_tag(tag[0], tag[1], tag[2])


## The players still in - but not ghosts, if `ghosts` is false.
func _alive_players(ghosts := true) -> Array[Player]:
	var result: Array[Player] = []
	for player in arena.players:
		if is_instance_valid(player) and player.is_alive and (ghosts or not player.is_ghost()):
			result.append(player)
	return result


## Host: `player` is caught (by the snail, a laser, the end of tag) - unless
## the debug menu makes everyone invincible.
func _catch(player: Player, from: Vector2) -> void:
	if GameSettings.debug_invincible or player.is_invulnerable():
		return
	var away := player.position - from
	arena.kill_player(player, away.normalized() if away.length() > 0.1 else Vector2.ZERO)


# =============================================================================
# BOMBS AND MISSILES FROM THE SKY
# =============================================================================

## This scenario's own sky drop setting: the bombs' (sky_bomb_<what>) or
## the missiles' (sky_missile_<what>).
func _sky(what: String) -> Variant:
	return GameSettings.get("sky_%s_%s" % ["bomb" if scenario == Scenario.BOMBS else "missile", what])


func _update_drops(delta: float) -> void:
	var more_every: float = _sky("more_every")
	if more_every > 0.0:
		_more_wait -= delta
		if _more_wait <= 0.0:
			_more_wait += more_every
			_per_drop += 1
	_drop_wait -= delta
	if _drop_wait > 0.0:
		return
	_drop(_per_drop)
	_drop_interval = maxf(_drop_interval * (1.0 - float(_sky("speedup")) / 100.0), MIN_DROP_INTERVAL)
	_drop_wait += _drop_interval


## Aims `count` drops at open tiles (where players stand too) not already
## aimed at.
func _drop(count: int) -> void:
	var open: Array[Vector2i] = []
	for x in arena.width:
		for y in arena.height:
			var cell := Vector2i(x, y)
			if arena.is_sky_target(cell) and not _targeted.has(cell):
				open.append(cell)
	var kind := SkyDrop.Kind.BOMB if scenario == Scenario.BOMBS else SkyDrop.Kind.MISSILE
	for i in mini(count, open.size()):
		var cell: Vector2i = open.pop_at(arena.rng.randi_range(0, open.size() - 1))
		var warning: float = _sky("warning_time")
		var data := { "kind": kind, "cell": cell, "warning": warning }
		arena.report("sky_drop", data)
		var drop := _show_drop(kind, cell, warning)
		drop.landed.connect(_on_drop_landed)


func _show_drop(kind: int, cell: Vector2i, warning: float) -> SkyDrop:
	var drop := SkyDrop.new()
	drop.setup(kind as SkyDrop.Kind, cell, warning)
	add_child(drop)
	_targeted[cell] = true
	drop.tree_exiting.connect(func() -> void: _targeted.erase(cell))
	return drop


## Host: it landed - a bomb lies there (or goes off on a bomb), a missile
## goes off.
func _on_drop_landed(drop: SkyDrop) -> void:
	if arena.finishing:
		return
	if drop.kind == SkyDrop.Kind.BOMB:
		arena.land_sky_bomb(drop.cell, GameSettings.sky_bomb_fuse, GameSettings.sky_bomb_range)
	else:
		arena.explode_at(drop.cell, GameSettings.sky_missile_range)


# =============================================================================
# THE VOID
# =============================================================================

## Host: the bouncer landed - that tile falls away; on to the next.
func _on_bouncer_landed(cell: Vector2i) -> void:
	if arena.finishing:
		return
	arena.make_void(cell)
	_hop_time = maxf(_hop_time * (1.0 - GameSettings.void_speedup / 100.0), MIN_HOP_TIME)
	_hop_to_next(false)


## Host: picks the next tile - any that can still fall away, at random -
## and hops. With GameSettings.void_hop_distance set, only as far as that
## (counted straight across, in tiles) - unless no tile that near is left,
## then anywhere. The first hop, from the sky, goes anywhere.
func _hop_to_next(from_sky: bool) -> void:
	var here := _bouncer.cell
	var choices: Array[Vector2i] = []
	var near: Array[Vector2i] = []
	var reach := float(GameSettings.void_hop_distance)
	for x in arena.width:
		for y in arena.height:
			var cell := Vector2i(x, y)
			if arena.can_become_void(cell) and cell != here:
				choices.append(cell)
				if not from_sky and reach > 0.0 and Vector2(cell - here).length() <= reach + 0.001:
					near.append(cell)
	if not near.is_empty():
		choices = near
	if choices.is_empty():
		_bouncer.leave()  # nothing left to break
		return
	var target: Vector2i = choices[arena.rng.randi_range(0, choices.size() - 1)]
	var from := Vector2i(-1, -1) if from_sky else here
	var time := 0.8 if from_sky else _hop_time
	arena.report("void_hop", { "from": from, "to": target, "time": time })
	_bouncer.hop(from, target, time)


# =============================================================================
# THE SNAIL
# =============================================================================

## Host: where the snail turns up - on the arena's edge, as far from the
## nearest player as it can.
func _snail_start() -> Vector2:
	var best := Vector2.ZERO
	var best_distance := -1.0
	for x in arena.width:
		for y in arena.height:
			if x > 0 and y > 0 and x < arena.width - 1 and y < arena.height - 1:
				continue
			var at := Grid.grid_to_world(Vector2i(x, y))
			var nearest := INF
			for player in _alive_players():
				nearest = minf(nearest, at.distance_to(player.position))
			if nearest > best_distance:
				best_distance = nearest
				best = at
	return best


func _spawn_snail(at: Vector2) -> void:
	if _snail:
		return
	_snail = Snail.new()
	_snail.position = at
	add_child(_snail)
	Arena.play_sound_in(arena, &"snail_appear")
	arena.report("snail", { "at": at })


## Host: it slides after the nearest player (not a ghost), faster all the
## time, and eats whoever it touches.
func _update_snail(delta: float) -> void:
	if not _snail:
		return
	_snail_speed = minf(_snail_speed + GameSettings.snail_acceleration * delta, MAX_SNAIL_SPEED)
	# The nearest of the players (not ghosts) and decoys - it can't tell.
	var targets: Array[Node2D] = []
	targets.append_array(_alive_players(false))
	targets.append_array(arena.gadgets.decoys())
	var nearest: Node2D = null
	for target in targets:
		if nearest == null or _snail.position.distance_to(target.position) < _snail.position.distance_to(nearest.position):
			nearest = target
	if nearest == null:
		return
	_snail.crawl_toward(nearest.position, _snail_speed * Grid.TILE_SIZE * delta)
	var reach := Snail.REACH + GameSettings.player_hitbox_size * 0.5
	for decoy in arena.gadgets.decoys():
		if _snail.position.distance_to(decoy.position) < reach:
			arena.gadgets.pop_decoy(decoy)
	for player in _alive_players(false):
		if _snail.position.distance_to(player.position) < reach:
			Arena.play_sound_in(arena, &"snail_eat")
			_catch(player, _snail.position)


# =============================================================================
# TAG
# =============================================================================

## Host: someone to be free - at random.
func _pick_free() -> int:
	var alive := _alive_players()
	if alive.is_empty():
		return 0
	return alive[arena.rng.randi_range(0, alive.size() - 1)].get_player_id()


## Host: `free_id` is the one not tagged now (with `left` seconds to go,
## and `safe` seconds before they can be tagged back) - clients hear it too.
func _tag_free(free_id: int, left: float, safe: float) -> void:
	_show_tag(free_id, left, safe)
	arena.report("tag", { "free": free_id, "left": left, "safe": safe })


func _show_tag(free_id: int, left: float, safe: float) -> void:
	if free_id != _tag.free_id and _tag.free_id != 0:
		Arena.play_sound_everywhere_in(arena, &"tag_switch")
	_tag.free_id = free_id
	_tag.time_left = left
	_tag.safe_left = safe


## Host: tagged players touching the free one pass their tag on; the free
## one dying frees someone else; time up, everyone tagged is out - and if
## the round goes on (spare lives), so does tag, from the top.
func _update_tag() -> void:
	var free := arena.get_player_by_id(_tag.free_id)
	if not free or not free.is_alive:
		var next := _pick_free()
		if next != 0:
			_tag_free(next, _tag.time_left, GameSettings.tag_back_delay)
		return
	if _tag.time_left <= 0.0:
		Arena.play_sound_in(arena, &"tag_end")
		for player in _alive_players():
			if player != free:
				_catch(player, free.position)
		_tag_free(free.get_player_id(), GameSettings.tag_time, 0.0)
		return
	if _tag.safe_left > 0.0:
		return
	for player in _alive_players():
		if player != free and player.position.distance_to(free.position) < GameSettings.player_hitbox_size:
			_tag_free(player.get_player_id(), _tag.time_left, GameSettings.tag_back_delay)
			return


# =============================================================================
# THE DEADLY FOG
# =============================================================================

func _update_fog(delta: float) -> void:
	_fog_wait -= delta
	while _fog_wait <= 0.0:
		_fog_wait += maxf(GameSettings.fog_interval, 0.02)
		var cell := pick_fog_cell(arena, arena.rng.randf())
		if cell == Arena.NO_EXIT:
			return
		arena.fill_mist(cell, LevelData.Tile.POISON_MIST)
		arena.report("fog", { "cell": cell })


## The next tile the fog takes (`roll` in 0..1), NO_EXIT once it has them
## all: any tile but walls and holes not poisoned yet - weighted towards the
## ones nearest the arena's edge (how strongly: GameSettings.fog_variability)
## and the ones next to the fog already.
static func pick_fog_cell(on: Arena, roll: float) -> Vector2i:
	var cells: Array[Vector2i] = []
	var depths: Array[int] = []
	var shallowest := 1 << 30
	for x in on.width:
		for y in on.height:
			var cell := Vector2i(x, y)
			if on.get_cell_type(cell) == Arena.CellType.HARD_BLOCK or on.is_hole(cell) \
					or on.get_mist(cell) == LevelData.Tile.POISON_MIST:
				continue
			var depth := mini(mini(x, y), mini(on.width - 1 - x, on.height - 1 - y))
			cells.append(cell)
			depths.append(depth)
			shallowest = mini(shallowest, depth)
	if cells.is_empty():
		return Arena.NO_EXIT
	# How far in past the outermost free tiles it still reaches, roughly (in
	# tiles; 0: never - ring by ring).
	var spread := GameSettings.fog_variability / 100.0 * 3.0
	var weights: Array[float] = []
	var total := 0.0
	for i in cells.size():
		var fogged := 0
		for side in Grid.DIRECTIONS:
			if on.get_mist(cells[i] + side) == LevelData.Tile.POISON_MIST:
				fogged += 1
		var further := depths[i] - shallowest
		var weight := (exp(-further / spread) if spread > 0.0 else (1.0 if further == 0 else 0.0)) \
			* (1.0 + 1.5 * fogged)
		weights.append(weight)
		total += weight
	var target := clampf(roll, 0.0, 0.9999) * total
	for i in cells.size():
		target -= weights[i]
		if target < 0.0:
			return cells[i]
	return cells[-1]


# =============================================================================
# LASER BEAMS
# =============================================================================

## Host: a new beam in the middle of the arena (it warns first).
func _spawn_laser() -> void:
	var middle := Grid.grid_size_to_world(arena.width, arena.height) * 0.5
	var beam := _add_laser(middle, GameSettings.laser_warning_time)
	beam.speed = GameSettings.laser_speed * Grid.TILE_SIZE
	beam.heading = Vector2.RIGHT.rotated(arena.rng.randf() * TAU)
	Arena.play_sound_in(arena, &"laser_charge")
	arena.report("laser", { "at": middle, "warning": GameSettings.laser_warning_time })
	_laser_wait = GameSettings.laser_spawn_interval


func _add_laser(at: Vector2, warning: float) -> LaserBeam:
	var beam := LaserBeam.new()
	beam.setup(at, warning)
	add_child(beam)
	_lasers.append(beam)
	return beam


## Host: every beam sweeps on - faster, turning now this way, now that,
## bouncing off the arena's edge - and burns whoever it touches. Another
## comes every laser_spawn_interval.
func _update_lasers(delta: float) -> void:
	if GameSettings.laser_spawn_interval > 0.0:
		_laser_wait -= delta
		if _laser_wait <= 0.0:
			_spawn_laser()
	var bounds := Rect2(Vector2.ONE * Grid.TILE_SIZE * 0.5,
		Grid.grid_size_to_world(arena.width, arena.height) - Vector2.ONE * Grid.TILE_SIZE)
	var reach := LaserBeam.REACH + GameSettings.player_hitbox_size * 0.5
	for beam in _lasers:
		if not beam.is_on():
			continue
		beam.speed = minf(beam.speed + GameSettings.laser_acceleration * Grid.TILE_SIZE * delta,
			MAX_LASER_SPEED * Grid.TILE_SIZE)
		beam.turn_wait -= delta
		if beam.turn_wait <= 0.0:
			beam.turn_wait = arena.rng.randf_range(0.4, 1.4)
			beam.turn_rate = arena.rng.randf_range(-2.0, 2.0)
		beam.heading = beam.heading.rotated(beam.turn_rate * delta)
		var next := beam.position + beam.heading * beam.speed * delta
		if next.x < bounds.position.x or next.x > bounds.end.x:
			beam.heading.x = -beam.heading.x
		if next.y < bounds.position.y or next.y > bounds.end.y:
			beam.heading.y = -beam.heading.y
		beam.position = (beam.position + beam.heading * beam.speed * delta).clamp(bounds.position, bounds.end)
		for player in _alive_players(false):
			if beam.position.distance_to(player.position) < reach:
				_catch(player, beam.position)
		for decoy in arena.gadgets.decoys():
			if beam.position.distance_to(decoy.position) < reach:
				arena.gadgets.pop_decoy(decoy)
