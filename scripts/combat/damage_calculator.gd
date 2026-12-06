class_name DamageCalculator
extends RefCounted

const BACKSTAB_BONUS: float = 0.50
const EXPOSED_BONUS: float = 0.50
const MARKED_CRIT_CHANCE: float = 0.30
const CRIT_MULTIPLIER: float = 3.0
const PROC_TYPES: Dictionary = {
	"zeus": "chain_lightning", "ares": "doom", "artemis": "seeking_arrow",
	"poseidon": "rupture", "athena": "deflect",
}


## final_damage is the direct hit. bonus_proc_damage is the separate effect's
## magnitude: store it as potency for Doom, Jolted and Rupture, or dispatch it
## to the projectile/chain indicated by proc_type. Merciful End consumes the
## actor's already stored Doom potency via StatusSystem.detonate_doom().
static func compute_hit(params: Dictionary) -> Dictionary:
	var slot: String = params.get("slot", "attack")
	var active: Array = params.get("active_boons", [])
	var statuses: Dictionary = params.get("target_statuses", {})
	var backstab: bool = params.get("is_backstab", false)
	var crit_chance: float = MARKED_CRIT_CHANCE if statuses.get("marked", false) else 0.0
	var damage_pct: float = 0.0
	var knockback: float = 1.0
	var proc_power: float = 0.0
	var deflect: bool = false
	var status_id: String = ""
	var proc_type: String = ""
	var tint: Color = Color.WHITE
	var duos: Dictionary = {}
	var core_god: String = ""
	var passive_proc: Dictionary = {}
	for entry: Dictionary in active:
		var boon: BoonData = entry.get("boon") as BoonData
		if boon == null or boon.slot not in [slot, "passive", "duo"]:
			continue
		var bonus: Dictionary = BoonEngine.get_effective_boon_bonus(boon, entry.get("rarity", "Common"), entry.get("level", 1))
		if boon.is_duo:
			duos[boon.duo_mechanic_tag] = bonus
			continue
		damage_pct += float(bonus.damage_pct)
		crit_chance += float(bonus.crit_chance)
		knockback += float(bonus.knockback_mult) - 1.0
		if boon.slot == "passive":
			passive_proc[boon.god_id] = float(passive_proc.get(boon.god_id, 0.0)) + float(bonus.flat_value)
		else:
			core_god = boon.god_id
			proc_power = bonus.flat_value
			status_id = boon.status_effect_id
			proc_type = PROC_TYPES.get(core_god, "")
			deflect = boon.grants_deflect
			tint = boon.accent_color
	proc_power += float(passive_proc.get(core_god, 0.0))

	var merciful_end: bool = duos.has("merciful_end") and deflect and statuses.get("doom", false)
	if merciful_end:
		proc_type = "merciful_end"
		tint = GodRegistry.get_god_color("ares")
	if duos.has("hunting_blades") and slot == "cast":
		proc_type = "hunting_blades"
		proc_power += float(duos["hunting_blades"].flat_value)
		tint = GodRegistry.get_god_color("artemis").lerp(GodRegistry.get_god_color("ares"), 0.45)
	if duos.has("deadly_reversal") and bool(params.get("deadly_reversal_active", false)):
		crit_chance += float(duos["deadly_reversal"].crit_chance)
		tint = GodRegistry.get_god_color("artemis").lerp(GodRegistry.get_god_color("athena"), 0.5)

	var damage: float = maxf(0.0, params.get("base_damage", 0)) * (1.0 + damage_pct)
	if backstab:
		var rear_bonus: float = BACKSTAB_BONUS + float(params.get("mirror_backstab_mult", 0.0))
		if statuses.get("exposed", false):
			rear_bonus += EXPOSED_BONUS
		damage *= 1.0 + rear_bonus
	if slot in ["attack", "special"] and bool(params.get("is_lodged_bloodstone", false)):
		damage *= 1.0 + float(params.get("mirror_boiling_blood_mult", 0.0))

	crit_chance = clampf(crit_chance, 0.0, 1.0)
	var roll: float = params.get("forced_crit_roll", -1.0)
	if roll < 0.0:
		# Stateless fallback. Live callers can supply one roll from their run RNG per hit.
		var sample: int = hash([slot, params.get("base_damage", 0), params.get("combo_step", 0)])
		roll = float(sample) / 4294967296.0
	var crit: bool = crit_chance > 0.0 and (roll < crit_chance or crit_chance >= 1.0)
	if crit:
		damage *= CRIT_MULTIPLIER
	return {
		"final_damage": maxi(0, roundi(damage)), "is_crit": crit, "is_backstab": backstab,
		"crit_chance": crit_chance, "knockback_mult": knockback, "grants_deflect": deflect,
		"applied_status": status_id, "bonus_proc_damage": maxi(0, roundi(proc_power)),
		"proc_type": proc_type, "trigger_merciful_end": merciful_end, "tint": tint,
	}
