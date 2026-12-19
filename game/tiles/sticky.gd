class_name Sticky
extends Node2D
## Sticky goo: players wade through it slowly (GameSettings.sticky_slowdown,
## see Player.get_speed). Neighbouring goo joins into one puddle (see
## TileConnections), and bubbles swell and pop on it.

const FLOOR_COLOR := Color("262d45")
const GOO_COLOR := Color("8a3fb8")
const GOO_LIGHT := Color("b766e0")
const RIM_COLOR := Color(0.85, 0.6, 1.0, 0.55)
const BUBBLE_COLOR := Color(0.85, 0.65, 1.0, 0.7)
const INSET := 2.0
const RADIUS := 10.0
const BUBBLES := 3

## Which neighbours are goo too (TileConnections bits).
var neighbors := 0

var _time := 0.0
## Per bubble: [position, size, cycle length, phase].
var _bubbles: Array[Array] = []


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


func _ready() -> void:
	GameClock.shown_only(self)
	z_index = -1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Grid.world_to_grid(position + Vector2.ONE))
	for i in BUBBLES:
		_bubbles.append([Vector2(rng.randf_range(12, 52), rng.randf_range(12, 52)), rng.randf_range(3.0, 6.0),
			rng.randf_range(1.6, 3.0), rng.randf()])


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	draw_rect(Rect2(0, 0, size, size), FLOOR_COLOR)
	var outline := TileConnections.outline(neighbors, INSET, RADIUS)
	# Slow sheen across the goo.
	var colors := PackedColorArray()
	for point in outline:
		var arena_point := position + point
		var wave := 0.5 + 0.5 * sin((arena_point.x - arena_point.y) / 90.0 + _time * 0.8)
		colors.append(GOO_COLOR.lerp(GOO_LIGHT, wave * 0.5))
	draw_polygon(outline, colors)
	TileConnections.draw_rim(self, neighbors, INSET, RADIUS, RIM_COLOR, 2.0)
	# Bubbles: swell, then pop with a little ring.
	for bubble in _bubbles:
		var t := fposmod(_time / bubble[2] + bubble[3], 1.0)
		var at: Vector2 = bubble[0]
		if t < 0.8:
			var r: float = bubble[1] * (t / 0.8)
			draw_circle(at, r, Color(GOO_LIGHT, 0.8))
			draw_arc(at, r, 0.0, TAU, 12, BUBBLE_COLOR, 1.2, true)
			draw_circle(at + Vector2(-r * 0.35, -r * 0.35), r * 0.25, Color(1, 1, 1, 0.6))
		else:
			var pop := (t - 0.8) / 0.2
			draw_arc(at, bubble[1] * (1.0 + pop), 0.0, TAU, 12, Color(BUBBLE_COLOR, 1.0 - pop), 1.2, true)
