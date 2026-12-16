extends Node
## The characters players made on this machine (on the Characters screen):
## each a name, a shape and an outfit (see Cosmetics). In the lobby every
## player picks one (or plays as a guest - a plain circle, called by their
## color). Saved in user://characters.cfg. Autoloaded as "Characters".
##
## A character: { "id": String, "name": String, "outfit": Dictionary }.
## The id stays the same when it's renamed or re-dressed (the lobby
## remembers players' characters by it).

## Emitted when a character is added, changed or deleted.
signal changed

const SAVE_PATH := "user://characters.cfg"
## Playing as nobody in particular (see guest).
const GUEST := ""
const MAX_CHARACTERS := 50

var characters: Array[Dictionary] = []
## False while the tests run: the player's own file is left alone.
var save_to_user_file := true


func _ready() -> void:
	load_characters()


## A new character - "Character N", in a plain outfit - saved. Returns it
## ({} if there are too many).
func create(character_name := "") -> Dictionary:
	if characters.size() >= MAX_CHARACTERS:
		return {}
	if character_name == "":
		character_name = TranslationServer.translate("Character %d") % (characters.size() + 1)
	var character := { "id": _new_id(), "name": Lobby.clean_name(character_name), "outfit": Cosmetics.default_outfit() }
	characters.append(character)
	_changed()
	return character


## The character with the id - {} if there's none (or the guest's).
func find(id: String) -> Dictionary:
	for character in characters:
		if character["id"] == id:
			return character
	return {}


## Renames a character (trimmed, cut to Lobby.MAX_NAME_LENGTH; "" keeps the
## old name).
func rename(id: String, character_name: String) -> void:
	var character := find(id)
	var clean := Lobby.clean_name(character_name)
	if character.is_empty() or clean == "" or clean == character["name"]:
		return
	character["name"] = clean
	_changed()


## Puts an item on a character (see Cosmetics.choices).
func dress(id: String, slot: String, item: String) -> void:
	var character := find(id)
	if character.is_empty() or not Cosmetics.choices(slot).has(item):
		return
	character["outfit"][slot] = item
	_changed()


func delete(id: String) -> void:
	for i in characters.size():
		if characters[i]["id"] == id:
			characters.remove_at(i)
			_changed()
			return


## What a lobby slot needs of a character: its name and outfit. The guest
## (or a character that's gone): no name (the color's used), a plain outfit.
func look_of(id: String) -> Dictionary:
	var character := find(id)
	if character.is_empty():
		return { "name": "", "outfit": Cosmetics.default_outfit() }
	return { "name": character["name"], "outfit": (character["outfit"] as Dictionary).duplicate() }


func save_characters(path: String = SAVE_PATH) -> Error:
	if path == SAVE_PATH and not save_to_user_file:
		return OK
	var cfg := ConfigFile.new()
	cfg.set_value("characters", "list", characters)
	return cfg.save(path)


## Loads the saved characters; anything broken in the file is dropped or
## repaired (an unknown item becomes the plain one).
func load_characters(path: String = SAVE_PATH) -> void:
	characters.clear()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		for entry: Variant in cfg.get_value("characters", "list", []):
			if not entry is Dictionary or characters.size() >= MAX_CHARACTERS:
				continue
			var id: Variant = entry.get("id")
			var character_name: Variant = entry.get("name")
			if not id is String or id == GUEST or not find(id).is_empty() or not character_name is String:
				continue
			characters.append({ "id": id, "name": Lobby.clean_name(character_name),
				"outfit": Cosmetics.clean(entry.get("outfit")) })
	changed.emit()


func _changed() -> void:
	save_characters()
	changed.emit()


func _new_id() -> String:
	var id := ""
	while id == "" or not find(id).is_empty():
		id = "%x%x" % [Time.get_unix_time_from_system(), randi()]
	return id
