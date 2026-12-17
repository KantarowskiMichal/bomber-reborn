class_name BridgeTile
extends Node2D
## A bridge over the void (LevelData.Tile.BRITTLE_BRIDGE or TIMED_BRIDGE).
## Purely visual - the Arena decides when it's there (see Arena's bridges)
## and tells it: set_state when built, crack, collapse and restore, and
## which bridges next to it it joins up with (set_links).
##
## The void is always drawn under it (joined up with the holes and bridges
## around it, like a hole), with the deck over it while it's up - drawn by
## BridgeLooks in its `style` (config "style", see LevelData.BRIDGE_STYLES).

## Seconds a deck takes to fall away, and to come back.
const FALL_TIME := 0.5
const RISE_TIME := 0.35
## (Its pieces start falling - or coming back - over this many seconds.)
const STAGGER := 0.15
## Seconds before a timed bridge goes (or comes back) that it warns of it.
const WARNING_TIME := 1.0
## ...and before a brittle one grows back that it shows.
const REGROW_HINT_TIME := 1.5

## LevelData.Tile.BRITTLE_BRIDGE or TIMED_BRIDGE.
var kind := LevelData.Tile.BRITTLE_BRIDGE
## How it looks (one of LevelData.BRIDGE_STYLES for its kind).
var style := "hover"
## The deck is there (to walk on).
var is_up := true
## Which way over the void it goes: true when left-right, false for
## up-down (a timed bridge's look is turned to go that way).
var crosses_sideways := true

## The void under it.
var _pit: Hole
## Draws the deck (over the pit).
var _deck: Node2D
## Counting down (see run): only once the round is on.
var _running := false
## Seconds till it changes (comes back, goes, gives way), -1: not known.
var _left := -1.0
## ...out of this many (for the timed bridge's bar).
var _phase_total := 0.0
## Brittle: shaking, from someone stepping on it, for _crack_total seconds.
var _crack_time := -1.0
var _crack_total := 0.0
## The fall or the comeback playing (-1: neither), seconds into it.
var _fall_time := -1.0
var _rise_time := -1.0
var _clock := 0.0
## The bridges next to it it joins up with (TileConnections bits), and of
## those the ones up now (see set_links).
var _kin := 0
var _links := 0
## Per cell, for its look's details.
var _salt := 0
var _cell := Vector2i.ZERO
## The cells round the bridges it's joined up with, it too (see set_group).
var _group := Rect2i(0, 0, 1, 1)


func _init() -> void:
	z_index = -1
	_pit = Hole.new()
	add_child(_pit)
	_deck = Node2D.new()
	_deck.draw.connect(_draw_deck)
	add_child(_deck)


## Which tile it is, how it looks, where it is (for its look's details) -
## before it's added.
func setup(tile: int, cell: Vector2i, look_style := "") -> void:
	kind = tile
	var styles: Array = LevelData.BRIDGE_STYLES[tile]
	style = look_style if look_style in styles else styles[0]
	_salt = absi(hash(cell)) % 100000
	_cell = cell
	_group = Rect2i(cell, Vector2i.ONE)


## Which neighbours are void or bridges too (TileConnections bits, for the
## pit), and which way is over (see crosses_sideways).
func set_neighbors(mask: int, sideways: bool) -> void:
	_pit.set_neighbors(mask)
	crosses_sideways = sideways
	_deck.queue_redraw()


## The bridges next to it it joins up with (TileConnections bits): `kin`,
## and of those the ones up now: `links`.
func set_links(links: int, kin: int) -> void:
	_links = links
	_kin = kin
	_deck.queue_redraw()


## The cells round the bridges it's joined up with, it too (a timed
## bridge's group - its look can go as one).
func set_group(cells: Rect2i) -> void:
	_group = cells
	_deck.queue_redraw()


## Up or down as it's built, changing in `left` seconds (-1: not by itself).
func set_state(up: bool, left := -1.0) -> void:
	is_up = up
	_fall_time = -1.0
	_rise_time = -1.0
	_crack_time = -1.0
	_set_left(left)
	_deck.queue_redraw()


## The round is on: the time left starts running down.
func run() -> void:
	_running = true


## Someone stepped on it (brittle): it gives way in `time` seconds.
func crack(time: float) -> void:
	_crack_time = 0.0
	_crack_total = maxf(time, 0.01)
	_set_left(time)


