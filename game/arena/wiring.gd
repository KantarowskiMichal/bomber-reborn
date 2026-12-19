class_name Wiring
extends RefCounted
## Buttons, channels and what's wired to them. Buttons
## (LevelData.Tile.BUTTON) switch their channel on, each as its "mode" says
## (LevelData.BUTTON_MODES): something on it - a player on their feet, a
## bomb lying there or sliding over - presses it. A channel is on while any
## of its buttons has it on. Tiles wired to a channel (LevelData.is_wireable,
## config "channel") act on it - see _apply: gates (kept here) open, bridges
## (Bridges.wire) and bomb spawners (BombSpawners.wire) run or stop, the
## rest are switched off or on (is_switched_off).
##
## The host presses the buttons (update) and tells clients ("button",
## "channel"); gates are its to decide too ("gate" - see apply_event). Part
## of the Arena: its tile nodes are the arena's children.

var arena: Arena
## Buttons: cell -> { node, channel, mode, time, pressed, on, left }.
var _buttons: Dictionary = {}
## Channels switched on: channel -> true.
var _channels_on: Dictionary = {}
## Tiles wired to a channel: cell -> { kind, channel, invert, mode, active }.
var _wired: Dictionary = {}
## Wired tiles not working now (their channel says so): cell -> true.
var _switched_off: Dictionary = {}
## Gates: cell -> { node, open, want_open }.
var _gates: Dictionary = {}


func _init(owner: Arena) -> void:
	arena = owner


## A floor button from the level at `pos`.
func place_button(pos: Vector2i, config: Dictionary) -> void:
	var node := ButtonTile.new()
	node.channel = int(config["channel"])
	node.style = str(config["style"])
	node.mode = str(config["mode"])
	arena.add_floor_tile(node, pos)
	_buttons[pos] = { "node": node, "channel": node.channel, "mode": node.mode, "time": float(config["time"]),
		"pressed": false, "on": false, "left": 0.0 }


## A gate: shut (a wall) - till its channel opens it (see _apply).
## Unwired, shut for good.
func place_gate(pos: Vector2i, config: Dictionary) -> void:
	var node := GateTile.new()
	node.channel = int(config["channel"])
	node.style = str(config["style"])
	node.position = Grid.grid_to_world_corner(pos)
	arena.add_child(node)
	node.set_open(false, true)
	_gates[pos] = { "node": node, "open": false, "want_open": false }
	arena.grid[pos.x][pos.y] = Arena.CellType.HARD_BLOCK


## The tile at `pos` (`kind`: "gate", "bridge", "spawner" or "switch") is
## wired to the channel its config says - if any.
func wire(pos: Vector2i, kind: String, config: Dictionary) -> void:
	var channel := int(config.get("channel", 0))
	if channel <= 0:
		return
	_wired[pos] = { "kind": kind, "channel": channel, "invert": bool(config.get("invert", false)),
		"mode": str(config.get("wire_mode", "")), "active": null }


## A floor button is at `pos`.
func is_button(pos: Vector2i) -> bool:
	return _buttons.has(pos)


## A gate is at `pos` (open or shut).
func has_gate(pos: Vector2i) -> bool:
	return _gates.has(pos)


## The gate at `pos` is open (false if shut or there's none).
func is_gate_open(pos: Vector2i) -> bool:
	return _gates.has(pos) and _gates[pos]["open"]


## The gate's tile node at `pos` (null: none there).
func gate_at(pos: Vector2i) -> GateTile:
	return _gates[pos]["node"] if _gates.has(pos) else null


## The button's tile node at `pos` (null: none there).
func button_at(pos: Vector2i) -> ButtonTile:
	return _buttons[pos]["node"] if _buttons.has(pos) else null


## Channel `channel` is switched on.
func is_channel_on(channel: int) -> bool:
	return _channels_on.has(channel)


## The wired tile at `pos` isn't working now: its channel says so (a belt
## stands still, a pad sends nothing anywhere, a launcher holds its bombs,
## a vent lets no gas out).
func is_switched_off(pos: Vector2i) -> bool:
	return _switched_off.has(pos)


## How the tile at `pos` is wired (the same for tiles wired alike; [] if not).
func signature(pos: Vector2i) -> Array:
	var wire_info: Dictionary = _wired.get(pos, {})
	return [] if wire_info.is_empty() else [wire_info["channel"], wire_info["invert"], wire_info["mode"]]


## Whatever is wired or switching at `pos` goes (the tile falls away into
## the void). A button's node goes with the floor tiles (Arena).
func remove(pos: Vector2i) -> void:
	_buttons.erase(pos)
	_wired.erase(pos)
	_switched_off.erase(pos)
	if _gates.has(pos):
		var gate: GateTile = _gates[pos]["node"]
		_gates.erase(pos)
		if is_instance_valid(gate):
			gate.queue_free()


## Every wired tile as its channel is now - `at_once` as the round is
## built: no animations, nothing told.
func apply_all(at_once := false) -> void:
	for pos: Vector2i in _wired:
		_apply(pos, at_once)


## The wired tile at `pos` acts on its channel, if that changed anything
## for it: it's "active" while the channel is on (with "invert", while it's
## off). Active, a gate opens; a timed bridge is up ("up"), down ("down")
## or runs its timer ("cycle"); a bomb spawner runs ("run") or goes once
## round its sequence as it comes on ("round"); the rest work.
func _apply(pos: Vector2i, at_once := false) -> void:
	var wire_info: Dictionary = _wired[pos]
	var active: bool = _channels_on.has(wire_info["channel"]) != wire_info["invert"]
	var was: Variant = wire_info["active"]
	if was != null and was == active:
		return
	wire_info["active"] = active
	match wire_info["kind"]:
		"gate":
			if not _gates.has(pos):
				return
			_gates[pos]["want_open"] = active
			if at_once:
				_set_gate(pos, active, true)
		"bridge":
			arena.bridges.wire(pos, wire_info["mode"], active, at_once)
		"spawner":
			arena.spawners.wire(pos, wire_info["mode"], active, was == null)
		_:
			_set_switched_off(pos, not active)


