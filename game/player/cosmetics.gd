class_name Cosmetics
## What a player wears: one item in each slot (an "outfit" - a Dictionary of
## slot name -> item id, see SLOTS). The body's shape is a slot too.
##
## Players pick their own items for their characters (see Characters and
## the Characters screen); blessings put on items of their own (see
## BLESSING_ITEMS) - a ghost's body, a drill in hand, a bomb helmet - which
## take the slot over while they last: the player's own item there comes
## back after (see wearing). Items only blessings give are marked "power"
## and can't be picked.
##
## Everything here draws with the body's radius `r` around (0, 0) - see
## draw_item and shape_points.

## The slots, in the order they're drawn over the body (the body itself is
## SHAPE; items marked "behind" are drawn under it).
const SLOTS: Array[String] = ["shape", "body", "eyes", "hat", "hand"]
const SLOT_NAMES := { "shape": "Shape", "hat": "Hat", "eyes": "Eyes", "body": "Body", "hand": "Hand" }
## The slots as menus list them: top to bottom down the character.
const MENU_ORDER: Array[String] = ["shape", "hat", "eyes", "body", "hand"]
const NONE := "none"

## Every item: its name, and flags - "power": only blessings give it;
## "behind": drawn under the body; "replaces_eyes": instead of the eyes.
const ITEMS := {
	"shape": {
		"star": { "name": "Star" }, "triangle": { "name": "Triangle" }, "hexagon": { "name": "Hexagon" },
		"circle": { "name": "Circle" }, "diamond": { "name": "Diamond" }, "square": { "name": "Square" },
		"pentagon": { "name": "Pentagon" }, "cross": { "name": "Cross" },
		"chomper": { "name": "Chomper", "power": true },
		"ghost": { "name": "Ghost", "power": true },
	},
	"hat": {
		"none": { "name": "None" }, "top_hat": { "name": "Top hat" }, "cap": { "name": "Cap" },
		"crown": { "name": "Crown" }, "beanie": { "name": "Beanie" }, "party_hat": { "name": "Party hat" },
		"cowboy_hat": { "name": "Cowboy hat" }, "halo": { "name": "Halo" }, "head_flower": { "name": "Flower" },
		"bomb_helmet": { "name": "Bomb helmet", "power": true },
		"superbomb": { "name": "Superbomb", "power": true },
	},
	"eyes": {
		"none": { "name": "None" }, "shades": { "name": "Shades" }, "round_glasses": { "name": "Round glasses" },
		"eye_patch": { "name": "Eye patch" }, "monocle": { "name": "Monocle" },
		"star_glasses": { "name": "Star glasses" }, "goggles": { "name": "Goggles" },
		"ghost_face": { "name": "Ghost face", "power": true, "replaces_eyes": true },
		"bomb_visor": { "name": "Visor", "power": true },
	},
	"body": {
		"none": { "name": "None" }, "bow_tie": { "name": "Bow tie" }, "scarf": { "name": "Scarf" },
		"cape": { "name": "Cape", "behind": true }, "medal": { "name": "Medal" }, "pearls": { "name": "Pearls" },
		"bomb_suit": { "name": "Bomb suit", "power": true },
	},
	"hand": {
		"none": { "name": "None" }, "balloon": { "name": "Balloon" }, "lollipop": { "name": "Lollipop" },
		"hand_flower": { "name": "Flower" }, "flag": { "name": "Flag" }, "wand": { "name": "Wand" },
		"drill": { "name": "Drill", "power": true },
		"magnet": { "name": "Magnet", "power": true },
		"pliers": { "name": "Pliers", "power": true },
	},
}

## The items each blessing puts on (see wearing).
const BLESSING_ITEMS := {
	# A chomper is nothing but a horned, toothy beast: everything else comes off.
	Player.BlessingType.CHOMP: { "shape": "chomper", "hat": NONE, "eyes": NONE, "body": NONE, "hand": NONE },
	Player.BlessingType.GHOST: { "shape": "ghost", "eyes": "ghost_face" },
	Player.BlessingType.PIERCE: { "hand": "drill" },
	Player.BlessingType.MAGNET: { "hand": "magnet" },
	Player.BlessingType.SAPPER: { "hat": "bomb_helmet", "eyes": "bomb_visor", "body": "bomb_suit", "hand": "pliers" },
	Player.BlessingType.SUPERBOMB: { "hat": "superbomb" },
}

