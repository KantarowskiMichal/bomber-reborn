#!/usr/bin/env bash
# A bad network on demand, for trying online play under real conditions:
# delay, jitter and packet loss on the game's UDP traffic only (Linux tc
# netem; needs root to switch on or off).
#
#   sudo tools/netem.sh on [PRESET] [options]   slow the game's traffic down
#   sudo tools/netem.sh off [--dev IFACE]       back to normal
#   tools/netem.sh status [--dev IFACE]         what's set now
#
# Presets (delay one way / jitter / loss):
#   lan     1 ms / 0 ms / 0%
#   wifi    10 ms / 5 ms / 0.5%
#   far     40 ms / 10 ms / 1%      (a friend in another country)
#   mobile  70 ms / 30 ms / 2%
#   bad     120 ms / 50 ms / 5%
#   (default: far)
#
# Options (override the preset):
#   --delay MS --jitter MS --loss PCT   as above
#   --rate RATE                         cap the bandwidth too, e.g. 1mbit
#   --port PORT                         the game's UDP port (default 25565;
#                                       tools/net_measure uses 25661)
#   --dev IFACE                         the interface (default lo: a host and
#                                       a client on this machine)
#   --dry-run                           print the tc commands, change nothing
#
# On lo every packet passes once, either way, so the round trip is twice the
# delay. On a real interface only what this machine sends is slowed: run it
# on both machines for the same round trip. Jitter also reorders packets, as
# real networks do now and then (ENet drops snapshots that come late).
#
# Typical use: sudo tools/netem.sh on mobile --port 25661, then
# godot --headless --path . res://tools/net_measure.tscn, then
# sudo tools/netem.sh off. Or host and join on this machine with the
# debug menu's network stats on (~).
set -euo pipefail

command=${1:-status}
shift || true

preset=far
if [[ $# -gt 0 && $1 != --* ]]; then
	preset=$1
	shift
fi
case $preset in
	lan) delay=1 jitter=0 loss=0 ;;
	wifi) delay=10 jitter=5 loss=0.5 ;;
	far) delay=40 jitter=10 loss=1 ;;
	mobile) delay=70 jitter=30 loss=2 ;;
	bad) delay=120 jitter=50 loss=5 ;;
	*) echo "Unknown preset: $preset (lan, wifi, far, mobile, bad)" >&2; exit 2 ;;
esac
rate=""
port=25565
dev=lo
dry_run=false
while [[ $# -gt 0 ]]; do
	case $1 in
		--delay) delay=$2; shift 2 ;;
		--jitter) jitter=$2; shift 2 ;;
		--loss) loss=$2; shift 2 ;;
		--rate) rate=$2; shift 2 ;;
		--port) port=$2; shift 2 ;;
		--dev) dev=$2; shift 2 ;;
		--dry-run) dry_run=true; shift ;;
		*) echo "Unknown option: $1" >&2; exit 2 ;;
	esac
done

run() {
	if $dry_run; then
		echo "tc $*"
	else
		tc "$@"
	fi
}

need_root() {
	if ! $dry_run && [[ $EUID -ne 0 ]]; then
		echo "Needs root: sudo $0 $command ..." >&2
		exit 1
	fi
}

case $command in
	on)
		need_root
		# Start clean (any earlier setup on this interface goes).
		if ! $dry_run; then
			tc qdisc del dev "$dev" root 2>/dev/null || true
		fi
		# Four bands: the usual three for everything else, the fourth for the game.
		run qdisc add dev "$dev" root handle 1: prio bands 4 priomap 1 2 2 2 1 2 0 0 1 1 1 1 1 1 1 1
		netem=(delay "${delay}ms")
		[[ $jitter != 0 ]] && netem+=("${jitter}ms")
		[[ $loss != 0 ]] && netem+=(loss "${loss}%")
		[[ -n $rate ]] && netem+=(rate "$rate")
		run qdisc add dev "$dev" parent 1:4 handle 40: netem "${netem[@]}"
		# UDP to or from the game's port, IPv4 and IPv6.
		for way in sport dport; do
			run filter add dev "$dev" parent 1: protocol ip prio 1 u32 \
				match ip protocol 17 0xff match ip "$way" "$port" 0xffff flowid 1:4
			run filter add dev "$dev" parent 1: protocol ipv6 prio 2 u32 \
				match ip6 protocol 17 0xff match ip6 "$way" "$port" 0xffff flowid 1:4
		done
		$dry_run || echo "On: UDP port $port on $dev - ${netem[*]}"
		;;
	off)
		need_root
		if $dry_run; then
			echo "tc qdisc del dev $dev root"
		else
			tc qdisc del dev "$dev" root 2>/dev/null && echo "Off ($dev back to normal)" || echo "Nothing was on ($dev)"
		fi
		;;
	status)
		tc qdisc show dev "$dev"
		tc filter show dev "$dev" 2>/dev/null | grep -q . && tc filter show dev "$dev" || true
		;;
	*)
		echo "Usage: $0 on [lan|wifi|far|mobile|bad] [options] | off | status" >&2
		exit 2
		;;
esac
