class_name Arena
extends Node2D
## The playing field: owns the tile grid and everything that lives on it.
##
## Responsibilities:
## - building tiles from a LevelData - every cell's floor (ice, holes,
##   conveyors, ...), what stands on it (blocks) and any mist over it,
## - tracking what occupies each cell (the `grid`),
## - spawning and tracking bombs, explosions and power-ups,
## - answering "can X move/be placed here?" questions for players and bombs,
## - hitting players with explosions and giving them power-ups, based on the
##   cell they're in (Player.grid_pos) - never on their hitbox,
## - pushing bombs along conveyor belts.
##
## Call build(level) once after adding the arena to the tree.

const LOG_TAG := "Arena"
const DEFAULT_BOMB_COLOR := Color(0.1, 0.1, 0.1, 1.0)
## Bombs that fell from the sky (sudden death): no player's color.
const SKY_BOMB_COLOR := Color(0.85, 0.15, 0.1, 1.0)

## What currently occupies a grid cell.
enum CellType {
	EMPTY,          ## Walkable empty space
	HARD_BLOCK,     ## Indestructible wall
	SOFT_BLOCK,     ## Destructible block (may drop power-up)
	BOMB,           ## Active bomb
	POWERUP,        ## Collectible power-up
	HOLE,           ## Pit that kills players and destroys bombs
	ICE,            ## Slippery surface that makes players slide
	CONVEYOR_UP,    ## Moves bombs upward
	CONVEYOR_DOWN,  ## Moves bombs downward
	CONVEYOR_LEFT,  ## Moves bombs left
	CONVEYOR_RIGHT, ## Moves bombs right
}

const HardBlockScene := preload("res://game/tiles/hard_block.tscn")
const SoftBlockScene := preload("res://game/tiles/soft_block.tscn")
const HoleScene := preload("res://game/tiles/hole.tscn")
const IceScene := preload("res://game/tiles/ice.tscn")
const ConveyorScene := preload("res://game/tiles/conveyor.tscn")
const BombScene := preload("res://game/bomb/bomb.tscn")
const ExplosionScene := preload("res://game/explosion/explosion.tscn")
const PowerupScene := preload("res://game/powerup/powerup.tscn")

const _CONVEYOR_CELLS := {
	Vector2i.UP: CellType.CONVEYOR_UP,
	Vector2i.DOWN: CellType.CONVEYOR_DOWN,
	Vector2i.LEFT: CellType.CONVEYOR_LEFT,
	Vector2i.RIGHT: CellType.CONVEYOR_RIGHT,
}

# =============================================================================
# STATE
# =============================================================================

## Grid size in tiles.
## The level is extra large (LevelData.extra_large).
var extra_large := false
## Shows where bombs' fire will reach (GameSettings.bomb_blast_warning).
var blast_warning: BlastWarning
var width := LevelData.DEFAULT_WIDTH
var height := LevelData.DEFAULT_HEIGHT

## 2D grid storing CellType for each position. Access as grid[x][y].
var grid: Array[Array] = []

## Active bombs indexed by their grid position.
var bombs: Dictionary = {}  # Vector2i -> Bomb
## Bombs on a cell another bomb already has (teleported onto an occupied
## pad): they lie under it - still ticking, still set off by fire - and the
## next one takes the cell when it's gone (see _put_bomb, _take_bomb).
var _stacked_bombs: Dictionary = {}  # Vector2i -> Array (of Bomb)

## Active power-ups indexed by their grid position.
var powerups: Dictionary = {}  # Vector2i -> Powerup
## Power-ups knocked away, in the air: the tile each will come down on (no
## other is sent there meanwhile).
var _flying_powerups: Dictionary = {}  # Vector2i -> Powerup

## Registered players for collision queries.
var players: Array[Player] = []

## Online, on a client, false: the host decides everything (see GameSync) -
## no fuses go off here, explosions break and kill nothing, no power-ups
## drop, no conveyor pushes. What happens comes in as events (apply_event)
## and where bombs are as snapshots (apply_bomb_snapshot).
var authority := true

## The round is decided (see freeze_round): players and bombs are frozen,
## fire kills nobody and sets off nothing; belts, power-ups, fire fading
## and death animations carry on. Bodies don't wait for fire to go out -
## bodies lying there go off now.
var finishing := false

## Something happened that other machines must know about (online, on the
## host; see GameSync): kind ("bomb", "explosion", "death", ...) and its
## details. Only emitted with authority.
signal happened(kind: String, data: Dictionary)
## The ground shakes (a juggernaut's stomp): the Game shakes the screen by
## up to `strength` px. Every machine, for itself.
signal shake_requested(strength: float)
## A player got a clone (see clone_player) - on clients too.
signal clone_added(body: Player)

## Random numbers for what happens in the round (power-up drops). Seeded by
## the Game, so a round can be repeated exactly from its seed - online, the
## host picks the seed and decides with these.
var rng := RandomNumberGenerator.new()
## Random numbers for looks only (which death animation, its details). A
## separate stream, so a death never changes e.g. which power-ups drop.
var effects_rng := RandomNumberGenerator.new()


## Conveyor directions by position (persists even when a bomb is on the conveyor).
var _conveyor_directions: Dictionary = {}  # Vector2i -> Vector2i

## Hole positions (persists even when something is on top).
var _hole_positions: Dictionary = {}  # Vector2i -> true

## Ice positions (persists even when something is on top).
var _ice_positions: Dictionary = {}  # Vector2i -> true
## Special floors (CellType.EMPTY, so walkable and bombable like floor):
var _arrow_directions: Dictionary = {}  # Vector2i -> Vector2i
var _sticky_positions: Dictionary = {}  # Vector2i -> true
var _warp_positions: Dictionary = {}  # Vector2i -> true
## The LevelData.TileFlag bits of the tiles in each cell (all layers).
var _cell_flags: Dictionary = {}  # Vector2i -> int
var _teleporters: Dictionary = {}  # Vector2i -> Teleporter
var _launchers: Dictionary = {}  # Vector2i -> LauncherTile
var _launcher_ids: Dictionary = {}  # Vector2i -> its id (LevelData config "id") - launch pads' too
var _player_launchers: Dictionary = {}  # Vector2i -> PlayerLaunchPad
## Cells a player flung by a launch pad is coming down on: cell -> the player.
var _player_landings: Dictionary = {}
## Launcher id -> the cells of its landing zone (none: it lobs anywhere).
var _launch_zones: Dictionary = {}
## Cells a lobbed bomb is coming down on: cell -> the bomb (no other launcher
## picks them meanwhile).
var _lob_landings: Dictionary = {}
## Mists over cells (the effect layer): LevelData.Tile.SPEED_MIST or POISON_MIST.
var _mists: Dictionary = {}  # Vector2i -> int
var _mist_nodes: Dictionary = {}  # Vector2i -> MistTile
## Storm mist: lightning only strikes once the round is on (start_storms).
var storms_running := false
var _storm_wait := -1.0
## Cells a strike is coming down on (no two at once on one cell).
var _storm_targets: Dictionary = {}  # Vector2i -> true
## Bridges over the void (see BRIDGES): cell -> its state.
var _bridges: Dictionary = {}
## The round is on: bridges' clocks run (see start_bridges).
var bridges_running := false
## Brittle bridges made void for good: cell -> their style (the bridges
## next to them still show their edges broken off there - see _link_bridges).
var _bridge_ruins: Dictionary = {}
## Bomb spawners (see BOMB SPAWNERS): cell -> its state.
var _spawners: Dictionary = {}
## The round is on: spawners go through their sequences (host).
var spawners_running := false
## Hole, ice and conveyor tiles, which join up with their neighbors.
var _connected_tiles: Dictionary = {}  # Vector2i -> Node2D
## The side each conveyor is fed from (see Conveyor.entry).
var _conveyor_entries: Dictionary = {}  # Vector2i -> Vector2i

## Cells currently on fire: number of live explosion tiles in each.
var _burning_cells: Dictionary = {}  # Vector2i -> int
## The bomb whose fire reached each burning cell most recently.
var _blast_centers: Dictionary = {}  # Vector2i -> Vector2i
## Crates hit by a lucky player's fire: they'll drop a power-up when they
## break (see _on_soft_block_destroyed).
var _lucky_blocks: Dictionary = {}  # Vector2i -> true
## A juggernaut is smashing a crate (see smash_block) - not fire.
var _smashing := false
## Some bombs' fuses are stopped (a time stop - see _update_time_stop).
var _time_stopped := false
## What players' items leave about: mines, decoys, smoke, portals... (see Gadgets).
var gadgets: Gadgets
## Pickups coming down by parachute (see Airdrops).
var airdrops: Airdrops
## What curses show only on this machine's screen: blind, paranoia (see CurseVisions).
var visions: CurseVisions
## Ids for the teleporter pads players place (portals) - far from the level's.
var _next_portal_id := 1000

## Spawn points defined by the level (player_index -> Vector2i). Empty = corners.
var _spawn_overrides: Dictionary = {}  # int -> Vector2i
## Soft blocks by cell (to break the right one when told to).
var _soft_blocks: Dictionary = {}  # Vector2i -> SoftBlock
## Every bomb gets an id, so machines can talk about the same one.
var _next_bomb_id := 1
## Client: the bombs the host told us about, by id.
var _replica_bombs: Dictionary = {}  # int -> Bomb

@onready var _floor: ArenaFloor = $Floor
## Fall animations (FallEffect). Same z as the hole tiles, but moved after them
## in the tree, so it draws on top of the holes and below everything else.
@onready var _effects: Node2D = $Effects
@onready var _splatter: SplatterLayer = _create_splatter()

# =============================================================================
# LIFECYCLE
# =============================================================================

func _process(delta: float) -> void:
	if finishing:
		return
	_update_time_stop()
	if not authority:
		return
	_process_conveyors()
	_process_special_floors()
	_apply_cells_to_players()
	_spread_curses()
	_spread_blessings()
	_chomp()
	_defuse_for_sappers()
	_eat_bombs_for_chompers()
	_pull_to_magnets()
	_repel_bombs()
	_launch_players()
	_update_storms(delta)
	_update_bridges(delta)
	_update_spawners(delta)
	_update_buttons(delta)
	_update_gates()
	_update_vents(delta)


# =============================================================================
# PUBLIC API - SETUP
# =============================================================================

## Creates all tile nodes for the given level layout.
func build(level: LevelData) -> void:
	width = level.width
	height = level.height
	Powerup.on_extra_large_level = level.extra_large
	extra_large = level.extra_large
	gadgets = Gadgets.new()
	gadgets.name = "Gadgets"
	gadgets.arena = self
	add_child(gadgets)
	airdrops = Airdrops.new()
	airdrops.name = "Airdrops"
	airdrops.arena = self
	add_child(airdrops)
	visions = CurseVisions.new()
	visions.name = "CurseVisions"
	visions.arena = self
	add_child(visions)
	blast_warning = BlastWarning.new()
	blast_warning.name = "BlastWarning"
	blast_warning.arena = self
	add_child(blast_warning)
	grid.clear()
	for x in range(width):
		var column: Array[int] = []
		column.resize(height)
		column.fill(CellType.EMPTY)
		grid.append(column)
	_floor.setup(width, height, level.paints)
	for pos: Vector2i in level.launch_zones:
		for id: int in level.launch_zones[pos]:
			(_launch_zones.get_or_add(id, []) as Array).append(pos)

	# Floors first, then what stands on them, then the mists over it all.
	for layer: int in [LevelData.Layer.FLOOR, LevelData.Layer.SOLID, LevelData.Layer.EFFECT]:
		for x in range(width):
			for y in range(height):
				var pos := Vector2i(x, y)
				var tile := level.get_tile(pos, layer)
				if tile != LevelData.Tile.EMPTY:
					_place_level_tile(tile, pos, level.get_config(pos, layer))
	_apply_wires(true)
	_connect_tiles()
	# Belt arrows and stains go above the floor tiles; effects above everything.
	var arrows := ConveyorArrows.new()
	arrows.name = "ConveyorArrows"
	for tile: Node2D in _connected_tiles.values():
		if tile is Conveyor:
			arrows.conveyors.append(tile)
	add_child(arrows)
	move_child(_splatter, -1)
	move_child(_effects, -1)

	Log.info(LOG_TAG, "Built %dx%d arena, %d custom spawns" % [width, height, _spawn_overrides.size()])


## Registers a player with the arena for collision queries.
func register_player(player: Player) -> void:
	if player not in players:
		players.append(player)
		player.died.connect(_drop_powerups_of)
		player.body_lost.connect(_on_body_lost)


## Host: the clone power-up - another body of `source`'s player, on a
## random free tile next to them, on the same controls: as they are now
## (power-ups, look), but with no items, curses or blessings of its own.
## No more than GameSettings.clone_max at once; with no room next to them,
## none. Returns it (or null).
func clone_player(source: Player) -> Player:
	var original := source.root()
	if original.clones_in_round().size() >= maxi(GameSettings.clone_max, 1):
		return null
	var cells: Array[Vector2i] = []
	for offset: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT,
			Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var cell := source.grid_pos + offset
		if _is_free_floor(cell) and not _has_player_at(cell) and get_teleporter_id(cell) < 0 \
				and not is_launcher(cell) and not is_player_launcher(cell) and not is_in_bomb_reach(cell):
			cells.append(cell)
	if cells.is_empty():
		Log.info(LOG_TAG, "No room next to Player %d for a clone" % source.get_player_id())
		return null
	var cell := cells[rng.randi_range(0, cells.size() - 1)]
	var id := original.player_id * 100 + original.clones.size() + 1
	var body := _add_clone(source, cell, id)
	report("clone", { "source": source.get_player_id(), "cell": cell, "id": id })
	return body


func _add_clone(source: Player, cell: Vector2i, id: int) -> Player:
	var original := source.root()
	var body: Player = load("res://game/player/player.tscn").instantiate()
	body.player_id = id
	body.clone_of = original
	body.device = original.device
	body.peer = original.peer
	body.session = original.session
	body.replicated = original.replicated
	body.custom_name = original.custom_name
	body.name = "%sClone%d" % [original.name, original.clones.size() + 1]
	body.arena = self
	original.clones.append(body)
	source.get_parent().add_child(body)
	body.spawn_at(cell)
	body.set_model(original.model)
	body.set_color(original.player_color)
	body.set_outfit(original.outfit)
	tree_exiting.connect(func() -> void:  # (gone with the arena it plays in)
		if is_instance_valid(body) and not body.is_queued_for_deletion():
			body.process_mode = Node.PROCESS_MODE_DISABLED
			body.queue_free())
	body.apply_starting_stats()
	for stat: String in ["max_bombs", "bomb_range", "has_kick", "has_throw", "has_radar", "speed_bonus",
			"has_pierce", "has_superbomb", "has_max_fire", "facing_direction"]:
		body.set(stat, source.get(stat))
	body.controls_enabled = source.controls_enabled
	if GameSettings.clone_shared_pickups:  # (sharing everything: their items too)
		for item in source.items.all_items():
			body.items.take(item)
	body.bomb_placed.connect(func(at: Vector2i) -> void:
		var bomb := place_player_bomb(body, at)
		if bomb and not body.has_blessing(Player.BlessingType.FRENZY):
			body.increment_bomb_count())
	register_player(body)
	var flash := TeleportFlash.new()
	flash.setup(Vector2.ZERO, original.player_color.lightened(0.3), true)
	body.add_child(flash)
	Audio.play(&"clone_pop")
	Log.info(LOG_TAG, "Player %d cloned at %s" % [original.get_player_id(), cell])
	clone_added.emit(body)
	return body


## Size of the arena in pixels.
func get_pixel_size() -> Vector2:
	return Grid.grid_size_to_world(width, height)


## Default spawn cells for an arena of the given size, in player order:
## the four corners, then the middle of each edge (for players 5-8).
static func default_spawn_cells(w: int, h: int, count: int = 8) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [
		Vector2i(1, 1),          # Top-left (Player 1)
		Vector2i(w - 2, h - 2),  # Bottom-right (Player 2)
		Vector2i(w - 2, 1),      # Top-right (Player 3)
		Vector2i(1, h - 2),      # Bottom-left (Player 4)
		Vector2i(w >> 1, 1),     # Top middle (Player 5)
		Vector2i(w >> 1, h - 2), # Bottom middle (Player 6)
		Vector2i(1, h >> 1),     # Left middle (Player 7)
		Vector2i(w - 2, h >> 1), # Right middle (Player 8)
	]
	return cells.slice(0, clampi(count, 0, cells.size()))


## Spawn cells for `count` players, all different: spawn points 1 to
## `count` - the level's spawn tile for each where it has one, otherwise the
## default spawn cell; if that cell is blocked (or already given), the
## nearest free cell. (Which player gets which is up to the Game - see
## Game.shuffled_spawns.)
func get_spawn_cells(count: int) -> Array[Vector2i]:
	var defaults := default_spawn_cells(width, height)
	var cells: Array[Vector2i] = []
	for i in count:
		var cell: Vector2i = _spawn_overrides.get(i, defaults[i % defaults.size()])
		if cell in cells or not _is_free_spawn(cell, i):
			cell = _nearest_free_spawn(cell, cells)
		cells.append(cell)
	return cells


## Spawn cell of a single player (see get_spawn_cells).
## @param player_index Zero-based index of the player (0-7)
func get_player_spawn_cell(player_index: int) -> Vector2i:
	return get_spawn_cells(player_index + 1)[player_index]


## A level's own spawn tile is always fine; other cells must be walkable
## and safe (no hole, no bomb).
func _is_free_spawn(cell: Vector2i, player_index: int) -> bool:
	if _spawn_overrides.get(player_index) == cell:
		return true
	return is_tile_walkable(cell) and not is_hole(cell)


## Closest free spawn cell to `from` (by steps on the grid) that isn't taken.
func _nearest_free_spawn(from: Vector2i, taken: Array[Vector2i]) -> Vector2i:
	var visited := { from: true }
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell not in taken and is_tile_walkable(cell) and not is_hole(cell):
			return cell
		for direction: Vector2i in Grid.DIRECTIONS:
			var next := cell + direction
			if is_in_bounds(next) and not visited.has(next):
				visited[next] = true
				queue.append(next)
	return from


## World position (tile center) of a player's spawn point.
func get_player_spawn_position(player_index: int) -> Vector2:
	return Grid.grid_to_world(get_player_spawn_cell(player_index))


# =============================================================================
# PUBLIC API - QUERIES
# =============================================================================

func is_in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.y >= 0 and pos.y < height


## Returns the cell type at pos, or HARD_BLOCK if out of bounds.
func get_cell_type(pos: Vector2i) -> CellType:
	if not is_in_bounds(pos):
		return CellType.HARD_BLOCK
	return grid[pos.x][pos.y] as CellType


## True if a player can walk onto the tile (empty, powerup, hole, ice or conveyor).
func is_tile_walkable(pos: Vector2i) -> bool:
	if not is_in_bounds(pos):
		return false
	var cell: int = grid[pos.x][pos.y]
	return cell == CellType.EMPTY or cell == CellType.POWERUP \
		or cell == CellType.HOLE or cell == CellType.ICE \
		or _is_conveyor(cell)


## Direction a conveyor at pos pushes, or Vector2i.ZERO if there is none.
func get_conveyor_direction(pos: Vector2i) -> Vector2i:
	return _conveyor_directions.get(pos, Vector2i.ZERO)


## The side the conveyor at `pos` is fed from: opposite its direction for a
## straight belt, a perpendicular side where it curves (see Conveyor).
func get_conveyor_entry(pos: Vector2i) -> Vector2i:
	return _conveyor_entries.get(pos, -get_conveyor_direction(pos))


## True if the conveyor at `pos` curves round.
func is_conveyor_curve(pos: Vector2i) -> bool:
	var direction := get_conveyor_direction(pos)
	return direction != Vector2i.ZERO and Conveyor.is_curve_path(direction, get_conveyor_entry(pos))


## Which way the conveyor under `point` (arena coordinates) carries things -
## round the bend on a curve - as a unit vector; ZERO if not on a conveyor.
func get_conveyor_flow(point: Vector2) -> Vector2:
	var cell := Grid.world_to_grid(point)
	var direction := get_conveyor_direction(cell)
	if direction == Vector2i.ZERO or is_switched_off(cell):
		return Vector2.ZERO
	return Conveyor.flow_at(point - Grid.grid_to_world_corner(cell), direction, get_conveyor_entry(cell))


