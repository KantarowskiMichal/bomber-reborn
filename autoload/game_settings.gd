extends Node
## Player-adjustable settings, persisted to user://settings.cfg.
##
## Autoloaded as "GameSettings" (see Project > Project Settings > Globals), so any
## script can read e.g. GameSettings.bomb_fuse_time.
##
## To add a new setting:
##   1. add a var below,
##   2. add its default to DEFAULTS (this is what makes it saved/loaded/reset),
##   3. add it to one of the two settings menus in
##      ui/settings_menu/settings_catalog.gd: the player's own settings
##      (USER) or the match rules (MATCH).

## Emitted when master_volume, music_volume or sfx_volume changes.
signal volume_changed
## Emitted when window_mode, window_resolution or aspect_ratio changes.
signal graphics_changed
## Emitted when void_look changes.
signal void_look_changed
## Emitted when touch_stick_side changes.
signal touch_stick_side_changed

const SETTINGS_PATH := "user://settings.cfg"
## False while the tests run: the player's own settings file is left alone.
var save_to_user_file := true
const SECTION := "settings"

## A cursed player touches another curse (curse_when_cursed):
enum CurseWhenCursed {
	STACK,              ## Picks it up: both curses at once.
	IGNORE,             ## Leaves it lying there.
	REPLACE,            ## Picks it up instead of the old one.
	KNOCK_AWAY,         ## Leaves it - knocked away to a random tile.
	REPLACE_KNOCK_OLD,  ## Picks it up; the old one is knocked away to a random tile.
}

## An explosion hits a curse lying on the floor (curse_when_blasted):
enum CurseWhenBlasted {
	DESTROY,     ## It burns up, like any power-up.
	UNAFFECTED,  ## Nothing happens to it.
	KNOCK_AWAY,  ## Knocked away to a random tile.
}

## A player who can't take a curse or blessing touches it (see
## blessed_ignore_curses, cursed_ignore_blessings):
enum ImperviousTouch {
	LEAVE,       ## It stays where it is.
	KNOCK_AWAY,  ## It's knocked away to a random tile.
	DESTROY,     ## It burns up.
}

## A player holding an item touches another one (item_when_holding):
enum ItemWhenHolding {
	IGNORE,             ## Leaves it lying there.
	REPLACE,            ## Takes it; the old one is gone.
	KNOCK_AWAY,         ## Leaves it - knocked away to a random tile.
	REPLACE_KNOCK_OLD,  ## Takes it; the old one is knocked away to a random tile.
}

## How someone else's land mine looks on a screen shared by several
## players (mine_shared_look) - they can't be hidden from those players.
enum MineLook {
	FAINT,  ## A faint outline, blending in.
	FULL,   ## Plain to see.
}

## Where bombs show the tiles their fire will reach, before they go off (see
## BlastWarning) - so a bomb off the screen can't kill without a warning.
enum BlastWarning {
	OFF,
	EXTRA_LARGE,  ## ...on extra large levels (LevelData.extra_large).
	ALWAYS,
}

## A clone (Player.clones) is lost with another body still in: the
## power-ups it had that the others don't (see Arena._on_body_lost)...
enum CloneLostPowers {
	LOST,        ## ...are gone with it.
	OTHER_COPY,  ## ...go to another body (a random one) - what that one hasn't got.
	SCATTER,     ## ...fly off near where it died - what no other body has.
}

## A player dies (death_drops): the power-ups they picked up...
enum DeathDrops {
	NONE,     ## ...disappear with them.
	SCATTER,  ## ...fly off (a share, death_drop_percent) onto tiles within
	          ## death_drop_radius of where they died (0: anywhere).
}

## A pickup every player starts each round with (start_curse,
## start_blessing, start_item): none, a random one (by the crates' chances),
## or - any other value - that Powerup.Type.
const START_NONE := -1
const START_RANDOM := -2

## Where the player HUDs are shown.
## What the shockwave item does to the bombs round the player (see Gadgets.shockwave).
enum ShockwavePush {
	KICK,   ## Slide away along the ground.
	THROW,  ## Fly away (bomb_throw_distance tiles) - over crates.
	LOB,    ## Shot high, over everything, onto the farthest free tile away within bomb_throw_distance.
}

## Extra large levels, a player with clones (see GameCamera.follow): what the
## camera following them does.
enum CloneCamera {
	FRAME_BOTH,       ## Keeps every body on the screen, zooming out (so far, then favours the original).
	FOLLOW_ORIGINAL,  ## Stays on the original (an arrow at the edge points to each clone off it).
	SPLIT_SCREEN,     ## The screen splits: the original on the left, a clone on the right.
}

## The game's language (language). SYSTEM: Polish if the computer is set
## to it, else English.
enum Language {
	SYSTEM,
	ENGLISH,
	POLISH,
}

## The locale each Language is in (SYSTEM: worked out - see locale_for).
const LANGUAGE_LOCALES := { Language.ENGLISH: "en", Language.POLISH: "pl" }

enum HudPosition {
	ABOVE_PLAYER,    ## Follows each player around the arena.
	SCREEN_CORNERS,  ## A fixed panel per player beside the arena.
}

## How the void (holes) looks (void_look) - see Hole.
enum VoidLook {
	STARFIELD,       ## Deep space, stars drifting in it.
	GLOWING_EDGE,    ## Dark, a purple glow pulsing round its edge.
	RECEDING_WALLS,  ## A shaft, rings sliding down its walls.
	PLAIN,           ## A plain dark pit.
}

## Which side of the screen the touch controls' movement stick is on
## (touch_stick_side) - the buttons are on the other - see TouchControls.
enum TouchStickSide { RIGHT, LEFT }

