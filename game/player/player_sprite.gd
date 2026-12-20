class_name PlayerSprite
extends Node2D
## Draws a player: a colored shape (star, triangle, ...) with an outline,
## a highlight, two eyes that look where the player is facing, and a drop
## shadow of the same shape offset behind it (seen from above, as if the light
## came from the top-left) - dressed in their outfit (see Cosmetics: a hat,
## glasses, something on the body, something in hand).
## Purely visual - the Player node owns all the logic and tells this what to show.
##
## Everything is drawn inside the hitbox circle (including the outline, the
## idle bob and the shadow offset), so what you see is exactly what collides -
## except curse effects, which are meant to stand out:
## - every curse: a pulsing aura in the curse's color and a tint on the body,
## - speed: the body jitters nervously,
## - invert: the body spins,
## - bombs: the body swells and shrinks like it's about to burst,
## - blind: it sways side to side, groping its way,
## - EMP: it twitches now and then, as if shocked,
## - sluggish: squashed flat, sagging,
## - slippery: it wobbles, tilting back and forth,
## - autorun: it leans the way it's going,
## - slow reload: it breathes slowly in and out,
## - leaky: it jiggles,
## - paranoia: it trembles.
##
## Blessings (set_blessing) shine instead: a soft glow in the blessing's
## color, and in its last seconds (GameSettings.blessing_warning_time) the whole
## player flickers, faster and faster. Some put on items of their own
## (Cosmetics.BLESSING_ITEMS) - over the player's own, in the same slot,
## while they last. And each has its own look (effects over the body by
## _draw_props, round them by _draw):
## - chomper: a horned beast in the player's color (its shape item), a wide
##   toothy mouth snapping open and shut - everyone it can eat trembles,
##   sweat flying off them (set_frightened),
## - ghost (set_ghost): a pale, see-through ghost (its shape and face
##   items) with a hint of the player's color (like the ghost death
##   animation, GhostEffect), floating up off the ground, swaying and
##   tilting, a wispy tail trailing behind,
## - max fire: walking on fire - flames licking up round their feet, embers
##   rising (and burning footprints - see Player._footsteps),
## - frenzy: little bombs whirling round them,
## - piercing fire: a drill in hand, spinning,
## - lucky: little four-leaf clovers drifting up round them, gold glints,
## - juggernaut: bigger, slamming down at every stomp
##   (stomp - the ground shakes, see Player._footsteps),
## - time stop: a clock dial round them, its hand ticking - and everyone
##   else frosted over, bobbing slowly (set_slowed),
## - blink: violet afterimages flickering round them,
## - magnet: a horseshoe magnet in hand, field rings closing in,
## - sapper: a padded bomb suit, a helmet with a visor, pliers in hand,
## - superbomb: a big crackling bomb held up overhead (its hat), violet
##   sparks arcing round them.
##
## Emotes and dances (see Emotes): react() plays an emote's body reaction
## for Emotes.DURATION seconds; set_dance() starts (or, -1, stops) an idle
## dance. A reaction plays over a dance.
##
## `panic` (used by FallEffect when falling into a hole) swaps the face for
## huge bulging eyes with tiny darting pupils and a screaming mouth.
##
## Mists (see Player):
## - poisoned (set_poison, 0..1): the body turns sickly green as the dose
##   builds, then bubbles rise off it, then it sways and the eyes droop, and
##   near the end it shakes and the pupils roll round. Getting better plays
##   the same stages backwards (it's all worked out from the dose).
## - dazed (set_daze): while the daze mist builds up, a spiral fades in
##   over the head; once it turns the controls round, stars circle the head
##   and the eyes are spirals - fading out as they get over it.
## - sped up (set_speed_boost): wind streaks trail behind - opposite the
##   way the player is moving, at any angle - fading as the boost runs out.

const OUTLINE_WIDTH := 3.0
const SHADOW_COLOR := Color(0, 0, 0, 0.4)
## How far the drop shadow sits behind the shape (down-right).
const SHADOW_OFFSET := Vector2(2.0, 3.0)
## Idle bobbing: pixels up/down and seconds per cycle.
const BOB_HEIGHT := 1.5
const BOB_PERIOD := 0.9

const CURSE_COLORS := {
	Player.CurseType.SPEED: Color(1.0, 0.3, 0.25),
	Player.CurseType.INVERT: Color(0.75, 0.4, 1.0),
	Player.CurseType.BOMBS: Color(1.0, 0.6, 0.2),
	Player.CurseType.BLIND: Color(0.45, 0.45, 0.6),
	Player.CurseType.EMP: Color(0.35, 0.75, 1.0),
	Player.CurseType.SLUGGISH: Color(0.55, 0.75, 0.3),
	Player.CurseType.SLIPPERY: Color(0.6, 0.92, 1.0),
	Player.CurseType.AUTORUN: Color(1.0, 0.85, 0.2),
	Player.CurseType.SLOW_RELOAD: Color(0.75, 0.6, 0.45),
	Player.CurseType.LEAKY: Color(0.3, 0.85, 0.7),
	Player.CurseType.PARANOIA: Color(1.0, 0.35, 0.7),
}
## Aura: how far it reaches past the shape, and pulses per second.
const AURA_REACH := 7.0
const AURA_PULSE_RATE := 3.0
const SPEED_JITTER := 1.8
const INVERT_SPIN_SPEED := 4.0
const BOMBS_SWELL := 0.12
const BOMBS_SWELL_RATE := 5.0

