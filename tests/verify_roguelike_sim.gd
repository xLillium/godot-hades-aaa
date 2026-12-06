extends Node

## Gate G5 live roguelike loop verifier (scene-launched so autoloads are active).

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await _run()
	print("ROGUELIKE_SIM_RESULTS: %d passed, %d failed" % [_passed, _failed])
	if _failed == 0:
		print("ROGUELIKE_SIM_ALL_OK")
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("ROGUELIKE_SIM_FAIL: %s" % label)


func _step_frames(n: int) -> void:
	for _i: int in range(n):
		await get_tree().physics_frame


func _run() -> void:
	await get_tree().process_frame
	# 1. Gods, Boons, Duo Boons
	var gods: Array[String] = GodRegistry.get_all_god_ids()
	_check(gods.size() >= 5, "5+ Olympian gods registered (%d)" % gods.size())
	RunManager.reload_boon_catalog()
	_check(RunManager.boon_catalog.size() >= 39, "39+ BoonData .tres loaded (%d)" % RunManager.boon_catalog.size())
	var duo_count: int = 0
	for res: Resource in RunManager.boon_catalog:
		var b: BoonData = res as BoonData
		if b != null and b.is_duo:
			duo_count += 1
	_check(duo_count >= 4, "4+ Duo Boons loaded (%d)" % duo_count)

	# 2. All 9 Tartarus chambers + Hub load cleanly
	var world_scene: PackedScene = load("res://scenes/chambers/game_world.tscn") as PackedScene
	var world: Node2D = world_scene.instantiate() as Node2D
	add_child(world)
	await _step_frames(4)
	var director: ChamberDirector = get_tree().get_first_node_in_group("chamber_director") as ChamberDirector
	_check(director != null, "ChamberDirector instantiated")
	if director == null:
		world.queue_free()
		return

	_check(StyxChamberData.IDS.size() >= 10, "Hub + 9 handcrafted chambers defined (%d)" % StyxChamberData.IDS.size())
	for cid: String in StyxChamberData.IDS:
		director.load_chamber_by_id(cid)
		await _step_frames(3)
		_check(director.chamber_id == cid and is_instance_valid(director.chamber), "Chamber loads: %s" % cid)

	# 3. Boss Nyxara 2-phase encounter check
	director.load_chamber_by_id("chamber_09_fury_sanctum")
	await _step_frames(180)
	_check(is_instance_valid(director.boss), "Boss Nyxara spawned in Fury Sanctum")
	if is_instance_valid(director.boss):
		var snap1: Dictionary = director.boss.get_state_snapshot()
		_check(int(snap1.get("phase", 1)) == 1, "Nyxara starts in Phase 1")
		var half_hp: int = int(snap1.get("max_hp", 800)) / 2 + 40
		director.boss.receive_hit(half_hp, Vector2(120.0, 0.0), director.player.global_position, false, false)
		await _step_frames(10)
		var snap2: Dictionary = director.boss.get_state_snapshot()
		_check(int(snap2.get("phase", 1)) == 2, "Nyxara transitions to Phase 2 at <= 50% HP")

	# 4. Atomic SaveManager Mirror upgrade roundtrip
	var tmp_save: String = "user://verify_roguelike_save_tmp.json"
	var orig_path: String = SaveManager.active_save_path
	SaveManager.load_save(tmp_save)
	SaveManager.add_darkness(200)
	var before_rank: int = SaveManager.get_mirror_rank("thick_skin")
	var bought: bool = SaveManager.purchase_mirror("thick_skin")
	_check(bought and SaveManager.get_mirror_rank("thick_skin") == before_rank + 1, "Mirror purchase succeeds")
	SaveManager.load_save(tmp_save)
	_check(SaveManager.get_mirror_rank("thick_skin") == before_rank + 1, "Atomic Mirror save persists across reload")
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_save)
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(abs_tmp)
	SaveManager.load_save(orig_path)

	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
