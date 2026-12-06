class_name StyxPillar
extends StaticBody2D

const BRAZIER_FOOT := Vector2(43, 16)
const LIGHT_RADIUS := 260.0
const CAP_LIGHT := preload("res://scripts/world/pillar_cap.gdshader")
static var _cap_material: ShaderMaterial

var brazier: bool = true
var burning: bool = false
var clock: float
var biome_id := "tartarus"
var pool: Sprite2D
var stone: Sprite2D
var bronze: Sprite2D
var stone_tint: Color
static var _pool_texture: GradientTexture2D
var cover_alpha := 1.0
var beam_dir: Vector2
var beam_clock: float = 0.0
var beam_live: bool = false
var _beam_warning: StyxAttackWarning
var stone_art: Texture2D
var bronze_art: Texture2D


func _ready() -> void:
	match biome_id:
		"asphodel":
			stone_art = AssetRegistry.get_texture("sprites/prop_pillar_asphodel.png")
		"hub":
			stone_art = AssetRegistry.get_texture("sprites/prop_pillar_sanctum.png")
		"sanctum":
			stone_art = AssetRegistry.get_texture("sprites/prop_sanctum_parapet.png")
		_:
			stone_art = AssetRegistry.get_texture("sprites/prop_pillar_tartarus.png")
	var variation := fposmod(position.x * 0.013 + position.y * 0.007, 1.0)
	bronze_art = AssetRegistry.get_texture("sprites/prop_sanctum_brazier.png" if biome_id == "sanctum" else "sprites/prop_brazier.png")
	collision_layer = 1
	collision_mask = 0
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	var collider: CollisionPolygon2D = CollisionPolygon2D.new()
	collider.polygon = PackedVector2Array([Vector2(-45, 0), Vector2(0, -24), Vector2(45, 0), Vector2(0, 24)])
	add_child(collider)
	clock = position.x * 0.01
	stone_tint = Color(1.18, 1.10, 1.00)
	if biome_id in ["tartarus", "fury"]:
		stone_tint = Color(1.17, 1.26, 1.14).lerp(Color(1.39, 1.33, 1.30), variation)
	if stone_art != null:
		var extent := Vector2(150, 214)
		if biome_id == "asphodel":
			extent = Vector2(141, 212)
		elif biome_id == "sanctum":
			extent = Vector2(238, 238)
		elif biome_id == "hub":
			extent = Vector2(163, 244)
		stone = _art_sprite(stone_art, extent, Vector2(0, 22))
		stone.scale *= lerpf(0.94, 1.06, variation)
		stone.flip_h = sin(position.x + position.y) < 0
		stone.self_modulate = stone_tint
		if biome_id in ["tartarus", "fury"]:
			if _cap_material == null:
				_cap_material = ShaderMaterial.new()
				_cap_material.shader = CAP_LIGHT
			stone.material = _cap_material
	if brazier and biome_id != "asphodel" and bronze_art != null:
		var extent := Vector2(60, 83) if biome_id == "hub" else Vector2(40, 55)
		if biome_id == "sanctum":
			extent = Vector2(91, 91)
		bronze = _art_sprite(bronze_art, extent, BRAZIER_FOOT)
	set_physics_process(false)


func _art_sprite(texture: Texture2D, extent: Vector2, base: Vector2) -> Sprite2D:
	var art := Sprite2D.new()
	art.texture = texture
	# All pillar and brazier canvases have at least 30 transparent side texels.
	art.region_enabled = true
	art.region_rect = Rect2(28, 6, texture.get_width() - 56, texture.get_height() - 12)
	art.offset.y = -texture.get_height() * 0.5
	art.scale = extent / texture.get_size()
	art.position = base
	add_child(art)
	return art