## Poison: the color it turns the body (multiplied in), and the doses where
## each stage starts - bubbles, swaying with drooping eyes, shaking with
## rolling eyes.
const POISON_TINT := Color(0.55, 1.0, 0.35)
const POISON_BUBBLES_AT := 0.25
const POISON_SWAY_AT := 0.5
const POISON_SHAKE_AT := 0.8
const POISON_BUBBLE_COLOR := Color(0.6, 1.0, 0.3)
const POISON_SWAY := 0.22
const POISON_SHAKE := 1.6
## Daze: the spiral and stars over the head.
const DAZE_SPIRAL_COLOR := Color(0.78, 0.6, 1.0)
const DAZE_STAR_COLOR := Color(1.0, 0.9, 0.35)
const DAZE_STARS := 3
## How fast the stars go round (turns per second).
const DAZE_STAR_SPEED := 0.8
## Blessing looks: colors of the props.
const FLAME_COLORS: Array[Color] = [Color(1.0, 0.35, 0.1), Color(1.0, 0.7, 0.15), Color(1.0, 0.95, 0.6)]
const FIELD_COLOR := Color(0.55, 0.65, 1.0)
const CLOVER_GREEN := Color(0.25, 0.8, 0.35)
const DIAL_COLOR := Color(0.55, 0.88, 1.0)
const BLINK_COLOR := Color(0.75, 0.5, 1.0)
const JUGGERNAUT_SCALE := 1.15
## Ghost: how see-through.
const GHOST_ALPHA := 0.7
## Ghost: how much of the player's color it keeps (the rest is pale white),
## how high it floats and bobs, and how it sways.
const GHOST_TINT := 0.4
const GHOST_HOVER := 6.0
const GHOST_BOB := 2.5
const GHOST_SWAY := 3.0
const GHOST_SWAY_RATE := 3.0
## Hunted by a chomper: the drops of sweat flying off them, a second.
const SWEAT_COLOR := Color(0.82, 0.94, 1.0)
const SWEAT_RATE := 1.4
const SLOWED_TINT := Color(0.7, 0.92, 1.1)
## Speed boost: the streaks trailing behind.
const BOOST_COLOR := Color(0.75, 0.97, 1.0)
const BOOST_STREAKS := 3

## The player's own outfit (Cosmetics), and what they wear now - with
## their blessings' items on (see set_blessing).
var _outfit := Cosmetics.default_outfit()
var _wearing := Cosmetics.default_outfit()
## Every blessing on the player, oldest first.
var _blessings: Array = []
## Radius of the shape itself, shrunk so the outline plus the larger of the
## bob and the shadow offset stay inside the hitbox.
var _radius := 15.5
var _color := Color.WHITE
var _look := Vector2.DOWN
## Falling into a hole: bulging eyes, darting pupils, open mouth.
var panic := false:
	set(value):
		panic = value
		_redraw()
var _curse := Player.CurseType.NONE
var _blessing := Player.BlessingType.NONE
## Force field: how bright its flash still is (1 = just flung a bomb).
var _force_field_flash := 0.0
## Seconds the blessing has left (it flickers near the end).
var _blessing_left := 0.0
var _ghost := false
var _invulnerable := false
var _frightened := false
var _slowed := false
## Bob and chomp clocks (time-stopped: they run slow).
var _bob_time := 0.0
## The end-of-blessing flicker's phase.
var _flicker := 0.0
## Juggernaut: how hard the last stomp still squashes them (1 -> 0).
var _stomp := 0.0
## Poison dose 0..1 and speed boost left 0..1 (see set_poison, set_speed_boost).
var _poison := 0.0
var _boost := 0.0
## Daze mist: building up 0..1, and dazed 0..1 (see set_daze).
var _daze_building := 0.0
var _dazed := 0.0
## Which way the boosted player is moving (unit vector, any angle).
var _boost_direction := Vector2.DOWN
var _time := 0.0
var _body: Node2D
## Blessing props, over the body (a child of it, so they bob along).
var _props: Node2D
## The item in hand (a child of the body too) - mirrored while they face
## left (see look).
var _hand_layer: Node2D
## Over the body but on the ground (it doesn't bob): the front half of the
## fire they walk on (see _draw_fire_underfoot).
var _front: Node2D
## Which way they last faced sideways (facing up or down keeps it).
var _facing_left := false
## The idle dance (Emotes.Dance), -1 for none, and how long it's gone on.
var dance := -1
var _dance_time := 0.0
## The emote being reacted to (Emotes.Emote), -1 for none, and for how long.
var _reaction := -1
var _reaction_time := 0.0


func _ready() -> void:
	GameClock.shown_only(self)
	# Everything except the shadow and the aura moves, so they stay on the ground.
	_body = Node2D.new()
	_body.draw.connect(_draw_body)
	add_child(_body)
	_hand_layer = Node2D.new()
	_hand_layer.draw.connect(_draw_hand)
	_body.add_child(_hand_layer)
	_props = Node2D.new()
	_props.draw.connect(_draw_props)
	_body.add_child(_props)
	_front = Node2D.new()
	_front.draw.connect(func() -> void:
		if _blessing == Player.BlessingType.MAX_FIRE:
			_draw_fire_underfoot(_front, true))
	add_child(_front)


