class_name BlastWarning
extends Node2D
## Bombs show the tiles their fire will reach before they go off
## (GameSettings.bomb_blast_warning): a red tint, faint when a bomb is placed
## and stronger as its fuse burns down, pulsing at the very end - so a bomb
## off the screen (extra large levels) can't kill without a warning. A bomb
## another one's fire will set off sooner shows that sooner time (see
## Arena.bomb_warnings); a remote bomb, which goes off whenever its owner
## says, keeps a faint tint.

const COLOR := Color(1.0, 0.18, 0.1)
## The tint: just placed, and about to go off.
const FAINT := 0.1
const STRONG := 0.42
## The last seconds: it pulses (PULSE times a second).
const PULSE_TIME := 0.6
const PULSE := 6.0
const INSET := 3.0

var arena: Arena


func _ready() -> void:
	GameClock.shown_only(self)
	z_index = 1  # over the floor tiles, under power-ups, bombs and players


func _process(_delta: float) -> void:
	queue_redraw()


## The warnings show on this level (GameSettings.bomb_blast_warning).
func is_on() -> bool:
	match GameSettings.bomb_blast_warning:
		GameSettings.BlastWarning.ALWAYS:
			return true
		GameSettings.BlastWarning.EXTRA_LARGE:
			return arena.extra_large
	return false


## How strong the tint is, with `left` seconds to go (INF: a remote bomb).
static func strength(left: float, fuse: float) -> float:
	if left == INF:
		return FAINT
	var burnt := 1.0 - clampf(left / maxf(fuse, 0.01), 0.0, 1.0)
	var tint := lerpf(FAINT, STRONG, burnt * burnt)
	if left < PULSE_TIME:
		tint += 0.15 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * TAU * PULSE))
	return tint


## Each tile in a bomb's fire -> how strong its tint is (the strongest
## bomb's).
func tints() -> Dictionary:
	var result := {}
	if not arena or not is_on():
		return result
	for entry: Array in arena.bomb_warnings():
		var bomb: Bomb = entry[0]
		var tint := strength(entry[1], maxf(bomb.fuse_time, GameSettings.bomb_fuse_time))
		for cell: Vector2i in entry[2]:
			result[cell] = maxf(result.get(cell, 0.0), tint)
	return result


func _draw() -> void:
	var tile := Vector2(Grid.TILE_SIZE, Grid.TILE_SIZE)
	var tints_now := tints()
	for cell: Vector2i in tints_now:
		var rect := Rect2(Grid.grid_to_world(cell) - tile * 0.5, tile).grow(-INSET)
		var tint: float = tints_now[cell]
		draw_rect(rect, Color(COLOR, tint))
		draw_rect(rect, Color(COLOR, minf(tint * 1.8, 1.0)), false, 2.0)
