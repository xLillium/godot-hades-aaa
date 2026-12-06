class_name VfxManager
extends Node2D

## STYXBORN pooled combat VFX + ground-decal manager.
##
## Capped pools (48 transient FX slots, 40 decals) are allocated once in _ready(); nothing is
## instantiated while fighting, so a 15-enemy swarm stays well under budget at >= 120 FPS.
## Everything is driven by EventBus: vfx_requested, decal_requested, wall_slam_triggered,
## projectile_deflected, enemy_killed and player_death_defiance_triggered.
##
## Draw order: decals 1, painted warnings 2, contact shadows 3, ground FX 4,
## actors 10, air FX 40 and accented actors 46.
## Painted fire, smoke and floor light render under the actors. Only small sparks and glints
## cross their silhouettes. Slash callers provide the wielder's feet and the world-space aim.

const MAX_FX: int = 48
const MAX_DECALS: int = 40
const ISO_Y: float = 0.72
const DECAL_LIFETIME: float = 22.0
const DECAL_FADE_TIME: float = 6.0
const DECAL_TICK: float = 0.12
const SPARK_AMOUNT: int = 16
const SHARD_AMOUNT: int = 10
const MAX_SAME_EFFECT_PER_FRAME: int = 5
const BOLT_POINTS: int = 9 # Three midpoint subdivisions, with both contacts fixed.
const SMOKE_AMOUNT: int = 9
## Slashes are the broad calligraphic Hades crescent (vfx_slash_sleek.png: white-hot leading tip dead centre
## at +X, gold-amber body, crimson tail wisps, open transparent centre). The crescent sits at blade / chest
## height ahead of the sword hand and is tipped into the floor perspective, so it never loops under the boots.
const RIBBON_POINTS := 7
const RIBBON_FADE := 0.13
const SLASH_TILT_Y: float = 0.48
const SLASH_SIZES: PackedFloat32Array = [225.0, 245.0, 275.0]
const SLASH_LIFE: float = 0.14
const DASH_STRIKE_SIZE: float = 260.0
## Callers scale slashes by weapon reach (up to 1.64x); capped so the finisher stays near 310 px.
const SLASH_MAX_SCALE: float = 1.12
const SLASH_TEX_SIZE: float = 512.0
const SLASH_PEAK_ALPHA: float = 0.92
const SLASH_HDR: Color = Color(1.72, 1.58, 1.32)
## Painted-sprite modes driven by _tick_painterly / _tick_slash.
const PAINT_FIRE: int = 1
const PAINT_RADIANCE: int = 2
const PAINT_SLASH: int = 3
## Rings are floor auras only: ground z-layer, flat isometric ellipse, faint, never over a torso.
const RING_MAX_LIFE: float = 0.15
const RING_MAX_ALPHA: float = 0.34
## 2:1 isometric floor projection shared by every ground ring, shockwave cone and portal rune.
const RING_ISO_Y: float = 0.52
const RING_CORE_WHITE: float = 0.15
const DEFLECT_RING_MAX_DIAMETER: float = 96.0
## Impacts on a body are one tight directional starburst (never a ring stroke).
const FLARE_LIFE: float = 0.09
const HIT_FLARE_DIAMETER: float = 40.0
const CRIT_FLARE_DIAMETER: float = 52.0
const FLARE_TEX_SIZE: float = 64.0
## Brightest an impact star or shard is ever modulated: below the 1.22 bloom threshold.
const IMPACT_COLOR: Color = Color(1.12, 1.04, 0.88, 1.0)
## Brightest the painted fireball and sunburst are ever modulated, so their inked detail never clips.
const BLAST_COLOR: Color = Color(1.02, 0.94, 0.82, 1.0)
const BOLT_LIFE: float = 0.13
## The floor-layer fireball rises out of its shock ring while the silhouettes stay in front.
const EXPLOSION_LIFE: float = 0.45
const EXPLOSION_TEX_SIZE: float = 512.0
## Final billow multiplier; EXPLOSION_PEAK_DIAMETER is the true on-screen cap.
const PAINT_PEAK_K: float = 1.12
const EXPLOSION_PEAK_DIAMETER: float = 300.0
const EXPLOSION_LIFT: float = 62.0
const EXPLOSION_FLASH_TIME: float = 0.04
const EXPLOSION_SETTLE_TIME: float = 0.085
const EXPLOSION_FADE_TIME: float = 0.2
const EXPLOSION_PEAK_ALPHA: float = 1.0
const EXPLOSION_EMBER_ALPHA: float = 0.91
## The white-hot sprite core cools to this once the impact frames are over, so it stops washing bodies out.
const EXPLOSION_EMBER_COLOR: Color = Color(1.02, 0.86, 0.7, 1.0)
## Scorch shockwave racing across the floor under the actors (flat isometric ellipse).
const SHOCK_DIAMETER: float = 440.0
const SHOCK_LIFE: float = 0.24
## Golden sunburst, compact white-gold core and rising fire behind the actors.
const NOVA_PEAK_DIAMETER: float = 230.0
const NOVA_ALPHA: float = 0.78
const NOVA_ISO_Y: float = 0.56
const NOVA_LIFE: float = 0.26
const GLINT_DIAMETER: float = 96.0
const GLINT_ALPHA: float = 0.96
const GLINT_COLOR: Color = Color(1.95, 1.62, 1.13, 1.0)
const GLINT_LIFE: float = 0.14
const GLINT_HEIGHT: float = 34.0
## Warm additive bounce light thrown on the tiles around a blast (ground layer, under the actors).
## The diameters are the pool's bright body; its penumbra spills POOL_PENUMBRA times wider.
const POOL_PENUMBRA: float = 1.5
const EXPLOSION_POOL_DIAMETER: float = 340.0
const EXPLOSION_POOL_COLOR: Color = Color(1.22, 0.69, 0.21, 0.46)
const NOVA_POOL_DIAMETER: float = 360.0
const NOVA_POOL_COLOR: Color = Color(1.0, 0.76, 0.3, 0.28)
const PORTAL_DIAMETER: float = 115.0
const PORTAL_MAX_ALPHA: float = 0.55
const DECAL_SIZES: PackedFloat32Array = [135.0, 185.0, 125.0, 95.0]
## Cloud / pillar footprints are hard-bounded so no effect can ever become a screen-spanning beam.
const CLOUD_RADIUS: float = 200.0
const PILLAR_MAX_HEIGHT: float = 280.0

const EFFECT_IDS: PackedStringArray = [
	"slash_1", "slash_2", "slash_3", "dash_strike", "hit_spark", "crit_burst", "explosion",
	"doom_drop", "nova_burst", "chain_lightning", "deflect_ripple", "wall_slam", "dash_ghost",
	"dash_burst", "spawn_portal", "boon_burst", "death_defiance", "blade_rift", "tide_wave",
]
const EXTRA_EFFECT_IDS: PackedStringArray = ["enemy_banish", "skid_dust"]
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
@export var decal_z_index: int = 1
@export var ground_fx_z_index: int = 4:
	set(value):
		ground_fx_z_index = maxi(4, value)
@export var air_fx_z_index: int = 40

