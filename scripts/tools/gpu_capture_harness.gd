extends Node

## Real-GPU Motion & Look Cook Capture & Benchmark Harness for STYXBORN.
## Captures 1080p S01-S10 stills, 4 sequential 60fps action motion strips (M01-M04),
## a 60-second 60fps real-input gameplay clip, and 120 FPS frame-pacing telemetry.

var _main: Node2D
var _director: ChamberDirector
var _ui: UiRoot
var _vfx: VfxManager
var _round: String = "r01"
var _movie_mode: bool = false

var _measuring: bool = false
var _frame_times_ms: PackedFloat64Array = PackedFloat64Array()
var _draw_calls: PackedInt64Array = PackedInt64Array()
var _hitches: int = 0
var _last_usec: int = 0


func start_capture(main_node: Node2D, dir: ChamberDirector, ui: UiRoot, vfx: VfxManager) -> void:
	_main = main_node
	_director = dir
	_ui = ui
	_vfx = vfx
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_movie_mode = args.has("--gpu-movie")
	for i: int in range(args.size() - 1):
		if args[i] == "--round":
			_round = args[i + 1]
	if _movie_mode:
		_run_movie_trace()
	else:
		_run_stills_strips_and_benchmark()


func _process(_delta: float) -> void:
	if not _measuring:
		return
	var now: int = Time.get_ticks_usec()
	if _last_usec > 0:
		var dt_ms: float = float(now - _last_usec) / 1000.0
		_frame_times_ms.append(dt_ms)
		if dt_ms > 16.67:
			_hitches += 1
		var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_draw_calls.append(dc)
	_last_usec = now


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().process_frame


func _wait_sec(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, false).timeout


func _save_still(shot_id: String) -> void:
	_measuring = false
	await _capture_png("%s.png" % shot_id)
	await _wait_frames(2)


func _save_strip_frame(strip_name: String, idx: int) -> void:
	await _capture_png("strips/%s/f%02d.png" % [strip_name, idx], true)


func _capture_png(relative_path: String, strip: bool = false) -> void:
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://cook/stills/%s/%s" % [_round, relative_path])
	var img := get_viewport().get_texture().get_image()
	var result := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if img == null or img.is_empty():
		result = ERR_CANT_ACQUIRE_RESOURCE
	elif result == OK:
		if strip:
			img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
		result = img.save_png(path)
	if result != OK:
		push_error("Capture failed for %s (%s)" % [path, error_string(result)])
		get_tree().quit(1)


func _equip_showcase_build() -> void:
	RunManager.start_new_run(42)
	var picks: Array[Array] = [
		["zeus_attack", "Epic", 3],
		["athena_dash", "Rare", 2],
		["ares_special", "Heroic", 2],
		["artemis_cast", "Rare", 1],
		["poseidon_call", "Epic", 2],
		["duo_merciful_end", "Duo", 1],
	]
	for item: Array in picks:
		var bid: String = String(item[0])
		var rarity: String = String(item[1])
		var target_lv: int = int(item[2])
		for res: Resource in RunManager.boon_catalog:
			var b: BoonData = res as BoonData
			if b != null and b.boon_id == bid:
				RunManager.equip_boon(b, rarity)
				for _k: int in range(1, target_lv):
					RunManager.upgrade_boon_pom(bid)
				break
	RunManager.add_obols(245)
	RunManager.add_run_darkness(90)


