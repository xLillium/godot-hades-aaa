class_name ChamberDirector
extends Node2D

signal impact_frame_requested(frames: int)
signal player_ready(player: PlayerController)
signal reward_door_chosen(reward_type: String, destination: String)

@export var initial_chamber: String = "hub_obsidian_hall"
@export var spawn_warning_sec: float = 0.78
var player: PlayerController
var camera_rig: CameraRig
var chamber: ChamberBuilder
var chamber_id: String
var chamber_number: int
var wave_index: int = 0
var room_clear: bool = false
var boon_offer_resolver: Callable # (god_id) -> Array of choice dictionaries
var reward_type: String = "boon"
var boss: BossNyxara
var _pending: Array[Dictionary] = []
var _wave_wait: float = 0.0
var _freeze: float = 0.0
var _impact_frame_count: int = 0
var _last_hitstop_tier: String = ""
var _combo_heat: float = 0.0
const ACCENT_BEAT_USEC := 14000
var _accent_sprites: Array[Sprite2D] = []
var _accent_until: Array[int] = []
var _accent_colors: Array[Color] = []
var _prompt: ChamberInteractable
var _load_queued: bool = false
var _reward_next: String = ""
const HERO_SCENE: PackedScene = preload("res://scenes/entities/player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/entities/enemy.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/entities/boss_nyxara.tscn")


func _ready() -> void:
	add_to_group("chamber_director")
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	EventBus.hitstop_requested.connect(_hitstop)
	EventBus.enemy_damaged.connect(_enemy_impact)
	EventBus.boss_phase_changed.connect(_phase_changed)
	EventBus.start_new_run_requested.connect(_start_requested)
	EventBus.run_started.connect(_run_started)
	EventBus.return_to_hub_requested.connect(_hub_requested)
	load_chamber_by_id(initial_chamber)


func _start_requested() -> void:
	if not RunManager.in_run:
		RunManager.start_new_run()


func _run_started() -> void:
	_reward_next = "boon"
	var first: String = RunManager.chamber_sequence[0] if not RunManager.chamber_sequence.is_empty() else StyxChamberData.IDS[1]
	_request_load(first)


func _hub_requested() -> void:
	_request_load(StyxChamberData.IDS[0])


func _request_load(id: String) -> void:
	if not _load_queued:
		_load_queued = true
		load_chamber_by_id.call_deferred(id)