## One immutable mesh for the entire pool. The four brushes share the open
## silhouette of the 512 px painting and narrow to points at either end.
class SlashInk extends MeshInstance2D:
	static func build_mesh() -> ArrayMesh:
		var brush := SurfaceTool.new()
		brush.begin(Mesh.PRIMITIVE_TRIANGLES)
		_stroke(brush, -2.52, 1.94, 185.0, 138.0, Color("#e74014"))
		_stroke(brush, -2.42, 1.88, 181.0, 117.0, Color("#ffb431"))
		_stroke(brush, -2.27, 1.74, 176.0, 88.0, Color.WHITE)
		_stroke(brush, -2.16, -0.19, 217.0, 6.0, Color("#36182a"))
		return brush.commit()

	static func _stroke(brush: SurfaceTool, start: float, end: float, radius: float, width: float, ink: Color) -> void:
		brush.set_color(ink)
		var previous_outer := Vector3.ZERO
		var previous_inner := Vector3.ZERO
		for i: int in 41:
			var t := i / 40.0
			var axis := Vector2.from_angle(lerpf(start, end, t))
			var half_width := width * 0.5 * sin(PI * t)
			var spine := axis * Vector2(radius, 157.0)
			var outer := Vector3(spine.x + axis.x * half_width, spine.y + axis.y * half_width, 0)
			var inner := Vector3(spine.x - axis.x * half_width, spine.y - axis.y * half_width, 0)
			if i > 0:
				brush.add_vertex(previous_inner)
				brush.add_vertex(previous_outer)
				brush.add_vertex(outer)
				brush.add_vertex(previous_inner)
				brush.add_vertex(outer)
				brush.add_vertex(inner)
			previous_inner = inner
			previous_outer = outer


class FxSlot extends RefCounted:
	var root: Node2D = null
	var pivot: Node2D = null
	var slash_ink: SlashInk
	var nova_cloud: Sprite2D
	var quad: Sprite2D = null
	var quad2: Sprite2D = null
	var shock: Sprite2D = null
	var shock_mat: ShaderMaterial = null
	var glint: Sprite2D = null
	var sparks: CPUParticles2D = null
	var shards: CPUParticles2D = null
	var smoke: CPUParticles2D = null
	var bolt: Line2D = null
	var bolt_glow: Line2D = null
	var quad_mats: Dictionary = {}
	var quad2_mat: ShaderMaterial = null
	var active: bool = false
	var age: float = 0.0
	var life: float = 0.3
	var effect_id: String = ""
	var painterly: bool = false
	var paint_base_scale: float = 1.0
	var paint_rot: float = 0.0
	var paint_spin: float = 0.0
	var paint_tint: Color = Color.WHITE
	var paint_mode: int = 0
	var paint_flip: float = 1.0
	var ring_life: float = 0.0
	var floor_flash: bool = false
	var flash_color: Color = Color.WHITE
	var flash_life: float = 0.45
	var flare_scale: Vector2 = Vector2.ZERO
	var flare_color: Color = Color.WHITE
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
var _frame_counts := PackedByteArray()
const GHOST_COUNT := 3
const GHOST_SPACING := 54.0
const GHOST_OPACITY: PackedFloat32Array = [0.42, 0.26, 0.12]
var _ghosts: Array[Sprite2D] = []
var _ghost_count := 0
var _last_ghost := Vector2.ZERO
var _unlit_paint := CanvasItemMaterial.new()
var _billow_texture: ImageTexture
var _ribbon: Line2D
var _ribbon_age: float = 0.0
var _director: ChamberDirector
var _atmosphere: TartarusAtmosphere = null
var _fx_root: Node2D = null
var _decal_root: Node2D = null


func _ready() -> void:
	add_to_group("vfx_manager")
	_frame_counts.resize(EFFECT_IDS.size() + EXTRA_EFFECT_IDS.size())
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
	_build_dash_ribbon()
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
## Disciplined HDR bloom for the 2D pipeline: only values brighter than 1.22 (flame cores, telegraph
## edges, slash tips) bloom, at a restrained 0.46 intensity, so impacts sparkle without ever
## washing out adjacent tiles or characters.
static func configure_hdr_environment(env: Environment) -> void:
	if env == null:
		return
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.22
	env.glow_intensity = 0.46
	env.glow_strength = 0.9
	env.glow_bloom = 0.10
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
	clear_dash_trail()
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
	var canonical := _normalize_effect_id(effect_id)
	if canonical == "cast_orb":
		_pulse_light(world_pos, tint, 0.55, 96.0)
		return
	if canonical == "dash_ghost":
		_extend_ribbon(world_pos, direction)
		return
	var index := EFFECT_IDS.find(canonical)
	if index < 0 and EXTRA_EFFECT_IDS.has(canonical):
		index = EFFECT_IDS.size() + EXTRA_EFFECT_IDS.find(canonical)
	if index < 0:
		return
	effect_id = canonical
	var frame: int = Engine.get_process_frames()
	if frame != _frame_marker:
		_frame_marker = frame
		_frame_counts.fill(0)
	var seen := int(_frame_counts[index])
	if seen >= MAX_SAME_EFFECT_PER_FRAME:
		return
	_frame_counts[index] = seen + 1
	var slot: FxSlot = _acquire_slot()
	if slot == null:
		return
	var dir: Vector2 = direction
	if dir.length_squared() < 0.0001:
		dir = Vector2.RIGHT
	var s: float = clampf(scale_factor, 0.2, 4.0)
	_begin(slot, effect_id)
	slot.root.global_position = world_pos
	match effect_id:
		"slash_1", "slash_2", "slash_3", "dash_strike":
			slot.root.global_position += Vector2.UP * 42.0 + dir.normalized() * Vector2(26.0, 12.0)
			_pulse_light(slot.root.global_position, tint, 0.55, 110.0)
		"explosion", "nova_burst":
			_pulse_light(world_pos, Color("#ffd688"), 0.76, 195.0 * s)
		"chain_lightning":
			_pulse_light(world_pos + dir * 0.5, tint, 0.78, 150.0)
		"death_defiance", "boon_burst", "doom_drop":
			_pulse_light(world_pos, tint, 1.3, 300.0 * s)
		"wall_slam", "crit_burst", "tide_wave", "blade_rift":
			_pulse_light(world_pos, tint, 0.9, 190.0 * s)
		"hit_spark", "deflect_ripple", "dash_burst":
			_pulse_light(world_pos, tint, 0.55, 125.0 * s)
	_dispatch(slot, effect_id, dir, tint, s)
	_finish_begin(slot)


func _pulse_light(at: Vector2, tint: Color, energy: float, radius: float) -> void:
	if not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("chamber_director") as ChamberDirector
	if is_instance_valid(_director) and is_instance_valid(_director.chamber):
		var chamber := _director.chamber
		if chamber.has_method("pulse_combat_light"):
			chamber.call("pulse_combat_light", at, tint, energy, radius)


