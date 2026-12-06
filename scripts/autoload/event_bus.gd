extends Node

## Global decoupled signal bus for STYXBORN.

signal player_health_changed(current_hp: int, max_hp: int, delayed_hp: float)
signal player_dash_changed(charges: int, max_charges: int, recharge_ratio: float)
signal player_bloodstones_changed(available: int, max_stones: int)
signal player_wrath_changed(wrath_value: float, max_wrath: float, segments: int)
signal player_death_defiance_changed(remaining: int, max_defiances: int)
signal player_death_defiance_triggered(world_pos: Vector2)
signal player_died(cause_of_death: String)

signal hitstop_requested(duration_sec: float, intensity: float)
signal camera_trauma_requested(amount: float, direction: Vector2)
signal damage_number_requested(world_pos: Vector2, amount: int, kind: String, tint: Color)
signal vfx_requested(effect_id: String, world_pos: Vector2, direction: Vector2, tint: Color, scale_factor: float)
signal decal_requested(decal_id: String, world_pos: Vector2, rotation_rad: float, tint: Color)
signal sfx_requested(sfx_id: String, world_pos: Vector2, pitch_jitter: float)

signal enemy_damaged(enemy: Node2D, amount: int, is_crit: bool, is_backstab: bool, is_wall_slam: bool)
signal enemy_killed(enemy: Node2D, world_pos: Vector2, archetype: String)
signal projectile_deflected(world_pos: Vector2, direction: Vector2)
signal wall_slam_triggered(world_pos: Vector2, normal: Vector2, damage: int)
signal status_applied(target: Node2D, status_id: String, stacks: int, tint: Color)

signal wave_started(chamber_id: String, wave_index: int, total_waves: int)
signal chamber_cleared(chamber_id: String, reward_type: String)
signal chamber_entered(chamber_id: String, chamber_number: int, display_name: String)

signal boss_encounter_started(boss_name: String, subtitle: String, max_hp: int)
signal boss_health_changed(current_hp: int, max_hp: int, phase: int)
signal boss_phase_changed(new_phase: int, boss_name: String)
signal boss_defeated(boss_name: String)

signal boon_modal_requested(god_id: String, choices: Array)
signal boon_selected(boon_data: Resource, rarity: String)
signal pom_modal_requested(upgradable_boons: Array)
signal shop_modal_requested(items: Array)
signal mirror_modal_requested()
signal dialogue_requested(speaker_id: String, speaker_name: String, subtitle: String, portrait_id: String, accent_color: Color, lines: Array)
signal dialogue_finished(speaker_id: String)

signal currencies_changed(obols: int, darkness: int)
signal boons_changed(active_boons: Array)
signal interact_prompt_changed(visible_flag: bool, prompt_text: String, world_pos: Vector2)

signal run_started()
signal run_ended(victory: bool, summary: Dictionary)
signal return_to_hub_requested()
signal start_new_run_requested()
signal title_play_requested()
signal game_paused_changed(is_paused: bool)
signal music_state_requested(state_id: String)
