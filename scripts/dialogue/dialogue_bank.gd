class_name DialogueBank
extends RefCounted

## Snappy Olympian / boss / ferryman banter for STYXBORN.
## Each speaker: name, subtitle, portrait id, accent colour + banter grouped by context.
## Lines are short on purpose — 1-2 beats, never slowing a run down.
##
## Usage:
##   DialogueBank.request("zeus", "boon_offer")            # emits EventBus.dialogue_requested
##   var lines: Array[String] = DialogueBank.pick_lines("nyxara", "boss_intro")
##   var bark: String = DialogueBank.pick_bark("charon", "shop_purchase")

const CONTEXTS: Array[String] = [
	"boon_offer", "boon_offer_repeat", "duo_offer", "boss_intro", "boss_phase2", "boss_defeat",
	"player_death", "victory", "shop_greet", "shop_purchase", "shop_leave", "hub", "low_hp", "run_start"
]

const SPEAKERS: Dictionary = {
	"kaelen": {
		"name": "Kaelen",
		"subtitle": "The Styxborn",
		"portrait_id": "kaelen",
		"accent": Color(0.98, 0.38, 0.20, 1.0)
	},
	"zeus": {
		"name": "Zeus",
		"subtitle": "King of Olympus",
		"portrait_id": "zeus",
		"accent": Color(1.0, 0.88, 0.28, 1.0)
	},
	"athena": {
		"name": "Athena",
		"subtitle": "Goddess of Wisdom",
		"portrait_id": "athena",
		"accent": Color(0.62, 0.80, 1.0, 1.0)
	},
	"ares": {
		"name": "Ares",
		"subtitle": "God of War",
		"portrait_id": "ares",
		"accent": Color(0.96, 0.20, 0.18, 1.0)
	},
	"artemis": {
		"name": "Artemis",
		"subtitle": "Goddess of the Hunt",
		"portrait_id": "artemis",
		"accent": Color(0.42, 0.96, 0.46, 1.0)
	},
	"poseidon": {
		"name": "Poseidon",
		"subtitle": "God of the Seas",
		"portrait_id": "poseidon",
		"accent": Color(0.18, 0.82, 0.96, 1.0)
	},
	"charon": {
		"name": "Charon",
		"subtitle": "Stygian Boatman",
		"portrait_id": "charon",
		"accent": Color(0.62, 0.42, 1.0, 1.0)
	},
	"nyxara": {
		"name": "Nyxara",
		"subtitle": "The Obsidian Fury",
		"portrait_id": "nyxara",
		"accent": Color(0.90, 0.30, 0.86, 1.0)
	}
}

