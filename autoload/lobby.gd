extends Node
## Who plays in local games: one entry per player with their input device
## and player model. Set up on the Players screen, remembered in
## user://lobby.cfg. Autoloaded as "Lobby".
##
## Devices and models are exclusive: no two players share either.
## Player i (0-based) gets player id i + 1.

## Emitted whenever the player list changes.
signal changed

const MAX_PLAYERS := 8
const MIN_PLAYERS := 2
const SAVE_PATH := "user://lobby.cfg"

## [{ "device": String, "model": int }]
var players: Array[Dictionary] = []


func _ready() -> void:
	reset_to_default()
	load_lobby()


## Two keyboard players, like the original game.
func reset_to_default() -> void:
	players = [
		{ "device": "kb_arrows", "model": 0 },
		{ "device": "kb_wasd", "model": 1 },
	]
	changed.emit()


func player_count() -> int:
	return players.size()


## Adds a player with the first free device (controllers first) and model.
## Returns false if the lobby is full or no device is free.
func add_player() -> bool:
	if players.size() >= MAX_PLAYERS:
		return false
	var device := _first_free_device()
	if device == "":
		return false
	players.append({ "device": device, "model": _first_free_model() })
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
func set_model(index: int, model: int) -> bool:
	if model < 0 or model >= PlayerModels.count() or is_model_taken(model, index):
		return false
	players[index]["model"] = model
	changed.emit()
	return true


## True if a player other than except_index uses the device.
func is_device_taken(device: String, except_index: int = -1) -> bool:
	for i in players.size():
		if i != except_index and players[i]["device"] == device:
			return true
	return false


func is_model_taken(model: int, except_index: int = -1) -> bool:
	for i in players.size():
		if i != except_index and players[i]["model"] == model:
			return true
	return false


## Indices of players whose device is missing (an unplugged controller).
func players_without_device() -> Array[int]:
	var missing: Array[int] = []
	for i in players.size():
		if not Controls.is_available(players[i]["device"]):
			missing.append(i)
	return missing


## Enough players, and every one of them has a working device.
func can_start() -> bool:
	return players.size() >= MIN_PLAYERS and players_without_device().is_empty()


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
		var valid_device := Controls.KEYBOARD_LAYOUTS.has(device) or Controls.is_joypad(device)
		var duplicate := loaded.any(func(p: Dictionary) -> bool:
			return p["device"] == device or p["model"] == model)
		if valid_device and model >= 0 and model < PlayerModels.count() and not duplicate:
			loaded.append({ "device": device, "model": model })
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
	return ""


func _first_free_model() -> int:
	for model in PlayerModels.count():
		if not is_model_taken(model):
			return model
	return 0
