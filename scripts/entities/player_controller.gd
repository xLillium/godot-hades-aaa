class_name PlayerController
extends CharacterBody2D

@export var config: CombatConfig
@export var minor_call_damage: int = 72
@export var greater_call_damage: int = 190
@export var call_radius: float = 270.0
@export var greater_call_iframes: float = 1.4
@export var body_radius: float = 16.0
@export_range(0.0, 1.0) var first_step_speed_fraction: float = 0.48
@export var release_friction_scale: float = 3.0

## Override with (hero, enemy, slot, base_damage, impulse) -> Dictionary.
## Result keys: damage, knockback, crit, backstab, statuses (Array of String).
var damage_resolver: Callable
var status_resolver: Callable # (enemy, status_id, final_damage)
var aim: Vector2 = Vector2.RIGHT
var state: String = "idle"
var bloodstones: int = 1
var wrath: float = 0.0
var dash_charges: int = 2
var max_charges: int = 2
var rig: StyxActorRig
var _scripted: bool = false
var _move_input: Vector2
var _aim_world: Vector2
var _script_actions: Dictionary = {}
var _buffer: Dictionary = {}
var _pad_aim: bool = false
var _step_time: float = 0.0
var _iframes: float = 0.0
var _dash_time: float = 0.0
var _dash_dir: Vector2
var _last_floor: Vector2
var _recharge: float = 0.0
var _ghost_time: float = 0.0
var _ghosts: Array[Dictionary] = []
var _combo: int = 0
var _combo_window: float = 0.0
var _windup: float
var _active: float
var _recovery: float
var _reach: float
var _arc: float
var _lunge: float
var _power: int
var _swing_dir: Vector2
var _touched: Dictionary = {}
var _dash_contacts: Dictionary = {}
var _push: Vector2
var _probe: PhysicsShapeQueryParameters2D
var _special_lock: float = 0.0
const ACTIONS: Array[String] = ["dash", "attack", "special", "cast", "call_wrath", "interact"]


func _ready() -> void:
	add_to_group("player")
	CombatProjectile.prewarm_orbs()
	if config == null:
		config = CombatConfig.new()
	collision_layer = 4
	collision_mask = 3
	motion_mode = MOTION_MODE_FLOATING
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = body_radius
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.shape = circle
	add_child(shape)
	_probe = PhysicsShapeQueryParameters2D.new()
	_probe.shape = circle
	_probe.collision_mask = 3
	_probe.exclude = [get_rid()]
	rig = StyxActorRig.new()
	rig.identity = "kaelen"
	add_child(rig)
	_refresh_room_lighting()
	max_charges = SaveManager.get_dash_charge_count()
	dash_charges = max_charges
	bloodstones = RunManager.max_bloodstones
	_last_floor = global_position
	publish_meters()


func publish_meters() -> void:
	EventBus.player_dash_changed.emit(dash_charges, max_charges, 1.0 - _recharge / config.dash_cooldown)
	EventBus.player_bloodstones_changed.emit(bloodstones, RunManager.max_bloodstones)
	EventBus.player_wrath_changed.emit(wrath, 100.0, floori(wrath / 25.0))
	EventBus.player_health_changed.emit(RunManager.current_hp, RunManager.max_hp, float(RunManager.current_hp))


func enter_room(where: Vector2, new_life: bool) -> void:
	global_position = where
	collision_mask = 3
	velocity = Vector2.ZERO
	_push = Vector2.ZERO
	_last_floor = where
	# A new chamber accepts a fresh button press while held movement continues.
	_script_actions.clear()
	rig.position = Vector2.ZERO
	rig.impact_frames = 0
	rig.pose(Vector2.ZERO, aim, 0.0, false, 0.0)
	_refresh_room_lighting()
	state = "idle"
	_dash_time = 0.0
	_iframes = 0.0
	_combo_window = 0.0
	_buffer.clear()
	_ghosts.clear()
	queue_redraw()
	_touched.clear()
	_dash_contacts.clear()
	_special_lock = 0.0
	max_charges = SaveManager.get_dash_charge_count()
	dash_charges = max_charges
	_recharge = 0.0
	bloodstones = RunManager.max_bloodstones
	if new_life:
		wrath = 0.0
	publish_meters()


