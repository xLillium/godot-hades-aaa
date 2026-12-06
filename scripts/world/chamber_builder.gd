class_name ChamberBuilder
extends Node2D

const OPAQUE_FLOOR := preload("res://scripts/world/opaque_floor.gdshader")
const RELIEF_NORMAL := preload("res://shaders/relief_normal.gdshader")
const STYX_MIST := preload("res://shaders/styx_mist.gdshader")
const GOD_RAYS := preload("res://shaders/god_rays.gdshader")
const PAINT_SIZE := Vector2i(2048, 1280)
const RELIEF_SIZE := Vector2i(1024, 640)
## Dynamic lights only reach the stone and set dressing, so actors and telegraphs keep their values.
const LIT_MASK := 2
const MIN_FIXED_LIGHTS := 4
const MAX_FIXED_LIGHTS := 5
const COMBAT_LIGHTS := 3
const PULSE_LIFE := 0.24
## Screen reach of a column around its footing. A plate inside it would sprout from the cap.
const PILLAR_VEIL_HALF_WIDTH := 85.0
const PILLAR_VEIL_RISE := 230.0
const PILLAR_VEIL_DROP := 30.0
# Include the backdrop beyond the camera's maximum follow offset and shake.
const BAKE_WORLD_SCALE := 1.24
## Elysian sun: the light shafts and the warm pools beneath them share these chamber-space lanes.
const SUN_SLANT := 0.62
const SUN_CENTER := Vector3(-420.0, 30.0, 450.0)
const SUN_WIDTH := Vector3(125.0, 170.0, 100.0)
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
var _linear_canvas := true
var _hero_cells: Array[Vector2i] = []
var _hero_center := Vector2.ZERO
## Ground contacts occluded in the bake: x, y, radius.
var _footprints := PackedVector3Array()
var _depth: StyxDepth
var _floor_surfaces := 0
var _fixed_lights := 0
var _combat_lights: Array[PointLight2D] = []
var _pulse_age := PackedFloat32Array()
var _pulse_peak := PackedFloat32Array()
var _floor_paint: ShaderMaterial
var _pit_centers := PackedVector2Array()
var _bounce_at := Vector2.ZERO
var _bounce_level := 0.24
var _pending_bake := Callable()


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
					_footprints.append(Vector3(point.x, point.y + 8.0, 72.0))
					if pillar.bronze != null:
						var stand := point + StyxPillar.BRAZIER_FOOT
						_footprints.append(Vector3(stand.x, stand.y, 24.0))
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
						urn.light_mask = LIT_MASK
						actors.add_child(urn)
						_footprints.append(Vector3(urn.position.x, urn.position.y, (40.0 if urn.sanctum else 33.0) * urn.scale.x))
				"^", ">":
					var trap: TrapHazard = TrapHazard.new()
					trap.kind = "dart" if symbol == ">" else "spikes"
					trap.direction = trap_headings[Vector2i(x, y)]
					trap.ceremonial = StyxChamberData.is_sanctum(index)
					trap.elysian = biome_id == "sanctum"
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
					entry.light_mask = LIT_MASK
					actors.add_child(entry)
					if symbol != "O":
						_footprints.append(Vector3(point.x, point.y + 4.0, 92.0))
	_floor_boundary = diamond(Vector2.ZERO, 11)
	for i: int in 4:
		var a: Vector2 = _floor_boundary[i]
		var b: Vector2 = _floor_boundary[(i+1)%4]
		var outward: Vector2 = (b-a).orthogonal().normalized()*85
		_solid(PackedVector2Array([a, b, b+outward, a+outward]), 1)
	_linear_canvas = get_viewport().use_hdr_2d
	_find_hero_pit()
	_add_depth()
	_light_chamber()
	_add_atmosphere_layers()
	_add_combat_lights()
	_bake_chamber()
	# Only the fury sanctum has to track its boss every frame; combat pulses wake the rest.
	set_process(biome_id == "fury")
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
	# Open interior flags first. Pillar-dense rooms may then use a flag beside an obstacle,
	# but never one hidden by a column.
	for open_only: bool in [true, false]:
		var margin := 2 if open_only else 1
		var best := Vector2i(-1, -1)
		var nearest := INF
		for y: int in range(margin, 11 - margin):
			for x: int in range(margin, 11 - margin):
				var cell := Vector2i(x, y)
				var point := StyxChamberData.project(x, y)
				var distance := point.distance_squared_to(authored_point)
				if distance >= nearest or (cell != origin and StyxChamberData.glyph(rows, x, y) != "."):
					continue
				if _behind_pillar(point):
					continue
				# The fallback still never rings the arrival flag with plates.
				var blockers: Array[String] = ["@"]
				if open_only:
					blockers = ["~", "#", " "]
				var clear := true
				for step: Vector2i in CARDINALS:
					if StyxChamberData.glyph(rows, x + step.x, y + step.y) in blockers:
						clear = false
						break
				if clear:
					best = cell
					nearest = distance
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


