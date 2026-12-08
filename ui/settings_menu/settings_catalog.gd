class_name SettingsCatalog
## What the two settings menus show, as data: tabs, sections in each tab,
## and the settings in each section. Every GameSettings value is in exactly
## one of the two menus:
##
## - USER: personal preferences - how the game sounds, looks and feels to
##   you (volume, holding keys to move, the HUD, family-friendly gore). With
##   online multiplayer each player would have their own. Only things that
##   don't change what happens or what everyone sees belong here:
##   family-friendly gore only swaps how the same bursts look.
## - MATCH: the rules every player plays by (bombs, speeds, power-ups, the
##   arena) and what everyone sees happen - which death animations play and
##   whether bodies stay. Set when setting up a match or on the Players
##   screen; online, the host's apply to everyone.
##
## Item keys (which kind of control is picked by which keys are present):
##   "key"                      the GameSettings property
##   "label"                    text shown
##   "options": [...]           -> dropdown (value = selected index)
##   "options_from": "<name>"   -> dropdown whose options come from code
##                                 (see choices_for)
##   "min"/"max"/"step"         -> slider (int if step >= 1)
##   neither                    -> on/off toggle
##   "advanced": true           only shown with "Show advanced" on
##   "share": "<group>"         a chance weight: shows its share of the group's
##                              total as a percentage instead of its value

const USER := "user"
const MATCH := "match"

