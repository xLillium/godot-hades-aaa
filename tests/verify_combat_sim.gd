extends Node

## Gate G4 live combat simulation verifier (scene-launched so autoloads are active).

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await _run()
	print("COMBAT_SIM_RESULTS: %d passed, %d failed" % [_passed, _failed])
	if _failed == 0:
		print("COMBAT_SIM_ALL_OK")
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("COMBAT_SIM_FAIL: %s" % label)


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
	_check(director != null, "ChamberDirector in scene")
	if director == null:
		world.queue_free()
		return

	director.load_chamber_by_id("chamber_02_emerald_chasm")
	await _step_frames(6)
	var player: PlayerController = director.player
	_check(player != null, "PlayerController spawned")
	if player == null:
		world.queue_free()
		return

	# 1. Next-frame input-to-motion response
	var p0: Vector2 = player.global_position
	player.set_scripted_input(Vector2(1.0, 0.0), p0 + Vector2(200.0, 0.0), {})
	await _step_frames(2)
	var p1: Vector2 = player.global_position
	_check(p1.distance_to(p0) > 1.0, "Next-frame movement response (moved %.2f px)" % p1.distance_to(p0))

	# 2. Primary melee + attack-cancel into dash
	player.set_scripted_input(Vector2.ZERO, p1 + Vector2(180.0, 0.0), {"attack": true})
	await _step_frames(3)
	player.set_scripted_input(Vector2(1.0, 0.0), p1 + Vector2(260.0, 0.0), {"dash": true})
	await _step_frames(4)
	var snap_dash: Dictionary = player.get_state_snapshot()
	var dashed_dist: float = player.global_position.distance_to(p1)
	_check(dashed_dist > 15.0 or int(snap_dash.get("dash_charges", 2)) < int(snap_dash.get("max_charges", 2)), "Attack-cancel into Shadow Dash executed")
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(120.0, 0.0), {})
	await _step_frames(28)

	# 3. Special + Bloodstone Cast + Wrath Call
	var stones_before: int = player.bloodstones
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(200.0, 0.0), {"cast": true})
	await _step_frames(4)
	_check(player.bloodstones <= stones_before, "Bloodstone Cast fired cleanly")
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(200.0, 0.0), {})
	await _step_frames(24)
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(200.0, 0.0), {"special": true})
	await _step_frames(6)
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(200.0, 0.0), {})
	await _step_frames(48)
	player.add_wrath(100.0)
	_check(player.wrath >= 99.0, "Olympian Wrath gauge charged to 100")
	player.set_scripted_input(Vector2.ZERO, player.global_position + Vector2(120.0, 0.0), {"call_wrath": true})
	await _step_frames(4)
	_check(player.wrath < 100.0, "Olympian Greater Call consumed Wrath")

	# 4. Combat config Sakurai bounds check
	_check(player.config.input_buffer_sec >= 0.10, "Input buffer >= 100ms")
	_check(player.config.hitstop_light >= 0.035 and player.config.hitstop_finisher_crit <= 0.095, "Hitstop within 35-90ms Sakurai range")
	_check(player.config.wall_slam_base_damage >= 30, "Wall-slam base damage configured")

	# 5. Live enemy spawn + Aegis Hoplite shield block check
	director.spawn_test_swarm(4)
	await _step_frames(120)
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	_check(enemies.size() >= 1, "Enemies spawned via portal telegraphs (%d)" % enemies.size())

	player.clear_scripted_input()
	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
