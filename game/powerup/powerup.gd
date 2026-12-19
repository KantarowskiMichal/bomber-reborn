class_name Powerup
extends Area2D
## A collectible item dropped by destroyed soft blocks.
##
## Positive power-ups make the player stronger; curses (spiky red badge) have a
## temporary bad effect, blessings (golden sunburst badge) a temporary good
## one. What a curse or blessing does when a player who already has one
## touches it, or an explosion hits it, is up to the match rules (see the
## Arena) - it can be knocked away: it flies in a high arc to another tile
## (fly_to). A magnet blessing pulls power-ups to its player (fly_to_player).
## Power-ups are immune to explosions for a moment after spawning
## (GameSettings.powerup_immunity_time), so the explosion that revealed them
## doesn't burn them immediately. Left lying too long (each kind's lifetime
## - see lifetime()), one blinks and vanishes.

## Emitted when a player picks this up.
signal collected
## Emitted when an explosion burns this.
signal destroyed
## An explosion hit this curse, and the rules say it isn't simply destroyed
## (GameSettings.curse_when_blasted) - the Arena decides what happens.
signal blasted
## Knocked away: it came down on `cell` (see fly_to).
signal landed(cell: Vector2i)
## Pulled by a magnet: it reached the player (see fly_to_player).
signal reached(player: Player)
## It lay on the floor its lifetime - the Arena takes it away (the host
## decides).
signal expired

enum Type {
	EXTRA_BOMB,   ## +1 max bombs
	KICK,         ## Can kick bombs
	FIRE_RANGE,   ## +1 explosion range
	SPEED,        ## Moves faster (+GameSettings.speed_powerup_bonus)
	THROW,        ## Can throw bombs
	CURSE_SPEED,  ## Very fast, at a fixed speed (GameSettings.curse_speed)
	CURSE_INVERT, ## Inverted controls
	CURSE_BOMBS,  ## Drops bombs non-stop
	# Blessings (see Player.BlessingType) - after the rest, so the numbers
	# levels save for the types above stay the same.
	BLESS_CHOMP,
	BLESS_GHOST,
	BLESS_MAX_FIRE,
	BLESS_FRENZY,
	BLESS_PIERCE,
	BLESS_LUCKY,
	BLESS_JUGGERNAUT,
	BLESS_TIME_STOP,
	BLESS_BLINK,
	BLESS_MAGNET,
	BLESS_SAPPER,
	BLESS_SUPERBOMB,
	# Items (see Player.ItemType): held, then used with the interact button.
	ITEM_MEGA_BOMB,
	ITEM_LASER,
	ITEM_ORBITAL,
	ITEM_PANIC,
	ITEM_TELEPORT,
	ITEM_REMOTE_BOMB,
	ITEM_MINE,
	ITEM_SWAP,
	ITEM_SHOCKWAVE,
	ITEM_CURSE_GRENADE,
	ITEM_DECOY,
	ITEM_PORTAL,
	ITEM_SMOKE,
	ITEM_VOID_BOMB,
	# More curses (see Player.CurseType) - last, so saved levels keep their numbers.
	CURSE_BLIND,
	CURSE_EMP,
	CURSE_SLUGGISH,
	CURSE_SLIPPERY,
	CURSE_AUTORUN,
	CURSE_SLOW_RELOAD,
	CURSE_LEAKY,
	CURSE_PARANOIA,
	# More plain power-ups - last, so saved levels keep their numbers.
	RADAR,        ## Shows where the players off the screen are
	# The blessings that make sense for good (see Player.has_pierce...): no
	# look, no sounds of their own - just the bombs.
	PIERCE,       ## Their fire goes through crates (breaking every one)
	SUPERBOMB,    ## Their fire destroys whatever it reaches (see Arena._obliterate)
	MAX_FIRE,     ## Their fire reaches across the whole arena
	LIFE,         ## One more life (see Player.lives)
	# More blessings - last, so saved levels keep their numbers.
	BLESS_FORCE_FIELD,
	# More items - last, so saved levels keep their numbers.
	ITEM_SUPPLY_DROP,
	# More plain power-ups - last, so saved levels keep their numbers.
	CLONE,        ## A second body, on the same controls (see Arena.clone_player)
	# More items - last, so saved levels keep their numbers.
	ITEM_GAS_VENT,
}

const LOG_TAG := "Powerup"
## Its last seconds on the floor (see lifetime()): it blinks.
const EXPIRY_WARNING := 2.0
## Knocked away: seconds in the air (plus a little per pixel), and how high
## its arc goes (plus a little per pixel).
const FLY_TIME := 0.45
const FLY_TIME_PER_PX := 0.0012
const FLY_HEIGHT := 70.0
const FLY_HEIGHT_PER_PX := 0.15

## Drop table: chance of each type when a power-up drops - with the
## default share of curses (GameSettings.curse_drop_chance, 25%: the curses'
## weights add up to that). Changing the share scales the power-ups' and the
## curses' weights; within each group they keep these proportions. Order
## matters for roll_type(); the weights add up to 1.0. (Crates pick by the
## match rules' chances instead - see roll_drop.)
const DROP_WEIGHTS: Array[Dictionary] = [
	{ "type": Type.EXTRA_BOMB, "weight": 0.20 },
	{ "type": Type.FIRE_RANGE, "weight": 0.20 },
	{ "type": Type.SPEED, "weight": 0.15 },
	{ "type": Type.THROW, "weight": 0.10 },
	{ "type": Type.KICK, "weight": 0.10 },
	{ "type": Type.CURSE_SPEED, "weight": 0.10 },
	{ "type": Type.CURSE_INVERT, "weight": 0.08 },
	{ "type": Type.CURSE_BOMBS, "weight": 0.07 },
]

