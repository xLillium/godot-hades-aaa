class_name StyxContactShadow
extends Sprite2D

## All feet and urns share one ground-plane texture outside actor Y sorting.
## Two layers: a broad soft penumbra (this sprite) and a tight umbra core
## that leans toward the weight-bearing foot. Actor rigs drive both through
## track(), which eases every channel so stance swaps never pop the contact.
static var _disc: GradientTexture2D
static var _core_disc: GradientTexture2D
const FOOTPRINT_SCALE := Vector2(1.0, 0.44)
const GROUND_TOLERANCE := 12.0

var grounded: bool = true
var _core: Sprite2D
var _tracked: bool = false
var _base_alpha: float = 1.0


func _init(radius: float = 20.0) -> void:
	if _disc == null:
		_disc = _make_disc(PackedFloat32Array([0.0, 0.42, 0.74, 1.0]), PackedColorArray([Color(1, 1, 1, 0.52), Color(1, 1, 1, 0.46), Color(1, 1, 1, 0.17), Color(1, 1, 1, 0.0)]))
		_core_disc = _make_disc(PackedFloat32Array([0.0, 0.38, 0.70, 1.0]), PackedColorArray([Color(1, 1, 1, 0.50), Color(1, 1, 1, 0.40), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.0)]))
	texture = _disc
	scale = FOOTPRINT_SCALE * (radius / 32.0)
	rotation = -0.07
	position.y = 1.0
	self_modulate = Color("#0a0814")
	z_as_relative = false
	z_index = 3
	_core = Sprite2D.new()
	_core.texture = _core_disc
	_core.scale = Vector2(0.58, 0.62)
	_core.self_modulate = Color("#06040c")
	add_child(_core)


static func _make_disc(offsets: PackedFloat32Array, colors: PackedColorArray) -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = offsets
	ramp.colors = colors
	var disc := GradientTexture2D.new()
	disc.width = 64
	disc.height = 64
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.gradient = ramp
	return disc


## Ease the contact toward a stance. `lift` (0..1) is how far the body has left
## the floor: the umbra tightens and fades first, the penumbra spreads.
## `weight` (-1..1) leans the umbra toward the rear (-) or lead (+) boot.
func track(target_position: Vector2, target_rotation: float, target_scale: Vector2, target_alpha: float, lift: float, weight: float, delta: float) -> void:
	var rate := 1.0 - exp(-30.0 * maxf(delta, 0.0))
	if not _tracked:
		rate = 1.0
		_tracked = true
	position = position.lerp(target_position, rate)
	rotation = lerp_angle(rotation, target_rotation, rate)
	var spread := 1.0 + 0.18 * clampf(lift, 0.0, 1.0)
	scale = scale.lerp(target_scale * spread, rate)
	_base_alpha = lerpf(_base_alpha, clampf(target_alpha, 0.0, 1.0), rate)
	modulate.a = _base_alpha
	var lifted := clampf(lift, 0.0, 1.0)
	_core.position = _core.position.lerp(Vector2(clampf(weight, -1.0, 1.0) * 13.0, 0.0), rate)
	_core.scale = _core.scale.lerp(Vector2(0.58, 0.62) * (1.0 - 0.38 * lifted), rate)
	_core.modulate.a = lerpf(_core.modulate.a, 1.0 - 0.75 * lifted, rate)
	grounded = absf(position.y) <= GROUND_TOLERANCE and modulate.a > 0.05
