class_name Player
extends CharacterBody2D
## A player: movement, bomb placement, abilities, curses and blessings.
##
## Who the player is: `player_id` (1-8), `model` (shape and color, see
## PlayerModels) and `device` (keyboard layout or controller, see Controls) -
## all set by the Game from the Lobby before the round starts.
##
## Input is read as a Vector2 (so diagonals exist, and an analog stick gives
## partial speed). The player moves continuously with a `velocity` and is
## kept out of walls by clamping; on ice the velocity only drifts towards the
## input, so the player keeps momentum. The rules (fire, pickups, holes...)
## go by the cell they're in (grid_pos), never by their hitbox.
##
## Rule of thumb: Vector2i for grid cells and directions, Vector2 for
## continuous input/velocity/positions. to_cardinal() converts between them.

## Emitted when the player wants to drop a bomb at grid_pos.
## The game decides what happens (see Game._on_player_bomb_placed).
signal bomb_placed(grid_pos: Vector2i)

## Emitted when the player is killed (explosion or hole).
signal died(player: Player)
## Killed with a life to spare (see lives): out for a moment, then back
## (respawn_at) - `died` is only for the last one.
signal life_lost(player: Player)
signal respawned(player: Player)
## Killed with another body still in play (see clones): just this one's gone.
signal body_lost(player: Player)

## Types of curses (negative power-ups):
enum CurseType {
	NONE,
	SPEED,        ## Very fast, at a fixed speed (GameSettings.curse_speed).
	INVERT,       ## Inverted controls.
	BOMBS,        ## Drops bombs non-stop.
	BLIND,        ## The screen goes dark but for a little round the player
	              ## (see CurseVisions) - only on their own machine's screen.
	EMP,          ## Power-ups switched off: the round's starting stats
	              ## (see get_max_bombs, get_bomb_range, can_kick, can_throw).
	SLUGGISH,     ## Very slow, at a fixed speed (GameSettings.curse_sluggish_speed).
	SLIPPERY,     ## Every floor is ice - slipperier than ice
	              ## (GameSettings.curse_slippery_grip, in free movement).
	AUTORUN,      ## Can't stop: keeps going the way they face - they can only turn.
	SLOW_RELOAD,  ## Bomb slots come back much slower (GameSettings.curse_slow_reload_factor).
	LEAKY,        ## Every so often one of their power-ups pops out onto a
	              ## tile nearby, for anyone to take (see _leak_powerups).
	PARANOIA,     ## Fake bombs go off round them - only on their own
	              ## machine's screen (see CurseVisions).
}
## Types of blessings (good, for a while - see blessings):
enum BlessingType {
	NONE,
	CHOMP,       ## Walking into other players eats them (see Arena._chomp); no
	             ## bombs (but see GameSettings.blessing_chomp_bombs,
	             ## blessing_chomp_eats_bombs, blessing_chomp_can_end).
	GHOST,       ## Floats through walls, crates and bombs, nothing hurts them;
	             ## no bombs, no pickups. Must end on a tile they can stand on
	             ## (see can_become_solid) - the interact button ends it early.
	MAX_FIRE,    ## Their bombs reach across the arena (or further:
	             ## GameSettings.blessing_max_fire_range).
	FRENZY,      ## No bomb limit (or a higher one: GameSettings.blessing_frenzy_bombs).
	PIERCE,      ## Their fire goes through crates (breaking every one).
	LUCKY,       ## Crates their fire breaks always drop a power-up.
	JUGGERNAUT,  ## Walking into a crate smashes it; walking into a bomb kicks it.
	TIME_STOP,   ## Everyone else's bombs stop ticking, and everyone else is slower.
	BLINK,       ## Fire that would kill them teleports them to a safe tile
	             ## instead (see Arena.blink_target) - as often as it takes,
	             ## or GameSettings.blessing_blink_charges times.
	MAGNET,      ## Power-ups nearby fly to them (see Arena._pull_to_magnets).
	SAPPER,      ## Walk over other players' bombs, defusing them.
	SUPERBOMB,   ## Their fire destroys whatever it reaches - floors, mist,
	             ## pads, even walls - all but the void (see Arena._obliterate).
	FORCE_FIELD, ## Fire can't hurt them, and the others' bombs on the tiles
	             ## round them (3x3) are shot off in a high lob to a random
	             ## tile (see Arena._repel_bombs).
}
## Items (picked up from crates, one at a time, used with the interact
## button - see ItemUser):
enum ItemType {
	NONE,
	MEGA_BOMB,      ## A bomb with fire across the whole arena, through everything.
	LASER,          ## A beam they steer for a while: burns crates and players.
	ORBITAL,        ## Aim; missiles rain down there.
	PANIC,          ## Jump to a safe tile, and nothing can hurt them for a moment.
	TELEPORT,       ## Aim; jump there.
	REMOTE_BOMB,    ## Place a bomb that goes off when they press again.
	MINE,           ## Place a hidden mine that goes off when stepped on.
	SWAP,           ## Trade places with the player in front of them.
	SHOCKWAVE,      ## Kick every bomb nearby away.
	CURSE_GRENADE,  ## Throw a random curse onto the nearest player.
	DECOY,          ## A fake of them wanders off (and fools the snail, chompers...).
	PORTAL,         ## Place a pad, then another: a pair of teleporters.
	SMOKE,          ## A cloud of smoke hides everyone in it.
	VOID_BOMB,      ## A bomb that drags the 3 x 3 tiles round it into the void.
	SUPPLY_DROP,    ## Pickups come down by parachute on the free tiles nearest them.
	GAS_VENT,       ## Put down a vent that puffs explosive gas round it.
}

## How quickly velocity follows input on ice (per second). Lower =
## slipperier. On normal ground velocity follows input instantly.
const ICE_GRIP := 2.5
## Longest move per collision step, so very fast players (speed curse) can't
## tunnel through walls in one frame.
const MAX_STEP := 8.0

## Which player this is, 1-8. Used for scores, spawn point and names in logs.
@export_range(1, 8) var player_id := 1
## Index into PlayerModels.MODELS - the player's color.
var model := 0
## What they wear, their shape too (see Cosmetics) - from their character.
var outfit := Cosmetics.default_outfit()
## Name chosen in the lobby; "" = use the color name.
var custom_name := ""
## The machine this player plays on (see Net, Lobby). Only that machine
## reads their input.
var peer := Net.HOST_PEER
## The network session the game runs in (Net, or a test's own).
var session: NetSession = null
## Online, on a client: the host runs this player - we only show where it
## says they are (see GameSync), gliding there smoothly. Our own players we
## move ourselves meanwhile (predicted - see predict).
var replicated := false
## Online, on the host: the controls the player's own machine sent, a
## command a tick (receive_commands), waiting to be used.
var remote_input := InputQueue.new()
## Online, on the host: moving them by a guess (see _guess_step) - only
## moving: no kick, no crate smashed, no warp, pad or hole. Where the
## guessing began (see _movement_state), and where it's left them.
var _guessing := false
var _before_guess: Array = []
var _guessed_to := Vector2.INF
## Seconds nothing can hurt them (after a panic button, a swap).
var invulnerable_time := 0.0
## Emotes (see Emotes): the last one sent, and how many so far - a client
## shows a new one when the count it's sent (GameSync) goes up.
var emote_index := -1
var emote_serial := 0
## Replicated: where the host says the player is, and how it's shown
## getting there - unless it's beyond JUMP_DISTANCE (e.g. a respawn): it
## jumps.
var target_position := Vector2.ZERO
var _motion := ReplicaMotion.new()
const JUMP_DISTANCE := 96.0

## Online, on a client: one of our own players we move as our controls say,
## as soon as they say it - not when the host's answer comes back (see
## predict, GameSync). Set each tick while they can be (can_be_predicted).
var predicted := false:
	set(value):
		if value != predicted:
			predicted = value
			_start_predicting() if value else _stop_predicting()
## Predicted: where our commands so far have moved them (their tile too), and
## where they were a command before - they're shown between the two, as far
## as the tick has got (Arena.tick_fraction) - plus what's left of a
## correction (_offset, fading at CORRECTION_RATE).
var _sim := Vector2.ZERO
var _sim_cell := Vector2i.ZERO
var _sim_before := Vector2.ZERO
var _offset := Vector2.ZERO
## Predicted: each command not yet known used by the host - [its number,
## held direction, where it left them, their velocity then, the teleporter
## pad they'd last come out on (see _arrived_at)] - oldest first.
var _history: Array[Array] = []
## How quickly a correction fades (per second): over a few frames.
const CORRECTION_RATE := 15.0
## How far off (px) what we showed may be from the host's and still count
## as right (points come to an eighth of a pixel).
const PREDICTION_SLACK := 0.25
const MAX_HISTORY := 128
## Predicted: the newest command the host's said it used (-1: none yet), and
## its tile for the player as it last said (target_position's).
var _reconciled := -1
var _host_cell := Vector2i.ZERO
## Predicted: how often what we showed wasn't where the host had them (see
## reconcile) - and by how far, all told (px) - for the network overlay
## (see GameSync.health_lines).
var corrections := 0
var corrected_by := 0.0
## Predicted: going over our commands again, from where the host said
## (reconcile) - what they did besides moving was done the first time.
var _replaying := false
## Predicted: what our commands did besides moving them, done here at once
## (see _act_ahead), that the host's numbers may not have yet - [the
## command's number, what (AHEAD_BOMB, or a pickup's Powerup.Type), the
## host's number it adds to as it was then (see _host_stat)]. They count
## till then - a bomb as one out, a pickup's speed, kick and so on from
## the command after it - see note_host_used.
var _ahead: Array[Array] = []
const AHEAD_BOMB := -1
## Commands after a pickup's by which the host has surely taken it, if it
## was going to (it takes pickups a tick after the step onto them, and may
## use a few commands a tick - see InputQueue).
const AHEAD_PICKUP_COMMANDS := InputQueue.GUESS_TICKS + 2
## Predicted: when (s - see Time) we were shown going through a warp field
## or teleporter ahead of the host (see _pass_ahead), each - its showing of
## it, when that comes, isn't shown again.
var _teleports_ahead: Array[float] = []
## Predicted: the crosshair where the host has it (INF: not aiming) - ours
## is moved on from it by our commands since (see replay_aim).
var _host_aim := Vector2.INF
## Predicted: the newest of our commands the host's used, as it last said;
## the command being gone through now.
var _host_used := -1
var _sim_number := 0

## Where the player's controls come from instead of this machine's keyboard
## or controller, if set: returns a PlayerInput each frame (a bot's - see
## tools/net_play.gd).
var controller := Callable()

## Input device id, e.g. "kb_wasd" or "joy0" (see Controls).
var device := "kb_arrows":
	set(value):
		device = value
		_actions.clear()
		if _emote_wheel:
			_emote_wheel.device = value

# =============================================================================
# STATE
# =============================================================================

## Max bombs this player can have on the field at once.
var max_bombs := 1
## Explosion reach of this player's bombs, in tiles.
var bomb_range := 1
## Bomb slots in use. A placed bomb takes a slot for bomb_reload_time seconds.
var current_bombs: int:
	get:
		return _bomb_reloads.size()
var has_kick := false
var has_throw := false
## Radar power-up: arrows at the screen's edge point to the players off it
## (see RadarHud).
var has_radar := false
## The power-up versions of the piercing fire, superbomb and max fire
## blessings: for the rest of the round (or till lost), and only their
## bombs show it - see Arena.place_player_bomb.
var has_pierce := false
var has_superbomb := false
var has_max_fire := false
## Lives left, this one included (GameSettings.starting_lives, more from
## LIFE power-ups up to GameSettings.max_lives). Killed with more than one,
## they lose one and come back (see kill).
var lives := 1
## Lost a life: out of sight till they're back (respawn_at). They still
## count as in the round.
var is_respawning := false
## Flung by a launch pad (launch_to): up in the air till they land - out of
## reach of everything, and no controls. They still count as in the round.
var is_airborne := false
## Clones (Powerup.Type.CLONE - see Arena.clone_player): another body of
## the same player, on the same controls, with its own power-ups and items.
## The original keeps the list (clones); each clone knows the original
## (clone_of). The player's out only once every body is.
var clone_of: Player = null
var clones: Array[Player] = []
## Launch pads: seconds on the way onto the pad (squashing), and in the air
## (plus a little per pixel), and how high (plus a little per pixel).
const LAUNCH_WIND_UP := 0.2
const LAUNCH_TIME := 0.7
const LAUNCH_TIME_PER_PX := 0.0016
const LAUNCH_HEIGHT := 150.0
const LAUNCH_HEIGHT_PER_PX := 0.2
const LAUNCH_Z := 20
## Extra speed from SPEED power-ups, in tiles per second (stacks by adding).
var speed_bonus := 0.0
## Speed mist: seconds the boost lasts once out of it (topped up to
## GameSettings.speed_mist_linger while in it).
var speed_boost_time := 0.0
## Poison mist: 0 (fine) to 1 (dead). Breathing it in raises it (to 1 in
## GameSettings.poison_mist_time); out of the mist it goes back down (from 1
## to 0 in poison_recovery_time). So a player who gets out in time and
## comes back before they're over it has less time left.
var poison := 0.0
## Daze mist: seconds our controls stay turned around once out of it
## (topped up to GameSettings.daze_mist_linger while dazed in it).
var daze_time := 0.0
## Daze mist: seconds we've been breathing it in - it takes hold at
## GameSettings.daze_mist_delay. Out of it this goes back down as fast.
var daze_build := 0.0