## Every persisted setting and its default value. Keys are property names.
const DEFAULTS := {
	# Movement & visuals
	"player_hitbox_size": 52.0,
	# Timing
	"bomb_fuse_time": 3.0,
	"bomb_blast_warning": BlastWarning.EXTRA_LARGE,
	"bomb_reload_time": 3.0,
	"blocks_break_when_fire_ends": true,
	"explosion_duration": 0.5,
	"bomb_move_delay": 0.15,
	"bomb_fly_delay": 0.12,
	"bomb_throw_distance": 4,
	"conveyor_move_interval": 0.3,
	"curse_speed_duration": 10.0,
	"curse_invert_duration": 10.0,
	"curse_bombs_duration": 5.0,
	"curse_blind_duration": 8.0,
	"curse_emp_duration": 5.0,
	"curse_sluggish_duration": 5.0,
	"curse_slippery_duration": 8.0,
	"curse_autorun_duration": 6.0,
	"curse_slow_reload_duration": 10.0,
	"curse_leaky_duration": 10.0,
	"curse_paranoia_duration": 12.0,
	"curse_speed_weight": 15,
	"curse_invert_weight": 12,
	"curse_bombs_weight": 10,
	"curse_blind_weight": 9,
	"curse_emp_weight": 9,
	"curse_sluggish_weight": 9,
	"curse_slippery_weight": 8,
	"curse_autorun_weight": 7,
	"curse_slow_reload_weight": 7,
	"curse_leaky_weight": 7,
	"curse_paranoia_weight": 7,
	"curse_sluggish_speed": 1.5,
	"curse_slippery_grip": 0.6,
	"curse_slow_reload_factor": 3.0,
	"curse_leaky_interval": 3.0,
	"curse_blind_radius": 2.5,
	"curse_paranoia_interval": 0.8,
	"curses_spread": true,
	"curse_bombs_thrown": true,
	"curse_bombs_interval": 0.05,
	"curse_when_cursed": CurseWhenCursed.REPLACE_KNOCK_OLD,
	"curse_when_blasted": CurseWhenBlasted.KNOCK_AWAY,
	"death_drops": DeathDrops.SCATTER,
	"death_drop_percent": 100,
	"death_drop_radius": 0.0,
	# Pickups lying on the floor (see Powerup): how long each kind lies
	# there before it vanishes (0 = it stays), how long fire can't burn a
	# new one, what fire does to a plain power-up
	"powerup_lifetime": 0.0,
	"curse_lifetime": 0.0,
	"blessing_lifetime": 0.0,
	"item_lifetime": 0.0,
	"powerup_immunity_time": 0.6,
	"powerup_when_blasted": CurseWhenBlasted.DESTROY,
	# Crates: the most pickups one holds, and the chance of each one more
	"crate_max_pickups": 1,
	"crate_extra_pickup_chance": 25,
	# Plain power-ups: the most anyone can have (0 = no limit); kick, throw
	"max_bombs_cap": 0,
	"bomb_range_cap": 0,
	"speed_powerups_cap": 0,
	"kick_distance": 0,
	"kick_through_players": false,
	"throw_wraps": false,
	# Curses: what shows on whose screen, and their own tuning
	"curse_visions_everyone": false,
	"curse_paranoia_reach": 3,
	"curse_paranoia_fire": 3,
	"curse_blind_softness": 1.0,
	"curse_blind_fade": 3.0,
	"curse_leaky_radius": 2.5,
	"curse_emp_blessings_items": false,
	# Every player starts each round with (START_NONE, START_RANDOM or a
	# Powerup.Type)
	"start_curse": START_NONE,
	"start_blessing": START_NONE,
	"start_item": START_NONE,
	# Blessings (see Player.BlessingType): how long, the rules, which can drop
	"blessed_ignore_curses": false,
	"cursed_ignore_blessings": false,
	"impervious_touch": ImperviousTouch.LEAVE,
	"blessing_when_blessed": CurseWhenCursed.IGNORE,
	"blessing_when_blasted": CurseWhenBlasted.DESTROY,
	"blessing_chomp_weight": 8,
	"blessing_ghost_weight": 8,
	"blessing_max_fire_weight": 8,
	"blessing_frenzy_weight": 8,
	"blessing_pierce_weight": 8,
	"blessing_lucky_weight": 8,
	"blessing_juggernaut_weight": 8,
	"blessing_time_stop_weight": 8,
	"blessing_blink_weight": 8,
	"blessing_magnet_weight": 7,
	"blessing_sapper_weight": 7,
	"blessing_superbomb_weight": 7,
	"blessing_force_field_weight": 7,
	"blessing_chomp_duration": 10.0,
	"blessing_ghost_duration": 10.0,
	"blessing_max_fire_duration": 10.0,
	"blessing_frenzy_duration": 10.0,
	"blessing_pierce_duration": 10.0,
	"blessing_lucky_duration": 10.0,
	"blessing_juggernaut_duration": 10.0,
	"blessing_time_stop_duration": 5.0,
	"blessing_blink_duration": 10.0,
	"blessing_magnet_duration": 10.0,
	"blessing_sapper_duration": 10.0,
	"blessing_superbomb_duration": 10.0,
	"blessing_force_field_duration": 10.0,
	"blessing_magnet_radius": 3.0,
	"blessing_warning_time": 2.0,
	"blessings_spread": false,
	"blessing_blink_charges": 0,
	"blessing_max_fire_range": 0,
	"blessing_frenzy_bombs": 0,
	"blessing_ghost_pickups": false,
	"blessing_chomp_bombs": false,
	"blessing_chomp_eats_bombs": false,
	"blessing_chomp_can_end": true,
	"blessing_lucky_powerups": true,
	"blessing_lucky_curses": false,
	"blessing_lucky_blessings": true,
	"blessing_lucky_items": true,
	# Items (see Player.ItemType): the rules, how likely each, tuning
	"item_when_holding": ItemWhenHolding.IGNORE,
	"item_when_blasted": CurseWhenBlasted.DESTROY,
	"item_mega_bomb_weight": 7,
	"item_laser_weight": 7,
	"item_orbital_weight": 7,
	"item_panic_weight": 7,
	"item_teleport_weight": 6,
	"item_remote_bomb_weight": 6,
	"item_mine_weight": 6,
	"item_swap_weight": 6,
	"item_shockwave_weight": 6,
	"item_curse_grenade_weight": 6,
	"item_decoy_weight": 6,
	"item_portal_weight": 6,
	"item_smoke_weight": 6,
	"item_void_bomb_weight": 6,
	"item_supply_drop_weight": 6,
	"item_gas_vent_weight": 6,
	"item_aim_time": 5.0,
	"item_orbital_aim_speed": 7.0,
	"item_teleport_aim_speed": 7.0,
	"item_uses": 1,
	"item_capacity": 1,
	"item_drop_on_death": true,
	"item_orbital_warning": 0.35,
	"item_orbital_stagger": 0.12,
	"item_decoy_straightness": 70,
	"item_remote_bomb_fuse": 0.0,
	"item_portals_carry_bombs": true,
	"item_laser_time": 6.0,
	"item_laser_warning": 0.4,
	"item_mega_bomb_fuse": 0.0,
	"item_remote_bomb_range": 0,
	"item_void_bomb_size": 1,
	"item_supply_drop_count": 3,
	"item_gas_vent_time": 15.0,
	"item_gas_vent_interval": 0.5,
	"item_gas_vent_amount": 1,
	"item_gas_vent_radius": 2.5,
	"item_decoy_speed": 3.0,
	"item_laser_speed": 4.0,
	"item_laser_grip": 1.0,
	"item_orbital_delay": 1.0,
	"item_orbital_missiles": 6,
	"item_orbital_radius": 1.5,
	"item_orbital_range": 1,
	"item_panic_grace": 1.5,
	"item_mine_range": 2,
	"item_mine_hurts_owner": true,
	"item_mine_shared_look": MineLook.FAINT,
	"item_swap_time": 0.25,
	"item_swap_grace": 3.5,
	"item_shockwave_radius": 3.0,
	"item_shockwave_push": ShockwavePush.KICK,
	"item_decoy_time": 8.0,
	"item_portal_time": 30.0,
	"item_smoke_radius": 4.0,
	"item_smoke_time": 6.0,
	"blessing_time_stop_slowdown": 50,
	# Speeds, in tiles per second
	"player_speed": 3.0,
	"speed_powerup_bonus": 1.0,
	"curse_speed": 15.0,
	"conveyor_player_push": 1.5,
	"sticky_slowdown": 50.0,
	"sticky_bomb_slowdown": 100.0,
	"teleporter_resend_time": 3.0,
	"player_launch_safe_landing": true,
	# Mists (see Player): speed mist's boost and how long it lasts after
	# leaving; how long poison mist takes to kill, and to recover from fully
	"speed_mist_boost": 60.0,
	"speed_mist_linger": 2.0,
	"poison_mist_time": 3.0,
	"poison_recovery_time": 3.0,
	# Daze mist: how long controls stay turned around after leaving it.
	# Gas mist: how long a burnt-out cloud takes to come back (0 = never).
	# Storm mist: time between strikes (give or take a quarter), the warning
	# before one lands, and a cloud's strikes - one per this many tiles.
	"daze_mist_delay": 1.0,
	"daze_mist_linger": 1.0,
	"gas_mist_regrow": 0.0,
	"storm_mist_interval": 4.0,
	"storm_mist_warning": 1.0,
	"storm_mist_tiles_per_strike": 12,
	# Bridges (see Arena's bridges; a bridge in a level can have its own):
	# a brittle bridge gives way this long after someone steps on it, and
	# grows back (if it does) after regrow_time; a timed bridge is up for
	# up_time, then gone for down_time, over and over.
	"brittle_bridge_delay": 0.75,
	"brittle_bridge_regrows": true,
	"brittle_bridge_regrow_time": 6.0,
	"timed_bridge_up_time": 4.0,
	"timed_bridge_down_time": 2.5,
	# Bomb spawners' bombs (a spawner in a level can have its own): their
	# fire range and fuse (s).
	"bomb_spawner_range": 2,
	"bomb_spawner_fuse": 2.5,
	# Display
	"show_player_hud": true,
	"show_round_clock": true,
	"player_hud_position": HudPosition.ABOVE_PLAYER,
	"bomb_fuse_animation": true,
	"void_look": VoidLook.STARFIELD,
	# Touch controls
	"touch_stick_side": TouchStickSide.RIGHT,
	# Death animations (explosions): relative chance of each, see DeathEffect
	"death_weight_dust": 20,
	"death_weight_ghost": 20,
	"death_weight_shatter": 20,
	"death_weight_melt": 20,
	"death_weight_blast_off": 20,
	"death_weight_launch": 20,
	"death_weight_gore": 20,
	"bodies_stay": false,
	"gore_family_friendly": false,
	"language": Language.SYSTEM,
	# Round start
	"round_countdown": true,
	"finish_death_animations": true,
	# Round end
	"draw_window": 0.5,
	"draw_awards_points": false,
	# Sudden death (see SuddenDeath): when it starts, and how likely each scenario is
	"sudden_death_time": 60.0,
	"sudden_death_weight_bombs": 20,
	"sudden_death_weight_missiles": 20,
	"sudden_death_weight_void": 20,
	"sudden_death_weight_snail": 20,
	"sudden_death_weight_tag": 20,
	"sudden_death_weight_fog": 20,
	"sudden_death_weight_laser": 20,
	# Sudden death: the snail, tag, the deadly fog, laser beams
	"snail_speed": 0.8,
	"snail_acceleration": 0.04,
	"tag_time": 30.0,
	"tag_back_delay": 1.0,
	"fog_interval": 0.25,
	"fog_variability": 30,
	"laser_warning_time": 2.0,
	"laser_speed": 1.5,
	"laser_acceleration": 0.2,
	"laser_spawn_interval": 6.0,
	# Sudden death: bombs and missiles from the sky
	"sky_bomb_warning_time": 1.2,
	"sky_bomb_interval": 2.0,
	"sky_bomb_speedup": 6.0,
	"sky_bomb_count": 1,
	"sky_bomb_more_every": 12.0,
	"sky_missile_warning_time": 1.2,
	"sky_missile_interval": 2.0,
	"sky_missile_speedup": 6.0,
	"sky_missile_count": 1,
	"sky_missile_more_every": 12.0,
	"sky_bomb_fuse": 2.0,
	"sky_bomb_range": 2,
	"sky_missile_range": 1,
	# Sudden death: the arena falling into the void
	"void_interval": 0.9,
	"void_speedup": 3.0,
	"void_escape_time": 1.0,
	# How far the void's bouncing bomb hops at most, in tiles (0 = anywhere;
	# with nothing left that near, it goes anywhere anyway).
	"void_hop_distance": 0,
	# Arena generation: how many crates drop something, and what (the
	# shares of power-ups, curses, blessings and items add up to 100)
	"powerup_drop_chance": 0.6,
	"powerup_share": 60,
	"powerup_extra_bomb_weight": 26,
	"powerup_fire_range_weight": 23,
	"powerup_speed_weight": 18,
	"powerup_kick_weight": 12,
	"powerup_throw_weight": 11,
	"powerup_radar_weight": 6,
	"powerup_pierce_weight": 0,
	"powerup_superbomb_weight": 0,
	"powerup_max_fire_weight": 0,
	"powerup_life_weight": 2,
	"powerup_clone_weight": 2,
	"clone_max": 4,
	"clone_shared_pickups": false,
	"clone_lost_powers": CloneLostPowers.OTHER_COPY,
	"clone_camera": CloneCamera.FOLLOW_ORIGINAL,
	# Pickups dropped in by parachute during the round (see Airdrops)
	"airdrop_interval": 25.0,
	"airdrop_randomness": 10.0,
	"airdrop_curses": false,
	"radar_only_extra_large": true,
	"radar_built_in_extra_large": false,
	"curse_drop_chance": 10,
	"blessing_drop_chance": 15,
	"item_drop_chance": 15,
	# Player starting stats (classic rules: one bomb, short fire, no abilities)
	"starting_max_bombs": 1,
	"starting_bomb_range": 1,
	"starting_has_kick": false,
	"starting_has_throw": false,
	"starting_speed_powerups": 0,
	"starting_has_radar": false,
	"starting_has_pierce": false,
	"starting_has_superbomb": false,
	"starting_has_max_fire": false,
	"starting_clones": 0,
	# Lives (1: the classic one-hit rules)
	"starting_lives": 1,
	"max_lives": 0,
	"lives_respawn_delay": 1.5,
	"lives_respawn_invulnerability": 3.0,
	# Level the editor's playtest plays ("" = LevelLibrary.DEFAULT_LEVEL)
	"custom_level_path": "",
	# The match setup's picks, remembered for next time
	"match_levels": [],
	"match_wins": 10,
	"match_shuffle": true,
	# Play levels by their own rules where they have some (LevelData.settings)
	"match_level_rules": true,
	# Debug menu (~, see DebugMenu)
	"debug_bomb_cells": false,
	"debug_invincible": false,
	"debug_show_fps": false,
	"debug_show_net": false,
	# Audio, in percent
	"master_volume": 80,
	"music_volume": 60,
	"sfx_volume": 80,
	# The settings menus show advanced options
	"show_advanced_settings": false,
	# Online: the address last joined, and the port last hosted on
	"online_address": "",
	"online_port": 25565,
	# Graphics (see the Graphics autoload): windowed, the screen's size, fill the screen
	"window_mode": 0,
	"window_resolution": "native",
	"aspect_ratio": "fill",
}

