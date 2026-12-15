class_name HudDrawing
## Drawing helpers shared by both player HUD styles (PlayerHud above each
## player, PlayerPanel in the screen corners), so they look the same.
## Every function draws onto the given CanvasItem from inside its _draw().

const BACKDROP := Color(0.05, 0.06, 0.1, 0.8)
const CURSE_COLOR := Color(1.0, 0.36, 0.45)
const CURSE_BACKDROP := Color(0.25, 0.04, 0.1, 0.85)
const BLESSING_COLOR := Color(1.0, 0.84, 0.35)
const BLESSING_BACKDROP := Color(0.22, 0.17, 0.03, 0.85)
const ITEM_COLOR := Color(0.55, 0.82, 1.0)
const LIFE_COLOR := Color(1.0, 0.3, 0.45)

const CURSE_ICONS := {
	Player.CurseType.SPEED: preload("res://game/powerup/icons/curse_speed.svg"),
	Player.CurseType.INVERT: preload("res://game/powerup/icons/curse_invert.svg"),
	Player.CurseType.BOMBS: preload("res://game/powerup/icons/curse_bombs.svg"),
	Player.CurseType.BLIND: preload("res://game/powerup/icons/curse_blind.svg"),
	Player.CurseType.EMP: preload("res://game/powerup/icons/curse_emp.svg"),
	Player.CurseType.SLUGGISH: preload("res://game/powerup/icons/curse_sluggish.svg"),
	Player.CurseType.SLIPPERY: preload("res://game/powerup/icons/curse_slippery.svg"),
	Player.CurseType.AUTORUN: preload("res://game/powerup/icons/curse_autorun.svg"),
	Player.CurseType.SLOW_RELOAD: preload("res://game/powerup/icons/curse_slow_reload.svg"),
	Player.CurseType.LEAKY: preload("res://game/powerup/icons/curse_leaky.svg"),
	Player.CurseType.PARANOIA: preload("res://game/powerup/icons/curse_paranoia.svg"),
}


## Rounded, slightly see-through panel with a thin border in `accent`.
static func panel(canvas: CanvasItem, rect: Rect2, accent: Color, radius: float = 8.0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = BACKDROP
	box.border_color = Color(accent, 0.6)
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(radius))
	box.anti_aliasing = true
	canvas.draw_style_box(box, rect)


## Width of a row of `count` bomb icons.
static func bombs_width(count: int, radius: float, spacing: float) -> float:
	return maxf(count - 1, 0) * spacing + radius * 2.0


## A row of bomb icons, starting at the left icon's center. Ready bombs are
## solid; reloading ones fill up like a pie chart (reloads = progress 0..1,
## soonest first), and sit on the right.
static func bombs(canvas: CanvasItem, first: Vector2, count: int, reloads: Array[float],
		color: Color, radius: float, spacing: float) -> void:
	var ready := count - reloads.size()
	for i in count:
		var center := first + Vector2(i * spacing, 0)
		if i < ready:
			bomb_icon(canvas, center, radius, color)
		else:
			var progress := reloads[i - ready]
			canvas.draw_circle(center, radius, Color(0, 0, 0, 0.55))
			pie(canvas, center, radius - 1.0, progress, Color(color, 0.6))
			canvas.draw_arc(center, radius, 0.0, TAU, 20, Color(color, 0.5), 1.0, true)


