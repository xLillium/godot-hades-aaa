class_name StyxContactShadow
extends Sprite2D

## All feet and urns share one ground-plane texture outside actor Y sorting.
## Three layers: a broad soft penumbra (this sprite), a tight crisp umbra core
## that leans toward the weight-bearing foot, and (for actors that report a
## caster height) an angled isometric cast shadow thrown away from the key
## light. Actor rigs drive all three through track(), which eases every
## channel so stance swaps never pop the contact.
static var _disc: GradientTexture2D
static var _core_disc: GradientTexture2D
static var _cast_disc: GradientTexture2D
const FOOTPRINT_SCALE := Vector2(1.0, 0.44)
const GROUND_TOLERANCE := 12.0
## Key light hangs up-left of the room, so bodies throw shadow down-right.
const CAST_DIRECTION := Vector2(0.88, 0.47)
const CAST_LENGTH := 0.46
const CAST_ALPHA := 0.38
const CORE_SCALE := Vector2(0.52, 0.56)

var grounded: bool = true
var _core: Sprite2D
var _cast: Sprite2D
var _tracked: bool = false
var _base_alpha: float = 1.0
var _caster_height: float = 0.0
var _cast_xform: Transform2D = Transform2D.IDENTITY


func _init(radius: float = 20.0) -> void:
	if _disc == null:
		# Richer, crisper contact: ~0.68 penumbra peak with a tighter falloff edge.
		_disc = _make_disc(PackedFloat32Array([0.0, 0.46, 0.78, 1.0]), PackedColorArray([Color(1, 1, 1, 0.68), Color(1, 1, 1, 0.60), Color(1, 1, 1, 0.20), Color(1, 1, 1, 0.0)]))
		_core_disc = _make_disc(PackedFloat32Array([0.0, 0.48, 0.70, 1.0]), PackedColorArray([Color(1, 1, 1, 0.84), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0)]))
		_cast_disc = _make_disc(PackedFloat32Array([0.0, 0.30, 0.68, 1.0]), PackedColorArray([Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.48), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.0)]))
	texture = _disc
	scale = FOOTPRINT_SCALE * (radius / 32.0)
	rotation = -0.07
	position.y = 1.0
	self_modulate = Color("#0a0814")
	z_as_relative = false
	z_index = 3
	_cast = Sprite2D.new()
	_cast.name = "CastShadow"
	_cast.texture = _cast_disc
	_cast.self_modulate = Color("#07050d")
	_cast.show_behind_parent = true
	_cast.visible = false
	add_child(_cast)
	_core = Sprite2D.new()
	_core.name = "ContactCore"
	_core.texture = _core_disc
	_core.scale = CORE_SCALE
	_core.self_modulate = Color("#040309")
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


## Enables the directional cast shadow for a standing figure of `height` px.
func set_caster_height(height: float) -> void:
	_caster_height = maxf(height, 0.0)
	_cast.visible = _caster_height > 1.0


## Ease the contact toward a stance. `lift` (0..1) is how far the body has left
## the floor: the umbra tightens and fades first, the penumbra spreads, and the
## cast shadow slides further from the feet and softens.
## `weight` (-1..1) leans the umbra toward the rear (-) or lead (+) boot.
func track(target_position: Vector2, target_rotation: float, target_scale: Vector2, target_alpha: float, lift: float, weight: float, delta: float) -> void:
	var rate := 1.0 - exp(-30.0 * maxf(delta, 0.0))
	if not _tracked:
		rate = 1.0
		_tracked = true
	position = position.lerp(target_position, rate)
	rotation = lerp_angle(rotation, target_rotation, rate)
	var lifted := clampf(lift, 0.0, 1.0)
	var spread := 1.0 + 0.18 * lifted
	scale = scale.lerp(target_scale * spread, rate)
	_base_alpha = lerpf(_base_alpha, clampf(target_alpha, 0.0, 1.0), rate)
	modulate.a = _base_alpha
	_core.position = _core.position.lerp(Vector2(clampf(weight, -1.0, 1.0) * 13.0, 0.0), rate)
	_core.scale = _core.scale.lerp(CORE_SCALE * (1.0 - 0.38 * lifted), rate)
	_core.modulate.a = lerpf(_core.modulate.a, 1.0 - 0.75 * lifted, rate)
	if _cast.visible:
		_place_cast(lifted, rate)
	grounded = absf(position.y) <= GROUND_TOLERANCE and modulate.a > 0.05


func _place_cast(lifted: float, rate: float) -> void:
	# Lay an elongated ellipse along the light direction in the rig's space,
	# its near end tucked under the feet, then express it in this (scaled,
	# rotated) sprite's local frame. Pure value types: no per-tick allocation.
	var dir := CAST_DIRECTION.normalized()
	var width_px := absf(scale.x) * 64.0
	var length := _caster_height * CAST_LENGTH * (1.0 + 0.35 * lifted)
	var reach := length * 0.5 - width_px * 0.18 + 10.0 * lifted
	var size := Vector2(length / 64.0, maxf(width_px * 0.62, 12.0) / 64.0 * (1.0 - 0.2 * lifted))
	var want := Transform2D(dir.angle(), size, 0.0, position + dir * reach)
	_cast_xform = Transform2D(
		_cast_xform.x.lerp(want.x, rate),
		_cast_xform.y.lerp(want.y, rate),
		_cast_xform.origin.lerp(want.origin, rate))
	_cast.transform = transform.affine_inverse() * _cast_xform
	_cast.modulate.a = CAST_ALPHA * (1.0 - 0.45 * lifted)