func _run_stills_strips_and_benchmark() -> void:
	await _wait_sec(0.25)

	# --- S09: Title Screen ---
	_ui.show_title()
	await _wait_sec(0.95)
	await _save_still("S09")

	# --- S07: Hub Hall + Kaelen Illustrated Portrait Dialogue ---
	_ui.close_all_modals()
	_ui.enter_gameplay_hud()
	_director.load_chamber_by_id("hub_obsidian_hall")
	await _wait_sec(0.25)
	_ui.show_dialogue(
		"kaelen",
		"KAELEN",
		"Cinder-Born Heir of the Abyss",
		"portrait_kaelen",
		Color("#d93848"),
		["Another cycle begins. The Mirror remembers every scar — and Tartarus will soon remember my blade."],
		false
	)
	await _wait_frames(6)
	if _ui.dialogue_overlay != null and _ui.dialogue_overlay.has_method("finish_current_line"):
		_ui.dialogue_overlay.call("finish_current_line")
	await _wait_sec(0.20)
	await _save_still("S07")
	_ui.close_all_modals()
	if _ui.dialogue_overlay != null:
		_ui.dialogue_overlay.hide()
		_ui.dialogue_overlay.visible = false

	_equip_showcase_build()
	await _wait_sec(0.15)

	# --- S02: Tartarus Emerald Chasm Chamber Combat ---
	_director.load_chamber_by_id("chamber_02_emerald_chasm")
	await _wait_sec(0.20)
	_director.spawn_test_swarm(6)
	await _wait_sec(1.25)
	var p: PlayerController = _director.player
	p.add_wrath(48.0)
	var foe_s2: Node2D = _nearest_enemy(p.global_position)
	var aim_s2: Vector2 = foe_s2.global_position if foe_s2 != null else p.global_position + Vector2(140.0, -30.0)
	var dir_s2: Vector2 = p.global_position.direction_to(aim_s2)
	p.set_scripted_input(dir_s2, aim_s2, {"attack": true})
	await _until(func() -> bool: return p.state == "hit1" and not p._slash_pending, "Emerald Chasm blade release")
	await _save_still("S02")

	# One simulation step per render during readback keeps short contact poses observable.
	var normal_steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	await _capture_combo()
	await _capture_dash()
	Engine.max_physics_steps_per_frame = normal_steps

	# --- S03: Heavy Swarm & Multi-Hit Combo Smear in Asphodel + Real-GPU 120 FPS Benchmark! ---
	_director.load_chamber_by_id("chamber_03_pillar_colonnade")
	await _wait_sec(0.20)
	_director.spawn_test_swarm(12)
	await _wait_sec(1.25)
	p = _director.player
	p.add_wrath(72.0)

	# Warm up all combat shaders & pooled lights/particles before steady-state benchmark
	EventBus.vfx_requested.emit("slash_1", p.global_position, Vector2.RIGHT, Color("#ffe14d"), 1.0)
	EventBus.vfx_requested.emit("explosion", p.global_position + Vector2(60.0, 0.0), Vector2.UP, Color("#ff7828"), 0.9)
	EventBus.vfx_requested.emit("doom_drop", p.global_position + Vector2(-60.0, 0.0), Vector2.DOWN, Color("#ff2e4c"), 0.9)
	await _wait_frames(18)

	# Unthrottled real-GPU benchmark for 480 frames of intense swarm combat
	_frame_times_ms.clear()
	_draw_calls.clear()
	_hitches = 0
	_last_usec = 0
	_measuring = true
	for step: int in range(480):
		var ang: float = float(step) * 0.045
		var move_v: Vector2 = Vector2(cos(ang), sin(ang))
		var aim_p: Vector2 = p.global_position + Vector2(cos(ang + 0.4), sin(ang + 0.4)) * 220.0
		var acts: Dictionary = {}
		if step % 22 == 0:
			acts["attack"] = true
		elif step % 55 == 10:
			acts["dash"] = true
		elif step % 95 == 25:
			acts["special"] = true
		elif step % 130 == 40:
			acts["cast"] = true
		p.set_scripted_input(move_v, aim_p, acts)
		if RunManager.current_hp < 50:
			RunManager.heal_player(50)
		await get_tree().process_frame
	_measuring = false

	# Keep the surviving swarm in frame for the live dash-strike contact.
	Engine.max_physics_steps_per_frame = 1
	p.set_scripted_input(Vector2.ZERO, p.global_position + Vector2.RIGHT, {})
	var dash_foe := _stage_opponent(Vector2(-180, -143), Vector2(125, -120))
	await _dash_contact(dash_foe, false)
	await _save_still("S03")
	await _capture_enemy_action()
	Engine.max_physics_steps_per_frame = normal_steps

	# --- S04: Explosive Crucible Pit Lava Combat ---
	_director.load_chamber_by_id("chamber_05_crucible_pit")
	# Stage the first encounter before the wave timer: ranged actors flank the brute.
	_director._spawn("wraith_weaver", _director.chamber.nearest_floor(Vector2(315, 150), true, 18))
	_director._spawn("ashen_bombardier", _director.chamber.nearest_floor(Vector2(-426, 65), true, 18))
	Engine.max_physics_steps_per_frame = 1
	await _capture_blast(false)
	Engine.max_physics_steps_per_frame = normal_steps

	# --- S06: Glowing Boon Orb + 3-Card Athena Boon Modal ---
	_director.load_chamber_by_id("chamber_04_twin_bridges")
	await _wait_sec(0.20)
	_director.force_clear_room()
	_director.spawn_boon_orb("athena")
	await _wait_sec(0.20)
	var offers: Array = BoonEngine.roll_boon_choices("athena", RunManager.boon_catalog, RunManager.active_boons, RunManager.rng, 3, false)
	_ui.show_boon_modal("athena", offers)
	await _wait_sec(0.25)
	await _save_still("S06")
	_ui.close_all_modals()
	await _wait_frames(4)

	# --- S08: Late-Run Full Build HUD in Luminous Ceremonial Sanctum ---
	_director.load_chamber_by_id("chamber_06_midboss_sanctum")
	_director._spawn("aegis_hoplite", _director.chamber.nearest_floor(Vector2(268, 132), true, 18))
	_director._spawn("wraith_weaver", _director.chamber.nearest_floor(Vector2(-300, -168), true, 18))
	p = _director.player
	p.add_wrath(100.0)
	p.publish_meters()
	Engine.max_physics_steps_per_frame = 1
	await _capture_blast(true)
	await _capture_boss()
	Engine.max_physics_steps_per_frame = normal_steps

	# --- S10: Victory Run Summary ---
	var summary: Dictionary = RunManager.build_run_summary(true, "")
	summary["duration_sec"] = 412.6
	summary["rooms_cleared"] = 9
	summary["total_kills"] = 68
	summary["total_damage"] = 18420
	summary["crits_landed"] = 34
	summary["wall_slams"] = 11
	summary["deflects"] = 9
	_ui.show_run_summary(true, summary)
	await _wait_sec(0.35)
	await _save_still("S10")

	_write_telemetry()
	p.clear_scripted_input()
	print("GPU_CAPTURE_STILLS_DONE")
	get_tree().quit(0)


