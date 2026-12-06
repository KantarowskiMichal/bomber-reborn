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
##   Drops come more often (sky_drop_speedup) and bigger (sky_drop_more_every).
## - VOID: a bomb with a face (VoidBouncer) hops round the arena; every tile
##   it lands on falls into the void, faster and faster (void_interval,
##   void_speedup).
##
## A child of the Arena. The host decides everything; on a client it only
## counts down for the HUD and shows what the host says (apply_event). Stops
## when the round is decided (Arena.finishing).

## Started: the Game shows it, and (online) tells the clients.
signal started(scenario: Scenario)

enum Scenario { BOMBS, MISSILES, VOID }

## The GameSettings weight for each scenario.
const SCENARIO_SETTINGS := {
	Scenario.BOMBS: "sudden_death_weight_bombs",
	Scenario.MISSILES: "sudden_death_weight_missiles",
	Scenario.VOID: "sudden_death_weight_void",
}
const TITLES := {
	Scenario.BOMBS: "Bombs from the sky!",
	Scenario.MISSILES: "Missile strike!",
	Scenario.VOID: "The arena is falling apart!",
}
## However fast it gets, never quicker than this (s).
const MIN_DROP_INTERVAL := 0.2
const MIN_HOP_TIME := 0.15
## Hops go to a tile at most this far away, if there is one.
const HOP_REACH := 4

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
	for each: Scenario in [Scenario.VOID, Scenario.MISSILES, Scenario.BOMBS]:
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


## Starts `chosen` (on a client: when the host says).
func begin(chosen: int) -> void:
	if scenario >= 0 or _stopped:
		return
	scenario = chosen
	time_left = 0.0
	Audio.play(&"sudden_death")
	_drop_interval = GameSettings.sky_drop_interval
	_drop_wait = 0.6  # a moment to read the banner
	_per_drop = GameSettings.sky_drop_count
	_more_wait = GameSettings.sky_drop_more_every
	_hop_time = GameSettings.void_interval
	if scenario == Scenario.VOID:
		_bouncer = VoidBouncer.new()
		add_child(_bouncer)
		if authority:
			_bouncer.landed.connect(_on_bouncer_landed)
			_hop_to_next(true)
	started.emit(scenario)


## The round is decided: crosshairs fade, the bouncer stays put.
func _stop() -> void:
	_stopped = true
	_counting = false
	for child in get_children():
		if child is SkyDrop:
			(child as SkyDrop).cancel()
		elif child is VoidBouncer:
			child.set_process(false)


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


# =============================================================================
# BOMBS AND MISSILES FROM THE SKY
# =============================================================================

func _update_drops(delta: float) -> void:
	if GameSettings.sky_drop_more_every > 0.0:
		_more_wait -= delta
		if _more_wait <= 0.0:
			_more_wait += GameSettings.sky_drop_more_every
			_per_drop += 1
	_drop_wait -= delta
	if _drop_wait > 0.0:
		return
	_drop(_per_drop)
	_drop_interval = maxf(_drop_interval * (1.0 - GameSettings.sky_drop_speedup / 100.0), MIN_DROP_INTERVAL)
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
		var data := { "kind": kind, "cell": cell, "warning": GameSettings.sky_warning_time }
		arena.report("sky_drop", data)
		var drop := _show_drop(kind, cell, GameSettings.sky_warning_time)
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


## Host: picks the next tile - one not far off if there is one - and hops.
func _hop_to_next(from_sky: bool) -> void:
	var here := _bouncer.cell
	var near: Array[Vector2i] = []
	var anywhere: Array[Vector2i] = []
	for x in arena.width:
		for y in arena.height:
			var cell := Vector2i(x, y)
			if not arena.can_become_void(cell) or cell == here:
				continue
			anywhere.append(cell)
			if here.x >= 0 and absi(cell.x - here.x) + absi(cell.y - here.y) <= HOP_REACH:
				near.append(cell)
	var choices := near if not near.is_empty() else anywhere
	if choices.is_empty():
		_bouncer.leave()  # nothing left to break
		return
	var target: Vector2i = choices[arena.rng.randi_range(0, choices.size() - 1)]
	var from := Vector2i(-1, -1) if from_sky else here
	var time := 0.8 if from_sky else _hop_time
	arena.report("void_hop", { "from": from, "to": target, "time": time })
	_bouncer.hop(from, target, time)