## Chomper: jaw snaps per second; its mouth's width and height wide open,
## and how far it shuts (all of the body's radius); its horns' length past
## the body and their width (radians); its mouth and teeth.
const CHOMP_RATE := 3.5
const CHOMP_MOUTH_WIDTH := 1.15
const CHOMP_MOUTH_HEIGHT := 0.6
const CHOMP_SHUT := 0.2
const CHOMP_HORN := 0.45
const CHOMP_HORN_WIDTH := 0.32
const CHOMP_MOUTH_COLOR := Color(0.14, 0.03, 0.06)
const CHOMP_TOOTH_COLOR := Color(1.0, 0.98, 0.92)
const DARK := Color(0.08, 0.08, 0.12)
const GOLD := Color(1.0, 0.8, 0.2)
const MAGNET_RED := Color(0.9, 0.15, 0.2)
const STEEL := Color(0.85, 0.88, 0.95)
const SUIT_COLOR := Color(0.42, 0.5, 0.3)
const VISOR_COLOR := Color(0.55, 0.8, 0.95, 0.45)
const PLIERS_COLOR := Color(0.9, 0.25, 0.2)
const DRILL_COLOR := Color(0.8, 0.83, 0.9)


## A plain outfit: a circle, nothing on.
static func default_outfit() -> Dictionary:
	return { "shape": "circle", "hat": NONE, "eyes": NONE, "body": NONE, "hand": NONE }


## `outfit` with every slot filled, and only with items players can pick -
## anything else (missing, unknown, a power item) becomes the default.
## For outfits read from a file or sent by another machine.
static func clean(outfit: Variant) -> Dictionary:
	var result := default_outfit()
	if not outfit is Dictionary:
		return result
	for slot in SLOTS:
		var item: Variant = (outfit as Dictionary).get(slot)
		if item is String and choices(slot).has(item):
			result[slot] = item
	return result


## The items players can pick for a slot, in order.
static func choices(slot: String) -> Array[String]:
	var result: Array[String] = []
	var items: Dictionary = ITEMS[slot]
	for item: String in items:
		if not items[item].get("power", false):
			result.append(item)
	return result


static func item_name(slot: String, item: String) -> String:
	return ITEMS[slot].get(item, {}).get("name", item.capitalize())


static func _flag(slot: String, item: String, flag: String) -> bool:
	return ITEMS[slot].get(item, {}).get(flag, false)


## What the player actually wears: their `outfit`, with the items of their
## `blessings` (oldest first - the newest wins a slot two of them want) in
## the slots those take.
static func wearing(outfit: Dictionary, blessings: Array) -> Dictionary:
	var result := outfit.duplicate()
	for blessing: int in blessings:
		result.merge(BLESSING_ITEMS.get(blessing, {}), true)
	return result


# =============================================================================
# THE BODY
# =============================================================================

## The body's outline for a shape item, radius `r`: one of the player
## shapes (PlayerShapes) - or a chomper's round body with two stubby horns
## (its face: draw_chomper_face), or a ghost with its hem rippling.
static func shape_points(shape: String, r: float, look: Vector2, time: float) -> PackedVector2Array:
	match shape:
		"chomper":
			var points := PackedVector2Array()
			var steps := 72
			for i in steps:
				var angle := TAU * i / steps - PI
				var reach := 1.0
				for horn: float in [-PI * 0.7, -PI * 0.3]:  # (up and to each side)
					reach += CHOMP_HORN * maxf(1.0 - absf(angle - horn) / CHOMP_HORN_WIDTH, 0.0)
				points.append(Vector2.RIGHT.rotated(angle) * r * reach)
			return points
		"ghost":
			# A rounded dome on top, straight sides, a soft wave rolling along the hem.
			var points := PackedVector2Array()
			var top := -r * 0.15
			for i in 17:
				points.append(Vector2(0, top) + Vector2.RIGHT.rotated(PI + PI * i / 16.0) * r * 0.85)
			var steps := 24
			for i in steps + 1:
				var f := float(i) / steps
				points.append(Vector2(r * 0.85 - 1.7 * r * f, r * 0.85 + sin(f * 3.0 * TAU + time * 5.0) * r * 0.12))
			return points
	return PlayerShapes.by_name(shape, r)