## Badge color, icon and display name of every type. Curses all use
## CURSE_BADGE instead of a tinted badge, so their color is only used by the UI.
const INFO := {
	Type.EXTRA_BOMB: { "color": Color(0.2, 0.5, 1.0), "icon": preload("res://game/powerup/icons/extra_bomb.svg"), "name": "Extra Bomb" },
	Type.KICK: { "color": Color(1.0, 0.6, 0.1), "icon": preload("res://game/powerup/icons/kick.svg"), "name": "Kick" },
	Type.FIRE_RANGE: { "color": Color(1.0, 0.3, 0.2), "icon": preload("res://game/powerup/icons/fire_range.svg"), "name": "Fire Range" },
	Type.SPEED: { "color": Color(0.2, 0.9, 0.9), "icon": preload("res://game/powerup/icons/speed.svg"), "name": "Speed" },
	Type.THROW: { "color": Color(0.9, 0.2, 0.9), "icon": preload("res://game/powerup/icons/throw.svg"), "name": "Throw" },
	Type.RADAR: { "color": Color(0.25, 0.8, 0.35), "icon": preload("res://game/powerup/icons/radar.svg"), "name": "Radar" },
	Type.PIERCE: { "color": Color(1.0, 0.7, 0.3), "icon": preload("res://game/powerup/icons/pierce.svg"), "name": "Piercing Fire" },
	Type.SUPERBOMB: { "color": Color(0.85, 0.3, 1.0), "icon": preload("res://game/powerup/icons/superbomb.svg"), "name": "Superbomb" },
	Type.MAX_FIRE: { "color": Color(1.0, 0.35, 0.15), "icon": preload("res://game/powerup/icons/max_fire.svg"), "name": "Max Fire" },
	Type.LIFE: { "color": Color(1.0, 0.3, 0.45), "icon": preload("res://game/powerup/icons/life.svg"), "name": "Extra Life" },
	Type.CLONE: { "color": Color(0.55, 0.5, 1.0), "icon": preload("res://game/powerup/icons/clone.svg"), "name": "Clone" },
	Type.CURSE_SPEED: { "color": Color(0.8, 0.0, 0.0), "icon": preload("res://game/powerup/icons/curse_speed.svg"), "name": "Curse: Speed" },
	Type.CURSE_INVERT: { "color": Color(0.5, 0.0, 0.5), "icon": preload("res://game/powerup/icons/curse_invert.svg"), "name": "Curse: Invert" },
	Type.CURSE_BOMBS: { "color": Color(0.4, 0.4, 0.4), "icon": preload("res://game/powerup/icons/curse_bombs.svg"), "name": "Curse: Bombs" },
	Type.CURSE_BLIND: { "color": Color(0.25, 0.25, 0.35), "icon": preload("res://game/powerup/icons/curse_blind.svg"), "name": "Curse: Blind" },
	Type.CURSE_EMP: { "color": Color(0.3, 0.7, 1.0), "icon": preload("res://game/powerup/icons/curse_emp.svg"), "name": "Curse: EMP" },
	Type.CURSE_SLUGGISH: { "color": Color(0.5, 0.65, 0.3), "icon": preload("res://game/powerup/icons/curse_sluggish.svg"), "name": "Curse: Sluggish" },
	Type.CURSE_SLIPPERY: { "color": Color(0.6, 0.9, 1.0), "icon": preload("res://game/powerup/icons/curse_slippery.svg"), "name": "Curse: Slippery" },
	Type.CURSE_AUTORUN: { "color": Color(1.0, 0.8, 0.2), "icon": preload("res://game/powerup/icons/curse_autorun.svg"), "name": "Curse: Autorun" },
	Type.CURSE_SLOW_RELOAD: { "color": Color(0.6, 0.5, 0.4), "icon": preload("res://game/powerup/icons/curse_slow_reload.svg"), "name": "Curse: Slow Reload" },
	Type.CURSE_LEAKY: { "color": Color(0.3, 0.8, 0.7), "icon": preload("res://game/powerup/icons/curse_leaky.svg"), "name": "Curse: Leaky Pockets" },
	Type.CURSE_PARANOIA: { "color": Color(0.9, 0.3, 0.6), "icon": preload("res://game/powerup/icons/curse_paranoia.svg"), "name": "Curse: Paranoia" },
	Type.BLESS_CHOMP: { "color": Color(1.0, 0.85, 0.15), "icon": preload("res://game/powerup/icons/bless_chomp.svg"), "name": "Blessing: Chomper" },
	Type.BLESS_GHOST: { "color": Color(0.8, 0.9, 1.0), "icon": preload("res://game/powerup/icons/bless_ghost.svg"), "name": "Blessing: Ghost" },
	Type.BLESS_MAX_FIRE: { "color": Color(1.0, 0.35, 0.15), "icon": preload("res://game/powerup/icons/bless_max_fire.svg"), "name": "Blessing: Max Fire" },
	Type.BLESS_FRENZY: { "color": Color(1.0, 0.4, 0.7), "icon": preload("res://game/powerup/icons/bless_frenzy.svg"), "name": "Blessing: Frenzy" },
	Type.BLESS_PIERCE: { "color": Color(1.0, 0.7, 0.3), "icon": preload("res://game/powerup/icons/bless_pierce.svg"), "name": "Blessing: Piercing Fire" },
	Type.BLESS_LUCKY: { "color": Color(0.3, 0.95, 0.45), "icon": preload("res://game/powerup/icons/bless_lucky.svg"), "name": "Blessing: Lucky" },
	Type.BLESS_JUGGERNAUT: { "color": Color(0.8, 0.6, 0.4), "icon": preload("res://game/powerup/icons/bless_juggernaut.svg"), "name": "Blessing: Juggernaut" },
	Type.BLESS_TIME_STOP: { "color": Color(0.4, 0.85, 1.0), "icon": preload("res://game/powerup/icons/bless_time_stop.svg"), "name": "Blessing: Time Stop" },
	Type.BLESS_BLINK: { "color": Color(0.7, 0.45, 1.0), "icon": preload("res://game/powerup/icons/bless_blink.svg"), "name": "Blessing: Blink" },
	Type.BLESS_MAGNET: { "color": Color(0.55, 0.65, 1.0), "icon": preload("res://game/powerup/icons/bless_magnet.svg"), "name": "Blessing: Magnet" },
	Type.BLESS_SAPPER: { "color": Color(0.65, 0.85, 0.3), "icon": preload("res://game/powerup/icons/bless_sapper.svg"), "name": "Blessing: Sapper" },
	Type.BLESS_SUPERBOMB: { "color": Color(0.85, 0.3, 1.0), "icon": preload("res://game/powerup/icons/bless_superbomb.svg"), "name": "Blessing: Superbomb" },
	Type.BLESS_FORCE_FIELD: { "color": Color(0.35, 0.85, 1.0), "icon": preload("res://game/powerup/icons/bless_force_field.svg"), "name": "Blessing: Force Field" },
	Type.ITEM_MEGA_BOMB: { "color": Color(0.85, 0.3, 1.0), "icon": preload("res://game/powerup/icons/item_mega_bomb.svg"), "name": "Item: Mega Bomb" },
	Type.ITEM_LASER: { "color": Color(1.0, 0.25, 0.3), "icon": preload("res://game/powerup/icons/item_laser.svg"), "name": "Item: Laser" },
	Type.ITEM_ORBITAL: { "color": Color(1.0, 0.5, 0.15), "icon": preload("res://game/powerup/icons/item_orbital.svg"), "name": "Item: Orbital Strike" },
	Type.ITEM_PANIC: { "color": Color(1.0, 0.2, 0.2), "icon": preload("res://game/powerup/icons/item_panic.svg"), "name": "Item: Panic Button" },
	Type.ITEM_TELEPORT: { "color": Color(0.6, 0.45, 1.0), "icon": preload("res://game/powerup/icons/item_teleport.svg"), "name": "Item: Teleport" },
	Type.ITEM_REMOTE_BOMB: { "color": Color(0.3, 0.8, 0.4), "icon": preload("res://game/powerup/icons/item_remote_bomb.svg"), "name": "Item: Remote Bomb" },
	Type.ITEM_MINE: { "color": Color(0.55, 0.55, 0.45), "icon": preload("res://game/powerup/icons/item_mine.svg"), "name": "Item: Land Mine" },
	Type.ITEM_SWAP: { "color": Color(0.3, 0.8, 1.0), "icon": preload("res://game/powerup/icons/item_swap.svg"), "name": "Item: Swap Ray" },
	Type.ITEM_SHOCKWAVE: { "color": Color(0.95, 0.85, 0.4), "icon": preload("res://game/powerup/icons/item_shockwave.svg"), "name": "Item: Shockwave" },
	Type.ITEM_CURSE_GRENADE: { "color": Color(0.7, 0.2, 0.5), "icon": preload("res://game/powerup/icons/item_curse_grenade.svg"), "name": "Item: Curse Grenade" },
	Type.ITEM_DECOY: { "color": Color(0.8, 0.8, 0.85), "icon": preload("res://game/powerup/icons/item_decoy.svg"), "name": "Item: Decoy" },
	Type.ITEM_PORTAL: { "color": Color(0.2, 0.9, 0.8), "icon": preload("res://game/powerup/icons/item_portal.svg"), "name": "Item: Portals" },
	Type.ITEM_SMOKE: { "color": Color(0.6, 0.62, 0.68), "icon": preload("res://game/powerup/icons/item_smoke.svg"), "name": "Item: Smoke Bomb" },
	Type.ITEM_VOID_BOMB: { "color": Color(0.45, 0.2, 0.75), "icon": preload("res://game/powerup/icons/item_void_bomb.svg"), "name": "Item: Void Bomb" },
	Type.ITEM_SUPPLY_DROP: { "color": Color(1.0, 0.45, 0.45), "icon": preload("res://game/powerup/icons/item_supply_drop.svg"), "name": "Item: Supply Drop" },
	Type.ITEM_GAS_VENT: { "color": Color(0.85, 0.9, 0.25), "icon": preload("res://game/powerup/icons/item_gas_vent.svg"), "name": "Item: Gas Vent" },
}
const BADGE := preload("res://game/powerup/badge.svg")
const CURSE_BADGE := preload("res://game/powerup/curse_badge.svg")
const BLESSING_BADGE := preload("res://game/powerup/blessing_badge.svg")
const ITEM_BADGE := preload("res://game/powerup/item_badge.svg")

