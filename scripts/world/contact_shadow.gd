class_name StyxContactShadow
extends Sprite2D

## All feet and urns share one ground-plane texture outside actor Y sorting.
static var _disc: GradientTexture2D
const FOOTPRINT_SCALE := Vector2(1.0, 0.44)


func _init(radius: float = 20.0) -> void:
	if _disc == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.50, 0.78, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0.68), Color(1, 1, 1, 0.60), Color(1, 1, 1, 0.23), Color(1, 1, 1, 0.0)])
		_disc = GradientTexture2D.new()
		_disc.width = 64
		_disc.height = 64
		_disc.fill = GradientTexture2D.FILL_RADIAL
		_disc.fill_from = Vector2(0.5, 0.5)
		_disc.fill_to = Vector2(1.0, 0.5)
		_disc.gradient = ramp
	texture = _disc
	scale = FOOTPRINT_SCALE * (radius / 32.0)
	rotation = -0.07
	position.y = 1.0
	self_modulate = Color("#0a0814")
	z_as_relative = false
	z_index = 3
