class_name TartarusAtmosphere
extends Node2D

## Drifting Tartarus air: warm embers, grey ash flecks and slow emerald Styx wisps.
## Three CPU particle layers (<= 85 particles total) re-centred on the camera every frame, so the
## whole chamber always feels alive without costing frame time. Embers are tiny and ash is dim so
## the protagonist, telegraphs and projectiles keep priority.

const AREA_SIZE: Vector2 = Vector2(2800.0, 1700.0)
## Peak (feathered, radial) alpha of a single mist wisp; additive layers never stack past a faint haze.
const WISP_PEAK_ALPHA: float = 0.045
## Mist wisps spawn on a ring this far from the screen centre (the protagonist) and drift only ~200 px, so
## they stay peripheral and never hover over the hero's chest.
const WISP_RING_RADIUS: float = 780.0
## At or below this atmosphere intensity (the Hub) the green Tartarus mist is suppressed entirely.
const MIST_MIN_INTENSITY: float = 0.3

@export var follow_camera: bool = true
@export var ember_amount: int = 40
@export var ash_amount: int = 30
@export var wisp_amount: int = 14
@export var wisp_tint: Color = Color(0.25, 1.0, 0.62, 1.0)
@export var ember_tint: Color = Color(1.0, 0.52, 0.14, 1.0)
@export var wisp_z_index: int = -35
@export var fleck_z_index: int = 30

var _embers: CPUParticles2D = null
var _ash: CPUParticles2D = null
var _wisps: CPUParticles2D = null


func _ready() -> void:
	_wisps = _make_layer("EmeraldWisps", wisp_amount, 11.0)
	_wisps.texture = FxMaterials.soft_dot_texture()
	_wisps.material = FxMaterials.additive_material()
	_wisps.z_index = wisp_z_index
	_wisps.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	_wisps.emission_sphere_radius = WISP_RING_RADIUS
	_wisps.direction = Vector2(1.0, -0.25)
	_wisps.spread = 180.0
	_wisps.initial_velocity_min = 5.0
	_wisps.initial_velocity_max = 18.0
	_wisps.gravity = Vector2(0.0, -4.0)
	# delicate, varied feathered wisps: soft radial alpha peaks at <= 0.20 and sizes stay small and
	# spread out, so the mist adds depth without ever merging into an opaque green blob
	_wisps.scale_amount_min = 1.1
	_wisps.scale_amount_max = 3.4
	_wisps.scale_amount_curve = _wisp_size_curve()
	_wisps.color = Color(wisp_tint.r, wisp_tint.g, wisp_tint.b, WISP_PEAK_ALPHA)
	_wisps.color_ramp = _soft_mist_ramp()

	_ash = _make_layer("DriftingAsh", ash_amount, 9.0)
	_ash.texture = FxMaterials.soft_dot_texture()
	_ash.z_index = fleck_z_index
	_ash.direction = Vector2(0.6, 1.0)
	_ash.spread = 35.0
	_ash.initial_velocity_min = 10.0
	_ash.initial_velocity_max = 34.0
	_ash.gravity = Vector2(6.0, 4.0)
	_ash.angular_velocity_min = -40.0
	_ash.angular_velocity_max = 40.0
	_ash.scale_amount_min = 0.07
	_ash.scale_amount_max = 0.16
	_ash.color = Color(0.58, 0.55, 0.6, 0.42)
	_ash.color_ramp = _bell_ramp()

	_embers = _make_layer("WarmEmbers", ember_amount, 7.0)
	_embers.texture = FxMaterials.soft_dot_texture()
	_embers.material = FxMaterials.additive_material()
	_embers.z_index = fleck_z_index
	_embers.direction = Vector2(0.25, -1.0)
	_embers.spread = 28.0
	_embers.initial_velocity_min = 26.0
	_embers.initial_velocity_max = 78.0
	_embers.gravity = Vector2(10.0, -14.0)
	_embers.damping_min = 0.0
	_embers.damping_max = 6.0
	_embers.scale_amount_min = 0.05
	_embers.scale_amount_max = 0.13
	_embers.color = Color(ember_tint.r * 1.4, ember_tint.g * 1.4, ember_tint.b * 1.4, 0.9)
	_embers.color_ramp = _ember_ramp()
	_recenter()


func _process(_delta: float) -> void:
	if follow_camera:
		_recenter()


## Scales particle counts (0..1.5). Changing the amount restarts the layer, so call it rarely.
func set_intensity(factor: float) -> void:
	var f: float = clampf(factor, 0.0, 1.5)
	if _embers != null:
		_embers.amount = maxi(int(float(ember_amount) * f), 1)
	if _ash != null:
		_ash.amount = maxi(int(float(ash_amount) * f), 1)
	if _wisps != null:
		_wisps.amount = maxi(int(float(wisp_amount) * f), 1)
		var mist_on: bool = f > MIST_MIN_INTENSITY
		_wisps.emitting = mist_on
		_wisps.visible = mist_on


func _recenter() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var inv: Transform2D = vp.get_canvas_transform().affine_inverse()
	global_position = inv * (vp.get_visible_rect().size * 0.5)


func _make_layer(layer_name: String, count: int, life: float) -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.name = layer_name
	p.amount = maxi(count, 1)
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = AREA_SIZE * 0.5
	p.emitting = true
	add_child(p)
	return p


func _bell_ramp() -> Gradient:
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	return g


## Slow ease-in / ease-out so each wisp breathes in and out of existence at <= 0.2 alpha.
func _soft_mist_ramp() -> Gradient:
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	return g


## Wisps swell gently over their life (0.7x -> 1.0x) so sizes keep varying across the layer.
func _wisp_size_curve() -> Curve:
	var c: Curve = Curve.new()
	c.add_point(Vector2(0.0, 0.7))
	c.add_point(Vector2(1.0, 1.0))
	return c


func _ember_ramp() -> Gradient:
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1.0, 0.95, 0.8, 1), Color(1.0, 0.45, 0.2, 0.8), Color(0.6, 0.1, 0.05, 0)])
	return g
