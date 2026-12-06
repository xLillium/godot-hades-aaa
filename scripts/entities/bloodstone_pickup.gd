class_name BloodstonePickup
extends Area2D

var age: float = 0.0


static func drop(host: Node, where: Vector2) -> void:
	var pickup: BloodstonePickup = BloodstonePickup.new()
	host.add_child(pickup)
	pickup.global_position = where
	var room: ChamberBuilder = host.get_parent() as ChamberBuilder
	if room != null:
		var local_point: Vector2 = room.to_local(where)
		var cell: Vector2i = StyxChamberData.cell(local_point)
		if not room.grid.region.has_point(cell) or room.grid.is_point_solid(cell):
			pickup.global_position = room.to_global(room.nearest_floor(local_point))


func _ready() -> void:
	collision_layer = 64
	collision_mask = 0
	monitoring = false
	add_to_group("bloodstones")


func _physics_process(dt: float) -> void:
	age += dt
	var hero: PlayerController = get_tree().get_first_node_in_group("player") as PlayerController
	if is_instance_valid(hero) and age > 0.25:
		var dist: float = global_position.distance_to(hero.global_position)
		if dist < 156:
			global_position = global_position.move_toward(hero.global_position, dt * (250.0 + (156.0-dist)*5.0))
		if dist < 22.0:
			hero.recover_stone()
			EventBus.sfx_requested.emit("cast_pickup", global_position, 0.05)
			queue_free()
	queue_redraw()


static func draw_crystal(canvas: CanvasItem, at: Vector2, size: float) -> void:
	var hull: PackedVector2Array = PackedVector2Array([Vector2(0, -13), Vector2(8, -2), Vector2(2, 12), Vector2(-7, 1)])
	for i: int in hull.size():
		hull[i] = at + hull[i] * size
	canvas.draw_colored_polygon(hull, Color("#bd1742"))
	canvas.draw_colored_polygon(PackedVector2Array([hull[0], hull[1], at]), Color("#ffa0a1"))
	hull.append(hull[0])
	canvas.draw_polyline(hull, Color("#ffe4a3"), 1.4, true)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, 13, Color("#151022b0"))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	draw_crystal(self, Vector2(0, -15.0-sin(age*4.0)*3.0), 1.0)
