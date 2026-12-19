class_name LaserBeam
extends Node2D
## A beam of light from the sky (sudden death's lasers - see SuddenDeath -
## and the laser item - see ItemUser). Whoever it touches dies.
##
## It warns first (`warning` seconds): a faint flickering thread from the
## sky, sparks of light gathering and a ring closing in where it will
## strike; then it's on - a column of light with a white-hot core, its edges
## rippling, rings of energy pouring down it, the ground where it strikes
## glowing, shockwaves spreading, sparks spraying and smoke rising. It
## leaves a burnt groove where it's been (_draw_trail): a smooth ribbon,
## charred black at its edges and glowing red-hot down the middle - the
## middle cooling to black, then the whole of it fading.
##
## Only the picture and where it is: whoever moves it decides who it hits;
## clients are told where it is (target_position).

## How far from its middle it kills (px).
const REACH := 20.0
const CORE_COLOR := Color(1.0, 0.97, 0.95)
const GLOW_COLOR := Color(1.0, 0.2, 0.3)
const HOT_COLOR := Color(1.0, 0.6, 0.3)
## How high above the arena it comes from (px) - off the top of the screen.
const SKY := 1600.0
## The burnt trail: a point every this many px, gone after this many
## seconds - the middle glows for the first part of that (SCORCH_HOT).
const SCORCH_EVERY := 4.0
const SCORCH_LIFE := 3.5
const SCORCH_HOT := 0.45
## The trail's widths: charred edges, the glowing middle, its hottest line.
const SCORCH_WIDTH := 30.0
const GLOW_WIDTH := 14.0
const CORE_WIDTH := 5.0
const CHAR_COLOR := Color(0.06, 0.04, 0.04)
const EMBER_COLOR := Color(1.0, 0.22, 0.1)

## Seconds of warning left; it's on once this reaches 0.
var warning := 0.0
## Sudden death's beams: speed (px/s), heading, and how they turn (see SuddenDeath).
var speed := 0.0
var heading := Vector2.RIGHT
var turn_wait := 0.0
var turn_rate := 0.0
## Client: where the host says it is (it glides there).
var target_position := Vector2.INF

var _time := 0.0
var _total_warning := 1.0
## Scorch marks: [position (arena px), age].
var _scorch: Array[Array] = []
var _last_scorch := Vector2.INF
## The trail is drawn in the arena's coordinates, under the beam.
var _trail: Node2D


func _ready() -> void:
	z_as_relative = false
	z_index = 13  # over everything on the ground
	_trail = Node2D.new()
	_trail.top_level = true
	_trail.z_as_relative = false
	_trail.z_index = -1  # on the floor
	_trail.draw.connect(_draw_trail)
	add_child(_trail)


func setup(at: Vector2, warning_time: float) -> void:
	position = at
	warning = warning_time
	_total_warning = maxf(warning_time, 0.01)


func is_on() -> bool:
	return warning <= 0.0


func _process(delta: float) -> void:
	_time += delta
	if warning > 0.0:
		warning = maxf(warning - delta, 0.0)
		if warning <= 0.0:
			Arena.play_sound_in(Arena.of(self), &"laser_fire")
	if target_position != Vector2.INF:
		position = position.lerp(target_position, 1.0 - exp(-14.0 * delta))
	if is_on() and (_last_scorch == Vector2.INF or position.distance_to(_last_scorch) >= SCORCH_EVERY):
		_scorch.append([position, 0.0])
		_last_scorch = position
	for mark in _scorch:
		mark[1] += delta
	while not _scorch.is_empty() and _scorch[0][1] > SCORCH_LIFE:
		_scorch.pop_front()
	_trail.global_transform = get_parent().global_transform if get_parent() is Node2D else Transform2D.IDENTITY
	_trail.queue_redraw()
	queue_redraw()


## The burnt trail: one smooth ribbon along where the beam went - charred
## black at its edges, red-hot down its middle with a yellow-white line at
## its freshest. Along it, the middle cools (red, to dark red, to black),
## then the whole ribbon fades away. Drawn in layers, each a polyline with
## a color per point, so its sides run on unbroken.
func _draw_trail() -> void:
	if _scorch.size() < 2:
		return
	var points := PackedVector2Array()
	var edges := PackedColorArray()
	var middles := PackedColorArray()
	var cores := PackedColorArray()
	for mark in _scorch:
		points.append(mark[0])
		var age: float = mark[1] / SCORCH_LIFE  # 0 fresh .. 1 gone
		var fade := 1.0 - smoothstep(0.55, 1.0, age)
		var heat := clampf(1.0 - age / SCORCH_HOT, 0.0, 1.0)  # 1 red-hot .. 0 cold
		edges.append(Color(CHAR_COLOR, 0.75 * fade))
		middles.append(Color(CHAR_COLOR.lerp(EMBER_COLOR, heat * heat), 0.95 * fade))
		cores.append(Color(Color(1.0, 0.85, 0.5), clampf(heat * 2.0 - 1.0, 0.0, 1.0) * fade))
	# A softer, wider charring under it all, then the edges, the middle and
	# the hottest line.
	_trail.draw_polyline_colors(points, _faded(edges, 0.35), SCORCH_WIDTH * 1.35, true)
	_trail.draw_polyline_colors(points, edges, SCORCH_WIDTH, true)
	_trail.draw_polyline_colors(points, middles, GLOW_WIDTH, true)
	_trail.draw_polyline_colors(points, cores, CORE_WIDTH, true)
	# A soft red glow over the hot part, bleeding onto the floor round it.
	var glows := PackedColorArray()
	for i in points.size():
		var heat := clampf(1.0 - (_scorch[i][1] as float) / SCORCH_LIFE / SCORCH_HOT, 0.0, 1.0)
		glows.append(Color(EMBER_COLOR, 0.22 * heat))
	_trail.draw_polyline_colors(points, glows, SCORCH_WIDTH * 1.6, true)


