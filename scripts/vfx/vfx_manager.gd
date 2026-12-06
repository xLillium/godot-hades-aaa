class_name VfxManager
extends Node2D

## STYXBORN pooled combat VFX + ground-decal manager.
##
## Capped pools (48 transient FX slots, 40 decals) are allocated once in _ready(); nothing is
## instantiated while fighting, so a 15-enemy swarm stays well under budget at >= 120 FPS.
## Everything is driven by EventBus: vfx_requested, decal_requested, wall_slam_triggered,
## projectile_deflected, enemy_killed and player_death_defiance_triggered.
##
## Z layering (readability contract): decals -80 < ground FX -40 < ACTORS (0) < air FX +40.
## All three are exported so the chamber scene can shift them relative to its floor/actor z.
## Slashes/sparks are additive-bright but alpha-governed: the more FX are live, the more the
## newest ones are damped, so the protagonist silhouette and telegraphs always read.

const MAX_FX: int = 48
const MAX_DECALS: int = 40
const ISO_Y: float = 0.72
const DECAL_LIFETIME: float = 22.0
const DECAL_FADE_TIME: float = 6.0
const DECAL_TICK: float = 0.12
const SPARK_AMOUNT: int = 16
const MAX_SAME_EFFECT_PER_FRAME: int = 5
const BOLT_POINTS: int = 9
## Slashes hug the weapon pivot: +6 px forward only, so the razor crescent wraps the hero's body and blade.
const SLASH_FORWARD_OFFSET: float = 6.0
const SLASH_SIZES: PackedFloat32Array = [225.0, 240.0, 275.0]
const SLASH_ARCS: PackedFloat32Array = [155.0, 170.0, 185.0]
const SLASH_LIFE: PackedFloat32Array = [0.12, 0.12, 0.14]
## Painterly explosion sprite: Sakurai impact curve timings and the quiet spawn-rune limits.
const EXPLOSION_LIFE: float = 0.45
const EXPLOSION_TEX_SIZE: float = 512.0
const PORTAL_DIAMETER: float = 115.0
const PORTAL_MAX_ALPHA: float = 0.55
const DECAL_SIZES: PackedFloat32Array = [200.0, 280.0, 220.0, 150.0]
## Cloud / pillar footprints are hard-bounded so no effect can ever become a screen-spanning beam.
const CLOUD_RADIUS: float = 200.0
const PILLAR_MAX_HEIGHT: float = 280.0

const EFFECT_IDS: PackedStringArray = [
	"slash_1", "slash_2", "slash_3", "dash_strike", "hit_spark", "crit_burst", "explosion",
	"doom_drop", "nova_burst", "chain_lightning", "deflect_ripple", "wall_slam", "dash_ghost",
	"dash_burst", "spawn_portal", "boon_burst", "death_defiance", "blade_rift", "tide_wave",
]
const EXTRA_EFFECT_IDS: PackedStringArray = ["enemy_banish"]
const DECAL_IDS: PackedStringArray = ["scorch", "dash_trail", "crack", "bloodstone"]

const SFX_WALL_SLAM: String = "wall_slam"
const SFX_DEFLECT: String = "deflect_chime"
const SFX_ENEMY_DEATH: String = "enemy_death"
const SFX_DEATH_DEFIANCE: String = "death_defiance"

## When true the manager also emits the matching sfx_requested for the four world events it
## subscribes to (wall slam, deflect, enemy death, death defiance). Disable if the combat layer
## already plays those sounds.
@export var emit_event_sfx: bool = true
@export var enable_hdr_2d: bool = true
@export var spawn_atmosphere: bool = true
@export var atmosphere_intensity: float = 1.0
@export var decal_z_index: int = -80
@export var ground_fx_z_index: int = -40
@export var air_fx_z_index: int = 40

class FxSlot extends RefCounted:
	var root: Node2D = null
	var pivot: Node2D = null
	var quad: Sprite2D = null
	var quad2: Sprite2D = null
	var sparks: CPUParticles2D = null
	var bolt: Line2D = null
	var quad_mats: Dictionary = {}
	var quad2_mat: ShaderMaterial = null
	var active: bool = false
	var age: float = 0.0
	var life: float = 0.3
	var effect_id: String = ""
	var ghost: bool = false
	var painterly: bool = false
	var paint_base_scale: float = 1.0
	var paint_rot: float = 0.0
	var paint_spin: float = 0.0
	var paint_tint: Color = Color.WHITE
	var pulse_alpha: float = 0.0
	var bolt_timer: float = 0.0
	var bolt_target: Vector2 = Vector2.ZERO