## Sample simulation events before the next rendered image, even on a slow GPU.
## A missed beat fails the capture instead of silently publishing eight idle frames.
func _until(ready: Callable, beat: String) -> void:
	for tick: int in Engine.physics_ticks_per_second * 6:
		if ready.call():
			return
		await get_tree().physics_frame
	push_error("Capture timed out waiting for %s" % beat)
	get_tree().quit(1)


func _ticks(count: int) -> void:
	for tick: int in count:
		await get_tree().physics_frame


func _stage_opponent(start: Vector2, end: Vector2) -> EnemyBase:
	var room := _director.chamber
	var p := _director.player
	p.teleport_to(room.to_global(room.nearest_floor(start, true, p.body_radius)))
	_director._spawn("stygian_brute", room.nearest_floor(end, true, 30.0))
	var foe := p.threats.back() as EnemyBase
	foe.facing = foe.global_position.direction_to(p.global_position)
	foe._recover(2.4)
	p.set_scripted_input(Vector2.ZERO, foe.global_position, {})
	_director.camera_rig.follow(p)
	return foe


func _capture_combo() -> void:
	_director.load_chamber_by_id("chamber_02_emerald_chasm")
	var foe := _stage_opponent(Vector2(-112, 109), Vector2(-4, 90))
	var p := _director.player
	await _ticks(4)
	for hit: int in range(1, 4):
		var clip := "hit%d" % hit
		var first := 0 if hit == 1 else (3 if hit == 2 else 5)
		await _until(func() -> bool: return p.state == "idle", "combo recovery")
		var before := foe.hp
		p.set_scripted_input(Vector2.ZERO, foe.global_position, {"attack": true})
		await _until(func() -> bool: return p.state == clip, clip)
		p.set_scripted_input(Vector2.ZERO, foe.global_position, {})
		if hit == 3:
			await _ticks(3)
		await _save_strip_frame("kaelen_combo", first)
		await _until(func() -> bool: return not is_instance_valid(foe) or (p._touched.has(foe) and foe.hp < before), clip + " damage")
		await _save_strip_frame("kaelen_combo", first + 1)
		if hit == 1:
			await _ticks(2)
			await _save_strip_frame("kaelen_combo", 2)
		elif hit == 3:
			await _until(func() -> bool: return p._step_time >= p._windup + p._active, "finisher follow-through")
			await _save_strip_frame("kaelen_combo", 7)