## Where something lying at `point` ends up after the conveyor under it
## carries it `distance` pixels (following curves). Unchanged if not on a
## conveyor. Meant for small steps (a frame's worth).
func move_along_conveyor(point: Vector2, distance: float) -> Vector2:
	var cell := Grid.world_to_grid(point)
	var direction := get_conveyor_direction(cell)
	if direction == Vector2i.ZERO:
		return point
	var corner := Grid.grid_to_world_corner(cell)
	return corner + Conveyor.advance(point - corner, distance, direction, get_conveyor_entry(cell))


func is_ice(pos: Vector2i) -> bool:
	return _ice_positions.has(pos)


func is_hole(pos: Vector2i) -> bool:
	return _hole_positions.has(pos)


## Direction an arrow tile at pos kicks bombs, or ZERO if there's none.
func get_arrow_direction(pos: Vector2i) -> Vector2i:
	return _arrow_directions.get(pos, Vector2i.ZERO)


func is_sticky(pos: Vector2i) -> bool:
	return _sticky_positions.has(pos)


## True if a tile in the cell has the LevelData.TileFlag.
func cell_has_flag(pos: Vector2i, flag: LevelData.TileFlag) -> bool:
	return int(_cell_flags.get(pos, 0)) & flag != 0


func is_warp(pos: Vector2i) -> bool:
	return _warp_positions.has(pos)


func is_launcher(pos: Vector2i) -> bool:
	return _launchers.has(pos)


## A player launch pad (LevelData.Tile.PLAYER_LAUNCHER) is at `pos`.
func is_player_launcher(pos: Vector2i) -> bool:
	return _player_launchers.has(pos)


## The mist over pos (LevelData.Tile.SPEED_MIST / POISON_MIST), or EMPTY.
func get_mist(pos: Vector2i) -> int:
	return _mists.get(pos, LevelData.Tile.EMPTY)


## The id of the teleporter pad at pos, or -1 if there's none.
func get_teleporter_id(pos: Vector2i) -> int:
	var pad: Teleporter = _teleporters.get(pos)
	return pad.pad_id if pad else -1


## The teleporter pad at `pos` a bomb goes through (-1: none) - a player's
## portal only with GameSettings.item_portals_carry_bombs.
func bomb_teleporter_id(pos: Vector2i) -> int:
	if _teleporters.get(pos) is PortalPad and not GameSettings.item_portals_carry_bombs:
		return -1
	return get_teleporter_id(pos)


const NO_EXIT := Vector2i(-1, -1)


## Where something that just came into `cell` from `came_from` (moving
## `direction`) comes out, or NO_EXIT if it stays put:
## - a warp field: where a straight line in its direction leaves the field
##   (only when it came in from outside the field),
## - a teleporter pad: on another pad with the same id - picked at random
##   from those with room, when there are more than two,
## - either way, only if there's room there (`for_bomb`: room for a bomb to
##   slide in; otherwise for a player: no bomb, wall or crate) - except that
##   a bomb goes through a pad whatever lies on the other one: other bombs,
##   players (it can end up under another bomb, see _put_bomb).
func passage_exit(cell: Vector2i, came_from: Vector2i, direction: Vector2i, for_bomb: bool) -> Vector2i:
	if is_warp(cell) and not is_warp(came_from) and direction != Vector2i.ZERO:
		var exit := cell
		while is_warp(exit):
			exit += direction
		return exit if exit != cell and _has_room(exit, for_bomb) else NO_EXIT
	if (bomb_teleporter_id(cell) if for_bomb else get_teleporter_id(cell)) >= 0 and not is_switched_off(cell):
		var exits := teleporter_exits(cell).filter(func(pad: Vector2i) -> bool:
			return _is_open_pad(pad) if for_bomb else _has_room(pad, false))
		if not exits.is_empty():
			return exits[rng.randi_range(0, exits.size() - 1)]
	return NO_EXIT


## A teleporter pad a bomb can come out on: not under a wall or crate.
func _is_open_pad(cell: Vector2i) -> bool:
	var cell_type := get_cell_type(cell)
	return cell_type != CellType.HARD_BLOCK and cell_type != CellType.SOFT_BLOCK


func _has_room(cell: Vector2i, for_bomb: bool) -> bool:
	return can_bomb_move_to(cell) if for_bomb else is_tile_walkable(cell) and not has_bomb_at(cell)


## Through a warp field: this many bounces off its blocked edges are clean
## reflections; after that each one is knocked off by a growing random angle
## (up to WARP_MAX_SPREAD), so nothing bounces around the same loop forever.
const WARP_CLEAN_BOUNCES := 5
const WARP_SPREAD_STEP := deg_to_rad(15.0)
const WARP_MAX_SPREAD := deg_to_rad(75.0)
## Gives up after this many bounces (a field with no way out at all).
const WARP_MAX_BOUNCES := 40


## Free movement through a warp field: see warp_path. Returns just the point
## where it comes out, or Vector2.INF if there's no way out.
func warp_exit_point(start: Vector2, direction: Vector2, clearance: float) -> Vector2:
	var path := warp_path(start, direction, clearance)
	return path[path.size() - 1] if not path.is_empty() else Vector2.INF


## Free movement through a warp field: follows a line from `start` (a point
## in the field, arena pixels) in `direction` - at any angle - to where it
## leaves the field onto open floor. Where the line would leave onto a wall,
## crate, bomb or the arena's edge it bounces off instead, like light inside
## glass (see WARP_CLEAN_BOUNCES). Returns the way it went: `start`, each
## bounce, and last the point just past the field's edge (by `clearance`, so
## a hitbox of that radius is out). Empty if it found no way out.
func warp_path(start: Vector2, direction: Vector2, clearance: float) -> PackedVector2Array:
	const STEP := 2.0
	var dir := direction.normalized()
	if dir == Vector2.ZERO:
		return PackedVector2Array()
	var path := PackedVector2Array([start])
	# Its own stream, seeded by the way in: the same everywhere (online too),
	# and it never changes what the round's rng decides.
	var bounce_rng := RandomNumberGenerator.new()
	bounce_rng.seed = hash([start, dir])
	var bounces := 0
	var point := start
	var limit := ceili(Vector2(width, height).length() * Grid.TILE_SIZE / STEP)
	var steps := 0
	while steps < limit:
		steps += 1
		var next := point + dir * STEP
		var cell := Grid.world_to_grid(next)
		if is_warp(cell):
			point = next
			continue
		if not _warp_blocked(cell):
			# Out: step a little further so the body is out too (staying in this cell).
			var corner := Grid.grid_to_world_corner(cell)
			var inside := Rect2(corner, Vector2.ONE * Grid.TILE_SIZE).grow(-1.0)
			var out := next + dir * clearance
			path.append(Vector2(clampf(out.x, inside.position.x, inside.end.x), clampf(out.y, inside.position.y, inside.end.y)))
			return path
		bounces += 1
		if bounces > WARP_MAX_BOUNCES:
			return PackedVector2Array()
		var normal := _warp_bounce_normal(Grid.world_to_grid(point), cell)
		dir = dir.bounce(normal)
		if bounces > WARP_CLEAN_BOUNCES:
			var spread := minf(WARP_SPREAD_STEP * (bounces - WARP_CLEAN_BOUNCES), WARP_MAX_SPREAD)
			dir = dir.rotated(bounce_rng.randf_range(-spread, spread))
			if dir.dot(normal) < 0.0:
				dir = dir.bounce(normal)  # knocked back into the wall: off it again
		path.append(point)
		steps = 0  # each leg gets the full length
	return PackedVector2Array()


## A warp ray can't leave the field onto this cell (it bounces off it).
func _warp_blocked(cell: Vector2i) -> bool:
	return not is_in_bounds(cell) or not is_tile_walkable(cell) or has_bomb_at(cell)


## The normal of the edge a warp ray in `from` hits going into the blocked
## cell `into`: a side, or - across a corner - the side that's really in the
## way (both when it's the corner itself).
func _warp_bounce_normal(from: Vector2i, into: Vector2i) -> Vector2:
	var diff := into - from
	if diff.x != 0 and diff.y != 0:
		var x_side_open := not _warp_blocked(from + Vector2i(diff.x, 0)) or is_warp(from + Vector2i(diff.x, 0))
		var y_side_open := not _warp_blocked(from + Vector2i(0, diff.y)) or is_warp(from + Vector2i(0, diff.y))
		if x_side_open and not y_side_open:
			diff.x = 0
		elif y_side_open and not x_side_open:
			diff.y = 0
	return -Vector2(diff).normalized()


## The pads a teleporter at `cell` can send you to: every other pad with
## its id (in reading order).
func teleporter_exits(cell: Vector2i) -> Array[Vector2i]:
	var id := get_teleporter_id(cell)
	var pads: Array[Vector2i] = []
	for pad: Vector2i in _teleporters:
		if pad != cell and get_teleporter_id(pad) == id and not is_switched_off(pad):
			pads.append(pad)
	pads.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return pads


## Shows something going through, from `from` to `to` (arena pixels: where
## it went in and came out): a flash where it left, and one on the
## `traveller` (player or bomb) as it arrives - moving with it. Through a
## warp field also the field rippling and a bolt of lightning along the way
## through (WarpTrail) - through each of `bounces` (arena pixels) on the way,
## if it bounced around the field. Tells clients too.
func show_teleport(from: Vector2, to: Vector2, traveller: Node2D = null,
		bounces := PackedVector2Array()) -> void:
	var pad: Teleporter = _teleporters.get(Grid.world_to_grid(from))
	var color := pad.color if pad else WarpTile.GLOW.lightened(0.25)
	var leaving := TeleportFlash.new()
	leaving.setup(from, color, false)
	add_child(leaving)
	var arriving := TeleportFlash.new()
	if is_instance_valid(traveller):
		arriving.setup(Vector2.ZERO, color, true)
		traveller.add_child(arriving)
	else:
		arriving.setup(to, color, true)
		add_child(arriving)
	if not pad:
		var trail := WarpTrail.new()
		trail.setup(from, to, color, bounces)
		add_child(trail)
	Audio.play(&"teleport")
	report("teleport", { "from": from, "to": to, "bounces": bounces,
		"player": traveller.get_player_id() if traveller is Player else 0,
		"bomb": (traveller as Bomb).net_id if traveller is Bomb else 0 })


func has_bomb_at(pos: Vector2i) -> bool:
	return bombs.has(pos)


## True if pos is empty, ice or conveyor - or has a pickup lying on it
## (the bomb lies on top) - and has no bomb.
func can_place_bomb(pos: Vector2i) -> bool:
	if not is_in_bounds(pos) or bombs.has(pos):
		return false
	var cell: int = grid[pos.x][pos.y]
	return cell == CellType.EMPTY or cell == CellType.POWERUP or cell == CellType.ICE or _is_conveyor(cell)


## True if a kicked bomb can slide into pos. Bombs pass over empty tiles,
## power-ups, ice, holes and conveyors, but not blocks, bombs or players
## (players too, with GameSettings.kick_through_players).
func can_bomb_move_to(pos: Vector2i) -> bool:
	if not is_in_bounds(pos):
		return false

	var cell: int = grid[pos.x][pos.y]
	if cell != CellType.EMPTY and cell != CellType.POWERUP \
			and cell != CellType.ICE and cell != CellType.HOLE \
			and not _is_conveyor(cell):
		return false

	return GameSettings.kick_through_players or not _has_player_at(pos)


# =============================================================================
# PUBLIC API - BOMBS & POWERUPS
# =============================================================================

## A player's new bomb on `pos`, with their fire range (with max fire: the
## whole arena's, or GameSettings.blessing_max_fire_range more) and their
## blessings' fire (piercing, lucky, super). Returns it, or null if the
## cell is blocked.
func place_player_bomb(player: Player, pos: Vector2i) -> Bomb:
	var explosion_range := player.get_bomb_range()
	if player.has_blessing(Player.BlessingType.MAX_FIRE):
		explosion_range = maxi(width, height) if GameSettings.blessing_max_fire_range <= 0 \
			else explosion_range + GameSettings.blessing_max_fire_range
	if player.has_max_fire_power():
		explosion_range = maxi(explosion_range, maxi(width, height))
	var bomb := place_bomb(pos, explosion_range, player.player_color, -1.0, &"bomb_place", player.get_player_id(),
		player.fire_is_super())
	if bomb:
		bomb.pierce = player.fire_pierces()
		bomb.lucky = player.has_blessing(Player.BlessingType.LUCKY)
		bomb.big = player.has_blessing(Player.BlessingType.MAX_FIRE) or player.has_max_fire_power()
	return bomb


## Places a new bomb (fuse: seconds, -1 = the players' setting; owner: the
## player_id of who placed it, 0 = nobody; super_bomb: see Bomb.super_bomb).
## Returns it, or null if the cell is blocked.
func place_bomb(pos: Vector2i, explosion_range: int, color: Color = DEFAULT_BOMB_COLOR,
		fuse := -1.0, sound := &"bomb_place", owner := 0, super_bomb := false, remote := false,
		void_bomb := false) -> Bomb:
	if not can_place_bomb(pos):
		Log.warn(LOG_TAG, "Cannot place bomb at %s - position blocked" % pos)
		return null

	var bomb: Bomb = BombScene.instantiate()
	if fuse > 0.0:
		bomb.fuse_time = fuse
	bomb.setup(pos, explosion_range)
	bomb.set_color(color)
	bomb.owner_id = owner
	bomb.super_bomb = super_bomb
	bomb.remote = remote
	bomb.void_bomb = void_bomb
	bomb.net_id = _next_bomb_id
	_next_bomb_id += 1
	bomb.exploded.connect(_on_bomb_exploded.bind(bomb))
	add_child(bomb)
	bombs[pos] = bomb
	grid[pos.x][pos.y] = CellType.BOMB
	Audio.play(sound)
	report("bomb", { "id": bomb.net_id, "cell": pos, "range": explosion_range, "color": color,
		"fuse": bomb.fuse_time, "owner": owner, "super": super_bomb, "remote": remote,
		"void": void_bomb })
	Log.info(LOG_TAG, "Bomb placed at %s (range: %d)" % [pos, explosion_range])
	return bomb


# =============================================================================
# PUBLIC API - SUDDEN DEATH (see SuddenDeath)
# =============================================================================

## Somewhere a bomb or missile can fall: open floor (ice and belts too,
## pickups, and where a player stands) - not blocks, holes, bombs or tiles
## nothing is aimed at (TileFlag.NO_DROP_TARGET: warp fields).
func is_sky_target(pos: Vector2i) -> bool:
	return can_place_bomb(pos) and not cell_has_flag(pos, LevelData.TileFlag.NO_DROP_TARGET)


## Host: a bomb from the sky lands. It lies there with its own fuse - or, if
## a bomb is in the way (placed or kicked there since the crosshair showed
## up), it goes off on impact and sets that one off too.
func land_sky_bomb(pos: Vector2i, fuse: float, explosion_range: int) -> void:
	if not is_in_bounds(pos) or is_hole(pos):
		return
	if not can_place_bomb(pos) or get_flying_bomb_at(pos):
		explode_at(pos, explosion_range)
		return
	place_bomb(pos, explosion_range, SKY_BOMB_COLOR, fuse, &"bomb_land")


## A void bomb goes off (bomb_id: its net id, for clients): no fire - the
## tiles round `center` (3 x 3 by default - GameSettings.item_void_bomb_size)
## are dragged into the void (all but the
## arena's outer wall - see make_void: anyone on them has a moment to step
## off), with a vortex collapsing in on itself.
func void_blast(center: Vector2i, bomb_id := 0) -> void:
	Audio.play(&"void_bomb")
	var size := GameSettings.item_void_bomb_size
	report("void_blast", { "id": bomb_id, "center": center })
	var blast := VoidBlast.new()
	blast.setup(Grid.grid_to_world(center), size)
	add_child(blast)
	if not authority:
		return
	for x in range(center.x - size, center.x + size + 1):
		for y in range(center.y - size, center.y + size + 1):
			if can_become_void(Vector2i(x, y)):
				make_void(Vector2i(x, y))


## Host: a blast with no bomb behind it (a missile) - spreads like a bomb's,
## and sets off any bomb it reaches.
func explode_at(pos: Vector2i, explosion_range: int) -> void:
	Audio.play_explosion()
	report("explosion", { "id": 0, "center": pos, "range": explosion_range })
	_create_explosion(pos, explosion_range)


## Can fall away into the void: anything but the outer wall and holes - a
## bridge too, even while it's gone (then it's void for good).
func can_become_void(pos: Vector2i) -> bool:
	return pos.x > 0 and pos.y > 0 and pos.x < width - 1 and pos.y < height - 1 \
		and (not is_hole(pos) or _bridges.has(pos))


## The tile at `pos` falls away into the void (the arena's outer wall
## stays). Blocks, ice, belts and mist go; a power-up is lost; on the host a bomb
## there drops in, and a player standing there has a moment to step off
## before they fall (GameSettings.void_escape_time - see Player.escape_void).
func make_void(pos: Vector2i) -> void:
	if _bridges.has(pos) and is_hole(pos):
		_remove_tile_nodes(pos)  # a bridge that's gone now: gone for good
		_place_hole(pos)
		_connect_tiles()
		return
	if not is_in_bounds(pos) or is_hole(pos):
		return
	var was := get_cell_type(pos)
	_remove_tile_nodes(pos)
	if powerups.has(pos):
		var powerup: Powerup = powerups[pos]
		powerups.erase(pos)
		if is_instance_valid(powerup):
			powerup.queue_free()
	_splatter.clear_cell(pos)
	_place_hole(pos)
	_connect_tiles()
	var crumble := CrumbleEffect.new()
	crumble.setup(pos, was)
	add_child(crumble)
	Audio.play(&"void_crumble")
	report("void", { "cell": pos })
	if not authority:
		return
	for bomb in bombs_at(pos):
		_take_bomb(pos, bomb)
		_drop_bomb_into_hole(bomb, pos)
	for player in players:
		if is_instance_valid(player) and player.is_alive and player.grid_pos == pos:
			player.escape_void(pos)


## Takes away whatever tiles are at `pos` (blocks, ice, belts, mist), leaving
## floor - but a crate, with keep_crate.
func _remove_tile_nodes(pos: Vector2i, keep_crate := false) -> void:
	if not keep_crate:
		_lucky_blocks.erase(pos)
	if _soft_blocks.has(pos) and not keep_crate:
		var block: SoftBlock = _soft_blocks[pos]
		_soft_blocks.erase(pos)
		if is_instance_valid(block):
			block.queue_free()
	if _connected_tiles.has(pos):
		var tile: Node2D = _connected_tiles[pos]
		_connected_tiles.erase(pos)
		if tile is Conveyor:
			var arrows := get_node_or_null("ConveyorArrows") as ConveyorArrows
			if arrows:
				arrows.conveyors.erase(tile)
		tile.queue_free()
	_conveyor_directions.erase(pos)
	_conveyor_entries.erase(pos)
	_ice_positions.erase(pos)
	_arrow_directions.erase(pos)
	_sticky_positions.erase(pos)
	_warp_positions.erase(pos)
	if _teleporters.get(pos) is PortalPad:
		(_teleporters[pos] as Node).queue_free()  # (a player's: not among the floor tiles)
	_teleporters.erase(pos)
	_launchers.erase(pos)
	_player_launchers.erase(pos)
	_launcher_ids.erase(pos)
	_cell_flags.erase(pos)
	_buttons.erase(pos)
	_wired.erase(pos)
	_switched_off.erase(pos)
	if _vents.has(pos):
		_remove_vent(pos)
	if _gates.has(pos):
		var gate: GateTile = _gates[pos]["node"]
		_gates.erase(pos)
		if is_instance_valid(gate):
			gate.queue_free()
	if _spawners.has(pos):
		var spawner: BombSpawnerTile = _spawners[pos]["node"]
		_spawners.erase(pos)
		if is_instance_valid(spawner):
			spawner.queue_free()
	if _bridges.has(pos):
		var bridge: BridgeTile = _bridges[pos]["node"]
		if _bridges[pos]["kind"] == LevelData.Tile.BRITTLE_BRIDGE:
			_bridge_ruins[pos] = _bridges[pos]["style"]
		_bridges.erase(pos)
		_hole_positions.erase(pos)
		if is_instance_valid(bridge):
			bridge.queue_free()
		_link_bridges()
	_mists.erase(pos)
	if _mist_nodes.has(pos):
		(_mist_nodes[pos] as Node).queue_free()
		_mist_nodes.erase(pos)
	var corner := Grid.grid_to_world_corner(pos)
	for child in get_children():
		if child.scene_file_path == HardBlockScene.resource_path and (child as Node2D).position == corner:
			child.queue_free()
	grid[pos.x][pos.y] = CellType.EMPTY


