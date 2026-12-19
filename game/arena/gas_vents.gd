class_name GasVents
extends RefCounted
## Gas vents (LevelData.Tile.GAS_VENT, and the gas vent item): each puffs
## gas mist into its area every so often once the round is on - nearest
## tiles first, round walls - unless its channel switches it off (see
## Wiring.is_switched_off). The host puffs (update) and tells clients
## ("vent", "vent_puff", "vent_gone" - see apply_event). Part of the Arena:
## its tile nodes are the arena's floor tiles.

var arena: Arena
## The round is on: gas vents puff (host - see start).
var running := false
## Each vent: cell -> { node, area (cell -> true), interval, amount, left,
## life (seconds left; -1: lasts) }.
var _vents: Dictionary = {}


func _init(owner: Arena) -> void:
	arena = owner


## A gas vent from the level: puffs into its zone (config "zone", see
## LevelData.launch_zones) - or with none, the tiles within its "radius".
func place(pos: Vector2i, config: Dictionary) -> void:
	_add(pos, int(config["zone"]), float(config["radius"]), float(config["interval"]), int(config["amount"]),
		float(config["interval"]), -1.0, Color.TRANSPARENT)


## A gas vent at `pos` puffing `amount` tiles of gas every `interval`
## seconds (the first in `first`) into zone `zone` (0: the tiles within
## `radius`), there for `life` seconds (-1: for good). `accent`: the color
## of whoever put it down.
func _add(pos: Vector2i, zone: int, radius: float, interval: float, amount: int, first: float,
		life: float, accent: Color) -> void:
	var node := GasVentTile.new()
	node.accent = accent
	if life > 0.0:
		node.set_life(life)
	arena.add_floor_tile(node, pos)
	var area := {}
	var zone_cells := arena.launch_zone(zone) if zone > 0 else []
	if not zone_cells.is_empty():
		for cell: Vector2i in zone_cells:
			area[cell] = true
	else:
		var reach := ceili(radius)
		for x in range(-reach, reach + 1):
			for y in range(-reach, reach + 1):
				if Vector2(x, y).length() <= radius + 0.01:
					area[pos + Vector2i(x, y)] = true
	area[pos] = true
	_vents[pos] = { "node": node, "area": area, "interval": maxf(interval, LevelData.MIN_VENT_INTERVAL),
		"amount": maxi(amount, 1), "left": first, "life": life }


## A gas vent is at `pos`.
func has(pos: Vector2i) -> bool:
	return _vents.has(pos)


## The round is on: gas vents start puffing.
func start() -> void:
	running = true


## Host: each gas vent working, when it's time, puffs gas onto the tiles of
## its area nearest it (see _next_cells); one that runs out goes.
func update(delta: float) -> void:
	if not running or _vents.is_empty():
		return
	for pos: Vector2i in _vents.keys():
		var vent: Dictionary = _vents[pos]
		if vent["life"] >= 0.0:
			vent["life"] -= delta
			if vent["life"] <= 0.0:
				arena.report("vent_gone", { "cell": pos })
				remove(pos)
				continue
		if arena.wiring.is_switched_off(pos):
			continue
		vent["left"] -= delta
		if vent["left"] > 0.0:
			continue
		vent["left"] = maxf(vent["left"] + vent["interval"], 0.0)
		var cells := _next_cells(pos)
		if cells.is_empty():
			continue
		arena.report("vent_puff", { "cell": pos, "cells": cells })
		_puff(pos, cells)


## The next tiles the vent at `pos` fills: of its area, with no mist yet,
## nearest first - by the way gas spreads, round walls (not through them,
## nor over the void) - as many as it puffs at once.
func _next_cells(pos: Vector2i) -> Array[Vector2i]:
	var vent: Dictionary = _vents[pos]
	var area: Dictionary = vent["area"]
	var cells: Array[Vector2i] = []
	var seen := { pos: true }
	var queue: Array[Vector2i] = [pos]
	var i := 0
	while i < queue.size() and cells.size() < vent["amount"]:
		var cell := queue[i]
		i += 1
		if area.has(cell) and arena.get_mist(cell) == LevelData.Tile.EMPTY and not arena.bridges.has(cell) \
				and not arena.is_burning(cell):
			cells.append(cell)
		for dir: Vector2i in Grid.DIRECTIONS:
			var next := cell + dir
			if not seen.has(next) and _can_gas_pass(next):
				seen[next] = true
				queue.append(next)
	return cells


## Gas can spread through `cell`: not a wall (or shut gate), not the void.
func _can_gas_pass(cell: Vector2i) -> bool:
	return arena.is_in_bounds(cell) and not arena.is_hole(cell) \
		and arena.get_cell_type(cell) != Arena.CellType.HARD_BLOCK


## The vent at `pos` puffs gas onto `cells`.
func _puff(pos: Vector2i, cells: Array) -> void:
	arena.add_mists(cells, LevelData.Tile.GAS_MIST)
	if _vents.has(pos):
		(_vents[pos]["node"] as GasVentTile).puff()
	Arena.play_sound_everywhere_in(arena, &"vent_puff")


## The gas vent at `pos` goes (its gas stays).
func remove(pos: Vector2i) -> void:
	var vent: Dictionary = _vents.get(pos, {})
	_vents.erase(pos)
	arena.forget_floor_tile(pos)
	if not vent.is_empty() and is_instance_valid(vent["node"]):
		(vent["node"] as Node).queue_free()


## A gas vent can be put down at `cell` (the gas vent item): plain floor -
## no special floor tile, wall or crate there.
func can_place(cell: Vector2i) -> bool:
	if not arena.is_in_bounds(cell) or arena.has_floor_tile(cell) or arena.bridges.has(cell) \
			or arena.wiring.has_gate(cell) or arena.is_hole(cell) or arena.has_teleporter(cell):
		return false
	var cell_type := arena.get_cell_type(cell)
	return cell_type == Arena.CellType.EMPTY or cell_type == Arena.CellType.BOMB \
		or cell_type == Arena.CellType.POWERUP


## Host: the gas vent item - a vent at `cell`, puffing as the item's
## settings say (GameSettings.item_gas_vent_*) for item_gas_vent_time (0:
## for good). False if it can't go there.
func place_item_vent(cell: Vector2i, color: Color) -> bool:
	if not can_place(cell):
		return false
	var data := { "cell": cell, "radius": GameSettings.item_gas_vent_radius,
		"interval": GameSettings.item_gas_vent_interval, "amount": GameSettings.item_gas_vent_amount,
		"life": GameSettings.item_gas_vent_time if GameSettings.item_gas_vent_time > 0.0 else -1.0, "color": color }
	arena.report("vent", data)
	_add_item_vent(data)
	return true


func _add_item_vent(data: Dictionary) -> void:
	_add(data["cell"], 0, float(data["radius"]), float(data["interval"]), int(data["amount"]), 0.0,
		float(data["life"]), data["color"])
	Arena.play_sound_everywhere_in(arena, &"vent_place")


## Client: shows what the host's vents did ("vent", "vent_puff", "vent_gone").
func apply_event(kind: String, data: Dictionary) -> void:
	match kind:
		"vent":
			_add_item_vent(data)
		"vent_puff":
			_puff(data["cell"], data["cells"])
		"vent_gone":
			remove(data["cell"])
