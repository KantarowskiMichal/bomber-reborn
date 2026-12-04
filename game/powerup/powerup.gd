class_name Powerup
extends Area2D
## A collectible item dropped by destroyed soft blocks.
##
## Positive power-ups make the player stronger; curses (spiky red badge) have a
## temporary bad effect. A player can only carry one curse at a time.
## Power-ups are immune to explosions for a moment after spawning, so the
## explosion that revealed them doesn't burn them immediately.

## Emitted when a player picks this up.
signal collected
## Emitted when an explosion burns this.
signal destroyed

enum Type {
	EXTRA_BOMB,   ## +1 max bombs
	KICK,         ## Can kick bombs
	FIRE_RANGE,   ## +1 explosion range
	SPEED,        ## Moves faster (+GameSettings.speed_powerup_bonus)
	THROW,        ## Can throw bombs
	CURSE_SPEED,  ## Very fast, at a fixed speed (GameSettings.curse_speed)
	CURSE_INVERT, ## Inverted controls
	CURSE_BOMBS,  ## Drops bombs non-stop
}

const LOG_TAG := "Powerup"
## Seconds after spawning during which explosions can't destroy it.
const IMMUNITY_TIME := 0.6

## Drop table: chance of each type when a power-up drops. Order matters for
## roll_type(); the weights add up to 1.0.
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
}
const BADGE := preload("res://game/powerup/badge.svg")
const CURSE_BADGE := preload("res://game/powerup/curse_badge.svg")

const _CURSES := {
	Type.CURSE_SPEED: Player.CurseType.SPEED,
	Type.CURSE_INVERT: Player.CurseType.INVERT,
	Type.CURSE_BOMBS: Player.CurseType.BOMBS,
}

var grid_pos := Vector2i.ZERO
var type: Type = Type.EXTRA_BOMB

var _is_immune := true
var _is_collected := false
var _is_destroyed := false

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

## Picks a type from DROP_WEIGHTS. roll is a random number in [0, 1).
static func roll_type(roll: float) -> Type:
	var cumulative := 0.0
	for entry in DROP_WEIGHTS:
		cumulative += entry["weight"]
		if roll < cumulative:
			return entry["type"]
	return DROP_WEIGHTS[-1]["type"]


static func is_curse(powerup_type: Type) -> bool:
	return _CURSES.has(powerup_type)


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


## Destroyed by an explosion touching it (ignored while immune).
func destroy() -> void:
	if _is_immune:
		return
	force_destroy()


## Destroyed regardless of immunity (an explosion spreading through this tile).
func force_destroy() -> void:
	if _is_destroyed or _is_collected:
		return
	_is_destroyed = true
	Audio.play(&"powerup_burn")
	destroyed.emit()
	queue_free()


## Gives the power-up to player. Called by the Arena when a player is in
## this power-up's cell. Returns false if it can't be taken
## (a cursed player can't pick up another curse).
func try_collect(player: Player) -> bool:
	if _is_collected or _is_destroyed:
		return false
	if is_curse(type) and player.has_active_curse():
		return false
	_is_collected = true
	apply_effect(player)
	Audio.play(pickup_sound(type))
	Log.info(LOG_TAG, "%s collected by Player %d" % [get_type_name(), player.get_player_id()])
	collected.emit()
	queue_free()
	return true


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


# =============================================================================
# PRIVATE
# =============================================================================

func _update_visuals() -> void:
	if is_curse(type):
		_badge.texture = CURSE_BADGE
		_badge.modulate = Color.WHITE
	else:
		_badge.texture = BADGE
		_badge.modulate = INFO[type]["color"]
	_icon.texture = INFO[type]["icon"]


## Floats gently up and down so power-ups stand out from the floor.
func _start_bob() -> void:
	var tween := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_visual, "position:y", -3.0, 0.6)
	tween.tween_property(_visual, "position:y", 1.0, 0.6)

