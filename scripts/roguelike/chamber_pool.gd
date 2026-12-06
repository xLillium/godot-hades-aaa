class_name ChamberPool
extends RefCounted

const CHAMBER_IDS: Array[String] = [
	"chamber_01_vestibule", "chamber_02_emerald_chasm", "chamber_03_pillar_colonnade",
	"chamber_04_twin_bridges", "chamber_05_crucible_pit", "chamber_06_midboss_sanctum",
	"chamber_07_charon_crossing", "chamber_08_labyrinth_traps", "chamber_09_fury_sanctum",
]
const REWARDS: Dictionary = {
	"pom": ["Pom of Power", Color("#e56c83")],
	"centaur_heart": ["Centaur Heart", Color("#e99497")],
	"obols": ["Charon's Obols", Color("#e1b34f")],
	"darkness": ["Darkness", Color("#af87ef")],
	"midboss": ["Mid-Boss Sanctum", Color("#f08459")],
	"charon_shop": ["Charon's Shop", Color("#d0a453")],
	"boss": ["Boss Gate · Nyxara's Sanctum", Color("#ed5977")],
}


static func roll_exit_doors(next_chamber_index: int, rng: RandomNumberGenerator, recent_gods: Array[String] = []) -> Array[Dictionary]:
	var doors: Array[Dictionary] = []
	if next_chamber_index < 0 or next_chamber_index >= CHAMBER_IDS.size():
		return doors
	var chamber: String = CHAMBER_IDS[next_chamber_index]
	var gods: Array[String] = GodRegistry.get_all_god_ids()
	var fresh_gods: Array[String] = []
	for god_id: String in gods:
		if not recent_gods.has(god_id):
			fresh_gods.append(god_id)
	if not fresh_gods.is_empty():
		gods = fresh_gods
	var god: String = gods[rng.randi_range(0, gods.size() - 1)]
	var boon: String = "boon_" + god

	# Both entrances lead into the same mandatory encounter. Their offerings differ.
	if next_chamber_index == 5 or next_chamber_index == 8:
		var gate: String = "midboss" if next_chamber_index == 5 else "boss"
		doors.append(_door(gate, chamber))
		var offering: Dictionary = _door(boon if gate == "midboss" else "pom", chamber)
		offering.label = "%s · %s" % [doors[0].label, offering.label]
		doors.append(offering)
	elif next_chamber_index == 6:
		doors.append(_door("charon_shop", chamber))
		doors.append(_door(boon if rng.randi_range(0, 1) == 0 else "pom", chamber))
	else:
		var rewards: Array[String] = ["pom", "centaur_heart", "obols", "darkness"]
		for eligible_god: String in gods:
			rewards.append("boon_" + eligible_god)
		for i: int in range(rng.randi_range(2, 3)):
			var reward: String = rewards.pop_at(rng.randi_range(0, rewards.size() - 1))
			doors.append(_door(reward, chamber))
	return doors


static func _door(reward: String, chamber: String) -> Dictionary:
	var god_id: String = reward.trim_prefix("boon_") if reward.begins_with("boon_") else ""
	if not god_id.is_empty():
		var god: Dictionary = GodRegistry.get_god(god_id)
		return {
			"reward_type": reward, "god_id": god_id, "label": "Blessing of " + String(god.name),
			"icon_id": "crest_" + god_id, "accent_color": god.color, "next_chamber_id": chamber,
		}
	var info: Array = REWARDS[reward]
	return {
		"reward_type": reward, "god_id": "", "label": info[0],
		"icon_id": reward, "accent_color": info[1], "next_chamber_id": chamber,
	}
