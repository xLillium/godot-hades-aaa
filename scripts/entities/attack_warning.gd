class_name StyxAttackWarning
extends MeshInstance2D

## One ground mesh per attack. Only the shader clock changes during windup.
enum Shape { DISC, CONE, LANE, PLATE, PHASE_SIGIL }
const FLOOR_SCALE := Vector2(1.0, 0.50)
const MAX_OPACITY := 0.52
const ORIGIN_RADIUS := 26.0
const DEFAULT_EDGE := Color("#ffe49c")
var _ink: ShaderMaterial
const FLOOR_RUNE := preload("res://scripts/entities/floor_rune.gdshader")
var _room: ChamberBuilder
var _bounds: Rect2
var _source_offset := Vector2.ZERO


static func paint(host: Node2D, room: ChamberBuilder, origin: Vector2, heading: Vector2, shape: Shape, reach: float, half_width: float, arc: float, tint: Color, edge: Color = DEFAULT_EDGE) -> StyxAttackWarning:
	var warning := StyxAttackWarning.new()
	if shape == Shape.PHASE_SIGIL:
		host.add_child(warning)
		warning.self_modulate.a = MAX_OPACITY
	elif is_instance_valid(room) and is_instance_valid(room.warning_layer):
		room.warning_layer.add_child(warning)
	else:
		host.get_parent().add_child(warning)
		warning.self_modulate.a = MAX_OPACITY
	warning.setup(room, origin, heading, shape, reach, half_width, arc, tint, edge)
	return warning


func setup(room: ChamberBuilder, origin: Vector2, heading: Vector2, shape: Shape, reach: float, half_width: float, arc: float, tint: Color, edge: Color = DEFAULT_EDGE) -> void:
	_room = room
	z_as_relative = false
	z_index = 2
	global_position = origin
	global_rotation = heading.angle() if shape in [Shape.CONE, Shape.LANE] else 0.0
	if shape in [Shape.DISC, Shape.PHASE_SIGIL]:
		scale = FLOOR_SCALE
	if edge == DEFAULT_EDGE and is_instance_valid(room):
		if room.biome_id == "sanctum":
			edge = Color("#ff4f7e")
		elif room.biome_id == "asphodel":
			edge = Color("#ff4d88") if shape == Shape.DISC else Color("#ffe8a0")
	# Geometry is in world pixels so the feather width stays consistent at every attack range.
	var half_arc := deg_to_rad(arc * 0.5)
	var pad := 8.0
	var extent := Vector2.ONE * (reach + pad)
	_bounds = Rect2(-extent, extent * 2.0)
	if shape == Shape.PLATE:
		_bounds = Rect2(-reach - pad, -half_width - pad, 2.0 * (reach + pad), 2.0 * (half_width + pad))
	elif shape in [Shape.CONE, Shape.LANE]:
		var lateral := maxf(ORIGIN_RADIUS, half_width if shape == Shape.LANE else reach * sin(half_arc))
		_bounds = Rect2(-ORIGIN_RADIUS, -lateral - pad, ORIGIN_RADIUS + maxf(reach, ORIGIN_RADIUS) + pad, 2.0 * (lateral + pad))
	_ink = ShaderMaterial.new()
	_ink.shader = FLOOR_RUNE
	material = _ink
	_ink.set_shader_parameter("shape", int(shape))
	_ink.set_shader_parameter("reach", reach)
	_ink.set_shader_parameter("half_width", half_width)
	_ink.set_shader_parameter("cone_normal", Vector2(-sin(half_arc), cos(half_arc)))
	_ink.set_shader_parameter("pigment", tint)
	_ink.set_shader_parameter("leading_color", edge)
	_ink.set_shader_parameter("origin_radius", ORIGIN_RADIUS)
	charge(0.0)
	_build_surface()


static func floor_distance(a: Vector2, b: Vector2) -> float:
	return ((b - a) / FLOOR_SCALE).length()


func follow_origin(at: Vector2) -> void:
	if global_position.distance_squared_to(at) > 1.0:
		global_position = at
		_build_surface()


## A mortar locks its impact disc to the target, but launches from a different
## flagstone. Both marks share the same clipped floor mesh during the windup.
func follow_caster(at: Vector2, heading: Vector2) -> void:
	var local := to_local(at)
	if _source_offset.distance_squared_to(local) < 0.01:
		return
	_source_offset = local
	_ink.set_shader_parameter("source_offset", local)
	_ink.set_shader_parameter("source_axis", (heading / FLOOR_SCALE).normalized())
	_build_surface()


func release_caster() -> void:
	_source_offset = Vector2.ZERO
	_ink.set_shader_parameter("mark_origin", false)
	_build_surface()


func _build_surface() -> void:
	var bounds := _bounds
	if not _source_offset.is_zero_approx():
		bounds = bounds.merge(Rect2(_source_offset - Vector2.ONE * ORIGIN_RADIUS, Vector2.ONE * ORIGIN_RADIUS * 2.0))
	var quad := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	var patches: Array[PackedVector2Array] = []
	if is_instance_valid(_room):
		var local_from_room := global_transform.affine_inverse() * _room.global_transform
		var room_quad := local_from_room.affine_inverse() * quad
		for patch: PackedVector2Array in _room.clip_ground_area(room_quad):
			patches.append(local_from_room * patch)
	else:
		patches.append(quad)
	var points := PackedVector2Array()
	var indices := PackedInt32Array()
	for patch: PackedVector2Array in patches:
		var first := points.size()
		points.append_array(patch)
		for i: int in range(1, patch.size()-1):
			indices.append_array(PackedInt32Array([first, first+i, first+i+1]))
	if indices.is_empty():
		mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = surface


func charge(fraction: float) -> void:
	_ink.set_shader_parameter("progress", clampf(fraction, 0.0, 1.0))


func begin_nova_wave() -> void:
	_ink.set_shader_parameter("wave_only", true)
	charge(0.0)


func impact() -> void:
	charge(1.0)
	var release := create_tween()
	release.tween_interval(0.035)
	release.tween_property(self, "self_modulate:a", 0.0, 0.10)
	release.tween_callback(queue_free)
