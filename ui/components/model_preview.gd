class_name ModelPreview
extends Control
## Shows a player as they'll look - their color (`model`, see PlayerModels)
## and their outfit (see Cosmetics) - bobbing and looking about, for menus
## like the Players and Characters screens. Model -1 ("not selected",
## Lobby.NO_MODEL): a dashed empty circle with a question mark.

const EMPTY_COLOR := Color(0.45, 0.48, 0.6)
## A preview's player is drawn at this hitbox size, scaled to fit.
const HITBOX_RADIUS := 26.0

var model := 0:
	set(value):
		model = value
		_refresh()
var outfit := Cosmetics.default_outfit():
	set(value):
		outfit = value
		_refresh()
## Which way it looks (it glances round by itself if `wander` is on).
var look := Vector2i.DOWN
var wander := true

var _sprite: PlayerSprite
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(44, 44)
	mouse_filter = MOUSE_FILTER_IGNORE
	_sprite = PlayerSprite.new()
	add_child(_sprite)
	resized.connect(_place)


func _ready() -> void:
	_refresh()
	_place()


func _process(delta: float) -> void:
	if not wander:
		return
	_time += delta
	# Glances round now and then: down, to a side, down again...
	var glances: Array[Vector2i] = [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	_sprite.look(glances[int(_time / 1.6) % glances.size()])


func _refresh() -> void:
	if not _sprite:
		return
	_sprite.visible = model >= 0
	if model >= 0:
		_sprite.setup(outfit, HITBOX_RADIUS, PlayerModels.get_color(model))
		_sprite.look(look)
	queue_redraw()


## Centered and scaled to fit - a little low, leaving room for a hat.
func _place() -> void:
	var fit := minf(size.x, size.y) * 0.5
	_sprite.scale = Vector2.ONE * fit / (HITBOX_RADIUS * 1.35)
	_sprite.position = size * 0.5 + Vector2(0, fit * 0.18)


func _draw() -> void:
	if model >= 0:
		return
	var radius := minf(size.x, size.y) * 0.5 - 3.0
	for i in 12:  # dashed circle
		var from := TAU * i / 12.0
		draw_arc(size * 0.5, radius, from, from + TAU / 24.0, 4, EMPTY_COLOR, 2.0, true)
	var font := get_theme_default_font()
	draw_string(font, Vector2(0, size.y * 0.5 + 8), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, EMPTY_COLOR)