## Sends the bomb at pos sliding in direction (kick power-up) - at most
## `max_tiles` (0: until something stops it).
func kick_bomb(pos: Vector2i, direction: Vector2i, max_tiles := 0) -> void:
	if not bombs.has(pos):
		Log.warn(LOG_TAG, "No bomb to kick at %s" % pos)
		return

	var bomb: Bomb = bombs[pos]
	_track_bomb_movement(bomb)
	Audio.play(&"bomb_kick")
	bomb.start_moving(direction, self, max_tiles)
	Log.info(LOG_TAG, "Bomb at %s kicked in direction %s" % [pos, direction])


## Sends the bomb at pos flying in direction (throw power-up) -
## GameSettings.bomb_throw_distance tiles, or `tiles` if given. While airborne
## the bomb is removed from the grid; it is re-registered in on_bomb_landed().
func throw_bomb(pos: Vector2i, direction: Vector2i, tiles := 0) -> void:
	if not bombs.has(pos):
		Log.warn(LOG_TAG, "No bomb to throw at %s" % pos)
		return

	var bomb: Bomb = bombs[pos]
	_take_bomb(pos, bomb)

	_track_bomb_movement(bomb)
	Audio.play(&"bomb_throw")
	bomb.start_flying(direction, self, tiles)
	Log.info(LOG_TAG, "Bomb at %s thrown in direction %s" % [pos, direction])


## Hits back the bomb flying over pos, sending it bomb_throw_distance tiles in
## direction from there. Returns false if no bomb is airborne over pos.
func deflect_bomb(pos: Vector2i, direction: Vector2i) -> bool:
	var bomb := get_flying_bomb_at(pos)
	if not bomb or not bomb.deflect(direction):
		return false
	Audio.play(&"bomb_deflect")
	Log.info(LOG_TAG, "Bomb deflected at %s in direction %s" % [pos, direction])
	return true


## The airborne bomb currently over pos, or null. Airborne bombs aren't in
## `bombs`, so this looks through the arena's children.
func get_flying_bomb_at(pos: Vector2i) -> Bomb:
	for child in get_children():
		if child is Bomb and child.is_flying and not child.is_lobbed and child.grid_pos == pos \
				and not child.is_queued_for_deletion():
			return child
	return null


# =============================================================================
# PUBLIC API - LAUNCHERS
# =============================================================================

## Where the launcher at `from` may shoot a bomb: any tile players walk on
## and can put a bomb on - floor, ice, goo, belts, arrows, teleporter pads,
## other launchers, pickups (it lands on top) - but not holes, blocks, bombs
## or tiles nothing is aimed at (TileFlag.NO_DROP_TARGET: warp fields), nor
## where another lobbed bomb is coming down. A launcher with a landing zone
## (LevelData.launch_zones, by its id) shoots only into it.
func launch_targets(from: Vector2i) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	var zone: Array = _launch_zones.get(_launcher_ids.get(from, -1), [])
	if zone.is_empty():
		for x in width:
			for y in height:
				zone.append(Vector2i(x, y))
	for cell: Vector2i in zone:
		if cell != from and is_lob_target(cell) and not _lob_landings.has(cell):
			targets.append(cell)
	return targets


## The id of the launcher at `pos` (-1: none there).
func get_launcher_id(pos: Vector2i) -> int:
	return _launcher_ids.get(pos, -1)


## Somewhere a bomb shot from a launcher can come down: a tile players walk
## on and can put a bomb on - floor, ice, goo, belts, arrows, teleporter
## pads, launchers, a pickup lying there - with no bomb on it, and not one
## nothing is aimed at (TileFlag.NO_DROP_TARGET: warp fields). Pickups
## land by can_pickup_land.
func is_lob_target(cell: Vector2i) -> bool:
	return can_place_bomb(cell) and not cell_has_flag(cell, LevelData.TileFlag.NO_DROP_TARGET)


## Host: a bomb dropped into the launcher at `pos` - off the grid, and shot
## up in a high lob onto a random tile (its fuse keeps ticking). With
## nowhere to shoot it, it stays in the launcher (lying on it - tried again
## while it's there, see _process_special_floors).
func launch_bomb(bomb: Bomb, pos: Vector2i) -> void:
	var targets := launch_targets(pos)
	if targets.is_empty():
		return
	var target := targets[rng.randi_range(0, targets.size() - 1)]
	_reserve_lob_landing(target, bomb)
	_take_bomb(pos, bomb)
	_track_bomb_movement(bomb)
	show_launch(pos)
	bomb.lob_to(target, self)


## Host: the bomb at `pos` shot up in a high lob (as from a launcher), over
## everything, onto the farthest tile in `direction` within `max_tiles` it
## can come down on (see is_lob_target). Returns false (and it stays) if
## there's none.
func lob_bomb_away(pos: Vector2i, direction: Vector2i, max_tiles: int) -> bool:
	if not bombs.has(pos) or direction == Vector2i.ZERO:
		return false
	for distance in range(max_tiles, 0, -1):
		var target := pos + direction * distance
		if is_in_bounds(target) and is_lob_target(target) and not _lob_landings.has(target):
			var bomb: Bomb = bombs[pos]
			_reserve_lob_landing(target, bomb)
			_take_bomb(pos, bomb)
			_track_bomb_movement(bomb)
			Audio.play(&"bomb_throw")
			bomb.lob_to(target, self)
			return true
	return false


## `cell` is where `bomb` comes down: kept for it till it lands (or is gone).
func _reserve_lob_landing(cell: Vector2i, bomb: Bomb) -> void:
	_release_lob_landing(bomb)
	_lob_landings[cell] = bomb
	if not bomb.tree_exiting.is_connected(_release_lob_landing.bind(bomb)):
		bomb.tree_exiting.connect(_release_lob_landing.bind(bomb))


func _release_lob_landing(bomb: Bomb) -> void:
	var cell: Variant = _lob_landings.find_key(bomb)
	if cell != null:
		_lob_landings.erase(cell)


## The launcher at `pos` fires (and clients see it too).
func show_launch(pos: Vector2i) -> void:
	var launcher: LauncherTile = _launchers.get(pos)
	if is_instance_valid(launcher):
		launcher.fire()
	Audio.play(&"bomb_launch")
	report("launch", { "cell": pos })


## Host: a launched bomb comes down on `cell` (up there nothing sets it
## off - see Bomb.trigger_explosion). First come the tiles that take it on,
## even if fire is burning on them:
## - another launcher: in it goes, and up again (with nowhere to shoot it,
##   it lies in it, as on any tile),
## - a teleporter pad: it's sent on to its twin at once (whatever lies
##   there) - and can go off over there.
## Otherwise it lies there - on a pickup lying there, under a bomb that got
## there meanwhile, if one did (both keep ticking, see _put_bomb). In fire,
## or with its fuse run out in the air, it goes off on impact (its fire
## catches the pickup under it, as fire does - see Powerup.when_blasted).
func on_bomb_lob_landed(bomb: Bomb, cell: Vector2i) -> void:
	_release_lob_landing(bomb)
	Audio.play(&"bomb_land")
	if is_hole(cell):
		_drop_bomb_into_hole(bomb, cell)
		return
	if is_launcher(cell) and not launch_targets(cell).is_empty():
		launch_bomb(bomb, cell)
		return
	if bomb_teleporter_id(cell) >= 0:
		var exit := passage_exit(cell, cell, Vector2i.ZERO, true)
		if exit != NO_EXIT:
			# (moved: _on_bomb_moved puts it on the grid over there)
			bomb.teleport_to(exit, self, bomb.position, Grid.grid_to_world(exit))
			if is_burning(exit) or bomb.explodes_on_landing():
				bomb.trigger_explosion()
			return
	if not is_tile_walkable(cell) and not has_bomb_at(cell):
		bomb.trigger_explosion()  # (never expected: nothing walls a tile in meanwhile)
		return
	_put_bomb(cell, bomb)
	# Came down in fire: the blast was already touching it in the air (when
	# it couldn't go off), so it goes off now.
	if is_burning(cell) or bomb.explodes_on_landing():
		bomb.trigger_explosion()


## Called by a thrown bomb when it lands. A bomb landing in a hole is destroyed.
func on_bomb_landed(pos: Vector2i, bomb: Bomb) -> void:
	if is_hole(pos):
		Log.info(LOG_TAG, "Bomb fell into hole at %s" % pos)
		_drop_bomb_into_hole(bomb, pos)
		return

	_put_bomb(pos, bomb)
	Audio.play(&"bomb_land")


## Spawns a specific power-up type at pos.
func spawn_powerup(pos: Vector2i, type: Powerup.Type) -> Powerup:
	var powerup := _add_powerup(pos, type)
	report("powerup", { "cell": pos, "type": type })
	Log.info(LOG_TAG, "Spawned %s power-up at %s" % [powerup.get_type_name(), pos])
	return powerup


## A power-up lying at pos - without telling clients (a level's placed
## power-ups: every machine builds them from the level).
func _add_powerup(pos: Vector2i, type: Powerup.Type) -> Powerup:
	var powerup: Powerup = PowerupScene.instantiate()
	powerup.setup(pos, type)
	_watch_powerup(powerup)
	add_child(powerup)
	_put_powerup(pos, powerup)
	return powerup


## Follows a power-up wherever it lies (it can be knocked away and land
## somewhere else - see knock_powerup).
func _watch_powerup(powerup: Powerup) -> void:
	powerup.collected.connect(func() -> void: _on_powerup_removed(powerup.grid_pos))
	powerup.destroyed.connect(func() -> void: _on_powerup_removed(powerup.grid_pos))
	powerup.blasted.connect(_on_powerup_blasted.bind(powerup))
	powerup.expired.connect(func() -> void:
		if authority and powerups.get(powerup.grid_pos) == powerup:
			powerup.vanish())  # (clients hear it's gone)


## A pickup lies at `pos` - under the bomb there, if there's one (the cell
## stays a bomb's until it's gone - see _take_bomb).
func _put_powerup(pos: Vector2i, powerup: Powerup) -> void:
	powerups[pos] = powerup
	if not bombs.has(pos):
		grid[pos.x][pos.y] = CellType.POWERUP


## The power-up lying at `cell`, or null. One that's gone (freed, or about
## to be) is let go of here, so nothing acts on a dead one.
func powerup_at(cell: Vector2i) -> Powerup:
	if not powerups.has(cell):
		return null
	var entry: Variant = powerups[cell]  # (untyped: it may be a freed one)
	if is_instance_valid(entry) and not (entry as Powerup).is_queued_for_deletion():
		return entry
	_lift_powerup(cell)
	return null


## Client: the copy of the host's power-up at `cell`, taken off the arena's
## books (to be sent on, pulled, or removed), or null. It may still be on
## its way down there: the host's copy lands first, and can be knocked on,
## pulled or gone before ours arrives.
func _take_shown_powerup(cell: Vector2i) -> Powerup:
	var lying := powerup_at(cell)
	if lying:
		_lift_powerup(cell)
		return lying
	var entry: Variant = _flying_powerups.get(cell)
	_flying_powerups.erase(cell)
	if not is_instance_valid(entry) or (entry as Powerup).is_queued_for_deletion():
		return null
	var flying: Powerup = entry
	for connection in flying.landed.get_connections():
		flying.landed.disconnect(connection["callable"])  # (it lands somewhere else now, or not at all)
	return flying


## Takes a power-up off the floor (it's being knocked away) - quietly: the
## knock tells clients.
func _lift_powerup(pos: Vector2i) -> void:
	powerups.erase(pos)
	if is_in_bounds(pos) and grid[pos.x][pos.y] == CellType.POWERUP:
		grid[pos.x][pos.y] = floor_cell_type(pos)


# =============================================================================
# PUBLIC API - CURSES ON THE FLOOR (see GameSettings.curse_when_cursed / _blasted)
# =============================================================================

## Host: a player is on a power-up's tile. A curse and a cursed player, or
## a blessing and a blessed one: the rules decide
## (GameSettings.curse_when_cursed, blessing_when_blessed) - leave it, knock
## it away, stack it, or replace theirs (knocking the old one away, maybe).
## A ghost picks up nothing (but with GameSettings.blessing_ghost_pickups).
## A curse a blessed player can't take (or a
## blessing a cursed one can't - GameSettings.blessed_ignore_curses,
## cursed_ignore_blessings): GameSettings.impervious_touch says what
## happens to it.
func _offer_powerup(player: Player, powerup: Powerup) -> void:
	if player.is_ghost() and not GameSettings.blessing_ghost_pickups:
		return
	if Powerup.is_item(powerup.type):
		_offer_item(player, powerup)
		return
	var curse := Powerup.is_curse(powerup.type)
	var blessing := Powerup.is_blessing(powerup.type)
	if (curse and not player.can_take_curse()) or (blessing and not player.can_take_blessing()):
		match GameSettings.impervious_touch:
			GameSettings.ImperviousTouch.KNOCK_AWAY:
				knock_powerup(powerup)
			GameSettings.ImperviousTouch.DESTROY:
				powerup.force_destroy(false)
		return
	if not (curse and player.has_active_curse()) and not (blessing and player.has_active_blessing()):
		powerup.try_collect(player)
		return
	match GameSettings.curse_when_cursed if curse else GameSettings.blessing_when_blessed:
		GameSettings.CurseWhenCursed.STACK:
			powerup.collect_curse(player, true)
		GameSettings.CurseWhenCursed.REPLACE:
			powerup.collect_curse(player, false)
			if blessing:
				Audio.play(&"powerup_burn")  # (the old one burns up)
		GameSettings.CurseWhenCursed.KNOCK_AWAY:
			knock_powerup(powerup)
		GameSettings.CurseWhenCursed.REPLACE_KNOCK_OLD:
			var old: Array = (player.curses if curse else player.blessings).keys()
			powerup.collect_curse(player, false)
			for old_type: int in old:
				throw_curse(Powerup.type_for_curse(old_type) if curse else Powerup.type_for_blessing(old_type),
					player.position)


## An item: taken if they have room for it (GameSettings.item_capacity);
## if their hands are full, the rules decide (GameSettings.item_when_holding)
## - leave it, knock it away, or take it instead of the one in use (that one
## gone, or knocked away). Not while they're using the
## one they hold (aiming it, its remote bomb is out...).
func _offer_item(player: Player, powerup: Powerup) -> void:
	if not player.items.is_full():
		powerup.try_collect(player)
		return
	if player.items.is_busy():
		return
	match GameSettings.item_when_holding:
		GameSettings.ItemWhenHolding.REPLACE:
			powerup.collect_curse(player, false)
		GameSettings.ItemWhenHolding.KNOCK_AWAY:
			knock_powerup(powerup)
		GameSettings.ItemWhenHolding.REPLACE_KNOCK_OLD:
			var old := player.items.held
			powerup.collect_curse(player, false)
			throw_curse(Powerup.type_for_item(old), player.position)


## An explosion hit a curse or blessing that isn't simply destroyed
## (GameSettings.curse_when_blasted, blessing_when_blasted): unharmed, or
## knocked away - and with nowhere to go, it burns after all (the host
## decides - clients hear about it).
func _on_powerup_blasted(powerup: Powerup) -> void:
	if not authority or not is_instance_valid(powerup):
		return
	if powerup.when_blasted() == GameSettings.CurseWhenBlasted.KNOCK_AWAY and not knock_powerup(powerup):
		powerup.force_destroy(false)


## Host: the power-up lying on the floor flies off in a high arc to a random
## tile (see powerup_landing_spots). Stays put if there's nowhere to go
## (returns false).
func knock_powerup(powerup: Powerup) -> bool:
	var target := _pick_landing_spot(powerup.grid_pos)
	if target == NO_EXIT:
		return false
	var from_cell := powerup.grid_pos
	if powerups.get(from_cell) == powerup:
		_lift_powerup(from_cell)
	report("powerup_knock", { "cell": from_cell, "from": powerup.position, "to": target, "type": powerup.type })
	_fly_powerup(powerup, target)
	return true


## Host: a curse (power-up `type`) flies off from `from` (arena pixels - a
## player knocking their old curse off, see _offer_powerup) to a random tile.
func throw_curse(type: Powerup.Type, from: Vector2) -> void:
	throw_powerup(type, from, _pick_landing_spot(Grid.world_to_grid(from)))


## Host: a new power-up flies off from `from` (arena pixels) in a high arc
## onto `target` - and lies there. NO_EXIT (nowhere for it to land): it's
## lost, burning up as it comes out.
func throw_powerup(type: Powerup.Type, from: Vector2, target: Vector2i) -> void:
	if target == NO_EXIT:
		Audio.play(&"powerup_burn")
		Log.info(LOG_TAG, "Nowhere for %s to land: lost" % Powerup.INFO[type]["name"])
		return
	report("powerup_knock", { "cell": NO_EXIT, "from": from, "to": target, "type": type })
	_fly_powerup(_new_flying_powerup(type, from), target)


## How far from where a player died their power-ups land (tiles), with
## GameSettings.DeathDrops.NEARBY - farther only if there's no room closer.
## How far from where they're let go pickups land (tiles) when nothing
## says otherwise: a magnet's that couldn't be taken, a dead player's items,
## a crate's extra ones (see _on_soft_block_destroyed).
const NEARBY_DROP_RADIUS := 2.5
const CRATE_DROP_RADIUS := 1.5


## Host: a player died (not left the round). The items they held fly off
## onto tiles nearby, with GameSettings.item_drop_on_death. Their
## power-ups, per GameSettings.death_drops: disappear with them, or a share
## (death_drop_percent, picked at random) flies off from where they died -
## onto tiles within death_drop_radius (0: anywhere in the arena).
func _drop_powerups_of(player: Player) -> void:
	if not authority or player.has_left:
		return
	var from := player.position
	if GameSettings.item_drop_on_death and player.items:
		for item: Player.ItemType in player.items.dropped:
			throw_powerup(Powerup.type_for_item(item), from, _pick_landing_spot_near(Grid.world_to_grid(from)))
	if GameSettings.death_drops == GameSettings.DeathDrops.NONE:
		return
	var collected := player.collected_powerups()
	var count := roundi(collected.size() * GameSettings.death_drop_percent / 100.0)
	for i in count:
		var type: Powerup.Type = collected.pop_at(rng.randi_range(0, collected.size() - 1))
		var target := _pick_landing_spot_near(Grid.world_to_grid(from), NO_EXIT, GameSettings.death_drop_radius)
		throw_powerup(type, from, target)
		if target == NO_EXIT:
			return  # nowhere left to land (the rest are lost too)


## Host: a body lost while another of theirs plays on (see Player.clones):
## the power-ups it had beyond the others' go to one of them, fly off, or
## are lost (GameSettings.clone_lost_powers).
func _on_body_lost(body: Player) -> void:
	if not authority or GameSettings.clone_lost_powers == GameSettings.CloneLostPowers.LOST:
		return
	var others := body.bodies().filter(func(other: Player) -> bool: return other != body and other.is_alive)
	if others.is_empty():
		return
	if GameSettings.clone_lost_powers == GameSettings.CloneLostPowers.OTHER_COPY:
		var heir: Player = others[rng.randi_range(0, others.size() - 1)]
		var handed := powers_beyond(body, [heir])
		for type in handed:
			heir.gain_powerup(type)
		if not handed.is_empty():
			Audio.play(Powerup.pickup_sound(handed[0]))
			Log.info(LOG_TAG, "Player %d's lost body handed %d power-ups on" % [body.root().get_player_id(), handed.size()])
		return
	var from := body.position
	for type in powers_beyond(body, others):
		var target := _pick_landing_spot_near(Grid.world_to_grid(from), NO_EXIT, GameSettings.death_drop_radius)
		throw_powerup(type, from, target)
		if target == NO_EXIT:
			return  # nowhere left to land


## The power-ups `body` has (Player.collected_powerups) that none of
## `others` has: each kind as many times as it has more of it than the one
## of them with the most.
static func powers_beyond(body: Player, others: Array) -> Array[Powerup.Type]:
	var most := {}
	for other: Player in others:
		var counts := {}
		for type in other.collected_powerups():
			counts[type] = counts.get(type, 0) + 1
		for type: Powerup.Type in counts:
			most[type] = maxi(most.get(type, 0), counts[type])
	var result: Array[Powerup.Type] = []
	for type in body.collected_powerups():
		if most.get(type, 0) > 0:
			most[type] -= 1
		else:
			result.append(type)
	return result


