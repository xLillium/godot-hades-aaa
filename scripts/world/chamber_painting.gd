class_name ChamberPainting
extends Node2D

## Lives only inside the room's one-shot viewport. All positions are chamber-local.
## Open water and lava are left unpainted: the live StyxDepth layer shows through them.
## Average pigment of tile_sanctum_marble.png, and how much of its slab-to-slab contrast survives.
const MARBLE_MEAN := Color(0.563, 0.592, 0.454)
const MARBLE_CONTRAST := 0.55
var index: int
var rows: Array
var traps: Array[TrapHazard]
var chamber: ChamberBuilder
var hero_cells: Array[Vector2i] = []
## Ground contacts to occlude: x, y, radius.
var footprints := PackedVector3Array()
var paving: Texture2D
var biome_id := "tartarus"
var volcanic: bool
var ceremonial: bool
var _floor_rng := RandomNumberGenerator.new()
var _sources := PackedVector2Array()
var _pigments := PackedColorArray()
var _caustic_sites := PackedVector2Array()


func _ready() -> void:
	volcanic = biome_id == "asphodel"
	ceremonial = biome_id in ["sanctum", "fury"]
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	paving = AssetRegistry.get_texture("tiles/tile_sanctum_marble.png" if biome_id == "sanctum" else "tiles/tile_tartarus_stone.png")
	_plan_lighting()
	# This additive pass lives and dies with the one-shot chamber bake.
	var lights := Node2D.new()
	lights.material = FxMaterials.additive_material()
	lights.draw.connect(_paint_light_pools.bind(lights))
	add_child(lights)


func _draw() -> void:
	if rows.is_empty():
		return
	_floor_rng.seed = 1909 + index * 127
	_backdrop()
	if volcanic or biome_id == "sanctum":
		_peripheral_shade()
	# Floor slabs mask the ends of the descending masonry at each cutaway.
	if not volcanic:
		_paint_chasms()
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
		_basalt_cobbles()
		# The basalt crowns straddle the last few pixels of the paving.
		_paint_chasms()
		_basalt_coast(true)
		_coast_rim()
	else:
		_wall_contact()
		if biome_id == "sanctum":
			_parapet_shadow()
		_sculpted_ledges()
	if biome_id in ["tartarus", "fury", "sanctum"]:
		_perimeter_meander()
	_scatter_relics()
	_story_remains()
	if biome_id == "hub":
		_mirror_carpet()
	elif biome_id == "tartarus":
		for i: int in [0, 2]:
			var stone := _nearest_glyph(_sources[i], ".")
			_rune_medallion(stone, 50.0 if i == 0 else 37.0)
	elif ceremonial:
		_mosaic(StyxChamberData.project(5, 5), 240.0)
	if biome_id in ["tartarus", "fury", "sanctum"]:
		_floor_wear()
	if biome_id == "sanctum":
		_wash(Vector2(-318, 156), Vector2(590, 242), Color("#042a347a"), -0.39)
	for trap: TrapHazard in traps:
		trap.paint_plate(self, trap.position)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) == "#":
				_pillar_shadow(StyxChamberData.project(x, y), (x + y) % 3 != 1)
	_contact_occlusion()
	if biome_id in ["tartarus", "fury"]:
		for side: int in [-1, 1]:
			var ruin := side < 0
			var art := AssetRegistry.get_texture("sprites/prop_fg_ruin_statue.png" if ruin else "sprites/prop_fg_statue.png")
			var plinth := Vector2(side * 555, 500 if ruin else 525)
			var extent := Vector2(307, 307) if ruin else Vector2(226, 300)
			_foreground_pier(plinth, 88 if ruin else 74)
			_wash(plinth + Vector2(0, 2), Vector2(196, 74), Color("#05060ccc"))
			draw_set_transform(plinth, 0, Vector2(-side, 1))
			draw_texture_rect(art, Rect2(-extent * Vector2(0.5, 0.96), extent), false, Color("#817e92"))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _wash(at: Vector2, size_px: Vector2, tint: Color, angle: float = 0.0) -> void:
	draw_set_transform(at, angle, Vector2.ONE)
	draw_texture_rect(FxMaterials.soft_dot_texture(), Rect2(-size_px * 0.5, size_px), false, tint)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _paint_chasms() -> void:
	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) == "~":
				_chasm(x, y, StyxChamberData.project(x, y))


func _peripheral_shade() -> void:
	# These contours are outside the combat platform and include the distant arcades.
	var opacity := 0.32 if volcanic else 0.25
	var inner := ChamberBuilder.diamond(Vector2.ZERO, 11.0)
	var previous := Color(Color.BLACK, 0.0)
	for spread: float in [1.18, 1.42, 1.74, 2.0, 4.0]:
		var outer := ChamberBuilder.diamond(Vector2.ZERO, 11.0 * spread)
		# The bake stores sRGB pigment. Convert the desired linear attenuation
		# to a blend weight before the HDR canvas samples the finished painting.
		var transmission := 1.0 - opacity * smoothstep(1.10, 2.0, spread)
		var shade := Color(Color.BLACK, 1.0 - pow(transmission, 1.0 / 2.2))
		for i: int in 4:
			var j := (i + 1) % 4
			draw_polygon(PackedVector2Array([inner[i], inner[j], outer[j], outer[i]]),
					PackedColorArray([previous, previous, shade, shade]))
		inner = outer
		previous = shade


func _floor_wear() -> void:
	# Broken drags of soot, old blood and damp. Clip each brush imprint so the
	# stain can span several flags without painting over water or the cliff.
	var sites := PackedVector2Array([Vector2(-321, -86), Vector2(210, 172),
			Vector2(340, -99), Vector2(-99, 246)])
	var pigments := PackedColorArray([Color("#373b3a38"), Color("#60333c42"),
			Color("#474a3c36"), Color("#55433932")])
	var brush := FxMaterials.soft_dot_texture()
	for i: int in sites.size():
		var center := _nearest_glyph(sites[i], ".")
		var angle := -0.39 if i % 2 == 0 else 0.42
		for dab: int in 7:
			var extent := Vector2(196, 74) * (1.0 - dab * 0.115)
			var offset := Vector2(27.0 * dab - 41.0, _floor_rng.randf_range(-25, 22))
			var frame := Transform2D(angle, center + offset.rotated(angle))
			var quad := PackedVector2Array([-extent, Vector2(extent.x, -extent.y), extent, Vector2(-extent.x, extent.y)])
			var local := frame.affine_inverse()
			for patch: PackedVector2Array in chamber.clip_ground_area(frame * quad):
				var uv := PackedVector2Array()
				for vertex: Vector2 in patch:
					uv.append((local * vertex) / (extent * 2.0) + Vector2(0.5, 0.5))
				var pigment := pigments[i]
				if biome_id == "sanctum":
					pigment.a *= 0.55
				draw_polygon(patch, PackedColorArray([pigment]), uv, brush)


func _foreground_pier(at: Vector2, width: float) -> void:
	var cap := ChamberBuilder.diamond(at, width / StyxChamberData.HALF.x)
	var drop := Vector2(0, 385)
	for edge: int in [1, 2]:
		var a := cap[edge]
		var b := cap[edge+1]
		var tone := Color("#34313c") if edge == 1 else Color("#4c4651")
		draw_polygon(PackedVector2Array([a,b,b+drop,a+drop]), PackedColorArray([tone,tone,tone.darkened(0.72),tone.darkened(0.72)]))
		for course: int in 4:
			var joint := Vector2.DOWN * (10.0 + 34.0 * course)
			draw_line(a+joint, b+joint, tone.darkened(0.45), 2.8, true)
	draw_colored_polygon(cap, Color("#625a63"))


func _paint_light_pools(canvas: Node2D) -> void:
	var light := Color("#63cb99")
	var fire := Color("#ffb268")
	# Quiet pools: the fighters and their effects carry the brightest values in the room.
	var spill := 0.82
	if volcanic:
		light = Color("#bc6034")
	elif biome_id == "hub":
		light = Color("#edba73")
		spill = 1.0
	elif biome_id == "sanctum":
		light = Color("#d9a94e")
		fire = Color("#ffc25a")
		spill = 0.85
	var soft := FxMaterials.soft_dot_texture()
	if biome_id in ["tartarus", "fury"] and not hero_cells.is_empty():
		_paint_pit_falloff(canvas)
	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) != "#":
				continue
			var foot := StyxChamberData.project(x, y)
			var radii := Vector2(1.0, 0.48) * StyxPillar.LIGHT_RADIUS
			var center := foot + Vector2(13, 16)
			canvas.draw_texture_rect(soft, Rect2(center - radii, radii * 2.0), false, Color(light, 0.09 * spill))
			radii *= 0.49
			canvas.draw_texture_rect(soft, Rect2(center - radii, radii * 2.0), false, Color(light, 0.12 * spill))
			if (x + y) % 3 != 1 and not volcanic:
				var flame := foot + StyxPillar.BRAZIER_FOOT + Vector2(15, 5)
				var reach := Vector2(136, 68)
				canvas.draw_texture_rect(soft, Rect2(flame - reach, reach * 2.0), false, Color(fire, 0.20 * spill))
	for site: Vector2 in _caustic_sites:
		var id := StyxChamberData.cell(site)
		var bank := ChamberBuilder.diamond(site)
		for i: int in 4:
			var neighbor := id + ChamberBuilder.CARDINALS[i]
			if StyxChamberData.glyph(rows, neighbor.x, neighbor.y) != ".":
				continue
			var a := bank[i]
			var b := bank[(i + 1) % 4]
			var across := (b - a) * 0.40
			var center := a.lerp(b, 0.5)
			var reflected := (center - site) * 0.72
			var uv := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
			for core: int in 2:
				var patch := PackedVector2Array([center-across, center+across, center+across+reflected, center-across+reflected])
				canvas.draw_polygon(patch, PackedColorArray([Color("#43d9924a") if core == 0 else Color("#7ceeb45c")]), uv, soft)
				center += reflected * 0.12
				across *= 0.56
				reflected *= 0.36