func _process(delta: float) -> void:
	_time += delta
	_force_field_flash = maxf(_force_field_flash - delta * 3.0, 0.0)
	_bob_time += delta * (0.35 if _slowed else 1.0)
	var bob := sin(_bob_time * TAU / BOB_PERIOD) * BOB_HEIGHT
	var offset := Vector2(0, bob)
	if _frightened:
		offset += Vector2(sin(_time * 61.0), 0.0) * 0.8  # trembling
	var spin := 0.0
	var swell := 1.0
	match _curse:
		Player.CurseType.SPEED:
			# Two fast, unrelated wobbles read as nervous shaking.
			offset += Vector2(sin(_time * 53.0), cos(_time * 41.0)) * SPEED_JITTER
		Player.CurseType.INVERT:
			spin = _time * INVERT_SPIN_SPEED
		Player.CurseType.BOMBS:
			swell = 1.0 + BOMBS_SWELL * (0.5 + 0.5 * sin(_time * TAU * BOMBS_SWELL_RATE))
		Player.CurseType.BLIND:
			offset.x += sin(_time * 2.5) * 2.0
		Player.CurseType.EMP:
			if fmod(_time, 0.7) < 0.12:  # a jolt now and then
				offset += Vector2(sin(_time * 97.0), cos(_time * 83.0)) * 2.2
		Player.CurseType.SLUGGISH:
			swell = 0.92
			offset.y += 1.5
		Player.CurseType.SLIPPERY:
			spin = sin(_time * 5.0) * 0.25
		Player.CurseType.AUTORUN:
			offset += _look * 2.0
			spin = _look.x * 0.15
		Player.CurseType.SLOW_RELOAD:
			swell = 1.0 + 0.05 * sin(_time * 1.5)
		Player.CurseType.LEAKY:
			offset.y += absf(sin(_time * 9.0)) * -1.5
		Player.CurseType.PARANOIA:
			offset += Vector2(sin(_time * 61.0), 0.0) * 0.8
	# Poisoned: swaying queasily, then shaking.
	var sway := _stage(POISON_SWAY_AT, POISON_SHAKE_AT)
	var shake := _stage(POISON_SHAKE_AT, 1.0)
	if sway > 0.0 and _curse not in [Player.CurseType.INVERT, Player.CurseType.SLIPPERY, Player.CurseType.AUTORUN]:
		spin = sin(_time * 3.2) * POISON_SWAY * sway
	offset += Vector2(sin(_time * 57.0), cos(_time * 43.0)) * POISON_SHAKE * shake
	if _ghost:
		# Floating: up off the ground, bobbing slowly, swaying and tilting.
		offset = Vector2(sin(_time * GHOST_SWAY_RATE) * GHOST_SWAY,
			-GHOST_HOVER + sin(_time * 2.2) * GHOST_BOB)
		spin = sin(_time * GHOST_SWAY_RATE) * 0.12
	var moves := Vector2.ONE
	var pose := _emote_pose(delta)
	if not pose.is_empty():
		offset += pose[0]
		spin += pose[1]
		moves = pose[2]
	_body.position = offset
	_body.rotation = spin
	_stomp = maxf(_stomp - delta * 6.0, 0.0)
	var squash := Vector2(1.0 + 0.12 * _stomp, 1.0 - 0.15 * _stomp)
	_body.scale = squash * moves * swell * (JUGGERNAUT_SCALE if _blessing == Player.BlessingType.JUGGERNAUT else 1.0)
	offset.y += 3.0 * _stomp

	var cursed := _curse != Player.CurseType.NONE
	var pulse := 0.5 + 0.5 * sin(_time * TAU * AURA_PULSE_RATE)
	var tint := Color.WHITE.lerp(CURSE_COLORS.get(_curse, Color.WHITE) * 1.4, 0.35 * pulse) \
		if cursed else Color.WHITE
	if _slowed:
		tint *= SLOWED_TINT
	_body.modulate = tint * Color.WHITE.lerp(POISON_TINT, _poison)
	modulate.a = (GHOST_ALPHA if _ghost else 1.0) * _warning_alpha(delta)
	var blessed := _blessing != Player.BlessingType.NONE
	var daze_shows := _daze_building > 0.0 or _dazed > 0.0
	if cursed or blessed or _invulnerable or _poison > 0.0 or _boost > 0.0:
		queue_redraw()  # the aura pulses, blessing effects move, bubbles rise, streaks flicker
	if panic or _poison >= POISON_SWAY_AT or _dazed > 0.0 \
			or _blessing in [Player.BlessingType.CHOMP, Player.BlessingType.GHOST]:
		_body.queue_redraw()  # darting, drooping or rolling eyes, a chomping mouth, a rippling hem
	if blessed or daze_shows or _frightened:
		_props.queue_redraw()  # (and the daze spiral and stars over the head, the sweat flying off)
	_body.queue_redraw()  # (outfits move: a cape flutters, a balloon bobs)
	_hand_layer.queue_redraw()
	if _blessing == Player.BlessingType.MAX_FIRE:
		_front.queue_redraw()


## The pose of the emote reaction, or else the dance, this frame:
## [offset, rotation, scale] - or [] for neither.
func _emote_pose(delta: float) -> Array:
	if _reaction >= 0:
		_reaction_time += delta
		if _reaction_time < Emotes.DURATION:
			return Emotes.reaction_pose(_reaction, _reaction_time)
		_reaction = -1
	if dance >= 0:
		_dance_time += delta
		return Emotes.dance_pose(dance, _dance_time)
	return []


