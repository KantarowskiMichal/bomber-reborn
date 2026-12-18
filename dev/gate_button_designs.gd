extends Node
## Temporary: gate and button designs to pick from, animated - each big,
## and at game size beside a wall and a crate.
## Run: godot --path . res://dev/gate_button_designs.tscn   (a live window)
##      ... -- --frames <dir>   (saves animation frames there and quits)

const S := 64.0
const OUTLINE := Color("141826")
const TOP := Color("6878a6")
const TOP_DARK := Color("525e86")
const FRONT := Color("2a3150")
const EDGE := Color("8d9ac6")
const RIVET := Color("a3afd8")
const STEEL := Color("b8c2e0")
const STEEL_DARK := Color("6d7594")
const PIT := Color("0b0d12")
const HAZARD := Color("e0a030")
const HAZARD_DARK := Color("1b1d27")
const STONE := Color("8a8174")
const STONE_DARK := Color("5e574e")
## A gate's loop (s): shut, opening, open, shutting; a button's: up, pressed
## in, held, let go - on a while after (a timer button) - then off.
const GATE_LOOP := 3.2
const BUTTON_LOOP := 3.6
const MOVE := 0.25
const PUSH := 0.08
const FPS := 20

var channel_color := WireColors.of(1)
## The animations' clock (shared by every cell).
var clock := { "t": 0.0 }
var _live := true


class Cell extends Node2D:
	var painter: Callable

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		painter.call(self)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_live = not (args.size() >= 2 and args[0] == "--frames")
	var gates := [
		["1  Portcullis", "spiked bars sink into a floor slot", _gate_portcullis],
		["2  Sliding doors", "two steel halves part into the posts", _gate_doors],
		["3  Roller shutter", "slats roll up into a housing", _gate_shutter],
		["4  Force field", "a beam between two emitter posts", _gate_field],
		["5  Bollards", "three steel posts drop into the floor", _gate_bollards],
		["6  Piston wall", "a wall block sinks into a hazard pit", _gate_piston],
		["7  Blast doors", "toothed halves part up and down", _gate_blast],
		["8  Lattice", "a cross-braced gate folds aside", _gate_lattice],
	]
	var buttons := [
		["1  Arcade button", "a round cap on a riveted plate", _button_arcade],
		["2  Pressure plate", "a steel plate that sinks flush", _button_plate],
		["3  Mushroom", "a domed cap on a hazard ring", _button_mushroom],
		["4  Light strip", "a plate with three lights and arrows", _button_strip],
		["5  Hex pad", "a hexagonal plate, glowing core", _button_hex],
		["6  Target", "rings round a disc that pushes in", _button_target],
		["7  Rune stone", "a stone slab, its rune lights up", _button_rune],
		["8  Pill switch", "a long cap in a bevelled housing", _button_pill],
	]
	var gate_sheet := _sheet(gates, true)
	var button_sheet := _sheet(buttons, false)
	if _live:
		# Both sheets side by side, scaled to the window.
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		var back := ColorRect.new()
		back.color = Color("0f1220")
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(back)
		add_child(row)
		for sheet: SubViewport in [gate_sheet, button_sheet]:
			var view := TextureRect.new()
			view.texture = sheet.get_texture()
			view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			row.add_child(view)
		return
	for kind: Array in [[gate_sheet, GATE_LOOP, "gate"], [button_sheet, BUTTON_LOOP, "button"]]:
		var count := roundi(kind[1] * FPS)
		for i in count:
			clock["t"] = float(i) / FPS
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			(kind[0] as SubViewport).get_texture().get_image().save_png("%s/%s_%03d.png" % [args[1], kind[2], i])
	get_tree().quit()


func _process(delta: float) -> void:
	if _live:
		clock["t"] += delta


## How open a gate is at `t` in its loop (0 shut .. 1 open).
static func gate_open(t: float) -> float:
	t = fposmod(t, GATE_LOOP)
	if t < 1.0:
		return 0.0
	if t < 1.0 + MOVE:
		return smoothstep(0.0, 1.0, (t - 1.0) / MOVE)
	if t < 2.6:
		return 1.0
	if t < 2.6 + MOVE:
		return 1.0 - smoothstep(0.0, 1.0, (t - 2.6) / MOVE)
	return 0.0


