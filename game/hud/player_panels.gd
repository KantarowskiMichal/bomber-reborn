class_name PlayerPanels
extends CanvasLayer
## Fixed per-player HUD panels beside the arena (HUD position "Screen
## corners"). Each panel goes to the screen corner nearest its player's spawn
## point: left or right by spawn column, top or bottom by spawn row. Several
## players in the same corner stack up (top corners downwards, bottom corners
## upwards).

## Gap from the screen edges, and extra room at the top for the match score bar.
const MARGIN := 10.0
const SCORE_BAR_HEIGHT := 40.0

@onready var _stacks := {
	"top_left": %TopLeft, "top_right": %TopRight,
	"bottom_left": %BottomLeft, "bottom_right": %BottomRight,
}


func _ready() -> void:
	# Decide before the first frame is drawn, or the panels flash up briefly.
	_update_visibility()


func _process(_delta: float) -> void:
	_update_visibility()


func _update_visibility() -> void:
	visible = GameSettings.show_player_hud \
		and GameSettings.player_hud_position == GameSettings.HudPosition.SCREEN_CORNERS


## Creates a panel per player. arena_size is in tiles.
func setup(players: Array[Player], arena_size: Vector2i, leave_room_for_score_bar: bool) -> void:
	var top := MARGIN + (SCORE_BAR_HEIGHT if leave_room_for_score_bar else 0.0)
	%TopLeft.offset_top = top
	%TopRight.offset_top = top

	# Sort by row so stacks fill from their corner inwards.
	var sorted := players.duplicate()
	sorted.sort_custom(func(a: Player, b: Player) -> bool: return a.grid_pos.y < b.grid_pos.y)
	var bottom_rows: Array[Player] = []
	for player: Player in sorted:
		var side := "left" if player.grid_pos.x < arena_size.x / 2.0 else "right"
		if player.grid_pos.y < arena_size.y / 2.0:
			_add_panel(_stacks["top_" + side], player)
		else:
			bottom_rows.push_front(player)  # bottom stacks grow upwards
	for player in bottom_rows:
		var side := "left" if player.grid_pos.x < arena_size.x / 2.0 else "right"
		_add_panel(_stacks["bottom_" + side], player)


## The panel for a player, or null.
func get_panel(player: Player) -> PlayerPanel:
	for stack: VBoxContainer in _stacks.values():
		for panel: PlayerPanel in stack.get_children():
			if panel.player == player:
				return panel
	return null


## Which corner a player's panel is in, e.g. "top_left" ("" if none).
func get_corner(player: Player) -> String:
	for corner: String in _stacks:
		for panel: PlayerPanel in _stacks[corner].get_children():
			if panel.player == player:
				return corner
	return ""


func panel_count() -> int:
	var count := 0
	for stack: VBoxContainer in _stacks.values():
		count += stack.get_child_count()
	return count


func _add_panel(stack: VBoxContainer, player: Player) -> void:
	var panel := PlayerPanel.new()
	panel.player = player
	stack.add_child(panel)
