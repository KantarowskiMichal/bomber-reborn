class_name PlayerPanel
extends Control
## One player's HUD panel for the "screen corners" HUD position: shape and
## name, bomb icons with reload, the active curse with seconds left, and (in
## SNAP mode) the step cooldown along the bottom. Dimmed once the player is out.
## Drawn with HudDrawing, like the PlayerHud that follows players around.

const SIZE := Vector2(200, 70)
const BOMB_RADIUS := 6.0
const BOMB_SPACING := 16.0
const CURSE_RADIUS := 15.0

var player: Player


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(player):
		return
	var alive := player.is_alive
	modulate.a = 1.0 if alive else 0.45
	HudDrawing.panel(self, Rect2(Vector2.ZERO, size), player.player_color, 10.0)

	# Player shape.
	var shape_center := Vector2(30, size.y * 0.5)
	var points := PlayerShapes.by_name(PlayerModels.get_shape(player.model), 17.0)
	for i in points.size():
		points[i] += shape_center
	draw_colored_polygon(points, player.player_color)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, player.player_color.darkened(0.6), 2.0, true)

	# Name.
	var font := get_theme_default_font()
	var name_text := player.get_display_name() if alive else "%s  -  out" % player.get_display_name()
	draw_string(font, Vector2(56, 26), name_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 100, 16,
		player.player_color.lightened(0.35))

	# Bombs.
	var count := maxi(player.max_bombs, player.current_bombs)
	HudDrawing.bombs(self, Vector2(56 + BOMB_RADIUS, 47), count, player.get_bomb_reload_progress(),
		player.player_color.lightened(0.2), BOMB_RADIUS, BOMB_SPACING)

	# Curses, with seconds left - the newest on the right (several when they
	# stack, see GameSettings.curse_when_cursed).
	if alive and player.has_active_curse():
		var newest_first: Array = player.curses.keys()
		newest_first.reverse()
		for i in newest_first.size():
			var curse_type: Player.CurseType = newest_first[i]
			var time_left := player.get_curse_time_left(curse_type)
			var center := Vector2(size.x - CURSE_RADIUS - 10.0 - i * (CURSE_RADIUS * 2.0 + 6.0), size.y * 0.5 - 4.0)
			HudDrawing.curse_badge(self, center, CURSE_RADIUS, curse_type,
				minf(time_left / maxf(GameSettings.curse_duration, 0.001), 1.0))
			draw_string(font, center + Vector2(-20, CURSE_RADIUS + 13), "%.0fs" % ceilf(time_left),
				HORIZONTAL_ALIGNMENT_CENTER, 40, 12, HudDrawing.CURSE_COLOR)

	# Step cooldown along the bottom edge.
	if alive and GameSettings.movement_mode == GameSettings.MovementMode.SNAP:
		var left := player.get_move_cooldown_left()
		if left > 0.0:
			HudDrawing.bar(self, Rect2(10, size.y - 7, size.x - 20, 2.5), left, Color(1, 1, 1, 0.85))