static func _light_texture() -> GradientTexture2D:
	if _pool_texture == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.34, 1.0])
		ramp.colors = PackedColorArray([Color.WHITE, Color(1, 0.75, 0.42, 0.46), Color(1, 0.45, 0.17, 0)])
		_pool_texture = GradientTexture2D.new()
		_pool_texture.width = 128
		_pool_texture.height = 128
		_pool_texture.gradient = ramp
		_pool_texture.fill = GradientTexture2D.FILL_RADIAL
		_pool_texture.fill_from = Vector2(0.5, 0.5)
		_pool_texture.fill_to = Vector2(1.0, 0.5)
	return _pool_texture


func ignite() -> void:
	burning = true
	beam_dir = position.direction_to(Vector2.ZERO)
	beam_clock = 1.0 + fposmod(position.y*0.013, 3.8)
	set_physics_process(true)
	if pool == null:
		pool = Sprite2D.new()
		pool.texture = _light_texture()
		pool.material = FxMaterials.additive_material()
		pool.z_as_relative = false
		pool.z_index = 1
		pool.scale = Vector2(2.0, 0.98)
		pool.modulate = Color("#ff547744")
		add_child(pool)
	if stone != null:
		stone.self_modulate = stone_tint.lerp(Color("#ecadc8"), 0.45)


func _process(dt: float) -> void:
	clock += dt
	if pool != null:
		pool.modulate.a = 0.26 + 0.022 * sin(clock * 10.1) + 0.012 * sin(clock * 17.3)
	if burning:
		queue_redraw()
	refresh_cover(dt)


func refresh_cover(dt: float) -> void:
	var covers_player := _covers(get_tree().get_first_node_in_group("player") as Node2D)
	var obscured := covers_player or _covers(get_tree().get_first_node_in_group("boss") as Node2D)
	var target := 0.36 if obscured else 1.0
	if covers_player and biome_id == "hub":
		var room := get_parent().get_parent() as ChamberBuilder
		if room != null and is_instance_valid(room.dialogue_overlay) and room.dialogue_overlay.is_visible_in_tree():
			target = 0.0
	if cover_alpha == target:
		return
	cover_alpha = target if dt == 0.0 or target == 0.0 else lerpf(cover_alpha, target, 1.0 - exp(-14.0 * dt))
	if absf(cover_alpha - target) < 0.002:
		cover_alpha = target
	if stone != null:
		stone.modulate.a = cover_alpha
	else:
		self_modulate.a = cover_alpha
	if bronze != null:
		bronze.modulate.a = cover_alpha


func _covers(actor: Node2D) -> bool:
	if not is_instance_valid(actor):
		return false
	var relative := actor.global_position - global_position
	return relative.y < 0 and relative.y > -190 and absf(relative.x) < 78


func _physics_process(dt: float) -> void:
	beam_clock -= dt
	if beam_clock <= 0.0:
		beam_live = not beam_live
		beam_clock = 0.28 if beam_live else 4.9
		if beam_live:
			if is_instance_valid(_beam_warning):
				_beam_warning.impact()
				_beam_warning = null
			EventBus.sfx_requested.emit("trap_spike", global_position, 0.04)
	elif not beam_live and beam_clock < 0.72 and beam_clock + dt >= 0.72:
		var room := get_parent().get_parent() as ChamberBuilder
		_beam_warning = StyxAttackWarning.paint(self, room, global_position, beam_dir, StyxAttackWarning.Shape.LANE, 205, 22, 0, Color("#ed5189"))
		EventBus.sfx_requested.emit("enemy_telegraph", global_position, 0.04)
	if is_instance_valid(_beam_warning):
		_beam_warning.charge(1.0 - beam_clock / 0.72)
	if beam_live:
		var hero: PlayerController = get_tree().get_first_node_in_group("player") as PlayerController
		if is_instance_valid(hero):
			var close: Vector2 = Geometry2D.get_closest_point_to_segment(hero.global_position, global_position, global_position+beam_dir*205)
			if hero.global_position.distance_to(close) < 22:
				hero.take_damage(13, beam_dir*230,"Styx beam")


