class_name StyxContactShadow
extends Sprite2D

## All feet and urns share one ground-plane texture outside actor Y sorting.
static var _disc: GradientTexture2D


func _init(radius: float = 20.0) -> void:
	if _disc == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.32, 0.72, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0.68), Color(1, 1, 1, 0.63), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.0)])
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
	self_modulate = Color("#05060b")
	z_as_relative = false
	z_index = 1
