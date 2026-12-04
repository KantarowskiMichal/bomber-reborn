class_name PlayerModels
## The player models to pick from in the lobby: each has its own shape and
## color, so players can be told apart even by color-blind players.
## A model is referred to by its index in MODELS.

const MODELS: Array[Dictionary] = [
	{ "name": "Green", "shape": "star", "color": Color(0.2, 0.7, 0.3) },
	{ "name": "Blue", "shape": "triangle", "color": Color(0.3, 0.5, 1.0) },
	{ "name": "Red", "shape": "hexagon", "color": Color(0.9, 0.25, 0.25) },
	{ "name": "Yellow", "shape": "circle", "color": Color(0.95, 0.8, 0.2) },
	{ "name": "Purple", "shape": "diamond", "color": Color(0.65, 0.35, 0.95) },
	{ "name": "Orange", "shape": "square", "color": Color(1.0, 0.55, 0.15) },
	{ "name": "Cyan", "shape": "pentagon", "color": Color(0.2, 0.85, 0.9) },
	{ "name": "Pink", "shape": "cross", "color": Color(1.0, 0.45, 0.75) },
]


static func count() -> int:
	return MODELS.size()


## Short name used in game messages, e.g. "Green".
static func get_model_name(model: int) -> String:
	return MODELS[model]["name"]


static func get_color(model: int) -> Color:
	return MODELS[model]["color"]


static func get_shape(model: int) -> String:
	return MODELS[model]["shape"]


## Full name for menus, e.g. "Green Star".
static func display_name(model: int) -> String:
	return "%s %s" % [get_model_name(model), get_shape(model).capitalize()]