var _slots: Array[FxSlot] = []
var _decal_pivots: Array[Node2D] = []
var _decal_sprites: Array[Sprite2D] = []
var _decal_mats: Array[ShaderMaterial] = []
var _decal_age: PackedFloat32Array = PackedFloat32Array()
var _decal_life: PackedFloat32Array = PackedFloat32Array()
var _decal_cursor: int = 0
var _decal_tick: float = 0.0
var _active_fx: int = 0
var _active_decals: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _frame_marker: int = -1
var _frame_counts: Dictionary = {}
var _slash_flip: float = 1.0
var _atmosphere: TartarusAtmosphere = null
var _fx_root: Node2D = null
var _decal_root: Node2D = null


func _ready() -> void:
	_rng.randomize()
	if enable_hdr_2d:
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.use_hdr_2d = true
	_decal_root = Node2D.new()
	_decal_root.name = "Decals"
	add_child(_decal_root)
	_fx_root = Node2D.new()
	_fx_root.name = "TransientFx"
	add_child(_fx_root)
	_prewarm_shared_resources()
	_build_decal_pool()
	_build_fx_pool()
	if spawn_atmosphere:
		_atmosphere = TartarusAtmosphere.new()
		_atmosphere.name = "TartarusAtmosphere"
		add_child(_atmosphere)
		_atmosphere.set_intensity(atmosphere_intensity)
	EventBus.vfx_requested.connect(_on_vfx_requested)
	EventBus.decal_requested.connect(_on_decal_requested)
	EventBus.wall_slam_triggered.connect(_on_wall_slam_triggered)
	EventBus.projectile_deflected.connect(_on_projectile_deflected)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.player_death_defiance_triggered.connect(_on_death_defiance)
	EventBus.run_started.connect(clear_all)
	set_process(false)


# ------------------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------------------
## Disciplined HDR bloom for the 2D pipeline: only values brighter than 1.15 (slash cores, flame
## cores, telegraph edges) bloom, at a restrained 0.55 intensity.
static func configure_hdr_environment(env: Environment) -> void:
	if env == null:
		return
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.15
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_luminance_cap = 6.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.4)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.08


static func make_hdr_environment() -> Environment:
	var env: Environment = Environment.new()
	configure_hdr_environment(env)
	return env


func get_active_fx_count() -> int:
	return _active_fx


func get_active_decal_count() -> int:
	return _active_decals


func supports_effect(effect_id: String) -> bool:
	return EFFECT_IDS.has(effect_id) or EXTRA_EFFECT_IDS.has(effect_id)


func clear_all() -> void:
	for slot: FxSlot in _slots:
		_release(slot)
	for i: int in range(MAX_DECALS):
		_decal_pivots[i].visible = false
		_decal_age[i] = 0.0
		_decal_life[i] = 0.0
	_active_decals = 0
	set_process(false)


func _normalize_effect_id(effect_id: String) -> String:
	match effect_id:
		"slash_arc":
			return "slash_1"
		"nova":
			return "nova_burst"
		"deflect":
			return "deflect_ripple"
		"spawn_telegraph", "telegraph":
			return "spawn_portal"
		"urn_shards":
			return "hit_spark"
		_:
			return effect_id


func spawn(effect_id: String, world_pos: Vector2, direction: Vector2, tint: Color, scale_factor: float) -> void:
	var canonical: String = _normalize_effect_id(effect_id)
	if not supports_effect(canonical):
		return
	effect_id = canonical
	var frame: int = Engine.get_process_frames()
	if frame != _frame_marker:
		_frame_marker = frame
		_frame_counts.clear()
	var seen: int = 0
	if _frame_counts.has(effect_id):
		seen = int(_frame_counts[effect_id])
	if seen >= MAX_SAME_EFFECT_PER_FRAME:
		return
	_frame_counts[effect_id] = seen + 1
	var slot: FxSlot = _acquire_slot()
	if slot == null:
		return
	var dir: Vector2 = direction
	if dir.length_squared() < 0.0001:
		dir = Vector2.RIGHT
	var s: float = clampf(scale_factor, 0.2, 4.0)
	_begin(slot, effect_id)
	slot.root.global_position = world_pos
	_dispatch(slot, effect_id, dir, tint, s)
	_finish_begin(slot)


func spawn_decal(decal_id: String, world_pos: Vector2, rotation_rad: float, tint: Color) -> void:
	var mapped_id: String = "bloodstone" if decal_id == "blood" else decal_id
	var kind: int = _decal_kind(mapped_id)
	if kind < 0:
		return
	var i: int = _decal_cursor
	_decal_cursor = (_decal_cursor + 1) % MAX_DECALS
	if _decal_life[i] <= 0.0 or _decal_age[i] >= _decal_life[i]:
		_active_decals += 1
	var pivot: Node2D = _decal_pivots[i]
	var sprite: Sprite2D = _decal_sprites[i]
	var mat: ShaderMaterial = _decal_mats[i]
	var px: float = DECAL_SIZES[kind] * _rng.randf_range(0.85, 1.2)
	pivot.global_position = world_pos
	pivot.scale = Vector2(1.0, ISO_Y)
	pivot.visible = true
	sprite.rotation = rotation_rad
	sprite.scale = Vector2(px / 8.0, px / 8.0)
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
	mat.set_shader_parameter("fade", 1.0)
	_decal_age[i] = 0.0
	_decal_life[i] = DECAL_LIFETIME * _rng.randf_range(0.85, 1.15)
	set_process(true)


