extends Node
## Applies the graphics settings (GameSettings.window_mode, window_resolution
## and aspect_ratio) to the game window - at startup, whenever they change,
## and when the window moves to another screen. Autoloaded as "Graphics".
##
## - Display mode: windowed, or fullscreen at the screen's own resolution
##   (sharp - everything is drawn at full resolution either way).
## - Window resolution: the window's size in windowed mode. NATIVE is the
##   screen's size (what's free of panels and docks); other sizes are saved
##   as "WIDTHxHEIGHT", and only ones that fit the screen are offered. A
##   tiling window manager may size the window itself and ignore it.
## - Aspect ratio: FILL shows more of the background on wider or taller
##   screens; NATIVE keeps the picture the screen's shape, and "16:9" etc.
##   that shape - with black bars where the window's shape differs. The
##   picture is never smaller than the game's design size (DESIGN_SIZE):
##   narrower ratios get extra height, wider ones extra width.
##
## The screen is the one the game window is on (see screen_size).
##
## On a phone or tablet (Platform.is_mobile) the game fills the screen, none
## of these settings apply - and on a phone everything's drawn bigger
## (Platform.ui_scale).

enum WindowMode { WINDOWED, FULLSCREEN }

## The size the game's screens are laid out for (Project Settings > Display).
const DESIGN_SIZE := Vector2i(1280, 720)
## Setting values: the screen's own resolution / shape, and fill the screen.
const NATIVE := "native"
const FILL := "fill"

## Window sizes offered (those that fit the screen), narrowest first.
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1366, 768),
	Vector2i(1440, 900), Vector2i(1600, 900), Vector2i(1600, 1200), Vector2i(1680, 1050),
	Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(2560, 1440),
	Vector2i(2560, 1600), Vector2i(3440, 1440), Vector2i(3840, 2160),
]
## Fixed aspect ratios offered, in order: name -> width / height.
const ASPECT_RATIOS := {
	"16:9": 16.0 / 9.0, "16:10": 16.0 / 10.0, "21:9": 64.0 / 27.0, "4:3": 4.0 / 3.0,
}
## How close a screen's shape must be to a named ratio to be called that.
const RATIO_TOLERANCE := 0.03

## For tests: pretend the screen is this size (ZERO = the real screen).
var _simulated_screen := Vector2i.ZERO
var _last_screen := -1


func _ready() -> void:
	GameSettings.graphics_changed.connect(apply)
	apply()


## The window moved to another screen: "native" now means that screen.
func _process(_delta: float) -> void:
	var screen := get_window().current_screen
	if screen != _last_screen:
		_last_screen = screen
		apply()


# =============================================================================
# THE SCREEN
# =============================================================================

## For tests: pretend the screen has this size (null = the real one).
func simulate_screen(size: Variant) -> void:
	_simulated_screen = size if size != null else Vector2i.ZERO
	apply()


## Size of the screen the game window is on (DESIGN_SIZE if unknown).
func screen_size() -> Vector2i:
	if _simulated_screen != Vector2i.ZERO:
		return _simulated_screen
	var size := DisplayServer.screen_get_size(get_window().current_screen)
	return size if size.x > 0 and size.y > 0 else DESIGN_SIZE


## The part of the screen free of panels and docks.
func usable_screen_size() -> Vector2i:
	if _simulated_screen != Vector2i.ZERO:
		return _simulated_screen
	var usable := DisplayServer.screen_get_usable_rect(get_window().current_screen).size
	return usable if usable.x > 0 and usable.y > 0 else screen_size()


## "16:9" for a size close to it; otherwise e.g. "1.25:1".
static func ratio_name(size: Vector2i) -> String:
	var ratio := float(size.x) / size.y
	for ratio_key: String in ASPECT_RATIOS:
		if absf(ratio - ASPECT_RATIOS[ratio_key]) < RATIO_TOLERANCE:
			return ratio_key
	return "%.2f:1" % ratio


