class_name TileShader
extends RefCounted
## For tiles drawn whole by a shader (mist, the void, goo, warp fields,
## teleporters, conveyors, bridges): each tile draws one rectangle, once,
## and the shader all tiles of its kind share draws and animates the tile in
## it. What sets one tile apart from the next - which neighbours it joins,
## its color, whether it's switched on - goes to the shader through the
## rectangle's UV, or the tile's instance uniforms (set_instance_shader_parameter),
## which change without drawing it again.

static var _shared: Dictionary = {}  # Shader -> ShaderMaterial


## The material every tile drawn by `shader` shares.
static func shared_material(shader: Shader) -> ShaderMaterial:
	if not _shared.has(shader):
		var material := ShaderMaterial.new()
		material.shader = shader
		_shared[shader] = material
	return _shared[shader]


## Draws the rectangle over the tile on `canvas` - `grow` pixels past it on
## every side - with the UV `data` at every corner.
static func draw_rect(canvas: CanvasItem, data := Vector2.ZERO, grow := 0.0) -> void:
	var area := Rect2(Vector2.ZERO, Vector2.ONE * Grid.TILE_SIZE).grow(grow)
	canvas.draw_primitive(PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end,
		Vector2(area.position.x, area.end.y)]), PackedColorArray([Color.WHITE]),
		PackedVector2Array([data, data, data, data]))


## `color` for an instance uniform: as a Vector4, which reaches the shader as
## it is (a Color would be turned into linear color first - too dark).
static func color_uniform(color: Color) -> Vector4:
	return Vector4(color.r, color.g, color.b, color.a)