## Kept by reset_to_defaults(): choices and personal preferences rather
## than gameplay tuning.
const KEPT_ON_RESET: Array[String] = ["custom_level_path", "language", "master_volume", "music_volume", "sfx_volume",
	"show_advanced_settings", "online_address", "online_port", "match_levels", "match_wins", "match_shuffle", "match_level_rules",
	"debug_bomb_cells", "debug_invincible", "debug_show_fps", "debug_show_net"]

## Diameter of the player's circular hitbox, in pixels.
var player_hitbox_size: float = DEFAULTS.player_hitbox_size

## Seconds from placing a bomb until it explodes.
var bomb_fuse_time: float = DEFAULTS.bomb_fuse_time
## Bombs show the tiles their fire will reach, redder as the fuse burns
## down (BlastWarning: off, on extra large levels, everywhere).
var bomb_blast_warning: int = DEFAULTS.bomb_blast_warning
## Seconds from placing a bomb until the player gets that bomb slot back,
## independent of what happens to the bomb.
var bomb_reload_time: float = DEFAULTS.bomb_reload_time
## true = a soft block hit by an explosion breaks when that fire goes out, so
## nobody can walk into the burning cell while it's still dangerous.
## false = it breaks the moment the explosion hits it.
var blocks_break_when_fire_ends: bool = DEFAULTS.blocks_break_when_fire_ends
## Seconds an explosion's fire stays (and is deadly).
var explosion_duration: float = DEFAULTS.explosion_duration
## Seconds per tile for a kicked bomb.
var bomb_move_delay: float = DEFAULTS.bomb_move_delay
## Seconds per tile for a thrown bomb.
var bomb_fly_delay: float = DEFAULTS.bomb_fly_delay
## Tiles a thrown bomb travels.
var bomb_throw_distance: int = DEFAULTS.bomb_throw_distance
## Seconds between conveyor pushes.
var conveyor_move_interval: float = DEFAULTS.conveyor_move_interval
## How long each curse lasts (s) - see Player.curse_duration.
var curse_speed_duration: float = DEFAULTS.curse_speed_duration
var curse_invert_duration: float = DEFAULTS.curse_invert_duration
var curse_bombs_duration: float = DEFAULTS.curse_bombs_duration
var curse_blind_duration: float = DEFAULTS.curse_blind_duration
var curse_emp_duration: float = DEFAULTS.curse_emp_duration
var curse_sluggish_duration: float = DEFAULTS.curse_sluggish_duration
var curse_slippery_duration: float = DEFAULTS.curse_slippery_duration
var curse_autorun_duration: float = DEFAULTS.curse_autorun_duration
var curse_slow_reload_duration: float = DEFAULTS.curse_slow_reload_duration
var curse_leaky_duration: float = DEFAULTS.curse_leaky_duration
var curse_paranoia_duration: float = DEFAULTS.curse_paranoia_duration
## How likely crates drop each curse (percent of the curses - they add up
## to 100; 0 = never; see Powerup.roll_drop) - a curse grenade picks by
## them too.
var curse_speed_weight: int = DEFAULTS.curse_speed_weight
var curse_invert_weight: int = DEFAULTS.curse_invert_weight
var curse_bombs_weight: int = DEFAULTS.curse_bombs_weight
var curse_blind_weight: int = DEFAULTS.curse_blind_weight
var curse_emp_weight: int = DEFAULTS.curse_emp_weight
var curse_sluggish_weight: int = DEFAULTS.curse_sluggish_weight
var curse_slippery_weight: int = DEFAULTS.curse_slippery_weight
var curse_autorun_weight: int = DEFAULTS.curse_autorun_weight
var curse_slow_reload_weight: int = DEFAULTS.curse_slow_reload_weight
var curse_leaky_weight: int = DEFAULTS.curse_leaky_weight
var curse_paranoia_weight: int = DEFAULTS.curse_paranoia_weight
## Sluggish curse: the fixed speed (tiles/s).
var curse_sluggish_speed: float = DEFAULTS.curse_sluggish_speed
## Slippery curse: how quickly the player's speed follows
## their input (per second) - lower is slipperier (ice: Player.ICE_GRIP).
var curse_slippery_grip: float = DEFAULTS.curse_slippery_grip
## Slow reload curse: bomb slots come back this many times slower.
var curse_slow_reload_factor: float = DEFAULTS.curse_slow_reload_factor
## Leaky curse: seconds between power-ups popping out.
var curse_leaky_interval: float = DEFAULTS.curse_leaky_interval
## Blind curse: how far the player sees round them (tiles).
var curse_blind_radius: float = DEFAULTS.curse_blind_radius
## Paranoia curse: seconds between fake bombs (on average).
var curse_paranoia_interval: float = DEFAULTS.curse_paranoia_interval
## Curses are catching: a cursed player passes their curse on to anyone
## without one they touch (see Arena._spread_curses).
var curses_spread: bool = DEFAULTS.curses_spread
## The bombs curse throws each bomb it drops at once, the way the player
## faces - if they have the throw ability (see Player._handle_curse_effects).
var curse_bombs_thrown: bool = DEFAULTS.curse_bombs_thrown
## Seconds between the bombs curse's drops (one is due once it's up - it's
## dropped as soon as there's a bomb to drop).
var curse_bombs_interval: float = DEFAULTS.curse_bombs_interval
## What a cursed player touching another curse does (see Arena._offer_powerup).
var curse_when_cursed: CurseWhenCursed = DEFAULTS.curse_when_cursed
## What an explosion does to a curse lying on the floor (see Arena._on_powerup_blasted).
var curse_when_blasted: CurseWhenBlasted = DEFAULTS.curse_when_blasted
## What happens to a dead player's power-ups (see Arena._drop_powerups_of).
## (Older versions also had "all over the arena": now SCATTER with
## death_drop_radius 0 - see _migrate_death_drops.)
var death_drops: DeathDrops = DEFAULTS.death_drops
## The share of them (percent) that fly off, when they do.
var death_drop_percent: int = DEFAULTS.death_drop_percent
## ...landing within this many tiles of where they died (farther only if
## there's no room closer; 0 = anywhere in the arena).
var death_drop_radius: float = DEFAULTS.death_drop_radius
## Seconds each kind of pickup lies on the floor before it vanishes (it
## blinks first; 0 = it stays) - see Powerup.lifetime.
var powerup_lifetime: float = DEFAULTS.powerup_lifetime
var curse_lifetime: float = DEFAULTS.curse_lifetime
var blessing_lifetime: float = DEFAULTS.blessing_lifetime
var item_lifetime: float = DEFAULTS.item_lifetime
## Seconds a pickup can't be burnt after it appears (or lands).
var powerup_immunity_time: float = DEFAULTS.powerup_immunity_time
## What an explosion does to a plain power-up lying on the floor.
var powerup_when_blasted: CurseWhenBlasted = DEFAULTS.powerup_when_blasted
## The most pickups a crate holds; past the first, each one more is there
## with this chance (percent) - the extra ones fly out onto tiles nearby
## (see Arena._on_soft_block_destroyed).
var crate_max_pickups: int = DEFAULTS.crate_max_pickups
var crate_extra_pickup_chance: int = DEFAULTS.crate_extra_pickup_chance
## The most bombs, fire range and speed power-ups anyone can have (0 = no
## limit); more of them are picked up for nothing.
var max_bombs_cap: int = DEFAULTS.max_bombs_cap
var bomb_range_cap: int = DEFAULTS.bomb_range_cap
var speed_powerups_cap: int = DEFAULTS.speed_powerups_cap
## Kicked bombs slide at most this many tiles (0 = until something stops
## them), and slide on under players rather than stopping at them.
var kick_distance: int = DEFAULTS.kick_distance
var kick_through_players: bool = DEFAULTS.kick_through_players
## Thrown bombs flying off the arena's edge come in from the other side
## (over the outer wall) instead of coming down there.
var throw_wraps: bool = DEFAULTS.throw_wraps
## When every player has a screen of their own (each on their own machine):
## blind and paranoia show on everyone's screen, not only the cursed
## player's. Otherwise (screens shared) they always show on everyone's -
## see CurseVisions.
var curse_visions_everyone: bool = DEFAULTS.curse_visions_everyone
## Paranoia: fake bombs appear up to this many tiles from the cursed
## player, their fire reaching 1 to curse_paranoia_fire tiles.
var curse_paranoia_reach: int = DEFAULTS.curse_paranoia_reach
var curse_paranoia_fire: int = DEFAULTS.curse_paranoia_fire
## Blind: how soft the edge of the light is (tiles), and how fast the
## darkness comes and goes (per second).
var curse_blind_softness: float = DEFAULTS.curse_blind_softness
var curse_blind_fade: float = DEFAULTS.curse_blind_fade
## Leaky pockets: power-ups land within this many tiles of the player.
var curse_leaky_radius: float = DEFAULTS.curse_leaky_radius
## EMP switches off blessings (but a ghost's) and items too.
var curse_emp_blessings_items: bool = DEFAULTS.curse_emp_blessings_items
## What every player starts each round with: START_NONE, START_RANDOM or a
## Powerup.Type (see Game._give_starting_pickups).
var start_curse: int = DEFAULTS.start_curse
var start_blessing: int = DEFAULTS.start_blessing
var start_item: int = DEFAULTS.start_item
## A blessed player can't be cursed (picking one up, or catching one), and
## a cursed one can't be blessed; what happens to the one they touch
## instead (see Arena._offer_powerup).
var blessed_ignore_curses: bool = DEFAULTS.blessed_ignore_curses
var cursed_ignore_blessings: bool = DEFAULTS.cursed_ignore_blessings
var impervious_touch: ImperviousTouch = DEFAULTS.impervious_touch
## What a blessed player touching another blessing does - the same choices
## as for curses (see Arena._offer_powerup).
var blessing_when_blessed: CurseWhenCursed = DEFAULTS.blessing_when_blessed
## What an explosion does to a blessing lying on the floor.
var blessing_when_blasted: CurseWhenBlasted = DEFAULTS.blessing_when_blasted
## How likely crates drop each blessing (percent of the blessings - they
## add up to 100; 0 = never; see Powerup.roll_type) - and how long each
## lasts (s).
var blessing_chomp_weight: int = DEFAULTS.blessing_chomp_weight
var blessing_ghost_weight: int = DEFAULTS.blessing_ghost_weight
var blessing_max_fire_weight: int = DEFAULTS.blessing_max_fire_weight
var blessing_frenzy_weight: int = DEFAULTS.blessing_frenzy_weight
var blessing_pierce_weight: int = DEFAULTS.blessing_pierce_weight
var blessing_lucky_weight: int = DEFAULTS.blessing_lucky_weight
var blessing_juggernaut_weight: int = DEFAULTS.blessing_juggernaut_weight
var blessing_time_stop_weight: int = DEFAULTS.blessing_time_stop_weight
var blessing_blink_weight: int = DEFAULTS.blessing_blink_weight
var blessing_magnet_weight: int = DEFAULTS.blessing_magnet_weight
var blessing_sapper_weight: int = DEFAULTS.blessing_sapper_weight
var blessing_superbomb_weight: int = DEFAULTS.blessing_superbomb_weight
var blessing_force_field_weight: int = DEFAULTS.blessing_force_field_weight
var blessing_chomp_duration: float = DEFAULTS.blessing_chomp_duration
var blessing_ghost_duration: float = DEFAULTS.blessing_ghost_duration
var blessing_max_fire_duration: float = DEFAULTS.blessing_max_fire_duration
var blessing_frenzy_duration: float = DEFAULTS.blessing_frenzy_duration
var blessing_pierce_duration: float = DEFAULTS.blessing_pierce_duration
var blessing_lucky_duration: float = DEFAULTS.blessing_lucky_duration
var blessing_juggernaut_duration: float = DEFAULTS.blessing_juggernaut_duration
var blessing_time_stop_duration: float = DEFAULTS.blessing_time_stop_duration
var blessing_blink_duration: float = DEFAULTS.blessing_blink_duration
var blessing_magnet_duration: float = DEFAULTS.blessing_magnet_duration
var blessing_sapper_duration: float = DEFAULTS.blessing_sapper_duration
var blessing_superbomb_duration: float = DEFAULTS.blessing_superbomb_duration
var blessing_force_field_duration: float = DEFAULTS.blessing_force_field_duration
## A player holding an item touching another (see Arena._offer_powerup),
## and fire hitting one on the floor.
var item_when_holding: ItemWhenHolding = DEFAULTS.item_when_holding
var item_when_blasted: CurseWhenBlasted = DEFAULTS.item_when_blasted
## How likely crates drop each item (percent of the items - they add up to
## 100; 0 = never).
var item_mega_bomb_weight: int = DEFAULTS.item_mega_bomb_weight
var item_laser_weight: int = DEFAULTS.item_laser_weight
var item_orbital_weight: int = DEFAULTS.item_orbital_weight
var item_panic_weight: int = DEFAULTS.item_panic_weight
var item_teleport_weight: int = DEFAULTS.item_teleport_weight
var item_remote_bomb_weight: int = DEFAULTS.item_remote_bomb_weight
var item_mine_weight: int = DEFAULTS.item_mine_weight
var item_swap_weight: int = DEFAULTS.item_swap_weight
var item_shockwave_weight: int = DEFAULTS.item_shockwave_weight
var item_curse_grenade_weight: int = DEFAULTS.item_curse_grenade_weight
var item_decoy_weight: int = DEFAULTS.item_decoy_weight
var item_portal_weight: int = DEFAULTS.item_portal_weight
var item_smoke_weight: int = DEFAULTS.item_smoke_weight
var item_void_bomb_weight: int = DEFAULTS.item_void_bomb_weight
var item_supply_drop_weight: int = DEFAULTS.item_supply_drop_weight
var item_gas_vent_weight: int = DEFAULTS.item_gas_vent_weight
## Aiming (orbital strike, teleport): seconds before it goes off wherever
## the crosshair is.
var item_aim_time: float = DEFAULTS.item_aim_time
## Aiming: how fast each item's crosshair moves (tiles/s), whatever the
## player's own speed.
var item_orbital_aim_speed: float = DEFAULTS.item_orbital_aim_speed
var item_teleport_aim_speed: float = DEFAULTS.item_teleport_aim_speed
## Times an item can be used before it's gone, and how many a player can
## hold (used one after another, oldest first - see ItemUser).
var item_uses: int = DEFAULTS.item_uses
var item_capacity: int = DEFAULTS.item_capacity
## A player who dies drops the items they held: they fly off where they died.
var item_drop_on_death: bool = DEFAULTS.item_drop_on_death
## Orbital strike: how long each missile's crosshair shows (s), and the
## time between missiles (s).
var item_orbital_warning: float = DEFAULTS.item_orbital_warning
var item_orbital_stagger: float = DEFAULTS.item_orbital_stagger
## Decoy: how often it goes on straight where it could turn (percent).
var item_decoy_straightness: int = DEFAULTS.item_decoy_straightness
## Remote bomb: goes off by itself after this long too (s; 0 = only when
## its player sets it off).
var item_remote_bomb_fuse: float = DEFAULTS.item_remote_bomb_fuse
## Portals send bombs through too, like the level's teleporter pads.
var item_portals_carry_bombs: bool = DEFAULTS.item_portals_carry_bombs
## Laser: how long it burns (s), how fast its beam can go (tiles/s) and how
## quickly it picks up speed or turns (the lower, the more it drifts - a
## player on ice has 2.5).
var item_laser_time: float = DEFAULTS.item_laser_time
var item_laser_speed: float = DEFAULTS.item_laser_speed
var item_laser_grip: float = DEFAULTS.item_laser_grip
## Laser: the warning before its beam strikes (s) - a moment to run.
var item_laser_warning: float = DEFAULTS.item_laser_warning
## Mega bomb: its fuse (s; 0 = the players' bombs' - bomb_fuse_time).
var item_mega_bomb_fuse: float = DEFAULTS.item_mega_bomb_fuse
## Remote bomb: its fire range (0 = the player's own).
var item_remote_bomb_range: int = DEFAULTS.item_remote_bomb_range
## Void bomb: how far round it the tiles fall away (1 = 3 x 3, 2 = 5 x 5...).
var item_void_bomb_size: int = DEFAULTS.item_void_bomb_size
## Supply drop: how many pickups come down (by parachute - see Airdrops),
## on the free tiles nearest the player.
var item_supply_drop_count: int = DEFAULTS.item_supply_drop_count
## Gas vent: how long it stays (s; 0 = the whole round), and how it puffs
## explosive gas round it - this many tiles every item_gas_vent_interval
## seconds, nearest first, onto the tiles within item_gas_vent_radius.
var item_gas_vent_time: float = DEFAULTS.item_gas_vent_time
var item_gas_vent_interval: float = DEFAULTS.item_gas_vent_interval
var item_gas_vent_amount: int = DEFAULTS.item_gas_vent_amount
var item_gas_vent_radius: float = DEFAULTS.item_gas_vent_radius
## Decoy: how fast it wanders (tiles/s; 0 = as fast as its player is).
var item_decoy_speed: float = DEFAULTS.item_decoy_speed
## Orbital strike: the wait before the missiles (s), how many, over how
## wide (tiles) and each one's fire range.
var item_orbital_delay: float = DEFAULTS.item_orbital_delay
var item_orbital_missiles: int = DEFAULTS.item_orbital_missiles
var item_orbital_radius: float = DEFAULTS.item_orbital_radius
var item_orbital_range: int = DEFAULTS.item_orbital_range
## Panic button: seconds nothing can hurt them after the jump.
var item_panic_grace: float = DEFAULTS.item_panic_grace
## Land mine: its fire range (0 = its owner's, when they placed it); whether its owner sets it off too, once
## they've stepped off it; how others' mines look on a shared screen.
var item_mine_range: int = DEFAULTS.item_mine_range
var item_mine_hurts_owner: bool = DEFAULTS.item_mine_hurts_owner
var item_mine_shared_look: MineLook = DEFAULTS.item_mine_shared_look
## Swap ray: the swap takes this long (s); then both can't be hurt for
## item_swap_grace seconds.
var item_swap_time: float = DEFAULTS.item_swap_time
var item_swap_grace: float = DEFAULTS.item_swap_grace
## Shockwave: bombs within this many tiles are kicked away.
var item_shockwave_radius: float = DEFAULTS.item_shockwave_radius
## Shockwave: what it does to the bombs - kicks them sliding away, throws
## them (bomb_throw_distance tiles) or lobs them high over everything.
var item_shockwave_push: ShockwavePush = DEFAULTS.item_shockwave_push
## Decoy: how long it wanders about (s).
var item_decoy_time: float = DEFAULTS.item_decoy_time
## Portals: how long a pair lasts (s; 0 = the whole round).
var item_portal_time: float = DEFAULTS.item_portal_time
## Smoke bomb: how far the cloud spreads (tiles) and how long it hangs (s).
var item_smoke_radius: float = DEFAULTS.item_smoke_radius
var item_smoke_time: float = DEFAULTS.item_smoke_time
## Magnet: power-ups within this many tiles fly to the player.
var blessing_magnet_radius: float = DEFAULTS.blessing_magnet_radius
## The last seconds of a blessing: the player flickers, faster and faster.
var blessing_warning_time: float = DEFAULTS.blessing_warning_time
## Blessings are catching, like curses: a blessed player passes theirs on
## to anyone without one they touch (see Arena._spread_blessings).
var blessings_spread: bool = DEFAULTS.blessings_spread
## Blink: escapes before the blessing ends (0 = as many as it takes).
var blessing_blink_charges: int = DEFAULTS.blessing_blink_charges
## Max fire: this much more range (0 = across the whole arena).
var blessing_max_fire_range: int = DEFAULTS.blessing_max_fire_range
## Frenzy: this many more bombs (0 = no limit).
var blessing_frenzy_bombs: int = DEFAULTS.blessing_frenzy_bombs
## A ghost picks things up as they float over them.
var blessing_ghost_pickups: bool = DEFAULTS.blessing_ghost_pickups
## A chomper can place bombs; eats bombs they walk into; can end the
## blessing early with the interact button.
var blessing_chomp_bombs: bool = DEFAULTS.blessing_chomp_bombs
var blessing_chomp_eats_bombs: bool = DEFAULTS.blessing_chomp_eats_bombs
var blessing_chomp_can_end: bool = DEFAULTS.blessing_chomp_can_end
## Lucky: what crates their fire breaks can drop (by the crates' own
## chances, among these) - plain power-ups only, by default.
var blessing_lucky_powerups: bool = DEFAULTS.blessing_lucky_powerups
var blessing_lucky_curses: bool = DEFAULTS.blessing_lucky_curses
var blessing_lucky_blessings: bool = DEFAULTS.blessing_lucky_blessings
var blessing_lucky_items: bool = DEFAULTS.blessing_lucky_items
## Time stop: everyone else is this many percent slower.
var blessing_time_stop_slowdown: int = DEFAULTS.blessing_time_stop_slowdown
## Base player speed in tiles per second.
var player_speed: float = DEFAULTS.player_speed
## Speed each SPEED power-up adds, in tiles per second (stacks by adding).
var speed_powerup_bonus: float = DEFAULTS.speed_powerup_bonus
## Fixed speed while under the speed curse, in tiles per second. Fixed rather
## than a multiplier so it stays manageable whatever the base speed is.
var curse_speed: float = DEFAULTS.curse_speed
## How fast a conveyor pushes a player standing on it, in tiles
## per second. Added to the player's own movement, so walking against the
## belt is slower, walking with it is faster and standing still drifts.
var conveyor_player_push: float = DEFAULTS.conveyor_player_push
## Sticky goo slows players down by this many percent.
var sticky_slowdown: float = DEFAULTS.sticky_slowdown
## ...and kicked bombs sliding through it (100 = they stop in it).
var sticky_bomb_slowdown: float = DEFAULTS.sticky_bomb_slowdown
## Seconds standing on a teleporter pad (without stepping off) until it sends
## you on again - so nobody gets stuck on a walled-in pad. 0 = never.
var teleporter_resend_time: float = DEFAULTS.teleporter_resend_time
## Player launch pads land players where a blink would (Arena.blink_target):
## out of any bomb's reach, with room to drop a bomb and get away from it.
## Off: anywhere they can stand (of the pad's landing zone).
var player_launch_safe_landing: bool = DEFAULTS.player_launch_safe_landing
## Speed mist: percent faster while in it, and for this many seconds after
## walking out of it.
var speed_mist_boost: float = DEFAULTS.speed_mist_boost
var speed_mist_linger: float = DEFAULTS.speed_mist_linger
## Poison mist: seconds in it (all told - see Player.poison) until it kills,
## and seconds out of it to get over a full dose.
var poison_mist_time: float = DEFAULTS.poison_mist_time
## Daze mist: seconds in it before the controls turn around, and seconds
## they stay turned around after leaving it.
var daze_mist_delay: float = DEFAULTS.daze_mist_delay
var daze_mist_linger: float = DEFAULTS.daze_mist_linger
var gas_mist_regrow: float = DEFAULTS.gas_mist_regrow
var storm_mist_interval: float = DEFAULTS.storm_mist_interval
var storm_mist_warning: float = DEFAULTS.storm_mist_warning
var storm_mist_tiles_per_strike: int = DEFAULTS.storm_mist_tiles_per_strike
## Brittle bridge: seconds from someone stepping on it to it falling away;
## whether it grows back, and how many seconds after falling it does.
var brittle_bridge_delay: float = DEFAULTS.brittle_bridge_delay
var brittle_bridge_regrows: bool = DEFAULTS.brittle_bridge_regrows
var brittle_bridge_regrow_time: float = DEFAULTS.brittle_bridge_regrow_time
## Timed bridge: seconds it's there, then seconds it's gone, over and over.
var timed_bridge_up_time: float = DEFAULTS.timed_bridge_up_time
var timed_bridge_down_time: float = DEFAULTS.timed_bridge_down_time
## Bomb spawner: its bombs' fire range, and their fuse in seconds.
var bomb_spawner_range: int = DEFAULTS.bomb_spawner_range
var bomb_spawner_fuse: float = DEFAULTS.bomb_spawner_fuse
var poison_recovery_time: float = DEFAULTS.poison_recovery_time

