class_name ChamberBuilder
extends Node2D

const OPAQUE_FLOOR := preload("res://scripts/world/opaque_floor.gdshader")
const PAINT_SIZE := Vector2i(2048, 1280)
# Include the backdrop beyond the camera's maximum follow offset and shake.
const BAKE_WORLD_SCALE := 1.24
const CARDINALS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var index: int
var biome_id: String
var rows: Array
var actors: Node2D
var warning_layer: CanvasGroup
var arrival: Vector2
var portals: Array[Vector2] = []
var doors: Array[ChamberInteractable] = []
var traps: Array[TrapHazard] = []
var pillars: Array[StyxPillar] = []
var dialogue_overlay: Control
var _floor_boundary: PackedVector2Array
var _chasms: Array[PackedVector2Array] = []
var _chasm_bounds: Array[Rect2] = []
var grid: AStarGrid2D = AStarGrid2D.new()


func build(room_index: int) -> void:
	index = room_index
	biome_id = StyxChamberData.biome(index)
	rows = StyxChamberData.LAYOUTS[index]
	if biome_id == "asphodel":
		rows = _space_volcanic_pillars(rows)
	var trap_headings := _place_interior_traps()
	grid.region = Rect2i(0, 0, 11, 11)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	# Blend the clipped warnings together before applying a single opacity ceiling.
	warning_layer = CanvasGroup.new()
	warning_layer.name = "FloorWarnings"
	warning_layer.z_as_relative = false
	warning_layer.z_index = 2
	warning_layer.self_modulate.a = StyxAttackWarning.MAX_OPACITY
	add_child(warning_layer)
	actors = Node2D.new()
	actors.name = "Actors"
	actors.z_index = 10
	actors.y_sort_enabled = true
	add_child(actors)
	for y: int in 11:
		for x: int in 11:
			var symbol: String = StyxChamberData.glyph(rows, x, y)
			var point: Vector2 = StyxChamberData.project(x, y)
			match symbol:
				"~":
					grid.set_point_solid(Vector2i(x, y))
					var hole := diamond(point)
					_solid(hole, 2)
					_chasms.append(hole)
					_chasm_bounds.append(Rect2(point - StyxChamberData.HALF, StyxChamberData.HALF * 2))
				"#":
					grid.set_point_solid(Vector2i(x, y))
					var pillar: StyxPillar = StyxPillar.new()
					pillar.position = point
					pillar.biome_id = biome_id
					pillar.brazier = (x+y)%3 != 1
					actors.add_child(pillar)
					pillars.append(pillar)
				"u":
					var count := 2 if (x + y) % 3 == 0 else 1
					if biome_id == "hub":
						count += 1
					for j: int in count:
						var urn: DestructibleUrn = DestructibleUrn.new()
						urn.sanctum = biome_id == "sanctum"
						var offset := Vector2(j * 27, j * 7)
						if biome_id == "hub":
							offset = point.direction_to(Vector2.ZERO).rotated(0.31 * j) * (j * 26)
						urn.position = point + offset
						urn.scale = Vector2.ONE*(1.0-j*0.23)
						actors.add_child(urn)
				"^", ">":
					var trap: TrapHazard = TrapHazard.new()
					trap.kind = "dart" if symbol == ">" else "spikes"
					trap.direction = trap_headings[Vector2i(x, y)]
					trap.ceremonial = StyxChamberData.is_sanctum(index)
					trap.position = point
					actors.add_child(trap)
					traps.append(trap)
				"@", "s":
					if symbol == "@":
						arrival = point
					else:
						portals.append(point)
				"D", "M", "C", "O":
					var entry: ChamberInteractable = ChamberInteractable.new()
					entry.kind = {"D": "door", "M": "mirror", "C": "shop", "O": "boon"}[symbol]
					entry.position = point
					entry.mirrored = x == 0
					entry.sanctum = biome_id == "sanctum"
					entry.unlocked = index == 0 or symbol != "D"
					if symbol == "D":
						entry.god_id = StyxChamberData.GODS[index%StyxChamberData.GODS.size()]
						entry.reward = "boon" if doors.is_empty() else ("obols" if index % 2 == 0 else "darkness")
						if index == 0:
							entry.reward = "escape"
						elif index == 9:
							entry.reward = "victory"
						doors.append(entry)
					actors.add_child(entry)
	_floor_boundary = diamond(Vector2.ZERO, 11)
	for i: int in 4:
		var a: Vector2 = _floor_boundary[i]
		var b: Vector2 = _floor_boundary[(i+1)%4]
		var outward: Vector2 = (b-a).orthogonal().normalized()*85
		_solid(PackedVector2Array([a, b, b+outward, a+outward]), 1)
	if DisplayServer.get_name() != "headless":
		_bake_chamber()
	_bind_dialogue.call_deferred()


