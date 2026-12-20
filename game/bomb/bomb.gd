class_name Bomb
extends Area2D
## A bomb: explodes when its fuse runs out, can be kicked (slides) or thrown (flies).
##
## The bomb only knows its own movement; the Arena owns the grid and is told
## about every step through the `moved` signal.
## Chain reactions: an Explosion touching a bomb calls trigger_explosion().
##
## Visuals (all in `_process`, none affect gameplay):
## - a ring in the owner's color,
## - the fuse: the spark burns down the fuse and the bomb pulses faster and
##   flashes red as it nears the end (GameSettings.bomb_fuse_animation),
## - throws: seen from above, the bomb rises along an arc - getting bigger
##   and spinning - while its glow stays on the ground as a shadow; bouncing
##   off another bomb is a small hop, landing a little squash.

## Emitted when the bomb explodes (fuse expired or chain reaction).
signal exploded(grid_pos: Vector2i, explosion_range: int)

## Emitted every time a kicked or thrown bomb enters a new tile.
signal moved(old_pos: Vector2i, new_pos: Vector2i)

const LOG_TAG := "Bomb"
## Steady pulse (fuse animation off): extra size at the peak, and beats/second.
const PULSE_AMOUNT := 0.12
const PULSE_RATE := 2.2
## Fuse animation: beats/second at the start and right before exploding.
const FUSE_PULSE_RATE_START := 1.2
const FUSE_PULSE_RATE_END := 8.0
## Tint at the peak of a warning flash. Values above 1 brighten the dark
## bomb art (a plain red tint would only darken it).
const FUSE_WARNING_COLOR := Color(3.2, 0.7, 0.6)
## Throw arc: peak height in pixels, extra size at the peak, spin speed.
const THROW_ARC_HEIGHT := 30.0
const THROW_EXTRA_SCALE := 0.35
## Launcher lobs: how high (px, plus a little per px travelled), how long
## (s, plus per px travelled), the moment in the hole before it shoots out,
## and drawn over everything while high up.
const LOB_HEIGHT := 190.0
const LOB_HEIGHT_PER_PX := 0.25
const LOB_TIME := 0.55
const LOB_TIME_PER_PX := 0.0016
const LOB_WIND_UP := 0.15
const LOB_Z := 20
const NORMAL_Z := 5
const THROW_SPIN_SPEED := 7.0
## Height of the small hop when bouncing off another bomb.
const BOUNCE_HEIGHT := 12.0
## Time stopped for it: the body's tint.
const TIME_STOP_TINT := Color(0.6, 0.85, 1.25)
## A superbomb: its body's tint, and its glow.
const SUPER_TINT := Color(1.25, 0.75, 1.5)
const SUPER_GLOW := Color(0.85, 0.3, 1.0)
## A remote bomb's steel, and a void bomb's darkness.
const REMOTE_TINT := Color(0.62, 0.72, 0.88)
const VOID_TINT := Color(0.32, 0.18, 0.45)
const VOID_GLOW := Color(0.6, 0.25, 1.0)
const RING_WIDTH := 3.5
## The fuse in the bomb's art (bomb.svg), relative to the bomb's center:
## a cubic curve from the cap to the tip where the spark starts.
const _FUSE_CURVE: Array[Vector2] = [Vector2(4, -16), Vector2(6, -22), Vector2(10, -24), Vector2(15, -23)]

## Seconds until the bomb explodes.
var fuse_time: float = GameSettings.bomb_fuse_time
## How many tiles the explosion spreads in each direction.
var explosion_range := 2
var grid_pos := Vector2i.ZERO
## Its id within the round, so machines can talk about the same bomb.
var net_id := 0
## The player who placed it (Player.player_id); 0 = nobody's (from the sky).
var owner_id := 0
## Placed by a player blessed with piercing fire (its fire goes through
## crates) or luck (crates it breaks always drop a power-up) - see Arena.
var pierce := false
var lucky := false
## Placed by a player blessed with superbombs: its fire destroys whatever it
## reaches but the void (see Arena._obliterate). It glows violet.
var super_bomb := false
## A remote bomb (the item): no fuse burns - it goes off when its owner
## says (or fire reaches it). Steel-cased, with a blinking light panel and
## an antenna.
var remote := false
## A void bomb (the item): it doesn't burn - when it goes off, the 3 x 3
## tiles round it fall into the void (see Arena). Dark, a vortex swirling
## in it.
var void_bomb := false
## Placed with max fire (a big boom) or a mega bomb (the item: a massive one).
var big := false
var mega := false
## Online, on a client, false: the host decides when it goes off and where
## it moves - this one only shows it: where the host had it a moment ago
## (replica_target, and how high, whether it's flying or sliding - each
## played back on the arena's clock: see ReplicaMotion).
var authority := true
var replica_target := Vector2.ZERO
var _motion := ReplicaMotion.new()
## Client: the host's height for it (x), and whether it's flying (x) and
## sliding (y) - 0 or 1 - as last said.
var _replica_height := Vector2.ZERO
var _replica_flags := Vector2.ZERO
var _height_motion := ReplicaMotion.new()
var _flags_motion := ReplicaMotion.new(true)

## Client: shown ahead of the host - kicked or thrown by our own player,
## who the host hasn't heard from yet (see lead_slide, lead_throw). It goes
## the way the host's will (LEAD), then, once the host's catches up, as the
## host has it again: if they part (the host saw it otherwise), it goes over
## to where the host has it (SETTLE).
enum Lead { NONE, LEAD, SETTLE }
## Seconds the host may take to start it too: past that, it hasn't.
const LEAD_CONFIRM_TIME := 0.5
## How far (px) the host's may be off the way ours goes, and still be it.
const LEAD_SLACK := 6.0
## Settling: how quickly it goes over to the host's (per second), and the
## longest it takes.
const SETTLE_RATE := 14.0
const SETTLE_TIME := 1.0
var lead := Lead.NONE
## LEAD: where it goes (world points, a step of _lead_step seconds apart -
## the first where it was), a throw's arc ([peak, seconds] - empty for a
## slide), the seconds since it started, and the host's place then.
var _lead_points := PackedVector2Array()
var _lead_step := 0.0
var _lead_arc: Array = []
var _lead_time := 0.0
var _lead_from := Vector2.ZERO
var _lead_confirmed := false
## LEAD: it ends against something (a sound when it stops: bomb_stop).
var _lead_blocked := false

