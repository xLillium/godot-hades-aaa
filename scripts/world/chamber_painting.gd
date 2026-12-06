class_name ChamberPainting
extends Node2D

## Lives only inside the room's one-shot viewport. All positions are chamber-local.
var index: int
var rows: Array
var traps: Array[TrapHazard]
var paving: Texture2D
var biome_id := "tartarus"
var volcanic: bool
var ceremonial: bool
var _floor_rng := RandomNumberGenerator.new()
var _sources := PackedVector2Array()
var _pigments := PackedColorArray()


func _ready() -> void:
	volcanic = biome_id == "asphodel"
	ceremonial = biome_id in ["sanctum", "fury"]
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	paving = AssetRegistry.get_texture("tiles/tile_sanctum_marble.png" if biome_id == "sanctum" else "tiles/tile_tartarus_stone.png")
	var depth := StyxDepth.new()
	depth.volcanic = volcanic
	depth.biome = biome_id
	add_child(depth)
	_plan_lighting()


func _draw() -> void:
	if rows.is_empty():
		return
	_floor_rng.seed = 1909 + index * 127
	_backdrop()
	for y: int in 11:
		for x: int in 11:
			var cell_at: Vector2 = StyxChamberData.project(x, y)
			if StyxChamberData.glyph(rows, x, y) == "~":
				continue
			_tile(x, y, cell_at)
			if not volcanic:
				if y == 0 or x == 0:
					_wall(x, y, cell_at)
				var outline := ChamberBuilder.diamond(cell_at)
				if x == 10:
					_front_edge(outline[1], outline[2])
				if y == 10:
					_front_edge(outline[2], outline[3])
	if volcanic:
		_basalt_coast(true)
	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) == "~":
				_chasm(x, y, StyxChamberData.project(x, y))
	if biome_id == "hub":
		_mirror_carpet()
	elif biome_id == "tartarus":
		for i: int in [0, 2]:
			var stone := _nearest_glyph(_sources[i], ".")
			_rune_medallion(stone, 50.0 if i == 0 else 37.0)
	elif ceremonial:
		_mosaic(StyxChamberData.project(5, 5), 240.0)
	if volcanic or biome_id == "tartarus":
		_scatter_relics()
	for trap: TrapHazard in traps:
		trap.paint_plate(self, trap.position)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) == "#":
				_pillar_light(StyxChamberData.project(x, y), (x + y) % 3 != 1)
	if biome_id in ["tartarus", "fury", "sanctum"]:
		var sentinel := AssetRegistry.get_texture("sprites/prop_fg_statue.png")
		if sentinel != null:
			for side: int in [-1, 1]:
				var plinth := Vector2(side * 548, 510)
				var tint := Color("#9ea6bc")
				if biome_id == "sanctum":
					plinth = Vector2(side * 518, 470)
					tint = Color("#d6c9a9")
				draw_set_transform(plinth, 0, Vector2(-side, 1))
				draw_texture_rect(sentinel, Rect2(-108, -279, 216, 288), false, tint)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _wash(at: Vector2, size_px: Vector2, tint: Color, angle: float = 0.0) -> void:
	draw_set_transform(at, angle, Vector2.ONE)
	draw_texture_rect(FxMaterials.soft_dot_texture(), Rect2(-size_px * 0.5, size_px), false, tint)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _pillar_light(foot: Vector2, brazier: bool) -> void:
	var light := Color("#62f8ac")
	if volcanic:
		light = Color("#ff973c")
	elif biome_id in ["hub", "sanctum"]:
		light = Color("#ffd487")
	_wash(foot + Vector2(8, 8), Vector2(246, 123), Color(light, 0.64))
	_wash(foot + Vector2(7, 17), Vector2(145, 64), Color(light, 0.72))
	var cast := Vector2(-116, -62) if biome_id != "sanctum" else Vector2(-134, 54)
	# Extrude a bevelled footprint perpendicular to the cast direction.
	var side := cast.normalized().orthogonal() * 33.0
	var end := foot + cast
	var shadow := PackedVector2Array([foot - side, foot + side, end + side * 0.83,
			end + cast * 0.09, end - side * 0.83])
	var ink := Color("#131622")
	draw_polygon(shadow, PackedColorArray([Color(ink, 0.60), Color(ink, 0.60),
			Color(ink, 0.12), Color(ink, 0.18), Color(ink, 0.16)]))
	if brazier and biome_id in ["tartarus", "fury", "hub"]:
		var flame := foot + StyxPillar.BRAZIER_FOOT
		_wash(flame, Vector2(110, 63), Color("#ffbf637a"))
		_wash(flame, Vector2(36, 16), Color("#170f19b8"))
	_wash(foot + Vector2.DOWN * 5, Vector2(112, 48), Color("#0c0d16ea"))