## True for the plain player shapes (they get a highlight; a chomper or a
## ghost doesn't).
static func is_plain_shape(shape: String) -> bool:
	return shape in PlayerShapes.NAMES


## Where the eyes sit on a shape (the point between them), looking `look`:
## a chomper's high up, over its mouth.
static func eyes_center(shape: String, r: float, look: Vector2) -> Vector2:
	if shape == "chomper":
		return Vector2(look.x * r * 0.18, -r * 0.32 + look.y * r * 0.06)
	return Vector2(0, r * 0.05)


## A chomper's face on `canvas` (ctx: see draw_item): a wide mouth under its
## eyes, turned a little the way it looks, its jaw snapping open and shut
## (CHOMP_RATE) over a row of teeth above and below - and angry brows.
static func draw_chomper_face(canvas: CanvasItem, ctx: Dictionary) -> void:
	var r: float = ctx["r"]
	var look: Vector2 = ctx["look"]
	var time: float = ctx["time"]
	var outline: Color = (ctx["color"] as Color).darkened(0.6)
	var center := Vector2(look.x * r * 0.22, r * 0.3 + look.y * r * 0.08)
	var width := r * CHOMP_MOUTH_WIDTH
	var open := lerpf(CHOMP_SHUT, 1.0, absf(sin(time * PI * CHOMP_RATE)))
	var height := r * CHOMP_MOUTH_HEIGHT * open
	# Its edges: a flatter top lip, a deeper jaw.
	var top := func(x: float) -> float: return center.y - height * 0.3 * _arch(x - center.x, width)
	var bottom := func(x: float) -> float: return center.y + height * 0.7 * _arch(x - center.x, width)
	var mouth := PackedVector2Array()
	var steps := 16
	for i in steps + 1:
		var x := center.x - width * 0.5 + width * i / steps
		mouth.append(Vector2(x, top.call(x)))
	for i in range(steps, -1, -1):
		var x := center.x - width * 0.5 + width * i / steps
		mouth.append(Vector2(x, bottom.call(x)))
	canvas.draw_colored_polygon(mouth, CHOMP_MOUTH_COLOR)
	var tooth := minf(r * 0.17, height * 0.42)
	var half := width / 14.0
	for i in 5:  # (above, pointing down)
		var x := center.x + width * (i - 2) * 0.17
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - half, top.call(x - half)),
			Vector2(x + half, top.call(x + half)), Vector2(x, top.call(x) + tooth)]), CHOMP_TOOTH_COLOR)
	for i in 4:  # (below, between them, pointing up)
		var x := center.x + width * (i - 1.5) * 0.17
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - half, bottom.call(x - half)),
			Vector2(x + half, bottom.call(x + half)), Vector2(x, bottom.call(x) - tooth)]), CHOMP_TOOTH_COLOR)
	mouth.append(mouth[0])
	canvas.draw_polyline(mouth, outline, maxf(1.0, r * 0.07), true)
	var eyes: Vector2 = ctx["eyes"]
	var spacing: float = ctx["eye_spacing"]
	var eye := r * 0.17
	for side: float in [-1.0, 1.0]:
		var at := eyes + Vector2(side * spacing, 0)
		canvas.draw_line(at + Vector2(-side * eye * 0.7, -eye * 1.05), at + Vector2(side * eye * 1.1, -eye * 1.75),
			outline, maxf(1.5, r * 0.11), true)


## How far a mouth `width` across opens at `x` from its middle: 1 there,
## 0 at its corners.
static func _arch(x: float, width: float) -> float:
	return sqrt(maxf(1.0 - pow(2.0 * x / width, 2.0), 0.0))


## True if the item draws instead of the eyes (a ghost's face).
static func replaces_eyes(outfit: Dictionary) -> bool:
	return _flag("eyes", outfit.get("eyes", NONE), "replaces_eyes")


