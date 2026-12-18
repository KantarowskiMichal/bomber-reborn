class_name GasVentTile
extends Node2D
## Gas vent (LevelData.Tile.GAS_VENT, or put down by the gas vent item): a
## grate in the floor that puffs explosive gas out round it (see
## Arena._update_vents). Walked over like floor.
##
## A round grate in a riveted plate, yellow-green gas glowing under its
## slots and wisps curling up out of it; it heaves a puff when it lets gas
## out (puff()). Switched off (wired, its channel says so): dark, still.
## One that runs out (an item's): a ring round it shows the time left.

const PLATE_COLOR := Color("23283a")
const RIM_COLOR := Color("8a93ad")
const RIM_DARK := Color("4a5068")
const SHAFT := Color("0b0d12")
const GAS := MistTile.GAS_COLOR
const GAS_DARK := MistTile.GAS_DARK
const PUFF_TIME := 0.6
const SLOTS := 5

## Letting gas out (false: switched off).
var powered := true:
	set(value):
		powered = value
		modulate = Color.WHITE if powered else Color(0.6, 0.6, 0.66)
		queue_redraw()
## An item's vent: how much of its time is left (0..1; -1: it lasts).
var life_left := -1.0
var _life := 0.0
var _life_total := 0.0
## The color of whoever put it down (an item's), else none.
var accent := Color.TRANSPARENT

var _time := 0.0
## Seconds since it last puffed.
var _since_puff := 10.0


func _ready() -> void:
	z_index = -1


## It's there for `seconds` (an item's): the ring counts them down.
func set_life(seconds: float) -> void:
	_life = seconds
	_life_total = maxf(seconds, 0.01)
	life_left = 1.0


## Gas comes out: the grate heaves and a cloud billows up.
func puff() -> void:
	_since_puff = 0.0


func _process(delta: float) -> void:
	if powered:
		_time += delta
	_since_puff += delta
	if life_left >= 0.0:
		_life = maxf(_life - delta, 0.0)
		life_left = _life / _life_total
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	var center := Vector2.ONE * size * 0.5
	draw_rect(Rect2(0, 0, size, size), PLATE_COLOR)
	for corner: Vector2 in [Vector2(6, 6), Vector2(size - 6, 6), Vector2(6, size - 6), Vector2(size - 6, size - 6)]:
		draw_circle(corner, 2.0, RIM_DARK)
	# The shaft, gas glowing down in it.
	var radius := size * 0.36
	draw_circle(center, radius + 2.5, RIM_DARK)
	draw_circle(center, radius, SHAFT)
	var glow := (0.35 + 0.15 * sin(_time * 2.2)) if powered else 0.08
	var t := clampf(_since_puff / PUFF_TIME, 0.0, 1.0)
	glow += (1.0 - t) * 0.5 if powered else 0.0
	draw_circle(center, radius * 0.85, Color(GAS_DARK, glow))
	draw_circle(center, radius * 0.5, Color(GAS, glow * 0.8))
	# The grate's slots across it.
	for i in SLOTS:
		var y := center.y - radius + (i + 0.5) * radius * 2.0 / SLOTS
		var half := sqrt(maxf(radius * radius - (y - center.y) * (y - center.y), 0.0)) - 1.5
		draw_line(Vector2(center.x - half, y), Vector2(center.x + half, y), RIM_COLOR, 2.5, true)
	draw_arc(center, radius, 0.0, TAU, 32, RIM_COLOR, 2.0, true)
	if accent.a > 0.0:
		draw_arc(center, radius + 2.5, 0.0, TAU, 32, Color(accent, 0.8), 1.5, true)
	if not powered:
		return
	# Wisps curling up out of it.
	for i in 3:
		var phase := fmod(_time * 0.6 + i / 3.0, 1.0)
		var at := center + Vector2(sin(_time * 1.7 + i * 2.1) * radius * 0.5, -phase * size * 0.45)
		draw_circle(at, 3.0 + phase * 4.0, Color(GAS, 0.35 * (1.0 - phase)))
	# A puff: a ring of gas billowing out.
	if t < 1.0:
		for i in 6:
			var angle := i * TAU / 6.0 + 0.4
			var at := center + Vector2.from_angle(angle) * radius * (0.4 + t * 0.9)
			draw_circle(at, 4.0 + t * 5.0, Color(GAS, 0.5 * (1.0 - t)))
	if life_left >= 0.0:
		draw_arc(center, size * 0.46, -PI / 2.0, -PI / 2.0 + TAU * life_left, 32, Color(GAS, 0.8), 2.0, true)