func _poly(coords: Array, color: Color) -> void:
	var p: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, coords.size(), 2):
		p.append(Vector2(coords[i], coords[i+1]))
	draw_colored_polygon(p, color)
	p.append(p[0])
	draw_polyline(p, Color("#100f19"), 2.3, true)


func _block(y: float, w: float, h: float, top: Color) -> void:
	var tip: float = w*0.48
	_poly([-w, y, 0, y+tip, 0, y+tip+h, -w, y+h], top.darkened(0.28))
	_poly([0, y+tip, w, y, w, y+h, 0, y+tip+h], top.darkened(0.48))
	_poly([-w, y, 0, y-tip, w, y, 0, y+tip], top)


func _draw() -> void:
	var jade: Color = Color("#fd638f") if burning else Color("#81de91")
	if burning and beam_live:
		draw_line(Vector2.ZERO, beam_dir*205, Color("#f92b97"), 12, true)
		draw_line(Vector2.ZERO, beam_dir*205, Color("#fff0cf"), 3, true)
	if stone != null:
		return
	_block(-4, 54, 10, Color("#626869"))
	_block(-14, 48, 9, Color("#89927c"))
	_block(-39, 40, 25, Color("#939e81"))
	for sign_x: int in [-1, 1]:
		for j: int in 3:
			var at: Vector2 = Vector2(sign_x*(5+j*11), -17-(5+j*11)*0.49)
			var u: Vector2 = Vector2(sign_x, -0.5)
			draw_polyline(PackedVector2Array([at, at+u*8, at+u*8+Vector2.UP*10, at+Vector2.UP*10, at+Vector2.UP*3, at+u*4+Vector2.UP*3, at+u*4+Vector2.UP*6]), Color("#202524"), 1.8, true)
	_block(-46, 46, 8, Color("#c1c5a0"))
	_block(-120, 34, 76, Color("#436151"))
	for hand: int in [-1, 1]:
		draw_set_transform(Vector2(hand*16, -66), hand*0.12, Vector2(hand*0.85, 1.0))
		_poly([-18, 13, -16, -15, -9, -38, 0, -49, 10, -43, 18, -20, 16, 10, 6, 16, -2, 7, -9, 16], Color("#496452"))
		_poly([-12, -20, -7, -37, 0, -47, 9, -38, 14, -20, 5, -27, -1, -31], jade.darkened(0.32))
		_poly([-10, -19, -1, -32, 9, -24, 8, -11, 2, -3, -5, -9], Color("#151d22"))
		draw_line(Vector2(1, -20), Vector2(7, -22), jade, 2, true)
		_poly([-12, -11, -6, -5, -8, 8, -15, 14], jade.darkened(0.32))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	_block(-124, 40, 7, Color("#8d9f85"))
	_block(-133, 45, 10, Color("#65716b"))
	_poly([-31, -137, -10, -134, -3, -151, 4, -140, 23, -147, 18, -135, 0, -125], Color("#4b5957"))
	if brazier and bronze == null:
		draw_set_transform(Vector2(39, 12), 0, Vector2.ONE)
		_block(-3, 13, 4, Color("#9c845a"))
		_poly([-4, -7, -3, -23, 4, -23, 5, -7], Color("#b08557"))
		_poly([-17, -34, -10, -24, 0, -20, 10, -24, 18, -34, 8, -39, -9, -39], Color("#94633d"))
		draw_line(Vector2(-15, -33), Vector2(15, -33), Color("#f9c674"), 3, true)
		var sway: float = sin(clock*8.0)*3.3
		_poly([-10, -36, -13, -45, -6, -44, -6, -55, 0, -51, 3+sway, -68, 9, -53, 7, -47, 12, -49, 9, -37], Color("#f88a3c"))
		_poly([-5, -36, -6, -43, 0, -42, 2+sway, -54, 5, -43, 4, -37], Color("#fff2ac"))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