## A smooth emerald gradient climbing out of the landmark pit onto the surrounding ledges.
## Clipped to stone, so it adds nothing over the open water.
func _paint_pit_falloff(canvas: Node2D) -> void:
	var heart := Vector2.ZERO
	for cell: Vector2i in hero_cells:
		heart += StyxChamberData.project(cell.x, cell.y)
	heart /= float(hero_cells.size())
	var strength := 1.0 if biome_id == "tartarus" else 0.6
	var brush := FxMaterials.soft_dot_texture()
	for pool: Vector3 in [Vector3(440, 250, 0.15), Vector3(270, 155, 0.11)]:
		var extent := Vector2(pool.x, pool.y)
		var quad := PackedVector2Array([heart - extent, heart + Vector2(extent.x, -extent.y),
				heart + extent, heart + Vector2(-extent.x, extent.y)])
		for patch: PackedVector2Array in chamber.clip_ground_area(quad):
			var uv := PackedVector2Array()
			for vertex: Vector2 in patch:
				uv.append((vertex - heart) / (extent * 2.0) + Vector2(0.5, 0.5))
			canvas.draw_polygon(patch, PackedColorArray([Color("#2ad394", pool.z * strength)]), uv, brush)


func _pillar_shadow(foot: Vector2, brazier: bool) -> void:
	var sunlit := biome_id == "sanctum"
	var cast := Vector2(-196, 96) if sunlit else Vector2(-116, -62)
	# Extrude a bevelled footprint perpendicular to the cast direction.
	var side := cast.normalized().orthogonal() * (47.0 if sunlit else 33.0)
	var end := foot + cast
	# An angular ink wedge, broken differently under every column.
	var ragged := sin(foot.x * 0.037 + foot.y * 0.071)
	end += cast * 0.16 * ragged
	var shadow := PackedVector2Array([foot - side, foot + side, end + side * (0.88 - 0.22 * ragged),
			end - cast * (0.14 + 0.06 * ragged) + side * 0.18, end + cast * 0.13, end - side * (0.66 + 0.22 * ragged)])
	var ink := Color("#02141b") if sunlit else Color("#0b0c18")
	var near := 0.66 if sunlit else 0.72
	var far := 0.17 if sunlit else 0.24
	draw_polygon(shadow, PackedColorArray([Color(ink, near), Color(ink, near),
			Color(ink, far), Color(ink, far * 1.2), Color(ink, far * 1.4), Color(ink, far)]))
	if brazier and not volcanic:
		var flame := foot + StyxPillar.BRAZIER_FOOT
		_wash(flame, Vector2(36, 16), Color("#170f19b8"))
	_wash(foot + Vector2.DOWN * 5, Vector2(176, 76) if sunlit else Vector2(112, 48), Color("#020d12e8") if sunlit else Color("#0c0d16c0"))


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
	_pigments = PackedColorArray([Color("#289a8a"), Color("#9c7a68"), Color("#50708c")])
	match biome_id:
		"tartarus":
			# Reflected emerald gathers on the one landmark pit.
			var heart := Vector2.ZERO
			for cell: Vector2i in hero_cells:
				_caustic_sites.append(StyxChamberData.project(cell.x, cell.y))
				heart += _caustic_sites[-1]
			_sources[0] = heart / float(hero_cells.size()) if not hero_cells.is_empty() else _sources[0]
			var brazier_foot := _nearest_glyph(Vector2(70, 0), "#", [], true) + StyxPillar.BRAZIER_FOOT
			_sources[1] = brazier_foot.move_toward(Vector2(60, 75), 115)
			_sources[2] = _nearest_glyph(_sources[2], ".")
		"asphodel":
			_sources = PackedVector2Array([Vector2(-335, 195), Vector2(335, 111), Vector2(-70, -250)])
			_sources[1] = _nearest_glyph(_sources[1], "~")
			_pigments = PackedColorArray([Color("#8c5a40"), Color("#98765a"), Color("#735048")])
		"hub":
			_sources[0] = _nearest_glyph(_sources[0], "M")
			_pigments = PackedColorArray([Color("#ffc779"), Color("#bc734e"), Color("#e4916a")])
		"fury":
			_pigments = PackedColorArray([Color("#6c6684"), Color("#46727a"), Color("#6e5c74")])


func _backdrop() -> void:
	if volcanic:
		_basalt_coast(false)
		return
	var deep := Color("#151b2a")
	var channel := Color("#294647")
	var glint := Color("#55766e")
	var sunlit := biome_id == "sanctum"
	if sunlit:
		deep = Color("#2c4a4a")
		channel = Color("#b0843c")
		glint = Color("#e6cc8a")
	# Broken galleries run parallel to the arena. On the near faces their crowns
	# sit below floor level, so the water is visible through the arches.
	for spread: float in [1.94, 1.33]:
		var corners := ChamberBuilder.diamond(Vector2(0, 100), 11.0 * spread)
		for edge: int in 4:
			var a := corners[edge]
			var b := corners[(edge + 1) % 4]
			var bays := roundi(12 * spread)
			for bay: int in bays:
				if not sunlit and (bay * 7 + edge * 5 + index) % 11 < 3:
					continue
				# Vary the span between piers while keeping adjoining capstones flush.
				var left := 0.14 * sin(bay * 2.1 + edge) if sunlit and bay > 0 else 0.0
				var right := 0.14 * sin((bay + 1) * 2.1 + edge) if sunlit and bay + 1 < bays else 0.0
				var start := a.lerp(b, (bay + left) / bays)
				var end := a.lerp(b, (bay + 1 + right) / bays)
				_arcade_bay(start, end, deep, channel, glint)


func _arcade_bay(a: Vector2, b: Vector2, deep: Color, channel: Color, glint: Color) -> void:
	var span := b - a
	var drop := Vector2(0, 64)
	var sunlit := biome_id == "sanctum"
	var spring := 54.0
	var rise := 40.0
	if sunlit:
		rise += 5.0 * sin(a.x * 0.018 + a.y * 0.012)
		spring += 3.0 * cos(b.x * 0.021)
	var stone := Color("#667e78") if sunlit else Color("#354148")
	var shade := stone.darkened(0.17 if sunlit else 0.40) if span.x > 0 else stone
	if sunlit:
		var pier_foot := a + drop + span * 0.06
		_wash(pier_foot + Vector2(8, 8), Vector2(85, 23), Color("#215d6099"), span.angle())
		for j: int in 3:
			var ripple := pier_foot + Vector2(4 + j*2, 5 + j*4)
			draw_line(ripple - Vector2(11-j*2,0), ripple + Vector2(9-j,1), Color("#d0dbad66"), 1.5, true)
	var arch := PackedVector2Array([a, b, b + drop, b - span * 0.12 + drop])
	for i: int in range(13):
		var angle := PI * i / 12.0
		arch.append(a + span * (0.50 + 0.37 * cos(angle)) + Vector2(0, spring - rise * sin(angle)))
	arch.append(a + span * 0.12 + drop)
	arch.append(a + drop)
	draw_colored_polygon(arch, shade)
	if sunlit:
		# Splayed ivory voussoirs follow the curve, with the gilded keystone at its crown.
		for i: int in 9:
			var stones := PackedVector2Array()
			for corner: Vector2 in [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,1)]:
				var angle := PI * (i + corner.x) / 9.0
				var r := 0.37 + 0.048 * corner.y
				stones.append(a + span * (0.50 + r * cos(angle)) + Vector2(0, spring - (rise + 7 * corner.y) * sin(angle)))
			draw_colored_polygon(stones, channel if i == 4 else shade.lightened(0.13 + 0.08 * (i % 2)))
	for i: int in range(6):
		var angle := PI * (i + 0.5) / 6.0
		var point := a + span * (0.50 + 0.37 * cos(angle)) + Vector2(0, spring - rise * sin(angle))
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
	# Obsidian rooms gather their values into fewer, broader pools.
	var breadth := 1.55 if biome_id in ["tartarus", "fury"] else 1.0
	for i: int in _sources.size():
		var offset := at - _sources[i]
		# Grazing light rakes across the face of the stone on the isometric axes.
		offset.y = (offset.y + offset.x * (0.18 if i == 1 else -0.22)) * 1.65
		var strength := exp(-offset.length_squared() / ((50000.0 if i == 1 else 69000.0) * breadth))
		lit = lit.lerp(_pigments[i], (0.28 if volcanic else 0.36) * strength)
	if volcanic:
		var diamond_radius := absf(at.x) / StyxChamberData.HALF.x + absf(at.y) / StyxChamberData.HALF.y
		var bounce := smoothstep(10.43, 11.0, diamond_radius)
		lit = lit.lerp(Color("#b24c1e"), 0.40 * bounce)
	return lit


