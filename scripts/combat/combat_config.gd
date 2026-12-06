class_name CombatConfig
extends Resource

## Sakurai-audited tunable combat & feel parameters exposed via @export.

@export_group("Movement")
@export var move_speed: float = 520.0
@export var acceleration: float = 5200.0
@export var friction: float = 4800.0
@export var iso_y_scale: float = 0.72
@export_range(16.0, 24.0) var corner_clearance: float = 22.0

@export_group("Shadow Dash")
@export var dash_speed: float = 1480.0
@export var dash_duration: float = 0.165
@export var dash_iframe_duration: float = 0.21
@export var dash_cooldown: float = 0.42
@export var dash_ribbon_spacing: float = 27.0
@export var thrust_drag: float = 14.0

@export_group("Input Feel")
@export var input_buffer_sec: float = 0.12
@export var stick_deadzone: float = 0.18
@export var stick_exponent: float = 1.35
@export var aim_magnetism_cone_deg: float = 24.0
@export var aim_magnetism_range: float = 520.0
@export var combo_reset_window: float = 0.55

@export_group("Primary 3-Hit Combo & Dash-Strike")
@export var hit1_damage: int = 24
@export var hit1_windup: float = 0.045
@export var hit1_active: float = 0.08
@export var hit1_recovery: float = 0.14
@export var hit1_range: float = 145.0
@export var hit1_arc_deg: float = 140.0
@export var hit1_lunge: float = 180.0

@export var hit2_damage: int = 28
@export var hit2_windup: float = 0.045
@export var hit2_active: float = 0.085
@export var hit2_recovery: float = 0.15
@export var hit2_range: float = 158.0
@export var hit2_arc_deg: float = 155.0
@export var hit2_lunge: float = 220.0

@export var hit3_damage: int = 52
@export var hit3_windup: float = 0.085
@export var hit3_active: float = 0.10
@export var hit3_recovery: float = 0.24
@export var hit3_range: float = 185.0
@export var hit3_arc_deg: float = 120.0
@export var hit3_lunge: float = 420.0
@export var hit3_knockback: float = 760.0

@export var dash_strike_damage: int = 34
@export var dash_strike_range: float = 175.0
@export var dash_strike_arc_deg: float = 105.0

@export_group("Special & Cast")
@export var special_damage: int = 44
@export var special_cooldown: float = 0.48
@export var special_range: float = 380.0
@export var cast_damage: int = 58
@export var cast_speed: float = 1150.0
@export var cast_lodge_duration: float = 12.0

@export_group("Hitstop & Impact")
@export var hitstop_light: float = 0.036
@export var hitstop_heavy: float = 0.056
@export var hitstop_wall_slam: float = 0.068
@export var hitstop_finisher_crit: float = 0.084
@export var hitstop_kill_blow: float = 0.090
@export var wall_slam_base_damage: int = 40
@export var wall_slam_min_speed: float = 260.0


## The body stays on its collision point while its painting vibrates.
class ImpactHold extends RefCounted:
	var remaining: float = 0.0
	var duration: float = 0.0
	var kick: Vector2 = Vector2.ZERO
	var offset: Vector2 = Vector2.ZERO

	func begin(seconds: float, displacement: Vector2) -> void:
		if seconds < remaining:
			return
		duration = seconds
		remaining = seconds
		kick = displacement

	func advance(dt: float) -> void:
		remaining = maxf(0.0, remaining - dt)
		var phase := 1.0 - remaining / duration
		offset = kick * (1.0 - phase) * cos(phase * TAU * 1.6)


func impact_duration(tier: String) -> float:
	match tier:
		"kill": return hitstop_kill_blow
		"crit", "finisher", "phase": return hitstop_finisher_crit
		"wall_slam": return hitstop_wall_slam
		"heavy": return hitstop_heavy
	return hitstop_light
