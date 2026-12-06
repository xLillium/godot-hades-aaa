class_name BossNyxara
extends EnemyBase

signal summoned(archetype_id: String, world_position: Vector2)

const TITLE: String = "Nyxara"
const EPITHET: String = "The Obsidian Fury"
const PHASE_ONE: Array[String] = ["fury_dash", "fan", "summon"]
const PHASE_TWO: Array[String] = ["triple_dash", "spiral", "nova"]
const PHASE_TWO_FILL := Color("#e52965")
const PHASE_TWO_EDGE := Color("#db90ff")
const SIGIL_RADIUS := 282.0
const WHIP_HEIGHT := 56.0
const WHIP_BEAT := 0.145
var _whip_shot: CombatProjectile
var _whip_time := 0.0
@export var transition_duration: float = 1.8
@export var nova_radius: float = 375.0
var phase: int = 1
var _pattern_index: int = 0
var _chain_left: int = 0
var _orbs_left: int = 0
var _nova_time: float = 0.0
var _nova_center: Vector2
var _nova_wave: StyxAttackWarning


func _ready() -> void:
	archetype = "nyxara"
	super._ready()
	add_to_group("boss")
	EventBus.boss_encounter_started.emit(TITLE, EPITHET, max_hp)
	EventBus.boss_health_changed.emit(hp, max_hp, phase)


func _minimum_health() -> int:
	return ceili(max_hp * 0.5) if phase == 1 else 0


func telegraph_color() -> Color:
	return PHASE_TWO_FILL if phase == 2 else Color("#f07450")


func _art_stance() -> String:
	if rig.hit_recoil > 0.0:
		return "recoil"
	match mode:
		"windup", "transition":
			return "windup"
		"lunge", "spiral", "nova":
			return "strike"
		"recover":
			if pattern == "fan" and clock > 0.62:
				return "strike"
	return super._art_stance()


func _health_changed() -> void:
	if phase == 1 and hp <= max_hp / 2.0:
		hp = maxi(hp, ceili(max_hp * 0.5))
		phase = 2
		mode = "transition"
		_cancel_warning()
		invulnerable = true
		clock = transition_duration
		warning_edge = PHASE_TWO_EDGE
		_nova_wave = StyxAttackWarning.paint(self, chamber, global_position, facing,
				StyxAttackWarning.Shape.PHASE_SIGIL, SIGIL_RADIUS, 0.0, 0.0, PHASE_TWO_FILL, warning_edge)
		_pattern_index = 0
		_chain_left = 0
		impulse = Vector2.ZERO
		if is_instance_valid(hero):
			hero.repel_from(global_position, 880.0)
		EventBus.sfx_requested.emit("boss_phase", global_position, 0.0)
		EventBus.boss_phase_changed.emit(phase, TITLE)
		EventBus.music_state_requested.emit("boss_p2")
	EventBus.boss_health_changed.emit(hp, max_hp, phase)


func _brain(dt: float) -> void:
	if mode in ["recover", "transition", "spiral", "nova"]:
		var toward := global_position.direction_to(hero.global_position)
		if not toward.is_zero_approx():
			facing = toward
	match mode:
		"transition":
			if is_instance_valid(_nova_wave):
				_nova_wave.charge(1.0 - clock / maxf(transition_duration, 0.001))
			if clock <= 0.0:
				if is_instance_valid(_nova_wave):
					_nova_wave.impact()
					_nova_wave = null
				invulnerable = false
				_choose_attack()
		"spiral":
			if clock <= 0.0:
				var i: int = 12 - _orbs_left
				_shot("enemy_orb", locked_dir.rotated(TAU * i / 12.0), 400.0 + i * 6.0)
				_orbs_left -= 1
				clock = 0.075
				if _orbs_left == 0:
					_recover(0.75)
		"nova":
			var prev: float = _nova_time * nova_radius
			_nova_time = minf(1.0, _nova_time + dt / 0.82)
			if is_instance_valid(_nova_wave):
				_nova_wave.charge(_nova_time)
			var d := StyxAttackWarning.floor_distance(_nova_center, hero.global_position)
			if not did_hit and d >= prev - 16.0 and d <= _nova_time * nova_radius + 16.0:
				did_hit = true
				hero.take_damage(28, _nova_center.direction_to(hero.global_position)*430.0, TITLE, self)
			if _nova_time >= 1.0:
				if is_instance_valid(_nova_wave):
					_nova_wave.impact()
					_nova_wave = null
				_recover(0.85)
		_:
			super._brain(dt)