func _build_dash_ribbon() -> void:
	_ribbon = Line2D.new()
	_ribbon.z_as_relative = false
	_ribbon.z_index = ground_fx_z_index
	_ribbon.antialiased = true
	_ribbon.width = 9.0
	_ribbon.width_curve = Curve.new()
	_ribbon.width_curve.add_point(Vector2(0.0, 0.02))
	_ribbon.width_curve.add_point(Vector2(0.75, 0.9))
	_ribbon.width_curve.add_point(Vector2(1.0, 0.36))
	_ribbon.gradient = Gradient.new()
	_ribbon.gradient.set_color(0, Color("#6a366600"))
	_ribbon.gradient.set_color(1, Color("#e4c2edbe"))
	for i: int in RIBBON_POINTS:
		_ribbon.add_point(Vector2.ZERO)
	_ribbon.hide()
	_fx_root.add_child(_ribbon)
	# Preserve the cutout and the ink inside the sprint cel over warm, bright floors.
	var dye := ShaderMaterial.new()
	dye.shader = Shader.new()
	dye.shader.code = """
shader_type canvas_item;
render_mode unshaded, blend_mix;
varying float opacity;
instance uniform vec2 smear = vec2(0.0);
instance uniform vec2 atlas_u_range = vec2(0.0, 1.0);
void vertex() { opacity = COLOR.a; }
void fragment() {
	vec4 cel = texture(TEXTURE, UV);
	vec2 offset = smear * TEXTURE_PIXEL_SIZE;
	vec2 trail = UV + offset;
	trail.x = clamp(trail.x, atlas_u_range.x, atlas_u_range.y);
	float blur = texture(TEXTURE, trail).a * 0.24;
	float value = dot(cel.rgb, vec3(0.30, 0.59, 0.11));
	vec3 pigment = mix(vec3(0.27, 0.11, 0.44), vec3(0.91, 0.72, 1.22), smoothstep(0.015, 0.29, value));
	COLOR = vec4(pigment, max(cel.a, blur) * opacity);
}
"""
	for i: int in GHOST_COUNT:
		var ghost := Sprite2D.new()
		ghost.material = dye
		ghost.z_as_relative = false
		ghost.z_index = ground_fx_z_index + 1
		ghost.hide()
		_fx_root.add_child(ghost)
		_ghosts.append(ghost)


func clear_dash_trail() -> void:
	_ribbon.hide()
	_ghost_count = 0
	for ghost: Sprite2D in _ghosts:
		ghost.hide()


func _stamp_dash_pose(at: Vector2, axis: Vector2) -> void:
	if not is_instance_valid(_director) or not is_instance_valid(_director.player):
		return
	var player := _director.player
	var art := player.rig.sprite
	if art == null:
		return
	var ghost := _ghosts[_ghost_count]
	ghost.texture = art.texture
	ghost.region_enabled = art.region_enabled
	ghost.region_rect = art.region_rect
	ghost.centered = art.centered
	ghost.offset = art.offset
	ghost.flip_h = art.flip_h
	var frame := art.global_transform
	frame.x += axis * axis.dot(frame.x) * 0.22
	frame.y += axis * axis.dot(frame.y) * 0.22
	ghost.global_transform = frame
	var smear := frame.basis_xform_inv(axis).normalized() * 9.0
	if art.flip_h:
		smear.x = -smear.x
	ghost.set_instance_shader_parameter(&"smear", smear)
	ghost.set_instance_shader_parameter(&"atlas_u_range", art.get_instance_shader_parameter(&"atlas_u_range"))
	ghost.global_position += at - player.global_position
	ghost.modulate.a = GHOST_OPACITY[0]
	ghost.show()
	_last_ghost = at
	_ghost_count += 1


func _extend_ribbon(at: Vector2, segment: Vector2) -> void:
	var head := _ribbon.to_local(at + Vector2.UP * 31.0)
	if _ghost_count == 0:
		_stamp_dash_pose(at - segment, segment.normalized())
	if _ghost_count > 0 and _ghost_count < GHOST_COUNT and at.distance_to(_last_ghost) >= GHOST_SPACING:
		_stamp_dash_pose(_last_ghost.move_toward(at, GHOST_SPACING), segment.normalized())
	if not _ribbon.visible:
		for i: int in RIBBON_POINTS:
			_ribbon.set_point_position(i, head - segment)
		_ribbon.show()
	for i: int in RIBBON_POINTS - 1:
		_ribbon.set_point_position(i, _ribbon.get_point_position(i + 1))
	_ribbon.set_point_position(RIBBON_POINTS - 1, head)
	_ribbon_age = 0.0
	_ribbon.modulate.a = 0.76
	set_process(true)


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
	_unlit_paint.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_billow_texture = _paint_billow()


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
	var shader_names: PackedStringArray = ["telegraph_ring", "boon_light_shaft", "impact_sword", "summon_vortex"]
	var polar_field := _make_polar_field()
	var crescent := SlashInk.build_mesh()
	for i: int in range(MAX_FX):
		var slot: FxSlot = FxSlot.new()
		slot.root = Node2D.new()
		slot.root.name = "Fx_%d" % i
		slot.root.visible = false
		# Smoke sits behind the fireball and floor light under the sunburst.
		slot.smoke = _make_smoke()
		slot.root.add_child(slot.smoke)
		slot.pivot = Node2D.new()
		slot.root.add_child(slot.pivot)
		slot.quad2 = _make_quad()
		slot.pivot.add_child(slot.quad2)
		slot.quad2_mat = AssetRegistry.make_shader_material("telegraph_ring")
		slot.quad2.material = slot.quad2_mat
		slot.shock = _make_quad()
		slot.pivot.add_child(slot.shock)
		slot.shock_mat = AssetRegistry.make_shader_material("smoke_ring")
		slot.shock_mat.set_shader_parameter(&"polar_field", polar_field)
		slot.shock.material = slot.shock_mat
		slot.quad = _make_quad()
		slot.pivot.add_child(slot.quad)
		slot.slash_ink = SlashInk.new()
		slot.slash_ink.mesh = crescent
		slot.slash_ink.hide()
		slot.slash_ink.use_parent_material = true
		slot.quad.add_child(slot.slash_ink)
		slot.nova_cloud = _make_quad()
		slot.nova_cloud.z_index = ground_fx_z_index + 2
		slot.nova_cloud.texture = FxMaterials.explosion_texture()
		slot.nova_cloud.material = _unlit_paint
		slot.root.add_child(slot.nova_cloud)
		for sn: String in shader_names:
			var m: ShaderMaterial = AssetRegistry.make_shader_material(sn)
			if m != null:
				slot.quad_mats[sn] = m
		var portal := slot.quad_mats["summon_vortex"] as ShaderMaterial
		portal.set_shader_parameter(&"polar_field", polar_field)
		# on the root, not the pivot, so a floor-squashed sunburst never squashes its glint
		slot.glint = _make_quad()
		slot.glint.texture = FxMaterials.impact_star_texture()
		slot.glint.z_index = air_fx_z_index
		slot.root.add_child(slot.glint)
		slot.sparks = _make_sparks()
		slot.root.add_child(slot.sparks)
		slot.shards = _make_shards()
		slot.root.add_child(slot.shards)
		slot.bolt_glow = _make_ribbon()
		slot.root.add_child(slot.bolt_glow)
		slot.bolt = _make_ribbon()
		slot.root.add_child(slot.bolt)
		_fx_root.add_child(slot.root)
		_slots.append(slot)