func _place_interior_traps() -> Dictionary[Vector2i, Vector2]:
	var authored := rows
	rows = rows.duplicate()
	var headings: Dictionary[Vector2i, Vector2] = {}
	for y: int in 11:
		for x: int in 11:
			var kind := StyxChamberData.glyph(authored, x, y)
			if kind not in ["^", ">"]:
				continue
			var origin := Vector2i(x, y)
			var cell := _nearest_trap_cell(origin)
			rows[y][x] = "."
			if cell.x < 0:
				continue
			rows[cell.y][cell.x] = kind
			var direction := Vector2(-1 if x > 5 else 1, -0.524)
			if kind == ">" and (y == 0 or x == 0):
				direction = Vector2(-1 if y == 0 else 1, 0.524)
			headings[cell] = direction.normalized()
	return headings


func _nearest_trap_cell(origin: Vector2i) -> Vector2i:
	var authored_point := StyxChamberData.project(origin.x, origin.y)
	var best := Vector2i(-1, -1)
	var nearest := INF
	for y: int in range(2, 9):
		for x: int in range(2, 9):
			var cell := Vector2i(x, y)
			var distance := StyxChamberData.project(x, y).distance_squared_to(authored_point)
			if distance >= nearest or (cell != origin and StyxChamberData.glyph(rows, x, y) != "."):
				continue
			var clear := true
			for step: Vector2i in CARDINALS:
				if StyxChamberData.glyph(rows, x + step.x, y + step.y) in ["~", "#", " "]:
					clear = false
					break
			if clear:
				best = cell
				nearest = distance
	return best


func _space_volcanic_pillars(layout: Array) -> Array:
	# The flame is part of the volcanic column painting. Reserve these tall
	# silhouettes for the shoreline and leave both central combat lanes open.
	var spaced := layout.duplicate()
	var feet := PackedVector2Array()
	for y: int in 11:
		var row: String = layout[y]
		for x: int in 11:
			if row[x] != "#":
				continue
			var foot := StyxChamberData.project(x, y)
			var clear := mini(mini(x, 10 - x), mini(y, 10 - y)) <= 1
			for other: Vector2 in feet:
				if ((foot - other) / Vector2(151, 213)).length_squared() < 1.0:
					clear = false
					break
			if clear:
				feet.append(foot)
			else:
				row[x] = "."
		spaced[y] = row
	return spaced


func _bind_dialogue() -> void:
	dialogue_overlay = get_node_or_null("../../UiRoot/DialogueOverlay") as Control
	if dialogue_overlay != null:
		dialogue_overlay.visibility_changed.connect(_refresh_dialogue_props)
		_refresh_dialogue_props()


func _refresh_dialogue_props() -> void:
	for actor: Node in actors.get_children():
		if actor is ChamberInteractable:
			actor.queue_redraw()
		elif actor is StyxPillar and biome_id == "hub":
			actor.refresh_cover(0.0)


func _bake_chamber() -> void:
	var bake := SubViewport.new()
	bake.name = "ChamberBake"
	bake.world_2d = World2D.new()
	bake.disable_3d = true
	bake.msaa_2d = Viewport.MSAA_DISABLED
	bake.size = PAINT_SIZE
	bake.transparent_bg = false
	bake.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	bake.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(bake)

	var painting := ChamberPainting.new()
	painting.index = index
	painting.biome_id = biome_id
	painting.rows = rows
	painting.traps = traps
	painting.chamber = self
	painting.position = Vector2(PAINT_SIZE) * 0.5
	painting.scale = Vector2.ONE / BAKE_WORLD_SCALE
	bake.add_child(painting)

	var floor_sprite := Sprite2D.new()
	floor_sprite.name = "PaintedChamber"
	floor_sprite.texture = bake.get_texture()
	# The bake fills the frame. Copy it without blending against the HDR back buffer.
	var opaque := ShaderMaterial.new()
	opaque.shader = OPAQUE_FLOOR
	floor_sprite.material = opaque
	floor_sprite.scale = Vector2.ONE * BAKE_WORLD_SCALE
	floor_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(floor_sprite)
	bake.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(painting.queue_free, CONNECT_ONE_SHOT)


func _solid(points: PackedVector2Array, layer: int) -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	var shape: CollisionPolygon2D = CollisionPolygon2D.new()
	shape.polygon = points
	body.add_child(shape)
	add_child(body)


static func diamond(p: Vector2, factor: float = 1.0) -> PackedVector2Array:
	var h: Vector2 = StyxChamberData.HALF * factor
	return PackedVector2Array([p+Vector2(0, -h.y), p+Vector2(h.x, 0), p+Vector2(0, h.y), p+Vector2(-h.x, 0)])


