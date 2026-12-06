extends Node

## Manages active run state, equipped Boons, chamber sequence, currencies, and Run Summary.

const BASE_MAX_HP: int = 100
const BASE_BLOODSTONES: int = 1

var in_run: bool = false
var run_start_msec: int = 0
var chamber_index: int = 0
var obols: int = 0
var darkness_earned: int = 0
var max_hp: int = BASE_MAX_HP
var current_hp: int = BASE_MAX_HP
var death_defiances_left: int = 1
var death_defiances_max: int = 1
var max_bloodstones: int = BASE_BLOODSTONES

var total_damage_dealt: int = 0
var total_kills: int = 0
var wall_slams_landed: int = 0
var crits_landed: int = 0
var deflects_landed: int = 0
var rooms_cleared: int = 0

## Array of Dictionaries: { "boon": BoonData, "rarity": String, "level": int }
var active_boons: Array[Dictionary] = []
var chamber_sequence: Array[String] = []
var seen_gods_this_run: Array[String] = []
var boon_catalog: Array[Resource] = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	_load_boon_catalog()


func _load_boon_catalog() -> void:
	boon_catalog.clear()
	var dir: DirAccess = DirAccess.open("res://resources/boons")
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var res: Resource = load("res://resources/boons/" + file_name)
			if res != null:
				boon_catalog.append(res)
		file_name = dir.get_next()
	dir.list_dir_end()


func reload_boon_catalog() -> void:
	_load_boon_catalog()


func start_new_run(seed_override: int = 0) -> void:
	if seed_override != 0:
		rng.seed = seed_override
	else:
		rng.randomize()
	in_run = true
	run_start_msec = Time.get_ticks_msec()
	chamber_index = 0
	obols = 50
	darkness_earned = 0
	max_hp = BASE_MAX_HP + SaveManager.get_max_hp_bonus()
	current_hp = max_hp
	death_defiances_max = SaveManager.get_death_defiance_count()
	death_defiances_left = death_defiances_max
	max_bloodstones = BASE_BLOODSTONES
	total_damage_dealt = 0
	total_kills = 0
	wall_slams_landed = 0
	crits_landed = 0
	deflects_landed = 0
	rooms_cleared = 0
	active_boons.clear()
	seen_gods_this_run.clear()
	chamber_sequence = [
		"chamber_01_vestibule",
		"chamber_02_emerald_chasm",
		"chamber_03_pillar_colonnade",
		"chamber_04_twin_bridges",
		"chamber_05_crucible_pit",
		"chamber_06_midboss_sanctum",
		"chamber_07_charon_crossing",
		"chamber_08_labyrinth_traps",
		"chamber_09_fury_sanctum"
	]
	EventBus.player_health_changed.emit(current_hp, max_hp, float(current_hp))
	EventBus.player_death_defiance_changed.emit(death_defiances_left, death_defiances_max)
	EventBus.currencies_changed.emit(obols, SaveManager.get_darkness() + darkness_earned)
	EventBus.boons_changed.emit(active_boons)
	EventBus.run_started.emit()


func get_slot_boon(slot_name: String) -> Dictionary:
	for entry: Dictionary in active_boons:
		var b: Resource = entry.get("boon")
		if b != null and String(b.get("slot")) == slot_name:
			return entry
	return {}


func has_boon_id(boon_id: String) -> bool:
	for entry: Dictionary in active_boons:
		var b: Resource = entry.get("boon")
		if b != null and String(b.get("boon_id")) == boon_id:
			return true
	return false


func has_god_boon(god_id: String) -> bool:
	for entry: Dictionary in active_boons:
		var b: Resource = entry.get("boon")
		if b != null and String(b.get("god_id")) == god_id:
			return true
	return false


func equip_boon(boon_res: Resource, rarity: String = "Common") -> void:
	if boon_res == null:
		return
	var slot_name: String = String(boon_res.get("slot"))
	var god_id: String = String(boon_res.get("god_id"))
	if not seen_gods_this_run.has(god_id) and god_id != "duo":
		seen_gods_this_run.append(god_id)
	# Replace existing core slot boon (attack/special/dash/cast/call), stack passives/duos
	if slot_name in ["attack", "special", "dash", "cast", "call"]:
		for i: int in range(active_boons.size()):
			var existing: Resource = active_boons[i].get("boon")
			if existing != null and String(existing.get("slot")) == slot_name:
				active_boons[i] = {"boon": boon_res, "rarity": rarity, "level": 1}
				EventBus.boons_changed.emit(active_boons)
				return
	active_boons.append({"boon": boon_res, "rarity": rarity, "level": 1})
	EventBus.boons_changed.emit(active_boons)


func upgrade_boon_pom(boon_id: String) -> bool:
	for i: int in range(active_boons.size()):
		var b: Resource = active_boons[i].get("boon")
		if b != null and String(b.get("boon_id")) == boon_id:
			active_boons[i]["level"] = int(active_boons[i].get("level", 1)) + 1
			EventBus.boons_changed.emit(active_boons)
			return true
	return false


func add_obols(amount: int) -> void:
	obols = maxi(0, obols + amount)
	EventBus.currencies_changed.emit(obols, SaveManager.get_darkness() + darkness_earned)


func spend_obols(cost: int) -> bool:
	if obols < cost:
		return false
	obols -= cost
	EventBus.currencies_changed.emit(obols, SaveManager.get_darkness() + darkness_earned)
	return true


func add_run_darkness(amount: int) -> void:
	darkness_earned += maxi(0, amount)
	EventBus.currencies_changed.emit(obols, SaveManager.get_darkness() + darkness_earned)


func add_max_hp(bonus: int) -> void:
	max_hp += bonus
	current_hp = mini(max_hp, current_hp + bonus)
	EventBus.player_health_changed.emit(current_hp, max_hp, float(current_hp))


func heal_player(amount: int) -> void:
	current_hp = mini(max_hp, current_hp + maxi(0, amount))
	EventBus.player_health_changed.emit(current_hp, max_hp, float(current_hp))


func build_run_summary(victory: bool, cause_of_death: String = "") -> Dictionary:
	var duration_sec: float = maxf(0.1, float(Time.get_ticks_msec() - run_start_msec) / 1000.0)
	var boon_names: Array[String] = []
	for entry: Dictionary in active_boons:
		var b: Resource = entry.get("boon")
		if b != null:
			boon_names.append("%s (%s Lv.%d)" % [String(b.get("display_name")), String(entry.get("rarity", "Common")), int(entry.get("level", 1))])
	return {
		"victory": victory,
		"cause_of_death": cause_of_death,
		"duration_sec": snappedf(duration_sec, 0.1),
		"rooms_cleared": rooms_cleared,
		"chamber_reached": chamber_index + 1,
		"total_kills": total_kills,
		"total_damage": total_damage_dealt,
		"crits_landed": crits_landed,
		"wall_slams": wall_slams_landed,
		"deflects": deflects_landed,
		"obols_left": obols,
		"darkness_earned": darkness_earned,
		"boons": boon_names
	}


func finish_run(victory: bool, cause_of_death: String = "") -> Dictionary:
	in_run = false
	var summary: Dictionary = build_run_summary(victory, cause_of_death)
	SaveManager.record_run(summary)
	EventBus.run_ended.emit(victory, summary)
	return summary
