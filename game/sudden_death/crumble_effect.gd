class_name CrumbleEffect
extends Node2D
## A tile falling away into the void (sudden death, see Arena.make_void):
## it breaks into chunks that tumble into the dark one after another, with
## a puff of dust round the edge. Purely visual; frees itself.

const CHUNKS := 3  # per side
const TIME := 0.55
## Chunks start falling over this many seconds (the middle first).
const STAGGER := 0.2
const DUST_COLOR := Color(0.75, 0.75, 0.85, 0.5)

## The tile's color by what it was (Arena.CellType).
const COLORS := {
	Arena.CellType.HARD_BLOCK: Color("6b7394"),
	Arena.CellType.SOFT_BLOCK: Color("b8743c"),
	Arena.CellType.ICE: Color("9fd8f2"),
}
const FLOOR_COLOR := Color("2f3753")
const BELT_COLOR := Color("2b3042")

var _color := FLOOR_COLOR
var _time := 0.0
## Per chunk: [offset from the middle, size, start delay, spin, drift].
var _chunks: Array[Array] = []


func setup(cell: Vector2i, was: int) -> void:
	position = Grid.grid_to_world(cell)
	z_index = -1  # over the new hole, under everything standing on the floor
	_color = COLORS.get(was, BELT_COLOR if was >= Arena.CellType.CONVEYOR_UP else FLOOR_COLOR)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell)
	var step := float(Grid.TILE_SIZE) / CHUNKS
	for x in CHUNKS:
		for y in CHUNKS:
			var offset := Vector2((x + 0.5) * step, (y + 0.5) * step) - Vector2.ONE * Grid.TILE_SIZE * 0.5
			var delay := STAGGER * (1.0 - offset.length() / (Grid.TILE_SIZE * 0.7)) + rng.randf_range(0.0, 0.06)
			_chunks.append([offset, step * rng.randf_range(0.85, 1.0), maxf(delay, 0.0),
				rng.randf_range(-3.0, 3.0), Vector2(rng.randf_range(-4, 4), rng.randf_range(2, 8))])


func _process(delta: float) -> void:
	_time += delta
	if _time >= TIME + STAGGER + 0.1:
		queue_free()
	queue_redraw()


func _draw() -> void:
	for chunk in _chunks:
		var t := clampf((_time - chunk[2]) / TIME, 0.0, 1.0)
		if t >= 1.0:
			continue
		# Shrinking into the depth, darkening, turning a little as it drops.
		var fall := t * t
		var size: float = chunk[1] * (1.0 - fall * 0.9)
		var color := _color.lerp(Color.BLACK, fall)
		draw_set_transform(chunk[0] * (1.0 - fall * 0.4) + chunk[4] * fall, chunk[3] * fall, Vector2.ONE)
		draw_rect(Rect2(-size * 0.5, -size * 0.5, size, size), color)
		draw_rect(Rect2(-size * 0.5, -size * 0.5, size, size), color.darkened(0.3), false, 1.0)
	draw_set_transform(Vector2.ZERO)
	# Dust round the rim.
	var puff := clampf(_time / 0.4, 0.0, 1.0)
	if puff < 1.0:
		var dust := Color(DUST_COLOR, DUST_COLOR.a * (1.0 - puff))
		for i in 8:
			var angle := TAU * i / 8.0
			var from := Vector2.from_angle(angle) * Grid.TILE_SIZE * 0.45
			draw_circle(from * (1.0 + puff * 0.4), 6.0 + puff * 6.0, dust)
