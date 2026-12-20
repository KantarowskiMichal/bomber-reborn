extends RefCounted
## A bad network between programs on this machine, with no root needed (for
## the real thing on loopback, see tools/netem.sh): each link relays one
## client's UDP to a server - the client sends to the link's port instead of
## the server's - holding every packet back a while and dropping some, both
## ways. Each link's ping and loss wander between their ranges on their own
## (a new aim every few seconds, eased toward), and each packet's delay
## varies a little about the ping - but packets never overtake each other
## (as on a real link, where the jitter is queueing). Loss is packet by
## packet, at the rate of the moment.
##
## The links run on a thread of their own, so the delays don't depend on
## the frame rate: add_link() them, start(), and stop() before the end.

## Seconds between a link's new aims, at least and at most; how quickly it
## eases toward them (per second).
const AIM_EVERY := Vector2(3.0, 8.0)
const EASE := 0.6
## Each packet's delay: the ping's half, give or take this share of it.
const JITTER := 0.15


class Link:
	var name: String
	## Where its client sends.
	var port: int
	## Round trip in ms, and the share of packets lost - each way - as they
	## are now (they wander within their ranges).
	var ping := 0.0
	var loss := 0.0
	var ping_range: Vector2
	var loss_range: Vector2
	## Packets relayed and dropped so far.
	var relayed := 0
	var dropped := 0

	var _client := PacketPeerUDP.new()
	var _server := PacketPeerUDP.new()
	var _client_ip := ""
	var _client_port := 0
	## Packets held back: [when they go (µs), bytes], oldest first.
	var _to_server: Array[Array] = []
	var _to_client: Array[Array] = []
	var _rng := RandomNumberGenerator.new()
	var _aim := Vector2.ZERO  # (ping, loss)
	var _next_aim := 0
	var _last := 0

	func _init(link_name: String, link_port: int, pings: Vector2, losses: Vector2) -> void:
		name = link_name
		port = link_port
		ping_range = pings
		loss_range = losses
		_rng.randomize()
		ping = _rng.randf_range(pings.x, pings.y)
		loss = _rng.randf_range(losses.x, losses.y)

	## Opens its port, toward the server at `server_port` (both on this machine).
	func open(server_port: int) -> Error:
		var err := _client.bind(port, "127.0.0.1")
		if err != OK:
			return err
		return _server.connect_to_host("127.0.0.1", server_port)

	func close() -> void:
		_client.close()
		_server.close()

	## Relays what's come and what's due, at `now` (µs).
	func pump(now: int) -> void:
		_wander(now)
		while _client.get_available_packet_count() > 0:
			var bytes := _client.get_packet()
			if _client_port == 0:
				_client_ip = _client.get_packet_ip()
				_client_port = _client.get_packet_port()
				_client.set_dest_address(_client_ip, _client_port)
			_hold(_to_server, bytes, now)
		while _server.get_available_packet_count() > 0:
			_hold(_to_client, _server.get_packet(), now)
		while not _to_server.is_empty() and _to_server[0][0] <= now:
			_server.put_packet(_to_server.pop_front()[1])
		while not _to_client.is_empty() and _to_client[0][0] <= now and _client_port != 0:
			_client.put_packet(_to_client.pop_front()[1])

	func _hold(queue: Array[Array], bytes: PackedByteArray, now: int) -> void:
		if _rng.randf() < loss:
			dropped += 1
			return
		relayed += 1
		var delay := ping * 0.5 * (1.0 + _rng.randf_range(-JITTER, JITTER))
		var due := now + int(delay * 1000.0)
		if not queue.is_empty():
			due = maxi(due, queue[-1][0])  # (no overtaking)
		queue.append([due, bytes])

	func _wander(now: int) -> void:
		if now >= _next_aim:
			_aim = Vector2(_rng.randf_range(ping_range.x, ping_range.y), _rng.randf_range(loss_range.x, loss_range.y))
			_next_aim = now + int(_rng.randf_range(AIM_EVERY.x, AIM_EVERY.y) * 1e6)
		var step := 1.0 - exp(-EASE * (now - _last) / 1e6) if _last > 0 else 0.0
		_last = now
		ping = lerpf(ping, _aim.x, step)
		loss = lerpf(loss, _aim.y, step)


var links: Array[Link] = []
var _thread: Thread
var _running := false


## A link for a client (see Link) on `port`, to the server's `server_port`
## - null if its port can't be opened.
func add_link(link_name: String, port: int, server_port: int, pings: Vector2, losses: Vector2) -> Link:
	var link := Link.new(link_name, port, pings, losses)
	if link.open(server_port) != OK:
		return null
	links.append(link)
	return link


func start() -> void:
	_running = true
	_thread = Thread.new()
	_thread.start(_run)


func stop() -> void:
	_running = false
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	for link in links:
		link.close()


func _run() -> void:
	while _running:
		var now := Time.get_ticks_usec()
		for link in links:
			link.pump(now)
		OS.delay_usec(250)
