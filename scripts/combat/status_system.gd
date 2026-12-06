class_name StatusSystem
extends RefCounted

const DURATIONS: Dictionary = {
	"doom": 1.1, "jolted": 6.0, "exposed": 5.0, "marked": 4.0, "rupture": 3.5,
}
const RUPTURE_DISTANCE: float = 80.0

var _active: Dictionary[String, Dictionary] = {}


## A nonpositive duration selects the standard lifetime. Reapplication keeps the
## strongest potency. Doom keeps its original fuse, and Rupture keeps partial travel.
func apply_status(status_id: String, duration: float, potency: float) -> void:
	if not DURATIONS.has(status_id):
		return
	var lifetime: float = duration if duration > 0.0 else float(DURATIONS[status_id])
	var state: Dictionary = _active.get(status_id, {})
	if status_id == "doom":
		lifetime = state.get("remaining", DURATIONS["doom"])
	_active[status_id] = {
		"remaining": lifetime, "potency": maxf(float(state.get("potency", 0.0)), potency),
		"distance": float(state.get("distance", 0.0)),
	}


func has_status(status_id: String) -> bool:
	return _active.has(status_id)


func tick(delta: float, distance_moved: float = 0.0) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var elapsed: float = maxf(0.0, delta)
	for status_id: String in _active.keys():
		var state: Dictionary = _active[status_id]
		var remaining: float = state.remaining
		if status_id == "rupture":
			# Only count the part of the movement that took place before expiry.
			var fraction: float = minf(1.0, remaining / elapsed) if elapsed > 0.0 else 1.0
			var distance: float = float(state.distance) + maxf(0.0, distance_moved) * fraction
			var ticks: int = floori(distance / RUPTURE_DISTANCE)
			for i: int in range(ticks):
				events.append({"status_id": status_id, "damage": roundi(state.potency)})
			state.distance = fmod(distance, RUPTURE_DISTANCE)
		state.remaining = remaining - elapsed
		if float(state.remaining) <= 0.0 or is_zero_approx(state.remaining):
			if status_id == "doom":
				events.append({"status_id": status_id, "damage": roundi(state.potency)})
			_active.erase(status_id)
	return events


func detonate_doom(bonus_mult: float = 1.4) -> int:
	return _consume("doom", bonus_mult)


func trigger_jolted_on_attack() -> int:
	return _consume("jolted", 1.0)


func _consume(status_id: String, multiplier: float) -> int:
	if not _active.has(status_id):
		return 0
	var damage: int = roundi(float(_active[status_id].potency) * maxf(0.0, multiplier))
	_active.erase(status_id)
	return damage


func get_active_map() -> Dictionary:
	return _active.duplicate(true)