func _refresh_room_lighting() -> void:
	var room := get_parent().get_parent() as ChamberBuilder
	if room != null:
		rig.set_biome(room.biome_id)


func set_scripted_input(move_vec: Vector2, aim_world: Vector2, actions: Dictionary) -> void:
	_scripted = true
	_move_input = move_vec.limit_length()
	_aim_world = aim_world
	for action: String in ACTIONS:
		if bool(actions.get(action, false)) and not bool(_script_actions.get(action, false)):
			_buffer[action] = config.input_buffer_sec
	_script_actions = actions.duplicate()


func clear_scripted_input() -> void:
	_scripted = false
	_move_input = Vector2.ZERO
	_buffer.clear()
	_script_actions.clear()


func _input(event: InputEvent) -> void:
	capture_input(event)


func capture_input(event: InputEvent) -> void:
	if _scripted:
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_pad_aim = false
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.2):
		_pad_aim = true
	for action: String in ACTIONS:
		if event.is_action_pressed(action):
			_buffer[action] = config.input_buffer_sec


func _read_aim() -> void:
	if _scripted:
		var script_dir: Vector2 = global_position.direction_to(_aim_world)
		if script_dir != Vector2.ZERO:
			aim = script_dir
		return
	_move_input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var stick: Vector2 = Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if _pad_aim:
		if stick.length() > 0.2:
			aim = stick.normalized()
		elif _move_input.length() > 0.2:
			aim = _move_input.normalized()
		if stick.length() > 0.2 and bool((SaveManager.data.get("settings", {}) as Dictionary).get("aim_assist", true)):
			var best: float = cos(deg_to_rad(config.aim_magnetism_cone_deg))
			var lock_dir: Vector2 = aim
			for entity: Node in get_tree().get_nodes_in_group("enemies"):
				var offset: Vector2 = (entity as Node2D).global_position - global_position
				var dot: float = aim.dot(offset.normalized())
				if dot > best and offset.length() <= config.aim_magnetism_range:
					best = dot
					lock_dir = offset.normalized()
			aim = aim.slerp(lock_dir, 0.25)
	elif get_local_mouse_position().length_squared() > 1.0:
		aim = global_position.direction_to(get_global_mouse_position())

## Render-aligned sweep makes even a frame between 120 Hz physics ticks responsive.


func _process(delta: float) -> void:
	if state == "dead":
		return
	_read_aim()
	var had_stroke := _is_melee() or not _ghosts.is_empty()
	var remaining: float = minf(delta, 0.1)
	while remaining > 0.00001:
		var step: float = minf(remaining, 1.0 / 120.0)
		_tick(step)
		remaining -= step
		if not can_process():
			break
	var stance := state
	var look := _swing_dir if _is_melee() else (_dash_dir if state == "dash" else aim)
	var extension := 0.0
	if _is_melee():
		# Anticipate, plant through the damage window, then unwind in recovery.
		var plant := smoothstep(_windup * 0.67, _windup + _active * 0.24, _step_time)
		var recoil := smoothstep(_windup + _active, _windup + _active + _recovery, _step_time)
		extension = plant * (1.0 - recoil * 0.80)
		if _step_time < _windup:
			stance = "windup"
		elif _step_time <= _windup + _active or rig.impact_frames > 0:
			stance = "strike"
		else:
			stance = "recover"
	rig.pose(velocity, look, extension, stance == "windup", delta, stance)
	if had_stroke or _is_melee() or not _ghosts.is_empty():
		queue_redraw()