## Host: the leaky curse - power-up `type` pops out of `player` onto a free
## tile near them (not their own - within GameSettings.curse_leaky_radius).
## False if there's nowhere for it to go.
func leak_powerup(player: Player, type: Powerup.Type) -> bool:
	var target := _pick_landing_spot_near(player.grid_pos, player.grid_pos, GameSettings.curse_leaky_radius)
	if target == NO_EXIT:
		return false
	Audio.play(&"curse_leak")
	throw_powerup(type, player.position, target)
	return true


## A random free tile near `cell` (within `radius` tiles - or the nearest
## ones, if none is; radius 0: anywhere) but `except`, NO_EXIT if there's
## none at all.
func _pick_landing_spot_near(cell: Vector2i, except := NO_EXIT, radius := NEARBY_DROP_RADIUS) -> Vector2i:
	if radius <= 0.0:
		return _pick_landing_spot(except)
	var spots := powerup_landing_spots(except)
	if spots.is_empty():
		return NO_EXIT
	var near := spots.filter(func(spot: Vector2i) -> bool:
		return Vector2(spot - cell).length() <= radius)
	if near.is_empty():
		var nearest: float = spots.map(func(spot: Vector2i) -> float: return Vector2(spot - cell).length()).min()
		near = spots.filter(func(spot: Vector2i) -> bool:
			return is_equal_approx(Vector2(spot - cell).length(), nearest))
	return near[rng.randi_range(0, near.size() - 1)]


func _new_flying_powerup(type: Powerup.Type, from: Vector2) -> Powerup:
	var powerup: Powerup = PowerupScene.instantiate()
	powerup.setup(Grid.world_to_grid(from), type)
	powerup.position = from
	_watch_powerup(powerup)
	add_child(powerup)
	return powerup


func _fly_powerup(powerup: Powerup, target: Vector2i) -> void:
	_flying_powerups[target] = powerup
	powerup.landed.connect(_on_powerup_landed.bind(powerup), CONNECT_ONE_SHOT)
	powerup.fly_to(target)


## A knocked-away power-up came down. On the host, if the tile can't take
## it any more (another pickup or a block got there - see can_pickup_land;
## a bomb that did, it lies under), it's knocked on again - or, with
## nowhere left to go, lost (burning up); fallen away into the void, it's
## gone. In fire, the blast rules apply.
func _on_powerup_landed(cell: Vector2i, powerup: Powerup) -> void:
	if _flying_powerups.get(cell) == powerup:
		_flying_powerups.erase(cell)
	if powerup.is_queued_for_deletion():
		return  # gone while on its way down
	if not authority:
		if powerup_at(cell):
			powerup.queue_free()  # (the host sends it on - or says it's gone)
		else:
			_put_powerup(cell, powerup)
		return
	if is_hole(cell):
		powerup.queue_free()
		report("powerup_gone", { "cell": cell })
		return
	if not can_pickup_land(cell, true):
		# A client left its copy lying there - unless another pickup lies there.
		var shown_at := NO_EXIT if powerups.has(cell) else cell
		var target := _pick_landing_spot(cell)
		if target == NO_EXIT:
			Audio.play(&"powerup_burn")
			powerup.queue_free()
			if shown_at != NO_EXIT:
				report("powerup_gone", { "cell": shown_at })
			return
		report("powerup_knock", { "cell": shown_at, "from": powerup.position, "to": target, "type": powerup.type })
		_fly_powerup(powerup, target)
		return
	_put_powerup(cell, powerup)
	if is_burning(cell):
		powerup.force_destroy()


## A tile a pickup can come down on: one a launcher's bomb could
## (is_lob_target) - but never one with a pickup on it already. With
## `under_bombs`, a bomb's tile too: it lies under the bomb (and the bomb's
## fire catches it - see Powerup.when_blasted).
func can_pickup_land(cell: Vector2i, under_bombs := false) -> bool:
	if not is_in_bounds(cell) or powerups.has(cell):
		return false
	if bombs.has(cell):
		return under_bombs and not is_hole(cell) and not cell_has_flag(cell, LevelData.TileFlag.NO_DROP_TARGET)
	return is_lob_target(cell)


## Every tile a knocked-away power-up can come down on (but `except`): a
## free one (can_pickup_land), not already aimed at by another pickup in
## the air - and not in fire (it was just knocked out of one, maybe). Only
## if there's none: under a bomb. On a teleporter pad or launcher it just
## lies there: those only send bombs and players on.
func powerup_landing_spots(except: Vector2i) -> Array[Vector2i]:
	for under_bombs in [false, true]:
		var spots: Array[Vector2i] = []
		for x in width:
			for y in height:
				var cell := Vector2i(x, y)
				if cell != except and can_pickup_land(cell, under_bombs) and not _flying_powerups.has(cell) \
						and not is_burning(cell):
					spots.append(cell)
		if not spots.is_empty():
			return spots
	return []



func _pick_landing_spot(except: Vector2i) -> Vector2i:
	var spots := powerup_landing_spots(except)
	return spots[rng.randi_range(0, spots.size() - 1)] if not spots.is_empty() else NO_EXIT


# =============================================================================
# BLESSINGS (see Player.BlessingType)
# =============================================================================

## Host: a chomper touching another player - their bodies overlapping - eats
## them. Ghosts can't be eaten (nor eat); chompers don't eat each other.
func _chomp() -> void:
	var touching := GameSettings.player_hitbox_size
	for chomper in players:
		if not _is_active_chomper(chomper):
			continue
		for other in players:
			if other == chomper or not is_instance_valid(other) or not other.is_alive or other.is_ghost() \
					or other.has_blessing(Player.BlessingType.CHOMP) or GameSettings.debug_invincible \
					or other.is_invulnerable():
				continue
			if chomper.position.distance_to(other.position) < touching:
				Log.info(LOG_TAG, "Player %d ate Player %d" % [chomper.get_player_id(), other.get_player_id()])
				Audio.play(&"chomp")
				kill_player(other, (other.position - chomper.position).normalized())
		for decoy in gadgets.decoys():
			if chomper.position.distance_to(decoy.position) < touching:
				Audio.play(&"chomp")
				gadgets.pop_decoy(decoy)


func _is_active_chomper(player: Player) -> bool:
	return is_instance_valid(player) and player.is_alive and not player.is_ghost() \
		and player.has_blessing(Player.BlessingType.CHOMP)


## True if a chomper is out there that could eat `player` (it shows - see
## PlayerSprite.set_frightened).
func is_chomper_hunting(player: Player) -> bool:
	if player.has_blessing(Player.BlessingType.CHOMP) or player.is_ghost():
		return false
	for other in players:
		if other != player and _is_active_chomper(other):
			return true
	return false


## True while someone else's time stop slows `player` down.
func is_time_stopped_for(player: Player) -> bool:
	for other in players:
		if other != player and is_instance_valid(other) and other.is_alive \
				and other.has_blessing(Player.BlessingType.TIME_STOP):
			return true
	return false


## True if a time stop holds `bomb`'s fuse: one blessed with it who isn't
## the bomb's owner.
func _is_time_stopped_for_bomb(bomb: Bomb) -> bool:
	for player in players:
		if is_instance_valid(player) and player.is_alive and player.get_player_id() != bomb.owner_id \
				and player.has_blessing(Player.BlessingType.TIME_STOP):
			return true
	return false


## Every machine: stops (or starts again) the fuses a time stop holds. Only
## looks through the bombs while some time stop is on, or just ended.
func _update_time_stop() -> void:
	var any := players.any(func(player: Player) -> bool:
		return is_instance_valid(player) and player.is_alive and player.has_blessing(Player.BlessingType.TIME_STOP))
	if not any and not _time_stopped:
		return
	_time_stopped = any
	for child in get_children():
		if child is Bomb and not child.is_queued_for_deletion():
			(child as Bomb).set_fuse_paused(any and _is_time_stopped_for_bomb(child))


## Host: a sapper touching a bomb that isn't theirs - their bodies
## overlapping (moving freely) or on its tile (on the grid) - defuses it.
func _defuse_for_sappers() -> void:
	for sapper in players:
		if not is_instance_valid(sapper) or not sapper.is_alive or sapper.is_ghost() \
				or not sapper.has_blessing(Player.BlessingType.SAPPER):
			continue
		var free := GameSettings.movement_mode == GameSettings.MovementMode.FREE
		for bomb in ground_bombs():
			if sapper.is_own_id(bomb.owner_id) or bomb.is_defused():
				continue
			if sapper.overlaps_rect(bomb.get_hitbox_rect()) if free else bomb.grid_pos == sapper.grid_pos:
				defuse_bomb(bomb)


## Host: a chomper that eats bombs (GameSettings.blessing_chomp_eats_bombs)
## touching one - any, theirs too - eats it: their bodies overlapping
## (moving freely) or on its tile (on the grid). It's gone, without going
## off.
func _eat_bombs_for_chompers() -> void:
	if not GameSettings.blessing_chomp_eats_bombs:
		return
	var free := GameSettings.movement_mode == GameSettings.MovementMode.FREE
	for chomper in players:
		if not _is_active_chomper(chomper):
			continue
		for bomb in ground_bombs():
			if bomb.is_defused():
				continue
			if chomper.overlaps_rect(bomb.get_hitbox_rect()) if free else bomb.grid_pos == chomper.grid_pos:
				Log.info(LOG_TAG, "Player %d ate the bomb at %s" % [chomper.get_player_id(), bomb.grid_pos])
				defuse_bomb(bomb, &"chomp")


## Host: the bomb goes out and is gone, without going off (`sound`: how it
## sounds - a sapper's defusing, a chomper's bite).
func defuse_bomb(bomb: Bomb, sound := &"bomb_defuse") -> void:
	if bomb.is_defused():
		return
	Log.info(LOG_TAG, "Bomb at %s defused" % bomb.grid_pos)
	_take_bomb(bomb.grid_pos, bomb)
	Audio.play(sound)
	report("bomb_defused", { "id": bomb.net_id })
	bomb.defuse()


## Host: a crate breaks as if fire had reached it (it may drop something) -
## a laser burning through it, say.
func burn_block(pos: Vector2i) -> void:
	var block: SoftBlock = _soft_blocks.get(pos)
	if is_instance_valid(block) and not block.is_queued_for_deletion():
		block.destroy()


## A player's portal pad (see Gadgets): a teleporter pad on `pos` with its
## own id - pads placed with the same id lead to each other. Only on plain
## floor (can_place_portal).
func add_portal(pos: Vector2i, id: int, color: Color) -> void:
	var pad := PortalPad.new()
	pad.setup(id, color)
	_teleporters[pos] = _add_floor_node(pad, pos)


func remove_portal(pos: Vector2i) -> void:
	var pad: Variant = _teleporters.get(pos)
	if pad is PortalPad:
		_teleporters.erase(pos)
		(pad as Node).queue_free()


## A portal pad can go on plain floor - no hole, block, bomb or other floor
## tile (ice, belts, pads, warp fields...).
func can_place_portal(pos: Vector2i) -> bool:
	return get_cell_type(pos) == CellType.EMPTY and not _connected_tiles.has(pos) and not _teleporters.has(pos) \
		and not is_warp(pos) and not bombs.has(pos)


## A new id for a pair of portals.
func new_portal_id() -> int:
	_next_portal_id += 1
	return _next_portal_id


## Shakes the screen a little (see shake_requested).
func shake(strength: float) -> void:
	shake_requested.emit(strength)


## Host: a juggernaut walked into the crate at `pos`: it's smashed to bits
## (like fire breaking it: it may drop something).
func smash_block(pos: Vector2i) -> void:
	var block: SoftBlock = _soft_blocks.get(pos)
	if not is_instance_valid(block) or block.is_queued_for_deletion():
		return
	_add_smash_effect(pos)
	_smashing = true
	block.destroy()
	_smashing = false


func _add_smash_effect(pos: Vector2i) -> void:
	var smash := SmashEffect.new()
	var nearest: Player = null
	for player in players:
		if is_instance_valid(player) and player.is_alive and (nearest == null \
				or player.position.distance_to(Grid.grid_to_world(pos)) < nearest.position.distance_to(Grid.grid_to_world(pos))):
			nearest = player
	smash.setup(pos, (Grid.grid_to_world(pos) - nearest.position).normalized() if nearest else Vector2.ZERO)
	add_child(smash)


## Host: power-ups and blessings lying within GameSettings.blessing_magnet_radius
## of a player blessed with the magnet fly to them (curses don't - nor a
## blessing they wouldn't pick up, by the rules), and are picked up there.
func _pull_to_magnets() -> void:
	for player in players:
		if not is_instance_valid(player) or not player.is_alive or player.is_ghost() \
				or not player.has_blessing(Player.BlessingType.MAGNET):
			continue
		for cell: Vector2i in powerups.keys():
			var powerup: Powerup = powerups[cell]
			if not is_instance_valid(powerup) or powerup.is_flying() or cell == player.grid_pos \
					or Powerup.is_curse(powerup.type) or Vector2(cell - player.grid_pos).length() > GameSettings.blessing_magnet_radius:
				continue
			if Powerup.is_item(powerup.type) and player.items.is_full():
				continue  # (hands full)
			if Powerup.is_blessing(powerup.type) and (not player.can_take_blessing() \
					or GameSettings.blessing_when_blessed in [
						GameSettings.CurseWhenCursed.IGNORE, GameSettings.CurseWhenCursed.KNOCK_AWAY]):
				continue  # (they'd leave it: it would only fly to them and back)
			_lift_powerup(cell)
			report("powerup_magnet", { "cell": cell, "player": player.get_player_id() })
			_magnetize(powerup, player)


## The power-up (already off the floor) flies to `player`.
func _magnetize(powerup: Powerup, player: Player) -> void:
	powerup.grid_pos = NO_EXIT  # (in the air - picked up, it's gone from nowhere)
	powerup.reached.connect(_on_powerup_reached.bind(powerup), CONNECT_ONE_SHOT)
	powerup.fly_to_player(player)


## A power-up a magnet pulled reached its player: picked up (a client lets
## the host say so). If they can't take it - gone, a ghost now - it lands
## on a free tile nearby.
func _on_powerup_reached(player: Player, powerup: Powerup) -> void:
	if not authority:
		powerup.queue_free()
		return
	if is_instance_valid(player) and player.is_alive:
		_offer_powerup(player, powerup)
	if not is_instance_valid(powerup) or powerup.is_queued_for_deletion():
		return
	var target := _pick_landing_spot_near(Grid.world_to_grid(powerup.position))
	if target == NO_EXIT:
		powerup.queue_free()
		return
	report("powerup_knock", { "cell": NO_EXIT, "from": powerup.position, "to": target, "type": powerup.type })
	_fly_powerup(powerup, target)


## Host: fire caught a player blessed with blink - they teleport away
## instead (see blink_target). False if there's nowhere to go: they burn.
## With GameSettings.blessing_blink_charges, the blessing ends once they're
## used up.
func _blink_away(player: Player) -> bool:
	if not player.has_blessing(Player.BlessingType.BLINK):
		return false
	var target := blink_target(player)
	if target == NO_EXIT:
		return false
	Log.info(LOG_TAG, "Player %d blinked out of the fire to %s" % [player.get_player_id(), target])
	player.blink_to(target)
	if GameSettings.blessing_blink_charges > 0:
		player.blink_charges -= 1
		if player.blink_charges <= 0:
			player.end_blessing(Player.BlessingType.BLINK)
	return true


## Host: where a player blessed with blink (or pressing the panic button,
## or flung by a launch pad - from `cells`, rather than anywhere) escapes to - a random tile they can stand on with nothing on it (no
## bomb, power-up, player, fire or poison mist; not a hole, warp field,
## teleporter pad or launcher), out of any bomb's reach, from which they
## can get away from a bomb of their own: a free tile next to it and one
## round the corner from that (has_escape_route). Failing that, any such
## tile out of reach; failing that, the same on a pickup that isn't a curse
## (they land on it - and pick it up, if they can). NO_EXIT if there's none.
func blink_target(player: Player, cells: Array[Vector2i] = []) -> Vector2i:
	var best: Array[Vector2i] = []
	var safe: Array[Vector2i] = []
	var best_on_pickups: Array[Vector2i] = []
	var safe_on_pickups: Array[Vector2i] = []
	var pool := cells.duplicate()
	if pool.is_empty():
		for x in width:
			for y in height:
				pool.append(Vector2i(x, y))
	for cell: Vector2i in pool:
		if cell == player.grid_pos or not is_lob_target(cell) or is_burning(cell) or _has_player_at(cell) \
				or get_mist(cell) == LevelData.Tile.POISON_MIST or get_teleporter_id(cell) >= 0 \
				or is_launcher(cell) or is_player_launcher(cell) or is_in_bomb_reach(cell) \
				or _player_landings.has(cell):
			continue
		var pickup := powerup_at(cell)
		if pickup and Powerup.is_curse(pickup.type):
			continue
		var escape := has_escape_route(cell)
		if pickup:
			safe_on_pickups.append(cell)
			if escape:
				best_on_pickups.append(cell)
		else:
			safe.append(cell)
			if escape:
				best.append(cell)
	for choices: Array[Vector2i] in [best, safe, best_on_pickups, safe_on_pickups]:
		if not choices.is_empty():
			return choices[rng.randi_range(0, choices.size() - 1)]
	return NO_EXIT


## True if someone on `cell` could drop a bomb and get out of its way: a
## free tile next to it, and from that one a free tile round the corner (an
## L - not a straight line, which a bomb's fire would reach).
func has_escape_route(cell: Vector2i) -> bool:
	for first in Grid.DIRECTIONS:
		var next: Vector2i = cell + first
		if not _is_free_floor(next):
			continue
		for turn: Vector2i in [Vector2i(first.y, first.x), Vector2i(-first.y, -first.x)]:
			if _is_free_floor(next + turn):
				return true
	return false


## Floor a player can step onto and stay on: walkable, no bomb, no hole, no
## fire, no warp field or teleporter pad sending them off.
func _is_free_floor(cell: Vector2i) -> bool:
	return is_tile_walkable(cell) and not is_hole(cell) and not has_bomb_at(cell) and not is_burning(cell) \
		and not is_warp(cell) and get_teleporter_id(cell) < 0


## The tiles `bomb`'s fire will reach where it lies now - spreading like
## _create_explosion: walls stop it, crates are hit and stop it (piercing
## fire goes on), a superbomb's fire takes a wall with it (but stops there,
## unless it pierces). A void bomb: the square that falls away.
func blast_cells(bomb: Bomb) -> Array[Vector2i]:
	var center := bomb.grid_pos
	var cells: Array[Vector2i] = [center]
	if bomb.void_bomb:
		var size := GameSettings.item_void_bomb_size
		cells.clear()
		for x in range(center.x - size, center.x + size + 1):
			for y in range(center.y - size, center.y + size + 1):
				if is_in_bounds(Vector2i(x, y)):
					cells.append(Vector2i(x, y))
		return cells
	for dir in Grid.DIRECTIONS:
		for i in range(1, bomb.explosion_range + 1):
			var pos: Vector2i = center + dir * i
			if not is_in_bounds(pos):
				break
			var cell: int = grid[pos.x][pos.y]
			if cell == CellType.HARD_BLOCK:
				if bomb.super_bomb and not cell_has_flag(pos, LevelData.TileFlag.SUPERBOMB_PROOF):
					cells.append(pos)
					if bomb.pierce:
						continue
				break
			cells.append(pos)
			if cell == CellType.SOFT_BLOCK and not bomb.pierce:
				break
	return cells


## Every bomb on the ground, with when it'll go off - sooner if another
## bomb's fire will reach it first (a chain) - and the tiles its fire will
## reach: [[Bomb, seconds left (INF: a remote bomb, set off at will), its
## tiles], ...].
func bomb_warnings() -> Array:
	var entries := []
	var at := {}
	for bomb in ground_bombs():
		if bomb.has_exploded() or bomb.is_flying:
			continue
		var left := INF if bomb.remote else bomb.fuse_left()
		at[bomb.grid_pos] = at.get(bomb.grid_pos, []) + [entries.size()]
		entries.append([bomb, left, blast_cells(bomb)])
	# Chains: a bomb in another's fire goes off with it (as many links as
	# there are bombs, at most).
	for pass_number in entries.size():
		var changed := false
		for entry: Array in entries:
			for cell: Vector2i in entry[2]:
				for other: int in at.get(cell, []):
					if entries[other][1] > entry[1]:
						entries[other][1] = entry[1]
						changed = true
		if not changed:
			break
	return entries