func _behind_pillar(point: Vector2) -> bool:
	for y: int in 11:
		for x: int in 11:
			if StyxChamberData.glyph(rows, x, y) != "#":
				continue
			var offset := point - StyxChamberData.project(x, y)
			if absf(offset.x) <= PILLAR_VEIL_HALF_WIDTH and offset.y >= -PILLAR_VEIL_RISE and offset.y <= PILLAR_VEIL_DROP:
				return true
	return false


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


func _exit_tree() -> void:
	# The director detaches a chamber before freeing it, so nothing outside may still call into it.
	if is_instance_valid(dialogue_overlay) and dialogue_overlay.visibility_changed.is_connected(_refresh_dialogue_props):
		dialogue_overlay.visibility_changed.disconnect(_refresh_dialogue_props)
	if _pending_bake.is_valid() and RenderingServer.frame_post_draw.is_connected(_pending_bake):
		RenderingServer.frame_post_draw.disconnect(_pending_bake)


func _bind_dialogue() -> void:
	if not is_inside_tree():
		return
	dialogue_overlay = get_node_or_null("../../UiRoot/DialogueOverlay") as Control
	if dialogue_overlay != null:
		dialogue_overlay.visibility_changed.connect(_refresh_dialogue_props)
		_refresh_dialogue_props()


func _refresh_dialogue_props() -> void:
	if not is_inside_tree():
		return
	for actor: Node in actors.get_children():
		if actor is ChamberInteractable:
			actor.queue_redraw()
		elif actor is StyxPillar and biome_id == "hub":
			actor.refresh_cover(0.0)


## The largest water or lava opening near the middle of the room becomes its landmark.
func _find_hero_pit() -> void:
	var seen: Dictionary[Vector2i, bool] = {}
	var best_score := -INF
	for y: int in 11:
		for x: int in 11:
			var start := Vector2i(x, y)
			if seen.has(start) or StyxChamberData.glyph(rows, x, y) != "~":
				continue
			var group: Array[Vector2i] = [start]
			seen[start] = true
			var centre := Vector2.ZERO
			var cursor := 0
			while cursor < group.size():
				var cell := group[cursor]
				cursor += 1
				centre += StyxChamberData.project(cell.x, cell.y)
				for step: Vector2i in CARDINALS:
					var next := cell + step
					if not seen.has(next) and StyxChamberData.glyph(rows, next.x, next.y) == "~":
						seen[next] = true
						group.append(next)
			centre /= float(group.size())
			_pit_centers.append(centre)
			var score := group.size() - centre.length() * 0.006
			if score > best_score:
				best_score = score
				_hero_cells = group
				_hero_center = centre


func _add_depth() -> void:
	_depth = StyxDepth.new()
	_depth.name = "StyxDepth"
	_depth.volcanic = biome_id == "asphodel"
	_depth.biome = biome_id
	_depth.room_index = index
	_depth.linear_canvas = _linear_canvas
	if biome_id in ["tartarus", "fury"] and not _hero_cells.is_empty():
		_depth.hero_pit = _hero_center
		_depth.hero_strength = 1.0
	add_child(_depth)


