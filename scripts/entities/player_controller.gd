class_name PlayerController
extends CharacterBody2D

## Sample each authored segment against the physical swing clock. The rig's
## breathing, cloth, hit recoil and transforms still advance in real seconds.
class PlayerRig extends StyxActorRig:
	var segment_seconds := 0.0
	var segment_elapsed := 0.0

	func _advance_clip(delta: float, speed: float) -> void:
		if segment_seconds <= 0.0 or _want_sub.is_empty() or not _clips.has(_want_clip):
			super._advance_clip(delta, speed)
			return
		var clip: Dictionary = _clips[_want_clip]
		var segments: Vector2i = clip["segs"]
		var frames: Array = clip["frames"]
		var cells := segments.x
		if _want_sub == "strike":
			cells = segments.y
		elif _want_sub == "recover":
			cells = frames.size() - segments.x - segments.y
		var target_frame := clampf(segment_elapsed / segment_seconds, 0.0, 1.0) * maxi(1, cells)
		var previous := _seg_phase if _clip_name == _want_clip and _subphase == _want_sub else 0.0
		super._advance_clip(maxf(0.0, target_frame - previous) / float(clip["fps"]), speed)

	# World-space sprint samples and the wind ribbon are both pooled by VfxManager.
	func _step_trail(_delta: float) -> void:
		pass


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
var rig: PlayerRig
const FOOT_SORT_BIAS := Vector2(0, 6)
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
var _last_ribbon_point: Vector2
var _corner_nudges: int = 0
var _thrust_carry: Vector2
var _landing_offset: Vector2
var _hold := CombatConfig.ImpactHold.new()
var _multi_frame_rig: bool
var _actor_root: Node
var _interactables: Array[ChamberInteractable] = []
var _urns: Array[DestructibleUrn] = []
var _projectiles: Array[CombatProjectile] = []
var _sight := PhysicsRayQueryParameters2D.new()
var _slash_pending: bool
var threats: Array[EnemyBase] = []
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
const ACTIONS: Array[String] = ["dash", "call_wrath", "special", "cast", "attack", "interact"]


func _ready() -> void:
	add_to_group("player")
	set_process(false)
	Input.use_accumulated_input = false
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
	# Let Kaelen win near-ties at the feet while taller foreground props still occlude him.
	y_sort_enabled = true
	var sort_anchor := Node2D.new()
	sort_anchor.position = FOOT_SORT_BIAS
	add_child(sort_anchor)
	rig = PlayerRig.new()
	rig.identity = "kaelen"
	rig.position = -FOOT_SORT_BIAS
	sort_anchor.add_child(rig)
	_multi_frame_rig = rig.has_method("get_animation_telemetry")
	_sight.collision_mask = 1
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


func teleport_to(where: Vector2) -> void:
	global_position = where
	_last_ribbon_point = where
	get_tree().call_group("vfx_manager", "clear_dash_trail")


func enter_room(where: Vector2, new_life: bool) -> void:
	teleport_to(where)
	collision_mask = 3
	velocity = Vector2.ZERO
	_push = Vector2.ZERO
	_last_floor = where
	# A new chamber accepts a fresh button press while held movement continues.
	_script_actions.clear()
	rig.position = -FOOT_SORT_BIAS
	rig.impact_frames = 0
	if not _multi_frame_rig and rig.sprite != null:
		rig.sprite.z_as_relative = true
		rig.sprite.z_index = 0
	rig.pose(Vector2.ZERO, aim, 0.0, false, 0.0, "idle")
	_refresh_room_lighting()
	state = "idle"
	_dash_time = 0.0
	_iframes = 0.0
	_combo_window = 0.0
	_buffer.clear()
	_hold.remaining = 0.0
	_hold.offset = Vector2.ZERO
	_landing_offset = Vector2.ZERO
	_thrust_carry = Vector2.ZERO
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
	var parent := get_parent()
	if parent != _actor_root:
		if is_instance_valid(_actor_root):
			_actor_root.child_entered_tree.disconnect(_actor_entered)
			_actor_root.child_exiting_tree.disconnect(_actor_exited)
		_actor_root = parent
		_interactables.clear()
		_urns.clear()
		_projectiles.clear()
		for child: Node in parent.get_children():
			_actor_entered(child)
		parent.child_entered_tree.connect(_actor_entered)
		parent.child_exiting_tree.connect(_actor_exited)
	var room := parent.get_parent() as ChamberBuilder
	if room != null:
		rig.set_biome(room.biome_id)