const BANTER: Dictionary = {
	"kaelen": {
		"run_start": [
			["Same river. Same walls. Different ending, this time."],
			["Tartarus again. Let's see who blinks first."],
			["Every step down is a step closer to the surface. Somehow."]
		],
		"boon_offer": [
			["Olympus is watching. Fine. Let them watch me climb."]
		],
		"low_hp": [
			["Not... yet."],
			["I've bled worse into this river."]
		],
		"player_death": [
			["The Styx always gives me back. Rude of it, really."],
			["Down again. Counted the steps this time, at least."]
		],
		"victory": [
			["The Fury falls. The stair keeps going. So do I."]
		],
		"hub": [
			["The mirror hums whenever I walk past. It wants Darkness. So do I."],
			["Home. Cold, loud, and full of people telling me not to leave."]
		],
		"shop_greet": [
			["Charon. Still accepting coin over conversation, I see."]
		],
		"boss_intro": [
			["Nyxara. You could just let me pass, you know."]
		]
	},
	"zeus": {
		"boon_offer": [
			["Nephew! Down in the gloom again? Have a little lightning — brightens any room."],
			["The storm answers to me, and today, to you as well. Strike true!"],
			["Thunder travels far, boy. Let them hear you coming."]
		],
		"boon_offer_repeat": [
			["Back so soon? I do admire persistence. Take another bolt."],
			["Ha! You and I make quite the racket together."]
		],
		"duo_offer": [
			["My kin and I have reached an accord. Rare enough — don't waste it!"]
		],
		"player_death": [
			["Hmph. Even lightning has to strike twice sometimes."]
		],
		"victory": [
			["Ha-HA! Did all of Olympus feel that? I certainly did!"]
		]
	},
	"athena": {
		"boon_offer": [
			["Guard yourself, cousin. The cleverest blow is the one that never lands on you."],
			["Wisdom is knowing when to strike — and when to turn their strike aside."],
			["Fight with your head as much as your blade. I will lend you my aegis."]
		],
		"boon_offer_repeat": [
			["You keep calling, I keep answering. A sound strategy."]
		],
		"duo_offer": [
			["Two gods, one plan. Follow it precisely."]
		],
		"player_death": [
			["Learn from it. That is the only defeat that truly matters."]
		],
		"victory": [
			["A well-reasoned victory. I would expect nothing less."]
		]
	},
	"ares": {
		"boon_offer": [
			["Blood, little cousin. Spill it lavishly and I will reward you."],
			["Doom is patient. It waits on your enemies — then it does not."],
			["Every chamber a battlefield. How delightful for us both."]
		],
		"boon_offer_repeat": [
			["Still swinging? Good. Never stop."]
		],
		"duo_offer": [
			["Even I can share a battlefield. Briefly."]
		],
		"player_death": [
			["Ah, a glorious end. Do it again."]
		],
		"victory": [
			["The Fury's blood stains your blade. Wear it proudly."]
		]
	},
	"artemis": {
		"boon_offer": [
			["Shh — I've been tracking you for three chambers. Here, aim for the weak spots."],
			["A clean shot is a kind shot. Make every arrow count."],
			["The hunt is on, cousin. Mark them, then finish them."]
		],
		"boon_offer_repeat": [
			["Found you again! You're terrible at hiding, you know."]
		],
		"duo_offer": [
			["We'll hunt together on this one. Keep up!"]
		],
		"player_death": [
			["Missed one, huh? Happens to the best of us. Rarely to me."]
		],
		"victory": [
			["Bullseye! Couldn't have tracked it better myself."]
		]
	},
	"poseidon": {
		"boon_offer": [
			["Ho there, nephew! Let's wash these brutes right into the walls!"],
			["The tide doesn't ask permission. Neither should you!"],
			["Crash into them like a wave against the rocks — SPLASH!"]
		],
		"boon_offer_repeat": [
			["Back for more surf? I like your style, kiddo!"]
		],
		"duo_offer": [
			["Making waves with family — that's what it's all about!"]
		],
		"player_death": [
			["Washed out, eh? Every tide comes back in!"]
		],
		"victory": [
			["Now THAT was a wipeout! For them, I mean!"]
		]
	},
	"charon": {
		"shop_greet": [
			["Hrrrrmmmm..."],
			["Hhhaaahhh... (He gestures at the wares.)"],
			["Mmmmrrrrhhh."]
		],
		"shop_purchase": [
			["Hehhhhhhh."],
			["Hrrm-hrrrm."],
			["Mmmhhhhhh..."]
		],
		"shop_leave": [
			["Hhhhhrrrrmmm."],
			["(The boatman nods, slowly.)"]
		]
	},
	"nyxara": {
		"boss_intro": [
			["Kaelen. The obsidian remembers every time you fell here. So do I."],
			["You smell of the Styx and of foolish hope. Turn back, prince."],
			["Another escape? Then let me carve the lesson deeper."]
		],
		"boss_phase2": [
			["Enough restraint. Let the obsidian sing!"],
			["You want the Fury? Then you shall have ALL of it!"],
			["Bleed for me a little longer, prince."]
		],
		"boss_defeat": [
			["Go, then... the stair will break you where I could not."],
			["This is not mercy. It is only... a delay."]
		],
		"player_death": [
			["Back to the river with you. I'll be waiting."]
		],
		"low_hp": [
			["Kneel, prince. It is so much easier."]
		]
	}
}


