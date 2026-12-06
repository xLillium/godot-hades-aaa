class_name StyxDepth
extends Node2D

const PIGMENT := preload("res://scripts/world/depth_pigment.gdshader")
var volcanic: bool
var biome: String


func _ready() -> void:
	show_behind_parent = true
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var glaze := ShaderMaterial.new()
	glaze.shader = PIGMENT
	glaze.set_shader_parameter("molten", volcanic)
	material = glaze


## One continuous painted surface is visible through every opening in the floor.
func _draw() -> void:
	var tile := AssetRegistry.get_texture("tiles/tile_asphodel_lava.png" if volcanic else "tiles/tile_styx_abyss.png")
	var size_px := Vector2(ChamberBuilder.PAINT_SIZE) * ChamberBuilder.BAKE_WORLD_SCALE
	var sea := Rect2(-size_px * 0.5, size_px)
	var corners := PackedVector2Array([sea.position, Vector2(sea.end.x, sea.position.y), sea.end, Vector2(sea.position.x, sea.end.y)])
	var uv := PackedVector2Array()
	var repeat_size := Vector2(706, 412) if volcanic else Vector2(932, 554)
	for p: Vector2 in corners:
		uv.append(Vector2(p.x + 0.23 * p.y, p.y) / repeat_size)
	var tint := Color(0.88, 0.80, 0.78) if volcanic else Color("#cddafa")
	if biome == "sanctum":
		tint = Color(0.81, 1.06, 1.23)
	draw_polygon(corners, PackedColorArray([tint]), uv, tile)
