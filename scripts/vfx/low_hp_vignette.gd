class_name LowHpVignette
extends CanvasLayer

## Full-screen low-HP crimson heartbeat vignette. Listens to EventBus.player_health_changed and
## EventBus.player_died. Sits below the HUD (layer 5) and never intercepts mouse input; the screen
## centre stays clear so combat readability is preserved.

@export var rect_layer: int = 5
@export var damage_pulse_decay: float = 3.2

var _rect: ColorRect = null
var _material: ShaderMaterial = null
var _last_hp: int = -1
var _pulse: float = 0.0


func _ready() -> void:
	layer = rect_layer
	_rect = ColorRect.new()
	_rect.name = "VignetteRect"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.color = Color.WHITE
	_material = AssetRegistry.make_shader_material("low_hp_vignette")
	if _material != null:
		_rect.material = _material
	add_child(_rect)
	EventBus.player_health_changed.connect(_on_player_health_changed)
	EventBus.player_died.connect(_on_player_died)
	EventBus.run_started.connect(_on_run_started)
	set_process(false)


func set_hp_ratio(ratio: float) -> void:
	if _material != null:
		var hp: float = clampf(ratio, 0.0, 1.0)
		_material.set_shader_parameter("hp_ratio", hp)
		_material.set_shader_parameter("danger_ratio", clampf(1.0 - hp / 0.4, 0.0, 1.0))


func _on_player_health_changed(current_hp: int, max_hp: int, _delayed_hp: float) -> void:
	var denom: float = maxf(float(max_hp), 1.0)
	set_hp_ratio(float(current_hp) / denom)
	if _last_hp >= 0 and current_hp < _last_hp:
		_pulse = 1.0
		set_process(true)
	_last_hp = current_hp


func _on_player_died(_cause: String) -> void:
	set_hp_ratio(0.0)


func _on_run_started() -> void:
	_last_hp = -1
	_pulse = 0.0
	set_hp_ratio(1.0)
	if _material != null:
		_material.set_shader_parameter("damage_pulse", 0.0)


func _process(delta: float) -> void:
	_pulse = maxf(_pulse - delta * damage_pulse_decay, 0.0)
	if _material != null:
		_material.set_shader_parameter("damage_pulse", _pulse)
	if _pulse <= 0.0:
		set_process(false)