## A button at `t` in its loop: [how far in (0..1), lit].
static func button_state(t: float) -> Array:
	t = fposmod(t, BUTTON_LOOP)
	if t < 0.8:
		return [0.0, false]
	if t < 0.8 + PUSH:
		return [(t - 0.8) / PUSH, true]
	if t < 1.8:
		return [1.0, true]
	if t < 1.8 + PUSH:
		return [1.0 - (t - 1.8) / PUSH, true]
	return [0.0, t < 3.0]


## A sheet: a row per design - big, then at game size between a wall and a
## crate, its words beside it. Drawn into its own viewport.
func _sheet(designs: Array, gate: bool) -> SubViewport:
	const BIG := 2.5
	const ROW := 176.0
	const LABEL_W := 300.0
	var viewport := SubViewport.new()
	viewport.size = Vector2i(int(LABEL_W + S * BIG + 40 + S * 4 + 20), int(70 + designs.size() * ROW))
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var bg := ColorRect.new()
	bg.color = Color("0f1220")
	bg.size = Vector2(viewport.size)
	viewport.add_child(bg)
	_label(viewport, "GATES - shut, opening, open, shutting" if gate
		else "BUTTONS - pressed, held, let go (on a while: a timer button), off", Vector2(12, 14), 18)
	for row in designs.size():
		var y := 60.0 + row * ROW
		_label(viewport, designs[row][0], Vector2(12, y + 56), 20)
		_label(viewport, designs[row][1], Vector2(12, y + 86), 15)
		var painter: Callable = designs[row][2]
		_tile(viewport, Vector2(LABEL_W, y), BIG, painter, gate, 0.0)
		var at := Vector2(LABEL_W + S * BIG + 40, y + 48)
		_texture(viewport, preload("res://game/tiles/hard_block.svg"), at)
		_tile(viewport, at + Vector2(S, 0), 1.0, painter, gate, 0.0)
		_texture(viewport, preload("res://game/tiles/soft_block.svg"), at + Vector2(S * 2, 0))
		_tile(viewport, at + Vector2(S * 3, 0), 1.0, painter, gate, 1.6)
	return viewport


func _label(parent: Node, text: String, at: Vector2, size: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color("d8deef"))
	parent.add_child(label)


func _texture(parent: Node, texture: Texture2D, at: Vector2) -> void:
	for tex: Texture2D in [ArenaFloor.FLOOR_TEXTURE, texture]:
		var sprite := Sprite2D.new()
		sprite.texture = tex
		sprite.centered = false
		sprite.position = at
		sprite.scale = Vector2.ONE * S / tex.get_width()
		parent.add_child(sprite)


## A design on a floor tile, animated (`phase`: seconds ahead in its loop).
func _tile(parent: Node, at: Vector2, scale: float, painter: Callable, gate: bool, phase: float) -> void:
	var floor_sprite := Sprite2D.new()
	floor_sprite.texture = ArenaFloor.FLOOR_TEXTURE
	floor_sprite.centered = false
	floor_sprite.position = at
	floor_sprite.scale = Vector2.ONE * S * scale / floor_sprite.texture.get_width()
	parent.add_child(floor_sprite)
	var cell := Cell.new()
	cell.position = at
	cell.scale = Vector2.ONE * scale
	cell.painter = func(ci: CanvasItem) -> void:
		var t: float = clock["t"] + phase
		if gate:
			painter.call(ci, gate_open(t), t)
		else:
			var state := button_state(t)
			painter.call(ci, state[0], state[1], t)
	parent.add_child(cell)


# =============================================================================
# HELPERS
# =============================================================================

## A rounded box: `color`, optional border.
func _rbox(ci: CanvasItem, rect: Rect2, color: Color, radius := 4.0, border := Color.TRANSPARENT,
		border_width := 0.0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius))
	box.anti_aliasing = true
	if border_width > 0.0:
		box.border_color = border
		box.set_border_width_all(int(border_width))
	ci.draw_style_box(box, rect)