func _actor_entered(actor: Node) -> void:
	if actor is ChamberInteractable:
		_interactables.append(actor)
	elif actor is DestructibleUrn:
		_urns.append(actor)
	elif actor is CombatProjectile:
		_projectiles.append(actor)


func _actor_exited(actor: Node) -> void:
	if actor is ChamberInteractable:
		_interactables.erase(actor)
	elif actor is DestructibleUrn:
		_urns.erase(actor)
	elif actor is CombatProjectile:
		_projectiles.erase(actor)


func set_scripted_input(move_vec: Vector2, aim_world: Vector2, actions: Dictionary) -> void:
	_scripted = true
	_move_input = move_vec.limit_length()
	if _move_input != Vector2.ZERO and velocity.dot(_move_input) <= 0.0:
		set_process(true)
	_aim_world = aim_world
	for action: String in ACTIONS:
		if bool(actions.get(action, false)) and not bool(_script_actions.get(action, false)):
			_buffer[action] = config.input_buffer_sec
			set_process(true)
		_script_actions[action] = bool(actions.get(action, false))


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
	if event is InputEventJoypadMotion or event is InputEventKey:
		set_process(true)
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_pad_aim = false
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > config.stick_deadzone):
		_pad_aim = true
	for action: String in ACTIONS:
		if event.is_action_pressed(action):
			_buffer[action] = config.input_buffer_sec
			set_process(true)


func _stick(left: StringName, right: StringName, up: StringName, down: StringName) -> Vector2:
	var raw := Input.get_vector(left, right, up, down, 0.0)
	var scaled := inverse_lerp(config.stick_deadzone, 1.0, raw.length())
	return raw.normalized() * pow(maxf(0.0, scaled), config.stick_exponent)


func _read_aim() -> void:
	var direction: Vector2
	if _scripted:
		direction = global_position.direction_to(_aim_world)
	else:
		_move_input = _stick("move_left", "move_right", "move_up", "move_down")
		if _pad_aim:
			direction = _stick("aim_left", "aim_right", "aim_up", "aim_down").normalized()
			if direction == Vector2.ZERO:
				direction = _move_input.normalized()
		else:
			direction = global_position.direction_to(get_global_mouse_position())
	if direction == Vector2.ZERO:
		return
	aim = direction
	if threats.is_empty() or not SaveManager.data.settings.get("aim_assist", true):
		return
	var threshold := cos(deg_to_rad(config.aim_magnetism_cone_deg))
	var best := 0.0
	for foe: EnemyBase in threats:
		var offset := foe.global_position - global_position
		var distance := offset.length()
		if foe.dead or distance < 1.0 or distance >= config.aim_magnetism_range:
			continue
		var toward := offset / distance
		var alignment := direction.dot(toward)
		var weight := inverse_lerp(threshold, 1.0, alignment) * (1.0 - distance / config.aim_magnetism_range)
		if weight > best:
			best = weight
			aim = direction.slerp(toward, weight * (0.25 if _pad_aim else 0.12))