func _nearest_glyph(target: Vector2, symbol: String, used: PackedVector2Array = [], burning_only: bool = false) -> Vector2:
	var best := target
	var distance := INF
	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) != symbol:
				continue
			if burning_only and (x+y)%3 == 1:
				continue
			var foot := StyxChamberData.project(x, y)
			var d := foot.distance_squared_to(target)
			if d < distance and not used.has(foot):
				best = foot
				distance = d
	return best


func _plan_lighting() -> void:
	_sources = PackedVector2Array([Vector2(-258, 8), Vector2(214, -135), Vector2(150, 203)])
	_pigments = PackedColorArray([Color("#40eab7"), Color("#ffbc6a"), Color("#82d7af")])
	match biome_id:
		"tartarus":
			_sources[0] = _nearest_glyph(_sources[0], "~")
			var brazier_foot := _nearest_glyph(Vector2(70, 0), "#", [], true) + StyxPillar.BRAZIER_FOOT
			_sources[1] = brazier_foot.move_toward(Vector2(60, 75), 115)
			_sources[2] = _nearest_glyph(_sources[2], ".")
		"asphodel":
			_sources = PackedVector2Array([Vector2(-335, 195), Vector2(335, 111), Vector2(-70, -250)])
			_sources[1] = _nearest_glyph(_sources[1], "~")
			_pigments = PackedColorArray([Color("#ff8c38"), Color("#ffc46a"), Color("#d36b51")])
		"hub":
			_sources[0] = _nearest_glyph(_sources[0], "M")
			_pigments = PackedColorArray([Color("#ffc779"), Color("#bc734e"), Color("#e4916a")])
		"fury":
			_pigments = PackedColorArray([Color("#be93de"), Color("#8adbb6"), Color("#ba7798")])


func _backdrop() -> void:
	if volcanic:
		_basalt_coast(false)
		return
	var deep := Color("#151b2a")
	var channel := Color("#294647")
	var glint := Color("#55766e")
	# Broken galleries run parallel to the arena. On the near faces their crowns
	# sit below floor level, so the water is visible through the arches.
	for spread: float in [1.94, 1.33]:
		var corners := ChamberBuilder.diamond(Vector2(0, 100), 11.0 * spread)
		for edge: int in 4:
			var a := corners[edge]
			var b := corners[(edge + 1) % 4]
			var bays := roundi(12 * spread)
			for bay: int in bays:
				if (bay * 7 + edge * 5 + index) % 11 < 3:
					continue
				var start := a.lerp(b, float(bay) / bays)
				var end := a.lerp(b, float(bay + 1) / bays)
				_arcade_bay(start, end, deep, channel, glint)


func _arcade_bay(a: Vector2, b: Vector2, deep: Color, channel: Color, glint: Color) -> void:
	var span := b - a
	var drop := Vector2(0, 64)
	var stone := Color("#354148")
	var shade := stone.darkened(0.40) if span.x > 0 else stone
	var arch := PackedVector2Array([a, b, b + drop, b - span * 0.12 + drop])
	for i: int in range(13):
		var angle := PI * i / 12.0
		arch.append(a + span * (0.50 + 0.37 * cos(angle)) + Vector2(0, 54 - 40 * sin(angle)))
	arch.append(a + span * 0.12 + drop)
	arch.append(a + drop)
	draw_colored_polygon(arch, shade)
	for i: int in range(6):
		var angle := PI * (i + 0.5) / 6.0
		var point := a + span * (0.50 + 0.37 * cos(angle)) + Vector2(0, 54 - 40 * sin(angle))
		draw_line(point, point + Vector2(cos(angle) * 4, -5 * sin(angle)), deep, 1.4, true)
	# A stepped parapet and an offset pier give the gallery thickness.
	var pier := span * 0.11
	draw_colored_polygon(PackedVector2Array([a, a+pier, a+pier+drop, a+drop]), stone.darkened(0.10))
	draw_line(a+pier, a+pier+drop, stone.darkened(0.60), 2)
	for t: float in [0.24, 0.62, 0.86]:
		var sill := a + drop*t
		draw_line(sill, sill+pier, stone.lightened(0.17), 1.8)
	var cap := Vector2(0, -7)
	var shelf := Vector2(-signf(span.y)*7, -4)
	draw_colored_polygon(PackedVector2Array([a+cap, b+cap, b+cap+shelf, a+cap+shelf]), stone.lightened(0.14))
	draw_colored_polygon(PackedVector2Array([a, b, b+cap, a+cap]), stone.lightened(0.09))
	draw_line(a+cap, b+cap, channel.lerp(glint, 0.28), 2.3, true)
	draw_line(a+drop, a+span*0.13+drop, channel, 3, true)
	draw_line(a+Vector2(2, 4), a+Vector2(2, 58), stone.lightened(0.10), 2, true)


