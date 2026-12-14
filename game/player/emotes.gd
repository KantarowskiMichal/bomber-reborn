class_name Emotes
## Emotes and idle dances - what they are, how the body moves for each,
## and their icons. Purely visual: nothing here touches the game.
##
## Emotes are picked on a wheel (EmoteWheel): eight slices, clockwise from
## the top - a bubble with the emote's icon pops up over the player's head
## (EmoteBubble) and their body reacts (PlayerSprite.react).
##
## Dances: a player who stands still for Player.IDLE_DANCE_DELAY seconds
## starts one of DANCES at random, until they do anything.

enum Emote { LAUGH, LOVE, GG, WOW, CRY, ANGRY, TAUNT, COOL }

## Names, in wheel order (clockwise from the top).
const NAMES := ["Laugh", "Love", "GG", "Wow", "Cry", "Angry", "Taunt", "Cool"]
const COUNT := 8
## Seconds an emote shows (bubble and body).
const DURATION := 2.0

enum Dance { HOP, SPIN, SHUFFLE, WIGGLE, BOUNCE, GROOVE }
const DANCES := 6

const FACE := Color(1.0, 0.84, 0.3)
const ANGRY_FACE := Color(1.0, 0.45, 0.3)
const INK := Color(0.16, 0.12, 0.1)
const TEAR := Color(0.45, 0.75, 1.0)
const TONGUE := Color(1.0, 0.45, 0.55)
const HEART := Color(1.0, 0.3, 0.45)


## The wheel slice a direction points at (0 = up, clockwise), -1 for none.
static func slice_for(direction: Vector2) -> int:
	if direction.length() < 0.01:
		return -1
	var angle := atan2(direction.x, -direction.y)  # 0 up, clockwise
	return posmod(roundi(angle / (TAU / COUNT)), COUNT)


## The direction from the middle of the wheel to a slice.
static func slice_direction(slice: int) -> Vector2:
	return Vector2.UP.rotated(slice * TAU / COUNT)


## How the body moves for an emote, t seconds into it:
## [offset, rotation, scale]. Eases out over its last moments.
static func reaction_pose(emote: int, t: float) -> Array:
	var offset := Vector2.ZERO
	var spin := 0.0
	var size := Vector2.ONE
	match emote:
		Emote.LAUGH:  # shaking with laughter, little hops
			offset.y = -absf(sin(t * 14.0)) * 3.0
			spin = sin(t * 23.0) * 0.06
		Emote.LOVE:  # swaying dreamily, heart beating
			spin = sin(t * 4.0) * 0.15
			size *= 1.0 + 0.06 * maxf(sin(t * 9.0), 0.0)
		Emote.GG:  # a bow
			var bow := sin(clampf(t / 0.9, 0.0, 1.0) * PI)
			offset.y = 2.0 * bow
			size = Vector2(1.0 + 0.05 * bow, 1.0 - 0.15 * bow)
		Emote.WOW:  # jumps in surprise, stretched tall
			if t < 0.45:
				var jump := sin(t / 0.45 * PI)
				offset.y = -6.0 * jump
				size = Vector2(1.0 - 0.08 * jump, 1.0 + 0.12 * jump)
		Emote.CRY:  # drooping, sobbing
			offset.y = 1.5 + sin(t * 20.0) * 0.6
			size = Vector2(1.06, 0.9)
		Emote.ANGRY:  # shaking with rage, puffed up
			offset.x = sin(t * 50.0) * 1.5
			size *= 1.06
		Emote.TAUNT:  # waggling side to side
			offset.x = sin(t * 10.0) * 3.0
			spin = sin(t * 10.0) * 0.2
		Emote.COOL:  # leaning back, nodding along
			spin = -0.15 * minf(t / 0.3, 1.0)
			offset.y = sin(t * 5.0) * 1.0
	var fade := clampf((DURATION - t) / 0.3, 0.0, 1.0)
	return [offset * fade, spin * fade, Vector2.ONE.lerp(size, fade)]


## How the body moves in a dance, t seconds into it: [offset, rotation,
## scale]. Eases in over the first moments.
static func dance_pose(dance: int, t: float) -> Array:
	var offset := Vector2.ZERO
	var spin := 0.0
	var size := Vector2.ONE
	match dance:
		Dance.HOP:  # hopping on the spot, squashing on landing
			var hop := absf(sin(t * PI * 2.4))
			offset.y = -hop * 4.0
			size = Vector2(1.0 + 0.08 * (1.0 - hop), 1.0 - 0.08 * (1.0 - hop))
		Dance.SPIN:  # a twirl, then a beat to catch their breath
			var beat := fmod(t, 1.4)
			spin = TAU * smoothstep(0.0, 0.6, beat)
			offset.y = -absf(sin(beat / 1.4 * TAU)) * 1.5
		Dance.SHUFFLE:  # side to side, leaning into it
			offset.x = sin(t * 6.0) * 3.0
			spin = -sin(t * 6.0) * 0.12
		Dance.WIGGLE:  # wiggling, bobbing
			spin = sin(t * 12.0) * 0.25
			size.y = 1.0 + 0.05 * sin(t * 24.0)
		Dance.BOUNCE:  # squash and stretch
			var s := sin(t * 8.0)
			size = Vector2(1.0 + 0.1 * s, 1.0 - 0.1 * s)
			offset.y = 1.5 * s
		Dance.GROOVE:  # rolling round, head bobbing
			offset = Vector2(cos(t * 5.0) * 2.0, sin(t * 10.0) * 1.5)
			spin = sin(t * 5.0) * 0.1
	var ease_in := clampf(t / 0.3, 0.0, 1.0)
	return [offset * ease_in, spin * ease_in, Vector2.ONE.lerp(size, ease_in)]


