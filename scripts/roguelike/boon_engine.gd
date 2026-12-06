class_name BoonEngine
extends RefCounted


static func check_duo_eligible(duo_boon: BoonData, active_boons: Array) -> bool:
	if duo_boon == null or not duo_boon.is_duo:
		return false
	var has_first: bool = false
	var has_second: bool = false
	for entry: Dictionary in active_boons:
		var boon: BoonData = entry.get("boon") as BoonData
		if boon == null:
			continue
		if boon.boon_id == duo_boon.boon_id:
			return false
		has_first = has_first or boon.god_id == duo_boon.duo_god_a
		has_second = has_second or boon.god_id == duo_boon.duo_god_b
	return has_first and has_second


static func roll_boon_choices(god_id: String, catalog: Array, active_boons: Array, rng: RandomNumberGenerator, count: int = 3, is_midboss: bool = false) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	var equipped_by_slot: Dictionary = {}
	var owned_ids: Dictionary = {}
	for entry: Dictionary in active_boons:
		var equipped: BoonData = entry.get("boon") as BoonData
		if equipped == null:
			continue
		owned_ids[equipped.boon_id] = true
		if equipped.slot != "passive" and not equipped.is_duo:
			equipped_by_slot[equipped.slot] = entry

	var normal: Array[BoonData] = []
	var duos: Array[BoonData] = []
	for boon: BoonData in catalog:
		if boon == null or owned_ids.has(boon.boon_id):
			continue
		if boon.is_duo:
			if god_id in [boon.duo_god_a, boon.duo_god_b] and check_duo_eligible(boon, active_boons):
				duos.append(boon)
		elif boon.god_id == god_id:
			normal.append(boon)
		owned_ids[boon.boon_id] = true

	# Directory enumeration can differ between machines. Canonicalize before drawing.
	normal.sort_custom(_by_id)
	duos.sort_custom(_by_id)
	for i: int in range(count):
		var pool: Array[BoonData] = normal
		if not duos.is_empty() and (i == 0 or normal.is_empty()):
			pool = duos
		if pool.is_empty():
			break
		var boon: BoonData = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		var rarity: String = RarityMath.DUO if boon.is_duo else RarityMath.roll_rarity(rng, "Common", is_midboss)
		choices.append({"boon": boon, "rarity": rarity, "replaces": equipped_by_slot.get(boon.slot, {})})
	return choices


static func _by_id(first: BoonData, second: BoonData) -> bool:
	return first.boon_id < second.boon_id


static func get_effective_boon_bonus(boon: BoonData, rarity: String, level: int) -> Dictionary:
	var scale: float = RarityMath.get_multiplier(rarity) * RarityMath.get_pom_multiplier(level, boon.pom_scaling_factor)
	return {
		"damage_pct": boon.base_damage_bonus_pct * scale,
		"flat_value": boon.base_flat_effect_value * scale,
		"crit_chance": clampf(boon.base_crit_chance * scale, 0.0, 1.0),
		"knockback_mult": 1.0 + (boon.base_knockback_mult - 1.0) * scale,
	}


static func get_active_duo_tags(active_boons: Array) -> Array[String]:
	var tags: Array[String] = []
	for entry: Dictionary in active_boons:
		var boon: BoonData = entry.get("boon") as BoonData
		if boon != null and boon.is_duo and not tags.has(boon.duo_mechanic_tag):
			tags.append(boon.duo_mechanic_tag)
	return tags
