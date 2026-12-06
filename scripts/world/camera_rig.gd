class_name CameraRig
extends Camera2D

@export var look_ahead: float = 24.0
@export var follow_response: float = 7.5
@export var trauma_pixels: float = 17.0
@export var zoom_factor: float = 1.32
var target: PlayerController
var room_bias := Vector2.ZERO
var trauma: float = 0.0
var _direction: Vector2 = Vector2.RIGHT
var _age: float = 0.0


func _ready() -> void:
	EventBus.camera_trauma_requested.connect(add_trauma)
	zoom = Vector2.ONE * zoom_factor
	make_current()


func follow(player: PlayerController, snap: bool = true) -> void:
	target = player
	if snap:
		global_position = _focus()
		offset = Vector2.ZERO
		trauma = 0.0
		reset_smoothing()


func add_trauma(amount: float, impact_direction: Vector2) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)
	if not impact_direction.is_zero_approx():
		_direction = impact_direction.normalized()


func _process(dt: float) -> void:
	if not is_instance_valid(target):
		return
	_age += dt
	var focus: Vector2 = _focus()
	global_position = global_position.lerp(focus, 1.0-exp(-follow_response*dt))
	trauma = maxf(0.0, trauma-dt*3.0)
	var amount: float = float((SaveManager.data.get("settings", {}) as Dictionary).get("screen_shake", 1.0))
	offset = (_direction*sin(_age*91) + _direction.orthogonal()*cos(_age*63)*0.35)*trauma*trauma*trauma_pixels*amount


func _focus() -> Vector2:
	var lead := (target.aim * look_ahead + target.velocity * 0.035).limit_length(32.0)
	var focus := target.global_position + Vector2.UP * 38.0 + lead + room_bias
	var center := (target.get_parent() as Node2D).global_position
	return center + (focus - center).clamp(Vector2(-480, -280), Vector2(480, 250))