## True if a bomb lying on the ground would set `cell` on fire: on its tile,
## or in line with it within its range with no block in between (crates
## don't stop piercing fire).
func is_in_bomb_reach(cell: Vector2i) -> bool:
	for bomb in ground_bombs():
		var offset := cell - bomb.grid_pos
		if offset == Vector2i.ZERO:
			return true
		if (offset.x != 0 and offset.y != 0) or absi(offset.x + offset.y) > bomb.explosion_range:
			continue
		var step := offset.clampi(-1, 1)
		var at := bomb.grid_pos + step
		var blocked := false
		while at != cell:
			var type := get_cell_type(at)
			if type == CellType.HARD_BLOCK or (type == CellType.SOFT_BLOCK and not bomb.pierce):
				blocked = true
				break
			at += step
		if not blocked:
			return true
	return false


# =============================================================================
# PRIVATE - BUILDING TILES
# =============================================================================

func _place_level_tile(tile: int, pos: Vector2i, config: Dictionary = {}) -> void:
	_cell_flags[pos] = int(_cell_flags.get(pos, 0)) | int(LevelData.TILE_FLAGS.get(tile, 0))
	if LevelData.is_configurable(tile):
		config = LevelData.default_config(tile).merged(config, true)
	if LevelData.is_wireable(tile):
		var kind := "gate" if tile == LevelData.Tile.GATE else "bridge" if tile == LevelData.Tile.TIMED_BRIDGE \
			else "spawner" if tile == LevelData.Tile.BOMB_SPAWNER else "switch"
		_wire(pos, kind, config)
	if LevelData.is_spawn(tile):
		_spawn_overrides[LevelData.spawn_index(tile)] = pos
	elif LevelData.is_conveyor(tile):
		_place_conveyor(pos, LevelData.CONVEYOR_DIRECTIONS[tile])
	else:
		match tile:
			LevelData.Tile.HARD_BLOCK:
				_place_hard_block(pos)
			LevelData.Tile.SOFT_BLOCK:
				_place_soft_block(pos)
			LevelData.Tile.HOLE:
				_place_hole(pos)
			LevelData.Tile.BRITTLE_BRIDGE, LevelData.Tile.TIMED_BRIDGE:
				_place_bridge(pos, tile, config)
			LevelData.Tile.BOMB_SPAWNER:
				_place_bomb_spawner(pos, config)
			LevelData.Tile.GAS_VENT:
				_place_vent(pos, config)
			LevelData.Tile.BUTTON:
				_place_button(pos, config)
			LevelData.Tile.GATE:
				_place_gate(pos, config)
			LevelData.Tile.ICE:
				_place_ice(pos)
			LevelData.Tile.STICKY:
				_connected_tiles[pos] = _add_floor_node(Sticky.new(), pos)
				_sticky_positions[pos] = true
			LevelData.Tile.WARP:
				_connected_tiles[pos] = _add_floor_node(WarpTile.new(), pos)
				_warp_positions[pos] = true
			_:
				if LevelData.is_arrow(tile):
					var arrow := ArrowTile.new()
					arrow.set_direction(LevelData.ARROW_DIRECTIONS[tile])
					_connected_tiles[pos] = _add_floor_node(arrow, pos)
					_arrow_directions[pos] = arrow.direction
				elif tile == LevelData.Tile.LAUNCHER:
					_launchers[pos] = _add_floor_node(LauncherTile.new(), pos)
					_launcher_ids[pos] = int(config.get("id", 1))
					_connected_tiles[pos] = _launchers[pos]
				elif tile == LevelData.Tile.PLAYER_LAUNCHER:
					_player_launchers[pos] = _add_floor_node(PlayerLaunchPad.new(), pos)
					_launcher_ids[pos] = int(config.get("id", 1))
					_connected_tiles[pos] = _player_launchers[pos]
				elif LevelData.is_teleporter(tile):
					config = LevelData.default_config(LevelData.Tile.TELEPORTER).merged(config, true)
					var pad := Teleporter.new()
					pad.setup(int(config["id"]), Color(config["color"]))
					_connected_tiles[pos] = _add_floor_node(pad, pos)
					_teleporters[pos] = pad
				elif tile == LevelData.Tile.POWERUP:
					var type := int(config.get("type", 0))
					_add_powerup(pos, (type if Powerup.INFO.has(type) else 0) as Powerup.Type)
				elif LevelData.is_mist(tile):
					_place_mist(pos, tile)


## What the grid holds in a cell with nothing on its floor: the floor's own
## type (ice, a hole, a belt) or plain EMPTY - e.g. once a crate standing
## on ice breaks, or a bomb leaves a belt.
func floor_cell_type(pos: Vector2i) -> CellType:
	if is_hole(pos):
		return CellType.HOLE
	if is_ice(pos):
		return CellType.ICE
	var direction := get_conveyor_direction(pos)
	if direction != Vector2i.ZERO:
		return _CONVEYOR_CELLS[direction]
	return CellType.EMPTY


func _add_tile_node(scene: PackedScene, pos: Vector2i) -> Node2D:
	var node: Node2D = scene.instantiate()
	node.position = Grid.grid_to_world_corner(pos)
	add_child(node)
	return node


## A special floor tile's node (it stays CellType.EMPTY: floor to walk on).
func _add_floor_node(node: Node2D, pos: Vector2i) -> Node2D:
	node.position = Grid.grid_to_world_corner(pos)
	add_child(node)
	return node


## The cell fills with mist (LevelData.Tile.SPEED_MIST / POISON_MIST),
## instead of any other mist there (sudden death's deadly fog).
func fill_mist(pos: Vector2i, tile: int) -> void:
	if not is_in_bounds(pos) or get_mist(pos) == tile:
		return
	if _mist_nodes.has(pos):
		(_mist_nodes[pos] as Node).queue_free()
		_mist_nodes.erase(pos)
	_place_mist(pos, tile)
	_connect_tiles()


## The mist over the cell goes (its node too). Call _connect_tiles after.
func _remove_mist(pos: Vector2i) -> void:
	_mists.erase(pos)
	if _mist_nodes.has(pos):
		(_mist_nodes[pos] as Node).queue_free()
		_mist_nodes.erase(pos)


## The cells of every cloud of mist `tile`: neighbouring cells of it are one
## cloud. Each is an Array[Vector2i], in the order it was found.
func mist_clouds(tile: int) -> Array[Array]:
	var clouds: Array[Array] = []
	var seen := {}
	for start: Vector2i in _mists:
		if _mists[start] != tile or seen.has(start):
			continue
		seen[start] = true
		var cloud: Array[Vector2i] = [start]
		var i := 0
		while i < cloud.size():
			for dir: Vector2i in Grid.DIRECTIONS:
				var next := cloud[i] + dir
				if not seen.has(next) and get_mist(next) == tile:
					seen[next] = true
					cloud.append(next)
			i += 1
		clouds.append(cloud)
	return clouds


# =============================================================================
# GAS MIST
# =============================================================================

## Seconds the fire takes to spread from one tile of a gas cloud to the next.
const GAS_SPREAD_STEP := 0.04

## Gas mist catches fire at `start` (fire reached it): the whole cloud goes
## up, the flames rolling out from there, and the gas is gone - back after
## GameSettings.gas_mist_regrow, if that's set. Host decides; clients are
## told (report "gas") and burn the same cloud.
func ignite_gas(start: Vector2i) -> void:
	if get_mist(start) != LevelData.Tile.GAS_MIST:
		return
	report("gas", { "cell": start })
	var steps := { start: 0 }
	var cloud: Array[Vector2i] = [start]
	var i := 0
	while i < cloud.size():
		for dir: Vector2i in Grid.DIRECTIONS:
			var next := cloud[i] + dir
			if not steps.has(next) and get_mist(next) == LevelData.Tile.GAS_MIST:
				steps[next] = int(steps[cloud[i]]) + 1
				cloud.append(next)
		i += 1
	for cell in cloud:
		_remove_mist(cell)
	_connect_tiles()
	Audio.play(&"gas_ignite")
	shake(minf(4.0 + cloud.size() * 0.5, 14.0))
	for cell in cloud:
		var delay := int(steps[cell]) * GAS_SPREAD_STEP
		if delay <= 0.0:
			_burn_gas(cell, start)
		else:
			get_tree().create_timer(delay, false).timeout.connect(_burn_gas.bind(cell, start))
	if authority and GameSettings.gas_mist_regrow > 0.0:
		var last := int(steps[cloud[-1]]) * GAS_SPREAD_STEP
		get_tree().create_timer(GameSettings.gas_mist_regrow + last, false).timeout.connect(
			_regrow_gas.bind(cloud))


## One tile of a burning gas cloud: fire there, as a bomb's would be (a crate
## breaks, a bomb goes off, a player burns) - but not in a wall.
func _burn_gas(cell: Vector2i, start: Vector2i) -> void:
	if not is_inside_tree() or get_cell_type(cell) == CellType.HARD_BLOCK:
		return
	if get_cell_type(cell) == CellType.POWERUP and powerup_at(cell):
		powerup_at(cell).force_destroy()
	_spawn_explosion_tile(cell, start)


## Host: a burnt-out gas cloud comes back where nothing else hangs now.
func _regrow_gas(cells: Array[Vector2i]) -> void:
	if not is_inside_tree():
		return
	var back: Array[Vector2i] = []
	for cell in cells:
		if is_in_bounds(cell) and get_mist(cell) == LevelData.Tile.EMPTY and not is_hole(cell):
			back.append(cell)
	if back.is_empty():
		return
	report("gas_back", { "cells": back })
	_put_gas_back(back)


func _put_gas_back(cells: Array) -> void:
	for cell: Vector2i in cells:
		if get_mist(cell) == LevelData.Tile.EMPTY:
			_place_mist(cell, LevelData.Tile.GAS_MIST)
	_connect_tiles()


# =============================================================================
# BRIDGES
# =============================================================================

## A bridge over the void (LevelData.Tile.BRITTLE_BRIDGE / TIMED_BRIDGE):
## floor while it's up, a hole while it's gone (it's in _hole_positions
## then). Its timing is its own (config "custom") or the match's
## (GameSettings.brittle_bridge_*, timed_bridge_*). The host runs the
## clocks (_update_bridges) and tells clients ("bridge_crack", "bridge").
## Whoever is on one when it goes has GameSettings.void_escape_time to get
## off it, as on any tile falling away; bombs on it drop in, pickups are lost.
func _place_bridge(pos: Vector2i, tile: int, config: Dictionary) -> void:
	config = LevelData.default_config(tile).merged(config, true)
	var custom: bool = config["custom"]
	var bridge := { "kind": tile, "up": true, "left": -1.0, "cracking": false, "style": config["style"] }
	if tile == LevelData.Tile.BRITTLE_BRIDGE:
		bridge["delay"] = float(config["delay"]) if custom else GameSettings.brittle_bridge_delay
		bridge["regrows"] = bool(config["regrows"]) if custom else GameSettings.brittle_bridge_regrows
		bridge["regrow_time"] = float(config["regrow_time"]) if custom else GameSettings.brittle_bridge_regrow_time
	else:
		var up := maxf(float(config["up_time"]) if custom else GameSettings.timed_bridge_up_time, LevelData.MIN_BRIDGE_PHASE)
		var down := maxf(float(config["down_time"]) if custom else GameSettings.timed_bridge_down_time, LevelData.MIN_BRIDGE_PHASE)
		bridge["up_time"] = up
		bridge["down_time"] = down
		bridge["sideways"] = not bool(config["vertical"])
		# "offset" seconds into its cycle (up, then down) when the round starts.
		var phase := fmod(float(config["offset"]), up + down)
		bridge["phase"] = phase
		bridge["up"] = phase < up
		bridge["left"] = up - phase if phase < up else up + down - phase
	var node := BridgeTile.new()
	node.setup(tile, pos, config["style"])
	bridge["style"] = node.style
	node.position = Grid.grid_to_world_corner(pos)
	add_child(node)
	node.set_state(bridge["up"], bridge["left"])
	bridge["node"] = node
	_bridges[pos] = bridge
	grid[pos.x][pos.y] = CellType.EMPTY if bridge["up"] else CellType.HOLE
	if not bridge["up"]:
		_hole_positions[pos] = true


## A bridge is at `pos` (up or gone).
func is_bridge(pos: Vector2i) -> bool:
	return _bridges.has(pos)


## The bridge at `pos` is up (there to walk on); false if gone or none there.
func is_bridge_up(pos: Vector2i) -> bool:
	return _bridges.has(pos) and _bridges[pos]["up"]


## Void under it: a hole, or a bridge (holes and bridges join up as one pit).
func _is_pit(pos: Vector2i) -> bool:
	return is_hole(pos) or _bridges.has(pos)


## Which way a brittle bridge goes over the void (its look doesn't turn -
## this is a guess, for TileConnections only): left-right when the void is
## above or below it (and not at its sides), else along the bridges next
## to it. A timed bridge is set going one way (config "vertical").
func _bridge_crosses_sideways(pos: Vector2i) -> bool:
	var void_n_s := _is_plain_void(pos + Vector2i.UP) or _is_plain_void(pos + Vector2i.DOWN)
	var void_e_w := _is_plain_void(pos + Vector2i.LEFT) or _is_plain_void(pos + Vector2i.RIGHT)
	if void_n_s != void_e_w:
		return void_n_s
	var bridge_n_s := _bridges.has(pos + Vector2i.UP) or _bridges.has(pos + Vector2i.DOWN)
	var bridge_e_w := _bridges.has(pos + Vector2i.LEFT) or _bridges.has(pos + Vector2i.RIGHT)
	return not (bridge_n_s and not bridge_e_w)


## Tells the bridges at and around `around` (all of them: none given) which
## bridges next to them they join up with (BridgeTile.set_links): brittle
## ones of the same style (not hover pads) - up now, or fallen, there the
## edge is broken off - and timed ones of the same style going in step.
func _link_bridges(around = null) -> void:
	var cells: Array = _bridges.keys()
	if around != null:
		cells = []
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var cell: Vector2i = around + Vector2i(dx, dy)
				if _bridges.has(cell):
					cells.append(cell)
	if around == null:
		_group_timed_bridges()
	for pos: Vector2i in cells:
		var kin := TileConnections.mask_for(pos, func(cell: Vector2i) -> bool: return _bridges_join(pos, cell))
		var links := TileConnections.mask_for(pos, func(cell: Vector2i) -> bool:
			return _bridges_join(pos, cell) and _bridges.has(cell) and _bridges[cell]["up"])
		(_bridges[pos]["node"] as BridgeTile).set_links(links, kin)


## Timed bridges' groups: cell -> the group's cells (see _group_timed_bridges).
var _timed_groups: Dictionary = {}


## Sorts the timed bridges into groups that come and go as one - always
## rectangles - and tells each its group. Bridges go in step with each
## other when they're of the same style, timing and way over
## (_in_step). Across the way over they join in a line; along it, the
## next line joins on only if it spans just the same (a wider or narrower
## one is a bridge of its own).
func _group_timed_bridges() -> void:
	_timed_groups.clear()
	# Each bridge's line across the way over: [first, last] along that axis.
	var lines := {}
	for pos: Vector2i in _bridges:
		if _bridges[pos]["kind"] != LevelData.Tile.TIMED_BRIDGE:
			continue
		var across := Vector2i.DOWN if _bridges[pos]["sideways"] else Vector2i.RIGHT
		var first := pos
		while _in_step(first, first - across):
			first -= across
		var last := pos
		while _in_step(last, last + across):
			last += across
		lines[pos] = [first, last]
	for start: Vector2i in lines:
		if _timed_groups.has(start):
			continue
		var along := Vector2i.RIGHT if _bridges[start]["sideways"] else Vector2i.DOWN
		var line: Array = lines[start]
		var first: Vector2i = line[0]
		var last: Vector2i = line[1]
		# The lines on along that span the same (moved along, start to end).
		var from := first
		while _in_step(from, from - along) and _same_span(lines, from, from - along):
			from -= along
		var to := first
		while _in_step(to, to + along) and _same_span(lines, to, to + along):
			to += along
		var box := Rect2i(from, Vector2i.ONE).expand(to + (last - first) + Vector2i.ONE)
		for x in range(box.position.x, box.end.x):
			for y in range(box.position.y, box.end.y):
				_timed_groups[Vector2i(x, y)] = box
	for pos: Vector2i in _timed_groups:
		(_bridges[pos]["node"] as BridgeTile).set_group(_timed_groups[pos])


