class_name BrazierFlame
extends Node2D

## Flickering brazier flame: cel-shaded brazier_flame shader quad + optional PointLight2D flicker.
## Drop it on top of any brazier / torch prop. The base of the flame sits at this node's origin.

@export var flame_size: Vector2 = Vector2(96.0, 150.0)
@export var seed_value: float = 0.0
@export var light_energy: float = 0.85
@export var light_color: Color = Color(1.0, 0.55, 0.18, 1.0)
@export var enable_light: bool = true

var _sprite: Sprite2D = null
var _light: PointLight2D = null
var _t: float = 0.0


func _ready() -> void:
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
		_light.texture = FxMaterials.soft_dot_texture()
		_light.texture_scale = 5.0
		_light.color = light_color
		_light.energy = light_energy
		_light.position = Vector2(0.0, -flame_size.y * 0.45)
		add_child(_light)
	_t = randf() * 10.0


func _process(delta: float) -> void:
	if _light == null:
		return
	_t += delta
	var n: float = 0.5 + 0.5 * sin(_t * 9.3) * sin(_t * 5.1 + 1.7)
	_light.energy = light_energy * (0.78 + 0.32 * n)