func _tick(dt: float) -> void:
	_iframes = maxf(0.0, _iframes - dt)
	_combo_window = maxf(0.0, _combo_window - dt)
	_special_lock = maxf(0.0, _special_lock - dt)
	if dash_charges < max_charges:
		# The recharge pip is sixteen pixels tall. A half-pixel change is visible.
		var old_step := ceili(32.0 * _recharge / config.dash_cooldown)
		_recharge -= dt
		var replenished := _recharge <= 0.0
		if replenished:
			dash_charges += 1
			_recharge = config.dash_cooldown if dash_charges < max_charges else 0.0
		if replenished or old_step != ceili(32.0 * _recharge / config.dash_cooldown):
			EventBus.player_dash_changed.emit(dash_charges, max_charges, 1.0 - _recharge / config.dash_cooldown)
	for action: String in ACTIONS:
		if _buffer.has(action):
			if _consume(action):
				_buffer.erase(action)
			else:
				var ttl: float = float(_buffer[action]) - dt
				if ttl <= 0.0:
					_buffer.erase(action)
				else:
					_buffer[action] = ttl
	var desired: Vector2 = _move_input * Vector2(1.0, config.iso_y_scale) * config.move_speed
	_step_time += dt
	var speed: Vector2 = desired
	if _dash_time > 0.0:
		speed = _dash_dir * config.dash_speed
		if state == "dash_strike" and _step_time <= _windup + _active:
			_sweep()
		_ghost_time -= dt
		if _ghost_time <= 0.0:
			_ghost_time = config.dash_ghost_interval
			var ghost_pose := Transform2D.IDENTITY
			var ghost_art: Texture2D
			if rig.sprite != null:
				ghost_pose = rig.transform * rig.sprite.transform
				if rig.sprite.flip_h:
					ghost_pose.x = -ghost_pose.x
				ghost_art = rig.sprite.texture
			_ghosts.append({"at": global_position, "life": 0.18, "pose": ghost_pose, "art": ghost_art})
			EventBus.vfx_requested.emit("dash_ghost", global_position, _dash_dir, Color("#ae7bfa"), 1.0)
		if grants_deflect("dash"):
			_deflect_near(90.0, _dash_dir)
		if not RunManager.get_slot_boon("dash").is_empty():
			for node: Node in get_tree().get_nodes_in_group("enemies"):
				var foe: EnemyBase = node as EnemyBase
				if not _dash_contacts.has(foe) and global_position.distance_to(foe.global_position) < foe.body_radius+43.0:
					_dash_contacts[foe] = true
					strike_enemy(foe,"dash", 6, _dash_dir*175.0)
	elif _is_melee():
		speed = desired * 0.32
		if _step_time >= _windup and _step_time < _windup + _active:
			speed += _swing_dir * _lunge
			_sweep()
		elif _step_time >= _windup + _active + _recovery:
			state = "idle"
	elif state != "idle":
		speed *= 0.35
		if _step_time >= _recovery:
			state = "idle"
	if state == "idle":
		if not speed.is_zero_approx() and velocity.dot(speed) <= 0.0:
			velocity = speed * first_step_speed_fraction
		var rate: float = config.friction * release_friction_scale if desired.is_zero_approx() else config.acceleration
		velocity = velocity.move_toward(speed, dt * rate)
	else:
		velocity = speed
	var travel: Vector2 = (velocity + _push) * dt
	_push = _push.move_toward(Vector2.ZERO, dt * 2200.0)
	if travel.length_squared() > 0.0:
		var contact: KinematicCollision2D = move_and_collide(travel)
		if contact != null:
			var slide: Vector2 = contact.get_remainder().slide(contact.get_normal())
			if slide.length_squared() > 0.00001:
				move_and_collide(slide)
	if _dash_time > 0.0:
		_dash_time -= dt
		if _dash_time <= 0.0:
			_finish_dash()
	for i: int in range(_ghosts.size() - 1, -1, -1):
		_ghosts[i]["life"] = float(_ghosts[i]["life"]) - dt
		if float(_ghosts[i]["life"]) <= 0.0:
			_ghosts.remove_at(i)


