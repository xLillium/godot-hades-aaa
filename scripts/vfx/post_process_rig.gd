class_name StyxPostProcessRig
extends CanvasLayer

## Disciplined HDR finish for the 2D world. Sits below the HUD layer, so UI text is never graded,
## blurred or aberrated. Biome grading follows chamber changes on its own; the two combat accents
## (`trigger_crit_ca`, `trigger_impact_frame`) are exactly zero until a caller asks for them.

const GRADE_SHADER: Shader = preload("res://shaders/post_grade_dither.gdshader")
const RIG_LAYER: int = 5
const CA_DURATION: float = 0.14
## Corner offset of the red / blue split at intensity 1.0, in pixels.
const CA_PIXELS: float = 2.6
const IMPACT_MAX_DURATION: float = 0.08

## biome -> shadow lift, highlight gain, saturation, contrast, vignette
const GRADES: Dictionary = {
	"tartarus": [Vector3(0.012, 0.014, 0.032), Vector3(1.03, 1.00, 0.96), 1.05, 0.07, 0.27],
	"asphodel": [Vector3(0.022, 0.012, 0.021), Vector3(1.05, 0.98, 0.90), 1.01, 0.07, 0.26],
	"sanctum": [Vector3(0.002, 0.014, 0.030), Vector3(1.05, 1.00, 0.94), 1.04, 0.10, 0.25],
	"hub": [Vector3(0.020, 0.006, 0.014), Vector3(1.05, 0.99, 0.90), 1.04, 0.06, 0.28],
	"fury": [Vector3(0.022, 0.010, 0.032), Vector3(1.03, 0.97, 1.00), 0.98, 0.05, 0.28],
}

var _biome: String = "tartarus"
var _grade: ShaderMaterial = null
var _ca_peak: float = 0.0
var _ca_left: float = 0.0
var _impact_left: float = 0.0
var _impact_fresh: bool = false
var _last_usec: int = 0


## HDR canvas environment: ACES with a high white point (mids stay put, highlights roll off) and
## bloom reserved for values above 1.28, so lit marble never fogs while slashes and blasts glow.
static func make_hdr_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.28
	env.glow_intensity = 0.42
	env.glow_strength = 0.9
	env.glow_bloom = 0.035
	env.glow_hdr_luminance_cap = 4.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.7)
	env.set_glow_level(4, 0.35)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.02
	env.adjustment_saturation = 1.08
	return env


func _init() -> void:
	name = "PostProcessRig"
	layer = RIG_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("post_process_rig")


func _ready() -> void:
	get_viewport().use_hdr_2d = true
	_grade = ShaderMaterial.new()
	_grade.shader = GRADE_SHADER
	_grade.set_shader_parameter("linear_canvas", true)
	var screen := ColorRect.new()
	screen.name = "Grade"
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.material = _grade
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	EventBus.chamber_entered.connect(_on_chamber_entered)
	set_biome(_biome)
	set_process(false)


func set_biome(biome: String) -> void:
	_biome = biome if GRADES.has(biome) else "tartarus"
	if _grade == null:
		return
	var recipe: Array = GRADES[_biome]
	_grade.set_shader_parameter("shadow_lift", recipe[0])
	_grade.set_shader_parameter("highlight_gain", recipe[1])
	_grade.set_shader_parameter("saturation", recipe[2])
	_grade.set_shader_parameter("contrast", recipe[3])
	_grade.set_shader_parameter("vignette", recipe[4])


## Micro chromatic aberration for heavy crits and boss impacts. Decays to exactly zero in 0.14 s.
func trigger_crit_ca(intensity: float = 1.0) -> void:
	if _grade == null:
		return
	_ca_peak = maxf(_current_ca(), CA_PIXELS * clampf(intensity, 0.0, 2.0))
	_ca_left = CA_DURATION
	_grade.set_shader_parameter("ca_pixels", _ca_peak)
	_arm()


## A sharp inked contrast accent, held for at least one rendered frame.
func trigger_impact_frame(duration: float = 0.025, tint: Color = Color.WHITE) -> void:
	if _grade == null:
		return
	_impact_left = clampf(duration, 0.001, IMPACT_MAX_DURATION)
	_impact_fresh = true
	_grade.set_shader_parameter("impact_tint", tint)
	_grade.set_shader_parameter("impact", 1.0)
	_arm()


func get_post_telemetry() -> Dictionary:
	return {
		"blue_noise_dither": true,
		"crit_chromatic_aberration_ready": true,
		"impact_frame_ready": true,
		"biome": _biome,
	}


func _arm() -> void:
	if not is_processing():
		_last_usec = Time.get_ticks_usec()
		set_process(true)


func _current_ca() -> float:
	if _ca_left <= 0.0:
		return 0.0
	var left := _ca_left / CA_DURATION
	return _ca_peak * left * left


func _process(delta: float) -> void:
	# Hit-stop may scale or zero engine time; these accents must still expire.
	var now := Time.get_ticks_usec()
	var step := delta / Engine.time_scale if Engine.time_scale > 0.001 else float(now - _last_usec) / 1000000.0
	_last_usec = now
	_ca_left = maxf(0.0, _ca_left - step)
	_grade.set_shader_parameter("ca_pixels", _current_ca())
	if _impact_fresh:
		_impact_fresh = false
	elif _impact_left > 0.0:
		_impact_left = maxf(0.0, _impact_left - step)
		if _impact_left == 0.0:
			_grade.set_shader_parameter("impact", 0.0)
	if _ca_left == 0.0 and _impact_left == 0.0:
		set_process(false)


func _on_chamber_entered(_chamber_id: String, chamber_number: int, _display_name: String) -> void:
	set_biome(StyxChamberData.biome(chamber_number))
