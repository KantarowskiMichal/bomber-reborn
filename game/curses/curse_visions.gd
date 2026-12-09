class_name CurseVisions
extends Node2D
## Curses that only change what a screen shows: blind and paranoia (see
## Player.CurseType). A child of the Arena, on every machine.
##
## A screen belongs to the machine's own players (Player.is_local). When
## every player has a screen of their own (each on their own machine), a
## cursed player's screen shows the curse and the others' don't - or, with
## GameSettings.curse_visions_everyone, everyone's does. When players share
## a screen, it shows on every screen: anyone's curse is everyone's (see
## shows_everyones). On a screen it shows on:
## - blind: the screen goes pitch dark, fog rolling about in it, but for a
##   little round each of this machine's players
##   (GameSettings.curse_blind_radius) - nothing further shows through:
##   not the floor, fire, bombs or anyone. Nobody of its own left in the
##   round, it stays clear (watching),
## - paranoia: fake bombs appear on tiles round the cursed player - only
##   them, whoever's screen it is (about every
##   GameSettings.curse_paranoia_interval, up to curse_paranoia_reach tiles
##   away) - they tick like real ones and go off in harmless fire. Only the
##   machines that see them hear them.
##
## Nothing here touches the game: random numbers come from a stream of
## its own (never Arena.rng, which decides what happens in the round).

## Over everything in the arena (players, bombs, fire, flying power-ups).
const Z_INDEX := 60
## How far the darkness reaches past the arena (px) - however the camera
## frames it, the edges stay dark.
const DARK_MARGIN := 2000.0
## Blind: the darkness' color - nothing shows through it - and the fog
## rolling about in it and creeping in at the edge of the light (how soft
## that edge is, and how fast the darkness comes and goes:
## GameSettings.curse_blind_softness, curse_blind_fade).
const DARK_COLOR := Color(0.01, 0.01, 0.03, 1.0)
const FOG_COLOR := Color(0.16, 0.17, 0.24, 1.0)
## Most lights the darkness has (players on one screen).
const MAX_LIGHTS := 8

const _SHADER := """
shader_type canvas_item;
uniform vec4 dark_color : source_color;
uniform vec4 fog_color : source_color;
uniform int light_count = 0;
uniform vec2 lights[8];
uniform float radius = 120.0;
uniform float softness = 40.0;
uniform float tile = 64.0;
uniform float strength = 0.0;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += amplitude * value_noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		amplitude *= 0.5;
	}
	return sum;
}

void fragment() {
	vec2 p = local_pos / tile;
	// Two layers of fog drifting different ways.
	float fog = fbm(p * 0.7 + vec2(TIME * 0.18, TIME * 0.05)) * 0.6
		+ fbm(p * 1.6 - vec2(TIME * 0.11, -TIME * 0.14)) * 0.4;
	// How lit: 1 near a player, 0 in the dark - the edge wobbles with the fog.
	float lit = 0.0;
	for (int i = 0; i < 8; i++) {
		if (i >= light_count) {
			break;
		}
		float edge = radius + (fog - 0.5) * softness * 1.6;
		float d = distance(local_pos, lights[i]);
		lit = max(lit, 1.0 - smoothstep(edge - softness, edge, d));
	}
	// Out in the dark: nothing shows through - only murk rolling about.
	// At the edge of the light, fog creeps in.
	float edge_band = clamp(lit * (1.0 - lit) * 4.0, 0.0, 1.0);
	float alpha = clamp((1.0 - lit) + edge_band * fog * 0.6, 0.0, 1.0);
	vec3 color = mix(dark_color.rgb, fog_color.rgb, clamp(fog * fog * 0.9 + edge_band * 0.35, 0.0, 1.0));
	COLOR = vec4(color, alpha * strength);
}
"""

var arena: Arena
var rng := RandomNumberGenerator.new()
## Blind: how dark it is now, 0 (not at all) to 1, fading towards on or off.
var darkness := 0.0
var _dark: ColorRect
var _material: ShaderMaterial
## Paranoia: seconds until the next fake bomb, for each cursed player.
var _paranoia_timers: Dictionary = {}  # Player -> float
## Fake bombs ticking, and the seconds each has left.
var _fakes: Dictionary = {}  # Bomb -> float