## Plays an emote's body reaction (Emotes.Emote).
func react(emote: int) -> void:
	_reaction = emote
	_reaction_time = 0.0


func is_reacting() -> bool:
	return _reaction >= 0


## Starts an idle dance (Emotes.Dance), or stops it (-1).
func set_dance(which: int) -> void:
	if which == dance:
		return
	dance = which
	_dance_time = 0.0


## A blessing's last seconds: flickers, faster and faster (4 to 14 times a
## second); 1 otherwise.
func _warning_alpha(delta: float) -> float:
	if _blessing == Player.BlessingType.NONE or _blessing_left > GameSettings.blessing_warning_time:
		_flicker = 0.0
		return 1.0
	var urgency := 1.0 - _blessing_left / maxf(GameSettings.blessing_warning_time, 0.01)
	_flicker = fmod(_flicker + delta * lerpf(4.0, 14.0, urgency), 1.0)
	return 1.0 if _flicker < 0.5 else 0.35


## How far into a poison stage the dose is: 0 before `from`, 1 at `to`.
func _stage(from: float, to: float) -> float:
	return clampf((_poison - from) / (to - from), 0.0, 1.0)


## How poisoned the player is, 0 (fine) to 1 (about to die).
func set_poison(amount: float) -> void:
	if not is_equal_approx(amount, _poison):
		_poison = clampf(amount, 0.0, 1.0)
		_redraw()


## How dazed the player is: `building` 0..1 (in the daze mist, before it
## turns the controls round), `dazed` 0..1 (1 while it has them, down to 0
## as they get over it).
func set_daze(building: float, dazed: float) -> void:
	building = clampf(building, 0.0, 1.0)
	dazed = clampf(dazed, 0.0, 1.0)
	if not is_equal_approx(building, _daze_building) or not is_equal_approx(dazed, _dazed):
		_daze_building = building
		_dazed = dazed
		if _props:
			_props.queue_redraw()
			_body.queue_redraw()


## How much speed boost is left, 0 (none) to 1 (full), and which way the
## player is moving (the streaks trail the other way; ZERO keeps the last).
func set_speed_boost(amount: float, direction := Vector2.ZERO) -> void:
	if direction != Vector2.ZERO:
		_boost_direction = direction.normalized()
	if not is_equal_approx(amount, _boost):
		_boost = clampf(amount, 0.0, 1.0)
		queue_redraw()


## Shows a blessing (Player.BlessingType; NONE stops it) and the seconds
## it has left. `all`: every blessing on the player, oldest first - their
## items are put on (see Cosmetics.wearing); by default just this one.
func set_blessing(blessing: int, time_left: float, all: Array = []) -> void:
	_blessing_left = time_left
	if all.is_empty() and blessing != Player.BlessingType.NONE:
		all = [blessing]
	if all != _blessings:
		_blessings = all.duplicate()
		_wearing = Cosmetics.wearing(_outfit, _blessings)
		_redraw()
	if blessing != _blessing:
		_blessing = blessing as Player.BlessingType
		_redraw()
		if _props:
			_props.queue_redraw()


## Juggernaut: a stomp - they slam down and squash for a moment.
func stomp() -> void:
	_stomp = 1.0


## Nothing can hurt them (see Player.invulnerable_time): a shimmering
## bubble round them.
func set_invulnerable(on: bool) -> void:
	if on != _invulnerable:
		_invulnerable = on
		queue_redraw()


## A ghost: see-through.
func set_ghost(ghost: bool) -> void:
	_ghost = ghost


## A chomper is out there that can eat this player.
func set_frightened(frightened: bool) -> void:
	_frightened = frightened


## Someone else's time stop slows this player down.
func set_slowed(slowed: bool) -> void:
	_slowed = slowed


## Shows the animation for a curse (Player.CurseType; NONE stops it).
func set_curse(curse: int) -> void:
	if curse != _curse:
		_curse = curse as Player.CurseType
		if _body:
			_body.rotation = 0.0
		queue_redraw()


## The player's outfit (see Cosmetics), size and color.
func setup(outfit: Dictionary, hitbox_radius: float, color: Color) -> void:
	_outfit = outfit.duplicate()
	_wearing = Cosmetics.wearing(_outfit, _blessings)
	_radius = body_radius(hitbox_radius)
	_color = color
	_redraw()


## Radius of the drawn shape for a hitbox: shrunk so the outline plus the
## larger of the bob and the shadow offset stay inside the hitbox.
static func body_radius(hitbox_radius: float) -> float:
	var margin := OUTLINE_WIDTH * 0.5 + maxf(BOB_HEIGHT, SHADOW_OFFSET.length())
	return maxf(hitbox_radius - margin, 1.0)


## Points the eyes in a direction (e.g. the player's facing_direction).
func look(direction: Vector2i) -> void:
	var new_look := Vector2(direction).normalized()
	if direction.x != 0:
		_facing_left = direction.x < 0
	if _hand_layer:
		_hand_layer.scale.x = -1.0 if _facing_left else 1.0
	if new_look != _look:
		_look = new_look
		_redraw()


func _redraw() -> void:
	queue_redraw()
	if _body:
		_body.queue_redraw()
	if _front:
		_front.queue_redraw()  # (max fire's flames in front: gone with the blessing)