func _consume(action: String) -> bool:
	if action == "dash" and dash_charges > 0 and _dash_time <= 0.0:
		_dash_dir = (_move_input * Vector2(1, config.iso_y_scale)).normalized() if _move_input != Vector2.ZERO else aim
		_last_floor = global_position
		_dash_contacts.clear()
		state = "dash"
		rig.pose(velocity, _dash_dir, 0.0, false, 0.0, "dash")
		dash_charges -= 1
		if _recharge <= 0.0:
			_recharge = config.dash_cooldown
		EventBus.player_dash_changed.emit(dash_charges, max_charges, 1.0 - _recharge / config.dash_cooldown)
		collision_mask = 1
		_dash_time = config.dash_duration
		_iframes = maxf(_iframes, config.dash_iframe_duration)
		_ghost_time = 0.0
		var dash_tint: Color = _slot_tint("dash", Color("#9a6bff"))
		EventBus.sfx_requested.emit("dash_whoosh", global_position, 0.04)
		EventBus.vfx_requested.emit("dash_burst", global_position, _dash_dir, dash_tint, 1.0)
		EventBus.decal_requested.emit("dash_trail", global_position, _dash_dir.angle(), dash_tint)
		return true
	if action == "attack" and (state == "idle" or state == "dash"):
		_start_swing(state == "dash")
		return true
	if state != "idle":
		return false
	match action:
		"special":
			if _special_lock > 0.0:
				return false
			_special_lock = config.special_cooldown
			_throw("chakram_special", config.special_damage, 940.0)
			_recovery = config.special_cooldown * 0.72
		"cast":
			if bloodstones == 0:
				return false
			bloodstones -= 1
			EventBus.player_bloodstones_changed.emit(bloodstones, RunManager.max_bloodstones)
			_throw("bloodstone", config.cast_damage, config.cast_speed)
			_recovery = 0.16
		"call_wrath":
			if wrath < 25.0:
				return false
			var greater: bool = wrath >= 100.0
			add_wrath(-100.0 if greater else -25.0)
			var radius: float = call_radius * (1.8 if greater else 1.0)
			if greater:
				_iframes = greater_call_iframes
			EventBus.sfx_requested.emit("call_wrath", global_position, 0.02)
			burst(global_position, radius, greater_call_damage if greater else minor_call_damage, "call")
			_recovery = 0.24
		"interact":
			var nearest: ChamberInteractable = nearby_interactable()
			if nearest != null:
				nearest.activate(self)
			return true
		_:
			return false
	state = action
	_step_time = 0.0
	return true


func nearby_interactable() -> ChamberInteractable:
	var best: ChamberInteractable
	var distance: float = 112.0
	for node: Node in get_tree().get_nodes_in_group("interactables"):
		var obj: ChamberInteractable = node as ChamberInteractable
		var d: float = global_position.distance_to(obj.global_position)
		if obj.unlocked and not obj.is_queued_for_deletion() and d < distance:
			distance = d
			best = obj
	return best


func _valid_floor(point: Vector2) -> bool:
	_probe.transform = Transform2D(0.0, point)
	return get_world_2d().direct_space_state.intersect_shape(_probe, 1).is_empty()


func _finish_dash() -> void:
	if not _valid_floor(global_position):
		var landing: Vector2 = _last_floor
		var found: bool = false
		for ring: int in range(1, 21):
			for i: int in 24:
				var offset: Vector2 = _dash_dir.rotated(TAU * i / 24.0) * (ring * 8.0)
				var candidate: Vector2 = global_position + offset
				if _valid_floor(candidate) and not test_move(global_transform, offset):
					landing = candidate
					found = true
					break
			if found:
				break
		var correction: Vector2 = global_position - landing
		global_position = landing
		rig.position = correction
		create_tween().tween_property(rig, "position", Vector2.ZERO, 0.065)
	collision_mask = 3
	if state == "dash":
		state = "idle"
	velocity = Vector2.ZERO


