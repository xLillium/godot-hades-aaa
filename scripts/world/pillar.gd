class_name StyxPillar
extends StaticBody2D

var brazier: bool = true
var burning: bool = false
var clock: float
var light: PointLight2D
var beam_dir: Vector2
var beam_clock: float = 0.0
var beam_live: bool = false
var stone_art: Texture2D
var bronze_art: Texture2D


func _ready() -> void:
	stone_art = AssetRegistry.get_texture("sprites/prop_pillar_tartarus.png")
	bronze_art = AssetRegistry.get_texture("sprites/prop_brazier.png")
	collision_layer = 1
	collision_mask = 0
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	var collider: CollisionPolygon2D = CollisionPolygon2D.new()
	collider.polygon = PackedVector2Array([Vector2(-45, 0), Vector2(0, -24), Vector2(45, 0), Vector2(0, 24)])
	add_child(collider)
	clock = position.x * 0.01
	if brazier:
		var ramp: Gradient = Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
		ramp.colors = PackedColorArray([Color.WHITE, Color(1, 0.75, 0.4, 0.5), Color(1, 0.5, 0.2, 0)])
		var glow: GradientTexture2D = GradientTexture2D.new()
		glow.width = 128
		glow.height = 128
		glow.gradient = ramp
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5, 0.5)
		glow.fill_to = Vector2(1.0, 0.5)
		light = PointLight2D.new()
		light.texture = glow
		light.texture_scale = 3.2
		light.color = Color("#ffc282")
		light.position = Vector2(36, 0)
		add_child(light)
	set_physics_process(false)


func ignite() -> void:
	burning = true
	beam_dir = position.direction_to(Vector2.ZERO)
	beam_clock = 1.0 + fposmod(position.y*0.013, 3.8)
	set_physics_process(true)
	if light != null:
		light.color = Color("#ff5485")


func _process(dt: float) -> void:
	clock += dt
	if light != null:
		light.energy = 0.46 + 0.045*sin(clock*11.3) + 0.023*sin(clock*21)
	queue_redraw()


func _physics_process(dt: float) -> void:
	beam_clock -= dt
	if beam_clock <= 0.0:
		beam_live = not beam_live
		beam_clock = 0.28 if beam_live else 4.9
		if beam_live:
			EventBus.sfx_requested.emit("trap_spike", global_position, 0.04)
	elif not beam_live and beam_clock < 0.72 and beam_clock + dt >= 0.72:
		EventBus.sfx_requested.emit("enemy_telegraph", global_position, 0.04)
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
	_poly([-42, 2, 4, 22, 43, 0, -52, -57, -113, -80, -154, -79, -99, -39], Color("#050508"))
	if burning and (beam_live or beam_clock < 0.72):
		draw_line(Vector2.ZERO, beam_dir*205, Color("#ff518269") if not beam_live else Color("#f92b97"), 2 if not beam_live else 12, true)
		if beam_live:
			draw_line(Vector2.ZERO, beam_dir*205, Color("#fff0cf"), 3, true)
	if stone_art != null:
		draw_texture_rect(stone_art, Rect2(-75, -192, 150, 214), false, Color("#fba7d0") if burning else Color.WHITE)
		if brazier and bronze_art != null:
			draw_texture_rect(bronze_art, Rect2(23, -39, 40, 55), false, Color.WHITE.lightened(0.035*sin(clock*7.0)))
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
	if brazier:
		draw_set_transform(Vector2(39, 12), 0, Vector2.ONE)
		_block(-3, 13, 4, Color("#9c845a"))
		_poly([-4, -7, -3, -23, 4, -23, 5, -7], Color("#b08557"))
		_poly([-17, -34, -10, -24, 0, -20, 10, -24, 18, -34, 8, -39, -9, -39], Color("#94633d"))
		draw_line(Vector2(-15, -33), Vector2(15, -33), Color("#f9c674"), 3, true)
		var sway: float = sin(clock*8.0)*3.3
		_poly([-10, -36, -13, -45, -6, -44, -6, -55, 0, -51, 3+sway, -68, 9, -53, 7, -47, 12, -49, 9, -37], Color("#f88a3c"))
		_poly([-5, -36, -6, -43, 0, -42, 2+sway, -54, 5, -43, 4, -37], Color("#fff2ac"))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