## Current grid cell: the logical position used for game rules (explosion
## hits, power-up pickups, bomb placement, holes): the walkable cell
## containing the player's center. The hitbox is only used for bumping into
## walls and bombs (and kicking bombs by running into them).
var grid_pos := Vector2i.ZERO
## False while the round hasn't started (countdown): no moving, no bombs.
var controls_enabled := true
## Last movement direction, snapped to the grid - used as throw direction.
var facing_direction := Vector2i.DOWN
var is_alive := true
## Left the round (leave_round) rather than died.
var has_left := false
var player_color: Color = Color.WHITE
## The arena this player moves in. Set by the game before the round starts.
var arena: Arena = null

## The curses on the player and the seconds each has left, oldest first.
## Usually one at most - several only when picking up another stacks it
## (GameSettings.curse_when_cursed).
var curses: Dictionary = {}  # CurseType -> float
## The newest curse (NONE without one): what the player's look shows.
var active_curse: CurseType:
	get:
		return curses.keys().back() if not curses.is_empty() else CurseType.NONE
var _curse_bomb_timer := 0.0
## Leaky curse: seconds to the next power-up popping out.
var _leak_timer := 0.0

## The blessings on the player and the seconds each has left, oldest first
## (several only when picking up another stacks it -
## GameSettings.blessing_when_blessed).
var blessings: Dictionary = {}  # BlessingType -> float
## Blink: escapes left before the blessing ends (with
## GameSettings.blessing_blink_charges - see Arena._blink_away).
var blink_charges := 0
## The newest blessing (NONE without one).
var active_blessing: BlessingType:
	get:
		return blessings.keys().back() if not blessings.is_empty() else BlessingType.NONE
## Footsteps: how far we've gone since the last one (a juggernaut's stomp,
## a fire walker's burning footprint - see _footsteps), and the time to the
## next sound of a blessing that hums along (_blessing_sounds).
const FOOTSTEP_EVERY := 30.0
## Fire walking leaves embers this often (px), and crackles every few steps;
## a juggernaut's stomps thud every other step.
const EMBERS_EVERY := 10.0
const FIRE_SOUND_EVERY_STEPS := 3
const STOMP_SOUND_EVERY_STEPS := 2
var _step_travel := 0.0
var _ember_travel := 0.0
## Footsteps so far (which foot is down: they alternate sides).
var _steps := 0
var _blessing_sound_time := 0.0
## The tile that fell away under us (see escape_void), and the seconds left
## to step off it.
var _escape_cell := Vector2i(-1, -1)
var _escape_time_left := 0.0

## Bombs the hitbox was overlapping when they appeared (just
## placed, landed or slid onto the player). They can be walked through until
## the hitbox has fully left them, then they become solid.
var _passable_bombs: Array[Bomb] = []
## Bombs on the ground as last seen, and how many times each had teleported
## (see _update_passable_bombs).
var _seen_bombs: Dictionary = {}  # Bomb -> int
## Bombs overlapping the player that didn't appear on them - one
## that slid up next to them, stopping in the middle of its tile with part
## of them on it. Moving towards one kicks it; moving away or along it is
## free - it neither blocks nor pushes. Once clear of it, it's solid again.
var _overlapping_bombs: Array[Bomb] = []

## The teleporter pad we last came out on (we don't go straight back);
## (-1, -1) once we've moved on.
var _arrived_at := Vector2i(-1, -1)
## Seconds we've stood on the teleporter pad at _pad_cell without stepping off
## (see _tick_teleporter_wait).
var _pad_time := 0.0
var _pad_cell := Vector2i(-1, -1)
## Goo ripples: how far we've waded since the last one, and from where.
const GOO_RIPPLE_EVERY := 18.0
var _goo_travel := 0.0
var _last_goo_position := Vector2.ZERO

## Which way the player is going, as a unit vector at any angle (for the
## speed boost's streaks), and where they were last frame to work it out.
var _motion_direction := Vector2.ZERO
var _last_shown_position := Vector2.ZERO
## Moves shorter than this (px per frame) are jitter, not a direction.
const MIN_MOTION := 0.05

## Seconds left until each used bomb slot comes back, soonest first.
var _bomb_reloads: Array[float] = []
## Input action names for this player, e.g. "kb_wasd_up" (cached).
var _actions := {}

@onready var _sprite: PlayerSprite = $Sprite
## Emotes: the bubble over their head, and (on their own machine) the wheel
## they pick from.
var _emote_bubble: EmoteBubble
var _emote_wheel: EmoteWheel
## Online, on a client: an emote picked here, for GameSync to send the host.
var _outgoing_emote := -1
## Seconds stood still (see _tick_idle) - after IDLE_DANCE_DELAY they dance.
var _idle_time := 0.0
var _idle_position := Vector2.ZERO
const IDLE_DANCE_DELAY := 4.0
@onready var _cell_marker: CellMarker = $CellMarker
@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
## Ghost: the tile they'd become solid on - green if they can, red if not.
var _ghost_marker: GhostMarker
## The item they hold and its use (aiming, a laser...) - see ItemUser.
var items: ItemUser

# =============================================================================
# LIFECYCLE
# =============================================================================

func _ready() -> void:
	grid_pos = Grid.world_to_grid(position)
	_apply_hitbox_size()
	_ghost_marker = GhostMarker.new()
	_ghost_marker.name = "GhostMarker"
	add_child(_ghost_marker)
	items = ItemUser.new()
	items.name = "Items"
	items.player = self
	add_child(items)
	_emote_bubble = EmoteBubble.new()
	_emote_bubble.name = "EmoteBubble"
	add_child(_emote_bubble)
	_emote_wheel = EmoteWheel.new()
	_emote_wheel.name = "EmoteWheel"
	_emote_wheel.device = device
	add_child(_emote_wheel)


func _process(delta: float) -> void:
	if not is_alive:
		_emote_wheel.close()
		remote_input.drop_all()  # (out: what comes meanwhile isn't kept for later)
		return
	_ripple_goo()
	_tick_emote_wheel()
	if replicated:
		if predicted:
			_show_predicted(delta)
		else:
			_follow_host(delta)
		return

	_tick_void_escape(delta)
	if not is_alive:
		return  # too slow: fell
	_tick_bomb_reloads(delta)
	invulnerable_time = maxf(invulnerable_time - delta, 0.0)
	_tick_curse(delta)
	_tick_blessings(delta)
	if not is_alive:
		return  # a ghost stuck in a wall
	if controls_enabled:
		_tick_mists(delta)
		if not is_alive:
			return  # the poison got us

	if controls_enabled:
		# Our own controls, or (online, on the host) another machine's inputs:
		# this tick's commands (none if late, two to catch up - see
		# InputQueue).
		if items.holds_still():
			_held_still_frame = GameClock.step_number(self)
		var waiting := _body_holds_still()
		# (another machine's command is a tick's worth, whatever this frame's
		# length: its machine showed it so - see predict)
		var command_delta := delta if is_local() else 1.0 / Engine.physics_ticks_per_second
		var taken := _take_controls()
		for controls in taken:
			_use_controls(controls, waiting, command_delta)
			if not is_alive:
				return
		if taken.is_empty() and not is_local():
			_guess_step(waiting, command_delta)
		items.update(delta)

		_handle_curse_effects(delta)
		_tick_teleporter_wait(delta)
		_blessing_sounds(delta)
	else:
		remote_input.drop_all()  # (can't act - the countdown: what comes meanwhile isn't kept for later)

	_tick_idle(delta)
	_show_state()


## A tick's controls: they walk and press buttons. Aiming an item, or
## steering its laser, they stand still: the controls are the item's (see
## ItemUser). So do their other bodies (`waiting` - see clones) - on the
## same controls, they'd wander about meanwhile - and their buttons wait
## too (the aiming one's fire or put it away).
func _use_controls(controls: PlayerInput, waiting: bool, delta: float) -> void:
	if items.holds_still() or waiting:
		if items.holds_still():
			items.steer(apply_curse_to_direction(controls.held), delta)
		walk(Vector2.ZERO, delta)
	else:
		_walk_with_controls(controls.held, delta)
	if controls.bomb and not waiting:
		if items.is_aiming():
			items.cancel_aim()
		else:
			use_bomb_action()
	if controls.interact and not waiting:
		use_interact()


## Keeps the sprite showing how the player is: facing, curse, blessing,
## mists.
func _show_state() -> void:
	var moved := position.distance_to(_last_shown_position)
	_update_motion_direction()
	_footsteps(moved)
	_sprite.look(facing_direction)
	_sprite.set_curse(active_curse)
	_sprite.set_blessing(active_blessing, get_blessing_time_left(), blessings.keys())
	_sprite.set_ghost(has_blessing(BlessingType.GHOST))
	_sprite.set_frightened(arena != null and arena.is_chomper_hunting(self))
	_sprite.set_slowed(arena != null and arena.is_time_stopped_for(self))
	_sprite.set_invulnerable(is_invulnerable())
	_sprite.set_poison(poison)
	var daze := daze_look()
	_sprite.set_daze(daze[0], daze[1])
	_sprite.set_speed_boost(get_speed_boost_left(), _motion_direction)
	_cell_marker.show_cell(grid_pos)
	_ghost_marker.visible = has_blessing(BlessingType.GHOST)
	if _ghost_marker.visible:
		_ghost_marker.show_cell(grid_pos, can_become_solid(),
			get_blessing_time_left(BlessingType.GHOST) <= GameSettings.blessing_warning_time)


## The way the player is actually going (any angle, from how they moved
## since last frame) - kept while they stand still. A jump further than a
## tile (a teleport, a respawn) doesn't count.
func _update_motion_direction() -> void:
	var moved := position - _last_shown_position
	_last_shown_position = position
	if moved.length() > MIN_MOTION and moved.length() <= Grid.TILE_SIZE:
		_motion_direction = moved.normalized()
	elif _motion_direction == Vector2.ZERO:
		_motion_direction = Vector2(facing_direction)


# =============================================================================
# PUBLIC API
# =============================================================================

## True if this machine reads the player's input (always, offline).
func is_local() -> bool:
	return peer == (session.local_peer_id() if session else Net.local_peer_id())


# --- Emotes and dances (see Emotes) ---------------------------------------------

## Sends an emote (Emotes.Emote): offline or on the host - a client asks the
## host (read_device_input), which sends it on to everyone (GameSync).
func emote(which: int) -> void:
	if not is_alive or which < 0 or which >= Emotes.COUNT:
		return
	emote_index = which
	emote_serial += 1
	show_emote(which)


## Shows an emote: the bubble over their head, the body's reaction.
func show_emote(which: int) -> void:
	_emote_bubble.show_emote(which)
	_sprite.react(which)
	stop_idling()


## The emote showing over their head, -1 for none.
func shown_emote() -> int:
	return _emote_bubble.emote


func is_dancing() -> bool:
	return _sprite.dance >= 0


## They did something: no dancing, and the wait for the next dance starts
## over.
func stop_idling() -> void:
	_idle_time = 0.0
	_sprite.set_dance(-1)


## Our own player: the emote wheel. A pick is sent (see emote) - or, on a
## client, left for GameSync to send the host. On a client our own presses
## stop a dance straight away, too.
func _tick_emote_wheel() -> void:
	if not is_local() or controller.is_valid():
		return
	var sent := _emote_wheel.tick()
	if replicated:
		if _device_pressed("bomb") or _device_pressed("interact"):
			stop_idling()
		if sent >= 0:
			_outgoing_emote = sent
	elif sent >= 0:
		emote(sent)


