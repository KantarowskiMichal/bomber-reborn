class_name NetStats
extends RefCounted
## Measures a NetSession's traffic, for the debug menu's network overlay
## (see DebugMenu): what the game sends and receives, by kind, and what ENet
## itself puts on the wire - with each connection's round trip time and
## packet loss. Rates are per second, over windows of `window` seconds.
##
## Off until something turns it on (enabled): weighing a message means
## encoding it once more.
##
## A message's size here is its payload as Godot encodes it (var_to_bytes of
## its arguments) plus about RPC_HEADER bytes - what it adds to an ENet
## packet; a raw one's (snapshots, inputs) is its bytes and RAW_HEADER. ENet's own totals also count its headers, acks and the lobby's
## messages (everything not counted by kind shows as "other" - below zero
## when ENet dropped some of what it was given); not the IP and UDP headers,
## UDP_IP_HEADER more a packet.

## Kinds of traffic, and how each goes: 0 reliably, 1 not (see NetSession's
## channels).
const CHANNELS := {
	"snapshot": 1, "input": 1, "event": 0, "show": 1, "sound": 1, "round": 0, "request": 0, "lobby": 0,
}
## Bytes of RPC header a message carries besides its arguments (about).
const RPC_HEADER := 4
## Bytes a raw message (SceneMultiplayer.send_bytes) carries besides its own.
const RAW_HEADER := 1
## Bytes of IPv4 and UDP header on every packet.
const UDP_IP_HEADER := 28
## Seconds a measurement lasts.
const WINDOW := 1.0
## Event kinds listed (the busiest) in the report.
const TOP_EVENTS := 4

## The session's multiplayer, for what ENet counts (none: nothing from ENet).
var api: MultiplayerAPI
## Lines more for the report, from what's using the session (a game - see
## GameSync.health_lines): returns an Array[String]. None: none.
var more_lines := Callable()
## Seconds a measurement lasts here (a tool measuring a whole run sets it
## longer - see tools/net_measure.gd).
var window := WINDOW
## Counting. Turned on, it starts afresh.
var enabled := false:
	set(on):
		if on and not enabled:
			reset()
		enabled = on
## The last finished measurement (see _close_window), {} until there is one:
## - "sent" / "received": kind -> [bytes/s, messages/s],
## - "events_sent" / "events_received": event kind -> [bytes/s, messages/s],
## - "wire": "sent" / "received" -> [bytes/s, packets/s] as ENet counts
##   them ({} when not connected),
## - "peers": [{ id, rtt (ms), rtt_variance (ms), loss (0..1), throttle
##   (0..1: how much of its unreliable traffic ENet lets through - below 1,
##   it drops some of what's sent, e.g. snapshots, before they leave) }].
var last := {}

## This window's counts: "sent" / "received" -> kind -> [bytes, messages].
var _counts := {}
## Its events: "sent" / "received" -> event kind -> [bytes, messages].
var _events := {}
var _elapsed := 0.0


## Starts a new measurement: nothing counted yet, nothing to show - ENet's
## totals (kept since the connection opened) cleared too.
func reset() -> void:
	_counts = { "sent": {}, "received": {} }
	_events = { "sent": {}, "received": {} }
	_elapsed = 0.0
	_pop_wire(api)
	last = {}


## Counts a message (`direction`: "sent" or "received"; `kind`: one of
## CHANNELS) carrying `args`, `times` times (the same one to several
## machines). `event_kind`: what kind of event it is, for events.
func count(direction: String, kind: String, args: Array, times := 1, event_kind := "") -> void:
	if enabled:
		count_bytes(direction, kind, message_size(args), times, event_kind)


## Counts a message of `size` bytes, as count does (a raw one: its bytes and
## RAW_HEADER).
func count_bytes(direction: String, kind: String, size: int, times := 1, event_kind := "") -> void:
	if not enabled or times <= 0:
		return
	var bytes := size * times
	_add(_counts[direction], kind, bytes, times)
	if event_kind != "":
		_add(_events[direction], event_kind, bytes, times)


## About how many bytes a message carrying `args` adds to a packet.
static func message_size(args: Array) -> int:
	var bytes := RPC_HEADER
	for arg: Variant in args:
		bytes += var_to_bytes(arg).size()
	return bytes


static func _add(table: Dictionary, key: String, bytes: int, messages: int) -> void:
	var entry: Array = table.get_or_add(key, [0, 0])
	entry[0] += bytes
	entry[1] += messages


## Time passes; once a window's worth has, it's measured (last) and the next
## one starts.
func tick(delta: float) -> void:
	if not enabled:
		return
	_elapsed += delta
	if _elapsed >= window:
		_close_window()


## ENet's byte and packet totals since they were last taken, cleared:
## "sent" / "received" -> [bytes, packets] ({} when not connected).
static func _pop_wire(from: MultiplayerAPI) -> Dictionary:
	var enet := from.multiplayer_peer as ENetMultiplayerPeer if from else null
	if not enet or not enet.host:
		return {}
	return {
		"sent": [enet.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA),
			enet.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS)],
		"received": [enet.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA),
			enet.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)],
	}


