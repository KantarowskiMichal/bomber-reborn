class_name ServerMain
extends Node
## A dedicated server: a GameServer on its own, with nobody playing on this
## machine and nothing to show (run it --headless). The first machine to
## join owns the room, and runs it as a host would (see GameServer).
##
##   godot --headless --path . -- --server [--port=25565]
##   godot --headless --path . res://game/net/server_main.tscn -- [--port=25565]
##
## Exported with the "Dedicated Server" preset this is the main scene (see
## project.godot: run/main_scene.dedicated_server), with the same options.


var server: GameServer


func _ready() -> void:
	# The game runs on its tick (GameClock); frames only take in and send
	# out messages - nothing draws, so uncapped they'd spin as fast as they can.
	Engine.max_fps = Engine.physics_ticks_per_second
	var port := port_from(OS.get_cmdline_user_args())
	server = GameServer.new()
	server.name = "GameServer"
	add_child(server)
	var err := server.start(port)
	if err != OK:
		printerr("Could not open a server on port %d (error %d) - is something else using it?" % [port, err])
		get_tree().quit(1)
		return
	print("Shapes Go Boom %s - server on port %d (UDP)" % [server.session.game_version(), port])
	server.session.party_changed.connect(_say_who_is_here)


## The port in `args` (--port=N or --port N) - NetSession.DEFAULT_PORT if none.
static func port_from(args: PackedStringArray) -> int:
	for i in args.size():
		var value := ""
		if args[i].begins_with("--port="):
			value = args[i].trim_prefix("--port=")
		elif args[i] == "--port" and i + 1 < args.size():
			value = args[i + 1]
		if value.is_valid_int() and value.to_int() > 0 and value.to_int() <= 65535:
			return value.to_int()
	return NetSession.DEFAULT_PORT


## Whether this run is to be a dedicated server (--server).
static func wanted(args: PackedStringArray) -> bool:
	return "--server" in args


func _say_who_is_here() -> void:
	var machines := server.session.connected_machines().size()
	print("%d machine(s), %d player(s)%s" % [machines, server.session.party.size(),
		" - owner: %d" % server.session.owner_peer if server.session.owner_peer else ""])