## Stood still long enough, with nothing else going on (no curse, blessing,
## poison, emote wheel), they break into a dance - a random one - until they
## move or do anything (stop_idling). Works the same on every machine: it
## goes by where the player is.
func _tick_idle(delta: float) -> void:
	var still := position.distance_to(_idle_position) < 0.05
	_idle_position = position
	var calm := active_curse == CurseType.NONE and active_blessing == BlessingType.NONE \
		and poison <= 0.0 and not _sprite.panic and not _emote_wheel.is_open
	if not still or not calm:
		stop_idling()
		return
	_idle_time += delta
	if _idle_time >= IDLE_DANCE_DELAY and _sprite.dance < 0:
		_sprite.set_dance(randi() % Emotes.DANCES)


## Replicated: follow where the host says (see ReplicaMotion), and keep the
## visuals current. A step further than JUMP_DISTANCE from where it last
## said (a teleport, a respawn) is shown at once.
func _follow_host(delta: float) -> void:
	var said := _motion.latest_place()
	if (said if said.is_finite() else position).distance_to(target_position) > JUMP_DISTANCE:
		position = target_position
		_motion.jump(target_position, arena.replica_clock if arena else null)
	else:
		position = _motion.step(arena, position, target_position, delta)
	_count_down_replica(delta)
	_tick_idle(delta)
	_show_state()


# --- Predicted: our own players, online on a client ------------------------------

## Whether we can move them ourselves (see predict) - in the round, on their
## feet, one body (clones: the host's, each shown where it says), not in the
## air.
func can_be_predicted() -> bool:
	return is_alive and not is_respawning and not has_left and not is_airborne \
		and clones.is_empty() and clone_of == null


## Predicted: our command `number` - the direction held - moves them now:
## what it does on the host, where each command is used once, a tick's worth
## (see InputQueue) - only what a client can't decide is left to the host:
## where a warp or a hole takes them, kicking a bomb, smashing a crate (see
## Arena.authority). The host says later where it left them (reconcile).
func predict(number: int, held: Vector2, bomb_pressed := false) -> void:
	_sim_before = _sim
	_sim_number = number
	_predict_step(held)
	if _sim_before.distance_to(_sim) > JUMP_DISTANCE:
		_sim_before = _sim  # (through a warp field or teleporter: there, not on the way)
	_history.append([number, held, _sim, velocity, _arrived_at])
	if _history.size() > MAX_HISTORY:
		_history.pop_front()
	if controls_enabled and items.is_aiming():
		items.steer_aim(apply_curse_to_direction(held), 1.0 / Engine.physics_ticks_per_second)
	_act_ahead(number, bomb_pressed)


## Predicted: what command `number` does besides moving them, done now - as
## the host will once it has it, where that's sure enough: a pickup they
## walk onto is taken (see Arena.take_powerup_ahead), the bomb button
## throws the bomb they're on (Arena.predict_throw) or places one
## (Arena.predict_bomb). (Kicks: as they walk - see _collide_with_bombs.)
## What's unsure is left to the host: a flying bomb hit back, an aim
## cancelled, a pickup with rules of its own.
func _act_ahead(number: int, bomb_pressed: bool) -> void:
	if not arena or not is_alive or not controls_enabled:
		return
	var powerup := arena.shown_powerup_at(grid_pos)
	if powerup and _takes_at_once(powerup.type) and not arena.is_burning(grid_pos):  # (fire: the host kills them)
		arena.take_powerup_ahead(powerup)
		_ahead.append([number, powerup.type, _host_stat(powerup.type)])
	if not bomb_pressed or is_ghost() or items.is_aiming() or items.holds_still():
		return
	if can_throw() and arena.has_replica_bomb_over(grid_pos):
		return  # (hit back: the host does it)
	var here := arena.replica_bomb_at(grid_pos)
	if here:
		if can_throw():
			arena.predict_throw(here, facing_direction)
		return
	if has_curse(CurseType.BOMBS) or _chomps_instead() or not arena.can_place_bomb(grid_pos):
		return
	var limit := get_max_bombs()
	if has_blessing(BlessingType.FRENZY):
		if GameSettings.blessing_frenzy_bombs <= 0:
			limit = current_bombs + _bombs_ahead() + 1  # (no limit)
		else:
			limit += GameSettings.blessing_frenzy_bombs
	if current_bombs + _bombs_ahead() >= limit:
		return
	arena.predict_bomb(self)
	if not has_blessing(BlessingType.FRENZY):
		_ahead.append([number, AHEAD_BOMB, null])


## Whether the host surely takes a pickup of `type` they walk onto (see
## Arena._offer_powerup, Powerup.try_collect): one that only adds to what
## they have - or an item with room for it, a curse or blessing with none
## on them now (not a clone: that's more than a number).
func _takes_at_once(type: Powerup.Type) -> bool:
	if is_ghost() or type == Powerup.Type.CLONE:
		return false
	if Powerup.is_item(type):
		return not items.is_full()
	if Powerup.is_curse(type):
		return can_take_curse() and not has_active_curse()
	if Powerup.is_blessing(type):
		return can_take_blessing() and not has_active_blessing()
	return true


## Predicted: where the host has our crosshair, and its laser (see
## SnapshotCodec.apply_fast) - the laser's shown as it says; the crosshair,
## while we aim, is ours (see replay_aim).
func take_host_aim(aim_at: Vector2, beam_at: Vector2) -> void:
	_host_aim = aim_at
	var keep := aim_at != Vector2.INF and items.is_aiming()
	items.apply_aim(items.aim if keep else aim_at, beam_at)


## Predicted: our crosshair, from where the host has it (its answer to our
## commands up to `used`) moved on by our commands since - as the host will
## (see _use_controls) - so it moves as we steer it, not a round trip later.
func replay_aim(used: int) -> void:
	if _host_aim == Vector2.INF or not items.is_aiming():
		return
	items.aim = _host_aim
	var tick := 1.0 / Engine.physics_ticks_per_second
	for entry in _history:
		if InputQueue.is_after(entry[0], used):
			items.steer_aim(apply_curse_to_direction(entry[1]), tick)
	items.queue_redraw()


## Predicted: the host's used our commands up to `used` (as a snapshot says
## - before its players' numbers are put in: those have what they did).
func note_host_used(used: int) -> void:
	_host_used = used
	_ahead = _ahead.filter(func(entry: Array) -> bool:
		var settled: int = entry[0] if entry[1] == AHEAD_BOMB else (entry[0] + AHEAD_PICKUP_COMMANDS) & 0xFFFF
		return InputQueue.is_after(settled, used))


## Predicted: bombs placed ahead of the host that its numbers don't have.
func _bombs_ahead() -> int:
	return _ahead.reduce(func(count: int, entry: Array) -> int: return count + int(entry[1] == AHEAD_BOMB), 0)


## Predicted: pickups of `type` taken ahead of the host that its numbers
## don't have (what they add to is as it was when they were taken) - as of
## the command being gone through (_sim_number: from the one after theirs).
func _taken_ahead(type: Powerup.Type) -> int:
	var count := 0
	for entry in _ahead:
		if entry[1] == type and InputQueue.is_after(_sim_number, entry[0]) and _host_stat(type) == entry[2]:
			count += 1
	return count


## The host's number a pickup of `type` adds to (see Powerup.apply_effect) -
## null if none we count ahead.
func _host_stat(type: int) -> Variant:
	match type:
		Powerup.Type.SPEED:
			return speed_bonus
		Powerup.Type.EXTRA_BOMB:
			return max_bombs
		Powerup.Type.KICK:
			return has_kick
		Powerup.Type.THROW:
			return has_throw
	return null


## One command's worth of moving (as _use_controls does it), from _sim.
func _predict_step(held: Vector2) -> void:
	position = _sim
	grid_pos = _sim_cell
	var tick := 1.0 / Engine.physics_ticks_per_second
	if controls_enabled:
		if items.holds_still():
			walk(Vector2.ZERO, tick)
		else:
			_walk_with_controls(held, tick)
	_sim = position
	_sim_cell = grid_pos


## Predicted: the host has used our commands up to `used`, which left them
## where it says they are now (target_position, _host_cell), going at
## `host_velocity` (INF: it doesn't count - see SnapshotCodec.pack_inputs).
## Where that command left them here too, all's well. If not, they start
## again from there and the commands since go again - what's shown moves
## over smoothly (CORRECTION_RATE), or jumps if it's far (a teleport).
func reconcile(used: int, host_velocity: Vector2) -> void:
	if _reconciled >= 0 and not InputQueue.is_after(used, _reconciled):
		return  # (heard already)
	_reconciled = used
	while not _history.is_empty() and InputQueue.is_after(used, _history[0][0]):
		_history.pop_front()
	var mine: Array = _history.pop_front() if not _history.is_empty() and _history[0][0] == used else []
	if not mine.is_empty() and (mine[2] as Vector2).distance_to(target_position) <= PREDICTION_SLACK:
		return
	var shown := _shown_position()
	var was := _sim
	if not mine.is_empty():
		corrections += 1
		corrected_by += (mine[2] as Vector2).distance_to(target_position)
	_sim = target_position
	_sim_cell = _host_cell
	_sim_before = _sim
	if host_velocity.is_finite():
		velocity = host_velocity
	elif not mine.is_empty():
		velocity = mine[3]
	if not mine.is_empty():
		_arrived_at = mine[4]  # (the pad they came out on, then)
	_replaying = true
	var newest := _sim_number
	for later: Array in _history:
		_sim_before = _sim
		_sim_number = later[0]
		_predict_step(later[1])
		later[2] = _sim
		later[3] = velocity
		later[4] = _arrived_at
	_replaying = false
	_sim_number = newest
	_offset = Vector2.ZERO
	if was.distance_to(_sim) <= JUMP_DISTANCE:
		_offset = shown - _shown_position()
	position = _shown_position()


## Predicted: where they're shown - between where the last two commands left
## them, as far as the tick has got - plus what's left of a correction.
func _shown_position() -> Vector2:
	return _sim_before.lerp(_sim, arena.tick_fraction if arena else 1.0) + _offset


## Starts moving them ourselves, from where the host last said.
func _start_predicting() -> void:
	_history.clear()
	_reconciled = -1
	_sim = target_position
	_sim_cell = grid_pos
	_sim_before = _sim
	_offset = position - _sim if position.distance_to(_sim) <= JUMP_DISTANCE else Vector2.ZERO


func _stop_predicting() -> void:
	_history.clear()
	_host_aim = Vector2.INF
	_ahead.clear()
	_teleports_ahead.clear()


## Predicted: shown as they move (see predict), and the visuals kept current.
func _show_predicted(delta: float) -> void:
	_offset *= exp(-CORRECTION_RATE * delta)
	if _offset.length_squared() < 0.0001:
		_offset = Vector2.ZERO
	position = _shown_position()
	grid_pos = _sim_cell
	_count_down_replica(delta)
	_tick_idle(delta)
	_show_state()


## Replicated: timers that only count down on the host count down here too -
## a snapshot brings one only when it's set (see SnapshotCodec). The host
## says when one's over.
func _count_down_replica(delta: float) -> void:
	invulnerable_time = maxf(invulnerable_time - delta, 0.0)
	for i in _bomb_reloads.size():
		_bomb_reloads[i] = maxf(_bomb_reloads[i] - delta, 0.0)
	for table: Dictionary in [curses, blessings]:
		for kind: int in table:
			table[kind] = maxf(table[kind] - delta, 0.0)


## 1-based id (Player 1 = 1). Used for scores, spawn order and logs.
func get_player_id() -> int:
	return player_id


## The model's color name, e.g. "Green".
func get_color_name() -> String:
	return PlayerModels.get_model_name(model)


## How the game refers to this player: their custom name, or their color.
func get_display_name() -> String:
	return custom_name if custom_name != "" else get_color_name()


## The shape of their body, from their outfit (e.g. "star").
func get_shape() -> String:
	return outfit.get("shape", "circle")


## Dresses the player in an outfit (see Cosmetics).
func set_outfit(new_outfit: Dictionary) -> void:
	outfit = Cosmetics.clean(new_outfit)
	_update_shape()


## Picks the player's color (index into PlayerModels).
func set_model(model_index: int) -> void:
	model = model_index
	set_color(PlayerModels.get_color(model_index))


## Places the player on a cell (sets both the logical and visual position).
func spawn_at(cell: Vector2i) -> void:
	grid_pos = cell
	position = Grid.grid_to_world(cell)
	_last_shown_position = position
	target_position = position  # (online, a client: stays here until the host says otherwise)
	velocity = Vector2.ZERO
	_passable_bombs.clear()
	_seen_bombs.clear()
	_overlapping_bombs.clear()
	if _cell_marker:
		_cell_marker.show_cell(cell)


