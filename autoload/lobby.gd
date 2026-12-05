extends Node
## Who plays in local games: one entry per player with their input device
## and player model. Set up on the Players screen, remembered in
## user://lobby.cfg. Autoloaded as "Lobby".
##
## Devices and models are exclusive: no two players share either - except
## "not selected" (NO_DEVICE / NO_MODEL), which any number of players can
## have, so players can swap without shuffling everyone around. A lobby with
## a player left "not selected" can't start (see unassigned_players).
## Names are optional ("" = use the model's color name, e.g. "Green").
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

## [{ "device": String, "model": int, "name": String }]
var players: Array[Dictionary] = []


func _ready() -> void:
	reset_to_default()
	load_lobby()


## Two keyboard players, like the original game.
func reset_to_default() -> void:
	players = [
		{ "device": "kb_arrows", "model": 0, "name": "" },
		{ "device": "kb_wasd", "model": 1, "name": "" },
	]
	changed.emit()


func player_count() -> int:
	return players.size()


## Adds a player with the first free device (controllers first) and model -
## "not selected" if none is free. Returns false if the lobby is full.
func add_player() -> bool:
	if players.size() >= MAX_PLAYERS:
		return false
	var device := _first_free_device()
	players.append({ "device": device, "model": _first_free_model(), "name": "" })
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


## True if a player other than except_index uses the device ("not selected"
## is never taken).
func is_device_taken(device: String, except_index: int = -1) -> bool:
	if device == NO_DEVICE:
		return false
	for i in players.size():
		if i != except_index and players[i]["device"] == device:
			return true
	return false


func is_model_taken(model: int, except_index: int = -1) -> bool:
	if model == NO_MODEL:
		return false
	for i in players.size():
		if i != except_index and players[i]["model"] == model:
			return true
	return false


## Indices of players whose device is missing (an unplugged controller).
func players_without_device() -> Array[int]:
	var missing: Array[int] = []
	for i in players.size():
		var device: String = players[i]["device"]
		if device != NO_DEVICE and not Controls.is_available(device):
			missing.append(i)
	return missing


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


func save_lobby(path: String = SAVE_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("lobby", "players", players)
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
			loaded.append({ "device": device, "model": model, "name": player_name })
	if not loaded.is_empty():
		players = loaded
		changed.emit()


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