func _close_window() -> void:
	var seconds := maxf(_elapsed, 0.001)
	var result := {
		"sent": _rates(_counts["sent"], seconds), "received": _rates(_counts["received"], seconds),
		"events_sent": _rates(_events["sent"], seconds), "events_received": _rates(_events["received"], seconds),
		"wire": {}, "peers": [],
	}
	var wire := _pop_wire(api)
	if not wire.is_empty():
		for direction: String in wire:
			result["wire"][direction] = [wire[direction][0] / seconds, wire[direction][1] / seconds]
		var enet := api.multiplayer_peer as ENetMultiplayerPeer
		for id: int in api.get_peers():
			var peer := enet.get_peer(id)
			if peer and peer.is_active():
				result["peers"].append({ "id": id,
					"rtt": peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME),
					"rtt_variance": peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME_VARIANCE),
					"loss": peer.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / float(ENetPacketPeer.PACKET_LOSS_SCALE),
					"throttle": peer.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE)
						/ float(ENetPacketPeer.PACKET_THROTTLE_SCALE) })
	last = result
	_counts = { "sent": {}, "received": {} }
	_events = { "sent": {}, "received": {} }
	_elapsed = 0.0


static func _rates(table: Dictionary, seconds: float) -> Dictionary:
	var rates := {}
	for key: String in table:
		rates[key] = [table[key][0] / seconds, table[key][1] / seconds]
	return rates


## The last measurement as lines of text, columns lined up (for a
## fixed-width font). `title`: what the session is doing.
func report(title: String) -> String:
	if last.is_empty():
		return "NET  %s\n(measuring...)" % title
	var lines: Array[String] = ["NET  %s" % title, _row("", "sent", "received")]
	var totals := { "sent": 0.0, "received": 0.0 }
	var by_channel := { 0: { "sent": 0.0, "received": 0.0 }, 1: { "sent": 0.0, "received": 0.0 } }
	for kind: String in CHANNELS:
		var sent: Array = last["sent"].get(kind, [0.0, 0.0])
		var received: Array = last["received"].get(kind, [0.0, 0.0])
		if sent[1] <= 0.0 and received[1] <= 0.0:
			continue
		lines.append(_row(kind, _rate(sent), _rate(received)))
		for direction: String in totals:
			var amount: float = (sent if direction == "sent" else received)[0]
			totals[direction] += amount
			by_channel[CHANNELS[kind]][direction] += amount
	lines.append(_row("counted", _bytes(totals["sent"]), _bytes(totals["received"])))
	lines.append(_row("reliable", _bytes(by_channel[0]["sent"]), _bytes(by_channel[0]["received"])))
	lines.append(_row("unreliable", _bytes(by_channel[1]["sent"]), _bytes(by_channel[1]["received"])))
	var wire: Dictionary = last["wire"]
	if not wire.is_empty():
		var out: Array = wire["sent"]
		var into: Array = wire["received"]
		lines.append(_row("other", _signed_bytes(out[0] - totals["sent"]),
			_signed_bytes(into[0] - totals["received"])))
		lines.append(_row("ENet", "%s %d/s" % [_bytes(out[0]), roundi(out[1])],
			"%s %d/s" % [_bytes(into[0]), roundi(into[1])]))
		lines.append(_row("+UDP/IP", _bytes(out[0] + out[1] * UDP_IP_HEADER),
			_bytes(into[0] + into[1] * UDP_IP_HEADER)))
	for peer: Dictionary in last["peers"]:
		lines.append("peer %-5d rtt %d ms ±%d  loss %.1f%%  throttle %d%%" % [peer["id"], peer["rtt"],
			peer["rtt_variance"], peer["loss"] * 100.0, roundi(peer["throttle"] * 100.0)])
	for direction: String in ["sent", "received"]:
		var busiest := _busiest(last["events_" + direction])
		if not busiest.is_empty():
			lines.append("events %s: %s" % [direction, ", ".join(busiest)])
	if more_lines.is_valid():
		lines.append_array(more_lines.call())
	return "\n".join(lines)


## The busiest event kinds: "kind bytes/s", most first.
static func _busiest(events: Dictionary) -> Array[String]:
	var kinds := events.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return events[a][0] > events[b][0])
	var shown: Array[String] = []
	for kind: String in kinds.slice(0, TOP_EVENTS):
		shown.append("%s %s" % [kind, _bytes(events[kind][0])])
	return shown


static func _row(label: String, sent: String, received: String) -> String:
	return "%-10s %-17s %s" % [label, sent, received]


## "bytes/s messages/s" - or "-" for none.
static func _rate(rate: Array) -> String:
	return "-" if rate[1] <= 0.0 else "%s %d/s" % [_bytes(rate[0]), roundi(rate[1])]


## Like _bytes, but below zero too: ENet sent less than the game gave it -
## it dropped unreliable packets (its throttle - see "peers").
static func _signed_bytes(per_second: float) -> String:
	return "-" + _bytes(-per_second) if per_second < 0.0 else _bytes(per_second)


static func _bytes(per_second: float) -> String:
	if per_second < 1024.0:
		return "%d B/s" % roundi(per_second)
	return "%.1f KB/s" % (per_second / 1024.0)