# ------------------------------------------------------------------------------------------
# Pools
# ------------------------------------------------------------------------------------------
## Builds every texture, curve, gradient and pooled material once, up front. Nothing after _ready()
## (spawn / _dispatch / _process) allocates a ShaderMaterial or Texture while fighting.
func _prewarm_shared_resources() -> void:
	FxMaterials.prewarm()


func _build_decal_pool() -> void:
	_decal_age.resize(MAX_DECALS)
	_decal_life.resize(MAX_DECALS)
	for i: int in range(MAX_DECALS):
		var pivot: Node2D = Node2D.new()
		pivot.name = "Decal_%d" % i
		pivot.visible = false
		pivot.z_as_relative = false
		pivot.z_index = decal_z_index
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = FxMaterials.white_texture()
		var mat: ShaderMaterial = AssetRegistry.make_shader_material("ground_decal")
		if mat != null:
			sprite.material = mat
		pivot.add_child(sprite)
		_decal_root.add_child(pivot)
		_decal_pivots.append(pivot)
		_decal_sprites.append(sprite)
		_decal_mats.append(mat)
		_decal_age[i] = 0.0
		_decal_life[i] = 0.0


func _build_fx_pool() -> void:
	var shader_names: PackedStringArray = ["slash_smear", "telegraph_ring", "boon_light_shaft", "hit_flash", "fire_cloud", "impact_sword"]
	for i: int in range(MAX_FX):
		var slot: FxSlot = FxSlot.new()
		slot.root = Node2D.new()
		slot.root.name = "Fx_%d" % i
		slot.root.visible = false
		slot.pivot = Node2D.new()
		slot.root.add_child(slot.pivot)
		slot.quad = _make_quad()
		slot.pivot.add_child(slot.quad)
		for sn: String in shader_names:
			var m: ShaderMaterial = AssetRegistry.make_shader_material(sn)
			if m != null:
				slot.quad_mats[sn] = m
		slot.quad2 = _make_quad()
		slot.pivot.add_child(slot.quad2)
		slot.quad2_mat = AssetRegistry.make_shader_material("telegraph_ring")
		slot.quad2.material = slot.quad2_mat
		slot.sparks = _make_sparks()
		slot.root.add_child(slot.sparks)
		slot.bolt = Line2D.new()
		slot.bolt.width = 5.0
		slot.bolt.material = FxMaterials.additive_material()
		slot.bolt.z_as_relative = false
		slot.bolt.z_index = air_fx_z_index
		slot.bolt.visible = false
		slot.bolt.begin_cap_mode = Line2D.LINE_CAP_ROUND
		slot.bolt.end_cap_mode = Line2D.LINE_CAP_ROUND
		for p: int in range(BOLT_POINTS):
			slot.bolt.add_point(Vector2.ZERO)
		slot.root.add_child(slot.bolt)
		_fx_root.add_child(slot.root)
		_slots.append(slot)


func _make_quad() -> Sprite2D:
	var q: Sprite2D = Sprite2D.new()
	q.texture = FxMaterials.white_texture()
	q.visible = false
	q.z_as_relative = false
	return q


func _make_sparks() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.amount = SPARK_AMOUNT
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.local_coords = false
	p.texture = FxMaterials.streak_texture()
	p.material = FxMaterials.additive_material()
	p.color_ramp = FxMaterials.spark_ramp()
	p.scale_amount_curve = FxMaterials.spark_curve()
	p.particle_flag_align_y = true
	p.z_as_relative = false
	p.z_index = air_fx_z_index
	return p


func _acquire_slot() -> FxSlot:
	var oldest: FxSlot = null
	var oldest_ratio: float = -1.0
	for slot: FxSlot in _slots:
		if not slot.active:
			return slot
		var ratio: float = slot.age / maxf(slot.life, 0.01)
		if ratio > oldest_ratio:
			oldest_ratio = ratio
			oldest = slot
	return oldest


func _begin(slot: FxSlot, effect_id: String) -> void:
	if slot.active:
		_active_fx -= 1
	slot.active = true
	slot.age = 0.0
	slot.life = 0.35
	slot.effect_id = effect_id
	slot.ghost = false
	slot.painterly = false
	slot.pulse_alpha = 0.0
	slot.quad.visible = false
	slot.quad2.visible = false
	slot.bolt.visible = false
	slot.sparks.emitting = false
	slot.pivot.scale = Vector2.ONE
	slot.quad.position = Vector2.ZERO
	slot.quad.rotation = 0.0
	slot.quad.modulate = Color.WHITE
	slot.quad2.position = Vector2.ZERO
	slot.quad2.rotation = 0.0
	slot.root.modulate = Color(1.0, 1.0, 1.0, _density_alpha())
	slot.root.visible = true
	_active_fx += 1


