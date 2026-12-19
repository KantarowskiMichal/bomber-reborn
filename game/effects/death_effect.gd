class_name DeathEffect
extends Node2D
## What's left of a player killed by an explosion. Purely visual: the player
## is already dead (out of the round, nothing collides with this) - this is
## a look-alike of their body left behind.
##
## Every death animation has two parts:
## 1. Scorched (here): while the fire in the cell burns, the body chars to
##    ash color and trembles; when the fire is out it stands a moment and
##    blinks. However long the fire lasts (GameSettings.explosion_duration,
##    or longer if more fire reaches the cell), the body waits for it.
## 2. The finale (a subclass): turning to dust, a ghost rising, shattering,
##    melting, being blasted off, knocked off the screen, or gore (the body
##    stays, beaten up, until the next explosion bursts it - CorpseEffect).
##    Which one plays is random, weighted by the death_weight_* settings
##    (see pick_style).
##
## With GameSettings.bodies_stay every body stays (CorpseEffect) and the
## random animation plays when an explosion reaches it again.
##
## Drawn above blocks and below the fire and the players (see Z_INDEX): the
## flames cover the body while they burn, and debris flies over walls.
##
## To add an animation: subclass this, override the FINALE methods, add it to
## Style, STYLE_SETTINGS and create(), and add its weight to GameSettings and
## the settings menu.

enum Style { DUST, GHOST, SHATTER, MELT, BLAST_OFF, LAUNCH, GORE }
## Not a Style: "bodies stay" - the body waits and picks one when hit again.
const BODY_STAYS := -1

## The GameSettings weight for each style.
const STYLE_SETTINGS := {
	Style.DUST: "death_weight_dust",
	Style.GHOST: "death_weight_ghost",
	Style.SHATTER: "death_weight_shatter",
	Style.MELT: "death_weight_melt",
	Style.BLAST_OFF: "death_weight_blast_off",
	Style.LAUNCH: "death_weight_launch",
	Style.GORE: "death_weight_gore",
}

## Seconds for the body to char once hit.
const SCORCH_TIME := 0.25
## The burnt body stands this long after the fire goes out (and blinks
## once), then the finale starts.
const AFTER_FIRE_DELAY := 0.3
## When the blink happens, in seconds after the fire went out, and how long.
const BLINK_AT := 0.1
const BLINK_TIME := 0.08
## Burnt body color (light ash, so it shows on the dark floor), and how much
## of the player's color shows through.
const ASH_COLOR := Color(0.45, 0.43, 0.41)
const COLOR_LEFT := 0.25
const EMBER_COLOR := Color(1.0, 0.55, 0.2)
const PUPIL_COLOR := Color(0.05, 0.06, 0.1)
const Z_INDEX := 4

## Picks styles when no arena is given (tests). In a game the arena's
## effects_rng is used instead: separate from the round's own random numbers,
## so a death never changes e.g. which power-ups drop.
static var _style_rng := RandomNumberGenerator.new()

## Which animation this is (BODY_STAYS: a body waiting to be hit, picking
## its animation then), and the seed its details come from - all another
## machine needs to show the same one (create_for).
var style := -1
var effect_seed := 0

var _arena: Arena
## The dead player (hidden, still in the tree until the round ends).
var _player: Player
var _cell := Vector2i.ZERO
var _radius := 15.0
var _color := Color.WHITE
## The body's shape (PlayerShapes), centered on this node.
var _outline := PackedVector2Array()
## Which way the blast pushes (unit vector, from the bomb outwards).
var _wind := Vector2.RIGHT
## Own random numbers for the animation (see _style_rng).
var _rng := RandomNumberGenerator.new()
var _time := 0.0
## When the fire in the cell went out, and when the finale started (-1 = not yet).
var _fire_out_time := -1.0
var _finale_time := -1.0


static func _static_init() -> void:
	_style_rng.randomize()


## A random death animation (weighted by the settings) for `player`, killed
## by the fire in `cell`. wind = which way the blast pushes; zero (the bomb's
## own cell) picks a random direction. With "bodies stay" on: the body, which
## picks its animation when it's hit again.
static func for_player(player: Player, arena: Arena, cell: Vector2i, wind: Vector2) -> DeathEffect:
	if GameSettings.bodies_stay:
		return create_for(BODY_STAYS, player, arena, cell, wind)
	return create(pick_style(arena.effects_rng.randf()), player, arena, cell, wind)


## The effect for `style` (or BODY_STAYS) with its details from `seed_value`
## (-1: the arena's next) - e.g. to show exactly the death the host picked.
static func create_for(style_value: int, player: Player, arena: Arena, cell: Vector2i, wind: Vector2,
		seed_value := -1) -> DeathEffect:
	if style_value == BODY_STAYS:
		var body := CorpseEffect.new()
		body.burst_style = BODY_STAYS
		body._setup(player, arena, cell, wind, seed_value)
		body.style = BODY_STAYS
		return body
	return create(style_value as Style, player, arena, cell, wind, seed_value)


static func create(style_value: Style, player: Player, arena: Arena, cell: Vector2i, wind: Vector2,
		seed_value := -1) -> DeathEffect:
	var effect: DeathEffect
	match style_value:
		Style.GHOST:
			effect = GhostEffect.new()
		Style.SHATTER:
			effect = ShatterEffect.new()
		Style.MELT:
			effect = MeltEffect.new()
		Style.BLAST_OFF:
			effect = BlastOffEffect.new()
		Style.LAUNCH:
			effect = LaunchEffect.new()
		Style.GORE:
			var body := CorpseEffect.new()
			body.burst_style = Style.GORE
			effect = body
		_:
			effect = DustEffect.new()
	effect._setup(player, arena, cell, wind, seed_value)
	effect.style = style_value
	return effect


