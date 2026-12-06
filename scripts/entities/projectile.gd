class_name CombatProjectile
extends Area2D

const MORTAR_FLIGHT := 0.82
const MORTAR_RADIUS := 102.0
static var _hostile_orb: ImageTexture
static var _deflected_orb: ImageTexture

var kind: String = "enemy_orb"
var direction: Vector2 = Vector2.RIGHT
var damage: int = 12
var speed: float = 430.0
var source: Node2D
var friendly: bool = false
var target_point: Vector2
var warning: StyxAttackWarning
var windup_elapsed: float
var _origin: Vector2
var _clock: float = 0.0
var _distance: float = 0.0
var _phase: int = 0
var _pause_left: float = 0.0
var _hits: Dictionary = {}
var _range: float = 380.0
var flight_height: float = 12.0
var _arc_height: float = 0.0
var _spent: bool = false
var _hero: PlayerController


func configure(type: String, emitter: Node2D, heading: Vector2, power: int, flight_speed: float) -> void:
	kind = type
	source = emitter
	direction = heading.normalized()
	damage = power
	speed = flight_speed
	friendly = emitter is PlayerController


func _ready() -> void:
	add_to_group("projectiles")
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	_hero = get_tree().get_first_node_in_group("player") as PlayerController
	_origin = global_position
	collision_layer = 16 if friendly else 32
	collision_mask = 0
	monitoring = false
	var shape: CollisionShape2D = CollisionShape2D.new()
	var disc: CircleShape2D = CircleShape2D.new()
	disc.radius = 8.0
	shape.shape = disc
	add_child(shape)
	if kind == "chakram_special" and is_instance_valid(_hero):
		_range = _hero.config.special_range
	if kind in ["enemy_orb", "mortar_shell"]:
		prewarm_orbs()


static func prewarm_orbs() -> void:
	if _hostile_orb == null:
		_hostile_orb = _paint_orb(Color("#ff5393"))
		_deflected_orb = _paint_orb(Color("#ffb84d"))


## All shots in a volley share one painted cel and one draw command per orb.
static func _paint_orb(tint: Color) -> ImageTexture:
	var size_px := 64
	var img := Image.create_empty(size_px, size_px, false, Image.FORMAT_RGBA8)
	for y: int in size_px:
		for x: int in size_px:
			var p := (Vector2(x+0.5, y+0.5) - Vector2.ONE*32.0) * 0.5
			var r := p.length()
			var ink := Color(tint, 0.23 * (1.0-smoothstep(12.0,14.0,r)))
			ink.a = maxf(ink.a, 1.0-smoothstep(7.5,8.5,r))
			var glint := 1.0-smoothstep(3.0,3.8,p.distance_to(Vector2(2,-2)))
			img.set_pixel(x, y, ink.lerp(Color("#fff4d6"), glint))
	return ImageTexture.create_from_image(img)


func deflect(new_dir: Vector2, deflect_damage_mult: float = 2.5) -> bool:
	if friendly or _spent or new_dir.is_zero_approx():
		return false
	if is_instance_valid(warning):
		warning.dismiss()
		warning = null
	friendly = true
	source = _hero
	direction = new_dir.normalized()
	damage = maxi(1, roundi(damage * deflect_damage_mult))
	speed = maxf(640.0, speed * 1.15)
	collision_layer = 16
	kind = "seeking_arrow" if kind == "mortar_shell" else kind
	_clock = 0.0
	RunManager.deflects_landed += 1
	EventBus.projectile_deflected.emit(global_position, direction)
	EventBus.sfx_requested.emit("deflect_chime", global_position, 0.05)
	EventBus.vfx_requested.emit("deflect", global_position, direction, Color("#fff4b8"), 1.0)
	queue_redraw()
	return true


