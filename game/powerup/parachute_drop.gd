class_name ParachuteDrop
extends Node2D
## A pickup coming down on a parachute (see Airdrops): a crate showing what's
## in it, swaying under a striped canopy, its shadow on the landing tile
## growing as it nears. Landed, the canopy folds away and it's gone - the
## pickup lies there now (the Airdrops' doing).
##
## Only the picture: on the host, Airdrops does what happens when it lands
## (`landed`). Clients show the same, as the host says.

signal landed(drop: ParachuteDrop)

## Seconds from appearing high up to touching down.
const FALL_TIME := 2.6
const FALL_HEIGHT := 520.0
## Seconds the canopy takes to fold away once down.
const FOLD_TIME := 0.4
const CANOPY_COLORS: Array[Color] = [Color("f25f5c"), Color("fdfdfd")]
const CRATE_COLOR := Color("c08a4b")
const CRATE_DARK := Color("6e4a25")
const SHADOW_COLOR := Color(0, 0, 0, 0.35)

var cell := Vector2i.ZERO
var type: Powerup.Type = Powerup.Type.EXTRA_BOMB

var _time := 0.0
var _landed := false
## What comes down, over everything (players stand at z 10).
var _faller: Node2D


func setup(target: Vector2i, pickup: Powerup.Type) -> void:
	cell = target
	type = pickup
	position = Grid.grid_to_world(cell)
	z_index = 3  # the shadow over the floor


func _ready() -> void:
	_faller = Node2D.new()
	_faller.z_index = 25
	_faller.z_as_relative = false
	_faller.draw.connect(_draw_faller)
	add_child(_faller)


## Seconds till it's down.
func time_left() -> float:
	return maxf(FALL_TIME - _time, 0.0)


func _process(delta: float) -> void:
	_time += delta
	if not _landed and _time >= FALL_TIME:
		_landed = true
		landed.emit(self)
	if _time >= FALL_TIME + FOLD_TIME:
		queue_free()
	queue_redraw()
	_faller.queue_redraw()


## The shadow on the landing tile: small and faint high up, full size at
## the landing.
func _draw() -> void:
	var t := clampf(_time / FALL_TIME, 0.0, 1.0)
	if _time > FALL_TIME:
		return
	draw_set_transform(Vector2(0, 6), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 8.0 + 16.0 * t, Color(SHADOW_COLOR, SHADOW_COLOR.a * (0.3 + 0.7 * t)))
	draw_set_transform(Vector2.ZERO)


func _draw_faller() -> void:
	var t := clampf(_time / FALL_TIME, 0.0, 1.0)
	# Eases in at the end: the parachute slows it down.
	var height := FALL_HEIGHT * (1.0 - t) * (1.0 - t * 0.3)
	var sway := sin(_time * 2.4) * 10.0 * (1.0 - t)
	var crate := Vector2(sway, -height)
	var scale_up := 1.0 + 0.35 * (1.0 - t)  # nearer the eye up there
	var fold := clampf((_time - FALL_TIME) / FOLD_TIME, 0.0, 1.0)
	var tilt := sin(_time * 2.4) * 0.12 * (1.0 - t)
	_faller.draw_set_transform(crate, tilt, Vector2.ONE * scale_up)
	# The canopy over the crate (folding down and fading once it's landed).
	var canopy_alpha := 1.0 - fold
	if canopy_alpha > 0.0:
		var top := Vector2(0, -58.0 + fold * 30.0)
		var radius := 30.0 * (1.0 - fold * 0.5)
		for line_x: float in [-radius * 0.9, -radius * 0.3, radius * 0.3, radius * 0.9]:
			_faller.draw_line(Vector2(line_x * 0.35, -10.0), top + Vector2(line_x, 4.0),
				Color(0.85, 0.85, 0.85, 0.8 * canopy_alpha), 1.2, true)
		var segments := 6
		for i in segments:
			var from := PI + PI * i / segments
			var to := PI + PI * (i + 1) / segments
			var points := PackedVector2Array([top])
			for step in 5:
				points.append(top + Vector2.from_angle(lerpf(from, to, step / 4.0)) * Vector2(radius, radius * 0.8))
			_faller.draw_colored_polygon(points, Color(CANOPY_COLORS[i % 2], canopy_alpha))
		_faller.draw_arc(top, radius, PI, TAU, 24, Color(0.3, 0.1, 0.1, 0.6 * canopy_alpha), 1.5, true)
	# The crate, with what's in it on its side.
	if _landed:
		_faller.draw_set_transform(Vector2.ZERO)
		return
	var box := Rect2(-12, -22, 24, 22)
	_faller.draw_rect(box, CRATE_COLOR)
	_faller.draw_rect(box, CRATE_DARK, false, 2.0)
	_faller.draw_line(box.position, box.end, Color(CRATE_DARK, 0.6), 1.5)
	var icon: Texture2D = Powerup.INFO[type]["icon"]
	_faller.draw_circle(box.get_center(), 8.5, Color(Powerup.INFO[type]["color"], 0.95))
	_faller.draw_texture_rect(icon, Rect2(box.get_center() - Vector2(9, 9), Vector2(18, 18)), false)
	_faller.draw_set_transform(Vector2.ZERO)