const MENUS := {
	USER: [
		{ "tab": "Audio", "sections": [
			{ "title": "Volume", "items": [
				{ "key": "master_volume", "label": "Master volume (%)", "min": 0, "max": 100, "step": 5 },
				{ "key": "music_volume", "label": "Music volume (%)", "min": 0, "max": 100, "step": 5 },
				{ "key": "sfx_volume", "label": "Sound effects volume (%)", "min": 0, "max": 100, "step": 5 },
			]},
		]},
		{ "tab": "Controls", "sections": [
			{ "title": "Movement", "items": [
				{ "key": "hold_to_move", "label": "Hold a direction to keep moving (grid movement)" },
			]},
		]},
		{ "tab": "Display", "sections": [
			{ "title": "Graphics", "items": [
				{ "key": "window_mode", "label": "Display mode", "options": ["Windowed", "Fullscreen"] },
				{ "key": "window_resolution", "label": "Window resolution (windowed mode)", "options_from": "resolutions" },
				{ "key": "aspect_ratio", "label": "Aspect ratio", "options_from": "aspect_ratios" },
			]},
			{ "title": "Player HUD", "items": [
				{ "key": "show_player_hud", "label": "Show player HUD (bombs, reload, curses)" },
				{ "key": "show_round_clock", "label": "Show the round clock (time until sudden death)" },
				{ "key": "player_hud_position", "label": "Player HUD position",
					"options": ["Above each player", "Screen corners"] },
			]},
			{ "title": "Bombs", "items": [
				{ "key": "bomb_fuse_animation", "label": "Animate bomb fuses (faster as they burn down)", "advanced": true },
			]},
			{ "title": "Content", "items": [
				{ "key": "gore_family_friendly", "label": "Family-friendly gore (rainbows, glitter and candy)" },
			]},
		]},
	],
	MATCH: [
		{ "tab": "Rules", "sections": [
			{ "title": "Round", "items": [
				{ "key": "round_countdown", "label": "3-2-1-GO countdown before each round" },
				{ "key": "finish_death_animations", "label": "Let death animations finish before the results" },
				{ "key": "draw_awards_points", "label": "Draws give every drawn player a point" },
				{ "key": "draw_window", "label": "Draw window (s, 0 = random winner on ties)", "min": 0.0, "max": 3.0, "step": 0.1, "advanced": true },
			]},
			{ "title": "Starting stats", "items": [
				{ "key": "starting_max_bombs", "label": "Bombs", "min": 1, "max": 10, "step": 1 },
				{ "key": "starting_bomb_range", "label": "Fire range", "min": 1, "max": 10, "step": 1 },
				{ "key": "starting_has_kick", "label": "Start with kick" },
				{ "key": "starting_has_throw", "label": "Start with throw" },
			]},
			{ "title": "Floor tiles", "items": [
				{ "key": "sticky_slowdown", "label": "Sticky goo slows players by (%)", "min": 0.0, "max": 90.0, "step": 5.0 },
				{ "key": "sticky_bomb_slowdown", "label": "Sticky goo slows kicked bombs by (%, 100 = stops them)", "min": 0.0, "max": 100.0, "step": 5.0 },
				{ "key": "teleporter_resend_time", "label": "Standing on a teleporter sends you again after (s, 0 = never)", "min": 0.0, "max": 10.0, "step": 0.5 },
			]},
			{ "title": "Mists", "items": [
				{ "key": "speed_mist_boost", "label": "Speed mist makes players faster by (%)", "min": 0.0, "max": 200.0, "step": 5.0 },
				{ "key": "speed_mist_linger", "label": "Speed boost lasts after leaving the mist (s)", "min": 0.0, "max": 10.0, "step": 0.25 },
				{ "key": "poison_mist_time", "label": "Poison mist kills after (s inside)", "min": 0.5, "max": 15.0, "step": 0.25 },
				{ "key": "poison_recovery_time", "label": "Full recovery from poison takes (s outside)", "min": 0.25, "max": 15.0, "step": 0.25 },
			]},
			{ "title": "Conveyors", "items": [
				{ "key": "conveyor_move_interval", "label": "Conveyor step time for bombs (s)", "min": 0.05, "max": 1.0, "step": 0.05, "advanced": true },
				{ "key": "conveyor_player_push", "label": "Conveyor push on players and bodies (tiles/s)", "min": 0.0, "max": 5.0, "step": 0.25, "advanced": true },
			]},
		]},
		{ "tab": "Players", "sections": [
			{ "title": "Movement", "items": [
				{ "key": "movement_mode", "label": "Movement mode",
					"options": ["Snap (grid, instant)", "Smooth (grid, animated)", "Free (pixel movement)"] },
				{ "key": "player_speed", "label": "Player speed (tiles/s)", "min": 1.0, "max": 20.0, "step": 0.1 },
				{ "key": "player_hitbox_size", "label": "Player hitbox size (px)", "min": 10, "max": 62, "step": 2, "advanced": true },
			]},
			{ "title": "Bodies", "items": [
				{ "key": "bodies_stay", "label": "Bodies stay until hit again (then an animation plays)" },
			]},
			{ "title": "Death animation chances", "items": [
				{ "key": "death_weight_dust", "label": "Turn to dust and blow away", "min": 0, "max": 100, "step": 5, "share": "death", "advanced": true },
				{ "key": "death_weight_ghost", "label": "Ghost rises out", "min": 0, "max": 100, "step": 5, "share": "death", "advanced": true },
				{ "key": "death_weight_shatter", "label": "Shatter into pieces", "min": 0, "max": 100, "step": 5, "share": "death", "advanced": true },
				{ "key": "death_weight_melt", "label": "Melt into a puddle", "min": 0, "max": 100, "step": 5, "share": "death", "advanced": true },
				{ "key": "death_weight_blast_off", "label": "Blast off into the sky", "min": 0, "max": 100, "step": 5, "share": "death", "advanced": true },
				{ "key": "death_weight_launch", "label": "Knocked off the screen", "min": 0, "max": 100, "step": 5, "share": "death", "advanced": true },
				{ "key": "death_weight_gore", "label": "Gore: body stays, bursts when hit again", "min": 0, "max": 100, "step": 5, "share": "death", "advanced": true },
			]},
		]},
		{ "tab": "Bombs", "sections": [
			{ "title": "Timing", "items": [
				{ "key": "bomb_fuse_time", "label": "Fuse time (s)", "min": 0.5, "max": 5.0, "step": 0.1 },
				{ "key": "bomb_reload_time", "label": "Bomb reload time (s)", "min": 0.1, "max": 10.0, "step": 0.1 },
				{ "key": "explosion_duration", "label": "Explosion duration (s)", "min": 0.1, "max": 3.0, "step": 0.1, "advanced": true },
				{ "key": "blocks_break_when_fire_ends", "label": "Blocks break when the fire ends (off = instantly)", "advanced": true },
			]},
			{ "title": "Kicking & throwing", "items": [
				{ "key": "bomb_throw_distance", "label": "Throw distance (tiles)", "min": 1, "max": 10, "step": 1 },
				{ "key": "bomb_move_delay", "label": "Kicked bomb step time (s)", "min": 0.02, "max": 0.5, "step": 0.01, "advanced": true },
				{ "key": "bomb_fly_delay", "label": "Thrown bomb step time (s)", "min": 0.02, "max": 0.5, "step": 0.01, "advanced": true },
			]},
		]},
		{ "tab": "Power-ups", "sections": [
			{ "title": "Power-ups", "items": [
				{ "key": "powerup_drop_chance", "label": "Power-up drop chance", "min": 0.0, "max": 1.0, "step": 0.05 },
				{ "key": "curse_drop_chance", "label": "Of what crates drop, curses (%)", "min": 0, "max": 100, "step": 5 },
				{ "key": "blessing_drop_chance", "label": "Of what crates drop, blessings (%)", "min": 0, "max": 100, "step": 5 },
				{ "key": "item_drop_chance", "label": "Of what crates drop, items (%)", "min": 0, "max": 100, "step": 5 },
				{ "key": "speed_powerup_bonus", "label": "Speed power-up bonus (tiles/s)", "min": 0.25, "max": 5.0, "step": 0.25, "advanced": true },
			]},
			{ "title": "When a player dies", "items": [
				{ "key": "death_drops", "label": "Their power-ups",
					"options": ["Go with them", "Fly off around where they died", "Fly off all over the arena"] },
				{ "key": "death_drop_percent", "label": "Share of them that fly off (%)", "min": 0, "max": 100, "step": 10 },
			]},
			{ "title": "Curses", "items": [
				{ "key": "curses_spread", "label": "Curses spread to players they touch" },
				{ "key": "curse_bombs_interval", "label": "Bombs curse drops a bomb every (s)", "min": 0.05, "max": 5.0, "step": 0.05 },
				{ "key": "curse_bombs_thrown", "label": "Bombs curse throws each bomb as soon as it's dropped (with throw)" },
				{ "key": "curse_when_cursed", "label": "Already cursed, touching another curse",
					"options": ["Stack: both curses at once", "Leave it there", "Replace the old curse",
						"Knock it away", "Replace - the old one is knocked away"] },
				{ "key": "curse_when_blasted", "label": "Curse on the floor hit by an explosion",
					"options": ["Destroyed", "Not affected", "Knocked away"] },
				{ "key": "curse_speed", "label": "Speed curse speed (tiles/s)", "min": 1.0, "max": 30.0, "step": 0.5, "advanced": true },
				{ "key": "curse_sluggish_speed", "label": "Sluggish curse speed (tiles/s)", "min": 0.5, "max": 5.0, "step": 0.25, "advanced": true },
				{ "key": "curse_slippery_grip", "label": "Slippery curse: grip in free movement (lower = slipperier; ice is 2.5)", "min": 0.1, "max": 2.5, "step": 0.1, "advanced": true },
				{ "key": "curse_slow_reload_factor", "label": "Slow reload curse: bombs come back this many times slower", "min": 1.5, "max": 10.0, "step": 0.5, "advanced": true },
				{ "key": "curse_leaky_interval", "label": "Leaky pockets curse: a power-up pops out every (s)", "min": 0.5, "max": 10.0, "step": 0.5, "advanced": true },
				{ "key": "curse_blind_radius", "label": "Blind curse: how far you see (tiles)", "min": 1.0, "max": 6.0, "step": 0.5, "advanced": true },
				{ "key": "curse_paranoia_interval", "label": "Paranoia curse: a fake bomb every (s)", "min": 0.3, "max": 5.0, "step": 0.1, "advanced": true },
			]},
			{ "title": "Chance of each (of the curses crates drop)", "items": [
				{ "key": "curse_speed_weight", "label": "Speed: very fast, can't slow down", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_invert_weight", "label": "Invert: controls turned around", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_bombs_weight", "label": "Bombs: drops bombs non-stop", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_blind_weight", "label": "Blind: only see a little round you (your own screen online)", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_emp_weight", "label": "EMP: your power-ups switched off", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_sluggish_weight", "label": "Sluggish: very slow", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_slippery_weight", "label": "Slippery: every floor is ice", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_autorun_weight", "label": "Autorun: can't stop, only turn", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_slow_reload_weight", "label": "Slow reload: bombs come back much slower", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_leaky_weight", "label": "Leaky pockets: your power-ups pop out one by one", "min": 0, "max": 100, "step": 5, "share": "curses" },
				{ "key": "curse_paranoia_weight", "label": "Paranoia: fake bombs go off round you (your own screen online)", "min": 0, "max": 100, "step": 5, "share": "curses" },
			]},
			{ "title": "How long curses last (s)", "items": [
				{ "key": "curse_speed_duration", "label": "Speed", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_invert_duration", "label": "Invert", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_bombs_duration", "label": "Bombs", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_blind_duration", "label": "Blind", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_emp_duration", "label": "EMP", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_sluggish_duration", "label": "Sluggish", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_slippery_duration", "label": "Slippery", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_autorun_duration", "label": "Autorun", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_slow_reload_duration", "label": "Slow reload", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_leaky_duration", "label": "Leaky pockets", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_paranoia_duration", "label": "Paranoia", "min": 1.0, "max": 30.0, "step": 1.0 },
			]},
		]},
		{ "tab": "Blessings", "sections": [
			{ "title": "Blessings", "items": [
				{ "key": "blessing_when_blessed", "label": "Already blessed, touching another blessing",
					"options": ["Stack: both blessings at once", "Leave it there", "Replace: the old one burns up",
						"Knock it away", "Replace - the old one is knocked away"] },
				{ "key": "blessing_when_blasted", "label": "Blessing on the floor hit by an explosion",
					"options": ["Destroyed", "Not affected", "Knocked away"] },
				{ "key": "blessed_ignore_curses", "label": "Blessed players can't be cursed" },
				{ "key": "cursed_ignore_blessings", "label": "Cursed players can't be blessed" },
				{ "key": "impervious_touch", "label": "...and a curse or blessing they touch",
					"options": ["Stays there", "Is knocked away", "Burns up"] },
			]},
			{ "title": "Chance of each (of the blessings crates drop)", "items": [
				{ "key": "blessing_chomp_weight", "label": "Chomper: walk into players to eat them (no bombs)", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_ghost_weight", "label": "Ghost: through walls, can't be hurt (no bombs, no pickups)", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_max_fire_weight", "label": "Max fire: your bombs reach across the arena", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_frenzy_weight", "label": "Frenzy: no bomb limit", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_pierce_weight", "label": "Piercing fire: your fire goes through crates", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_lucky_weight", "label": "Lucky: crates you blow up always drop a power-up", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_juggernaut_weight", "label": "Juggernaut: walk into crates to smash them, kick bombs", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_time_stop_weight", "label": "Time stop: other bombs stop ticking, others slow down", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_blink_weight", "label": "Blink: fire teleports you to a safe tile instead", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_magnet_weight", "label": "Magnet: power-ups nearby fly to you", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_sapper_weight", "label": "Sapper: walk over other players' bombs to defuse them", "min": 0, "max": 100, "step": 5, "share": "blessings" },
				{ "key": "blessing_superbomb_weight", "label": "Superbomb: your fire destroys everything but the void", "min": 0, "max": 100, "step": 5, "share": "blessings" },
			]},
			{ "title": "How long each lasts (s)", "items": [
				{ "key": "blessing_chomp_duration", "label": "Chomper", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_ghost_duration", "label": "Ghost", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_max_fire_duration", "label": "Max fire", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_frenzy_duration", "label": "Frenzy", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_pierce_duration", "label": "Piercing fire", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_lucky_duration", "label": "Lucky", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_juggernaut_duration", "label": "Juggernaut", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_time_stop_duration", "label": "Time stop", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_blink_duration", "label": "Blink", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_magnet_duration", "label": "Magnet", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_sapper_duration", "label": "Sapper", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_superbomb_duration", "label": "Superbomb", "min": 1.0, "max": 30.0, "step": 1.0 },
			]},
			{ "title": "Tuning", "items": [
				{ "key": "blessing_magnet_radius", "label": "Magnet: reach (tiles)", "min": 1.0, "max": 10.0, "step": 0.5 },
				{ "key": "blessing_time_stop_slowdown", "label": "Time stop: others slower by (%)", "min": 0, "max": 90, "step": 5 },
			]},
		]},
		{ "tab": "Items", "sections": [
			{ "title": "Items (used with the interact button)", "items": [
				{ "key": "item_when_holding", "label": "Already holding one, touching another",
					"options": ["Leave it there", "Take it - the old one's gone", "Knock it away",
						"Take it - the old one is knocked away"] },
				{ "key": "item_when_blasted", "label": "Item on the floor hit by an explosion",
					"options": ["Destroyed", "Not affected", "Knocked away"] },
				{ "key": "item_aim_time", "label": "Aiming: goes off by itself after (s)", "min": 1.0, "max": 15.0, "step": 0.5 },
			]},
			{ "title": "Chance of each (of the items crates drop)", "items": [
				{ "key": "item_mega_bomb_weight", "label": "Mega bomb: full-range fire through everything", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_laser_weight", "label": "Laser: a beam you steer", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_orbital_weight", "label": "Orbital strike: missiles where you aim", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_panic_weight", "label": "Panic button: jump to safety", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_teleport_weight", "label": "Teleport: jump where you aim", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_remote_bomb_weight", "label": "Remote bomb: goes off when you say", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_mine_weight", "label": "Land mine: goes off when stepped on", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_swap_weight", "label": "Swap ray: trade places with someone in front", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_shockwave_weight", "label": "Shockwave: kicks nearby bombs away", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_curse_grenade_weight", "label": "Curse grenade: curses the nearest player", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_decoy_weight", "label": "Decoy: a fake you wanders off", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_portal_weight", "label": "Portals: a pair of your own", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_smoke_weight", "label": "Smoke bomb: hides everyone in a cloud", "min": 0, "max": 100, "step": 5, "share": "items" },
				{ "key": "item_void_bomb_weight", "label": "Void bomb: the tiles round it fall into the void", "min": 0, "max": 100, "step": 5, "share": "items" },
			]},
			{ "title": "Mega bomb", "items": [
				{ "key": "item_mega_bomb_fuse", "label": "Fuse (s)", "min": 0.5, "max": 8.0, "step": 0.5 },
			]},
			{ "title": "Laser", "items": [
				{ "key": "item_laser_time", "label": "Burns for (s)", "min": 1.0, "max": 15.0, "step": 0.5 },
				{ "key": "item_laser_warning", "label": "Warning before it strikes (s)", "min": 0.0, "max": 2.0, "step": 0.1 },
				{ "key": "item_laser_speed", "label": "Beam's top speed (tiles/s)", "min": 1.0, "max": 10.0, "step": 0.5 },
				{ "key": "item_laser_grip", "label": "Grip (lower = drifts more; a player on ice: 2.5)", "min": 0.2, "max": 5.0, "step": 0.1 },
			]},
			{ "title": "Orbital strike", "items": [
				{ "key": "item_orbital_delay", "label": "Wait before it hits (s)", "min": 0.0, "max": 5.0, "step": 0.1 },
				{ "key": "item_orbital_missiles", "label": "Missiles", "min": 1, "max": 20, "step": 1 },
				{ "key": "item_orbital_radius", "label": "Spread (tiles)", "min": 0.5, "max": 5.0, "step": 0.5 },
				{ "key": "item_orbital_range", "label": "Each missile's fire range", "min": 0, "max": 5, "step": 1 },
			]},
			{ "title": "Panic button", "items": [
				{ "key": "item_panic_grace", "label": "Can't be hurt after the jump for (s)", "min": 0.0, "max": 5.0, "step": 0.1 },
			]},
			{ "title": "Remote bomb", "items": [
				{ "key": "item_remote_bomb_range", "label": "Fire range (0 = the player's own)", "min": 0, "max": 10, "step": 1 },
			]},
			{ "title": "Land mine", "items": [
				{ "key": "item_mine_range", "label": "Fire range", "min": 0, "max": 6, "step": 1 },
				{ "key": "item_mine_hurts_owner", "label": "Its owner sets it off too, once they've stepped off it" },
				{ "key": "item_mine_shared_look", "label": "Others' mines on a screen several players share",
					"options": ["A faint outline", "Plain to see"] },
			]},
			{ "title": "Swap ray", "items": [
				{ "key": "item_swap_time", "label": "The swap takes (s)", "min": 0.0, "max": 2.0, "step": 0.05 },
				{ "key": "item_swap_grace", "label": "Both can't be hurt after it for (s)", "min": 0.0, "max": 5.0, "step": 0.1 },
			]},
			{ "title": "Shockwave", "items": [
				{ "key": "item_shockwave_radius", "label": "Reach (tiles)", "min": 1.0, "max": 10.0, "step": 0.5 },
			]},
			{ "title": "Decoy", "items": [
				{ "key": "item_decoy_time", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "item_decoy_speed", "label": "Wanders at (tiles/s)", "min": 0.5, "max": 8.0, "step": 0.1 },
			]},
			{ "title": "Portals", "items": [
				{ "key": "item_portal_time", "label": "A pair lasts (s, 0 = the whole round)", "min": 0.0, "max": 120.0, "step": 5.0 },
			]},
			{ "title": "Smoke bomb", "items": [
				{ "key": "item_smoke_radius", "label": "Cloud size (tiles)", "min": 1.0, "max": 6.0, "step": 0.5 },
				{ "key": "item_smoke_time", "label": "Hangs for (s)", "min": 1.0, "max": 20.0, "step": 1.0 },
			]},
			{ "title": "Void bomb", "items": [
				{ "key": "item_void_bomb_size", "label": "Area that falls away",
					"options": ["Just its own tile", "3 x 3", "5 x 5", "7 x 7"] },
			]},
		]},
		{ "tab": "Sudden Death", "sections": [
			{ "title": "When", "items": [
				{ "key": "sudden_death_time", "label": "Sudden death after (s, 0 = never)", "min": 0.0, "max": 600.0, "step": 10.0 },
			]},
			{ "title": "Scenario chances", "items": [
				{ "key": "sudden_death_weight_bombs", "label": "Bombs fall from the sky", "min": 0, "max": 100, "step": 5, "share": "sudden_death" },
				{ "key": "sudden_death_weight_missiles", "label": "Missiles rain down", "min": 0, "max": 100, "step": 5, "share": "sudden_death" },
				{ "key": "sudden_death_weight_void", "label": "The arena falls into the void", "min": 0, "max": 100, "step": 5, "share": "sudden_death" },
				{ "key": "sudden_death_weight_snail", "label": "A snail comes for you", "min": 0, "max": 100, "step": 5, "share": "sudden_death" },
				{ "key": "sudden_death_weight_tag", "label": "Tag: whoever's tagged at the end dies", "min": 0, "max": 100, "step": 5, "share": "sudden_death" },
				{ "key": "sudden_death_weight_fog", "label": "Deadly fog closes in", "min": 0, "max": 100, "step": 5, "share": "sudden_death" },
				{ "key": "sudden_death_weight_laser", "label": "Laser beams from the sky", "min": 0, "max": 100, "step": 5, "share": "sudden_death" },
			]},
			{ "title": "Bombs and missiles from the sky", "items": [
				{ "key": "sky_warning_time", "label": "Crosshair warning before each lands (s)", "min": 0.3, "max": 4.0, "step": 0.1 },
				{ "key": "sky_drop_interval", "label": "Time between drops at first (s)", "min": 0.2, "max": 6.0, "step": 0.1, "advanced": true },
				{ "key": "sky_drop_speedup", "label": "Drops come faster by (% each drop)", "min": 0.0, "max": 30.0, "step": 1.0, "advanced": true },
				{ "key": "sky_drop_count", "label": "Bombs per drop at first", "min": 1, "max": 8, "step": 1, "advanced": true },
				{ "key": "sky_drop_more_every", "label": "One more per drop every (s, 0 = never)", "min": 0.0, "max": 60.0, "step": 1.0, "advanced": true },
				{ "key": "sky_bomb_fuse", "label": "Falling bomb fuse once landed (s)", "min": 0.3, "max": 6.0, "step": 0.1 },
				{ "key": "sky_bomb_range", "label": "Falling bomb fire range", "min": 1, "max": 10, "step": 1 },
				{ "key": "sky_missile_range", "label": "Missile fire range", "min": 1, "max": 10, "step": 1 },
			]},
			{ "title": "The void", "items": [
				{ "key": "void_interval", "label": "Time between tiles falling away at first (s)", "min": 0.1, "max": 5.0, "step": 0.1 },
				{ "key": "void_speedup", "label": "Tiles fall away faster by (% each tile)", "min": 0.0, "max": 20.0, "step": 0.5, "advanced": true },
				{ "key": "void_escape_time", "label": "Time to step off a tile falling away under you (s)", "min": 0.0, "max": 3.0, "step": 0.1 },
			]},
			{ "title": "The snail", "items": [
				{ "key": "snail_speed", "label": "Speed at first (tiles/s)", "min": 0.1, "max": 5.0, "step": 0.1 },
				{ "key": "snail_acceleration", "label": "Gets faster by (tiles/s, every second)", "min": 0.0, "max": 0.5, "step": 0.01 },
			]},
			{ "title": "Tag", "items": [
				{ "key": "tag_time", "label": "Everyone tagged dies after (s)", "min": 5.0, "max": 60.0, "step": 1.0 },
				{ "key": "tag_back_delay", "label": "No tag-backs for (s)", "min": 0.0, "max": 5.0, "step": 0.1, "advanced": true },
			]},
			{ "title": "Deadly fog", "items": [
				{ "key": "fog_interval", "label": "A tile fills with poison every (s)", "min": 0.05, "max": 3.0, "step": 0.05 },
				{ "key": "fog_variability", "label": "How unevenly it closes in (%)", "min": 0, "max": 100, "step": 5 },
			]},
			{ "title": "Laser beams", "items": [
				{ "key": "laser_warning_time", "label": "Warning before a beam appears (s)", "min": 0.3, "max": 5.0, "step": 0.1 },
				{ "key": "laser_speed", "label": "Speed at first (tiles/s)", "min": 0.2, "max": 8.0, "step": 0.1 },
				{ "key": "laser_acceleration", "label": "Gets faster by (tiles/s, every second)", "min": 0.0, "max": 1.0, "step": 0.01 },
				{ "key": "laser_spawn_interval", "label": "Another beam every (s, 0 = just one)", "min": 0.0, "max": 60.0, "step": 1.0 },
			]},
		]},
	],
}

## GameSettings values that are in neither menu: choices made elsewhere, or
## the menus' own state.
const NOT_IN_MENUS: Array[String] = ["custom_level_path", "show_advanced_settings", "online_address", "online_port",
	"match_levels", "match_wins", "match_shuffle", "match_level_rules", "debug_bomb_cells", "debug_invincible"]


## A dropdown's choices as [[setting value, label], ...]: its "options"
## (valued 0, 1, 2...), or the list named by "options_from" - worked out for
## the screen the game is on.
static func choices_for(item: Dictionary) -> Array[Array]:
	match item.get("options_from", ""):
		"resolutions":
			return Graphics.resolution_choices()
		"aspect_ratios":
			return Graphics.aspect_choices()
	var choices: Array[Array] = []
	var options: Array = item.get("options", [])
	for i in options.size():
		choices.append([i, options[i]])
	return choices


## A setting and a value of it as a menu would show them, e.g.
## "Start with kick: on" or "Movement mode: Grid (smooth)".
static func describe(key: String, value: Variant) -> String:
	for menu: String in MENUS:
		for tab: Dictionary in MENUS[menu]:
			for section: Dictionary in tab["sections"]:
				for item: Dictionary in section["items"]:
					if item["key"] == key:
						return "%s: %s" % [item["label"], _value_text(item, value)]
	return "%s: %s" % [key, value]


static func _value_text(item: Dictionary, value: Variant) -> String:
	if item.has("options") or item.has("options_from"):
		for choice: Array in choices_for(item):
			if choice[0] == value:
				return str(choice[1])
	if value is bool:
		return "on" if value else "off"
	if value is float:
		return str(snappedf(value, 0.01))
	return str(value)


static func title(menu: String) -> String:
	return "Settings" if menu == USER else "Match Settings"


static func tabs(menu: String) -> Array:
	return MENUS[menu]


## Every setting key in a menu.
static func keys(menu: String) -> Array[String]:
	var result: Array[String] = []
	for tab: Dictionary in MENUS[menu]:
		for section: Dictionary in tab["sections"]:
			for item: Dictionary in section["items"]:
				result.append(item["key"])
	return result


## The sections of a tab with only the items to show (advanced ones only if
## `advanced`); sections left empty are dropped.
static func visible_sections(tab: Dictionary, advanced: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for section: Dictionary in tab["sections"]:
		var items: Array = section["items"].filter(func(item: Dictionary) -> bool:
			return advanced or not item.get("advanced", false))
		if not items.is_empty():
			result.append({ "title": section["title"], "items": items })
	return result
