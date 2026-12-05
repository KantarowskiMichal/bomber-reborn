extends Node
## Who plays: one entry ("party slot") per player with the machine they play
## on, their input device and player model. Set up on the Players screen.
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
## Devices and models are exclusive: no two players share either - except
## "not selected" (NO_DEVICE / NO_MODEL), which any number of players can
## have, so players can swap without shuffling everyone around. A lobby with
## a player left "not selected" can't start (see unassigned_players).
## Names are optional ("" = use the model's color name, e.g. "Green").
## Player i (0-based) gets player id i + 1.

## Emitted whenever the player list changes.
signal changed
## Emitted when a player's name changes (not `changed`: the Players screen
## mustn't rebuild the text field being typed in).
signal names_changed

const MAX_PLAYERS := 8
const MIN_PLAYERS := 2
const SAVE_PATH := "user://lobby.cfg"
const MAX_NAME_LENGTH := 12
## "Not selected" for a player's device or model.
const NO_DEVICE := ""
const NO_MODEL := -1

## [{ "peer": int, "device": String, "model": int, "name": String }]
var players: Array[Dictionary] = []
## Setting up (or playing with) this machine's players for an online party.
var online_setup := false
## False while the tests run: the player's own lobby file is left alone.
var save_to_user_file := true


func _ready() -> void:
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


## Adds a player with the first free device (controllers first) and model -
## "not selected" if none is free. Returns false if the lobby is full.
func add_player() -> bool:
	if players.size() >= MAX_PLAYERS:
		return false
	players.append(_slot(_first_free_device(), _first_free_model()))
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


## Sets a player's custom name ("" = use the color name). Trimmed and cut to
## MAX_NAME_LENGTH. Doesn't emit `changed`: a name affects nobody else, and
## the Players screen must not rebuild the text field while it's being typed in.
func set_player_name(index: int, player_name: String) -> void:
	players[index]["name"] = clean_name(player_name)
	names_changed.emit()


## The name to show for a player: their custom name, or their color
## ("Player 3" with no color selected).
func display_name(index: int) -> String:
	var custom: String = players[index].get("name", "")
	if custom != "":
		return custom
	var model: int = players[index]["model"]
	return PlayerModels.get_model_name(model) if model != NO_MODEL else "Player %d" % (index + 1)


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
		var valid_device := device == NO_DEVICE or Controls.KEYBOARD_LAYOUTS.has(device) or Controls.is_joypad(device)
		var duplicate := loaded.any(func(p: Dictionary) -> bool:
			return (device != NO_DEVICE and p["device"] == device) or (model != NO_MODEL and p["model"] == model))
		var player_name: Variant = entry.get("name", "")
		player_name = clean_name(player_name) if player_name is String else ""
		if valid_device and model >= NO_MODEL and model < PlayerModels.count() and not duplicate:
			var slot := _slot(device, model)
			slot["name"] = player_name
			loaded.append(slot)
	if not loaded.is_empty():
		players = loaded
		changed.emit()


## A new party slot on this machine.
static func _slot(device: String, model: int) -> Dictionary:
	return { "peer": Net.local_peer_id(), "device": device, "model": model, "name": "" }


func _first_free_device() -> String:
	var candidates: Array[String] = []
	for index in Controls.connected_joypads():
		candidates.append(Controls.joypad_device(index))
	candidates.append_array(Controls.KEYBOARD_LAYOUTS.keys())
	for device in candidates:
		if not is_device_taken(device):
			return device
	return NO_DEVICE


func _first_free_model() -> int:
	for model in PlayerModels.count():
		if not is_model_taken(model):
			return model
	return NO_MODEL