func _finish_begin(_slot: FxSlot) -> void:
	set_process(true)


func _release(slot: FxSlot) -> void:
	if slot.active:
		_active_fx = maxi(_active_fx - 1, 0)
	slot.active = false
	slot.root.visible = false
	slot.quad.visible = false
	slot.quad2.visible = false
	slot.bolt.visible = false
	slot.sparks.emitting = false


## Readability governor: the more FX are live, the more new FX are damped (down to 58 %).
func _density_alpha() -> float:
	var t: float = clampf((float(_active_fx) - 14.0) / 34.0, 0.0, 1.0)
	return lerpf(1.0, 0.58, t)


# ------------------------------------------------------------------------------------------
# Effect builders
# ------------------------------------------------------------------------------------------
func _use_quad(slot: FxSlot, shader_name: String, size_px: Vector2, ground: bool, rot: float) -> ShaderMaterial:
	slot.quad.visible = true
	slot.quad.texture = FxMaterials.white_texture()
	slot.quad.scale = Vector2(size_px.x / 8.0, size_px.y / 8.0)
	slot.quad.rotation = rot
	slot.quad.z_index = ground_fx_z_index if ground else air_fx_z_index
	if ground:
		slot.pivot.scale = Vector2(1.0, ISO_Y)
	var mat: ShaderMaterial = slot.quad_mats.get(shader_name) as ShaderMaterial
	slot.quad.material = mat
	return mat


## Shows the hand-painted explosion sprite (no shader material); _process drives scale / HDR flash / fade.
func _use_painterly(slot: FxSlot, diameter_px: float, ground: bool, offset: Vector2, tint: Color) -> void:
	slot.quad.visible = true
	slot.quad.texture = FxMaterials.explosion_texture()
	slot.quad.material = null
	slot.quad.position = offset
	slot.quad.rotation = 0.0
	slot.quad.z_index = ground_fx_z_index if ground else air_fx_z_index
	if ground:
		slot.pivot.scale = Vector2(1.0, ISO_Y)
	slot.painterly = true
	slot.paint_base_scale = diameter_px / EXPLOSION_TEX_SIZE
	slot.paint_rot = _rng.randf_range(-0.4, 0.4)
	slot.paint_spin = _rng.randf_range(0.25, 0.5) * (1.0 if _rng.randf() < 0.5 else -1.0)
	slot.paint_tint = tint
	slot.quad.scale = Vector2.ONE * slot.paint_base_scale * 0.35
	slot.quad.modulate = _explosion_flash(tint)


func _explosion_flash(tint: Color) -> Color:
	var flash: Color = Color(1.45, 1.32, 1.15, 1.0)
	return flash.lerp(Color(tint.r * 1.7, tint.g * 1.7, tint.b * 1.7, 1.0), 0.18)


## Sakurai impact curve: 0-0.05 s punch (0.35 -> 1.15, HDR flash), 0.05-0.28 s billow (1.15 -> 1.32,
## drifting rotation), 0.28-0.45 s smoke-fade dissipate (alpha -> 0).
func _tick_painterly(slot: FxSlot) -> void:
	var t: float = slot.age
	var k: float
	var col: Color
	if t < 0.05:
		var a: float = t / 0.05
		k = lerpf(0.35, 1.15, 1.0 - (1.0 - a) * (1.0 - a))
		col = _explosion_flash(slot.paint_tint)
	elif t < 0.28:
		var b: float = (t - 0.05) / 0.23
		k = lerpf(1.15, 1.32, b)
		col = _explosion_flash(slot.paint_tint).lerp(Color(1.0, 1.0, 1.0, 1.0), minf(b * 2.2, 1.0))
	else:
		var fd: float = clampf((t - 0.28) / (EXPLOSION_LIFE - 0.28), 0.0, 1.0)
		k = lerpf(1.32, 1.4, fd)
		col = Color(1.0, 1.0, 1.0, 1.0 - fd * fd)
	slot.quad.scale = Vector2.ONE * slot.paint_base_scale * k
	slot.quad.rotation = slot.paint_rot + slot.paint_spin * t
	slot.quad.modulate = col


