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
	_plan_lighting()
	var deep := Color("#7a120c") if volcanic else Color("#092d2c")
	var channel := Color("#e84812") if volcanic else Color("#14a875")
	var glint := Color("#fff088") if volcanic else Color("#4bffb2")
	var ocean_base := ColorRect.new()
	ocean_base.position = Vector2(-2000, -2000)
	ocean_base.size = Vector2(4000, 4000)
	ocean_base.color = Color("#bb713f") if volcanic else (Color("#3a2231") if biome_id == "hub" else Color("#306160"))
	ocean_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ocean_base.z_index = -2
	add_child(ocean_base)
	var flow := AssetRegistry.make_shader_material("styx_chasm")
	if flow != null:
		flow.set_shader_parameter("molten", float(volcanic))
		flow.set_shader_parameter("deep_color", deep)
		flow.set_shader_parameter("mid_color", channel)
		flow.set_shader_parameter("hot_color", Color("#ffaa26"))
		flow.set_shader_parameter("styx_deep", deep)
		flow.set_shader_parameter("styx_mid", Color("#16745f"))
		flow.set_shader_parameter("styx_foam", glint)
		flow.set_shader_parameter("uv_scale", 21.0)
		flow.set_shader_parameter("glow_hdr", 1.0)
		flow.set_shader_parameter("edge_soft", 0.0)
		var sea := ColorRect.new()
		sea.position = Vector2(-2000, -2000)
		sea.size = Vector2(4000, 4000)
		sea.material = flow
		sea.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sea.color.a = 0.54 if volcanic else (0.11 if biome_id == "hub" else 0.40)
		sea.z_index = -1
		add_child(sea)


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
				var outline: PackedVector2Array = ChamberBuilder.diamond(cell_at)
				if x == 10:
					_front_edge(outline[1], outline[2])
				if y == 10:
					_front_edge(outline[2], outline[3])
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

	# Long ink shadows and broad amber bounce are part of the one-shot painting.
	var soft_light := FxMaterials.soft_dot_texture()
	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) != "#":
				continue
			var foot := StyxChamberData.project(x, y)
			if (x+y)%3 != 1:
				draw_texture_rect(soft_light, Rect2(foot + Vector2(-120,-64), Vector2(320,148)), false, Color("#ffc37d69"))
			var shadow := PackedVector2Array([Vector2(-43, 2), Vector2(3, 21), Vector2(41, 0), Vector2(-85,-61), Vector2(-130,-70), Vector2(-147,-64)])
			draw_set_transform(foot, 0, Vector2(1.38, 1.28) if ceremonial else Vector2.ONE)
			draw_colored_polygon(shadow, Color("#131b26a9"))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if biome_id in ["tartarus", "fury"]:
		var sentinel := AssetRegistry.get_texture("sprites/prop_fg_statue.png")
		if sentinel != null:
			for side: int in [-1, 1]:
				# The crown clears the near bank even at the inner edge of the plinth.
				draw_set_transform(Vector2(side * 548, 510), 0, Vector2(-side, 1))
				draw_texture_rect(sentinel, Rect2(-108, -279, 216, 288), false, Color("#9ea6bc"))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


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
			var brazier_foot := _nearest_glyph(Vector2(70, 0), "#", [], true) + Vector2(43, 16)
			_sources[1] = brazier_foot.move_toward(Vector2(60, 75), 115)
			_sources[2] = _nearest_glyph(_sources[2], ".")
		"asphodel":
			_sources = PackedVector2Array([Vector2(-335, 195), Vector2(335, 111), Vector2(-70, -250)])
			_sources[1] = _nearest_glyph(_sources[1], "~")
			_pigments = PackedColorArray([Color("#ff8c38"), Color("#ffc46a"), Color("#d36b51")])
		"hub":
			_sources[0] = _nearest_glyph(_sources[0], "M")
			_pigments = PackedColorArray([Color("#ffc779"), Color("#bc734e"), Color("#e4916a")])
		"sanctum":
			_pigments = PackedColorArray([Color("#b2e8b3"), Color("#ffe4a0"), Color("#e6bca2")])
		"fury":
			_pigments = PackedColorArray([Color("#be93de"), Color("#8adbb6"), Color("#ba7798")])


