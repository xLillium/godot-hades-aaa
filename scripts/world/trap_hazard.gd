class_name TrapHazard
extends Area2D

@export_enum("spikes","dart") var kind: String = "spikes"
@export var anticipation: float = 0.45
@export var damage: int = 22
var direction: Vector2 = Vector2.RIGHT
var frenzy: bool = false
var state: String = "idle"
var clock: float = 0.0
var hits: Dictionary = {}


func _ready() -> void:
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
	EventBus.sfx_requested.emit("enemy_telegraph", global_position, 0.02)


func _physics_process(dt: float) -> void:
	clock -= dt
	match state:
		"idle":
			if frenzy or has_overlapping_bodies():
				arm()
		"arming":
			if clock <= 0.0:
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
	queue_redraw()


func _draw() -> void:
	var hot: bool = state in ["arming","live"]
	var tint: Color = Color("#b27651") if not hot else Color("#ff6779").lerp(Color("#fff0be"), 0.5+0.5*cos(clock*32))
	var rim: PackedVector2Array = ChamberBuilder.diamond(Vector2.ZERO, 0.82)
	draw_colored_polygon(rim, Color("#181722"))
	draw_colored_polygon(ChamberBuilder.diamond(Vector2.ZERO, 0.77), tint.darkened(0.25))
	draw_colored_polygon(ChamberBuilder.diamond(Vector2.ZERO, 0.66), Color("#51384c") if hot else Color("#58463f"))
	if kind == "dart":
		draw_set_transform(Vector2.ZERO, direction.angle(), Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([Vector2(-26, -13), Vector2(4, -17), Vector2(18, -8), Vector2(18, 9), Vector2(3, 14), Vector2(-26, 12)]), Color("#94806a"))
		draw_rect(Rect2(7, -7, 11, 13), Color("#221d2a"))
		if hot:
			draw_line(Vector2(18, 0), Vector2(520, 0), Color(tint, 0.7), 2, true)
		return
	# Side-profile hound skull in bronze intaglio, with a split jaw and curled collar.
	var hound: PackedVector2Array = PackedVector2Array([Vector2(-22, 5), Vector2(-19, -3), Vector2(-23, -14), Vector2(-16, -11), Vector2(-12, -8), Vector2(-15, -18), Vector2(-7, -14), Vector2(-2, -9), Vector2(7, -8), Vector2(12, -4), Vector2(22, -1), Vector2(23, 2), Vector2(18, 4), Vector2(8, 3), Vector2(4, 5), Vector2(14, 7), Vector2(20, 5), Vector2(17, 9), Vector2(9, 10), Vector2(-1, 7), Vector2(-11, 11)])
	draw_colored_polygon(hound, tint)
	draw_colored_polygon(PackedVector2Array([Vector2(-8, -4), Vector2(1, -5), Vector2(5, -3), Vector2(-1, 0), Vector2(-6, 0)]), Color("#322532"))
	draw_line(Vector2(19, 0), Vector2(22, 1), Color("#322532"), 2, true)
	draw_polyline(PackedVector2Array([Vector2(-15, 5), Vector2(-8, 2), Vector2(-4, 3), Vector2(-10, 6)]), tint.darkened(0.52), 1.5, true)
	draw_colored_polygon(PackedVector2Array([Vector2(8, 2), Vector2(11, 2), Vector2(9, 6)]), tint.lightened(0.25))
	draw_arc(Vector2(-4, 1), 23, 0.42, 2.77, 20, tint, 1.3, true)
	for j: int in 8:
		var angle: float = TAU*j/8
		var p: Vector2 = Vector2(cos(angle)*41, sin(angle)*20)
		draw_circle(p, 4, Color("#1a1721"), true, -1, true)
		if state == "live":
			draw_colored_polygon(PackedVector2Array([p+Vector2(-5, 0), p+Vector2(2, -40), p+Vector2(6, 0)]), Color("#e8aca9"))
			draw_line(p+Vector2(2, -40), p+Vector2(-3, 0), Color.WHITE, 1.6, true)
