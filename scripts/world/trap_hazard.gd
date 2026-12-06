class_name TrapHazard
extends Area2D

@export_enum("spikes","dart") var kind: String = "spikes"
@export var anticipation: float = 0.45
@export var damage: int = 22
var direction: Vector2 = Vector2.RIGHT
var frenzy: bool = false
var ceremonial: bool = false
var elysian: bool = false
var state: String = "idle"
var clock: float = 0.0
var hits: Dictionary = {}
var _warning: StyxAttackWarning


func _ready() -> void:
	z_as_relative = false
	z_index = 6
	collision_layer = 128
	collision_mask = 12
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	var shape: CollisionPolygon2D = CollisionPolygon2D.new()
	shape.polygon = ChamberBuilder.diamond(Vector2.ZERO, 0.78)
	if kind == "dart":
		var side: Vector2 = direction.orthogonal()*22.0
		shape.polygon = PackedVector2Array([-side-direction*15, direction*520-side, direction*520+side, side-direction*15])
	add_child(shape)


func arm() -> void:
	if state != "idle":
		return
	state = "arming"
	clock = anticipation
	var room := get_parent().get_parent() as ChamberBuilder
	var footprint := StyxChamberData.HALF * 0.78
	var shape := StyxAttackWarning.Shape.PLATE
	if kind == "dart":
		shape = StyxAttackWarning.Shape.LANE
		footprint = Vector2(520, 17)
		var ray := PhysicsRayQueryParameters2D.create(global_position, global_position + direction * footprint.x, 1)
		var hit := get_world_2d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			footprint.x = maxf(3.0, global_position.distance_to(hit.position))
	_warning = StyxAttackWarning.paint(self, room, global_position, direction, shape, footprint.x, footprint.y, 0.0, Color("#ef854e"))
	EventBus.sfx_requested.emit("enemy_telegraph", global_position, 0.02)


func _physics_process(dt: float) -> void:
	var previous := state
	clock -= dt
	match state:
		"idle":
			if frenzy or has_overlapping_bodies():
				arm()
		"arming":
			_warning.charge(1.0 - clock / maxf(anticipation, 0.001))
			if clock <= 0.0:
				_warning.impact()
				_warning = null
				state = "live"
				clock = 0.24
				hits.clear()
				EventBus.sfx_requested.emit("trap_spike", global_position, 0.04)
				if kind == "dart":
					var dart: CombatProjectile = CombatProjectile.new()
					dart.configure("arrow_trap", self, direction, damage, 850)
					dart.position = position
					get_parent().add_child(dart)
		"live":
			if kind == "spikes":
				for body: Node2D in get_overlapping_bodies():
					if hits.has(body):
						continue
					hits[body] = true
					if body is PlayerController:
						(body as PlayerController).take_damage(damage, global_position.direction_to(body.global_position)*230,"Spike plate")
					elif body is EnemyBase:
						(body as EnemyBase).receive_hit(damage, Vector2.ZERO, body.global_position)
			if clock <= 0.0:
				state = "cooldown"
				clock = 1.85 if frenzy else 2.4
		"cooldown":
			if clock <= 0.0:
				state = "idle"
	if state != previous:
		queue_redraw()


func _draw() -> void:
	if state != "live" or kind == "dart":
		return
	if elysian:
		_draw_spears()
		return
	for j: int in 8:
		var p := Vector2.from_angle(TAU*j/8.0) * Vector2(41, 20)
		draw_colored_polygon(PackedVector2Array([p+Vector2(-5, 0), p+Vector2(2, -40), p+Vector2(6, 0)]), Color("#e8aca9"))
		draw_line(p+Vector2(2, -40), p+Vector2(-3, 0), Color.WHITE, 1.6, true)


## Ivory-gold leaf-bladed spears, inked so they hold against pale marble.
func _draw_spears() -> void:
	var bronze_foot := Color("#8a6428")
	var gold := Color("#e4b752")
	var ivory := Color("#fff4cd")
	# Back sockets first, so the near spears overlap them.
	for j: int in [6, 5, 7, 4, 0, 3, 1, 2]:
		var p := Vector2.from_angle(TAU*j/8.0) * Vector2(41, 20)
		var spear := PackedVector2Array([p+Vector2(-3, 0), p+Vector2(-1.8, -27), p+Vector2(-6, -32),
				p+Vector2(0, -47), p+Vector2(6, -32), p+Vector2(1.8, -27), p+Vector2(3, 0)])
		draw_polygon(spear, PackedColorArray([bronze_foot, gold, gold, ivory, ivory, gold, bronze_foot]))
		spear.append(spear[0])
		draw_polyline(spear, Color("#2c2112"), 1.4, true)