## Show the small HUD by each player (bombs and their reload, lives, item).
## Local games show everyone's; online games will get a choice between
## everyone's and only your own.
var show_player_hud: bool = DEFAULTS.show_player_hud
## Show the round clock (time until sudden death) - in the middle of the
## match score bar, or at the top of the screen outside a match.
var show_round_clock: bool = DEFAULTS.show_round_clock
## Bombs pulse faster, turn red and burn down their fuse as they get close to
## exploding. Off = a steady gentle pulse.
var bomb_fuse_animation: bool = DEFAULTS.bomb_fuse_animation
var player_hud_position: HudPosition = DEFAULTS.player_hud_position
## How the void looks (a VoidLook) - holes already there change too.
var void_look: VoidLook = DEFAULTS.void_look:
	set(value):
		void_look = value
		void_look_changed.emit()
## Which side of the screen the touch controls' movement stick is on (a
## TouchStickSide) - controls already on screen move over too.
var touch_stick_side: TouchStickSide = DEFAULTS.touch_stick_side:
	set(value):
		touch_stick_side = value
		touch_stick_side_changed.emit()

## Seconds after the round is decided during which the remaining players can
## still die for a draw: if the last players all die within this window of
## each other, the round is a draw between them. 0 = only deaths in the same
## frame count as "at the same time", and then a random one of them wins.
var draw_window: float = DEFAULTS.draw_window
## Match: true = every player in a draw gets a point, false = nobody does.
var draw_awards_points: bool = DEFAULTS.draw_awards_points

