class_name StyxDepth
extends MeshInstance2D

## Disconnected water diamonds share one indexed surface, UV field and material.
## The walls and reflected light beneath them are baked into the chamber.
func build(cells: Array[Vector2i], rows: Array, volcanic: bool) -> void:
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for cell: Vector2i in cells:
		var x := cell.x
		var y := cell.y
		# Inset only the banks. Neighbouring water tiles meet at their shared edge.
		var left := x - (0.50 if StyxChamberData.glyph(rows, x-1, y) == "~" else 0.21)
		var rear := y - (0.50 if StyxChamberData.glyph(rows, x, y-1) == "~" else 0.21)
		var right := x + (0.50 if StyxChamberData.glyph(rows, x+1, y) == "~" else 0.41)
		var front := y + (0.50 if StyxChamberData.glyph(rows, x, y+1) == "~" else 0.41)
		var first := vertices.size()
		var corners := PackedVector2Array([
			StyxChamberData.project(left, rear), StyxChamberData.project(right, rear),
			StyxChamberData.project(right, front), StyxChamberData.project(left, front)
		])
		for vertex: Vector2 in corners:
			vertices.append(vertex)
			uvs.append(vertex / Vector2(310, 160))
		indices.append_array(PackedInt32Array([first, first+1, first+2, first, first+2, first+3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = surface
	var chasm_material := AssetRegistry.make_shader_material("styx_chasm")
	if chasm_material != null:
		chasm_material.set_shader_parameter("molten", float(volcanic))
		chasm_material.set_shader_parameter("edge_soft", 0.0)
		material = chasm_material
	z_index = 1
	modulate.a = 0.62