## Drop shadow on the ground (drawn by this node, so it doesn't bob):
## the outlined shape's silhouette, offset down-right. Plus the curse aura.
func _draw() -> void:
	if _boost > 0.0:
		_draw_boost_streaks()
	if _curse != Player.CurseType.NONE:
		var color: Color = CURSE_COLORS[_curse]
		var pulse := 0.5 + 0.5 * sin(_time * TAU * AURA_PULSE_RATE)
		var aura_radius := _radius + AURA_REACH * (0.6 + 0.4 * pulse)
		draw_circle(Vector2.ZERO, aura_radius, Color(color, 0.18 + 0.12 * pulse))
		draw_arc(Vector2.ZERO, aura_radius, 0.0, TAU, 40, Color(color, 0.7), 2.0, true)
	if _blessing != Player.BlessingType.NONE:
		_draw_blessing_effects()
	if _ghost:
		_draw_ghost_shadow_and_tail()
	else:
		var silhouette := _outline_points(_radius + OUTLINE_WIDTH * 0.5)
		for i in silhouette.size():
			silhouette[i] += SHADOW_OFFSET
		draw_colored_polygon(silhouette, SHADOW_COLOR)
	if _poison > POISON_BUBBLES_AT:
		_draw_poison_bubbles()
	if _invulnerable:
		_draw_bubble()


## Blessed: a soft glow in the blessing's color under the player, and the
## blessing's effect round them, on the ground.
func _draw_blessing_effects() -> void:
	var color: Color = Powerup.INFO[Powerup.type_for_blessing(_blessing)]["color"]
	draw_circle(Vector2.ZERO, _radius + AURA_REACH, Color(color, 0.12))
	match _blessing:
		Player.BlessingType.MAX_FIRE:
			_draw_fire_underfoot(self, false)
		Player.BlessingType.TIME_STOP:
			_draw_clock_dial()
		Player.BlessingType.MAGNET:
			_draw_magnetic_field()
		Player.BlessingType.BLINK:
			_draw_afterimages()
		Player.BlessingType.FORCE_FIELD:
			_draw_force_field()


## Force field: a dome over the tiles round them (as far as it reaches),
## its rim made of hexagons drifting round; it flashes when it flings a
## bomb (push_force_field).
func _draw_force_field() -> void:
	var color: Color = Powerup.INFO[Powerup.Type.BLESS_FORCE_FIELD]["color"]
	var reach := Grid.TILE_SIZE * 1.45
	var flash := _force_field_flash
	draw_circle(Vector2.ZERO, reach, Color(color, 0.07 + 0.2 * flash))
	draw_arc(Vector2.ZERO, reach, 0.0, TAU, 64, Color(color.lightened(0.3), 0.45 + 0.5 * flash), 2.0 + 2.0 * flash, true)
	var cells := 18
	for i in cells:
		var angle := TAU * i / cells + _time * 0.4
		var shimmer := 0.5 + 0.5 * sin(_time * 3.0 + i * 1.7)
		var at := Vector2.from_angle(angle) * (reach - 6.0)
		var hexagon := PackedVector2Array()
		for corner in 7:
			hexagon.append(at + Vector2.from_angle(TAU * corner / 6.0 + angle) * 5.0)
		draw_polyline(hexagon, Color(color, 0.2 + 0.4 * shimmer + 0.4 * flash), 1.2, true)


## The force field flung a bomb: it flashes, fading.
func push_force_field() -> void:
	_force_field_flash = 1.0


## Ghost: hovering, it casts only a small, faint shadow - and a wispy tail
## of fading puffs trails behind it, the way it's going, waving.
func _draw_ghost_shadow_and_tail() -> void:
	var lift := 1.0 + sin(_time * 2.2) * 0.1
	draw_set_transform(Vector2(0, _radius * 0.85), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, _radius * 0.7 / lift, Color(SHADOW_COLOR, 0.2))
	draw_set_transform(Vector2.ZERO)
	var pale := _ghost_color()
	var back := -_boost_direction
	var side := back.orthogonal()
	var start := Vector2(sin(_time * GHOST_SWAY_RATE) * GHOST_SWAY, -GHOST_HOVER + _radius * 0.45)
	for i in range(4, 0, -1):
		var f := i / 5.0
		var at := start + back * _radius * (0.35 + f * 0.9) + side * sin(_time * 4.0 - i) * _radius * 0.18
		draw_circle(at, _radius * (0.55 - f * 0.38), Color(pale, 0.55 - f * 0.4))


## The ghost's color: pale white with a hint of the player's.
func _ghost_color() -> Color:
	return Color.WHITE.lerp(_color, GHOST_TINT)


