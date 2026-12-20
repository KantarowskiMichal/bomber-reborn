class_name TileClock
extends RefCounted
## The clock of a tile that stops and goes - a teleporter pad or a belt
## switched off and on again (see Wiring.is_switched_off) - for its shader:
## seconds it's run, so switched off its animation stands still, and back on
## it picks up where it stopped.
##
## The shaders get the time (now, in wall-clock seconds) as their material's
## uniform `now`, every frame (see drive), and each tile its own clock as an
## instance uniform `clock` (see uniform): its time less the time it's
## stood still - or, while it stands still, the time it stopped at.

## Materials handed the time every frame.
static var _materials: Array[ShaderMaterial] = []

## When it was switched off, and for how long in all it's stood still.
var _stopped_at := 0.0
var _stopped_for := 0.0
var _running := true


## Wall-clock seconds.
static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Hands `material` the time (its uniform `now`) every frame from now on.
static func drive(material: ShaderMaterial) -> void:
	if material in _materials:
		return
	if _materials.is_empty():
		RenderingServer.frame_pre_draw.connect(_tick)  # (not a lambda: Godot crashes quitting with one)
	_materials.append(material)
	material.set_shader_parameter("now", now())


static func _tick() -> void:
	var time := now()
	for material in _materials:
		material.set_shader_parameter("now", time)


## Switched on (true) or off.
func set_running(running: bool) -> void:
	if running == _running:
		return
	if running:
		_stopped_for += now() - _stopped_at
	else:
		_stopped_at = now()
	_running = running


## Seconds it's run by the wall clock `at`.
func time(at: float) -> float:
	return (at if _running else _stopped_at) - _stopped_for


## For the shader's instance uniform `clock`: (time stood still, -1) while
## it runs - its time is now less that - or (0, the time it stopped at).
func uniform() -> Vector2:
	return Vector2(_stopped_for, -1.0) if _running else Vector2(0.0, _stopped_at - _stopped_for)
