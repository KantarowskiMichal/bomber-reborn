class_name PlayerPanel
extends Control
## One player's HUD panel for the "screen corners" HUD position: shape and
## name, bomb icons with reload, curses and blessings with seconds left, and (in
## SNAP mode) the step cooldown along the bottom. Dimmed once the player is out.
## Drawn with HudDrawing, like the PlayerHud that follows players around.

const SIZE := Vector2(200, 70)
const BOMB_RADIUS := 6.0
const BOMB_SPACING := 16.0
const CURSE_RADIUS := 15.0
## The held item's badge (the ones waiting their turn are smaller).
const ITEM_RADIUS := 15.0

var player: Player


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(player):
		return
	# Their stats: the original's - or, once it's out, a clone's still in.
	var body := player.active_body()
	var alive := body.is_alive
	modulate.a = 1.0 if player.team_in_round() else 0.45
	HudDrawing.panel(self, Rect2(Vector2.ZERO, size), player.player_color, 10.0)

	# Player shape.
	var shape_center := Vector2(30, size.y * 0.5)
	var points := PlayerShapes.by_name(player.get_shape(), 17.0)
	for i in points.size():
		points[i] += shape_center
	draw_colored_polygon(points, player.player_color)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, player.player_color.darkened(0.6), 2.0, true)

	# Name.
	var font := get_theme_default_font()
	var name_text := player.get_display_name() if player.team_in_round() else tr("%s  -  out") % player.get_display_name()
	draw_string(font, Vector2(56, 26), name_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 100, 16,
		player.player_color.lightened(0.35))

	# Lives, under the shape.
	if player.team_in_round():
		HudDrawing.lives(self, Vector2(22, size.y - 9), 6.0, player.lives, font)

	# Bombs.
	var count := maxi(body.get_max_bombs(), body.current_bombs)
	HudDrawing.bombs(self, Vector2(56 + BOMB_RADIUS, 47), count, body.get_bomb_reload_progress(),
		player.player_color.lightened(0.2), BOMB_RADIUS, BOMB_SPACING)

	# Curses, then blessings, with seconds left - from the right, the newest
	# first (several when they stack, see GameSettings.curse_when_cursed,
	# blessing_when_blessed).
	if alive:
		var slot := 0
		var newest_first: Array = body.curses.keys()
		newest_first.reverse()
		for curse_type: Player.CurseType in newest_first:
			var time_left := body.get_curse_time_left(curse_type)
			var center := _badge_center(slot)
			HudDrawing.curse_badge(self, center, CURSE_RADIUS, curse_type,
				minf(time_left / maxf(Player.curse_duration(curse_type), 0.001), 1.0))
			draw_string(font, center + Vector2(-20, CURSE_RADIUS + 13), "%.0fs" % ceilf(time_left),
				HORIZONTAL_ALIGNMENT_CENTER, 40, 12, HudDrawing.CURSE_COLOR)
			slot += 1
		newest_first = body.blessings.keys()
		newest_first.reverse()
		for blessing_type: Player.BlessingType in newest_first:
			var time_left := body.get_blessing_time_left(blessing_type)
			var center := _badge_center(slot)
			HudDrawing.blessing_badge(self, center, CURSE_RADIUS, blessing_type,
				minf(time_left / maxf(Player.blessing_duration(blessing_type), 0.001), 1.0))
			draw_string(font, center + Vector2(-20, CURSE_RADIUS + 13), "%.0fs" % ceilf(time_left),
				HORIZONTAL_ALIGNMENT_CENTER, 40, 12, HudDrawing.BLESSING_COLOR)
			slot += 1

	# The item they hold, by the bombs.
	if alive and body.items.held != Player.ItemType.NONE:
		var count_width := HudDrawing.bombs_width(maxi(body.get_max_bombs(), body.current_bombs), BOMB_RADIUS, BOMB_SPACING)
		HudDrawing.item_badges(self, Vector2(56 + count_width + 8.0 + ITEM_RADIUS, 47), ITEM_RADIUS, body.items)

	# Step cooldown along the bottom edge.
	if alive and GameSettings.movement_mode == GameSettings.MovementMode.SNAP:
		var left := body.get_move_cooldown_left()
		if left > 0.0:
			HudDrawing.bar(self, Rect2(10, size.y - 7, size.x - 20, 2.5), left, Color(1, 1, 1, 0.85))


## Where the badge in `slot` goes: the first at the right edge, the next
## ones leftwards.
func _badge_center(slot: int) -> Vector2:
	return Vector2(size.x - CURSE_RADIUS - 10.0 - slot * (CURSE_RADIUS * 2.0 + 6.0), size.y * 0.5 - 4.0)
