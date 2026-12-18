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
## - Daze mist: a violet haze with spirals turning in it (controls turn
##   around inside - see Player.is_dazed).
## - Gas mist: a thick yellow-green gas, wisps curling up out of it (fire
##   sets the whole cloud alight - see Arena.ignite_gas).
## - Storm mist: a dark thundercloud, flickering, sparks crackling (lightning
##   strikes in it - see Arena._update_storms).
##
## Neighbouring mist of the same kind joins into one cloud (TileConnections),
## and the puffs drift in arena space, so a cloud moves as a whole.

const SPEED_COLOR := Color(0.6, 0.95, 1.0)
const POISON_COLOR := Color(0.45, 0.85, 0.15)
const POISON_DARK := Color(0.2, 0.45, 0.05)
const DAZE_COLOR := Color(0.78, 0.45, 1.0)
const GAS_COLOR := Color(0.85, 0.9, 0.25)
const GAS_DARK := Color(0.55, 0.6, 0.1)
const STORM_COLOR := Color(0.32, 0.36, 0.55)
const STORM_DARK := Color(0.08, 0.09, 0.16)
const STORM_SPARK := Color(0.8, 0.9, 1.0)
## Each kind: haze color, haze opacity, breathing speed, drift speed of the
## puffs, and the darker color every other puff takes (or none).
const LOOKS := {
	LevelData.Tile.SPEED_MIST: [SPEED_COLOR, 0.14, 2.1, 22.0, null],
	LevelData.Tile.POISON_MIST: [POISON_COLOR, 0.2, 1.3, 6.0, POISON_DARK],
	LevelData.Tile.DAZE_MIST: [DAZE_COLOR, 0.16, 1.7, 10.0, null],
	LevelData.Tile.GAS_MIST: [GAS_COLOR, 0.22, 0.9, 4.0, GAS_DARK],
	LevelData.Tile.STORM_MIST: [STORM_COLOR, 0.36, 1.1, 9.0, STORM_DARK],
}
const INSET := 3.0
const RADIUS := 14.0
const PUFFS := 4
const STREAKS := 3
const BUBBLES := 2
## Over blocks and power-ups' floor, under power-ups, bombs and players.
const Z_INDEX := 1

## The mist's LevelData.Tile (see LOOKS).
var kind := LevelData.Tile.SPEED_MIST
## Which neighbours are the same mist (TileConnections bits).
var neighbors := 0

var _time := 0.0
var _seed := 0
## The haze's shape: worked out when the neighbours change, not every frame.
var _outline := PackedVector2Array()


func set_neighbors(mask: int) -> void:
	neighbors = mask
	_outline = TileConnections.outline(neighbors, INSET, RADIUS)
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
	var look: Array = LOOKS.get(kind, LOOKS[LevelData.Tile.SPEED_MIST])
	var color: Color = look[0]
	var size := float(Grid.TILE_SIZE)
	# The haze itself, breathing a little.
	var breath := 0.5 + 0.5 * sin(_time * float(look[2]))
	if _outline.is_empty():
		_outline = TileConnections.outline(neighbors, INSET, RADIUS)
	var haze := float(look[1]) + 0.05 * breath
	if kind == LevelData.Tile.STORM_MIST:
		haze += 0.25 * _storm_flash()
	draw_colored_polygon(_outline, Color(color, haze))
	# Puffs rolling through: placed in arena space, so they carry on across
	# a cloud's tiles, and kept to this tile's surface.
	var rect := Rect2(Vector2.ONE * INSET, Vector2.ONE * (size - INSET * 2.0))
	var drift_speed: float = look[3]
	for i in PUFFS:
		var lane := float(i) / PUFFS
		var local := Vector2(
			fposmod(position.x + _time * drift_speed + lane * 97.0 + float(_seed % 31), size),
			fposmod(lane * size + 9.0 * sin(_time * 0.7 + i + position.x * 0.01), size))
		var reach := 11.0 + 5.0 * sin(_time * 0.9 + i * 1.7)
		var puff_color: Color = look[4] if look[4] != null and i % 2 == 0 else color
		# (A thundercloud's dark puffs are heavier.)
		var puff_alpha := 0.1 + 0.05 * breath + (0.15 if kind == LevelData.Tile.STORM_MIST and i % 2 == 0 else 0.0)
		draw_circle(local.clamp(rect.position + Vector2.ONE * 6.0, rect.end - Vector2.ONE * 6.0), reach,
			Color(puff_color, puff_alpha))
	match kind:
		LevelData.Tile.POISON_MIST:
			_draw_bubbles(size)
		LevelData.Tile.DAZE_MIST:
			_draw_spirals(size)
		LevelData.Tile.GAS_MIST:
			_draw_wisps(size)
		LevelData.Tile.STORM_MIST:
			_draw_sparks(size)
		_:
			_draw_streaks(size)