func _tile(x: int, y: int, p: Vector2) -> void:
	if biome_id == "sanctum":
		_marble_tile(x, y, p)
		return
	var road: bool = x == 5 or y == 5
	var vein := 0.5 + 0.5 * sin(0.47 * x + 0.34 * y + index)
	# Dusty taupe-umber against the lava; obsidian shading through teal and violet in Tartarus.
	var shadow := Color("#54463f") if volcanic else Color("#262c40")
	var mid := Color("#62524a") if volcanic else Color("#364852")
	var high := Color("#715e52") if volcanic else Color("#4a6662")
	if biome_id == "fury":
		shadow = Color("#2d303b")
		mid = Color("#3d424f")
		high = Color("#4a5862")
	elif biome_id == "hub":
		shadow = Color("#392f3d")
		mid = Color("#5d4952")
		high = Color("#866763")
	var shade := shadow.lerp(mid, minf(1.0, vein * 2.0)).lerp(high, maxf(0.0, vein * 2.0 - 1.0))
	var obsidian := biome_id in ["tartarus", "fury"]
	# The central combat lanes stay quiet; joints and fractures gather toward the rim.
	var calm := 0.0
	if obsidian:
		calm = 1.0 - smoothstep(4.0, 9.5, absf(p.x) / StyxChamberData.HALF.x + absf(p.y) / StyxChamberData.HALF.y)
	var detail := 1.0 - 0.84 * calm
	if road and not volcanic:
		shade = shade.lightened(0.10 * detail)
	var jitter := _floor_rng.randf_range(-0.11, 0.10) * (1.0 - 0.8 * calm)
	shade = shade.lightened(jitter * (0.4 if volcanic else 1.0))
	if volcanic:
		_basalt_ground(p, shade)
		if (x in [0, 10] or y in [0, 10]) and (x + 2 * y) % 3 != 1:
			_magma_seam(p, p.direction_to(Vector2.ZERO))
		return
	# Grout takes the colour of its flag where the fight happens.
	draw_colored_polygon(ChamberBuilder.diamond(p), Color("#15151f").lerp(_stone_light(p, shade), 0.86 * calm))
	var outline: PackedVector2Array = ChamberBuilder.diamond(p, lerpf(0.974, 0.990, calm))
	var vertex_light: PackedColorArray = PackedColorArray()
	for vertex: Vector2 in outline:
		var lit := _stone_light(vertex, shade)
		if index in [1, 2, 4, 8, 9]:
			lit *= Color(0.98, 0.98, 1.01) if biome_id == "fury" else Color(0.98, 0.98, 1.0)
		vertex_light.append(lit)
	draw_polygon(outline, vertex_light)
	shade = _stone_light(p, shade)
	if paving != null:
		var texture_uv: PackedVector2Array = PackedVector2Array()
		for vertex: Vector2 in outline:
			texture_uv.append((vertex-p) / 412.0+Vector2(0.25+fposmod(x*0.19, 0.5), 0.25+fposmod(y*0.31, 0.5)))
		draw_polygon(outline, PackedColorArray([Color(0.84, 0.88, 1.0, 0.22 * lerpf(1.0, 0.45, calm))]), texture_uv, paving)
	# Fractured flags catch the pools in planes, with a bright lip on the split.
	var a := outline[0].lerp(outline[3], 0.24 + 0.19*sin(x+y*1.41))
	var b := outline[1].lerp(outline[2], 0.29 + 0.22*cos(2.31*x-y))
	var elbow := a.lerp(b, 0.38).lerp(p, 0.18)
	draw_colored_polygon(PackedVector2Array([a,outline[0],outline[1],b,elbow]), Color(shade.lightened(0.35), 0.21 * detail))
	draw_polyline(PackedVector2Array([a,elbow,b]), Color(shade.darkened(0.54), 0.63 * detail), 1.45, true)
	draw_line(elbow+Vector2.DOWN, b+Vector2.DOWN, Color(shade.lightened(0.37), 0.71 * detail * detail), 1.35, true)
	draw_line(outline[3], outline[0], Color(shade.lightened(0.2), detail), 1.6, true)
	draw_line(outline[1], outline[2], Color(shade.darkened(0.4), detail), 2, true)
	for j: int in 8:
		var f: float = _floor_rng.randf_range(-0.34, 0.34)
		var g: float = _floor_rng.randf_range(-0.34, 0.34)
		var at: Vector2 = StyxChamberData.project(x+f, y+g)
		var extent: float = _floor_rng.randf_range(3.0, 18.0)
		draw_colored_polygon(PackedVector2Array([at, at+Vector2(extent, -extent*0.5), at+Vector2(extent*0.64, -extent*0.12)]), Color(shade.lightened(0.11), detail))
		if j%2 == 0:
			draw_line(at+Vector2(-3, 4), at+Vector2(1, 3), Color(shade.darkened(0.35), detail), 1.2, true)
	if (x*2+y+index)%4 == 0 and calm < 0.6:
		var chip: Vector2 = p + Vector2(-32, -26)
		draw_polyline(PackedVector2Array([chip, chip+Vector2(11, 14), chip+Vector2(22, 16), chip+Vector2(28, 27), chip+Vector2(46, 34)]), shade.darkened(0.55), 1.4, true)
		draw_line(chip+Vector2(22, 16), chip+Vector2(13, 25), shade.darkened(0.38), 1, true)
	if road:
		var along: Vector2 = Vector2(1, 0.524).normalized() if y==5 else Vector2(-1, 0.524).normalized()
		var side: Vector2 = Vector2(-along.x, along.y)
		for hand: int in [-1, 1]:
			var edge: Vector2 = p + side*35.5*hand
			if ceremonial:
				draw_line(edge-along*46, edge+along*46, Color("#262338", 0.55 + 0.45 * detail), 9, true)
				draw_line(edge-along*46+side*7, edge+along*46+side*7, Color("#b99a78", 0.72 * detail), 2, true)
			_meander(edge, along, side, Color("#c79a86", 0.62 * detail) if ceremonial else Color(shade.darkened(0.43), detail))
	if not volcanic and (x in [0, 10] or y in [0, 10]):
		draw_polyline(ChamberBuilder.diamond(p, 0.87), Color("#a0947650"), 1, true)


## Volcanic ground has no cut joints: one field of warm ash with grit trodden into it.
func _basalt_ground(p: Vector2, shade: Color) -> void:
	var slab := ChamberBuilder.diamond(p, 1.012)
	var vertex_light := PackedColorArray()
	for vertex: Vector2 in slab:
		vertex_light.append(_stone_light(vertex, shade))
	draw_polygon(slab, vertex_light)
	if paving != null:
		var texture_uv := PackedVector2Array()
		for vertex: Vector2 in slab:
			texture_uv.append(vertex / 618.0)
		draw_polygon(slab, PackedColorArray([Color(0.92, 0.82, 0.76, 0.09)]), texture_uv, paving)


## Irregular cooled plates, open cracks and loose rubble that ignore the tile grid.
func _basalt_cobbles() -> void:
	var step := Vector2(92.0, 50.0)
	for row: int in range(-10, 11):
		for column: int in range(-10, 11):
			var at := Vector2((column + 0.5 * posmod(row, 2)) * step.x, row * step.y)
			at += Vector2(_floor_rng.randf_range(-24, 24), _floor_rng.randf_range(-12, 12))
			var plate := PackedVector2Array()
			var sides := _floor_rng.randi_range(6, 9)
			var grounded := true
			for i: int in sides:
				var ray := Vector2.from_angle(TAU * i / sides + _floor_rng.randf_range(-0.22, 0.22))
				var vertex := at + ray * Vector2(48.0, 27.0) * _floor_rng.randf_range(0.70, 1.12)
				var id := StyxChamberData.cell(vertex)
				grounded = grounded and StyxChamberData.glyph(rows, id.x, id.y) not in ["~", " "]
				plate.append(vertex)
			if not grounded:
				continue
			# The middle of the island stays quiet; fractures sharpen toward the coast.
			var calm := 1.0 - smoothstep(3.5, 9.0, absf(at.x) / StyxChamberData.HALF.x + absf(at.y) / StyxChamberData.HALF.y)
			var tone := _stone_light(at, Color("#5f5049").lerp(Color("#6e5c50"), _floor_rng.randf()))
			draw_colored_polygon(plate, Color(tone, lerpf(0.55, 0.34, calm)))
			plate.append(plate[0])
			# A broken run of each rim is a deep crack; its far side catches a dull lip.
			var first := _floor_rng.randi_range(0, sides - 1)
			var crack := PackedVector2Array()
			for i: int in _floor_rng.randi_range(3, 5):
				crack.append(plate[(first + i) % sides])
			draw_polyline(crack, Color("#221612", lerpf(0.60, 0.28, calm)), _floor_rng.randf_range(1.5, 2.8) * lerpf(1.0, 0.7, calm), true)
			draw_line(crack[0] + Vector2(0, 2), crack[1] + Vector2(0, 2), Color(tone.lightened(0.20), lerpf(0.55, 0.22, calm)), 1.2, true)
			var chance := _floor_rng.randf()
			if chance < 0.14:
				for i: int in _floor_rng.randi_range(2, 4):
					_rubble(at + Vector2(_floor_rng.randf_range(-24, 24), _floor_rng.randf_range(-10, 10)),
							_floor_rng.randf_range(2.5, 6.0), Color("#665449"))
			elif chance > 0.95 and absf(at.x) / StyxChamberData.HALF.x + absf(at.y) / StyxChamberData.HALF.y > 6.5:
				_ember_crack(PackedVector2Array([crack[0], crack[1], crack[crack.size() - 1], crack[crack.size() - 2]]))


## A thin live fissure running between two edges of a basalt slab.
func _ember_crack(slab: PackedVector2Array) -> void:
	var a := slab[0].lerp(slab[1], _floor_rng.randf_range(0.2, 0.8))
	var b := slab[2].lerp(slab[3], _floor_rng.randf_range(0.2, 0.8))
	var across := (b - a).orthogonal().normalized()
	var line := PackedVector2Array([a])
	for k: int in range(1, 5):
		line.append(a.lerp(b, k / 5.0) + across * _floor_rng.randf_range(-9, 9))
	line.append(b)
	draw_polyline(line, Color("#120a10d8"), 4.6, true)
	draw_polyline(line, Color("#bc3a12e0"), 1.8, true)
	draw_line(line[2], line[3], Color("#f48a24"), 1.2, true)
	draw_line(line[3], line[3] + across * 15.0 + (b - a) * 0.08, Color("#7c2a1890"), 1.2, true)


