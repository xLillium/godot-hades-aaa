class_name EnemyBase
extends CharacterBody2D

@export_enum("cinder_skull", "stygian_brute", "wraith_weaver", "aegis_hoplite", "ashen_bombardier", "shade_stalker") var archetype: String = "cinder_skull"
@export var is_elite: bool = false
@export var config: CombatConfig
const STATS: Dictionary = {
	"cinder_skull": [62, 305.0, 68.0, 0.32, 9],
	"stygian_brute": [175, 154.0, 182.0, 0.78, 20],
	"wraith_weaver": [90, 190.0, 480.0, 0.65, 12],
	"aegis_hoplite": [145, 158.0, 105.0, 0.56, 16],
	"ashen_bombardier": [100, 145.0, 560.0, 0.70, 18],
	"shade_stalker": [98, 256.0, 280.0, 0.46, 14],
	"nyxara": [1800, 230.0, 565.0, 0.64, 18]
}
const STATUS_COLORS: Dictionary = {"doom": Color("#fd5e82"), "jolted": Color("#ffd55a"), "exposed": Color("#b0e8ff"), "marked": Color("#99f67d"), "rupture": Color("#77dddc")}
var hp: int
var max_hp: int
var armor: int
var max_armor: int
var body_radius: float = 19.0
var facing: Vector2 = Vector2.RIGHT
var statuses: Dictionary = {}
var stones: Array[float] = []
var dead: bool = false
var invulnerable: bool = false
var mode: String = "pursue"
var pattern: String = ""
var clock: float = 0.0
var duration: float = 0.0
var elapsed: float = 0.0
var locked_dir: Vector2 = Vector2.RIGHT
var locked_point: Vector2
var hero: PlayerController
var rig: StyxActorRig
var impulse: Vector2
var stagger: float = 0.0
var attack_damage: int
var speed: float
var reach: float
var windup: float
var dash_speed: float
var did_hit: bool
var _path_dir: Vector2
var _path_refresh: float = 0.0
var navigation: Callable # (origin, destination) -> Vector2 direction


func _ready() -> void:
	add_to_group("enemies")
	if config == null:
		config = CombatConfig.new()
	var stats: Array = STATS[archetype]
	max_hp = roundi(int(stats[0]) * (1.35 if is_elite else 1.0))
	hp = max_hp
	max_armor = roundi(max_hp * 0.58) if is_elite else 0
	armor = max_armor
	speed = float(stats[1])
	reach = float(stats[2])
	windup = float(stats[3])
	attack_damage = int(stats[4])
	body_radius = 30.0 if archetype in ["stygian_brute", "nyxara"] else 18.0
	collision_layer = 8
	collision_mask = 11
	motion_mode = MOTION_MODE_FLOATING
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = body_radius
	shape.shape = circle
	add_child(shape)
	rig = StyxActorRig.new()
	rig.identity = archetype
	add_child(rig)
	hero = get_tree().get_first_node_in_group("player") as PlayerController
	clock = 0.35 + RunManager.rng.randf_range(0.0, 0.3)


func _physics_process(dt: float) -> void:
	if dead:
		return
	elapsed += dt
	_tick_effects(dt)
	if dead:
		return
	if not is_instance_valid(hero):
		hero = get_tree().get_first_node_in_group("player") as PlayerController
	velocity = Vector2.ZERO
	if stagger > 0.0:
		stagger -= dt
	elif is_instance_valid(hero) and hero.state != "dead":
		clock -= dt
		_brain(dt)
	velocity += impulse
	var initial_push: Vector2 = impulse
	move_and_slide()
	if initial_push.length() >= config.wall_slam_min_speed:
		for i: int in get_slide_collision_count():
			var contact: KinematicCollision2D = get_slide_collision(i)
			var body: CollisionObject2D = contact.get_collider() as CollisionObject2D
			if body != null and body.get_collision_layer_value(1) and initial_push.dot(contact.get_normal()) < -40.0:
				var slam: int = roundi(config.wall_slam_base_damage * clampf(initial_push.length() / 520.0, 0.7, 2.0))
				impulse = Vector2.ZERO
				RunManager.wall_slams_landed += 1
				EventBus.sfx_requested.emit("wall_slam", global_position, 0.05)
				EventBus.wall_slam_triggered.emit(global_position, contact.get_normal(), slam)
				EventBus.vfx_requested.emit("wall_slam", global_position, contact.get_normal(), Color("#ffcd84"), 1.3)
				CombatProjectile.show_ring(get_parent(), global_position, 92, Color("#ffd799"))
				EventBus.hitstop_requested.emit(config.hitstop_heavy, 0.8)
				_apply_damage(slam, false, false, true)
				break
	impulse = impulse.move_toward(Vector2.ZERO, dt * 1380.0)
	rig.pose(velocity, facing, 1.0 if mode == "lunge" else 0.0, mode == "windup", dt)
	queue_redraw()


