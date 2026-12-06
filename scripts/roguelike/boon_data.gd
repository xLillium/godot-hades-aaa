class_name BoonData
extends Resource

## Data-driven Boon Resource (.tres) defining an Olympian blessing or Duo synergy.

@export var boon_id: String = ""
@export var display_name: String = ""
@export var god_id: String = "" # zeus | athena | ares | artemis | poseidon | duo
@export var slot: String = "passive" # attack | special | dash | cast | call | passive | duo
@export_multiline var description: String = ""
@export var icon_path: String = ""
@export var accent_color: Color = Color(1.0, 0.85, 0.35, 1.0)

@export var base_damage_bonus_pct: float = 0.0 # e.g. 0.40 = +40%
@export var base_flat_effect_value: float = 0.0 # e.g. chain lightning dmg, doom dmg, nova dmg
@export var base_crit_chance: float = 0.0
@export var base_knockback_mult: float = 1.0
@export var grants_deflect: bool = false
@export var status_effect_id: String = "" # jolted | exposed | doom | marked | rupture
@export var pom_scaling_factor: float = 0.35

## For Duo Boons: required god_ids and optional required slot tags.
@export var is_duo: bool = false
@export var duo_god_a: String = ""
@export var duo_god_b: String = ""
@export var duo_mechanic_tag: String = "" # merciful_end | tempest_surge | deadly_reversal | hunting_blades