## Paint a continuous sea first. Broad, sheared colour fields keep the currents
## coherent across the four sides and leave room for the brighter carved rims.
func _backdrop() -> void:
	var deep := Color("#7a120c") if volcanic else Color("#092d2c")
	var channel := Color("#e84812") if volcanic else Color("#14a875")
	var glint := Color("#fff088") if volcanic else Color("#4bffb2")
	var noise := FastNoiseLite.new()
	noise.seed = 1201 + index
	noise.frequency = 0.003
	for i: int in 440:
		var p := Vector2(_floor_rng.randf_range(-2050, 2000), _floor_rng.randf_range(-2000, 2000))
		var length_px := _floor_rng.randf_range(45, 196)
		var ridge := PackedVector2Array()
		for j: int in 11:
			var x := p.x + length_px * j / 10.0
			ridge.append(Vector2(x, p.y + noise.get_noise_2d(x * 2.0, p.y) * 55.0))
		var tint := Color("#ffaa26") if volcanic else Color("#90d9c6")
		draw_polyline(ridge, Color(tint, _floor_rng.randf_range(0.13, 0.31)), _floor_rng.randf_range(1.0, 3.2), true)
	var mist := FxMaterials.soft_dot_texture()
	for i: int in 90:
		var at := Vector2(_floor_rng.randf_range(-1900,1900), _floor_rng.randf_range(-1200,1200))
		var size_px := Vector2(_floor_rng.randf_range(105, 392), _floor_rng.randf_range(20, 77))
		var haze := Color("#ffcc9365") if volcanic else Color("#c1ebd25a")
		draw_texture_rect(mist, Rect2(at, size_px), false, haze)
	if volcanic:
		for i: int in 290:
			var at := Vector2(_floor_rng.randf_range(-2000, 2000), _floor_rng.randf_range(-2000, 2000))
			_volcanic_island(at, _floor_rng.randf_range(24, 97))
	# Broken galleries run parallel to the arena. On the near faces their crowns
	# sit below floor level, so the water is visible through the arches.
	for spread: float in [1.94, 1.33]:
		var corners := ChamberBuilder.diamond(Vector2(0, 100), 11.0 * spread)
		for edge: int in 4:
			var a := corners[edge]
			var b := corners[(edge + 1) % 4]
			var bays := roundi(12 * spread)
			for bay: int in bays:
				if (bay * 7 + edge * 5 + index) % (4 if volcanic else 11) < (2 if volcanic else 1):
					continue
				var start := a.lerp(b, float(bay) / bays)
				var end := a.lerp(b, float(bay + 1) / bays)
				_arcade_bay(start, end, deep, channel, glint)


func _arcade_bay(a: Vector2, b: Vector2, deep: Color, channel: Color, glint: Color) -> void:
	var span := b - a
	var drop := Vector2(0, 64)
	var stone := Color("#885343") if volcanic else Color("#65827a")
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


func _volcanic_island(p: Vector2, radius: float) -> void:
	var crest := PackedVector2Array()
	var rise := radius * _floor_rng.randf_range(0.15, 0.64)
	for k: int in 8:
		var ray := Vector2.from_angle(k * TAU / 8.0)
		crest.append(p + ray * Vector2(1.0, 0.43) * radius * _floor_rng.randf_range(0.72, 1.18))
	for k: int in range(4):
		var a := crest[k]
		var b := crest[k+1]
		var foot := Vector2(0, rise)
		draw_colored_polygon(PackedVector2Array([a, b, b+foot, a+foot]), Color("#733929") if k % 2 else Color("#512a2c"))
		draw_line(a+foot, b+foot, Color("#ffb236"), 2.5, true)
		var seam := a.lerp(b, 0.37)
		draw_polyline(PackedVector2Array([seam, seam+foot*0.36+Vector2(-2,0), seam+foot*0.78]), Color("#a45c42"), 1.8, true)
	draw_colored_polygon(crest, Color("#533435"))
	draw_colored_polygon(PackedVector2Array([crest[5], crest[6], crest[0], p]), Color("#70433c"))
	draw_line(crest[5], crest[6], Color("#ad6750"), 1.8, true)
	var current := PackedVector2Array()
	for i: int in range(5):
		current.append(p + (crest[i]-p)*1.18 + Vector2(0, rise+3))
	draw_polyline(current, Color("#ffd978b2"), 2.4, true)
	for j: int in 3:
		var start := crest[j+2].lerp(p, 0.34)
		var tip := start.lerp(crest[7-j], 0.42)
		draw_polyline(PackedVector2Array([start, start.lerp(tip, 0.5)+Vector2(3,2), tip]), Color("#a4604b"), 1.2, true)