func _physics_process(dt: float) -> void:
	if _spent:
		return
	_clock += dt
	match kind:
		"mortar_shell":
			var t: float = minf(1.0, _clock / MORTAR_FLIGHT)
			global_position = _origin.lerp(target_point, t)
			_arc_height = sin(t * PI) * 145.0
			if is_instance_valid(warning):
				warning.charge((windup_elapsed + _clock) / (windup_elapsed + MORTAR_FLIGHT))
			if t >= 1.0:
				if is_instance_valid(warning):
					warning.impact()
					warning = null
				if is_instance_valid(_hero) and StyxAttackWarning.floor_distance(global_position, _hero.global_position) <= MORTAR_RADIUS:
					_hero.take_damage(damage, global_position.direction_to(_hero.global_position) * 320.0, "Ashen mortar")
				EventBus.vfx_requested.emit("explosion", global_position, Vector2.UP, Color("#ff8353"), 1.1)
				_retire()
		"chakram_special":
			_boomerang(dt)
		"blade_rift":
			global_position += direction * speed * dt
			_pierce(57.0, "cast")
			if fmod(_clock, 0.28) < dt:
				_hits.clear()
			if _clock > 2.4:
				_retire()
		_:
			if kind == "bloodstone" and is_instance_valid(_hero) and _hero.grants_deflect("cast"):
				_counter_projectiles(45.0)
			if kind == "seeking_arrow" and friendly:
				var prey: EnemyBase = _nearest_enemy()
				if prey != null:
					direction = direction.slerp(global_position.direction_to(prey.global_position), minf(1.0, dt * 5.0))
			_fly(dt)
	if kind != "enemy_orb":
		queue_redraw()


func _nearest_enemy() -> EnemyBase:
	var nearest: EnemyBase
	var best: float = 500.0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyBase = node as EnemyBase
		var distance: float = global_position.distance_to(foe.global_position)
		if distance < best and not foe.dead:
			best = distance
			nearest = foe
	return nearest


func _fly(dt: float) -> void:
	var dest: Vector2 = global_position + direction * speed * dt
	var mask: int = (9 if friendly else 5)
	if kind == "arrow_trap" and not friendly:
		mask = 13
	var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, dest, mask)
	ray.hit_from_inside = true
	var collision: Dictionary = get_world_2d().direct_space_state.intersect_ray(ray)
	if collision.is_empty():
		global_position = dest
		if _clock > (0.85 if kind == "bloodstone" else 3.5):
			_drop_stone()
			_retire()
		return
	global_position = collision.position
	var body: Node = collision.collider as Node
	if body is EnemyBase:
		var foe: EnemyBase = body as EnemyBase
		if friendly and is_instance_valid(_hero):
			var landed: bool = _hero.strike_enemy(foe, "cast", damage, direction * 180.0, global_position-direction*8.0)
			if kind == "bloodstone":
				if landed and not foe.dead:
					foe.lodge_stone(_hero.config.cast_lodge_duration)
				else:
					_drop_stone()
		else:
			foe.receive_hit(damage, direction * 180.0, global_position)
	elif body is PlayerController:
		(body as PlayerController).take_damage(damage, direction * 180.0, kind.replace("_", " ").capitalize())
	else:
		global_position -= direction * 12.0
		_drop_stone()
	_retire()


func _boomerang(dt: float) -> void:
	if not is_instance_valid(_hero):
		_retire()
		return
	if _phase == 0:
		var travel: float = minf(speed * dt, _range - _distance)
		var dest: Vector2 = global_position + direction * travel
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, dest, 1)
		var wall: Dictionary = get_world_2d().direct_space_state.intersect_ray(ray)
		global_position = dest if wall.is_empty() else Vector2(wall.position) - direction * 2.0
		_distance += travel
		if _distance >= _range or not wall.is_empty():
			_phase = 1
			_pause_left = 0.19
	elif _phase == 1:
		_pause_left -= dt
		if _pause_left <= 0.0:
			_phase = 2
			_hits.clear()
	else:
		direction = global_position.direction_to(_hero.global_position)
		global_position = global_position.move_toward(_hero.global_position, speed * 1.25 * dt)
		if global_position.distance_to(_hero.global_position) < 14.0:
			_hero.burst(global_position, 120.0, roundi(damage * 0.7), "special")
			_retire()
			return
	_pierce(37.0, "special")
	if _hero.grants_deflect("special"):
		_counter_projectiles(48.0)


