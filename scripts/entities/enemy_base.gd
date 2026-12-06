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
## Speed and active seconds for each contact attack, shared by its warning.
const LUNGES := {
	"cinder_skull": Vector2(490, 0.16), "stygian_brute": Vector2(760, 0.26),
	"aegis_hoplite": Vector2(470, 0.22), "shade_stalker": Vector2(1180, 0.24),
	"fury_dash": Vector2(1220, 0.35), "triple_dash": Vector2(1220, 0.35)
}
const STATUS_COLORS: Dictionary = {"doom": Color("#fd5e82"), "jolted": Color("#ffd55a"), "exposed": Color("#b0e8ff"), "marked": Color("#99f67d"), "rupture": Color("#77dddc")}
const SEPARATION_RADIUS := 66.0
const DIRECTIONAL_ATTACK_SCALE := 0.82
var _separation_target := Vector2.ZERO
var _separation_velocity := Vector2.ZERO
var warning_edge := StyxAttackWarning.DEFAULT_EDGE
var hp: int
var max_hp: int
var _trail_hp: float
var _trail_hold: float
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
var _sight := PhysicsRayQueryParameters2D.new()
var _path_dir: Vector2
var _path_refresh: float = 0.0
var chamber: ChamberBuilder
var impact_tier: String = "light"
var _hold := CombatConfig.ImpactHold.new()
var _multi_frame_rig: bool
var _tiered_hit_flash: bool
var _skid_pending := false
var _warning: StyxAttackWarning
var navigation: Callable # (origin, destination) -> Vector2 direction


func _ready() -> void:
	add_to_group("enemies")
	if config == null:
		config = CombatConfig.new()
	var stats: Array = STATS[archetype]
	max_hp = roundi(int(stats[0]) * (1.35 if is_elite else 1.0))
	hp = max_hp
	_trail_hp = hp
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
	_multi_frame_rig = rig.has_method("get_animation_telemetry")
	_tiered_hit_flash = rig.get_method_argument_count(&"hit_flash") >= 2
	rig.head_socket.draw.connect(_draw_health)
	if chamber != null:
		rig.set_biome(chamber.biome_id)
	hero = get_tree().get_first_node_in_group("player") as PlayerController
	if is_instance_valid(hero):
		hero.threats.append(self)
	clock = 0.35 + RunManager.rng.randf_range(0.0, 0.3)


func _exit_tree() -> void:
	if is_instance_valid(hero):
		hero.threats.erase(self)


func hold_impact(seconds: float, displacement: Vector2) -> void:
	_hold.begin(seconds, displacement)