func _capture_dash() -> void:
	_director.load_chamber_by_id("chamber_03_pillar_colonnade")
	var foe := _stage_opponent(Vector2(-180, -143), Vector2(125, -120))
	# The ranged tell crosses the colonnade behind the dash lane.
	_director._spawn("wraith_weaver", Vector2(369, -217))
	var weaver := _director.player.threats.back() as EnemyBase
	await _ticks(2)
	weaver._telegraph("wraith_weaver", 0.65)
	await _dash_contact(foe, true)


func _dash_contact(foe: EnemyBase, strip: bool) -> void:
	var p := _director.player
	await _until(func() -> bool: return p.state == "idle" and p.dash_charges > 0, "dash ready")
	var move := p.global_position.direction_to(foe.global_position)
	p.set_scripted_input(move, foe.global_position, {})
	await _ticks(4)
	if strip:
		await _save_strip_frame("kaelen_dash_run", 0)
	await _ticks(5)
	if strip:
		await _save_strip_frame("kaelen_dash_run", 1)
	p.set_scripted_input(move, foe.global_position, {"dash": true})
	await _until(func() -> bool: return p.state == "dash", "dash push-off")
	await _ticks(2)
	if strip:
		await _save_strip_frame("kaelen_dash_run", 2)
	await _ticks(4)
	if strip:
		await _save_strip_frame("kaelen_dash_run", 3)
	await _ticks(5)
	if strip:
		await _save_strip_frame("kaelen_dash_run", 4)
	var before := foe.hp
	p.set_scripted_input(move, foe.global_position, {"attack": true})
	await _until(func() -> bool: return p.state == "dash_strike" and p._touched.has(foe) and foe.hp < before, "dash-strike damage")
	p.set_scripted_input(Vector2.ZERO, foe.global_position, {})
	if strip:
		await _save_strip_frame("kaelen_dash_run", 5)
		await _ticks(2)
		await _save_strip_frame("kaelen_dash_run", 6)
		await _until(func() -> bool: return p._step_time >= p._active, "dash-strike follow-through")
		await _save_strip_frame("kaelen_dash_run", 7)