func _counter_projectiles(radius: float) -> void:
	for node: Node in get_tree().get_nodes_in_group("projectiles"):
		var other: CombatProjectile = node as CombatProjectile
		if global_position.distance_to(other.global_position) < radius:
			other.deflect(direction)


func _pierce(radius: float, slot: String) -> void:
	if not is_instance_valid(_hero):
		return
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyBase = node as EnemyBase
		if not _hits.has(foe) and global_position.distance_to(foe.global_position) <= radius + foe.body_radius:
			_hits[foe] = true
			_hero.strike_enemy(foe, slot, damage, direction * 230.0, global_position-direction*8.0)
	for node: Node in get_tree().get_nodes_in_group("urns"):
		var urn: DestructibleUrn = node as DestructibleUrn
		if global_position.distance_to(urn.global_position) <= radius:
			urn.shatter()


func _drop_stone() -> void:
	if kind == "bloodstone":
		BloodstonePickup.drop(get_parent(), global_position)


func _retire() -> void:
	_spent = true
	queue_free()


static func show_ring(host: Node, center: Vector2, radius: float, tint: Color) -> void:
	var ring: Line2D = Line2D.new()
	ring.width = 2.4
	ring.default_color = Color(tint.r, tint.g, tint.b, minf(tint.a, 0.42))
	ring.closed = true
	ring.antialiased = true
	ring.z_as_relative = false
	ring.z_index = 2
	for i: int in 48:
		var p: Vector2 = Vector2.from_angle(TAU * i / 48.0) * radius
		ring.add_point(p * StyxAttackWarning.FLOOR_SCALE)
	host.add_child(ring)
	ring.global_position = center
	ring.scale = Vector2.ONE * 0.22
	var tw: Tween = ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, 0.20)
	tw.chain().tween_callback(ring.queue_free)


func _draw() -> void:
	var tint: Color = Color("#ffb84d") if friendly else Color("#ff5393")
	draw_set_transform(Vector2(0, -flight_height - _arc_height), direction.angle(), Vector2.ONE)
	match kind:
		"bloodstone":
			BloodstonePickup.draw_crystal(self, Vector2.ZERO, 1.1)
		"chakram_special", "blade_rift":
			draw_set_transform(Vector2(0, -22), _clock * 15, Vector2(1.0, 0.83))
			draw_arc(Vector2.ZERO, 28, 0, TAU, 36, Color("#1b1323"), 10, true)
			draw_arc(Vector2.ZERO, 27, 0, TAU, 36, tint, 4, true)
			for i: int in 5:
				var dir: Vector2 = Vector2.from_angle(TAU * i / 5.0)
				draw_colored_polygon(PackedVector2Array([dir.rotated(-0.25)*24, dir*37, dir.rotated(0.65)*21]), Color("#fff1c3"))
		"arrow_trap", "seeking_arrow":
			draw_line(Vector2(-26, 0), Vector2(3, 0), tint, 3, true)
			draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(-1, -5), Vector2(1, 0), Vector2(-1, 5)]), Color.WHITE)
		"enemy_orb", "mortar_shell":
			draw_texture_rect(_deflected_orb if friendly else _hostile_orb, Rect2(-16,-16,32,32), false)
		_:
			draw_circle(Vector2.ZERO, 14, Color(tint, 0.23), true, -1, true)
			draw_circle(Vector2.ZERO, 8, tint, true, -1, true)
			draw_circle(Vector2(2, -2), 3.5, Color("#fff4d6"), true, -1, true)
