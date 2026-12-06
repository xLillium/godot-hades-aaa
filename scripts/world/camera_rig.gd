class_name CameraRig
extends Camera2D

@export var look_ahead: float = 56.0
@export var follow_response: float = 7.5
@export var trauma_pixels: float = 17.0
@export var zoom_factor: float = 1.25
var target: PlayerController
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
		global_position = target.global_position + Vector2.UP*38.0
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
	var focus: Vector2 = target.global_position + Vector2.UP*38 + target.aim*look_ahead + target.velocity.limit_length(500)*0.065
	global_position = global_position.lerp(focus, 1.0-exp(-follow_response*dt))
	trauma = maxf(0.0, trauma-dt*3.0)
	var amount: float = float((SaveManager.data.get("settings", {}) as Dictionary).get("screen_shake", 1.0))
	offset = (_direction*sin(_age*91) + _direction.orthogonal()*cos(_age*63)*0.35)*trauma*trauma*trauma_pixels*amount
