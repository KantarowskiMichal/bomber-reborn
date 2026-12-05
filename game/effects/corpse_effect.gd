class_name CorpseEffect
extends DeathEffect
## The body stays where the player died, beaten up - slumped over, bruised,
## sooty, X'd-out eyes (in family-friendly mode just stunned: no bruises or
## cuts, spinning spiral eyes and stars circling its head) - until fire
## reaches it again. Like every body it
## blocks nothing.
##
## Conveyors push it along like a living player
## (GameSettings.conveyor_player_push). At the end of the belt it slides onto
## the next tile and settles in its middle, stops in the middle of the last
## belt tile if a wall, crate or the arena's edge is in the way, or drops
## into a hole and is gone.
##
## When the fire comes back:
## - Gore death (burst_style GORE): it bursts into blood and guts (GoreBurst).
## - "Bodies stay" mode (burst_style -1): a death animation is picked at
##   random, as for any death - gore included - and plays now.

## Seconds to slump over once the fire is out.
const SLUMP_TIME := 0.25
const SLUMP_ANGLE := 0.35
const BRUISES := 3
const BRUISE_COLOR := Color(0.32, 0.16, 0.42, 0.55)
const SCRATCH_COLOR := Color(0.5, 0.05, 0.08, 0.9)
const SHADOW_COLOR := Color(0, 0, 0, 0.3)
const DAZE_STARS := 3
const DAZE_STAR_COLOR := Color(1.0, 0.85, 0.3)
## Stunned eyes (family-friendly): spiral turns and spin speed (radians/s).
const SPIRAL_TURNS := 1.6
const SPIRAL_SPIN := 6.0
## Seconds to drop out of sight into a hole.
const FALL_TIME := 0.6

## What happens when the fire reaches it again: a Style, or -1 to pick one
## at random then.
var burst_style := -1

## Bruises: [position, radius]; scratches: [from, to].
var _bruises: Array[Array] = []
var _scratches: Array[Array] = []
## Direction it's being pushed (kept while settling after leaving the belt).
var _slide_direction := Vector2i.ZERO
## Seconds since it dropped into a hole (-1 = it hasn't).
var _fall_time := -1.0
var _last_update := 0.0


func _prepare() -> void:
	for i in BRUISES:
		var spot := Vector2.from_angle(_rng.randf() * TAU) * _radius * _rng.randf_range(0.2, 0.6)
		_bruises.append([spot, _radius * _rng.randf_range(0.18, 0.3)])
	for i in 2:
		var start := Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.0, 0.5)) * _radius
		_scratches.append([start, start + Vector2.from_angle(_rng.randf_range(-0.6, 0.6)) * _radius * 0.45])


## Stays until hit again (see _update_finale).
func _is_finale_done(_t: float) -> bool:
	return false


func _finale_sound() -> StringName:
	return &""


func _update_finale(t: float) -> void:
	var delta := t - _last_update
	_last_update = t
	if _fall_time >= 0.0:
		_fall_time += delta
		if _fall_time >= FALL_TIME:
			queue_free()
		return
	# Online, on a client, the host says when it's hit (apply_hit). Once the
	# round is decided, bodies go off now (see Arena.finishing).
	if (_is_cell_burning() or _arena.finishing) and _arena.authority:
		_on_hit_again()
		return
	_ride_conveyor(delta)


## True while it's dropping into a hole.
func is_falling() -> bool:
	return _fall_time >= 0.0


## Conveyors push the body; at the end of the belt it settles in the middle
## of a tile (or falls into a hole).
func _ride_conveyor(delta: float) -> void:
	var belt := _arena.get_conveyor_direction(_cell)
	if belt != Vector2i.ZERO:
		_slide_direction = belt
	if _slide_direction == Vector2i.ZERO:
		return
	var speed := GameSettings.conveyor_player_push * Grid.TILE_SIZE
	var direction := Vector2(_slide_direction)
	var center := Grid.grid_to_world(_cell)
	var new_pos: Vector2
	if belt == Vector2i.ZERO:
		# Slid off the belt: settle in the middle of this tile.
		new_pos = position + direction * speed * delta
		if (new_pos - center).dot(direction) >= 0.0:
			new_pos = center
			_slide_direction = Vector2i.ZERO
	else:
		# Riding the belt, round curves too.
		new_pos = _arena.move_along_conveyor(position, speed * delta)
		if not _can_slide_into(_cell + _slide_direction):
			# Blocked ahead: stop halfway across this tile.
			var past := (new_pos - center).dot(direction)
			if past > 0.0:
				new_pos -= direction * past
	position = new_pos
	var new_cell := Grid.world_to_grid(position)
	if new_cell != _cell:
		_cell = new_cell
		if _arena.is_hole(_cell):
			_fall_time = 0.0
			Audio.play(&"bomb_fall")


func _can_slide_into(cell: Vector2i) -> bool:
	if not _arena.is_in_bounds(cell):
		return false
	var cell_type := _arena.get_cell_type(cell)
	return cell_type != Arena.CellType.HARD_BLOCK and cell_type != Arena.CellType.SOFT_BLOCK