func _use_ring(slot: FxSlot, size_px: float, color: Color, ground: bool, offset: Vector2 = Vector2.ZERO) -> void:
	slot.quad2.visible = true
	slot.quad2.scale = Vector2(size_px / 8.0, size_px / 8.0)
	slot.quad2.position = offset
	slot.quad2.z_index = ground_fx_z_index if ground else air_fx_z_index
	if slot.quad2_mat != null:
		slot.quad2_mat.set_shader_parameter("shape", 3)
		slot.quad2_mat.set_shader_parameter("burst", false)
		slot.quad2_mat.set_shader_parameter("color", color)
		slot.quad2_mat.set_shader_parameter("fade", 1.0)
		slot.quad2_mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
		slot.quad2_mat.set_shader_parameter("progress", 0.0)


func _burst(slot: FxSlot, tint: Color, dir: Vector2, spread_deg: float, v_min: float, v_max: float, lifetime: float, gravity: Vector2, size_min: float, size_max: float) -> void:
	var p: CPUParticles2D = slot.sparks
	p.direction = dir.normalized()
	p.spread = spread_deg
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.lifetime = lifetime
	p.gravity = gravity
	p.damping_min = 40.0
	p.damping_max = 120.0
	p.scale_amount_min = size_min
	p.scale_amount_max = size_max
	p.color = Color(tint.r * 1.4, tint.g * 1.4, tint.b * 1.4, 1.0)
	p.angular_velocity_min = 0.0
	p.angular_velocity_max = 0.0
	p.global_position = slot.root.global_position
	p.restart()
	p.emitting = true
	slot.life = maxf(slot.life, lifetime + 0.05)


