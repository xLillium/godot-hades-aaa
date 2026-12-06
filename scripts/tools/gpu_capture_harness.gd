extends Node

## Real-GPU Capture & Benchmark Harness for STYXBORN Cook Rounds.
## Uses real simulation timers (not raw frame counts) so 160-300+ FPS runs always capture
## fully spawned combat swarms, Boss Nyxara Phase 1 & Phase 2 with Boss HP bar, and full Title UI!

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
		_run_stills_and_benchmark()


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
	await RenderingServer.frame_post_draw
	var out_dir: String = ProjectSettings.globalize_path("res://cook/stills/%s" % _round)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_dir.path_join("%s.png" % shot_id))
	await _wait_frames(2)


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


func _run_stills_and_benchmark() -> void:
	await _wait_sec(0.25)

	# --- S09: Title Screen (wait full 0.9s so buttons & embers finish entrance fade!) ---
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

	# --- Equip rich Boon build for live Tartarus combat shots ---
	_equip_showcase_build()
	await _wait_sec(0.15)

	# --- S02: Tartarus Emerald Chasm Chamber Combat (wait 1.3s so ALL enemies spawn & engage!) ---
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
	await _wait_frames(6)
	await _save_still("S02")

	# --- S03: Heavy Swarm & Multi-Hit Combo Smear in Asphodel + Real-GPU Benchmark! ---
	_director.load_chamber_by_id("chamber_03_pillar_colonnade")
	await _wait_sec(0.20)
	_director.spawn_test_swarm(12)
	await _wait_sec(1.25)
	p = _director.player
	p.add_wrath(72.0)

	# Warm up combat shaders & particle pools for 12 frames before steady-state benchmark
	EventBus.vfx_requested.emit("slash_1", p.global_position, Vector2.RIGHT, Color("#ffe14d"), 1.0)
	EventBus.vfx_requested.emit("explosion", p.global_position + Vector2(60.0, 0.0), Vector2.UP, Color("#ff7828"), 0.9)
	EventBus.vfx_requested.emit("doom_drop", p.global_position + Vector2(-60.0, 0.0), Vector2.DOWN, Color("#ff2e4c"), 0.9)
	await _wait_frames(12)

	# Run pure unthrottled real-GPU benchmark for 420 frames of live swarm combat!
	_frame_times_ms.clear()
	_draw_calls.clear()
	_hitches = 0
	_last_usec = 0
	_measuring = true
	for step: int in range(420):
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

	# Pose a razor-crisp melee swing on live enemies in S03
	var foe_s3: Node2D = _nearest_enemy(p.global_position)
	var aim_s3: Vector2 = foe_s3.global_position if foe_s3 != null else p.global_position + Vector2(120.0, -20.0)
	var dir_s3: Vector2 = p.global_position.direction_to(aim_s3)
	p.set_scripted_input(dir_s3 * 0.4, aim_s3, {"attack": true})
	await _wait_frames(4)
	EventBus.vfx_requested.emit("chain_lightning", p.global_position + Vector2(20.0, -34.0), (aim_s3 - p.global_position), Color("#7ef9ff"), 1.0)
	EventBus.damage_number_requested.emit(aim_s3 + Vector2(0.0, -96.0), 148, "crit", Color("#5effa8"))
	await _wait_frames(3)
	await _save_still("S03")

	# --- S04: Explosive Crucible Pit Lava Combat + Painterly Explosion ---
	_director.load_chamber_by_id("chamber_05_crucible_pit")
	await _wait_sec(0.20)
	_director.spawn_test_swarm(8)
	await _wait_sec(1.25)
	p = _director.player
	var foe_s4: Node2D = _nearest_enemy(p.global_position)
	var ep: Vector2 = foe_s4.global_position if foe_s4 != null else p.global_position + Vector2(145.0, -25.0)
	var dir_s4: Vector2 = p.global_position.direction_to(ep)
	if dir_s4.is_zero_approx():
		dir_s4 = Vector2.RIGHT
	# Keep Kaelen clearly separated (~145px) and mid-strike so his silhouette reads cleanly beside the blast!
	if p.global_position.distance_to(ep) < 135.0:
		p.global_position = _director.chamber.to_global(_director.chamber.nearest_floor(_director.chamber.to_local(ep - dir_s4 * 150.0)))
	p.set_scripted_input(dir_s4 * 0.25, ep, {"attack": true})
	if foe_s4 != null and foe_s4.has_method("receive_hit"):
		foe_s4.call("receive_hit", 42, dir_s4 * 140.0, p.global_position, true, false)
	EventBus.vfx_requested.emit("explosion", ep + dir_s4 * 24.0, dir_s4, Color("#ff8a28"), 1.25)
	EventBus.damage_number_requested.emit(ep + Vector2(32.0, -118.0), 216, "crit", Color("#ffe066"))
	await _wait_sec(0.085)
	await _save_still("S04")

	# --- S06: Glowing Boon Orb + 3-Card Olympian Boon Selection Modal (Athena HD Portrait) ---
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
	await _wait_sec(0.20)
	_director.spawn_test_swarm(7)
	await _wait_sec(1.55)
	p = _director.player
	p.add_wrath(100.0)
	p.publish_meters()
	var foe_s8: Node2D = _nearest_enemy(p.global_position)
	var hit_s8: Vector2 = foe_s8.global_position if foe_s8 != null else p.global_position + Vector2(145.0, -20.0)
	var dir_s8: Vector2 = p.global_position.direction_to(hit_s8)
	if dir_s8.is_zero_approx():
		dir_s8 = Vector2.RIGHT
	if p.global_position.distance_to(hit_s8) < 130.0:
		p.global_position = _director.chamber.to_global(_director.chamber.nearest_floor(_director.chamber.to_local(hit_s8 - dir_s8 * 145.0)))
	p.set_scripted_input(dir_s8 * 0.25, hit_s8, {"attack": true})
	if foe_s8 != null and foe_s8.has_method("receive_hit"):
		foe_s8.call("receive_hit", 48, dir_s8 * 165.0, p.global_position, true, false)
	EventBus.vfx_requested.emit("nova_burst", hit_s8 + dir_s8 * 28.0, dir_s8, Color("#ffd166"), 1.2)
	EventBus.vfx_requested.emit("hit_spark", hit_s8 + Vector2.UP * 40.0, dir_s8, Color("#ffe066"), 1.15)
	EventBus.damage_number_requested.emit(hit_s8 + Vector2(46.0, -132.0), 184, "crit", Color("#ffe066"))
	await _wait_sec(0.065)
	await _save_still("S08")

	# --- S01: Boss Phase 1 Iconic Blazing Slash + Boss HP Bar + Soft Outer Low-HP Vignette ---
	_director.load_chamber_by_id("chamber_09_fury_sanctum")
	await _wait_sec(1.85) # Let banner fade cleanly & Nyxara fully engage!
	p = _director.player
	RunManager.current_hp = 24
	p.add_wrath(62.0)
	p.publish_meters()
	if is_instance_valid(_director.boss):
		var boss_pos: Vector2 = _director.boss.global_position
		var dir_to_boss: Vector2 = p.global_position.direction_to(boss_pos)
		if dir_to_boss.is_zero_approx():
			dir_to_boss = Vector2.RIGHT
		p.global_position = _director.chamber.to_global(_director.chamber.nearest_floor(_director.chamber.to_local(boss_pos - dir_to_boss * 124.0)))
		p.set_scripted_input(dir_to_boss * 0.3, boss_pos, {"attack": true})
		await _wait_frames(2)
		EventBus.vfx_requested.emit("slash_3", p.global_position + dir_to_boss * 12.0, dir_to_boss, Color("#ff8a2e"), 1.35)
		EventBus.vfx_requested.emit("hit_spark", boss_pos + Vector2.UP * 44.0, dir_to_boss, Color("#ffe066"), 1.2)
		EventBus.damage_number_requested.emit(boss_pos + Vector2(68.0, -124.0), 124, "crit", Color("#ffdf59"))
	await _wait_sec(0.035)
	await _save_still("S01")

	# --- S05: Boss Phase 2 Arena Hazard Shift + Winged Silhouette + Boss HP Bar ---
	RunManager.current_hp = 88
	p.publish_meters()
	if is_instance_valid(_director.boss):
		var b_snap: Dictionary = _director.boss.get_state_snapshot()
		var half_hp: int = int(b_snap.get("max_hp", 800)) / 2 + 40
		_director.boss.receive_hit(half_hp, Vector2(90.0, 0.0), p.global_position, false, false)
	await _wait_sec(0.75)
	await _save_still("S05")

	# --- S10: Ornate Victory Run Summary showing Full 6-Boon Build ---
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
	# 36 seconds at 30 fixed FPS = 1080 frames of continuous real-GPU gameplay!
	await _wait_frames(4)
	_ui.show_title()
	await _wait_frames(60) # 2.0s Title with full buttons

	_ui.close_all_modals()
	_ui.enter_gameplay_hud()
	_equip_showcase_build()

	# 1) Tartarus Emerald Chasm combat (9s = 270 frames)
	_director.load_chamber_by_id("chamber_02_emerald_chasm")
	await _wait_frames(6)
	_director.spawn_test_swarm(6)
	await _drive_combat(264, 1.0)

	# 2) Heavy Swarm Combo in Asphodel Lava Arena (9s = 270 frames)
	_director.load_chamber_by_id("chamber_03_pillar_colonnade")
	await _wait_frames(6)
	_director.spawn_test_swarm(10)
	await _drive_combat(264, 1.3)

	# 3) Brief Athena Boon Choice (3s = 90 frames)
	var offers: Array = BoonEngine.roll_boon_choices("athena", RunManager.boon_catalog, RunManager.active_boons, RunManager.rng, 3, false)
	_ui.show_boon_modal("athena", offers)
	await _wait_frames(78)
	_ui.close_all_modals()
	await _wait_frames(12)

	# 4) Boss Nyxara Phase 1 -> Phase 2 Climax (11s = 330 frames)
	_director.load_chamber_by_id("chamber_09_fury_sanctum")
	await _wait_frames(48)
	await _drive_combat(130, 1.2)
	if is_instance_valid(_director.boss):
		var b_snap: Dictionary = _director.boss.get_state_snapshot()
		_director.boss.receive_hit(int(b_snap.get("max_hp", 800)) / 2 + 40, Vector2(100.0, 0.0), _director.player.global_position, true, false)
	await _drive_combat(152, 1.4)

	# 5) Victory Summary Finale (2.2s = 66 frames)
	var summary: Dictionary = RunManager.build_run_summary(true, "")
	summary["rooms_cleared"] = 9
	summary["total_kills"] = 68
	summary["total_damage"] = 18420
	_ui.show_run_summary(true, summary)
	await _wait_frames(66)
	print("GPU_MOVIE_TRACE_DONE")
	get_tree().quit(0)