static func _faded(colors: PackedColorArray, alpha: float) -> PackedColorArray:
	var result := PackedColorArray()
	for color in colors:
		result.append(Color(color, color.a * alpha))
	return result


func _draw() -> void:
	if not is_on():
		_draw_warning()
		return
	var flicker := 0.85 + 0.15 * sin(_time * 47.0)
	_draw_ground(flicker)
	_draw_column(flicker)
	_draw_sparks()


## Where it strikes: the floor glowing white-hot, shockwaves rippling out,
## smoke curling up.
func _draw_ground(flicker: float) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, REACH * 2.2, Color(GLOW_COLOR, 0.18 * flicker))
	draw_circle(Vector2.ZERO, REACH * 1.4, Color(GLOW_COLOR, 0.4 * flicker))
	draw_circle(Vector2.ZERO, REACH * 0.9, Color(HOT_COLOR, 0.7))
	draw_circle(Vector2.ZERO, REACH * 0.55, CORE_COLOR)
	for i in 3:
		var t := fposmod(_time * 1.6 + i / 3.0, 1.0)
		draw_arc(Vector2.ZERO, REACH * (0.8 + 2.4 * t), 0.0, TAU, 40, Color(HOT_COLOR, 0.6 * (1.0 - t)), 3.0 * (1.0 - t) + 1.0, true)
	draw_set_transform(Vector2.ZERO)
	for i in 4:
		var t := fposmod(_time * 0.9 + i * 0.25, 1.0)
		var at := Vector2(sin(i * 2.1 + _time * 1.7) * REACH * 0.8, -t * 46.0)
		draw_circle(at, 5.0 + 8.0 * t, Color(0.3, 0.28, 0.3, 0.35 * (1.0 - t)))


## The column of light: glow layers round a white-hot core, its edges
## rippling, rings of energy pouring down it.
func _draw_column(flicker: float) -> void:
	var width := 15.0 + 3.0 * sin(_time * 31.0)
	draw_rect(Rect2(-width * 1.6, -SKY, width * 3.2, SKY), Color(GLOW_COLOR, 0.12 * flicker))
	draw_rect(Rect2(-width, -SKY, width * 2.0, SKY), Color(GLOW_COLOR, 0.3 * flicker))
	# Rippling edges, waves running down them.
	for side in [-1.0, 1.0]:
		var edge := PackedVector2Array()
		for i in 41:
			var y := -SKY * (1.0 - i / 40.0)
			edge.append(Vector2(side * (width * 0.7 + sin(y * 0.05 + _time * 25.0) * 2.5), y))
		draw_polyline(edge, Color(HOT_COLOR, 0.7 * flicker), 2.0, true)
	draw_rect(Rect2(-width * 0.55, -SKY, width * 1.1, SKY), Color(GLOW_COLOR, 0.55 * flicker))
	draw_rect(Rect2(-width * 0.28, -SKY, width * 0.56, SKY), CORE_COLOR)
	# Rings of energy pouring down to the ground.
	for i in 5:
		var t := fposmod(_time * 2.2 + i / 5.0, 1.0)
		var y := -SKY * 0.45 * (1.0 - t * t)
		draw_set_transform(Vector2(0, y), 0.0, Vector2(1.0, 0.3))
		draw_arc(Vector2.ZERO, width * (0.9 + 0.6 * t), 0.0, TAU, 24, Color(CORE_COLOR, 0.25 + 0.5 * t), 2.0, true)
	draw_set_transform(Vector2.ZERO)


## Sparks spraying off where it strikes.
func _draw_sparks() -> void:
	for i in 10:
		var t := fposmod(_time * 2.6 + i / 10.0, 1.0)
		var direction := Vector2.RIGHT.rotated(i * 2.4 + floorf(_time * 2.6 + i / 10.0) * 1.9)
		var at := direction * Vector2(1.0, 0.5) * REACH * (0.6 + 2.2 * t) + Vector2(0, -28.0 * t * (1.0 - t) * 4.0)
		var tail := at - direction * Vector2(1.0, 0.5) * 5.0
		draw_line(tail, at, Color(1.0, 0.85, 0.5, 1.0 - t), 2.0 * (1.0 - t) + 0.5, true)


## Coming: a faint thread of light flickering down from the sky, sparks of
## light gathering in, and a ring closing on where it'll strike - all
## stronger as it gets close.
func _draw_warning() -> void:
	var k := 1.0 - warning / _total_warning
	var flicker := 0.5 + 0.5 * sin(_time * (10.0 + 30.0 * k))
	draw_rect(Rect2(-1.5 - 2.5 * k, -SKY, 3.0 + 5.0 * k, SKY), Color(GLOW_COLOR, (0.1 + 0.35 * k) * flicker))
	for i in 8:
		var t := fposmod(_time * 1.5 + i / 8.0, 1.0)
		var from := Vector2.RIGHT.rotated(i * TAU / 8.0 + _time) * Vector2(1.0, 0.5) * REACH * 3.0 * (1.0 - t)
		draw_circle(from, 1.5 + k, Color(1.0, 0.8, 0.8, t * k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	var ring := lerpf(REACH * 3.0, REACH, k)
	draw_arc(Vector2.ZERO, ring, 0.0, TAU, 40, Color(GLOW_COLOR, 0.3 + 0.5 * k), 2.0 + 2.0 * k, true)
	draw_circle(Vector2.ZERO, REACH * k, Color(GLOW_COLOR, 0.25 * k * flicker))
	draw_set_transform(Vector2.ZERO)
