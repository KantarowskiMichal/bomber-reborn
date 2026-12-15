class_name EmoteWheel
extends Node2D
## The emote wheel round a local player (see Emotes): eight emotes in a
## ring, the one being pointed at highlighted. Letting go sends it.
##
## - Emote on a stick (the built-in controller profile: the right stick):
##   tilting it opens the wheel and points; letting the stick go back to the
##   middle sends the emote it last pointed at.
## - Otherwise (keyboards, a controller with emote on a button): holding the
##   emote input opens it and the movement inputs point (the player stands
##   still meanwhile - see holds_still); letting go sends it. Let go without
##   pointing and nothing is sent. See Controls for the profiles.

const RADIUS := 40.0
const ICON_RADIUS := 10.0
const PICKED_ICON_RADIUS := 13.0
## Right stick tilt that opens the wheel and points, and the tilt below
## which it counts as let go.
const STICK_OPEN := 0.55
const STICK_CLOSED := 0.3

## Input device id (see Controls).
var device := ""
var is_open := false
## The slice pointed at (Emotes order), -1 for none yet.
var picked := -1


func _init() -> void:
	z_as_relative = false
	z_index = 101
	visible = false


## Reads the controls; returns the emote to send this frame, or -1.
func tick() -> int:
	var sent := -1
	if Controls.emote_uses_stick(device):
		var stick := Controls.emote_stick(device)
		if not is_open and stick.length() >= STICK_OPEN:
			is_open = true
		if is_open:
			if stick.length() >= STICK_OPEN:
				picked = Emotes.slice_for(stick)
			elif stick.length() < STICK_CLOSED:
				sent = picked
				close()
	else:
		var held := Input.is_action_pressed(Controls.action(device, "emote"))
		if held:
			is_open = true
			var aim := Input.get_vector(Controls.action(device, "left"), Controls.action(device, "right"),
				Controls.action(device, "up"), Controls.action(device, "down"))
			if aim.length() > 0.5:
				picked = Emotes.slice_for(aim)
		elif is_open:
			sent = picked
			close()
	visible = is_open
	if is_open:
		queue_redraw()
	return sent


func close() -> void:
	is_open = false
	picked = -1
	visible = false


## True while the wheel takes the movement inputs (not on a stick).
func holds_still() -> bool:
	return is_open and not Controls.emote_uses_stick(device)


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS + ICON_RADIUS + 6.0, Color(0.05, 0.05, 0.1, 0.55))
	draw_arc(Vector2.ZERO, RADIUS + ICON_RADIUS + 6.0, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 2.0, true)
	if picked >= 0:
		# A wedge pointing at the picked one.
		var mid := Emotes.slice_direction(picked).angle()
		var points := PackedVector2Array([Vector2.ZERO])
		for i in 9:
			points.append(Vector2.from_angle(mid - PI / 8.0 + PI / 4.0 * i / 8.0) * (RADIUS + ICON_RADIUS + 6.0))
		draw_colored_polygon(points, Color(1, 1, 1, 0.18))
	for slice in Emotes.COUNT:
		var at := Emotes.slice_direction(slice) * RADIUS
		var r := PICKED_ICON_RADIUS if slice == picked else ICON_RADIUS
		if slice == picked:
			draw_circle(at, r + 3.0, Color(1, 1, 1, 0.9))
		Emotes.draw_icon(self, slice, at, r)
