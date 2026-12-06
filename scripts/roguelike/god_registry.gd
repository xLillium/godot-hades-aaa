class_name GodRegistry
extends RefCounted

const OLYMPIANS: Array[String] = ["zeus", "athena", "ares", "artemis", "poseidon"]
const GODS: Dictionary = {
	"zeus": {"name": "Zeus", "title": "Lord of the Firmament", "color": Color("#ffcf52"),
		"secondary_color": Color("#7799fa"), "status_id": "jolted",
		"flavor": "Count the silence after lightning. That is how long I give them."},
	"athena": {"name": "Athena", "title": "Keeper of the Aegis", "color": Color("#efdc9e"),
		"secondary_color": Color("#7497bb"), "status_id": "exposed",
		"flavor": "Even the finest shield has a side it cannot cover."},
	"ares": {"name": "Ares", "title": "Arbiter of Blood", "color": Color("#ef525d"),
		"secondary_color": Color("#702641"), "status_id": "doom",
		"flavor": "The wound remembers the blade long after you draw it out."},
	"artemis": {"name": "Artemis", "title": "Huntress of the Pale Moon", "color": Color("#94e783"),
		"secondary_color": Color("#bfd6e9"), "status_id": "marked",
		"flavor": "You saw a shadow move. I saw where it would stop."},
	"poseidon": {"name": "Poseidon", "title": "Breaker of Shores", "color": Color("#54dcca"),
		"secondary_color": Color("#367cc4"), "status_id": "rupture",
		"flavor": "Even this river must answer the sea."},
	"duo": {"name": "Concord of Olympus", "title": "A Divided Pantheon, United", "color": Color("#5cf2d6"),
		"secondary_color": Color("#ffcb68"), "status_id": "",
		"flavor": "Two seals burn upon the same vow."},
}


static func get_god(god_id: String) -> Dictionary:
	if not GODS.has(god_id):
		return {}
	var god: Dictionary = GODS[god_id].duplicate()
	god["id"] = god_id
	god["portrait_id"] = "portrait_" + god_id
	god["crest_icon"] = "res://assets/icons/crest_%s.png" % god_id
	return god


static func get_all_god_ids() -> Array[String]:
	return OLYMPIANS.duplicate()


static func get_god_color(god_id: String) -> Color:
	var god: Dictionary = GODS.get(god_id, {})
	return god.get("color", Color.WHITE)