## Applies starting stats from the settings.
## The power-ups picked up this round, one entry each (for dropping them
## when the player dies - see Arena._drop_powerups_of): what they have
## beyond the starting stats. Curses aren't in it.
func collected_powerups() -> Array[Powerup.Type]:
	var result: Array[Powerup.Type] = []
	for i in maxi(max_bombs - GameSettings.starting_max_bombs, 0):
		result.append(Powerup.Type.EXTRA_BOMB)
	for i in maxi(bomb_range - GameSettings.starting_bomb_range, 0):
		result.append(Powerup.Type.FIRE_RANGE)
	if GameSettings.speed_powerup_bonus > 0.0:
		for i in maxi(roundi(speed_bonus / GameSettings.speed_powerup_bonus) - GameSettings.starting_speed_powerups, 0):
			result.append(Powerup.Type.SPEED)
	if has_kick and not GameSettings.starting_has_kick:
		result.append(Powerup.Type.KICK)
	if has_throw and not GameSettings.starting_has_throw:
		result.append(Powerup.Type.THROW)
	if has_radar and not GameSettings.starting_has_radar:
		result.append(Powerup.Type.RADAR)
	if has_pierce and not GameSettings.starting_has_pierce:
		result.append(Powerup.Type.PIERCE)
	if has_superbomb and not GameSettings.starting_has_superbomb:
		result.append(Powerup.Type.SUPERBOMB)
	if has_max_fire and not GameSettings.starting_has_max_fire:
		result.append(Powerup.Type.MAX_FIRE)
	return result


func apply_starting_stats() -> void:
	max_bombs = GameSettings.starting_max_bombs
	bomb_range = GameSettings.starting_bomb_range
	has_kick = GameSettings.starting_has_kick
	has_throw = GameSettings.starting_has_throw
	speed_bonus = GameSettings.starting_speed_powerups * GameSettings.speed_powerup_bonus
	has_radar = GameSettings.starting_has_radar
	has_pierce = GameSettings.starting_has_pierce
	has_superbomb = GameSettings.starting_has_superbomb
	has_max_fire = GameSettings.starting_has_max_fire
	lives = maxi(GameSettings.starting_lives, 1)


func set_color(color: Color) -> void:
	player_color = color
	_update_shape()
	if _cell_marker:
		_cell_marker.color = color


## A bomb was placed: it uses up one slot for bomb_reload_time seconds. The
## slot comes back then no matter what happens to the bomb (it may explode
## early in a chain reaction, fall into a hole, or still be in the air), so
## bombs are never "lost". Counted down in _process, so it pauses with the game.
func increment_bomb_count() -> void:
	_bomb_reloads.append(GameSettings.bomb_reload_time)


## Gives back the bomb slot that would come back soonest.
func free_bomb_slot() -> void:
	if not _bomb_reloads.is_empty():
		_bomb_reloads.pop_front()


## For the HUD: how far each reloading slot is, 0 (just used) to 1 (ready),
## soonest first.
func get_bomb_reload_progress() -> Array[float]:
	var progress: Array[float] = []
	for time_left in _bomb_reloads:
		progress.append(1.0 - time_left / maxf(GameSettings.bomb_reload_time, 0.001))
	return progress


## For the HUD: seconds left on a curse - the newest, by default (0 if
## it isn't on the player).
func get_curse_time_left(curse_type: CurseType = CurseType.NONE) -> float:
	if curse_type == CurseType.NONE:
		curse_type = active_curse
	return curses.get(curse_type, 0.0)


## Out of the round without dying - no animation or sound (their controller
## or machine is gone, and the others chose to continue without them).
func leave_round() -> void:
	for body in clones:
		if is_instance_valid(body):
			body.leave_round()
	if not is_in_round():
		return
	has_left = true
	is_alive = false
	is_respawning = false
	visible = false
	Log.info(_tag(), "Left the round")
	if arena:
		arena.report("death", { "player": get_player_id(), "kind": "left" })
	died.emit(self)


## Out of the round. by_falling: fell into a hole (a different sound).
## With a life to spare: out for a moment (see _lose_life) instead. With
## another body still in play (see clones), just this body's gone.
func kill(by_falling := false) -> void:
	if not is_alive:
		return
	if bodies().any(func(body: Player) -> bool: return body != self and body.is_in_round()):
		_lose_body(by_falling)
		return
	if root().lives > 1:
		_lose_life(by_falling)
		return
	if items:
		items.on_death()
	is_alive = false
	visible = false
	Arena.play_sound_everywhere_in(arena, &"player_fall" if by_falling else &"player_death")
	Log.info(_tag(), "Killed!")
	died.emit(self)


## Killed with a life to spare: one less, and out of sight (the death
## animation plays as usual) - keeping their power-ups and items; curses
## and blessings are over. The host brings them back after
## GameSettings.lives_respawn_delay (Arena.respawn_player).
func _lose_life(by_falling: bool) -> void:
	root().lives -= 1
	is_alive = false
	is_respawning = true
	visible = false
	if items and items.is_aiming():
		items.cancel_aim()
	curses.clear()
	blessings.clear()
	poison = 0.0
	speed_boost_time = 0.0
	daze_time = 0.0
	daze_build = 0.0
	velocity = Vector2.ZERO
	Arena.play_sound_everywhere_in(arena, &"player_fall" if by_falling else &"player_death")
	Log.info(_tag(), "Lost a life - %d left" % root().lives)
	life_lost.emit(self)
	if arena and arena.authority:
		GameClock.timer(self, GameSettings.lives_respawn_delay).timeout.connect(func() -> void:
			if is_instance_valid(arena):
				arena.respawn_player(self))


## The frame this body last stood still for its item (see _body_holds_still).
var _held_still_frame := -1


## Another body of theirs is aiming an item or steering its laser (or was,
## at the start of this frame - before it fired): this one waits.
func _body_holds_still() -> bool:
	if clones.is_empty() and not is_clone():
		return false
	var frame := GameClock.step_number(self)
	for body in bodies():
		if body != self and body.is_alive and body.items \
				and (body.items.holds_still() or body._held_still_frame == frame):
			return true
	return false


## The original body (itself, if it's no clone - see clones).
func root() -> Player:
	return clone_of if is_instance_valid(clone_of) else self


func is_clone() -> bool:
	return is_instance_valid(clone_of)


## Every body of this player: the original, then the clones.
func bodies() -> Array[Player]:
	var original := root()
	var result: Array[Player] = [original]
	for body in original.clones:
		if is_instance_valid(body):
			result.append(body)
	return result


## Clones still in play (not dead).
func clones_in_round() -> Array[Player]:
	return root().clones.filter(func(body: Player) -> bool:
		return is_instance_valid(body) and body.is_in_round())


## The player is still in the round: some body of theirs is.
func team_in_round() -> bool:
	return bodies().any(func(body: Player) -> bool: return body.is_in_round())


## The body that stands for them (HUD, camera): the original while it's in,
## else the first clone that is.
func active_body() -> Player:
	for body in bodies():
		if body.is_in_round():
			return body
	return root()


## `id` is one of this player's bodies' (their bombs are their own).
func is_own_id(id: int) -> bool:
	return bodies().any(func(body: Player) -> bool: return body.player_id == id)


## Still in the round: alive - or for now out of sight, coming back from a
## lost life (is_respawning), or up in the air (is_airborne).
func is_in_round() -> bool:
	return is_alive or is_respawning or is_airborne


## Flung by the launch pad on `pad` (Arena.launch_player): onto the pad,
## squashing, then high up - flailing, panicking - and down on `target`.
## Up there nothing can touch them (they're out of play: not is_alive),
## and they've no controls.
func launch_to(pad: Vector2i, target: Vector2i) -> void:
	if is_airborne:
		return
	is_airborne = true
	is_alive = false
	velocity = Vector2.ZERO
	if items and items.is_aiming():
		items.cancel_aim()
	stop_idling()
	_sprite.panic = true
	var shadow := Node2D.new()
	shadow.name = "LaunchShadow"
	shadow.show_behind_parent = true
	add_child(shadow)
	var ground_z := z_index
	var pad_center := Grid.grid_to_world(pad)
	var to := Grid.grid_to_world(target)
	var distance := pad_center.distance_to(to)
	var duration := LAUNCH_TIME + distance * LAUNCH_TIME_PER_PX
	var height := LAUNCH_HEIGHT + distance * LAUNCH_HEIGHT_PER_PX
	var tween := GameClock.tween(self)
	tween.tween_property(self, "position", pad_center, LAUNCH_WIND_UP)
	tween.parallel().tween_property(_sprite, "scale", Vector2(1.25, 0.7), LAUNCH_WIND_UP)
	tween.tween_callback(func() -> void:
		z_index = LAUNCH_Z
		Arena.play_sound_in(arena, &"player_flung"))
	tween.tween_method(func(t: float) -> void:
		position = pad_center.lerp(to, t)
		var arc := sin(t * PI)
		_sprite.position = Vector2(0, -arc * height)
		_sprite.scale = Vector2.ONE * (1.0 + arc * 0.5)
		# Flailing: rocking side to side, faster at the top.
		_sprite.rotation = sin(t * TAU * 3.0) * 0.4 * (0.3 + arc)
		shadow.scale = Vector2.ONE * (1.0 - arc * 0.45)
		shadow.modulate.a = 1.0 - arc * 0.35, 0.0, 1.0, duration)
	tween.tween_callback(func() -> void:
		shadow.queue_free()
		z_index = ground_z
		_land_launch(target))
	shadow.draw.connect(func() -> void:
		shadow.draw_set_transform(Vector2(0, _hitbox_radius() * 0.6), 0.0, Vector2(1.0, 0.45))
		shadow.draw_circle(Vector2.ZERO, _hitbox_radius(), Color(0, 0, 0, 0.55)))
	shadow.queue_redraw()


