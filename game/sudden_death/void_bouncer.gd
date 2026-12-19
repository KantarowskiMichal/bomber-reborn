class_name VoidBouncer
extends Node2D
## The void's herald (sudden death, see SuddenDeath): a grinning bomb with a
## face that bounces round the arena. Every tile it lands on falls away into
## the void. It drops in from the sky, hops from tile to tile - squashing as
## it lands, stretching as it leaps, eyes on where it's going next - and
## leaps off out of sight when there's nothing left to break.
##
## Only the picture: on the host, SuddenDeath decides where it hops and
## breaks the tile when it lands (`landed`). Clients show the same.

signal landed(cell: Vector2i)

const BombTexture := preload("res://game/bomb/bomb.svg")
const SIZE := 54.0
## Leaping in from (and away to) this high above.
const SKY_HEIGHT := 900.0
const SHADOW_COLOR := Color(0, 0, 0, 0.35)
const EYE_WHITE := Color(1, 1, 1)
const PUPIL := Color(0.05, 0.05, 0.1)
const MOUTH := Color(0.95, 0.3, 0.3)

var cell := Vector2i(-1, -1)

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _target := Vector2i.ZERO
var _duration := 1.0
var _time := 0.0
var _hopping := false
var _from_sky := false
var _leaving := false
## Seconds since the last landing (the squash wobble).
var _since_landing := 10.0
var _clock := 0.0


func _ready() -> void:
	z_index = 12  # over the players


## Hops to `target` over `duration` seconds - from `from`, or dropping in
## from the sky if it isn't anywhere yet (from = (-1, -1)).
func hop(from: Vector2i, target: Vector2i, duration: float) -> void:
	_from_sky = from.x < 0 and cell.x < 0
	if not _from_sky:
		_from = Grid.grid_to_world(from if from.x >= 0 else cell)
	_to = Grid.grid_to_world(target)
	if _from_sky:
		_from = _to
		position = _to
	_target = target
	_duration = maxf(duration, 0.05)
	_time = 0.0
	_hopping = true
	if not _from_sky:
		Arena.play_sound_everywhere_in(Arena.of(self), &"void_hop")


## Nothing left to break: one last leap, up and away.
func leave() -> void:
	_leaving = true
	_from = position
	_to = position
	_duration = 0.6
	_time = 0.0
	_hopping = true


func _process(delta: float) -> void:
	_clock += delta
	_since_landing += delta
	if _hopping:
		_time += delta
		if _time >= _duration:
			_hopping = false
			if _leaving:
				queue_free()
				return
			position = _to
			cell = _target
			_since_landing = 0.0
			landed.emit(cell)
	queue_redraw()


## Progress through the hop (0..1), and how high it is now.
func _height() -> float:
	if not _hopping:
		return 0.0
	var t := clampf(_time / _duration, 0.0, 1.0)
	if _from_sky:
		return SKY_HEIGHT * (1.0 - t) * (1.0 - t)
	if _leaving:
		return SKY_HEIGHT * t * t
	var arc := 36.0 + _from.distance_to(_to) * 0.35
	return 4.0 * arc * t * (1.0 - t)


func _draw() -> void:
	var t := clampf(_time / _duration, 0.0, 1.0) if _hopping else 1.0
	var ground := _from.lerp(_to, t) - position if _hopping and not _from_sky else Vector2.ZERO
	var height := _height()
	# Shadow on the floor, smaller the higher it is.
	var shadow_scale := clampf(1.0 - height / 300.0, 0.25, 1.0)
	draw_set_transform(ground + Vector2(0, SIZE * 0.32), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, SIZE * 0.42 * shadow_scale, SHADOW_COLOR)

	# Squash as it lands (wobbling out), stretch as it flies.
	var squash := Vector2.ONE
	if _since_landing < 0.3:
		var w := sin(_since_landing / 0.3 * PI * 2.0) * (1.0 - _since_landing / 0.3) * 0.25
		squash = Vector2(1.0 + w, 1.0 - w)
	elif _hopping and not _from_sky:
		var stretch := 0.12 * sin(t * PI)
		squash = Vector2(1.0 - stretch, 1.0 + stretch)
	var body := ground + Vector2(0, -height)
	draw_set_transform(body + Vector2(0, SIZE * 0.5 * (1.0 - squash.y)), sin(_clock * 3.0) * 0.08, squash)
	draw_texture_rect(BombTexture, Rect2(-SIZE * 0.5, -SIZE * 0.5, SIZE, SIZE), false)
	draw_circle(Vector2(SIZE * 0.22, -SIZE * 0.46), 4.0 + 2.0 * sin(_clock * 40.0), Color(1, 0.8, 0.3))
	_draw_face()
	draw_set_transform(Vector2.ZERO)


## Big eyes looking where it's going, and a wide grin.
func _draw_face() -> void:
	var look := Vector2.ZERO
	if _hopping and _to != _from:
		look = (_to - _from).normalized() * 2.5
	for side in [-1.0, 1.0]:
		var eye := Vector2(side * SIZE * 0.15, SIZE * 0.02)
		draw_circle(eye, SIZE * 0.11, EYE_WHITE)
		draw_circle(eye + look, SIZE * 0.055, PUPIL)
	var grin := PackedVector2Array()
	for i in 9:
		var a := lerpf(0.15 * PI, 0.85 * PI, i / 8.0)
		grin.append(Vector2(cos(a) * SIZE * 0.17, SIZE * 0.1 + sin(a) * SIZE * 0.1))
	draw_colored_polygon(grin, MOUTH)
	draw_polyline(grin, PUPIL, 1.5, true)