func _marble_tile(x: int, y: int, p: Vector2) -> void:
	var rim := ChamberBuilder.diamond(p)
	var uv := PackedVector2Array()
	var sunlight := PackedColorArray()
	for vertex: Vector2 in rim:
		uv.append(_marble_uv(vertex))
		var warmth := smoothstep(-540.0, 520.0, vertex.dot(Vector2(0.82, -0.57)))
		sunlight.append(Color("#10425a", 0.32).lerp(Color("#628c80", 0.14), warmth))
	# One quiet slate-emerald plane: neighbouring slabs differ by a breath, and the painted
	# veins and joints are glazed over their own average so they never compete with fighters.
	var quarry := Color(0.47, 0.68, 0.81) if (x + y) % 2 == 0 else Color(0.505, 0.715, 0.775)
	quarry = quarry.darkened(_floor_rng.randf_range(0.0, 0.045))
	draw_colored_polygon(rim, MARBLE_MEAN * quarry)
	draw_polygon(rim, PackedColorArray([Color(quarry, MARBLE_CONTRAST)]), uv, paving)
	draw_polygon(rim, sunlight)
	draw_line(rim[3], rim[0], Color("#b4cfb419"), 1.4, true)
	draw_line(rim[0], rim[1], Color("#b4cfb419"), 1.4, true)
	draw_line(rim[1], rim[2], Color("#06201f48"), 2.0, true)
	draw_line(rim[2], rim[3], Color("#06201f48"), 2.0, true)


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


func _perimeter_meander() -> void:
	var border := ChamberBuilder.diamond(Vector2.ZERO, 10.74)
	var gold := Color("#b7ad88") if biome_id == "tartarus" else Color("#e6c373")
	var bed := Color("#45484a") if biome_id != "sanctum" else Color("#819682")
	var key := PackedVector2Array([Vector2(0,0), Vector2(0.12,0), Vector2(0.12,-6),
			Vector2(0.80,-6), Vector2(0.80,3), Vector2(0.43,3), Vector2(0.43,0),
			Vector2(0.64,0), Vector2(0.64,-2.5), Vector2(0.28,-2.5), Vector2(0.28,6),
			Vector2(0.92,6), Vector2(0.92,0), Vector2(1,0)])
	for side: int in 4:
		var a := border[side]
		var step := (border[(side + 1) % 4] - a) / 11.0
		var v := Vector2(-step.y, step.x).normalized()
		for cell: int in 11:
			var edge_cells: Array[Vector2i] = [Vector2i(cell, 0), Vector2i(10, cell), Vector2i(10-cell, 10), Vector2i(0, 10-cell)]
			var id := edge_cells[side]
			if StyxChamberData.glyph(rows, id.x, id.y) == "~":
				continue
			var start := a + cell * step
			draw_line(start, start + step, bed, 18, true)
			for sign_y: int in [-1, 1]:
				draw_line(start + v*sign_y*8.6, start + step + v*sign_y*8.6, gold, 1.6, true)
			var ribbon := PackedVector2Array()
			for repeat: int in 2:
				for knot: Vector2 in key:
					ribbon.append(start + step * ((repeat + knot.x) * 0.5) + v * knot.y)
			draw_polyline(ribbon, gold, 2, true)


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
	draw_set_transform(p, 0, Vector2(1, 0.53))
	draw_circle(Vector2.ZERO, radius, Color("#3d4c4733"), true, -1, true)
	for k: int in 12:
		var ray := Vector2.from_angle(k * TAU / 12)
		var tip := ray * radius * 0.88
		draw_polyline(PackedVector2Array([tip-ray*4, tip, tip+ray.orthogonal()*3, tip+ray.orthogonal()*3-ray*4]), Color("#8d99887a"), 1.6)
	var glyph := PackedVector2Array([Vector2(-0.49,0.22), Vector2(-0.05,-0.5), Vector2(-0.17,0.04), Vector2(0.13,-0.03), Vector2(0.01,0.54), Vector2(0.48,-0.21)])
	for i: int in glyph.size():
		glyph[i] *= radius
	draw_polyline(glyph, Color("#32433f99"), 4, true)
	draw_polyline(glyph, Color("#a9b29b8c"), 1.6, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	var crack := PackedVector2Array([p+Vector2(radius*0.5,4), p+Vector2(radius*0.8,8), p+Vector2(radius,6), p+Vector2(radius+11,13)])
	draw_polyline(crack, Color("#193735"), 4)
	draw_polyline(crack, Color("#969e8990"), 1.4)


func _scatter_relics() -> void:
	# Pick different unoccupied flags without replacement, using only the bake's RNG.
	var floor_cells: Array[Vector2i] = []
	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) == ".":
				floor_cells.append(Vector2i(x, y))
	for i: int in mini(58, floor_cells.size()):
		var pick := _floor_rng.randi_range(i, floor_cells.size() - 1)
		var id := floor_cells[pick]
		floor_cells[pick] = floor_cells[i]
		var at := StyxChamberData.project(id.x + _floor_rng.randf_range(-0.25, 0.25),
				id.y + _floor_rng.randf_range(-0.24, 0.24))
		var size_px := _floor_rng.randf_range(0.61, 1.22)
		var angle := _floor_rng.randf_range(-0.46, 0.46)
		draw_set_transform(at, angle, Vector2.ONE * size_px)
		if i >= 48:
			_weathered_flag(i - 48)
		elif i % 13 == 0 and biome_id in ["tartarus", "fury"]:
			# The ceremonial fury floor stays swept clean.
			if biome_id == "tartarus":
				_fallen_drum()
		elif i % 4 == 1:
			# A split flag exposes one pale bevel beside the dark fissure.
			var elbow := Vector2(_floor_rng.randf_range(-8, 3), 1)
			var joint := elbow + Vector2(7, -7)
			var end := joint + Vector2(_floor_rng.randf_range(8, 20), -2)
			var split := PackedVector2Array([Vector2(-24, 9), elbow, joint, end])
			draw_polyline(split, Color("#2a302c99"), 2.4, true)
			draw_line(joint + Vector2.DOWN, end + Vector2.DOWN, Color("#dcd3b571"), 1.4, true)
			draw_line(elbow, elbow + Vector2(1, 9), Color("#3735317a"), 1.6, true)
		elif i % 4 == 2 and biome_id != "hub":
			var stain := Color("#642b375e") if biome_id == "sanctum" else Color("#50222f99")
			for j: int in 7:
				var spot := Vector2(j * 4.5 + _floor_rng.randf_range(-6, 3), _floor_rng.randf_range(-5, 5))
				var extent := Vector2(28, 12) * _floor_rng.randf_range(0.72, 1.18) / (1.0 + j * 0.72)
				draw_texture_rect(FxMaterials.soft_dot_texture(), Rect2(spot - extent * 0.5, extent), false, stain)
		elif i % 4 == 3 and not volcanic:
			var bloom := biome_id in ["sanctum", "hub"]
			for j: int in _floor_rng.randi_range(3, 8):
				var leaf := Vector2(_floor_rng.randf_range(-18, 19), _floor_rng.randf_range(-5, 6))
				var color := Color("#4b7958").lerp(Color("#799275"), _floor_rng.randf())
				if bloom:
					color = Color("#d58f96").lerp(Color("#eac477"), _floor_rng.randf())
				_petal(leaf, color, _floor_rng.randf_range(0.62, 1.22))
		else:
			var face := Color("#956e62") if volcanic else Color("#879488")
			if biome_id == "sanctum":
				face = Color("#93a692")
			for j: int in 2:
				var chip := Vector2(-8 + 14*j, (i+j)%3*2)
				var w := _floor_rng.randf_range(4, 11)
				var shard := PackedVector2Array([chip-Vector2(w,0), chip-Vector2(w*0.25,w*0.56),
						chip+Vector2(w*0.76,-w*0.39), chip+Vector2(w,1), chip+Vector2(0,w*0.37)])
				draw_colored_polygon(shard, face.darkened(0.34))
				draw_colored_polygon(PackedVector2Array([shard[0],shard[1],shard[2],chip]), face)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## A snapped column drum lying in its own shadow, drawn in the current relic transform.
func _fallen_drum() -> void:
	draw_texture_rect(FxMaterials.soft_dot_texture(), Rect2(-33, -9, 68, 34), false, Color("#03050bd0"))
	var drum := PackedVector2Array([Vector2(-20,-6),Vector2(7,-14),Vector2(20,-6),Vector2(18,5),Vector2(-11,12),Vector2(-21,5)])
	draw_colored_polygon(drum, Color("#333d43"))
	for j: int in 4:
		var lip := Vector2(-14, -3+j*3.6)
		draw_line(lip, lip+Vector2(29,-8), Color("#55625f"), 2.0, true)
	draw_colored_polygon(PackedVector2Array([drum[0],Vector2(-12,-9),Vector2(-7,-3),Vector2(-7,6),drum[4],drum[5]]), Color("#5d6866"))
	drum.append(drum[0])
	draw_polyline(drum, Color("#0b0c14"), 2.2, true)


func _petal(at: Vector2, tint: Color, size_px: float) -> void:
	draw_colored_polygon(PackedVector2Array([at, at + Vector2(2, -3)*size_px,
			at + Vector2(7, -3)*size_px, at + Vector2(5, 0.5)*size_px]), tint)
	draw_line(at + Vector2.RIGHT*size_px, at + Vector2(5, -2)*size_px, tint.lightened(0.28), 1, true)