## Fixed lights: room landmarks first, then braziers spread as widely as possible.
func _light_chamber() -> void:
	var fire := Color("#ff9a48")
	match biome_id:
		"asphodel": fire = Color("#f27e34")
		"hub": fire = Color("#ffab4c")
		"sanctum": fire = Color("#ffc76a")
		"fury": fire = Color("#ff9366")
	match biome_id:
		"tartarus":
			if not _hero_cells.is_empty():
				_add_light(self, _hero_center, Color("#27e89c"), 0.46, 380.0, 56.0)
		"hub":
			_add_light(self, StyxChamberData.project(1.5, 4.2), Color("#b79cff"), 0.95, 300.0, 64.0)
		"asphodel":
			# Amber rim light climbing from the lava on both shoulders of the island.
			_add_light(self, StyxChamberData.project(0.2, 9.0), Color("#d9602a"), 0.68, 520.0, 42.0)
			_add_light(self, StyxChamberData.project(9.4, 0.6), Color("#dc7432"), 0.62, 500.0, 42.0)
		"sanctum":
			# Pale sky-sage fill on the near side, ivory sunlight under the shafts.
			_add_light(self, StyxChamberData.project(4.0, 7.0), Color("#7cc2c6"), 0.22, 420.0, 90.0)
			_add_light(self, StyxChamberData.project(7.0, 2.6), Color("#ffefc8"), 0.34, 460.0, 90.0)
		"fury":
			_add_light(self, StyxChamberData.project(5.0, 5.0), Color("#7e66a8"), 0.22, 310.0, 90.0)

	var painted_flames := biome_id in ["asphodel", "hub"]
	var candidates: Array[StyxPillar] = []
	for pillar: StyxPillar in pillars:
		if painted_flames or pillar.brazier:
			candidates.append(pillar)
	var chosen: Array[StyxPillar] = []
	var taken := PackedVector2Array()
	while not candidates.is_empty() and _fixed_lights + chosen.size() < MAX_FIXED_LIGHTS:
		var pick := 0
		var widest := -INF
		for i: int in candidates.size():
			# The first brazier is the one nearest the fight; later ones spread out.
			var room := -candidates[i].position.length() if taken.is_empty() else INF
			for other: Vector2 in taken:
				room = minf(room, candidates[i].position.distance_to(other))
			if room > widest:
				widest = room
				pick = i
		chosen.append(candidates[pick])
		taken.append(candidates[pick].position)
		candidates.remove_at(pick)

	for pillar: StyxPillar in pillars:
		var lit := chosen.has(pillar)
		var bowl := pillar.flame_anchor()
		if bowl == Vector2.INF:
			if lit:
				_add_light(pillar, Vector2(0, 20), fire, 0.86 if biome_id == "asphodel" else 0.9, 290.0, 58.0)
			continue
		var flame_px := pillar.flame_extent()
		var floor_offset := Vector2(bowl.x, 26.0) - bowl
		if lit:
			pillar.flame = _add_light(pillar, bowl, fire, 1.05 if biome_id == "hub" else 0.85, 300.0, 62.0, flame_px, floor_offset)
		else:
			pillar.flame = _add_flame(pillar, bowl, flame_px)

	# Sparse layouts get soft fill lamps so every room can still rake its stone.
	var fills: Array[Vector2] = [Vector2(2.5, 2.5), Vector2(7.5, 7.0), Vector2(2.5, 7.5), Vector2(7.5, 2.5)]
	for at: Vector2 in fills:
		if _fixed_lights >= MIN_FIXED_LIGHTS:
			break
		_add_light(self, StyxChamberData.project(at.x, at.y), fire, 0.45, 320.0, 80.0)


func _add_light(host: Node, at: Vector2, color: Color, energy: float, radius: float, height: float,
		flame_px: Vector2 = Vector2.ZERO, light_offset: Vector2 = Vector2.ZERO) -> BrazierFlame:
	var lamp := BrazierFlame.new()
	lamp.position = at
	lamp.enable_flame = flame_px != Vector2.ZERO
	if lamp.enable_flame:
		lamp.flame_size = flame_px
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.light_radius = radius
	lamp.light_height = height
	lamp.light_offset = light_offset
	lamp.light_cull_mask = LIT_MASK
	_fixed_lights += 1
	lamp.seed_value = 1.0 + _fixed_lights * 7.31 + index
	host.add_child(lamp)
	return lamp