## A block seen from a little in front: its front face `depth` below its
## top face, the outline round both.
func _block(ci: CanvasItem, rect: Rect2, depth: float, top := TOP, front := FRONT, radius := 4.0) -> void:
	_rbox(ci, Rect2(rect.position - Vector2(1, 1), rect.size + Vector2(2, depth + 2)), OUTLINE, radius + 1)
	_rbox(ci, Rect2(rect.position + Vector2(0, depth), rect.size), front, radius)
	_rbox(ci, rect, top, radius, EDGE.lerp(top, 0.4), 1.0)


func _rivet(ci: CanvasItem, at: Vector2, r := 1.8) -> void:
	ci.draw_circle(at + Vector2(0, 0.6), r, OUTLINE)
	ci.draw_circle(at, r, RIVET)


## A steel post (the gates' sides): a narrow block with a rivet.
func _post(ci: CanvasItem, x: float, width := 10.0) -> void:
	_block(ci, Rect2(x, 2, width, 48), 8)
	_rivet(ci, Vector2(x + width * 0.5, 7))
	_rivet(ci, Vector2(x + width * 0.5, 44))


## A channel lamp: lit or dark.
func _lamp(ci: CanvasItem, at: Vector2, lit: bool, r := 3.0) -> void:
	ci.draw_circle(at, r + 1.2, OUTLINE)
	ci.draw_circle(at, r, channel_color if lit else channel_color.darkened(0.65))
	if lit:
		ci.draw_circle(at, r + 3.5, Color(channel_color, 0.25))
		ci.draw_circle(at - Vector2(r, r) * 0.35, r * 0.35, Color(1, 1, 1, 0.7))


func _stripes(ci: CanvasItem, rect: Rect2, width := 5.0, a := HAZARD, b := HAZARD_DARK) -> void:
	ci.draw_rect(rect, b)
	var x := rect.position.x - rect.size.y
	var i := 0
	while x < rect.end.x:
		var poly := PackedVector2Array([Vector2(x, rect.end.y), Vector2(x + width, rect.end.y),
			Vector2(x + width + rect.size.y, rect.position.y), Vector2(x + rect.size.y, rect.position.y)])
		var clipped := Geometry2D.intersect_polygons(poly, PackedVector2Array([rect.position,
			Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]))
		for piece in clipped:
			ci.draw_colored_polygon(piece, a)
		x += width * 2
		i += 1


# =============================================================================
# GATES (open: 0 shut .. 1 open)
# =============================================================================

func _gate_portcullis(ci: CanvasItem, open: float, _t: float) -> void:
	# The slot the bars sink into, across the floor.
	_rbox(ci, Rect2(12, 44, 40, 9), OUTLINE, 3)
	_rbox(ci, Rect2(13, 45, 38, 7), PIT, 2)
	var top := 6.0 + 40.0 * open
	for i in 4:
		var x := 15.0 + i * 9.5
		if top < 50.0:
			var rect := Rect2(x, top, 6, 50 - top)
			ci.draw_rect(rect.grow(1), OUTLINE)
			ci.draw_rect(rect, STEEL_DARK)
			ci.draw_rect(Rect2(rect.position, Vector2(3, rect.size.y)), STEEL)
			# A spike on top.
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 1, top), Vector2(x + 3, top - 5),
				Vector2(x + 7, top)]), OUTLINE)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x, top), Vector2(x + 3, top - 4),
				Vector2(x + 6, top)]), STEEL)
	for bar_y: float in [top + 9.0, top + 27.0]:
		if bar_y + 4 < 50.0:
			_rbox(ci, Rect2(13, bar_y, 38, 4), OUTLINE, 1)
			ci.draw_rect(Rect2(14, bar_y + 0.5, 36, 2.5), TOP_DARK)
			ci.draw_rect(Rect2(14, bar_y + 0.5, 36, 1), EDGE)
	# The slot's front lip hides what's sunk.
	ci.draw_rect(Rect2(12, 50, 40, 4), FRONT)
	_post(ci, 1.5)
	_post(ci, 52.5)
	_lamp(ci, Vector2(6.5, 25), open > 0.5)
	_lamp(ci, Vector2(57.5, 25), open > 0.5)