func _dispatch(slot: FxSlot, effect_id: String, dir: Vector2, tint: Color, s: float) -> void:
	var ang: float = dir.angle()
	var mat: ShaderMaterial = null
	match effect_id:
		"slash_1", "slash_2", "slash_3":
			var idx: int = int(effect_id.substr(6, 1))
			var sz: float = SLASH_SIZES[idx - 1]
			mat = _use_quad(slot, "slash_smear", Vector2(sz, sz) * s, false, ang)
			# anchor tightly on the weapon pivot (+6 px) so the razor crescent wraps hero body and blade
			slot.quad.position = dir.normalized() * SLASH_FORWARD_OFFSET * s
			if mat != null:
				mat.set_shader_parameter("god_tint", tint)
				mat.set_shader_parameter("arc_degrees", SLASH_ARCS[idx - 1])
				mat.set_shader_parameter("side", _next_slash_side(idx))
				mat.set_shader_parameter("radius", 0.62)
				mat.set_shader_parameter("band_width", 0.11 if idx < 3 else 0.13)
				mat.set_shader_parameter("core_intensity", 1.55)
				mat.set_shader_parameter("core_width", 0.12)
				mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
			slot.life = SLASH_LIFE[idx - 1]
		"dash_strike":
			mat = _use_quad(slot, "slash_smear", Vector2(275.0, 275.0) * s, false, ang)
			slot.quad.position = dir.normalized() * SLASH_FORWARD_OFFSET * s
			if mat != null:
				mat.set_shader_parameter("god_tint", tint)
				mat.set_shader_parameter("arc_degrees", 160.0)
				mat.set_shader_parameter("side", 1.0)
				mat.set_shader_parameter("radius", 0.62)
				mat.set_shader_parameter("band_width", 0.1)
				mat.set_shader_parameter("core_intensity", 1.55)
				mat.set_shader_parameter("core_width", 0.12)
				mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
			slot.life = 0.12
		"hit_spark":
			_use_ring(slot, 150.0 * s, tint.lightened(0.35), false)
			slot.life = 0.18
			_burst(slot, tint, dir, 55.0, 220.0 * s, 560.0 * s, 0.28, Vector2(0.0, 240.0), 0.8, 1.5)
		"crit_burst":
			_use_ring(slot, 330.0 * s, tint.lightened(0.3), false)
			slot.life = 0.34
			_burst(slot, tint.lightened(0.4), Vector2.UP, 180.0, 260.0 * s, 780.0 * s, 0.46, Vector2(0.0, 320.0), 1.0, 2.0)
		"explosion":
			# real hand-painted Supergiant explosion sprite, hard-bounded to a 140..240 px world radius
			var er: float = CLOUD_RADIUS * clampf(s, 0.7, 1.2)
			_use_painterly(slot, er * 1.5, false, Vector2(0.0, -er * 0.2), tint)
			slot.life = EXPLOSION_LIFE
			_burst(slot, tint.lightened(0.35), Vector2.UP, 180.0, 300.0 * s, 700.0 * s, 0.4, Vector2(0.0, 520.0), 1.0, 2.0)
			spawn_decal("scorch", slot.root.global_position, _rng.randf_range(0.0, TAU), tint.darkened(0.2))
		"doom_drop":
			# crisp localised crimson-and-ink blade stab + a 150 px burst ring; never a tall laser
			var dc: float = clampf(s, 0.8, 1.3)
			var dh: float = 270.0 * dc
			mat = _use_quad(slot, "impact_sword", Vector2(150.0 * dc, dh), false, 0.0)
			slot.quad.position = Vector2(0.0, -dh * 0.5 + 8.0 * dc)
			if mat != null:
				mat.set_shader_parameter("tint", tint)
				mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
			_use_ring(slot, 150.0 * dc, tint.lightened(0.25), true)
			slot.life = 0.7
			_burst(slot, tint.lightened(0.2), Vector2.UP, 75.0, 140.0 * s, 380.0 * s, 0.5, Vector2(0.0, 420.0), 0.8, 1.5)
		"nova_burst":
			# painted blast flattened onto the floor + a thin shockwave ring, bounded to <= 240 px radius
			var nr: float = CLOUD_RADIUS * clampf(s, 0.7, 1.2)
			_use_painterly(slot, nr * 1.5, true, Vector2.ZERO, tint)
			_use_ring(slot, nr * 1.7, tint, true)
			slot.life = EXPLOSION_LIFE
			_burst(slot, tint.lightened(0.3), Vector2.UP, 180.0, 240.0 * s, 600.0 * s, 0.4, Vector2(0.0, 160.0), 0.9, 1.6)
		"chain_lightning":
			var vec: Vector2 = dir if dir.length() > 2.0 else dir.normalized() * 260.0 * s
			slot.bolt_target = vec
			slot.bolt.visible = true
			slot.bolt.default_color = Color(tint.r * 1.5, tint.g * 1.5, tint.b * 1.5, 1.0)
			slot.bolt.width = 5.0 * clampf(s, 0.6, 2.0)
			slot.bolt_timer = 0.0
			_roll_bolt(slot)
			_use_ring(slot, 120.0 * s, tint.lightened(0.4), false, vec)
			slot.life = 0.24
			slot.sparks.global_position = slot.root.global_position + vec
		"deflect_ripple":
			_use_ring(slot, 240.0 * s, tint, false)
			slot.life = 0.32
			_burst(slot, tint.lightened(0.5), dir, 70.0, 220.0 * s, 560.0 * s, 0.32, Vector2.ZERO, 0.8, 1.4)
		"wall_slam":
			# directional stone-shatter shockwave cone + flying rock/ember chips + impact crack decal
			var wc: float = clampf(s, 0.8, 1.5)
			mat = _use_quad(slot, "telegraph_ring", Vector2(330.0, 330.0) * wc, true, ang)
			if mat != null:
				mat.set_shader_parameter("shape", 1)
				mat.set_shader_parameter("burst", true)
				mat.set_shader_parameter("arc_degrees", 105.0)
				mat.set_shader_parameter("color", tint)
				mat.set_shader_parameter("fill_alpha", 0.2)
				mat.set_shader_parameter("fade", 1.0)
			_use_ring(slot, 190.0 * wc, tint, true)
			slot.life = 0.42
			_burst(slot, tint.lightened(0.3), dir, 80.0, 200.0 * s, 640.0 * s, 0.5, Vector2(0.0, 520.0), 1.0, 2.0)
			spawn_decal("crack", slot.root.global_position, ang, tint.darkened(0.1))
		"dash_ghost":
			slot.ghost = true
			slot.quad.visible = true
			slot.quad.texture = FxMaterials.ghost_texture()
			slot.quad.scale = Vector2(s, s)
			slot.quad.position = Vector2(0.0, -48.0 * s)
			slot.quad.z_index = ground_fx_z_index
			slot.quad.material = slot.quad_mats.get("hit_flash") as ShaderMaterial
			var gm: ShaderMaterial = slot.quad.material as ShaderMaterial
			if gm != null:
				gm.set_shader_parameter("flash_amount", 1.0)
				gm.set_shader_parameter("flash_color", tint)
				gm.set_shader_parameter("hdr_boost", 1.0)
				gm.set_shader_parameter("detail_keep", 0.0)
				gm.set_shader_parameter("flash_cap", 1.0)
				gm.set_shader_parameter("rim_strength", 0.0)
				gm.set_shader_parameter("outline_amount", 0.0)
			slot.quad.modulate = Color(1.0, 1.0, 1.0, 0.5)
			slot.life = 0.28
		"dash_burst":
			_use_ring(slot, 240.0 * s, tint, true)
			slot.life = 0.34
			_burst(slot, tint, -dir, 38.0, 160.0 * s, 460.0 * s, 0.36, Vector2.ZERO, 0.9, 1.6)
			spawn_decal("dash_trail", slot.root.global_position - dir * 90.0, ang, tint)
		"spawn_portal":
			# quiet 115 px dark-amethyst / gold summoning rune on the floor; no vertical beam
			var pd: float = PORTAL_DIAMETER * clampf(s, 0.8, 1.25)
			mat = _use_quad(slot, "telegraph_ring", Vector2(pd, pd), true, 0.0)
			if mat != null:
				mat.set_shader_parameter("shape", 0)
				mat.set_shader_parameter("burst", false)
				mat.set_shader_parameter("color", Color(0.46, 0.24, 0.72).lerp(Color(1.0, 0.8, 0.35), 0.28))
				mat.set_shader_parameter("fill_alpha", 0.16)
				mat.set_shader_parameter("fade", 1.0)
			slot.pulse_alpha = PORTAL_MAX_ALPHA
			slot.life = 0.85
		"boon_burst":
			# clean radial shockwave ring + a soft golden aura pillar (<= 280 px, feathered to 0 alpha)
			var bh: float = minf(PILLAR_MAX_HEIGHT, 240.0 * clampf(s, 0.8, 1.15))
			mat = _use_quad(slot, "boon_light_shaft", Vector2(150.0, bh), false, 0.0)
			slot.quad.position = Vector2(0.0, -bh * 0.5)
			if mat != null:
				mat.set_shader_parameter("tint", tint)
				mat.set_shader_parameter("intensity", 1.0)
				mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
			_use_ring(slot, 340.0 * clampf(s, 0.8, 1.3), tint.lightened(0.2), true)
			slot.life = 0.95
			_burst(slot, tint.lightened(0.3), Vector2.UP, 55.0, 90.0 * s, 300.0 * s, 0.9, Vector2(0.0, -60.0), 0.9, 1.5)
		"death_defiance":
			var dd_h: float = PILLAR_MAX_HEIGHT
			mat = _use_quad(slot, "boon_light_shaft", Vector2(200.0, dd_h), false, 0.0)
			slot.quad.position = Vector2(0.0, -dd_h * 0.5)
			if mat != null:
				mat.set_shader_parameter("tint", tint)
				mat.set_shader_parameter("intensity", 1.2)
				mat.set_shader_parameter("shaft_width", 0.5)
				mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
			_use_ring(slot, 460.0 * clampf(s, 0.8, 1.3), tint.lightened(0.3), true)
			slot.life = 1.1
			_burst(slot, tint.lightened(0.4), Vector2.UP, 180.0, 160.0 * s, 520.0 * s, 0.9, Vector2(0.0, -60.0), 1.0, 1.8)
		"blade_rift":
			mat = _use_quad(slot, "telegraph_ring", Vector2(760.0, 760.0) * s, true, ang)
			if mat != null:
				mat.set_shader_parameter("shape", 2)
				mat.set_shader_parameter("burst", true)
				mat.set_shader_parameter("lane_half_width", 0.1)
				mat.set_shader_parameter("color", tint)
				mat.set_shader_parameter("fade", 1.0)
			_use_ring(slot, 220.0 * s, tint.lightened(0.3), true)
			slot.life = 0.42
			_burst(slot, tint.lightened(0.3), dir, 25.0, 300.0 * s, 800.0 * s, 0.4, Vector2.ZERO, 0.9, 1.6)
		"tide_wave":
			mat = _use_quad(slot, "telegraph_ring", Vector2(820.0, 820.0) * s, true, ang)
			if mat != null:
				mat.set_shader_parameter("shape", 1)
				mat.set_shader_parameter("burst", true)
				mat.set_shader_parameter("arc_degrees", 150.0)
				mat.set_shader_parameter("color", tint)
				mat.set_shader_parameter("fade", 1.0)
			slot.life = 0.62
			_burst(slot, tint.lightened(0.3), dir, 70.0, 120.0 * s, 420.0 * s, 0.6, Vector2(0.0, 100.0), 0.8, 1.4)
		"enemy_banish":
			_use_ring(slot, 220.0 * s, tint, true)
			slot.life = 0.5
			_burst(slot, tint, Vector2.UP, 60.0, 70.0 * s, 280.0 * s, 0.75, Vector2(0.0, -120.0), 0.8, 1.5)
		_:
			_release(slot)