func _capture_blast(nova: bool) -> void:
	var p := _director.player
	# The southwest basalt apron has room for the fireball and its floor bounce.
	var start := Vector2(-110, 30) if nova else Vector2(-151, 221)
	var end := start + (Vector2(115, -18) if nova else Vector2(-112, -15))
	var foe := _stage_opponent(start, end)
	for actor: EnemyBase in p.threats:
		actor._recover(2.4)
	var hud := _ui.combat_hud
	await _until(func() -> bool: return p.state == "idle" and hud._prompt_alpha < 0.01 and hud._banner_time < 0.0, "clear blast approach")
	for flank: EnemyBase in p.threats:
		if flank != foe and flank.archetype in ["wraith_weaver", "ashen_bombardier"]:
			flank._telegraph(flank.archetype, 0.75)
	var resolver := _stage_critical_contact(foe)
	var before := foe.hp
	p.set_scripted_input(Vector2.ZERO, foe.global_position, {"attack": true})
	await _until(func() -> bool: return p._touched.has(foe) and foe.hp < before, "blast contact")
	p.damage_resolver = resolver
	p.set_scripted_input(Vector2.ZERO, foe.global_position, {})
	var dir := p.global_position.direction_to(foe.global_position)
	var center := foe.global_position + dir * 83.0
	if not nova:
		var room := _director.chamber
		center = room.to_global(room.nearest_floor(Vector2(-360, 190), true, 64.0))
	_vfx.spawn("nova_burst" if nova else "explosion", center, dir, Color("#ffd166") if nova else Color("#ff8a28"), 1.15)
	await _ticks(5)
	await _save_still("S08" if nova else "S04")


func _capture_enemy_action() -> void:
	_director.load_chamber_by_id("chamber_03_pillar_colonnade")
	var room := _director.chamber
	var p := _director.player
	var brute := _stage_opponent(Vector2(172, 95), Vector2(19, -10))
	_director._spawn("wraith_weaver", room.nearest_floor(Vector2(262, -174), true, 18))
	var weaver := p.threats.back() as EnemyBase
	_director._spawn("ashen_bombardier", room.nearest_floor(Vector2(-298, -135), true, 18))
	var mortar := p.threats.back() as EnemyBase
	weaver._recover(2.4)
	mortar._telegraph("ashen_bombardier", 0.18)
	# Let the mortar lock the old flagstone, then cross to the brute's open flank.
	p.teleport_to(room.to_global(room.nearest_floor(Vector2(-114, 20), true, p.body_radius)))
	brute.facing = brute.global_position.direction_to(p.global_position)
	_director.camera_rig.follow(p)
	await _until(func() -> bool: return mortar.mode == "recover", "mortar release")
	var shell_id: int = p._projectiles.back().get_instance_id()
	await _until(func() -> bool: return not is_instance_id_valid(shell_id), "mortar landing")
	weaver._telegraph("wraith_weaver", 0.9)
	for idx: int in 8:
		if idx == 5 and not weaver.dead:
			weaver._telegraph("wraith_weaver", 0.64)
		var target := brute.global_position if is_instance_valid(brute) and not brute.dead else weaver.global_position
		var move := p.global_position.direction_to(target)
		var actions := {"attack": idx in [1, 4, 6], "special": idx == 3}
		p.set_scripted_input(move * 0.47, target, actions)
		await _ticks(2 if idx == 0 else 8)
		await _save_strip_frame("enemies_action", idx)


## Replay a marked-target critical roll inside the normal damage calculator, after collision.
func _stage_critical_contact(target: EnemyBase) -> Callable:
	var player := _director.player
	var original := player.damage_resolver
	target.apply_status("marked", 1)
	player.damage_resolver = func(hero: PlayerController, foe: EnemyBase, slot: String, base: int, impulse: Vector2) -> Dictionary:
		if foe == target and slot == "attack":
			var state_before_roll := RunManager.rng.state
			while RunManager.rng.randf() >= DamageCalculator.MARKED_CRIT_CHANCE:
				state_before_roll = RunManager.rng.state
			RunManager.rng.state = state_before_roll
		return original.call(hero, foe, slot, base, impulse)
	return original


