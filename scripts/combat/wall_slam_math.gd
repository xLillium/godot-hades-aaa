class_name WallSlamMath
extends RefCounted


static func compute_wall_slam(impact_speed: float, min_speed: float, base_damage: int, active_boons: Array) -> Dictionary:
	var result: Dictionary = {
		"triggered": false, "damage": 0, "stun_sec": 0.0,
		"triggers_tempest_surge": false, "tempest_damage": 0,
	}
	if impact_speed <= 0.0 or impact_speed < min_speed:
		return result

	var tide: float = 1.0
	var passive_bonus: float = 0.0
	var surge: float = 0.0
	for entry: Dictionary in active_boons:
		var boon: BoonData = entry.get("boon") as BoonData
		if boon == null or (boon.god_id != "poseidon" and boon.duo_mechanic_tag != "tempest_surge"):
			continue
		var bonus: Dictionary = BoonEngine.get_effective_boon_bonus(boon, entry.get("rarity", "Common"), entry.get("level", 1))
		if boon.duo_mechanic_tag == "tempest_surge":
			surge = bonus.flat_value
		elif boon.slot == "passive":
			passive_bonus += float(bonus.knockback_mult) - 1.0
		else:
			tide = maxf(tide, bonus.knockback_mult)
	var speed_ratio: float = clampf(impact_speed / maxf(min_speed, 1.0), 1.0, 3.0)
	result.triggered = true
	result.damage = maxi(0, roundi(float(base_damage) * sqrt(speed_ratio) * (tide + passive_bonus)))
	result.stun_sec = 0.15 + 0.10 * speed_ratio
	result.triggers_tempest_surge = surge > 0.0
	result.tempest_damage = roundi(surge)
	return result
