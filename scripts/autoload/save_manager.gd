extends Node

## Atomic persistent Mirror of Night & Run History storage in user://.

const SAVE_PATH: String = "user://styxborn_save.json"
const SAVE_TMP_PATH: String = "user://styxborn_save.json.tmp"
const SAVE_VERSION: int = 1

const MIRROR_DEFINITIONS: Dictionary = {
	"death_defiance": {
		"name": "Death Defiance",
		"description": "Defy death and restore 50% Max HP in a blast of Stygian fire.",
		"max_rank": 3,
		"costs": [30, 80, 150],
		"per_rank_label": "+1 Charge"
	},
	"greater_reflex": {
		"name": "Greater Reflex",
		"description": "Channel additional Shadow Dash charges in rapid succession.",
		"max_rank": 2,
		"costs": [25, 90],
		"per_rank_label": "+1 Dash"
	},
	"thick_skin": {
		"name": "Thick Skin",
		"description": "Temper your mortal vessel with Chthonic vitality.",
		"max_rank": 4,
		"costs": [20, 45, 80, 120],
		"per_rank_label": "+25 Max HP"
	},
	"shadow_presence": {
		"name": "Shadow Presence",
		"description": "Strike foes from behind for devastating Backstab bonus damage.",
		"max_rank": 4,
		"costs": [15, 35, 65, 100],
		"per_rank_label": "+25% Backstab"
	},
	"boiling_blood": {
		"name": "Boiling Blood",
		"description": "Deal amplified Attack & Special damage to foes pierced by Bloodstones.",
		"max_rank": 4,
		"costs": [20, 45, 75, 115],
		"per_rank_label": "+25% Lodged Dmg"
	}
}

var data: Dictionary = {}
var active_save_path: String = SAVE_PATH


func _ready() -> void:
	load_save()


func create_default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"darkness": 60,
		"total_runs": 0,
		"total_escapes": 0,
		"best_clear_seconds": -1.0,
		"mirror_ranks": {
			"death_defiance": 1,
			"greater_reflex": 1,
			"thick_skin": 0,
			"shadow_presence": 1,
			"boiling_blood": 1
		},
		"seen_dialogues": [],
		"run_history": [],
		"settings": {
			"master_volume": 0.85,
			"music_volume": 0.72,
			"sfx_volume": 0.90,
			"screen_shake": 1.0,
			"aim_assist": true,
			"vsync": false
		}
	}


func load_save(path_override: String = "") -> bool:
	if not path_override.is_empty():
		active_save_path = path_override
	if not FileAccess.file_exists(active_save_path):
		data = create_default_data()
		save_atomic()
		return true
	var file: FileAccess = FileAccess.open(active_save_path, FileAccess.READ)
	if file == null:
		data = create_default_data()
		return false
	var raw_text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		data = create_default_data()
		save_atomic()
		return false
	data = _merge_defaults(create_default_data(), parsed as Dictionary)
	return true


func save_atomic(path_override: String = "") -> bool:
	var target_path: String = active_save_path if path_override.is_empty() else path_override
	var tmp_path: String = target_path + ".tmp"
	var serialized: String = JSON.stringify(data, "\t")
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: failed to open temp save file: %s" % tmp_path)
		return false
	file.store_string(serialized)
	file.flush()
	file.close()
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_dst: String = ProjectSettings.globalize_path(target_path)
	var err: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		# Fallback atomic overwrite on Windows when destination exists
		if FileAccess.file_exists(target_path):
			DirAccess.remove_absolute(abs_dst)
		err = DirAccess.rename_absolute(abs_tmp, abs_dst)
	return err == OK


func get_darkness() -> int:
	return int(data.get("darkness", 0))


func add_darkness(amount: int) -> void:
	if amount <= 0:
		return
	data["darkness"] = get_darkness() + amount
	save_atomic()


func get_mirror_rank(upgrade_id: String) -> int:
	var ranks: Dictionary = data.get("mirror_ranks", {})
	return int(ranks.get(upgrade_id, 0))


func get_mirror_cost(upgrade_id: String) -> int:
	if not MIRROR_DEFINITIONS.has(upgrade_id):
		return -1
	var defn: Dictionary = MIRROR_DEFINITIONS[upgrade_id]
	var rank: int = get_mirror_rank(upgrade_id)
	var costs: Array = defn.get("costs", [])
	if rank >= costs.size():
		return -1
	return int(costs[rank])


func can_purchase_mirror(upgrade_id: String) -> bool:
	var cost: int = get_mirror_cost(upgrade_id)
	if cost < 0:
		return false
	return get_darkness() >= cost


func purchase_mirror(upgrade_id: String) -> bool:
	if not can_purchase_mirror(upgrade_id):
		return false
	var cost: int = get_mirror_cost(upgrade_id)
	data["darkness"] = get_darkness() - cost
	var ranks: Dictionary = data.get("mirror_ranks", {})
	ranks[upgrade_id] = int(ranks.get(upgrade_id, 0)) + 1
	data["mirror_ranks"] = ranks
	save_atomic()
	return true


func get_max_hp_bonus() -> int:
	return get_mirror_rank("thick_skin") * 25


func get_dash_charge_count() -> int:
	return 1 + get_mirror_rank("greater_reflex")


func get_death_defiance_count() -> int:
	return get_mirror_rank("death_defiance")


func get_backstab_bonus_mult() -> float:
	return float(get_mirror_rank("shadow_presence")) * 0.25


func get_boiling_blood_bonus_mult() -> float:
	return float(get_mirror_rank("boiling_blood")) * 0.25


func record_run(summary: Dictionary) -> void:
	data["total_runs"] = int(data.get("total_runs", 0)) + 1
	var victory: bool = bool(summary.get("victory", false))
	if victory:
		data["total_escapes"] = int(data.get("total_escapes", 0)) + 1
		var elapsed: float = float(summary.get("duration_sec", 0.0))
		var best: float = float(data.get("best_clear_seconds", -1.0))
		if best < 0.0 or elapsed < best:
			data["best_clear_seconds"] = elapsed
	var earned_darkness: int = int(summary.get("darkness_earned", 0))
	if earned_darkness > 0:
		data["darkness"] = get_darkness() + earned_darkness
	var history: Array = data.get("run_history", [])
	history.push_front(summary)
	while history.size() > 10:
		history.pop_back()
	data["run_history"] = history
	save_atomic()


func _merge_defaults(defaults: Dictionary, loaded: Dictionary) -> Dictionary:
	var result: Dictionary = defaults.duplicate(true)
	for key: Variant in loaded.keys():
		if result.has(key) and typeof(result[key]) == TYPE_DICTIONARY and typeof(loaded[key]) == TYPE_DICTIONARY:
			result[key] = _merge_defaults(result[key] as Dictionary, loaded[key] as Dictionary)
		else:
			result[key] = loaded[key]
	return result