const _CURSES := {
	Type.CURSE_SPEED: Player.CurseType.SPEED,
	Type.CURSE_INVERT: Player.CurseType.INVERT,
	Type.CURSE_BOMBS: Player.CurseType.BOMBS,
	Type.CURSE_BLIND: Player.CurseType.BLIND,
	Type.CURSE_EMP: Player.CurseType.EMP,
	Type.CURSE_SLUGGISH: Player.CurseType.SLUGGISH,
	Type.CURSE_SLIPPERY: Player.CurseType.SLIPPERY,
	Type.CURSE_AUTORUN: Player.CurseType.AUTORUN,
	Type.CURSE_SLOW_RELOAD: Player.CurseType.SLOW_RELOAD,
	Type.CURSE_LEAKY: Player.CurseType.LEAKY,
	Type.CURSE_PARANOIA: Player.CurseType.PARANOIA,
}
## Each blessing, and the setting that lets crates drop it.
const _BLESSINGS := {
	Type.BLESS_CHOMP: Player.BlessingType.CHOMP,
	Type.BLESS_GHOST: Player.BlessingType.GHOST,
	Type.BLESS_MAX_FIRE: Player.BlessingType.MAX_FIRE,
	Type.BLESS_FRENZY: Player.BlessingType.FRENZY,
	Type.BLESS_PIERCE: Player.BlessingType.PIERCE,
	Type.BLESS_LUCKY: Player.BlessingType.LUCKY,
	Type.BLESS_JUGGERNAUT: Player.BlessingType.JUGGERNAUT,
	Type.BLESS_TIME_STOP: Player.BlessingType.TIME_STOP,
	Type.BLESS_BLINK: Player.BlessingType.BLINK,
	Type.BLESS_MAGNET: Player.BlessingType.MAGNET,
	Type.BLESS_SAPPER: Player.BlessingType.SAPPER,
	Type.BLESS_SUPERBOMB: Player.BlessingType.SUPERBOMB,
	Type.BLESS_FORCE_FIELD: Player.BlessingType.FORCE_FIELD,
}
## Each item.
const _ITEMS := {
	Type.ITEM_MEGA_BOMB: Player.ItemType.MEGA_BOMB,
	Type.ITEM_LASER: Player.ItemType.LASER,
	Type.ITEM_ORBITAL: Player.ItemType.ORBITAL,
	Type.ITEM_PANIC: Player.ItemType.PANIC,
	Type.ITEM_TELEPORT: Player.ItemType.TELEPORT,
	Type.ITEM_REMOTE_BOMB: Player.ItemType.REMOTE_BOMB,
	Type.ITEM_MINE: Player.ItemType.MINE,
	Type.ITEM_SWAP: Player.ItemType.SWAP,
	Type.ITEM_SHOCKWAVE: Player.ItemType.SHOCKWAVE,
	Type.ITEM_CURSE_GRENADE: Player.ItemType.CURSE_GRENADE,
	Type.ITEM_DECOY: Player.ItemType.DECOY,
	Type.ITEM_PORTAL: Player.ItemType.PORTAL,
	Type.ITEM_SMOKE: Player.ItemType.SMOKE,
	Type.ITEM_VOID_BOMB: Player.ItemType.VOID_BOMB,
	Type.ITEM_SUPPLY_DROP: Player.ItemType.SUPPLY_DROP,
	Type.ITEM_GAS_VENT: Player.ItemType.GAS_VENT,
}