func _stone_light(at: Vector2, base: Color) -> Color:
	var lit := base
	for i: int in _sources.size():
		var offset := at - _sources[i]
		# Grazing light rakes across the face of the stone on the isometric axes.
		offset.y = (offset.y + offset.x * (0.18 if i == 1 else -0.22)) * 1.65
		var strength := exp(-offset.length_squared() / (50000.0 if i == 1 else 69000.0))
		lit = lit.lerp(_pigments[i], 0.85 * strength)
	return lit


func _tile(x: int, y: int, p: Vector2) -> void:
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
		vertex_light.append(_stone_light(vertex, shade))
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


func _basalt_shelf(a: Vector2, b: Vector2, rear: bool) -> void:
	var along := (b-a).normalized()
	var outward := along.orthogonal()
	if outward.dot(a+b) < 0:
		outward = -outward
	# Evaluate shared endpoints in world space so adjacent ledges interlock.
	var crowns := PackedVector2Array()
	var toes := PackedVector2Array()
	for k: int in 5:
		var bank := a.lerp(b, k / 4.0)
		var cut := sin(bank.x*0.031+bank.y*0.11) + 0.6*cos(bank.y*0.073-bank.x*0.019)
		var crest := bank + outward*(16 + cut*11)
		if rear:
			crest.y -= 38 + cut*22
		crowns.append(crest)
		toes.append(crest + Vector2(0, (49 if rear else 72)+cut*17))
	for k: int in 4:
		var start := a.lerp(b,k/4.0)
		var finish := a.lerp(b,(k+1)/4.0)
		var face := PackedVector2Array([crowns[k], crowns[k+1], toes[k+1], toes[k]])
		var obsidian := Color("#352a35").lerp(Color("#694047"), 0.5+0.5*sin(start.x*0.14))
		draw_polygon(face, PackedColorArray([obsidian.darkened(0.34),obsidian,Color("#9a4735"),Color("#c35731")]))
		draw_colored_polygon(PackedVector2Array([crowns[k],toes[k+1],toes[k]]), Color("#372631b8"))
		draw_line(toes[k], toes[k+1], Color("#c87747"), 3.2, true)
		draw_line(toes[k].lerp(toes[k+1],0.35), toes[k+1],Color("#ffcc72"), 1.6, true)
		if not rear:
			var top := PackedVector2Array([start-outward*13,finish-outward*13,crowns[k+1],crowns[k]])
			draw_polygon(top, PackedColorArray([Color("#574046"),Color("#614448"),obsidian.darkened(0.15),obsidian]))
		draw_line(crowns[k],crowns[k+1],Color("#a96851"),1.8,true)


func _front_edge(a: Vector2, b: Vector2) -> void:
	if volcanic:
		_basalt_shelf(a, b, false)
		return
	var dy: Vector2 = Vector2(0, 108)
	var ashlar := Color("#72514a") if volcanic else Color("#526b68")
	var reflected := Color("#c47745") if volcanic else Color("#4c9880")
	draw_polygon(PackedVector2Array([a, b, b+dy, a+dy]), PackedColorArray([ashlar, ashlar.darkened(0.15), reflected.darkened(0.47), ashlar.darkened(0.65)]))
	draw_line(a+dy, b+dy, Color(reflected, 0.78), 2.4, true)
	var u: Vector2 = b-a
	for t: float in [0.20, 0.78]:
		var foot: Vector2 = a+u*t
		draw_polyline(PackedVector2Array([foot+Vector2(0, 24), foot+Vector2(0, 81), foot+Vector2(4, 86)]), Color("#171824"), 3, true)
		draw_line(foot+Vector2(3, 29), foot+Vector2(3, 76), reflected.darkened(0.17), 1.4, true)
	for j: int in 3:
		var offset: Vector2 = Vector2(0, 4+j*9)
		draw_line(a+offset, b+offset, (Color("#ea8c4c") if volcanic else Color("#6a9c8b")) if j == 0 else Color("#252331"), 2, true)