## The chance (0-1) a crate leaves something behind when it breaks.
var powerup_drop_chance: float = DEFAULTS.powerup_drop_chance
## Of what crates drop, the share (percent) that's plain power-ups - with
## curse_drop_chance, blessing_drop_chance and item_drop_chance it adds up
## to 100 (see Powerup.roll_drop).
var powerup_share: int = DEFAULTS.powerup_share
## How likely crates drop each plain power-up (percent of the power-ups -
## they add up to 100; see Powerup.power_weights).
var powerup_extra_bomb_weight: int = DEFAULTS.powerup_extra_bomb_weight
var powerup_fire_range_weight: int = DEFAULTS.powerup_fire_range_weight
var powerup_speed_weight: int = DEFAULTS.powerup_speed_weight
var powerup_kick_weight: int = DEFAULTS.powerup_kick_weight
var powerup_throw_weight: int = DEFAULTS.powerup_throw_weight
var powerup_radar_weight: int = DEFAULTS.powerup_radar_weight
## The blessings' power-up versions (for good, no look): none by default.
var powerup_pierce_weight: int = DEFAULTS.powerup_pierce_weight
var powerup_superbomb_weight: int = DEFAULTS.powerup_superbomb_weight
var powerup_max_fire_weight: int = DEFAULTS.powerup_max_fire_weight
## Extra life (see starting_lives): none by default.
var powerup_life_weight: int = DEFAULTS.powerup_life_weight
## Clone: a second body on the player's controls (see Arena.clone_player) -
## at most clone_max of them at once - and on extra large levels, what the
## camera following the player does with them (clone_camera).
var powerup_clone_weight: int = DEFAULTS.powerup_clone_weight
var clone_max: int = DEFAULTS.clone_max
## A body picking something up (a power-up, curse, blessing or item): every
## body of theirs gets it - and a new clone starts with their items.
var clone_shared_pickups: bool = DEFAULTS.clone_shared_pickups
## A body lost while another plays on: what becomes of the power-ups it had
## that the others haven't (see CloneLostPowers).
var clone_lost_powers: CloneLostPowers = DEFAULTS.clone_lost_powers
var clone_camera: CloneCamera = DEFAULTS.clone_camera
## Parachute drops (see Airdrops): one comes down onto a random free tile
## about every airdrop_interval seconds (0 = never), give or take
## airdrop_randomness - with what crates drop (power-ups, blessings, items;
## curses too with airdrop_curses).
var airdrop_interval: float = DEFAULTS.airdrop_interval
var airdrop_randomness: float = DEFAULTS.airdrop_randomness
var airdrop_curses: bool = DEFAULTS.airdrop_curses
## The radar only drops on extra large levels (LevelData.extra_large) -
## elsewhere everyone's on the screen anyway.
var radar_only_extra_large: bool = DEFAULTS.radar_only_extra_large
## On extra large levels everyone has the radar from the start, for good:
## it can't be lost or dropped (an EMP still switches it off while it
## lasts) - and no radar drops there.
var radar_built_in_extra_large: bool = DEFAULTS.radar_built_in_extra_large
## Of what crates drop, the share that's curses (percent - see powerup_share).
var curse_drop_chance: int = DEFAULTS.curse_drop_chance
## Of what crates drop, the share that's blessings (percent - see powerup_share).
var blessing_drop_chance: int = DEFAULTS.blessing_drop_chance
## Of what crates drop, the share that's items (percent - see powerup_share).
var item_drop_chance: int = DEFAULTS.item_drop_chance