## It falls away into the void - back in `back_in` seconds (-1: never).
func collapse(back_in := -1.0) -> void:
	is_up = false
	_crack_time = -1.0
	_rise_time = -1.0
	_fall_time = 0.0
	_set_left(back_in)


## It's back - going again in `left` seconds (-1: not by itself).
func restore(left := -1.0) -> void:
	is_up = true
	_fall_time = -1.0
	_rise_time = 0.0
	_set_left(left)


func _set_left(left: float) -> void:
	_left = left
	_phase_total = maxf(left, 0.01)


func _process(delta: float) -> void:
	_clock += delta
	if _running and _left > 0.0:
		_left = maxf(_left - delta, 0.0)
	if _crack_time >= 0.0:
		_crack_time += delta
	if _fall_time >= 0.0:
		_fall_time += delta
		if _fall_time > FALL_TIME + STAGGER:
			_fall_time = -1.0
	if _rise_time >= 0.0:
		_rise_time += delta
		if _rise_time > RISE_TIME + STAGGER:
			_rise_time = -1.0
	_deck.queue_redraw()


# =============================================================================
# DRAWING
# =============================================================================

## What BridgeLooks draws from.
func _look_state() -> Dictionary:
	var size := float(Grid.TILE_SIZE)
	var brittle := kind == LevelData.Tile.BRITTLE_BRIDGE
	var running := 1.0 if _running else 0.0
	# Timed ones are drawn as if the way over were left-right: turned for up-down.
	var turned := not brittle and not crosses_sideways
	return {
		"up": is_up,
		"fall": _fall_time / (FALL_TIME + STAGGER) if _fall_time >= 0.0 else -1.0,
		"rise": _rise_time / (RISE_TIME + STAGGER) if _rise_time >= 0.0 else -1.0,
		"crack": clampf(_crack_time / _crack_total, 0.0, 1.0) if _crack_time >= 0.0 else -1.0,
		"warn_go": _warning(WARNING_TIME) * running if is_up and not brittle else 0.0,
		"warn_back": _warning(REGROW_HINT_TIME if brittle else WARNING_TIME) * running if not is_up else 0.0,
		"share": clampf(_left / _phase_total, 0.0, 1.0) if _left >= 0.0 else 1.0,
		"running": _running,
		"clock": _clock,
		"base": Transform2D(PI / 2, Vector2(size, 0)) if turned else Transform2D.IDENTITY,
		"kin": _turned_mask(_kin) if turned else _kin,
		"links": _turned_mask(_links) if turned else _links,
		"origin": position,
		"salt": _salt,
		"group": _group_rect(turned),
		# The arena's coordinates turned like the drawing, less its own:
		# drawing + frame = a place in them (for patterns running on across tiles).
		"frame": Vector2(position.y, -position.x - size) if turned else position,
	}


## Its group's cells, in the drawing's coordinates.
func _group_rect(turned: bool) -> Rect2:
	var size := float(Grid.TILE_SIZE)
	var box := Rect2(Vector2(_group.position - _cell) * size, Vector2(_group.size) * size)
	if not turned:
		return box
	# (the drawing's x is the tile's y, its y the tile's size - x)
	return Rect2(box.position.y, size - box.end.x, box.size.y, box.size.x)


## A TileConnections mask as seen in the turned drawing (its right is the
## arena's down, its down the arena's left).
static func _turned_mask(mask: int) -> int:
	var turned := 0
	# drawing's bit <- arena's bit
	var map := {
		TileConnections.N: TileConnections.E, TileConnections.E: TileConnections.S,
		TileConnections.S: TileConnections.W, TileConnections.W: TileConnections.N,
		TileConnections.NE: TileConnections.SE, TileConnections.SE: TileConnections.SW,
		TileConnections.SW: TileConnections.NW, TileConnections.NW: TileConnections.NE,
	}
	for bit: int in map:
		if mask & int(map[bit]):
			turned |= bit
	return turned


## How far into its warning it is (0: none yet, 1: about to change).
func _warning(window: float) -> float:
	if _left < 0.0 or _left > window:
		return 0.0
	return 1.0 - _left / window


func _draw_deck() -> void:
	BridgeLooks.draw(style, _deck, _look_state())