## An input can arrive between two physics ticks on a fast display. Present its
## first pose now; the next fixed tick owns movement, collision and expenditure.
func _process(_dt: float) -> void:
	set_process(false)
	if state == "dead" or _hold.remaining > 0.0:
		return
	_read_aim()
	for action: String in ACTIONS:
		if not _buffer.has(action) or not _can_start(action):
			continue
		var stance := action
		var winding := false
		if action == "attack":
			var thrust := state == "dash"
			winding = not thrust
			stance = "dash_strike" if thrust else "hit%d" % (1 if _combo_window <= 0.0 else _combo % 3 + 1)
			if not _multi_frame_rig:
				stance = "strike" if thrust else "windup"
		elif action == "call_wrath":
			stance = "cast"
		elif action == "interact":
			return
		var look := _move_input.normalized() if action == "dash" and _move_input != Vector2.ZERO else aim
		rig.pose(velocity, look, 0.0, winding, 0.0, stance)
		return
	if state == "idle" and _move_input != Vector2.ZERO and velocity.dot(_move_input) <= 0.0:
		var step := _move_input * Vector2(1.0, config.iso_y_scale) * config.move_speed * first_step_speed_fraction
		rig.position = _landing_offset - FOOT_SORT_BIAS + step / float(Engine.physics_ticks_per_second)
		rig.pose(step, aim, 0.0, false, 0.0, "run")


func _physics_process(dt: float) -> void:
	set_process(false)
	if state == "dead":
		rig.pose(Vector2.ZERO, aim, 0.0, false, dt, "dead")
		return
	_read_aim()
	var held := _hold.remaining > 0.0
	_process_buffer(dt, held)
	if held:
		_hold.advance(dt)
		if _hold.remaining <= 0.0 and not _multi_frame_rig and rig.sprite != null:
			rig.sprite.z_as_relative = true
			rig.sprite.z_index = 0
	else:
		_tick(dt)
	_landing_offset = _landing_offset.move_toward(Vector2.ZERO, dt * 2200.0)
	rig.position = _landing_offset - FOOT_SORT_BIAS + _hold.offset
	if not held:
		_pose(dt)


func _pose(dt: float) -> void:
	var stance := state
	var melee := _is_melee()
	var winding := melee and _step_time < _windup
	var look := _swing_dir if melee else (_dash_dir if state == "dash" else aim)
	var extension := 0.0
	if melee:
		var plant := smoothstep(_windup * 0.67, _windup + _active * 0.24, _step_time)
		var recoil := smoothstep(_windup + _active, _windup + _active + _recovery, _step_time)
		extension = plant * (1.0 - recoil * 0.80)
		# The rig resolves these segments against the current hit1/2/3 or dash_strike clip.
		if winding:
			stance = "windup"
			rig.segment_seconds = _windup
			rig.segment_elapsed = _step_time
		elif _step_time < _windup + _active:
			stance = "strike"
			rig.segment_seconds = _active
			rig.segment_elapsed = _step_time - _windup
		else:
			stance = "recover"
			rig.segment_seconds = _recovery
			rig.segment_elapsed = _step_time - _windup - _active
	elif state == "idle":
		stance = "run" if velocity.length_squared() > 1.0 else "idle"
	elif state == "call_wrath":
		stance = "cast"
	rig.pose(velocity, look, extension, winding, dt, stance)
	rig.segment_seconds = 0.0
	if melee and not winding and _slash_pending:
		_slash_pending = false
		_emit_slash()


