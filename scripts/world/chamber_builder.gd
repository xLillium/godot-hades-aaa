class_name ChamberBuilder
extends Node2D

const JADE: Color = Color("#82d9a8")
const INK: Color = Color("#100f1b")
var index: int
var rows: Array
var actors: Node2D
var arrival: Vector2
var portals: Array[Vector2] = []
var doors: Array[ChamberInteractable] = []
var traps: Array[TrapHazard] = []
var pillars: Array[StyxPillar] = []
var grid: AStarGrid2D = AStarGrid2D.new()
var chasm_material: ShaderMaterial
var paving: Texture2D
var _floor_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func build(room_index: int) -> void:
	index = room_index
	rows = StyxChamberData.LAYOUTS[index]
	grid.region = Rect2i(0, 0, 11, 11)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	actors = Node2D.new()
	actors.name = "Actors"
	actors.z_index = 10
	actors.y_sort_enabled = true
	add_child(actors)
	chasm_material = AssetRegistry.make_shader_material("styx_chasm")
	if chasm_material != null:
		chasm_material.set_shader_parameter("molten", 1.0 if index == 5 else 0.0)
	paving = AssetRegistry.get_texture("tiles/tile_tartarus_stone.png")
	for y: int in 11:
		for x: int in 11:
			var symbol: String = StyxChamberData.glyph(rows, x, y)
			var point: Vector2 = StyxChamberData.project(x, y)
			match symbol:
				"~":
					grid.set_point_solid(Vector2i(x, y))
					_solid(diamond(point), 2)
					var depth: StyxDepth = StyxDepth.new()
					depth.position = point
					depth.molten = index == 5
					depth.flow_material = chasm_material
					add_child(depth)
				"#":
					grid.set_point_solid(Vector2i(x, y))
					var pillar: StyxPillar = StyxPillar.new()
					pillar.position = point
					pillar.brazier = (x+y)%3 != 1
					actors.add_child(pillar)
					pillars.append(pillar)
				"u":
					for j: int in (2 if (x+y)%3==0 else 1):
						var urn: DestructibleUrn = DestructibleUrn.new()
						urn.position = point + Vector2(j*27, j*7)
						urn.scale = Vector2.ONE*(1.0-j*0.23)
						actors.add_child(urn)
				"^", ">":
					var trap: TrapHazard = TrapHazard.new()
					trap.kind = "dart" if symbol == ">" else "spikes"
					trap.direction = Vector2(-1, -0.52).normalized() if x > 5 else Vector2(1, -0.52).normalized()
					trap.position = point
					if symbol == ">":
						if y == 0:
							trap.direction = Vector2(-1, 0.524).normalized()
						elif x == 0:
							trap.direction = Vector2(1, 0.524).normalized()
						trap.position -= trap.direction * 32.0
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
	var corners: PackedVector2Array = PackedVector2Array([StyxChamberData.project(-0.5, -0.5), StyxChamberData.project(10.5, -0.5), StyxChamberData.project(10.5, 10.5), StyxChamberData.project(-0.5, 10.5)])
	for i: int in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%4]
		var outward: Vector2 = (b-a).orthogonal().normalized()*85
		_solid(PackedVector2Array([a, b, b+outward, a+outward]), 1)
	move_child(actors, -1)
	queue_redraw()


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


func nearest_floor(point: Vector2) -> Vector2:
	var id: Vector2i = StyxChamberData.cell(point)
	if grid.region.has_point(id) and not grid.is_point_solid(id):
		return StyxChamberData.project(id.x, id.y)
	var best: Vector2 = arrival
	for y: int in 11:
		for x: int in 11:
			var p: Vector2 = StyxChamberData.project(x, y)
			if not grid.is_point_solid(Vector2i(x, y)) and p.distance_squared_to(point) < best.distance_squared_to(point):
				best = p
	return best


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


func _draw() -> void:
	if rows.is_empty():
		return
	_floor_rng.seed = 1909 + index * 127
	_backdrop()
	for y: int in 11:
		for x: int in 11:
			var cell_at: Vector2 = StyxChamberData.project(x, y)
			if StyxChamberData.glyph(rows, x, y) == "~":
				_chasm(x, y, cell_at)
			else:
				_tile(x, y, cell_at)
			if y == 0 or x == 0:
				_wall(x, y, cell_at)
			if x == 10 or y == 10:
				var outline: PackedVector2Array = diamond(cell_at)
				if x == 10:
					_front_edge(outline[1], outline[2])
				if y == 10:
					_front_edge(outline[2], outline[3])
	if StyxChamberData.glyph(rows, 5, 5) != "~":
		_mosaic(StyxChamberData.project(5, 5), 188.0 if index == 9 else 67.0)


