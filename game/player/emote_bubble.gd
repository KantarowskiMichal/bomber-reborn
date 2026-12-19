class_name EmoteBubble
extends Node2D
## A speech bubble over a player's head showing their emote (see Emotes):
## it pops up, stays Emotes.DURATION seconds, then fades. Drawn over
## everything else in the arena.

const RADIUS := 13.0
## How far above the player's middle the bubble sits.
const HEIGHT := 40.0
const POP_TIME := 0.15
const FADE_TIME := 0.3
const FILL := Color(1, 1, 1, 0.95)
const OUTLINE := Color(0.16, 0.12, 0.1)

var emote := -1
var _time := 0.0


func _init() -> void:
	z_as_relative = false
	z_index = 100
	visible = false


func show_emote(which: int) -> void:
	emote = which
	_time = 0.0
	visible = true
	modulate.a = 1.0
	queue_redraw()


func clear() -> void:
	emote = -1
	visible = false


func _ready() -> void:
	GameClock.shown_only(self)


func _process(delta: float) -> void:
	if emote < 0:
		return
	_time += delta
	if _time >= Emotes.DURATION:
		clear()
		return
	modulate.a = clampf((Emotes.DURATION - _time) / FADE_TIME, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if emote < 0:
		return
	# Pops in a touch too big and settles; fades at the end.
	var pop := clampf(_time / POP_TIME, 0.0, 1.0)
	var size := lerpf(0.3, 1.0, pop) + 0.15 * sin(pop * PI)
	draw_set_transform(Vector2(0, -HEIGHT), 0.0, Vector2.ONE * size)
	var tail := PackedVector2Array([Vector2(-5, RADIUS - 3), Vector2(5, RADIUS - 3), Vector2(0, RADIUS + 7)])
	draw_colored_polygon(tail, OUTLINE)
	draw_circle(Vector2.ZERO, RADIUS + 2.0, OUTLINE)
	draw_colored_polygon(PackedVector2Array([Vector2(-3.5, RADIUS - 3), Vector2(3.5, RADIUS - 3), Vector2(0, RADIUS + 4)]),
		FILL)
	draw_circle(Vector2.ZERO, RADIUS, FILL)
	Emotes.draw_icon(self, emote, Vector2.ZERO, RADIUS * 0.78)