func _stone_light(at: Vector2, base: Color) -> Color:
	var lit := base
	for i: int in _sources.size():
		var offset := at - _sources[i]
		# Grazing light rakes across the face of the stone on the isometric axes.
		offset.y = (offset.y + offset.x * (0.18 if i == 1 else -0.22)) * 1.65
		var strength := exp(-offset.length_squared() / (50000.0 if i == 1 else 69000.0))
		lit = lit.lerp(_pigments[i], 0.85 * strength)
	if volcanic:
		var diamond_radius := absf(at.x) / StyxChamberData.HALF.x + absf(at.y) / StyxChamberData.HALF.y
		var bounce := smoothstep(10.43, 11.0, diamond_radius)
		lit = lit.lerp(Color("#ef9458"), 0.39 * bounce)
	return lit


func _tile(x: int, y: int, p: Vector2) -> void:
	if biome_id == "sanctum":
		_marble_tile(p)
		return
	var road: bool = x == 5 or y == 5
	var vein := 0.5 + 0.5 * sin(0.47 * x + 0.34 * y + index)
	var shadow := Color("#392d34") if volcanic else Color("#364c4e")
	var mid := Color("#634441") if volcanic else Color("#577269")
	var high := Color("#81594c") if volcanic else Color("#799286")
	if biome_id == "hub":
		shadow = Color("#392f3d")
		mid = Color("#5d4952")
		high = Color("#866763")
	var shade := shadow.lerp(mid, minf(1.0, vein * 2.0)).lerp(high, maxf(0.0, vein * 2.0 - 1.0))
	if road and not volcanic:
		shade = shade.lightened(0.14)
	shade = shade.lightened(_floor_rng.randf_range(-0.11, 0.10))
	draw_colored_polygon(ChamberBuilder.diamond(p), Color("#15151f"))
	var outline: PackedVector2Array = ChamberBuilder.diamond(p, 0.974)
	var vertex_light: PackedColorArray = PackedColorArray()
	for vertex: Vector2 in outline:
		var lit := _stone_light(vertex, shade)
		if index in [1, 2, 4, 8, 9]:
			lit *= Color(1.18, 1.18, 1.18)
		vertex_light.append(lit)
	draw_polygon(outline, vertex_light)
	shade = _stone_light(p, shade)
	if paving != null:
		var texture_uv: PackedVector2Array = PackedVector2Array()
		for vertex: Vector2 in outline:
			texture_uv.append((vertex-p) / 412.0+Vector2(0.25+fposmod(x*0.19, 0.5), 0.25+fposmod(y*0.31, 0.5)))
		draw_polygon(outline, PackedColorArray([Color(1, 0.85, 0.72, 0.24) if volcanic else Color(0.87, 1, 0.94, 0.22)]), texture_uv, paving)
	# Fractured flags catch the pools in planes, with a bright lip on the split.
	var a := outline[0].lerp(outline[3], 0.24 + 0.19*sin(x+y*1.41))
	var b := outline[1].lerp(outline[2], 0.29 + 0.22*cos(2.31*x-y))
	var elbow := a.lerp(b, 0.38).lerp(p, 0.18)
	draw_colored_polygon(PackedVector2Array([a,outline[0],outline[1],b,elbow]), Color(shade.lightened(0.35), 0.21))
	draw_polyline(PackedVector2Array([a,elbow,b]), Color(shade.darkened(0.54), 0.63), 1.45, true)
	draw_line(elbow+Vector2.DOWN, b+Vector2.DOWN, Color(shade.lightened(0.37), 0.71), 1.35, true)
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
		var chip: Vector2 = p + Vector2(-32, -26)
		draw_polyline(PackedVector2Array([chip, chip+Vector2(11, 14), chip+Vector2(22, 16), chip+Vector2(28, 27), chip+Vector2(46, 34)]), shade.darkened(0.55), 1.4, true)
		draw_line(chip+Vector2(22, 16), chip+Vector2(13, 25), shade.darkened(0.38), 1, true)
	if volcanic:
		if (x in [0, 10] or y in [0, 10]) and (x + 2 * y) % 3 != 1:
			_magma_seam(p, p.direction_to(Vector2.ZERO))
	elif road:
		var along: Vector2 = Vector2(1, 0.524).normalized() if y==5 else Vector2(-1, 0.524).normalized()
		var side: Vector2 = Vector2(-along.x, along.y)
		for hand: int in [-1, 1]:
			var edge: Vector2 = p + side*35.5*hand
			if ceremonial:
				draw_line(edge-along*46, edge+along*46, Color("#31393e"), 9, true)
				draw_line(edge-along*46+side*7, edge+along*46+side*7, Color("#d6bd91"), 2, true)
			_meander(edge, along, side, Color("#e6c997") if ceremonial else shade.darkened(0.43))
	if not volcanic and (x in [0, 10] or y in [0, 10]):
		draw_polyline(ChamberBuilder.diamond(p, 0.87), Color("#a0947650"), 1, true)