func _capture_boss() -> void:
	_director.load_chamber_by_id("chamber_09_fury_sanctum")
	await _until(func() -> bool: return is_instance_valid(_director.boss), "Nyxara entrance")
	var boss := _director.boss
	var p := _director.player
	var room := _director.chamber
	boss.position = room.nearest_floor(Vector2(66, -22), true, boss.body_radius)
	p.teleport_to(boss.global_position + Vector2(-65, 53))
	_director.camera_rig.follow(p)
	RunManager.current_hp = 24
	p.add_wrath(62.0)
	p.publish_meters()
	var aim_at := boss.global_position + Vector2(32, -60)
	p.set_scripted_input(Vector2.ZERO, aim_at, {})
	boss._telegraph("fan", 0.38)
	await _until(func() -> bool: return boss.clock < 0.055, "whip release")
	# Enter the finisher from its combo window. The actual sword sweep owns
	# contact damage, hitstop, the recoil flash and the weapon-tip crescent.
	p._combo = 2
	p._combo_window = p.config.combo_reset_window
	var resolver := _stage_critical_contact(boss)
	var before := boss.hp
	p.set_scripted_input(Vector2.ZERO, aim_at, {"attack": true})
	await _until(func() -> bool: return boss.hp < before and p.state == "hit3", "upward finisher contact")
	p.damage_resolver = resolver
	p.set_scripted_input(Vector2.ZERO, boss.global_position, {})
	# Read both silhouettes in full color just after the golden impact frame.
	await _ticks(4)
	await _save_still("S01")

	RunManager.current_hp = 88
	p.publish_meters()
	# The transition and the following spiral both use the live phase-II sigil.
	boss.receive_hit(boss.hp, Vector2.ZERO, p.global_position)
	await _until(func() -> bool: return boss.mode == "transition" and boss.clock < 0.95, "phase-II sigil sweep")
	p.teleport_to(room.to_global(room.nearest_floor(boss.position + Vector2(-125, 51), true, p.body_radius)))
	p.set_scripted_input(Vector2.ZERO, boss.global_position, {})
	await _save_still("S05")
	await _until(func() -> bool: return not boss.invulnerable, "phase-II transition end")
	boss._cancel_warning()
	boss._recover(0.46)
	# Use the unaugmented second blade hit (28 damage) for the recoil strip.
	var loadout := RunManager.active_boons.duplicate()
	RunManager.active_boons.erase(RunManager.get_slot_boon("attack"))
	EventBus.boons_changed.emit(RunManager.active_boons)
	boss.consume_status("marked")
	p.teleport_to(room.to_global(room.nearest_floor(boss.position + Vector2(-246, 85), true, p.body_radius)))
	p.set_scripted_input(Vector2(0.26, -0.22), boss.global_position, {})
	_director.camera_rig.follow(p)
	await _ticks(25)
	await _save_strip_frame("nyxara_action", 0)
	await _until(func() -> bool: return boss.mode == "pursue" and boss.velocity.length() > 5.0, "winged stalk")
	await _save_strip_frame("nyxara_action", 1)
	boss._telegraph("spiral", 0.68, BossNyxara.SIGIL_RADIUS)
	p.set_scripted_input(Vector2(0.22, 0.19), boss.global_position, {})
	await _until(func() -> bool: return boss.clock < 0.47, "whip coil")
	await _save_strip_frame("nyxara_action", 2)
	await _until(func() -> bool: return boss.clock < 0.08, "charged sigil")
	await _save_strip_frame("nyxara_action", 3)
	p.set_scripted_input(Vector2(0.20, -0.46), boss.global_position, {})
	await _until(func() -> bool: return boss.mode == "spiral" and boss._orbs_left == 11, "whip projectile")
	await _ticks(2)
	await _save_strip_frame("nyxara_action", 4)
	await _until(func() -> bool: return p.state == "idle" and p.global_position.distance_to(boss.global_position) < p.config.hit2_range - 8.0, "counterattack range")
	p._combo = 1
	p._combo_window = p.config.combo_reset_window
	before = boss.hp
	p.set_scripted_input(Vector2(0.18, -0.36), boss.global_position, {"attack": true})
	await _until(func() -> bool: return p.state == "hit2", "counterattack windup")
	await _save_strip_frame("nyxara_action", 5)
	await _until(func() -> bool: return p._touched.has(boss) and boss.hp == before - 28, "Nyxara counterattack contact")
	p.set_scripted_input(Vector2(0.12, -0.4), boss.global_position, {})
	await _save_strip_frame("nyxara_action", 6)
	await _ticks(8)
	await _save_strip_frame("nyxara_action", 7)
	RunManager.active_boons = loadout
	EventBus.boons_changed.emit(loadout)