func _add_flame(host: Node, at: Vector2, flame_px: Vector2) -> BrazierFlame:
	var flame := BrazierFlame.new()
	flame.position = at
	flame.flame_size = flame_px
	flame.enable_light = false
	flame.seed_value = 3.0 + fposmod(at.x + host.get_index() * 11.3, 47.0)
	host.add_child(flame)
	return flame


func _add_atmosphere_layers() -> void:
	if not _hero_cells.is_empty():
		if biome_id in ["tartarus", "fury"]:
			# Deep jade vapour: it grounds the room without ever whiting out above the hero.
			_add_mist(_hero_center, Vector2(410, 360), Color("#18bd82"), Color("#6ce6ae"), 0.32, 3.0)
			_add_mist(_hero_center + Vector2(46, 20), Vector2(250, 250), Color("#3ccf96"), Color("#8cf0c0"), 0.16, 17.0)
			# Fainter vapour rises from up to three of the other openings.
			var wisps := 0
			for mouth: Vector2 in _pit_centers:
				if wisps == 3 or mouth.is_equal_approx(_hero_center):
					continue
				_add_mist(mouth, Vector2(240, 210), Color("#17b57e"), Color("#86f5c4"), 0.20, 23.0 + wisps * 9.0)
				wisps += 1
		elif biome_id == "asphodel":
			_add_mist(_hero_center, Vector2(360, 280), Color("#a83a1c"), Color("#d9843c"), 0.11, 9.0)
	if biome_id == "sanctum":
		_add_light_shafts(Color("#ffe6ac"), Color("#a6d8d2"), 0.044, SUN_SLANT, 8.0, true)
	elif biome_id == "hub":
		_add_light_shafts(Color("#ffbd72"), Color("#9c86d8"), 0.15, -0.42, 6.0)
		_frame_mirror()


func _add_mist(mouth: Vector2, size_px: Vector2, body: Color, crest: Color, opacity: float, seed_value: float) -> void:
	var vapour := _effect_quad(STYX_MIST, size_px)
	vapour.name = "PitMist"
	vapour.position = mouth + Vector2(0, -size_px.y * 0.30)
	vapour.z_index = 4
	var paint := vapour.material as ShaderMaterial
	paint.set_shader_parameter("body_color", body)
	paint.set_shader_parameter("crest_color", crest)
	paint.set_shader_parameter("opacity", opacity)
	paint.set_shader_parameter("seed", seed_value)


func _add_light_shafts(warm: Color, cool: Color, strength: float, slant: float, beams: float, bold: bool = false) -> void:
	var size_px := Vector2(2100, 1320)
	var shafts := _effect_quad(GOD_RAYS, size_px)
	shafts.name = "LightShafts"
	shafts.position = Vector2(0, -70)
	shafts.z_index = 12
	var paint := shafts.material as ShaderMaterial
	paint.set_shader_parameter("warm_color", warm)
	paint.set_shader_parameter("cool_color", cool)
	paint.set_shader_parameter("intensity", strength)
	paint.set_shader_parameter("slant", slant)
	paint.set_shader_parameter("beam_count", beams)
	paint.set_shader_parameter("quad_size", size_px)
	paint.set_shader_parameter("hero_shafts", bold)
	paint.set_shader_parameter("quad_origin", shafts.position)
	paint.set_shader_parameter("shaft_center", SUN_CENTER)
	paint.set_shader_parameter("shaft_width", SUN_WIDTH)


func _effect_quad(shader: Shader, size_px: Vector2) -> Sprite2D:
	var quad := Sprite2D.new()
	quad.texture = FxMaterials.white_texture()
	quad.scale = size_px / quad.texture.get_size()
	var paint := ShaderMaterial.new()
	paint.shader = shader
	quad.material = paint
	quad.z_as_relative = false
	add_child(quad)
	return quad