## Bake the stationary polar coordinates once. RG is the unit vector of the
## three spiral arms, B the scalloped smoke radius, A the wisp envelope.
func _make_polar_field() -> ImageTexture:
	const SIZE := 128
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y: int in SIZE:
		for x: int in SIZE:
			var uv := Vector2(x + 0.5, y + 0.5) / SIZE
			var smoke := uv * 2.0 - Vector2.ONE
			var angle := smoke.angle()
			var rim := smoke.length() - 0.035 * sin(8.0 * angle + sin(3.0 * angle)) - 0.017 * sin(17.0 * angle)
			var wisp := (uv - Vector2(0.5, 0.61)) * Vector2(2.15, 3.2)
			var radius := wisp.length()
			var turn := 3.0 * wisp.angle() + 8.0 * radius
			var envelope := smoothstep(0.16, 0.48, radius) * (1.0 - smoothstep(0.73, 1.0, radius))
			img.set_pixel(x, y, Color(0.5 + 0.5 * cos(turn), 0.5 + 0.5 * sin(turn), clampf(rim, 0.0, 1.0), envelope))
	return ImageTexture.create_from_image(img)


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


## Sleek tapered impact shards (normal blend): ivory spine, amber flank, inked rim. Stacked bursts overlap
## like brush strokes instead of adding up to white.
func _make_shards() -> CPUParticles2D:
	var p: CPUParticles2D = _make_sparks()
	p.amount = SHARD_AMOUNT
	p.texture = FxMaterials.shard_texture()
	p.material = null
	p.visible = false
	return p


## Four overlapping painted lobes share one normal-blended cel. An off-centre
## light catches the upper curls while their lower edges cool to plum-black.
func _paint_billow() -> ImageTexture:
	var img := Image.create_empty(72, 72, false, Image.FORMAT_RGBA8)
	var lobes := PackedVector3Array([Vector3(35, 38, 27), Vector3(22, 35, 18),
			Vector3(40, 23, 18), Vector3(52, 39, 16)])
	for y: int in 72:
		for x: int in 72:
			var at := Vector2(x + 0.5, y + 0.5)
			var edge := INF
			var light := 0.0
			for lobe: Vector3 in lobes:
				var offset := at - Vector2(lobe.x, lobe.y)
				edge = minf(edge, offset.length() - lobe.z)
				light = maxf(light, 1.0 - (offset + Vector2(0.26, 0.33) * lobe.z).length() / lobe.z)
			if edge > 1.0:
				continue
			var col := Color("#281b2b").lerp(Color("#73404a"), (1.0 - smoothstep(-4.5, -1.0, edge)))
			col = col.lerp(Color("#d74212"), smoothstep(0.14, 0.46, light))
			col = col.lerp(Color("#ff9e24"), smoothstep(0.38, 0.68, light))
			col = col.lerp(Color("#ffe8a3"), smoothstep(0.68, 0.93, light))
			col.a = 1.0 - smoothstep(-0.5, 0.75, edge)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _make_smoke() -> CPUParticles2D:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.amount = SMOKE_AMOUNT
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.visible = false
	p.local_coords = false
	p.texture = _billow_texture
	p.material = _unlit_paint
	p.color_ramp = FxMaterials.smoke_ramp()
	p.scale_amount_curve = FxMaterials.smoke_curve()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = 58.0
	p.preprocess = 0.03
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 240.0
	p.damping_min = 180.0
	p.damping_max = 300.0
	p.gravity = Vector2(0.0, -150.0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.15
	p.color = Color.WHITE
	p.lifetime = 0.44
	p.z_as_relative = false
	p.z_index = ground_fx_z_index + 1
	return p


func _make_ribbon() -> Line2D:
	var line: Line2D = Line2D.new()
	line.width_curve = FxMaterials.bolt_width_curve()
	line.material = FxMaterials.additive_material()
	line.z_as_relative = false
	line.z_index = air_fx_z_index
	line.visible = false
	line.begin_cap_mode = Line2D.LINE_CAP_NONE
	line.end_cap_mode = Line2D.LINE_CAP_NONE
	line.joint_mode = Line2D.LINE_JOINT_SHARP
	for i: int in range(BOLT_POINTS):
		line.add_point(Vector2.ZERO)
	return line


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
	slot.painterly = false
	slot.paint_mode = 0
	slot.paint_flip = 1.0
	slot.slash_ink.hide()
	slot.nova_cloud.hide()
	slot.ring_life = 0.0
	slot.pulse_alpha = 0.0
	slot.flare_scale = Vector2.ZERO
	slot.quad.visible = false
	slot.quad2.visible = false
	slot.shock.visible = false
	slot.glint.visible = false
	slot.bolt.visible = false
	slot.bolt_glow.visible = false
	slot.sparks.emitting = false
	slot.sparks.visible = false
	slot.shards.emitting = false
	slot.shards.visible = false
	slot.smoke.emitting = false
	slot.smoke.visible = false
	if slot.floor_flash:
		slot.floor_flash = false
		slot.quad2.texture = FxMaterials.white_texture()
		slot.quad2.material = slot.quad2_mat
		slot.quad2.modulate = Color.WHITE
	slot.pivot.position = Vector2.ZERO
	slot.pivot.scale = Vector2.ONE
	slot.quad.position = Vector2.ZERO
	slot.quad.rotation = 0.0
	slot.quad.modulate = Color.WHITE
	slot.quad.self_modulate = Color.WHITE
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
	slot.shock.visible = false
	slot.glint.visible = false
	slot.bolt.visible = false
	slot.bolt_glow.visible = false
	slot.sparks.emitting = false
	slot.shards.emitting = false
	slot.smoke.emitting = false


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
		slot.pivot.scale = Vector2(1.0, RING_ISO_Y)
	var mat: ShaderMaterial = slot.quad_mats.get(shader_name) as ShaderMaterial
	slot.quad.material = mat
	return mat


## Shows a hand-painted sprite (no shader material); _process drives scale / HDR flash / fade.
## mode PAINT_FIRE = painted explosion, PAINT_RADIANCE = golden sunburst, PAINT_SLASH = crescent smear.
func _use_sprite(slot: FxSlot, tex: Texture2D, tex_size: float, diameter_px: float, ground: bool, offset: Vector2, tint: Color, mode: int, rot: float, spin: float) -> void:
	slot.quad.visible = true
	slot.quad.texture = tex
	slot.quad.material = _unlit_paint
	slot.quad.position = offset
	slot.quad.rotation = rot
	slot.quad.z_index = ground_fx_z_index if ground else air_fx_z_index
	if ground:
		slot.pivot.scale = Vector2(1.0, ISO_Y)
	slot.painterly = true
	slot.paint_mode = mode
	slot.paint_base_scale = diameter_px / tex_size
	slot.paint_rot = rot
	slot.paint_spin = spin
	slot.paint_tint = tint
	slot.quad.scale = Vector2.ONE * slot.paint_base_scale * 0.35
	slot.quad.modulate = _sprite_flash(mode, tint)


func _random_spin(lo: float, hi: float) -> float:
	return _rng.randf_range(lo, hi) * (1.0 if _rng.randf() < 0.5 else -1.0)


## Warm painted-blast modulation, never above BLAST_COLOR, so flame curls and sunburst spikes keep their ink.
func _blast_flash(tint: Color) -> Color:
	var washed: Color = Color(BLAST_COLOR.r * minf(tint.r, 1.0), BLAST_COLOR.g * minf(tint.g, 1.0), BLAST_COLOR.b * minf(tint.b, 1.0), 1.0)
	return BLAST_COLOR.lerp(washed, 0.08)


## Tint just the painted bristles. The inner blade has its own white-hot modulation.
func _slash_flash(tint: Color) -> Color:
	return SLASH_HDR.lerp(Color(tint.r * SLASH_HDR.r, tint.g * SLASH_HDR.g, tint.b * SLASH_HDR.b, 1.0), 0.22)


func _sprite_flash(mode: int, tint: Color) -> Color:
	match mode:
		PAINT_SLASH:
			return _slash_flash(tint)
	return _blast_flash(tint)


func _tick_painterly(slot: FxSlot) -> void:
	match slot.paint_mode:
		PAINT_SLASH:
			_tick_slash(slot)
		PAINT_RADIANCE:
			_tick_radiance(slot)
		_:
			_tick_fire(slot)


## The initial white flare expands into gold billows, then cools as the outer lobes disperse.
func _tick_fire(slot: FxSlot) -> void:
	var t: float = slot.age
	var pop: float = clampf(t / EXPLOSION_FLASH_TIME, 0.0, 1.0)
	var billow: float = clampf((t - EXPLOSION_FLASH_TIME) / (EXPLOSION_FADE_TIME - EXPLOSION_FLASH_TIME), 0.0, 1.0)
	var k: float = lerpf(0.7, 1.05, 1.0 - (1.0 - pop) * (1.0 - pop)) + (PAINT_PEAK_K - 1.05) * billow
	var cool: float = clampf((t - EXPLOSION_FLASH_TIME) / (EXPLOSION_SETTLE_TIME - EXPLOSION_FLASH_TIME), 0.0, 1.0)
	var fade: float = clampf((t - EXPLOSION_FADE_TIME) / (EXPLOSION_LIFE - EXPLOSION_FADE_TIME), 0.0, 1.0)
	var col: Color = _blast_flash(slot.paint_tint).lerp(EXPLOSION_EMBER_COLOR, cool)
	col.a = lerpf(EXPLOSION_PEAK_ALPHA, EXPLOSION_EMBER_ALPHA, cool) * (1.0 - fade * fade)
	slot.quad.scale = Vector2.ONE * slot.paint_base_scale * k
	slot.quad.position.y = -EXPLOSION_LIFT - 26.0 * billow
	slot.quad.rotation = slot.paint_rot + slot.paint_spin * t
	slot.quad.modulate = col


## Floor sunburst: snaps to full size in 0.05 s and fades smoothly out of 0.78 alpha over 0.26 s.
func _tick_radiance(slot: FxSlot) -> void:
	var rise := clampf(slot.age / 0.33, 0.0, 1.0)
	slot.nova_cloud.position = Vector2.UP * lerpf(21.0, 47.0, rise)
	slot.nova_cloud.scale = Vector2.ONE * slot.paint_base_scale * lerpf(0.34, 0.73, smoothstep(0.0, 0.42, rise))
	slot.nova_cloud.modulate = Color(1.18, 1.10, 0.94, 1.0 - smoothstep(0.40, 1.0, rise))
	if slot.age >= NOVA_LIFE:
		slot.quad.visible = false
		return
	var pop: float = clampf(slot.age / 0.05, 0.0, 1.0)
	var col: Color = _blast_flash(slot.paint_tint)
	col.a = NOVA_ALPHA * (1.0 - smoothstep(0.2, 1.0, slot.age / NOVA_LIFE))
	slot.quad.scale = Vector2.ONE * slot.paint_base_scale * lerpf(0.6, 1.0, 1.0 - (1.0 - pop) * (1.0 - pop))
	slot.quad.rotation = slot.paint_rot + slot.paint_spin * slot.age
	slot.quad.modulate = col


## The bright face of the painted crescent is on +X. Squash across the
## swing in local space so up, down and diagonal strikes share the same reach.
func _tick_slash(slot: FxSlot) -> void:
	var p: float = clampf(slot.age / SLASH_LIFE, 0.0, 1.0)
	var k := slot.paint_base_scale * lerpf(0.98, 1.04, 1.0 - (1.0 - p) * (1.0 - p))
	slot.quad.scale = Vector2(k, k * SLASH_TILT_Y * slot.paint_flip)
	slot.quad.rotation = slot.paint_rot + slot.paint_flip * lerpf(-0.15, 0.17, p)
	slot.quad.modulate = Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.54, 1.0, p))