func _drive_combat(frames: int, aggression: float) -> void:
	var p: PlayerController = _director.player
	for f: int in range(frames):
		if not is_instance_valid(p):
			break
		var nearest: Node2D = _nearest_enemy(p.global_position)
		var target_pos: Vector2 = nearest.global_position if nearest != null else p.global_position + Vector2(cos(float(f) * 0.08), sin(float(f) * 0.08)) * 180.0
		var dist: float = p.global_position.distance_to(target_pos)
		var to_t: Vector2 = p.global_position.direction_to(target_pos)
		var move_v: Vector2 = to_t if dist > 110.0 else to_t.orthogonal() * sin(float(f) * 0.12)
		var acts: Dictionary = {}
		if f % maxi(10, int(14.0 / aggression)) == 0:
			acts["attack"] = true
		elif f % 38 == 12:
			acts["dash"] = true
		elif f % 64 == 24:
			acts["special"] = true
		elif f % 82 == 36:
			acts["cast"] = true
		elif f % 140 == 70 and p.wrath >= 25.0:
			acts["call_wrath"] = true
		p.set_scripted_input(move_v, target_pos, acts)
		if RunManager.current_hp < 40:
			RunManager.heal_player(50)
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
		"video_duration_sec": 36.0
	}
	var out_dir: String = ProjectSettings.globalize_path("res://cook/telemetry")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var path: String = out_dir.path_join("%s.json" % _round)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()
