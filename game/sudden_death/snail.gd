class_name Snail
extends Node2D
## Sudden death's snail (see SuddenDeath): a big snail that slides after the
## nearest player - over walls, crates and holes alike - getting faster all
## the time. Whoever it touches is eaten.
##
## Only the picture, and where it is: on the host, SuddenDeath moves it
## (crawl_toward) and decides who it eats; clients are told where it is (see
## SuddenDeath.apply_snapshot). It leaves a trail of slime that dries up.

## How far from its middle it eats (px) - a little short of how big it looks.
const REACH := 20.0
const BODY_COLOR := Color(0.72, 0.85, 0.45)
const SHELL_COLOR := Color(0.75, 0.45, 0.2)
const SHELL_LINE := Color(0.45, 0.25, 0.1)
const SLIME_COLOR := Color(0.75, 0.95, 0.6, 0.35)
## The slime trail: a drop every this many px, drying up in this many seconds.
const SLIME_EVERY := 6.0
const SLIME_LIFE := 2.5

## Which way it faces: -1 left, 1 right.
var facing := 1.0
var _time := 0.0
## Popping in at the start: 0 -> 1.
var _appear := 0.0
## Slime drops: [position (arena px), age].
var _slime: Array[Array] = []
var _last_drop := Vector2.INF
## Client: where the host says it is (it glides there).
var target_position := Vector2.INF


func _ready() -> void:
	z_index = 12  # over the blocks and players


## Host: slides `distance` px towards `point`.
func crawl_toward(point: Vector2, distance: float) -> void:
	var step := position.move_toward(point, distance) - position
	if absf(step.x) > 0.01:
		facing = signf(step.x)
	position += step


func _process(delta: float) -> void:
	_time += delta
	_appear = minf(_appear + delta * 2.5, 1.0)
	if target_position != Vector2.INF:
		var step := target_position - position
		if absf(step.x) > 0.5:
			facing = signf(step.x)
		position = position.lerp(target_position, 1.0 - exp(-12.0 * delta))
	if _last_drop == Vector2.INF or position.distance_to(_last_drop) >= SLIME_EVERY:
		_slime.append([position + Vector2(0, 10), 0.0])
		_last_drop = position
	for drop in _slime:
		drop[1] += delta
	while not _slime.is_empty() and _slime[0][1] > SLIME_LIFE:
		_slime.pop_front()
	queue_redraw()


func _draw() -> void:
	# The slime trail (in arena coordinates: undo our own position).
	for drop in _slime:
		var fade: float = 1.0 - drop[1] / SLIME_LIFE
		draw_set_transform((drop[0] as Vector2) - position, 0.0, Vector2(1.0, 0.5))
		draw_circle(Vector2.ZERO, 9.0, Color(SLIME_COLOR, SLIME_COLOR.a * fade))
	draw_set_transform(Vector2.ZERO)

	var pop := ease(_appear, -2.0) * (1.0 + 0.15 * sin(_appear * PI))
	var crawl := sin(_time * 8.0)  # its body stretching and bunching as it slides
	# Shadow.
	draw_set_transform(Vector2(0, 14) * pop, 0.0, Vector2(facing * pop * 1.4, pop * 0.4))
	draw_circle(Vector2.ZERO, 18.0, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing * pop, pop))
	# The body: a long soft foot along the ground, its head up on a neck at
	# the front.
	var length := 34.0 + crawl * 2.5
	var foot := Rect2(-length * 0.55, 2.0, length, 11.0)
	var body_line := BODY_COLOR.darkened(0.4)
	draw_circle(Vector2(foot.position.x + 5.5, foot.position.y + 5.5), 5.5, BODY_COLOR)
	draw_rect(Rect2(foot.position.x + 5.5, foot.position.y, foot.size.x - 5.5, foot.size.y), BODY_COLOR)
	var head := Vector2(foot.end.x - 4.0, -6.0)
	draw_line(Vector2(head.x - 2.0, foot.end.y - 2.0), head, BODY_COLOR, 12.0, true)
	draw_circle(head, 8.0, BODY_COLOR)
	draw_arc(head, 8.0, -PI, PI * 0.35, 16, body_line, 1.5, true)
	draw_line(Vector2(foot.position.x + 5.5, foot.end.y), Vector2(foot.end.x + 2.0, foot.end.y), body_line, 1.5, true)
	# Eye stalks, swaying, with eyes on the ends.
	for i in 2:
		var tip := head + Vector2(-3.0 + i * 6.0 + sin(_time * 3.0 + i) * 2.0, -15.0 - i * 2.0)
		draw_line(head + Vector2(-2.0 + i * 4.0, -5.0), tip, BODY_COLOR.darkened(0.15), 3.0, true)
		draw_circle(tip, 4.0, Color.WHITE)
		draw_circle(tip + Vector2(1.5, 0.5), 2.0, Color(0.05, 0.05, 0.1))
	# A wide grin.
	draw_arc(head + Vector2(2.0, 1.0), 4.0, 0.2, PI * 0.8, 8, Color(0.3, 0.1, 0.1), 1.5, true)
	# The shell: a spiral on its back.
	var shell := Vector2(-7.0, -7.0 - absf(crawl) * 1.5)
	draw_circle(shell, 15.0, SHELL_COLOR)
	draw_arc(shell, 15.0, 0.0, TAU, 32, SHELL_LINE, 2.0, true)
	var spiral := PackedVector2Array()
	for i in 40:
		var angle := i * 0.35
		spiral.append(shell + Vector2.RIGHT.rotated(angle) * (12.0 - i * 0.28))
	draw_polyline(spiral, SHELL_LINE, 2.0, true)
	draw_circle(shell + Vector2(-5, -6), 3.5, Color(1, 1, 1, 0.3))
	draw_set_transform(Vector2.ZERO)
