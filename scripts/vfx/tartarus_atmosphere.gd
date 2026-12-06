class_name TartarusAtmosphere
extends Node2D

## Drifting underworld air, tuned per biome: embers, ash flecks, low wisps (Styx mist or volcanic
## heat) and fine dust motes. Four CPU particle layers (<= 140 particles) re-centred on the camera
## every frame. Everything is tiny or faint so the hero, telegraphs and projectiles keep priority.

const AREA_SIZE: Vector2 = Vector2(2800.0, 1700.0)
## Mist wisps spawn on a ring this far from the screen centre (the protagonist) and drift only ~200 px, so
## they stay peripheral and never hover over the hero's chest.
const WISP_RING_RADIUS: float = 780.0
## At or below this atmosphere intensity the drifting wisps are suppressed entirely.
const MIST_MIN_INTENSITY: float = 0.3

## biome -> counts (embers, ash, wisps, motes), tints (ember, ash, wisp, mote), wisp rise speed
const BIOMES: Dictionary = {
	"tartarus": [[30, 30, 14, 34], [Color(1.0, 0.52, 0.14), Color(0.58, 0.55, 0.6, 0.42), Color(0.25, 1.0, 0.62, 0.045), Color(0.55, 1.0, 0.76, 0.45)], 4.0],
	"asphodel": [[34, 40, 14, 8], [Color(0.78, 0.28, 0.06), Color(0.30, 0.22, 0.22, 0.55), Color(0.75, 0.24, 0.10, 0.028), Color(1.0, 0.7, 0.35, 0.28)], 30.0],
	"sanctum": [[4, 8, 9, 58], [Color(1.0, 0.82, 0.42), Color(0.85, 0.9, 0.8, 0.35), Color(0.35, 1.0, 0.88, 0.03), Color(1.0, 0.9, 0.55, 0.7)], 3.0],
	"hub": [[18, 8, 0, 52], [Color(1.0, 0.6, 0.2), Color(0.5, 0.42, 0.45, 0.35), Color(0.6, 0.4, 1.0, 0.02), Color(1.0, 0.76, 0.46, 0.55)], 2.0],
	"fury": [[36, 38, 14, 20], [Color(1.0, 0.36, 0.34), Color(0.5, 0.42, 0.62, 0.45), Color(0.66, 0.3, 1.0, 0.045), Color(0.85, 0.6, 1.0, 0.45)], 5.0],
}

@export var follow_camera: bool = true
## Above the painted floor and decals, below the actors.
@export var wisp_z_index: int = 4
@export var fleck_z_index: int = 30

var _embers: CPUParticles2D = null
var _ash: CPUParticles2D = null
var _wisps: CPUParticles2D = null
var _motes: CPUParticles2D = null
var _biome: String = "tartarus"
var _intensity: float = 1.0


func _ready() -> void:
	# Wisp alpha stays <= 0.045 per particle, so additive overlap never builds past a faint haze.
	_wisps = _make_layer("DriftingWisps", 1, 11.0)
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
	_wisps.color_ramp = _soft_mist_ramp()

	_ash = _make_layer("DriftingAsh", 1, 9.0)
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
	_ash.color_ramp = _bell_ramp()

	_embers = _make_layer("WarmEmbers", 1, 7.0)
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
	_embers.color_ramp = _ember_ramp()

	_motes = _make_layer("DustMotes", 1, 8.0)
	_motes.texture = FxMaterials.soft_dot_texture()
	_motes.material = FxMaterials.additive_material()
	_motes.z_index = fleck_z_index
	_motes.direction = Vector2(1.0, 0.2)
	_motes.spread = 180.0
	_motes.initial_velocity_min = 3.0
	_motes.initial_velocity_max = 14.0
	_motes.gravity = Vector2(1.5, -2.0)
	_motes.scale_amount_min = 0.035
	_motes.scale_amount_max = 0.085
	_motes.color_ramp = _bell_ramp()
	EventBus.chamber_entered.connect(_on_chamber_entered)
	set_biome(_biome)
	_recenter()


func _process(_delta: float) -> void:
	if follow_camera:
		_recenter()


## Scales particle counts (0..1.5). Changing the amount restarts the layer, so call it rarely.
func set_intensity(factor: float) -> void:
	_intensity = clampf(factor, 0.0, 1.5)
	_apply()


## Retints and repopulates the air for a chamber biome.
func set_biome(biome: String) -> void:
	_biome = biome if BIOMES.has(biome) else "tartarus"
	_apply()


func _apply() -> void:
	if _motes == null:
		return
	var counts: Array = BIOMES[_biome][0]
	var tints: Array = BIOMES[_biome][1]
	var rise: float = BIOMES[_biome][2]
	var ember: Color = tints[0]
	_embers.color = Color(ember.r * 1.4, ember.g * 1.4, ember.b * 1.4, 0.9)
	_ash.color = tints[1]
	_wisps.color = tints[2]
	_wisps.gravity = Vector2(0.0, -rise)
	_motes.color = tints[3]
	var layers: Array[CPUParticles2D] = [_embers, _ash, _wisps, _motes]
	for i: int in layers.size():
		var count := int(float(counts[i]) * _intensity)
		var on := count > 0 and (layers[i] != _wisps or _intensity > MIST_MIN_INTENSITY)
		# Assigning `amount` restarts a layer, so a chamber with the same air leaves it drifting.
		if layers[i].amount != maxi(count, 1):
			layers[i].amount = maxi(count, 1)
		layers[i].emitting = on
		layers[i].visible = on


func _on_chamber_entered(_chamber_id: String, chamber_number: int, _display_name: String) -> void:
	set_biome(StyxChamberData.biome(chamber_number))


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