func _weathered_flag(mark: int) -> void:
	var soft := FxMaterials.soft_dot_texture()
	match mark % 4:
		0:
			# Cut edges catch the light along one side of the displaced slab.
			var fault := PackedVector2Array([Vector2(-28, 8), Vector2(-14, 4), Vector2(-10, -2),
					Vector2(4, 0), Vector2(12, -6), Vector2(29, -8)])
			draw_polyline(fault, Color("#162126cb"), 3.2, true)
			draw_line(fault[2] + Vector2.DOWN, fault[3] + Vector2.DOWN, Color("#beac8eaf"), 1.6, true)
			draw_line(fault[4], fault[4] + Vector2(9, 6), Color("#263030af"), 1.4, true)
		1:
			# The curved ochre rim and dark red clay faces belong to the same urn.
			draw_texture_rect(soft, Rect2(-25, -8, 49, 18), false, Color("#221e24a6"))
			for j: int in 4:
				var tip := Vector2(-15.0 + j * 10.0, _floor_rng.randf_range(-4, 5))
				var shard := PackedVector2Array([tip, tip + Vector2(-9, -4), tip + Vector2(-5, -8), tip + Vector2(3, -6)])
				draw_colored_polygon(shard, Color("#995947"))
				draw_line(shard[2], shard[3], Color("#dbab76"), 1.8, true)
		2:
			var stain := Color("#72303a9c") if biome_id != "hub" else Color("#57453a83")
			for j: int in 8:
				var size_px := Vector2(22, 10) / (1.0 + j * 0.38)
				var spot := Vector2(j * 4.0 - 14.0, _floor_rng.randf_range(-6, 5))
				draw_texture_rect(soft, Rect2(spot - size_px * 0.5, size_px), false, stain)
		3:
			draw_texture_rect(soft, Rect2(-31, -10, 62, 20), false, Color("#231a24b0"))
			for j: int in 5:
				var splinter := Vector2(j * 5 - 16, _floor_rng.randf_range(-4, 4))
				draw_line(splinter, splinter + Vector2(9, -2), Color("#3d302bbe"), 2, true)


func _magma_seam(p: Vector2, inward: Vector2) -> void:
	var line := PackedVector2Array([p - inward*19])
	for k: int in range(1, 6):
		line.append(p + inward*(k*14-19) + inward.orthogonal()*_floor_rng.randf_range(-8,8))
	draw_polyline(line, Color("#2c171a"), 6, true)
	draw_polyline(line, Color("#cc4614"), 2.4, true)
	draw_line(line[1], line[2], Color("#fa9a2e"), 1.4, true)
	draw_polyline(PackedVector2Array([line[3], line[3]+inward.orthogonal()*9, line[3]+inward.orthogonal()*20+inward*6]), Color("#92401f"), 1.4, true)


func _lava_inset(corner: Vector2, toward: Vector2) -> Vector2:
	# All banks touching this grid corner must use the same end of the overhang.
	var into_lava := Vector2.ZERO
	for step: Vector2i in ChamberBuilder.CARDINALS:
		var offset := Vector2(step) * StyxChamberData.HALF
		var cell := StyxChamberData.cell(corner + offset)
		if StyxChamberData.glyph(rows, cell.x, cell.y) == "~":
			into_lava += offset
	if into_lava.is_zero_approx():
		into_lava = toward
	return into_lava.normalized() * (16.0 + 5.0 * sin(corner.dot(Vector2(0.13, 0.17))))


func _basalt_shelf(a: Vector2, b: Vector2, out: Vector2, depth: float, drop: float, perimeter: bool = false) -> void:
	# Adjacent pieces share their broken outer edge so the shelf stays continuous.
	var first_inset := a.normalized() * 68.0 if perimeter else _lava_inset(a, out)
	var last_inset := b.normalized() * 68.0 if perimeter else _lava_inset(b, out)
	var first_toe := a + first_inset
	var toe := first_toe
	var last_toe := b + last_inset
	if not perimeter:
		a -= first_inset * 0.32
		b -= last_inset * 0.32
	var along := a.direction_to(b)
	var length_px := a.distance_to(b)
	var cliff := AssetRegistry.get_texture("sprites/prop_cliff_basalt.png")
	var distance := 0.0
	var face_drop := Vector2.DOWN * (drop if perimeter else 10.0 + first_inset.normalized().y * 7.0)
	while distance < length_px:
		var start := a + along * distance
		var stride := _floor_rng.randf_range(17, 33) + 0.28 * depth if perimeter else length_px * 0.25
		distance = minf(length_px, distance + stride)
		var end := a + along * distance
		var next_depth := depth * _floor_rng.randf_range(0.64, 1.23)
		var next_toe := end + out * next_depth
		if not perimeter:
			# Interpolate between the shared corner mitres before chipping the lip.
			# This keeps adjacent faces in order even around acute island tips.
			var t := distance / length_px
			next_toe = first_toe.lerp(last_toe, t)
			var chip := clampf(next_depth - (next_toe - end).dot(out), -8.0, 8.0)
			next_toe += out * chip * sin(PI * t)
		var down := Vector2.DOWN * drop
		if is_equal_approx(distance, length_px):
			next_toe = last_toe
			distance = length_px
			if not perimeter:
				down.y = 10.0 + last_inset.normalized().y * 7.0
		var mid := toe.lerp(next_toe, 0.48)
		var basalt := Color("#282229").lerp(Color("#41332f"), _floor_rng.randf())
		var ember := Color("#662a1c").lerp(Color("#98461f"), _floor_rng.randf())
		_wash(mid + down, Vector2(depth * 1.65 + 18, 16 + drop * 0.74), Color("#a4421f40"), along.angle())
		draw_polygon(PackedVector2Array([toe, next_toe, next_toe + down, toe + face_drop]),
				PackedColorArray([basalt.darkened(0.42), basalt.darkened(0.52), ember, ember.darkened(0.27)]))
		var cap := PackedVector2Array([start, end, next_toe, toe])
		draw_polygon(cap, PackedColorArray([basalt.lightened(0.10), basalt, basalt.darkened(0.18), basalt.darkened(0.37)]))
		# Sample the painted crown of the basalt prop across the top of each overhang.
		var u := _floor_rng.randf_range(0.32, 0.47)
		var grain := PackedVector2Array([Vector2(u, 0.17), Vector2(u + 0.16, 0.12),
				Vector2(u + 0.14, 0.42), Vector2(u - 0.02, 0.39)])
		draw_polygon(cap, PackedColorArray([Color(0.92, 0.82, 0.78, 0.76 if perimeter else 0.42)]), grain, cliff)
		var cleft := start.lerp(end, 0.72)
		draw_colored_polygon(PackedVector2Array([cleft, next_toe, mid]), Color(basalt.lightened(0.13), 0.54))
		if not perimeter:
			_amber_lip(toe, next_toe)
		if not perimeter and _floor_rng.randf() > 0.42:
			# Fractured lower edges pick up molten amber in short, uneven lengths.
			var ember_lip := (toe + face_drop).lerp(next_toe + down, 0.16)
			var hot_tip := (toe + face_drop).lerp(next_toe + down, _floor_rng.randf_range(0.42, 0.90))
			draw_line(ember_lip, hot_tip, Color("#b4662c"), 1.6, true)
		toe = next_toe
		face_drop = down


## Firelight catching one broken length of coast. The floor shader keeps the hot core alive.
func _amber_lip(a: Vector2, b: Vector2) -> void:
	var heat := 0.5 + 0.5 * sin(a.x * 0.047 + a.y * 0.083)
	_wash(a.lerp(b, 0.5), Vector2(a.distance_to(b) * 1.8, 28), Color("#ec6418", 0.08 + 0.14 * heat), a.angle_to_point(b))
	draw_line(a, b, Color("#b83a0e", 0.40 + 0.34 * heat), 4.0, true)
	draw_line(a, b, Color("#ff9c2e", 0.36 + 0.62 * heat * heat), 1.9, true)


## The outer shoreline of the island, jagged and lit from the river below.
func _coast_rim() -> void:
	var shore := ChamberBuilder.diamond(Vector2.ZERO, 11.0)
	const STEPS := 26
	for side: int in 4:
		var a := shore[side]
		var b := shore[(side + 1) % 4]
		var along := a.direction_to(b)
		var out := Vector2(along.y, -along.x)
		var previous := a
		for i: int in range(1, STEPS + 1):
			var jag := 0.0 if i == STEPS else 4.0 * sin(i * 2.7 + side * 1.3) + 3.0 * sin(i * 5.1)
			var next := a.lerp(b, float(i) / STEPS) + out * jag
			var inland := StyxChamberData.cell(previous.lerp(next, 0.5) - out * 20.0)
			if StyxChamberData.glyph(rows, inland.x, inland.y) != "~":
				_amber_lip(previous, next)
			previous = next