var grid_pos := Vector2i.ZERO
var type: Type = Type.EXTRA_BOMB

var _is_immune := true
var _is_collected := false
var _is_destroyed := false
var _is_flying := false
## Seconds it's lain on the floor since it last came down (see lifetime()).
var _floor_time := 0.0
var _expired := false
## Pulled by a magnet: the player it's flying to (see fly_to_player).
var _pulled_by: Player = null
var _bob: Tween
## The flight under way (fly_to, fly_to_player), if any: a new one replaces it.
var _flight: Tween
## Its draw order on the ground, kept while it's up in the air.
var _ground_z := 0

@onready var _visual: Node2D = %Visual
@onready var _badge: Sprite2D = %Badge
@onready var _icon: Sprite2D = %Icon


func _ready() -> void:
	_start_immunity()
	_update_visuals()
	_start_bob()


## Lying on the floor, its lifetime runs out (it blinks at the end) - then
## `expired`.
func _process(delta: float) -> void:
	var life := lifetime()
	if life <= 0.0 or _is_flying or _is_collected or _is_destroyed:
		_visual.visible = true
		return
	_floor_time += delta
	var left := life - _floor_time
	_visual.visible = left > EXPIRY_WARNING or fmod(left, 0.25) > 0.1
	if left <= 0.0 and not _expired:
		_expired = true
		expired.emit()


## Seconds this kind of pickup lies on the floor before it vanishes
## (GameSettings.powerup_lifetime, curse_, blessing_, item_lifetime; 0 = it
## stays).
func lifetime() -> float:
	if is_curse(type):
		return GameSettings.curse_lifetime
	if is_blessing(type):
		return GameSettings.blessing_lifetime
	if is_item(type):
		return GameSettings.item_lifetime
	return GameSettings.powerup_lifetime