func _ready() -> void:
	z_index = Z_INDEX
	rng.randomize()
	_material = ShaderMaterial.new()
	_material.shader = Shader.new()
	_material.shader.code = _SHADER
	_material.set_shader_parameter("dark_color", DARK_COLOR)
	_material.set_shader_parameter("fog_color", FOG_COLOR)
	_material.set_shader_parameter("tile", float(Grid.TILE_SIZE))
	_dark = ColorRect.new()
	_dark.name = "Darkness"
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.material = _material
	_dark.visible = false
	add_child(_dark)


func _process(delta: float) -> void:
	if not arena:
		return
	var viewers := screen_players()
	var cursed := cursed_players()
	_update_darkness(viewers, cursed, delta)
	_update_paranoia(cursed, delta)


## This screen's players: the machine's own, still in the round.
func screen_players() -> Array[Player]:
	var result: Array[Player] = []
	for player in arena.players:
		if is_instance_valid(player) and player.is_alive and player.is_local():
			result.append(player)
	return result


## Every player's curses show on this screen: always when players share a
## screen (not each on a machine of their own) - else with
## GameSettings.curse_visions_everyone.
func shows_everyones() -> bool:
	return GameSettings.curse_visions_everyone or not _each_on_own_machine()


func _each_on_own_machine() -> bool:
	var peers := {}
	for player in arena.players:
		if not is_instance_valid(player):
			continue
		if peers.has(player.peer):
			return false
		peers[player.peer] = true
	return true


## The players whose curses this screen shows: its own - or everyone still
## in the round (see shows_everyones).
func cursed_players() -> Array[Player]:
	if not shows_everyones():
		return screen_players()
	var result: Array[Player] = []
	for player in arena.players:
		if is_instance_valid(player) and player.is_alive:
			result.append(player)
	return result


## True if `curse` is on this screen: one of the players whose curses it
## shows has it.
func is_on_screen(curse: Player.CurseType) -> bool:
	return cursed_players().any(func(player: Player) -> bool: return player.has_curse(curse))


# =============================================================================
# BLIND
# =============================================================================

## Dark but for a light round each of this screen's players (`viewers`),
## while one of `cursed` is blind - fading in and out. With nobody of its
## own left to light it, the screen stays clear.
func _update_darkness(viewers: Array[Player], cursed: Array[Player], delta: float) -> void:
	var blind := not viewers.is_empty() \
		and cursed.any(func(player: Player) -> bool: return player.has_curse(Player.CurseType.BLIND))
	darkness = move_toward(darkness, 1.0 if blind else 0.0, maxf(GameSettings.curse_blind_fade, 0.1) * delta)
	_dark.visible = darkness > 0.0
	if not _dark.visible:
		return
	var size := arena.get_pixel_size()
	_dark.position = -Vector2.ONE * DARK_MARGIN
	_dark.size = size + Vector2.ONE * DARK_MARGIN * 2.0
	var lights := PackedVector2Array()
	for player in viewers.slice(0, MAX_LIGHTS):
		lights.append(player.position - _dark.position)
	lights.resize(MAX_LIGHTS)
	var tile := float(Grid.TILE_SIZE)
	_material.set_shader_parameter("lights", lights)
	_material.set_shader_parameter("light_count", mini(viewers.size(), MAX_LIGHTS))
	_material.set_shader_parameter("radius", GameSettings.curse_blind_radius * tile)
	_material.set_shader_parameter("softness", maxf(GameSettings.curse_blind_softness, 0.05) * tile)
	_material.set_shader_parameter("strength", darkness)


# =============================================================================
# PARANOIA
# =============================================================================

