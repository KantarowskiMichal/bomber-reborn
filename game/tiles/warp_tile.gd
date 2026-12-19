class_name WarpTile
extends Node2D
## Warp field: whatever walks or slides in comes straight out the other side
## - where a line in its direction leaves the field (see Arena.warp_exit).
## Neighbouring warp tiles join into one field (see TileConnections); light
## ripples across it and sparks drift through.

const FLOOR_COLOR := Color("262d45")
const DEEP := Color("1d1250")
const GLOW := Color("6b5cff")
const RIM_COLOR := Color(0.7, 0.65, 1.0, 0.8)
const INSET := 2.0
const RADIUS := 8.0
const SPARKS := 4

## Which neighbours are warp too (TileConnections bits).
var neighbors := 0

var _time := 0.0
var _seed := 0


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


func _ready() -> void:
	GameClock.shown_only(self)
	z_index = -1
	_seed = absi(hash(Grid.world_to_grid(position + Vector2.ONE)))


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	draw_rect(Rect2(0, 0, size, size), FLOOR_COLOR)
	var outline := TileConnections.outline(neighbors, INSET, RADIUS)
	# Rippling light, continuous across the field (worked out in arena space).
	var colors := PackedColorArray()
	for point in outline:
		var p := position + point
		var wave := 0.5 + 0.5 * sin(p.x / 40.0 + _time * 2.2) * sin(p.y / 47.0 - _time * 1.7)
		colors.append(DEEP.lerp(GLOW, wave * 0.75))
	draw_polygon(outline, colors)
	# Sparks drifting through.
	for i in SPARKS:
		var t := fposmod(_time * 0.35 + float(i) / SPARKS + (_seed % 97) / 97.0, 1.0)
		var x := fposmod(float((_seed >> i) % 53) + 6.0, size - 12.0) + 6.0
		var at := Vector2(x + sin(_time * 3.0 + i) * 4.0, size * (1.0 - t))
		draw_circle(at, 1.8, Color(0.85, 0.85, 1.0, sin(t * PI)))
	var pulse := 0.6 + 0.4 * sin(_time * 3.0)
	TileConnections.draw_rim(self, neighbors, INSET, RADIUS, Color(RIM_COLOR, RIM_COLOR.a * pulse), 2.5)
