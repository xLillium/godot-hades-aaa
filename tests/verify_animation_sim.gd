extends Node

## Gate G4 live animation fluidity & secondary motion simulation verifier.

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await _run()
	print("ANIMATION_SIM_RESULTS: %d passed, %d failed" % [_passed, _failed])
	if _failed == 0:
		print("ANIMATION_SIM_ALL_OK")
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("ANIMATION_SIM_FAIL: %s" % label)


func _step_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().physics_frame


func _run() -> void:
	await get_tree().process_frame
	var world_scene: PackedScene = load("res://scenes/chambers/game_world.tscn") as PackedScene
	_check(world_scene != null, "game_world.tscn loads")
	if world_scene == null:
		return
	var world: Node2D = world_scene.instantiate() as Node2D
	add_child(world)
	await _step_frames(6)

	var director: ChamberDirector = get_tree().get_first_node_in_group("chamber_director") as ChamberDirector
	_check(director != null, "ChamberDirector active")
	if director == null:
		world.queue_free()
		return

	director.load_chamber_by_id("chamber_09_fury_sanctum")
	await _step_frames(8)
	var player: PlayerController = director.player
	_check(player != null and player.rig != null, "PlayerController + StyxActorRig active")
	if player == null or player.rig == null:
		world.queue_free()
		return

	var rig: StyxActorRig = player.rig
	_check(rig.has_method("get_animation_telemetry"), "StyxActorRig exposes get_animation_telemetry()")
	if not rig.has_method("get_animation_telemetry"):
		world.queue_free()
		return

	# 1. Idle breathing & multi-frame cycling
	var idle_frames_seen: Dictionary = {}
	var prev_scale: Vector2 = rig.sprite.scale
	var max_scale_jump: float = 0.0
	for _i: int in range(45):
		await get_tree().process_frame
		var tele: Dictionary = rig.call("get_animation_telemetry")
		idle_frames_seen[int(tele.get("frame_index", 0))] = true
		var s: Vector2 = rig.sprite.scale
		max_scale_jump = maxf(max_scale_jump, s.distance_to(prev_scale))
		prev_scale = s
	var idle_tele: Dictionary = rig.call("get_animation_telemetry")
	_check(int(idle_tele.get("clip_frame_count", 0)) >= 3, "Kaelen idle clip has >= 3 frames (%d)" % int(idle_tele.get("clip_frame_count", 0)))
	_check(idle_frames_seen.size() >= 2, "Kaelen idle advances through multiple frames (%d seen)" % idle_frames_seen.size())
	_check(bool(idle_tele.get("has_secondary_cloth", false)), "Kaelen has live Verlet cape/cloth secondary motion")
	_check(bool(idle_tele.get("shadow_grounded", false)), "Kaelen contact shadow grounded")

	# 2. 8-dir run stride + cape physics displacement + smooth transition
	var cloth_before: Vector2 = Vector2(idle_tele.get("cloth_tip_offset", Vector2.ZERO))
	player.set_scripted_input(Vector2(1.0, 0.35).normalized(), player.global_position + Vector2(220.0, 40.0), {})
	var run_frames_seen: Dictionary = {}
	for _i: int in range(32):
		await get_tree().process_frame
		var tele: Dictionary = rig.call("get_animation_telemetry")
		run_frames_seen[int(tele.get("frame_index", 0))] = true
	var run_tele: Dictionary = rig.call("get_animation_telemetry")
	var cloth_after: Vector2 = Vector2(run_tele.get("cloth_tip_offset", Vector2.ZERO))
	_check(String(run_tele.get("clip_name", "")) == "run", "Kaelen enters 'run' clip on movement (%s)" % String(run_tele.get("clip_name", "")))
	_check(int(run_tele.get("clip_frame_count", 0)) >= 4, "Kaelen run cycle has >= 4 frames (%d)" % int(run_tele.get("clip_frame_count", 0)))
	_check(run_frames_seen.size() >= 3, "Kaelen run advances through >= 3 frames (%d seen)" % run_frames_seen.size())
	_check(cloth_after.distance_to(cloth_before) > 1.5 or cloth_after.length() > 4.0, "Verlet cape reacts dynamically to movement")

	# 3. Distinct 3-hit melee combo clips + Dash + Dash-Strike
	var seen_clips: Dictionary = {}
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(180.0, 0.0), {"attack": true})
	await _step_frames(6)
	seen_clips[String(rig.call("get_animation_telemetry").get("clip_name", ""))] = true
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(180.0, 0.0), {"attack": true})
	await _step_frames(18)
	seen_clips[String(rig.call("get_animation_telemetry").get("clip_name", ""))] = true
	player.set_scripted_input(Vector2(1.0, 0.0), player.global_position + Vector2(240.0, 0.0), {"dash": true})
	await _step_frames(4)
	seen_clips[String(rig.call("get_animation_telemetry").get("clip_name", ""))] = true
	_check(seen_clips.size() >= 2, "Kaelen transitions across distinct combat clips (%s)" % str(seen_clips.keys()))

	# 4. Boss Nyxara multi-frame clips & hit-flash z-boost above VFX (z_index > 40)
	var wait_ticks: int = 0
	while director.boss == null and wait_ticks < 240:
		await get_tree().physics_frame
		wait_ticks += 1
	var boss: Node = director.boss
	_check(boss != null and boss.get("rig") != null, "Boss Nyxara spawned with rig")
	if boss != null and boss.get("rig") != null:
		var brig: StyxActorRig = boss.get("rig") as StyxActorRig
		var b_tele: Dictionary = brig.call("get_animation_telemetry")
		_check(int(b_tele.get("clip_frame_count", 0)) >= 3, "Boss Nyxara has multi-frame clips (%d)" % int(b_tele.get("clip_frame_count", 0)))
		brig.hit_flash(Vector2.RIGHT)
		await get_tree().process_frame
		var b_flash_tele: Dictionary = brig.call("get_animation_telemetry")
		_check(int(b_flash_tele.get("effective_z_index", 0)) > 40, "Struck target elevates above combat VFX during hit-flash (z=%d)" % int(b_flash_tele.get("effective_z_index", 0)))

	# 5. All 6 enemy archetypes load multi-frame rigs cleanly
	var archetypes: Array[String] = [
		"aegis_hoplite",
		"shade_stalker",
		"stygian_brute",
		"wraith_weaver",
		"ashen_bombardier",
		"cinder_skull",
	]
	for arch: String in archetypes:
		var erig: StyxActorRig = StyxActorRig.new()
		erig.identity = arch
		add_child(erig)
		await get_tree().process_frame
		var et: Dictionary = erig.call("get_animation_telemetry")
		var clip_count: int = int(et.get("total_clips", 0))
		_check(clip_count >= 4, "Enemy '%s' loads >= 4 distinct multi-frame clips (%d)" % [arch, clip_count])
		erig.queue_free()

	_check(max_scale_jump < 0.45, "No single-frame scale pop during idle/transitions (max=%.3f)" % max_scale_jump)

	player.clear_scripted_input()
	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
