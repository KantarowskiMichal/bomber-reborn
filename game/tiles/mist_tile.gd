class_name MistTile
extends Node2D
## A mist hanging over a cell (the level's effect layer, see LevelData): over
## the floor and whatever stands on it, under bombs and players. Purely
## visual - Player works out what being in it does.
##
## - Speed mist: a pale, breezy haze with gusts of wind streaking through
##   (see GameSettings.speed_mist_boost).
## - Poison mist: a sickly green fog rolling slowly, bubbles rising out of
##   it (see GameSettings.poison_mist_time).
## - Daze mist: a violet haze with spirals turning in it (controls turn
##   around inside - see Player.is_dazed).
## - Gas mist: a thick yellow-green gas, wisps curling up out of it (fire
##   sets the whole cloud alight - see Arena.ignite_gas).
## - Storm mist: a dark thundercloud, flickering, sparks crackling (lightning
##   strikes in it - see Arena._update_storms).
##
## Neighbouring mist of the same kind joins into one cloud (TileConnections),
## and the puffs drift in arena space, so a cloud moves as a whole.
##
## Drawn on the GPU (mist_tile.gdshader): a tile draws one rectangle, once,
## and the shader every mist tile shares animates it - a cloud of hundreds
## of tiles costs next to nothing.

const SPEED_COLOR := Color(0.6, 0.95, 1.0)
const POISON_COLOR := Color(0.45, 0.85, 0.15)
const POISON_DARK := Color(0.2, 0.45, 0.05)
const DAZE_COLOR := Color(0.78, 0.45, 1.0)
const GAS_COLOR := Color(0.85, 0.9, 0.25)
const GAS_DARK := Color(0.55, 0.6, 0.1)
const STORM_COLOR := Color(0.32, 0.36, 0.55)
const STORM_DARK := Color(0.08, 0.09, 0.16)
const STORM_SPARK := Color(0.8, 0.9, 1.0)
## Each kind: haze color, haze opacity, breathing speed, drift speed of the
## puffs, and the darker color every other puff takes (or none). In the
## shader's order of kinds.
const LOOKS := {
	LevelData.Tile.SPEED_MIST: [SPEED_COLOR, 0.14, 2.1, 22.0, null],
	LevelData.Tile.POISON_MIST: [POISON_COLOR, 0.2, 1.3, 6.0, POISON_DARK],
	LevelData.Tile.DAZE_MIST: [DAZE_COLOR, 0.16, 1.7, 10.0, null],
	LevelData.Tile.GAS_MIST: [GAS_COLOR, 0.22, 0.9, 4.0, GAS_DARK],
	LevelData.Tile.STORM_MIST: [STORM_COLOR, 0.36, 1.1, 9.0, STORM_DARK],
}
## How far past the tile the puffs can reach (pixels).
const OVERHANG := 8.0
## Over blocks and power-ups' floor, under power-ups, bombs and players.
const Z_INDEX := 1
const MistShader := preload("res://game/tiles/mist_tile.gdshader")

## The mist's LevelData.Tile (see LOOKS).
var kind := LevelData.Tile.SPEED_MIST:
	set(value):
		kind = value
		queue_redraw()
## Which neighbours are the same mist (TileConnections bits).
var neighbors := 0

## The material every mist tile shares.
static var _material: ShaderMaterial


func set_neighbors(mask: int) -> void:
	neighbors = mask
	queue_redraw()


func _ready() -> void:
	z_index = Z_INDEX
	material = shared_material()


func is_poison() -> bool:
	return kind == LevelData.Tile.POISON_MIST


static func shared_material() -> ShaderMaterial:
	if _material:
		return _material
	_material = ShaderMaterial.new()
	_material.shader = MistShader
	var colors := PackedVector3Array()
	var alphas := PackedFloat32Array()
	var breaths := PackedFloat32Array()
	var drifts := PackedFloat32Array()
	var darks := PackedColorArray()
	for look: Array in LOOKS.values():
		colors.append(Vector3(look[0].r, look[0].g, look[0].b))
		alphas.append(look[1])
		breaths.append(look[2])
		drifts.append(look[3])
		darks.append(look[4] if look[4] != null else Color(0, 0, 0, 0))
	_material.set_shader_parameter("haze_color", colors)
	_material.set_shader_parameter("haze_alpha", alphas)
	_material.set_shader_parameter("breath_speed", breaths)
	_material.set_shader_parameter("drift_speed", drifts)
	_material.set_shader_parameter("dark_color", darks)
	_material.set_shader_parameter("spark_color", Vector3(STORM_SPARK.r, STORM_SPARK.g, STORM_SPARK.b))
	return _material


## One rectangle over the tile (and a little past it, for the puffs); its UV
## tells the shader the joined sides and the kind.
func _draw() -> void:
	var size := float(Grid.TILE_SIZE)
	var area := Rect2(-Vector2.ONE * OVERHANG, Vector2.ONE * (size + OVERHANG * 2.0))
	var data := Vector2(neighbors & 15, maxi(LOOKS.keys().find(kind), 0))
	draw_primitive(PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end,
		Vector2(area.position.x, area.end.y)]), PackedColorArray([Color.WHITE]),
		PackedVector2Array([data, data, data, data]))
