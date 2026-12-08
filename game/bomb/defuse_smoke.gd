class_name DefuseSmoke
extends Node2D
## A defused bomb's last breath: a few grey puffs curling up off where the
## spark was, fading out. Purely visual; frees itself.

const LIFETIME := 0.7
const PUFFS := 4

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	if _time >= LIFETIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	for i in PUFFS:
		# Each puff starts a little later, rises and drifts, grows and fades.
		var t := clampf((_time - i * 0.08) / (LIFETIME - PUFFS * 0.08), 0.0, 1.0)
		if t <= 0.0:
			continue
		var at := Vector2(sin(i * 1.9 + t * 4.0) * 5.0, -t * 26.0)
		draw_circle(at, 3.0 + t * 6.0, Color(0.75, 0.75, 0.8, 0.55 * (1.0 - t)))