func _physics_process(dt: float) -> void:
	if dead:
		return
	if _hold.remaining > 0.0:
		_hold.advance(dt)
		rig.position = _hold.offset
		if _hold.remaining <= 0.0 and not _multi_frame_rig and rig.sprite != null:
			rig.sprite.z_as_relative = true
			rig.sprite.z_index = 0
		return
	var previous_mode := mode
	var had_stones := not stones.is_empty()
	elapsed += dt
	if _trail_hp > hp and archetype != "nyxara":
		_trail_hold -= dt
		if _trail_hold <= 0.0:
			_trail_hp = move_toward(_trail_hp, hp, max_hp * dt * 1.65)
			rig.head_socket.queue_redraw()
	_tick_effects(dt)
	if dead:
		return
	if not is_instance_valid(hero):
		hero = get_tree().get_first_node_in_group("player") as PlayerController
		if is_instance_valid(hero):
			hero.threats.append(self)
	velocity = Vector2.ZERO
	if stagger > 0.0:
		stagger -= dt
	elif is_instance_valid(hero) and hero.state != "dead":
		clock -= dt
		_brain(dt)
	velocity += impulse
	var initial_push: Vector2 = impulse
	if _skid_pending:
		_skid_pending = false
		EventBus.vfx_requested.emit("skid_dust", global_position, impulse.normalized(), Color("#d2ab89"), 1.0)
	move_and_slide()
	if is_instance_valid(chamber):
		var inside := chamber.clamp_to_interior(chamber.to_local(global_position), body_radius)
		var bounded := chamber.to_global(inside)
		if global_position.distance_squared_to(bounded) > 0.01:
			global_position = bounded
			impulse = Vector2.ZERO
	if initial_push.length() >= config.wall_slam_min_speed:
		for i: int in get_slide_collision_count():
			var contact: KinematicCollision2D = get_slide_collision(i)
			var body := contact.get_collider() as StaticBody2D
			var normal_speed := -initial_push.dot(contact.get_normal())
			if body != null and body.get_collision_layer_value(1) and normal_speed >= config.wall_slam_min_speed:
				var slam: int = roundi(config.wall_slam_base_damage * clampf(initial_push.length() / 520.0, 0.7, 2.0))
				impulse = Vector2.ZERO
				RunManager.wall_slams_landed += 1
				EventBus.wall_slam_triggered.emit(contact.get_position(), contact.get_normal(), slam)
				_apply_damage(slam, false, false, true, contact.get_normal())
				break
	impulse = impulse.move_toward(Vector2.ZERO, dt * 1380.0)
	if is_instance_valid(_warning):
		if mode == "windup":
			if pattern == "ashen_bombardier":
				_warning.follow_caster(global_position, locked_dir)
			elif pattern != "nova":
				_warning.follow_origin(_warning_origin())
			var total := duration + (CombatProjectile.MORTAR_FLIGHT if pattern == "ashen_bombardier" else 0.0)
			_warning.charge((duration - clock) / total)
		else:
			_cancel_warning()
	var stance := _art_stance()
	if not _multi_frame_rig and stance == "windup" and rig.windup_art == null:
		stance = "strike"
	rig.pose(velocity, facing, 1.0 if mode == "lunge" else 0.0, mode == "windup", dt, stance)
	if rig.sprite != null:
		var anticipation := mode == "windup" and (duration - clock < 0.055 or clock < 0.07)
		rig.sprite.self_modulate = Color(1.65, 1.24, 1.08) if anticipation else Color.WHITE
	if previous_mode != mode or mode == "nova" or had_stones:
		queue_redraw()


func _art_stance() -> String:
	if stagger > 0.0:
		return "recoil"
	match mode:
		"windup": return "windup"
		"lunge", "cast": return "strike"
		"recover":
			if archetype == "wraith_weaver" and clock > 0.80:
				return "strike"
	return "move" if velocity.length_squared() > 1.0 else "idle"


func _brain(dt: float) -> void:
	match mode:
		"pursue":
			var to_hero: Vector2 = hero.global_position - global_position
			var distance: float = to_hero.length()
			facing = to_hero.normalized()
			var ranged := archetype in ["wraith_weaver", "ashen_bombardier"]
			var sight := false
			if distance < reach and (clock <= 0.0 or ranged):
				var sight_mask := 1 if ranged or archetype == "nyxara" else 3
				_sight.from = global_position
				_sight.to = hero.global_position
				_sight.collision_mask = sight_mask
				sight = get_world_2d().direct_space_state.intersect_ray(_sight).is_empty()
			if clock <= 0.0 and distance < reach and sight:
				_choose_attack()
				return
			_path_refresh -= dt
			if _path_refresh <= 0.0:
				_path_refresh = 0.16
				_path_dir = navigation.call(global_position, hero.global_position) if navigation.is_valid() else facing
				_separation_target = _separation()
			var run_dir: Vector2 = _path_dir
			if ranged and sight:
				if distance < reach * 0.42:
					run_dir = -facing
				elif distance < reach * 0.8:
					run_dir = facing.orthogonal() * sin(elapsed * 1.7)
			_separation_velocity = _separation_velocity.move_toward(_separation_target, speed * 7.0 * dt)
			velocity = (run_dir * speed + _separation_velocity).limit_length(speed)
		"windup":
			if clock <= 0.0:
				_execute_attack()
				if is_instance_valid(_warning):
					_warning.impact()
					_warning = null
		"lunge":
			velocity = locked_dir * dash_speed
			if not did_hit and global_position.distance_to(hero.global_position) <= _contact_reach():
				did_hit = true
				hero.take_damage(attack_damage, locked_dir * 350.0, archetype.capitalize(), self)
			if clock <= 0.0:
				_end_lunge()
		"recover":
			if clock <= 0.0:
				mode = "pursue"
				clock = 0.18