## Max fire: walking on fire - a ring of flames licking up round their feet,
## embers floating off. The ring's back half (and the glow and embers) is
## drawn behind the body, on `canvas` this node; its front half (`front`)
## over the body, by the _front layer - so it shows whatever the shape, a
## cape or not.
func _draw_fire_underfoot(canvas: CanvasItem, front: bool) -> void:
	var feet := Vector2(0, _radius * 0.55)
	if not front:
		canvas.draw_set_transform(feet, 0.0, Vector2(1.0, 0.45))
		canvas.draw_circle(Vector2.ZERO, _radius * 1.05, Color(1.0, 0.4, 0.1, 0.35))
		canvas.draw_set_transform(Vector2.ZERO)
	var tongues := 9
	for i in tongues:
		var angle := TAU * i / tongues + _time * 0.7
		if (sin(angle) > 0.0) != front:
			continue  # (the near half is in front of them, the far half behind)
		var base := feet + Vector2(cos(angle), sin(angle) * 0.45) * _radius * 1.1
		var height := _radius * (0.75 + 0.3 * sin(_time * 15.0 + i * 1.7)) * (0.7 if front else 1.0)
		for layer in FLAME_COLORS.size():
			var k := 1.0 - layer * 0.3
			var w := _radius * 0.2 * k
			canvas.draw_colored_polygon(PackedVector2Array([base + Vector2(-w, 0),
				base + Vector2(sin(_time * 10.0 + i) * 2.0, -height * k), base + Vector2(w, 0)]), FLAME_COLORS[layer])
	if front:
		return
	for i in 4:
		var t := fposmod(_time * 0.8 + i * 0.25, 1.0)
		var at := Vector2(sin(i * 2.2 + _time * 2.5) * _radius * 0.9, feet.y - _radius * (0.4 + 1.6 * t))
		canvas.draw_circle(at, 1.6 * (1.0 - t) + 0.4, Color(FLAME_COLORS[1], 1.0 - t))


## Time stop: a clock dial round them - twelve marks, and a hand ticking
## round a step every half second.
func _draw_clock_dial() -> void:
	var dial := _radius + AURA_REACH + 2.0
	draw_arc(Vector2.ZERO, dial, 0.0, TAU, 48, Color(DIAL_COLOR, 0.55), 1.5, true)
	for i in 12:
		var direction := Vector2.UP.rotated(TAU * i / 12.0)
		var inner := dial - (4.0 if i % 3 == 0 else 2.0)
		draw_line(direction * inner, direction * dial, Color(DIAL_COLOR, 0.8), 1.5, true)
	var tick := floorf(_time * 2.0) / 2.0  # a tick every half second
	var hand := Vector2.UP.rotated(TAU * tick / 6.0)
	draw_line(Vector2.ZERO, hand * (dial - 3.0), Color(DIAL_COLOR, 0.9), 2.0, true)


## Magnet: dashed rings closing in on them, over and over.
func _draw_magnetic_field() -> void:
	for i in 3:
		var t := fposmod(_time * 0.8 + i / 3.0, 1.0)
		var ring := lerpf(_radius + 30.0, _radius + 4.0, t)
		var alpha := 0.6 * sin(t * PI)
		var dashes := 12
		for d in dashes:
			var from := TAU * d / dashes + _time * 0.6
			draw_arc(Vector2.ZERO, ring, from, from + TAU / dashes * 0.55, 6, Color(FIELD_COLOR, alpha), 2.0, true)


## Blink: two violet afterimages of their shape, flickering just off them.
func _draw_afterimages() -> void:
	for i in 2:
		var offset := Vector2(sin(_time * 7.0 + i * 2.5), cos(_time * 5.0 + i * 1.7)) * 5.0
		var outline := _outline_points(_radius)
		for p in outline.size():
			outline[p] += offset
		var alpha := 0.25 + 0.25 * sin(_time * 11.0 + i * PI)
		draw_polyline(_closed(outline), Color(BLINK_COLOR, alpha), 2.0, true)


## Can't be hurt: a shimmering bubble round them, a glint sliding round it.
func _draw_bubble() -> void:
	var radius := _radius + AURA_REACH + 2.0
	var pulse := 0.5 + 0.5 * sin(_time * 10.0)
	draw_circle(Vector2.ZERO, radius, Color(0.7, 0.9, 1.0, 0.12 + 0.08 * pulse))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(0.85, 0.95, 1.0, 0.6 + 0.3 * pulse), 2.0, true)
	var glint := _time * 3.0
	draw_arc(Vector2.ZERO, radius - 3.0, glint, glint + 0.8, 10, Color(1, 1, 1, 0.8), 2.0, true)


## Sped up: wind streaks trailing behind, opposite the way we're moving.
func _draw_boost_streaks() -> void:
	var back := -_boost_direction
	var side := back.orthogonal()
	for i in BOOST_STREAKS:
		var lane := (float(i) - (BOOST_STREAKS - 1) * 0.5) * _radius * 0.55
		var flicker := 0.5 + 0.5 * sin(_time * 25.0 + i * 2.1)
		var start := back * _radius * 0.9 + side * lane
		var length := _radius * (0.6 + 0.5 * flicker) * (0.4 + 0.6 * _boost)
		draw_line(start, start + back * length, Color(BOOST_COLOR, 0.7 * _boost * (0.5 + 0.5 * flicker)), 2.0, true)


## Poisoned: bubbles rising off the body, more of them the worse it is.
func _draw_poison_bubbles() -> void:
	var amount := _stage(POISON_BUBBLES_AT, 1.0)
	var count := 1 + roundi(amount * 3.0)
	for i in count:
		var t := fposmod(_time * (0.9 + 0.2 * i) + i * 0.37, 1.0)
		var at := Vector2(sin(i * 2.4 + _time * 2.0) * _radius * 0.6, -_radius * (0.6 + 1.1 * t))
		draw_arc(at, 1.5 + 2.0 * t, 0.0, TAU, 10, Color(POISON_BUBBLE_COLOR, 0.8 * (1.0 - t)), 1.2, true)


