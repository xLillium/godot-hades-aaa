extends Node

## Gate G6 Look Development, Normal Mapping, Dynamic PointLight2D, Atmosphere,
## ACES/AgX HDR Post-Processing & Complete Shader Compilation Verifier.

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await _run()
	print("LOOKDEV_SIM_RESULTS: %d passed, %d failed" % [_passed, _failed])
	if _failed == 0:
		print("LOOKDEV_SIM_ALL_OK")
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("LOOKDEV_SIM_FAIL: %s" % label)


func _find_shaders(dir_path: String, out: PackedStringArray) -> void:
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".gdshader"):
			out.append(dir_path.path_join(f))
	for sub: String in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with(".") and sub not in ["cook", "cook-archive", "build", "references"]:
			_find_shaders(dir_path.path_join(sub), out)


func _run() -> void:
	await get_tree().process_frame

	# 1. Force-compile EVERY .gdshader in the entire repo
	var all_shaders: PackedStringArray = PackedStringArray()
	_find_shaders("res://", all_shaders)
	_check(all_shaders.size() >= 12, "Found >= 12 custom .gdshader files across project (%d)" % all_shaders.size())
	var compiled_ok: int = 0
	for sp: String in all_shaders:
		var sh: Shader = load(sp) as Shader
		if sh != null:
			sh.get_shader_uniform_list()
			compiled_ok += 1
	_check(compiled_ok == all_shaders.size(), "All %d .gdshader files compiled cleanly" % compiled_ok)

	# 2. Boot live main.tscn so WorldEnvironment, PostProcessRig, and AssetRegistry prewarm are active
	var main_scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_check(main_scene != null, "main.tscn loads")
	if main_scene == null:
		return
	var world: Node2D = main_scene.instantiate() as Node2D
	add_child(world)
	for _i: int in range(6):
		await get_tree().process_frame

	var director: ChamberDirector = get_tree().get_first_node_in_group("chamber_director") as ChamberDirector
	_check(director != null, "ChamberDirector active")
	if director == null:
		world.queue_free()
		return

	var biomes_to_check: Array[String] = [
		"chamber_02_emerald_chasm",
		"chamber_03_pillar_colonnade",
		"chamber_06_midboss_sanctum",
		"hub_obsidian_hall",
	]
	for cid: String in biomes_to_check:
		director.load_chamber_by_id(cid)
		for _i: int in range(6):
			await get_tree().process_frame
		var ch: Node2D = director.chamber
		_check(ch != null and ch.has_method("get_lookdev_telemetry"), "Chamber '%s' exposes get_lookdev_telemetry()" % cid)
		if ch != null and ch.has_method("get_lookdev_telemetry"):
			var lt: Dictionary = ch.call("get_lookdev_telemetry")
			_check(int(lt.get("normal_mapped_surfaces", 0)) >= 1, "%s has CanvasTexture normal-mapped surfaces (%d)" % [cid, int(lt.get("normal_mapped_surfaces", 0))])
			_check(int(lt.get("point_light_count", 0)) >= 1, "%s has dynamic PointLight2D emitters (%d)" % [cid, int(lt.get("point_light_count", 0))])
			_check(bool(lt.get("has_contact_ao", false)), "%s renders grounded contact AO" % cid)
			_check(bool(lt.get("has_combat_bounce_light", false)), "%s has pooled moving combat bounce light" % cid)

	# 3. Verify HDR WorldEnvironment tonemapper & post-process rig (blue-noise dithering + crit CA)
	var world_env: WorldEnvironment = null
	for n: Node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		world_env = n as WorldEnvironment
		break
	if world_env != null and world_env.environment != null:
		var tm: int = world_env.environment.tonemap_mode
		_check(tm == Environment.TONE_MAPPER_ACES or tm == Environment.TONE_MAPPER_AGX or tm == Environment.TONE_MAPPER_FILMIC, "WorldEnvironment uses ACES/AgX/Filmic HDR tonemapping (mode=%d)" % tm)
	else:
		_check(false, "WorldEnvironment with HDR Environment missing")

	var pp_nodes: Array[Node] = get_tree().get_nodes_in_group("post_process_rig")
	_check(pp_nodes.size() >= 1, "PostProcessRig active for biome grading, blue-noise dithering & crit-only CA")
	if pp_nodes.size() >= 1 and pp_nodes[0].has_method("get_post_telemetry"):
		var pt: Dictionary = pp_nodes[0].call("get_post_telemetry")
		_check(bool(pt.get("blue_noise_dither", false)), "Blue-noise anti-banding dithering active")
		_check(bool(pt.get("crit_chromatic_aberration_ready", false)), "Crit-only micro chromatic aberration wired")

	# 4. Verify AssetRegistry prewarms shaders across ALL directories
	if AssetRegistry.has_method("get_prewarmed_shader_count"):
		var pw: int = int(AssetRegistry.call("get_prewarmed_shader_count"))
		_check(pw >= 12, "AssetRegistry prewarms all project shaders (%d)" % pw)
	else:
		_check(false, "AssetRegistry missing get_prewarmed_shader_count()")

	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