var starting_max_bombs: int = DEFAULTS.starting_max_bombs
var starting_bomb_range: int = DEFAULTS.starting_bomb_range
var starting_has_kick: bool = DEFAULTS.starting_has_kick
var starting_has_throw: bool = DEFAULTS.starting_has_throw
## Speed power-ups everyone starts with (each speed_powerup_bonus faster).
var starting_speed_powerups: int = DEFAULTS.starting_speed_powerups
var starting_has_radar: bool = DEFAULTS.starting_has_radar
var starting_has_pierce: bool = DEFAULTS.starting_has_pierce
var starting_has_superbomb: bool = DEFAULTS.starting_has_superbomb
var starting_has_max_fire: bool = DEFAULTS.starting_has_max_fire
## Clones everyone starts the round with (no more than clone_max - see
## Arena.clone_player), made at GO.
var starting_clones: int = DEFAULTS.starting_clones
## Lives everyone starts the round with: killed with more than one, a
## player loses one and comes back on a safe tile (Arena.respawn_player)
## after lives_respawn_delay, unhurtable for lives_respawn_invulnerability
## - keeping their power-ups and items.
var starting_lives: int = DEFAULTS.starting_lives
## Most lives anyone can have with extra life power-ups (0 = no limit).
var max_lives: int = DEFAULTS.max_lives
var lives_respawn_delay: float = DEFAULTS.lives_respawn_delay
var lives_respawn_invulnerability: float = DEFAULTS.lives_respawn_invulnerability