func paint_plate(canvas: Node2D, center: Vector2) -> void:
	if elysian:
		_paint_sunburst(canvas, center)
		return
	var tint := Color("#ff9abc") if ceremonial else Color("#bc9266")
	canvas.draw_set_transform(center, 0, Vector2.ONE)
	var rim: PackedVector2Array = ChamberBuilder.diamond(Vector2.ZERO, 0.82)
	canvas.draw_colored_polygon(rim, Color("#181722"))
	canvas.draw_colored_polygon(ChamberBuilder.diamond(Vector2.ZERO, 0.77), tint.darkened(0.25))
	canvas.draw_colored_polygon(ChamberBuilder.diamond(Vector2.ZERO, 0.66), Color("#62324c") if ceremonial else Color("#58463f"))
	if ceremonial:
		var trim := ChamberBuilder.diamond(Vector2.ZERO, 0.72)
		trim.append(trim[0])
		canvas.draw_polyline(trim, Color("#efcb87"), 1.8, true)
		for i: int in 4:
			var corner := rim[i]*0.89
			canvas.draw_circle(corner, 2.5, Color("#ffe1a1"), true, -1, true)
	if kind == "dart":
		canvas.draw_set_transform(center, direction.angle(), Vector2.ONE)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-26, -13), Vector2(4, -17), Vector2(18, -8), Vector2(18, 9), Vector2(3, 14), Vector2(-26, 12)]), Color("#94806a"))
		canvas.draw_rect(Rect2(7, -7, 11, 13), Color("#221d2a"))
		return
	# Side-profile hound skull in bronze intaglio, with a split jaw and curled collar.
	var hound: PackedVector2Array = PackedVector2Array([Vector2(-22, 5), Vector2(-19, -3), Vector2(-23, -14), Vector2(-16, -11), Vector2(-12, -8), Vector2(-15, -18), Vector2(-7, -14), Vector2(-2, -9), Vector2(7, -8), Vector2(12, -4), Vector2(22, -1), Vector2(23, 2), Vector2(18, 4), Vector2(8, 3), Vector2(4, 5), Vector2(14, 7), Vector2(20, 5), Vector2(17, 9), Vector2(9, 10), Vector2(-1, 7), Vector2(-11, 11)])
	canvas.draw_colored_polygon(hound, tint)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-8, -4), Vector2(1, -5), Vector2(5, -3), Vector2(-1, 0), Vector2(-6, 0)]), Color("#322532"))
	canvas.draw_line(Vector2(19, 0), Vector2(22, 1), Color("#322532"), 2, true)
	canvas.draw_polyline(PackedVector2Array([Vector2(-15, 5), Vector2(-8, 2), Vector2(-4, 3), Vector2(-10, 6)]), tint.darkened(0.52), 1.5, true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(8, 2), Vector2(11, 2), Vector2(9, 6)]), tint.lightened(0.25))
	canvas.draw_arc(Vector2(-4, 1), 23, 0.42, 2.77, 20, tint, 1.3, true)
	for j: int in 8:
		var angle: float = TAU*j/8
		var p: Vector2 = Vector2(cos(angle)*41, sin(angle)*20)
		if ceremonial:
			canvas.draw_arc(p, 5.2, 0, PI, 12, Color("#d88a9e"), 1.5, true)
		canvas.draw_circle(p, 4, Color("#1a1721"), true, -1, true)


## Greek gold and verdigris bronze: a sunburst ringed with laurel, for Elysian marble.
func _paint_sunburst(canvas: Node2D, center: Vector2) -> void:
	var ink := Color("#10241f")
	var gold := Color("#d9a847")
	var ivory := Color("#f7e3a4")
	canvas.draw_set_transform(center, 0, Vector2.ONE)
	canvas.draw_colored_polygon(ChamberBuilder.diamond(Vector2.ZERO, 0.84), ink)
	canvas.draw_colored_polygon(ChamberBuilder.diamond(Vector2.ZERO, 0.79), gold)
	canvas.draw_colored_polygon(ChamberBuilder.diamond(Vector2.ZERO, 0.70), Color("#2c6154"))
	var trim := ChamberBuilder.diamond(Vector2.ZERO, 0.64)
	trim.append(trim[0])
	canvas.draw_polyline(trim, Color("#8fc4a4"), 1.3, true)
	for corner: Vector2 in ChamberBuilder.diamond(Vector2.ZERO, 0.745):
		canvas.draw_circle(corner, 2.6, ivory, true, -1, true)
	if kind == "dart":
		canvas.draw_set_transform(center, direction.angle(), Vector2.ONE)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-26, -12), Vector2(6, -14), Vector2(22, 0), Vector2(6, 14), Vector2(-26, 12)]), gold)
		canvas.draw_rect(Rect2(5, -6, 11, 12), ink)
		return
	# Everything round lies flat on the floor plane.
	canvas.draw_set_transform(center, 0, Vector2(1.0, StyxChamberData.HALF.y / StyxChamberData.HALF.x))
	for i: int in 16:
		var ray := Vector2.from_angle(TAU * i / 16.0)
		var reach := 33.0 if i % 2 == 0 else 24.0
		var half := ray.orthogonal() * 3.6
		canvas.draw_colored_polygon(PackedVector2Array([ray * 9.0 - half, ray * reach, ray * 9.0 + half]), gold if i % 2 == 0 else ivory)
	canvas.draw_circle(Vector2.ZERO, 12.0, ink, true, -1, true)
	canvas.draw_circle(Vector2.ZERO, 9.5, gold, true, -1, true)
	canvas.draw_circle(Vector2(-2, -2), 4.5, ivory, true, -1, true)
	# Two laurel boughs rise from the foot of the disc and stay open at its crown.
	for hand: float in [-1.0, 1.0]:
		for leaf: int in 6:
			var angle := PI * 0.5 + hand * (0.30 + leaf * 0.40)
			var at := Vector2.from_angle(angle) * 39.0
			var along := Vector2.from_angle(angle + hand * PI * 0.5) * 7.0
			var across := Vector2.from_angle(angle) * 3.2
			canvas.draw_colored_polygon(PackedVector2Array([at - along, at + across, at + along, at - across]), Color("#a8cf8e") if leaf % 2 == 0 else gold)
	canvas.draw_set_transform(center, 0, Vector2.ONE)
	for j: int in 8:
		var p := Vector2.from_angle(TAU*j/8.0) * Vector2(41, 20)
		canvas.draw_circle(p, 5.2, gold, true, -1, true)
		canvas.draw_circle(p, 3.4, ink, true, -1, true)