func _start_swing(dash_strike: bool) -> void:
	if not dash_strike:
		_combo = 1 if _combo_window <= 0.0 else _combo % 3 + 1
	state = "dash_strike" if dash_strike else "hit%d" % _combo
	var prefix: String = "hit%d_" % (1 if dash_strike else _combo)
	_windup = 0.0 if dash_strike else float(config.get(prefix + "windup"))
	_active = float(config.get(prefix + "active"))
	_recovery = float(config.get(prefix + "recovery"))
	_combo_window = config.combo_reset_window + _windup + _active + _recovery
	_reach = config.dash_strike_range if dash_strike else float(config.get(prefix + "range"))
	_arc = config.dash_strike_arc_deg if dash_strike else float(config.get(prefix + "arc_deg"))
	_lunge = float(config.get(prefix + "lunge"))
	_power = config.dash_strike_damage if dash_strike else int(config.get(prefix + "damage"))
	_swing_dir = aim
	_step_time = 0.0
	_touched.clear()
	rig.impact_frames = 0
	rig.pose(velocity, _swing_dir, 0.0, not dash_strike, 0.0, "strike" if dash_strike else "windup")
	var slash_id: String = "dash_strike" if dash_strike else "slash_%d" % _combo
	var slash_tint: Color = _slot_tint("attack", Color("#ff8a34"))
	EventBus.sfx_requested.emit("blade_swing_%d" % (1 if dash_strike else _combo), global_position, 0.06)
	EventBus.vfx_requested.emit(slash_id, global_position + _swing_dir * 38.0, _swing_dir, slash_tint, (_reach / 138.0) * (1.22 if _combo == 3 and not dash_strike else 1.05))


func _slot_tint(slot: String, fallback: Color) -> Color:
	var boon: BoonData = RunManager.get_slot_boon(slot).get("boon") as BoonData
	if boon != null:
		return boon.accent_color
	return fallback


func _is_melee() -> bool:
	return state.begins_with("hit") or state == "dash_strike"


func _sweep() -> void:
	for group: String in ["enemies", "urns"]:
		for node: Node in get_tree().get_nodes_in_group(group):
			var target: Node2D = node as Node2D
			var offset: Vector2 = target.global_position - global_position
			if _touched.has(target) or offset.length() > _reach or absf(_swing_dir.angle_to(offset)) > deg_to_rad(_arc * 0.5):
				continue
			if not clear_path_to(target.global_position):
				continue
			_touched[target] = true
			if target is EnemyBase:
				strike_enemy(target as EnemyBase, "attack", _power, _swing_dir * (config.hit3_knockback if state == "hit3" else 260.0))
			elif target is DestructibleUrn:
				(target as DestructibleUrn).shatter()
	if grants_deflect("attack"):
		_deflect_near(_reach, _swing_dir)


func clear_path_to(point: Vector2) -> bool:
	var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, point, 1)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func grants_deflect(slot: String) -> bool:
	var boon: BoonData = RunManager.get_slot_boon(slot).get("boon") as BoonData
	return boon != null and boon.grants_deflect


func _deflect_near(radius: float, heading: Vector2) -> void:
	for node: Node in get_tree().get_nodes_in_group("projectiles"):
		var shot: CombatProjectile = node as CombatProjectile
		if global_position.distance_to(shot.global_position) <= radius:
			shot.deflect(heading)


func _throw(kind: String, damage: int, speed: float) -> void:
	EventBus.sfx_requested.emit("cast_fire" if kind == "bloodstone" else "special_throw", global_position, 0.06)
	var shot: CombatProjectile = CombatProjectile.new()
	shot.configure(kind, self, aim, damage, speed)
	shot.position = position
	get_parent().add_child(shot)