func _separation() -> Vector2:
	var away := Vector2.ZERO
	for peer: EnemyBase in hero.threats:
		if peer == self or peer == null or peer.dead:
			continue
		var offset := global_position - peer.global_position
		var distance_sq := offset.length_squared()
		if distance_sq >= SEPARATION_RADIUS * SEPARATION_RADIUS:
			continue
		var distance := sqrt(distance_sq)
		var dir := offset / distance if distance > 0.001 else (Vector2.RIGHT if get_instance_id() < peer.get_instance_id() else Vector2.LEFT)
		away += dir * (1.0 - smoothstep(0.0, SEPARATION_RADIUS, distance))
	return away.limit_length(1.0) * speed


func _choose_attack() -> void:
	_telegraph(archetype, windup)


func _telegraph(attack_id: String, seconds: float, area_radius: float = 0.0) -> void:
	_cancel_warning()
	pattern = attack_id
	mode = "windup"
	clock = seconds
	duration = seconds
	locked_point = _floor_point(hero.global_position)
	locked_dir = global_position.direction_to(locked_point)
	if locked_dir.is_zero_approx():
		locked_dir = facing
	facing = locked_dir
	var warning_length := (reach + 20.0) * DIRECTIONAL_ATTACK_SCALE
	if LUNGES.has(pattern):
		var travel: Vector2 = LUNGES[pattern]
		warning_length = travel.x * DIRECTIONAL_ATTACK_SCALE * travel.y + _contact_reach()
	# Fan projectiles cross open water. Their warning resumes on the far bank
	# after the ground mesh clips the pit out of its surface.
	var blocker_mask := 1 if pattern == "fan" or pattern == "wraith_weaver" else 3
	did_hit = false
	EventBus.sfx_requested.emit("enemy_telegraph", global_position, 0.04)
	var shape := StyxAttackWarning.Shape.CONE
	var center := _warning_origin()
	var radius := warning_length
	var arc := 52.0 * DIRECTIONAL_ATTACK_SCALE
	match pattern:
		"ashen_bombardier":
			shape = StyxAttackWarning.Shape.DISC
			center = locked_point
			radius = CombatProjectile.MORTAR_RADIUS
		"shade_stalker", "fury_dash", "triple_dash":
			shape = StyxAttackWarning.Shape.LANE
		"spiral", "summon", "nova":
			shape = StyxAttackWarning.Shape.PHASE_SIGIL if pattern == "spiral" else StyxAttackWarning.Shape.DISC
			center = _floor_point(global_position)
			radius = area_radius if area_radius > 0 else 60.0
		"fan", "wraith_weaver":
			arc = rad_to_deg((1.12 if pattern == "fan" else 0.52) * DIRECTIONAL_ATTACK_SCALE)
	_warning = StyxAttackWarning.paint(self, chamber, center, locked_dir, shape, maxf(3.0, radius), _contact_reach(), arc, telegraph_color(), warning_edge, blocker_mask)
	if pattern == "ashen_bombardier":
		_warning.follow_caster(global_position, locked_dir)


func _cancel_warning() -> void:
	if is_instance_valid(_warning):
		_warning.dismiss()
		_warning = null


func _floor_point(at: Vector2, radius: float = 2.0) -> Vector2:
	if not is_instance_valid(chamber):
		return at
	return chamber.to_global(chamber.nearest_floor(chamber.to_local(at), true, radius))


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
			if is_instance_valid(_warning):
				_warning.release_caster()
			shell.warning = _warning
			shell.windup_elapsed = duration
			_warning = null
			_recover(1.3)
		"cinder_skull", "stygian_brute", "aegis_hoplite", "shade_stalker":
			_lunge()


func _lunge() -> void:
	var travel: Vector2 = LUNGES[pattern]
	mode = "lunge"
	dash_speed = travel.x
	clock = travel.y * DIRECTIONAL_ATTACK_SCALE
	did_hit = false


func _contact_reach() -> float:
	return (body_radius + 33.0) * DIRECTIONAL_ATTACK_SCALE


func _end_lunge() -> void:
	_recover(0.65 if archetype != "stygian_brute" else 1.0)


func _recover(seconds: float) -> void:
	mode = "recover"
	clock = seconds


