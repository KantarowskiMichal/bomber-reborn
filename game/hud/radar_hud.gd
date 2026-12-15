class_name RadarHud
extends CanvasLayer
## The radar power-up (Player.has_radar): while a player on this machine has
## it working, an arrow at the edge of the screen points to each player still
## in who's off it, in their color - nearer ones bigger. Radar or not, a
## player's own clones (Player.clones) off the screen get arrows too. (Players on the
## screen need no arrow - so it only shows anything on extra large levels,
## where the camera follows - see Game.follows_players.)

## Gap between the arrows and the screen's edge (px).
const MARGIN := 30.0
## Arrow size (px): nearest, and at FAR tiles or more.
const SIZE_NEAR := 22.0
const SIZE_FAR := 12.0
const FAR := 25.0
const OUTLINE := Color(0.08, 0.09, 0.15)

## The players.
var players: Array[Player] = []
## How far down the screen the HUD at the top reaches (screen px) - the
## arrows stay below it. Returns a float.
var top_of_room: Callable = func() -> float: return 0.0

var _canvas := Control.new()


func _ready() -> void:
	layer = 3  # (under the player panels and the score bar)
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_arrows)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


## A player on this machine has a working radar (see Player.has_working_radar).
func is_on() -> bool:
	return players.any(func(player: Player) -> bool:
		return is_instance_valid(player) and player.is_alive and player.is_local() and player.has_working_radar())


## Where the arrows go (screen px): [Player, position, direction] for each
## player still in whose position is off the screen.
func arrows() -> Array:
	var result := []
	var radar := is_on()
	var view := _canvas.get_viewport_rect().size
	var top: float = top_of_room.call()
	var room := Rect2(Vector2(0.0, top), Vector2(view.x, view.y - top))
	var to_screen := _canvas.get_viewport().get_canvas_transform()
	for player in players:
		if not is_instance_valid(player) or not player.is_alive:
			continue
		# Without the radar: only a local player's own bodies, when they've clones.
		var own_body := player.is_local() and player.root().clones.size() > 0
		if own_body and GameSettings.clone_camera == GameSettings.CloneCamera.SPLIT_SCREEN:
			continue  # (on their own half already)
		if not radar and not own_body:
			continue
		var at := to_screen * player.position
		if room.has_point(at):
			continue
		var center := room.get_center()
		var direction := (at - center).normalized()
		result.append([player, edge_point(room.grow(-MARGIN), at), direction])
	return result


## Where the line from `room`'s center to `at` (outside it) crosses its edge.
static func edge_point(room: Rect2, at: Vector2) -> Vector2:
	var center := room.get_center()
	var offset := at - center
	var half := room.size * 0.5
	var scale := INF
	if not is_zero_approx(offset.x):
		scale = minf(scale, half.x / absf(offset.x))
	if not is_zero_approx(offset.y):
		scale = minf(scale, half.y / absf(offset.y))
	return center + offset * minf(scale, 1.0)


func _draw_arrows() -> void:
	var view_center := _canvas.get_viewport_rect().get_center()
	var to_world := _canvas.get_viewport().get_canvas_transform().affine_inverse()
	for arrow: Array in arrows():
		var player: Player = arrow[0]
		var at: Vector2 = arrow[1]
		var direction: Vector2 = arrow[2]
		var tiles := (to_world * view_center).distance_to(player.position) / Grid.TILE_SIZE
		var size := lerpf(SIZE_NEAR, SIZE_FAR, clampf(tiles / FAR, 0.0, 1.0))
		var side := direction.orthogonal()
		var tip := at + direction * size * 0.6
		var points := PackedVector2Array([tip, at - direction * size * 0.6 + side * size * 0.55,
			at - direction * size * 0.25, at - direction * size * 0.6 - side * size * 0.55])
		var outline := points.duplicate()
		outline.append(tip)
		_canvas.draw_colored_polygon(points, player.player_color)
		_canvas.draw_polyline(outline, OUTLINE, 3.0, true)