func _backdrop() -> void:
	draw_rect(Rect2(-2200, -1500, 4400, 3000), Color("#111523"))
	for i: int in 5:
		var base: float = -560.0+i*40
		var color: Color = Color("#26303c").lerp(Color("#100f1d"), i/4.0)
		var skyline: PackedVector2Array = PackedVector2Array([Vector2(-2000, 1100)])
		for j: int in 67:
			var x: float = -2010.0+j*62
			var h: float = sin(j*4.8+i*1.6)*100+cos(j*0.7)*44
			skyline.append(Vector2(x, base+h))
			skyline.append(Vector2(x+11, base+h-44-i*2))
			skyline.append(Vector2(x+17, base+h-47-i*2))
			skyline.append(Vector2(x+29, base+h))
		skyline.append(Vector2(2140, 1100))
		draw_colored_polygon(skyline, color)
	for k: int in 145:
		var p: Vector2 = Vector2(_floor_rng.randf_range(-1200, 1200), _floor_rng.randf_range(-800, 630))
		draw_line(p, p+Vector2(2, -4), Color("#9ebfa548"), 1.2, true)
	# Submerged galleries carry the cliff down into the river below the walkways.
	for j: int in 24:
		var profile: float = sin(j*2.39+index)
		var p: Vector2 = Vector2(-1080+j*90, 560-absf(-1080+j*90)*0.46)
		var water: Color = Color("#477071") if index != 5 else Color("#794552")
		for k: int in 4:
			var start: Vector2 = p+Vector2(k*13, profile*15+k*10)
			draw_polyline(PackedVector2Array([start, start+Vector2(20, -3), start+Vector2(42, -3), start+Vector2(56, -6)]), Color(water, 0.11+k*0.015), 1.3, true)


func _stone_light(at: Vector2, base: Color) -> Color:
	var jade_pool: float = exp(-at.distance_squared_to(Vector2(-315, 116))/69000.0)
	var torch_pool: float = exp(-at.distance_squared_to(Vector2(343, -156))/58000.0)
	var violet_pool: float = exp(-at.distance_squared_to(Vector2(45, -267))/51000.0)
	var depth: float = clampf((absf(at.x)*0.4+absf(at.y)-200.0)/750.0, 0.0, 0.32)
	var lit: Color = base.darkened(depth)
	lit = lit.lerp(Color("#88b79a"), jade_pool*0.82)
	lit = lit.lerp(Color("#ba8662"), torch_pool*0.76)
	return lit.lerp(Color("#9e749e"), violet_pool*0.69)


