class_name BombSpawnerTile
extends StaticBody2D
## A bomb spawner (LevelData.Tile.BOMB_SPAWNER): a steel block with a hatch
## in each side and a core in the middle. A wall to everything (it's
## CellType.HARD_BLOCK in the grid); only superbomb fire breaks it. Purely
## the looks and the body - the Arena runs its sequence (see
## BombSpawnerProgram) and shows each step here (show_step):
## - open / close: the hatch's two doors slide apart (a glowing mouth
##   behind them) or together, over the step's time,
## - arm: the kick boot or throw glove fades into the core (none: fades
##   out) - a random pick flickers through what it picks from first, then
##   shows the pick at once. Hatches
##   armed differently: a small icon for each, toward its hatch; one that
##   picks for every bomb keeps flickering through its picks,
## - fire: a flash out of each hatch it fires from, the core flaring.

const SIZE := float(Grid.TILE_SIZE)
const INSET := 2.0
## A hatch: how wide, how deep into the block.
const HATCH_WIDTH := 26.0
const HATCH_DEPTH := 9.0
const CORE_RADIUS := 15.0
const FIRE_TIME := 0.3

const BODY := Color("4a4f66")
const BODY_LIGHT := Color("6d7594")
const BODY_DARK := Color("2a2d3c")
const STRIPE := Color("e0a030")
const DOOR := Color("5d6582")
const MOUTH := Color("140c08")
const GLOW := Color("ff8a3c")
const CORE := Color("1b1d27")

const ICONS := {
	"kick": preload("res://game/powerup/icons/kick.svg"),
	"throw": preload("res://game/powerup/icons/throw.svg"),
}

## Per hatch (BombSpawnerProgram.SIDES): how open it is (0..1), and where
## it's going at what speed (per second).
var _open := { "U": 0.0, "D": 0.0, "L": 0.0, "R": 0.0 }
var _open_target := { "U": 0.0, "D": 0.0, "L": 0.0, "R": 0.0 }
var _open_speed := { "U": 0.0, "D": 0.0, "L": 0.0, "R": 0.0 }
## Per hatch: seconds since it fired (-1: not firing).
var _fired := { "U": -1.0, "D": -1.0, "L": -1.0, "R": -1.0 }
## The core: per hatch, what's armed ("kick", "throw", "none" - or
## "random": picked for every bomb), what it was, and how far the change
## has got (0..1) over _arm_time.
var _actions := { "U": "none", "D": "none", "L": "none", "R": "none" }
var _was_actions := { "U": "none", "D": "none", "L": "none", "R": "none" }
## Per hatch: what a random pick picks from (BombSpawnerProgram.PICKS).
var _picks := { "U": [], "D": [], "L": [], "R": [] }
var _arm_progress := 1.0
var _arm_time := 0.5
## A random pick: flickers through the icons this long first.
var _dice_left := 0.0
var _dice_picks: Array = []
var _clock := 0.0


func _init() -> void:
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2.ONE * SIZE
	shape.shape = rect
	shape.position = Vector2.ONE * SIZE * 0.5
	add_child(shape)


## Shows a step as the Arena carried it out (BombSpawnerProgram.resolve).
func show_step(step: Dictionary) -> void:
	var time := maxf(float(step.get("time", 0.0)), 0.01)
	match step.get("type", ""):
		"open", "close":
			var target := 1.0 if step["type"] == "open" else 0.0
			for side: String in step["sides"]:
				_open_target[side] = target
				_open_speed[side] = 1.0 / time
		"arm":
			_was_actions = _actions.duplicate()
			var each: bool = step.get("each", false) and step["action"] == "random"
			var picks: Array = (step.get("choices", {}) as Dictionary).keys()
			if picks.is_empty():
				picks = [step["action"]]
			for side: String in step["sides"]:
				_actions[side] = "random" if each else step["action"]
				_picks[side] = picks if each else []
			_arm_time = time
			_arm_progress = 0.0
			_dice_picks = picks
			# (picked now, at random: flickers through the picks first)
			_dice_left = time * 0.5 if step.get("random", false) and not each and picks.size() > 1 else 0.0
		"fire":
			for side: String in step["sides"]:
				_fired[side] = 0.0


