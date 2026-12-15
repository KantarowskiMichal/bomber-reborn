class_name PlayerHud
extends Node2D
## Small HUD drawn around a player (when the HUD is set to follow players):
## - above: a pill with one bomb icon per bomb - solid when ready, filling up
##   like a pie chart while reloading,
## - below (SNAP mode only): a bar showing the cooldown until the next step.
##
## Curses aren't shown here: the player's own curse animation (PlayerSprite)
## already says it right where you're looking. The corner panels still show
## them, since those sit away from the player.
##
## The other HUD style is PlayerPanel (fixed in the screen corners); both draw
## with HudDrawing so they look the same.
##
## In local games everyone's HUD is visible; online games will add a setting
## to only show your own - that check belongs in `_should_show()`.
## Drawn above everything else in the arena, hidden with the player on death.
##
## A decoy (Decoy) carries one too - its owner's numbers, so it passes for
## them (see `player`).

const BOMB_RADIUS := 5.0
const BOMB_SPACING := 13.0

## Whose numbers it shows: the player it's on - or, on a decoy, its owner
## (set before it's added).
var player: Player = null
var _player: Player:
	get:
		return player


func _ready() -> void:
	if player == null:
		player = get_parent() as Player
	z_as_relative = false
	z_index = 30
	visible = _should_show()  # before the first frame, so it never flashes


func _process(_delta: float) -> void:
	visible = _should_show()
	if visible:
		queue_redraw()


## Shown above the player - unless they're hidden in a smoke cloud.
func _should_show() -> bool:
	return GameSettings.show_player_hud and is_instance_valid(_player) \
		and GameSettings.player_hud_position == GameSettings.HudPosition.ABOVE_PLAYER \
		and not (_player.arena and _player.arena.gadgets and _player.arena.gadgets.is_in_smoke(global_position))


func _draw() -> void:
	var radius := GameSettings.player_hitbox_size * 0.5
	_draw_bombs(Vector2(0, -radius - 10.0))
	if GameSettings.movement_mode == GameSettings.MovementMode.SNAP:
		var left := _player.get_move_cooldown_left()
		if left > 0.0:
			var width := radius * 1.5
			HudDrawing.bar(self, Rect2(-width * 0.5, radius + 5.0, width, 3.0), left, Color(1, 1, 1, 0.9))


func _draw_bombs(center: Vector2) -> void:
	var count := maxi(_player.get_max_bombs(), _player.current_bombs)
	if count <= 0:
		return
	var width := HudDrawing.bombs_width(count, BOMB_RADIUS, BOMB_SPACING)
	var pill := Rect2(center - Vector2(width * 0.5 + 5.0, BOMB_RADIUS + 4.0),
		Vector2(width + 10.0, (BOMB_RADIUS + 4.0) * 2.0))
	HudDrawing.panel(self, pill, _player.player_color, pill.size.y * 0.5)
	# Lives, just left of the bombs.
	HudDrawing.lives(self, Vector2(pill.position.x - 24.0, center.y), 5.0, _player.root().lives, ThemeDB.fallback_font)
	HudDrawing.bombs(self, Vector2(center.x - width * 0.5 + BOMB_RADIUS, center.y + 1.0), count,
		_player.get_bomb_reload_progress(), _player.player_color.lightened(0.2), BOMB_RADIUS, BOMB_SPACING)
	# The item they hold, just right of the bombs.
	if _player.items and _player.items.held != Player.ItemType.NONE:
		HudDrawing.item_badges(self, Vector2(pill.end.x + 10.0, center.y), 8.0, _player.items)