## True if the item is drawn under the body (a cape).
static func is_behind(slot: String, item: String) -> bool:
	return _flag(slot, item, "behind")


# =============================================================================
# DRAWING THE ITEMS
# =============================================================================

## Draws an item onto `canvas`. ctx: { "r": body radius, "color": the
## player's color, "look": unit vector they face, "time": seconds (for
## anything that moves), "eyes": the point between the eyes, "eye_spacing":
## from there to each eye }.
static func draw_item(canvas: CanvasItem, slot: String, item: String, ctx: Dictionary) -> void:
	if item == NONE or item == "":
		return
	var r: float = ctx["r"]
	var look: Vector2 = ctx["look"]
	var time: float = ctx["time"]
	var hat_y := -r * 0.7
	match item:
		# --- Hats -------------------------------------------------------------
		"top_hat":
			var black := Color(0.12, 0.12, 0.16)
			canvas.draw_rect(Rect2(-r * 0.42, hat_y - r * 0.85, r * 0.84, r * 0.85), black)
			canvas.draw_rect(Rect2(-r * 0.42, hat_y - r * 0.3, r * 0.84, r * 0.16), Color(0.75, 0.15, 0.2))
			canvas.draw_line(Vector2(-r * 0.75, hat_y), Vector2(r * 0.75, hat_y), black, r * 0.16, true)
		"cap":
			var cap := Color(0.2, 0.4, 0.9)
			var side := 1.0 if look.x >= 0.0 else -1.0
			_dome(canvas, Vector2(0, hat_y + r * 0.1), r * 0.6, cap)
			canvas.draw_line(Vector2(0, hat_y + r * 0.08), Vector2(side * r * 1.0, hat_y + r * 0.14), cap.darkened(0.3), r * 0.14, true)
			canvas.draw_circle(Vector2(0, hat_y - r * 0.5), r * 0.08, cap.lightened(0.4))
		"crown":
			var base := hat_y + r * 0.05
			var points := PackedVector2Array([Vector2(-r * 0.5, base), Vector2(-r * 0.55, base - r * 0.55),
				Vector2(-r * 0.27, base - r * 0.3), Vector2(0, base - r * 0.65), Vector2(r * 0.27, base - r * 0.3),
				Vector2(r * 0.55, base - r * 0.55), Vector2(r * 0.5, base)])
			canvas.draw_colored_polygon(points, GOLD)
			canvas.draw_polyline(_closed(points), GOLD.darkened(0.45), 1.5, true)
			for x in [-0.27, 0.0, 0.27]:
				canvas.draw_circle(Vector2(r * x, base - r * 0.12), r * 0.07, Color(0.85, 0.15, 0.3))
		"beanie":
			var wool := Color(0.85, 0.3, 0.35)
			_dome(canvas, Vector2(0, hat_y + r * 0.15), r * 0.62, wool)
			canvas.draw_line(Vector2(-r * 0.64, hat_y + r * 0.1), Vector2(r * 0.64, hat_y + r * 0.1), wool.lightened(0.5), r * 0.2, true)
			canvas.draw_circle(Vector2(0, hat_y - r * 0.5), r * 0.16, Color(0.95, 0.95, 0.95))
		"party_hat":
			var points := PackedVector2Array([Vector2(-r * 0.38, hat_y + r * 0.05), Vector2(0, hat_y - r * 0.95),
				Vector2(r * 0.38, hat_y + r * 0.05)])
			canvas.draw_colored_polygon(points, Color(0.3, 0.75, 1.0))
			for t in [0.3, 0.6]:
				var y: float = lerpf(hat_y + r * 0.05, hat_y - r * 0.95, t)
				var half: float = r * 0.38 * (1.0 - t)
				canvas.draw_line(Vector2(-half, y), Vector2(half, y), Color(1.0, 0.85, 0.2), 2.0, true)
			canvas.draw_circle(Vector2(0, hat_y - r * 0.95), r * 0.12, Color(1.0, 0.4, 0.6))
		"cowboy_hat":
			var leather := Color(0.6, 0.38, 0.18)
			canvas.draw_rect(Rect2(-r * 0.38, hat_y - r * 0.55, r * 0.76, r * 0.55), leather)
			canvas.draw_rect(Rect2(-r * 0.38, hat_y - r * 0.2, r * 0.76, r * 0.1), leather.darkened(0.4))
			var brim := PackedVector2Array([Vector2(-r * 0.95, hat_y - r * 0.2), Vector2(-r * 0.6, hat_y + r * 0.06),
				Vector2(r * 0.6, hat_y + r * 0.06), Vector2(r * 0.95, hat_y - r * 0.2), Vector2(r * 0.6, hat_y - r * 0.02),
				Vector2(-r * 0.6, hat_y - r * 0.02)])
			canvas.draw_colored_polygon(brim, leather.darkened(0.15))
		"halo":
			var y := hat_y - r * 0.45 + sin(time * 2.0) * 1.5
			canvas.draw_set_transform(Vector2(0, y), 0.0, Vector2(1.0, 0.35))
			canvas.draw_arc(Vector2.ZERO, r * 0.5, 0.0, TAU, 24, Color(1.0, 0.92, 0.45, 0.9), 3.0, true)
			canvas.draw_set_transform(Vector2.ZERO)
		"head_flower":
			_flower(canvas, Vector2(r * 0.4, hat_y + r * 0.05), r * 0.22, Color(1.0, 0.55, 0.75))
		"bomb_helmet":
			canvas.draw_arc(Vector2(0, -r * 0.1), r * 0.62, PI * 0.95, PI * 2.05, 18, SUIT_COLOR, r * 0.28, true)
		"superbomb":
			# A big bomb held up overhead, glowing violet, its fuse fizzing -
			# and little bolts of lightning arcing round the player.
			var glow := Color(0.85, 0.3, 1.0)
			var at := Vector2(0, -r * 1.15 + sin(time * 4.0))
			var pulse := 0.5 + 0.5 * sin(time * 8.0)
			canvas.draw_circle(at, 10.0 + 2.0 * pulse, Color(glow, 0.25))
			HudDrawing.bomb_icon(canvas, at, 7.5, Color(0.3, 0.12, 0.4))
			canvas.draw_circle(at + Vector2(7.0, -9.0), 2.0 + 1.5 * absf(sin(time * 29.0)), Color(1.0, 0.85, 1.0))
			for i in 3:
				var phase := fposmod(time * 2.5 + i * 0.37, 1.0)
				if phase > 0.35:
					continue
				var outward := Vector2.RIGHT.rotated(floorf(time * 2.5 + i * 0.37) * 2.39 + i * 2.1)
				var from := outward * (r + 2.0)
				var bolt_side := outward.orthogonal()
				canvas.draw_polyline(PackedVector2Array([from, from + outward * 4.0 + bolt_side * 3.0,
					from + outward * 7.0 - bolt_side * 3.0, from + outward * 11.0]),
					Color(1.0, 0.85, 1.0, 1.0 - phase / 0.35), 1.5, true)
		# --- Eyes -------------------------------------------------------------
		"shades":
			_each_eye(ctx, func(eye: Vector2, size: float) -> void:
				canvas.draw_rect(Rect2(eye - Vector2(size * 1.3, size * 0.8), Vector2(size * 2.6, size * 1.6)), DARK))
			_bridge(canvas, ctx, DARK, 2.0)
		"round_glasses":
			_each_eye(ctx, func(eye: Vector2, size: float) -> void:
				canvas.draw_arc(eye, size * 1.35, 0.0, TAU, 16, Color(0.3, 0.2, 0.1), 1.8, true))
			_bridge(canvas, ctx, Color(0.3, 0.2, 0.1), 1.5)
		"eye_patch":
			var eyes: Vector2 = ctx["eyes"]
			var spacing: float = ctx["eye_spacing"]
			canvas.draw_line(eyes + Vector2(-r * 0.75, -r * 0.35), eyes + Vector2(r * 0.75, r * 0.15), DARK, 1.5, true)
			canvas.draw_circle(eyes + Vector2(spacing, 0), r * 0.22, DARK)
		"monocle":
			var eye: Vector2 = ctx["eyes"] + Vector2(ctx["eye_spacing"], 0)
			canvas.draw_arc(eye, r * 0.26, 0.0, TAU, 16, GOLD, 1.8, true)
			canvas.draw_polyline(PackedVector2Array([eye + Vector2(r * 0.2, r * 0.18), eye + Vector2(r * 0.3, r * 0.5),
				eye + Vector2(r * 0.15, r * 0.8)]), GOLD, 1.0, true)
		"star_glasses":
			_each_eye(ctx, func(eye: Vector2, size: float) -> void:
				var star := PlayerShapes.star(size * 1.7)
				for i in star.size():
					star[i] += eye
				canvas.draw_polyline(_closed(star), Color(1.0, 0.4, 0.7), 2.0, true))
			_bridge(canvas, ctx, Color(1.0, 0.4, 0.7), 1.5)
		"goggles":
			var eyes: Vector2 = ctx["eyes"]
			canvas.draw_line(eyes + Vector2(-r * 0.95, 0), eyes + Vector2(r * 0.95, 0), Color(0.35, 0.25, 0.2), r * 0.16, true)
			_each_eye(ctx, func(eye: Vector2, size: float) -> void:
				canvas.draw_circle(eye, size * 1.45, Color(0.55, 0.5, 0.45))
				canvas.draw_circle(eye, size * 1.1, Color(0.6, 0.85, 1.0, 0.6)))
		"ghost_face":
			# Big dark hollow eyes, glancing the way it looks, and a little "o"
			# of a mouth slowly opening and closing - a moan.
			var hollow := Color(0.15, 0.17, 0.25, 0.9)
			var glance := look * r * 0.06
			for side in [-1, 1]:
				canvas.draw_set_transform(Vector2(side * r * 0.27, -r * 0.12) + glance, 0.0, Vector2(1.0, 1.25))
				canvas.draw_circle(Vector2.ZERO, r * 0.17, hollow)
			canvas.draw_set_transform(Vector2(0, r * 0.32) + glance, 0.0, Vector2(1.0, 1.0 + 0.35 * sin(time * 1.6)))
			canvas.draw_circle(Vector2.ZERO, r * 0.1, hollow)
			canvas.draw_set_transform(Vector2.ZERO)
		"bomb_visor":
			canvas.draw_rect(Rect2(-r * 0.55, -r * 0.2, r * 1.1, r * 0.42), VISOR_COLOR)
			canvas.draw_rect(Rect2(-r * 0.55, -r * 0.2, r * 1.1, r * 0.42), SUIT_COLOR.darkened(0.4), false, 1.5)
		# --- Body -------------------------------------------------------------
		"bow_tie":
			var at := Vector2(0, r * 0.5)
			var red := Color(0.85, 0.15, 0.25)
			canvas.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-r * 0.32, -r * 0.18), at + Vector2(-r * 0.32, r * 0.18)]), red)
			canvas.draw_colored_polygon(PackedVector2Array([at, at + Vector2(r * 0.32, -r * 0.18), at + Vector2(r * 0.32, r * 0.18)]), red)
			canvas.draw_circle(at, r * 0.08, red.darkened(0.3))
		"scarf":
			var wool := Color(0.95, 0.75, 0.2)
			canvas.draw_line(Vector2(-r * 0.7, r * 0.35), Vector2(r * 0.7, r * 0.35), wool, r * 0.22, true)
			var sway := sin(time * 3.0) * 2.0
			canvas.draw_line(Vector2(r * 0.35, r * 0.35), Vector2(r * 0.45 + sway, r * 0.95), wool, r * 0.18, true)
			for x in [-0.4, 0.0, 0.4]:
				canvas.draw_line(Vector2(r * x, r * 0.26), Vector2(r * x, r * 0.44), wool.darkened(0.3), 1.5, true)
		"cape":
			var flutter := sin(time * 4.0) * r * 0.12
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(-r * 0.6, -r * 0.1), Vector2(r * 0.6, -r * 0.1),
				Vector2(r * 1.0 + flutter, r * 1.1), Vector2(0, r * 1.2 - flutter * 0.5), Vector2(-r * 1.0 + flutter, r * 1.1)]),
				Color(0.75, 0.1, 0.2))
		"medal":
			canvas.draw_line(Vector2(-r * 0.25, r * 0.05), Vector2(0, r * 0.45), Color(0.2, 0.4, 0.9), 3.0, true)
			canvas.draw_line(Vector2(r * 0.25, r * 0.05), Vector2(0, r * 0.45), Color(0.9, 0.2, 0.25), 3.0, true)
			canvas.draw_circle(Vector2(0, r * 0.55), r * 0.16, GOLD)
			canvas.draw_circle(Vector2(0, r * 0.55), r * 0.08, GOLD.lightened(0.4))
		"pearls":
			for i in 9:
				var angle := PI * (0.15 + 0.7 * i / 8.0)
				canvas.draw_circle(Vector2(cos(angle) * r * 0.55, r * 0.05 + sin(angle) * r * 0.45), r * 0.07, Color(0.97, 0.95, 0.9))
		"bomb_suit":
			for y in [0.25, 0.55]:
				canvas.draw_line(Vector2(-r * 0.7, r * y), Vector2(r * 0.7, r * y), Color(SUIT_COLOR, 0.85), r * 0.22, true)
				for x in [-0.4, 0.0, 0.4]:
					canvas.draw_circle(Vector2(r * x, r * y), 1.2, SUIT_COLOR.darkened(0.4))
		# --- In hand ----------------------------------------------------------
		"balloon":
			var hand := _hand(r, look)
			var balloon := hand + Vector2(r * 0.3 + sin(time * 1.8) * 2.0, -r * 1.9)
			canvas.draw_polyline(PackedVector2Array([hand, hand.lerp(balloon, 0.5) + Vector2(3, 0), balloon + Vector2(0, r * 0.45)]),
				Color(0.9, 0.9, 0.9, 0.8), 1.0, true)
			canvas.draw_set_transform(balloon, 0.0, Vector2(1.0, 1.2))
			canvas.draw_circle(Vector2.ZERO, r * 0.4, Color(1.0, 0.3, 0.35))
			canvas.draw_circle(Vector2(-r * 0.13, -r * 0.13), r * 0.1, Color(1, 1, 1, 0.5))
			canvas.draw_set_transform(Vector2.ZERO)
		"lollipop":
			var hand := _hand(r, look)
			var candy := hand + Vector2(0, -r * 0.7)
			canvas.draw_line(hand, candy, Color(0.95, 0.95, 0.95), 2.0, true)
			canvas.draw_circle(candy, r * 0.3, Color(1.0, 0.45, 0.7))
			canvas.draw_arc(candy, r * 0.18, time, time + PI * 1.5, 10, Color.WHITE, 2.0, true)
		"hand_flower":
			var hand := _hand(r, look)
			canvas.draw_line(hand, hand + Vector2(0, -r * 0.7), Color(0.3, 0.7, 0.3), 2.0, true)
			_flower(canvas, hand + Vector2(0, -r * 0.75), r * 0.2, Color(1.0, 0.85, 0.2))
		"flag":
			var hand := _hand(r, look)
			var top := hand + Vector2(0, -r * 1.3)
			canvas.draw_line(hand + Vector2(0, r * 0.2), top, Color(0.6, 0.45, 0.3), 2.0, true)
			var wave := sin(time * 6.0) * 2.0
			canvas.draw_colored_polygon(PackedVector2Array([top, top + Vector2(r * 0.8, r * 0.2 + wave),
				top + Vector2(0, r * 0.45)]), Color(0.2, 0.85, 0.5))
		"wand":
			var hand := _hand(r, look)
			var tip := hand + Vector2(r * 0.35, -r * 0.75)
			canvas.draw_line(hand, tip, Color(0.15, 0.1, 0.2), 2.5, true)
			var star := PlayerShapes.star(r * (0.25 + 0.05 * sin(time * 8.0)))
			for i in star.size():
				star[i] += tip
			canvas.draw_colored_polygon(star, GOLD)
		"drill":
			# Held out front, the way they face - its spiral turning, a hot
			# glow at the tip.
			var side := look.orthogonal()
			var base := Vector2(0, r * 0.3) + look * (r * 0.75)
			var half := r * 0.32
			var tip := base + look * r * 0.9
			canvas.draw_line(base - look * 5.0, base, Color(0.3, 0.3, 0.35), 7.0, true)
			canvas.draw_colored_polygon(PackedVector2Array([base + side * half, tip, base - side * half]), DRILL_COLOR)
			canvas.draw_polyline(PackedVector2Array([base + side * half, tip, base - side * half, base + side * half]),
				DRILL_COLOR.darkened(0.5), 1.5, true)
			for i in 4:
				var t := fposmod(i / 4.0 + time * 3.0, 1.0)
				var at := base.lerp(tip, t)
				var width := half * (1.0 - t)
				canvas.draw_line(at + side * width, at - side * width + look * 3.0, DRILL_COLOR.darkened(0.45), 1.5, true)
			canvas.draw_circle(tip, 2.5 + sin(time * 30.0), Color(1.0, 0.7, 0.3, 0.8))
		"magnet":
			# A horseshoe magnet held out in front, its open end forward.
			var at := look * (r + 4.0) - look * 2.0
			var side := look.orthogonal() * 6.0
			canvas.draw_arc(at, 6.0, look.angle() + PI * 0.5, look.angle() + PI * 1.5, 12, MAGNET_RED, 4.0, true)
			for f in [-1.0, 1.0]:
				var start: Vector2 = at + side * f
				canvas.draw_line(start, start + look * 4.0, MAGNET_RED, 4.0, true)
				canvas.draw_line(start + look * 4.0, start + look * 7.0, STEEL, 4.0, true)
		"pliers":
			# Held out to the side they face, snipping.
			var hand := look * (r + 2.0) + look.orthogonal() * r * 0.35
			var snip := 0.25 + 0.2 * absf(sin(time * 6.0))
			for f in [-1.0, 1.0]:
				canvas.draw_line(hand, hand + look.rotated(snip * f) * 7.0, Color(0.75, 0.78, 0.85), 2.5, true)
				canvas.draw_line(hand, hand - look.rotated(-snip * f * 1.4) * 8.0, PLIERS_COLOR, 3.0, true)
			canvas.draw_circle(hand, 1.6, Color(0.5, 0.5, 0.55))