## Twin votive braziers and a breathing violet halo frame the Mirror of Night.
func _frame_mirror() -> void:
	var shrine: ChamberInteractable = null
	for actor: Node in actors.get_children():
		if actor is ChamberInteractable and actor.kind == "mirror":
			shrine = actor
	if shrine == null:
		return
	var halo := Sprite2D.new()
	halo.name = "MirrorHalo"
	halo.texture = FxMaterials.soft_dot_texture()
	halo.material = FxMaterials.additive_material()
	halo.position = shrine.position + Vector2(0, -132)
	halo.scale = Vector2(190, 270) / halo.texture.get_size()
	halo.modulate = Color("#8f78ff", 0.12)
	halo.z_as_relative = false
	halo.z_index = 12
	add_child(halo)
	var breathe := halo.create_tween().set_loops()
	breathe.tween_property(halo, "modulate:a", 0.20, 1.9).set_trans(Tween.TRANS_SINE)
	breathe.tween_property(halo, "modulate:a", 0.09, 2.3).set_trans(Tween.TRANS_SINE)
	var bronze := AssetRegistry.get_texture("sprites/prop_brazier.png")
	if bronze == null:
		return
	for side: float in [-1.0, 1.0]:
		var foot := shrine.position + Vector2(-46, -22) + Vector2(-112, 59) * side
		var stand := Sprite2D.new()
		stand.texture = StyxPillar.relief_texture(bronze)
		stand.offset.y = -bronze.get_height() * 0.5
		stand.scale = Vector2(58, 80) / bronze.get_size()
		stand.position = foot
		stand.light_mask = LIT_MASK
		actors.add_child(stand)
		_add_flame(stand, Vector2(0, -bronze.get_height() * 0.80), Vector2(34, 54) / stand.scale)
		_footprints.append(Vector3(foot.x, foot.y, 30.0))


func _add_combat_lights() -> void:
	for i: int in COMBAT_LIGHTS:
		var flash := PointLight2D.new()
		flash.name = "CombatBounce%d" % i
		flash.texture = BrazierFlame.light_texture()
		flash.scale = Vector2(1.0, 0.66)
		flash.height = 56.0
		flash.range_item_cull_mask = LIT_MASK
		flash.enabled = false
		add_child(flash)
		_combat_lights.append(flash)
	_pulse_age.resize(COMBAT_LIGHTS)
	_pulse_peak.resize(COMBAT_LIGHTS)


## Bounce a short coloured flash off the stone. Reuses the pooled lights; weaker
## flashes never steal a lamp from a stronger one that is still burning.
func pulse_combat_light(world_pos: Vector2, color: Color, energy: float = 1.4, radius: float = 280.0) -> void:
	if _combat_lights.is_empty() or not is_inside_tree():
		return
	var at := to_local(world_pos)
	var slot := -1
	var weakest := INF
	for i: int in _combat_lights.size():
		var flash := _combat_lights[i]
		var level := flash.energy if flash.enabled else 0.0
		if flash.enabled and flash.position.distance_squared_to(at) < 3600.0:
			slot = i
			weakest = level
			break
		if level < weakest:
			weakest = level
			slot = i
	if weakest > energy:
		return
	var lamp := _combat_lights[slot]
	lamp.position = at
	lamp.color = color
	lamp.energy = energy
	lamp.texture_scale = radius * 2.0 / BrazierFlame.LIGHT_TEXTURE_SIZE
	lamp.enabled = true
	_pulse_age[slot] = 0.0
	_pulse_peak[slot] = energy
	set_process(true)


func _process(delta: float) -> void:
	if biome_id == "fury":
		_follow_boss(delta)
	var burning := false
	for i: int in _combat_lights.size():
		var flash := _combat_lights[i]
		if not flash.enabled:
			continue
		_pulse_age[i] += delta
		var left := 1.0 - _pulse_age[i] / PULSE_LIFE
		if left <= 0.0:
			flash.energy = 0.0
			flash.enabled = false
		else:
			flash.energy = _pulse_peak[i] * left * left
			burning = true
	if not burning and biome_id != "fury":
		set_process(false)


## The faint lilac pool rests on the seal and then travels with Nyxara, brightening under her feet.
func _follow_boss(delta: float) -> void:
	var fury := get_tree().get_first_node_in_group("boss") as Node2D
	var target := Vector2.ZERO
	var level := 0.24
	if is_instance_valid(fury):
		target = to_local(fury.global_position)
		level = 0.46
	var blend := 1.0 - exp(-9.0 * delta)
	_bounce_at = _bounce_at.lerp(target, blend)
	_bounce_level = lerpf(_bounce_level, level, blend)
	_floor_paint.set_shader_parameter("bounce_pos", _bounce_at)
	_floor_paint.set_shader_parameter("bounce_strength", _bounce_level)


