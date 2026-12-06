class_name MistTile
extends Node2D
## A mist hanging over a cell (the level's effect layer, see LevelData): over
## the floor and whatever stands on it, under bombs and players. Purely
## visual - Player works out what being in it does.
##
## - Speed mist: a pale, breezy haze with gusts of wind streaking through
##   (see GameSettings.speed_mist_boost).
## - Poison mist: a sickly green fog rolling slowly, bubbles rising out of
##   it (see GameSettings.poison_mist_time).
##
## Neighbouring mist of the same kind joins into one cloud (TileConnections),
## and the puffs drift in arena space, so a cloud moves as a whole.

const SPEED_COLOR := Color(0.6, 0.95, 1.0)
const POISON_COLOR := Color(0.45, 0.85, 0.15)
const POISON_DARK := Color(0.2, 0.45, 0.05)
const INSET := 3.0
const RADIUS := 14.0
const PUFFS := 4
const STREAKS := 3
const BUBBLES := 2
## Over blocks and power-ups' floor, under power-ups, bombs and players.
const Z_INDEX := 1

## LevelData.Tile.SPEED_MIST or POISON_MIST.
var kind := LevelData.Tile.SPEED_MIST
## Which neighbours are the same mist (TileConnections bits).
var neighbors := 0

var _time := 0.0
var _seed := 0


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


func _ready() -> void:
	z_index = Z_INDEX
	_seed = absi(hash(Grid.world_to_grid(position + Vector2.ONE)))
	_time = float(_seed % 1000) / 100.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func is_poison() -> bool:
	return kind == LevelData.Tile.POISON_MIST


func _draw() -> void:
	var color := POISON_COLOR if is_poison() else SPEED_COLOR
	var size := float(Grid.TILE_SIZE)
	# The haze itself, breathing a little.
	var breath := 0.5 + 0.5 * sin(_time * (1.3 if is_poison() else 2.1))
	var outline := TileConnections.outline(neighbors, INSET, RADIUS)
	draw_colored_polygon(outline, Color(color, (0.2 if is_poison() else 0.14) + 0.05 * breath))
	# Puffs rolling through: placed in arena space, so they carry on across
	# a cloud's tiles, and kept to this tile's surface.
	var rect := Rect2(Vector2.ONE * INSET, Vector2.ONE * (size - INSET * 2.0))
	var drift_speed := 6.0 if is_poison() else 22.0
	for i in PUFFS:
		var lane := float(i) / PUFFS
		var local := Vector2(
			fposmod(position.x + _time * drift_speed + lane * 97.0 + float(_seed % 31), size),
			fposmod(lane * size + 9.0 * sin(_time * 0.7 + i + position.x * 0.01), size))
		var reach := 11.0 + 5.0 * sin(_time * 0.9 + i * 1.7)
		var puff_color := POISON_DARK if is_poison() and i % 2 == 0 else color
		draw_circle(local.clamp(rect.position + Vector2.ONE * 6.0, rect.end - Vector2.ONE * 6.0), reach,
			Color(puff_color, 0.1 + 0.05 * breath))
	if is_poison():
		_draw_bubbles(size)
	else:
		_draw_streaks(size)


## Speed mist: thin gusts streaking across.
func _draw_streaks(size: float) -> void:
	for i in STREAKS:
		var t := fposmod(_time * 1.4 + float(i) / STREAKS + float((_seed >> i) % 17) / 17.0, 1.0)
		var y := INSET + 6.0 + float((_seed >> (i * 3)) % 41) + 4.0 * sin(_time * 2.0 + i)
		var x := -12.0 + t * (size + 24.0)
		var length := 10.0 + 8.0 * sin(t * PI)
		var from := Vector2(clampf(x - length, INSET, size - INSET), minf(y, size - INSET - 2.0))
		var to := Vector2(clampf(x, INSET, size - INSET), from.y)
		if to.x - from.x > 1.0:
			draw_line(from, to, Color(1.0, 1.0, 1.0, 0.55 * sin(t * PI)), 1.5, true)


## Poison mist: bubbles swelling up out of the fog and popping.
func _draw_bubbles(size: float) -> void:
	for i in BUBBLES:
		var t := fposmod(_time * 0.45 + float(i) / BUBBLES + float(_seed % 13) / 13.0, 1.0)
		var x := INSET + 10.0 + float((_seed >> (i * 4)) % int(size - INSET * 2.0 - 20.0))
		var at := Vector2(x + 3.0 * sin(_time * 3.0 + i), size - INSET - 8.0 - t * (size * 0.6))
		var radius := 1.5 + 3.0 * t
		if t < 0.9:
			draw_arc(at, radius, 0.0, TAU, 12, Color(0.75, 1.0, 0.4, 0.6), 1.2, true)
		else:
			# Popping: a few specks flying out.
			var pop := (t - 0.9) / 0.1
			for k in 4:
				var dir := Vector2.RIGHT.rotated(TAU * k / 4.0 + 0.4)
				draw_circle(at + dir * (radius + 4.0 * pop), 1.0, Color(0.75, 1.0, 0.4, 0.6 * (1.0 - pop)))