func _brain(dt: float) -> void:
	match mode:
		"pursue":
			var to_hero: Vector2 = hero.global_position - global_position
			var distance: float = to_hero.length()
			facing = to_hero.normalized()
			var sight_mask: int = 1 if archetype in ["wraith_weaver","ashen_bombardier","nyxara"] else 3
			var sight: bool = get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, hero.global_position, sight_mask)).is_empty()
			if clock <= 0.0 and distance < reach and sight:
				_choose_attack()
				return
			_path_refresh -= dt
			if _path_refresh <= 0.0:
				_path_refresh = 0.16
				_path_dir = navigation.call(global_position, hero.global_position) if navigation.is_valid() else facing
			var run_dir: Vector2 = _path_dir
			if archetype in ["wraith_weaver","ashen_bombardier"] and sight:
				if distance < reach * 0.42:
					run_dir = -facing
				elif distance < reach * 0.8:
					run_dir = facing.orthogonal() * sin(elapsed * 1.7)
			velocity = run_dir * speed
		"windup":
			if clock <= 0.0:
				_execute_attack()
		"lunge":
			velocity = locked_dir * dash_speed
			if not did_hit and global_position.distance_to(hero.global_position) <= body_radius + 33.0:
				did_hit = true
				hero.take_damage(attack_damage, locked_dir * 350.0, archetype.capitalize())
			if clock <= 0.0:
				_end_lunge()
		"recover":
			if clock <= 0.0:
				mode = "pursue"
				clock = 0.18


func _choose_attack() -> void:
	_telegraph(archetype, windup)


func _telegraph(attack_id: String, seconds: float) -> void:
	pattern = attack_id
	mode = "windup"
	clock = seconds
	duration = seconds
	locked_point = hero.global_position
	locked_dir = global_position.direction_to(locked_point)
	if locked_dir.is_zero_approx():
		locked_dir = facing
	facing = locked_dir
	did_hit = false
	EventBus.sfx_requested.emit("enemy_telegraph", global_position, 0.04)
	EventBus.vfx_requested.emit("telegraph", global_position, locked_dir, telegraph_color(), 0.75)


func _execute_attack() -> void:
	if statuses.has("jolted"):
		_apply_damage(consume_status("jolted"), false, false, false)
		if dead:
			return
	match pattern:
		"wraith_weaver":
			_fan(3, 0.52, 460)
			_recover(1.0)
		"ashen_bombardier":
			var shell: CombatProjectile = _shot("mortar_shell", locked_dir, 0)
			shell.target_point = locked_point
			_recover(1.3)
		"cinder_skull":
			_lunge(490.0, 0.16)
		"stygian_brute":
			_lunge(760.0, 0.26)
		"aegis_hoplite":
			_lunge(470.0, 0.22)
		"shade_stalker":
			_lunge(1180.0, 0.24)


func _lunge(rate: float, length_sec: float) -> void:
	mode = "lunge"
	dash_speed = rate
	clock = length_sec
	did_hit = false


func _end_lunge() -> void:
	_recover(0.65 if archetype != "stygian_brute" else 1.0)