## Down from a launch pad's lob, on `target`: back in play.
func _land_launch(target: Vector2i) -> void:
	_sprite.position = Vector2.ZERO
	_sprite.rotation = 0.0
	_sprite.panic = false
	var squash := GameClock.tween(self)
	_sprite.scale = Vector2(1.3, 0.75)
	squash.tween_property(_sprite, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	is_airborne = false
	if has_left:
		return
	is_alive = true
	spawn_at(target)
	target_position = position
	_arrived_at = target
	Arena.play_sound_in(arena, &"player_land")
	if arena:
		arena.on_player_landed(self, target)


## The force field flung a bomb away: it flashes.
func show_force_field_push() -> void:
	if _sprite:
		_sprite.push_force_field()


## Killed with another body still in play (see clones): this one's gone -
## nothing it had drops, and the player plays on with the others.
func _lose_body(by_falling: bool) -> void:
	if items:
		items.on_death()
		items.dropped.clear()
	is_alive = false
	visible = false
	Arena.play_sound_everywhere_in(arena, &"player_fall" if by_falling else &"player_death")
	Log.info(_tag(), "Lost a body - playing on with the others")
	body_lost.emit(self)


## Back after losing a life (see _lose_life), on `cell`, safe from harm
## for a moment (GameSettings.lives_respawn_invulnerability).
func respawn_at(cell: Vector2i) -> void:
	if not is_respawning:
		return
	is_respawning = false
	is_alive = true
	visible = true
	spawn_at(cell)
	_escape_cell = Vector2i(-1, -1)
	make_invulnerable(GameSettings.lives_respawn_invulnerability)
	Log.info(_tag(), "Respawned at %s" % cell)
	respawned.emit(self)


## How long a curse lasts (GameSettings.curse_<name>_duration).
static func curse_duration(curse_type: CurseType) -> float:
	return GameSettings.get("curse_%s_duration" % (CurseType.keys()[curse_type] as String).to_lower())


## How long a blessing lasts (GameSettings.blessing_<name>_duration).
static func blessing_duration(blessing_type: BlessingType) -> float:
	return GameSettings.get("blessing_%s_duration" % (BlessingType.keys()[blessing_type] as String).to_lower())


## Blessed, with GameSettings.blessed_ignore_curses on: no curse sticks.
func can_take_curse() -> bool:
	return not (GameSettings.blessed_ignore_curses and has_active_blessing())


## Cursed, with GameSettings.cursed_ignore_blessings on: no blessing sticks.
func can_take_blessing() -> bool:
	return not (GameSettings.cursed_ignore_blessings and has_active_curse())


## The curse, instead of any the player had (for its duration).
func apply_curse(curse_type: CurseType) -> void:
	curses.clear()
	add_curse(curse_type)


## The curse on top of any the player has (stacking - see
## GameSettings.curse_when_cursed). The same curse again lasts longer: its
## time adds up.
func add_curse(curse_type: CurseType, seconds := -1.0) -> void:
	if seconds < 0.0:
		seconds = curse_duration(curse_type)
	var left: float = curses.get(curse_type, 0.0)
	curses.erase(curse_type)  # (it's the newest now)
	curses[curse_type] = left + seconds
	if curse_type == CurseType.BOMBS and left <= 0.0:
		_curse_bomb_timer = 0.0
	if curse_type == CurseType.LEAKY and left <= 0.0:
		_leak_timer = GameSettings.curse_leaky_interval
	Log.info(_tag(), "Curse applied: %s" % CurseType.keys()[curse_type])


## Takes every curse off the player.
func clear_curses() -> void:
	curses.clear()
	_curse_bomb_timer = 0.0
	_leak_timer = 0.0


## Touched a cursed player (see Arena._spread_curses): their curses, each on
## a timer of our own - each curse's full duration, however long
## the carrier has left.
func catch_curse(carrier: Player) -> void:
	curses.clear()
	for curse_type: CurseType in carrier.curses:
		curses[curse_type] = curse_duration(curse_type)
	_curse_bomb_timer = 0.0
	_leak_timer = GameSettings.curse_leaky_interval
	Arena.play_sound_in(arena, Powerup.pickup_sound(Powerup.type_for_curse(active_curse)))
	Log.info(_tag(), "Caught the curse from Player %d" % carrier.get_player_id())


func has_active_curse() -> bool:
	return not curses.is_empty()


func has_curse(curse_type: CurseType) -> bool:
	return curses.has(curse_type)


## The blessing, instead of any the player had (for its duration). A ghost that loses it this way must
## still become solid where they are (see _end_ghost).
func apply_blessing(blessing_type: BlessingType) -> void:
	var was_ghost := has_blessing(BlessingType.GHOST)
	blessings.clear()
	add_blessing(blessing_type)
	if was_ghost and blessing_type != BlessingType.GHOST:
		_end_ghost()


## The blessing on top of any the player has (stacking - see
## GameSettings.blessing_when_blessed). The same blessing again lasts
## longer: its time adds up.
func add_blessing(blessing_type: BlessingType, seconds := -1.0) -> void:
	if seconds < 0.0:
		seconds = blessing_duration(blessing_type)
	var left: float = blessings.get(blessing_type, 0.0)
	blessings.erase(blessing_type)  # (it's the newest now)
	blessings[blessing_type] = left + seconds
	if blessing_type == BlessingType.BLINK:
		blink_charges = GameSettings.blessing_blink_charges
	Log.info(_tag(), "Blessing: %s" % BlessingType.keys()[blessing_type])


## Blessings are catching (GameSettings.blessings_spread): `carrier`'s
## blessings, on a full timer of our own (all but ghost - see
## Arena._spread_blessings).
func catch_blessing(carrier: Player) -> void:
	for blessing_type: BlessingType in carrier.blessings:
		if blessing_type != BlessingType.GHOST:
			add_blessing(blessing_type)
	if has_active_blessing():
		Arena.play_sound_in(arena, Powerup.pickup_sound(Powerup.type_for_blessing(active_blessing)))
		Log.info(_tag(), "Caught the blessing from Player %d" % carrier.get_player_id())


## True while the blessing is on them and working - an EMP switches all but
## a ghost's off, with GameSettings.curse_emp_blessings_items (their time
## still runs).
func has_blessing(blessing_type: BlessingType) -> bool:
	if blessing_type != BlessingType.GHOST and is_emp_switched_off():
		return false
	return blessings.has(blessing_type)


## An EMP has switched their blessings and items off
## (GameSettings.curse_emp_blessings_items).
func is_emp_switched_off() -> bool:
	return GameSettings.curse_emp_blessings_items and has_curse(CurseType.EMP)


func has_active_blessing() -> bool:
	return not blessings.is_empty()


## Seconds left on a blessing - the newest, by default (0 if it isn't on
## the player).
func get_blessing_time_left(blessing_type: BlessingType = BlessingType.NONE) -> float:
	if blessing_type == BlessingType.NONE:
		blessing_type = active_blessing
	return blessings.get(blessing_type, 0.0)


## Takes a blessing off the player (its time is up, or blink's jumps are).
## A ghost becomes solid again - or dies, if they're inside a wall.
func end_blessing(blessing_type: BlessingType) -> void:
	if not blessings.has(blessing_type):
		return
	blessings.erase(blessing_type)
	Log.info(_tag(), "Blessing over: %s" % BlessingType.keys()[blessing_type])
	Arena.play_sound_in(arena, &"blessing_end")
	if blessing_type == BlessingType.GHOST:
		_end_ghost()


## True while the player floats as a ghost (see BlessingType.GHOST).
func is_ghost() -> bool:
	return has_blessing(BlessingType.GHOST)


## A ghost could become solid where they are: a tile to stand on (floor,
## ice, a belt, a teleporter pad, a power-up's or a bomb's tile) - not a
## wall, a crate, a hole, a warp field or fire.
func can_become_solid() -> bool:
	if not arena:
		return true
	return (arena.is_tile_walkable(grid_pos) or arena.has_bomb_at(grid_pos)) \
		and not arena.is_hole(grid_pos) and not arena.is_burning(grid_pos) and not arena.is_warp(grid_pos)


## Interact button, in this order: a ghost on a tile they can stand on
## becomes solid now; a chomper stops chomping (if the rules let them -
## GameSettings.blessing_chomp_can_end); otherwise their item is used (see
## ItemUser.interact).
func use_interact() -> void:
	stop_idling()
	if is_ghost():
		if can_become_solid():
			end_blessing(BlessingType.GHOST)
		else:
			Arena.play_sound_in(arena, &"ui_error")
		return
	if has_blessing(BlessingType.CHOMP) and GameSettings.blessing_chomp_can_end:
		end_blessing(BlessingType.CHOMP)
		return
	items.interact()


## Just put down a teleporter pad (a portal) where they stand: it doesn't
## send them off before they've stepped off it.
func mark_arrived(cell: Vector2i) -> void:
	_arrived_at = cell


## True while nothing can hurt them (see invulnerable_time).
func is_invulnerable() -> bool:
	return invulnerable_time > 0.0


## Nothing can hurt them for `seconds` (or longer, if they had more left).
func make_invulnerable(seconds: float) -> void:
	invulnerable_time = maxf(invulnerable_time, seconds)


## No longer a ghost: solid again where they are - any bomb they're over
## lets them walk off it, a teleporter pad sends them on at once - or,
## inside a wall or crate, in a warp field, over a hole or in fire, that's
## the end of them.
func _end_ghost() -> void:
	blessings.erase(BlessingType.GHOST)
	if not arena or not is_alive:
		return
	if arena.is_hole(grid_pos):
		_check_hole()
		return
	if not can_become_solid():
		Log.info(_tag(), "Stuck in a wall at %s when the ghost wore off" % grid_pos)
		arena.kill_player(self, Vector2.ZERO)
		return
	velocity = Vector2.ZERO
	position = _clamp_to_walls(position)
	_push_out_of_corners()
	_passable_bombs.clear()
	for bomb: Bomb in arena.ground_bombs():
		if _overlaps_rect(position, bomb.get_hitbox_rect()):
			_passable_bombs.append(bomb)
	_seen_bombs.clear()
	_arrived_at = Vector2i(-1, -1)
	if arena.get_teleporter_id(grid_pos) >= 0 and _check_passage(grid_pos, Vector2i.ZERO):
		position = Grid.grid_to_world(grid_pos)  # (sent on through the pad)


## Bomb button: with the throw ability, deflect a bomb flying over our tile
## or throw the bomb we're standing on; otherwise drop a new bomb if we have
## one available. A ghost can't do any of it; a chomper places no bombs.
func use_bomb_action() -> void:
	stop_idling()
	if not arena or is_ghost():
		return
	if can_throw() and arena.deflect_bomb(grid_pos, facing_direction):
		return
	if can_throw() and arena.has_bomb_at(grid_pos):
		arena.throw_bomb(grid_pos, facing_direction)
		return
	if has_curse(CurseType.BOMBS) or _chomps_instead():
		return  # the curse drops our bombs - we can't (see _handle_curse_effects); chompers bite
	_try_place_bomb()


## A chomper bites rather than bombs - unless the rules let them do both
## (GameSettings.blessing_chomp_bombs).
func _chomps_instead() -> bool:
	return has_blessing(BlessingType.CHOMP) and not GameSettings.blessing_chomp_bombs


## A chomper eats the bombs they walk into (GameSettings.blessing_chomp_eats_bombs
## - see Arena._eat_bombs_for_chompers).
func eats_bombs() -> bool:
	return GameSettings.blessing_chomp_eats_bombs and has_blessing(BlessingType.CHOMP)


## Blink: fire would have got us - we teleport to `target` instead (see
## Arena.blink_target).
func blink_to(target: Vector2i) -> void:
	var from := position
	grid_pos = target
	position = Grid.grid_to_world(target)
	_last_shown_position = position
	velocity = Vector2.ZERO
	_arrived_at = target  # (a pad there doesn't send us straight on)
	arena.show_teleport(from, position, self)


## Kick, or a juggernaut (who kicks without it). An EMP switches off kick
## picked up this round.
func can_kick() -> bool:
	var kick := has_kick or (not _ahead.is_empty() and _taken_ahead(Powerup.Type.KICK) > 0)
	return (kick and (GameSettings.starting_has_kick or not has_curse(CurseType.EMP))) \
		or has_blessing(BlessingType.JUGGERNAUT)


## The radar works: they have it (picked up, or built in - see
## has_built_in_radar), and no EMP switched it off.
func has_working_radar() -> bool:
	return (has_radar or has_built_in_radar()) and not has_curse(CurseType.EMP)


## Extra large levels with GameSettings.radar_built_in_extra_large: everyone
## has the radar, for good (it isn't has_radar: nothing can take it, and it
## isn't dropped).
func has_built_in_radar() -> bool:
	return GameSettings.radar_built_in_extra_large and arena != null and arena.extra_large


## Their bombs' fire: piercing, super, across the arena - from the
## blessing, or the power-up (which an EMP switches off, like the others).
func fire_pierces() -> bool:
	return has_blessing(BlessingType.PIERCE) or (has_pierce and not has_curse(CurseType.EMP))


func fire_is_super() -> bool:
	return has_blessing(BlessingType.SUPERBOMB) or (has_superbomb and not has_curse(CurseType.EMP))


func has_max_fire_power() -> bool:
	return has_max_fire and not has_curse(CurseType.EMP)


## Throw - unless an EMP switched off throw picked up this round.
func can_throw() -> bool:
	var throw := has_throw or (not _ahead.is_empty() and _taken_ahead(Powerup.Type.THROW) > 0)
	return throw and (GameSettings.starting_has_throw or not has_curse(CurseType.EMP))


## Bombs they can have out at once: max_bombs - or, with an EMP, no more
## than they started the round with.
func get_max_bombs() -> int:
	var most := max_bombs
	if not _ahead.is_empty():  # (taken ahead of the host - see _act_ahead)
		for i in _taken_ahead(Powerup.Type.EXTRA_BOMB):
			if GameSettings.max_bombs_cap <= 0 or most < GameSettings.max_bombs_cap:
				most += 1
	return mini(most, GameSettings.starting_max_bombs) if has_curse(CurseType.EMP) else most


## Their fire's reach: bomb_range - or, with an EMP, no more than they
## started the round with.
func get_bomb_range() -> int:
	return mini(bomb_range, GameSettings.starting_bomb_range) if has_curse(CurseType.EMP) else bomb_range


## Leaky curse: a power-up popped out of them - they don't have it any more
## (see collected_powerups).
## Takes power-up `type` (a plain one - see collected_powerups), as if
## picked up - with no caps (see Powerup.apply_effect): handed down, not
## found.
func gain_powerup(type: Powerup.Type) -> void:
	match type:
		Powerup.Type.EXTRA_BOMB:
			max_bombs += 1
		Powerup.Type.FIRE_RANGE:
			bomb_range += 1
		Powerup.Type.SPEED:
			speed_bonus += GameSettings.speed_powerup_bonus
		Powerup.Type.KICK:
			has_kick = true
		Powerup.Type.THROW:
			has_throw = true
		Powerup.Type.RADAR:
			has_radar = true
		Powerup.Type.PIERCE:
			has_pierce = true
		Powerup.Type.SUPERBOMB:
			has_superbomb = true
		Powerup.Type.MAX_FIRE:
			has_max_fire = true


func lose_powerup(type: Powerup.Type) -> void:
	match type:
		Powerup.Type.EXTRA_BOMB:
			max_bombs = maxi(max_bombs - 1, 0)
		Powerup.Type.FIRE_RANGE:
			bomb_range = maxi(bomb_range - 1, 1)
		Powerup.Type.SPEED:
			speed_bonus = maxf(speed_bonus - GameSettings.speed_powerup_bonus, 0.0)
		Powerup.Type.KICK:
			has_kick = false
		Powerup.Type.THROW:
			has_throw = false
		Powerup.Type.RADAR:
			has_radar = false
		Powerup.Type.PIERCE:
			has_pierce = false
		Powerup.Type.SUPERBOMB:
			has_superbomb = false
		Powerup.Type.MAX_FIRE:
			has_max_fire = false


## Drops a new bomb on our tile if we have one available (frenzy: always)
## and the tile is free. True if one was dropped.
func _try_place_bomb() -> bool:
	if not arena or not arena.can_place_bomb(grid_pos):
		return false
	var limit := get_max_bombs()
	if has_blessing(BlessingType.FRENZY):
		if GameSettings.blessing_frenzy_bombs <= 0:
			limit = current_bombs + 1  # (no limit)
		else:
			limit += GameSettings.blessing_frenzy_bombs
	if current_bombs >= limit:
		return false
	bomb_placed.emit(grid_pos)  # (the Game puts it there now)
	return arena.has_bomb_at(grid_pos)


## Movement speed in tiles per second: base speed plus SPEED power-ups (none
## with an EMP), or the fixed speed of the speed or sluggish curse (the
## newer one, with both). Someone else's time stop slows us down.
func get_speed() -> float:
	var speed := GameSettings.player_speed + (0.0 if has_curse(CurseType.EMP) else _speed_bonus())
	for curse_type: CurseType in curses:
		if curse_type == CurseType.SPEED:
			speed = GameSettings.curse_speed
		elif curse_type == CurseType.SLUGGISH:
			speed = GameSettings.curse_sluggish_speed
	if arena and arena.is_sticky(grid_pos) and not is_ghost():
		speed *= 1.0 - GameSettings.sticky_slowdown / 100.0  # wading through goo
	if is_speed_boosted():
		speed *= 1.0 + GameSettings.speed_mist_boost / 100.0
	if arena and arena.is_time_stopped_for(self):
		speed *= 1.0 - GameSettings.blessing_time_stop_slowdown / 100.0
	return maxf(speed, 0.1)


## Their SPEED power-ups' bonus - with those taken ahead of the host (see
## _act_ahead), as Powerup.apply_effect adds them.
func _speed_bonus() -> float:
	var bonus := speed_bonus
	if not _ahead.is_empty():
		for i in _taken_ahead(Powerup.Type.SPEED):
			if GameSettings.speed_powerups_cap <= 0 \
					or bonus < (GameSettings.speed_powerups_cap - 0.5) * GameSettings.speed_powerup_bonus:
				bonus += GameSettings.speed_powerup_bonus
	return bonus


## True while speed mist speeds us up: in it, or not long out of it.
func is_speed_boosted() -> bool:
	return speed_boost_time > 0.0 or _mist_here() == LevelData.Tile.SPEED_MIST


## For the sprite: how much of the speed boost is left, 1 (in the mist, or
## just out) to 0 (gone).
func get_speed_boost_left() -> float:
	if _mist_here() == LevelData.Tile.SPEED_MIST:
		return 1.0
	return clampf(speed_boost_time / maxf(GameSettings.speed_mist_linger, 0.001), 0.0, 1.0)


## Applies the invert curse (or daze mist) to an input vector. Both at once
## don't cancel out: turned around is turned around.
func apply_curse_to_direction(direction: Vector2) -> Vector2:
	if has_curse(CurseType.INVERT) or is_dazed():
		return -direction
	return direction


## How far the daze mist has got to us, for the look: [building 0..1 (in
## it, before it turns our controls round), dazed 0..1 (1 while it has us,
## going down to 0 as we get over it out of the mist)].
func daze_look() -> Array[float]:
	var dazed := 0.0
	if is_dazed():
		dazed = 1.0 if daze_time <= 0.0 or GameSettings.daze_mist_linger <= 0.0 \
			else clampf(daze_time / GameSettings.daze_mist_linger, 0.0, 1.0)
	var building := 1.0 if GameSettings.daze_mist_delay <= 0.0 \
		else clampf(daze_build / GameSettings.daze_mist_delay, 0.0, 1.0)
	return [building, dazed]


## Daze mist turns our controls around: in it a while (daze_mist_delay),
## or not long out of it (daze_mist_linger).
func is_dazed() -> bool:
	return daze_time > 0.0 or (_mist_here() == LevelData.Tile.DAZE_MIST and not is_ghost()
		and daze_build >= GameSettings.daze_mist_delay)


## On ice - or anywhere, with the slippery curse.
func is_on_ice() -> bool:
	return has_curse(CurseType.SLIPPERY) or (arena != null and arena.is_ice(grid_pos))


## Snaps a vector to one grid direction along its dominant axis. Ties go to
## the vertical axis, so holding up+right steps up. ZERO stays ZERO.
static func to_cardinal(v: Vector2) -> Vector2i:
	if v.is_zero_approx():
		return Vector2i.ZERO
	if absf(v.y) >= absf(v.x):
		return Vector2i.DOWN if v.y > 0 else Vector2i.UP
	return Vector2i.RIGHT if v.x > 0 else Vector2i.LEFT


## One movement step. input is the wanted direction (length <= 1,
## diagonals allowed). Separate from input reading so tests can drive it.
func walk(input: Vector2, delta: float) -> void:
	if not arena:
		return

	var max_speed := float(Grid.TILE_SIZE) * get_speed()
	# input's length is how hard the player pushes (always 1 on a keyboard,
	# 0..1 on an analog stick); the conveyor push is added on top.
	var target_velocity := input.limit_length(1.0) * max_speed + (_conveyor_push() if not is_ghost() else Vector2.ZERO)
	if is_on_ice() and not is_ghost():
		# Low grip: velocity eases towards the input instead of jumping to it
		# (hardly at all with the slippery curse).
		var grip := GameSettings.curse_slippery_grip if has_curse(CurseType.SLIPPERY) else ICE_GRIP
		velocity = velocity.lerp(target_velocity, 1.0 - exp(-grip * delta))
	else:
		velocity = target_velocity

	if input != Vector2.ZERO:
		facing_direction = to_cardinal(input)
	_update_passable_bombs()
	if velocity.is_zero_approx():
		velocity = Vector2.ZERO
		return

	_move_free(velocity * delta)


# =============================================================================
# PRIVATE - INPUT
# =============================================================================

func _action(action_name: String) -> StringName:
	if not _actions.has(action_name):
		_actions[action_name] = Controls.action(device, action_name)
	return _actions[action_name]


func _device_pressed(action_name: String) -> bool:
	return Input.is_action_just_pressed(_action(action_name))


## This tick's controls (no curse applied): this machine's own devices' -
## or, online on the host, the commands the player's machine sent that are
## due (see InputQueue) - after a guess, from where it began: they go in its
## place (unless something else has moved them since - then the guess stands).
func _take_controls() -> Array[PlayerInput]:
	if not is_local():
		if remote_input.guessed > 0 and remote_input.waiting() > 0:
			if is_alive and position == _guessed_to:
				_restore_movement_state(_before_guess)
			else:
				remote_input.guessed = 0
		return remote_input.take()
	var own: Array[PlayerInput] = [read_device_input()]
	return own


## This machine's keyboard or controller for the player, now: the held
## direction (opposite keys cancel out), bomb and interact pressed this
## frame, and - on a client - an emote picked (see _tick_emote_wheel); what
## a client sends the host. While the keyboard's emote wheel is open the
## movement keys are the wheel's: no direction.
func read_device_input() -> PlayerInput:
	if controller.is_valid():
		return controller.call()
	var held := Vector2.ZERO
	if not _emote_wheel.holds_still():
		held = Input.get_vector(_action("left"), _action("right"), _action("up"), _action("down"))
	var picked := _outgoing_emote
	_outgoing_emote = -1
	return PlayerInput.new(held, _device_pressed("bomb"), _device_pressed("interact"), picked)


## Online, on the host: none of the player's commands is due this tick
## (late - see InputQueue). If they were moving, their last direction
## carries them on - a guess, so they don't stop dead on every screen each
## time a command is late. Only where it does nothing but move them
## (_guessing: no kick, crate smashed, warp, pad or hole - and onto quiet
## floor only, see Arena.is_quiet_floor); a step that would do more isn't
## taken, and they stand still till the real commands come. Those then go
## in the guess's place (see _take_controls), so they end up where their
## machine showed them.
func _guess_step(waiting: bool, delta: float) -> void:
	if waiting or items.holds_still() or velocity == Vector2.ZERO or not remote_input.may_guess():
		remote_input.note_stall()
		return
	var before := _movement_state()
	if remote_input.guessed == 0:
		_before_guess = before
	_guessing = true
	_walk_with_controls(remote_input.held, delta)
	_guessing = false
	if is_alive and (grid_pos == before[2] or arena.is_quiet_floor(grid_pos)):
		remote_input.note_guess()
		_guessed_to = position
	else:
		_restore_movement_state(before)
		remote_input.note_stall(true)


## How they're moving, to come back to (see _guess_step): where, how fast,
## their tile, the way they face, and the bombs they're in or overlapping.
func _movement_state() -> Array:
	return [position, velocity, grid_pos, facing_direction, _passable_bombs.duplicate(),
		_overlapping_bombs.duplicate(), _seen_bombs.duplicate()]


func _restore_movement_state(state: Array) -> void:
	position = state[0]
	velocity = state[1]
	grid_pos = state[2]
	facing_direction = state[3]
	_passable_bombs = state[4].duplicate()
	_overlapping_bombs = state[5].duplicate()
	_seen_bombs = state[6].duplicate()


## Online, on the host: commands from the player's own machine (GameSync -
## [number, PlayerInput] each). They're used as the player's own controls
## would be, one a tick (see InputQueue, _take_controls) - those that come
## while they can't act (the countdown, say) are dropped, not kept for when
## they can. An emote picked shows at once.
func receive_commands(commands: Array, emote_picked := -1) -> void:
	for command: Array in commands:
		remote_input.add(command[0], command[1])
	if emote_picked >= 0:
		emote(emote_picked)


## The next command, for controls fed in one at a time (a test, a tool) -
## see receive_commands.
func receive_input(frame: PlayerInput) -> void:
	remote_input.push(frame)
	if frame.emote >= 0:
		emote(frame.emote)


# =============================================================================
# PRIVATE - FLOORS
# =============================================================================

## Wading through sticky goo: a ring spreads every little way we go.
func _ripple_goo() -> void:
	if arena and arena.is_sticky(Grid.world_to_grid(position)):
		_goo_travel += position.distance_to(_last_goo_position)
		if _goo_travel >= GOO_RIPPLE_EVERY:
			_goo_travel = 0.0
			var heavy := has_blessing(BlessingType.JUGGERNAUT)
			var ripple := GooRipple.new()
			ripple.setup(position + Vector2(0, 14), 1.8 if heavy else 1.0, arena)
			arena.add_visual(ripple)
			if heavy:
				var splash := GooSplash.new()
				splash.setup(position + Vector2(0, 14), arena)
				arena.add_visual(splash)
	else:
		_goo_travel = GOO_RIPPLE_EVERY  # a ripple as soon as we step in
	_last_goo_position = position


## The tile under the player fell away (sudden death): they fall in.
func fall_if_on_hole() -> bool:
	return _check_hole()


## The tile we're on (`cell`) fell away into the void: we have
## GameSettings.void_escape_time to step off it before we fall too. Back on
## it later, it's a hole like any other.
func escape_void(cell: Vector2i) -> void:
	_escape_cell = cell
	_escape_time_left = GameSettings.void_escape_time
	if _escape_time_left <= 0.0:
		_check_hole()


## Counts down the time to step off a tile that fell away under us - and
## we fall if we're still on it when it's up.
func _tick_void_escape(delta: float) -> void:
	if _escape_cell == Vector2i(-1, -1):
		return
	if grid_pos != _escape_cell or is_ghost():
		_escape_cell = Vector2i(-1, -1)  # made it off
		return
	_escape_time_left -= delta
	if _escape_time_left <= 0.0:
		_escape_cell = Vector2i(-1, -1)
		_check_hole()


## Kills the player if they are standing on a hole - unless it just fell
## away under them and they still have time to step off (escape_void).
## Returns true if they fell.
func _check_hole() -> bool:
	if not arena.is_hole(grid_pos) or GameSettings.debug_invincible or is_ghost():
		return false  # (debug menu: invincible players walk over holes; ghosts float)
	if grid_pos == _escape_cell and _escape_time_left > 0.0:
		return false
	Log.info(_tag(), "Fell into hole at %s" % grid_pos)
	kill(true)  # out of the game right away; the fall is only an animation
	arena.add_effect(FallEffect.for_player(self, grid_pos))
	arena.report("death", { "player": get_player_id(), "kind": "hole", "cell": grid_pos })
	return true


# =============================================================================
# PRIVATE - MOVEMENT
# =============================================================================

## Walks the way `held` (the controls) says - turned round by the invert
## curse or daze mist. With the autorun curse, no input is still on the way
## they face.
func _walk_with_controls(held: Vector2, delta: float) -> void:
	var input := apply_curse_to_direction(held)
	if has_curse(CurseType.AUTORUN) and input.is_zero_approx():
		input = Vector2(facing_direction)
	walk(input, delta)


## Constant push (px/s) from a conveyor in the player's cell, or ZERO.
func _conveyor_push() -> Vector2:
	# Follows the belt round curves (see Conveyor).
	return arena.get_conveyor_flow(position) * GameSettings.conveyor_player_push * Grid.TILE_SIZE


## Moves by motion in small steps, one axis at a time. Moving each axis
## separately is what lets the player slide along a wall when pushing into
## it diagonally: the blocked axis stops, the other one keeps going.
func _move_free(motion: Vector2) -> void:
	var steps := maxi(1, ceili(motion.length() / MAX_STEP))
	var step := motion / steps
	for i in steps:
		_move_axis(Vector2(step.x, 0.0))
		_move_axis(Vector2(0.0, step.y))
		_push_out_of_corners()
		if not is_alive:
			return


func _move_axis(motion: Vector2) -> void:
	if motion == Vector2.ZERO:
		return
	var wanted := position + motion
	var allowed := _collide_with_bombs(_clamp_to_walls(wanted), motion)
	if not allowed.is_equal_approx(wanted) and has_blessing(BlessingType.JUGGERNAUT) and arena.authority \
			and not _guessing:
		# Ran into a crate: smash it (we stop here this time).
		var ahead := grid_pos + to_cardinal(motion)
		if arena.get_cell_type(ahead) == Arena.CellType.SOFT_BLOCK:
			arena.smash_block(ahead)
	# Blocked: lose the speed along that axis (matters on ice).
	if not is_equal_approx(allowed.x, wanted.x):
		velocity.x = 0.0
	if not is_equal_approx(allowed.y, wanted.y):
		velocity.y = 0.0
	position = allowed
	_update_free_cell()


## Keeps grid_pos in sync with the pixel position. (A client moving its own
## player - see predict - leaves where a warp, pad or hole takes them to the
## host; a guess - see _guess_step - goes nowhere such.)
func _update_free_cell() -> void:
	var cell := Grid.world_to_grid(position)
	if is_ghost():
		if arena.is_in_bounds(cell):
			grid_pos = cell  # (floating: nothing on the floor does anything)
		return
	if cell != grid_pos and (arena.is_tile_walkable(cell) or _has_passable_bomb_at(cell)):
		var came_from := grid_pos
		grid_pos = cell
		if _guessing:
			return
		if not arena.authority:
			if predicted:
				_pass_ahead(came_from)
			return
		if arena.is_warp(cell) and not arena.is_warp(came_from):
			_warp_freely(came_from)
		elif _check_passage(came_from, cell - came_from):
			position = Grid.grid_to_world(grid_pos)
		_check_hole()


## Predicted: just stepped into grid_pos from `came_from` - through a warp
## field (it goes the same way everywhere: see Arena.warp_path), or off a
## teleporter pad with just the one pad to come out on, as the host will
## (see Arena.sure_passage_exit). Anywhere else it may send them - a pick of
## pads - the host does, and we're shown there when it says.
func _pass_ahead(came_from: Vector2i) -> void:
	if arena.is_warp(grid_pos) and not arena.is_warp(came_from):
		_warp_freely(came_from)
		return
	if grid_pos == _arrived_at:
		return
	_arrived_at = Vector2i(-1, -1)
	var step := (grid_pos - came_from).clampi(-1, 1)
	var exit := arena.sure_passage_exit(grid_pos, came_from, step)
	if exit == Arena.NO_EXIT:
		return
	var half := Vector2(step) * Grid.TILE_SIZE * 0.5 if arena.is_warp(grid_pos) else Vector2.ZERO
	var from := position
	grid_pos = exit
	_show_teleport_ahead(from, Grid.grid_to_world(exit) - half)
	if arena.get_teleporter_id(exit) >= 0:
		_arrived_at = exit
	position = Grid.grid_to_world(grid_pos)


## Predicted: we're seen going through, now - once (not again as our
## commands are gone over: see reconcile; nor when the host's showing of it
## comes - see took_teleport_ahead).
func _show_teleport_ahead(from: Vector2, to: Vector2, bounces := PackedVector2Array()) -> void:
	if _replaying:
		return
	arena.show_teleport(from, to, self, bounces)
	_teleports_ahead.append(Time.get_ticks_msec() / 1000.0)


## Predicted: the host's showing of us going through a warp field or
## teleporter - true if we were shown it ahead (not long ago: see
## Arena.AHEAD_TIME), so it isn't shown again.
func took_teleport_ahead() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	while not _teleports_ahead.is_empty() and _teleports_ahead[0] < now - Arena.AHEAD_TIME:
		_teleports_ahead.pop_front()
	if _teleports_ahead.is_empty():
		return false
	_teleports_ahead.pop_front()
	return true


## Into a warp field: straight through along the way we're
## actually moving - at an angle too - bouncing off its edges where they're
## blocked, out where that line leaves the field (Arena.warp_path). Speed
## carries on, in the way we came out.
func _warp_freely(came_from: Vector2i) -> void:
	var direction := velocity if velocity.length() > 1.0 else Vector2(grid_pos - came_from)
	var path := arena.warp_path(position, direction, _hitbox_radius() + 1.0)
	if path.is_empty():
		return  # no way out at all: just floor to stand on
	var entry := position  # where we crossed into the field
	var exit := path[path.size() - 1]
	if path.size() > 2:  # bounced: now heading the way the last leg goes
		velocity = (exit - path[path.size() - 2]).normalized() * velocity.length()
	position = exit
	grid_pos = Grid.world_to_grid(exit)
	position = _clamp_to_walls(position)
	_push_out_of_corners()
	if arena.authority:
		arena.show_teleport(entry, exit, self, path.slice(1, path.size() - 1))
	else:
		_show_teleport_ahead(entry, exit, path.slice(1, path.size() - 1))


## Just stepped into grid_pos from `came_from`: a warp field or teleporter
## pad sends us on (see Arena.passage_exit). Returns true if it did -
## grid_pos is then where we came out.
func _check_passage(came_from: Vector2i, direction: Vector2i) -> bool:
	if grid_pos != _arrived_at:
		_arrived_at = Vector2i(-1, -1)  # moved on from the pad we came out on
	else:
		return false
	var step := direction.clampi(-1, 1)
	var exit := arena.passage_exit(grid_pos, came_from, step, false)
	if exit == Arena.NO_EXIT:
		return false
	# Seen going in where we are, and coming out at the field's far edge - or
	# on the pads themselves.
	var half := Vector2(step) * Grid.TILE_SIZE * 0.5 if arena.is_warp(grid_pos) else Vector2.ZERO
	var from := position
	grid_pos = exit
	arena.show_teleport(from, Grid.grid_to_world(exit) - half, self)
	if arena.get_teleporter_id(exit) >= 0:
		_arrived_at = exit
	return true


## Standing on a teleporter pad for GameSettings.teleporter_resend_time
## seconds in a row sends us on again - even from the pad we came out on, so
## a pad walled in by blocks can't trap us.
func _tick_teleporter_wait(delta: float) -> void:
	if not is_alive or is_ghost() or GameSettings.teleporter_resend_time <= 0.0 \
			or arena.get_teleporter_id(grid_pos) < 0:
		_pad_time = 0.0
		_pad_cell = Vector2i(-1, -1)
		return
	if grid_pos != _pad_cell:
		_pad_cell = grid_pos
		_pad_time = 0.0
	_pad_time += delta
	if _pad_time < GameSettings.teleporter_resend_time:
		return
	_pad_time = 0.0
	_arrived_at = Vector2i(-1, -1)
	if _check_passage(grid_pos, Vector2i.ZERO):
		velocity = Vector2.ZERO
		position = Grid.grid_to_world(grid_pos)


## True if a wall-like tile (not a bomb) blocks the cell. Bombs are handled
## separately by _collide_with_bombs, using their own hitboxes. A ghost is
## only kept inside the arena.
func _is_wall(cell: Vector2i) -> bool:
	if is_ghost():
		return not arena.is_in_bounds(cell)
	return not arena.is_tile_walkable(cell) and not arena.has_bomb_at(cell)


## Keeps the hitbox circle out of any wall next to grid_pos
## (the four sides; corners are handled by _push_out_of_corners).
func _clamp_to_walls(new_pos: Vector2) -> Vector2:
	var r := _hitbox_radius()
	var ts := float(Grid.TILE_SIZE)
	var result := new_pos

	if _is_wall(grid_pos + Vector2i.RIGHT):
		result.x = minf(result.x, (grid_pos.x + 1) * ts - r)
	if _is_wall(grid_pos + Vector2i.LEFT):
		result.x = maxf(result.x, grid_pos.x * ts + r)
	if _is_wall(grid_pos + Vector2i.DOWN):
		result.y = minf(result.y, (grid_pos.y + 1) * ts - r)
	if _is_wall(grid_pos + Vector2i.UP):
		result.y = maxf(result.y, grid_pos.y * ts + r)
	return result


## Pushes the hitbox off the corner of any diagonal wall. Besides preventing
## overlap, this rounds the player around corners when they're slightly
## misaligned with a corridor.
func _push_out_of_corners() -> void:
	var r := _hitbox_radius()
	for diagonal: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		if not _is_wall(grid_pos + diagonal):
			continue
		var corner := Grid.grid_to_world(grid_pos) + Vector2(diagonal) * Grid.TILE_SIZE * 0.5
		var offset := position - corner
		var distance := offset.length()
		if distance > 0.0 and distance < r:
			position = corner + offset / distance * r


# =============================================================================
# PRIVATE - MOVEMENT: BOMBS
# =============================================================================

func _hitbox_radius() -> float:
	return GameSettings.player_hitbox_size * 0.5


## True if the hitbox circle at center overlaps rect by more than `margin` px.
func _overlaps_rect(center: Vector2, rect: Rect2, margin := 0.0) -> bool:
	var r := _hitbox_radius() - margin
	return center.distance_squared_to(center.clamp(rect.position, rect.end)) < r * r


## A bomb that appears on top of the player - placed under them, landed
## (thrown, lobbed, from the sky) or teleported onto them - is passable
## until the player is clear of it. Only appearing counts: a bomb that's
## already lying there and ends up overlapping the player any other way -
## sliding up next to them (it stops in the middle of its tile, which part
## of them may be on), or the player pushed into it (off a wall corner, at
## speed) - is tracked instead (_overlapping_bombs): moving towards it kicks
## it, moving away or along it is free (see _collide_with_bombs). Bombs the
## player has fully left become solid.
func _update_passable_bombs() -> void:
	var still_passable: Array[Bomb] = []
	# Untyped loop variable: the list can hold bombs that have exploded since
	# (freed), and putting a freed object into a typed variable is an error.
	for item: Variant in _passable_bombs:
		if is_instance_valid(item) and not item.is_queued_for_deletion() \
				and _overlaps_rect(position, (item as Bomb).get_hitbox_rect()):
			still_passable.append(item)
	_passable_bombs = still_passable
	var on_ground := arena.bumpable_bombs()
	var seen := {}
	for bomb in on_ground:
		seen[bomb] = bomb.teleports
		var appeared: bool = not _seen_bombs.has(bomb) or _seen_bombs[bomb] != bomb.teleports
		# The 0.5 px margin ignores the exact touch left by our own collision response.
		if appeared and bomb not in _passable_bombs and _overlaps_rect(position, bomb.get_hitbox_rect(), 0.5):
			_passable_bombs.append(bomb)
	_seen_bombs = seen
	var overlapping: Array[Bomb] = []
	for bomb in on_ground:
		if bomb not in _passable_bombs and _overlaps_rect(position, bomb.get_hitbox_rect(), 0.5):
			overlapping.append(bomb)
	_overlapping_bombs = overlapping


## True if our body overlaps `rect` (arena pixels) - just touching doesn't count.
func overlaps_rect(rect: Rect2) -> bool:
	return _overlaps_rect(position, rect, 0.5)



func _has_passable_bomb_at(cell: Vector2i) -> bool:
	return arena.has_bomb_at(cell) and arena.bombs[cell] in _passable_bombs


## Stops the hitbox at solid bombs. A bomb is kicked when the player runs into
## it (in any direction, diagonals included), it isn't already moving and
## there is room behind it. The kick direction comes only from the side the
## player hit it from, not from the input or velocity. Kickable and sliding bombs don't round the
## player around their corners (that would jerk the player sideways);
## other bombs do.
## A bomb we're already overlapping (_overlapping_bombs - motion is along
## one axis): moving towards it kicks it (and doesn't take us further in);
## without kick, or with nowhere for it to go, we just don't get further in.
## Moving away from it or along it is free.
func _collide_with_bombs(new_pos: Vector2, motion: Vector2) -> Vector2:
	if is_ghost():
		return new_pos
	var r := _hitbox_radius()
	var result := new_pos
	var sapper := has_blessing(BlessingType.SAPPER)
	for bomb: Bomb in arena.bumpable_bombs():
		if bomb in _passable_bombs or (sapper and not is_own_id(bomb.owner_id)) or eats_bombs():
			continue  # (a sapper walks over others' bombs, a chomper eats them - see Arena)
		if bomb in _overlapping_bombs:
			var toward := to_cardinal(bomb.position - position)
			if Vector2(toward).dot(motion) > 0.0:
				if _can_kick(bomb, toward) and arena.authority and not _guessing:
					arena.kick_bomb(bomb.grid_pos, toward, GameSettings.kick_distance)
				elif _can_kick(bomb, toward) and _kicks_ahead():
					arena.predict_kick(bomb, toward)
				result = position  # this step along this axis is off
			continue
		var rect := bomb.get_hitbox_rect()
		if not _overlaps_rect(result, rect):
			continue

		var hit_direction := to_cardinal(bomb.position - result)
		if _can_kick(bomb, hit_direction):
			if arena.authority and not _guessing:
				arena.kick_bomb(bomb.grid_pos, hit_direction, GameSettings.kick_distance)
			elif _kicks_ahead():  # (our own, on a client: shown now - the host kicks it too)
				arena.predict_kick(bomb, hit_direction)
			result = _stop_along_axis(result, rect, motion, r)
		elif bomb.is_moving:
			# Following a sliding bomb: just stay behind it.
			result = _stop_along_axis(result, rect, motion, r)
		else:
			var closest := result.clamp(rect.position, rect.end)
			var offset := result - closest
			if offset == Vector2.ZERO:
				result = _stop_along_axis(result, rect, motion, r)
			else:
				result = closest + offset.normalized() * r
	return result


## Predicted, a new command (not one gone over again): a kick is shown at
## once (see Arena.predict_kick).
func _kicks_ahead() -> bool:
	return predicted and not arena.authority and not _replaying


func _can_kick(bomb: Bomb, direction: Vector2i) -> bool:
	return can_kick() and not bomb.is_moving \
		and arena.can_bomb_move_to(bomb.grid_pos + direction)


## Moves pos back along the motion's axis only, until the circle just touches
## rect. The other coordinate is left alone, so there is no sideways push.
static func _stop_along_axis(pos: Vector2, rect: Rect2, motion: Vector2, r: float) -> Vector2:
	var axis := 0 if motion.x != 0.0 else 1
	var other := 1 - axis
	var closest := pos.clamp(rect.position, rect.end)
	var side_gap := pos[other] - closest[other]
	var along := sqrt(maxf(r * r - side_gap * side_gap, 0.0))
	var edge := rect.position[axis] if motion[axis] > 0.0 else rect.end[axis]
	var result := pos
	result[axis] = edge - signf(motion[axis]) * along
	return result


# =============================================================================
# PRIVATE - MISTS
# =============================================================================

const POISON_EPSILON := 0.0001


func _mist_here() -> int:
	return arena.get_mist(grid_pos) if arena else LevelData.Tile.EMPTY


## The mist in our cell (grid_pos, like every other rule): speed mist tops
## up the boost, poison mist poisons us more, and out of it we get better.
func _tick_mists(delta: float) -> void:
	var mist := _mist_here() if not is_ghost() else LevelData.Tile.EMPTY
	if mist == LevelData.Tile.SPEED_MIST:
		speed_boost_time = GameSettings.speed_mist_linger
	else:
		speed_boost_time = maxf(0.0, speed_boost_time - delta)
	if mist == LevelData.Tile.DAZE_MIST:
		daze_build = minf(daze_build + delta, GameSettings.daze_mist_delay)
		if daze_build >= GameSettings.daze_mist_delay:
			daze_time = GameSettings.daze_mist_linger
	else:
		daze_build = maxf(0.0, daze_build - delta)
		daze_time = maxf(0.0, daze_time - delta)
	if mist == LevelData.Tile.POISON_MIST:
		poison += delta / maxf(GameSettings.poison_mist_time, 0.01)
	else:
		poison -= delta / maxf(GameSettings.poison_recovery_time, 0.01)
	# Snapped at the ends, so adding up small steps can't fall just short.
	poison = 1.0 if poison > 1.0 - POISON_EPSILON else 0.0 if poison < POISON_EPSILON else poison
	if poison >= 1.0 and arena:
		arena.poison_player(self)


# =============================================================================
# PRIVATE - CURSES
# =============================================================================

## Slots come back - slower with the slow reload curse.
func _tick_bomb_reloads(delta: float) -> void:
	if has_curse(CurseType.SLOW_RELOAD):
		delta /= maxf(GameSettings.curse_slow_reload_factor, 1.0)
	for i in _bomb_reloads.size():
		_bomb_reloads[i] -= delta
	while not _bomb_reloads.is_empty() and _bomb_reloads[0] <= 0.0:
		_bomb_reloads.pop_front()


## Each curse wears off on its own.
func _tick_curse(delta: float) -> void:
	for curse_type: CurseType in curses.keys():
		curses[curse_type] -= delta
		if curses[curse_type] <= 0.0:
			Log.info(_tag(), "Curse expired: %s" % CurseType.keys()[curse_type])
			Arena.play_sound_in(arena, &"curse_end")
			curses.erase(curse_type)
			if curse_type == CurseType.BOMBS:
				_curse_bomb_timer = 0.0
			if curse_type == CurseType.LEAKY:
				_leak_timer = 0.0


## Every machine: blessings that show in footsteps (`moved`: px since last
## frame) - a juggernaut's stomps, left foot and right, shake the ground
## (and the screen), a fire walker leaves embers drifting behind, a chomper
## chomps away. The host's
## sounds reach everyone (see Arena.play_sound).
func _footsteps(moved: float) -> void:
	if not arena or moved > Grid.TILE_SIZE or not has_active_blessing():
		return  # (a jump further than a tile is a teleport, not a step)
	var feet := position + Vector2(0, _hitbox_radius() * 0.6)
	if has_blessing(BlessingType.MAX_FIRE):
		_ember_travel += moved
		if _ember_travel >= EMBERS_EVERY:
			_ember_travel = 0.0
			var embers := FireFootprint.new()
			embers.setup(feet, _motion_direction)
			arena.add_visual(embers)
	_step_travel += moved
	if _step_travel < FOOTSTEP_EVERY:
		return
	_step_travel = 0.0
	_steps += 1
	if has_blessing(BlessingType.JUGGERNAUT):
		# Left foot, right foot: either side of the way they're going.
		var side := _motion_direction.orthogonal() * (1.0 if _steps % 2 == 0 else -1.0)
		var tremor := TremorEffect.new()
		tremor.setup(feet + side * _hitbox_radius() * 0.45)
		arena.add_visual(tremor)
		arena.shake(2.5)
		_sprite.stomp()
		if _steps % STOMP_SOUND_EVERY_STEPS == 0:
			Arena.play_sound_in(arena, &"juggernaut_step")
	if has_blessing(BlessingType.MAX_FIRE) and _steps % FIRE_SOUND_EVERY_STEPS == 0:
		Arena.play_sound_in(arena, &"fire_step")
	if has_blessing(BlessingType.CHOMP):
		Arena.play_sound_in(arena, &"chomp_step")


## Host: blessings that hum along while they last - a ticking clock, a
## magnet's hum, a lucky chime, a ghost's moan, a drill's whirr.
func _blessing_sounds(delta: float) -> void:
	_blessing_sound_time -= delta
	if _blessing_sound_time > 0.0:
		return
	match active_blessing:
		BlessingType.TIME_STOP:
			Arena.play_sound_in(arena, &"time_stop_tick")
			_blessing_sound_time = 0.5
		BlessingType.MAGNET:
			Arena.play_sound_in(arena, &"magnet_hum")
			_blessing_sound_time = 1.2
		BlessingType.LUCKY:
			Arena.play_sound_in(arena, &"lucky_chime")
			_blessing_sound_time = 1.6
		BlessingType.GHOST:
			Arena.play_sound_in(arena, &"ghost_moan")
			_blessing_sound_time = 2.8
		BlessingType.PIERCE:
			Arena.play_sound_in(arena, &"drill_whirr")
			_blessing_sound_time = 2.5
		_:
			_blessing_sound_time = 0.3


## Each blessing wears off on its own (a ghost then has to be somewhere they
## can stand - see _end_ghost).
func _tick_blessings(delta: float) -> void:
	for blessing_type: BlessingType in blessings.keys():
		if not blessings.has(blessing_type):
			continue  # (ended by another one ending)
		blessings[blessing_type] -= delta
		if blessings[blessing_type] <= 0.0:
			end_blessing(blessing_type)
		if not is_alive:
			return


## Bombs curse: drop a bomb automatically every
## GameSettings.curse_bombs_interval. When one's due but there's no bomb to
## drop (all out, or the tile isn't free), it's dropped the moment there is
## - then the wait starts again. With GameSettings.curse_bombs_thrown and
## the throw ability, each is thrown at once the way we face. It never
## deflects a bomb flying over us, or it would keep bouncing our bombs. (The
## player can't drop bombs themselves meanwhile - see use_bomb_action.)
func _handle_curse_effects(delta: float) -> void:
	_leak_powerups(delta)
	if not has_curse(CurseType.BOMBS) or is_ghost() or _chomps_instead():
		return
	_curse_bomb_timer = maxf(_curse_bomb_timer - delta, 0.0)
	if _curse_bomb_timer > 0.0 or not _try_place_bomb():
		return  # not due yet - or due, waiting for a bomb to drop
	_curse_bomb_timer = GameSettings.curse_bombs_interval
	if GameSettings.curse_bombs_thrown and can_throw() and facing_direction != Vector2i.ZERO:
		arena.throw_bomb(grid_pos, facing_direction)


## Leaky curse: every GameSettings.curse_leaky_interval, one of the
## power-ups they picked up this round (at random) pops out onto a tile
## nearby (see Arena.leak_powerup) - theirs no more. Nothing to lose, or
## nowhere for it to go: nothing happens.
func _leak_powerups(delta: float) -> void:
	if not has_curse(CurseType.LEAKY) or not arena:
		return
	_leak_timer -= delta
	if _leak_timer > 0.0:
		return
	_leak_timer = maxf(GameSettings.curse_leaky_interval, 0.1)
	var collected := collected_powerups()
	if collected.is_empty():
		return
	var type: Powerup.Type = collected[arena.rng.randi_range(0, collected.size() - 1)]
	if arena.leak_powerup(self, type):
		lose_powerup(type)


# =============================================================================
# PRIVATE - VISUALS
# =============================================================================

func _update_shape() -> void:
	if not _sprite:
		return
	_sprite.setup(outfit, GameSettings.player_hitbox_size * 0.5, player_color)


## Syncs the collision circle and the drawn shape with player_hitbox_size.
func _apply_hitbox_size() -> void:
	var circle := CircleShape2D.new()
	circle.radius = GameSettings.player_hitbox_size * 0.5
	_collision_shape.shape = circle
	_update_shape()


func _tag() -> String:
	return "Player%d" % get_player_id()