func _choose_attack() -> void:
	var cycle: Array[String] = PHASE_ONE if phase == 1 else PHASE_TWO
	var next: String = cycle[_pattern_index % cycle.size()]
	_pattern_index += 1
	_chain_left = 3 if next == "triple_dash" else 1
	if next == "nova":
		_nova_center = _floor_point(global_position)
	var area := nova_radius if next == "nova" else (SIGIL_RADIUS if next == "spiral" else 0.0)
	_telegraph(next, 0.8 if next in ["summon", "nova"] else 0.56, area)


func _execute_attack() -> void:
	match pattern:
		"fury_dash", "triple_dash":
			_lunge()
		"fan":
			_fan(5, 1.12, 550)
			_recover(0.82)
		"summon":
			for side: int in [-1, 1]:
				summoned.emit("cinder_skull", _floor_point(global_position + Vector2(side*134, 46), 18.0))
			_recover(1.25)
		"spiral":
			mode = "spiral"
			_orbs_left = 12
			clock = 0.0
		"nova":
			mode = "nova"
			did_hit = false
			_nova_time = 0.0
			_nova_wave = _warning
			_warning = null
			if is_instance_valid(_nova_wave):
				_nova_wave.begin_nova_wave()


func _shot_floor_origin(_heading: Vector2) -> Vector2:
	var side := -1.0 if rig.facing.x < 0.0 else 1.0
	if absf(facing.x) > 0.07:
		side = signf(facing.x)
	return global_position + Vector2(side * 36.0, 0.0)


func _warning_origin() -> Vector2:
	return _shot_floor_origin(locked_dir) if pattern == "fan" else global_position


func _shot(kind: String, heading: Vector2, rate: float) -> CombatProjectile:
	var orb := super._shot(kind, heading, rate)
	orb.flight_height = WHIP_HEIGHT
	_whip_shot = orb
	_whip_time = WHIP_BEAT
	queue_redraw()
	return orb


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if _whip_time > 0.0:
		_whip_time = maxf(0.0, _whip_time - dt)
		queue_redraw()


func _draw() -> void:
	super._draw()
	if _whip_time <= 0.0 or not is_instance_valid(_whip_shot):
		return
	var hand := to_local(_shot_floor_origin(facing) + Vector2.UP * WHIP_HEIGHT)
	var orb := to_local(_whip_shot.global_position + Vector2.UP * _whip_shot.flight_height)
	var span := orb - hand
	if span.length_squared() < 4.0:
		return
	var curl := span.normalized().orthogonal() * minf(18.0, span.length() * 0.32)
	var lash := PackedVector2Array()
	for i: int in 13:
		var t := i / 12.0
		lash.append(hand.lerp(orb, t) + curl * sin(t * TAU) * (1.0 - t))
	var alpha := smoothstep(0.0, 0.055, _whip_time)
	draw_polyline(lash, Color("#221226", alpha), 7.0, true)
	draw_polyline(lash, Color("#ff509c", alpha), 4.5, true)
	draw_polyline(lash, Color("#ffe4c8", alpha), 1.6, true)


func _end_lunge() -> void:
	_chain_left -= 1
	if _chain_left > 0:
		_telegraph("triple_dash", 0.36)
	else:
		_recover(0.95)


func die() -> void:
	if is_instance_valid(_nova_wave):
		_nova_wave.dismiss()
		_nova_wave = null
	if not dead:
		EventBus.boss_defeated.emit(TITLE)
	super.die()


func get_state_snapshot() -> Dictionary:
	return {"hp": hp, "max_hp": max_hp, "phase": phase, "pattern": pattern, "state": mode, "invulnerable": invulnerable}