func _gate_doors(ci: CanvasItem, open: float, _t: float) -> void:
	# The track in the floor.
	ci.draw_rect(Rect2(12, 30, 40, 4), PIT)
	var half := 20.0 * (1.0 - open)
	if half > 0.5:
		for side in 2:
			var x := 12.0 if side == 0 else 52.0 - half
			_block(ci, Rect2(x, 4, half, 44), 7, Color("5d6582"), FRONT, 2)
			# The hazard edge where they meet.
			var edge_x := x + half - 5 if side == 0 else x
			_stripes(ci, Rect2(edge_x, 5, 5, 42), 4)
			# A handle groove.
			ci.draw_rect(Rect2(x + half * 0.5 - 1, 14, 2, 22), Color("3a4468"))
	_post(ci, 1.5)
	_post(ci, 52.5)
	_lamp(ci, Vector2(6.5, 25), open > 0.5)
	_lamp(ci, Vector2(57.5, 25), open > 0.5)


func _gate_shutter(ci: CanvasItem, open: float, _t: float) -> void:
	# Side rails.
	ci.draw_rect(Rect2(11, 10, 3, 42), PIT)
	ci.draw_rect(Rect2(50, 10, 3, 42), PIT)
	var bottom := 12.0 + 38.0 * (1.0 - open)
	if bottom > 13.0:
		ci.draw_rect(Rect2(12, 11, 40, bottom - 11 + 1).grow(0.5), OUTLINE)
		var y := 11.0
		var k := 0
		while y < bottom:
			var h := minf(5.0, bottom - y)
			ci.draw_rect(Rect2(12, y, 40, h), STEEL if k % 2 == 0 else Color("9aa5c8"))
			ci.draw_rect(Rect2(12, y + h - 1, 40, 1), STEEL_DARK)
			y += 5.0
			k += 1
		# The bottom bar and its front face.
		_rbox(ci, Rect2(12, bottom - 3, 40, 4), Color("3a4468"), 1)
		ci.draw_rect(Rect2(12, bottom + 1, 40, 4), FRONT)
	# The housing it rolls into.
	_block(ci, Rect2(2, 2, 60, 9), 5, TOP_DARK)
	_rivet(ci, Vector2(8, 6.5))
	_rivet(ci, Vector2(56, 6.5))
	_post(ci, 1.5, 9)
	_post(ci, 53.5, 9)
	_lamp(ci, Vector2(32, 6.5), open > 0.5, 2.5)


func _gate_field(ci: CanvasItem, open: float, t: float) -> void:
	var strength := 1.0 - open
	# Emitter grooves in the floor.
	ci.draw_rect(Rect2(12, 47, 40, 2), Color(channel_color, 0.25 + 0.35 * strength))
	if strength > 0.02:
		var field := Rect2(12, 6, 40, 42)
		ci.draw_rect(field, Color(channel_color, 0.28 * strength))
		var k := 0
		var y := 6.0 + fposmod(t * 14.0, 6.0)
		while y < 48.0:
			ci.draw_line(Vector2(12, y), Vector2(52, y), Color(channel_color.lightened(0.4), 0.45 * strength), 1.0)
			y += 6.0
			k += 1
		ci.draw_line(Vector2(12, 6), Vector2(12, 48), Color(1, 1, 1, 0.6 * strength), 2.0)
		ci.draw_line(Vector2(52, 6), Vector2(52, 48), Color(1, 1, 1, 0.6 * strength), 2.0)
	for x: float in [1.5, 52.5]:
		_post(ci, x)
		# The emitter lens.
		var cx := x + 5.0
		for lens_y: float in [16.0, 34.0]:
			ci.draw_circle(Vector2(cx, lens_y), 3.6, OUTLINE)
			ci.draw_circle(Vector2(cx, lens_y), 2.6, channel_color if strength > 0.5 else channel_color.darkened(0.6))


