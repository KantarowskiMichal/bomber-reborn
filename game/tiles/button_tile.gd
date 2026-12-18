class_name ButtonTile
extends Node2D
## Floor button (LevelData.Tile.BUTTON): pressed while a player stands on
## it or a bomb lies on it or slides over it; switches its channel (see
## Arena's WIRING). Walked over like floor.
##
## In one of LevelData.BUTTON_STYLES, its cap in its channel's color -
## pushed in while pressed, lit while it's switched on:
## - "arcade": a round cap on a riveted steel plate,
## - "mushroom": a domed cap on a hazard-striped ring,
## - "rune": a stone slab whose rune lights up.
## A timer button's ring runs down while it's on after being let go; its
## mode (LevelData.BUTTON_MODES) shows as a small mark at the bottom.

const T := preload("res://game/tiles/tile_art.gd")
const PRESS_TIME := 0.08
const MARK := Color("a3afd8")

var channel := 1
var style := "arcade"
## LevelData.BUTTON_MODES - shown as a small mark.
var mode := "hold"
## Something's on it.
var pressed := false
## Its channel is on because of it.
var on := false
## A timer button let go: how much of its time is left (0..1; -1: none).
var timer_left := -1.0
var _timer := 0.0
var _timer_total := 0.0

## How far in the cap is (0 up .. 1 in).
var _push := 0.0
var _time := 0.0


func _ready() -> void:
	z_index = -1


## Pressed in or not, on or not - a timer button let go counting down
## `timer` seconds till it goes off.
func set_state(is_pressed: bool, is_on: bool, timer := 0.0) -> void:
	pressed = is_pressed
	on = is_on
	_timer = timer
	_timer_total = maxf(timer, 0.01)
	timer_left = 1.0 if timer > 0.0 else -1.0
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_push = move_toward(_push, 1.0 if pressed else 0.0, delta / PRESS_TIME)
	if timer_left >= 0.0:
		_timer = maxf(_timer - delta, 0.0)
		timer_left = _timer / _timer_total if on else -1.0
	queue_redraw()


func _draw() -> void:
	var color := WireColors.of(channel)
	match style:
		"mushroom":
			_draw_mushroom(color)
		"rune":
			_draw_rune(color)
		_:
			_draw_arcade(color)
	if timer_left >= 0.0:
		var center := Vector2(32, 32)
		draw_arc(center, 29.0, 0.0, TAU, 48, Color(T.OUTLINE, 0.8), 4.0, true)
		draw_arc(center, 29.0, -PI / 2.0, -PI / 2.0 + TAU * timer_left, 48, color.lightened(0.3), 2.5, true)
	_draw_mode_mark(Vector2(32, 59.5))


func _draw_arcade(color: Color) -> void:
	T.block(self, Rect2(8, 8, 48, 44), 5)
	for p: Vector2 in [Vector2(13, 13), Vector2(51, 13), Vector2(13, 47), Vector2(51, 47)]:
		T.rivet(self, p)
	var depth := lerpf(5.0, 1.0, _push)
	var center := Vector2(32, 28 + 4.0 * _push)
	if on:
		draw_circle(Vector2(32, 30), 19, Color(color, 0.3))
	draw_circle(Vector2(32, 32), 16, T.OUTLINE)
	draw_circle(Vector2(32, 32), 15, T.PIT)
	# The cap's side, then its top.
	draw_rect(Rect2(center.x - 13, center.y, 26, depth), color.darkened(0.45))
	draw_circle(center + Vector2(0, depth), 13, color.darkened(0.45))
	draw_circle(center, 13, color if on else color.darkened(0.25))
	draw_circle(center + Vector2(-4, -4), 4, Color(1, 1, 1, 0.45 if on else 0.3))


func _draw_mushroom(color: Color) -> void:
	var c := Vector2(32, 34)
	# The hazard ring it stands in.
	draw_circle(c + Vector2(0, 3), 25, T.OUTLINE)
	draw_circle(c, 25, T.OUTLINE)
	for i in 16:
		var a0 := TAU * i / 16.0
		var a1 := TAU * (i + 1) / 16.0
		draw_colored_polygon(PackedVector2Array([c + Vector2.from_angle(a0) * 17, c + Vector2.from_angle(a0) * 24,
			c + Vector2.from_angle(a1) * 24, c + Vector2.from_angle(a1) * 17]), T.HAZARD if i % 2 == 0 else T.HAZARD_DARK)
	draw_circle(c, 17, T.FRONT)
	if on:
		draw_circle(c, 17, Color(color, 0.35))
	var lift := lerpf(6.0, 1.0, _push)
	var top := c - Vector2(0, lift)
	draw_circle(top + Vector2(0, lift), 14, T.OUTLINE)
	draw_rect(Rect2(top.x - 14, top.y, 28, lift), color.darkened(0.5))
	draw_circle(top, 14, T.OUTLINE)
	draw_circle(top, 13, color if on else color.darkened(0.25))
	draw_circle(top + Vector2(-4, -5), 5, Color(1, 1, 1, 0.4))
	draw_circle(top + Vector2(-5, -6), 2, Color(1, 1, 1, 0.7))


const RUNE_LINES := [[Vector2(0, -12), Vector2(0, 12)], [Vector2(0, -12), Vector2(-9, -3)],
	[Vector2(0, -12), Vector2(9, -3)], [Vector2(-8, 4), Vector2(8, 4)], [Vector2(0, 12), Vector2(-6, 8)],
	[Vector2(0, 12), Vector2(6, 8)]]


func _draw_rune(color: Color) -> void:
	var sink := 3.0 * _push
	T.rbox(self, Rect2(5, 7, 54, 52), T.OUTLINE, 3)
	T.rbox(self, Rect2(6, 8, 52, 50), T.PIT, 2)
	T.block(self, Rect2(8, 8 + sink, 48, 42), 6.0 - sink, T.STONE, T.STONE_DARK, 2)
	# A couple of cracks.
	draw_line(Vector2(12, 14 + sink), Vector2(18, 18 + sink), T.STONE_DARK, 1.0)
	draw_line(Vector2(50, 42 + sink), Vector2(45, 38 + sink), T.STONE_DARK, 1.0)
	var c := Vector2(32, 29 + sink)
	if on:
		var glow := 0.3 + 0.1 * sin(_time * 4.0)
		for line: Array in RUNE_LINES:
			draw_line(c + line[0], c + line[1], Color(color, glow), 6.0, true)
	for line: Array in RUNE_LINES:
		draw_line(c + line[0], c + line[1], color if on else T.RUNE_DARK, 2.5, true)


## Its mode: toggle two dots, once one bar, timer a clock (hold: nothing).
func _draw_mode_mark(at: Vector2) -> void:
	match mode:
		"toggle":
			draw_circle(at + Vector2(-3, 0), 1.6, MARK)
			draw_circle(at + Vector2(3, 0), 1.6, MARK)
		"once":
			draw_line(at + Vector2(-4, 0), at + Vector2(4, 0), MARK, 2.0)
		"timer":
			draw_arc(at, 2.5, 0.0, TAU, 12, MARK, 1.2, true)
			draw_line(at, at + Vector2(0, -2.0), MARK, 1.2)
