extends Node2D

## Master root controller for STYXBORN.
## Integrates L1 (pure combat & roguelike math), L2 (player, enemies, Nyxara boss, 9 chambers & Hub),
## L3 (illustrated underworld UI & dialogue), L4 (shaders, pooled VFX, underworld audio), and L5 (HD art).

const GAME_WORLD_SCENE: PackedScene = preload("res://scenes/chambers/game_world.tscn")
const UI_ROOT_SCENE: PackedScene = preload("res://scenes/ui/ui_root.tscn")

var world_env: WorldEnvironment
var post_process_rig: StyxPostProcessRig
var vfx_manager: VfxManager
var game_world: Node2D
var director: ChamberDirector
var ui_root: UiRoot

var _deadly_reversal_timer: float = 0.0
var _capture_mode: bool = false


func _ready() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	_capture_mode = user_args.has("--gpu-capture")

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = StyxPostProcessRig.make_hdr_environment()
	add_child(world_env)

	post_process_rig = StyxPostProcessRig.new()
	post_process_rig.name = "PostProcessRig"
	add_child(post_process_rig)

	vfx_manager = VfxManager.new()
	vfx_manager.name = "VfxManager"
	vfx_manager.emit_event_sfx = false
	vfx_manager.decal_z_index = 1
	vfx_manager.ground_fx_z_index = 4
	vfx_manager.air_fx_z_index = 40
	add_child(vfx_manager)

	game_world = GAME_WORLD_SCENE.instantiate() as Node2D
	game_world.name = "GameWorld"
	add_child(game_world)
	director = game_world as ChamberDirector
	if director == null:
		director = get_tree().get_first_node_in_group("chamber_director") as ChamberDirector

	ui_root = UI_ROOT_SCENE.instantiate() as UiRoot
	ui_root.name = "UiRoot"
	add_child(ui_root)

	_wire_systems()
	await AssetRegistry.prewarm_on_node(self)
	if not is_inside_tree():
		return

	if _capture_mode:
		var harness_script: GDScript = load("res://scripts/tools/gpu_capture_harness.gd") as GDScript
		if harness_script != null:
			var harness: Node = harness_script.new() as Node
			harness.name = "GpuCaptureHarness"
			add_child(harness)
			harness.call("start_capture", self, director, ui_root, vfx_manager)
		return

	if DisplayServer.get_name() == "headless":
		ui_root.show_title()
		print("STYXBORN_BOOT_OK")
	else:
		ui_root.show_title()


func _process(delta: float) -> void:
	if _deadly_reversal_timer > 0.0:
		_deadly_reversal_timer = maxf(0.0, _deadly_reversal_timer - delta)


func _wire_systems() -> void:
	if director != null:
		director.boon_offer_resolver = _resolve_boon_offers
		director.player_ready.connect(_on_player_ready)
		if is_instance_valid(director.player):
			_on_player_ready(director.player)

	EventBus.boon_selected.connect(_on_boon_selected)
	EventBus.projectile_deflected.connect(_on_projectile_deflected)
	EventBus.chamber_entered.connect(_on_chamber_entered)
	EventBus.boss_encounter_started.connect(_on_boss_encounter_started)
	EventBus.boss_phase_changed.connect(_on_boss_phase_changed)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.return_to_hub_requested.connect(_on_return_to_hub)

	if ui_root != null:
		ui_root.title_play_pressed.connect(_on_title_play)
		ui_root.shop_item_purchased.connect(_on_shop_item_purchased)
		ui_root.mirror_upgrade_purchased.connect(_on_mirror_upgrade_purchased)


func _on_player_ready(player: PlayerController) -> void:
	if not is_instance_valid(player):
		return
	player.damage_resolver = _resolve_player_damage


func _resolve_boon_offers(god_id: String) -> Array:
	var is_midboss: bool = director != null and director.chamber_number == 6
	return BoonEngine.roll_boon_choices(
		god_id,
		RunManager.boon_catalog,
		RunManager.active_boons,
		RunManager.rng,
		3,
		is_midboss
	)