func _gate_bollards(ci: CanvasItem, open: float, _t: float) -> void:
	var height := 22.0 * (1.0 - open)
	for i in 3:
		var cx := 14.0 + i * 18.0
		var base := 40.0
		# The socket.
		ci.draw_set_transform(Vector2(cx, base), 0, Vector2(1, 0.55))
		ci.draw_circle(Vector2.ZERO, 9.0, OUTLINE)
		ci.draw_circle(Vector2.ZERO, 8.0, PIT)
		ci.draw_set_transform(Vector2.ZERO)
		if height > 0.5:
			var top := base - height
			ci.draw_rect(Rect2(cx - 7, top, 14, height), OUTLINE.lerp(FRONT, 0.2))
			ci.draw_rect(Rect2(cx - 6, top, 12, height), TOP_DARK)
			ci.draw_rect(Rect2(cx - 6, top, 4, height), TOP)
			if height > 10:
				_stripes(ci, Rect2(cx - 6, top + 4, 12, 4), 3)
			ci.draw_set_transform(Vector2(cx, top), 0, Vector2(1, 0.55))
			ci.draw_circle(Vector2.ZERO, 7.4, OUTLINE)
			ci.draw_circle(Vector2.ZERO, 6.4, STEEL)
			ci.draw_circle(Vector2(-1.5, -1.5), 2.0, Color(1, 1, 1, 0.5))
			ci.draw_set_transform(Vector2.ZERO)
		else:
			ci.draw_set_transform(Vector2(cx, base), 0, Vector2(1, 0.55))
			ci.draw_circle(Vector2.ZERO, 6.4, STEEL_DARK)
			ci.draw_set_transform(Vector2.ZERO)
	_lamp(ci, Vector2(32, 52), open > 0.5, 2.5)
	_lamp(ci, Vector2(5, 52), open > 0.5, 2.5)
	_lamp(ci, Vector2(59, 52), open > 0.5, 2.5)


func _gate_piston(ci: CanvasItem, open: float, _t: float) -> void:
	# The pit, hazard-edged.
	_stripes(ci, Rect2(2, 2, 60, 60), 5)
	_rbox(ci, Rect2(6, 6, 52, 52), PIT, 3)
	var depth := 9.0 * (1.0 - open)
	var sink := 8.0 * open
	var shade := 1.0 - 0.45 * open
	_block(ci, Rect2(7, 5 + sink, 50, 44), depth, TOP * Color(shade, shade, shade), FRONT, 4)
	ci.draw_rect(Rect2(15, 13 + sink, 34, 26), Color("48537a") * Color(shade, shade, shade))
	for p: Vector2 in [Vector2(12, 10), Vector2(52, 10), Vector2(12, 44), Vector2(52, 44)]:
		_rivet(ci, p + Vector2(0, sink))
	_lamp(ci, Vector2(32, 26 + sink), open > 0.5, 4.0)


func _gate_blast(ci: CanvasItem, open: float, _t: float) -> void:
	ci.draw_rect(Rect2(12, 4, 40, 46), PIT)
	var half := 22.0 * (1.0 - open)
	if half > 0.5:
		# Top half (slides up), bottom half (slides down) - teeth where they meet.
		var top_rect := Rect2(12, 4, 40, half)
		var bottom_rect := Rect2(12, 50 - half, 40, half)
		for rect: Rect2 in [top_rect, bottom_rect]:
			ci.draw_rect(rect.grow(0.5), OUTLINE)
			ci.draw_rect(rect, Color("5d6582"))
			ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 2)), EDGE)
		var teeth_top := PackedVector2Array()
		var teeth_bottom := PackedVector2Array()
		for i in 5:
			var x := 12.0 + i * 8.0
			teeth_top.append_array([Vector2(x, 4 + half), Vector2(x + 4, 4 + half + 4), Vector2(x + 8, 4 + half)])
			teeth_bottom.append_array([Vector2(x + 4, 50 - half), Vector2(x + 8, 50 - half - 4), Vector2(x + 12, 50 - half)])
		for i in 5:
			ci.draw_colored_polygon(teeth_top.slice(i * 3, i * 3 + 3), HAZARD)
			if i < 4:
				ci.draw_colored_polygon(teeth_bottom.slice(i * 3, i * 3 + 3), HAZARD)
		if half > 8:
			_stripes(ci, Rect2(14, 6, 36, 3), 4)
			_stripes(ci, Rect2(14, 45, 36, 3), 4)
	_post(ci, 1.5)
	_post(ci, 52.5)
	_lamp(ci, Vector2(6.5, 25), open > 0.5)
	_lamp(ci, Vector2(57.5, 25), open > 0.5)


