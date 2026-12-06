extends SceneTree

const SaveStore = preload("res://scripts/autoload/save_manager.gd")
const TEST_SAVE: String = "user://test_styxborn_save.json"
const BOON_DIR: String = "res://resources/boons/"

var passed: int = 0
var failed: int = 0
var catalog: Array[BoonData] = []
var by_id: Dictionary[String, BoonData] = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cases: Array[Callable] = [
		_test_catalog, _test_rarity, _test_damage, _test_duo_effects, _test_statuses,
		_test_wall_slams, _test_offers, _test_chambers, _test_save_roundtrip,
	]
	for test: Callable in cases:
		if test.call() != true:
			_check(false, "%s did not finish" % test.get_method())
	print("STYXBORN: %d test groups, %d passed checks, %d failed checks" % [cases.size(), passed, failed])
	quit(1 if failed > 0 else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _entry(id: String, rarity: String = "Common", level: int = 1) -> Dictionary:
	return {"boon": by_id[id], "rarity": rarity, "level": level}


func _test_catalog() -> bool:
	for file_name: String in DirAccess.get_files_at(BOON_DIR):
		if not file_name.ends_with(".tres"):
			continue
		var b: BoonData = load(BOON_DIR + file_name) as BoonData
		_check(b != null, file_name + " loads as BoonData")
		if b == null:
			continue
		catalog.append(b)
		_check(b.boon_id == file_name.get_basename() and not by_id.has(b.boon_id), file_name + " unique ID")
		by_id[b.boon_id] = b
		_check(not b.display_name.is_empty() and not b.description.is_empty() and not b.icon_path.is_empty(), file_name + " UI metadata")
		_check(b.accent_color.a > 0.0 and b.pom_scaling_factor > 0.0, file_name + " color and scaling")
		if b.is_duo:
			_check(b.slot == "duo" and b.god_id == "duo" and b.boon_id == "duo_" + b.duo_mechanic_tag, file_name + " mechanic")
			_check(b.duo_god_a != b.duo_god_b and GodRegistry.OLYMPIANS.has(b.duo_god_a) and GodRegistry.OLYMPIANS.has(b.duo_god_b), file_name + " prerequisites")
		else:
			_check(GodRegistry.OLYMPIANS.has(b.god_id), file_name + " Olympian")
	_check(catalog.size() == 39, "39 catalog resources")
	_check(GodRegistry.get_all_god_ids().size() == 5, "five Olympians")
	for god: String in GodRegistry.get_all_god_ids():
		var meta: Dictionary = GodRegistry.get_god(god)
		_check(meta.has_all(["id", "name", "title", "color", "secondary_color", "portrait_id", "crest_icon", "status_id", "flavor"]), god + " metadata")
		for suffix: String in ["attack", "special", "dash", "cast", "call", "passive_1", "passive_2"]:
			var b: BoonData = by_id.get(god + "_" + suffix)
			var slot: String = "passive" if suffix.begins_with("passive") else suffix
			_check(b != null and b.god_id == god and b.slot == slot, god + " covers " + suffix)
	for tag: String in ["merciful_end", "tempest_surge", "deadly_reversal", "hunting_blades"]:
		_check(by_id.has("duo_" + tag), tag + " in catalog")
	return true


func _test_rarity() -> bool:
	var tiers: Array[String] = ["Common", "Rare", "Epic", "Heroic", "Duo"]
	var factors: Array[float] = [1.0, 1.28, 1.62, 2.0, 1.75]
	var colors: Array[String] = ["a89373", "3a8eff", "b44cff", "ff3b5c", "5cf2d6"]
	for i: int in range(tiers.size()):
		_check(is_equal_approx(RarityMath.get_multiplier(tiers[i]), factors[i]), tiers[i] + " multiplier")
		_check(RarityMath.get_color(tiers[i]).to_html(false) == colors[i], tiers[i] + " color")
	_check(RarityMath.get_pom_multiplier(0) == 1.0, "base Pom floor")
	_check(is_equal_approx(RarityMath.get_pom_multiplier(2), 1.35), "first Pom")
	_check(is_equal_approx(RarityMath.get_pom_multiplier(3, 0.4), 1.4 + 0.4 / 1.55), "custom diminishing Pom curve")
	var tide: Dictionary = BoonEngine.get_effective_boon_bonus(by_id["poseidon_attack"], "Rare", 2)
	_check(is_equal_approx(tide.knockback_mult, 1.0 + 0.55 * 1.28 * 1.35), "only bonus knockback scales with rarity and Pom")
	var hunt: Dictionary = BoonEngine.get_effective_boon_bonus(by_id["artemis_cast"], "Epic", 2)
	_check(is_equal_approx(hunt.crit_chance, 0.20 * 1.62 * 1.35) and is_equal_approx(hunt.flat_value, 22.0 * 1.62 * 1.35), "rarity and Pom scale crit and seeking arrows")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1981
	var seen: Dictionary = {}
	var floor_ok: bool = true
	for i: int in range(512):
		seen[RarityMath.roll_rarity(rng)] = true
		floor_ok = floor_ok and RarityMath.roll_rarity(rng, "Epic") in ["Epic", "Heroic"]
		floor_ok = floor_ok and RarityMath.roll_rarity(rng, "Common", true) in ["Rare", "Epic", "Heroic"]
	_check(seen.size() == 4 and seen.has_all(RarityMath.RARITIES), "all normal rarities reachable")
	_check(floor_ok, "rarity floors")
	return true


func _test_damage() -> bool:
	var p: Dictionary = {"base_damage": 100, "forced_crit_roll": 0.9}
	_check(DamageCalculator.compute_hit({}).final_damage == 0, "empty hit")
	_check(DamageCalculator.compute_hit(p).final_damage == 100, "base hit")
	p.active_boons = [_entry("athena_attack", "Rare", 2), _entry("ares_special"), _entry("athena_passive_1")]
	var hit: Dictionary = DamageCalculator.compute_hit(p)
	_check(hit.final_damage == roundi(100.0 * (1.0 + 0.40 * 1.28 * 1.35 + 0.16)), "rarity, Pom, stacking and slot isolation")
	_check(hit.grants_deflect and hit.applied_status == "exposed" and hit.tint == by_id["athena_attack"].accent_color, "Athena hit effects")
	p.active_boons = []
	p.is_backstab = true
	p.mirror_backstab_mult = 0.25
	_check(DamageCalculator.compute_hit(p).final_damage == 175, "rear hit with Shadow Presence")
	p.target_statuses = {"exposed": true}
	_check(DamageCalculator.compute_hit(p).final_damage == 225, "Exposed rear hit")
	p.is_backstab = false
	p.is_lodged_bloodstone = true
	p.mirror_boiling_blood_mult = 0.5
	_check(DamageCalculator.compute_hit(p).final_damage == 150, "lodged Attack")
	p.slot = "cast"
	_check(DamageCalculator.compute_hit(p).final_damage == 100, "lodged Cast")
	p.target_statuses = {"marked": true}
	p.forced_crit_roll = 0.29
	hit = DamageCalculator.compute_hit(p)
	_check(hit.is_crit and hit.final_damage == 300 and is_equal_approx(hit.crit_chance, 0.3), "Marked crit")
	p.forced_crit_roll = 0.30
	_check(not DamageCalculator.compute_hit(p).is_crit, "crit threshold is exclusive")
	p.slot = "attack"
	p.active_boons = [_entry("zeus_attack"), _entry("zeus_passive_1", "Heroic")]
	hit = DamageCalculator.compute_hit(p)
	_check(hit.proc_type == "chain_lightning" and hit.bonus_proc_damage == 30 and hit.applied_status == "jolted", "chain and same-god passive")
	p.active_boons.reverse()
	_check(DamageCalculator.compute_hit(p) == hit, "passive order independence")
	p.forced_crit_roll = -1
	_check(DamageCalculator.compute_hit(p) == DamageCalculator.compute_hit(p), "deterministic fallback roll")
	return true


func _test_duo_effects() -> bool:
	var effects: StatusSystem = StatusSystem.new()
	effects.apply_status("doom", 1.1, 50)
	var p: Dictionary = {"base_damage": 100, "forced_crit_roll": 0.25, "target_statuses": effects.get_active_map(),
		"active_boons": [_entry("athena_dash"), _entry("duo_merciful_end", "Duo")], "slot": "dash"}
	var hit: Dictionary = DamageCalculator.compute_hit(p)
	_check(hit.trigger_merciful_end and hit.proc_type == "merciful_end", "Deflect flags pending Doom")
	_check(effects.detonate_doom() == 70 and effects.tick(2.0).is_empty(), "instant Doom only once")
	p.slot = "attack"
	_check(not DamageCalculator.compute_hit(p).trigger_merciful_end, "Merciful End requires a Deflect hit")
	p.active_boons = [_entry("duo_deadly_reversal", "Duo")]
	_check(not DamageCalculator.compute_hit(p).is_crit, "Reversal dormant")
	p.deadly_reversal_active = true
	_check(DamageCalculator.compute_hit(p).is_crit, "Reversal raises crit after Deflect")
	p.active_boons = [_entry("ares_cast"), _entry("duo_hunting_blades", "Duo")]
	p.slot = "cast"
	hit = DamageCalculator.compute_hit(p)
	_check(hit.proc_type == "hunting_blades" and hit.bonus_proc_damage == 69 and hit.tint != by_id["ares_cast"].accent_color, "seeking Cast conversion")
	p.slot = "special"
	_check(DamageCalculator.compute_hit(p).proc_type != "hunting_blades", "Hunting Blades is Cast-only")
	return true


func _test_statuses() -> bool:
	var s: StatusSystem = StatusSystem.new()
	s.apply_status("doom", 0.2, 30)
	_check(s.tick(1.0).is_empty() and s.has_status("doom"), "Doom fuse")
	s.apply_status("doom", 1.1, 20)
	_check(s.tick(0.1) == [{"status_id": "doom", "damage": 30}] and not s.has_status("doom"), "refresh preserves fuse and strongest wound")
	s.apply_status("jolted", 6.0, 23)
	_check(s.tick(1.0).is_empty() and s.trigger_jolted_on_attack() == 23 and s.trigger_jolted_on_attack() == 0, "Jolted discharges on one attack")
	s.apply_status("rupture", 0.0, 11)
	_check(s.tick(1.0, 79.0).is_empty(), "Rupture accumulates distance")
	var events: Array[Dictionary] = s.tick(2.0, 82.0)
	_check(events == [{"status_id": "rupture", "damage": 11}, {"status_id": "rupture", "damage": 11}], "multiple Rupture thresholds")
	_check(s.tick(1.0, 100.0).is_empty() and not s.has_status("rupture"), "movement clipped at expiry")
	s.apply_status("exposed", 0.0, 0.0)
	s.apply_status("marked", 0.0, 0.0)
	var snapshot: Dictionary = s.get_active_map()
	snapshot.exposed.remaining = 0.1
	s.tick(4.0)
	_check(s.has_status("exposed") and not s.has_status("marked"), "Marked expires first and snapshot is detached")
	s.tick(1.0)
	_check(s.get_active_map().is_empty(), "Exposed expires")
	return true


func _test_wall_slams() -> bool:
	var active: Array = [_entry("poseidon_attack"), _entry("duo_tempest_surge", "Duo")]
	var none: Dictionary = WallSlamMath.compute_wall_slam(259.0, 260.0, 40, active)
	_check(not none.triggered and none.damage == 0 and not none.triggers_tempest_surge, "below minimum impact")
	var base: Dictionary = WallSlamMath.compute_wall_slam(260.0, 260.0, 40, [])
	_check(base.triggered and base.damage == 40 and base.tempest_damage == 0, "threshold slam")
	var fast: Dictionary = WallSlamMath.compute_wall_slam(520.0, 260.0, 40, [])
	var tide: Dictionary = WallSlamMath.compute_wall_slam(520.0, 260.0, 40, active)
	_check(fast.damage > base.damage and fast.stun_sec > base.stun_sec, "speed influences damage and stun")
	_check(tide.damage == roundi(40.0 * sqrt(2.0) * 1.55) and tide.damage > fast.damage, "Poseidon slam multiplier")
	_check(tide.triggers_tempest_surge and tide.tempest_damage == 42, "Tempest Surge secondary burst")
	return true


func _test_offers() -> bool:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1977
	var active: Array = [_entry("ares_attack"), _entry("athena_dash")]
	var choices: Array[Dictionary] = BoonEngine.roll_boon_choices("athena", catalog, active, rng)
	_check(choices.size() == 3, "three choices")
	var ids: Array[String] = []
	for choice: Dictionary in choices:
		var b: BoonData = choice.boon
		ids.append(b.boon_id)
		_check(ids.count(b.boon_id) == 1 and b.boon_id != "athena_dash", "distinct unowned offer " + b.boon_id)
	_check(ids.has("duo_merciful_end") and choices[0].rarity == "Duo", "eligible Duo in a parent's offers")
	rng.seed = 1977
	var reversed: Array[BoonData] = catalog.duplicate()
	reversed.reverse()
	_check(choices == BoonEngine.roll_boon_choices("athena", reversed, active, rng), "seeded offers ignore catalog enumeration order")
	var swap: Array[Dictionary] = BoonEngine.roll_boon_choices("athena", [by_id["athena_attack"]], active, rng)
	_check(swap.size() == 1 and swap[0].replaces == active[0], "occupied core slot reports exact entry")
	var passives: Array = [_entry("athena_passive_1")]
	var stack: Array[Dictionary] = BoonEngine.roll_boon_choices("athena", [by_id["athena_passive_2"]], passives, rng)
	_check(stack.size() == 1 and stack[0].replaces.is_empty(), "passives coexist")
	for b: BoonData in catalog:
		if not b.is_duo:
			continue
		var pair: Array = [_entry(b.duo_god_a + "_attack")]
		_check(not BoonEngine.check_duo_eligible(b, pair), b.boon_id + " missing a parent")
		pair.append(_entry(b.duo_god_b + "_special"))
		_check(BoonEngine.check_duo_eligible(b, pair), b.boon_id + " both parents")
		pair.append(_entry(b.boon_id, "Duo"))
		_check(not BoonEngine.check_duo_eligible(b, pair), b.boon_id + " already owned")
		_check(BoonEngine.get_active_duo_tags(pair) == [b.duo_mechanic_tag], b.boon_id + " active tag")
	return true


func _test_chambers() -> bool:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1543
	var recent: Array[String] = ["zeus", "ares", "artemis", "athena"]
	var run_manager: Node = root.get_node("RunManager")
	run_manager.call("start_new_run", 1543)
	var sequence: Array[String] = run_manager.get("chamber_sequence")
	_check(sequence.size() == 9 and ChamberPool.CHAMBER_IDS == sequence, "nine rooms in run order")
	for index: int in range(sequence.size()):
		var seen_rewards: Dictionary = {}
		var room_ok: bool = true
		for i: int in range(32):
			var doors: Array[Dictionary] = ChamberPool.roll_exit_doors(index, rng, recent)
			room_ok = room_ok and doors.size() in [2, 3]
			var rewards: Dictionary = {}
			for door: Dictionary in doors:
				var reward: String = door.reward_type
				room_ok = room_ok and door.next_chamber_id == sequence[index] and not rewards.has(reward)
				room_ok = room_ok and not String(door.label).is_empty() and not String(door.icon_id).is_empty() and door.accent_color is Color
				rewards[reward] = true
				seen_rewards[reward] = true
				if reward.begins_with("boon_"):
					room_ok = room_ok and reward == "boon_poseidon" and door.god_id == "poseidon"
			match index:
				5: room_ok = room_ok and rewards.has("midboss")
				6: room_ok = room_ok and rewards.has("charon_shop") and (rewards.has("pom") or rewards.has("boon_poseidon"))
				8: room_ok = room_ok and rewards.has("boss")
				_: room_ok = room_ok and not (rewards.has("boss") or rewards.has("midboss") or rewards.has("charon_shop"))
		_check(room_ok, "door set for " + sequence[index])
		if index not in [5, 6, 8]:
			_check(seen_rewards.has_all(["pom", "obols", "darkness", "centaur_heart", "boon_poseidon"]), "normal reward pool for " + sequence[index])
	_check(ChamberPool.roll_exit_doors(9, rng).is_empty(), "no room after boss")
	return true


func _test_save_roundtrip() -> bool:
	var store: SaveStore = SaveStore.new()
	store.active_save_path = TEST_SAVE
	store.data = store.create_default_data()
	store.data.darkness = 73
	_check(store.save_atomic(), "write temporary save")
	store.data.darkness = 107
	store.data.mirror_ranks.shadow_presence = 3
	_check(store.save_atomic(), "replace existing temporary save")
	store.data.clear()
	_check(store.load_save(TEST_SAVE) and store.get_darkness() == 107 and store.get_mirror_rank("shadow_presence") == 3, "roundtrip currency and Mirror rank")
	_check(not FileAccess.file_exists(TEST_SAVE + ".tmp"), "atomic rename consumed staging file")
	store.free()
	for path: String in [TEST_SAVE, TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "remove " + path)
	return true
