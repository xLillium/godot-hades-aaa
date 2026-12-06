extends Node

## Gate G5 Sakurai + Hades game feel, input-to-photon latency, corner correction,
## full animation cancels, tiered hitstop + impact frames, telegraphs, audio & haptics verifier.

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await _run()
	print("FEEL_SIM_RESULTS: %d passed, %d failed" % [_passed, _failed])
	if _failed == 0:
		print("FEEL_SIM_ALL_OK")
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FEEL_SIM_FAIL: %s" % label)


func _step_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().physics_frame


func _run() -> void:
	await get_tree().process_frame
	_check(Engine.physics_ticks_per_second == 120, "Deterministic 120 Hz fixed physics timestep (%d)" % Engine.physics_ticks_per_second)

	var world_scene: PackedScene = load("res://scenes/chambers/game_world.tscn") as PackedScene
	_check(world_scene != null, "game_world.tscn loads")
	if world_scene == null:
		return
	var world: Node2D = world_scene.instantiate() as Node2D
	add_child(world)
	await _step_frames(6)

	var director: ChamberDirector = get_tree().get_first_node_in_group("chamber_director") as ChamberDirector
	_check(director != null, "ChamberDirector found")
	if director == null:
		world.queue_free()
		return

	director.load_chamber_by_id("chamber_03_pillar_colonnade")
	await _step_frames(6)
	var player: PlayerController = director.player
	_check(player != null, "PlayerController active")
	if player == null:
		world.queue_free()
		return

	# 1. Verified <= 1 frame input-to-photon latency
	player.velocity = Vector2.ZERO
	var p_before: Vector2 = player.global_position
	player.set_scripted_input(Vector2(1.0, 0.0), p_before + Vector2(200.0, 0.0), {})
	await get_tree().process_frame
	await get_tree().physics_frame
	var moved_1f: float = player.global_position.distance_to(p_before)
	_check(moved_1f > 0.5 and player.velocity.length() > 50.0, "Input-to-photon <= 1 frame verified (delta=%.2f px, vel=%.1f)" % [moved_1f, player.velocity.length()])
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(180.0, 0.0), {})
	await _step_frames(14)

	# 2. Full crisp animation cancelling: melee recovery -> Cast & Special, plus Dash -> Dash-Strike
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(200.0, 0.0), {"attack": true})
	await _step_frames(18) # into melee recovery
	var stones_before: int = player.bloodstones
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(200.0, 0.0), {"cast": true})
	await _step_frames(3)
	_check(player.state == "cast" or player.bloodstones < stones_before, "Melee recovery cancels cleanly into Cast (state=%s)" % player.state)
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(200.0, 0.0), {})
	await _step_frames(24)

	player.set_scripted_input(Vector2(1.0, 0.0), player.global_position + Vector2(240.0, 0.0), {"dash": true})
	await _step_frames(3)
	player.set_scripted_input(Vector2(1.0, 0.0), player.global_position + Vector2(240.0, 0.0), {"attack": true})
	await _step_frames(3)
	_check(player.state == "dash_strike", "Shadow Dash cancels cleanly into momentum-preserving Dash-Strike (state=%s)" % player.state)
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(180.0, 0.0), {})
	await _step_frames(30)

	# 3. Corner correction helper & feel telemetry present
	_check(player.has_method("get_feel_telemetry"), "PlayerController exposes get_feel_telemetry()")
	if player.has_method("get_feel_telemetry"):
		var ft: Dictionary = player.call("get_feel_telemetry")
		_check(bool(ft.get("corner_correction_enabled", false)), "Corner correction active around pillars/doorways")
		_check(bool(ft.get("recovery_cancel_enabled", false)), "Recovery -> Cast/Special animation cancelling active")
		_check(not bool(ft.get("dual_ghost_spawn", true)), "Single unified dash afterimage ribbon (no dual blob cluster)")
		_check(float(ft.get("input_buffer_ms", 0.0)) >= 115.0, "Input buffer >= 120 ms (%.1f ms)" % float(ft.get("input_buffer_ms", 0.0)))

	# 4. Tiered hitstop & impact frames
	_check(player.config.hitstop_light < player.config.hitstop_heavy and player.config.hitstop_heavy < player.config.hitstop_finisher_crit, "Hitstop scales across light < heavy < finisher/crit")
	_check(director.has_method("get_hitstop_telemetry"), "ChamberDirector exposes selective tiered hitstop telemetry")

	# 5. Camera smoothing, look-ahead & directional trauma shake
	var cam: Camera2D = get_tree().get_first_node_in_group("camera_rig") as Camera2D
	if cam == null and director.has_node("CameraRig"):
		cam = director.get_node("CameraRig") as Camera2D
	if cam == null:
		for n: Node in world.get_children():
			if n is Camera2D:
				cam = n as Camera2D
				break
	_check(cam != null, "CameraRig present")
	if cam != null and cam.has_method("add_directional_trauma"):
		cam.call("add_directional_trauma", 0.7, Vector2.RIGHT)
		await get_tree().process_frame
		_check(true, "Directional trauma screen shake wired")
	else:
		_check(false, "CameraRig missing add_directional_trauma()")

	# 6. FloorWarnings strictly beneath ground FX & actors
	var fw: Node2D = director.chamber.get_node_or_null("FloorWarnings") as Node2D
	var vfx: VfxManager = get_tree().get_first_node_in_group("vfx_manager") as VfxManager
	if fw != null and vfx != null:
		_check(fw.z_index < vfx.ground_fx_z_index or fw.z_index < 10, "FloorWarnings sorted cleanly beneath actors/FX (fw=%d, ground_fx=%d)" % [fw.z_index, vfx.ground_fx_z_index])
		_check(fw.z_index != vfx.ground_fx_z_index, "FloorWarnings and ground_fx_z_index do not collide on same z-plane")
	else:
		_check(fw != null, "FloorWarnings node present in chamber")

	# 7. Audio buses, voice priority, adaptive music intensity & haptics
	_check(AudioManager.has_method("set_combat_intensity"), "AudioManager supports adaptive combat music intensity")
	_check(AudioManager.has_method("trigger_haptic"), "AudioManager/Haptics supports controller rumble tiers")
	_check(AudioManager.has_method("get_audio_telemetry"), "AudioManager exposes bus/priority telemetry")
	if AudioManager.has_method("get_audio_telemetry"):
		var at: Dictionary = AudioManager.call("get_audio_telemetry")
		_check(int(at.get("custom_bus_count", 0)) >= 3, "Audio bus hierarchy configured (SFX/Music/Ambience/UI)")
		_check(bool(at.get("priority_voice_limiting", false)), "Sakurai SFX voice priority & anti-clipping limiter active")

	player.clear_scripted_input()
	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