## Lay there too long: gone, quietly (the Arena says so - see expired).
func vanish() -> void:
	if _is_destroyed or _is_collected:
		return
	_is_destroyed = true
	destroyed.emit()
	queue_free()


# =============================================================================
# PUBLIC API
# =============================================================================

## Picks a type from DROP_WEIGHTS. roll is a random number in [0, 1);
## curse_chance (0-1) is the share of drops that are curses, blessing_chance
## (0-1, at most what curses leave) the share that are blessings - picked
## from `blessings` by their weights ({ "type", "weight" } entries, like
## DROP_WEIGHTS'), none if there are none. The rest are power-ups (see
## DROP_WEIGHTS). The defaults reproduce the table as it is.
## item_chance and `items` likewise (at most what curses and blessings leave).
## `curse_list`: the curses to pick from, by their weights (like `blessings`)
## - none if there are none; null: the table's. `power_list` likewise for
## the plain power-ups (the table's if it's null or they're all at 0).
static func roll_type(roll: float, curse_chance := 0.25, blessing_chance := 0.0,
		blessings: Array = [], item_chance := 0.0, items: Array = [], curse_list: Variant = null,
		power_list: Variant = null) -> Type:
	var curses: Array = DROP_WEIGHTS.filter(func(entry: Dictionary) -> bool: return is_curse(entry["type"])) \
		if curse_list == null else (curse_list as Array).filter(func(entry: Dictionary) -> bool: return entry["weight"] > 0.0)
	if curses.is_empty():
		curse_chance = 0.0
	var powers: Array = [] if power_list == null \
		else (power_list as Array).filter(func(entry: Dictionary) -> bool: return entry["weight"] > 0.0)
	if powers.is_empty():
		powers = DROP_WEIGHTS.filter(func(entry: Dictionary) -> bool: return not is_curse(entry["type"]))
	var blessed := blessings.filter(func(entry: Dictionary) -> bool: return entry["weight"] > 0.0)
	var held := items.filter(func(entry: Dictionary) -> bool: return entry["weight"] > 0.0)
	curse_chance = clampf(curse_chance, 0.0, 1.0)
	blessing_chance = clampf(blessing_chance, 0.0, 1.0 - curse_chance) if not blessed.is_empty() else 0.0
	item_chance = clampf(item_chance, 0.0, 1.0 - curse_chance - blessing_chance) if not held.is_empty() else 0.0
	var power_chance := 1.0 - curse_chance - blessing_chance - item_chance
	if roll < power_chance:
		return _pick(powers, roll / power_chance)
	roll -= power_chance
	if roll < blessing_chance:
		return _pick(blessed, clampf(roll / blessing_chance, 0.0, 0.9999))
	roll -= blessing_chance
	if roll < item_chance:
		return _pick(held, clampf(roll / item_chance, 0.0, 0.9999))
	roll -= item_chance
	return _pick(curses, clampf(roll / maxf(curse_chance, 0.0001), 0.0, 0.9999))


## The drop the match rules give a crate: roll_type with the shares of
## power-ups, curses, blessings and items (GameSettings.powerup_share,
## curse_drop_chance... - as parts of their total, should a level's rules
## leave them not adding up to 100) and each one's chance.
static func roll_drop(roll: float) -> Type:
	var shares := [GameSettings.powerup_share, GameSettings.curse_drop_chance,
		GameSettings.blessing_drop_chance, GameSettings.item_drop_chance].map(func(share: int) -> float:
			return maxf(share, 0.0))
	var total: float = shares.reduce(func(sum: float, share: float) -> float: return sum + share, 0.0)
	if total <= 0.0:
		shares = [1.0, 0.0, 0.0, 0.0]
		total = 1.0
	return roll_type(roll, shares[1] / total, shares[2] / total, blessing_weights(), shares[3] / total,
		item_weights(), curse_weights(), power_weights())


## The level being played is extra large (LevelData.extra_large - set by
## the Arena): the radar may drop (see GameSettings.radar_only_extra_large).
static var on_extra_large_level := false


## The plain power-ups (as the settings and the editor list them).
const POWERS: Array[Type] = [Type.EXTRA_BOMB, Type.FIRE_RANGE, Type.SPEED, Type.KICK, Type.THROW, Type.RADAR,
	Type.PIERCE, Type.SUPERBOMB, Type.MAX_FIRE, Type.LIFE, Type.CLONE]


## The plain power-ups with their chances (GameSettings.powerup_<name>_weight)
## - the radar none if it only drops on extra large levels and this isn't one,
##   nor on one where everyone has it (GameSettings.radar_built_in_extra_large).
static func power_weights() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for type: Type in POWERS:
		var setting := "powerup_%s_weight" % (Type.keys()[type] as String).to_lower()
		var weight := float(GameSettings.get(setting))
		if type == Type.RADAR and GameSettings.radar_only_extra_large and not on_extra_large_level:
			weight = 0.0
		if type == Type.RADAR and GameSettings.radar_built_in_extra_large and on_extra_large_level:
			weight = 0.0  # (everyone has it already)
		result.append({ "type": type, "weight": weight })
	return result


