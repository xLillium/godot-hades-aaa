class_name StyxAttackWarning
extends MeshInstance2D

## One ground mesh per attack. Only the shader clock changes during windup.
enum Shape { DISC, CONE, LANE }
var _ink: ShaderMaterial
var _extent: Vector2
var _room: ChamberBuilder
var _bounds: Rect2


func setup(room: ChamberBuilder, origin: Vector2, heading: Vector2, shape: Shape, reach: float, half_width: float, arc: float, tint: Color) -> void:
	_room = room
	z_as_relative = false
	z_index = 3
	global_position = origin
	global_rotation = heading.angle() if shape != Shape.DISC else 0.0
	# The supplied shader places its danger boundary at 0.96 in signed UVs.
	_extent = Vector2.ONE * (reach / 0.96)
	if shape == Shape.LANE:
		_extent.y = half_width / 0.8
	_bounds = Rect2(-_extent, _extent * 2.0)
	if shape != Shape.DISC:
		_bounds.position.x = -3.0
		_bounds.size.x = _extent.x + 3.0
	if shape == Shape.CONE:
		# A volley covers only a narrow sector of its enclosing disc.
		var lateral := reach * sin(deg_to_rad(arc * 0.5)) + 4.0
		_bounds.position.y = -lateral
		_bounds.size.y = 2.0 * lateral
	_ink = AssetRegistry.make_shader_material("telegraph_ring")
	material = _ink
	_ink.set_shader_parameter("shape", int(shape))
	_ink.set_shader_parameter("arc_degrees", arc)
	_ink.set_shader_parameter("lane_half_width", 0.8)
	_ink.set_shader_parameter("color", tint)
	_ink.set_shader_parameter("fill_alpha", 0.26)
	_ink.set_shader_parameter("edge_width", clampf(2.5 / reach, 0.008, 0.045))
	_ink.set_shader_parameter("hatch_freq", 0.0)
	_ink.set_shader_parameter("fade", 0.76)
	charge(0.0)
	_build_surface()


func follow_origin(at: Vector2) -> void:
	if global_position.distance_squared_to(at) > 1.0:
		global_position = at
		_build_surface()


func _build_surface() -> void:
	var quad := PackedVector2Array([_bounds.position, Vector2(_bounds.end.x, _bounds.position.y), _bounds.end, Vector2(_bounds.position.x, _bounds.end.y)])
	var patches: Array[PackedVector2Array] = []
	if is_instance_valid(_room):
		var local_from_room := global_transform.affine_inverse() * _room.global_transform
		var room_quad := local_from_room.affine_inverse() * quad
		for patch: PackedVector2Array in _room.clip_ground_area(room_quad):
			patches.append(local_from_room * patch)
	else:
		patches.append(quad)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for patch: PackedVector2Array in patches:
		var first := points.size()
		for p: Vector2 in patch:
			points.append(p)
			uvs.append(Vector2.ONE * 0.5 + p / (_extent * 2.0))
		for i: int in range(1, patch.size()-1):
			indices.append_array(PackedInt32Array([first, first+i, first+i+1]))
	if indices.is_empty():
		mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = surface


func charge(fraction: float) -> void:
	_ink.set_shader_parameter("progress", clampf(fraction, 0.0, 1.0))


func impact() -> void:
	charge(1.0)
	var release := create_tween()
	release.tween_interval(0.04)
	release.tween_property(_ink, "shader_parameter/fade", 0.0, 0.06)
	release.tween_callback(queue_free)