## Additive warm bounce-light pool on the floor (broad radial, ground z-layer) living as long as the blast.
## squash: apply the isometric Y squash (skip when the slot pivot is already squashed).
func _use_floor_flash(slot: FxSlot, diameter_px: float, color: Color, squash: bool, life: float) -> void:
	slot.floor_flash = true
	slot.flash_color = color
	slot.flash_life = life
	slot.quad2.visible = true
	slot.quad2.texture = FxMaterials.light_pool_texture()
	slot.quad2.material = FxMaterials.additive_material()
	var sx: float = diameter_px * POOL_PENUMBRA / float(FxMaterials.light_pool_texture().get_width())
	slot.quad2.scale = Vector2(sx, sx * (RING_ISO_Y if squash else 1.0))
	slot.quad2.position = Vector2.ZERO
	slot.quad2.rotation = 0.0
	slot.quad2.z_index = ground_fx_z_index
	slot.quad2.modulate = color


func _tick_flash(slot: FxSlot) -> void:
	if slot.age >= slot.flash_life:
		slot.quad2.visible = false
		return
	var c: Color = slot.flash_color
	c.a = slot.flash_color.a * (1.0 - smoothstep(0.3, 1.0, slot.age / slot.flash_life))
	slot.quad2.modulate = c


## Drives quad2: the floor-flash fade, or the shockwave-ring progress (never longer than ring_life).
func _tick_ring(slot: FxSlot, p: float) -> void:
	if not slot.quad2.visible:
		return
	if slot.floor_flash:
		_tick_flash(slot)
		return
	var rp: float = p
	if slot.ring_life > 0.0:
		if slot.age >= slot.ring_life:
			slot.quad2.visible = false
			return
		rp = slot.age / slot.ring_life
	var m2: ShaderMaterial = slot.quad2.material as ShaderMaterial
	if m2 != null:
		m2.set_shader_parameter("progress", rp)


## Faint floor-aura shockwave: always under the actors, a flat (1.0, 0.52) ellipse, alpha <= 0.34 and
## muted so no neon or white circle ever reads as floating over a character.
func _use_ring(slot: FxSlot, size_px: float, color: Color, ring_life: float = 0.0) -> void:
	slot.quad2.visible = true
	# a ground quad may already have squashed the pivot; compensate so the ellipse is always 0.52 tall
	slot.quad2.scale = Vector2(size_px / 8.0, size_px / 8.0 * RING_ISO_Y / slot.pivot.scale.y)
	slot.quad2.position = Vector2.ZERO
	slot.quad2.z_index = ground_fx_z_index
	if slot.quad2_mat != null:
		var muted: Color = color.lerp(Color(0.62, 0.48, 0.36), 0.35)
		slot.quad2_mat.set_shader_parameter("shape", 3)
		slot.quad2_mat.set_shader_parameter("burst", false)
		slot.quad2_mat.set_shader_parameter("color", muted)
		slot.quad2_mat.set_shader_parameter("core_white", RING_CORE_WHITE)
		slot.quad2_mat.set_shader_parameter("fade", RING_MAX_ALPHA)
		slot.quad2_mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
		slot.quad2_mat.set_shader_parameter("progress", 0.0)
	slot.ring_life = minf(ring_life, RING_MAX_LIFE) if ring_life > 0.0 else 0.0


