class_name GateTile
extends Node2D
## Gate (LevelData.Tile.GATE): a wall that opens while its channel is on
## (see Arena's WIRING) - shut, a wall to everything; open, floor.
##
## Between two steel posts with lamps in its channel's color (lit while
## open), in one of LevelData.GATE_STYLES:
## - "portcullis": spiked bars that sink into a slot in the floor,
## - "doors": two steel halves that part into the posts,
## - "shutter": slats that roll up into a housing overhead - drawn over
##   players and bombs on the ground (they go under it), under ones in the
##   air (see OVERHEAD_Z),
## - "field": a force field between emitters in the posts.

const T := preload("res://game/tiles/tile_art.gd")
## Seconds to open or shut.
const MOVE_TIME := 0.25
## The shutter's housing: over players (10) and bombs (5) on the ground,
## under bombs and players in the air (Bomb.LOB_Z, Player.LAUNCH_Z).
const OVERHEAD_Z := 15

var channel := 1
var style := "portcullis":
	set(value):
		style = value
		_update_overhead()
var open := false
## How open it is (0 shut .. 1 open).
var _open_amount := 0.0
var _time := 0.0
## The shutter's housing, drawn over whoever walks under it.
var _overhead: Node2D


func _ready() -> void:
	_update_z()
	_update_overhead()


## Opens (or shuts) - `at_once`: no animation (how it starts).
func set_open(is_open: bool, at_once := false) -> void:
	open = is_open
	if at_once:
		_open_amount = 1.0 if open else 0.0
	_update_z()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var target := 1.0 if open else 0.0
	if _open_amount != target:
		_open_amount = move_toward(_open_amount, target, delta / MOVE_TIME)
		_update_z()
	queue_redraw()
	if _overhead:
		_overhead.queue_redraw()


## Shut it stands like a wall; open it's part of the floor.
func _update_z() -> void:
	z_index = -1 if _open_amount >= 1.0 else 0


func _update_overhead() -> void:
	if not is_inside_tree():
		return
	if style == "shutter" and _overhead == null:
		_overhead = Node2D.new()
		_overhead.name = "Housing"
		_overhead.z_as_relative = false
		_overhead.z_index = OVERHEAD_Z
		_overhead.draw.connect(_draw_housing.bind(_overhead))
		add_child(_overhead)
	elif style != "shutter" and _overhead != null:
		_overhead.queue_free()
		_overhead = null


## The shutter's housing, if it has one (drawn over the cell's top).
func housing() -> Node2D:
	return _overhead


func _draw() -> void:
	var color := WireColors.of(channel)
	var lit := _open_amount > 0.5
	match style:
		"doors":
			_draw_doors()
		"shutter":
			_draw_shutter()
		"field":
			_draw_field(color)
		_:
			_draw_portcullis()
	if style == "shutter":
		T.post(self, 1.5, 9)
		T.post(self, 53.5, 9)
		return
	T.post(self, 1.5)
	T.post(self, 52.5)
	if style == "field":
		# The emitter lenses, lit while the field's up.
		for x: float in [6.5, 57.5]:
			for lens_y: float in [16.0, 34.0]:
				draw_circle(Vector2(x, lens_y), 3.6, T.OUTLINE)
				draw_circle(Vector2(x, lens_y), 2.6, color if not lit else color.darkened(0.6))
	else:
		T.lamp(self, Vector2(6.5, 25), color, lit)
		T.lamp(self, Vector2(57.5, 25), color, lit)


