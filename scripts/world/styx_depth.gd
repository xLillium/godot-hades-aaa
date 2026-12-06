class_name StyxDepth
extends Node2D

## The live liquid layer under the baked floor. The bake leaves open water and lava
## transparent, so this single quad animates through every opening.

const PIGMENT := preload("res://scripts/world/depth_pigment.gdshader")
var volcanic: bool
var biome: String
var room_index: int
var hero_pit: Vector2
var hero_strength: float = 0.0
var linear_canvas: bool = true


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var glaze := ShaderMaterial.new()
	glaze.shader = PIGMENT
	glaze.set_shader_parameter("linear_canvas", linear_canvas)
	glaze.set_shader_parameter("molten", volcanic)
	glaze.set_shader_parameter("elysium", biome == "sanctum")
	glaze.set_shader_parameter("shore_extent", StyxChamberData.HALF * 11.0)
	glaze.set_shader_parameter("slag_offset", Vector2(181, -327) if room_index == 3 else Vector2(-264, 92))
	glaze.set_shader_parameter("hero_pit", hero_pit)
	glaze.set_shader_parameter("hero_strength", hero_strength)
	var fog := Vector3(0.07, 0.27, 0.24)
	var fog_amount := 0.55
	match biome:
		"hub":
			fog = Vector3(0.12, 0.11, 0.22)
			fog_amount = 0.42
		"sanctum":
			fog = Vector3(0.13, 0.33, 0.35)
			fog_amount = 0.34
			glaze.set_shader_parameter("deep_water", Vector3(0.035, 0.17, 0.22))
			glaze.set_shader_parameter("shoal_water", Vector3(0.08, 0.35, 0.35))
		"fury":
			fog = Vector3(0.20, 0.10, 0.30)
		"asphodel":
			fog_amount = 0.26
	glaze.set_shader_parameter("abyss_mist", fog)
	glaze.set_shader_parameter("mist_amount", fog_amount)
	material = glaze


## One continuous painted surface is visible through every opening in the floor.
func _draw() -> void:
	var size_px := Vector2(ChamberBuilder.PAINT_SIZE) * ChamberBuilder.BAKE_WORLD_SCALE
	var sea := Rect2(-size_px * 0.5, size_px)
	var corners := PackedVector2Array([sea.position, Vector2(sea.end.x, sea.position.y), sea.end, Vector2(sea.position.x, sea.end.y)])
	var uv := PackedVector2Array()
	var repeat_size := Vector2(910, 536) if volcanic else Vector2(932, 554)
	for p: Vector2 in corners:
		uv.append(Vector2(p.x + 0.23 * p.y, p.y) / repeat_size)
	if biome == "sanctum":
		draw_polygon(corners, PackedColorArray([Color.WHITE]), uv)
		return
	var tile := AssetRegistry.get_texture("tiles/tile_asphodel_lava.png" if volcanic else "tiles/tile_styx_abyss.png")
	var tint := Color.WHITE if volcanic else Color("#cddafa")
	draw_polygon(corners, PackedColorArray([tint]), uv, tile)