## True once the body is lying there, waiting for another explosion.
func is_waiting() -> bool:
	return not is_scorched()


func _on_hit_again() -> void:
	var hit_style: Style = burst_style as Style if burst_style >= 0 else DeathEffect.pick_style(_arena.effects_rng.randf())
	var hit_seed := _rng.randi() if hit_style == Style.GORE else _arena.effects_rng.randi()
	_arena.report("corpse_hit", { "player": _player.get_player_id(), "style": hit_style, "seed": hit_seed })
	apply_hit(hit_style, hit_seed)


## Hit again: bursts (gore) or plays `hit_style` - with its details from
## `hit_seed`, so every machine shows the same.
func apply_hit(hit_style: int, hit_seed: int) -> void:
	if is_queued_for_deletion():
		return
	if hit_style == Style.GORE:
		var family: bool = GameSettings.gore_family_friendly
		Audio.play(&"gore_family" if family else &"gore_burst")
		_arena.add_effect(GoreBurst.create(_arena, position, _cell, _arena.get_blast_center(_cell), family, hit_seed))
	else:
		var effect := DeathEffect.create(hit_style as Style, _player, _arena, _cell, _arena.get_blast_direction(_cell), hit_seed)
		effect.position = position
		_arena.add_effect(effect)
	queue_free()


func _draw_finale(t: float) -> void:
	var family: bool = GameSettings.gore_family_friendly
	var k := _ease_out(t / SLUMP_TIME)
	var offset := Vector2(0, 3.0 * k)
	var body_scale := Vector2(1.0 + 0.08 * k, 1.0 - 0.12 * k)
	var color := _charred_color()  # the same burnt shade it had while the fire burned
	var angle := SLUMP_ANGLE * k
	var falling := _fall_time >= 0.0
	if falling:
		# Dropping into the hole: shrinking, turning, into the dark.
		var fall := clampf(_fall_time / FALL_TIME, 0.0, 1.0)
		body_scale *= 1.0 - 0.9 * fall * fall
		angle += TAU * 0.75 * fall
		color = Color(color.darkened(0.7 * fall), 1.0 - fall * fall)
	else:
		draw_set_transform(offset + Vector2(2, 4), 0.0, Vector2(1.1, 0.6))
		draw_circle(Vector2.ZERO, _radius, SHADOW_COLOR)

	draw_set_transform(offset, angle, body_scale)
	var outline := _outline.duplicate()
	draw_colored_polygon(outline, color)
	outline.append(outline[0])
	draw_polyline(outline, color.darkened(0.5), 2.0, true)
	var alpha := color.a
	if family:
		# Just stunned: spinning spiral eyes, no bruises or cuts.
		for side in [-1, 1]:
			_draw_spiral_eye(_eye_center(side), _eye_radius() * 1.3, _time * SPIRAL_SPIN, alpha)
	else:
		for bruise in _bruises:
			draw_circle(bruise[0], bruise[1], Color(BRUISE_COLOR, BRUISE_COLOR.a * alpha))
		for scratch in _scratches:
			draw_line(scratch[0], scratch[1], Color(SCRATCH_COLOR, SCRATCH_COLOR.a * alpha), 1.5, true)
		# X'd-out eyes.
		for side in [-1, 1]:
			var eye := _eye_center(side)
			var r := _eye_radius() * 0.8
			draw_line(eye + Vector2(-r, -r), eye + Vector2(r, r), Color(PUPIL_COLOR, alpha), 2.0, true)
			draw_line(eye + Vector2(-r, r), eye + Vector2(r, -r), Color(PUPIL_COLOR, alpha), 2.0, true)
	draw_set_transform(Vector2.ZERO)

	if family and k >= 1.0 and not falling:
		# Knocked out: little stars circling over its head.
		for i in DAZE_STARS:
			var orbit := _time * 3.0 + TAU * i / DAZE_STARS
			var star_pos := Vector2(cos(orbit) * _radius * 0.8, -_radius * 0.9 + sin(orbit) * _radius * 0.25)
			_draw_star(star_pos, 4.0)


## A white eye with a dark spiral turning in it.
func _draw_spiral_eye(center: Vector2, radius: float, spin: float, alpha: float) -> void:
	draw_circle(center, radius, Color(1, 1, 1, alpha))
	var spiral := PackedVector2Array()
	var steps := 24
	for i in steps + 1:
		var k := float(i) / steps
		spiral.append(center + Vector2.from_angle(spin + k * SPIRAL_TURNS * TAU) * radius * 0.85 * k)
	draw_polyline(spiral, Color(PUPIL_COLOR, alpha), 1.1, true)


func _draw_star(center: Vector2, size: float) -> void:
	var points := PackedVector2Array()
	for i in 10:
		var reach := size if i % 2 == 0 else size * 0.45
		points.append(center + Vector2.UP.rotated(TAU * i / 10.0) * reach)
	draw_colored_polygon(points, DAZE_STAR_COLOR)
