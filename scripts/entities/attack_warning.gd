class_name StyxAttackWarning
extends Node2D

## One reusable paint surface per attack. The chamber mask clips paint to walkable tiles.
enum Shape { DISC, CONE, LANE, PLATE, PHASE_SIGIL }
const FLOOR_SCALE := Vector2(1.0, 0.50)
const MAX_OPACITY := 0.86
const REACH_SAMPLES := 49
const ORIGIN_RADIUS := 26.0
const DEFAULT_EDGE := Color("#ffe49c")
var _ink := ShaderMaterial.new()
const FLOOR_RUNE := preload("res://scripts/entities/floor_rune.gdshader")
class RunePool extends Node2D:
	var idle: Array[StyxAttackWarning] = []
	var enemy_warnings: Array[StyxAttackWarning] = []
	var terrain: ImageTexture
	var world_to_cells: Transform2D

var _pool: RunePool
var _release_time: float = 0.0
var _bounds: Rect2
var _world_bounds: Rect2
var _hero: PlayerController
var _source_offset := Vector2.ZERO

var _shape: Shape
var _reach: float
var _half_width: float
var _half_arc: float
var _reach_samples := PackedFloat32Array()
var _ray := PhysicsRayQueryParameters2D.new()


func _init() -> void:
	_reach_samples.resize(REACH_SAMPLES)
	_ray.hit_from_inside = true
	_ink.shader = FLOOR_RUNE
	material = _ink


func _ready() -> void:
	set_process(false)


static func prewarm(room: ChamberBuilder) -> RunePool:
	var pool := room.warning_layer.get_node_or_null("RunePool") as RunePool
	if pool != null:
		return pool
	pool = RunePool.new()
	pool.name = "RunePool"
	room.warning_layer.add_child(pool)
	var size := room.grid.region.size
	# Each walkable cell stores its four drawable half-extents in grid units.
	# Inset just the banks to clear the broken lip of the painted floor.
	var field := Image.create_empty(size.x + 2, size.y + 2, false, Image.FORMAT_RGBA8)
	field.fill(Color(0, 0, 0, 0))
	for y: int in size.y:
		for x: int in size.x:
			var tile := Vector2i(x, y)
			if room.grid.is_point_solid(tile):
				continue
			field.set_pixel(x + 1, y + 1, Color(_bank_extent(room, tile + Vector2i.LEFT),
					_bank_extent(room, tile + Vector2i.UP), _bank_extent(room, tile + Vector2i.RIGHT),
					_bank_extent(room, tile + Vector2i.DOWN)))
	pool.terrain = ImageTexture.create_from_image(field)
	var half := StyxChamberData.HALF
	pool.world_to_cells = Transform2D(Vector2(0.5, -0.5) / half.x, Vector2(0.5, 0.5) / half.y,
			Vector2(size - Vector2i.ONE) * 0.5) * room.global_transform.affine_inverse()
	for i: int in 48:
		pool.idle.append(_new_rune(pool, pool))
	return pool


static func _bank_extent(room: ChamberBuilder, neighbor: Vector2i) -> float:
	return 1.0 if room.grid.region.has_point(neighbor) and not room.grid.is_point_solid(neighbor) else 0.88


static func _new_rune(parent: Node2D, pool: RunePool) -> StyxAttackWarning:
	var warning := StyxAttackWarning.new()
	warning._pool = pool
	warning.hide()
	if pool != null:
		warning._ink.set_shader_parameter("clip_floor", true)
		warning._ink.set_shader_parameter("terrain", pool.terrain)
	parent.add_child(warning)
	return warning


static func paint(host: Node2D, room: ChamberBuilder, origin: Vector2, heading: Vector2, shape: Shape, reach: float, half_width: float, arc: float, tint: Color, edge: Color = DEFAULT_EDGE, blocker_mask: int = 1) -> StyxAttackWarning:
	var warning: StyxAttackWarning
	if is_instance_valid(room) and is_instance_valid(room.warning_layer):
		var pool := prewarm(room)
		warning = _new_rune(pool, pool) if pool.idle.is_empty() else pool.idle.pop_back() as StyxAttackWarning
	else:
		warning = _new_rune(host.get_parent() as Node2D, null)
	warning._ray.exclude = [(host as CollisionObject2D).get_rid()] if host is CollisionObject2D else []
	if host is EnemyBase:
		warning._hero = (host as EnemyBase).hero
		if warning._pool != null:
			warning._pool.enemy_warnings.append(warning)
	warning.setup(room, origin, heading, shape, reach, half_width, arc, tint, edge, blocker_mask)
	return warning