## A style picked at random, each with the chance weight / total weight from
## GameSettings. roll in [0, 1) picks a specific one (for tests); by default
## it's random. All weights 0: dust.
static func pick_style(roll := -1.0) -> Style:
	var total := 0.0
	for style: Style in STYLE_SETTINGS:
		total += style_weight(style)
	if total <= 0.0:
		return Style.DUST
	if roll < 0.0:
		roll = _style_rng.randf()
	var target := roll * total
	for style: Style in STYLE_SETTINGS:
		target -= style_weight(style)
		if target < 0.0 and style_weight(style) > 0.0:
			return style
	# Rounding at roll ~ 1: the last style with any weight.
	var last := Style.DUST
	for style: Style in STYLE_SETTINGS:
		if style_weight(style) > 0.0:
			last = style
	return last


static func style_weight(style: Style) -> float:
	return maxf(0.0, float(GameSettings.get(STYLE_SETTINGS[style])))


func _setup(player: Player, arena: Arena, cell: Vector2i, wind: Vector2, seed_value := -1) -> void:
	position = player.position
	_player = player
	_arena = arena
	_cell = cell
	_radius = PlayerSprite.body_radius(GameSettings.player_hitbox_size * 0.5)
	_color = player.player_color
	_outline = PlayerShapes.by_name(player.get_shape(), _radius)
	# Its details (grains, shards, sprays) from the arena's effects stream.
	if seed_value < 0:
		seed_value = arena.effects_rng.randi() if is_instance_valid(arena) else hash([player.get_player_id(), cell])
	effect_seed = seed_value
	_rng.seed = seed_value
	_wind = wind.normalized() if wind != Vector2.ZERO else Vector2.RIGHT.rotated(_rng.randf() * TAU)
	_prepare()


func _ready() -> void:
	z_as_relative = false
	z_index = Z_INDEX


func _process(delta: float) -> void:
	_time += delta
	if _finale_time < 0.0:
		if _fire_out_time < 0.0 and not _is_cell_burning():
			_fire_out_time = _time
		if _fire_out_time >= 0.0 and _time >= _fire_out_time + AFTER_FIRE_DELAY:
			_finale_time = _time
			if _finale_sound() != &"":
				Arena.play_sound_everywhere_in(Arena.of(self), _finale_sound())
	elif _is_finale_done(_time - _finale_time):
		queue_free()
		return
	else:
		_update_finale(_time - _finale_time)
	queue_redraw()


## True while the body is still whole (the fire hasn't gone out yet, or it
## is standing there right after).
func is_scorched() -> bool:
	return _finale_time < 0.0


func _is_cell_burning() -> bool:
	# Once the round is decided the fire is frozen: don't wait for it.
	return is_instance_valid(_arena) and not _arena.finishing and _arena.is_burning(_cell)


func _draw() -> void:
	if _finale_time < 0.0:
		_draw_scorched()
	else:
		_draw_finale(_time - _finale_time)


# =============================================================================
# FINALE - overridden by each animation
# =============================================================================

## Called once the body is set up (shape, color, wind known): build pieces.
func _prepare() -> void:
	pass


## Seconds from the start of the finale until the effect is gone.
func _finale_duration() -> float:
	return 1.0


## Called every frame during the finale (t = seconds since it started).
func _update_finale(_t: float) -> void:
	pass


## True once the finale is over (t = seconds since it started). By default
## after _finale_duration().
func _is_finale_done(t: float) -> bool:
	return t > _finale_duration()


## Sound played when the finale starts.
func _finale_sound() -> StringName:
	return &"player_dust"


## Draws the finale, t seconds after it started.
func _draw_finale(_t: float) -> void:
	pass


# =============================================================================
# DRAWING HELPERS
# =============================================================================

func _charred_color() -> Color:
	return ASH_COLOR.lerp(_color, COLOR_LEFT)


## The whole body, charring and trembling; wide white eyes that blink once.
func _draw_scorched() -> void:
	var char_amount := clampf(_time / SCORCH_TIME, 0.0, 1.0)
	var body_color := _color.lerp(_charred_color(), char_amount)
	var shake := Vector2(sin(_time * 61.0), cos(_time * 47.0)) * 1.2 if _is_cell_burning() else Vector2.ZERO
	var since_fire := _time - _fire_out_time if _fire_out_time >= 0.0 else -1.0
	var blink := since_fire >= BLINK_AT and since_fire < BLINK_AT + BLINK_TIME
	_draw_body(shake, Vector2.ONE, 0.0, body_color, blink)


## The burnt body moved, scaled and turned, with its eyes (closed = a blink).
func _draw_body(offset: Vector2, body_scale: Vector2, angle: float, color: Color, eyes_closed := false) -> void:
	draw_set_transform(offset, angle, body_scale)
	var outline := _outline.duplicate()
	draw_colored_polygon(outline, color)
	outline.append(outline[0])
	draw_polyline(outline, Color(color.darkened(0.5), color.a), 2.0, true)
	var white := Color(1, 1, 1, color.a)
	for side in [-1, 1]:
		var eye := _eye_center(side)
		if eyes_closed:
			draw_line(eye - Vector2(_eye_radius(), 0), eye + Vector2(_eye_radius(), 0), white, 1.5)
		else:
			draw_circle(eye, _eye_radius(), white)
			draw_circle(eye, _eye_radius() * 0.35, Color(PUPIL_COLOR, color.a))
	draw_set_transform(Vector2.ZERO)


func _eye_center(side: int) -> Vector2:
	return Vector2(side * _radius * 0.26, -_radius * 0.02)


func _eye_radius() -> float:
	return _radius * 0.2


## 0 -> 1 eased out (fast, then settling).
static func _ease_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - k) * (1.0 - k)
