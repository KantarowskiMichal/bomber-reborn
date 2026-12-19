extends Control
## Online Play: host a party, or join one by address. Then the Players
## screen (in party mode) is where everyone sets up their players.
##
## Hosting needs the port (UDP) forwarded on the router, or a tunnel/VPN that
## carries UDP (playit.gg, Tailscale...). Joining takes "host", "host:port"
## or "[ipv6]:port".

@onready var _port_spin: SpinBox = %PortSpin
@onready var _host_button: Button = %HostButton
@onready var _address_edit: LineEdit = %AddressEdit
@onready var _join_button: Button = %JoinButton
@onready var _status: Label = %Status
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_port_spin.value = GameSettings.online_port
	_address_edit.text = GameSettings.online_address
	_host_button.pressed.connect(_on_host_pressed)
	_join_button.pressed.connect(_on_join_pressed)
	_address_edit.text_submitted.connect(func(_text: String) -> void: _on_join_pressed())
	_back_button.pressed.connect(_on_back_pressed)
	Net.state_changed.connect(_on_net_state_changed)
	Net.connection_ended.connect(_show_problem)

	var message := SceneRouter.take_online_message()
	if message != "":
		_show_problem(message)
	else:
		_set_status("Host a lobby for your friends, or join theirs.")
	_host_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()


func _on_host_pressed() -> void:
	var port := int(_port_spin.value)
	var err := Net.host(port)
	if err != OK:
		_show_problem(tr("Could not host on port %d - is something else using it? (error %d)") % [port, err])
		return
	GameSettings.online_port = port
	GameSettings.save_settings()
	_set_status(tr("Opening the lobby on port %d...") % port)  # (the lobby once we're in - see _on_net_state_changed)
	_join_button.disabled = true
	_host_button.disabled = true


func _on_join_pressed() -> void:
	var address := _address_edit.text.strip_edges()
	if NetSession.parse_address(address).is_empty():
		_show_problem("Enter the host's address, e.g. 203.0.113.5 or 203.0.113.5:25565.")
		_address_edit.grab_focus()
		return
	var err := Net.join(address)
	if err != OK:
		_show_problem(tr("Could not connect to %s (error %d).") % [address, err])
		return
	GameSettings.online_address = address
	GameSettings.save_settings()
	_set_status(tr("Connecting to %s...") % address)
	_join_button.disabled = true
	_host_button.disabled = true


func _on_net_state_changed() -> void:
	if Net.state == NetSession.State.JOINED:
		SceneRouter.goto_lobby()
	elif Net.state == NetSession.State.OFFLINE:
		_join_button.disabled = false
		_host_button.disabled = false


func _on_back_pressed() -> void:
	Net.leave()  # stop trying to connect
	SceneRouter.goto_main_menu()


func _set_status(text: String) -> void:
	_status.text = text
	_status.remove_theme_color_override("font_color")


func _show_problem(text: String) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
	_join_button.disabled = false
	_host_button.disabled = false
	Audio.play_ui(&"ui_error")