## Draws an emote's icon, filling a circle of radius r round center.
static func draw_icon(canvas: CanvasItem, emote: int, center: Vector2, r: float) -> void:
	match emote:
		Emote.LOVE:
			_draw_heart(canvas, center, r)
			return
		Emote.GG:
			var font := ThemeDB.fallback_font
			var font_size := int(r * 1.25)
			var width := font.get_string_size("GG", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var baseline := center + Vector2(-width * 0.5, font_size * 0.36)
			canvas.draw_string_outline(font, baseline, "GG", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
				maxi(2, int(r * 0.2)), INK)
			canvas.draw_string(font, baseline, "GG", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.4, 0.9, 0.45))
			return
	# The rest are faces.
	var face := ANGRY_FACE if emote == Emote.ANGRY else FACE
	canvas.draw_circle(center, r, face)
	canvas.draw_arc(center, r, 0.0, TAU, 32, INK, maxf(1.0, r * 0.1), true)
	var eye_l := center + Vector2(-r * 0.36, -r * 0.2)
	var eye_r := center + Vector2(r * 0.36, -r * 0.2)
	var line := maxf(1.0, r * 0.12)
	match emote:
		Emote.LAUGH:  # ^ ^ and a big open mouth
			for eye: Vector2 in [eye_l, eye_r]:
				canvas.draw_arc(eye + Vector2(0, r * 0.08), r * 0.17, PI, TAU, 8, INK, line, true)
			_draw_half_disc(canvas, center + Vector2(0, r * 0.15), r * 0.5, INK)
		Emote.WOW:  # round eyes, O mouth
			for eye: Vector2 in [eye_l, eye_r]:
				canvas.draw_circle(eye, r * 0.13, INK)
			canvas.draw_circle(center + Vector2(0, r * 0.4), r * 0.2, INK)
		Emote.CRY:  # shut eyes, frown, tears
			for eye: Vector2 in [eye_l, eye_r]:
				canvas.draw_arc(eye, r * 0.16, 0.0, PI, 8, INK, line, true)
				canvas.draw_circle(eye + Vector2(0, r * 0.4), r * 0.1, TEAR)
				canvas.draw_rect(Rect2(eye + Vector2(-r * 0.1, r * 0.12), Vector2(r * 0.2, r * 0.28)), TEAR)
			canvas.draw_arc(center + Vector2(0, r * 0.62), r * 0.3, PI * 1.15, PI * 1.85, 10, INK, line, true)
		Emote.ANGRY:  # slanted brows, frown
			for side: float in [-1.0, 1.0]:
				var eye := center + Vector2(side * r * 0.36, -r * 0.12)
				canvas.draw_circle(eye, r * 0.1, INK)
				canvas.draw_line(eye + Vector2(side * r * 0.22, -r * 0.3), eye + Vector2(-side * r * 0.12, -r * 0.14), INK, line)
			canvas.draw_arc(center + Vector2(0, r * 0.62), r * 0.32, PI * 1.15, PI * 1.85, 10, INK, line, true)
		Emote.TAUNT:  # a wink, tongue out
			canvas.draw_circle(eye_l, r * 0.12, INK)
			canvas.draw_line(eye_r + Vector2(-r * 0.16, 0), eye_r + Vector2(r * 0.16, 0), INK, line)
			var mouth := center + Vector2(0, r * 0.3)
			canvas.draw_line(mouth + Vector2(-r * 0.35, 0), mouth + Vector2(r * 0.35, 0), INK, line)
			canvas.draw_circle(mouth + Vector2(r * 0.05, r * 0.16), r * 0.17, TONGUE)
		Emote.COOL:  # shades, a smirk
			for eye: Vector2 in [eye_l, eye_r]:
				canvas.draw_rect(Rect2(eye - Vector2(r * 0.26, r * 0.14), Vector2(r * 0.52, r * 0.3)), INK)
			canvas.draw_line(eye_l, eye_r, INK, line)
			canvas.draw_arc(center + Vector2(r * 0.1, r * 0.1), r * 0.35, PI * 0.15, PI * 0.7, 10, INK, line, true)


static func _draw_half_disc(canvas: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 13:
		points.append(center + Vector2(cos(PI * i / 12.0), sin(PI * i / 12.0)) * r)
	canvas.draw_colored_polygon(points, color)


static func _draw_heart(canvas: CanvasItem, center: Vector2, r: float) -> void:
	var points := PackedVector2Array()
	for i in 40:
		var a := TAU * i / 40.0
		# The classic heart curve, scaled to fit r.
		var x := 16.0 * pow(sin(a), 3)
		var y := -(13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a))
		points.append(center + Vector2(x, y + 2.0) * (r / 17.0))
	canvas.draw_colored_polygon(points, HEART)
	points.append(points[0])
	canvas.draw_polyline(points, INK, maxf(1.0, r * 0.1), true)