## The shape the body has now: what they wear - their own, when panicking.
func _shape() -> String:
	return _outfit["shape"] if panic else _wearing["shape"]


## Shape, highlight, eyes and outfit (drawn by the bobbing child node).
func _draw_body() -> void:
	var shape := _shape()
	var ctx := _item_context()
	var worn := _wearing if not panic else _outfit
	for slot in Cosmetics.SLOTS:
		if Cosmetics.is_behind(slot, worn.get(slot, Cosmetics.NONE)):
			Cosmetics.draw_item(_body, slot, worn[slot], ctx)

	var ghostly := shape == "ghost"
	var fill := _ghost_color() if ghostly else _color
	var outline_color := _color.darkened(0.6) if not ghostly else Color(_color.darkened(0.2), 0.6)
	var points := _outline_points(_radius)
	_body.draw_colored_polygon(points, fill)
	_body.draw_polyline(_closed(points), outline_color, OUTLINE_WIDTH * (0.6 if ghostly else 1.0), true)
	if shape == "chomper":
		Cosmetics.draw_chomper_face(_body, ctx)
	if Cosmetics.is_plain_shape(shape):
		var highlight := PlayerShapes.by_name(shape, _radius * 0.45)
		var offset := Vector2(-_radius * 0.12, -_radius * 0.18)
		for i in highlight.size():
			highlight[i] += offset
		_body.draw_colored_polygon(highlight, Color(_color.lightened(0.5), 0.45))

	for slot in Cosmetics.SLOTS:
		var item: String = worn.get(slot, Cosmetics.NONE)
		if slot == "shape" or slot == "hand" or Cosmetics.is_behind(slot, item):
			continue  # (the hand's is drawn by _draw_hand)
		if slot == "eyes":
			if panic:
				_draw_panic_face()
				continue
			if not Cosmetics.replaces_eyes(worn):
				_draw_eyes(ctx["eyes"])
		Cosmetics.draw_item(_body, slot, item, ctx)


## What Cosmetics.draw_item needs to know to draw an item on this player.
func _item_context() -> Dictionary:
	return {
		"r": _radius, "color": _color, "look": _look, "time": _time,
		"eyes": Cosmetics.eyes_center(_shape(), _radius, _look), "eye_spacing": _radius * 0.24,
	}


## The item in hand, on its own layer: mirrored (the layer's scale) while
## they face left - so it's drawn as if facing right, its look mirrored too.
func _draw_hand() -> void:
	var worn := _wearing if not panic else _outfit
	var ctx := _item_context()
	if _facing_left:
		ctx["look"] = Vector2(-_look.x, _look.y)
	Cosmetics.draw_item(_hand_layer, "hand", worn.get("hand", Cosmetics.NONE), ctx)
func _draw_eyes(at: Vector2) -> void:
	var eye_radius := _radius * 0.17
	var eye_spacing := _radius * 0.24
	var pupil_offset := _look * eye_radius * 0.45
	# Poisoned: the eyes droop half shut, then the pupils roll round.
	var droop := _stage(POISON_SWAY_AT, POISON_SHAKE_AT)
	var roll := _stage(POISON_SHAKE_AT, 1.0)
	if roll > 0.0:
		pupil_offset = pupil_offset.lerp(Vector2.RIGHT.rotated(_time * 9.0) * eye_radius * 0.45, roll)
	for side in [-1, 1]:
		var eye := at + Vector2(side * eye_spacing, 0)
		_body.draw_set_transform(eye + Vector2(0, eye_radius * 0.3 * droop), 0.0, Vector2(1.0, 1.0 - 0.45 * droop))
		_body.draw_circle(Vector2.ZERO, eye_radius, Color.WHITE)
		if _dazed < 1.0:
			_body.draw_circle(pupil_offset, eye_radius * 0.55, Color(0.05, 0.06, 0.1, 1.0 - _dazed))
		if _dazed > 0.0:  # dazed: spiral eyes, turning
			_draw_spiral(_body, Vector2.ZERO, eye_radius * 1.0, _time * 8.0 * side, Color(0.05, 0.06, 0.1, _dazed),
				maxf(1.3, eye_radius * 0.24))
	_body.draw_set_transform(Vector2.ZERO)


## The body's outline (`r`: its radius), by the shape it has now (see
## Cosmetics.shape_points).
func _outline_points(r: float) -> PackedVector2Array:
	return Cosmetics.shape_points(_shape(), r, _look, _time)


## Each blessing's props, over the body (drawn by the _props child).
func _draw_props() -> void:
	match _blessing:
		Player.BlessingType.FRENZY:
			_draw_whirling_bombs()
		Player.BlessingType.LUCKY:
			_draw_clovers()
	_draw_daze()
	if _frightened:
		_draw_sweat()


## Hunted by a chomper: drops of sweat flying off the head, now one side,
## now the other.
func _draw_sweat() -> void:
	for i in 3:
		var t := fposmod(_time * SWEAT_RATE + i / 3.0, 1.0)
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := Vector2(side * _radius * (0.55 + 0.6 * t), -_radius * (0.75 + 0.35 * t) + _radius * 1.2 * t * t)
		var size := _radius * 0.17
		var color := Color(SWEAT_COLOR, 1.0 - t)
		_props.draw_circle(at, size, color)
		_props.draw_colored_polygon(PackedVector2Array([at + Vector2(-size * 0.9, -size * 0.35),
			at + Vector2(size * 0.9, -size * 0.35), at + Vector2(-side * size * 0.4, -size * 2.3)]), color)