static func size_key(size: Vector2i) -> String:
	return "%dx%d" % [size.x, size.y]


## Vector2i.ZERO if `key` isn't "WIDTHxHEIGHT".
static func parse_size(key: String) -> Vector2i:
	var parts := key.split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	return Vector2i(parts[0].to_int(), parts[1].to_int())


# =============================================================================
# CHOICES - for the settings screen: [[setting value, label], ...]
# =============================================================================

## Native first, then the sizes that fit this screen. The current setting is
## always there, even if it doesn't fit (e.g. after moving to a smaller screen).
func resolution_choices() -> Array[Array]:
	var native := screen_size()
	var choices: Array[Array] = [[NATIVE, tr("Native  (%d × %d)") % [native.x, native.y]]]
	for size in RESOLUTIONS:
		if size.x <= native.x and size.y <= native.y and size != native:
			choices.append([size_key(size), "%d × %d  (%s)" % [size.x, size.y, ratio_name(size)]])
	var current: String = GameSettings.window_resolution
	if not choices.any(func(choice: Array) -> bool: return choice[0] == current):
		var size := parse_size(current)
		if size != Vector2i.ZERO:
			choices.append([current, tr("%d × %d  (bigger than this screen)") % [size.x, size.y]])
	return choices


func aspect_choices() -> Array[Array]:
	var choices: Array[Array] = [[FILL, "Fill the screen"], [NATIVE, tr("Native  (%s)") % ratio_name(screen_size())]]
	for ratio_key: String in ASPECT_RATIOS:
		choices.append([ratio_key, ratio_key])
	return choices


# =============================================================================
# APPLYING
# =============================================================================

## The window size for a resolution setting.
func window_size_for(resolution: String) -> Vector2i:
	if resolution == NATIVE:
		return usable_screen_size()
	var size := parse_size(resolution)
	return size if size != Vector2i.ZERO else DESIGN_SIZE


## The picture's width / height for an aspect setting (0 = fill the screen).
func aspect_value(aspect: String) -> float:
	if aspect == NATIVE:
		var screen := screen_size()
		return float(screen.x) / screen.y
	return ASPECT_RATIOS.get(aspect, 0.0)


## The picture's size for an aspect ratio (0 = fill the screen: the design
## size, stretched to fill). Never smaller than DESIGN_SIZE either way.
static func picture_size(ratio: float) -> Vector2i:
	if ratio <= 0.0:
		return DESIGN_SIZE
	var design_ratio := float(DESIGN_SIZE.x) / DESIGN_SIZE.y
	if ratio >= design_ratio:
		return Vector2i(roundi(DESIGN_SIZE.y * ratio), DESIGN_SIZE.y)
	return Vector2i(DESIGN_SIZE.x, roundi(DESIGN_SIZE.x / ratio))


## Applies the current settings to the game window.
func apply() -> void:
	var window := get_window()
	var ratio := aspect_value(GameSettings.aspect_ratio) if not Platform.is_mobile() else 0.0
	window.content_scale_size = picture_size(ratio)
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND if ratio <= 0.0 \
		else Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_factor = Platform.ui_scale()

	# The window itself (not possible without a display, e.g. in the tests -
	# nor on a phone or tablet: it's the screen).
	if DisplayServer.get_name() == "headless" or Platform.is_mobile():
		return
	if GameSettings.window_mode == WindowMode.FULLSCREEN:
		if window.mode != Window.MODE_FULLSCREEN:
			window.mode = Window.MODE_FULLSCREEN
		return
	if window.mode != Window.MODE_WINDOWED:
		window.mode = Window.MODE_WINDOWED
	var usable := usable_screen_size()
	var size := window_size_for(GameSettings.window_resolution)
	size = Vector2i(mini(size.x, usable.x), mini(size.y, usable.y))  # no bigger than the screen
	if window.size != size:
		window.size = size
		window.move_to_center()