func _process_buffer(dt: float, held: bool) -> void:
	if held:
		return
	var consumed := false
	for action: String in ACTIONS:
		if not _buffer.has(action):
			continue
		if not consumed and _consume(action):
			consumed = true
			_buffer.erase(action)
			continue
		var ttl := float(_buffer[action]) - dt
		if ttl <= 0.0:
			_buffer.erase(action)
		else:
			_buffer[action] = ttl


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
	var desired: Vector2 = _move_input * Vector2(1.0, config.iso_y_scale) * config.move_speed
	_step_time += dt
	var speed: Vector2 = desired
	if _dash_time > 0.0 and state == "dash":
		speed = _dash_dir * config.dash_speed
	elif _is_melee():
		speed = desired * 0.32 + _thrust_carry
		_thrust_carry *= exp(-config.thrust_drag * dt)
		if _step_time >= _windup and _step_time < _windup + _active:
			speed += _swing_dir * _lunge
			if state == "dash_strike":
				speed = speed.limit_length(config.dash_speed)
			_sweep()
		elif _step_time >= _windup + _active + _recovery:
			state = "idle"
	elif state != "idle":
		speed *= 0.35
		if _step_time >= _recovery:
			state = "idle"
	if _dash_time > 0.0:
		_tick_dash_contacts()
	if state == "idle":
		if not speed.is_zero_approx() and velocity.dot(speed) <= 0.0:
			velocity = speed * first_step_speed_fraction
		var speed_ratio := clampf(velocity.length() / config.move_speed, 0.0, 1.0)
		var rate := config.acceleration * lerpf(1.35, 0.9, speed_ratio)
		if desired.is_zero_approx():
			rate = config.friction * release_friction_scale * (1.0 + speed_ratio * 0.55)
		velocity = velocity.move_toward(speed, dt * rate)
	else:
		velocity = speed
	var travel: Vector2 = (velocity + _push) * dt
	_push = _push.move_toward(Vector2.ZERO, dt * 2200.0)
	if travel.length_squared() > 0.0:
		if _dash_time > 0.0 and _dash_time <= dt * 2.0 and collision_mask == 1:
			# Crossing water is legal. Near touchdown, steer along the bank if the
			# last step would carry a grounded dash off the walkable corner.
			if not _valid_floor(global_position + velocity * _dash_time) and _valid_floor(global_position):
				collision_mask = 3
		_move_with_clearance(travel)
		if state == "dash" and global_position.distance_to(_last_ribbon_point) >= config.dash_ribbon_spacing:
			var segment := global_position - _last_ribbon_point
			EventBus.vfx_requested.emit("dash_ghost", global_position, segment, Color("#b56097"), 1.0)
			_last_ribbon_point = global_position
	if _dash_time > 0.0:
		_dash_time -= dt
		if _dash_time <= 0.0:
			_finish_dash()


func _tick_dash_contacts() -> void:
	var dash_boon := RunManager.get_slot_boon("dash").get("boon") as BoonData
	if dash_boon == null:
		return
	if dash_boon.grants_deflect:
		_deflect_near(90.0, _dash_dir)
	for foe: EnemyBase in threats:
		if not foe.dead and not _dash_contacts.has(foe) and global_position.distance_to(foe.global_position) < foe.body_radius + 43.0:
			_dash_contacts[foe] = true
			strike_enemy(foe, "dash", 6, _dash_dir * 175.0)


func _move_with_clearance(travel: Vector2) -> void:
	var contact := move_and_collide(travel)
	if contact == null:
		return
	var remaining := contact.get_remainder()
	var heading := travel.normalized()
	var normal := contact.get_normal()
	if heading.dot(normal) < -0.5:
		var side := heading.orthogonal()
		if side.dot(normal) < 0.0:
			side = -side
		# Check both approaches before steering. Never translate through a collider.
		for step: int in range(1, 4):
			var distance := config.corner_clearance * step / 3.0
			for attempt: int in 2:
				var lateral := side * (distance if attempt == 0 else -distance)
				if test_move(global_transform, lateral):
					continue
				var shifted := global_transform.translated(lateral)
				if test_move(shifted, heading * maxf(8.0, remaining.length())):
					continue
				move_and_collide(lateral.limit_length(travel.length()))
				move_and_collide(remaining)
				_corner_nudges += 1
				return
	var slide := remaining.slide(normal)
	if slide.length_squared() > 0.00001:
		move_and_collide(slide)


func _can_start(action: String) -> bool:
	match action:
		"dash":
			return dash_charges > 0 and _dash_time <= 0.0 and (not _is_melee() or _step_time >= _windup)
		"attack":
			return state == "idle" or state == "dash"
		"interact":
			return state == "idle"
	if state != "idle" and not (_is_melee() and _step_time >= _windup + _active):
		return false
	match action:
		"special": return _special_lock <= 0.0
		"cast": return bloodstones > 0
		"call_wrath": return wrath >= 25.0
	return false