func _next_slash_side(idx: int) -> float:
	if idx == 1:
		_slash_flip = 1.0
	else:
		_slash_flip = -_slash_flip
	return _slash_flip


func _roll_bolt(slot: FxSlot) -> void:
	var tgt: Vector2 = slot.bolt_target
	var len_px: float = maxf(tgt.length(), 1.0)
	var along: Vector2 = tgt / len_px
	var perp: Vector2 = Vector2(-along.y, along.x)
	for i: int in range(BOLT_POINTS):
		var t: float = float(i) / float(BOLT_POINTS - 1)
		var amp: float = sin(t * PI) * minf(len_px * 0.12, 34.0)
		var jitter: float = _rng.randf_range(-1.0, 1.0) * amp
		slot.bolt.set_point_position(i, along * len_px * t + perp * jitter)


# ------------------------------------------------------------------------------------------
# Frame update
# ------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	var any_fx: bool = false
	for slot: FxSlot in _slots:
		if not slot.active:
			continue
		slot.age += delta
		if slot.age >= slot.life:
			_release(slot)
			continue
		any_fx = true
		var p: float = slot.age / slot.life
		if slot.ghost:
			slot.quad.modulate.a = 0.5 * (1.0 - p)
		elif slot.painterly:
			_tick_painterly(slot)
			if slot.quad2.visible:
				var mr: ShaderMaterial = slot.quad2.material as ShaderMaterial
				if mr != null:
					mr.set_shader_parameter("progress", p)
		else:
			var qm: ShaderMaterial = slot.quad.material as ShaderMaterial
			if slot.quad.visible and qm != null:
				qm.set_shader_parameter("progress", p)
			if slot.quad2.visible:
				var m2: ShaderMaterial = slot.quad2.material as ShaderMaterial
				if m2 != null:
					m2.set_shader_parameter("progress", p)
		if slot.pulse_alpha > 0.0:
			slot.root.modulate.a = minf(slot.pulse_alpha, PORTAL_MAX_ALPHA) * (0.78 + 0.22 * sin(slot.age * 14.0)) * _density_alpha()
		if slot.bolt.visible:
			slot.bolt_timer += delta
			if slot.bolt_timer >= 0.035:
				slot.bolt_timer = 0.0
				_roll_bolt(slot)
			slot.bolt.modulate.a = 1.0 - p * p
	var any_decal: bool = _active_decals > 0
	if any_decal:
		_decal_tick += delta
		if _decal_tick >= DECAL_TICK:
			_tick_decals(_decal_tick)
			_decal_tick = 0.0
	if not any_fx and not any_decal:
		set_process(false)