## Back to how it starts: hatches shut, nothing armed.
func reset() -> void:
	for side: String in _open:
		_open[side] = 0.0
		_open_target[side] = 0.0
		_fired[side] = -1.0
	for side: String in _actions:
		_actions[side] = "none"
		_was_actions[side] = "none"
		_picks[side] = []
	_arm_progress = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	_clock += delta
	for side: String in _open:
		_open[side] = move_toward(_open[side], _open_target[side], _open_speed[side] * delta)
		if _fired[side] >= 0.0:
			_fired[side] += delta
			if _fired[side] > FIRE_TIME:
				_fired[side] = -1.0
	_arm_progress = minf(_arm_progress + delta / _arm_time, 1.0)
	if _dice_left > 0.0:
		_dice_left = maxf(_dice_left - delta, 0.0)
		if _dice_left == 0.0:
			_arm_progress = 1.0  # the flicker stops on the pick: no fading over to it
	queue_redraw()


# =============================================================================
# DRAWING
# =============================================================================

func _draw() -> void:
	var body := Rect2(INSET, INSET, SIZE - INSET * 2, SIZE - INSET * 2)
	draw_rect(body, BODY)
	draw_rect(Rect2(body.position, Vector2(body.size.x, 4.0)), BODY_LIGHT)
	draw_rect(Rect2(body.position + Vector2(0, body.size.y - 4.0), Vector2(body.size.x, 4.0)), BODY_DARK)
	draw_rect(body, BODY_DARK, false, 2.0)
	# Hazard marks in the corners, and bolts.
	for corner: Vector2 in [Vector2(8, 8), Vector2(SIZE - 8, 8), Vector2(8, SIZE - 8), Vector2(SIZE - 8, SIZE - 8)]:
		draw_circle(corner, 2.5, BODY_LIGHT)
		draw_circle(corner, 1.2, BODY_DARK)
	var flare := 0.0
	for side: String in _fired:
		if _fired[side] >= 0.0:
			flare = maxf(flare, 1.0 - _fired[side] / FIRE_TIME)
	for side: String in BombSpawnerProgram.SIDES:
		_draw_hatch(side)
	_draw_core(flare)


## A hatch, drawn as the top one and turned to its side.
func _draw_hatch(side: String) -> void:
	var angle: float = { "U": 0.0, "R": PI / 2, "D": PI, "L": -PI / 2 }[side]
	var center := Vector2.ONE * SIZE * 0.5
	draw_set_transform(center, angle, Vector2.ONE)
	# (top edge, relative to the middle)
	var top := -SIZE * 0.5 + INSET
	var frame := Rect2(-HATCH_WIDTH * 0.5 - 2, top, HATCH_WIDTH + 4, HATCH_DEPTH + 2)
	draw_rect(frame, BODY_DARK)
	# Warning stripes on the frame's lip.
	for k in 4:
		var x := -HATCH_WIDTH * 0.5 + k * HATCH_WIDTH / 4.0
		draw_line(Vector2(x, top + HATCH_DEPTH + 1.5), Vector2(x + 4, top + HATCH_DEPTH + 1.5), STRIPE, 1.5)
	var opened: float = _open[side]
	var mouth := Rect2(-HATCH_WIDTH * 0.5, top, HATCH_WIDTH, HATCH_DEPTH)
	var glow := 0.35 + 0.15 * sin(_clock * 6.0)
	var fired: float = _fired[side]
	if fired >= 0.0:
		glow = 1.0
	draw_rect(mouth, MOUTH)
	draw_rect(mouth, Color(GLOW, glow * opened))
	# Two doors sliding apart.
	var half := HATCH_WIDTH * 0.5 * (1.0 - opened)
	if half > 0.2:
		draw_rect(Rect2(-HATCH_WIDTH * 0.5, top, half, HATCH_DEPTH), DOOR)
		draw_rect(Rect2(HATCH_WIDTH * 0.5 - half, top, half, HATCH_DEPTH), DOOR)
		draw_line(Vector2(-HATCH_WIDTH * 0.5 + half, top), Vector2(-HATCH_WIDTH * 0.5 + half, top + HATCH_DEPTH), BODY_DARK, 1.0)
		draw_line(Vector2(HATCH_WIDTH * 0.5 - half, top), Vector2(HATCH_WIDTH * 0.5 - half, top + HATCH_DEPTH), BODY_DARK, 1.0)
	# Firing: a burst out of the hatch.
	if fired >= 0.0:
		var t: float = fired / FIRE_TIME
		var burst := Color(1.0, 0.85, 0.5, 1.0 - t)
		draw_circle(Vector2(0, top - 2.0 - t * 6.0), 5.0 + t * 8.0, burst)
	draw_set_transform(Vector2.ZERO)