func burst(center: Vector2, radius: float, damage: int, slot: String) -> void:
	EventBus.vfx_requested.emit("nova", center, Vector2.UP, Color("#ffdf88"), radius / 120.0)
	CombatProjectile.show_ring(get_parent(), center, radius, Color("#ffe39c"))
	if grants_deflect(slot):
		for node: Node in get_tree().get_nodes_in_group("projectiles"):
			var projectile: CombatProjectile = node as CombatProjectile
			if center.distance_to(projectile.global_position) <= radius:
				projectile.deflect(center.direction_to(projectile.global_position))
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyBase = node as EnemyBase
		if center.distance_to(foe.global_position) <= radius:
			strike_enemy(foe, slot, damage, center.direction_to(foe.global_position) * 465.0, center)


func strike_enemy(enemy: EnemyBase, slot: String, base: int, impulse: Vector2, impact_origin: Vector2 = Vector2.INF) -> bool:
	if enemy.dead:
		return false
	var origin: Vector2 = global_position if impact_origin == Vector2.INF else impact_origin
	var hit: Dictionary
	if damage_resolver.is_valid():
		hit = damage_resolver.call(self, enemy, slot, base, impulse)
	else:
		hit = _resolve_damage(enemy, slot, base, impulse, origin)
	var amount: int = int(hit.get("damage", base))
	var landed: bool = enemy.receive_hit(amount, hit.get("knockback", impulse), origin, bool(hit.get("crit", false)), bool(hit.get("backstab", false)))
	if landed:
		if slot == "attack" and _is_melee():
			rig.impact_frames = 2
		add_wrath(2.0 + amount * 0.035)
		for status: String in hit.get("statuses", []):
			if status_resolver.is_valid():
				status_resolver.call(enemy, status, amount)
			else:
				enemy.apply_status(status, amount)
		var freeze: float = config.hitstop_light
		if state == "hit3" or bool(hit.get("crit", false)):
			freeze = config.hitstop_finisher_crit
		elif slot in ["special", "call"]:
			freeze = config.hitstop_heavy
		EventBus.hitstop_requested.emit(freeze, float(amount) / 80.0)
	return landed


func _resolve_damage(enemy: EnemyBase, slot: String, base: int, impulse: Vector2, origin: Vector2) -> Dictionary:
	var bonus: float = 0.0
	var flat: float = 0.0
	var chance: float = 0.0
	var push_mult: float = 1.0
	var statuses: Array[String] = []
	for entry: Dictionary in RunManager.active_boons:
		var boon: BoonData = entry.get("boon") as BoonData
		if boon == null or boon.slot not in [slot, "passive", "duo"]:
			continue
		var rarity: float = float({"Rare": 1.25, "Epic": 1.5, "Heroic": 1.75}.get(entry.get("rarity", "Common"), 1.0))
		var scale_value: float = rarity + (int(entry.get("level", 1)) - 1) * boon.pom_scaling_factor
		bonus += boon.base_damage_bonus_pct * scale_value
		flat += boon.base_flat_effect_value * scale_value
		chance += boon.base_crit_chance * scale_value
		push_mult *= boon.base_knockback_mult
		if not boon.status_effect_id.is_empty():
			statuses.append(boon.status_effect_id)
		if boon.duo_mechanic_tag == "merciful_end" and enemy.statuses.has("doom") and grants_deflect(slot):
			flat += enemy.consume_status("doom")
	var back: bool = enemy.facing.dot(enemy.global_position.direction_to(origin)) < -0.5
	if back:
		bonus += SaveManager.get_backstab_bonus_mult()
	if slot in ["attack", "special"] and not enemy.stones.is_empty():
		bonus += SaveManager.get_boiling_blood_bonus_mult()
	if enemy.statuses.has("exposed") and back:
		bonus += 0.5
	if enemy.statuses.has("marked"):
		chance += 0.3
	var crit: bool = RunManager.rng.randf() < chance
	return {"damage": roundi((base * (1.0 + bonus) + flat) * (3.0 if crit else 1.0)), "knockback": impulse * push_mult, "crit": crit, "backstab": back, "statuses": statuses}