func _tile(x: int, y: int, p: Vector2) -> void:
	var road: bool = x == 5 or y == 5
	var moss: float = 0.5 + 0.5*sin(0.47*x+0.34*y+index)
	var shade: Color = Color("#383345").lerp(Color("#526563"), moss*0.78)
	if index == 0:
		shade = shade.lerp(Color("#804a64"), 0.25)
	elif index == 5:
		shade = shade.lerp(Color("#82484a"), 0.28)
	if road:
		shade = shade.lightened(0.14)
	shade = shade.lightened(_floor_rng.randf_range(-0.11, 0.10))
	draw_colored_polygon(diamond(p), Color("#15151f"))
	var outline: PackedVector2Array = diamond(p, 0.985)
	var vertex_light: PackedColorArray = PackedColorArray()
	for vertex: Vector2 in outline:
		vertex_light.append(_stone_light(vertex, shade))
	draw_polygon(outline, vertex_light)
	shade = _stone_light(p, shade)
	if paving != null:
		var texture_uv: PackedVector2Array = PackedVector2Array()
		for vertex: Vector2 in outline:
			texture_uv.append((vertex-p) / 412.0+Vector2(0.25+fposmod(x*0.19, 0.5), 0.25+fposmod(y*0.31, 0.5)))
		draw_polygon(outline, PackedColorArray([Color(1, 1, 1, 0.25)]), texture_uv, paving)
	draw_line(outline[3], outline[0], shade.lightened(0.2), 1.6, true)
	draw_line(outline[1], outline[2], shade.darkened(0.4), 2, true)
	for j: int in 8:
		var f: float = _floor_rng.randf_range(-0.34, 0.34)
		var g: float = _floor_rng.randf_range(-0.34, 0.34)
		var at: Vector2 = StyxChamberData.project(x+f, y+g)
		var extent: float = _floor_rng.randf_range(3.0, 18.0)
		draw_colored_polygon(PackedVector2Array([at, at+Vector2(extent, -extent*0.5), at+Vector2(extent*0.64, -extent*0.12)]), shade.lightened(0.11))
		if j%2 == 0:
			draw_line(at+Vector2(-3, 4), at+Vector2(1, 3), shade.darkened(0.35), 1.2, true)
	if (x*2+y+index)%4 == 0:
		var a: Vector2 = p + Vector2(-32, -26)
		draw_polyline(PackedVector2Array([a, a+Vector2(11, 14), a+Vector2(22, 16), a+Vector2(28, 27), a+Vector2(46, 34)]), shade.darkened(0.55), 1.4, true)
		draw_line(a+Vector2(22, 16), a+Vector2(13, 25), shade.darkened(0.38), 1, true)
	if road:
		var along: Vector2 = Vector2(1, 0.524).normalized() if y==5 else Vector2(-1, 0.524).normalized()
		var side: Vector2 = Vector2(-along.x, along.y)
		for hand: int in [-1, 1]:
			var edge: Vector2 = p + side*35.5*hand
			_meander(edge, along, side, shade.darkened(0.43))
	if x in [0, 10] or y in [0, 10]:
		draw_polyline(diamond(p, 0.87), Color("#a0947650"), 1, true)


func _meander(center: Vector2, u: Vector2, v: Vector2, color: Color) -> void:
	var coords: Array[Vector2] = [Vector2(-46, -3), Vector2(-12, -3), Vector2(-12, 5), Vector2(10, 5), Vector2(10, -6), Vector2(-4, -6), Vector2(-4, 0), Vector2(3, 0)]
	var line: PackedVector2Array = PackedVector2Array()
	for coord: Vector2 in coords:
		line.append(center+u*coord.x+v*coord.y)
	draw_polyline(line, color, 1.8, true)
	draw_line(center+u*10-v*6, center+u*46-v*6, color, 1.4, true)


func _front_edge(a: Vector2, b: Vector2) -> void:
	var dy: Vector2 = Vector2(0, 108)
	draw_polygon(PackedVector2Array([a, b, b+dy, a+dy]), PackedColorArray([Color("#474152"), Color("#3c4650"), Color("#121622"), Color("#171625")]))
	var u: Vector2 = b-a
	for t: float in [0.20, 0.78]:
		var foot: Vector2 = a+u*t
		draw_polyline(PackedVector2Array([foot+Vector2(0, 24), foot+Vector2(0, 81), foot+Vector2(4, 86)]), Color("#171824"), 3, true)
		draw_line(foot+Vector2(3, 29), foot+Vector2(3, 76), Color("#57505b"), 1.4, true)
	for j: int in 3:
		var offset: Vector2 = Vector2(0, 4+j*9)
		draw_line(a+offset, b+offset, Color("#4c4150") if j==0 else Color("#121320"), 2, true)


func _wall(x: int, y: int, p: Vector2) -> void:
	var pts: PackedVector2Array = diamond(p)
	if y == 0:
		_wall_segment(pts[0], pts[1], x)
	if x == 0:
		_wall_segment(pts[3], pts[0], y)


func _wall_segment(a: Vector2, b: Vector2, n: int) -> void:
	var up: Vector2 = Vector2(0, -94)
	var edge: Vector2 = b-a
	draw_colored_polygon(PackedVector2Array([a, b, b+up, a+up]), Color("#323646") if n%2==0 else Color("#373d49"))
	for j: int in 5:
		var dy: Vector2 = Vector2(0, -[3, 12, 17, 71, 91][j])
		draw_line(a+dy, b+dy, Color("#11101b") if j%2==0 else Color("#6a776a"), 4 if j%2==0 else 2, true)
	draw_line(a+up, a, Color("#131320"), 2)
	var cap: PackedVector2Array = PackedVector2Array([a+up, b+up, b+up+Vector2(0, -11), a+up+Vector2(0, -11)])
	draw_colored_polygon(cap, Color("#565666"))
	draw_line(cap[2], cap[3], Color("#929579"), 2, true)
	for j: int in 2:
		var mid: Vector2 = a+edge*(0.25+j*0.5)+Vector2(0, -43)
		_meander(mid, edge.normalized(), Vector2.UP, Color("#798b748a"))