## Every curse power-up with its weight (GameSettings.curse_<name>_weight).
static func curse_weights() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for type: Type in _CURSES:
		result.append({ "type": type, "weight": float(GameSettings.get(curse_setting(type, "weight"))) })
	return result


## A curse's setting, e.g. ("weight") -> "curse_blind_weight".
static func curse_setting(type: Type, what: String) -> String:
	return "curse_%s_%s" % [(Type.keys()[type] as String).trim_prefix("CURSE_").to_lower(), what]


## A curse by the match rules' weights (roll in [0, 1)) - any of them,
## equally likely, if they're all at 0 (a curse grenade still curses).
static func roll_curse(roll: float) -> Type:
	var curses := curse_weights().filter(func(entry: Dictionary) -> bool: return entry["weight"] > 0.0)
	if curses.is_empty():
		curses = _CURSES.keys().map(func(type: Type) -> Dictionary: return { "type": type, "weight": 1.0 })
	return _pick(curses, clampf(roll, 0.0, 0.9999))


## One of `entries` ({ "type", "weight" }) by their weights (roll in
## [0, 1)) - any of them, equally likely, if they're all at 0.
static func roll_from(entries: Array, roll: float) -> Type:
	var weighted := entries.filter(func(entry: Dictionary) -> bool: return entry["weight"] > 0.0)
	if weighted.is_empty():
		weighted = entries.map(func(entry: Dictionary) -> Dictionary: return { "type": entry["type"], "weight": 1.0 })
	return _pick(weighted, clampf(roll, 0.0, 0.9999))


## Every item power-up with its weight (GameSettings.item_<name>_weight).
static func item_weights() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for type: Type in _ITEMS:
		var setting := "item_%s_weight" % (Type.keys()[type] as String).trim_prefix("ITEM_").to_lower()
		result.append({ "type": type, "weight": float(GameSettings.get(setting)) })
	return result


static func is_item(powerup_type: Type) -> bool:
	return _ITEMS.has(powerup_type)


## The item a power-up is, and the power-up of an item.
static func item_of(powerup_type: Type) -> Player.ItemType:
	return _ITEMS.get(powerup_type, Player.ItemType.NONE)


static func type_for_item(item: Player.ItemType) -> Type:
	return _ITEMS.find_key(item)


## Every blessing power-up with its weight (GameSettings.blessing_<name>_weight),
## as roll_type takes them.
static func blessing_weights() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for type: Type in _BLESSINGS:
		result.append({ "type": type, "weight": float(GameSettings.get(blessing_setting(type, "weight"))) })
	return result


## A blessing's setting, e.g. ("weight") -> "blessing_ghost_weight".
static func blessing_setting(type: Type, what: String) -> String:
	return "blessing_%s_%s" % [(Type.keys()[type] as String).trim_prefix("BLESS_").to_lower(), what]


## A plain power-up, by the match rules' chances.
static func roll_power(roll: float) -> Type:
	return roll_type(roll, 0.0, 0.0, [], 0.0, [], null, power_weights())


## A parachute drop's pickup (see Airdrops): what crates drop, by their
## chances - no curses unless GameSettings.airdrop_curses says so.
static func roll_airdrop(roll: float) -> Type:
	var shares := [GameSettings.powerup_share, GameSettings.curse_drop_chance if GameSettings.airdrop_curses else 0,
		GameSettings.blessing_drop_chance, GameSettings.item_drop_chance].map(func(share: int) -> float:
			return maxf(share, 0.0))
	var total: float = shares.reduce(func(sum: float, share: float) -> float: return sum + share, 0.0)
	if total <= 0.0:
		return roll_power(roll)
	return roll_type(roll, shares[1] / total, shares[2] / total, blessing_weights(), shares[3] / total,
		item_weights(), curse_weights(), power_weights())


## A lucky crate's drop: what crates drop, by their chances, among the
## kinds the lucky blessing allows (GameSettings.blessing_lucky_powerups,
## _curses, _blessings, _items) - a plain power-up if it allows none (or
## the crates drop none of those).
static func roll_lucky(roll: float) -> Type:
	var allowed := [GameSettings.blessing_lucky_powerups, GameSettings.blessing_lucky_curses,
		GameSettings.blessing_lucky_blessings, GameSettings.blessing_lucky_items]
	var shares := [GameSettings.powerup_share, GameSettings.curse_drop_chance,
		GameSettings.blessing_drop_chance, GameSettings.item_drop_chance]
	for i in shares.size():
		shares[i] = maxf(shares[i], 0.0) if allowed[i] else 0.0
	var total: float = shares.reduce(func(sum: float, share: float) -> float: return sum + share, 0.0)
	if total <= 0.0:
		return roll_power(roll)
	return roll_type(roll, shares[1] / total, shares[2] / total, blessing_weights(), shares[3] / total,
		item_weights(), curse_weights(), power_weights())


## A type from `entries` (DROP_WEIGHTS entries), by their weights relative
## to each other. roll is in [0, 1).
static func _pick(entries: Array, roll: float) -> Type:
	var total := 0.0
	for entry: Dictionary in entries:
		total += entry["weight"]
	var cumulative := 0.0
	for entry: Dictionary in entries:
		cumulative += entry["weight"] / total
		if roll < cumulative:
			return entry["type"]
	return entries[-1]["type"]


static func is_curse(powerup_type: Type) -> bool:
	return _CURSES.has(powerup_type)