func _marble_tile(p: Vector2) -> void:
	var rim := ChamberBuilder.diamond(p)
	var uv := PackedVector2Array()
	var sunlight := PackedColorArray()
	for vertex: Vector2 in rim:
		uv.append(_marble_uv(vertex))
		var sun := (vertex - Vector2(294, -172)) / Vector2(435, 258)
		var warmth := exp(-sun.length_squared())
		sunlight.append(Color("#a5c2b9", 0.13).lerp(Color("#ffe7b0", 0.26), warmth))
	draw_polygon(rim, PackedColorArray([Color(1.06, 1.05, 1.02)]), uv, paving)
	draw_polygon(rim, sunlight)


func _marble_uv(vertex: Vector2) -> Vector2:
	# Project the square flagstone painting onto the two floor axes.
	var iso := vertex / (StyxChamberData.HALF * 2.0)
	return Vector2(iso.y + iso.x, iso.y - iso.x) / 5.0 + Vector2(0.23, 0.38)


func _meander(center: Vector2, u: Vector2, v: Vector2, color: Color) -> void:
	var coords: Array[Vector2] = [Vector2(-46, -3), Vector2(-12, -3), Vector2(-12, 5), Vector2(10, 5), Vector2(10, -6), Vector2(-4, -6), Vector2(-4, 0), Vector2(3, 0)]
	var line: PackedVector2Array = PackedVector2Array()
	for coord: Vector2 in coords:
		line.append(center+u*coord.x+v*coord.y)
	draw_polyline(line, color, 1.8, true)
	draw_line(center+u*10-v*6, center+u*46-v*6, color, 1.4, true)


func _mirror_carpet() -> void:
	# The warp follows the rows of paving from the shrine toward the arrival.
	var center := StyxChamberData.project(3.9, 4)
	var warp := Vector2(1, 43.0 / 82.0)
	var weft := Vector2(-1, 43.0 / 82.0)
	for side: int in [-1, 1]:
		var border := center + weft * (side * 117)
		draw_line(border - warp * 323, border + warp * 323, Color("#44353e"), 12, true)
		draw_line(border - warp * 323, border + warp * 323, Color("#be9974"), 7, true)
		for j: int in range(-6, 7):
			_meander(border + warp * j * 49, warp * 0.54, weft * side * 0.53, Color("#70544c"))
	for inset: float in [0, 5, 9, 16, 23]:
		var long := warp * (325.0 - inset)
		var short := weft * (105.0 - inset)
		var cloth := PackedVector2Array([center-long-short, center+long-short, center+long+short, center-long+short])
		var dye: Color
		match int(inset):
			0: dye = Color("#291e2a")
			5: dye = Color("#d2a35f")
			9: dye = Color("#682d3b")
			16: dye = Color("#b37b4c")
			_: dye = Color("#833448")
		draw_colored_polygon(cloth, dye)
	for side: int in [-1, 1]:
		for i: int in range(-6, 7):
			_meander(center + warp*i*46 + weft*side*90, warp*0.49, weft*side*0.62, Color("#e0ae78"))
		for i: int in range(-17, 18):
			var knot := center + warp*325*side + weft*i*5.7
			draw_line(knot, knot+warp*side*(5.0+posmod(i, 3)*1.5), Color("#e7ba7e"), 1.7)
	for i: int in range(-3, 4):
		var p := center + warp*i*75
		var medallion := PackedVector2Array([p-warp*32, p-weft*33, p+warp*32, p+weft*33, p-warp*32])
		draw_polyline(medallion, Color("#cd936a"), 2, true)
		for hand: int in [-1, 1]:
			var leaf := PackedVector2Array([p, p+warp*16+weft*hand*4, p+warp*9+weft*hand*14])
			draw_colored_polygon(leaf, Color("#dca977"))
	for i: int in 420:
		var stitch := center + warp*_floor_rng.randf_range(-310,310) + weft*_floor_rng.randf_range(-95,95)
		draw_line(stitch, stitch+warp*_floor_rng.randf_range(3,10), Color("#f4b08625"), 1)