## The lines across the way over through `a` and `b` span just the same.
func _same_span(lines: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var at: Array = lines[a]
	var next: Array = lines[b]
	return at[0] - a == next[0] - b and at[1] - a == next[1] - b


## Timed bridges at `a` and `b` (both there) go in step: the same style,
## timing and way over.
func _in_step(a: Vector2i, b: Vector2i) -> bool:
	if not _bridges.has(a) or not _bridges.has(b):
		return false
	var bridge: Dictionary = _bridges[a]
	var other: Dictionary = _bridges[b]
	return bridge["kind"] == LevelData.Tile.TIMED_BRIDGE and other["kind"] == LevelData.Tile.TIMED_BRIDGE \
		and bridge["style"] == other["style"] and bridge["sideways"] == other["sideways"] \
		and is_equal_approx(bridge["up_time"], other["up_time"]) and is_equal_approx(bridge["down_time"], other["down_time"]) \
		and is_equal_approx(bridge["phase"], other["phase"]) \
		and _wire_signature(a) == _wire_signature(b)


## How the tile at `pos` is wired (the same for tiles wired alike; [] if not).
func _wire_signature(pos: Vector2i) -> Array:
	var wire: Dictionary = _wired.get(pos, {})
	return [] if wire.is_empty() else [wire["channel"], wire["invert"], wire["mode"]]


## The bridge at `pos` joins up with the one (or the brittle one's ruin) at `cell`.
func _bridges_join(pos: Vector2i, cell: Vector2i) -> bool:
	var bridge: Dictionary = _bridges[pos]
	if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE:
		if bridge["style"] == "hover":
			return false
		if _bridge_ruins.has(cell):
			return _bridge_ruins[cell] == bridge["style"]
	if not _bridges.has(cell):
		return false
	var other: Dictionary = _bridges[cell]
	if other["kind"] != bridge["kind"] or other["style"] != bridge["style"]:
		return false
	if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE:
		return true
	return _timed_groups.has(pos) and _timed_groups.get(cell) == _timed_groups[pos]


## Void there that isn't a bridge (gone just now).
func _is_plain_void(pos: Vector2i) -> bool:
	return is_hole(pos) and not _bridges.has(pos)


## The round is on: bridges' clocks start (every machine - clients' only
## for the looks).
func start_bridges() -> void:
	bridges_running = true
	for bridge: Dictionary in _bridges.values():
		(bridge["node"] as BridgeTile).run()


## Host: runs the bridges' clocks. A brittle bridge someone (not a ghost,
## not up in the air) stands on starts to give way; one cracking or gone
## counts down to falling or growing back; a timed one to its next change.
func _update_bridges(delta: float) -> void:
	if not bridges_running or _bridges.is_empty():
		return
	for pos: Vector2i in _bridges.keys():
		var bridge: Dictionary = _bridges[pos]
		if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE and bridge["up"] and not bridge["cracking"] \
				and _has_grounded_player_at(pos):
			report("bridge_crack", { "cell": pos, "time": bridge["delay"] })
			_crack_bridge(pos, bridge["delay"])
		if bridge["left"] < 0.0 or bridge.get("paused", false):
			continue
		bridge["left"] -= delta
		if bridge["left"] > 0.0:
			continue
		var over: float = -bridge["left"]  # (into the next phase already)
		if bridge["kind"] == LevelData.Tile.TIMED_BRIDGE:
			if bridge["up"]:
				_set_bridge(pos, false, maxf(bridge["down_time"] - over, 0.01))
			else:
				_set_bridge(pos, true, maxf(bridge["up_time"] - over, 0.01))
		elif bridge["up"]:
			_set_bridge(pos, false, bridge["regrow_time"] if bridge["regrows"] else -1.0)
		else:
			_set_bridge(pos, true, -1.0)


## A living player stands in the cell - on their feet (not a ghost, not up
## in the air).
func _has_grounded_player_at(pos: Vector2i) -> bool:
	for player in players:
		if is_instance_valid(player) and player.is_alive and not player.is_ghost() \
				and not player.is_airborne and player.grid_pos == pos:
			return true
	return false


## Host: the bridge at `pos` goes (up false) or comes back, changing again
## in `left` seconds (-1: not by itself). Tells clients.
func _set_bridge(pos: Vector2i, up: bool, left: float) -> void:
	report("bridge", { "cell": pos, "up": up, "time": left })
	if up:
		_raise_bridge(pos, left)
	else:
		_drop_bridge(pos, left)


## A brittle bridge starts to give way: it goes in `time` seconds.
func _crack_bridge(pos: Vector2i, time: float) -> void:
	var bridge: Dictionary = _bridges[pos]
	bridge["cracking"] = true
	bridge["left"] = time
	(bridge["node"] as BridgeTile).crack(time)
	Audio.play(&"bridge_creak")


## The bridge at `pos` falls away into the void: a hole now - back in
## `back_in` seconds (-1: never). On the host, bombs on it drop in and
## whoever stands there has a moment to step off (see make_void).
func _drop_bridge(pos: Vector2i, back_in: float) -> void:
	var bridge: Dictionary = _bridges[pos]
	bridge["up"] = false
	bridge["cracking"] = false
	bridge["left"] = back_in
	(bridge["node"] as BridgeTile).collapse(back_in)
	_link_bridges(pos)
	Audio.play(&"void_crumble" if bridge["kind"] == LevelData.Tile.BRITTLE_BRIDGE else &"bridge_phase_out")
	if powerups.has(pos):
		var powerup: Powerup = powerups[pos]
		powerups.erase(pos)
		if is_instance_valid(powerup):
			powerup.queue_free()
	_splatter.clear_cell(pos)
	_hole_positions[pos] = true
	if get_cell_type(pos) != CellType.BOMB:
		grid[pos.x][pos.y] = CellType.HOLE
	if not authority:
		return
	for bomb in bombs_at(pos):
		_take_bomb(pos, bomb)
		_drop_bomb_into_hole(bomb, pos)
	grid[pos.x][pos.y] = CellType.HOLE
	for player in players:
		if is_instance_valid(player) and player.is_alive and player.grid_pos == pos:
			player.escape_void(pos)


## The bridge at `pos` is back - going again in `left` seconds (-1: not by
## itself).
func _raise_bridge(pos: Vector2i, left: float) -> void:
	var bridge: Dictionary = _bridges[pos]
	bridge["up"] = true
	bridge["cracking"] = false
	bridge["left"] = left
	(bridge["node"] as BridgeTile).restore(left)
	_link_bridges(pos)
	Audio.play(&"bridge_phase_in" if bridge["kind"] == LevelData.Tile.TIMED_BRIDGE else &"bomb_land")
	_hole_positions.erase(pos)
	if get_cell_type(pos) == CellType.HOLE:
		grid[pos.x][pos.y] = CellType.EMPTY


# =============================================================================
# BOMB SPAWNERS
# =============================================================================

## Bombs out of a spawner: no player's.
const SPAWNER_BOMB_COLOR := Color(0.55, 0.28, 0.1, 1.0)
## Shortest a step of a spawner's sequence takes (so one with no time at
## all can't go round and round in one frame).
const MIN_SPAWNER_STEP := 0.05

## A bomb spawner (LevelData.Tile.BOMB_SPAWNER): a block - a wall to
## everything, only superbomb fire breaks it - going through its sequence
## (config "sequence", see BombSpawnerProgram) once the round is on, round
## and round. Its bombs' fire range and fuse are its own (config "custom")
## or the match's (GameSettings.bomb_spawner_*). One whose sequence can't
## be read just stands there. The host runs them (_update_spawners) and
## tells clients each step ("spawner").
func _place_bomb_spawner(pos: Vector2i, config: Dictionary) -> void:
	config = LevelData.default_config(LevelData.Tile.BOMB_SPAWNER).merged(config, true)
	var custom: bool = config["custom"]
	var program := BombSpawnerProgram.parse(config["sequence"])
	if program["error"] != "":
		Log.warn(LOG_TAG, "Bomb spawner at %s: can't read its sequence (%s)" % [pos, program["error"]])
	var node := BombSpawnerTile.new()
	node.position = Grid.grid_to_world_corner(pos)
	add_child(node)
	_spawners[pos] = {
		"node": node,
		"groups": BombSpawnerProgram.groups(program["steps"]),
		"index": 0,
		"left": 0.0,
		"open": [],
		# Per hatch: how it's armed ({ action, choices, tiles, tiles_max,
		# each } - see BombSpawnerProgram.resolve and pick_arm).
		"arms": {},
		"range": int(config["range"]) if custom else GameSettings.bomb_spawner_range,
		"fuse": float(config["fuse"]) if custom else GameSettings.bomb_spawner_fuse,
	}
	grid[pos.x][pos.y] = CellType.HARD_BLOCK


## A bomb spawner is at `pos`.
func is_bomb_spawner(pos: Vector2i) -> bool:
	return _spawners.has(pos)


## The hatches of the spawner at `pos` that are open (of BombSpawnerProgram.SIDES).
func spawner_open_sides(pos: Vector2i) -> Array:
	return (_spawners[pos]["open"] as Array).duplicate() if _spawners.has(pos) else []


## The round is on: bomb spawners start their sequences.
func start_spawners() -> void:
	spawners_running = true


## Host: each spawner, when its step's time is up, takes its next step (and
## any joined to it): every random choice made, clients told, done.
func _update_spawners(delta: float) -> void:
	if not spawners_running or _spawners.is_empty():
		return
	for pos: Vector2i in _spawners.keys():
		var spawner: Dictionary = _spawners[pos]
		var groups: Array = spawner["groups"]
		if groups.is_empty() or spawner.get("paused", false):
			continue
		spawner["left"] -= delta
		var guard := 0
		while spawner["left"] <= 0.0 and guard < 16 and _spawners.has(pos):
			guard += 1
			var resolved: Array = []
			var open: Array = (spawner["open"] as Array).duplicate()
			var longest := MIN_SPAWNER_STEP
			for step: Dictionary in groups[spawner["index"]]:
				var done := BombSpawnerProgram.resolve(step, open, rng)
				resolved.append(done)
				longest = maxf(longest, done["time"])
				for side: String in done["sides"]:
					if done["type"] == "open" and side not in open:
						open.append(side)
					elif done["type"] == "close":
						open.erase(side)
			spawner["index"] = (spawner["index"] + 1) % groups.size()
			spawner["left"] += longest
			if spawner.get("rounds", false) and spawner["index"] == 0:
				spawner["paused"] = true  # (once round, till its channel comes on again)
			report("spawner", { "cell": pos, "steps": resolved })
			_apply_spawner_steps(pos, resolved)


## The spawner at `pos` takes these steps (BombSpawnerProgram.resolve):
## hatches open and close, it arms - and on the host, fires.
func _apply_spawner_steps(pos: Vector2i, steps: Array) -> void:
	var spawner: Dictionary = _spawners[pos]
	var node: BombSpawnerTile = spawner["node"]
	for step: Dictionary in steps:
		node.show_step(step)
		if step["type"] in ["open", "close"] and not (step["sides"] as Array).is_empty():
			Audio.play(&"spawner_hatch")
		elif step["type"] == "arm" and _spawner_arm_changes(spawner, step):
			Audio.play(&"spawner_arm")
		match step["type"]:
			"open":
				for side: String in step["sides"]:
					if side not in spawner["open"]:
						spawner["open"].append(side)
			"close":
				for side: String in step["sides"]:
					spawner["open"].erase(side)
			"arm":
				for side: String in step["sides"]:
					spawner["arms"][side] = { "action": step["action"], "choices": step.get("choices", {}),
						"tiles": step["tiles"], "tiles_max": step.get("tiles_max", step["tiles"]),
						"each": step.get("each", false) }
			"fire":
				if authority:
					_spawner_fire(pos, step)


## The arm step changes how some hatch of the spawner is armed.
func _spawner_arm_changes(spawner: Dictionary, step: Dictionary) -> bool:
	for side: String in step["sides"]:
		var arm: Dictionary = spawner["arms"].get(side, { "action": "none" })
		if arm["action"] != step["action"] or arm.get("each", false) != step.get("each", false):
			return true
	return false


## Host: a bomb out of each hatch the fire step (resolved) fires out of, of
## the spawner at `pos`, onto the tile next to it - where a bomb could be
## put (not on a wall, crate, hole or another bomb; a player standing there
## gets it under them) - then kicked or thrown away from the spawner, as
## that hatch is armed (one that picks for every bomb picks now). Its fire
## range and fuse: the step's, else the spawner's.
func _spawner_fire(pos: Vector2i, step: Dictionary) -> void:
	var spawner: Dictionary = _spawners[pos]
	var fire_range: int = step.get("range", 0) if int(step.get("range", 0)) > 0 else spawner["range"]
	var fuse: float = step.get("fuse", 0.0) if float(step.get("fuse", 0.0)) > 0.0 else spawner["fuse"]
	for side: String in step["sides"]:
		var direction: Vector2i = BombSpawnerProgram.SIDE_DIRECTIONS[side]
		var cell := pos + direction
		if not can_place_bomb(cell):
			continue
		if not place_bomb(cell, fire_range, SPAWNER_BOMB_COLOR, fuse):
			continue
		var arm: Dictionary = spawner["arms"].get(side, { "action": "none", "tiles": 0 })
		if arm.get("each", false):
			arm = BombSpawnerProgram.pick_arm(arm, rng)
		var tiles: int = arm["tiles"]
		match arm["action"]:
			"kick":
				if can_bomb_move_to(cell + direction):
					kick_bomb(cell, direction, tiles if tiles > 0 else GameSettings.kick_distance)
			"throw":
				throw_bomb(cell, direction, tiles)


# =============================================================================
# WIRING: BUTTONS, GATES, GAS VENTS
# =============================================================================

## Buttons (LevelData.Tile.BUTTON) switch their channel on, each as its
## "mode" says (LevelData.BUTTON_MODES): something on it - a player on
## their feet, a bomb lying there or sliding over - presses it. A channel is
## on while any of its buttons has it on. Tiles wired to a channel
## (LevelData.is_wireable, config "channel") act on it - see _apply_wire.
## The host presses the buttons (_update_buttons) and tells clients
## ("button", "channel"); gates and vents are its to decide too ("gate",
## "vent_puff").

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
## Gas vents: cell -> { node, area (cell -> true), interval, amount, left,
## life (seconds left; -1: lasts) }.
var _vents: Dictionary = {}
## The round is on: gas vents puff (host).
var vents_running := false


func _place_button(pos: Vector2i, config: Dictionary) -> void:
	var node := ButtonTile.new()
	node.channel = int(config["channel"])
	node.style = str(config["style"])
	node.mode = str(config["mode"])
	_connected_tiles[pos] = _add_floor_node(node, pos)
	_buttons[pos] = { "node": node, "channel": node.channel, "mode": node.mode, "time": float(config["time"]),
		"pressed": false, "on": false, "left": 0.0 }


## A gate: shut (a wall) - till its channel opens it (see _apply_wire).
## Unwired, shut for good.
func _place_gate(pos: Vector2i, config: Dictionary) -> void:
	var node := GateTile.new()
	node.channel = int(config["channel"])
	node.style = str(config["style"])
	node.position = Grid.grid_to_world_corner(pos)
	add_child(node)
	node.set_open(false, true)
	_gates[pos] = { "node": node, "open": false, "want_open": false }
	grid[pos.x][pos.y] = CellType.HARD_BLOCK


## A gas vent from the level: puffs into its zone (config "zone", see
## LevelData.launch_zones) - or with none, the tiles within its "radius".
func _place_vent(pos: Vector2i, config: Dictionary) -> void:
	_add_vent(pos, int(config["zone"]), float(config["radius"]), float(config["interval"]), int(config["amount"]),
		float(config["interval"]), -1.0, Color.TRANSPARENT)


## A gas vent at `pos` puffing `amount` tiles of gas every `interval`
## seconds (the first in `first`) into zone `zone` (0: the tiles within
## `radius`), there for `life` seconds (-1: for good). `accent`: the color
## of whoever put it down.
func _add_vent(pos: Vector2i, zone: int, radius: float, interval: float, amount: int, first: float,
		life: float, accent: Color) -> void:
	var node := GasVentTile.new()
	node.accent = accent
	if life > 0.0:
		node.set_life(life)
	_connected_tiles[pos] = _add_floor_node(node, pos)
	var area := {}
	if zone > 0 and _launch_zones.has(zone):
		for cell: Vector2i in _launch_zones[zone]:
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
func is_gas_vent(pos: Vector2i) -> bool:
	return _vents.has(pos)


## A floor button is at `pos`.
func is_button(pos: Vector2i) -> bool:
	return _buttons.has(pos)


## The gate at `pos` is open (false if shut or there's none).
func is_gate_open(pos: Vector2i) -> bool:
	return _gates.has(pos) and _gates[pos]["open"]


## Channel `channel` is switched on.
func is_channel_on(channel: int) -> bool:
	return _channels_on.has(channel)


## The wired tile at `pos` isn't working now: its channel says so (a belt
## stands still, a pad sends nothing anywhere, a launcher holds its bombs,
## a vent lets no gas out).
func is_switched_off(pos: Vector2i) -> bool:
	return _switched_off.has(pos)


## The tile at `pos` (`kind`: "gate", "bridge", "spawner" or "switch") is
## wired to the channel its config says - if any.
func _wire(pos: Vector2i, kind: String, config: Dictionary) -> void:
	var channel := int(config.get("channel", 0))
	if channel <= 0:
		return
	_wired[pos] = { "kind": kind, "channel": channel, "invert": bool(config.get("invert", false)),
		"mode": str(config.get("wire_mode", "")), "active": null }


## Every wired tile as its channel is now - `at_once` as the round is
## built: no animations, nothing told.
func _apply_wires(at_once := false) -> void:
	for pos: Vector2i in _wired:
		_apply_wire(pos, at_once)


## The wired tile at `pos` acts on its channel, if that changed anything
## for it: it's "active" while the channel is on (with "invert", while it's
## off). Active, a gate opens; a timed bridge is up ("up"), down ("down")
## or runs its timer ("cycle"); a bomb spawner runs ("run") or goes once
## round its sequence as it comes on ("round"); the rest work.
func _apply_wire(pos: Vector2i, at_once := false) -> void:
	var wire: Dictionary = _wired[pos]
	var active: bool = _channels_on.has(wire["channel"]) != wire["invert"]
	var was: Variant = wire["active"]
	if was != null and was == active:
		return
	wire["active"] = active
	match wire["kind"]:
		"gate":
			if not _gates.has(pos):
				return
			_gates[pos]["want_open"] = active
			if at_once:
				_set_gate(pos, active, true)
		"bridge":
			_wire_bridge(pos, wire["mode"], active, at_once)
		"spawner":
			if not _spawners.has(pos):
				return
			var spawner: Dictionary = _spawners[pos]
			if wire["mode"] == "round":
				spawner["rounds"] = true
				if was == null:
					spawner["paused"] = true
				elif active:
					spawner["paused"] = false
					spawner["index"] = 0
					spawner["left"] = 0.0
			else:
				spawner["paused"] = not active
		_:
			_set_switched_off(pos, not active)


func _wire_bridge(pos: Vector2i, mode: String, active: bool, at_once: bool) -> void:
	if not _bridges.has(pos):
		return
	var bridge: Dictionary = _bridges[pos]
	if mode == "cycle":
		bridge["paused"] = not active
		return
	var up := active if mode == "up" else not active
	if at_once:
		bridge["up"] = up
		bridge["left"] = -1.0
		(bridge["node"] as BridgeTile).set_state(up, -1.0)
		grid[pos.x][pos.y] = CellType.EMPTY if up else CellType.HOLE
		if up:
			_hole_positions.erase(pos)
		else:
			_hole_positions[pos] = true
	elif authority and bridge["up"] != up:
		_set_bridge(pos, up, -1.0)


func _set_switched_off(pos: Vector2i, off: bool) -> void:
	if off:
		_switched_off[pos] = true
	else:
		_switched_off.erase(pos)
	var node: Variant = _connected_tiles.get(pos)
	if is_instance_valid(node) and "powered" in node:
		node.powered = not off


## Host: presses the buttons - whatever's on them now - and switches their
## channels.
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
		report("button", { "cell": pos, "pressed": pressed, "on": on, "timer": timer })
		_show_button(pos, pressed, on, timer)
	for channel: int in recount:
		_recount_channel(channel)


## Something's on the button at `pos`: a player on their feet, or a bomb
## (lying there, or sliding over it - not one flying over).
func _is_button_pressed(pos: Vector2i) -> bool:
	return not bombs_at(pos).is_empty() or _has_grounded_player_at(pos)


## The button at `pos` is pressed in or not, on or not - a timer one let
## go counting down `timer` seconds.
func _show_button(pos: Vector2i, pressed: bool, on: bool, timer: float) -> void:
	var button: Dictionary = _buttons.get(pos, {})
	if button.is_empty():
		return
	if pressed and not button["pressed"]:
		Audio.play(&"button_press")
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
	report("channel", { "channel": channel, "on": on })
	_set_channel(channel, on)


## Channel `channel` goes on or off: what's wired to it acts on it.
func _set_channel(channel: int, on: bool) -> void:
	if on:
		_channels_on[channel] = true
	else:
		_channels_on.erase(channel)
	for pos: Vector2i in _wired.keys():
		if _wired.has(pos) and _wired[pos]["channel"] == channel:
			_apply_wire(pos)


## Host: gates open as soon as they're told to; one told to shut waits till
## nothing's in the way (a player in or partly in it, a bomb on it).
func _update_gates() -> void:
	for pos: Vector2i in _gates:
		var gate: Dictionary = _gates[pos]
		if gate["want_open"] == gate["open"]:
			continue
		if not gate["want_open"] and _is_gate_blocked(pos):
			continue
		report("gate", { "cell": pos, "open": gate["want_open"] })
		_set_gate(pos, gate["want_open"])


## Something's in the way of the gate at `pos` shutting.
func _is_gate_blocked(pos: Vector2i) -> bool:
	if not bombs_at(pos).is_empty() or get_flying_bomb_at(pos) != null:
		return true
	var center := Grid.grid_to_world(pos)
	for player in players:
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
		grid[pos.x][pos.y] = CellType.POWERUP if powerups.has(pos) else floor_cell_type(pos)
	else:
		if powerups.has(pos):
			var powerup: Powerup = powerups[pos]
			powerups.erase(pos)
			if is_instance_valid(powerup):
				powerup.queue_free()
		grid[pos.x][pos.y] = CellType.HARD_BLOCK
	if not at_once:
		Audio.play(&"gate_open" if open else &"gate_shut")


## The round is on: gas vents start puffing.
func start_vents() -> void:
	vents_running = true


## Host: each gas vent working, when it's time, puffs gas onto the tiles of
## its area nearest it (see _vent_next_cells); one that runs out goes.
func _update_vents(delta: float) -> void:
	if not vents_running or _vents.is_empty():
		return
	for pos: Vector2i in _vents.keys():
		var vent: Dictionary = _vents[pos]
		if vent["life"] >= 0.0:
			vent["life"] -= delta
			if vent["life"] <= 0.0:
				report("vent_gone", { "cell": pos })
				_remove_vent(pos)
				continue
		if is_switched_off(pos):
			continue
		vent["left"] -= delta
		if vent["left"] > 0.0:
			continue
		vent["left"] = maxf(vent["left"] + vent["interval"], 0.0)
		var cells := _vent_next_cells(pos)
		if cells.is_empty():
			continue
		report("vent_puff", { "cell": pos, "cells": cells })
		_vent_puff(pos, cells)


## The next tiles the vent at `pos` fills: of its area, with no mist yet,
## nearest first - by the way gas spreads, round walls (not through them,
## nor over the void) - as many as it puffs at once.
func _vent_next_cells(pos: Vector2i) -> Array[Vector2i]:
	var vent: Dictionary = _vents[pos]
	var area: Dictionary = vent["area"]
	var cells: Array[Vector2i] = []
	var seen := { pos: true }
	var queue: Array[Vector2i] = [pos]
	var i := 0
	while i < queue.size() and cells.size() < vent["amount"]:
		var cell := queue[i]
		i += 1
		if area.has(cell) and get_mist(cell) == LevelData.Tile.EMPTY and not is_bridge(cell) and not is_burning(cell):
			cells.append(cell)
		for dir: Vector2i in Grid.DIRECTIONS:
			var next := cell + dir
			if not seen.has(next) and _can_gas_pass(next):
				seen[next] = true
				queue.append(next)
	return cells


## Gas can spread through `cell`: not a wall (or shut gate), not the void.
func _can_gas_pass(cell: Vector2i) -> bool:
	return is_in_bounds(cell) and not is_hole(cell) and get_cell_type(cell) != CellType.HARD_BLOCK


## The vent at `pos` puffs gas onto `cells`.
func _vent_puff(pos: Vector2i, cells: Array) -> void:
	for cell: Vector2i in cells:
		if get_mist(cell) == LevelData.Tile.EMPTY:
			_place_mist(cell, LevelData.Tile.GAS_MIST)
	_connect_tiles()
	if _vents.has(pos):
		(_vents[pos]["node"] as GasVentTile).puff()
	Audio.play(&"vent_puff")


## The gas vent at `pos` goes (its gas stays).
func _remove_vent(pos: Vector2i) -> void:
	var vent: Dictionary = _vents.get(pos, {})
	_vents.erase(pos)
	_connected_tiles.erase(pos)
	if not vent.is_empty() and is_instance_valid(vent["node"]):
		(vent["node"] as Node).queue_free()


## A gas vent can be put down at `cell` (the gas vent item): plain floor -
## no special floor tile, wall or crate there.
func can_place_vent(cell: Vector2i) -> bool:
	if not is_in_bounds(cell) or _connected_tiles.has(cell) or is_bridge(cell) or _gates.has(cell) \
			or is_hole(cell) or _teleporters.has(cell):
		return false
	var cell_type := get_cell_type(cell)
	return cell_type == CellType.EMPTY or cell_type == CellType.BOMB or cell_type == CellType.POWERUP


## Host: the gas vent item - a vent at `cell`, puffing as the item's
## settings say (GameSettings.item_gas_vent_*) for item_gas_vent_time (0:
## for good). False if it can't go there.
func place_item_vent(cell: Vector2i, color: Color) -> bool:
	if not can_place_vent(cell):
		return false
	var data := { "cell": cell, "radius": GameSettings.item_gas_vent_radius,
		"interval": GameSettings.item_gas_vent_interval, "amount": GameSettings.item_gas_vent_amount,
		"life": GameSettings.item_gas_vent_time if GameSettings.item_gas_vent_time > 0.0 else -1.0, "color": color }
	report("vent", data)
	_add_item_vent(data)
	return true


func _add_item_vent(data: Dictionary) -> void:
	_add_vent(data["cell"], 0, float(data["radius"]), float(data["interval"]), int(data["amount"]), 0.0,
		float(data["life"]), data["color"])
	Audio.play(&"vent_place")


# =============================================================================
# STORM MIST
# =============================================================================

## The round is on: lightning can strike in storm mist (host).
func start_storms() -> void:
	storms_running = true
	_storm_wait = -1.0


## Host: every GameSettings.storm_mist_interval (give or take a quarter),
## each storm cloud gets a strike - one per storm_mist_tiles_per_strike of
## its tiles - on random tiles of it (not walls or holes). Each is marked
## for storm_mist_warning first, then the lightning sets one tile alight.
func _update_storms(delta: float) -> void:
	if not storms_running:
		return
	if _storm_wait < 0.0:
		_storm_wait = _next_storm_wait()
	_storm_wait -= delta
	if _storm_wait > 0.0:
		return
	_storm_wait = _next_storm_wait()
	var warning := GameSettings.storm_mist_warning
	for cloud: Array in mist_clouds(LevelData.Tile.STORM_MIST):
		var targets: Array[Vector2i] = []
		for cell: Vector2i in cloud:
			if get_cell_type(cell) != CellType.HARD_BLOCK and not is_hole(cell) and not _storm_targets.has(cell):
				targets.append(cell)
		var strikes := ceili(float(cloud.size()) / maxf(1.0, float(GameSettings.storm_mist_tiles_per_strike)))
		for i in mini(strikes, targets.size()):
			var cell: Vector2i = targets.pop_at(rng.randi_range(0, targets.size() - 1))
			report("storm", { "cell": cell, "warning": warning })
			show_storm_strike(cell, warning).landed.connect(_on_storm_landed)


func _next_storm_wait() -> float:
	return maxf(0.1, GameSettings.storm_mist_interval * rng.randf_range(0.75, 1.25))


## A strike coming down on `cell` in `warning` seconds (just shown, on a
## client: the host's fire follows).
func show_storm_strike(cell: Vector2i, warning: float) -> StormStrike:
	var strike := StormStrike.new()
	strike.setup(cell, warning)
	add_child(strike)
	_storm_targets[cell] = true
	strike.tree_exiting.connect(func() -> void: _storm_targets.erase(cell))
	Audio.play(&"storm_charge")
	return strike


## Host: the lightning lands - fire on that one tile.
func _on_storm_landed(cell: Vector2i) -> void:
	if finishing:
		return
	Audio.play(&"storm_strike")
	shake(6.0)
	report("explosion", { "id": 0, "center": cell, "range": 0 })
	_create_explosion(cell, 0)


## A mist over the cell: it doesn't change the grid (it's over whatever's
## there), only how players fare in it (see Player).
func _place_mist(pos: Vector2i, tile: int) -> void:
	_mists[pos] = tile
	var mist := MistTile.new()
	mist.kind = tile
	mist.position = Grid.grid_to_world_corner(pos)
	add_child(mist)
	_mist_nodes[pos] = mist


func _place_hard_block(pos: Vector2i) -> void:
	_add_tile_node(HardBlockScene, pos)
	grid[pos.x][pos.y] = CellType.HARD_BLOCK


func _place_soft_block(pos: Vector2i) -> void:
	var block: SoftBlock = _add_tile_node(SoftBlockScene, pos)
	block.destroyed.connect(_on_soft_block_destroyed)
	_soft_blocks[pos] = block
	grid[pos.x][pos.y] = CellType.SOFT_BLOCK


func _place_hole(pos: Vector2i) -> void:
	_connected_tiles[pos] = _add_tile_node(HoleScene, pos)
	grid[pos.x][pos.y] = CellType.HOLE
	_hole_positions[pos] = true


func _place_ice(pos: Vector2i) -> void:
	_connected_tiles[pos] = _add_tile_node(IceScene, pos)
	grid[pos.x][pos.y] = CellType.ICE
	_ice_positions[pos] = true


func _place_conveyor(pos: Vector2i, direction: Vector2i) -> void:
	var conveyor: Conveyor = _add_tile_node(ConveyorScene, pos)
	conveyor.set_direction(direction)
	_connected_tiles[pos] = conveyor
	grid[pos.x][pos.y] = _CONVEYOR_CELLS[direction]
	_conveyor_directions[pos] = direction


## Tells holes, ice and conveyors which neighbors they join up with.
func _connect_tiles() -> void:
	for pos: Vector2i in _connected_tiles:
		var tile: Node2D = _connected_tiles[pos]
		if tile is Hole:
			(tile as Hole).set_neighbors(TileConnections.mask_for(pos, _is_pit))
		elif tile is Sticky:
			(tile as Sticky).set_neighbors(TileConnections.mask_for(pos, is_sticky))
		elif tile is WarpTile:
			(tile as WarpTile).set_neighbors(TileConnections.mask_for(pos, is_warp))
		elif tile is Ice:
			(tile as Ice).set_neighbors(TileConnections.mask_for(pos, is_ice))
		elif tile is Conveyor:
			var direction := get_conveyor_direction(pos)
			var feeders := _conveyor_feeders(pos)
			var entry := -direction
			# Fed only from one side (not from behind): the belt curves round.
			if not feeders.has(-direction) and feeders.size() == 1:
				entry = feeders[0]
			_conveyor_entries[pos] = entry
	for pos: Vector2i in _bridges:
		if not _bridges[pos].has("sideways"):  # (a timed one is set going one way)
			_bridges[pos]["sideways"] = _bridge_crosses_sideways(pos)
	for pos: Vector2i in _bridges:
		(_bridges[pos]["node"] as BridgeTile).set_neighbors(TileConnections.mask_for(pos, _is_pit),
			_bridges[pos]["sideways"])
	_link_bridges()
	for pos: Vector2i in _mist_nodes:
		var kind: int = _mists[pos]
		(_mist_nodes[pos] as MistTile).set_neighbors(TileConnections.mask_for(pos,
			func(cell: Vector2i) -> bool: return get_mist(cell) == kind))
	# Ends, once every belt's entry is known.
	for pos: Vector2i in _conveyor_entries:
		var direction := get_conveyor_direction(pos)
		var entry: Vector2i = _conveyor_entries[pos]
		var next := pos + direction
		var end_join := Conveyor.EndJoin.ROLLER
		if get_conveyor_direction(next) != Vector2i.ZERO and get_conveyor_direction(next) != -direction:
			end_join = Conveyor.EndJoin.CONTINUES if get_conveyor_entry(next) == -direction \
				else Conveyor.EndJoin.SIDE
		(_connected_tiles[pos] as Conveyor).connect_belt(entry, _conveyor_feeders(pos).has(entry), end_join)


## The sides of the conveyor at `pos` that another conveyor runs into.
func _conveyor_feeders(pos: Vector2i) -> Array[Vector2i]:
	var sides: Array[Vector2i] = []
	for side in Grid.DIRECTIONS:
		var neighbor: Vector2i = pos + side
		if get_conveyor_direction(neighbor) == -side:
			sides.append(side)
	return sides


func _is_conveyor(cell: int) -> bool:
	return cell == CellType.CONVEYOR_UP or cell == CellType.CONVEYOR_DOWN \
		or cell == CellType.CONVEYOR_LEFT or cell == CellType.CONVEYOR_RIGHT


# =============================================================================
# PRIVATE - SIGNAL HANDLERS
# =============================================================================

## A soft block was destroyed: clear the cell and maybe drop a pickup -
## always one if a lucky player's fire hit it (of the kinds the lucky
## blessing allows - see Powerup.roll_lucky). Past the first, each one more
## (up to GameSettings.crate_max_pickups) is in it with
## crate_extra_pickup_chance: they fly out onto tiles nearby.
func _on_soft_block_destroyed(pos: Vector2i) -> void:
	grid[pos.x][pos.y] = floor_cell_type(pos)  # whatever floor it stood on
	_soft_blocks.erase(pos)
	_splatter.clear_cell(pos)  # stains on the crate go with it
	Audio.play(&"block_break")
	report("block", { "cell": pos, "smashed": _smashing })
	var lucky: bool = _lucky_blocks.has(pos)
	_lucky_blocks.erase(pos)
	if not authority or is_hole(pos):
		return
	if not lucky and rng.randf() >= GameSettings.powerup_drop_chance:
		return
	var roll := func() -> Powerup.Type:
		return Powerup.roll_lucky(rng.randf()) if lucky else Powerup.roll_drop(rng.randf())
	spawn_powerup(pos, roll.call())
	for i in GameSettings.crate_max_pickups - 1:
		if rng.randf() * 100.0 >= GameSettings.crate_extra_pickup_chance:
			break
		throw_powerup(roll.call(), Grid.grid_to_world(pos), _pick_landing_spot_near(pos, pos, CRATE_DROP_RADIUS))


## A power-up was collected or destroyed: clean up tracking.
func _on_powerup_removed(pos: Vector2i) -> void:
	powerups.erase(pos)
	report("powerup_gone", { "cell": pos })
	if is_in_bounds(pos) and grid[pos.x][pos.y] == CellType.POWERUP:
		grid[pos.x][pos.y] = floor_cell_type(pos)


func _on_bomb_exploded(pos: Vector2i, explosion_range: int, bomb: Bomb) -> void:
	if bomb.void_bomb:
		_take_bomb(pos, bomb)
		void_blast(pos, bomb.net_id)
		return
	Log.info(LOG_TAG, "Bomb exploded at %s (range: %d)" % [pos, explosion_range])
	Audio.play_explosion()  # a chain reaction builds into one bigger blast
	report("explosion", { "id": bomb.net_id, "center": pos, "range": explosion_range, "pierce": bomb.pierce,
		"super": bomb.super_bomb })
	if bomb.mega:
		Audio.play(&"mega_explosion")  # (the mega bomb: the biggest boom there is)
	elif bomb.super_bomb:
		Audio.play(&"superbomb_blast")
	if bomb.big and not bomb.mega:
		Audio.play(&"big_explosion")
	# Only clears the cell if it's this bomb's: an airborne bomb (or one
	# stacked under another) must not wipe out the bomb that is registered there.
	_take_bomb(pos, bomb)
	_create_explosion(pos, explosion_range, bomb.pierce, bomb.lucky, bomb.super_bomb)


func _track_bomb_movement(bomb: Bomb) -> void:
	if not bomb.moved.is_connected(_on_bomb_moved):
		bomb.moved.connect(_on_bomb_moved.bind(bomb))


## A kicked bomb moved one tile: update grid and tracking. Flying bombs are
## airborne and only re-enter the grid when they land (on_bomb_landed).
func _on_bomb_moved(old_pos: Vector2i, new_pos: Vector2i, bomb: Bomb) -> void:
	if bomb.is_flying or bomb.has_exploded():
		return

	_take_bomb(old_pos, bomb)
	if is_hole(new_pos):
		Log.info(LOG_TAG, "Kicked bomb fell into hole at %s" % new_pos)
		_drop_bomb_into_hole(bomb, new_pos)
		return
	_put_bomb(new_pos, bomb)

	# A bomb kicked onto a conveyor stops and lets the conveyor take over.
	if get_conveyor_direction(new_pos) != Vector2i.ZERO and not is_switched_off(new_pos):
		bomb.stop_moving()


# =============================================================================
# PRIVATE - EXPLOSIONS
# =============================================================================

## Spreads an explosion from center in the 4 directions. Hard blocks stop it,
## soft blocks are hit but stop it (piercing fire goes on through them),
## power-ups are destroyed and let it through. Crates lucky fire hits drop a
## power-up for sure. Superbomb fire destroys every tile it reaches but the
## void (_obliterate) - a wall too, which stops it like a crate would.
func _create_explosion(center: Vector2i, explosion_range: int, pierce := false, lucky := false,
		superbomb := false) -> void:
	_spawn_explosion_tile(center, center)
	var wrecked := superbomb and _obliterate(center)

	for dir in Grid.DIRECTIONS:
		for i in range(1, explosion_range + 1):
			var pos: Vector2i = center + dir * i
			if not is_in_bounds(pos):
				break

			var cell: int = grid[pos.x][pos.y]
			if superbomb:
				wrecked = _obliterate(pos) or wrecked
			if cell == CellType.HARD_BLOCK:
				if superbomb and get_cell_type(pos) != CellType.HARD_BLOCK:
					_spawn_explosion_tile(pos, center)  # (it's gone: the fire's there now)
					if not pierce:
						break
					continue
				break
			if cell == CellType.SOFT_BLOCK:
				_spawn_explosion_tile(pos, center)
				if lucky:
					_lucky_blocks[pos] = true
				if not pierce:
					break
				continue
			if cell == CellType.POWERUP and powerup_at(pos):
				powerup_at(pos).force_destroy()
			_spawn_explosion_tile(pos, center)
	if wrecked:
		_connect_tiles()


## Superbomb fire on `pos`: every tile there goes - walls, floors (ice, goo,
## belts, arrows, warp fields, pads, launchers), mist - leaving bare floor,
## unless one is SUPERBOMB_PROOF (the void). A crate stays for the fire to
## break as usual (it may drop something); bombs and power-ups stay too.
## Returns true if something went.
func _obliterate(pos: Vector2i) -> bool:
	if not is_in_bounds(pos) or is_hole(pos) or cell_has_flag(pos, LevelData.TileFlag.SUPERBOMB_PROOF):
		return false
	if authority and get_mist(pos) == LevelData.Tile.GAS_MIST:
		ignite_gas(pos)  # (it goes up, rather than being wiped away)
	var was := get_cell_type(pos)
	var had_tiles := was == CellType.HARD_BLOCK or _connected_tiles.has(pos) or _mists.has(pos)
	if not had_tiles:
		return false
	var color: Color = CrumbleEffect.COLORS.get(was, Color("4a5270"))
	_remove_tile_nodes(pos, true)
	if _soft_blocks.has(pos):
		grid[pos.x][pos.y] = CellType.SOFT_BLOCK
	elif bombs.has(pos):
		grid[pos.x][pos.y] = CellType.BOMB
	elif powerups.has(pos):
		grid[pos.x][pos.y] = CellType.POWERUP
	var debris := SmashEffect.new()
	debris.setup(pos, Vector2.ZERO, color)
	add_child(debris)
	return true


func _spawn_explosion_tile(pos: Vector2i, center: Vector2i) -> void:
	if authority and get_mist(pos) == LevelData.Tile.GAS_MIST:
		ignite_gas(pos)
	_blast_centers[pos] = center
	var explosion: Explosion = ExplosionScene.instantiate()
	explosion.authority = authority  # on a client it's only shown
	explosion.setup(pos)
	# "finished", not tree_exiting: the cell must stop burning before a block
	# it was holding back breaks and becomes walkable.
	explosion.finished.connect(_on_explosion_finished.bind(pos))
	add_child(explosion)
	_burning_cells[pos] = _burning_cells.get(pos, 0) + 1


func _on_explosion_finished(pos: Vector2i) -> void:
	_burning_cells[pos] -= 1
	if _burning_cells[pos] <= 0:
		_burning_cells.erase(pos)
		_blast_centers.erase(pos)


## The cell of the bomb whose fire is burning in `pos` (pos itself if none).
func get_blast_center(pos: Vector2i) -> Vector2i:
	return _blast_centers.get(pos, pos)


## Seeds both random streams from one round seed.
func seed_random(round_seed: int) -> void:
	rng.seed = round_seed
	effects_rng.seed = hash([round_seed, "effects"])


## Blood, guts and glitter stains (see GoreBurst).
func get_splatter() -> SplatterLayer:
	return _splatter


## Which way the blast in a burning cell pushes: from its bomb outwards
## (unit vector), or zero in the bomb's own cell or a cell not burning.
func get_blast_direction(pos: Vector2i) -> Vector2:
	if not _blast_centers.has(pos):
		return Vector2.ZERO
	return Vector2(pos - (_blast_centers[pos] as Vector2i)).normalized()


## True while an explosion is burning in the cell.
func is_burning(pos: Vector2i) -> bool:
	return _burning_cells.has(pos)


# =============================================================================
# PRIVATE - PLAYERS & CONVEYORS
# =============================================================================

## What happens to a player is decided by the cell they're in (grid_pos):
## a burning cell kills them, a power-up in the cell is picked up. A ghost
## floats over all of it (but picks things up, with
## GameSettings.blessing_ghost_pickups).
func _apply_cells_to_players() -> void:
	for player in players:
		if not is_instance_valid(player) or not player.is_alive:
			continue
		if player.is_ghost():
			if GameSettings.blessing_ghost_pickups and powerup_at(player.grid_pos):
				_offer_powerup(player, powerup_at(player.grid_pos))
			continue
		if is_burning(player.grid_pos) and not GameSettings.debug_invincible and not player.is_invulnerable() \
				and not player.has_blessing(Player.BlessingType.FORCE_FIELD):
			if _blink_away(player):
				continue
			Log.info(LOG_TAG, "Explosion hit Player %d at %s" % [player.get_player_id(), player.grid_pos])
			kill_player(player, get_blast_direction(player.grid_pos))
		elif powerup_at(player.grid_pos):
			_offer_powerup(player, powerup_at(player.grid_pos))


## Host: every player standing on a launch pad is flung off it (see
## launch_player) - ghosts float over them.
func _launch_players() -> void:
	if _player_launchers.is_empty():
		return
	for player in players:
		if is_instance_valid(player) and player.is_alive and not player.is_ghost() \
				and is_player_launcher(player.grid_pos) and not is_switched_off(player.grid_pos):
			launch_player(player, player.grid_pos)


## Host: the launch pad at `pad` flings `player` high up onto a tile of its
## landing zone (none: anywhere) - see player_launch_target. False if
## there's nowhere to go (they stay - tried again while they're on it).
func launch_player(player: Player, pad: Vector2i) -> bool:
	var target := player_launch_target(player, pad)
	if target == NO_EXIT:
		return false
	_player_landings[target] = player
	_show_player_launch(player, pad, target)
	report("player_launch", { "player": player.get_player_id(), "pad": pad, "target": target })
	return true


func _show_player_launch(player: Player, pad: Vector2i, target: Vector2i) -> void:
	var node: PlayerLaunchPad = _player_launchers.get(pad)
	if is_instance_valid(node):
		node.fire()
	Audio.play(&"launch_pad")
	player.launch_to(pad, target)


## Where the launch pad at `pad` may fling `player`: a tile of its landing
## zone (none: anywhere) they can stand on and drop a bomb - no bomb, no
## other player, not another launch pad or a teleporter pad, nor where
## something else is coming down. With GameSettings.player_launch_safe_landing,
## the safest of them, as a blink picks (blink_target) - any of them only if
## none is safe. NO_EXIT if there's none.
func player_launch_target(player: Player, pad: Vector2i) -> Vector2i:
	var targets: Array[Vector2i] = []
	for cell in launch_targets(pad):
		if not is_player_launcher(cell) and get_teleporter_id(cell) < 0 and not _has_player_at(cell) \
				and not _player_landings.has(cell) and not is_hole(cell):
			targets.append(cell)
	if targets.is_empty():
		return NO_EXIT
	if GameSettings.player_launch_safe_landing:
		var safe := blink_target(player, targets)
		if safe != NO_EXIT:
			return safe
	return targets[rng.randi_range(0, targets.size() - 1)]


## A player flung by a launch pad came down on `cell`.
func on_player_landed(player: Player, cell: Vector2i) -> void:
	if _player_landings.get(cell) == player:
		_player_landings.erase(cell)


## Host: the force field blessing - every bomb but the player's own on the
## tiles round them (3x3) is shot off in a high lob, as from a launcher
## with no landing zone, onto a random tile out of every force field's
## reach (with none, it stays).
func _repel_bombs() -> void:
	var fields: Array[Player] = []
	for player in players:
		if is_instance_valid(player) and player.is_alive and player.has_blessing(Player.BlessingType.FORCE_FIELD):
			fields.append(player)
	if fields.is_empty():
		return
	for player in fields:
		for bomb in ground_bombs():
			if player.is_own_id(bomb.owner_id) or bomb.is_flying or bomb.has_exploded():
				continue
			var offset := bomb.grid_pos - player.grid_pos
			if absi(offset.x) > 1 or absi(offset.y) > 1:
				continue
			var targets := force_field_targets(fields)
			if targets.is_empty():
				return
			var target := targets[rng.randi_range(0, targets.size() - 1)]
			_reserve_lob_landing(target, bomb)
			_take_bomb(bomb.grid_pos, bomb)
			_track_bomb_movement(bomb)
			bomb.lob_to(target, self)
			Audio.play(&"force_field_repel")
			player.show_force_field_push()
			report("force_field", { "player": player.get_player_id() })


## Where a force field may fling a bomb: anywhere a launcher could (see
## launch_targets), but out of reach of every force field in `fields`.
func force_field_targets(fields: Array[Player]) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	for cell in launch_targets(NO_EXIT):
		var near := false
		for player in fields:
			var offset := cell - player.grid_pos
			if absi(offset.x) <= 1 and absi(offset.y) <= 1:
				near = true
				break
		if not near:
			targets.append(cell)
	return targets


## Host: a player who lost a life (Player.kill) comes back - on a safe tile
## like a blink's (blink_target); if there's none yet, a moment later.
func respawn_player(player: Player) -> void:
	if not is_instance_valid(player) or not player.is_respawning:
		return
	var target := blink_target(player)
	if target == NO_EXIT:
		get_tree().create_timer(0.5, false).timeout.connect(respawn_player.bind(player))
		return
	_show_respawn(player, target)
	report("respawn", { "player": player.get_player_id(), "cell": target })


func _show_respawn(player: Player, cell: Vector2i) -> void:
	player.respawn_at(cell)
	var flash := TeleportFlash.new()
	flash.setup(Vector2.ZERO, player.player_color.lightened(0.3), true)
	player.add_child(flash)
	Audio.play(&"player_respawn")


## Host: kills a player where they stand - burnt, eaten by a chomper, stuck
## in a wall - with a random death animation (the body stays until the fire
## is out); `wind` is the way it blows them (ZERO: no way in particular).
func kill_player(player: Player, wind: Vector2) -> void:
	if not player.is_alive:
		return
	player.kill()
	var effect := DeathEffect.for_player(player, self, player.grid_pos, wind)
	add_effect(effect)
	report("death", { "player": player.get_player_id(), "kind": "fire", "cell": player.grid_pos,
		"wind": wind, "style": effect.style, "seed": effect.effect_seed })


## Curses are catching (GameSettings.curses_spread): a cursed player
## touching a player without a curse - their bodies overlapping - passes it
## on, on a full timer of their own (Player.catch_curse). A player who has a
## curse can't be infected. A newly cursed player can pass it on in the same
## moment.
func _spread_curses() -> void:
	if not GameSettings.curses_spread:
		return
	var touching := GameSettings.player_hitbox_size
	for carrier in players:
		if not is_instance_valid(carrier) or not carrier.is_alive or not carrier.has_active_curse() \
				or carrier.is_ghost():
			continue
		for other in players:
			if other == carrier or not is_instance_valid(other) or not other.is_alive \
					or other.has_active_curse() or other.is_ghost() or not other.can_take_curse():
				continue
			if carrier.position.distance_to(other.position) < touching:
				other.catch_curse(carrier)


## Blessings are catching too (GameSettings.blessings_spread), like curses
## (see _spread_curses): a blessed player touching one without a blessing
## passes theirs on, on a full timer of their own (Player.catch_blessing).
## Ghosts neither pass one on nor catch one.
func _spread_blessings() -> void:
	if not GameSettings.blessings_spread:
		return
	var touching := GameSettings.player_hitbox_size
	for carrier in players:
		if not is_instance_valid(carrier) or not carrier.is_alive or not carrier.has_active_blessing() \
				or carrier.is_ghost():
			continue
		for other in players:
			if other == carrier or not is_instance_valid(other) or not other.is_alive \
					or other.has_active_blessing() or other.is_ghost() or not other.can_take_blessing():
				continue
			if carrier.position.distance_to(other.position) < touching:
				other.catch_blessing(carrier)


## Host: a player breathed in poison mist too long (see Player).
func poison_player(player: Player) -> void:
	if not player.is_alive or GameSettings.debug_invincible or player.is_ghost() or player.is_invulnerable():
		return
	Log.info(LOG_TAG, "Poison mist got Player %d at %s" % [player.get_player_id(), player.grid_pos])
	player.kill()
	add_effect(PoisonDeathEffect.for_player(player))
	report("death", { "player": player.get_player_id(), "kind": "poison", "cell": player.grid_pos })


## Plays a death or fall animation (DeathEffect, FallEffect). Newer effects
## are added last, so they draw over older ones that are still playing.
func add_effect(effect: Node2D) -> void:
	_effects.add_child(effect)


## The round is decided: players and bombs stop where they are (bombs
## stop ticking and, out of the physics world, can't be set off), so
## nobody else dies. Everything else carries on (see finishing).
func freeze_round() -> void:
	finishing = true
	for player in players:
		if is_instance_valid(player):
			player.process_mode = Node.PROCESS_MODE_DISABLED
	for child in get_children():
		if child is Bomb:
			child.freeze()


## True while a death or fall animation is playing (bodies lying there count).
func has_death_animations() -> bool:
	return _effects.get_children().any(func(effect: Node) -> bool: return not effect.is_queued_for_deletion())


## Number of death and fall animations still playing.
func get_effect_count() -> int:
	return _effects.get_child_count()


## The bomb is gone from the game right away; a look-alike falls in.
## Every bomb lying on the cell: the one registered there, then any under it.
func bombs_at(pos: Vector2i) -> Array[Bomb]:
	var result: Array[Bomb] = []
	if is_instance_valid(bombs.get(pos)):
		result.append(bombs[pos])
	for item: Variant in _stacked_bombs.get(pos, []):
		if is_instance_valid(item):
			result.append(item)
	return result


## Every bomb lying on the ground - stacked ones too (what players bump into).
func ground_bombs() -> Array[Bomb]:
	var result: Array[Bomb] = []
	for item: Variant in bombs.values():
		if is_instance_valid(item):
			result.append(item)
	for stack: Array in _stacked_bombs.values():
		for item: Variant in stack:
			if is_instance_valid(item):
				result.append(item)
	return result


## Puts a bomb on the grid at `pos` - under the one already there, if there
## is one (see _stacked_bombs).
func _put_bomb(pos: Vector2i, bomb: Bomb) -> void:
	var top: Variant = bombs.get(pos)
	if top == bomb:
		return
	if is_instance_valid(top) and not (top as Bomb).has_exploded():
		var stack: Array = _stacked_bombs.get_or_add(pos, [])
		if bomb not in stack:
			stack.append(bomb)
		return
	bombs[pos] = bomb
	if is_in_bounds(pos):
		grid[pos.x][pos.y] = CellType.BOMB


## Takes a bomb off the grid at `pos` (if it's there); the next bomb under
## it, if any, takes the cell.
func _take_bomb(pos: Vector2i, bomb: Bomb) -> void:
	var stack: Array = _stacked_bombs.get(pos, [])
	if bomb in stack:
		stack.erase(bomb)
	elif bombs.get(pos) == bomb:
		bombs.erase(pos)
		while not stack.is_empty():
			var next: Variant = stack.pop_front()
			if is_instance_valid(next) and not (next as Bomb).has_exploded():
				bombs[pos] = next
				break
	else:
		return
	if stack.is_empty():
		_stacked_bombs.erase(pos)
	if not bombs.has(pos) and is_in_bounds(pos) and grid[pos.x][pos.y] == CellType.BOMB:
		grid[pos.x][pos.y] = CellType.POWERUP if powerups.has(pos) else floor_cell_type(pos)


func _drop_bomb_into_hole(bomb: Bomb, hole: Vector2i) -> void:
	Audio.play(&"bomb_fall")
	report("bomb_fell", { "id": bomb.net_id, "cell": hole })
	add_effect(FallEffect.for_bomb(bomb, hole, bomb.get_color()))
	bomb.queue_free()


## True if a living player is in the cell (it's their grid_pos) - ghosts
## don't count, bombs go through them. Moving freely, a bomb sliding into a
## cell next to one can end up overlapping part of them - see
## Player._update_passable_bombs for what happens then.
func _has_player_at(pos: Vector2i) -> bool:
	for player in players:
		if player.is_alive and player.grid_pos == pos and not player.is_ghost():
			return true
	return false


## Conveyors act like a belt that is always running: a bomb on a conveyor
## is pushed to the next tile as soon as it has settled in its cell. Each push
## takes conveyor_move_interval, so a bomb travels one tile per interval, and a
## kicked or thrown bomb carries straight on without pausing. Every bomb has
## its own timing (Bomb.is_settled), so there are no random waits.
func _process_conveyors() -> void:
	# Collect first, then move, so a bomb is never pushed twice in one tick.
	var moves: Array[Dictionary] = []
	for pos: Vector2i in bombs.keys():
		var direction := get_conveyor_direction(pos)
		if direction == Vector2i.ZERO or is_switched_off(pos):
			continue
		var bomb: Bomb = bombs[pos]
		if not bomb.is_settled():
			continue
		var target := pos + direction
		if _can_conveyor_move_bomb_to(target):
			moves.append({ "bomb": bomb, "from": pos, "to": target })

	for move in moves:
		_conveyor_move_bomb(move["bomb"], move["from"], move["to"])


## Bombs lying still on arrows are kicked their way; on a teleporter pad
## (that they didn't just arrive on) they go to its twin.
func _process_special_floors() -> void:
	for pos: Vector2i in bombs.keys():
		var entry: Variant = bombs.get(pos)
		if not is_instance_valid(entry):
			bombs.erase(pos)  # (never expected - but never trip over a gone bomb)
			continue
		var bomb: Bomb = entry
		if not bomb.is_settled():
			continue
		var arrow := get_arrow_direction(pos)
		if is_launcher(pos):
			if not is_switched_off(pos):
				launch_bomb(bomb, pos)
		elif arrow != Vector2i.ZERO:
			if can_bomb_move_to(pos + arrow):
				kick_bomb(pos, arrow)
		elif bomb_teleporter_id(pos) >= 0 and bomb.arrived_at != pos:
			var exit := passage_exit(pos, pos, Vector2i.ZERO, true)
			if exit != NO_EXIT:
				_track_bomb_movement(bomb)
				bomb.teleport_to(exit, self, bomb.position, Grid.grid_to_world(exit))


func _can_conveyor_move_bomb_to(pos: Vector2i) -> bool:
	if not is_in_bounds(pos):
		return false
	var cell: int = grid[pos.x][pos.y]
	if cell == CellType.HARD_BLOCK or cell == CellType.SOFT_BLOCK or cell == CellType.BOMB:
		return false
	return not _has_player_at(pos)


func _conveyor_move_bomb(bomb: Bomb, from_pos: Vector2i, to_pos: Vector2i) -> void:
	if is_hole(to_pos):
		Log.debug(LOG_TAG, "Conveyor pushed bomb into hole at %s" % to_pos)
		_take_bomb(from_pos, bomb)
		_drop_bomb_into_hole(bomb, to_pos)
		return

	# It's on the next tile once it's halfway there (see Bomb.move_to_cell):
	# _on_bomb_moved moves it on the grid then.
	_track_bomb_movement(bomb)
	bomb.move_to_cell(to_pos, GameSettings.conveyor_move_interval, -1.0, false, self)
	# Carried into a warp field: out the other side once it's in.
	if is_warp(to_pos) and not is_warp(from_pos):
		bomb.pass_through_later(to_pos, from_pos, to_pos - from_pos, GameSettings.conveyor_move_interval, self)


func _create_splatter() -> SplatterLayer:
	var layer := SplatterLayer.new()
	layer.name = "Splatter"
	layer.arena = self
	add_child(layer)
	return layer


# =============================================================================
# ONLINE - see GameSync
# =============================================================================

## Tells other machines (online, on the host) that something happened.
func report(kind: String, data: Dictionary) -> void:
	if authority:
		happened.emit(kind, data)


func get_player_by_id(player_id: int) -> Player:
	for player in players:
		if is_instance_valid(player) and player.get_player_id() == player_id:
			return player
	return null


## Client: shows something that happened on the host (see report).
func apply_event(kind: String, data: Dictionary) -> void:
	match kind:
		"bomb":
			var bomb: Bomb = BombScene.instantiate()
			bomb.authority = false
			bomb.fuse_time = data["fuse"]
			bomb.setup(data["cell"], data["range"])
			bomb.set_color(data["color"])
			bomb.owner_id = data.get("owner", 0)
			var bomber := get_player_by_id(bomb.owner_id)
			if bomber:
				bomber.stop_idling()  # (they placed it: not dancing)
			bomb.super_bomb = data.get("super", false)
			bomb.remote = data.get("remote", false)
			bomb.void_bomb = data.get("void", false)
			bomb.net_id = data["id"]
			bomb.replica_target = bomb.position
			add_child(bomb)
			_replica_bombs[bomb.net_id] = bomb
		"explosion":
			_remove_replica_bomb(data["id"])
			_create_explosion(data["center"], data["range"], data.get("pierce", false), false, data.get("super", false))
		"void_blast":
			_remove_replica_bomb(data["id"])
			void_blast(data["center"])
		"bomb_fell":
			var bomb: Bomb = _replica_bombs.get(data["id"])
			if is_instance_valid(bomb):
				add_effect(FallEffect.for_bomb(bomb, data["cell"], bomb.get_color()))
			_remove_replica_bomb(data["id"])
		"block":
			var block: SoftBlock = _soft_blocks.get(data["cell"])
			if is_instance_valid(block):
				if data.get("smashed", false):
					_add_smash_effect(data["cell"])
				block.destroy()
		"bomb_defused":
			var defused: Bomb = _replica_bombs.get(data["id"])
			_replica_bombs.erase(data["id"])
			if is_instance_valid(defused):
				defused.defuse()
		"powerup_magnet":
			var magnet := get_player_by_id(data["player"])
			var pulled := _take_shown_powerup(data["cell"]) if magnet else null
			if pulled:
				_magnetize(pulled, magnet)
		"powerup":
			spawn_powerup(data["cell"], data["type"])
		"void":
			make_void(data["cell"])
		"gas":
			ignite_gas(data["cell"])
		"gas_back":
			_put_gas_back(data["cells"])
		"button":
			_show_button(data["cell"], data["pressed"], data["on"], data["timer"])
		"channel":
			_set_channel(data["channel"], data["on"])
		"gate":
			if _gates.has(data["cell"]):
				_set_gate(data["cell"], data["open"])
		"vent":
			_add_item_vent(data)
		"vent_puff":
			_vent_puff(data["cell"], data["cells"])
		"vent_gone":
			_remove_vent(data["cell"])
		"storm":
			show_storm_strike(data["cell"], data["warning"])
		"spawner":
			if _spawners.has(data["cell"]):
				_apply_spawner_steps(data["cell"], data["steps"])
		"bridge_crack":
			if _bridges.has(data["cell"]):
				_crack_bridge(data["cell"], data["time"])
		"bridge":
			if _bridges.has(data["cell"]):
				if data["up"]:
					_raise_bridge(data["cell"], data["time"])
				else:
					_drop_bridge(data["cell"], data["time"])
		"launch":
			show_launch(data["cell"])
		"teleport":
			var traveller: Node2D = get_player_by_id(data["player"]) if data["player"] else _replica_bombs.get(data["bomb"])
			show_teleport(data["from"], data["to"], traveller, data.get("bounces", PackedVector2Array()))
		"powerup_gone":
			var gone := _take_shown_powerup(data["cell"])
			if gone:
				gone.queue_free()
			_on_powerup_removed(data["cell"])
		"powerup_knock":
			var knocked := _take_shown_powerup(data["cell"]) if data["cell"] != NO_EXIT else null
			if not knocked:
				knocked = _new_flying_powerup(data["type"], data["from"])
			_fly_powerup(knocked, data["to"])
		"death":
			_apply_death(data)
		"respawn":
			var player := get_player_by_id(data["player"])
			if player:
				_show_respawn(player, data["cell"])
		"force_field":
			var player := get_player_by_id(data["player"])
			if player:
				player.show_force_field_push()
		"airdrop":
			airdrops.apply_event(data)
		"clone":
			var source := get_player_by_id(data["source"])
			if source and not get_player_by_id(data["id"]):
				_add_clone(source, data["cell"], data["id"])
		"player_launch":
			var player := get_player_by_id(data["player"])
			if player:
				_show_player_launch(player, data["pad"], data["target"])
		"corpse_hit":
			for effect in _effects.get_children():
				if effect is CorpseEffect and is_instance_valid(effect._player) \
						and effect._player.get_player_id() == data["player"]:
					(effect as CorpseEffect).apply_hit(data["style"], data["seed"])
					break
		_:
			if gadgets:
				gadgets.apply_event(kind, data)  # (an item's doing)


## Host: where every bomb is ({id: [position, height above ground, flying]}).
func bomb_snapshot() -> Dictionary:
	var result := {}
	for child in get_children():
		if child is Bomb and not child.is_queued_for_deletion() and child.net_id > 0:
			var bomb := child as Bomb
			result[bomb.net_id] = [bomb.position, bomb.get_height(), bomb.is_flying]
	return result


## Client: moves the bombs to where the host says.
func apply_bomb_snapshot(data: Dictionary) -> void:
	for id: int in data:
		var bomb: Bomb = _replica_bombs.get(id)
		if is_instance_valid(bomb):
			if bomb.position.distance_to(data[id][0]) > Grid.TILE_SIZE * 1.5:
				bomb.position = data[id][0]  # teleported: don't glide across the arena
			bomb.replica_target = data[id][0]
			bomb.set_height(data[id][1])
			bomb.is_flying = data[id][2]


func _remove_replica_bomb(id: int) -> void:
	var bomb: Bomb = _replica_bombs.get(id)
	_replica_bombs.erase(id)
	if is_instance_valid(bomb):
		bomb.queue_free()


func _apply_death(data: Dictionary) -> void:
	var player := get_player_by_id(data["player"])
	if not player:
		return
	match data["kind"]:
		"fire":
			player.kill()
			add_effect(DeathEffect.create_for(data["style"], player, self, data["cell"], data["wind"], data["seed"]))
		"hole":
			player.kill(true)
			add_effect(FallEffect.for_player(player, data["cell"]))
		"poison":
			player.kill()
			add_effect(PoisonDeathEffect.for_player(player))
		"left":
			player.leave_round()