func setup(room: ChamberBuilder, origin: Vector2, heading: Vector2, shape: Shape, reach: float, half_width: float, arc: float, tint: Color, edge: Color = DEFAULT_EDGE, blocker_mask: int = 1) -> void:
	_source_offset = Vector2.ZERO
	_release_time = 0.0
	self_modulate.a = MAX_OPACITY if _pool == null else 1.0
	show()
	z_as_relative = false
	z_index = 2
	global_position = origin
	global_rotation = heading.angle() if shape in [Shape.CONE, Shape.LANE] else 0.0
	scale = FLOOR_SCALE if shape in [Shape.DISC, Shape.PHASE_SIGIL] else Vector2.ONE
	var crest := Color("#fff4d8")
	if is_instance_valid(room):
		match room.biome_id:
			"asphodel":
				edge = Color("#ffd466")
				crest = Color("#fff0a8")
			"fury", "sanctum":
				edge = Color("#ff78b8")
				crest = Color("#ffeef8")
	# Geometry is in world pixels so the feather width stays consistent at every attack range.
	_shape = shape
	_reach = reach
	_half_width = half_width
	_half_arc = deg_to_rad(arc * 0.5)
	_ray.collision_mask = blocker_mask
	_update_occlusion()
	var pad := 8.0
	var extent := Vector2.ONE * (reach + pad)
	_bounds = Rect2(-extent, extent * 2.0)
	if shape == Shape.PLATE:
		_bounds = Rect2(-reach - pad, -half_width - pad, 2.0 * (reach + pad), 2.0 * (half_width + pad))
	elif shape in [Shape.CONE, Shape.LANE]:
		var lateral := maxf(ORIGIN_RADIUS, half_width if shape == Shape.LANE else reach * sin(_half_arc))
		_bounds = Rect2(-ORIGIN_RADIUS, -lateral - pad, ORIGIN_RADIUS + maxf(reach, ORIGIN_RADIUS) + pad, 2.0 * (lateral + pad))
	_update_floor_transform()
	_ink.set_shader_parameter("impacting", false)
	_ink.set_shader_parameter("wave_only", false)
	_ink.set_shader_parameter("mark_origin", true)
	_ink.set_shader_parameter("source_offset", Vector2.ZERO)
	_ink.set_shader_parameter("shape", int(shape))
	_ink.set_shader_parameter("reach", reach)
	_ink.set_shader_parameter("half_width", half_width)
	_ink.set_shader_parameter("cone_normal", Vector2(-sin(_half_arc), cos(_half_arc)))
	_ink.set_shader_parameter("inverse_half_arc", 1.0 / maxf(_half_arc, 0.001))
	_ink.set_shader_parameter("pigment", tint)
	_ink.set_shader_parameter("leading_color", edge)
	_ink.set_shader_parameter("crest_color", crest)
	charge(0.0)
	queue_redraw()


## A fan casts radial rays; a lane casts parallel rays across its full width.
## Sample only when planted or displaced. Open water can still be crossed by volleys.
func _update_occlusion() -> void:
	if _shape != Shape.CONE and _shape != Shape.LANE:
		return
	var space := get_world_2d().direct_space_state
	for i: int in REACH_SAMPLES:
		var across := 2.0 * float(i) / float(REACH_SAMPLES - 1) - 1.0
		var start := Vector2.ZERO
		var axis := Vector2.RIGHT
		if _shape == Shape.CONE:
			axis = axis.rotated(across * _half_arc)
		else:
			start.y = across * _half_width
		_ray.from = to_global(start)
		_ray.to = to_global(start + axis * _reach)
		var hit := space.intersect_ray(_ray)
		_reach_samples[i] = _reach if hit.is_empty() else maxf(0.0, _ray.from.distance_to(hit.position) - 2.0)
	_ink.set_shader_parameter("occlusion_reach", _reach_samples)


static func floor_distance(a: Vector2, b: Vector2) -> float:
	return ((b - a) / FLOOR_SCALE).length()


func follow_origin(at: Vector2) -> void:
	if global_position.distance_squared_to(at) > 1.0:
		global_position = at
		_update_floor_transform()
		_update_occlusion()


func _update_floor_transform() -> void:
	_world_bounds = global_transform * _bounds
	if _pool != null:
		# Use the rune's own transform, including the 2:1 disc squash. Camera
		# motion and CanvasGroup back-buffer coordinates never enter the mask.
		var cells := _pool.world_to_cells * global_transform
		_ink.set_shader_parameter(&"cell_x", cells.x)
		_ink.set_shader_parameter(&"cell_y", cells.y)
		_ink.set_shader_parameter(&"cell_origin", cells.origin)


## A mortar locks its impact disc to the target, but launches from a different
## flagstone. Both marks share the same clipped floor mesh during the windup.
func follow_caster(at: Vector2, _heading: Vector2) -> void:
	var local := to_local(at)
	if _source_offset.distance_squared_to(local) < 0.01:
		return
	_source_offset = local
	_ink.set_shader_parameter("source_offset", local)
	queue_redraw()


func release_caster() -> void:
	_source_offset = Vector2.ZERO
	_ink.set_shader_parameter("mark_origin", false)
	queue_redraw()


func _draw() -> void:
	draw_rect(_bounds, Color.WHITE)
	if not _source_offset.is_zero_approx() and not _bounds.grow(-14.0).has_point(_source_offset):
		draw_rect(Rect2(_source_offset - Vector2.ONE * 14.0, Vector2.ONE * 28.0), Color.WHITE)


func charge(fraction: float) -> void:
	_ink.set_shader_parameter("progress", clampf(fraction, 0.0, 1.0))
	if is_instance_valid(_hero) and _pool != null:
		var distance := global_position.distance_to(_hero.global_position)
		self_modulate.a = 1.0
		for other: StyxAttackWarning in _pool.enemy_warnings:
			if other != self and _world_bounds.intersects(other._world_bounds):
				var lead := distance - other.global_position.distance_to(_hero.global_position)
				self_modulate.a = minf(self_modulate.a, 1.0 - 0.32 * smoothstep(0.0, 96.0, lead))


func begin_nova_wave() -> void:
	_ink.set_shader_parameter("wave_only", true)
	charge(0.0)


func impact() -> void:
	charge(1.0)
	_ink.set_shader_parameter("impacting", true)
	_release_time = 0.23
	set_process(true)


func _process(dt: float) -> void:
	_release_time -= dt
	self_modulate.a = minf(self_modulate.a, smoothstep(0.0, 0.12, _release_time))
	if _release_time <= 0.0:
		dismiss()


func dismiss() -> void:
	set_process(false)
	if not visible:
		return
	hide()
	_hero = null
	if _pool == null:
		queue_free()
	else:
		_pool.enemy_warnings.erase(self)
		_pool.idle.append(self)