func _rune_medallion(p: Vector2, radius: float) -> void:
	draw_texture_rect(FxMaterials.soft_dot_texture(), Rect2(p-Vector2(94,53), Vector2(188,106)), false, Color("#5ce8b04a"))
	draw_set_transform(p, 0, Vector2(1, 0.53))
	draw_circle(Vector2.ZERO, radius, Color("#243b3d"), true, -1, true)
	draw_arc(Vector2.ZERO, radius-2, 0, TAU, 48, Color("#a1c7a2"), 2.5, true)
	draw_arc(Vector2.ZERO, radius*0.71, 0, TAU, 40, Color("#63e4b7"), 2, true)
	for k: int in 12:
		var ray := Vector2.from_angle(k * TAU / 12)
		var tip := ray * radius * 0.88
		draw_polyline(PackedVector2Array([tip-ray*4, tip, tip+ray.orthogonal()*3, tip+ray.orthogonal()*3-ray*4]), Color("#a1d5af"), 1.6)
	var glyph := PackedVector2Array([Vector2(-0.49,0.22), Vector2(-0.05,-0.5), Vector2(-0.17,0.04), Vector2(0.13,-0.03), Vector2(0.01,0.54), Vector2(0.48,-0.21)])
	for i: int in glyph.size():
		glyph[i] *= radius
	draw_polyline(glyph, Color("#44bb8c"), 6, true)
	draw_polyline(glyph, Color("#c2ffe2"), 2.2, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var crack := PackedVector2Array([p+Vector2(radius*0.5,4), p+Vector2(radius*0.8,8), p+Vector2(radius,6), p+Vector2(radius+11,13)])
	draw_polyline(crack, Color("#193735"), 4)
	draw_polyline(crack, Color("#93eec8"), 1.4)


func _scatter_relics() -> void:
	var used := PackedVector2Array()
	var pottery := AssetRegistry.get_texture("sprites/prop_urn_cluster.png")
	for i: int in 10:
		var angle := (i * 0.1 + index * 0.037) * TAU
		var target := Vector2(cos(angle) * 594, sin(angle) * 326)
		var p := _nearest_glyph(target, ".", used)
		used.append(p)
		p += Vector2(_floor_rng.randf_range(-12,12), _floor_rng.randf_range(-4,4))
		if not volcanic and i % 4 == 0 and pottery != null:
			draw_texture_rect(pottery, Rect2(p-Vector2(24,43), Vector2(48,48)), false, Color("#ceb59f"))
		elif not volcanic and i % 3 == 0:
			# Fallen fluted drum, with the chipped end resting on the ground.
			draw_set_transform(p, -0.31, Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([Vector2(-22,-7),Vector2(6,-15),Vector2(22,-6),Vector2(20,5),Vector2(-12,13),Vector2(-23,6)]), Color("#39474b"))
			for j: int in 4:
				var lip := Vector2(-16, -3+j*4)
				draw_line(lip, lip+Vector2(32,-9), Color("#8d9989"), 2.8)
			draw_colored_polygon(PackedVector2Array([Vector2(-24,-5),Vector2(-16,-9),Vector2(-9,-4),Vector2(-8,7),Vector2(-14,13),Vector2(-22,8)]), Color("#a0a58c"))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		for j: int in range(3 + i % 3):
			var at := p + Vector2(_floor_rng.randf_range(-25,25), _floor_rng.randf_range(-9,9))
			var w := _floor_rng.randf_range(4,12)
			var shard := PackedVector2Array([at-Vector2(w,0), at-Vector2(w*0.3,w*0.69), at+Vector2(w*0.77,-w*0.44), at+Vector2(w,1), at+Vector2(0,w*0.35)])
			draw_colored_polygon(shard, Color("#402f34") if volcanic else Color("#495452"))
			draw_colored_polygon(PackedVector2Array([shard[0],shard[1],shard[2],at]), Color("#91695b") if volcanic else Color("#a4aa91"))
			if volcanic and j == 0:
				draw_polyline(PackedVector2Array([at-Vector2(12,5),at-Vector2(7,4),at+Vector2(8,3),at+Vector2(12,2)]), Color("#bb9b83"), 3, true)


func _magma_seam(p: Vector2, inward: Vector2) -> void:
	var line := PackedVector2Array([p - inward*19])
	for k: int in range(1, 6):
		line.append(p + inward*(k*14-19) + inward.orthogonal()*_floor_rng.randf_range(-8,8))
	draw_polyline(line, Color("#45272b"), 6, true)
	draw_polyline(line, Color("#f2703e"), 2.8, true)
	draw_line(line[1], line[2], Color("#ffd079"), 1.5, true)
	draw_polyline(PackedVector2Array([line[3], line[3]+inward.orthogonal()*9, line[3]+inward.orthogonal()*20+inward*6]), Color("#d97748"), 1.4, true)


func _basalt_coast(near_bank: bool) -> void:
	var cliff := AssetRegistry.get_texture("sprites/prop_cliff_basalt.png")
	var shore := ChamberBuilder.diamond(Vector2.ZERO, 11)
	for side: int in 4:
		var a := shore[side]
		var b := shore[(side + 1) % 4]
		var along := a.direction_to(b)
		var out := Vector2(along.y, -along.x)
		var front := out.y > 0.0
		if front != near_bank:
			continue
		if not near_bank:
			for spur: int in 3:
				var at := a.lerp(b, (spur + _floor_rng.randf_range(0.20, 0.82)) / 3.0)
				at += out * _floor_rng.randf_range(86, 145)
				var extent := Vector2(128, 79) * _floor_rng.randf_range(0.81, 1.44)
				draw_set_transform(at, _floor_rng.randf_range(-0.15, 0.15), Vector2(-1 if spur % 2 else 1, 1))
				draw_texture_rect(cliff, Rect2(-extent * Vector2(0.5, 0.88), extent), false, Color("#b5a2a3"))
				draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		var distance := 0.0
		while distance < a.distance_to(b):
			var lip := a + along * distance
			var width := _floor_rng.randf_range(92, 161)
			var height_px := width * _floor_rng.randf_range(0.62, 0.89)
			var toe := lip + out * _floor_rng.randf_range(11, 24)
			toe.y += height_px * (0.91 if front else 0.20)
			_wash(toe + Vector2.DOWN * 2, Vector2(width * 1.18, height_px * 0.45), Color("#ff852499"), along.angle())
			_wash(toe, Vector2(width * 0.93, 12), Color("#ffae44bc"), along.angle())
			var flip := -1.0 if _floor_rng.randf() < 0.5 else 1.0
			draw_set_transform(toe, _floor_rng.randf_range(-0.09, 0.09), Vector2(flip, 1))
			var tint := Color(1.12, 1.07, 1.12).lerp(Color(1.42, 1.25, 1.16), _floor_rng.randf())
			draw_texture_rect(cliff, Rect2(-width * 0.5, -height_px, width, height_px), false, tint)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			distance += width * _floor_rng.randf_range(0.35, 0.51)


func _front_edge(a: Vector2, b: Vector2) -> void:
	var dy: Vector2 = Vector2(0, 108)
	var ashlar := Color("#526b68")
	var reflected := Color("#4c9880")
	draw_polygon(PackedVector2Array([a, b, b+dy, a+dy]), PackedColorArray([ashlar, ashlar.darkened(0.15), reflected.darkened(0.47), ashlar.darkened(0.65)]))
	draw_line(a+dy, b+dy, Color(reflected, 0.78), 2.4, true)
	var u: Vector2 = b-a
	for t: float in [0.20, 0.78]:
		var foot: Vector2 = a+u*t
		draw_polyline(PackedVector2Array([foot+Vector2(0, 24), foot+Vector2(0, 81), foot+Vector2(4, 86)]), Color("#171824"), 3, true)
		draw_line(foot+Vector2(3, 29), foot+Vector2(3, 76), reflected.darkened(0.17), 1.4, true)
	for j: int in 3:
		var offset: Vector2 = Vector2(0, 4+j*9)
		draw_line(a+offset, b+offset, Color("#6a9c8b") if j == 0 else Color("#252331"), 2, true)


func _wall(x: int, y: int, p: Vector2) -> void:
	var pts: PackedVector2Array = ChamberBuilder.diamond(p)
	if y == 0:
		_wall_segment(pts[0], pts[1], x)
	if x == 0:
		_wall_segment(pts[3], pts[0], y)


func _wall_segment(a: Vector2, b: Vector2, n: int) -> void:
	var up: Vector2 = Vector2(0, -94)
	var edge: Vector2 = b-a
	var ashlar := Color("#624a50") if biome_id == "hub" else Color("#44575a")
	draw_colored_polygon(PackedVector2Array([a, b, b+up, a+up]), ashlar if n%2 == 0 else ashlar.lightened(0.04))
	for j: int in 5:
		var dy: Vector2 = Vector2(0, -[3, 12, 17, 71, 91][j])
		draw_line(a+dy, b+dy, Color("#11101b") if j%2==0 else Color("#6a776a"), 4 if j%2==0 else 2, true)
	draw_line(a+up, a, Color("#131320"), 2)
	for seam: int in 2:
		var joint := a + edge*(0.29+0.46*seam)
		draw_line(joint+Vector2.UP*17, joint+Vector2.UP*36, ashlar.darkened(0.34), 1.8)
		draw_line(joint+Vector2.UP*52, joint+Vector2.UP*70, ashlar.darkened(0.34), 1.8)
	var cap: PackedVector2Array = PackedVector2Array([a+up, b+up, b+up+Vector2(0, -11), a+up+Vector2(0, -11)])
	draw_colored_polygon(cap, ashlar.lightened(0.13))
	draw_line(cap[2], cap[3], Color("#d5aa6e") if biome_id == "hub" else Color("#97be9f"), 2, true)
	for j: int in 2:
		var mid: Vector2 = a+edge*(0.25+j*0.5)+Vector2(0, -43)
		_meander(mid, edge.normalized(), Vector2.UP, Color("#798b748a"))


func _chasm(x: int, y: int, p: Vector2) -> void:
	var pts := ChamberBuilder.diamond(p)
	var neighbors := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var bright := Color("#ff9837") if volcanic else Color("#26ff9c")
	for i: int in 4:
		var n: Vector2i = neighbors[i]
		if StyxChamberData.glyph(rows, x + n.x, y + n.y) in ["~", " "]:
			continue
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		var middle := (a + b) * 0.5
		var inward := middle.direction_to(p)
		var deep_wall := i == 0 or i == 3
		var inner := Vector2(0, 27) if deep_wall else inward * 6.0
		var angle := (b - a).angle()
		var rock := Color("#69463e") if volcanic else Color("#46606a")
		# Three recessed courses catch progressively more of the reflection below.
		for j: int in 3:
			var upper := inner * (j / 3.0)
			var lower := inner * ((j + 1) / 3.0)
			var course := PackedVector2Array([a + upper, b + upper, b + lower, a + lower])
			var stone := rock.lerp(bright, 0.095 * j)
			draw_polygon(course, PackedColorArray([stone, stone.darkened(0.16), stone.darkened(0.34), stone.darkened(0.22)]))
			if deep_wall:
				var joint := a.lerp(b, 0.32 if j % 2 else 0.71)
				draw_line(joint + upper, joint + lower, Color("#18212a"), 2, true)
				draw_line(a + upper, b + upper, Color(stone.lightened(0.27), 0.85), 1.6, true)
		var drift := cos(x * 2.71 + y * 1.45 + i * 0.73)
		var reflection := middle + (b - a) * (0.12 * drift) + inner
		_wash(reflection, Vector2(136, 56), Color(bright, 0.41 + 0.13 * drift), angle)
		draw_line(a + inner, b + inner, Color(bright, 0.46), 1.8, true)
		draw_line(a.lerp(b, 0.33) + inner, a.lerp(b, 0.65 + 0.14 * drift) + inner, Color(bright, 0.88), 2.0, true)
		_wash(middle - inward * 6, Vector2(110, 53), Color(bright, 0.25), angle)


func _mosaic(p: Vector2, r: float) -> void:
	draw_set_transform(p, -0.02, Vector2(1, 0.60))
	var ink: Color = Color("#32293b")
	var gold := Color("#9c8c68") if biome_id == "sanctum" else Color("#6a587e")
	draw_circle(Vector2.ZERO, r, ink, true, -1, true)
	draw_circle(Vector2.ZERO, r-3, gold.darkened(0.37), true, -1, true)
	draw_circle(Vector2.ZERO, r*0.79, Color("#567563") if biome_id == "sanctum" else Color("#43595d"), true, -1, true)
	for i: int in 32:
		var d: Vector2 = Vector2.from_angle(TAU*i/32.0)
		var next: Vector2 = d.rotated(TAU/32.0)
		var tessera: Color = gold.lightened(0.07*sin(i*2.7)).darkened(0.23+0.12*cos(i*0.41))
		draw_colored_polygon(PackedVector2Array([d*r*0.84, next*r*0.84, next*(r-5), d*(r-5)]), tessera)
		draw_line(d*r*0.83, d*(r-3), ink, 2, true)
		if i%2 == 0:
			draw_line(d*r*0.92, d.rotated(0.075)*r*0.94, gold.lightened(0.15), 1.4, true)
	draw_arc(Vector2.ZERO, r*0.81, 0, TAU, 82, gold, 2, true)
	if ceremonial:
		for band: int in 4:
			var inner := r * (0.25 + 0.125 * band)
			draw_arc(Vector2.ZERO, inner, 0, TAU, 88, Color("#bbddbc42"), 1.6, true)
			for k: int in 32:
				var spoke := Vector2.from_angle(TAU * (k + (band % 2)*0.5) / 32.0)
				draw_line(spoke*inner, spoke*(inner+r*0.11), Color("#98ba9a40"), 1.3, true)
		for k: int in 40:
			var d := Vector2.from_angle(TAU * k / 40.0)
			var tangent := d.orthogonal()
			var center := d * r * 0.74
			draw_colored_polygon(PackedVector2Array([center, center-d*r*0.08+tangent*r*0.045, center+tangent*r*0.091]), Color(gold, 0.75))
	for side: int in [-1, 1]:
		var points: PackedVector2Array = PackedVector2Array([Vector2(0, 0.16), Vector2(0.22, -0.15), Vector2(0.96, -0.57), Vector2(0.76, -0.18), Vector2(0.58, -0.15), Vector2(0.75, -0.09), Vector2(0.49, 0.14), Vector2(0.28, 0.12), Vector2(0.46, 0.22), Vector2(0.2, 0.38), Vector2(0.03, 0.27)])
		for i: int in points.size():
			points[i] *= Vector2(side*r, r)
		var enamel := PackedColorArray()
		for vertex: Vector2 in points:
			var light := clampf(0.52 - vertex.y/r*0.52 + vertex.x/r*0.18, 0.0, 1.0)
			enamel.append(gold.darkened(0.31).lerp(gold.lightened(0.17), light))
		draw_polygon(points, enamel)
		points.append(points[0])
		draw_polyline(points, ink, 2, true)
		for i: int in 7:
			var u: float = float(i)/7.0
			var start: Vector2 = Vector2(side*(0.09+0.46*u), 0.14-0.37*u)*r
			var tip: Vector2 = start + Vector2(side*(0.14+0.23*u), -0.2-0.11*u)*r
			var feather: PackedVector2Array = PackedVector2Array([start, tip, start+Vector2(side*0.085, -0.015)*r])
			draw_colored_polygon(feather, gold.darkened(0.28))
			draw_line(start, tip, ink, 1.8, true)
			for j: int in range(1, 5):
				var joint := start.lerp(tip, j*0.18)
				draw_line(joint, joint+Vector2(side*r*0.028, r*0.015), Color(ink,0.51), 1.4, true)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -0.66)*r, Vector2(0.12, -0.26)*r, Vector2(0, 0.60)*r, Vector2(-0.12, -0.26)*r]), gold.lightened(0.15))
	# A translucent layer of the underlying paving breaks up the pigment on the wings.
	var disk := PackedVector2Array()
	var grain_uv := PackedVector2Array()
	for i: int in 80:
		var point := Vector2.from_angle(i * TAU / 80.0) * (r - 2.0)
		disk.append(point)
		var world_point := p + (point * Vector2(1.0, 0.60)).rotated(-0.02)
		grain_uv.append(_marble_uv(world_point) if biome_id == "sanctum" else world_point / 412.0)
	draw_polygon(disk, PackedColorArray([Color(1, 0.98, 0.94, 0.30)]), grain_uv, paving)
	draw_arc(Vector2.ZERO, r + 1.0, 0.11, PI - 0.24, 46, Color("#c0ad996b"), 2.1, true)
	# Carry slab joints across the carved wings and the central boss of the seal.
	var axis := Vector2(1.0, -0.84).normalized()
	var normal := axis.orthogonal()
	for row: int in range(-3, 4):
		var offset := normal * (row * r * 0.29 + 7.0)
		var half_chord := sqrt(r * r - offset.length_squared())
		var start := offset - axis * half_chord
		var end := offset + axis * half_chord
		draw_line(start, end, Color("#241f2a99"), 2.8, true)
		draw_line(start + normal * 2.2, end + normal * 2.2, Color("#c3b69955"), 1.3, true)
		for j: int in 3:
			var joint := start.lerp(end, (j + (0.26 if row % 2 == 0 else 0.64)) / 3.0)
			var lip := joint + normal * r * 0.29
			if lip.length() < r:
				draw_line(joint, lip, Color("#241f2a91"), 2.4, true)
	for hand: int in [-1, 1]:
		var split := PackedVector2Array([Vector2(0.79, -0.40), Vector2(0.68, -0.33), Vector2(0.67, -0.24), Vector2(0.52, -0.13), Vector2(0.50, -0.06), Vector2(0.40, 0.01)])
		for j: int in split.size():
			split[j] *= Vector2(hand * r, r)
		draw_polyline(split, Color("#27202bc2"), 2.7, true)
		draw_line(split[3], split[3] + Vector2(hand * 8, 14), Color("#29252d9c"), 1.8, true)
	if ceremonial:
		for i: int in 88:
			var at := Vector2.from_angle(_floor_rng.randf()*TAU) * sqrt(_floor_rng.randf()) * r*0.98
			var edge := Vector2(_floor_rng.randf_range(3,14), _floor_rng.randf_range(-6,-1))
			draw_line(at, at+edge, Color(ink, 0.21), 1.4, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
