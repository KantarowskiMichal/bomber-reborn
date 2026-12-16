class_name PlayerModels
## The player colors to pick from in the lobby - no two players share one.
## (A player's shape and outfit come from their character - see Characters
## and Cosmetics - and any number of players can have the same.)
## A color is referred to by its index in MODELS (a Lobby slot's "model").

const MODELS: Array[Dictionary] = [
	{ "name": "Green", "color": Color(0.2, 0.7, 0.3) },
	{ "name": "Blue", "color": Color(0.3, 0.5, 1.0) },
	{ "name": "Red", "color": Color(0.9, 0.25, 0.25) },
	{ "name": "Yellow", "color": Color(0.95, 0.8, 0.2) },
	{ "name": "Purple", "color": Color(0.65, 0.35, 0.95) },
	{ "name": "Orange", "color": Color(1.0, 0.55, 0.15) },
	{ "name": "Cyan", "color": Color(0.2, 0.85, 0.9) },
	{ "name": "Pink", "color": Color(1.0, 0.45, 0.75) },
]


static func count() -> int:
	return MODELS.size()


## The color's name, e.g. "Green" - also what a player without a name of
## their own is called.
## Its color's name, in the game's language.
static func get_model_name(model: int) -> String:
	return TranslationServer.translate(MODELS[model]["name"])


static func get_color(model: int) -> Color:
	return MODELS[model]["color"]


## For menus, e.g. "Green".
static func display_name(model: int) -> String:
	return get_model_name(model)