## Fake bombs round each paranoid one of `cursed`, now and then; the ones
## ticking go off when their time's up. When nobody here is paranoid any
## more, the ones left fade away.
func _update_paranoia(cursed: Array[Player], delta: float) -> void:
	var paranoid := cursed.filter(func(player: Player) -> bool:
		return player.has_curse(Player.CurseType.PARANOIA))
	for player: Player in _paranoia_timers.keys():
		if player not in paranoid:
			_paranoia_timers.erase(player)
	for player: Player in paranoid:
		var wait: float = _paranoia_timers.get(player, _next_wait() * 0.5) - delta
		if wait <= 0.0:
			_place_fake_bomb(player)
			wait = _next_wait()
		_paranoia_timers[player] = wait
	for item: Variant in _fakes.keys():
		if not is_instance_valid(item):
			_fakes.erase(item)
			continue
		var bomb := item as Bomb
		if paranoid.is_empty():
			_fakes.erase(bomb)
			_fade_away(bomb)
			continue
		_fakes[bomb] -= delta
		if _fakes[bomb] <= 0.0:
			_fakes.erase(bomb)
			_fake_explosion(bomb.grid_pos, bomb.explosion_range)
			bomb.queue_free()


## Seconds to the next fake bomb: about curse_paranoia_interval.
func _next_wait() -> float:
	return maxf(GameSettings.curse_paranoia_interval, 0.1) * rng.randf_range(0.6, 1.4)


## A fake bomb on a free tile near `player` (not theirs - at most
## GameSettings.curse_paranoia_reach away), in a random player's color -
## like the real thing, but nothing else knows it's there. Its fire
## reaches 1 to curse_paranoia_fire tiles.
func _place_fake_bomb(player: Player) -> void:
	var spots: Array[Vector2i] = []
	var reach := maxi(GameSettings.curse_paranoia_reach, 1)
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			var cell := player.grid_pos + Vector2i(x, y)
			if cell != player.grid_pos and arena.can_place_bomb(cell) and not _has_fake_at(cell):
				spots.append(cell)
	if spots.is_empty():
		return
	var cell := spots[rng.randi_range(0, spots.size() - 1)]
	var bomb: Bomb = Arena.BombScene.instantiate()
	bomb.authority = false  # its fuse decides nothing (see Bomb._on_fuse_expired)
	bomb.setup(cell, rng.randi_range(1, maxi(GameSettings.curse_paranoia_fire, 1)))
	bomb.replica_target = bomb.position
	bomb.collision_layer = 0  # no fire sets it off
	bomb.monitorable = false
	var colors := arena.players.filter(func(p: Player) -> bool: return is_instance_valid(p)) \
		.map(func(p: Player) -> Color: return p.player_color)
	if not colors.is_empty():
		bomb.set_color(colors[rng.randi_range(0, colors.size() - 1)])
	add_child(bomb)
	_fakes[bomb] = GameSettings.bomb_fuse_time
	Audio.play_here(&"bomb_place")


func _has_fake_at(cell: Vector2i) -> bool:
	for item: Variant in _fakes:
		if is_instance_valid(item) and (item as Bomb).grid_pos == cell:
			return true
	return false


## Fire that looks like a bomb's (crosses, stopped by walls and crates) but
## burns nothing.
func _fake_explosion(center: Vector2i, reach: int) -> void:
	_add_fake_fire(center)
	for direction: Vector2i in Grid.DIRECTIONS:
		for i in range(1, reach + 1):
			var cell := center + direction * i
			if not arena.is_in_bounds(cell):
				break
			var cell_type := arena.get_cell_type(cell)
			if cell_type == Arena.CellType.HARD_BLOCK:
				break
			_add_fake_fire(cell)
			if cell_type == Arena.CellType.SOFT_BLOCK:
				break
	Audio.play_here(&"explosion")


func _add_fake_fire(cell: Vector2i) -> void:
	var fire: Explosion = Arena.ExplosionScene.instantiate()
	fire.authority = false
	fire.collision_layer = 0
	fire.collision_mask = 0
	fire.setup(cell)
	add_child(fire)


## Never was: it fades out.
func _fade_away(bomb: Bomb) -> void:
	var tween := bomb.create_tween()
	tween.tween_property(bomb, "modulate:a", 0.0, 0.4)
	tween.tween_callback(bomb.queue_free)