func _basalt_coast(near_bank: bool) -> void:
	var cliff := AssetRegistry.get_texture("sprites/prop_cliff_basalt.png")
	var ribs := AssetRegistry.get_texture("sprites/prop_asphodel_ribs.png")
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
				draw_texture_rect(cliff, Rect2(-extent * Vector2(0.5, 0.88), extent), false, Color("#85747c"))
				draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		_basalt_shelf(a, b, out, 65.0 if front else 85.0, 27.0 if front else 13.0, true)
		var distance := 0.0
		while distance < a.distance_to(b):
			var lip := a + along * distance
			var shoal := 0.5 + 0.5 * sin(distance * 0.017 + side * 1.8)
			var width := _floor_rng.randf_range(74, 168) + 52.0 * shoal
			var height_px := width * _floor_rng.randf_range(0.48, 0.80)
			var toe := lip + out * (_floor_rng.randf_range(30, 60) + 23.0 * shoal)
			toe.y += height_px * (0.91 if front else 0.20)
			_wash(toe + out * 10, Vector2(width * 1.36, height_px * 0.66), Color("#d04a1c7a"), along.angle())
			_wash(toe, Vector2(width * 0.90, 19), Color("#ff8a2ca8"), along.angle())
			var flip := -1.0 if _floor_rng.randf() < 0.5 else 1.0
			draw_set_transform(toe, _floor_rng.randf_range(-0.09, 0.09), Vector2(flip, 1))
			var tint := Color("#8e7f88").lerp(Color("#b49c92"), _floor_rng.randf())
			draw_texture_rect(cliff, Rect2(-width * 0.5, -height_px, width, height_px), false, tint)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
			distance += width * _floor_rng.randf_range(0.35, 0.51)
		if not front or side == 2:
			# The western shoulder leaves the entry lane and the lower HUD clear.
			var berth := 0.78 if front else (0.63 if side == 0 else 0.40)
			var anchor := a.lerp(b, berth) + out * (43.0 if front else 54.0)
			var extent := Vector2.ONE * (170.0 if front else (225.0 if side == 0 else 158.0))
			_wash(anchor, extent * Vector2(1.04, 0.33), Color("#9c4a2640"))
			draw_set_transform(anchor, -0.035 if front else 0.02, Vector2(-1 if side == 2 else 1, 1))
			draw_texture_rect(ribs, Rect2(-extent * Vector2(0.5, 0.97), extent), false)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _front_edge(a: Vector2, b: Vector2) -> void:
	var dy: Vector2 = Vector2(0, 108)
	if biome_id == "sanctum":
		_marble_parapet(a, b, dy)
		return
	var stone := Color("#536e67") if b.y > a.y else Color("#45595b")
	var dark := stone.darkened(0.85)
	var depth := dy * 0.60
	draw_polygon(PackedVector2Array([a, b, b+depth, a+depth]), PackedColorArray([stone, stone, dark, dark]))
	draw_polygon(PackedVector2Array([a+depth, b+depth, b+dy, a+dy]),
			PackedColorArray([dark, dark, Color("#080e12"), Color("#0c171a")]))
	var span := b - a
	var down := Vector2.DOWN
	for block: int in 3:
		var start := a + span * (block / 3.0)
		var end := start + span / 3.0
		var cut := posmod(roundi(a.x / StyxChamberData.HALF.x) + block + index, 4)
		var corner := start.lerp(end, 0.22 + 0.14 * cut)
		var notch := corner + down * (2.0 + cut * 2.6)
		var lip := PackedVector2Array([start, corner, notch, end - span * 0.025, end])
		var cap := lip.duplicate()
		cap.append(end + down * 12)
		cap.append(start + down * 12)
		draw_colored_polygon(cap, stone.darkened(0.32))
		draw_polyline(lip, stone.lightened(0.25), 2.2, true)
		draw_line(start + down * 13, end + down * 13, stone.darkened(0.51), 2.0, true)
		var seam := start + down * 16
		draw_line(seam, seam + down * (22 + cut * 4), stone.darkened(0.66), 2.2, true)


func _wall(x: int, y: int, p: Vector2) -> void:
	var pts: PackedVector2Array = ChamberBuilder.diamond(p)
	if y == 0:
		_wall_segment(pts[0], pts[1], x)
	if x == 0:
		_wall_segment(pts[3], pts[0], y)


func _wall_segment(a: Vector2, b: Vector2, n: int) -> void:
	var up: Vector2 = Vector2(0, -94)
	if biome_id == "sanctum":
		_marble_parapet(a + up, b + up, -up)
		return
	var edge: Vector2 = b-a
	var ashlar := Color("#624a50") if biome_id == "hub" else Color("#44575a")
	if biome_id != "hub" and posmod(n * 3 + index + (1 if edge.y < 0 else 0), 7) == 2:
		_broken_wall(a, b, ashlar)
		return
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
	if n % 3 == 1:
		_buttress(a, edge, ashlar)


## An engaged pier stands proud of the wall and breaks its straight crown.
func _buttress(a: Vector2, edge: Vector2, ashlar: Color) -> void:
	var left := a + edge * 0.36
	var right := a + edge * 0.64
	var proud := Vector2(0, 11)
	var rise := Vector2(0, -128)
	var trim := Color("#d5aa6e") if biome_id == "hub" else Color("#8fb89c")
	draw_polygon(PackedVector2Array([left + proud, right + proud, right + proud + rise, left + proud + rise]),
			PackedColorArray([ashlar.darkened(0.30), ashlar.darkened(0.44), ashlar.lightened(0.04), ashlar.lightened(0.16)]))
	for flute: float in [0.30, 0.52, 0.74]:
		var foot := left.lerp(right, flute) + proud
		draw_line(foot + Vector2(0, -13), foot + rise * 0.84, ashlar.darkened(0.52), 2.0, true)
		draw_line(foot + Vector2(2, -13), foot + rise * 0.84 + Vector2(2, 0), ashlar.lightened(0.16), 1.0, true)
	for course: Vector2 in [Vector2(0, 8), rise]:
		var slab := PackedVector2Array([left + proud + course + Vector2(-6, 0), right + proud + course + Vector2(6, 0),
				right + proud + course + Vector2(6, -10), left + proud + course + Vector2(-6, -10)])
		draw_colored_polygon(slab, ashlar.lightened(0.15))
		draw_line(slab[3], slab[2], trim, 1.8, true)


## A fallen length of wall: jagged courses and the rubble it shed.
func _broken_wall(a: Vector2, b: Vector2, ashlar: Color) -> void:
	var edge := b - a
	var crown := PackedVector2Array()
	var heights: Array[float] = [92.0, 78.0, 80.0, 47.0, 52.0, 33.0, 60.0, 66.0, 90.0]
	for i: int in heights.size():
		crown.append(a + edge * (i / 8.0) + Vector2(0, -heights[i] - _floor_rng.randf_range(0, 6)))
	var body := PackedVector2Array([a, b])
	for i: int in range(crown.size() - 1, -1, -1):
		body.append(crown[i])
	draw_colored_polygon(body, ashlar.darkened(0.08))
	draw_polyline(crown, ashlar.lightened(0.30), 2.4, true)
	for course: int in 3:
		var lift := Vector2(0, -8.0 - course * 13.0)
		draw_line(a + lift, b + lift, Color("#11101bc8"), 2.2, true)
	for i: int in 9:
		var at := a + edge * _floor_rng.randf_range(0.12, 0.88) + Vector2(_floor_rng.randf_range(-6, 6), _floor_rng.randf_range(2, 17))
		_rubble(at, _floor_rng.randf_range(5, 14), ashlar)


func _rubble(at: Vector2, size_px: float, stone: Color) -> void:
	_wash(at + Vector2(0, 2), Vector2(size_px * 3.0, size_px * 1.3), Color("#05060c9a"))
	var chunk := PackedVector2Array([at + Vector2(-size_px, 0), at + Vector2(-size_px * 0.5, -size_px * 0.8),
			at + Vector2(size_px * 0.4, -size_px * 0.9), at + Vector2(size_px, -size_px * 0.2),
			at + Vector2(size_px * 0.3, size_px * 0.35)])
	draw_colored_polygon(chunk, stone.darkened(0.28))
	draw_colored_polygon(PackedVector2Array([chunk[0], chunk[1], chunk[2], chunk[3], at + Vector2(0, -size_px * 0.3)]), stone.lightened(0.10))
	draw_line(chunk[1], chunk[2], stone.lightened(0.34), 1.3, true)


## Deepens the join between the paving and the two standing walls, with grit caught in it.
func _wall_contact() -> void:
	var corners := ChamberBuilder.diamond(Vector2.ZERO, 11.0)
	var ink := Color("#05080f")
	for side: PackedVector2Array in [PackedVector2Array([corners[0], corners[1]]), PackedVector2Array([corners[3], corners[0]])]:
		var a := side[0]
		var b := side[1]
		for band: Vector2 in [Vector2(44, 0.50), Vector2(13, 0.72)]:
			var reach := Vector2.DOWN * band.x
			draw_polygon(PackedVector2Array([a, b, b + reach, a + reach]), PackedColorArray([
					Color(ink, band.y), Color(ink, band.y), Color(ink, 0.0), Color(ink, 0.0)]))
		for i: int in 38:
			var at := a.lerp(b, _floor_rng.randf()) + Vector2(_floor_rng.randf_range(-5, 5), _floor_rng.randf_range(4, 15))
			_rubble(at, _floor_rng.randf_range(2.0, 5.5), Color("#4c5658"))


