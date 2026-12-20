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
##   "linked": "<group>"        a percentage of a group that must add up to
##                              100: moving its slider rebalances the others
##                              (typing a value doesn't - see settings_menu)
##   "scale": <n>               shown and typed as the setting times n (e.g.
##                              a 0-1 chance as 0-100%); min/max/step in
##                              those units
##
## A section with "touch": true is only shown where there's a touchscreen
## (Platform.has_touchscreen); one with "desktop": true not on a phone or
## tablet (Platform.is_mobile - the window's settings: the game is the
## screen there).
##
## A section's items can also hold headings - { "heading": "Blind" } - that
## start a subsection: the settings after it, up to the next heading, are
## about that. Use settings_in() to go through only the settings.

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
		{ "tab": "Controls", "custom": "controls", "sections": [
			# (only where there's a touchscreen - see visible_sections)
			{ "title": "Touch controls", "touch": true, "items": [
				{ "key": "touch_stick_side", "label": "Movement stick", "options": ["On the right", "On the left"] },
			]},
		]},
		{ "tab": "Display", "sections": [
			{ "title": "Graphics", "desktop": true, "items": [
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
			{ "title": "Arena", "items": [
				{ "key": "void_look", "label": "How the void looks",
					"options": ["Starfield", "Glowing edge", "Receding walls", "Plain dark pit"] },
			]},
			{ "title": "Content", "items": [
				{ "key": "gore_family_friendly", "label": "Family-friendly gore (rainbows, glitter and candy)" },
			]},
		]},
		{ "tab": "Language", "sections": [
			{ "title": "Language", "items": [
				{ "key": "language", "label": "Language of the game", "options": ["The computer's language", "English", "Polski"] },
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
		]},
		{ "tab": "Tiles", "sections": [
			{ "title": "Sticky goo", "titled": true, "items": [
				{ "key": "sticky_slowdown", "label": "Slows players by (%)", "min": 0.0, "max": 90.0, "step": 5.0 },
				{ "key": "sticky_bomb_slowdown", "label": "Slows kicked bombs by (%, 100 = stops them)", "min": 0.0, "max": 100.0, "step": 5.0 },
			]},
			{ "title": "Teleporters", "titled": true, "items": [
				{ "key": "teleporter_resend_time", "label": "Standing on one sends you again after (s, 0 = never)", "min": 0.0, "max": 10.0, "step": 0.5 },
			]},
			{ "title": "Player launch pads", "titled": true, "items": [
				{ "key": "player_launch_safe_landing", "label": "Land players somewhere safe, with room to bomb and get away (off = anywhere)" },
			]},
			{ "title": "Conveyors", "titled": true, "items": [
				{ "key": "conveyor_move_interval", "label": "Step time for bombs (s)", "min": 0.05, "max": 1.0, "step": 0.05, "advanced": true },
				{ "key": "conveyor_player_push", "label": "Push on players and bodies (tiles/s)", "min": 0.0, "max": 5.0, "step": 0.25, "advanced": true },
			]},
			{ "title": "Speed mist", "titled": true, "items": [
				{ "key": "speed_mist_boost", "label": "Makes players faster by (%)", "min": 0.0, "max": 200.0, "step": 5.0 },
				{ "key": "speed_mist_linger", "label": "The boost lasts after leaving the mist (s)", "min": 0.0, "max": 10.0, "step": 0.25 },
			]},
			{ "title": "Poison mist", "titled": true, "items": [
				{ "key": "poison_mist_time", "label": "Kills after (s inside)", "min": 0.5, "max": 15.0, "step": 0.25 },
				{ "key": "poison_recovery_time", "label": "Full recovery takes (s outside)", "min": 0.25, "max": 15.0, "step": 0.25 },
			]},
			{ "title": "Daze mist", "titled": true, "items": [
				{ "key": "daze_mist_delay", "label": "Turns the controls around after this long in it (s)", "min": 0.0, "max": 5.0, "step": 0.25 },
				{ "key": "daze_mist_linger", "label": "Controls stay turned around after leaving it (s)", "min": 0.0, "max": 5.0, "step": 0.25 },
			]},
			{ "title": "Gas mist", "titled": true, "items": [
				{ "key": "gas_mist_regrow", "label": "A burnt-out cloud comes back after (s, 0 = never)", "min": 0.0, "max": 60.0, "step": 1.0 },
			]},
			{ "title": "Storm mist", "titled": true, "items": [
				{ "key": "storm_mist_interval", "label": "Lightning strikes every (s, give or take)", "min": 0.5, "max": 20.0, "step": 0.5 },
				{ "key": "storm_mist_warning", "label": "Warning before it strikes (s)", "min": 0.25, "max": 5.0, "step": 0.25 },
				{ "key": "storm_mist_tiles_per_strike", "label": "A cloud gets one strike per (tiles of cloud)", "min": 1.0, "max": 50.0, "step": 1.0, "advanced": true },
			]},
			{ "title": "Brittle bridge", "titled": true, "items": [
				{ "key": "brittle_bridge_delay", "label": "Gives way after being stepped on (s)", "min": 0.0, "max": 5.0, "step": 0.05 },
				{ "key": "brittle_bridge_regrows", "label": "Grows back after falling" },
				{ "key": "brittle_bridge_regrow_time", "label": "Grows back after (s)", "min": 0.5, "max": 60.0, "step": 0.5 },
			]},
			{ "title": "Timed bridge", "titled": true, "items": [
				{ "key": "timed_bridge_up_time", "label": "Stays up for (s)", "min": 0.25, "max": 30.0, "step": 0.25 },
				{ "key": "timed_bridge_down_time", "label": "Stays gone for (s)", "min": 0.25, "max": 30.0, "step": 0.25 },
			]},
			{ "title": "Bomb spawner", "titled": true, "items": [
				{ "key": "bomb_spawner_range", "label": "Its bombs' fire range (tiles)", "min": 1.0, "max": 20.0, "step": 1.0 },
				{ "key": "bomb_spawner_fuse", "label": "Its bombs' fuse (s)", "min": 0.5, "max": 10.0, "step": 0.25 },
			]},
		]},
		{ "tab": "Players", "sections": [
			{ "title": "Movement", "items": [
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
				{ "key": "bomb_blast_warning", "label": "Bombs show where their fire will reach",
					"options": ["Never", "On extra large levels", "On every level"] },
				{ "key": "bomb_reload_time", "label": "Bomb reload time (s)", "min": 0.1, "max": 10.0, "step": 0.1 },
				{ "key": "explosion_duration", "label": "Explosion duration (s)", "min": 0.1, "max": 3.0, "step": 0.1, "advanced": true },
				{ "key": "blocks_break_when_fire_ends", "label": "Blocks break when the fire ends (off = instantly)", "advanced": true },
			]},
		]},
		{ "tab": "Pickups", "sections": [
			{ "title": "Drop chances", "items": [
				{ "key": "powerup_drop_chance", "label": "Crates that drop something (%)", "min": 0, "max": 100, "step": 5, "scale": 100 },
				{ "key": "crate_max_pickups", "label": "Most pickups in a crate", "min": 1, "max": 6, "step": 1 },
				{ "key": "crate_extra_pickup_chance", "label": "Chance of each one more, past the first (%)", "min": 0, "max": 100, "step": 5 },
				{ "heading": "What they drop" },
				{ "key": "powerup_share", "label": "Power-ups", "min": 0, "max": 100, "step": 1, "linked": "kinds" },
				{ "key": "curse_drop_chance", "label": "Curses", "min": 0, "max": 100, "step": 1, "linked": "kinds" },
				{ "key": "blessing_drop_chance", "label": "Blessings", "min": 0, "max": 100, "step": 1, "linked": "kinds" },
				{ "key": "item_drop_chance", "label": "Items", "min": 0, "max": 100, "step": 1, "linked": "kinds" },
				{ "heading": "Of the power-ups" },
				{ "key": "powerup_extra_bomb_weight", "label": "Extra bomb", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_fire_range_weight", "label": "Fire range", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_speed_weight", "label": "Speed", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_kick_weight", "label": "Kick", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_throw_weight", "label": "Throw", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_radar_weight", "label": "Radar: points to players off the screen (only drops where the Radar rules below allow - with both on, never)", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_pierce_weight", "label": "Piercing fire: your fire goes through crates, for good", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_superbomb_weight", "label": "Superbomb: your fire destroys everything but the void, for good", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_max_fire_weight", "label": "Max fire: your fire reaches across the arena, for good", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_life_weight", "label": "Extra life", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "key": "powerup_clone_weight", "label": "Clone: a second you, on the same controls", "min": 0, "max": 100, "step": 1, "linked": "powerups" },
				{ "heading": "Of the curses" },
				{ "key": "curse_speed_weight", "label": "Speed: very fast, can't slow down", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_invert_weight", "label": "Invert: controls turned around", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_bombs_weight", "label": "Bombs: drops bombs non-stop", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_blind_weight", "label": "Blind: only see a little round you (your own screen online)", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_emp_weight", "label": "EMP: your power-ups switched off", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_sluggish_weight", "label": "Sluggish: very slow", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_slippery_weight", "label": "Slippery: every floor is ice", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_autorun_weight", "label": "Autorun: can't stop, only turn", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_slow_reload_weight", "label": "Slow reload: bombs come back much slower", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_leaky_weight", "label": "Leaky pockets: your power-ups pop out one by one", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "key": "curse_paranoia_weight", "label": "Paranoia: fake bombs go off round you (your own screen online)", "min": 0, "max": 100, "step": 1, "linked": "curses" },
				{ "heading": "Of the blessings" },
				{ "key": "blessing_chomp_weight", "label": "Chomper: walk into players to eat them (no bombs)", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_ghost_weight", "label": "Ghost: through walls, can't be hurt (no bombs, no pickups)", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_max_fire_weight", "label": "Max fire: your bombs reach across the arena", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_frenzy_weight", "label": "Frenzy: no bomb limit", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_pierce_weight", "label": "Piercing fire: your fire goes through crates", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_lucky_weight", "label": "Lucky: crates you blow up always drop a power-up", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_juggernaut_weight", "label": "Juggernaut: walk into crates to smash them, kick bombs", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_time_stop_weight", "label": "Time stop: other bombs stop ticking, others slow down", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_blink_weight", "label": "Blink: fire teleports you to a safe tile instead", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_magnet_weight", "label": "Magnet: power-ups nearby fly to you", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_sapper_weight", "label": "Sapper: walk over other players' bombs to defuse them", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_superbomb_weight", "label": "Superbomb: your fire destroys everything but the void", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "key": "blessing_force_field_weight", "label": "Force field: fire can't hurt you, others' bombs next to you are flung away", "min": 0, "max": 100, "step": 1, "linked": "blessings" },
				{ "heading": "Of the items" },
				{ "key": "item_mega_bomb_weight", "label": "Mega bomb: full-range fire through everything", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_laser_weight", "label": "Laser: a beam you steer", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_orbital_weight", "label": "Orbital strike: missiles where you aim", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_panic_weight", "label": "Panic button: jump to safety", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_teleport_weight", "label": "Teleport: jump where you aim", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_remote_bomb_weight", "label": "Remote bomb: goes off when you say", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_mine_weight", "label": "Land mine: goes off when stepped on", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_swap_weight", "label": "Swap ray: trade places with someone in front", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_shockwave_weight", "label": "Shockwave: kicks nearby bombs away", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_curse_grenade_weight", "label": "Curse grenade: curses the nearest player", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_decoy_weight", "label": "Decoy: a fake you wanders off", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_portal_weight", "label": "Portals: a pair of your own", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_smoke_weight", "label": "Smoke bomb: hides everyone in a cloud", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_void_bomb_weight", "label": "Void bomb: the tiles round it fall into the void", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_supply_drop_weight", "label": "Supply drop: pickups come down by parachute next to you", "min": 0, "max": 100, "step": 1, "linked": "items" },
				{ "key": "item_gas_vent_weight", "label": "Gas vent: puts down a vent that puffs explosive gas", "min": 0, "max": 100, "step": 1, "linked": "items" },
			]},
			{ "title": "Parachute drops", "items": [
				{ "key": "airdrop_interval", "label": "A pickup comes down by parachute every (s, 0 = never)", "min": 0.0, "max": 120.0, "step": 5.0 },
				{ "key": "airdrop_randomness", "label": "Give or take (s)", "min": 0.0, "max": 60.0, "step": 1.0 },
				{ "key": "airdrop_curses", "label": "Curses can come down too (else power-ups, blessings and items)" },
			]},
			{ "title": "When a player dies", "items": [
				{ "key": "death_drops", "label": "Their power-ups", "options": ["Disappear", "Scatter"] },
				{ "key": "death_drop_percent", "label": "Share of them that scatter (%)", "min": 0, "max": 100, "step": 10 },
				{ "key": "death_drop_radius", "label": "Scatter within (tiles, 0 = anywhere in the arena)", "min": 0.0, "max": 10.0, "step": 0.5 },
				{ "key": "item_drop_on_death", "label": "The items they carried scatter too" },
			]},
			{ "title": "At the start of each round", "items": [
				{ "key": "starting_max_bombs", "label": "Bombs everyone starts with", "min": 1, "max": 10, "step": 1 },
				{ "key": "starting_bomb_range", "label": "Fire range everyone starts with", "min": 1, "max": 10, "step": 1 },
				{ "key": "starting_lives", "label": "Lives everyone starts with (1 = one hit and you're out)", "min": 1, "max": 9, "step": 1 },
				{ "key": "starting_speed_powerups", "label": "Speed power-ups everyone starts with", "min": 0, "max": 10, "step": 1 },
				{ "key": "starting_clones", "label": "Clones everyone starts with (up to the most clones anyone can have)", "min": 0, "max": 4, "step": 1 },
				{ "key": "starting_has_kick", "label": "Everyone starts with kick" },
				{ "key": "starting_has_throw", "label": "Everyone starts with throw" },
				{ "key": "starting_has_radar", "label": "Everyone starts with radar" },
				{ "key": "starting_has_pierce", "label": "Everyone starts with piercing fire" },
				{ "key": "starting_has_superbomb", "label": "Everyone starts with superbomb" },
				{ "key": "starting_has_max_fire", "label": "Everyone starts with max fire" },
				{ "key": "start_curse", "label": "Everyone starts cursed with", "options_from": "start_curses" },
				{ "key": "start_blessing", "label": "Everyone starts blessed with", "options_from": "start_blessings" },
				{ "key": "start_item", "label": "Everyone starts holding", "options_from": "start_items" },
			]},
			{ "title": "Power-ups", "items": [
				{ "key": "powerup_when_blasted", "label": "Power-up on the floor hit by an explosion",
					"options": ["Destroyed", "Not affected", "Knocked away"] },
				{ "key": "powerup_lifetime", "label": "One left on the floor vanishes after (s, 0 = never)", "min": 0.0, "max": 120.0, "step": 5.0 },
				{ "key": "powerup_immunity_time", "label": "Fire can't burn any new pickup for (s)", "min": 0.0, "max": 3.0, "step": 0.1, "advanced": true },
				{ "heading": "Extra bomb" },
				{ "key": "max_bombs_cap", "label": "Most bombs anyone can have (0 = no limit)", "min": 0, "max": 20, "step": 1 },
				{ "heading": "Fire range" },
				{ "key": "bomb_range_cap", "label": "Most fire range anyone can have (0 = no limit)", "min": 0, "max": 20, "step": 1 },
				{ "heading": "Speed" },
				{ "key": "speed_powerup_bonus", "label": "Faster by (tiles/s, each)", "min": 0.25, "max": 5.0, "step": 0.25 },
				{ "key": "speed_powerups_cap", "label": "Most speed power-ups anyone can have (0 = no limit)", "min": 0, "max": 20, "step": 1 },
				{ "heading": "Kick" },
				{ "key": "kick_distance", "label": "A kicked bomb slides at most (tiles, 0 = until stopped)", "min": 0, "max": 15, "step": 1 },
				{ "key": "kick_through_players", "label": "Kicked bombs slide on under players (rather than stop)" },
				{ "key": "bomb_move_delay", "label": "Kicked bomb step time (s)", "min": 0.02, "max": 0.5, "step": 0.01, "advanced": true },
				{ "heading": "Throw" },
				{ "key": "bomb_throw_distance", "label": "Throw distance (tiles)", "min": 1, "max": 10, "step": 1 },
				{ "key": "throw_wraps", "label": "Thrown off the arena's edge, bombs come in on the other side" },
				{ "key": "bomb_fly_delay", "label": "Thrown bomb step time (s)", "min": 0.02, "max": 0.5, "step": 0.01, "advanced": true },
				{ "heading": "Extra life" },
				{ "key": "max_lives", "label": "Most lives anyone can have with extra lives (0 = no limit)", "min": 0, "max": 20, "step": 1 },
				{ "key": "lives_respawn_delay", "label": "Back after losing one (s)", "min": 0.0, "max": 5.0, "step": 0.1 },
				{ "key": "lives_respawn_invulnerability", "label": "Can't be hurt for (s) when back", "min": 0.0, "max": 10.0, "step": 0.5 },
				{ "heading": "Clone" },
				{ "key": "clone_max", "label": "Most clones anyone can have at once", "min": 1, "max": 4, "step": 1 },
				{ "key": "clone_shared_pickups", "label": "Clones share everything: what one picks up, all get" },
				{ "key": "clone_lost_powers", "label": "One dies: the power-ups it had that the others don't",
					"options": ["Are lost", "Go to another copy", "Scatter"] },
				{ "key": "clone_camera", "label": "Extra large levels: the camera",
					"options": ["Keeps you and your clones on the screen (zooming out)", "Stays on you (arrows point to your clones)",
						"Splits the screen: you and your clone"] },
				{ "heading": "Radar" },
				{ "key": "radar_only_extra_large", "label": "Only drops on extra large levels (elsewhere everyone's on the screen)" },
				{ "key": "radar_built_in_extra_large", "label": "On extra large levels everyone has it from the start, and can't lose it (so it doesn't drop there)" },
			]},
			{ "title": "Curses", "items": [
				{ "key": "curses_spread", "label": "Curses spread to players they touch" },
				{ "key": "curse_when_cursed", "label": "Already cursed, touching another curse",
					"options": ["Stack: both curses at once", "Leave it there", "Replace the old curse",
						"Knock it away", "Replace - the old one is knocked away"] },
				{ "key": "curse_when_blasted", "label": "Curse on the floor hit by an explosion",
					"options": ["Destroyed", "Not affected", "Knocked away"] },
				{ "key": "curse_lifetime", "label": "One left on the floor vanishes after (s, 0 = never)", "min": 0.0, "max": 120.0, "step": 5.0 },
				{ "key": "curse_visions_everyone", "label": "Everyone on their own machine: blind and paranoia show on everyone's screen (shared screens: always)" },
				{ "heading": "Speed" },
				{ "key": "curse_speed_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_speed", "label": "Speed (tiles/s)", "min": 1.0, "max": 30.0, "step": 0.5, "advanced": true },
				{ "heading": "Invert" },
				{ "key": "curse_invert_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "heading": "Bombs" },
				{ "key": "curse_bombs_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_bombs_interval", "label": "Drops a bomb every (s)", "min": 0.05, "max": 5.0, "step": 0.05 },
				{ "key": "curse_bombs_thrown", "label": "Throws each bomb as soon as it's dropped (with throw)" },
				{ "heading": "Blind" },
				{ "key": "curse_blind_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_blind_radius", "label": "How far you see (tiles)", "min": 1.0, "max": 6.0, "step": 0.5, "advanced": true },
				{ "key": "curse_blind_softness", "label": "Soft edge of the light (tiles)", "min": 0.1, "max": 3.0, "step": 0.1, "advanced": true },
				{ "key": "curse_blind_fade", "label": "Darkness comes and goes at (per s)", "min": 0.5, "max": 10.0, "step": 0.5, "advanced": true },
				{ "heading": "EMP" },
				{ "key": "curse_emp_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_emp_blessings_items", "label": "Switches off blessings (but a ghost's) and items too" },
				{ "heading": "Sluggish" },
				{ "key": "curse_sluggish_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_sluggish_speed", "label": "Speed (tiles/s)", "min": 0.5, "max": 5.0, "step": 0.25, "advanced": true },
				{ "heading": "Slippery" },
				{ "key": "curse_slippery_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_slippery_grip", "label": "Grip (lower = slipperier; ice is 2.5)", "min": 0.1, "max": 2.5, "step": 0.1, "advanced": true },
				{ "heading": "Autorun" },
				{ "key": "curse_autorun_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "heading": "Slow reload" },
				{ "key": "curse_slow_reload_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_slow_reload_factor", "label": "Bombs come back this many times slower", "min": 1.5, "max": 10.0, "step": 0.5, "advanced": true },
				{ "heading": "Leaky pockets" },
				{ "key": "curse_leaky_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_leaky_interval", "label": "A power-up pops out every (s)", "min": 0.5, "max": 10.0, "step": 0.5, "advanced": true },
				{ "key": "curse_leaky_radius", "label": "They land within (tiles)", "min": 1.0, "max": 10.0, "step": 0.5 },
				{ "heading": "Paranoia" },
				{ "key": "curse_paranoia_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "curse_paranoia_interval", "label": "A fake bomb every (s)", "min": 0.3, "max": 5.0, "step": 0.1, "advanced": true },
				{ "key": "curse_paranoia_reach", "label": "Fake bombs appear up to (tiles away)", "min": 1, "max": 8, "step": 1, "advanced": true },
				{ "key": "curse_paranoia_fire", "label": "Their fire reaches up to (tiles)", "min": 1, "max": 10, "step": 1, "advanced": true },
			]},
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
				{ "key": "blessings_spread", "label": "Blessings spread to players they touch" },
				{ "key": "blessing_lifetime", "label": "One left on the floor vanishes after (s, 0 = never)", "min": 0.0, "max": 120.0, "step": 5.0 },
				{ "key": "blessing_warning_time", "label": "A blessing flickers before it ends for (s)", "min": 0.0, "max": 5.0, "step": 0.5, "advanced": true },
				{ "heading": "Chomper" },
				{ "key": "blessing_chomp_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_chomp_bombs", "label": "Can place bombs too" },
				{ "key": "blessing_chomp_eats_bombs", "label": "Eats bombs they walk into" },
				{ "key": "blessing_chomp_can_end", "label": "Can end it early with the interact button" },
				{ "heading": "Ghost" },
				{ "key": "blessing_ghost_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_ghost_pickups", "label": "Picks things up" },
				{ "heading": "Max fire" },
				{ "key": "blessing_max_fire_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_max_fire_range", "label": "Extra fire range (0 = across the arena)", "min": 0, "max": 10, "step": 1 },
				{ "heading": "Frenzy" },
				{ "key": "blessing_frenzy_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_frenzy_bombs", "label": "Extra bombs (0 = no limit)", "min": 0, "max": 10, "step": 1 },
				{ "heading": "Piercing fire" },
				{ "key": "blessing_pierce_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "heading": "Lucky" },
				{ "key": "blessing_lucky_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_lucky_powerups", "label": "Their crates can drop power-ups" },
				{ "key": "blessing_lucky_curses", "label": "Their crates can drop curses" },
				{ "key": "blessing_lucky_blessings", "label": "Their crates can drop blessings" },
				{ "key": "blessing_lucky_items", "label": "Their crates can drop items" },
				{ "heading": "Juggernaut" },
				{ "key": "blessing_juggernaut_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "heading": "Time stop" },
				{ "key": "blessing_time_stop_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_time_stop_slowdown", "label": "Others slower by (%)", "min": 0, "max": 90, "step": 5 },
				{ "heading": "Blink" },
				{ "key": "blessing_blink_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_blink_charges", "label": "Escapes before it ends (0 = no limit)", "min": 0, "max": 10, "step": 1 },
				{ "heading": "Magnet" },
				{ "key": "blessing_magnet_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "blessing_magnet_radius", "label": "Reach (tiles)", "min": 1.0, "max": 10.0, "step": 0.5 },
				{ "heading": "Sapper" },
				{ "key": "blessing_sapper_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "heading": "Superbomb" },
				{ "key": "blessing_superbomb_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "heading": "Force field" },
				{ "key": "blessing_force_field_duration", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
			]},
			{ "title": "Items (used with the interact button)", "items": [
				{ "key": "item_when_holding", "label": "Already holding one, touching another",
					"options": ["Leave it there", "Take it - the old one's gone", "Knock it away",
						"Take it - the old one is knocked away"] },
				{ "key": "item_when_blasted", "label": "Item on the floor hit by an explosion",
					"options": ["Destroyed", "Not affected", "Knocked away"] },
				{ "key": "item_uses", "label": "Uses per item", "min": 1, "max": 10, "step": 1 },
				{ "key": "item_capacity", "label": "Items a player can carry (used oldest first)", "min": 1, "max": 5, "step": 1 },
				{ "key": "item_lifetime", "label": "One left on the floor vanishes after (s, 0 = never)", "min": 0.0, "max": 120.0, "step": 5.0 },
				{ "key": "item_aim_time", "label": "Aiming: goes off by itself after (s)", "min": 1.0, "max": 15.0, "step": 0.5 },
				{ "heading": "Mega bomb" },
				{ "key": "item_mega_bomb_fuse", "label": "Fuse (s, 0 = the players' bombs')", "min": 0.0, "max": 8.0, "step": 0.5 },
				{ "heading": "Laser" },
				{ "key": "item_laser_time", "label": "Burns for (s)", "min": 1.0, "max": 15.0, "step": 0.5 },
				{ "key": "item_laser_warning", "label": "Warning before it strikes (s)", "min": 0.0, "max": 2.0, "step": 0.1 },
				{ "key": "item_laser_speed", "label": "Aiming speed: the beam's top speed (tiles/s)", "min": 1.0, "max": 15.0, "step": 0.5 },
				{ "key": "item_laser_grip", "label": "Grip (lower = drifts more; a player on ice: 2.5)", "min": 0.2, "max": 5.0, "step": 0.1 },
				{ "heading": "Orbital strike" },
				{ "key": "item_orbital_aim_speed", "label": "Aiming speed: the crosshair (tiles/s)", "min": 1.0, "max": 15.0, "step": 0.5 },
				{ "key": "item_orbital_delay", "label": "Wait before it hits (s)", "min": 0.0, "max": 5.0, "step": 0.1 },
				{ "key": "item_orbital_missiles", "label": "Missiles", "min": 1, "max": 20, "step": 1 },
				{ "key": "item_orbital_radius", "label": "Spread (tiles)", "min": 0.5, "max": 5.0, "step": 0.5 },
				{ "key": "item_orbital_range", "label": "Each missile's fire range", "min": 0, "max": 5, "step": 1 },
				{ "key": "item_orbital_warning", "label": "Each missile's crosshair shows for (s)", "min": 0.1, "max": 2.0, "step": 0.05, "advanced": true },
				{ "key": "item_orbital_stagger", "label": "Time between missiles (s)", "min": 0.0, "max": 1.0, "step": 0.02, "advanced": true },
				{ "heading": "Teleport" },
				{ "key": "item_teleport_aim_speed", "label": "Aiming speed: the crosshair (tiles/s)", "min": 1.0, "max": 15.0, "step": 0.5 },
				{ "heading": "Panic button" },
				{ "key": "item_panic_grace", "label": "Can't be hurt after the jump for (s)", "min": 0.0, "max": 5.0, "step": 0.1 },
				{ "heading": "Remote bomb" },
				{ "key": "item_remote_bomb_range", "label": "Fire range (0 = the player's own)", "min": 0, "max": 10, "step": 1 },
				{ "key": "item_remote_bomb_fuse", "label": "Goes off by itself after (s, 0 = only when set off)", "min": 0.0, "max": 30.0, "step": 0.5 },
				{ "heading": "Land mine" },
				{ "key": "item_mine_range", "label": "Fire range (0 = the player's own)", "min": 0, "max": 6, "step": 1 },
				{ "key": "item_mine_hurts_owner", "label": "Its owner sets it off too, once they've stepped off it" },
				{ "key": "item_mine_shared_look", "label": "Others' mines on a screen several players share",
					"options": ["A faint outline", "Plain to see"] },
				{ "heading": "Swap ray" },
				{ "key": "item_swap_time", "label": "The swap takes (s)", "min": 0.0, "max": 2.0, "step": 0.05 },
				{ "key": "item_swap_grace", "label": "Both can't be hurt after it for (s)", "min": 0.0, "max": 5.0, "step": 0.1 },
				{ "heading": "Shockwave" },
				{ "key": "item_shockwave_radius", "label": "Reach (tiles)", "min": 1.0, "max": 10.0, "step": 0.5 },
				{ "key": "item_shockwave_push", "label": "The bombs are", "options": ["Kicked", "Thrown", "Lobbed"] },
				{ "heading": "Decoy" },
				{ "key": "item_decoy_time", "label": "Lasts (s)", "min": 1.0, "max": 30.0, "step": 1.0 },
				{ "key": "item_decoy_speed", "label": "Wanders at (tiles/s, 0 = as fast as its player)", "min": 0.0, "max": 8.0, "step": 0.1 },
				{ "key": "item_decoy_straightness", "label": "Goes on straight where it could turn (%)", "min": 0, "max": 100, "step": 5, "advanced": true },
				{ "heading": "Portals" },
				{ "key": "item_portal_time", "label": "A pair lasts (s, 0 = the whole round)", "min": 0.0, "max": 120.0, "step": 5.0 },
				{ "key": "item_portals_carry_bombs", "label": "Bombs go through them too" },
				{ "heading": "Smoke bomb" },
				{ "key": "item_smoke_radius", "label": "Cloud size (tiles)", "min": 1.0, "max": 6.0, "step": 0.5 },
				{ "key": "item_smoke_time", "label": "Hangs for (s)", "min": 1.0, "max": 20.0, "step": 1.0 },
				{ "heading": "Void bomb" },
				{ "key": "item_void_bomb_size", "label": "Area that falls away",
					"options": ["Just its own tile", "3 x 3", "5 x 5", "7 x 7"] },
				{ "heading": "Supply drop" },
				{ "key": "item_supply_drop_count", "label": "Pickups that come down", "min": 1, "max": 10, "step": 1 },
				{ "heading": "Gas vent" },
				{ "key": "item_gas_vent_time", "label": "Stays for (s, 0 = the whole round)", "min": 0.0, "max": 120.0, "step": 5.0 },
				{ "key": "item_gas_vent_interval", "label": "Puffs gas every (s)", "min": 0.1, "max": 10.0, "step": 0.1 },
				{ "key": "item_gas_vent_amount", "label": "Tiles of gas per puff", "min": 1, "max": 10, "step": 1 },
				{ "key": "item_gas_vent_radius", "label": "Fills the tiles within (tiles)", "min": 0.5, "max": 6.0, "step": 0.5 },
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
			{ "title": "Bombs from the sky", "items": [
				{ "key": "sky_bomb_warning_time", "label": "Crosshair warning before each lands (s)", "min": 0.3, "max": 4.0, "step": 0.1 },
				{ "key": "sky_bomb_fuse", "label": "Fuse once landed (s)", "min": 0.3, "max": 6.0, "step": 0.1 },
				{ "key": "sky_bomb_range", "label": "Fire range", "min": 1, "max": 10, "step": 1 },
				{ "key": "sky_bomb_interval", "label": "Time between drops at first (s)", "min": 0.2, "max": 6.0, "step": 0.1, "advanced": true },
				{ "key": "sky_bomb_speedup", "label": "Drops come faster by (% each drop)", "min": 0.0, "max": 30.0, "step": 1.0, "advanced": true },
				{ "key": "sky_bomb_count", "label": "Bombs per drop at first", "min": 1, "max": 8, "step": 1, "advanced": true },
				{ "key": "sky_bomb_more_every", "label": "One more per drop every (s, 0 = never)", "min": 0.0, "max": 60.0, "step": 1.0, "advanced": true },
			]},
			{ "title": "Missiles from the sky", "items": [
				{ "key": "sky_missile_warning_time", "label": "Crosshair warning before each lands (s)", "min": 0.3, "max": 4.0, "step": 0.1 },
				{ "key": "sky_missile_range", "label": "Fire range", "min": 1, "max": 10, "step": 1 },
				{ "key": "sky_missile_interval", "label": "Time between drops at first (s)", "min": 0.2, "max": 6.0, "step": 0.1, "advanced": true },
				{ "key": "sky_missile_speedup", "label": "Drops come faster by (% each drop)", "min": 0.0, "max": 30.0, "step": 1.0, "advanced": true },
				{ "key": "sky_missile_count", "label": "Missiles per drop at first", "min": 1, "max": 8, "step": 1, "advanced": true },
				{ "key": "sky_missile_more_every", "label": "One more per drop every (s, 0 = never)", "min": 0.0, "max": 60.0, "step": 1.0, "advanced": true },
			]},
			{ "title": "The void", "items": [
				{ "key": "void_interval", "label": "Time between tiles falling away at first (s)", "min": 0.1, "max": 5.0, "step": 0.1 },
				{ "key": "void_speedup", "label": "Tiles fall away faster by (% each tile)", "min": 0.0, "max": 20.0, "step": 0.5, "advanced": true },
				{ "key": "void_escape_time", "label": "Time to step off a tile falling away under you (s)", "min": 0.0, "max": 3.0, "step": 0.1 },
				{ "key": "void_hop_distance", "label": "The bomb hops at most (tiles, 0 = anywhere; if nothing's left that near, anywhere)", "min": 0, "max": 30, "step": 1 },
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
	"match_levels", "match_wins", "match_shuffle", "match_level_rules", "debug_bomb_cells", "debug_invincible",
	"debug_show_fps", "debug_show_net"]


## A dropdown's choices as [[setting value, label], ...]: its "options"
## (valued 0, 1, 2...), or the list named by "options_from" - worked out for
## the screen the game is on.
static func choices_for(item: Dictionary) -> Array[Array]:
	match item.get("options_from", ""):
		"resolutions":
			return Graphics.resolution_choices()
		"aspect_ratios":
			return Graphics.aspect_choices()
		"start_curses":
			return _start_choices(Powerup.curse_weights().map(func(entry: Dictionary) -> int: return entry["type"]))
		"start_blessings":
			return _start_choices(Powerup.blessing_weights().map(func(entry: Dictionary) -> int: return entry["type"]))
		"start_items":
			return _start_choices(Powerup.item_weights().map(func(entry: Dictionary) -> int: return entry["type"]))
	var choices: Array[Array] = []
	var options: Array = item.get("options", [])
	for i in options.size():
		choices.append([i, options[i]])
	return choices


## A start_* setting's choices: nothing, a random one, or one of `types`
## (by name, without its kind's "Curse: " in front).
static func _start_choices(types: Array) -> Array[Array]:
	var choices: Array[Array] = [[GameSettings.START_NONE, "Nothing"], [GameSettings.START_RANDOM, "A random one"]]
	for type: int in types:
		choices.append([type, (Powerup.INFO[type]["name"] as String).get_slice(": ", 1)])
	return choices


## A setting and a value of it as a menu would show them, e.g.
## "Start with kick: on" or "Player speed (tiles/s): 4.5". A setting in a
## subsection is named with it ("Blind - Lasts (s): 8").
static func describe(key: String, value: Variant) -> String:
	for menu: String in MENUS:
		for tab: Dictionary in MENUS[menu]:
			for section: Dictionary in tab["sections"]:
				# (a "titled" section's labels need its title: "Poison mist - Kills after")
				var heading: String = section["title"] if section.get("titled", false) else ""
				for item: Dictionary in section["items"]:
					if is_heading(item):
						heading = item["heading"]
					elif item["key"] == key:
						var label: String = TranslationServer.translate(item["label"]) if heading == "" \
							else "%s - %s" % [TranslationServer.translate(heading), TranslationServer.translate(item["label"])]
						return "%s: %s" % [label, _value_text(item, value)]
	return "%s: %s" % [key, value]


## True for a subsection's heading (not a setting).
static func is_heading(item: Dictionary) -> bool:
	return item.has("heading")


## The settings among `items` (a section's), without the headings.
static func settings_in(items: Array) -> Array:
	return items.filter(func(item: Dictionary) -> bool: return not is_heading(item))


## The linked groups in a menu (see "linked"): group -> its settings' keys.
static func linked_groups(menu: String) -> Dictionary:
	var groups := {}
	for tab: Dictionary in MENUS[menu]:
		for section: Dictionary in tab["sections"]:
			for item: Dictionary in settings_in(section["items"]):
				if item.has("linked"):
					if not groups.has(item["linked"]):
						groups[item["linked"]] = []
					groups[item["linked"]].append(item["key"])
	return groups


## The heading over a linked group's settings (where it's shown), or the
## group's name.
static func linked_group_title(group: String) -> String:
	for menu: String in MENUS:
		for tab: Dictionary in MENUS[menu]:
			for section: Dictionary in tab["sections"]:
				var heading: String = section["title"]
				for item: Dictionary in section["items"]:
					if is_heading(item):
						heading = item["heading"]
					elif item.get("linked", "") == group:
						return heading
	return group


## A setting's value as shown and typed (times its "scale"), and back.
static func to_shown(item: Dictionary, value: float) -> float:
	return value * float(item.get("scale", 1))


## How a number setting's value shows in its box: like its slider's steps,
## or as typed (up to 2 decimals) if it's between them.
static func field_text(item: Dictionary, shown: float) -> String:
	var step: float = item["step"]
	if GameSettings.DEFAULTS[item["key"]] is int and not item.has("scale"):
		return str(roundi(shown))
	if not is_equal_approx(shown, snappedf(shown, step)):
		return str(snappedf(shown, 0.01))
	if step >= 1.0:
		return str(roundi(shown))
	return "%.1f" % shown if step >= 0.1 else "%.2f" % shown


## A number typed into a setting's box (a trailing % and a decimal comma
## are fine), within its slider's range - whole for a whole-number
## setting; null if it's no number.
static func parse_typed(item: Dictionary, text: String) -> Variant:
	text = text.strip_edges().trim_suffix("%").strip_edges().replace(",", ".")
	if not text.is_valid_float():
		return null
	var shown := clampf(text.to_float(), item["min"], item["max"])
	if GameSettings.DEFAULTS[item["key"]] is int and not item.has("scale"):
		shown = roundf(shown)
	return shown


static func from_shown(item: Dictionary, shown: float) -> Variant:
	var value := shown / float(item.get("scale", 1))
	return roundi(value) if GameSettings.DEFAULTS[item["key"]] is int else value


static func _value_text(item: Dictionary, value: Variant) -> String:
	if item.has("options") or item.has("options_from"):
		for choice: Array in choices_for(item):
			if choice[0] == value:
				return TranslationServer.translate(str(choice[1]))
	if value is bool:
		return TranslationServer.translate("on" if value else "off")
	if item.has("scale"):
		value = snappedf(to_shown(item, float(value)), 0.01)
	if item.has("linked") or item.get("scale", 1) == 100:
		return "%s%%" % value
	if value is float:
		return str(snappedf(value, 0.01))
	return str(value)


static func title(menu: String) -> String:
	return "Settings" if menu == USER else "Match Settings"


static func tabs(menu: String) -> Array:
	return MENUS[menu]


## Every setting key in a tab.
static func keys_in_tab(tab: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for section: Dictionary in tab["sections"]:
		for item: Dictionary in settings_in(section["items"]):
			result.append(item["key"])
	return result


## Every setting key in a menu.
static func keys(menu: String) -> Array[String]:
	var result: Array[String] = []
	for tab: Dictionary in MENUS[menu]:
		for section: Dictionary in tab["sections"]:
			for item: Dictionary in settings_in(section["items"]):
				result.append(item["key"])
	return result


## The sections of a tab with only the items to show (advanced ones only if
## `advanced`, or `shown_anyway` says so); headings with nothing left under
## them and sections left empty are dropped - and touch sections where
## there's no touchscreen, desktop ones on a phone or tablet.
static func visible_sections(tab: Dictionary, advanced: bool, shown_anyway := Callable()) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for section: Dictionary in tab["sections"]:
		if section.get("touch", false) and not Platform.has_touchscreen():
			continue
		if section.get("desktop", false) and Platform.is_mobile():
			continue
		var items: Array = []
		var heading: Variant = null
		for item: Dictionary in section["items"]:
			if is_heading(item):
				heading = item
			elif advanced or not item.get("advanced", false) or (shown_anyway.is_valid() and shown_anyway.call(item)):
				if heading != null:
					items.append(heading)
					heading = null
				items.append(item)
		if not items.is_empty():
			result.append({ "title": section["title"], "items": items })
	return result