func _recover(seconds: float) -> void:
	mode = "recover"
	clock = seconds


func _shot(kind: String, heading: Vector2, rate: float) -> CombatProjectile:
	var shot: CombatProjectile = CombatProjectile.new()
	shot.configure(kind, self, heading, attack_damage, rate)
	shot.position = position + heading * 9.0
	get_parent().add_child(shot)
	return shot


func _fan(count: int, spread: float, rate: float) -> void:
	for i: int in count:
		var angle: float = lerpf(-spread * 0.5, spread * 0.5, float(i) / maxf(1, count - 1))
		_shot("enemy_orb", locked_dir.rotated(angle), rate)


func receive_hit(amount: int, knockback: Vector2, origin: Vector2, crit: bool = false, backstab: bool = false) -> bool:
	if dead or invulnerable or amount <= 0:
		return false
	if archetype == "aegis_hoplite" and mode != "recover" and facing.dot(global_position.direction_to(origin)) > 0.34:
		EventBus.sfx_requested.emit("deflect_chime", global_position, 0.04)
		EventBus.vfx_requested.emit("deflect", global_position, facing, Color("#efce8d"), 0.65)
		CombatProjectile.show_ring(get_parent(), global_position + facing * 15, 32, Color("#f6d496"))
		return false
	var had_armor: bool = armor > 0
	_apply_damage(amount, crit, backstab, false)
	if not dead and not invulnerable and armor == 0:
		impulse = knockback
		if archetype != "nyxara":
			stagger = 0.28 if had_armor else 0.12
			if mode in ["windup", "lunge"]:
				_recover(0.20)
	return true


func _apply_damage(amount: int, crit: bool, backstab: bool, wall: bool) -> void:
	if dead or invulnerable:
		return
	var absorb: int = mini(armor, amount)
	armor -= absorb
	var actual: int = mini(hp - _minimum_health(), amount - absorb)
	hp -= actual
	rig.hit_flash()
	RunManager.total_damage_dealt += actual + absorb
	if crit:
		RunManager.crits_landed += 1
	var kind: String = "wall_slam" if wall else ("crit" if crit else ("backstab" if backstab else "normal"))
	EventBus.enemy_damaged.emit(self, actual + absorb, crit, backstab, wall)
	EventBus.damage_number_requested.emit(global_position + Vector2.UP * 65, actual + absorb, kind, Color("#ffd87d") if crit or absorb > 0 else Color.WHITE)
	EventBus.camera_trauma_requested.emit(clampf(amount / 180.0, 0.1, 0.7), -facing)
	EventBus.sfx_requested.emit("hit_heavy" if amount >= 38 else "hit_light", global_position, 0.1)
	EventBus.vfx_requested.emit("hit_spark", global_position + Vector2.UP * 34, -facing, Color("#ffcc8f"), 0.95)
	_health_changed()
	if hp <= 0:
		die()


func _health_changed() -> void:
	pass


func _minimum_health() -> int:
	return 0


func die() -> void:
	if dead:
		return
	dead = true
	EventBus.sfx_requested.emit("enemy_death", global_position, 0.1)
	for time_left: float in stones:
		BloodstonePickup.drop(get_parent(), global_position + Vector2.from_angle(time_left) * 10)
	stones.clear()
	RunManager.total_kills += 1
	EventBus.enemy_killed.emit(self, global_position, archetype)
	EventBus.decal_requested.emit("blood", global_position, facing.angle(), Color("#742340"))
	remove_from_group("enemies")
	queue_free()


func lodge_stone(seconds: float) -> void:
	stones.append(seconds)


func apply_status(id: String, power: int) -> void:
	if dead or not STATUS_COLORS.has(id):
		return
	var stacks: int = mini(3, int((statuses.get(id, {}) as Dictionary).get("stacks", 0)) + 1)
	statuses[id] = {"ttl": 1.05 if id == "doom" else 4.0, "power": maxi(5, roundi(power * 0.33)) * stacks, "stacks": stacks, "pulse": 0.5}
	EventBus.status_applied.emit(self, id, stacks, STATUS_COLORS[id])