func load_chamber_by_id(id: String) -> void:
	_load_queued = false
	var index: int = StyxChamberData.IDS.find(id)
	if index < 0:
		push_warning("Unknown chamber '%s'" % id)
		return
	var new_life: bool = index == 0 or chamber_id == StyxChamberData.IDS[0]
	if is_instance_valid(chamber):
		# The persistent effect pool uses world coordinates shared by successive rooms.
		var effects := get_node_or_null("../VfxManager") as VfxManager
		if effects != null:
			effects.clear_all()
		if is_instance_valid(player):
			player.reparent(self)
		remove_child(chamber)
		chamber.queue_free()
	_update_accents(true)
	_pending.clear()
	_freeze = 0
	_combo_heat = 0.0
	chamber_number = index
	chamber_id = id
	_prompt = null
	EventBus.interact_prompt_changed.emit(false,"", Vector2.ZERO)
	boss = null
	camera_rig.boss_subject = null
	wave_index = 0
	_wave_wait = 0.4
	room_clear = index == 0
	reward_type = _reward_next if not _reward_next.is_empty() else "boon"
	_reward_next = ""
	chamber = ChamberBuilder.new()
	chamber.name = "Chamber"
	add_child(chamber)
	chamber.build(index)
	StyxAttackWarning.prewarm(chamber)
	AudioManager.set_ambience(chamber.biome_id)
	if not is_instance_valid(player):
		player = HERO_SCENE.instantiate() as PlayerController
		player.name = "Kaelen"
		player.position = chamber.arrival
		chamber.actors.add_child(player)
	else:
		player.reparent(chamber.actors)
		player.enter_room(chamber.to_global(chamber.arrival), new_life)
	camera_rig.room_bias = Vector2(-52, -94) if index == 0 else Vector2.ZERO
	if chamber.biome_id == "fury":
		camera_rig.room_bias.y = -68.0
	camera_rig.follow(player)
	for n: Node in chamber.actors.get_children():
		if n is ChamberInteractable:
			(n as ChamberInteractable).activated.connect(_interact)
	if RunManager.in_run and index > 0:
		var seq_idx: int = RunManager.chamber_sequence.find(id)
		RunManager.chamber_index = seq_idx if seq_idx >= 0 else index-1
	player_ready.emit(player)
	EventBus.chamber_entered.emit(id, index, StyxChamberData.NAMES[index])
	EventBus.music_state_requested.emit("hub" if index == 0 else ("boss_p1" if index == 9 else "combat"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_update_accents(true)


func _update_accents(clear: bool = false) -> void:
	var now := Time.get_ticks_usec()
	for i: int in range(_accent_sprites.size() - 1, -1, -1):
		var remaining := _accent_until[i] - now
		if is_instance_valid(_accent_sprites[i]):
			var art := _accent_sprites[i]
			if not clear and remaining > 0:
				var tint := Color(0.28, 0.21, 0.32) if remaining > ACCENT_BEAT_USEC else Color(2.4, 1.95, 1.62)
				art.modulate = _accent_colors[i] * tint
				continue
			art.modulate = _accent_colors[i]
		_accent_sprites.remove_at(i)
		_accent_until.remove_at(i)
		_accent_colors.remove_at(i)


func _process(_dt: float) -> void:
	if not _accent_sprites.is_empty():
		_update_accents()
	if is_instance_valid(player):
		var nearest: ChamberInteractable = player.nearby_interactable()
		if nearest != _prompt:
			_prompt = nearest
			EventBus.interact_prompt_changed.emit(nearest != null, nearest.prompt() if nearest != null else "", nearest.global_position if nearest != null else Vector2.ZERO)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(chamber) or player.state == "dead" or _load_queued:
		return
	_combo_heat = maxf(0.0, _combo_heat - dt * 0.3)
	var phase_heat := 0.0
	if is_instance_valid(boss) and not boss.dead:
		phase_heat = 0.82 if boss.phase == 2 else 0.50
	AudioManager.set_combat_intensity(minf(1.0, phase_heat + player.threats.size() * 0.055 + _combo_heat))
	if _freeze > 0.0:
		_freeze = maxf(0.0, _freeze - dt)
		return
	for i: int in range(_pending.size()-1, -1, -1):
		var request: Dictionary = _pending[i]
		request.time = float(request.time)-dt
		var seal := request.seal as StyxAttackWarning
		seal.charge(1.0 - float(request.time) / spawn_warning_sec)
		if float(request.time)<=0.0:
			seal.dismiss()
			_spawn(String(request.kind), request.point)
			_pending.remove_at(i)
	if chamber_number == 0 or room_clear or not _pending.is_empty() or not player.threats.is_empty():
		return
	_wave_wait -= dt
	if _wave_wait > 0.0:
		return
	var waves: Array = StyxChamberData.WAVES[chamber_number]
	if wave_index >= waves.size():
		_award_clear()
		return
	var wave: Array = waves[wave_index]
	wave_index += 1
	_wave_wait = 0.78
	EventBus.wave_started.emit(chamber_id, wave_index, waves.size())
	for i: int in wave.size():
		var p: Vector2 = chamber.portals[(i+wave_index-1)%chamber.portals.size()]
		_queue_spawn(String(wave[i]), p + Vector2.from_angle(i*2.39)*14, i*0.12)


func _queue_spawn(kind: String, at: Vector2, delay: float = 0.0) -> void:
	var p: Vector2 = chamber.nearest_floor(at)
	if kind == "nyxara":
		p = chamber.nearest_floor(StyxChamberData.project(5.5, 5.8), true, 31.0)
	# Keep authored portals legible when several enemies share one.
	var neighbors: int = 0
	for request: Dictionary in _pending:
		if p.distance_to(request.point)<50.0:
			neighbors += 1
	if neighbors > 0:
		p = chamber.nearest_floor(p + Vector2.from_angle(neighbors*2.39)*22.0, true, 31.0)
	p = chamber.clamp_to_interior(p, 31.0)
	var tint := Color("#e8ae62") if kind.begins_with("*") or kind == "nyxara" else Color("#ab76c9")
	var seal := StyxAttackWarning.paint(chamber.actors, chamber, chamber.to_global(p), Vector2.RIGHT,
			StyxAttackWarning.Shape.DISC, 36.0, 0.0, 0.0, tint)
	_pending.append({"kind":kind,"point":p,"time":spawn_warning_sec+delay,"seal":seal})
	EventBus.vfx_requested.emit("spawn_portal", seal.global_position, Vector2.UP, tint, 0.65)
	EventBus.sfx_requested.emit("enemy_telegraph", seal.global_position, 0.05)


func _summon_at_world(kind: String, where: Vector2) -> void:
	_queue_spawn(kind, chamber.to_local(where))


func _spawn(kind: String, at: Vector2) -> void:
	var foe: EnemyBase
	if kind == "nyxara":
		boss = BOSS_SCENE.instantiate() as BossNyxara
		boss.summoned.connect(_summon_at_world)
		foe = boss
	else:
		foe = ENEMY_SCENE.instantiate() as EnemyBase
		foe.is_elite = kind.begins_with("*")
		foe.archetype = kind.trim_prefix("*")
	foe.chamber = chamber
	foe.navigation = chamber.steering
	foe.config = player.config
	foe.position = at
	chamber.actors.add_child(foe)
	if foe == boss:
		camera_rig.boss_subject = boss


func spawn_test_swarm(count: int) -> void:
	var types: Array[String] = ["cinder_skull","stygian_brute","wraith_weaver","aegis_hoplite","ashen_bombardier","shade_stalker"]
	for i: int in maxi(0, count):
		var p: Vector2 = player.position + Vector2.from_angle(i*2.39996)*(180.0+fmod(i*43.0, 225.0))
		_queue_spawn(("*" if i%7==6 else "")+types[i%types.size()], p, fmod(i*0.02, 0.24))


func force_clear_room() -> void:
	for request: Dictionary in _pending:
		(request.seal as StyxAttackWarning).dismiss()
	_pending.clear()
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var foe: EnemyBase = node as EnemyBase
		foe.die()
	wave_index = (StyxChamberData.WAVES[chamber_number] as Array).size()
	if chamber_number > 0 and not room_clear:
		_award_clear()


func _award_clear() -> void:
	room_clear = true
	RunManager.rooms_cleared += 1
	var rolled_doors: Array[Dictionary] = ChamberPool.roll_exit_doors(chamber_number, RunManager.rng, RunManager.seen_gods_this_run)
	for i: int in range(chamber.doors.size()):
		var door: ChamberInteractable = chamber.doors[i]
		door.unlocked = true
		if chamber_number > 0 and chamber_number < 9 and i < rolled_doors.size():
			var offer: Dictionary = rolled_doors[i]
			var rtype: String = String(offer.get("reward_type", "boon"))
			door.reward = "boon" if rtype.begins_with("boon") else rtype
			var gid: String = String(offer.get("god_id", ""))
			if not gid.is_empty():
				door.god_id = gid
				door.crest = AssetRegistry.get_texture("icons/crest_%s.png" % gid)
	EventBus.chamber_cleared.emit(chamber_id, reward_type)
	EventBus.sfx_requested.emit("door_unlock", player.global_position, 0.0)
	match reward_type:
		"obols":
			RunManager.add_obols(55)
		"darkness":
			RunManager.add_run_darkness(25)
		"centaur_heart":
			RunManager.add_max_hp(25)
			EventBus.vfx_requested.emit("boon_burst", player.global_position, Vector2.UP, Color("#ff4769"), 1.0)
		"pom":
			if not RunManager.active_boons.is_empty():
				EventBus.pom_modal_requested.emit(RunManager.active_boons)
			else:
				RunManager.add_obols(45)
		"boon", "midboss":
			var god_pick: String = StyxChamberData.GODS[(chamber_number - 1) % StyxChamberData.GODS.size()]
			spawn_boon_orb(god_pick)


func spawn_boon_orb(god_id: String) -> ChamberInteractable:
	var orb: ChamberInteractable = ChamberInteractable.new()
	orb.kind = "boon"
	orb.god_id = god_id
	orb.unlocked = true
	orb.position = chamber.nearest_floor(player.position+Vector2(45, -25))
	chamber.actors.add_child(orb)
	orb.activated.connect(_interact)
	return orb


func _interact(item: ChamberInteractable, _actor: PlayerController) -> void:
	match item.kind:
		"door":
			if chamber_number == 0:
				if not _load_queued:
					RunManager.start_new_run()
			elif chamber_number == 9:
				if RunManager.in_run:
					RunManager.finish_run(true)
				else:
					_hub_requested()
			else:
				_reward_next = item.reward
				var next_index: int = RunManager.chamber_index+1
				var next: String = RunManager.chamber_sequence[next_index] if RunManager.in_run and next_index < RunManager.chamber_sequence.size() else StyxChamberData.IDS[chamber_number+1]
				reward_door_chosen.emit(item.reward, next)
				_request_load(next)
		"mirror":
			EventBus.mirror_modal_requested.emit()
		"shop":
			var shop_god: String = StyxChamberData.GODS[RunManager.rng.randi_range(0, StyxChamberData.GODS.size() - 1)]
			EventBus.shop_modal_requested.emit([
				{
					"item_id": "shop_boon_%s" % shop_god,
					"display_name": "%s Boon" % shop_god.capitalize(),
					"description": "Receive an immediate Olympian blessing from %s." % shop_god.capitalize(),
					"cost": 120,
					"kind": "boon",
					"value": 1,
					"god_id": shop_god
				},
				{
					"item_id": "shop_heart",
					"display_name": "Centaur Heart",
					"description": "Permanently increases Max Life by +25 for this escape attempt.",
					"cost": 85,
					"kind": "max_hp",
					"value": 25
				},
				{
					"item_id": "shop_gyro",
					"display_name": "Stygian Ambrosia",
					"description": "Restores 40 Life immediately with warm Tartarus nectar.",
					"cost": 45,
					"kind": "heal",
					"value": 40
				}
			])
		"boon":
			var choices: Array = []
			if boon_offer_resolver.is_valid():
				choices = boon_offer_resolver.call(item.god_id)
			else:
				for resource: Resource in RunManager.boon_catalog:
					var boon: BoonData = resource as BoonData
					if boon != null and boon.god_id == item.god_id and not RunManager.has_boon_id(boon.boon_id):
						choices.append({"boon":boon,"rarity":"Common"})
						if choices.size() >= 3:
							break
			if not choices.is_empty():
				item.unlocked = false
				item.queue_free()
				EventBus.boon_modal_requested.emit(item.god_id, choices)


func _hitstop(duration_sec: float, _intensity: float) -> void:
	if is_instance_valid(chamber) and duration_sec >= _freeze:
		_freeze = duration_sec
		_last_hitstop_tier = "heavy" if duration_sec >= player.config.hitstop_heavy else "light"


func _enemy_impact(node: Node2D, _amount: int, crit: bool, backstab: bool, _wall: bool) -> void:
	var foe := node as EnemyBase
	if foe == null or foe.chamber != chamber:
		return
	_combo_heat = minf(0.35, _combo_heat + 0.09)
	var tier := foe.impact_tier
	var duration := player.config.impact_duration(tier)
	if duration >= _freeze:
		_last_hitstop_tier = tier
		AudioManager.trigger_haptic(tier, duration)
	if crit or backstab:
		_impact_accent(foe, 2 if crit else 1)


func _impact_accent(foe: EnemyBase, frames: int) -> void:
	_impact_frame_count += frames
	impact_frame_requested.emit(frames)
	var art := foe.rig.sprite
	if art == null or get_tree().paused:
		return
	var until := Time.get_ticks_usec() + frames * ACCENT_BEAT_USEC
	var index := _accent_sprites.find(art)
	if index >= 0:
		_accent_until[index] = maxi(until, _accent_until[index])
		return
	_accent_sprites.append(art)
	_accent_until.append(until)
	_accent_colors.append(art.modulate)
	_update_accents()


func _phase_changed(phase: int, _name: String) -> void:
	if phase == 2 and is_instance_valid(boss) and chamber_number == 9:
		var duration := player.config.hitstop_finisher_crit
		boss.hold_impact(duration, boss.facing * 4.0)
		player.hold_impact(duration, -boss.facing * 1.5)
		_hitstop(duration, 1.0)
		_last_hitstop_tier = "phase"
		_impact_accent(boss, 2)
		AudioManager.trigger_haptic("crit", duration)
		chamber.hazard_shift()


func get_hitstop_telemetry() -> Dictionary:
	return {"selective_hitstop": true, "impact_frames_triggered": _impact_frame_count, "last_tier": _last_hitstop_tier}