func _gate_lattice(ci: CanvasItem, open: float, _t: float) -> void:
	ci.draw_rect(Rect2(12, 46, 40, 3), PIT)
	var right := 52.0 - 32.0 * open
	var width := right - 12.0
	var cells := 4
	var step := width / cells
	for i in cells:
		var x := 12.0 + i * step
		for line: Array in [[Vector2(x, 8), Vector2(x + step, 46)], [Vector2(x, 46), Vector2(x + step, 8)]]:
			ci.draw_line(line[0], line[1], OUTLINE, 4.0)
			ci.draw_line(line[0], line[1], STEEL, 2.0)
	for x_line: float in [12.0, right]:
		ci.draw_line(Vector2(x_line, 7), Vector2(x_line, 48), OUTLINE, 5.0)
		ci.draw_line(Vector2(x_line, 7), Vector2(x_line, 48), STEEL_DARK, 3.0)
	for y_line: float in [8.0, 46.0]:
		ci.draw_line(Vector2(12, y_line), Vector2(right, y_line), OUTLINE, 5.0)
		ci.draw_line(Vector2(12, y_line), Vector2(right, y_line), TOP, 3.0)
	_post(ci, 1.5)
	_post(ci, 52.5)
	_lamp(ci, Vector2(6.5, 25), open > 0.5)
	_lamp(ci, Vector2(57.5, 25), open > 0.5)


# =============================================================================
# BUTTONS (press: 0 up .. 1 pushed in; on: lit)
# =============================================================================

func _button_arcade(ci: CanvasItem, press: float, on: bool, _t: float) -> void:
	_block(ci, Rect2(8, 8, 48, 44), 5)
	for p: Vector2 in [Vector2(13, 13), Vector2(51, 13), Vector2(13, 47), Vector2(51, 47)]:
		_rivet(ci, p)
	var depth := lerpf(5.0, 1.0, press)
	var center := Vector2(32, 28 + (lerpf(0.0, 4.0, press)))
	if on:
		ci.draw_circle(Vector2(32, 30), 19, Color(channel_color, 0.3))
	ci.draw_circle(Vector2(32, 32), 16, OUTLINE)
	ci.draw_circle(Vector2(32, 32), 15, PIT)
	# The cap's side, then its top.
	ci.draw_rect(Rect2(center.x - 13, center.y, 26, depth), channel_color.darkened(0.45))
	ci.draw_circle(center + Vector2(0, depth), 13, channel_color.darkened(0.45))
	ci.draw_circle(center, 13, channel_color if on else channel_color.darkened(0.25))
	ci.draw_circle(center + Vector2(-4, -4), 4, Color(1, 1, 1, 0.45 if on else 0.3))


func _button_plate(ci: CanvasItem, press: float, on: bool, _t: float) -> void:
	_rbox(ci, Rect2(5, 5, 54, 54), OUTLINE, 5)
	_rbox(ci, Rect2(6, 6, 52, 52), PIT, 4)
	if on:
		_rbox(ci, Rect2(6, 6, 52, 52), Color(channel_color, 0.55), 4)
	var depth := lerpf(5.0, 0.0, press)
	var top := Rect2(10, 9 + (lerpf(0.0, 4.0, press)), 44, 41)
	_block(ci, top, depth, TOP.lerp(TOP_DARK, press))
	# Tread.
	for i in 5:
		var y := top.position.y + 7 + i * 7
		ci.draw_line(Vector2(16, y), Vector2(48, y), Color("48537a"), 2.0)
	_rbox(ci, Rect2(top.position.x + 16, top.end.y - 8, 12, 4), channel_color if on else channel_color.darkened(0.6), 2)