func take_damage(amount: int, knockback: Vector2, source_name: String) -> void:
	if _iframes > 0.0 or state == "dead" or amount <= 0:
		return
	var before: int = RunManager.current_hp
	RunManager.current_hp = maxi(0, before - amount)
	_push = knockback
	_iframes = 0.32
	rig.hit_flash()
	EventBus.hitstop_requested.emit(config.hitstop_heavy if amount >= 18 else config.hitstop_light, 0.42)
	EventBus.player_health_changed.emit(RunManager.current_hp, RunManager.max_hp, float(before))
	EventBus.camera_trauma_requested.emit(0.36, knockback.normalized())
	EventBus.sfx_requested.emit("player_hurt", global_position, 0.05)
	add_wrath(amount * 0.5)
	if RunManager.current_hp == 0:
		if RunManager.death_defiances_left > 0:
			RunManager.death_defiances_left -= 1
			EventBus.player_death_defiance_changed.emit(RunManager.death_defiances_left, RunManager.death_defiances_max)
			EventBus.player_death_defiance_triggered.emit(global_position)
			RunManager.heal_player(ceili(RunManager.max_hp * 0.5))
			_iframes = 1.6
			burst(global_position, 240.0, 65, "call")
		else:
			state = "dead"
			_ghosts.clear()
			queue_redraw()
			EventBus.player_died.emit(source_name)
			if RunManager.in_run:
				RunManager.finish_run(false, source_name)


func add_wrath(amount: float) -> void:
	wrath = clampf(wrath + amount, 0.0, 100.0)
	EventBus.player_wrath_changed.emit(wrath, 100.0, floori(wrath / 25.0))


func recover_stone() -> void:
	bloodstones = mini(RunManager.max_bloodstones, bloodstones + 1)
	EventBus.player_bloodstones_changed.emit(bloodstones, RunManager.max_bloodstones)


func repel_from(center: Vector2, strength: float) -> void:
	_push = center.direction_to(global_position) * strength


func get_state_snapshot() -> Dictionary:
	return {"state": state, "position": global_position, "velocity": velocity, "aim": aim, "combo": _combo, "dash_charges": dash_charges, "iframes": _iframes, "bloodstones": bloodstones, "wrath": wrath, "hp": RunManager.current_hp}


func _draw() -> void:
	for ghost: Dictionary in _ghosts:
		var foot: Vector2 = to_local(ghost.at)
		var art: Texture2D = ghost.art
		if art != null:
			var pose: Transform2D = ghost.pose
			pose.origin += foot
			draw_set_transform_matrix(pose)
			var size_px := art.get_size()
			draw_texture_rect(art, Rect2(-size_px.x*0.5, 10.0-size_px.y, size_px.x, size_px.y), false, Color(0.79, 0.48, 1.0, float(ghost.life)*3.2))
			continue
		draw_set_transform(foot, 0.0, Vector2(0.43, 1.0))
		var tint: Color = Color(0.54, 0.32, 0.86, float(ghost.life) * 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-30, 0), Vector2(-18, -45), Vector2(-28, -73), Vector2(-6, -94), Vector2(12, -94), Vector2(28, -72), Vector2(16, -40), Vector2(27, 0), Vector2(1, -17)]), tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _is_melee() and _step_time >= _windup and _step_time <= _windup + _active:
		var t: float = clampf((_step_time - _windup) / _active, 0.0, 1.0)
		var half: float = deg_to_rad(_arc * 0.5)
		var lead: float = _swing_dir.angle() + lerpf(-half, half, 1.0 - t if state == "hit2" else t)
		var tail: float = lead + (1.0 if state == "hit2" else -1.0) * half
		draw_arc(Vector2(0, -29), _reach * 0.82, tail, lead, 30, Color("#ff9037cf"), 11, true)
		draw_arc(Vector2(0, -29), _reach * 0.84, tail, lead, 30, Color("#fff4d2"), 4, true)
