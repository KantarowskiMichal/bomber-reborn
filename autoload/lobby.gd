extends Node
## Who plays: one entry ("party slot") per player with the machine they play
## on, their input device, their color (the slot's "model" - see
## PlayerModels) and their character (see Characters: their name and outfit).
## Set up on the Players screen.
## Autoloaded as "Lobby".
##
## Two sets of players (see the main menu's Local Play / Online Play):
## - local play (use_local_players): remembered in user://lobby.cfg, so
##   they're ready next time,
## - online play (use_online_players): this machine's players for a party,
##   set up fresh each time (on the party screen) and never saved.
##
## Every player belongs to a machine (`peer`, see Net) - offline all to this
## one. Online, each machine brings its own couch players: devices are only
## exclusive per machine (two machines both have a keyboard), models across
## the whole party.
##
## Devices and colors are exclusive: no two players share either - except
## "not selected" (NO_DEVICE / NO_MODEL), which any number of players can
## have, so players can swap without shuffling everyone around. A lobby with
## a player left "not selected" can't start (see unassigned_players).
## Characters are exclusive on a machine too - but any number of players can
## play as guests (Characters.GUEST: no name - they're called by their
## color, e.g. "Green" - and a plain outfit). Shapes and outfits can repeat.
## Player i (0-based) gets player id i + 1.

## Emitted whenever the player list changes.
signal changed

const MAX_PLAYERS := 8
const MIN_PLAYERS := 2
const SAVE_PATH := "user://lobby.cfg"
const MAX_NAME_LENGTH := 12
## "Not selected" for a player's device or model.
const NO_DEVICE := ""
const NO_MODEL := -1

## [{ "peer": int, "device": String, "model": int, "character": String,
##    "name": String, "outfit": Dictionary }] - the name and outfit are the
## character's (other machines' players have no "character": just those).
var players: Array[Dictionary] = []
## Setting up (or playing with) this machine's players for an online party.
var online_setup := false
## False while the tests run: the player's own lobby file is left alone.
var save_to_user_file := true


func _ready() -> void:
	Characters.changed.connect(_refresh_characters)
	Controls.profiles_changed.connect(_drop_deleted_keyboards)
	reset_to_default()
	load_lobby()


## Local play: the remembered players (two keyboard players if none yet).
func use_local_players() -> void:
	reset_to_default()
	load_lobby()


## Online play: one player, set up fresh (not saved).
func use_online_players() -> void:
	online_setup = true
	players = []  # (devices are picked from those not taken)
	players = [_slot(_first_free_device(), 0)]
	changed.emit()


## Two keyboard players, like the original game (local play).
func reset_to_default() -> void:
	online_setup = false
	players = [
		_slot("kb_arrows", 0),
		_slot("kb_wasd", 1),
	]
	changed.emit()


func player_count() -> int:
	return players.size()


## Adds a player with the first free device (controllers first), color
## ("not selected" if none is free) and character (a guest if none is).
## Returns false if the lobby is full.
func add_player() -> bool:
	if players.size() >= MAX_PLAYERS:
		return false
	players.append(_slot(_first_free_device(), _first_free_model(), _first_free_character()))
	changed.emit()
	return true


func remove_player(index: int) -> void:
	if index < 0 or index >= players.size():
		return
	players.remove_at(index)
	changed.emit()


## Returns false (and changes nothing) if another player uses that device.
func set_device(index: int, device: String) -> bool:
	if is_device_taken(device, index):
		return false
	players[index]["device"] = device
	changed.emit()
	return true


## Returns false (and changes nothing) if another player uses that model.
## NO_MODEL ("not selected") is always allowed.
func set_model(index: int, model: int) -> bool:
	if model < NO_MODEL or model >= PlayerModels.count() or is_model_taken(model, index):
		return false
	players[index]["model"] = model
	changed.emit()
	return true