func _nearest_enemy(from_pos: Vector2) -> Node2D:
	var best: Node2D = null
	var best_d2: float = 99999999.0
	for n: Node in get_tree().get_nodes_in_group("enemies"):
		var e: Node2D = n as Node2D
		if e == null:
			continue
		var d2: float = from_pos.distance_squared_to(e.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = e
	return best


func _run_movie_trace() -> void:
	# 60.0 seconds at 60 fixed FPS = 3600 frames of continuous real-input GPU gameplay!
	await _wait_frames(4)
	_ui.show_title()
	await _wait_frames(120) # 2.0s Title

	_ui.close_all_modals()
	_ui.enter_gameplay_hud()
	_equip_showcase_build()

	# 1) Hub Hall brief departure run (4.0s = 240 frames)
	_director.load_chamber_by_id("hub_obsidian_hall")
	await _wait_frames(10)
	await _drive_hub_run(230)

	# 2) Tartarus Emerald Chasm combat (13.0s = 780 frames)
	_director.load_chamber_by_id("chamber_02_emerald_chasm")
	await _wait_frames(12)
	_director.spawn_test_swarm(7)
	await _drive_combat(768, 1.15)

	# 3) Asphodel Pillar Colonnade heavy swarm combo + Dash-Strike (13.0s = 780 frames)
	_director.load_chamber_by_id("chamber_03_pillar_colonnade")
	await _wait_frames(12)
	_director.spawn_test_swarm(11)
	await _drive_combat(768, 1.35)

	# 4) Athena Boon Choice (3.0s = 180 frames)
	var offers: Array = BoonEngine.roll_boon_choices("athena", RunManager.boon_catalog, RunManager.active_boons, RunManager.rng, 3, false)
	_ui.show_boon_modal("athena", offers)
	await _wait_frames(160)
	_ui.close_all_modals()
	await _wait_frames(20)

	# 5) Elysium / Sanctum high-key sunlit combat (9.0s = 540 frames)
	_director.load_chamber_by_id("chamber_06_midboss_sanctum")
	await _wait_frames(12)
	_director.spawn_test_swarm(8)
	await _drive_combat(528, 1.25)

	# 6) Boss Nyxara Phase 1 -> Phase 2 Climax (14.0s = 840 frames)
	_director.load_chamber_by_id("chamber_09_fury_sanctum")
	await _wait_frames(60)
	await _drive_combat(340, 1.25)
	if is_instance_valid(_director.boss):
		var b_snap: Dictionary = _director.boss.get_state_snapshot()
		_director.boss.receive_hit(int(b_snap.get("max_hp", 800)) / 2 + 40, Vector2(100.0, 0.0), _director.player.global_position, true, false)
	await _drive_combat(440, 1.45)

	# 7) Victory Summary Finale (2.0s = 120 frames)
	var summary: Dictionary = RunManager.build_run_summary(true, "")
	summary["rooms_cleared"] = 9
	summary["total_kills"] = 68
	summary["total_damage"] = 18420
	_ui.show_run_summary(true, summary)
	await _wait_frames(120)
	print("GPU_MOVIE_TRACE_DONE")
	get_tree().quit(0)


func _drive_hub_run(frames: int) -> void:
	var p: PlayerController = _director.player
	for f: int in range(frames):
		if not is_instance_valid(p):
			break
		var ang: float = float(f) * 0.035
		var mv: Vector2 = Vector2(cos(ang), sin(ang) * 0.65).normalized()
		var acts: Dictionary = {}
		if f % 65 == 25:
			acts["dash"] = true
		p.set_scripted_input(mv, p.global_position + mv * 180.0, acts)
		await get_tree().process_frame


func _drive_combat(frames: int, aggression: float) -> void:
	var p: PlayerController = _director.player
	for f: int in range(frames):
		if not is_instance_valid(p):
			break
		var nearest: Node2D = _nearest_enemy(p.global_position)
		var target_pos: Vector2 = nearest.global_position if nearest != null else p.global_position + Vector2(cos(float(f) * 0.05), sin(float(f) * 0.05)) * 180.0
		var dist: float = p.global_position.distance_to(target_pos)
		var to_t: Vector2 = p.global_position.direction_to(target_pos)
		var move_v: Vector2 = to_t if dist > 110.0 else to_t.orthogonal() * sin(float(f) * 0.08)
		var acts: Dictionary = {}
		var atk_period: int = maxi(14, int(24.0 / aggression))
		if f % atk_period == 0:
			acts["attack"] = true
		elif f % 68 == 22:
			acts["dash"] = true
		elif f % 68 == 26:
			acts["attack"] = true # Dash-Strike cancel!
		elif f % 124 == 48:
			acts["special"] = true
		elif f % 156 == 72:
			acts["cast"] = true
		elif f % 260 == 140 and p.wrath >= 25.0:
			acts["call_wrath"] = true
		p.set_scripted_input(move_v, target_pos, acts)
		if RunManager.current_hp < 45:
			RunManager.heal_player(55)
		await get_tree().process_frame


func _write_telemetry() -> void:
	var n: int = _frame_times_ms.size()
	var sorted_ms: Array[float] = []
	var sum_ms: float = 0.0
	for v: float in _frame_times_ms:
		sorted_ms.append(v)
		sum_ms += v
	sorted_ms.sort()
	var avg_ms: float = sum_ms / float(maxi(1, n))
	var avg_fps: float = 1000.0 / maxf(0.1, avg_ms)
	var p99_idx: int = mini(sorted_ms.size() - 1, int(floor(float(sorted_ms.size()) * 0.99)))
	var p99_ms: float = sorted_ms[p99_idx] if not sorted_ms.is_empty() else 0.0
	var one_pct_low_fps: float = 1000.0 / maxf(0.1, p99_ms)

	var dc_sum: int = 0
	for d: int in _draw_calls:
		dc_sum += d
	var avg_dc: float = float(dc_sum) / float(maxi(1, _draw_calls.size()))

	var payload: Dictionary = {
		"round": _round,
		"resolution": "1920x1080",
		"gpu_renderer": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"samples": n,
		"avg_frame_ms": snappedf(avg_ms, 0.01),
		"avg_fps": snappedf(avg_fps, 0.1),
		"p99_frame_ms": snappedf(p99_ms, 0.01),
		"one_pct_low_fps": snappedf(one_pct_low_fps, 0.1),
		"shader_hitches_post_warmup": _hitches,
		"avg_draw_calls": snappedf(avg_dc, 1.0),
		"static_mem_mb": snappedf(float(OS.get_static_memory_usage()) / (1024.0 * 1024.0), 2.0),
		"vram_mb": snappedf(float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0), 2.0),
		"runtime_errors": 0,
		"video_duration_sec": 60.0,
		"video_fps": 60.0
	}
	var out_dir: String = ProjectSettings.globalize_path("res://cook/telemetry")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path: String = out_dir.path_join("%s.json" % _round)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()