func _consume(action: String) -> bool:
	if not _can_start(action):
		return false
	if action == "dash":
		_dash_dir = (_move_input * Vector2(1, config.iso_y_scale)).normalized() if _move_input != Vector2.ZERO else aim
		_last_floor = global_position
		_dash_contacts.clear()
		state = "dash"
		dash_charges -= 1
		if _recharge <= 0.0:
			_recharge = config.dash_cooldown
		EventBus.player_dash_changed.emit(dash_charges, max_charges, 1.0 - _recharge / config.dash_cooldown)
		collision_mask = 1
		_dash_time = config.dash_duration
		_iframes = maxf(_iframes, config.dash_iframe_duration)
		_last_ribbon_point = global_position
		_thrust_carry = Vector2.ZERO
		AudioManager.trigger_haptic("dash", 0.055)
		var dash_tint: Color = _slot_tint("dash", Color("#9a6bff"))
		EventBus.sfx_requested.emit("dash_whoosh", global_position, 0.04)
		EventBus.vfx_requested.emit("dash_burst", global_position, _dash_dir, dash_tint, 1.0)
		return true
	if action == "attack":
		_start_swing(state == "dash")
		return true
	match action:
		"special":
			_special_lock = config.special_cooldown
			_throw("chakram_special", config.special_damage, 940.0)
			_recovery = config.special_cooldown * 0.72
		"cast":
			bloodstones -= 1
			EventBus.player_bloodstones_changed.emit(bloodstones, RunManager.max_bloodstones)
			_throw("bloodstone", config.cast_damage, config.cast_speed)
			_recovery = 0.16
		"call_wrath":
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
	if _dash_time > 0.0:
		_dash_time = 0.0
		_finish_dash()
	_thrust_carry = Vector2.ZERO
	state = action
	_step_time = 0.0
	return true


func nearby_interactable() -> ChamberInteractable:
	var best: ChamberInteractable
	var distance: float = 112.0
	for obj: ChamberInteractable in _interactables:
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
		teleport_to(landing)
		_landing_offset = correction
	collision_mask = 3
	if state == "dash":
		state = "idle"
		velocity = Vector2.ZERO


func _start_swing(dash_strike: bool) -> void:
	if dash_strike:
		_thrust_carry = velocity
	else:
		_thrust_carry = Vector2.ZERO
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
	_slash_pending = true
	EventBus.sfx_requested.emit("blade_swing_%d" % (1 if dash_strike else _combo), global_position, 0.06)


func _emit_slash() -> void:
	var thrust := state == "dash_strike"
	var slash_id := "dash_strike" if thrust else "slash_%d" % _combo
	EventBus.vfx_requested.emit(slash_id, global_position, _swing_dir, _slot_tint("attack", Color("#ff8a34")), _reach / 145.0)


func _slot_tint(slot: String, fallback: Color) -> Color:
	var boon: BoonData = RunManager.get_slot_boon(slot).get("boon") as BoonData
	if boon != null:
		return boon.accent_color
	return fallback


func _is_melee() -> bool:
	return state in ["hit1", "hit2", "hit3", "dash_strike"]


func _sweep() -> void:
	for foe: EnemyBase in threats:
		if not foe.dead and _within_sweep(foe):
			strike_enemy(foe, "attack", _power, _swing_dir * (config.hit3_knockback if state == "hit3" else 260.0))
	for urn: DestructibleUrn in _urns:
		if not urn.broken and _within_sweep(urn):
			urn.shatter()
	if grants_deflect("attack"):
		_deflect_near(_reach, _swing_dir)


func _within_sweep(target: Node2D) -> bool:
	var offset := target.global_position - global_position
	if _touched.has(target) or offset.length_squared() > _reach * _reach:
		return false
	if absf(_swing_dir.angle_to(offset)) > deg_to_rad(_arc * 0.5) or not clear_path_to(target.global_position):
		return false
	_touched[target] = true
	return true