func _resolve_player_damage(hero: PlayerController, enemy: EnemyBase, slot: String, base_damage: int, impulse: Vector2) -> Dictionary:
	var backstab: bool = enemy.facing.dot(enemy.global_position.direction_to(hero.global_position)) < -0.5
	var lodged: bool = not enemy.stones.is_empty()
	var calc: Dictionary = DamageCalculator.compute_hit({
		"base_damage": base_damage,
		"slot": slot,
		"active_boons": RunManager.active_boons,
		"is_backstab": backstab,
		"is_lodged_bloodstone": lodged,
		"target_statuses": enemy.statuses,
		"mirror_backstab_mult": SaveManager.get_backstab_bonus_mult(),
		"mirror_boiling_blood_mult": SaveManager.get_boiling_blood_bonus_mult(),
		"forced_crit_roll": RunManager.rng.randf(),
		"deadly_reversal_active": _deadly_reversal_timer > 0.0,
		"combo_step": 3 if hero.state == "hit3" else (2 if hero.state == "hit2" else 1)
	})
	var final_dmg: int = int(calc.get("final_damage", base_damage))
	var is_crit: bool = bool(calc.get("is_crit", false))
	var kb_mult: float = float(calc.get("knockback_mult", 1.0))
	var applied_status: String = String(calc.get("applied_status", ""))
	var statuses_out: Array[String] = []
	if not applied_status.is_empty():
		statuses_out.append(applied_status)

	# Trigger god-coded secondary VFX & Duo mechanics cleanly
	var tint: Color = calc.get("tint", Color("#ffba62")) as Color
	if is_crit:
		EventBus.vfx_requested.emit("crit_burst", enemy.global_position + Vector2.UP * 36.0, hero.aim, Color("#4dff9a"), 1.15)
		EventBus.sfx_requested.emit("hit_crit", enemy.global_position, 0.06)
		if is_instance_valid(post_process_rig):
			post_process_rig.trigger_crit_ca(0.85 if backstab else 0.65)
			if backstab or hero.state == "hit3":
				post_process_rig.trigger_impact_frame(0.022, Color("#fff2cc"))

	var proc_type: String = String(calc.get("proc_type", ""))
	var proc_dmg: int = int(calc.get("bonus_proc_damage", 0))
	if proc_type == "chain_lightning" and proc_dmg > 0:
		_trigger_chain_lightning(enemy, proc_dmg, tint)
	elif proc_type == "tide_wave" or kb_mult >= 1.25:
		EventBus.vfx_requested.emit("tide_wave", enemy.global_position, impulse.normalized(), Color("#28e5ff"), 1.0)

	if bool(calc.get("trigger_merciful_end", false)) and enemy.statuses.has("doom"):
		var doom_burst: int = roundi(float(enemy.consume_status("doom")) * 1.4)
		final_dmg += doom_burst
		EventBus.vfx_requested.emit("doom_drop", enemy.global_position, Vector2.DOWN, Color("#ff2e4c"), 1.3)
		EventBus.sfx_requested.emit("doom_proc", enemy.global_position, 0.04)
		EventBus.damage_number_requested.emit(enemy.global_position + Vector2(0.0, -78.0), doom_burst, "doom", Color("#ff2e4c"))

	return {
		"damage": final_dmg,
		"knockback": impulse * kb_mult,
		"crit": is_crit,
		"backstab": backstab,
		"statuses": statuses_out
	}