var custom_level_path: String = DEFAULTS.custom_level_path
## The match setup's level picks (paths), win target and order.
var match_levels: Array = DEFAULTS.match_levels.duplicate()
var match_wins: int = DEFAULTS.match_wins
var match_shuffle: bool = DEFAULTS.match_shuffle
## Levels with their own rules (LevelData.settings) are played by them;
## false = always by the match's own rules.
var match_level_rules: bool = DEFAULTS.match_level_rules

## The level being played brings its own rules (see apply_level_rules): the
## settings it changed -> the players' own values, put back afterwards - and
## saved instead of the level's, so they never end up in the settings file.
var _level_rule_originals: Dictionary = {}
## Debug menu: tint the tile each bomb counts as being on (where it would
## go off right now).
var debug_bomb_cells: bool = DEFAULTS.debug_bomb_cells
## Debug menu: players can't die - fire doesn't kill them, they don't fall
## into holes (or the void).
var debug_invincible: bool = DEFAULTS.debug_invincible
## Debug menu: a frames-per-second counter in the top right corner.
var debug_show_fps: bool = DEFAULTS.debug_show_fps
## Debug menu: what goes over the network, a second at a time (see NetStats),
## under the fps counter.
var debug_show_net: bool = DEFAULTS.debug_show_net

## Death animations for players killed by an explosion: each one's chance is
## its weight divided by the sum of all of them (all 0 = always dust).
var death_weight_dust: int = DEFAULTS.death_weight_dust
var death_weight_ghost: int = DEFAULTS.death_weight_ghost
var death_weight_shatter: int = DEFAULTS.death_weight_shatter
var death_weight_melt: int = DEFAULTS.death_weight_melt
var death_weight_blast_off: int = DEFAULTS.death_weight_blast_off
var death_weight_launch: int = DEFAULTS.death_weight_launch
var death_weight_gore: int = DEFAULTS.death_weight_gore
## Sudden death: seconds into a round before it starts (0 = never), and
## the relative chance of each scenario (see SuddenDeath.Scenario).
var sudden_death_time: float = DEFAULTS.sudden_death_time
var sudden_death_weight_bombs: int = DEFAULTS.sudden_death_weight_bombs
var sudden_death_weight_missiles: int = DEFAULTS.sudden_death_weight_missiles
var sudden_death_weight_void: int = DEFAULTS.sudden_death_weight_void
## Bombs from the sky, and missiles - each their own: how long the
## crosshair shows before one lands; seconds between drops at first,
## getting this many percent shorter with every drop; how many land per
## drop at first, and one more every sky_*_more_every seconds (0 = never).
var sky_bomb_warning_time: float = DEFAULTS.sky_bomb_warning_time
var sky_bomb_interval: float = DEFAULTS.sky_bomb_interval
var sky_bomb_speedup: float = DEFAULTS.sky_bomb_speedup
var sky_bomb_count: int = DEFAULTS.sky_bomb_count
var sky_bomb_more_every: float = DEFAULTS.sky_bomb_more_every
var sky_missile_warning_time: float = DEFAULTS.sky_missile_warning_time
var sky_missile_interval: float = DEFAULTS.sky_missile_interval
var sky_missile_speedup: float = DEFAULTS.sky_missile_speedup
var sky_missile_count: int = DEFAULTS.sky_missile_count
var sky_missile_more_every: float = DEFAULTS.sky_missile_more_every
## Falling bombs: fuse once landed and fire range (not the players' bombs').
var sky_bomb_fuse: float = DEFAULTS.sky_bomb_fuse
var sky_bomb_range: int = DEFAULTS.sky_bomb_range
## Missiles explode as they land, with this fire range.
var sky_missile_range: int = DEFAULTS.sky_missile_range
## The void: seconds between tiles falling away at first, getting this many
## percent shorter with every tile.
var void_interval: float = DEFAULTS.void_interval
var void_speedup: float = DEFAULTS.void_speedup
## Seconds a player has to step off a tile that falls away under them
## before they fall too (0 = they fall at once). See Player.escape_void.
var void_escape_time: float = DEFAULTS.void_escape_time
var void_hop_distance: int = DEFAULTS.void_hop_distance
var sudden_death_weight_snail: int = DEFAULTS.sudden_death_weight_snail
var sudden_death_weight_tag: int = DEFAULTS.sudden_death_weight_tag
var sudden_death_weight_fog: int = DEFAULTS.sudden_death_weight_fog
var sudden_death_weight_laser: int = DEFAULTS.sudden_death_weight_laser
## The snail (see Snail): its speed at first, and how much faster it gets
## every second (tiles per second).
var snail_speed: float = DEFAULTS.snail_speed
var snail_acceleration: float = DEFAULTS.snail_acceleration
## Tag (see TagGame): how long until everyone tagged dies (s), and how long
## the free player can't be tagged right after tagging free (s).
var tag_time: float = DEFAULTS.tag_time
var tag_back_delay: float = DEFAULTS.tag_back_delay
## The deadly fog: seconds between tiles filling with poison, and how
## loosely it keeps to "outside in" (0 = ring by ring, 100 = all over).
var fog_interval: float = DEFAULTS.fog_interval
var fog_variability: int = DEFAULTS.fog_variability
## Laser beams (see LaserBeam): the warning before one appears (s), its
## speed at first and how much faster it gets every second (tiles per
## second), and how often another appears (s; 0 = only the one).
var laser_warning_time: float = DEFAULTS.laser_warning_time
var laser_speed: float = DEFAULTS.laser_speed
var laser_acceleration: float = DEFAULTS.laser_acceleration
var laser_spawn_interval: float = DEFAULTS.laser_spawn_interval
## Every killed player's body stays until an explosion reaches it again;
## then a death animation (picked as above) plays.
var bodies_stay: bool = DEFAULTS.bodies_stay
## Gore bursts into rainbow goo, glitter and candy instead of blood and guts.
var gore_family_friendly: bool = DEFAULTS.gore_family_friendly

## The language the game's text is in (a Language): set, it switches at once
## (see apply_language).
var language: int = DEFAULTS.language:
	set(value):
		language = value
		apply_language()

## Graphics, applied by the Graphics autoload: a Graphics.WindowMode; the
## window size ("native" or "WIDTHxHEIGHT"); the aspect ratio ("fill",
## "native" or a name from Graphics.ASPECT_RATIOS, e.g. "16:9").
var window_mode: int = DEFAULTS.window_mode:
	set(value):
		window_mode = value
		graphics_changed.emit()
var window_resolution: String = DEFAULTS.window_resolution:
	set(value):
		window_resolution = value
		graphics_changed.emit()
var aspect_ratio: String = DEFAULTS.aspect_ratio:
	set(value):
		aspect_ratio = value
		graphics_changed.emit()

## Online: the address last joined (remembered for next time), and the
## port last hosted on.
var online_address: String = DEFAULTS.online_address
var online_port: int = DEFAULTS.online_port

## The settings menus show their advanced options too.
var show_advanced_settings: bool = DEFAULTS.show_advanced_settings

## When the round is decided, let death animations play out (bodies still
## lying there go off too) before the results show.
var finish_death_animations: bool = DEFAULTS.finish_death_animations

## Show a 3-2-1-GO countdown before each round; players wait for GO.
var round_countdown: bool = DEFAULTS.round_countdown

## Volumes in percent (0 = muted). Applied to the audio buses by the Audio autoload.
var master_volume: int = DEFAULTS.master_volume:
	set(value):
		master_volume = value
		volume_changed.emit()
var music_volume: int = DEFAULTS.music_volume:
	set(value):
		music_volume = value
		volume_changed.emit()
var sfx_volume: int = DEFAULTS.sfx_volume:
	set(value):
		sfx_volume = value
		volume_changed.emit()


func _ready() -> void:
	load_settings()
	apply_language()


func save_settings(path: String = SETTINGS_PATH) -> Error:
	if path == SETTINGS_PATH and not save_to_user_file:
		return OK
	var cfg := ConfigFile.new()
	for key: String in DEFAULTS:
		cfg.set_value(SECTION, key, _level_rule_originals.get(key, get(key)))
	return cfg.save(path)