func _set_switched_off(pos: Vector2i, off: bool) -> void:
	if off:
		_switched_off[pos] = true
	else:
		_switched_off.erase(pos)
	var node: Variant = arena.floor_tile_at(pos)
	if is_instance_valid(node) and "powered" in node:
		node.powered = not off


## Host: presses the buttons - whatever's on them now - and switches their
## channels; then gates open as soon as they're told to, and one told to
## shut waits till nothing's in the way.
func update(delta: float) -> void:
	_update_buttons(delta)
	_update_gates()


func _update_buttons(delta: float) -> void:
	if _buttons.is_empty():
		return
	var recount := {}
	for pos: Vector2i in _buttons:
		var button: Dictionary = _buttons[pos]
		var pressed := _is_button_pressed(pos)
		var on: bool = button["on"]
		match button["mode"]:
			"hold":
				on = pressed
			"toggle":
				if pressed and not button["pressed"]:
					on = not on
			"once":
				on = on or pressed
			"timer":
				if pressed:
					button["left"] = button["time"]
					on = true
				elif on:
					button["left"] -= delta
					on = button["left"] > 0.0
		if pressed == button["pressed"] and on == button["on"]:
			continue
		if on != button["on"]:
			recount[button["channel"]] = true
		var timer: float = button["time"] if button["mode"] == "timer" and on and not pressed else 0.0
		arena.report("button", { "cell": pos, "pressed": pressed, "on": on, "timer": timer })
		_show_button(pos, pressed, on, timer)
	for channel: int in recount:
		_recount_channel(channel)


## Something's on the button at `pos`: a player on their feet, or a bomb
## (lying there, or sliding over it - not one flying over).
func _is_button_pressed(pos: Vector2i) -> bool:
	return not arena.bombs_at(pos).is_empty() or arena.has_grounded_player_at(pos)


## The button at `pos` is pressed in or not, on or not - a timer one let
## go counting down `timer` seconds.
func _show_button(pos: Vector2i, pressed: bool, on: bool, timer: float) -> void:
	var button: Dictionary = _buttons.get(pos, {})
	if button.is_empty():
		return
	if pressed and not button["pressed"]:
		Arena.play_sound_everywhere_in(arena, &"button_press")
	button["pressed"] = pressed
	button["on"] = on
	(button["node"] as ButtonTile).set_state(pressed, on, timer)


## Host: channel `channel` is on if any of its buttons has it on.
func _recount_channel(channel: int) -> void:
	var on := false
	for button: Dictionary in _buttons.values():
		on = on or (button["channel"] == channel and button["on"])
	if on == _channels_on.has(channel):
		return
	arena.report("channel", { "channel": channel, "on": on })
	_set_channel(channel, on)


## Channel `channel` goes on or off: what's wired to it acts on it.
func _set_channel(channel: int, on: bool) -> void:
	if on:
		_channels_on[channel] = true
	else:
		_channels_on.erase(channel)
	for pos: Vector2i in _wired.keys():
		if _wired.has(pos) and _wired[pos]["channel"] == channel:
			_apply(pos)


## Host: gates open as soon as they're told to; one told to shut waits till
## nothing's in the way (a player in or partly in it, a bomb on it).
func _update_gates() -> void:
	for pos: Vector2i in _gates:
		var gate: Dictionary = _gates[pos]
		if gate["want_open"] == gate["open"]:
			continue
		if not gate["want_open"] and _is_gate_blocked(pos):
			continue
		arena.report("gate", { "cell": pos, "open": gate["want_open"] })
		_set_gate(pos, gate["want_open"])


## Something's in the way of the gate at `pos` shutting.
func _is_gate_blocked(pos: Vector2i) -> bool:
	if not arena.bombs_at(pos).is_empty() or arena.get_flying_bomb_at(pos) != null:
		return true
	var center := Grid.grid_to_world(pos)
	for player in arena.players:
		if is_instance_valid(player) and player.is_alive and not player.is_ghost():
			var offset := (player.position - center).abs()
			if offset.x < Grid.TILE_SIZE - 2.0 and offset.y < Grid.TILE_SIZE - 2.0:
				return true
	return false


## The gate at `pos` opens (floor) or shuts (a wall - a power-up lying
## there is lost). `at_once`: as the round is built.
func _set_gate(pos: Vector2i, open: bool, at_once := false) -> void:
	var gate: Dictionary = _gates[pos]
	gate["open"] = open
	(gate["node"] as GateTile).set_open(open, at_once)
	if open:
		arena.grid[pos.x][pos.y] = Arena.CellType.POWERUP if arena.powerups.has(pos) \
			else arena.floor_cell_type(pos)
	else:
		arena.lose_powerup(pos)
		arena.grid[pos.x][pos.y] = Arena.CellType.HARD_BLOCK
	if not at_once:
		Arena.play_sound_everywhere_in(arena, &"gate_open" if open else &"gate_shut")


## Client: shows what the host's buttons and gates did ("button",
## "channel", "gate").
func apply_event(kind: String, data: Dictionary) -> void:
	match kind:
		"button":
			_show_button(data["cell"], data["pressed"], data["on"], data["timer"])
		"channel":
			_set_channel(data["channel"], data["on"])
		"gate":
			if _gates.has(data["cell"]):
				_set_gate(data["cell"], data["open"])