func clamp_to_interior(point: Vector2, radius: float) -> Vector2:
	var half := StyxChamberData.HALF
	var sum := point.y / half.y + 10.0
	var diff := point.x / half.x
	var margin := radius * Vector2(0.5 / half.x, 0.5 / half.y).length()
	var x := clampf((sum + diff) * 0.5, -0.5 + margin, 10.5 - margin)
	var y := clampf((sum - diff) * 0.5, -0.5 + margin, 10.5 - margin)
	return StyxChamberData.project(x, y)


func nearest_floor(point: Vector2, keep_offset: bool = false, radius: float = 2.0) -> Vector2:
	var id := StyxChamberData.cell(point)
	if grid.region.has_point(id) and not grid.is_point_solid(id):
		var center := StyxChamberData.project(id.x, id.y)
		if not keep_offset:
			return center
		var candidate := clamp_to_interior(point, radius)
		var footprint := Rect2(candidate - Vector2.ONE * radius, Vector2.ONE * radius * 2)
		for i: int in _chasms.size():
			if not footprint.intersects(_chasm_bounds[i], true):
				continue
			var hole := _chasms[i]
			for j: int in hole.size():
				var bank := Geometry2D.get_closest_point_to_segment(candidate, hole[j], hole[(j+1) % hole.size()])
				if candidate.distance_squared_to(bank) < radius * radius:
					return center
		return candidate
	var best: Vector2 = arrival
	for y: int in 11:
		for x: int in 11:
			var p: Vector2 = StyxChamberData.project(x, y)
			if not grid.is_point_solid(Vector2i(x, y)) and p.distance_squared_to(point) < best.distance_squared_to(point):
				best = p
	return best


## Clip a warning in chamber space. This preserves the attack radius at the lip
## of a chasm while keeping the warning itself on the walkable surface.
func clip_ground_line(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var lines := Geometry2D.intersect_polyline_with_polygon(points, _floor_boundary)
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		bounds = bounds.expand(point)
	for i: int in _chasms.size():
		if not bounds.intersects(_chasm_bounds[i], true):
			continue
		var clipped: Array[PackedVector2Array] = []
		for line: PackedVector2Array in lines:
			clipped.append_array(Geometry2D.clip_polyline_with_polygon(line, _chasms[i]))
		lines = clipped
	return lines


func clip_ground_area(quad: PackedVector2Array) -> Array[PackedVector2Array]:
	var bounds := Rect2(quad[0], Vector2.ZERO)
	var cells := Rect2i(StyxChamberData.cell(quad[0]), Vector2i.ONE)
	for vertex: Vector2 in quad:
		bounds = bounds.expand(vertex)
		var id := StyxChamberData.cell(vertex)
		cells = cells.merge(Rect2i(id, Vector2i.ONE))
	# Only subdivide where the warning can touch a bank or a pillar plinth.
	var crosses_obstacle := false
	for bank: Rect2 in _chasm_bounds:
		if bounds.intersects(bank):
			crosses_obstacle = true
			break
	if not crosses_obstacle:
		var half := StyxChamberData.HALF * StyxPillar.BASE_FACTOR
		for pillar: StyxPillar in pillars:
			if bounds.intersects(Rect2(pillar.position - half, 2.0 * half)):
				crosses_obstacle = true
				break
	if not crosses_obstacle:
		return Geometry2D.intersect_polygons(quad, _floor_boundary)
	var patches: Array[PackedVector2Array] = []
	cells = cells.intersection(grid.region)
	for y: int in range(cells.position.y, cells.end.y):
		for x: int in range(cells.position.x, cells.end.x):
			var glyph := StyxChamberData.glyph(rows, x, y)
			if glyph == "~":
				continue
			var point := StyxChamberData.project(x, y)
			var tile := diamond(point)
			if glyph == "#":
				var plinth := diamond(point, StyxPillar.BASE_FACTOR)
				for i: int in 4:
					var j := (i + 1) % 4
					var strip := PackedVector2Array([tile[i], tile[j], plinth[j], plinth[i]])
					patches.append_array(Geometry2D.intersect_polygons(quad, strip))
			else:
				patches.append_array(Geometry2D.intersect_polygons(quad, tile))
	return patches


func steering(origin: Vector2, destination: Vector2) -> Vector2:
	var sight: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(origin, destination, 3)
	if get_world_2d().direct_space_state.intersect_ray(sight).is_empty():
		return origin.direction_to(destination)
	var start: Vector2i = StyxChamberData.cell(nearest_floor(to_local(origin)))
	var goal: Vector2i = StyxChamberData.cell(nearest_floor(to_local(destination)))
	if start == goal:
		return origin.direction_to(destination)
	var path: Array[Vector2i] = grid.get_id_path(start, goal)
	if path.size() < 2:
		return Vector2.ZERO
	return origin.direction_to(to_global(StyxChamberData.project(path[1].x, path[1].y)))


func hazard_shift() -> void:
	for pillar: StyxPillar in pillars:
		pillar.ignite()
	for trap: TrapHazard in traps:
		trap.frenzy = true
		trap.arm()