## True while sliding after a kick.
var is_moving := false
## The teleporter pad it last arrived on (it doesn't go straight back);
## (-1, -1) once it has moved on.
var arrived_at := Vector2i(-1, -1)
## How many times it has teleported - it appears out of nowhere each time
## (see Player._update_passable_bombs).
var teleports := 0
## Counts steps, so a step cut short (turned back, teleported) doesn't
## still arrive halfway (see move_to_cell).
var _step_id := 0
## Debug: tints the tile it counts as being on (see DebugMenu).
var _cell_marker: CellMarker
## True while airborne after a throw.
var is_flying := false
## Shot out of a launcher (see lob_to): a high lob at any angle, onto a tile
## picked in advance - nobody can bat it away mid-air.
var is_lobbed := false

var _arena: Arena = null
var _has_exploded := false
var _move_direction := Vector2i.ZERO
## Kicked: tiles it may still slide (-1: until something stops it).
var _slide_tiles_left := -1
var _fly_direction := Vector2i.ZERO
var _fly_tiles_remaining := 0
## Fuse ran out mid-air: explode as soon as we land.
var _explode_on_landing := false
## Bumped when a flight is redirected (deflect): step timers scheduled by
## the old flight see a different value and do nothing.
var _flight_id := 0
var _tween: Tween = null
## Seconds until the current one-tile move is finished (game time). The
## Arena waits for it before a conveyor pushes the bomb.
var _move_time_left := 0.0
var _color := Arena.DEFAULT_BOMB_COLOR
var _fuse_timer: SceneTreeTimer = null
## Fuse seconds left when frozen (the round is decided - see freeze); -1 = not.
var _frozen_fuse := -1.0
## Fuse seconds left while time is stopped for it (see set_fuse_paused); -1 = not.
var _paused_fuse := -1.0
## Defused by a sapper: going out, then gone (see defuse).
var _is_defused := false
var _pulse_phase := 0.0
## How high above the ground the bomb is drawn (throw arc / bounce).
var _height := 0.0
var _arc_tween: Tween = null
var _landing_tween: Tween = null
## Extra squash and stretch, animated on landing.
var _squash := Vector2.ONE

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _glow: Sprite2D = %Glow
@onready var _visual: Node2D = %Visual
@onready var _spark: Sprite2D = %Spark
@onready var _body: Sprite2D = %Body
@onready var _ring: Node2D = %Ring
@onready var _glow_scale := _glow.scale


func _ready() -> void:
	_motion.leap = Grid.TILE_SIZE * 2.5
	if not authority and not _arena:
		_arena = Arena.of(self)  # (shown on its clock - see ReplicaMotion)
	_glow.modulate = _color
	_ring.draw.connect(_draw_ring)
	if not remote:
		_fuse_timer = GameClock.timer(self, fuse_time)
		_fuse_timer.timeout.connect(_on_fuse_expired)
	_ring.draw.connect(_draw_extras)
	# Debug menu: a tint on the tile it counts as being on (like the players').
	_cell_marker = CellMarker.new()
	_cell_marker.name = "CellMarker"
	add_child(_cell_marker)
	_cell_marker.color = _marker_color(_color)
	_update_cell_marker()


## The debug tint's color: the owner's - or, for a dark bomb (no owner's
## color), bright orange so it shows on the dark floor.
static func _marker_color(color: Color) -> Color:
	return Color(1.0, 0.6, 0.2) if color.get_luminance() < 0.3 else color.lightened(0.35)


## The debug tint, if it's on: on grid_pos - where it would go off right
## now. On a client (which only shows the host's bombs) the nearest tile.
func _update_cell_marker() -> void:
	_cell_marker.visible = GameSettings.debug_bomb_cells
	if _cell_marker.visible:
		_cell_marker.show_cell(grid_pos if authority else Grid.world_to_grid(position))


func _process(delta: float) -> void:
	_move_time_left = maxf(0.0, _move_time_left - delta)
	_update_cell_marker()
	if not authority:
		var played := _motion.step(_arena, position, replica_target, delta)
		var height := _replica_height
		var flags := _replica_flags
		if _arena and _arena.replica_clock:
			height = _height_motion.step(_arena, _replica_height, _replica_height, delta)
			flags = _flags_motion.step(_arena, _replica_flags, _replica_flags, delta)
		match lead:
			Lead.LEAD:
				_follow_lead(delta)
			Lead.SETTLE:
				_settle_lead(delta)
			_:
				position = played
				if _arena and _arena.replica_clock:
					_show_replica_state(height.x, flags.x > 0.5, flags.y > 0.5)
		grid_pos = Grid.world_to_grid(position)
	_animate(delta)


## Seconds until it goes off.
func fuse_left() -> float:
	if _frozen_fuse >= 0.0:
		return _frozen_fuse
	if _paused_fuse >= 0.0:
		return _paused_fuse
	return _fuse_timer.time_left if _fuse_timer else fuse_time


## A remote bomb's owner is gone: its fuse is lit after all - it goes off
## in `seconds`, like any bomb.
func light_fuse(seconds: float) -> void:
	if not remote or _has_exploded:
		return
	remote = false
	fuse_time = seconds
	_fuse_timer = GameClock.timer(self, seconds)
	_fuse_timer.timeout.connect(_on_fuse_expired)


## Time stop (see Arena._update_time_stop): the fuse stops burning down -
## and goes on from where it was once time runs again. Fire still sets it off.
func set_fuse_paused(paused: bool) -> void:
	if paused == (_paused_fuse >= 0.0) or _frozen_fuse >= 0.0 or not _fuse_timer:
		return
	if paused:
		_paused_fuse = _fuse_timer.time_left
		if _fuse_timer.timeout.is_connected(_on_fuse_expired):
			_fuse_timer.timeout.disconnect(_on_fuse_expired)
	else:
		_fuse_timer = GameClock.timer(self, maxf(_paused_fuse, 0.001))
		_fuse_timer.timeout.connect(_on_fuse_expired)
		_paused_fuse = -1.0


