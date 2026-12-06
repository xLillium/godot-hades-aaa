class_name DestructibleUrn
extends Area2D

const INK := Color("#101619")
## The marble amphora is tessellated once and shared: one triangle batch per urn, then its ink.
static var _marble_points := PackedVector2Array()
static var _marble_colors := PackedColorArray()
static var _marble_indices := PackedInt32Array()
static var _marble_hull := PackedVector2Array()
static var _marble_handle_ink := PackedVector2Array()

var broken: bool = false
var age: float = 0.0
var pieces: Array[Vector2] = []
var healing: bool = false
var pottery: Texture2D
var sanctum: bool = false
var _shadow: StyxContactShadow


func _ready() -> void:
	_shadow = StyxContactShadow.new(26.0 if sanctum else 20.0)
	if sanctum:
		# Pale marble needs a dense, wide umbra or it floats on the floor.
		_shadow.self_modulate = Color("#010507")
		(_shadow.get_node("ContactCore") as Sprite2D).scale = Vector2(0.84, 0.88)
	add_child(_shadow)
	if not sanctum:
		pottery = AssetRegistry.get_texture("sprites/prop_urn_cluster.png")
	collision_layer = 64
	collision_mask = 0
	add_to_group("urns")
	var shape: CollisionShape2D = CollisionShape2D.new()
	var disc: CircleShape2D = CircleShape2D.new()
	disc.radius = 18
	shape.shape = disc
	add_child(shape)
	set_physics_process(false)


func shatter() -> void:
	if broken:
		return
	broken = true
	remove_from_group("urns")
	if sanctum:
		_shadow.scale *= 20.0 / 26.0
	healing = RunManager.rng.randf() < 0.24
	for i: int in 9:
		pieces.append(Vector2.from_angle(i*2.39)*RunManager.rng.randf_range(42, 112))
	EventBus.sfx_requested.emit("urn_break", global_position, 0.12)
	EventBus.vfx_requested.emit("urn_shards", global_position, Vector2.UP, Color("#e3a15e"), 0.8)
	set_physics_process(true)
	queue_redraw()


func _physics_process(dt: float) -> void:
	age += dt
	var hero: PlayerController = get_tree().get_first_node_in_group("player") as PlayerController
	if age >= 0.34 and is_instance_valid(hero) and global_position.distance_to(hero.global_position)<150:
		global_position = global_position.move_toward(hero.global_position, dt*480.0)
		if global_position.distance_to(hero.global_position) < 18.0:
			if healing:
				RunManager.heal_player(9)
			else:
				RunManager.add_obols(5)
			EventBus.sfx_requested.emit("cast_pickup", global_position, 0.05)
			queue_free()
	queue_redraw()


func _draw() -> void:
	if broken:
		if age < 0.55:
			for v: Vector2 in pieces:
				var p: Vector2 = v*age + Vector2.UP*sin(PI*age/0.55)*35
				draw_colored_polygon(PackedVector2Array([p, p+Vector2(3, -7), p+Vector2(8, 1)]), Color("#e49b69"))
		draw_circle(Vector2(0, -8), 8, Color("#d34f74") if healing else Color("#df9e4f"), true, -1, true)
		draw_arc(Vector2(0, -8), 6, 0, TAU, 18, Color("#ffe3a2"), 1.5, true)
		return
	if pottery != null:
		draw_texture_rect(pottery, Rect2(-29, -54, 58, 58), false)
		return
	if sanctum:
		_marble_urn()
		return
	var ink: Color = Color("#211822")
	for hand: int in [-1, 1]:
		draw_arc(Vector2(hand*12, -34), 7, 0, TAU, 16, ink, 5, true)
		draw_arc(Vector2(hand*12, -34), 7, 0, TAU, 16, Color("#ce8f5a"), 2, true)
	var hull: PackedVector2Array = PackedVector2Array([Vector2(-10, -47), Vector2(10, -47), Vector2(7, -40), Vector2(15, -32), Vector2(17, -21), Vector2(11, -11), Vector2(5, -6), Vector2(7, -2), Vector2(-7, -2), Vector2(-5, -6), Vector2(-13, -12), Vector2(-17, -23), Vector2(-14, -33), Vector2(-6, -40)])
	draw_colored_polygon(hull, Color("#c18352"))
	hull.append(hull[0])
	draw_polyline(hull, ink, 2.4, true)
	draw_line(Vector2(-13, -29), Vector2(14, -28), ink, 4, true)
	draw_line(Vector2(-13, -18), Vector2(13, -18), ink, 2, true)
	for j: int in 5:
		draw_line(Vector2(-10+j*5, -25), Vector2(-8+j*4, -20), Color("#553b39"), 2, true)
	draw_line(Vector2(-10, -46), Vector2(10, -46), Color("#f4bd74"), 3, true)
	draw_line(Vector2(-12, -26), Vector2(-10, -21), Color("#f6c184"), 2, true)