func _button_mushroom(ci: CanvasItem, press: float, on: bool, _t: float) -> void:
	var c := Vector2(32, 34)
	# Hazard ring base.
	ci.draw_circle(c + Vector2(0, 3), 25, OUTLINE)
	ci.draw_circle(c, 25, OUTLINE)
	for i in 16:
		var a0 := TAU * i / 16.0
		var a1 := TAU * (i + 1) / 16.0
		var poly := PackedVector2Array([c + Vector2.from_angle(a0) * 17, c + Vector2.from_angle(a0) * 24,
			c + Vector2.from_angle(a1) * 24, c + Vector2.from_angle(a1) * 17])
		ci.draw_colored_polygon(poly, HAZARD if i % 2 == 0 else HAZARD_DARK)
	ci.draw_circle(c, 17, FRONT)
	if on:
		ci.draw_circle(c, 17, Color(channel_color, 0.35))
	var lift := lerpf(6.0, 1.0, press)
	var top := c - Vector2(0, lift)
	ci.draw_circle(top + Vector2(0, lift), 14, OUTLINE)
	ci.draw_rect(Rect2(top.x - 14, top.y, 28, lift), channel_color.darkened(0.5))
	ci.draw_circle(top, 14, OUTLINE)
	ci.draw_circle(top, 13, channel_color if on else channel_color.darkened(0.25))
	ci.draw_circle(top + Vector2(-4, -5), 5, Color(1, 1, 1, 0.4))
	ci.draw_circle(top + Vector2(-5, -6), 2, Color(1, 1, 1, 0.7))


func _button_strip(ci: CanvasItem, press: float, on: bool, _t: float) -> void:
	var sink := lerpf(0.0, 3.0, press)
	_block(ci, Rect2(7, 10 + sink, 50, 38), 6.0 - sink)
	_rbox(ci, Rect2(13, 16 + sink, 38, 26), Color("48537a"), 3, Color("3a4468"), 2)
	for i in 3:
		var at := Vector2(20 + i * 12, 29 + sink)
		ci.draw_circle(at, 4.2, OUTLINE)
		ci.draw_circle(at, 3.2, channel_color if on else Color("2a2d3c"))
		if on:
			ci.draw_circle(at, 6.5, Color(channel_color, 0.3))
	for i in 2:
		var x := 9.0 if i == 0 else 55.0
		var tip := 3.5 if i == 0 else -3.5
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, 25 + sink), Vector2(x, 33 + sink),
			Vector2(x + tip, 29 + sink)]), channel_color if on else HAZARD)