## A tiny round bomb with a highlight and a fuse.
static func bomb_icon(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_line(center + Vector2(radius * 0.45, -radius * 0.75),
		center + Vector2(radius * 0.95, -radius * 1.2), color.lightened(0.5), maxf(radius * 0.3, 1.0), true)
	canvas.draw_circle(center, radius, color)
	canvas.draw_arc(center, radius, 0.0, TAU, 20, color.darkened(0.55), 1.2, true)
	canvas.draw_circle(center + Vector2(-radius, -radius) * 0.35, radius * 0.28, Color(1, 1, 1, 0.6))


## Filled pie slice from 12 o'clock, clockwise, covering `fraction` of a circle.
static func pie(canvas: CanvasItem, center: Vector2, radius: float, fraction: float, color: Color) -> void:
	if fraction <= 0.0:
		return
	var points := PackedVector2Array([center])
	var steps := maxi(3, ceili(24 * fraction))
	for i in steps + 1:
		var angle := -PI / 2 + TAU * fraction * i / steps
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	canvas.draw_colored_polygon(points, color)


## Round badge with the curse's icon and a ring showing how much is left.
static func curse_badge(canvas: CanvasItem, center: Vector2, radius: float, curse: int,
		fraction_left: float) -> void:
	canvas.draw_circle(center, radius, CURSE_BACKDROP)
	var icon: Texture2D = CURSE_ICONS.get(curse)
	if icon:
		var size := Vector2.ONE * radius * 1.7
		canvas.draw_texture_rect(icon, Rect2(center - size * 0.5, size), false)
	canvas.draw_arc(center, radius, 0.0, TAU, 32, Color(CURSE_COLOR, 0.25), 2.5, true)
	canvas.draw_arc(center, radius, -PI / 2, -PI / 2 + TAU * fraction_left, 32, CURSE_COLOR, 2.5, true)


## Round golden badge with the blessing's icon and a ring showing how much
## is left.
static func blessing_badge(canvas: CanvasItem, center: Vector2, radius: float, blessing: int,
		fraction_left: float) -> void:
	canvas.draw_circle(center, radius, BLESSING_BACKDROP)
	var icon: Texture2D = Powerup.INFO[Powerup.type_for_blessing(blessing)]["icon"]
	var size := Vector2.ONE * radius * 1.7
	canvas.draw_texture_rect(icon, Rect2(center - size * 0.5, size), false)
	canvas.draw_arc(center, radius, 0.0, TAU, 32, Color(BLESSING_COLOR, 0.25), 2.5, true)
	canvas.draw_arc(center, radius, -PI / 2, -PI / 2 + TAU * fraction_left, 32, BLESSING_COLOR, 2.5, true)


## Round steel-blue badge with the held item's icon (Player.ItemType) - a
## ring round it while it's being used (aimed, burning, placed...).
static func item_badge(canvas: CanvasItem, center: Vector2, radius: float, item: int, busy := false, uses := 1) -> void:
	canvas.draw_circle(center, radius, Color(0.06, 0.12, 0.22, 0.9))
	var icon: Texture2D = Powerup.INFO[Powerup.type_for_item(item)]["icon"]
	var size := Vector2.ONE * radius * 1.7
	canvas.draw_texture_rect(icon, Rect2(center - size * 0.5, size), false)
	canvas.draw_arc(center, radius, 0.0, TAU, 32, ITEM_COLOR if not busy else Color.WHITE, 2.5 if not busy else 3.5, true)
	if uses > 1:  # uses left, at its bottom right
		var font := ThemeDB.fallback_font
		var font_size := maxi(int(radius * 1.1), 8)
		var at := center + Vector2(radius * 0.55, radius * 1.15)
		canvas.draw_string_outline(font, at, str(uses), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0, 0.9))
		canvas.draw_string(font, at, str(uses), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ITEM_COLOR)


## A player's items: the one held (see item_badge) at `center`, the ones
## waiting their turn smaller, in a row after it.
static func item_badges(canvas: CanvasItem, center: Vector2, radius: float, items: ItemUser) -> void:
	item_badge(canvas, center, radius, items.held, items.is_busy(), items.uses_left)
	var small := radius * 0.7
	var x := center.x + radius + small + 3.0
	for entry: Array in items.waiting:
		item_badge(canvas, Vector2(x, center.y), small, entry[0])
		x += small * 2.0 + 3.0


## Rounded progress bar; `fraction` of it is filled from the left.
## A heart (lives - see Player.lives).
static func heart(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		# The classic heart curve, scaled to `radius`.
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		points.append(center + Vector2(x, y) * radius / 16.0)
	canvas.draw_colored_polygon(points, color)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, color.darkened(0.6), 1.5, true)


## Lives left as a heart and a number ("x3") - nothing with the classic
## one life and none to come.
static func lives(canvas: CanvasItem, center: Vector2, radius: float, lives_left: int, font: Font) -> float:
	if lives_left <= 1 and GameSettings.starting_lives <= 1:
		return 0.0
	heart(canvas, center, radius, LIFE_COLOR)
	var text := "%d" % lives_left
	canvas.draw_string(font, center + Vector2(radius + 2.0, radius * 0.6), text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, int(radius * 2.0), Color.WHITE)
	return radius * 2.0 + 4.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(radius * 2.0)).x


static func bar(canvas: CanvasItem, rect: Rect2, fraction: float, color: Color) -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = BACKDROP
	back.set_corner_radius_all(int(rect.size.y))
	back.anti_aliasing = true
	canvas.draw_style_box(back, rect.grow(1.0))
	if fraction <= 0.0:
		return
	var fill := back.duplicate() as StyleBoxFlat
	fill.bg_color = color
	canvas.draw_style_box(fill, Rect2(rect.position, Vector2(maxf(rect.size.x * fraction, rect.size.y), rect.size.y)))