func is_fuse_paused() -> bool:
	return _paused_fuse >= 0.0


## Defused by a sapper: it never goes off - the spark dies, it goes grey and
## shrinks away (the Arena has taken it off the grid already).
func defuse() -> void:
	if _is_defused or _has_exploded:
		return
	_is_defused = true
	_has_exploded = true  # (nothing sets it off, nothing treats it as a bomb any more)
	if _fuse_timer and _fuse_timer.timeout.is_connected(_on_fuse_expired):
		_fuse_timer.timeout.disconnect(_on_fuse_expired)
	if _tween:
		_tween.kill()
	_step_id += 1  # (no step or flight under way carries on)
	_flight_id += 1
	is_moving = false
	_collision_shape.set_deferred("disabled", true)
	_spark.visible = false
	var tween := GameClock.tween(self)
	tween.tween_property(_body, "modulate", Color(0.45, 0.45, 0.5), 0.15)
	tween.parallel().tween_property(_glow, "modulate:a", 0.0, 0.3)
	tween.tween_property(self, "_squash", Vector2(1.15, 0.85), 0.08)
	tween.tween_property(self, "_squash", Vector2.ZERO, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(_visual, "modulate:a", 0.0, 0.35)
	tween.tween_callback(queue_free)
	var smoke := DefuseSmoke.new()
	smoke.position = Vector2(0, -12)
	Arena.add_visual_in(_arena, smoke, self)


func is_defused() -> bool:
	return _is_defused


## The round is decided: it stops where it is, stops ticking and (out of
## the physics world while disabled) can't be set off.
func freeze() -> void:
	if _frozen_fuse >= 0.0:
		return
	_frozen_fuse = fuse_left()
	if _fuse_timer and _fuse_timer.timeout.is_connected(_on_fuse_expired):
		_fuse_timer.timeout.disconnect(_on_fuse_expired)
	process_mode = Node.PROCESS_MODE_DISABLED


## How high above the ground it's drawn (thrown bombs), for snapshots.
func get_height() -> float:
	return _height


## Client: the host's snapshot of it (see Arena.apply_bomb_snapshot) - how
## high it is, whether it's flying, whether it's sliding (a kicked bomb:
## players behind it follow it, they don't bump into it). Shown as the
## clock comes to it (see _process) - with no clock, at once.
func apply_replica_state(height: float, flying: bool, sliding := false) -> void:
	_replica_height = Vector2(height, 0.0)
	_replica_flags = Vector2(1.0 if flying else 0.0, 1.0 if sliding else 0.0)
	if (not _arena or not _arena.replica_clock) and lead == Lead.NONE:
		_show_replica_state(height, flying, sliding)


## Client: shows it as the host had it. Coming down, it lands as the host's
## does (_play_landing): spun round in the air, it's turned upright.
func _show_replica_state(height: float, flying: bool, sliding: bool) -> void:
	is_moving = sliding
	var landed := is_flying and not flying
	is_flying = flying
	if landed:
		_play_landing()
	elif flying or not _is_landing():
		_height = height


# =============================================================================
# PUBLIC API
# =============================================================================

func setup(pos: Vector2i, range_value: int = 2) -> void:
	grid_pos = pos
	explosion_range = range_value
	position = Grid.grid_to_world(pos)


## The owner's color: tints the ring around the bomb and the glow under it.
## Safe to call before the bomb is in the scene tree.
func set_color(color: Color) -> void:
	_color = color
	if _glow:
		_glow.modulate = color
		_ring.queue_redraw()
	if _cell_marker:
		_cell_marker.color = _marker_color(color)


func get_color() -> Color:
	return _color


## 0 when placed, 1 when the fuse runs out.
func get_fuse_progress() -> float:
	if not _fuse_timer or fuse_time <= 0.0:
		return 0.0
	return clampf(1.0 - fuse_left() / fuse_time, 0.0, 1.0)


## The bomb's solid area in arena coordinates - what free-moving players
## bump into (see Player._collide_with_bombs).
func get_hitbox_rect() -> Rect2:
	var size: Vector2 = (_collision_shape.shape as RectangleShape2D).size
	return Rect2(position - size * 0.5, size)


## True when the bomb is resting in its cell: not kicked, not thrown and
## not in the middle of a one-tile move.
func is_settled() -> bool:
	return not is_moving and not is_flying and _move_time_left <= 0.0


## Explodes immediately (chain reaction) - unless it's up in a launcher's
## lob (or sinking into the launcher for one): nothing sets it off until it
## lands (see Arena.on_bomb_lob_landed).
func trigger_explosion() -> void:
	if _frozen_fuse >= 0.0 or _is_defused:
		return  # the round is decided (a chain reaction queued just before), or defused
	if is_lobbed:
		return
	_explode()


## Moves to a neighbouring cell over `duration` seconds. It only counts as
## being there - grid_pos changes, `moved` is emitted, and that's where it
## would go off - once it's halfway, as it's seen crossing into the tile. If
## the tile got taken by then, it turns back instead.
## first_half: seconds for the first half of the way (to the tile's edge),
## when it differs from the second (-1: the same speed all the way);
## stopping: the second half slows to a stop.
func move_to_cell(cell: Vector2i, duration: float, first_half := -1.0, stopping := false,
		arena: Arena = null) -> void:
	if arena:
		_arena = arena
	var from := grid_pos
	_move_time_left = duration
	_step_id += 1
	var target := Grid.grid_to_world(cell)
	if _tween:
		_tween.kill()
	_tween = GameClock.tween(self)
	var halfway := first_half if first_half >= 0.0 else duration * 0.5
	if first_half < 0.0:
		_tween.tween_property(self, "position", target, duration)
	else:
		_tween.tween_property(self, "position", position.lerp(target, 0.5), first_half)
		var rest := _tween.tween_property(self, "position", target, duration - first_half)
		if stopping:
			rest.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var step := _step_id
	GameClock.timer(self, halfway).timeout.connect(func() -> void:
		if step == _step_id and not _has_exploded:
			_reach_halfway(from, cell, halfway))


## Halfway into `cell`: it's there now - or, if the tile got taken
## meanwhile (a player stepped in, another bomb got there first), it turns
## back and stops where it was.
func _reach_halfway(from: Vector2i, cell: Vector2i, halfway: float) -> void:
	if not is_flying and _arena and not _arena.can_bomb_move_to(cell):
		_step_id += 1  # the rest of this step is off
		stop_moving()
		Arena.play_sound_in(_arena, &"bomb_stop")
		if _tween:
			_tween.kill()
		_tween = GameClock.tween(self)
		_tween.tween_property(self, "position", Grid.grid_to_world(from), halfway)
		_move_time_left = halfway
		return
	_enter_cell(from, cell)


func _enter_cell(from: Vector2i, cell: Vector2i) -> void:
	grid_pos = cell
	moved.emit(from, cell)


# =============================================================================
# KICKING (sliding along the ground)
# =============================================================================

## Starts sliding one tile per bomb_move_delay until blocked.
## (`max_tiles`: the most it slides - 0, until something stops it.)
func start_moving(direction: Vector2i, arena: Arena, max_tiles := 0) -> void:
	_arena = arena
	_move_direction = direction
	_slide_tiles_left = max_tiles if max_tiles > 0 else -1
	_continue_moving()


## Stops sliding (e.g. when a conveyor takes over).
func stop_moving() -> void:
	is_moving = false
	_move_direction = Vector2i.ZERO


func _continue_moving() -> void:
	if not _arena or _move_direction == Vector2i.ZERO:
		stop_moving()
		return

	# Slid into a launcher: in it goes, and up.
	if is_moving and _arena.is_launcher(grid_pos):
		stop_moving()
		_arena.launch_bomb(self, grid_pos)
		return
	# An arrow it slides over turns it.
	var arrow := _arena.get_arrow_direction(grid_pos)
	if arrow != Vector2i.ZERO:
		_move_direction = arrow
	var next_pos := grid_pos + _move_direction
	# Fully sticky goo holds a bomb in it: it stops there, and can't be
	# kicked out again.
	var stuck := _arena.is_sticky(grid_pos) and GameSettings.sticky_bomb_slowdown >= 100.0
	if stuck or not _arena.can_bomb_move_to(next_pos):
		if is_moving:
			Arena.play_sound_in(_arena, &"bomb_stop")  # slid into something
		stop_moving()
		return
	if _slide_tiles_left == 0:
		stop_moving()  # slid as far as a kick sends it
		return
	if _slide_tiles_left > 0:
		_slide_tiles_left -= 1

	is_moving = true
	var came_from := grid_pos
	# Each half of the step goes at the speed of the tile it's on: into goo
	# it's slowed only from the goo's edge on (and fully sticky goo brings
	# it to a stop on the tile).
	var leaving := _half_step_time(came_from)
	var entering := _half_step_time(next_pos)
	var delay := leaving + entering
	var stopping := _arena.is_sticky(next_pos) and GameSettings.sticky_bomb_slowdown >= 100.0
	if is_equal_approx(leaving, entering) and not stopping:
		_step_to(next_pos, delay)
	else:
		_step_to(next_pos, delay, leaving, stopping)
	if _arena.is_sticky(next_pos):
		_ripple_goo.call_deferred(next_pos)
	if _arena.is_warp(next_pos) or _arena.bomb_teleporter_id(next_pos) >= 0:
		pass_through_later(next_pos, came_from, _move_direction, delay, _arena)
	else:
		_after(delay, _continue_moving)


## Seconds for half a step (centre to edge) on `cell`: normal speed, slower
## in goo - and in fully sticky goo, the time it takes to squelch to a stop.
func _half_step_time(cell: Vector2i) -> float:
	var half := GameSettings.bomb_move_delay * 0.5
	if not _arena.is_sticky(cell):
		return half
	var slowdown := GameSettings.sticky_bomb_slowdown / 100.0
	if slowdown >= 1.0:
		return half * 3.0
	return half / maxf(1.0 - slowdown, 0.1)


## A ring through the goo where it slides in.
func _ripple_goo(cell: Vector2i) -> void:
	if is_instance_valid(_arena):
		var ripple := GooRipple.new()
		ripple.setup(Grid.grid_to_world(cell) + Vector2(0, 10), 1.3, _arena)
		_arena.add_visual(ripple)


## Moving into a warp field or onto a teleporter pad: once it's there (after
## `delay`), out it comes at the exit - still sliding, if it was. A kicked
## bomb with no room on the far side of a warp field bounces back out the
## way it came, sliding back (see _bounce_off_warp).
func pass_through_later(cell: Vector2i, came_from: Vector2i, direction: Vector2i, delay: float, arena: Arena) -> void:
	_arena = arena
	_after(delay, func() -> void:
		if grid_pos != cell:
			return
		var exit := _arena.passage_exit(cell, came_from, direction, true)
		if exit == Arena.NO_EXIT and is_moving and _arena.is_warp(cell) and not _arena.is_warp(came_from) \
				and direction != Vector2i.ZERO and _arena.can_bomb_move_to(came_from):
			_bounce_off_warp(cell, direction, came_from)
			_move_direction = -direction
		elif exit != Arena.NO_EXIT:
			if _arena.is_warp(cell):
				# In at the field's edge, out at the far edge.
				var half := Vector2(direction) * Grid.TILE_SIZE * 0.5
				teleport_to(exit, _arena, Grid.grid_to_world(cell) - half, Grid.grid_to_world(exit) - half)
			else:
				teleport_to(exit, _arena, position, Grid.grid_to_world(exit))
		if is_moving:
			_continue_moving())


## Bounced off a warp field entered at `entry` going `direction`: nowhere
## to come out on the far side, so it comes back out where it went in, on
## `back_to` - seen going to the far edge and back (as a player bouncing
## off a field's blocked edge does).
func _bounce_off_warp(entry: Vector2i, direction: Vector2i, back_to: Vector2i) -> void:
	var far := entry
	while _arena.is_warp(far + direction):
		far += direction
	var half := Vector2(direction) * Grid.TILE_SIZE * 0.5
	var edge := Grid.grid_to_world(entry) - half
	teleport_to(back_to, _arena, edge, edge, PackedVector2Array([Grid.grid_to_world(far) + half]))


## Vanishes here and appears at `cell` at once. from / to: where it's seen
## going in and coming out (arena pixels; see Arena.show_teleport) - and
## where it bounced on the way (`bounces`).
func teleport_to(cell: Vector2i, arena: Arena, from: Vector2, to: Vector2,
		bounces := PackedVector2Array()) -> void:
	if _has_exploded:
		return
	_arena = arena
	if _tween:
		_tween.kill()
	var old_pos := grid_pos
	_step_id += 1  # any step under way is over
	grid_pos = cell
	position = Grid.grid_to_world(cell)
	_move_time_left = 0.0
	arrived_at = cell
	teleports += 1
	_arena.show_teleport(from, to, self, bounces)
	moved.emit(old_pos, cell)


# =============================================================================
# THROWING (flying over things)
# =============================================================================

## Starts flying bomb_throw_distance tiles (or `tiles`, if given). Flies over soft blocks and power-ups,
## hops over other bombs (without using up distance), stops at hard blocks -
## off the arena's edge, it comes in from the other side with
## GameSettings.throw_wraps (see _wrap_entry).
func start_flying(direction: Vector2i, arena: Arena, tiles := 0) -> void:
	_arena = arena
	_flight_id += 1
	_fly_direction = direction
	_fly_tiles_remaining = tiles if tiles > 0 else GameSettings.bomb_throw_distance
	is_flying = true
	z_index = LOB_Z  # over what's overhead (a gate's shutter), like a lobbed bomb
	_play_arc(THROW_ARC_HEIGHT, _fly_tiles_remaining * GameSettings.bomb_fly_delay)
	_continue_flying()


## Hit back while airborne (a player with throw pressed the bomb button as it
## passed over their tile): starts a fresh full-distance throw from the
## current tile in `direction`. Returns false if the bomb isn't flying.
func deflect(direction: Vector2i) -> bool:
	if not is_flying or direction == Vector2i.ZERO:
		return false
	start_flying(direction, _arena)
	return true


func _continue_flying() -> void:
	if not _arena or _fly_tiles_remaining <= 0:
		_land()
		return

	var next_pos := grid_pos + _fly_direction
	var delay := GameSettings.bomb_fly_delay
	var wrap_to := _wrap_entry(next_pos)
	if wrap_to != Arena.NO_EXIT:
		# Off one edge, in at the other - over the outer walls.
		var half := Vector2(_fly_direction) * Grid.TILE_SIZE * 0.5
		teleport_to(wrap_to, _arena, position + half, Grid.grid_to_world(wrap_to) - half)
		_fly_tiles_remaining -= 1
		_after(delay, _continue_flying)
		return
	if not _arena.is_in_bounds(next_pos):
		_land()
		return

	if _arena.is_warp(next_pos) and not _arena.is_warp(grid_pos) and _fly_through_warp(next_pos):
		return
	match _arena.get_cell_type(next_pos):
		Arena.CellType.HARD_BLOCK:
			_land()
		Arena.CellType.BOMB:
			var after_bomb := next_pos + _fly_direction
			var can_continue := _arena.is_in_bounds(after_bomb) \
				and _arena.get_cell_type(after_bomb) != Arena.CellType.HARD_BLOCK
			if not _is_arc_playing():
				_play_arc(BOUNCE_HEIGHT, delay)  # the throw arc is over: hop over it
			Arena.play_sound_in(_arena, &"bomb_bounce")
			_step_to(next_pos, delay)
			if can_continue:
				# Hop over this bomb - doesn't count towards the throw distance.
				_after(delay, _continue_flying)
			else:
				# Nowhere to go: land on top of it.
				_after(delay, _land)
		_:
			_step_to(next_pos, delay)
			_fly_tiles_remaining -= 1
			_after(delay, _continue_flying)


## Thrown, about to fly to `next_pos`: if that's off the arena - past its
## edge, or the outer wall there - and GameSettings.throw_wraps, the tile on
## the other side it comes in on (past the outer wall there); NO_EXIT if it
## doesn't wrap (or a wall is right inside the other edge).
func _wrap_entry(next_pos: Vector2i) -> Vector2i:
	if not GameSettings.throw_wraps:
		return Arena.NO_EXIT
	var size := Vector2i(_arena.width, _arena.height)
	var past := next_pos + _fly_direction
	var at_edge := not _arena.is_in_bounds(next_pos) \
		or (not _arena.is_in_bounds(past) and _arena.get_cell_type(next_pos) == Arena.CellType.HARD_BLOCK)
	if not at_edge:
		return Arena.NO_EXIT
	# The other edge, on this row (or column) - past its outer wall.
	var entry := Vector2i(posmod(next_pos.x + _fly_direction.x, size.x), posmod(next_pos.y + _fly_direction.y, size.y)) \
		if _arena.is_in_bounds(next_pos) else Vector2i(posmod(next_pos.x, size.x), posmod(next_pos.y, size.y))
	if _arena.get_cell_type(entry) == Arena.CellType.HARD_BLOCK:
		entry += _fly_direction
	if not _arena.is_in_bounds(entry) or _arena.get_cell_type(entry) == Arena.CellType.HARD_BLOCK or entry == grid_pos:
		return Arena.NO_EXIT
	return entry


## Flying into a warp field at `entry`: straight through to its far side
## at once - the field's tiles don't count towards the throw - and on it
## flies. With a wall right behind the field it bounces back out where it
## went in and flies back the way it came - unless that's into a warp field
## too (then it flies in as onto any floor: false).
func _fly_through_warp(entry: Vector2i) -> bool:
	var far := entry
	while _arena.is_warp(far + _fly_direction):
		far += _fly_direction
	var after := far + _fly_direction
	if not _arena.is_in_bounds(after) or _arena.get_cell_type(after) == Arena.CellType.HARD_BLOCK:
		var back := grid_pos - _fly_direction
		if _arena.is_warp(back) or not _arena.is_in_bounds(back):
			return false
		_bounce_off_warp(entry, _fly_direction, grid_pos)
		_fly_direction = -_fly_direction
		_continue_flying()
		return true
	var half := Vector2(_fly_direction) * Grid.TILE_SIZE * 0.5
	teleport_to(far, _arena, position + half, Grid.grid_to_world(far) + half)
	_continue_flying()
	return true


## Comes down on the current cell. If another bomb is already lying there
## (e.g. one thrown a moment earlier), bounces one more tile onwards instead -
## unless a hard block or the arena edge is behind it, then lands on top.
func _land() -> void:
	if _arena and _fly_direction != Vector2i.ZERO and _is_other_bomb_at(grid_pos):
		var behind := grid_pos + _fly_direction
		if _arena.is_in_bounds(behind) and _arena.get_cell_type(behind) != Arena.CellType.HARD_BLOCK:
			var delay := GameSettings.bomb_fly_delay
			_play_arc(BOUNCE_HEIGHT, delay)
			Arena.play_sound_in(_arena, &"bomb_bounce")
			_step_to(behind, delay)
			_after(delay, _land)
			return

	is_flying = false
	z_index = NORMAL_Z
	_fly_direction = Vector2i.ZERO
	_play_landing()
	if _arena:
		_arena.on_bomb_landed(grid_pos, self)
	if _explode_on_landing:
		_explode()


# =============================================================================
# PRIVATE
# =============================================================================

func _step_to(next_pos: Vector2i, duration: float, first_half := -1.0, stopping := false) -> void:
	if _has_exploded:
		return  # gone: it mustn't put itself back on the grid
	arrived_at = Vector2i(-1, -1)
	move_to_cell(next_pos, duration, first_half, stopping)


# =============================================================================
# PRIVATE - VISUALS
# =============================================================================

## Per-frame visuals: pulse, fuse, height, spin and shadow.
func _animate(delta: float) -> void:
	var progress := get_fuse_progress()
	var fuse_animated := GameSettings.bomb_fuse_animation
	var rate := lerpf(FUSE_PULSE_RATE_START, FUSE_PULSE_RATE_END, progress * progress) \
		if fuse_animated else PULSE_RATE
	_pulse_phase = fmod(_pulse_phase + TAU * rate * delta, TAU)
	var beat := 0.5 + 0.5 * sin(_pulse_phase)
	var amount := lerpf(0.06, 0.16, progress) if fuse_animated else PULSE_AMOUNT
	# Bigger as it rises (seen from above) - up to a point, for high lobs.
	var lift := minf(_height / THROW_ARC_HEIGHT, 2.5)

	_visual.scale = _squash * (1.0 + amount * beat) * (1.0 + THROW_EXTRA_SCALE * lift)
	_visual.position.y = -_height
	if is_flying:
		_visual.rotation += THROW_SPIN_SPEED * delta
	_glow.scale = _glow_scale * (1.0 - 0.35 * clampf(lift, 0.0, 1.0))

	if _is_defused:
		return  # (going out - see defuse)
	# Red warning flashes over the last 40% of the fuse.
	var warning := smoothstep(0.6, 1.0, progress) * beat if fuse_animated else 0.0
	_body.modulate = Color.WHITE.lerp(FUSE_WARNING_COLOR, warning)
	if super_bomb:
		_body.modulate = _body.modulate * SUPER_TINT
		_ring.queue_redraw()  # (its crackling glow)
	if remote:
		_body.modulate = _body.modulate * REMOTE_TINT
		_ring.queue_redraw()  # (its blinking lights)
	if void_bomb:
		_body.modulate = _body.modulate * VOID_TINT
		_ring.queue_redraw()  # (its vortex)
	# Time stopped for it: frosted over, the spark frozen still.
	_spark.visible = not is_fuse_paused() and not remote
	if is_fuse_paused():
		_body.modulate = _body.modulate * TIME_STOP_TINT

	# The spark burns from the fuse tip down towards the bomb. Its flicker
	# uses the clock, not randf(), which would change the game's random
	# sequence (e.g. which power-ups drop).
	_spark.position = _fuse_point(1.0 - progress * 0.9 if fuse_animated else 1.0)
	var t := Time.get_ticks_msec() * 0.001
	_spark.scale = Vector2.ONE * (1.0 + 0.25 * sin(t * 37.0) + 0.15 * sin(t * 23.0))


## Point on the fuse: 0 = where it meets the bomb, 1 = its tip.
func _fuse_point(t: float) -> Vector2:
	var p := _FUSE_CURVE
	return p[0].bezier_interpolate(p[1], p[2], p[3], t)


## Over the body: a remote bomb's casing and lights, a void bomb's vortex.
func _draw_extras() -> void:
	var t := Time.get_ticks_msec() * 0.001
	if remote:
		_draw_remote_casing(t)
	if void_bomb:
		_draw_vortex(t)


## A remote bomb: a steel band round its middle with rivets, a little panel
## of lights chasing round, and an antenna, its tip blinking in the owner's
## color.
func _draw_remote_casing(t: float) -> void:
	var steel := Color(0.55, 0.6, 0.68)
	_ring.draw_rect(Rect2(-17, -3, 34, 9), steel)
	_ring.draw_rect(Rect2(-17, -3, 34, 9), steel.darkened(0.5), false, 1.5)
	for x in [-13.0, 13.0]:
		_ring.draw_circle(Vector2(x, 1.5), 1.3, steel.lightened(0.4))
	_ring.draw_rect(Rect2(-7, -2, 14, 7), Color(0.08, 0.1, 0.12))
	var lit := int(t * 6.0) % 3
	for i in 3:
		_ring.draw_circle(Vector2(-4 + i * 4, 1.5), 1.4,
			Color(0.3, 1.0, 0.4) if i == lit else Color(0.1, 0.3, 0.12))
	var base := Vector2(8, -16)
	var tip := base + Vector2(5, -14)
	_ring.draw_line(base, tip, steel.lightened(0.3), 2.0, true)
	var on := fmod(t, 0.8) < 0.4
	_ring.draw_circle(tip, 3.5 if on else 2.5, _color.lightened(0.4) if on else _color.darkened(0.4))
	if on:
		_ring.draw_circle(tip, 7.0, Color(_color, 0.3))


## A void bomb: a vortex swirling on it - dark arms turning round a black
## middle, specks of light drawn in.
func _draw_vortex(t: float) -> void:
	var center := Vector2(0, 2)
	_ring.draw_circle(center, 22.0, Color(VOID_GLOW, 0.15 + 0.08 * sin(t * 5.0)))
	for arm in 3:
		var points := PackedVector2Array()
		for i in 12:
			var k := i / 11.0
			points.append(center + Vector2.RIGHT.rotated(t * 4.0 + arm * TAU / 3.0 + k * 3.0) * (3.0 + 12.0 * k))
		_ring.draw_polyline(points, Color(VOID_GLOW.lightened(0.3), 0.85), 2.0, true)
	_ring.draw_circle(center, 4.0, Color(0.02, 0.0, 0.05))
	for i in 5:
		var k := fposmod(t * 1.2 + i / 5.0, 1.0)
		var at := center + Vector2.RIGHT.rotated(i * 1.3 + t * 2.0 + k * 2.0) * 24.0 * (1.0 - k)
		_ring.draw_circle(at, 1.3, Color(0.85, 0.7, 1.0, k))


## Ring in the owner's color around the bomb's body (drawn by the Ring node).
func _draw_ring() -> void:
	_ring.draw_arc(Vector2(0, 4), 18.0, 0.0, TAU, 40, _color, RING_WIDTH, true)
	if super_bomb:
		# A crackling violet glow round it: arcs flickering on and off.
		var t := Time.get_ticks_msec() * 0.001
		_ring.draw_arc(Vector2(0, 4), 22.0, 0.0, TAU, 40, Color(SUPER_GLOW, 0.3 + 0.2 * sin(t * 9.0)), 3.0, true)
		for i in 3:
			var from := t * 4.0 + i * TAU / 3.0 + sin(t * 23.0 + i) * 0.5
			_ring.draw_arc(Vector2(0, 4), 22.0 + 2.0 * sin(t * 31.0 + i), from, from + 0.6, 6,
				Color(1.0, 0.8, 1.0, 0.8), 1.5, true)


## Rises to `peak` pixels and comes back down over `duration` seconds.
func _play_arc(peak: float, duration: float) -> void:
	if _arc_tween:
		_arc_tween.kill()
	_arc_tween = GameClock.tween(self)
	_arc_tween.tween_method(func(t: float) -> void: _height = peak * sin(PI * t),
		0.0, 1.0, maxf(duration, 0.01))


func _is_arc_playing() -> bool:
	return _arc_tween != null and _arc_tween.is_running()


func _is_landing() -> bool:
	return _landing_tween != null and _landing_tween.is_running()


# =============================================================================
# CLIENT - AHEAD OF THE HOST (see Lead)
# =============================================================================

## Client: our own player kicked it (see Player.predict) - it slides now,
## `direction`, as the host's will once it hears (see start_moving): a step
## a tile, up to `max_tiles` (0: no limit), till something's in the way.
## Only over plain floor: before anything the host might do otherwise with
## it (an arrow, goo, a belt, a warp field, a pad, a launcher, a hole) it
## stops - and goes on as the host has it. False if it can't go at all.
func lead_slide(direction: Vector2i, max_tiles: int, arena: Arena) -> bool:
	var cells: Array[Vector2i] = []
	var cell := grid_pos
	var blocked := false
	if not arena.is_plain_for_bombs(cell):
		return false
	while max_tiles <= 0 or cells.size() < max_tiles:
		var next := cell + direction
		if not arena.can_bomb_move_to(next):
			blocked = true
			break
		if not arena.is_plain_for_bombs(next):
			break
		cells.append(next)
		cell = next
	if cells.is_empty():
		return false
	_start_lead(cells, GameSettings.bomb_move_delay, [])
	_lead_blocked = blocked
	is_moving = true
	return true


## Client: our own player threw it (see Player.predict) - up it goes now,
## `direction`, as the host's will (see start_flying): bomb_throw_distance
## tiles, a step each bomb_fly_delay, on its arc. Only where nothing could
## change its way - every tile on it, and where it lands, plain floor with
## nothing there (no wall, bomb, warp field or edge to fly round). False if
## not: the host throws it, and it's shown as that happens.
func lead_throw(direction: Vector2i, arena: Arena) -> bool:
	var tiles := GameSettings.bomb_throw_distance
	var cells: Array[Vector2i] = []
	var cell := grid_pos
	for i in tiles:
		cell += direction
		if not arena.is_in_bounds(cell) or arena.get_cell_type(cell) == Arena.CellType.HARD_BLOCK \
				or arena.has_replica_bomb_at(cell) or arena.is_warp(cell):
			return false
		cells.append(cell)
	if not arena.can_place_bomb(cell) or not arena.is_plain_for_bombs(cell):
		return false
	_start_lead(cells, GameSettings.bomb_fly_delay, [THROW_ARC_HEIGHT, tiles * GameSettings.bomb_fly_delay])
	is_flying = true
	z_index = LOB_Z
	return true


## Whether it's shown ahead of the host (see Lead).
func is_led() -> bool:
	return lead != Lead.NONE


func _start_lead(cells: Array[Vector2i], step: float, arc: Array) -> void:
	_lead_points = PackedVector2Array([position])
	for cell in cells:
		_lead_points.append(Grid.grid_to_world(cell))
	_lead_step = step
	_lead_arc = arc
	_lead_time = 0.0
	_lead_from = _motion.latest_place() if _motion.latest_place().is_finite() else position
	_lead_confirmed = false
	_lead_blocked = false
	lead = Lead.LEAD


## LEAD: along its way, as the time's come - while the host's follows it
## (or hasn't started yet: not for long).
func _follow_lead(delta: float) -> void:
	_lead_time += delta
	var steps := _lead_time / _lead_step
	var last := _lead_points.size() - 1
	var done := steps >= last
	var i := mini(floori(steps), last - 1)
	position = _lead_points[last] if done else _lead_points[i].lerp(_lead_points[i + 1], steps - i)
	if not _lead_arc.is_empty():
		var t := clampf(_lead_time / _lead_arc[1], 0.0, 1.0)
		_height = _lead_arc[0] * sin(PI * t)
	var host := _motion.latest_place()
	var host_going := _replica_flags.y > 0.5 or _replica_flags.x > 0.5
	if not _lead_confirmed:
		_lead_confirmed = host.is_finite() and (host.distance_to(_lead_from) > 0.5 or host_going)
		if not _lead_confirmed and _lead_time > LEAD_CONFIRM_TIME:
			_start_settling()  # (the host didn't kick or throw it)
		return
	if _off_the_way(host):
		_start_settling()
		return
	if not done:
		return
	if _lead_blocked and is_moving:
		_lead_blocked = false
		_arena.play_ahead(&"bomb_stop")
	if _lead_arc.is_empty():
		is_moving = false
	elif is_flying:
		is_flying = false
		z_index = NORMAL_Z
		_play_landing()
	if not host_going and host.distance_to(_lead_points[last]) <= 0.5:
		_end_lead()  # (the host's is there too)
	elif not host_going or _lead_time > last * _lead_step + LEAD_CONFIRM_TIME:
		_start_settling()


## Whether the host's place `host` is off the way ours goes.
func _off_the_way(host: Vector2) -> bool:
	var start := _lead_points[0]
	var end := _lead_points[_lead_points.size() - 1]
	var closest := Geometry2D.get_closest_point_to_segment(host, start, end)
	return closest.distance_to(host) > LEAD_SLACK


func _start_settling() -> void:
	lead = Lead.SETTLE
	_lead_time = 0.0


## SETTLE: over to where the host has it - then shown as the host has it.
func _settle_lead(delta: float) -> void:
	_lead_time += delta
	var host := _motion.latest_place()
	if not host.is_finite():
		host = position
	position = position.lerp(host, 1.0 - exp(-SETTLE_RATE * delta))
	_show_replica_state(_replica_height.x, _replica_flags.x > 0.5, _replica_flags.y > 0.5)
	var host_going := _replica_flags.y > 0.5 or _replica_flags.x > 0.5
	if (not host_going and position.distance_to(host) <= 0.5) or _lead_time > SETTLE_TIME:
		_end_lead()


## Shown as the host has it from now on (it's caught up: from here).
func _end_lead() -> void:
	lead = Lead.NONE
	var host := _motion.latest_place()
	if host.is_finite():
		position = host
		_motion.jump(host, _arena.replica_clock if _arena else null)
	var clock: ReplicaClock = _arena.replica_clock if _arena else null
	_height_motion.jump(_replica_height, clock)
	_flags_motion.jump(_replica_flags, clock)


## Touch-down: drop whatever height is left, stop spinning, squash a little.
func _play_landing() -> void:
	if _arc_tween:
		_arc_tween.kill()
	var tween := GameClock.tween(self)
	_landing_tween = tween
	tween.tween_property(self, "_height", 0.0, 0.06)
	tween.parallel().tween_property(_visual, "rotation", roundf(_visual.rotation / TAU) * TAU, 0.08)
	tween.tween_property(self, "_squash", Vector2(1.25, 0.8), 0.05)
	tween.tween_property(self, "_squash", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _is_other_bomb_at(cell: Vector2i) -> bool:
	return _arena.has_bomb_at(cell) and _arena.bombs[cell] != self


# =============================================================================
# LAUNCHERS (a high lob onto a picked tile)
# =============================================================================

## Dropped into a launcher: a moment in the hole, then up in a high lob -
## straight there at whatever angle - onto `target`. The fuse keeps ticking:
## if it runs out up there, it goes off on impact (see Arena.on_bomb_lob_landed).
func lob_to(target: Vector2i, arena: Arena) -> void:
	_arena = arena
	stop_moving()
	_flight_id += 1  # any throw under way is over
	_step_id += 1
	is_flying = true
	is_lobbed = true
	if _tween:
		_tween.kill()
	# Sinks into the hole...
	var dip := GameClock.tween(self)
	dip.tween_property(self, "_squash", Vector2(0.7, 0.7), LOB_WIND_UP * 0.7)
	dip.tween_property(self, "_squash", Vector2(0.85, 1.25), LOB_WIND_UP * 0.3)
	_after(LOB_WIND_UP, func() -> void:
		# ...and shoots out.
		var from := position
		var to := Grid.grid_to_world(target)
		var distance := from.distance_to(to)
		var duration := LOB_TIME + distance * LOB_TIME_PER_PX
		z_index = LOB_Z
		_squash = Vector2.ONE
		_tween = GameClock.tween(self)
		_tween.tween_property(self, "position", to, duration)
		_play_arc(LOB_HEIGHT + distance * LOB_HEIGHT_PER_PX, duration)
		_after(duration, _land_lob.bind(target)))


func _land_lob(target: Vector2i) -> void:
	is_flying = false
	is_lobbed = false
	z_index = NORMAL_Z
	grid_pos = target  # (the arena puts it on the grid - see Arena.on_bomb_lob_landed)
	position = Grid.grid_to_world(target)
	_play_landing()
	if _arena:
		_arena.on_bomb_lob_landed(self, target)


## Its fuse ran out in the air: it goes off as it lands.
func explodes_on_landing() -> bool:
	return _explode_on_landing


## Calls back after `seconds` - unless it went off meanwhile (its fuse can run
## out in the same frame, before it's freed).
func _after(seconds: float, callback: Callable) -> void:
	var flight := _flight_id
	GameClock.timer(self, seconds).timeout.connect(func() -> void:
		if flight == _flight_id and not _has_exploded:
			callback.call())


## True once it has gone off (it's freed at the end of the frame).
func has_exploded() -> bool:
	return _has_exploded


func _on_fuse_expired() -> void:
	if not authority:
		return  # the host says when it goes off
	if is_flying:
		_explode_on_landing = true
	else:
		_explode()


func _explode() -> void:
	if _has_exploded:
		return
	_has_exploded = true
	Log.debug(LOG_TAG, "Exploding at %s (range: %d)" % [grid_pos, explosion_range])
	exploded.emit(grid_pos, explosion_range)
	queue_free()
