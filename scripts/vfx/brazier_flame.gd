class_name BrazierFlame
extends Node2D

## Flickering brazier flame: cel-shaded brazier_flame shader quad + optional PointLight2D flicker.
## Drop it on top of any brazier / torch prop. The base of the flame sits at this node's origin.
## The light has no shadow polygons and only reaches items on `light_cull_mask`, so it rakes the
## normal-mapped stone without washing over actors or telegraphs.

const LIGHT_TEXTURE_SIZE: int = 256

@export var flame_size: Vector2 = Vector2(96.0, 150.0)
@export var seed_value: float = 0.0
@export var light_energy: float = 0.85
@export var light_color: Color = Color(1.0, 0.55, 0.18, 1.0)
@export var enable_light: bool = true
@export var enable_flame: bool = true
@export var light_radius: float = 120.0
## Height above the floor plane: low values graze the bevels harder.
@export var light_height: float = 70.0
## Vertical squash of the pool so it lies on the isometric floor.
@export var light_squash: float = 0.62
## Light position relative to the flame. INF keeps it just below the flame tip.
@export var light_offset: Vector2 = Vector2.INF
@export var light_cull_mask: int = 1

static var _light_texture: GradientTexture2D = null

var _sprite: Sprite2D = null
var _light: PointLight2D = null
var _light_home: Vector2 = Vector2.ZERO
var _t: float = 0.0


## Crisp soft radial falloff shared by every brazier and combat bounce light.
static func light_texture() -> GradientTexture2D:
	if _light_texture == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.18, 0.42, 0.68, 0.86, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.82), Color(1, 1, 1, 0.44),
				Color(1, 1, 1, 0.15), Color(1, 1, 1, 0.035), Color(1, 1, 1, 0.0)])
		_light_texture = GradientTexture2D.new()
		_light_texture.width = LIGHT_TEXTURE_SIZE
		_light_texture.height = LIGHT_TEXTURE_SIZE
		_light_texture.gradient = ramp
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
	return _light_texture


func _ready() -> void:
	if enable_flame:
		_sprite = Sprite2D.new()
		_sprite.name = "FlameQuad"
		_sprite.texture = FxMaterials.white_texture()
		_sprite.scale = Vector2(flame_size.x / 8.0, flame_size.y / 8.0)
		_sprite.position = Vector2(0.0, -flame_size.y * 0.5 + flame_size.y * 0.08)
		var mat: ShaderMaterial = AssetRegistry.make_shader_material("brazier_flame")
		if mat != null:
			mat.set_shader_parameter("seed", seed_value if seed_value != 0.0 else float(get_instance_id() % 53))
			_sprite.material = mat
		add_child(_sprite)
	if enable_light:
		_light = PointLight2D.new()
		_light.name = "FlameLight"
		_light.texture = light_texture()
		_light.texture_scale = light_radius * 2.0 / LIGHT_TEXTURE_SIZE
		_light.scale = Vector2(1.0, light_squash)
		_light.color = light_color
		_light.energy = light_energy
		_light.height = light_height
		_light.range_item_cull_mask = light_cull_mask
		_light_home = Vector2(0.0, -flame_size.y * 0.45) if light_offset == Vector2.INF else light_offset
		_light.position = _light_home
		add_child(_light)
	_t = fposmod(seed_value * 1.37, 10.0) if seed_value != 0.0 else randf() * 10.0
	set_process(_light != null)


func _process(delta: float) -> void:
	_t += delta
	var n: float = 0.5 + 0.5 * sin(_t * 9.3) * sin(_t * 5.1 + 1.7)
	var gutter: float = sin(_t * 2.3 + 0.6) * sin(_t * 13.7)
	_light.energy = light_energy * (0.84 + 0.24 * n + 0.07 * gutter)
	# A wandering flame shifts the grazing angle, so the bevel highlights crawl.
	_light.position = _light_home + Vector2(sin(_t * 7.1) * 2.6 + sin(_t * 12.9) * 1.2, cos(_t * 5.7) * 1.8)