## Stepped ledges, snapped column drums and rubble break the straight front edges.
func _sculpted_ledges() -> void:
	var corners := ChamberBuilder.diamond(Vector2.ZERO, 11.0)
	var stone := Color("#44595a")
	if biome_id == "hub":
		stone = Color("#5c4650")
	elif biome_id == "sanctum":
		stone = Color("#80988a")
	for side: int in [1, 2]:
		var a := corners[side]
		var b := corners[side + 1]
		var out := Vector2(82, 43) * 0.36 if side == 1 else Vector2(-82, 43) * 0.36
		for slot: int in 11:
			var pattern := posmod(slot * 5 + side * 3 + index, 7)
			if pattern > 2:
				continue
			var start := a.lerp(b, (slot + 0.06) / 11.0)
			var end := a.lerp(b, (slot + 0.94 + 0.5 * float(pattern == 0 and slot < 10)) / 11.0)
			var sink := Vector2(0, 24.0 + pattern * 17.0)
			var lip := PackedVector2Array([start + sink, end + sink, end + sink + out, start + sink + out])
			var drop := Vector2(0, 62.0)
			draw_polygon(PackedVector2Array([lip[3], lip[2], lip[2] + drop, lip[3] + drop]),
					PackedColorArray([stone.darkened(0.34), stone.darkened(0.44), Color(stone.darkened(0.9), 0.0), Color(stone.darkened(0.9), 0.0)]))
			draw_polygon(lip, PackedColorArray([stone.darkened(0.46), stone.darkened(0.46), stone.darkened(0.04), stone.lightened(0.03)]))
			draw_line(lip[3], lip[2], stone.lightened(0.32), 2.2, true)
			draw_line(lip[3] + Vector2(0, 9), lip[2] + Vector2(0, 9), stone.darkened(0.66), 2.0, true)
			var seat := lip[0].lerp(lip[2], 0.56)
			if pattern == 1 and biome_id != "hub":
				_broken_column(seat, _floor_rng.randf_range(22, 56), stone)
			else:
				for i: int in 4:
					_rubble(seat + Vector2(_floor_rng.randf_range(-26, 26), _floor_rng.randf_range(-6, 7)),
							_floor_rng.randf_range(4, 11), stone)
	for corner: int in [1, 3]:
		_broken_column(corners[corner] + Vector2(34 if corner == 1 else -34, 20), 68.0, stone)


func _broken_column(foot: Vector2, height_px: float, stone: Color) -> void:
	var radius := 19.0
	_wash(foot + Vector2(0, 3), Vector2(78, 32), Color("#05060cc8"))
	var plinth := ChamberBuilder.diamond(foot, 0.34)
	draw_colored_polygon(plinth, stone.lightened(0.06))
	var top := foot + Vector2(0, -height_px)
	var shaft := PackedVector2Array([foot + Vector2(-radius, 0), foot + Vector2(-radius * 0.6, 7), foot + Vector2(radius * 0.6, 7),
			foot + Vector2(radius, 0), top + Vector2(radius, -3), top + Vector2(radius * 0.3, 5), top + Vector2(-radius * 0.2, -8),
			top + Vector2(-radius, 2)])
	draw_polygon(shaft, PackedColorArray([stone.lightened(0.12), stone.lightened(0.20), stone.darkened(0.24), stone.darkened(0.42),
			stone.darkened(0.30), stone.darkened(0.05), stone.lightened(0.16), stone.lightened(0.10)]))
	for flute: float in [-0.55, -0.12, 0.32, 0.70]:
		draw_line(foot + Vector2(radius * flute, 4), top + Vector2(radius * flute, 6), stone.darkened(0.52), 1.8, true)
	draw_polyline(PackedVector2Array([shaft[7], shaft[6], shaft[5], shaft[4]]), stone.lightened(0.42), 2.0, true)
	_rubble(foot + Vector2(24, 8), 7.0, stone)


## Soft ambient occlusion pressed into the paving under everything that stands on it.
func _contact_occlusion() -> void:
	var sunlit := biome_id == "sanctum"
	for mark: Vector3 in footprints:
		var at := Vector2(mark.x, mark.y)
		_wash(at, Vector2(mark.z * 2.7, mark.z * 1.40), Color("#010a10b0") if sunlit else Color("#04050b94"))
		_wash(at + Vector2(0, 1), Vector2(mark.z * 1.60, mark.z * 0.78), Color("#010609dc") if sunlit else Color("#030309c0"))


## The sun stands to the upper right, so that parapet throws a hard cool shadow over the paving.
func _parapet_shadow() -> void:
	var corners := ChamberBuilder.diamond(Vector2.ZERO, 11.0)
	var a := corners[0]
	var b := corners[0].lerp(corners[1], 0.92)
	var cast := Vector2(-124, 62)
	var ink := Color("#02161e")
	draw_polygon(PackedVector2Array([a, b, b + cast, a + cast]),
			PackedColorArray([Color(ink, 0.74), Color(ink, 0.74), Color(ink, 0.34), Color(ink, 0.34)]))
	draw_polygon(PackedVector2Array([a + cast, b + cast, b + cast * 1.34, a + cast * 1.34]),
			PackedColorArray([Color(ink, 0.34), Color(ink, 0.34), Color(ink, 0.0), Color(ink, 0.0)]))


## What the last escapees left behind: bones along the walls, votive wax, fallen laurel.
func _story_remains() -> void:
	var sites: Array[Vector2] = [Vector2(1.3, 0.1), Vector2(8.6, 0.15), Vector2(0.1, 7.7), Vector2(0.15, 1.6), Vector2(9.8, 8.4)]
	for i: int in sites.size():
		var cell := Vector2i(roundi(sites[i].x), roundi(sites[i].y))
		if StyxChamberData.glyph(rows, cell.x, cell.y) != "." or (i + index) % 3 == 0:
			continue
		var at := StyxChamberData.project(sites[i].x, sites[i].y)
		if biome_id == "hub" or biome_id == "fury":
			# Votive candle stubs in their own pooled wax.
			_wash(at, Vector2(74, 32), Color("#ffb35a46"))
			for k: int in 4:
				var base := at + Vector2(k * 10 - 15, (k % 2) * 7 - 2)
				var tall := 7.0 + posmod(k * 5 + i, 9)
				draw_set_transform(base, 0, Vector2(1, 0.45))
				draw_circle(Vector2.ZERO, 7, Color("#d8c49a90"))
				draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
				draw_line(base, base + Vector2(0, -tall), Color("#cdb98f"), 4.0, true)
				_wash(base + Vector2(0, -tall - 3), Vector2(11, 15), Color("#ffd27af0"))
		elif biome_id == "sanctum":
			for k: int in 9:
				_petal(at + Vector2(_floor_rng.randf_range(-30, 30), _floor_rng.randf_range(-11, 11)),
						Color("#c9a44e") if k % 3 == 0 else Color("#4e8466"), _floor_rng.randf_range(0.9, 1.4))
		else:
			var bone := Color("#b9ad92") if not volcanic else Color("#a08670")
			_wash(at + Vector2(0, 2), Vector2(66, 28), Color("#05060c8c"))
			for k: int in 3:
				var from := at + Vector2(_floor_rng.randf_range(-24, 10), _floor_rng.randf_range(-7, 8))
				var to := from + Vector2(_floor_rng.randf_range(11, 22), _floor_rng.randf_range(-8, 8))
				draw_line(from, to, bone.darkened(0.22), 3.0, true)
				draw_circle(from, 2.6, bone)
				draw_circle(to, 2.4, bone.darkened(0.1))
			var skull := at + Vector2(14 if i % 2 == 0 else -16, -5)
			draw_circle(skull, 8.0, bone)
			draw_colored_polygon(PackedVector2Array([skull + Vector2(-5, 3), skull + Vector2(6, 3), skull + Vector2(3, 11), skull + Vector2(-3, 11)]), bone.darkened(0.12))
			for eye: float in [-3.0, 3.2]:
				draw_circle(skull + Vector2(eye, 1), 2.3, Color("#1b1620"))


func _marble_parapet(a: Vector2, b: Vector2, drop: Vector2) -> void:
	var edge := b - a
	var sage := Color("#5c766e")
	var cream := Color("#94957c")
	var gold := Color("#d8a244")
	var cool := Color("#2a4a4c")
	draw_polygon(PackedVector2Array([a,b,b+drop,a+drop]), PackedColorArray([cream,sage,cool,sage]))
	var cap := Vector2(-signf(edge.y)*6, -6)
	draw_colored_polygon(PackedVector2Array([a,b,b+cap,a+cap]), cream.lightened(0.23))
	draw_line(a, b, gold, 3, true)
	for inset: float in [0.11, 0.19, 0.78, 0.84]:
		draw_line(a+drop*inset, b+drop*inset, cool if inset < 0.8 else cream, 1.8, true)
	for pilaster: float in [0.16, 0.78]:
		var crown := a + edge*pilaster + drop*0.21
		draw_colored_polygon(PackedVector2Array([crown, crown+edge*0.12, crown+edge*0.12+drop*0.55, crown+drop*0.55]), cream)
		draw_line(crown+edge*0.07, crown+edge*0.07+drop*0.54, cool, 1.5, true)
	var vine := a + edge * _floor_rng.randf_range(0.20, 0.79)
	for j: int in _floor_rng.randi_range(3, 7):
		var stem := vine + Vector2(2.4 * sin(j*1.6+a.x), 5.4)
		var hand := -1 if j % 2 else 1
		var leaf_tip := stem + Vector2(hand * 8, 3)
		draw_line(vine, stem, Color("#55785e"), 1.6, true)
		draw_colored_polygon(PackedVector2Array([stem, stem+Vector2(hand*5,-1),
				leaf_tip, stem+Vector2(hand*2,4)]), Color("#47866d") if hand < 0 else Color("#72996e"))
		vine = stem
	_petal(a + edge * 0.46 + cap * 0.43, Color("#d7979c"), 0.85)