## Expanding scorch ring on the tiles, under the actors. The explosion's pivot is never squashed.
func _use_shock(slot: FxSlot, diameter_px: float) -> void:
	slot.shock.visible = true
	slot.shock.scale = Vector2(diameter_px / 8.0, diameter_px / 8.0 * RING_ISO_Y / slot.pivot.scale.y)
	slot.shock.z_index = ground_fx_z_index
	if slot.shock_mat != null:
		slot.shock_mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
		slot.shock_mat.set_shader_parameter("progress", 0.0)


func _tick_shock(slot: FxSlot) -> void:
	if slot.age >= SHOCK_LIFE:
		slot.shock.visible = false
		return
	if slot.shock_mat != null:
		slot.shock_mat.set_shader_parameter("progress", slot.age / SHOCK_LIFE)


## Keep the hot core behind bodies and inside the painted flame.
func _use_glint(slot: FxSlot, diameter_px: float, offset: Vector2, ang: float) -> void:
	var size_px: float = minf(diameter_px, GLINT_DIAMETER) / FLARE_TEX_SIZE
	slot.glint.visible = true
	slot.glint.z_index = ground_fx_z_index + 3
	slot.glint.material = FxMaterials.additive_material()
	slot.glint.position = offset
	slot.glint.rotation = ang
	slot.glint.scale = Vector2(size_px, size_px * 0.83)
	slot.glint.modulate = Color(GLINT_COLOR, GLINT_ALPHA)


func _tick_glint(slot: FxSlot) -> void:
	if slot.age >= GLINT_LIFE:
		slot.glint.visible = false
		return
	var p: float = slot.age / GLINT_LIFE
	slot.glint.modulate.a = GLINT_ALPHA * (1.0 - p * p * p)


## IMPACT_COLOR leaned toward the god tint and held under the same cap, for stars and shards.
func _impact_tint(tint: Color, amount: float) -> Color:
	var c: Color = IMPACT_COLOR.lerp(tint, amount)
	return Color(minf(c.r, IMPACT_COLOR.r), minf(c.g, IMPACT_COLOR.g), minf(c.b, IMPACT_COLOR.b), 1.0)


## One brief directional starburst: stretched along the blow, <= 52 px, 0.09 s, normal blend.
func _use_flare(slot: FxSlot, diameter_px: float, color: Color, ang: float, offset: Vector2 = Vector2.ZERO) -> void:
	var size_px: float = minf(diameter_px, CRIT_FLARE_DIAMETER) / FLARE_TEX_SIZE
	slot.flare_scale = Vector2(size_px, size_px * 0.72)
	slot.flare_color = color
	slot.quad.visible = true
	slot.quad.texture = FxMaterials.impact_star_texture()
	slot.quad.material = _unlit_paint
	slot.quad.position = offset
	slot.quad.rotation = ang
	slot.quad.z_index = air_fx_z_index
	slot.quad.scale = slot.flare_scale * 0.7
	slot.quad.modulate = slot.flare_color


func _tick_flare(slot: FxSlot) -> void:
	if slot.age >= FLARE_LIFE:
		slot.quad.visible = false
		return
	var p: float = slot.age / FLARE_LIFE
	slot.quad.scale = slot.flare_scale * lerpf(0.7, 1.0, minf(p * 3.0, 1.0))
	slot.quad.modulate.a = 1.0 - p * p


## `offset` moves the emission point away from the effect origin (e.g. the far end of a lightning arc).
func _burst(slot: FxSlot, tint: Color, dir: Vector2, spread_deg: float, v_min: float, v_max: float, lifetime: float, gravity: Vector2, size_min: float, size_max: float, offset: Vector2 = Vector2.ZERO) -> void:
	slot.sparks.visible = true
	slot.sparks.texture = FxMaterials.streak_texture()
	slot.sparks.color = Color(tint.r * 1.4, tint.g * 1.4, tint.b * 1.4, 1.0)
	_emit(slot, slot.sparks, dir, spread_deg, v_min, v_max, lifetime, gravity, size_min, size_max, offset)


## Same fan as _burst, thrown as non-additive tapered shards; `color` is used as is (see _impact_tint).
func _shards(slot: FxSlot, color: Color, dir: Vector2, spread_deg: float, v_min: float, v_max: float, lifetime: float, gravity: Vector2, size_min: float, size_max: float, offset: Vector2) -> void:
	slot.shards.color = color
	slot.shards.visible = true
	_emit(slot, slot.shards, dir, spread_deg, v_min, v_max, lifetime, gravity, size_min, size_max, offset)


func _emit(slot: FxSlot, p: CPUParticles2D, dir: Vector2, spread_deg: float, v_min: float, v_max: float, lifetime: float, gravity: Vector2, size_min: float, size_max: float, offset: Vector2) -> void:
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
	p.angular_velocity_min = 0.0
	p.angular_velocity_max = 0.0
	p.global_position = slot.root.global_position + offset
	p.restart()
	p.emitting = true
	slot.life = maxf(slot.life, lifetime + 0.05)


