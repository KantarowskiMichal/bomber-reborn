class_name LandMine
extends Node2D
## A land mine (the item - see Gadgets): a little disc with a pressure
## plate, in its owner's color. Hidden from the other players - where that
## can be: on a screen shared by several players, it can't be hidden from
## them, so it shows as GameSettings.item_mine_shared_look says (a faint
## outline, or plain to see). Its owner always sees it.

var cell := Vector2i.ZERO
var owner_id := 0
## Host: how far its fire reaches (see Gadgets.place_mine).
var fire_range := 0
## The owner has stepped off it (with item_mine_hurts_owner, it's set off
## by them too from now on).
var armed_for_owner := false
var _arena: Arena
var _color := Color.WHITE
var _time := 0.0


func setup(arena: Arena, at: Vector2i, owner: int, color: Color) -> void:
	_arena = arena
	cell = at
	owner_id = owner
	_color = color
	position = Grid.grid_to_world(at)
	z_index = -1  # on the floor, under bombs and players


func _process(delta: float) -> void:
	_time += delta
	modulate.a = visibility()
	queue_redraw()


## How visible it is on this machine's screen (0 = hidden): its owner sees
## it (if they play here); on a screen several players share, everyone
## does - faintly or plainly (GameSettings.item_mine_shared_look); on a
## screen with just one other player, nobody does.
func visibility() -> float:
	var here := _arena.players.filter(func(player: Player) -> bool:
		return is_instance_valid(player) and player.is_local())
	if here.size() >= 2:
		return 1.0 if GameSettings.item_mine_shared_look == GameSettings.MineLook.FULL else 0.18
	for player: Player in here:
		if player.get_player_id() == owner_id:
			return 0.75
	return 0.0


func _draw() -> void:
	var blink := fmod(_time, 1.2) < 0.15
	draw_set_transform(Vector2(0, 4), 0.0, Vector2(1.0, 0.6))
	draw_circle(Vector2.ZERO, 14.0, Color(0.25, 0.27, 0.22))
	draw_arc(Vector2.ZERO, 14.0, 0.0, TAU, 24, Color(0.1, 0.1, 0.1), 2.0, true)
	draw_circle(Vector2(0, -2), 9.0, Color(0.4, 0.42, 0.36))
	draw_set_transform(Vector2.ZERO)
	draw_arc(Vector2(0, 2), 10.0, 0.0, TAU, 20, Color(_color, 0.9), 1.5, true)
	draw_circle(Vector2(0, 0), 2.5, Color(1.0, 0.2, 0.2) if blink else Color(0.4, 0.1, 0.1))
