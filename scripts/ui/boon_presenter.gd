class_name BoonPresenter
extends RefCounted

## UI-side read-only presentation of Boon resources (names, icons, stat comparison lines).
## Reads BoonData fields through Resource.get() so any compatible resource works.


static func normalize_offer(entry: Variant) -> Dictionary:
	## Accepts BoonData, {"boon": BoonData, "rarity": String, "level": int}, or {"boon_data": ...}.
	var out: Dictionary = {"boon": null, "rarity": "Common", "level": 1}
	if entry is Resource:
		out["boon"] = entry as Resource
		var r: Resource = entry as Resource
		if bool(r.get("is_duo")):
			out["rarity"] = "Duo"
	elif entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		var b: Variant = d.get("boon", d.get("boon_data", null))
		if b is Resource:
			out["boon"] = b as Resource
		out["rarity"] = String(d.get("rarity", "Common"))
		out["level"] = int(d.get("level", 1))
		if out["boon"] != null and bool((out["boon"] as Resource).get("is_duo")) and not d.has("rarity"):
			out["rarity"] = "Duo"
	return out


static func str_field(boon: Resource, field: String, fallback: String = "") -> String:
	if boon == null:
		return fallback
	var v: Variant = boon.get(field)
	if v == null:
		return fallback
	var s: String = String(v)
	return s if not s.is_empty() else fallback


static func float_field(boon: Resource, field: String, fallback: float = 0.0) -> float:
	if boon == null:
		return fallback
	var v: Variant = boon.get(field)
	if v == null:
		return fallback
	return float(v)


static func display_name(boon: Resource) -> String:
	return str_field(boon, "display_name", str_field(boon, "boon_id", "Unknown Blessing").capitalize())


static func is_duo(boon: Resource) -> bool:
	if boon == null:
		return false
	return bool(boon.get("is_duo")) or god_id(boon) == "duo" or slot(boon) == "duo"


static func god_id(boon: Resource) -> String:
	return str_field(boon, "god_id", "zeus").to_lower()


static func slot(boon: Resource) -> String:
	return str_field(boon, "slot", "passive").to_lower()


static func accent(boon: Resource) -> Color:
	var gid: String = god_id(boon)
	if gid == "duo" or UnderworldTheme.GOD_COLORS.has(gid):
		return UnderworldTheme.god_color(gid)
	if boon != null:
		var v: Variant = boon.get("accent_color")
		if v is Color:
			return v as Color
	return UnderworldTheme.GOLD


static func icon_texture(boon: Resource) -> Texture2D:
	if boon == null:
		return null
	var path: String = str_field(boon, "icon_path")
	if not path.is_empty():
		var tex: Texture2D = AssetRegistry.get_texture(path)
		if tex != null:
			return tex
	var id: String = str_field(boon, "boon_id")
	if not id.is_empty():
		var t2: Texture2D = AssetRegistry.get_texture("icons/%s.png" % id)
		if t2 != null:
			return t2
	return null


## Passive crest keyword groups, checked in order on id + name first, then on the description.
const PASSIVE_ICON_KEYWORDS: Array[Array] = [
	["passive_owl", ["owl", "crit", "sight", "mark"]],
	["passive_scales", ["counsel", "wisdom", "armor", "ward", "speed"]],
	["passive", ["force", "damage", "strike", "blade"]],
]


static func passive_icon_id(boon: Resource) -> String:
	## Deterministic passive crest (one of UnderworldTheme.PASSIVE_ICON_IDS) from the boon's
	## keywords, with a stable hash fallback across the three crests.
	var id: String = str_field(boon, "boon_id")
	var head: String = (id + " " + str_field(boon, "display_name")).to_lower()
	var desc: String = str_field(boon, "description").to_lower()
	for text: String in [head, desc]:
		for group: Array in PASSIVE_ICON_KEYWORDS:
			for kw: Variant in group[1] as Array:
				if text.contains(String(kw)):
					return String(group[0])
	var ids: Array[String] = UnderworldTheme.PASSIVE_ICON_IDS
	return ids[absi(hash(id if not id.is_empty() else head)) % ids.size()]


static func assign_passive_icons(offers: Array[Dictionary]) -> void:
	## Writes "passive_icon" into every passive offer so no two visible cards share a crest:
	## each keeps its preferred crest when free, else takes the next unused one.
	var used: Dictionary = {}
	var ids: Array[String] = UnderworldTheme.PASSIVE_ICON_IDS
	for o: Dictionary in offers:
		var b: Resource = o.get("boon") as Resource
		if b == null or is_duo(b) or slot(b) != "passive":
			continue
		var pick: String = passive_icon_id(b)
		if used.has(pick):
			var start: int = maxi(ids.find(pick), 0)
			for k: int in range(1, ids.size()):
				var cand: String = ids[(start + k) % ids.size()]
				if not used.has(cand):
					pick = cand
					break
		used[pick] = true
		o["passive_icon"] = pick


static func level_scale(boon: Resource, level: int) -> float:
	return 1.0 + float_field(boon, "pom_scaling_factor", 0.35) * float(maxi(level, 1) - 1)