func _chasm(x: int, y: int, p: Vector2) -> void:
	var red: bool = index == 5
	var deep: Color = Color("#621e3b") if red else Color("#094b49")
	var bright: Color = Color("#f56b54") if red else Color("#39d59b")
	draw_colored_polygon(diamond(p), deep)
	for i: int in 4:
		var point: Vector2 = p+Vector2(sin(x+y+i*2.9)*24, 8+i*5)
		draw_line(point+Vector2(-22, 0), point+Vector2(18, -3), Color(bright, 0.15+i*0.04), 2, true)
	var pts: PackedVector2Array = diamond(p)
	var neighbors: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i: int in 4:
		var n: Vector2i = neighbors[i]
		if StyxChamberData.glyph(rows, x+n.x, y+n.y) == "~":
			continue
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i+1)%4]
		var inner: Vector2 = Vector2(0, 27) if i in [0, 3] else (p-(a+b)*0.5)*0.16
		draw_colored_polygon(PackedVector2Array([a, b, b+inner, a+inner]), Color("#1c2933") if not red else Color("#442634"))
		for j: int in 3:
			draw_line(a+inner*(j/3.0), b+inner*(j/3.0), Color("#77756d") if j==0 else Color("#457869"), 1.6, true)
		draw_line(a+inner, b+inner, Color(bright, 0.77), 2, true)


func _mosaic(p: Vector2, r: float) -> void:
	draw_set_transform(p, -0.02, Vector2(1, 0.60))
	var ink: Color = Color("#32293b")
	var gold: Color = Color("#ac9477") if index != 9 else Color("#aa8cac")
	draw_circle(Vector2.ZERO, r, ink, true, -1, true)
	draw_circle(Vector2.ZERO, r-3, gold.darkened(0.37), true, -1, true)
	draw_circle(Vector2.ZERO, r*0.79, Color("#464354"), true, -1, true)
	for i: int in 32:
		var d: Vector2 = Vector2.from_angle(TAU*i/32.0)
		var next: Vector2 = d.rotated(TAU/32.0)
		var tessera: Color = gold.lightened(0.07*sin(i*2.7)).darkened(0.23+0.12*cos(i*0.41))
		draw_colored_polygon(PackedVector2Array([d*r*0.84, next*r*0.84, next*(r-5), d*(r-5)]), tessera)
		draw_line(d*r*0.83, d*(r-3), ink, 2, true)
		if i%2 == 0:
			draw_line(d*r*0.92, d.rotated(0.075)*r*0.94, gold.lightened(0.15), 1.4, true)
	draw_arc(Vector2.ZERO, r*0.81, 0, TAU, 82, gold, 2, true)
	for side: int in [-1, 1]:
		var points: PackedVector2Array = PackedVector2Array([Vector2(0, 0.16), Vector2(0.22, -0.15), Vector2(0.96, -0.57), Vector2(0.76, -0.18), Vector2(0.58, -0.15), Vector2(0.75, -0.09), Vector2(0.49, 0.14), Vector2(0.28, 0.12), Vector2(0.46, 0.22), Vector2(0.2, 0.38), Vector2(0.03, 0.27)])
		for i: int in points.size():
			points[i] *= Vector2(side*r, r)
		draw_colored_polygon(points, gold)
		points.append(points[0])
		draw_polyline(points, ink, 2, true)
		for i: int in 7:
			var u: float = float(i)/7.0
			var start: Vector2 = Vector2(side*(0.09+0.46*u), 0.14-0.37*u)*r
			var tip: Vector2 = start + Vector2(side*(0.14+0.23*u), -0.2-0.11*u)*r
			var feather: PackedVector2Array = PackedVector2Array([start, tip, start+Vector2(side*0.085, -0.015)*r])
			draw_colored_polygon(feather, gold.darkened(0.28))
			draw_line(start, tip, ink, 1.8, true)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -0.66)*r, Vector2(0.12, -0.26)*r, Vector2(0, 0.60)*r, Vector2(-0.12, -0.26)*r]), gold.lightened(0.15))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
