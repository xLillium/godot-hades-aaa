class_name DestructibleUrn
extends Area2D

var broken: bool = false
var age: float = 0.0
var pieces: Array[Vector2] = []
var healing: bool = false
var pottery: Texture2D


func _ready() -> void:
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
	draw_set_transform(Vector2.ZERO, -0.1, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, 20, Color("#090a11ad"), true, -1, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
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