static func is_blessing(powerup_type: Type) -> bool:
	return _BLESSINGS.has(powerup_type)


## The blessing power-up of a player's blessing.
static func type_for_blessing(blessing_type: Player.BlessingType) -> Type:
	return _BLESSINGS.find_key(blessing_type)


## The player's blessing a blessing power-up gives.
static func blessing_of(powerup_type: Type) -> Player.BlessingType:
	return _BLESSINGS.get(powerup_type, Player.BlessingType.NONE)


## The player's curse a curse power-up gives.
static func curse_of(powerup_type: Type) -> Player.CurseType:
	return _CURSES.get(powerup_type, Player.CurseType.NONE)


## The curse power-up of a player's curse.
static func type_for_curse(curse_type: Player.CurseType) -> Type:
	return _CURSES.find_key(curse_type)


func setup(pos: Vector2i, powerup_type: Type = Type.EXTRA_BOMB) -> void:
	grid_pos = pos
	type = powerup_type
	position = Grid.grid_to_world(pos)
	if is_node_ready():
		_update_visuals()


## Every type has its own pickup sound: "pickup_" + the type's name in lower
## case, e.g. pickup_extra_bomb or pickup_curse_invert.
static func pickup_sound(powerup_type: Type) -> StringName:
	return StringName("pickup_" + Type.keys()[powerup_type].to_lower())


func get_type_name() -> String:
	return INFO[type]["name"]


## Destroyed by an explosion touching it (ignored while immune or flying).
func destroy() -> void:
	if _is_immune:
		return
	force_destroy()


## Destroyed regardless of immunity (an explosion spreading through this
## tile) - a curse or blessing only if the rules say so (else `blasted`).
## by_blast false: whatever the rules (a bomb came down on it).
func force_destroy(by_blast := true) -> void:
	if _is_destroyed or _is_collected or _is_flying:
		return
	if by_blast and when_blasted() != GameSettings.CurseWhenBlasted.DESTROY:
		blasted.emit()
		return
	_is_destroyed = true
	Arena.play_sound_in(Arena.of(self), &"powerup_burn")
	destroyed.emit()
	queue_free()


## What the rules say an explosion does to this lying on the floor.
func when_blasted() -> GameSettings.CurseWhenBlasted:
	if is_curse(type):
		return GameSettings.curse_when_blasted
	if is_blessing(type):
		return GameSettings.blessing_when_blasted
	if is_item(type):
		return GameSettings.item_when_blasted
	return GameSettings.powerup_when_blasted


## Gives the power-up to player. Called by the Arena when a player is in
## this power-up's cell. Returns false if it can't be taken (a cursed
## player can't pick up another curse, a blessed one another blessing).
func try_collect(player: Player) -> bool:
	if _is_collected or _is_destroyed or _is_flying:
		return false
	if is_curse(type) and player.has_active_curse():
		return false
	if is_blessing(type) and player.has_active_blessing():
		return false
	if is_item(type) and player.items.is_full():
		return false
	_is_collected = true
	apply_effect(player)
	if type != Type.CLONE and type != Type.LIFE:  # (once for the player, whoever takes them)
		for body in _sharers(player):
			if is_item(type) and body.items.is_full():
				continue
			apply_effect(body)
	Arena.play_sound_in(Arena.of(self), pickup_sound(type))
	Log.info(LOG_TAG, "%s collected by Player %d" % [get_type_name(), player.get_player_id()])
	collected.emit()
	queue_free()
	return true


## A cursed player takes this curse anyway, or a blessed player this
## blessing (the rules said so - see GameSettings.curse_when_cursed,
## blessing_when_blessed): on top of theirs (stack), or instead.
func collect_curse(player: Player, stack: bool) -> void:
	if _is_collected or _is_destroyed or _is_flying:
		return
	_is_collected = true
	for body in [player] + _sharers(player):
		if is_item(type):
			if body == player or not body.items.is_full():
				body.items.take(_ITEMS[type])
		elif is_blessing(type):
			if stack:
				body.add_blessing(_BLESSINGS[type])
			else:
				body.apply_blessing(_BLESSINGS[type])
		elif stack:
			body.add_curse(_CURSES[type])
		else:
			body.apply_curse(_CURSES[type])
	Arena.play_sound_in(Arena.of(self), pickup_sound(type))
	Log.info(LOG_TAG, "%s collected by Player %d" % [get_type_name(), player.get_player_id()])
	collected.emit()
	queue_free()


func is_flying() -> bool:
	return _is_flying


## The player a magnet is pulling this to, or null.
func pulled_by() -> Player:
	return _pulled_by


## Pulled by a magnet: flies in an arc to `player` - following them as they
## move - then `reached`. Up there nothing can take or burn it.
func fly_to_player(player: Player) -> void:
	_take_off()
	_pulled_by = player
	var from := position
	var distance := from.distance_to(player.position)
	var duration := FLY_TIME * 0.8 + distance * FLY_TIME_PER_PX
	var height := FLY_HEIGHT * 0.5 + distance * FLY_HEIGHT_PER_PX * 0.5
	var tween := GameClock.tween(self)
	_flight = tween
	tween.tween_method(func(t: float) -> void:
		var target := player.position if is_instance_valid(player) else from
		position = from.lerp(target, t * t)  # slow to lift off, then quick
		var arc := sin(t * PI)
		_visual.position.y = -arc * height
		_visual.scale = Vector2.ONE * (1.0 + arc * 0.3 - t * 0.3)
		_visual.rotation = t * TAU, 0.0, 1.0, duration)
	tween.tween_callback(func() -> void:
		_visual.position.y = 0.0
		_visual.scale = Vector2.ONE
		_visual.rotation = 0.0
		_is_flying = false
		reached.emit(player))