func _warning_origin() -> Vector2:
	return global_position


func _shot_floor_origin(heading: Vector2) -> Vector2:
	return global_position + heading * 9.0


func _shot(kind: String, heading: Vector2, rate: float) -> CombatProjectile:
	var shot: CombatProjectile = CombatProjectile.new()
	shot.configure(kind, self, heading, attack_damage, rate)
	shot.position = (get_parent() as Node2D).to_local(_shot_floor_origin(heading))
	get_parent().add_child(shot)
	return shot


func _fan(count: int, spread: float, rate: float) -> void:
	spread *= DIRECTIONAL_ATTACK_SCALE
	for i: int in count:
		var angle: float = lerpf(-spread * 0.5, spread * 0.5, float(i) / maxf(1, count - 1))
		_shot("enemy_orb", locked_dir.rotated(angle), rate)


func receive_hit(amount: int, knockback: Vector2, origin: Vector2, crit: bool = false, backstab: bool = false, tier: String = "light", attacker: PlayerController = null) -> bool:
	if dead or invulnerable or amount <= 0:
		return false
	if archetype == "aegis_hoplite" and mode != "recover" and facing.dot(global_position.direction_to(origin)) > 0.34:
		EventBus.sfx_requested.emit("deflect_chime", global_position, 0.04)
		EventBus.vfx_requested.emit("deflect", global_position, facing, Color("#efce8d"), 0.65)
		CombatProjectile.show_ring(get_parent(), global_position + facing * 15, 32, Color("#f6d496"))
		return false
	var had_armor: bool = armor > 0
	var recoil := knockback if not knockback.is_zero_approx() else origin.direction_to(global_position)
	_apply_damage(amount, crit, backstab, false, recoil, tier, attacker)
	if not dead and not invulnerable and armor == 0:
		var finisher := crit or tier == "finisher"
		impulse = knockback * (1.45 if finisher else 1.0)
		_skid_pending = finisher and not impulse.is_zero_approx()
		if archetype != "nyxara":
			stagger = 0.28 if had_armor else 0.12
			if mode in ["windup", "lunge"]:
				_cancel_warning()
				_recover(0.20)
	return true


func _apply_damage(amount: int, crit: bool, backstab: bool, wall: bool, recoil: Vector2 = Vector2.ZERO, tier: String = "light", attacker: PlayerController = null) -> void:
	if dead or invulnerable:
		return
	var absorb: int = mini(armor, amount)
	armor -= absorb
	var actual: int = mini(hp - _minimum_health(), amount - absorb)
	hp -= actual
	if actual > 0:
		_trail_hold = 0.14
	var recoil_tier := 3 if crit or tier == "finisher" else (2 if wall or tier == "heavy" else 1)
	rig.set_meta(&"hit_tier", recoil_tier)
	if _tiered_hit_flash:
		rig.call(&"hit_flash", recoil, recoil_tier)
	else:
		rig.hit_flash(recoil)
	if not _multi_frame_rig and rig.sprite != null:
		rig.sprite.z_as_relative = false
		rig.sprite.z_index = 46
	rig.pose(velocity, facing, 0.0, false, 0.0, "recoil")
	rig.head_socket.queue_redraw()
	RunManager.total_damage_dealt += actual + absorb
	if crit:
		RunManager.crits_landed += 1
	var kind := "finisher" if tier == "finisher" else "normal"
	if wall:
		kind = "wall_slam"
	elif crit:
		kind = "crit"
	elif backstab:
		kind = "backstab"
	impact_tier = tier
	if hp <= 0:
		impact_tier = "kill"
	elif crit:
		impact_tier = "crit"
	elif wall:
		impact_tier = "wall_slam"
	var seconds := config.impact_duration(impact_tier)
	var direction := recoil.normalized() if not recoil.is_zero_approx() else -facing
	hold_impact(seconds, direction * clampf(amount * 0.08, 2.4, 6.0))
	if is_instance_valid(attacker):
		attacker.hold_impact(seconds, -direction * 1.8)
	EventBus.hitstop_requested.emit(seconds, clampf(float(amount) / 80.0, 0.15, 1.0))
	EventBus.enemy_damaged.emit(self, actual + absorb, crit, backstab, wall)
	EventBus.damage_number_requested.emit(global_position + Vector2.UP * 65, actual + absorb, kind, Color("#ffd87d") if crit or absorb > 0 else Color.WHITE)
	EventBus.camera_trauma_requested.emit(clampf(amount / 180.0, 0.1, 0.7), direction)
	var cue := "hit_crit" if crit else ("hit_heavy" if amount >= 38 else "hit_light")
	EventBus.sfx_requested.emit("wall_slam" if wall else cue, global_position, 0.06)
	var contact := global_position + Vector2.UP * (rig.height * 0.37) - direction * body_radius * 0.72
	EventBus.vfx_requested.emit("hit_spark", contact, direction, Color("#ffcc8f"), 0.95)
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
	_cancel_warning()
	EventBus.sfx_requested.emit("enemy_death", global_position, 0.1)
	for time_left: float in stones:
		BloodstonePickup.drop(get_parent(), global_position + Vector2.from_angle(time_left) * 10)
	stones.clear()
	RunManager.total_kills += 1
	EventBus.enemy_killed.emit(self, global_position, archetype)
	EventBus.decal_requested.emit("blood", global_position, facing.angle(), Color("#742340"))
	remove_from_group("enemies")
	if rig.flash > 0.0 and rig.sprite != null:
		# Remove the combat body immediately. Its final hit can still register
		# on screen while the banishment effect starts at the same feet.
		rig.head_socket.hide()
		rig.reparent(get_parent(), true)
		var release := rig.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
		release.tween_property(rig, "modulate:a", 0.0, StyxActorRig.ENEMY_FLASH_TIME)
		release.tween_callback(rig.queue_free)
	queue_free()