func _marble_urn() -> void:
	if _marble_points.is_empty():
		_build_marble_urn()
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _marble_indices, _marble_points, _marble_colors)
	draw_multiline(_marble_handle_ink, INK, 1.4, true)
	draw_polyline(_marble_hull, INK, 2.2, true)


static func _build_marble_urn() -> void:
	var gold := Color("#c49c4c")
	var sage := Color("#708a79")
	var body := PackedVector2Array([Vector2(-10,-47),Vector2(10,-47),Vector2(6,-40),
			Vector2(15,-32),Vector2(17,-24),Vector2(13,-15),Vector2(4,-6),Vector2(7,-2),
			Vector2(-7,-2),Vector2(-4,-6),Vector2(-13,-15),Vector2(-17,-24),Vector2(-15,-32),Vector2(-6,-40)])
	for side: int in [-1, 1]:
		var hub := Vector2(side * 12, -32)
		_add_band(hub, 3.8, 10.0, 0.0, TAU, 20, INK)
		_add_band(hub, 5.0, 8.8, 0.0, TAU, 20, sage)
		_add_band(hub, 6.0, 8.0, PI, TAU, 10, gold)
		# Antialias only the part of each handle that breaks the silhouette.
		for i: int in 20:
			var a := hub + Vector2.from_angle(TAU * i / 20.0) * 10.0
			var b := hub + Vector2.from_angle(TAU * (i + 1) / 20.0) * 10.0
			if not Geometry2D.is_point_in_polygon(a.lerp(b, 0.5), body):
				_marble_handle_ink.append(a)
				_marble_handle_ink.append(b)
	var glaze := PackedColorArray()
	for point: Vector2 in body:
		var lit := sage.lerp(Color("#e9d8b0"), clampf(0.62 + point.x * 0.030, 0.0, 1.0))
		# The belly turns away from the sky toward its foot.
		glaze.append(lit.darkened(0.36 * smoothstep(-24.0, -3.0, point.y)))
	_add_shape(body, glaze)
	_add_shape(PackedVector2Array([Vector2(-9.4,-46.2),Vector2(9.4,-46.2),Vector2(7.6,-43.4),Vector2(-7.6,-43.4)]),
			PackedColorArray([gold, gold, gold, gold]))
	_add_band(Vector2(0, -35), 15.0, 17.0, 0.38, PI - 0.38, 14, gold)
	var laurel := Color("#4f7d68")
	for j: int in 5:
		var leaf := Vector2(-10 + j * 4, -26 + sin(j * PI / 4.0) * 3.0)
		_add_shape(PackedVector2Array([leaf, leaf + Vector2(1,-5), leaf + Vector2(5,-6), leaf + Vector2(4,-2)]),
				PackedColorArray([laurel, laurel, laurel, laurel]))
	_marble_hull = body.duplicate()
	_marble_hull.append(body[0])


static func _add_shape(points: PackedVector2Array, colors: PackedColorArray) -> void:
	var first := _marble_points.size()
	for corner: int in Geometry2D.triangulate_polygon(points):
		_marble_indices.append(first + corner)
	_marble_points.append_array(points)
	_marble_colors.append_array(colors)


static func _add_band(hub: Vector2, inner: float, outer: float, from: float, to: float, steps: int, tint: Color) -> void:
	for i: int in steps:
		var a := Vector2.from_angle(lerpf(from, to, float(i) / steps))
		var b := Vector2.from_angle(lerpf(from, to, float(i + 1) / steps))
		_add_shape(PackedVector2Array([hub + a * outer, hub + b * outer, hub + b * inner, hub + a * inner]),
				PackedColorArray([tint, tint, tint, tint]))
