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
## Power-ups are immune to explosions for a moment after spawning, so the
## explosion that revealed them doesn't burn them immediately.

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
}

const LOG_TAG := "Powerup"
## Seconds after spawning during which explosions can't destroy it.
const IMMUNITY_TIME := 0.6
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
## matters for roll_type(); the weights add up to 1.0.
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
	Type.CURSE_SPEED: { "color": Color(0.8, 0.0, 0.0), "icon": preload("res://game/powerup/icons/curse_speed.svg"), "name": "Curse: Speed" },
	Type.CURSE_INVERT: { "color": Color(0.5, 0.0, 0.5), "icon": preload("res://game/powerup/icons/curse_invert.svg"), "name": "Curse: Invert" },
	Type.CURSE_BOMBS: { "color": Color(0.4, 0.4, 0.4), "icon": preload("res://game/powerup/icons/curse_bombs.svg"), "name": "Curse: Bombs" },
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
}
const BADGE := preload("res://game/powerup/badge.svg")
const CURSE_BADGE := preload("res://game/powerup/curse_badge.svg")
const BLESSING_BADGE := preload("res://game/powerup/blessing_badge.svg")

const _CURSES := {
	Type.CURSE_SPEED: Player.CurseType.SPEED,
	Type.CURSE_INVERT: Player.CurseType.INVERT,
	Type.CURSE_BOMBS: Player.CurseType.BOMBS,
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
}

var grid_pos := Vector2i.ZERO
var type: Type = Type.EXTRA_BOMB

var _is_immune := true
var _is_collected := false
var _is_destroyed := false
var _is_flying := false
## Pulled by a magnet: the player it's flying to (see fly_to_player).
var _pulled_by: Player = null
var _bob: Tween

@onready var _visual: Node2D = %Visual
@onready var _badge: Sprite2D = %Badge
@onready var _icon: Sprite2D = %Icon


func _ready() -> void:
	get_tree().create_timer(IMMUNITY_TIME, false).timeout.connect(func() -> void: _is_immune = false)
	_update_visuals()
	_start_bob()


# =============================================================================
# PUBLIC API
# =============================================================================

## Picks a type from DROP_WEIGHTS. roll is a random number in [0, 1);
## curse_chance (0-1) is the share of drops that are curses, blessing_chance
## (0-1, at most what curses leave) the share that are blessings - picked
## from `blessings` by their weights ({ "type", "weight" } entries, like
## DROP_WEIGHTS'), none if there are none. The rest are power-ups (see
## DROP_WEIGHTS). The defaults reproduce the table as it is.
static func roll_type(roll: float, curse_chance := 0.25, blessing_chance := 0.0,
		blessings: Array = []) -> Type:
	var curses := DROP_WEIGHTS.filter(func(entry: Dictionary) -> bool: return is_curse(entry["type"]))
	var powers := DROP_WEIGHTS.filter(func(entry: Dictionary) -> bool: return not is_curse(entry["type"]))
	var blessed := blessings.filter(func(entry: Dictionary) -> bool: return entry["weight"] > 0.0)
	curse_chance = clampf(curse_chance, 0.0, 1.0)
	blessing_chance = clampf(blessing_chance, 0.0, 1.0 - curse_chance) if not blessed.is_empty() else 0.0
	var power_chance := 1.0 - curse_chance - blessing_chance
	if roll < power_chance:
		return _pick(powers, roll / power_chance)
	if roll < power_chance + curse_chance or blessing_chance <= 0.0:
		return _pick(curses, clampf((roll - power_chance) / maxf(curse_chance, 0.0001), 0.0, 0.9999))
	return _pick(blessed, clampf((roll - power_chance - curse_chance) / blessing_chance, 0.0, 0.9999))


## The drop the match rules give a crate: roll_type with
## GameSettings.curse_drop_chance, blessing_drop_chance and each blessing's
## weight.
static func roll_drop(roll: float) -> Type:
	return roll_type(roll, GameSettings.curse_drop_chance / 100.0, GameSettings.blessing_drop_chance / 100.0,
		blessing_weights())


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


## A power-up from DROP_WEIGHTS that isn't a curse (a lucky crate's drop).
static func roll_power(roll: float) -> Type:
	return roll_type(roll, 0.0)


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
	Audio.play(&"powerup_burn")
	destroyed.emit()
	queue_free()


## What the rules say an explosion does to this lying on the floor: always
## DESTROY for a plain power-up.
func when_blasted() -> GameSettings.CurseWhenBlasted:
	if is_curse(type):
		return GameSettings.curse_when_blasted
	if is_blessing(type):
		return GameSettings.blessing_when_blasted
	return GameSettings.CurseWhenBlasted.DESTROY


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
	_is_collected = true
	apply_effect(player)
	Audio.play(pickup_sound(type))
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
	if is_blessing(type):
		if stack:
			player.add_blessing(_BLESSINGS[type])
		else:
			player.apply_blessing(_BLESSINGS[type])
	elif stack:
		player.add_curse(_CURSES[type])
	else:
		player.apply_curse(_CURSES[type])
	Audio.play(pickup_sound(type))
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
	_is_flying = true
	_pulled_by = player
	if _bob:
		_bob.kill()
	var from := position
	var distance := from.distance_to(player.position)
	var duration := FLY_TIME * 0.8 + distance * FLY_TIME_PER_PX
	var height := FLY_HEIGHT * 0.5 + distance * FLY_HEIGHT_PER_PX * 0.5
	z_index = 20
	var tween := create_tween()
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
	_is_flying = true
	if _bob:
		_bob.kill()
	var target := Grid.grid_to_world(cell)
	var distance := position.distance_to(target)
	var duration := FLY_TIME + distance * FLY_TIME_PER_PX
	var height := FLY_HEIGHT + distance * FLY_HEIGHT_PER_PX
	var ground_z := z_index
	z_index = 20  # above everything on the ground
	var tween := create_tween()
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
		z_index = ground_z
		_is_flying = false
		grid_pos = cell
		_is_immune = true
		get_tree().create_timer(IMMUNITY_TIME, false).timeout.connect(func() -> void: _is_immune = false)
		_start_bob()
		landed.emit(cell))


func apply_effect(player: Player) -> void:
	match type:
		Type.EXTRA_BOMB:
			player.max_bombs += 1
		Type.KICK:
			player.has_kick = true
		Type.FIRE_RANGE:
			player.bomb_range += 1
		Type.SPEED:
			player.speed_bonus += GameSettings.speed_powerup_bonus
		Type.THROW:
			player.has_throw = true
		_:
			if is_curse(type):
				player.apply_curse(_CURSES[type])
			elif is_blessing(type):
				player.apply_blessing(_BLESSINGS[type])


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
	else:
		_badge.texture = BADGE
		_badge.modulate = INFO[type]["color"]
	_icon.texture = INFO[type]["icon"]


## Floats gently up and down so power-ups stand out from the floor.
func _start_bob() -> void:
	_bob = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	_bob.tween_property(_visual, "position:y", -3.0, 0.6)
	_bob.tween_property(_visual, "position:y", 1.0, 0.6)