## Knocked away: flies in a high arc - like a bomb shot from a launcher -
## from where it is to `cell`, then `landed`. Up there nothing can take or
## burn it; landed, it's immune for a moment again.
func fly_to(cell: Vector2i) -> void:
	_take_off()
	var target := Grid.grid_to_world(cell)
	var distance := position.distance_to(target)
	var duration := FLY_TIME + distance * FLY_TIME_PER_PX
	var height := FLY_HEIGHT + distance * FLY_HEIGHT_PER_PX
	var tween := GameClock.tween(self)
	_flight = tween
	tween.tween_property(self, "position", target, duration)
	# Up and down along the way (seen from above: bigger at the top), spinning.
	tween.parallel().tween_method(func(t: float) -> void:
		var arc := sin(t * PI)
		_visual.position.y = -arc * height
		_visual.scale = Vector2.ONE * (1.0 + arc * 0.5)
		_visual.rotation = t * TAU, 0.0, 1.0, duration)
	tween.tween_callback(func() -> void:
		_visual.position.y = 0.0
		_visual.scale = Vector2.ONE
		_visual.rotation = 0.0
		z_index = _ground_z
		_is_flying = false
		grid_pos = cell
		_floor_time = 0.0
		_start_immunity()
		_start_bob()
		landed.emit(cell))


## Up into the air - from the ground, or from a flight already under way
## (online, a client's copy still on its way down when the host sends it on:
## it changes course from where it is).
func _take_off() -> void:
	if not _is_flying:
		_ground_z = z_index
	_is_flying = true
	if _bob:
		_bob.kill()
	if _flight:
		_flight.kill()
	z_index = 20  # above everything on the ground


## What it does for `player` - a plain power-up no more than the match
## rules' most (GameSettings.max_bombs_cap, bomb_range_cap,
## speed_powerups_cap): beyond that, it's picked up for nothing.
## The player's other bodies, still in, that get what they pick up too
## (GameSettings.clone_shared_pickups - see Player.clones).
static func _sharers(player: Player) -> Array[Player]:
	var result: Array[Player] = []
	if GameSettings.clone_shared_pickups:
		for body in player.bodies():
			if body != player and body.is_alive:
				result.append(body)
	return result


func apply_effect(player: Player) -> void:
	match type:
		Type.EXTRA_BOMB:
			if GameSettings.max_bombs_cap <= 0 or player.max_bombs < GameSettings.max_bombs_cap:
				player.max_bombs += 1
		Type.KICK:
			player.has_kick = true
		Type.FIRE_RANGE:
			if GameSettings.bomb_range_cap <= 0 or player.bomb_range < GameSettings.bomb_range_cap:
				player.bomb_range += 1
		Type.SPEED:
			if GameSettings.speed_powerups_cap <= 0 \
					or player.speed_bonus < (GameSettings.speed_powerups_cap - 0.5) * GameSettings.speed_powerup_bonus:
				player.speed_bonus += GameSettings.speed_powerup_bonus
		Type.THROW:
			player.has_throw = true
		Type.RADAR:
			player.has_radar = true
		Type.PIERCE:
			player.has_pierce = true
		Type.SUPERBOMB:
			player.has_superbomb = true
		Type.MAX_FIRE:
			player.has_max_fire = true
		Type.LIFE:
			var root := player.root()
			if GameSettings.max_lives <= 0 or root.lives < GameSettings.max_lives:
				root.lives += 1
		Type.CLONE:
			if player.arena:
				player.arena.clone_player(player)
		_:
			if is_curse(type):
				player.apply_curse(_CURSES[type])
			elif is_blessing(type):
				player.apply_blessing(_BLESSINGS[type])
			elif is_item(type):
				player.items.take(_ITEMS[type])


# =============================================================================
# PRIVATE
# =============================================================================

func _update_visuals() -> void:
	if is_curse(type):
		_badge.texture = CURSE_BADGE
		_badge.modulate = Color.WHITE
	elif is_blessing(type):
		_badge.texture = BLESSING_BADGE
		_badge.modulate = Color.WHITE
	elif is_item(type):
		_badge.texture = ITEM_BADGE
		_badge.modulate = Color.WHITE
	else:
		_badge.texture = BADGE
		_badge.modulate = INFO[type]["color"]
	_icon.texture = INFO[type]["icon"]


## Explosions can't burn it for GameSettings.powerup_immunity_time.
func _start_immunity() -> void:
	_is_immune = GameSettings.powerup_immunity_time > 0.0
	if _is_immune:
		GameClock.timer(self, GameSettings.powerup_immunity_time).timeout.connect(func() -> void:
			_is_immune = false)


## Floats gently up and down so power-ups stand out from the floor.
func _start_bob() -> void:
	_bob = GameClock.tween(self).set_loops().set_trans(Tween.TRANS_SINE)
	_bob.tween_property(_visual, "position:y", -3.0, 0.6)
	_bob.tween_property(_visual, "position:y", 1.0, 0.6)