## A level's own rules (LevelData.settings) for while it's played: these
## settings take its values; clear_level_rules puts the players' own back.
## Replaces the rules of the level before, if they're still on.
func apply_level_rules(rules: Dictionary) -> void:
	clear_level_rules()
	if rules.get("death_drops") == 2:  # (see _migrate_death_drops)
		rules = rules.duplicate()
		rules["death_drops"] = DeathDrops.SCATTER
		rules.get_or_add("death_drop_radius", 0.0)
	for key: String in rules:
		var value: Variant = typed_value(key, rules[key])
		if value == null:
			continue
		_level_rule_originals[key] = get(key)
		set(key, value)


## Back to the players' own settings after a level with its own rules.
func clear_level_rules() -> void:
	for key: String in _level_rule_originals:
		set(key, _level_rule_originals[key])
	_level_rule_originals.clear()


## The settings a level's own rules have changed (empty if none are on).
func level_rule_keys() -> Array:
	return _level_rule_originals.keys()


## `value` as the type setting `key` has (a JSON number as an int for an int
## setting), or null if it's no setting or the value doesn't fit it.
static func typed_value(key: String, value: Variant) -> Variant:
	if not DEFAULTS.has(key):
		return null
	var default: Variant = DEFAULTS[key]
	if typeof(value) == typeof(default):
		return value
	if default is int and (value is float or value is bool):
		return int(value)
	if default is float and value is int:
		return float(value)
	return null


func load_settings(path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for key: String in DEFAULTS:
		if cfg.has_section_key(SECTION, key):
			var value: Variant = _upgrade_value(key, cfg.get_value(SECTION, key))
			if typeof(value) == typeof(DEFAULTS[key]) or (value is float and DEFAULTS[key] is int) \
					or (value is int and DEFAULTS[key] is float):
				set(key, value)
		else:
			_load_legacy_key(cfg, key)
	_migrate_step_time(cfg)
	_migrate_shares(cfg)
	_migrate_death_drops(cfg)
	_migrate_sky_drops(cfg)


## The locale `which` (a Language) means here.
static func locale_for(which: int) -> String:
	if LANGUAGE_LOCALES.has(which):
		return LANGUAGE_LOCALES[which]
	return "pl" if OS.get_locale_language() == "pl" else "en"


## Puts the game's text in the language set (TranslationServer): everything
## shown from now on - and every Control's text at once.
func apply_language() -> void:
	TranslationServer.set_locale(locale_for(language))


## Restores gameplay settings. The selected level and the volumes are kept
## (see KEPT_ON_RESET).
func reset_to_defaults() -> void:
	for key: String in DEFAULTS:
		if key not in KEPT_ON_RESET:
			set(key, DEFAULTS[key])


## Older versions saved the window resolution and aspect ratio as positions
## in a list; now they're saved as values ("1920x1080", "16:9").
static func _upgrade_value(key: String, value: Variant) -> Variant:
	if not value is int:
		return value
	match key:
		"window_resolution":
			var old_sizes := ["1024x768", "1280x720", "1280x800", "1366x768", "1440x900", "1600x900",
				"1600x1200", "1680x1050", "1920x1080", "1920x1200", "2560x1080", "2560x1440",
				"2560x1600", "3440x1440", "3840x2160"]
			return old_sizes[value] if value >= 0 and value < old_sizes.size() else DEFAULTS[key]
		"aspect_ratio":
			var old_ratios := ["fill", "16:9", "16:10", "21:9", "4:3"]
			return old_ratios[value] if value >= 0 and value < old_ratios.size() else DEFAULTS[key]
	return value


## Restores just these settings (e.g. one settings menu's).
func reset_keys(keys: Array[String]) -> void:
	for key in keys:
		set(key, DEFAULTS[key])


## Older versions stored the player's speed as seconds per tile
## ("player_move_cooldown"). Convert it if there's no player_speed yet.
func _migrate_step_time(cfg: ConfigFile) -> void:
	if cfg.has_section_key(SECTION, "player_speed"):
		return
	for entry in [[SECTION, "player_move_cooldown"], ["settings", "PLAYER_MOVE_COOLDOWN"]]:
		if cfg.has_section_key(entry[0], entry[1]):
			var seconds_per_tile: float = cfg.get_value(entry[0], entry[1])
			if seconds_per_tile > 0.0:
				player_speed = 1.0 / seconds_per_tile
			return


## Older versions had three choices for death_drops: none, nearby (2.5
## tiles) and all over the arena (2) - now that's SCATTER with
## death_drop_radius 0.
func _migrate_death_drops(cfg: ConfigFile) -> void:
	if cfg.get_value(SECTION, "death_drops", 0) == 2 and not cfg.has_section_key(SECTION, "death_drop_radius"):
		death_drops = DeathDrops.SCATTER
		death_drop_radius = 0.0


## Older versions had one set of settings for bombs and missiles from the
## sky (old key -> the bombs' and the missiles' own now).
const SPLIT_SKY_KEYS := {
	"sky_warning_time": ["sky_bomb_warning_time", "sky_missile_warning_time"],
	"sky_drop_interval": ["sky_bomb_interval", "sky_missile_interval"],
	"sky_drop_speedup": ["sky_bomb_speedup", "sky_missile_speedup"],
	"sky_drop_count": ["sky_bomb_count", "sky_missile_count"],
	"sky_drop_more_every": ["sky_bomb_more_every", "sky_missile_more_every"],
}


## A saved setting from before bombs and missiles from the sky had their
## own: both take it (unless they're saved already).
func _migrate_sky_drops(cfg: ConfigFile) -> void:
	for old: String in SPLIT_SKY_KEYS:
		if not cfg.has_section_key(SECTION, old):
			continue
		for key: String in SPLIT_SKY_KEYS[old]:
			if not cfg.has_section_key(SECTION, key):
				var value: Variant = typed_value(key, cfg.get_value(SECTION, old))
				if value != null:
					set(key, value)


## `rules` (a level's, see LevelData.settings) with any of the old shared
## sky drop settings given to both bombs and missiles (see SPLIT_SKY_KEYS).
static func upgrade_rules(rules: Dictionary) -> Dictionary:
	if not SPLIT_SKY_KEYS.keys().any(func(old: String) -> bool: return rules.has(old)):
		return rules
	var result := rules.duplicate()
	for old: String in SPLIT_SKY_KEYS:
		if result.has(old):
			for key: String in SPLIT_SKY_KEYS[old]:
				result.get_or_add(key, result[old])
			result.erase(old)
	return result


## Older versions had the chances in each group of what crates drop
## (SettingsCatalog "linked") as weights, relative to each other, and no
## power-up share (it was what the others left): now each group adds up to
## 100 - the old ones are scaled to.
func _migrate_shares(cfg: ConfigFile) -> void:
	if not cfg.has_section_key(SECTION, "powerup_share"):
		powerup_share = maxi(100 - curse_drop_chance - blessing_drop_chance - item_drop_chance, 0)
	for keys: Array in SettingsCatalog.linked_groups(SettingsCatalog.MATCH).values():
		var total := 0
		for key: String in keys:
			total += int(get(key))
		if total != 100 and total > 0:
			var shares := to_percentages(keys.map(func(key: String) -> float: return float(get(key))))
			for i in keys.size():
				set(keys[i], shares[i])


## `weights` as whole percentages that add up to exactly `total` (100), in
## proportion (the biggest remainders rounded up); all 0: shared evenly.
static func to_percentages(weights: Array, total_percent := 100) -> Array[int]:
	var result: Array[int] = []
	if weights.is_empty():
		return result
	var total := 0.0
	for weight: float in weights:
		total += maxf(weight, 0.0)
	var exact: Array[float] = []
	for weight: float in weights:
		exact.append(total_percent * maxf(weight, 0.0) / total if total > 0.0 else float(total_percent) / weights.size())
	var order: Array = range(weights.size())
	var left := total_percent
	for value in exact:
		result.append(floori(value))
		left -= floori(value)
	order.sort_custom(func(a: int, b: int) -> bool: return exact[a] - floorf(exact[a]) > exact[b] - floorf(exact[b]))
	for i in left:
		result[order[i % order.size()]] += 1
	return result


## Older versions stored keys in UPPER_CASE (and the level path in a [state]
## section). Read those so existing settings files keep working.
func _load_legacy_key(cfg: ConfigFile, key: String) -> void:
	var legacy_key := key.to_upper()
	for section in ["settings", "state"]:
		if cfg.has_section_key(section, legacy_key):
			set(key, cfg.get_value(section, legacy_key))
			return