func consume_status(id: String) -> int:
	var power: int = int((statuses.get(id, {}) as Dictionary).get("power", 0))
	statuses.erase(id)
	return power


func _tick_effects(dt: float) -> void:
	for i: int in range(stones.size()-1, -1, -1):
		stones[i] -= dt
		if stones[i] <= 0.0:
			stones.remove_at(i)
			BloodstonePickup.drop(get_parent(), global_position)
	for id: String in statuses.keys():
		var entry: Dictionary = statuses[id]
		entry.ttl = float(entry.ttl) - dt
		if id == "rupture" and velocity.length() > 30.0:
			entry.pulse = float(entry.pulse) - dt
			if float(entry.pulse) <= 0.0:
				entry.pulse = 0.5
				_apply_damage(int(entry.power), false, false, false)
		if float(entry.ttl) <= 0.0:
			var power: int = consume_status(id)
			if id == "doom":
				_apply_damage(power, false, false, false)


func telegraph_color() -> Color:
	return Color("#ba75ff") if archetype in ["shade_stalker","nyxara"] else Color("#ff7a56")


func _draw() -> void:
	if mode == "windup":
		_draw_warning()
	if hp < max_hp or is_elite:
		var y: float = -120.0 * rig.stature
		draw_rect(Rect2(-25, y, 50, 5), Color("#100e19"))
		draw_rect(Rect2(-24, y+1, 48.0*hp/max_hp, 3), Color("#e85d74"))
		if armor > 0:
			draw_rect(Rect2(-25, y-7, 50, 5), Color("#100e19"))
			draw_rect(Rect2(-24, y-6, 48.0*armor/max_armor, 3), Color("#ffd172"))
	for i: int in stones.size():
		var angle: float = elapsed * 2.4 + TAU*i/stones.size()
		BloodstonePickup.draw_crystal(self, Vector2(cos(angle)*26, -60+sin(angle)*9), 0.65)
	var index: int = 0
	for id: String in statuses:
		draw_circle(Vector2(-18 + index * 10, -105.0*rig.stature), 4, STATUS_COLORS[id], true, -1, true)
		index += 1


func _draw_warning() -> void:
	var tint: Color = telegraph_color()
	var progress: float = 1.0 - clampf(clock / maxf(duration, 0.01), 0.0, 1.0)
	if pattern == "ashen_bombardier":
		var point: Vector2 = to_local(locked_point)
		draw_circle(point, 102, Color(tint, 0.14))
		draw_arc(point, 102, 0, TAU, 52, tint, 2, true)
		draw_arc(point, 102.0*(1.0-progress)+3.0, 0, TAU, 52, Color("#ffe4c5"), 2, true)
	elif pattern in ["fan", "wraith_weaver", "spiral", "nova", "summon"]:
		draw_arc(Vector2.ZERO, 34+progress*28, 0, TAU, 44, tint, 3, true)
		if pattern in ["fan", "wraith_weaver"]:
			for i: int in 5:
				draw_line(Vector2.ZERO, locked_dir.rotated((i-2)*0.15)*175, tint, 1.3, true)
		if pattern == "nova":
			draw_arc(Vector2.ZERO, 375, 0, TAU, 80, Color(tint, 0.55), 2, true)
	else:
		var normal: Vector2 = locked_dir.orthogonal()*21.0
		var length_px: float = 445.0 if archetype == "nyxara" else reach + 20
		var end: Vector2 = locked_dir * length_px
		draw_colored_polygon(PackedVector2Array([-normal, end-normal, end+normal, normal]), Color(tint, 0.16+0.12*progress))
		draw_line(-normal, end-normal, tint, 2, true)
		draw_line(normal, end+normal, tint, 2, true)
		draw_line(end-normal, end+locked_dir*12, tint, 2, true)
		draw_line(end+normal, end+locked_dir*12, tint, 2, true)