## Dazed: stars circling the head - or, while the mist builds up, a faint
## spiral fading in over it.
func _draw_daze() -> void:
	var head := Vector2(0, -_radius * 1.05)
	if _dazed > 0.0:
		for i in DAZE_STARS:
			var angle := _time * TAU * DAZE_STAR_SPEED + TAU * i / DAZE_STARS
			# Round in a flat ring: smaller and dimmer going round the back.
			var depth := 0.5 + 0.5 * sin(angle)
			var at := head + Vector2(cos(angle) * _radius * 0.9, sin(angle) * _radius * 0.28)
			_draw_star(_props, at, (3.6 + 2.2 * depth) * (0.6 + 0.4 * _dazed), _time * 5.0 + i,
				Color(DAZE_STAR_COLOR, _dazed * (0.55 + 0.45 * depth)))
	elif _daze_building > 0.0:
		_draw_spiral(_props, head, _radius * 0.5 * (0.5 + 0.5 * _daze_building), -_time * 6.0,
			Color(DAZE_SPIRAL_COLOR, 0.3 + 0.65 * _daze_building), 2.2)


## A little five-pointed star.
static func _draw_star(canvas: CanvasItem, at: Vector2, size: float, spin: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		var reach := size if i % 2 == 0 else size * 0.45
		points.append(at + Vector2.UP.rotated(spin + PI * i / 5.0) * reach)
	canvas.draw_colored_polygon(points, color)


## A spiral (two and a half turns) round `at`, out to `size`, turned by `spin`.
static func _draw_spiral(canvas: CanvasItem, at: Vector2, size: float, spin: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in 31:
		var t := i / 30.0
		points.append(at + Vector2.RIGHT.rotated(spin + t * TAU * 2.5) * size * t)
	canvas.draw_polyline(points, color, width, true)


## Frenzy: three little bombs whirling round them.
func _draw_whirling_bombs() -> void:
	for i in 3:
		var angle := _time * 4.5 + TAU * i / 3.0
		var at := Vector2(cos(angle), sin(angle) * 0.6) * (_radius + 6.0)
		HudDrawing.bomb_icon(_props, at, 4.5, Color(0.15, 0.15, 0.2))


## Lucky: little four-leaf clovers drifting up round them, turning, and
## gold glints popping up here and there.
func _draw_clovers() -> void:
	for i in 4:
		var t := fposmod(_time * 0.55 + i * 0.25, 1.0)
		var round_ := floorf(_time * 0.55 + i * 0.25)
		var x := sin(round_ * 2.7 + i * 1.3) * _radius * 0.95
		var at := Vector2(x + sin(t * TAU) * 3.0, _radius * 0.6 - t * _radius * 2.2)
		var alpha := sin(t * PI)
		var spin := t * TAU * 0.6 + i
		for leaf in 4:
			var offset := Vector2.UP.rotated(spin + PI / 4 + leaf * PI / 2) * 2.4
			_props.draw_circle(at + offset, 2.4, Color(CLOVER_GREEN, alpha))
		_props.draw_line(at, at + Vector2(1.5, 3.5).rotated(spin), Color(CLOVER_GREEN.darkened(0.3), alpha), 1.0, true)
	for i in 2:
		var t := fposmod(_time * 1.3 + i * 0.5, 1.0)
		var spot := Vector2.RIGHT.rotated(floorf(_time * 1.3 + i * 0.5) * 2.4 + i) * (_radius + 4.0)
		var size := 4.0 * sin(t * PI)
		_props.draw_line(spot - Vector2(size, 0), spot + Vector2(size, 0), Color(1.0, 0.9, 0.4), 1.5, true)
		_props.draw_line(spot - Vector2(0, size), spot + Vector2(0, size), Color(1.0, 0.9, 0.4), 1.5, true)


## Huge bulging eyes with tiny pupils darting around, and a screaming "O".
func _draw_panic_face() -> void:
	var dark := Color(0.05, 0.06, 0.1)
	var bulge := 1.0 + 0.12 * sin(_time * 30.0)
	var eye_radius := _radius * 0.3 * bulge
	var eye_spacing := _radius * 0.32
	for side in [-1, 1]:
		var eye := Vector2(side * eye_spacing, -_radius * 0.05)
		_body.draw_circle(eye, eye_radius + 1.5, dark)
		_body.draw_circle(eye, eye_radius, Color.WHITE)
		# Each pupil darts on its own - wide-eyed panic.
		var dart := Vector2(sin(_time * 23.0 + side), cos(_time * 31.0 - side)) * eye_radius * 0.5
		_body.draw_circle(eye + dart, eye_radius * 0.28, dark)
	var mouth := Vector2(0, _radius * 0.45)
	_body.draw_set_transform(mouth, 0.0, Vector2(1.0, 1.35 + 0.25 * sin(_time * 18.0)))
	_body.draw_circle(Vector2.ZERO, _radius * 0.15, dark)
	_body.draw_circle(Vector2(0, _radius * 0.05), _radius * 0.08, Color(0.85, 0.3, 0.35))
	_body.draw_set_transform(Vector2.ZERO)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