func _button_hex(ci: CanvasItem, press: float, on: bool, t: float) -> void:
	var c := Vector2(32, 30 + (lerpf(0.0, 3.0, press)))
	var depth := lerpf(6.0, 2.0, press)
	var hex := func(center: Vector2, r: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in 6:
			points.append(center + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * Vector2(r, r * 0.92))
		return points
	ci.draw_colored_polygon(hex.call(c + Vector2(0, depth), 25), OUTLINE)
	ci.draw_colored_polygon(hex.call(c + Vector2(0, depth), 24), FRONT)
	ci.draw_colored_polygon(hex.call(c, 25), OUTLINE)
	ci.draw_colored_polygon(hex.call(c, 24), TOP)
	ci.draw_colored_polygon(hex.call(c, 15), OUTLINE)
	var glow := (0.8 + 0.2 * sin(t * 4.0)) if on else 0.0
	ci.draw_colored_polygon(hex.call(c, 14), channel_color.lerp(Color.WHITE, 0.1) * Color(1, 1, 1, 1) if on
		else channel_color.darkened(0.7))
	if on:
		ci.draw_colored_polygon(hex.call(c, 20), Color(channel_color, 0.2 * glow))
	ci.draw_colored_polygon(hex.call(c, 6), Color(1, 1, 1, 0.35 if on else 0.1))


func _button_target(ci: CanvasItem, press: float, on: bool, _t: float) -> void:
	var c := Vector2(32, 32)
	ci.draw_circle(c + Vector2(0, 4), 26, OUTLINE)
	ci.draw_circle(c + Vector2(0, 4), 25, FRONT)
	ci.draw_circle(c, 26, OUTLINE)
	ci.draw_circle(c, 25, TOP)
	ci.draw_arc(c, 19, 0, TAU, 40, Color("48537a"), 4.0, true)
	ci.draw_circle(c, 14, PIT)
	if on:
		ci.draw_arc(c, 19, 0, TAU, 40, channel_color, 3.0, true)
	var lift := lerpf(4.0, 0.5, press)
	ci.draw_circle(c + Vector2(0, 1), 12, OUTLINE)
	ci.draw_rect(Rect2(c.x - 11, c.y - lift, 22, lift), channel_color.darkened(0.5))
	ci.draw_circle(c - Vector2(0, lift), 11, channel_color if on else channel_color.darkened(0.3))
	ci.draw_circle(c - Vector2(0, lift), 5, Color(1, 1, 1, 0.25))
	ci.draw_circle(c - Vector2(0, lift), 2, Color(1, 1, 1, 0.6))


func _button_rune(ci: CanvasItem, press: float, on: bool, _t: float) -> void:
	var sink := lerpf(0.0, 3.0, press)
	_rbox(ci, Rect2(5, 7, 54, 52), OUTLINE, 3)
	_rbox(ci, Rect2(6, 8, 52, 50), PIT, 2)
	_block(ci, Rect2(8, 8 + sink, 48, 42), 6.0 - sink, STONE, STONE_DARK, 2)
	# Chipped corners and a few cracks.
	ci.draw_line(Vector2(12, 14 + sink), Vector2(18, 18 + sink), STONE_DARK, 1.0)
	ci.draw_line(Vector2(50, 42 + sink), Vector2(45, 38 + sink), STONE_DARK, 1.0)
	var rune := channel_color if on else Color("4a443c")
	var c := Vector2(32, 29 + sink)
	var lines := [[Vector2(0, -12), Vector2(0, 12)], [Vector2(0, -12), Vector2(-9, -3)], [Vector2(0, -12), Vector2(9, -3)],
		[Vector2(-8, 4), Vector2(8, 4)], [Vector2(0, 12), Vector2(-6, 8)], [Vector2(0, 12), Vector2(6, 8)]]
	if on:
		for line: Array in lines:
			ci.draw_line(c + line[0], c + line[1], Color(channel_color, 0.35), 6.0, true)
	for line: Array in lines:
		ci.draw_line(c + line[0], c + line[1], rune, 2.5, true)


func _button_pill(ci: CanvasItem, press: float, on: bool, _t: float) -> void:
	_block(ci, Rect2(6, 14, 52, 34), 5, TOP_DARK, FRONT, 8)
	_rbox(ci, Rect2(11, 19, 42, 22), OUTLINE, 11)
	_rbox(ci, Rect2(12, 20, 40, 20), PIT, 10)
	var lift := lerpf(5.0, 1.0, press)
	var cap := Rect2(13, 21 + (lerpf(0.0, 4.0, press)) - lift + 1, 38, 16)
	_rbox(ci, Rect2(cap.position + Vector2(0, lift), cap.size), channel_color.darkened(0.5), 8)
	_rbox(ci, cap, channel_color if on else channel_color.darkened(0.3), 8, OUTLINE, 1)
	_rbox(ci, Rect2(cap.position + Vector2(5, 3), Vector2(18, 4)), Color(1, 1, 1, 0.4 if on else 0.2), 2)
	_lamp(ci, Vector2(11, 10), on, 2.2)
	_lamp(ci, Vector2(53, 10), on, 2.2)
