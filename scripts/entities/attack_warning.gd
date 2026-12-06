class_name StyxAttackWarning
extends MeshInstance2D

## One ground mesh per attack. Only the shader clock changes during windup.
enum Shape { DISC, CONE, LANE }
var _ink: ShaderMaterial
const FLOOR_RUNE := preload("res://scripts/entities/floor_rune.gdshader")
var _room: ChamberBuilder
var _bounds: Rect2


func setup(room: ChamberBuilder, origin: Vector2, heading: Vector2, shape: Shape, reach: float, half_width: float, arc: float, tint: Color) -> void:
	_room = room
	z_as_relative = false
	z_index = 3
	global_position = origin
	global_rotation = heading.angle() if shape != Shape.DISC else 0.0
	# Geometry is in world pixels so the feather width stays consistent at every attack range.
	var half_arc := deg_to_rad(arc * 0.5)
	var pad := 6.0 # Includes the dark outer bevel and its antialiased edge.
	var extent := Vector2.ONE * (reach + pad)
	_bounds = Rect2(-extent, extent * 2.0)
	if shape != Shape.DISC:
		var lateral := half_width if shape == Shape.LANE else reach * sin(half_arc)
		_bounds = Rect2(-pad, -lateral - pad, reach + 2.0 * pad, 2.0 * (lateral + pad))
	_ink = ShaderMaterial.new()
	_ink.shader = FLOOR_RUNE
	material = _ink
	_ink.set_shader_parameter("shape", int(shape))
	_ink.set_shader_parameter("reach", reach)
	_ink.set_shader_parameter("half_width", half_width)
	_ink.set_shader_parameter("cone_normal", Vector2(-sin(half_arc), cos(half_arc)))
	_ink.set_shader_parameter("pigment", tint)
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


func impact() -> void:
	charge(1.0)
	var release := create_tween()
	release.tween_interval(0.04)
	release.tween_property(self, "self_modulate:a", 0.0, 0.06)
	release.tween_callback(queue_free)