static func stat_values(boon: Resource, rarity: String, level: int) -> Array[Dictionary]:
	## Returns [{label, value(float), text}] describing the scaled effect of a boon.
	var out: Array[Dictionary] = []
	if boon == null:
		return out
	var mult: float = UnderworldTheme.rarity_mult(rarity) * level_scale(boon, level)
	var dmg: float = float_field(boon, "base_damage_bonus_pct")
	if absf(dmg) > 0.0001:
		var v: float = dmg * mult * 100.0
		out.append({"label": _damage_label(boon), "value": v, "text": "+%d%%" % roundi(v)})
	var flat: float = float_field(boon, "base_flat_effect_value")
	if absf(flat) > 0.0001:
		var v2: float = flat * mult
		out.append({"label": _flat_label(boon), "value": v2, "text": "%d" % roundi(v2)})
	var crit: float = float_field(boon, "base_crit_chance")
	if absf(crit) > 0.0001:
		var v3: float = crit * UnderworldTheme.rarity_mult(rarity) * level_scale(boon, level) * 100.0
		out.append({"label": "Critical Chance", "value": v3, "text": "+%d%%" % roundi(v3)})
	var kb: float = float_field(boon, "base_knockback_mult", 1.0)
	if absf(kb - 1.0) > 0.01:
		out.append({"label": "Knockback", "value": kb, "text": "x%.1f" % kb})
	if bool(boon.get("grants_deflect")):
		# Boolean grant: rendered as one crisp "Deflect: Enabled" line (no from/arrow columns).
		out.append({"label": "Deflect", "value": 1.0, "text": "Enabled", "toggle": true})
	return out


static func _damage_label(boon: Resource) -> String:
	match slot(boon):
		"attack":
			return "Attack Damage"
		"special":
			return "Special Damage"
		"cast":
			return "Cast Damage"
		"dash":
			return "Dash Damage"
		"call":
			return "Call Power"
	return "Damage Bonus"


static func _flat_label(boon: Resource) -> String:
	var status: String = str_field(boon, "status_effect_id")
	match status:
		"jolted":
			return "Jolt Damage"
		"doom":
			return "Doom Damage"
		"exposed":
			return "Exposed Bonus"
		"marked":
			return "Mark Damage"
		"rupture":
			return "Rupture Damage"
	match slot(boon):
		"call":
			return "Wrath Damage"
		"cast":
			return "Blast Damage"
	return "Effect Damage"


static func comparison_lines(current_boon: Resource, current_rarity: String, current_level: int, new_boon: Resource, new_rarity: String, new_level: int) -> Array[Dictionary]:
	## [{label, from, to, improved}] — when the stat did not exist before, `from` is the clean
	## zero baseline in the same unit as `to` ("0%", "0", "x1.0"), never an em-dash placeholder.
	var lines: Array[Dictionary] = []
	var new_stats: Array[Dictionary] = stat_values(new_boon, new_rarity, new_level)
	var cur_stats: Array[Dictionary] = []
	if current_boon != null:
		cur_stats = stat_values(current_boon, current_rarity, current_level)
	for ns: Dictionary in new_stats:
		var label: String = String(ns.get("label", ""))
		var to_text: String = String(ns.get("text", ""))
		var from_text: String = zero_baseline(to_text)
		var from_val: float = 0.0
		for cs: Dictionary in cur_stats:
			if String(cs.get("label", "")) == label:
				from_text = String(cs.get("text", from_text))
				from_val = float(cs.get("value", 0.0))
		var to_val: float = float(ns.get("value", 0.0))
		lines.append({
			"toggle": bool(ns.get("toggle", false)),
			"label": label,
			"from": from_text,
			"to": to_text,
			"to_value": to_val,
			"from_value": from_val,
			"improved": to_val >= from_val
		})
	return lines


static func zero_baseline(to_text: String) -> String:
	## Formats "no prior value" in the unit of the new value: "+30%" -> "0%", "x1.5" -> "x1.0",
	## "12" / "+12" -> "0".
	var t: String = to_text.strip_edges()
	if t.begins_with("x"):
		return "x1.0"
	if t.ends_with("%"):
		return "0%"
	return "0"


static func stat_tone(line: Dictionary) -> String:
	## "gain"     — new value is a positive buff at least as strong as what you carry (emerald).
	## "lower"    — still a positive buff, but weaker than the current slot boon (gold + chevron).
	## "decrease" — the stat itself is a penalty / negative change (coral). Only case shown red.
	if bool(line.get("toggle", false)):
		return "gain"
	var to_text: String = String(line.get("to", "")).strip_edges()
	var to_val: float = float(line.get("to_value", 1.0))
	if to_text.begins_with("-") or to_text.begins_with("−") or to_val < 0.0:
		return "decrease"
	if to_text.begins_with("x") and to_val < 1.0:
		return "decrease"
	if bool(line.get("improved", true)):
		return "gain"
	return "lower"


static func status_tag(boon: Resource) -> String:
	var status: String = str_field(boon, "status_effect_id")
	if status.is_empty():
		return ""
	return status.capitalize()
