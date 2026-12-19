class_name GhostMarker
extends Node2D
## While a player is a ghost: outlines the tile they'd become solid on -
## green where they can stand, red where they'd die (inside a wall or crate,
## over a hole, in fire). In the ghost's last seconds it pulses, faster and
## faster. Drawn over the blocks, so it shows inside walls too.
##
## A child of the Player, but top_level: it sits exactly on the cell.

const SAFE_COLOR := Color(0.35, 1.0, 0.45)
const UNSAFE_COLOR := Color(1.0, 0.25, 0.25)
const INSET := 2.0

var _safe := true
var _warning := false
var _time := 0.0


func _ready() -> void:
	GameClock.shown_only(self)
	top_level = true
	z_as_relative = false
	z_index = 30  # over blocks, bombs and players
	visible = false


func _process(delta: float) -> void:
	_time += delta
	if visible:
		queue_redraw()


## Puts the marker on `cell`: safe (green) or not (red); warning: the
## ghost is about to wear off.
func show_cell(cell: Vector2i, safe: bool, warning: bool) -> void:
	position = Grid.grid_to_world_corner(cell)
	_safe = safe
	_warning = warning


func _draw() -> void:
	var color := SAFE_COLOR if _safe else UNSAFE_COLOR
	var pulse := 0.5 + 0.5 * sin(_time * TAU * (5.0 if _warning else 1.5))
	var rect := Rect2(Vector2.ONE * INSET, Vector2.ONE * (Grid.TILE_SIZE - INSET * 2))
	draw_rect(rect, Color(color, 0.12 + (0.25 if _warning else 0.1) * pulse))
	draw_rect(rect, Color(color, 0.6 + 0.4 * pulse), false, 3.0 if _warning else 2.0)