func _dispatch(slot: FxSlot, effect_id: String, dir: Vector2, tint: Color, s: float) -> void:
	var ang: float = dir.angle()
	var mat: ShaderMaterial = null
	match effect_id:
		"slash_1", "slash_2", "slash_3":
			var idx := 1 if effect_id == "slash_1" else (2 if effect_id == "slash_2" else 3)
			_start_slash(slot, dir, tint, s, SLASH_SIZES[idx - 1], -1.0 if idx == 2 else 1.0)
		"dash_strike":
			_start_slash(slot, dir, tint, s, DASH_STRIKE_SIZE, 1.0)
		"hit_spark":
			_use_flare(slot, minf(HIT_FLARE_DIAMETER * s, HIT_FLARE_DIAMETER), IMPACT_COLOR, ang)
			slot.life = 0.16
			_shards(slot, _impact_tint(tint, 0.35), dir, 20.0, 340.0 * s, 760.0 * s, 0.18, Vector2(0.0, 140.0), 0.6, 1.05, Vector2.ZERO)
		"crit_burst":
			_use_flare(slot, CRIT_FLARE_DIAMETER, IMPACT_COLOR, ang)
			slot.life = 0.2
			_shards(slot, _impact_tint(tint.lightened(0.4), 0.45), dir, 30.0, 420.0 * s, 880.0 * s, 0.24, Vector2(0.0, 180.0), 0.8, 1.3, Vector2.ZERO)
		"explosion":
			var ek: float = clampf(s, 0.7, 1.0)
			var ed: float = EXPLOSION_PEAK_DIAMETER / PAINT_PEAK_K * ek
			var lift: Vector2 = Vector2(0.0, -EXPLOSION_LIFT)
			_use_sprite(slot, FxMaterials.explosion_texture(), EXPLOSION_TEX_SIZE, ed, false, lift, tint, PAINT_FIRE, _rng.randf_range(-PI, PI), _random_spin(0.25, 0.5))
			slot.quad.z_index = ground_fx_z_index + 2
			_tick_fire(slot)
			_use_floor_flash(slot, EXPLOSION_POOL_DIAMETER * ek, EXPLOSION_POOL_COLOR, true, 0.21)
			slot.life = EXPLOSION_LIFE
			_blast_layers(slot, lift, ek, ang)
			_shards(slot, Color(1.46, 1.04, 0.59), Vector2.UP, 128.0, 490.0 * s, 930.0 * s, 0.34, Vector2(0.0, 420.0), 0.75, 1.35, lift)
			spawn_decal("scorch", slot.root.global_position, _rng.randf_range(0.0, TAU), tint.darkened(0.2))
			spawn_decal("crack", slot.root.global_position, _rng.randf_range(0.0, TAU), tint.darkened(0.3))
		"doom_drop":
			# crisp localised crimson-and-ink blade stab + a 150 px burst ring; never a tall laser
			var dc: float = clampf(s, 0.8, 1.3)
			var dh: float = 270.0 * dc
			mat = _use_quad(slot, "impact_sword", Vector2(150.0 * dc, dh), false, 0.0)
			slot.quad.position = Vector2(0.0, -dh * 0.5 + 8.0 * dc)
			if mat != null:
				mat.set_shader_parameter("tint", tint)
				mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
			_use_ring(slot, 150.0 * dc, tint)
			slot.life = 0.7
			_burst(slot, tint.lightened(0.2), Vector2.UP, 75.0, 140.0 * s, 380.0 * s, 0.5, Vector2(0.0, 420.0), 0.8, 1.5)
		"nova_burst":
			# A compact cloud rises from the flat golden rays, both behind the combatants.
			var nk: float = clampf(s, 0.7, 1.0)
			var contact: Vector2 = Vector2(0.0, -GLINT_HEIGHT)
			_use_sprite(slot, FxMaterials.radiance_texture(), EXPLOSION_TEX_SIZE, NOVA_PEAK_DIAMETER * nk, true, Vector2.ZERO, tint, PAINT_RADIANCE, _rng.randf_range(-0.2, 0.2), _random_spin(0.05, 0.14))
			slot.pivot.scale = Vector2(1.0, NOVA_ISO_Y)
			slot.nova_cloud.show()
			_tick_radiance(slot)
			_use_floor_flash(slot, NOVA_POOL_DIAMETER * nk, NOVA_POOL_COLOR, false, 0.15)
			slot.life = NOVA_LIFE
			_blast_layers(slot, contact, nk * 0.90, ang)
			_shards(slot, Color(1.0, 0.86, 0.5), dir, 70.0, 380.0 * s, 760.0 * s, 0.28, Vector2(0.0, 260.0), 0.5, 0.9, contact)
		"chain_lightning":
			var vec: Vector2 = dir if dir.length() > 2.0 else dir.normalized() * 260.0 * s
			slot.bolt_target = vec
			slot.bolt.visible = true
			slot.bolt_glow.visible = true
			var bolt_col := Color(1.65, 1.55, 1.15, 1.0)
			slot.bolt.default_color = bolt_col
			slot.bolt_glow.default_color = Color(0.55, 0.92, 1.45, 0.42)
			slot.bolt.width = 4.5
			slot.bolt_glow.width = 14.0
			slot.bolt.modulate.a = 1.0
			slot.bolt_glow.modulate.a = 1.0
			slot.bolt_timer = 0.0
			_roll_bolt(slot)
			# lightning terminus: pale blue star held under the bloom threshold, so it cannot whiten a struck body
			_use_flare(slot, minf(44.0 * s, HIT_FLARE_DIAMETER), Color(0.84, 1.02, 1.18, 1.0), vec.angle(), vec)
			slot.life = BOLT_LIFE
			_burst(slot, bolt_col, vec, 65.0, 120.0 * s, 300.0 * s, 0.1, Vector2.ZERO, 0.6, 1.0, vec)
		"deflect_ripple":
			_use_ring(slot, minf(88.0 * s, DEFLECT_RING_MAX_DIAMETER), tint, RING_MAX_LIFE)
			slot.life = 0.3
			_burst(slot, tint.lightened(0.5), dir, 55.0, 200.0 * s, 480.0 * s, 0.28, Vector2.ZERO, 0.8, 1.3)
		"wall_slam":
			# directional stone-shatter shockwave cone + flying rock/ember chips + impact crack decal
			var wc: float = clampf(s, 0.8, 1.5)
			mat = _use_quad(slot, "telegraph_ring", Vector2(330.0, 330.0) * wc, true, _floor_angle(dir))
			if mat != null:
				mat.set_shader_parameter("shape", 1)
				mat.set_shader_parameter("burst", true)
				mat.set_shader_parameter("arc_degrees", 105.0)
				mat.set_shader_parameter("color", tint)
				mat.set_shader_parameter("fill_alpha", 0.2)
				mat.set_shader_parameter("fade", 1.0)
			_use_ring(slot, 190.0 * wc, tint)
			slot.life = 0.42
			_burst(slot, tint.lightened(0.3), dir, 80.0, 200.0 * s, 640.0 * s, 0.5, Vector2(0.0, 520.0), 1.0, 2.0)
			spawn_decal("crack", slot.root.global_position, ang, tint.darkened(0.1))
		"dash_burst":
			clear_dash_trail()
			_use_ring(slot, 94.0 * s, tint)
			slot.life = 0.34
			_burst(slot, tint, -dir, 25.0, 100.0 * s, 275.0 * s, 0.19, Vector2.ZERO, 0.45, 0.85)
		"spawn_portal":
			var pd: float = PORTAL_DIAMETER * clampf(s, 0.8, 1.25)
			mat = _use_quad(slot, "summon_vortex", Vector2(pd, pd * 1.25), false, 0.0)
			mat.set_shader_parameter("progress", 0.0)
			slot.quad.z_index = ground_fx_z_index
			slot.quad.position.y = -pd * 0.275
			slot.pulse_alpha = PORTAL_MAX_ALPHA
			slot.life = 0.85
		"skid_dust":
			var dust := slot.smoke
			dust.texture = FxMaterials.smoke_puff_texture()
			dust.emission_sphere_radius = 8.0
			dust.color = Color(tint, 0.56)
			dust.show()
			slot.life = 0.24
			_emit(slot, dust, -dir, 34.0, 42.0, 134.0, 0.23, Vector2.UP * 65.0, 0.22, 0.49, Vector2.ZERO)
		"boon_burst":
			# clean radial shockwave ring + a soft golden aura pillar (<= 280 px, feathered to 0 alpha)
			var bh: float = minf(PILLAR_MAX_HEIGHT, 240.0 * clampf(s, 0.8, 1.15))
			mat = _use_quad(slot, "boon_light_shaft", Vector2(150.0, bh), false, 0.0)
			slot.quad.position = Vector2(0.0, -bh * 0.5)
			if mat != null:
				mat.set_shader_parameter("tint", tint)
				mat.set_shader_parameter("intensity", 1.0)
				mat.set_shader_parameter("seed", _rng.randf_range(0.0, 60.0))
			_use_ring(slot, 340.0 * clampf(s, 0.8, 1.3), tint)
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
			_use_ring(slot, 460.0 * clampf(s, 0.8, 1.3), tint)
			slot.life = 1.1
			_burst(slot, tint.lightened(0.4), Vector2.UP, 180.0, 160.0 * s, 520.0 * s, 0.9, Vector2(0.0, -60.0), 1.0, 1.8)
		"blade_rift":
			mat = _use_quad(slot, "telegraph_ring", Vector2(760.0, 760.0) * s, true, _floor_angle(dir))
			if mat != null:
				mat.set_shader_parameter("shape", 2)
				mat.set_shader_parameter("burst", true)
				mat.set_shader_parameter("lane_half_width", 0.1)
				mat.set_shader_parameter("color", tint)
				mat.set_shader_parameter("fade", 1.0)
			_use_ring(slot, 220.0 * s, tint)
			slot.life = 0.42
			_burst(slot, tint.lightened(0.3), dir, 25.0, 300.0 * s, 800.0 * s, 0.4, Vector2.ZERO, 0.9, 1.6)
		"tide_wave":
			mat = _use_quad(slot, "telegraph_ring", Vector2(820.0, 820.0) * s, true, _floor_angle(dir))
			if mat != null:
				mat.set_shader_parameter("shape", 1)
				mat.set_shader_parameter("burst", true)
				mat.set_shader_parameter("arc_degrees", 150.0)
				mat.set_shader_parameter("color", tint)
				mat.set_shader_parameter("fade", 1.0)
			slot.life = 0.62
			_burst(slot, tint.lightened(0.3), dir, 70.0, 120.0 * s, 420.0 * s, 0.6, Vector2(0.0, 100.0), 0.8, 1.4)
		"enemy_banish":
			_use_ring(slot, 220.0 * s, tint)
			slot.life = 0.5
			_burst(slot, tint, Vector2.UP, 60.0, 70.0 * s, 280.0 * s, 0.75, Vector2(0.0, -120.0), 0.8, 1.5)
		_:
			_release(slot)


