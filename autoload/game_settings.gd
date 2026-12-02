extends Node
## Player-adjustable settings, persisted to user://settings.cfg.
##
## Autoloaded as "GameSettings" (see Project > Project Settings > Globals), so any
## script can read e.g. GameSettings.bomb_fuse_time.
##
## To add a new setting:
##   1. add a var below,
##   2. add its default to DEFAULTS (this is what makes it saved/loaded/reset),
##   3. optionally expose it in ui/settings_menu/settings_menu.gd.

const SETTINGS_PATH := "user://settings.cfg"
const SECTION := "settings"

enum MovementMode {
	SNAP,    ## Jump tile to tile.
	SMOOTH,  ## Tile to tile, with the sprite interpolated between tiles.
	FREE,    ## Continuous pixel movement with wall sliding.
}

## Every persisted setting and its default value. Keys are property names.
const DEFAULTS := {
	# Movement & visuals
	"movement_mode": MovementMode.SNAP,
	"player_hitbox_size": 36.0,
	# Timing
	"bomb_fuse_time": 2.0,
	"bomb_move_delay": 0.15,
	"bomb_fly_delay": 0.12,
	"bomb_throw_distance": 4,
	"conveyor_move_interval": 0.3,
	"player_move_cooldown": 0.12,
	"curse_duration": 10.0,
	# Arena generation
	"soft_block_spawn_chance": 0.7,
	"powerup_drop_chance": 0.3,
	# Player starting stats (classic rules: one bomb, short fire, no abilities)
	"starting_max_bombs": 1,
	"starting_bomb_range": 1,
	"starting_has_kick": false,
	"starting_has_throw": false,
	# Level picked in the level browser for Quick Game ("" = procedural)
	"custom_level_path": "",
}

var movement_mode: MovementMode = DEFAULTS.movement_mode
## Diameter of the player's circular hitbox, in pixels.
var player_hitbox_size: float = DEFAULTS.player_hitbox_size

var bomb_fuse_time: float = DEFAULTS.bomb_fuse_time
## Seconds per tile for a kicked bomb.
var bomb_move_delay: float = DEFAULTS.bomb_move_delay
## Seconds per tile for a thrown bomb.
var bomb_fly_delay: float = DEFAULTS.bomb_fly_delay
## Tiles a thrown bomb travels.
var bomb_throw_distance: int = DEFAULTS.bomb_throw_distance
## Seconds between conveyor pushes.
var conveyor_move_interval: float = DEFAULTS.conveyor_move_interval
## Seconds between grid steps while a direction is held.
var player_move_cooldown: float = DEFAULTS.player_move_cooldown
var curse_duration: float = DEFAULTS.curse_duration

var soft_block_spawn_chance: float = DEFAULTS.soft_block_spawn_chance
var powerup_drop_chance: float = DEFAULTS.powerup_drop_chance

var starting_max_bombs: int = DEFAULTS.starting_max_bombs
var starting_bomb_range: int = DEFAULTS.starting_bomb_range
var starting_has_kick: bool = DEFAULTS.starting_has_kick
var starting_has_throw: bool = DEFAULTS.starting_has_throw

var custom_level_path: String = DEFAULTS.custom_level_path


func _ready() -> void:
	load_settings()


func save_settings(path: String = SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	for key: String in DEFAULTS:
		cfg.set_value(SECTION, key, get(key))
	return cfg.save(path)


func load_settings(path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for key: String in DEFAULTS:
		if cfg.has_section_key(SECTION, key):
			set(key, cfg.get_value(SECTION, key))
		else:
			_load_legacy_key(cfg, key)


## Restores gameplay settings. The selected level is kept - it's a choice, not a tuning value.
func reset_to_defaults() -> void:
	for key: String in DEFAULTS:
		if key != "custom_level_path":
			set(key, DEFAULTS[key])


## Older versions stored keys in UPPER_CASE (and the level path in a [state]
## section). Read those so existing settings files keep working.
func _load_legacy_key(cfg: ConfigFile, key: String) -> void:
	var legacy_key := key.to_upper()
	for section in ["settings", "state"]:
		if cfg.has_section_key(section, legacy_key):
			set(key, cfg.get_value(section, legacy_key))
			return