## Where a held item is held: out to the side, a little ahead the way they
## face. (Drawn for a player facing right: the PlayerSprite mirrors held
## items when they face left.)
static func _hand(r: float, look: Vector2) -> Vector2:
	return Vector2(r * 0.95, r * 0.35) + look * r * 0.15


## Calls `draw(eye, size)` for each eye (size: an eye's radius).
static func _each_eye(ctx: Dictionary, draw: Callable) -> void:
	var r: float = ctx["r"]
	for side in [-1, 1]:
		draw.call((ctx["eyes"] as Vector2) + Vector2(side * (ctx["eye_spacing"] as float), 0), r * 0.17)


## The bit of a pair of glasses between the eyes.
static func _bridge(canvas: CanvasItem, ctx: Dictionary, color: Color, width: float) -> void:
	var eyes: Vector2 = ctx["eyes"]
	var gap: float = (ctx["eye_spacing"] as float) * 0.4
	canvas.draw_line(eyes - Vector2(gap, 0), eyes + Vector2(gap, 0), color, width, true)


## The top half of a circle (a cap or a beanie).
static func _dome(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 17:
		points.append(center + Vector2.RIGHT.rotated(PI + PI * i / 16.0) * radius)
	canvas.draw_colored_polygon(points, color)


## A little daisy: five petals round a yellow middle.
static func _flower(canvas: CanvasItem, at: Vector2, size: float, petals: Color) -> void:
	for i in 5:
		canvas.draw_circle(at + Vector2.UP.rotated(TAU * i / 5.0) * size, size * 0.7, petals)
	canvas.draw_circle(at, size * 0.6, Color(1.0, 0.85, 0.3) if petals.g < 0.8 else Color(0.95, 0.5, 0.2))


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