## Rotation inside a floor-squashed pivot that makes a cone or lane point along `dir` on screen.
func _floor_angle(dir: Vector2) -> float:
	return Vector2(dir.x, dir.y / RING_ISO_Y).angle()


func _blast_layers(slot: FxSlot, lift: Vector2, size: float, angle: float) -> void:
	_use_shock(slot, SHOCK_DIAMETER * size)
	_use_glint(slot, GLINT_DIAMETER * size, lift, angle)
	_burst(slot, Color("#ffc568"), Vector2.UP, 106.0, 270.0, 620.0, 0.27, Vector2.DOWN * 350.0, 0.42, 0.86, lift)
	var smoke := slot.smoke
	smoke.texture = _billow_texture
	smoke.color = Color.WHITE
	var fire := slot.paint_mode == PAINT_FIRE
	smoke.emission_sphere_radius = (89.0 if fire else 39.0) * size
	smoke.show()
	_emit(slot, smoke, Vector2.UP, 75.0, 90.0, 205.0, 0.39, Vector2.UP * 125.0, 0.70 * size, (1.46 if fire else 1.05) * size, lift)


func _start_slash(slot: FxSlot, dir: Vector2, tint: Color, s: float, size_px: float, flip: float) -> void:
	var sz: float = clampf(size_px * minf(s, SLASH_MAX_SCALE), 225.0, 275.0)
	var heading: Vector2 = dir.normalized()
	_use_sprite(slot, FxMaterials.slash_texture(), SLASH_TEX_SIZE, sz, false, heading * Vector2(32, 9), tint, PAINT_SLASH, heading.angle(), 0.0)
	slot.quad.self_modulate = Color(_slash_flash(tint), SLASH_PEAK_ALPHA)
	slot.slash_ink.self_modulate = SLASH_HDR
	slot.slash_ink.show()
	slot.paint_flip = flip
	slot.life = SLASH_LIFE
	_tick_slash(slot)
	_shards(slot, Color(1.38, 1.08, 0.58), heading.rotated(flip * 0.46), 17.0, 200.0, 460.0, 0.14, Vector2.ZERO, 0.45, 0.86, slot.quad.position + heading * sz * 0.40)


## Bisect the span three times in place. Alternating signed offsets form
## hard corners, while the endpoints stay pinned to the two actors.
func _roll_bolt(slot: FxSlot) -> void:
	var tgt: Vector2 = slot.bolt_target
	var along := tgt.normalized()
	var perp := along.orthogonal() * (-1.0 if _rng.randf() < 0.5 else 1.0)
	var amplitude := minf(1.0, tgt.length() / 155.0)
	var stride := BOLT_POINTS - 1
	slot.bolt.set_point_position(0, Vector2.ZERO)
	slot.bolt.set_point_position(stride, tgt)
	while stride > 1:
		var half := stride >> 1
		for left: int in range(0, BOLT_POINTS - 1, stride):
			var mid := left + half
			var a := slot.bolt.get_point_position(left)
			var b := slot.bolt.get_point_position(left + stride)
			var travel := along.dot(a.lerp(b, _rng.randf_range(0.43, 0.57)))
			var kink := _rng.randf_range(24.0, 42.0) * amplitude * (1.0 if mid % 2 == 0 else -1.0)
			slot.bolt.set_point_position(mid, along * travel + perp * kink)
		stride = half
	for i: int in BOLT_POINTS:
		slot.bolt_glow.set_point_position(i, slot.bolt.get_point_position(i))


# ------------------------------------------------------------------------------------------
# Frame update
# ------------------------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _ribbon.visible:
		_ribbon_age += delta
		_ribbon.modulate.a = 0.76 * (1.0 - smoothstep(0.025, RIBBON_FADE, _ribbon_age))
		for i: int in _ghost_count:
			_ghosts[i].modulate.a = GHOST_OPACITY[_ghost_count - 1 - i] * (1.0 - smoothstep(0.015, RIBBON_FADE, _ribbon_age))
		if _ribbon_age >= RIBBON_FADE:
			clear_dash_trail()
	var any_fx: bool = _ribbon.visible
	for slot: FxSlot in _slots:
		if not slot.active:
			continue
		slot.age += delta
		if slot.age >= slot.life:
			_release(slot)
			continue
		any_fx = true
		var p: float = slot.age / slot.life
		if slot.painterly:
			_tick_painterly(slot)
			_tick_ring(slot, p)
		else:
			var qm: ShaderMaterial = slot.quad.material as ShaderMaterial
			if slot.quad.visible and qm != null:
				qm.set_shader_parameter("progress", p)
			_tick_ring(slot, p)
		if slot.flare_scale != Vector2.ZERO:
			_tick_flare(slot)
		if slot.shock.visible:
			_tick_shock(slot)
		if slot.glint.visible:
			_tick_glint(slot)
		if slot.pulse_alpha > 0.0:
			slot.root.modulate.a = minf(slot.pulse_alpha, PORTAL_MAX_ALPHA) * (0.78 + 0.22 * sin(slot.age * 14.0)) * _density_alpha()
		if slot.bolt.visible:
			var bp: float = slot.age / BOLT_LIFE
			if bp >= 1.0:
				slot.bolt.visible = false
				slot.bolt_glow.visible = false
				continue
			slot.bolt_timer += delta
			if slot.bolt_timer >= 0.035:
				slot.bolt_timer = 0.0
				_roll_bolt(slot)
			slot.bolt.modulate.a = 1.0 - bp * bp
			slot.bolt_glow.modulate.a = 1.0 - bp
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