func _chasm(x: int, y: int, p: Vector2) -> void:
	var pts := ChamberBuilder.diamond(p)
	var neighbors: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var jade := Color("#6de9ac")
	var rock := Color("#687977")
	var styx := biome_id in ["tartarus", "fury"]
	if styx:
		jade = Color("#35e39a")
		rock = Color("#46535c")
	elif biome_id == "sanctum":
		jade = Color("#6cc8ae")
		rock = Color("#8a9a8a")
	for i: int in 4:
		var n := neighbors[i]
		if StyxChamberData.glyph(rows, x + n.x, y + n.y) in ["~", " "]:
			continue
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		var span := b - a
		var middle := (a + b) * 0.5
		var inward := middle.direction_to(p)
		var deep_wall := i == 0 or i == 3
		if volcanic:
			var ledge := _floor_rng.randf_range(19.0, 31.0) if deep_wall else _floor_rng.randf_range(13.0, 22.0)
			_wash(middle, Vector2(107, 40), Color("#b8481e4c"), span.angle())
			var bank_normal := span.orthogonal().normalized()
			if bank_normal.dot(inward) < 0:
				bank_normal = -bank_normal
			_basalt_shelf(a, b, bank_normal, ledge, 17.0 if deep_wall else 5.0)
			continue
		var inner := Vector2(0, 58 if styx else 42) if deep_wall else inward * 8.0
		var drift := sin(x * 2.71 + y * 1.45 + i * 0.73)
		var foot := middle + inner + span * drift * 0.16
		var breach := deep_wall and biome_id == "tartarus" and StyxChamberData.glyph(rows, x, y-1) != "~" and StyxChamberData.glyph(rows, x-1, y) != "~"
		if deep_wall:
			# Stagger individual bevelled blocks. The lowest course faces the lit water.
			for row: int in 4:
				var upper := inner * (row / 4.0)
				var lower := upper + inner * 0.25
				for block: int in 4:
					var t0 := clampf((block - (row % 2)*0.46) / 3.0, 0.0, 1.0)
					var t1 := clampf((block + 1.0 - (row % 2)*0.46) / 3.0, 0.0, 1.0)
					if breach:
						# Two courses have fallen away at this corner. Expose the next tread.
						var missing := maxf(0.0, 0.32 - 0.15 * row)
						if i == 0:
							t0 = maxf(t0, missing)
						else:
							t1 = minf(t1, 1.0 - missing)
					if t1 <= t0:
						continue
					var start := a + span * t0
					var end := a + span * t1
					var face := rock.darkened(0.14 + 0.10 * sin(x+row*2.7+block*4.1))
					# Styx walls fall into shadow, then catch the emerald rising off the water.
					face = face.darkened(0.30 - 0.12 * row).lerp(jade, 0.05 * row * row) if styx else face.lerp(jade, row*0.12)
					var stone := PackedVector2Array([start+upper,end+upper,end+lower,start+lower])
					draw_polygon(stone, PackedColorArray([face, face.darkened(0.09), face.darkened(0.31), face.darkened(0.22)]))
					draw_line(stone[0], stone[1], face.lightened(0.20), 1.4, true)
					draw_line(stone[1], stone[2], face.darkened(0.42), 1.6, true)
					if breach and row in [1, 2] and ((i == 0 and block == 0) or (i == 3 and t1 > 0.8)):
						var tread := Vector2.UP * 4
						draw_colored_polygon(PackedVector2Array([stone[0], stone[1], stone[1]+tread, stone[0]+tread]), face.lightened(0.22))
			# Map both soft dabs along the actual wall plane. Neither dab can spill across the coping.
			var uv := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
			var bounce := 1.0 if biome_id == "tartarus" and hero_cells.has(Vector2i(x, y)) else (0.62 if styx else 0.10)
			for core: int in 2:
				var across := span * (0.36 if core == 0 else 0.17) * (0.74 + 0.26 * bounce)
				var rise := inner * (0.29 if core == 0 else 0.105)
				var center := foot - inner * 0.30
				var patch := PackedVector2Array([center-across-rise, center+across-rise, center+across+rise, center-across+rise])
				var glow := Color("#4ed69c") if core == 0 else Color("#86efb6")
				glow.a = bounce * (0.60 if core == 0 else 0.62)
				draw_polygon(patch, PackedColorArray([glow]), uv, FxMaterials.soft_dot_texture())
		# Two opposing corners slip inward. Split capstones still describe the floor boundary.
		for block: int in 4:
			if breach and ((i == 0 and block == 0) or (i == 3 and block == 3)):
				continue
			var broken := (i % 2 == 0 and block == 0) or (i % 2 == 1 and block == 3)
			var slip := inward * (3.4 if broken else 0.0)
			var start := a + span * (block * 0.25 + 0.005) + slip
			var end := a + span * ((block + 1) * 0.25 - 0.005) + slip
			var bevel := inward * (8.0 if broken else 5.2)
			var cap := PackedVector2Array([start, end, end+bevel, start+bevel*1.14])
			draw_colored_polygon(cap, rock.lightened(0.18 if broken else 0.08))
			draw_line(cap[3], cap[2], rock.darkened(0.23), 2.1, true)
			if broken:
				var chip := start.lerp(end, 0.62)
				draw_colored_polygon(PackedVector2Array([chip, chip+span*0.042, chip+bevel*0.85]), rock.darkened(0.31))


func _mosaic(p: Vector2, r: float) -> void:
	var sanctum := biome_id == "sanctum"
	# Incise the motif into the existing flags. The pavement remains visible
	# between feathers and through the worn high spots of the carving.
	var ground := Color("#466a66") if sanctum else Color("#564874")
	var ink := Color(ground.darkened(0.42), 0.56)
	var relief := Color(ground.lightened(0.14 if sanctum else 0.32), 0.34 if sanctum else 0.48)
	draw_set_transform(p, -0.02, Vector2(1, 0.60))
	for i: int in 32:
		if i % 7 in [0, 3]:
			continue
		var d := Vector2.from_angle(TAU * i / 32.0)
		var next := d.rotated(0.12)
		var tessera := PackedVector2Array([d*r*0.84, next*r*0.84, next*r*0.91, d*r*0.91])
		draw_colored_polygon(tessera, Color(ground, 0.18))
		draw_line(tessera[0], tessera[3], ink, 1.4, true)
	for side: int in [-1, 1]:
		var points: PackedVector2Array = PackedVector2Array([Vector2(0, 0.16), Vector2(0.22, -0.15), Vector2(0.96, -0.57), Vector2(0.76, -0.18), Vector2(0.58, -0.15), Vector2(0.75, -0.09), Vector2(0.49, 0.14), Vector2(0.28, 0.12), Vector2(0.46, 0.22), Vector2(0.2, 0.38), Vector2(0.03, 0.27)])
		for i: int in points.size():
			points[i] *= Vector2(side*r, r)
		var enamel := PackedColorArray()
		for vertex: Vector2 in points:
			var light := clampf(0.52 - vertex.y/r*0.52 + vertex.x/r*0.18, 0.0, 1.0)
			enamel.append(Color(ground, 0.31).lerp(relief, light))
		draw_polygon(points, enamel)
		points.append(points[0])
		draw_polyline(points, ink, 2, true)
		for i: int in 7:
			var u: float = float(i)/7.0
			var start: Vector2 = Vector2(side*(0.09+0.46*u), 0.14-0.37*u)*r
			var tip: Vector2 = start + Vector2(side*(0.14+0.23*u), -0.2-0.11*u)*r
			var feather: PackedVector2Array = PackedVector2Array([start, tip, start+Vector2(side*0.085, -0.015)*r])
			draw_colored_polygon(feather, Color(ground, 0.38))
			draw_line(start, tip, relief, 1.5, true)
			for j: int in range(1, 5):
				var joint := start.lerp(tip, j*0.18)
				draw_line(joint, joint+Vector2(side*r*0.028, r*0.015), Color(ink,0.51), 1.4, true)
	if not sanctum:
		# A worn obsidian roundel. The centre stays dark so Nyxara's live sigil owns it.
		draw_circle(Vector2.ZERO, r * 0.20, Color("#120c1e5c"), true, -1.0, true)
		draw_arc(Vector2.ZERO, r * 0.20, 0.0, TAU, 40, ink, 2.0, true)
		draw_arc(Vector2.ZERO, r * 0.13, 0.0, TAU, 32, Color(ground.lightened(0.10), 0.30), 1.4, true)
	# Carry slab joints across the carved wings and the central boss of the seal.
	var axis := Vector2(1.0, -0.84).normalized()
	var normal := axis.orthogonal()
	var joint_ink := 1.0 if sanctum else 0.6
	for row: int in range(-3, 4):
		var offset := normal * (row * r * 0.29 + 7.0)
		var half_chord := sqrt(r * r - offset.length_squared())
		var start := offset - axis * half_chord
		var end := offset + axis * half_chord
		draw_line(start, end, Color(ink, 0.53 * joint_ink), 1.8, true)
		draw_line(start + normal * 1.6, end + normal * 1.6, Color(relief, 0.31 * joint_ink), 1.2, true)
		for j: int in 3:
			var joint := start.lerp(end, (j + (0.26 if row % 2 == 0 else 0.64)) / 3.0)
			var lip := joint + normal * r * 0.29
			if lip.length() < r:
				draw_line(joint, lip, Color(ink, 0.49 * joint_ink), 1.6, true)
	for hand: int in [-1, 1]:
		var split := PackedVector2Array([Vector2(0.79, -0.40), Vector2(0.68, -0.33), Vector2(0.67, -0.24), Vector2(0.52, -0.13), Vector2(0.50, -0.06), Vector2(0.40, 0.01)])
		for j: int in split.size():
			split[j] *= Vector2(hand * r, r)
		draw_polyline(split, Color(ink, 0.65), 2.0, true)
		draw_line(split[3], split[3] + Vector2(hand * 8, 14), Color(ink, 0.46), 1.4, true)
	if ceremonial:
		for i: int in 88:
			var at := Vector2.from_angle(_floor_rng.randf()*TAU) * sqrt(_floor_rng.randf()) * r*0.98
			var edge := Vector2(_floor_rng.randf_range(3,14), _floor_rng.randf_range(-6,-1))
			draw_line(at, at+edge, Color(ink, 0.21 * joint_ink), 1.4, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