func _wall(x: int, y: int, p: Vector2) -> void:
	var pts: PackedVector2Array = ChamberBuilder.diamond(p)
	if y == 0:
		_wall_segment(pts[0], pts[1], x)
	if x == 0:
		_wall_segment(pts[3], pts[0], y)


func _wall_segment(a: Vector2, b: Vector2, n: int) -> void:
	if volcanic:
		_basalt_shelf(a, b, true)
		return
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
	draw_line(cap[2], cap[3], Color("#ffb768") if volcanic else Color("#97be9f"), 2, true)
	for j: int in 2:
		var mid: Vector2 = a+edge*(0.25+j*0.5)+Vector2(0, -43)
		_meander(mid, edge.normalized(), Vector2.UP, Color("#798b748a"))


func _chasm(x: int, y: int, p: Vector2) -> void:
	var red: bool = volcanic
	var deep: Color = Color("#621e3b") if red else Color("#094b49")
	var bright: Color = Color("#ffb64b") if red else Color("#58edb6")
	draw_colored_polygon(ChamberBuilder.diamond(p), deep)
	for i: int in 4:
		var point: Vector2 = p+Vector2(sin(x+y+i*2.9)*24, 8+i*5)
		draw_line(point+Vector2(-22, 0), point+Vector2(18, -3), Color(bright, 0.15+i*0.04), 2, true)
	var pts: PackedVector2Array = ChamberBuilder.diamond(p)
	var neighbors: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i: int in 4:
		var n: Vector2i = neighbors[i]
		if StyxChamberData.glyph(rows, x+n.x, y+n.y) == "~":
			continue
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i+1)%4]
		var inner: Vector2 = Vector2(0, 27) if i in [0, 3] else (p-(a+b)*0.5)*0.16
		if volcanic:
			var inward := ((a+b)*0.5).direction_to(p)
			var cuts := PackedFloat32Array([0.0, 0.25, 0.57, 0.8, 1.0])
			var lip := PackedVector2Array([a, a.lerp(b,cuts[1])+inward*6, a.lerp(b,cuts[2])+inward*1.5, a.lerp(b,cuts[3])+inward*8, b])
			for k: int in 4:
				var start := a.lerp(b, cuts[k])
				var finish := a.lerp(b, cuts[k+1])
				var face := PackedVector2Array([start-inward*3, finish-inward*3, lip[k+1]+inner, lip[k]+inner])
				draw_polygon(face,PackedColorArray([Color("#372d35"),Color("#534048"),Color("#d76736"),Color("#873d36")]))
			draw_polyline(lip,Color("#b57857"),2,true)
			continue
		draw_colored_polygon(PackedVector2Array([a, b, b+inner, a+inner]), Color("#1c2933") if not red else Color("#442634"))
		for j: int in 3:
			draw_line(a+inner*(j/3.0), b+inner*(j/3.0), Color("#77756d") if j==0 else Color("#457869"), 1.6, true)
		draw_line(a+inner, b+inner, Color(bright, 0.77), 2, true)


func _mosaic(p: Vector2, r: float) -> void:
	draw_set_transform(p, -0.02, Vector2(1, 0.60))
	var ink: Color = Color("#32293b")
	var gold: Color = Color("#ffe0a2") if biome_id == "sanctum" else Color("#d8b7ef")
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
	if ceremonial:
		for i: int in 88:
			var at := Vector2.from_angle(_floor_rng.randf()*TAU) * sqrt(_floor_rng.randf()) * r*0.98
			var edge := Vector2(_floor_rng.randf_range(3,14), _floor_rng.randf_range(-6,-1))
			draw_line(at, at+edge, Color(ink, 0.21), 1.4, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