## Daze mist: little spirals slowly turning, each its own way round.
func _draw_spirals(size: float) -> void:
	for i in 2:
		var at := Vector2(INSET + 14.0 + float((_seed >> (i * 5)) % int(size - INSET * 2.0 - 28.0)),
			INSET + 14.0 + float((_seed >> (i * 5 + 2)) % int(size - INSET * 2.0 - 28.0)))
		var turn := _time * (1.6 if i == 0 else -1.2) + i
		var points := PackedVector2Array()
		for k in 18:
			var t := float(k) / 17.0
			points.append(at + Vector2.RIGHT.rotated(turn + t * TAU * 1.6) * (1.5 + t * 8.0))
		draw_polyline(points, Color(1.0, 0.85, 1.0, 0.45 + 0.15 * sin(_time * 2.0 + i)), 1.4, true)


## Gas mist: bubbles of gas welling up and swelling as they rise, then
## thinning away - slow and heavy, unlike poison's popping ones.
func _draw_wisps(size: float) -> void:
	for i in 3:
		var t := fposmod(_time * 0.25 + float(i) / 3.0 + float(_seed % 11) / 11.0, 1.0)
		var x := INSET + 10.0 + float((_seed >> (i * 4)) % int(size - INSET * 2.0 - 20.0))
		var at := Vector2(x + 2.5 * sin(_time * 1.5 + i * 2.0), size - INSET - 8.0 - t * (size * 0.55))
		var alpha := 0.5 * sin(t * PI)
		draw_circle(at, 2.0 + 3.5 * t, Color(0.95, 1.0, 0.55, alpha * 0.35))
		draw_arc(at, 2.0 + 3.5 * t, 0.0, TAU, 14, Color(0.95, 1.0, 0.55, alpha), 1.2, true)


## Storm mist: how bright the cloud flickers now, 0..1 - now and then, the
## tiles round here together (by arena position), never all at once.
func _storm_flash() -> float:
	var region := Vector2i(position / (Grid.TILE_SIZE * 3.0))
	var beat := _time * 0.7 + float(absi(hash(region)) % 100) / 100.0 * 7.0 - float(_seed % 1000) / 100.0
	var phase := fposmod(beat, 3.0)
	return clampf(1.0 - phase / 0.12, 0.0, 1.0) if phase < 0.12 else 0.0


## Storm mist: little sparks crackling across, here and gone.
func _draw_sparks(size: float) -> void:
	for i in 2:
		var t := fposmod(_time * 1.1 + float(i) * 0.5 + float(_seed % 7) / 7.0, 1.0)
		if t > 0.25:
			continue
		var from := Vector2(INSET + 8.0 + float((_seed >> (i * 3)) % int(size - INSET * 2.0 - 30.0)),
			INSET + 8.0 + float((_seed >> (i * 3 + 4)) % int(size - INSET * 2.0 - 16.0)))
		var fade := 1.0 - t / 0.25
		var points := PackedVector2Array([from, from + Vector2(-3, 5), from + Vector2(2, 7), from + Vector2(-2, 13)])
		draw_polyline(points, Color(0.5, 0.65, 1.0, 0.45 * fade), 4.0, true)
		draw_polyline(points, Color(STORM_SPARK, fade), 1.5, true)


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