## Makes a player one of this machine's characters (Characters.GUEST: a
## guest). Returns false (and changes nothing) if another player here is
## already that character, or there's no such character.
func set_character(index: int, id: String) -> bool:
	if (id != Characters.GUEST and Characters.find(id).is_empty()) or is_character_taken(id, index):
		return false
	players[index]["character"] = id
	players[index].merge(Characters.look_of(id), true)
	changed.emit()
	return true


## True if a player other than except_index on this machine is the
## character (any number can be guests).
func is_character_taken(id: String, except_index: int = -1) -> bool:
	if id == Characters.GUEST:
		return false
	for i in players.size():
		if i != except_index and is_local(i) and players[i].get("character", Characters.GUEST) == id:
			return true
	return false


## A character was renamed, re-dressed or deleted: our players show it (a
## deleted one's player becomes a guest).
func _refresh_characters() -> void:
	var any := false
	for i in players.size():
		if not is_local(i):
			continue
		var id: String = players[i].get("character", Characters.GUEST)
		if id != Characters.GUEST and Characters.find(id).is_empty():
			id = Characters.GUEST
			players[i]["character"] = id
		var look := Characters.look_of(id)
		if look["name"] != players[i].get("name") or look["outfit"] != players[i].get("outfit"):
			players[i].merge(look, true)
			any = true
	if any:
		changed.emit()


## A keyboard profile was deleted: its player has no device now.
func _drop_deleted_keyboards() -> void:
	var any := false
	for i in players.size():
		var device: String = players[i]["device"]
		if _is_own(i) and device != NO_DEVICE and not Controls.is_joypad(device) and not Controls.is_keyboard(device) \
				and not Controls.is_touch(device):
			players[i]["device"] = NO_DEVICE
			any = true
	if any:
		changed.emit()


## This machine's player (a slot with no machine counts as this one's).
func _is_own(index: int) -> bool:
	return players[index].get("peer", Net.local_peer_id()) == Net.local_peer_id()


## Pairs of this machine's keyboard players whose keys clash:
## [[index a, index b, [key name, ...]], ...].
func keyboard_clashes() -> Array:
	var clashes := []
	for a in players.size():
		for b in range(a + 1, players.size()):
			if not _is_own(a) or not _is_own(b):
				continue
			var keys := Controls.shared_keys(players[a]["device"], players[b]["device"])
			if not keys.is_empty():
				clashes.append([a, b, keys])
	return clashes


## The name to show for a player: their character's, or their color
## ("Player 3" with no color selected).
func display_name(index: int) -> String:
	var custom: String = players[index].get("name", "")
	if custom != "":
		return custom
	var model: int = players[index]["model"]
	return PlayerModels.get_model_name(model) if model != NO_MODEL else TranslationServer.translate("Player %d") % (index + 1)


static func clean_name(player_name: String) -> String:
	return player_name.strip_edges().left(MAX_NAME_LENGTH)


## True if a player other than except_index on the same machine uses the
## device ("not selected" is never taken). `peer`: the machine (default:
## the one of except_index, or this one).
func is_device_taken(device: String, except_index: int = -1, peer: int = -1) -> bool:
	if device == NO_DEVICE:
		return false
	if peer < 0:
		peer = players[except_index]["peer"] if except_index >= 0 else Net.local_peer_id()
	for i in players.size():
		if i != except_index and players[i]["peer"] == peer and players[i]["device"] == device:
			return true
	return false


func is_model_taken(model: int, except_index: int = -1) -> bool:
	if model == NO_MODEL:
		return false
	for i in players.size():
		if i != except_index and players[i]["model"] == model:
			return true
	return false


## Indices of this machine's players whose device is missing (an unplugged
## controller). Other machines check their own.
func players_without_device() -> Array[int]:
	var missing: Array[int] = []
	for i in players.size():
		var device: String = players[i]["device"]
		if is_local(i) and device != NO_DEVICE and not Controls.is_available(device):
			missing.append(i)
	return missing


## True if the player plays on this machine.
func is_local(index: int) -> bool:
	return players[index]["peer"] == Net.local_peer_id()


