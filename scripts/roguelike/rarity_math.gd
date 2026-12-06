class_name RarityMath
extends RefCounted

const RARITIES: Array[String] = ["Common", "Rare", "Epic", "Heroic"]
const DUO: String = "Duo"
const MULTIPLIERS: Dictionary = {
	"Common": 1.0, "Rare": 1.28, "Epic": 1.62, "Heroic": 2.0, "Duo": 1.75,
}
const COLORS: Dictionary = {
	"Common": Color("#a89373"), "Rare": Color("#3a8eff"), "Epic": Color("#b44cff"),
	"Heroic": Color("#ff3b5c"), "Duo": Color("#5cf2d6"),
}


static func get_multiplier(rarity: String) -> float:
	return MULTIPLIERS.get(rarity, 1.0)


static func get_color(rarity: String) -> Color:
	return COLORS.get(rarity, COLORS["Common"])


static func get_pom_multiplier(level: int, pom_scale: float = 0.35) -> float:
	var multiplier: float = 1.0
	for k: int in range(2, level + 1):
		multiplier += pom_scale / (1.0 + 0.55 * float(k - 2))
	return multiplier


static func roll_rarity(rng: RandomNumberGenerator, min_rarity: String = "Common", is_midboss: bool = false) -> String:
	# Mid-boss chambers guarantee Rare and improve the odds of Epic and Heroic.
	var roll: int = rng.randi_range(0, 99)
	var tier: int = 0
	if is_midboss:
		tier = 3 if roll < 7 else (2 if roll < 40 else 1)
	elif roll < 2:
		tier = 3
	elif roll < 12:
		tier = 2
	elif roll < 42:
		tier = 1
	return RARITIES[maxi(tier, RARITIES.find(min_rarity))]