func _draw_portcullis() -> void:
	# The slot the bars sink into.
	T.rbox(self, Rect2(12, 44, 40, 9), T.OUTLINE, 3)
	T.rbox(self, Rect2(13, 45, 38, 7), T.PIT, 2)
	var top := 6.0 + 40.0 * _open_amount
	if top < 50.0:
		for i in 4:
			var x := 15.0 + i * 9.5
			var rect := Rect2(x, top, 6, 50 - top)
			draw_rect(rect.grow(1), T.OUTLINE)
			draw_rect(rect, T.STEEL_DARK)
			draw_rect(Rect2(rect.position, Vector2(3, rect.size.y)), T.STEEL)
			# A spike on top.
			draw_colored_polygon(PackedVector2Array([Vector2(x - 1, top), Vector2(x + 3, top - 5),
				Vector2(x + 7, top)]), T.OUTLINE)
			draw_colored_polygon(PackedVector2Array([Vector2(x, top), Vector2(x + 3, top - 4),
				Vector2(x + 6, top)]), T.STEEL)
	for bar_y: float in [top + 9.0, top + 27.0]:
		if bar_y + 4.0 < 50.0:
			T.rbox(self, Rect2(13, bar_y, 38, 4), T.OUTLINE, 1)
			draw_rect(Rect2(14, bar_y + 0.5, 36, 2.5), T.TOP_DARK)
			draw_rect(Rect2(14, bar_y + 0.5, 36, 1), T.EDGE)
	# The slot's front lip hides what's sunk.
	draw_rect(Rect2(12, 50, 40, 4), T.FRONT)


func _draw_doors() -> void:
	# The track in the floor.
	draw_rect(Rect2(12, 30, 40, 4), T.PIT)
	var half := 20.0 * (1.0 - _open_amount)
	if half <= 0.5:
		return
	for side in 2:
		var x := 12.0 if side == 0 else 52.0 - half
		T.block(self, Rect2(x, 4, half, 44), 7, T.DOOR, T.FRONT, 2)
		# The hazard edge where they meet.
		var edge := minf(5.0, half)
		T.stripes(self, Rect2(x + half - edge if side == 0 else x, 5, edge, 42), 4)
		if half > 8.0:
			draw_rect(Rect2(x + half * 0.5 - 1, 14, 2, 22), T.GROOVE)


func _draw_shutter() -> void:
	# Side rails.
	draw_rect(Rect2(11, 10, 3, 42), T.PIT)
	draw_rect(Rect2(50, 10, 3, 42), T.PIT)
	var bottom := 12.0 + 38.0 * (1.0 - _open_amount)
	if bottom <= 13.0:
		return
	draw_rect(Rect2(12, 11, 40, bottom - 10).grow(0.5), T.OUTLINE)
	var y := 11.0
	var k := 0
	while y < bottom:
		var h := minf(5.0, bottom - y)
		draw_rect(Rect2(12, y, 40, h), T.STEEL if k % 2 == 0 else Color("9aa5c8"))
		draw_rect(Rect2(12, y + h - 1, 40, 1), T.STEEL_DARK)
		y += 5.0
		k += 1
	# The bottom bar and its front face.
	T.rbox(self, Rect2(12, bottom - 3, 40, 4), T.GROOVE, 1)
	draw_rect(Rect2(12, bottom + 1, 40, 4), T.FRONT)


## The shutter's housing (on the overhead node): over the top of the cell.
func _draw_housing(on: Node2D) -> void:
	T.block(on, Rect2(2, 2, 60, 9), 5, T.TOP_DARK)
	T.rivet(on, Vector2(8, 6.5))
	T.rivet(on, Vector2(56, 6.5))
	T.lamp(on, Vector2(32, 6.5), WireColors.of(channel), _open_amount > 0.5, 2.5)


func _draw_field(color: Color) -> void:
	var strength := 1.0 - _open_amount
	# The emitter groove in the floor.
	draw_rect(Rect2(12, 47, 40, 2), Color(color, 0.25 + 0.35 * strength))
	if strength <= 0.02:
		return
	draw_rect(Rect2(12, 6, 40, 42), Color(color, 0.28 * strength))
	var y := 6.0 + fposmod(_time * 14.0, 6.0)
	while y < 48.0:
		draw_line(Vector2(12, y), Vector2(52, y), Color(color.lightened(0.4), 0.45 * strength), 1.0)
		y += 6.0
	draw_line(Vector2(12, 6), Vector2(12, 48), Color(1, 1, 1, 0.6 * strength), 2.0)
	draw_line(Vector2(52, 6), Vector2(52, 48), Color(1, 1, 1, 0.6 * strength), 2.0)
