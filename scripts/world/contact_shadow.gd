class_name StyxContactShadow
extends Sprite2D

## All feet and urns share one ground-plane texture outside actor Y sorting.
static var _disc: GradientTexture2D


func _init(radius: float = 20.0, violet_pool: bool = false) -> void:
	if _disc == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.50, 0.78, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.21), Color(1, 1, 1, 0.0)])
		_disc = GradientTexture2D.new()
		_disc.width = 64
		_disc.height = 64
		_disc.fill = GradientTexture2D.FILL_RADIAL
		_disc.fill_from = Vector2(0.5, 0.5)
		_disc.fill_to = Vector2(1.0, 0.5)
		_disc.gradient = ramp
	texture = _disc
	scale = Vector2(1.0, 0.37) * (radius / 32.0)
	rotation = -0.07
	position.y = 1.0
	self_modulate = Color("#0a0814")
	z_as_relative = false
	z_index = 3
	if violet_pool:
		var glow := Sprite2D.new()
		glow.texture = _disc
		glow.self_modulate = Color("#713da075")
		glow.scale = Vector2(1.95, 2.45)
		glow.show_behind_parent = true
		add_child(glow)
