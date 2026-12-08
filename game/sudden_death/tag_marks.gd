class_name TagMarks
extends Node2D
## Sudden death's game of tag (see SuddenDeath): marks over the players - a
## red tag over everyone tagged, and over the one player who isn't a green
## ring and the seconds left until everyone tagged dies. While the free
## player can't be tagged back yet, their ring flashes white.
##
## Only the picture: SuddenDeath says who's free (free_id) and how long is
## left.

const TAG_COLOR := Color(1.0, 0.3, 0.3)
const FREE_COLOR := Color(0.4, 1.0, 0.5)

var arena: Arena
## The player who isn't tagged (Player.player_id; 0 = none).
var free_id := 0
var time_left := 0.0
## Seconds the free player can't be tagged back.
var safe_left := 0.0
var _time := 0.0


func _ready() -> void:
	z_index = 14  # over everything


func _process(delta: float) -> void:
	_time += delta
	time_left = maxf(time_left - delta, 0.0)
	safe_left = maxf(safe_left - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for player in arena.players:
		if not is_instance_valid(player) or not player.is_alive:
			continue
		var head := player.position + Vector2(0, -GameSettings.player_hitbox_size * 0.5 - 14.0)
		if player.get_player_id() == free_id:
			var pulse := 0.5 + 0.5 * sin(_time * 6.0)
			var color := Color.WHITE if safe_left > 0.0 and fmod(_time, 0.2) < 0.1 else FREE_COLOR
			draw_arc(player.position, GameSettings.player_hitbox_size * 0.5 + 6.0 + 2.0 * pulse, 0.0, TAU, 32,
				color, 3.0, true)
			var text := "%d" % ceili(time_left)
			draw_string_outline(font, head + Vector2(-30, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 60, 22, 6, Color.BLACK)
			draw_string(font, head + Vector2(-30, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 60, 22, FREE_COLOR)
		else:
			# A little luggage-style tag, swinging.
			var swing := sin(_time * 4.0 + player.get_player_id()) * 0.3
			draw_set_transform(head, swing, Vector2.ONE)
			var tag := PackedVector2Array([Vector2(-9, -6), Vector2(5, -6), Vector2(11, 0), Vector2(5, 6), Vector2(-9, 6)])
			draw_colored_polygon(tag, TAG_COLOR)
			draw_polyline(tag + PackedVector2Array([tag[0]]), TAG_COLOR.darkened(0.5), 1.5, true)
			draw_circle(Vector2(5, 0), 1.8, Color(0.2, 0.05, 0.05))
			draw_set_transform(Vector2.ZERO)