## Every player plays on a machine of their own (online, one each): no
## screen is shared - what extra large levels need (LevelData.extra_large).
func each_on_own_machine() -> bool:
	var peers := {}
	for slot in players:
		if peers.has(slot["peer"]):
			return false
		peers[slot["peer"]] = true
	return true


## Indices of players with their device or model "not selected".
func unassigned_players() -> Array[int]:
	var unassigned: Array[int] = []
	for i in players.size():
		if players[i]["device"] == NO_DEVICE or players[i]["model"] == NO_MODEL:
			unassigned.append(i)
	return unassigned


## Removes every player with their device or model "not selected".
func remove_unassigned_players() -> void:
	var before := players.size()
	var kept: Array[Dictionary] = []
	kept.assign(players.filter(func(slot: Dictionary) -> bool:
		return slot["device"] != NO_DEVICE and slot["model"] != NO_MODEL))
	players = kept
	if players.size() != before:
		changed.emit()


## Enough players, every one with a device and a model, and every device
## working.
func can_start() -> bool:
	return players.size() >= MIN_PLAYERS and unassigned_players().is_empty() \
		and players_without_device().is_empty()


## Saves this machine's players for local play (other machines remember
## their own). Online players aren't saved.
func save_lobby(path: String = SAVE_PATH) -> Error:
	if online_setup or (path == SAVE_PATH and not save_to_user_file):
		return OK
	var cfg := ConfigFile.new()
	var local: Array[Dictionary] = []
	for i in players.size():
		if is_local(i):
			var slot: Dictionary = players[i].duplicate()
			slot.erase("peer")  # whichever machine id this one has next time
			slot.erase("name")  # (the character's - it may be renamed by next time)
			slot.erase("outfit")
			local.append(slot)
	cfg.set_value("lobby", "players", local)
	return cfg.save(path)


## Loads a saved lobby. Invalid or duplicate entries are dropped; if nothing
## usable is left, the current lobby is kept.
func load_lobby(path: String = SAVE_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	var loaded: Array[Dictionary] = []
	for entry: Variant in cfg.get_value("lobby", "players", []):
		if not entry is Dictionary or loaded.size() >= MAX_PLAYERS:
			continue
		var device: String = entry.get("device", "")
		var model: int = entry.get("model", -1)
		var valid_device := device == NO_DEVICE or Controls.is_keyboard(device) or Controls.is_joypad(device) \
			or Controls.is_touch(device)
		var duplicate := loaded.any(func(p: Dictionary) -> bool:
			return (device != NO_DEVICE and p["device"] == device) or (model != NO_MODEL and p["model"] == model))
		var character: Variant = entry.get("character", Characters.GUEST)
		if not character is String or Characters.find(character).is_empty() \
				or loaded.any(func(p: Dictionary) -> bool: return p["character"] == character):
			character = Characters.GUEST
		if valid_device and model >= NO_MODEL and model < PlayerModels.count() and not duplicate:
			loaded.append(_slot(device, model, character))
	if not loaded.is_empty():
		players = loaded
		changed.emit()


## A new party slot on this machine.
static func _slot(device: String, model: int, character := Characters.GUEST) -> Dictionary:
	var slot := { "peer": Net.local_peer_id(), "device": device, "model": model, "character": character }
	slot.merge(Characters.look_of(character))
	return slot


func _first_free_character() -> String:
	for character in Characters.characters:
		if not is_character_taken(character["id"]):
			return character["id"]
	return Characters.GUEST


## The first device no player here has: controllers, then keyboards - on a
## phone or tablet the touchscreen, then controllers.
func _first_free_device() -> String:
	var candidates: Array[String] = []
	if Platform.is_mobile():
		candidates.append(Controls.TOUCH)
	for index in Controls.connected_joypads():
		candidates.append(Controls.joypad_device(index))
	if not Platform.is_mobile():
		candidates.append_array(Controls.keyboard_devices())
	for device in candidates:
		if not is_device_taken(device):
			return device
	return NO_DEVICE


func _first_free_model() -> int:
	for model in PlayerModels.count():
		if not is_model_taken(model):
			return model
	return NO_MODEL