func get_lookdev_telemetry() -> Dictionary:
	var surfaces := _floor_surfaces
	for pillar: StyxPillar in pillars:
		surfaces += pillar.normal_mapped
	return {
		"normal_mapped_surfaces": surfaces,
		"point_light_count": find_children("*", "PointLight2D", true, false).size(),
		"has_contact_ao": not _footprints.is_empty(),
		"has_combat_bounce_light": _combat_lights.size() >= 2,
		"has_caustics_or_rays": _depth != null,
		"biome": biome_id,
	}


## Two one-shot viewports: the painted albedo, then the normal map derived from it.
func _bake_chamber() -> void:
	var bake := _bake_viewport("ChamberBake", PAINT_SIZE, true)
	var relief := _bake_viewport("ReliefBake", RELIEF_SIZE, false)

	var surface := CanvasTexture.new()
	surface.diffuse_texture = bake.get_texture()
	surface.normal_texture = relief.get_texture()
	var floor_sprite := Sprite2D.new()
	floor_sprite.name = "PaintedChamber"
	floor_sprite.texture = surface
	_floor_paint = _floor_material()
	floor_sprite.material = _floor_paint
	floor_sprite.light_mask = LIT_MASK
	floor_sprite.scale = Vector2.ONE * BAKE_WORLD_SCALE
	floor_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(floor_sprite)
	_floor_surfaces = 1
	if DisplayServer.get_name() == "headless":
		return

	var painting := ChamberPainting.new()
	painting.index = index
	painting.biome_id = biome_id
	painting.rows = rows
	painting.traps = traps
	painting.chamber = self
	painting.hero_cells = _hero_cells
	painting.footprints = _footprints
	painting.position = Vector2(PAINT_SIZE) * 0.5
	painting.scale = Vector2.ONE / BAKE_WORLD_SCALE
	bake.add_child(painting)

	var carve := ColorRect.new()
	carve.size = Vector2(RELIEF_SIZE)
	carve.material = _relief_material(bake.get_texture())
	relief.add_child(carve)
	bake.render_target_update_mode = SubViewport.UPDATE_ONCE
	_pending_bake = _bake_relief.bind(painting, relief)
	RenderingServer.frame_post_draw.connect(_pending_bake, CONNECT_ONE_SHOT)


func _bake_relief(painting: ChamberPainting, relief: SubViewport) -> void:
	painting.queue_free()
	relief.render_target_update_mode = SubViewport.UPDATE_ONCE


func _bake_viewport(viewport_name: String, size_px: Vector2i, transparent: bool) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = viewport_name
	viewport.world_2d = World2D.new()
	viewport.disable_3d = true
	viewport.msaa_2d = Viewport.MSAA_DISABLED
	viewport.size = size_px
	viewport.transparent_bg = transparent
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	return viewport