func _trigger_chain_lightning(source_enemy: EnemyBase, bolt_damage: int, tint: Color) -> void:
	var best: EnemyBase = null
	var best_d2: float = 340.0 * 340.0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var other: EnemyBase = node as EnemyBase
		if other == null or other == source_enemy or other.dead:
			continue
		var d2: float = source_enemy.global_position.distance_squared_to(other.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = other
	if best != null:
		var offset: Vector2 = best.global_position - source_enemy.global_position
		EventBus.vfx_requested.emit("chain_lightning", source_enemy.global_position + Vector2.UP * 36.0, offset, tint, 1.0)
		EventBus.sfx_requested.emit("lightning_chain", best.global_position, 0.08)
		best.receive_hit(bolt_damage, offset.normalized() * 60.0, source_enemy.global_position, false, false)


func _on_boon_selected(boon_res: Resource, rarity: String) -> void:
	RunManager.equip_boon(boon_res, rarity)
	var boon: BoonData = boon_res as BoonData
	var burst_tint: Color = boon.accent_color if boon != null else Color("#ffd466")
	var pos: Vector2 = director.player.global_position if director != null and is_instance_valid(director.player) else Vector2.ZERO
	EventBus.vfx_requested.emit("boon_burst", pos, Vector2.UP, burst_tint, 1.25)
	EventBus.sfx_requested.emit("boon_pick", pos, 0.02)


func _on_projectile_deflected(_world_pos: Vector2, _direction: Vector2) -> void:
	_deadly_reversal_timer = 2.5


func _on_title_play() -> void:
	if director != null:
		director.load_chamber_by_id("hub_obsidian_hall")
	if ui_root != null:
		ui_root.enter_gameplay_hud()
		if not _capture_mode:
			ui_root.show_bark("kaelen", "", "hub", true)


func _on_chamber_entered(chamber_id: String, chamber_number: int, display_name: String) -> void:
	if ui_root == null or _capture_mode:
		return
	if chamber_id == "hub_obsidian_hall":
		ui_root.show_banner("THE OBSIDIAN HALL", "House of Styx — Mirror of Night", Color("#d9a74a"), 2.4)
	else:
		var subtitle: String = "TARTARUS CHAMBER %d" % chamber_number
		var accent: Color = Color("#d93b5c") if chamber_number == 9 else (Color("#ffd166") if chamber_number in [6, 7] else Color("#6be8b3"))
		ui_root.show_banner(display_name.to_upper(), subtitle, accent, 2.3)


func _on_boss_encounter_started(_boss_name: String, _subtitle: String, _max_hp: int) -> void:
	if ui_root != null and not _capture_mode:
		ui_root.show_bark("nyxara", "", "boss_intro", false)


func _on_boss_phase_changed(new_phase: int, _boss_name: String) -> void:
	if new_phase >= 2:
		EventBus.music_state_requested.emit("boss_p2")
		if is_instance_valid(post_process_rig):
			post_process_rig.trigger_crit_ca(1.0)
			post_process_rig.trigger_impact_frame(0.032, Color("#ffd8f2"))
		if ui_root != null and not _capture_mode:
			ui_root.show_bark("nyxara", "", "boss_phase2", false)


func _on_boss_defeated(_boss_name: String) -> void:
	if ui_root != null and not _capture_mode:
		ui_root.show_bark("nyxara", "", "boss_defeat", false)


func _on_return_to_hub() -> void:
	if ui_root != null:
		ui_root.close_all_modals()
		ui_root.enter_gameplay_hud()


func _on_shop_item_purchased(item: Dictionary) -> void:
	var kind: String = String(item.get("kind", ""))
	if kind == "boon":
		var gid: String = String(item.get("god_id", "zeus"))
		var offers: Array = _resolve_boon_offers(gid)
		if not offers.is_empty() and ui_root != null:
			ui_root.show_boon_modal(gid, offers)
	elif kind == "pom":
		if not RunManager.active_boons.is_empty() and ui_root != null:
			ui_root.show_pom_modal(RunManager.active_boons)


func _on_mirror_upgrade_purchased(_upgrade_id: String, _new_rank: int) -> void:
	if director != null and is_instance_valid(director.player):
		director.player.max_charges = SaveManager.get_dash_charge_count()
		director.player.dash_charges = director.player.max_charges
		RunManager.max_hp = RunManager.BASE_MAX_HP + SaveManager.get_max_hp_bonus()
		RunManager.current_hp = RunManager.max_hp
		director.player.publish_meters()
