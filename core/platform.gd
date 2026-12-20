class_name Platform
## What kind of machine the game runs on, for what it offers there. On a
## phone or tablet (Android) there's no local play or level editor (see the
## main menu), and the player plays with the touchscreen (Controls.TOUCH -
## see TouchControls). On a phone everything's drawn bigger (ui_scale), and
## the window has no settings (see Graphics).
##
## To try it on a computer: "-- --mobile" on the command line (a mouse click
## counts as a touch then - one finger).

## How much bigger everything is drawn on a phone (see ui_scale).
const PHONE_UI_SCALE := 1.25
## A mobile screen whose short side is under this (inches) is a phone's.
const PHONE_SHORT_SIDE := 3.5

## For tests: play as if on a phone.
static var simulated := false


## On a phone or tablet.
static func is_mobile() -> bool:
	return simulated or OS.has_feature("mobile") or "--mobile" in OS.get_cmdline_user_args()


## On a phone - a mobile device with a small screen (not a tablet). On a
## computer, "--mobile" plays as if on a phone.
static func is_phone() -> bool:
	if not is_mobile():
		return false
	if simulated or not OS.has_feature("mobile"):
		return true
	var screen := DisplayServer.screen_get_size()
	var dpi := DisplayServer.screen_get_dpi()
	return dpi > 0 and minf(screen.x, screen.y) / dpi < PHONE_SHORT_SIDE


## How much bigger than its design size (1280 x 720) to draw everything:
## on a phone the screen is small, so the menus' text and buttons would be
## too (PHONE_UI_SCALE) - elsewhere 1. See Graphics.apply.
static func ui_scale() -> float:
	return PHONE_UI_SCALE if is_phone() else 1.0


## There's a touchscreen to play with (a phone, a tablet - or a computer
## with one).
static func has_touchscreen() -> bool:
	return is_mobile() or DisplayServer.is_touchscreen_available()


# --- Wi-Fi without naps (Android) -----------------------------------------------

## Android's Wi-Fi lock modes (WifiManager.WIFI_MODE_*): low latency (Android
## 10 and later), and high performance before that.
const WIFI_MODE_FULL_HIGH_PERF := 3
const WIFI_MODE_FULL_LOW_LATENCY := 4

## What's asked for it (see keep_wifi_awake), and Android's lock (null: not
## held, or not on Android).
static var _wifi_holders := 0
static var _wifi_lock: Object = null


## Online, during a round (see GameSync), `on`: on Android the Wi-Fi doesn't
## doze between packets - by itself it naps to save power, and what comes
## meanwhile waits for it to wake, in bursts (snapshots late, then several
## at once). Asked for by each that needs it, held till none does. Elsewhere
## nothing.
static func keep_wifi_awake(on: bool) -> void:
	_wifi_holders = maxi(_wifi_holders + (1 if on else -1), 0)
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return
	if _wifi_holders > 0 and _wifi_lock == null:
		_wifi_lock = _new_wifi_lock()
		if _wifi_lock:
			_wifi_lock.call("acquire")
	elif _wifi_holders == 0 and _wifi_lock != null:
		_wifi_lock.call("release")
		_wifi_lock = null


static func _new_wifi_lock() -> Object:
	var runtime := Engine.get_singleton("AndroidRuntime")
	var context: Object = runtime.call("getApplicationContext") if runtime else null
	var wifi: Object = context.call("getSystemService", "wifi") if context else null
	if wifi == null:
		return null
	var mode := WIFI_MODE_FULL_LOW_LATENCY if OS.get_version().to_int() >= 10 else WIFI_MODE_FULL_HIGH_PERF
	var lock: Object = wifi.call("createWifiLock", mode, "shapes-go-boom")
	if lock:
		lock.call("setReferenceCounted", false)
	return lock
