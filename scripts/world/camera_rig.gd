class_name CameraRig
extends Camera2D

@export var look_ahead: float = 24.0
@export var follow_response: float = 7.5
@export var trauma_pixels: float = 17.0
@export var zoom_factor: float = 1.44
@export var deadzone := Vector2(30.0, 20.0)
var target: PlayerController
var boss_subject: BossNyxara
const BOSS_HUD_BOTTOM := 153.0
const BOSS_HEADROOM := 140.0
var room_bias := Vector2.ZERO
var trauma: float = 0.0
var _direction: Vector2 = Vector2.RIGHT
var _age: float = 0.0
var _anchor := Vector2.ZERO
var _lead_velocity := Vector2.ZERO
var _lead := Vector2.ZERO
var _kick := Vector2.ZERO


func _ready() -> void:
	add_to_group("camera_rig")
	EventBus.camera_trauma_requested.connect(add_directional_trauma)
	zoom = Vector2.ONE * zoom_factor
	make_current()


func follow(player: PlayerController, snap: bool = true) -> void:
	target = player
	if snap:
		_anchor = player.global_position
		_lead_velocity = Vector2.ZERO
		_lead = Vector2.ZERO
		_kick = Vector2.ZERO
		global_position = _focus()
		offset = Vector2.ZERO
		trauma = 0.0
		reset_smoothing()


func add_trauma(amount: float, impact_direction: Vector2 = Vector2.ZERO) -> void:
	add_directional_trauma(amount, impact_direction)


func add_directional_trauma(amount: float, hit_dir: Vector2 = Vector2.ZERO) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)
	if not hit_dir.is_zero_approx():
		_direction = hit_dir.normalized()
		_kick = (_kick + _direction * amount * 7.0).limit_length(7.0)


func _process(dt: float) -> void:
	if not is_instance_valid(target):
		return
	_age += dt
	var drift := target.global_position - _anchor
	_anchor += drift - drift.clamp(-deadzone, deadzone)
	var desired := Vector2.ZERO
	if target.state in ["idle", "dash"]:
		var pace := smoothstep(40.0, target.config.move_speed, target.velocity.length())
		desired = (target.aim * look_ahead + target.velocity * 0.027).limit_length(40.0) * pace
	if is_instance_valid(boss_subject) and not boss_subject.dead:
		desired += ((boss_subject.global_position - target.global_position) * 0.20).limit_length(88.0)
	var error := _lead - desired
	var spring := _lead_velocity + error * follow_response
	var decay := exp(-follow_response * dt)
	_lead = desired + (error + spring * dt) * decay
	_lead_velocity = (_lead_velocity - spring * follow_response * dt) * decay
	var focus: Vector2 = _focus()
	trauma = maxf(0.0, trauma-dt*3.0)
	var amount := float(SaveManager.data.settings.get("screen_shake", 1.0))
	_kick *= exp(-24.0 * dt)
	var along := 0.72 * sin(_age * 76.0) + 0.28 * sin(_age * 109.0)
	var oscillation := _direction * along + _direction.orthogonal() * cos(_age * 63.0) * 0.32
	offset = (_kick + oscillation * trauma * trauma * trauma_pixels) * amount
	var camera_ceiling := INF
	if is_instance_valid(boss_subject) and not boss_subject.dead:
		var crown := boss_subject.global_position.y - boss_subject.rig.height
		var art := boss_subject.rig.sprite
		if is_instance_valid(art):
			var silhouette := art.global_transform * art.get_rect()
			crown = silhouette.position.y
		camera_ceiling = crown + (get_viewport_rect().size.y * 0.5 - BOSS_HUD_BOTTOM - BOSS_HEADROOM) / zoom.y
		focus.y = minf(focus.y, camera_ceiling - 16.0)
	global_position = global_position.lerp(focus, 1.0-exp(-follow_response*dt))
	global_position.y = minf(global_position.y, camera_ceiling - offset.y)


func _focus() -> Vector2:
	var focus := _anchor + Vector2.UP * 38.0 + _lead + room_bias
	var center := (target.get_parent() as Node2D).global_position
	return center + (focus - center).clamp(Vector2(-480, -280), Vector2(480, 250))