func _floor_material() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = OPAQUE_FLOOR
	paint.set_shader_parameter("linear_canvas", _linear_canvas)
	paint.set_shader_parameter("bake_scale", BAKE_WORLD_SCALE)
	paint.set_shader_parameter("half_tile", StyxChamberData.HALF)
	match biome_id:
		"tartarus":
			paint.set_shader_parameter("grime_tint", Vector3(0.50, 0.56, 0.58))
			paint.set_shader_parameter("floor_tint", Vector3(1.25, 1.17, 1.34))
			paint.set_shader_parameter("rim_shade", 0.34)
			paint.set_shader_parameter("spec_strength", 0.09)
			paint.set_shader_parameter("drift_amount", 0.12)
			paint.set_shader_parameter("grime_amount", 0.45)
			paint.set_shader_parameter("wear_amount", 0.30)
		"fury":
			paint.set_shader_parameter("grime_tint", Vector3(0.55, 0.56, 0.62))
			paint.set_shader_parameter("floor_tint", Vector3(1.48, 1.54, 1.50))
			paint.set_shader_parameter("rim_shade", 0.34)
			paint.set_shader_parameter("spec_strength", 0.08)
			paint.set_shader_parameter("drift_amount", 0.12)
			paint.set_shader_parameter("grime_amount", 0.45)
			paint.set_shader_parameter("wear_amount", 0.28)
			paint.set_shader_parameter("bounce_color", Vector3(0.34, 0.18, 0.52))
			paint.set_shader_parameter("bounce_strength", _bounce_level)
		"asphodel":
			# Matte, quiet stone: the fighters read against it and the lava carries the heat.
			paint.set_shader_parameter("grime_tint", Vector3(0.82, 0.78, 0.74))
			paint.set_shader_parameter("floor_tint", Vector3(1.28, 1.50, 1.64))
			paint.set_shader_parameter("rim_shade", 0.06)
			paint.set_shader_parameter("spec_strength", 0.05)
			paint.set_shader_parameter("grime_amount", 0.40)
			paint.set_shader_parameter("drift_amount", 0.14)
			paint.set_shader_parameter("wear_amount", 0.28)
			paint.set_shader_parameter("seam_glow", Vector3(0.36, 0.08, 0.008))
		"hub":
			paint.set_shader_parameter("grime_tint", Vector3(0.60, 0.50, 0.52))
			paint.set_shader_parameter("spec_strength", 0.36)
		"sanctum":
			paint.set_shader_parameter("grime_tint", Vector3(0.62, 0.74, 0.76))
			paint.set_shader_parameter("floor_tint", Vector3(0.92, 0.94, 1.06))
			paint.set_shader_parameter("rim_shade", 0.18)
			paint.set_shader_parameter("sun_strength", 1.0)
			paint.set_shader_parameter("sun_slant", SUN_SLANT)
			paint.set_shader_parameter("sun_center", SUN_CENTER)
			paint.set_shader_parameter("sun_width", SUN_WIDTH)
			paint.set_shader_parameter("drift_amount", 0.10)
			paint.set_shader_parameter("grime_amount", 0.34)
			paint.set_shader_parameter("wear_amount", 0.20)
			paint.set_shader_parameter("key_strength", 0.22)
			paint.set_shader_parameter("spec_strength", 0.16)
			paint.set_shader_parameter("relief_gain", 1.1)
	return paint


func _relief_material(albedo: Texture2D) -> ShaderMaterial:
	var walk := Image.create(11, 11, false, Image.FORMAT_L8)
	for y: int in 11:
		for x: int in 11:
			walk.set_pixel(x, y, Color.BLACK if StyxChamberData.glyph(rows, x, y) == "~" else Color.WHITE)
	var paint := ShaderMaterial.new()
	paint.shader = RELIEF_NORMAL
	paint.set_shader_parameter("albedo", albedo)
	paint.set_shader_parameter("cell_map", ImageTexture.create_from_image(walk))
	paint.set_shader_parameter("world_size", Vector2(PAINT_SIZE) * BAKE_WORLD_SCALE)
	paint.set_shader_parameter("half_tile", StyxChamberData.HALF)
	match biome_id:
		"tartarus", "fury":
			# Shallow joints: the combat lanes stay quiet beneath the fighters.
			paint.set_shader_parameter("bevel_width", 9.0)
			paint.set_shader_parameter("bevel_strength", 0.24)
			paint.set_shader_parameter("carve_strength", 0.92)
		"asphodel":
			# Broken facets carry the relief; the flag grid itself nearly vanishes.
			paint.set_shader_parameter("bevel_width", 11.0)
			paint.set_shader_parameter("bevel_strength", 0.10)
			paint.set_shader_parameter("carve_strength", 0.88)
			paint.set_shader_parameter("facet_strength", 0.28)
		"sanctum":
			paint.set_shader_parameter("bevel_width", 7.0)
			paint.set_shader_parameter("bevel_strength", 0.20)
			paint.set_shader_parameter("carve_strength", 1.15)
		"hub":
			paint.set_shader_parameter("bevel_width", 10.0)
			paint.set_shader_parameter("bevel_strength", 0.52)
			# The crimson runner is woven: no flag bevels may print through it.
			paint.set_shader_parameter("soft_rect", Vector4(3.9, 4.0, 3.96, 1.28))
	return paint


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