static func has_speaker(speaker_id: String) -> bool:
	return SPEAKERS.has(speaker_id.to_lower())


static func get_speaker(speaker_id: String) -> Dictionary:
	var key: String = speaker_id.to_lower()
	if SPEAKERS.has(key):
		return (SPEAKERS[key] as Dictionary).duplicate()
	return {
		"name": speaker_id.capitalize(),
		"subtitle": "",
		"portrait_id": key,
		"accent": Color(0.85, 0.68, 0.30, 1.0)
	}


static func get_speaker_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in SPEAKERS.keys():
		out.append(String(k))
	return out


static func get_contexts(speaker_id: String) -> Array[String]:
	var out: Array[String] = []
	var key: String = speaker_id.to_lower()
	if BANTER.has(key):
		for k: Variant in (BANTER[key] as Dictionary).keys():
			out.append(String(k))
	return out


static func _variants(speaker_id: String, context: String) -> Array:
	var key: String = speaker_id.to_lower()
	if not BANTER.has(key):
		return []
	var by_ctx: Dictionary = BANTER[key] as Dictionary
	if by_ctx.has(context):
		return by_ctx[context] as Array
	# Graceful fallbacks so callers never get silence.
	if context == "boon_offer_repeat" and by_ctx.has("boon_offer"):
		return by_ctx["boon_offer"] as Array
	if context == "duo_offer" and by_ctx.has("boon_offer"):
		return by_ctx["boon_offer"] as Array
	return []


static func pick_lines(speaker_id: String, context: String, rng: RandomNumberGenerator = null, prefer_unseen: bool = true) -> Array[String]:
	## Picks one banter variant (array of short lines). Prefers variants not yet seen
	## (tracked in SaveManager.data["seen_dialogues"]) and records the pick.
	var out: Array[String] = []
	var variants: Array = _variants(speaker_id, context)
	if variants.is_empty():
		return out
	var seen: Array = []
	if SaveManager.data.has("seen_dialogues") and SaveManager.data["seen_dialogues"] is Array:
		seen = SaveManager.data["seen_dialogues"] as Array
	var candidates: Array[int] = []
	for i: int in range(variants.size()):
		var key: String = _seen_key(speaker_id, context, i)
		if not prefer_unseen or not seen.has(key):
			candidates.append(i)
	if candidates.is_empty():
		for i2: int in range(variants.size()):
			candidates.append(i2)
	var pick_idx: int = 0
	if rng != null:
		pick_idx = candidates[rng.randi_range(0, candidates.size() - 1)]
	else:
		pick_idx = candidates[randi() % candidates.size()]
	var key_pick: String = _seen_key(speaker_id, context, pick_idx)
	if not seen.has(key_pick):
		seen.append(key_pick)
		while seen.size() > 400:
			seen.pop_front()
		SaveManager.data["seen_dialogues"] = seen
	for line: Variant in (variants[pick_idx] as Array):
		out.append(String(line))
	return out


static func pick_bark(speaker_id: String, context: String, rng: RandomNumberGenerator = null) -> String:
	var lines: Array[String] = pick_lines(speaker_id, context, rng, false)
	if lines.is_empty():
		return ""
	return lines[0]


static func request(speaker_id: String, context: String, rng: RandomNumberGenerator = null) -> bool:
	## Emits EventBus.dialogue_requested with a picked variant. Returns false if no banter exists.
	var lines: Array[String] = pick_lines(speaker_id, context, rng)
	if lines.is_empty():
		return false
	var sp: Dictionary = get_speaker(speaker_id)
	EventBus.dialogue_requested.emit(
		speaker_id.to_lower(), String(sp.get("name", "")), String(sp.get("subtitle", "")),
		String(sp.get("portrait_id", speaker_id)), sp.get("accent", Color(0.85, 0.68, 0.30, 1.0)) as Color, lines
	)
	return true


static func _seen_key(speaker_id: String, context: String, idx: int) -> String:
	return "%s:%s:%d" % [speaker_id.to_lower(), context, idx]