func clear_path_to(point: Vector2) -> bool:
	_sight.from = global_position
	_sight.to = point
	return get_world_2d().direct_space_state.intersect_ray(_sight).is_empty()


func grants_deflect(slot: String) -> bool:
	var boon: BoonData = RunManager.get_slot_boon(slot).get("boon") as BoonData
	return boon != null and boon.grants_deflect


func _deflect_near(radius: float, heading: Vector2) -> void:
	for shot: CombatProjectile in _projectiles:
		if global_position.distance_to(shot.global_position) <= radius:
			shot.deflect(heading)


func _throw(kind: String, damage: int, speed: float) -> void:
	EventBus.sfx_requested.emit("cast_fire" if kind == "bloodstone" else "special_throw", global_position, 0.06)
	if kind == "bloodstone":
		EventBus.vfx_requested.emit("cast_orb", global_position, aim, _slot_tint("cast", Color("#e66c87")), 1.0)
	var shot: CombatProjectile = CombatProjectile.new()
	shot.configure(kind, self, aim, damage, speed)
	shot.position = position
	get_parent().add_child(shot)


func burst(center: Vector2, radius: float, damage: int, slot: String) -> void:
	EventBus.vfx_requested.emit("nova", center, Vector2.UP, Color("#ffdf88"), radius / 120.0)
	CombatProjectile.show_ring(get_parent(), center, radius, Color("#ffe39c"))
	if grants_deflect(slot):
		for projectile: CombatProjectile in _projectiles:
			if center.distance_to(projectile.global_position) <= radius:
				projectile.deflect(center.direction_to(projectile.global_position))
	for foe: EnemyBase in threats:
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
	var tier := "finisher" if slot == "attack" and state == "hit3" else ("heavy" if slot in ["special", "call"] else "light")
	var landed: bool = enemy.receive_hit(amount, hit.get("knockback", impulse), origin, bool(hit.get("crit", false)), bool(hit.get("backstab", false)), tier, self if slot in ["attack", "dash"] else null)
	if landed:
		if slot == "attack" and _is_melee():
			rig.impact_frames = 2
		add_wrath(2.0 + amount * 0.035)
		for status: String in hit.get("statuses", []):
			if status_resolver.is_valid():
				status_resolver.call(enemy, status, amount)
			else:
				enemy.apply_status(status, amount)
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


func take_damage(amount: int, knockback: Vector2, source_name: String, attacker: EnemyBase = null) -> void:
	if _iframes > 0.0 or state == "dead" or amount <= 0:
		return
	var before: int = RunManager.current_hp
	RunManager.current_hp = maxi(0, before - amount)
	_push = knockback
	_iframes = 0.32
	rig.hit_flash(knockback)
	if not _multi_frame_rig and rig.sprite != null:
		rig.sprite.z_as_relative = false
		rig.sprite.z_index = 46
	var seconds := config.hitstop_heavy if amount >= 18 else config.hitstop_light
	hold_impact(seconds, knockback.normalized() * 4.0)
	rig.pose(velocity, aim, 0.0, false, 0.0, "hitstun")
	if is_instance_valid(attacker):
		attacker.hold_impact(seconds, -knockback.normalized() * 1.6)
	EventBus.hitstop_requested.emit(seconds, 0.42)
	AudioManager.trigger_haptic("hurt", seconds)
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
			rig.pose(Vector2.ZERO, aim, 0.0, false, 0.0, "dead")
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


func hold_impact(seconds: float, displacement: Vector2) -> void:
	_hold.begin(seconds, displacement)


func get_feel_telemetry() -> Dictionary:
	return {
		"corner_correction_enabled": true, "corner_nudges": _corner_nudges,
		"recovery_cancel_enabled": true, "dual_ghost_spawn": false,
		"input_buffer_ms": config.input_buffer_sec * 1000.0, "aim_magnetism_enabled": true
	}