func _tick_decals(dt: float) -> void:
	var live: int = 0
	for i: int in range(MAX_DECALS):
		var life: float = _decal_life[i]
		if life <= 0.0:
			continue
		var age: float = _decal_age[i] + dt
		_decal_age[i] = age
		if age >= life:
			_decal_pivots[i].visible = false
			_decal_life[i] = 0.0
			continue
		live += 1
		var remain: float = life - age
		if remain < DECAL_FADE_TIME:
			var m: ShaderMaterial = _decal_mats[i]
			if m != null:
				m.set_shader_parameter("fade", remain / DECAL_FADE_TIME)
	_active_decals = live


func _decal_kind(decal_id: String) -> int:
	match decal_id:
		"scorch", "scorch_mark":
			return 0
		"dash_trail", "trail":
			return 1
		"crack", "cracks":
			return 2
		"bloodstone", "blood":
			return 3
	return -1


# ------------------------------------------------------------------------------------------
# EventBus handlers
# ------------------------------------------------------------------------------------------
func _on_vfx_requested(effect_id: String, world_pos: Vector2, direction: Vector2, tint: Color, scale_factor: float) -> void:
	spawn(effect_id, world_pos, direction, tint, scale_factor)


func _on_decal_requested(decal_id: String, world_pos: Vector2, rotation_rad: float, tint: Color) -> void:
	spawn_decal(decal_id, world_pos, rotation_rad, tint)


func _on_wall_slam_triggered(world_pos: Vector2, normal: Vector2, damage: int) -> void:
	var s: float = clampf(0.85 + float(damage) / 70.0, 0.85, 1.9)
	spawn("wall_slam", world_pos, normal, Color(1.0, 0.72, 0.38), s)
	if emit_event_sfx:
		EventBus.sfx_requested.emit(SFX_WALL_SLAM, world_pos, 0.05)


func _on_projectile_deflected(world_pos: Vector2, direction: Vector2) -> void:
	spawn("deflect_ripple", world_pos, direction, Color(0.62, 0.92, 1.0), 1.0)
	if emit_event_sfx:
		EventBus.sfx_requested.emit(SFX_DEFLECT, world_pos, 0.06)


func _on_enemy_killed(_enemy: Node2D, world_pos: Vector2, archetype: String) -> void:
	var big: bool = archetype.contains("boss") or archetype.contains("brute") or archetype.contains("elite")
	var s: float = 1.5 if big else 1.0
	spawn("enemy_banish", world_pos, Vector2.UP, Color(0.35, 1.0, 0.7), s)
	if _rng.randf() < 0.45:
		spawn_decal("bloodstone", world_pos, _rng.randf_range(0.0, TAU), Color(0.95, 0.12, 0.18))
	if emit_event_sfx:
		EventBus.sfx_requested.emit(SFX_ENEMY_DEATH, world_pos, 0.08)


func _on_death_defiance(world_pos: Vector2) -> void:
	spawn("death_defiance", world_pos, Vector2.UP, Color(1.0, 0.86, 0.5), 1.0)
	if emit_event_sfx:
		EventBus.sfx_requested.emit(SFX_DEATH_DEFIANCE, world_pos, 0.0)
