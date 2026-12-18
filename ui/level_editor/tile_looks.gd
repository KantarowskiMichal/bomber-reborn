class_name TileLooks
extends Node
## Pictures of tiles as they look in the game, for the level editor (its
## canvas and palette): each tile kind is drawn once by the game's own tile
## node (a crate, a belt, a teleporter pad in its color, a power-up's badge,
## a mist...) in a small off-screen viewport, and that picture is reused.
##
## A picture is ready a frame after it's first asked for: `updated` is
## emitted then, so whoever draws with it can draw again.

## New pictures have been drawn.
signal updated

const HardBlockScene := preload("res://game/tiles/hard_block.tscn")
const SoftBlockScene := preload("res://game/tiles/soft_block.tscn")
const HoleScene := preload("res://game/tiles/hole.tscn")
const IceScene := preload("res://game/tiles/ice.tscn")
const ConveyorScene := preload("res://game/tiles/conveyor.tscn")
const PowerupScene := preload("res://game/powerup/powerup.tscn")
## The plain floor every cell has under it.
const FLOOR_TEXTURE := ArenaFloor.FLOOR_TEXTURE

## Look key -> the viewport drawing it.
var _viewports: Dictionary = {}
var _update_pending := false


## The picture of `tile` with its settings (null for EMPTY and spawns,
## which have no look of their own in the game).
func texture_for(tile: int, config: Dictionary = {}) -> Texture2D:
	var key := _key(tile, config)
	if key == "":
		return null
	if not _viewports.has(key):
		_viewports[key] = _make_viewport(tile, config)
	return (_viewports[key] as SubViewport).get_texture()


static func _key(tile: int, config: Dictionary) -> String:
	if tile == LevelData.Tile.EMPTY or LevelData.is_spawn(tile):
		return ""
	if tile == LevelData.Tile.TELEPORTER:
		return "teleporter:%s" % config.get("color", "")
	if tile == LevelData.Tile.POWERUP:
		return "powerup:%d" % int(config.get("type", 0))
	if LevelData.is_bridge(tile):
		return "bridge:%d:%s:%s" % [tile, config.get("style", ""), config.get("vertical", false)]
	if tile == LevelData.Tile.BUTTON:
		return "button:%s:%s:%s" % [config.get("channel", 1), config.get("mode", "hold"), config.get("style", "")]
	if tile == LevelData.Tile.GATE:
		return "gate:%s:%s" % [config.get("channel", 1), config.get("style", "")]
	return str(tile)


func _make_viewport(tile: int, config: Dictionary) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * Grid.TILE_SIZE
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	for node in _tile_nodes(tile, config):
		viewport.add_child(node)
	if not _update_pending:
		_update_pending = true
		_announce_update.call_deferred()
	return viewport


## Tells the users once the viewports asked for this frame are drawn.
func _announce_update() -> void:
	await RenderingServer.frame_post_draw
	_update_pending = false
	updated.emit()


## The game's nodes that draw the tile (as the Arena builds them), at (0, 0).
static func _tile_nodes(tile: int, config: Dictionary) -> Array[Node]:
	config = LevelData.default_config(tile).merged(config, true)
	match tile:
		LevelData.Tile.HARD_BLOCK:
			return [HardBlockScene.instantiate()]
		LevelData.Tile.SOFT_BLOCK:
			return [SoftBlockScene.instantiate()]
		LevelData.Tile.HOLE:
			return [HoleScene.instantiate()]
		LevelData.Tile.ICE:
			return [IceScene.instantiate()]
		LevelData.Tile.STICKY:
			return [Sticky.new()]
		LevelData.Tile.WARP:
			return [WarpTile.new()]
		LevelData.Tile.BOMB_SPAWNER:
			return [BombSpawnerTile.new()]
		LevelData.Tile.GAS_VENT:
			return [GasVentTile.new()]
		LevelData.Tile.BUTTON:
			var button := ButtonTile.new()
			button.channel = int(config["channel"])
			button.mode = String(config["mode"])
			button.style = String(config["style"])
			return [button]
		LevelData.Tile.GATE:
			var gate := GateTile.new()
			gate.channel = int(config["channel"])
			gate.style = String(config["style"])
			return [gate]
		LevelData.Tile.BRITTLE_BRIDGE, LevelData.Tile.TIMED_BRIDGE:
			var bridge := BridgeTile.new()
			bridge.setup(tile, Vector2i.ZERO, config["style"])
			bridge.crosses_sideways = not config.get("vertical", false)
			bridge.set_state(true)
			return [bridge]
		LevelData.Tile.LAUNCHER:
			return [LauncherTile.new()]
		LevelData.Tile.PLAYER_LAUNCHER:
			return [PlayerLaunchPad.new()]
		LevelData.Tile.TELEPORTER:
			var pad := Teleporter.new()
			pad.setup(int(config["id"]), Color(config["color"]))
			return [pad]
		LevelData.Tile.POWERUP:
			var powerup: Powerup = PowerupScene.instantiate()
			var type := int(config["type"])
			powerup.setup(Vector2i.ZERO, (type if Powerup.INFO.has(type) else 0) as Powerup.Type)
			return [powerup]
		LevelData.Tile.SPEED_MIST, LevelData.Tile.POISON_MIST, LevelData.Tile.DAZE_MIST, \
				LevelData.Tile.GAS_MIST, LevelData.Tile.STORM_MIST:
			var mist := MistTile.new()
			mist.kind = tile
			return [mist]
	if LevelData.is_conveyor(tile):
		var conveyor: Conveyor = ConveyorScene.instantiate()
		conveyor.set_direction(LevelData.CONVEYOR_DIRECTIONS[tile])
		var arrows := ConveyorArrows.new()
		arrows.conveyors.append(conveyor)
		return [conveyor, arrows]
	if LevelData.is_arrow(tile):
		var arrow := ArrowTile.new()
		arrow.set_direction(LevelData.ARROW_DIRECTIONS[tile])
		return [arrow]
	return []