func _draw_core(flare: float) -> void:
	var center := Vector2.ONE * SIZE * 0.5
	var pulse := 0.5 + 0.5 * sin(_clock * 2.5)
	draw_circle(center, CORE_RADIUS + 2.0, BODY_DARK)
	draw_circle(center, CORE_RADIUS, CORE)
	draw_arc(center, CORE_RADIUS - 1.0, 0.0, TAU, 32, Color(GLOW, 0.25 + 0.2 * pulse + flare * 0.6), 2.0, true)
	if flare > 0.0:
		draw_circle(center, CORE_RADIUS * (0.6 + flare * 0.4), Color(GLOW, flare * 0.5))
	# What's armed - flickering through the picks first if it was a random pick.
	var icon_rect := Rect2(center - Vector2.ONE * 11.0, Vector2.ONE * 22.0)
	if _dice_left > 0.0:
		var shown: String = _flicker(_dice_picks, 14.0)
		if ICONS.has(shown):
			draw_texture_rect(ICONS[shown], icon_rect, false, Color(1, 1, 1, 0.8))
		return
	var progress := _arm_progress
	var alike := true
	for side: String in BombSpawnerProgram.SIDES:
		alike = alike and _actions[side] == _actions["U"] and _picks[side] == _picks["U"]
	if alike:
		# All alike: one big icon.
		var was: Array = _was_actions.values()
		if was.count(was[0]) == was.size() and was[0] != _actions["U"] and ICONS.has(was[0]) and progress < 1.0:
			draw_texture_rect(ICONS[was[0]], icon_rect.grow(-progress * 6.0), false, Color(1, 1, 1, 1.0 - progress))
		_draw_armed(_actions["U"], _picks["U"], icon_rect.grow((1.0 - progress) * 4.0), progress)
		return
	# Each its own: a small icon toward each hatch.
	for side: String in BombSpawnerProgram.SIDES:
		var toward := Vector2(BombSpawnerProgram.SIDE_DIRECTIONS[side]) * 8.5
		var alpha := progress if _actions[side] != _was_actions[side] else 1.0
		_draw_armed(_actions[side], _picks[side], Rect2(center + toward - Vector2.ONE * 5.0, Vector2.ONE * 10.0), alpha)


## One armed hatch's (or all alike's) icon in `rect`: kick or throw - or,
## picking for every bomb, flickering through its picks.
func _draw_armed(action: String, picks: Array, rect: Rect2, alpha: float) -> void:
	var shown := action
	if action == "random":
		shown = _flicker(picks, 5.0)
	if ICONS.has(shown):
		draw_texture_rect(ICONS[shown], rect, false, Color(1, 1, 1, alpha * (0.85 if action == "random" else 1.0)))


## One of `picks`, changing `rate` times a second ("none" if there are none).
func _flicker(picks: Array, rate: float) -> String:
	if picks.is_empty():
		return "none"
	return picks[int(_clock * rate) % picks.size()]
