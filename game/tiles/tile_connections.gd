class_name TileConnections
## Helpers for tiles that join up with neighbors of the same kind (holes,
## ice): a group of them reads as one area - the border and the rounded
## corners only appear on its outside edges.
##
## A tile is told which of its 8 neighbors are the same kind as a bit mask
## (see mask_for). Drawing is in the tile's local coordinates, (0, 0) to
## (TILE_SIZE, TILE_SIZE).

const N := 1
const E := 2
const S := 4
const W := 8
const NE := 16
const SE := 32
const SW := 64
const NW := 128

const _OFFSETS := {
	N: Vector2i.UP, E: Vector2i.RIGHT, S: Vector2i.DOWN, W: Vector2i.LEFT,
	NE: Vector2i(1, -1), SE: Vector2i(1, 1), SW: Vector2i(-1, 1), NW: Vector2i(-1, -1),
}


## The neighbor mask of `cell`: a bit for every neighbor that is_same() says
## is the same kind of tile.
static func mask_for(cell: Vector2i, is_same: Callable) -> int:
	var mask := 0
	for bit: int in _OFFSETS:
		if is_same.call(cell + _OFFSETS[bit]):
			mask |= bit
	return mask


static func has(mask: int, bit: int) -> bool:
	return mask & bit != 0


## The part of the tile the tile's surface covers: inset by `inset` on every
## side that has no matching neighbor.
static func surface_rect(mask: int, inset: float) -> Rect2:
	var size := float(Grid.TILE_SIZE)
	var left := 0.0 if has(mask, W) else inset
	var top := 0.0 if has(mask, N) else inset
	var right := size if has(mask, E) else size - inset
	var bottom := size if has(mask, S) else size - inset
	return Rect2(left, top, right - left, bottom - top)


## Outline of the surface, its corners rounded with `radius` where it is an
## outside corner (both sides next to it open). Clockwise from the top-left.
static func outline(mask: int, inset: float, radius: float) -> PackedVector2Array:
	var rect := surface_rect(mask, inset)
	var points := PackedVector2Array()
	# Corner points and the arcs' start angles, clockwise: TL, TR, BR, BL.
	var corners := [
		[rect.position, not has(mask, N) and not has(mask, W), PI],
		[Vector2(rect.end.x, rect.position.y), not has(mask, N) and not has(mask, E), -PI / 2],
		[rect.end, not has(mask, S) and not has(mask, E), 0.0],
		[Vector2(rect.position.x, rect.end.y), not has(mask, S) and not has(mask, W), PI / 2],
	]
	var toward_center := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for i in 4:
		var corner: Vector2 = corners[i][0]
		if not corners[i][1]:
			points.append(corner)
			continue
		var pivot: Vector2 = corner + toward_center[i] * radius
		var start: float = corners[i][2]
		for step in 7:
			points.append(pivot + Vector2.from_angle(start + PI / 2 * step / 6.0) * radius)
	return points


## Draws the border on the open sides only, following the rounded corners.
static func draw_rim(canvas: CanvasItem, mask: int, inset: float, radius: float, color: Color, width: float) -> void:
	var points := outline(mask, inset, radius)
	var size := float(Grid.TILE_SIZE)
	var count := points.size()
	for i in count:
		var a := points[i]
		var b := points[(i + 1) % count]
		# Open sides are inset, so an edge lying on the tile's border belongs to
		# a side that joins a neighbor: no border there.
		if _on_tile_border(a, b, size):
			continue
		canvas.draw_line(a, b, color, width, true)


static func _on_tile_border(a: Vector2, b: Vector2, size: float) -> bool:
	for axis in 2:
		for line: float in [0.0, size]:
			if is_equal_approx(a[axis], line) and is_equal_approx(b[axis], line):
				return true
	return false


## Inside corners: both sides next to a corner join a neighbor but the
## diagonal tile doesn't. Returns those corners as tile-local points.
static func inside_corners(mask: int) -> Array[Vector2]:
	var size := float(Grid.TILE_SIZE)
	var corners: Array[Vector2] = []
	if has(mask, N) and has(mask, W) and not has(mask, NW):
		corners.append(Vector2(0, 0))
	if has(mask, N) and has(mask, E) and not has(mask, NE):
		corners.append(Vector2(size, 0))
	if has(mask, S) and has(mask, E) and not has(mask, SE):
		corners.append(Vector2(size, size))
	if has(mask, S) and has(mask, W) and not has(mask, SW):
		corners.append(Vector2(0, size))
	return corners