func lodge_stone(seconds: float) -> void:
	stones.append(seconds)


func apply_status(id: String, power: int) -> void:
	if dead or not STATUS_COLORS.has(id):
		return
	var stacks: int = mini(3, int((statuses.get(id, {}) as Dictionary).get("stacks", 0)) + 1)
	statuses[id] = {"ttl": 1.05 if id == "doom" else 4.0, "power": maxi(5, roundi(power * 0.33)) * stacks, "stacks": stacks, "pulse": 0.5}
	rig.head_socket.queue_redraw()
	EventBus.status_applied.emit(self, id, stacks, STATUS_COLORS[id])


func consume_status(id: String) -> int:
	var power: int = int((statuses.get(id, {}) as Dictionary).get("power", 0))
	statuses.erase(id)
	rig.head_socket.queue_redraw()
	return power


func _tick_effects(dt: float) -> void:
	for i: int in range(stones.size()-1, -1, -1):
		stones[i] -= dt
		if stones[i] <= 0.0:
			stones.remove_at(i)
			BloodstonePickup.drop(get_parent(), global_position)
	if statuses.is_empty():
		return
	for id: String in STATUS_COLORS:
		if not statuses.has(id):
			continue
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
	return Color("#ff3b5c")


func _draw() -> void:
	for i: int in stones.size():
		var angle: float = elapsed * 2.4 + TAU*i/stones.size()
		BloodstonePickup.draw_crystal(self, Vector2(cos(angle)*26, -60+sin(angle)*9), 0.65)


func _draw_health() -> void:
	var head := rig.head_socket
	if archetype != "nyxara" and (hp < max_hp or is_elite):
		head.draw_rect(Rect2(-22, -10, 44, 7), Color("#140e1b"))
		head.draw_rect(Rect2(-20, -9, 40.0 * _trail_hp / max_hp, 5), Color("#fff1da"))
		head.draw_rect(Rect2(-20, -9, 40.0 * hp / max_hp, 5), Color("#ed3153"))
		head.draw_rect(Rect2(-20, -9, 40.0 * hp / max_hp, 1.5), Color("#ff8b89"))
		if armor > 0:
			head.draw_rect(Rect2(-22, -14, 44, 4), Color("#100e19"))
			head.draw_rect(Rect2(-20, -13, 40.0 * armor / max_armor, 2), Color("#ffd172"))
	var index: int = 0
	for id: String in statuses:
		head.draw_circle(Vector2(-18 + index * 10, -20.0), 4, STATUS_COLORS[id], true, -1, true)
		index += 1
