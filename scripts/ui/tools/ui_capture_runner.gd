extends Node

## Runner for scripts/ui/tools/ui_capture.gd (compiled after autoloads are registered).

const UI_SCENE_PATH: String = "res://scenes/ui/ui_root.tscn"

var _out_dir: String = ""
var _ui: UiRoot = null
var _failures: int = 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func quit(code: int) -> void:
	get_tree().quit(code)


func _run() -> void:
	var root: Window = get_tree().root
	var bg: Control = _make_world_backdrop()
	root.add_child(bg)
	var packed: PackedScene = load(UI_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("UI_SMOKE: cannot load %s" % UI_SCENE_PATH)
		quit(1)
		return
	_ui = packed.instantiate() as UiRoot
	root.add_child(_ui)
	await _frames(4)

	_ui.show_title()
	await _shot("01_title", 70)

	RunManager.start_new_run(1234)
	_ui.enter_gameplay_hud()
	var boons: Array[Resource] = _fake_boons()
	RunManager.equip_boon(boons[0], "Epic")
	RunManager.equip_boon(boons[1], "Rare")
	RunManager.equip_boon(boons[3], "Common")
	RunManager.equip_boon(boons[4], "Legendary")
	RunManager.equip_boon(boons[6], "Heroic")
	RunManager.upgrade_boon_pom(String(boons[0].get("boon_id")))
	RunManager.upgrade_boon_pom(String(boons[0].get("boon_id")))
	RunManager.upgrade_boon_pom(String(boons[4].get("boon_id")))
	EventBus.player_health_changed.emit(64, 100, 64.0)
	await _frames(2)
	EventBus.player_health_changed.emit(23, 100, 23.0)
	EventBus.player_dash_changed.emit(1, 2, 0.45)
	EventBus.player_bloodstones_changed.emit(1, 1)
	EventBus.player_wrath_changed.emit(62.0, 100.0, 4)
	EventBus.currencies_changed.emit(142, 315)
	EventBus.boss_encounter_started.emit("Nyxara", "the Obsidian Fury", 2400)
	EventBus.boss_health_changed.emit(1010, 2400, 2)
	EventBus.boss_phase_changed.emit(2, "Nyxara")
	EventBus.interact_prompt_changed.emit(true, "Accept Blessing", Vector2(1180.0, 640.0))
	var kinds: Array[String] = ["normal", "crit", "backstab", "wall_slam", "doom", "deflect", "heal"]
	for i: int in range(kinds.size()):
		_ui.damage_numbers.spawn_screen(Vector2(760.0 + float(i) * 120.0, 520.0 + float(i % 2) * 70.0), 18 + i * 23, kinds[i])
	await _shot("02_hud_boss_lowhp", 14)
	EventBus.chamber_entered.emit("chamber_02_emerald_chasm", 2, "Emerald Chasm")
	await _shot("03_hud_banner", 30)

	_ui.show_boon_modal("zeus", [{"boon": boons[0], "rarity": "Legendary"}, {"boon": boons[5], "rarity": "Rare"}, {"boon": boons[2], "rarity": "Epic"}])
	await _shot("04_boon_modal", 60)
	_ui.close_all_modals()

	_ui.show_pom_modal(RunManager.active_boons.slice(0, 3))
	await _shot("05_pom_modal", 60)
	_ui.close_all_modals()

	_ui.show_banter("athena", "boon_offer", true)
	await _shot("06_dialogue_athena", 80)
	_ui.close_all_modals()
	_ui.show_dialogue("nyxara", "", "", "", Color(0.0, 0.0, 0.0, 0.0), ["You smell of the Styx and of foolish hope. Turn back, prince.", {"speaker_id": "kaelen", "text": "Not a chance."}], true)
	await _shot("07_dialogue_nyxara", 80)
	_ui.close_all_modals()

	_ui.show_shop_modal([
		{"item_id": "centaur_heart", "display_name": "Ember Heart", "description": "Restore 40 HP and steady your mortal frame.", "cost": 75, "kind": "heal", "value": 40},
		{"item_id": "stygian_vessel", "display_name": "Stygian Vessel", "description": "Permanently gain +25 Max HP for this escape.", "cost": 125, "kind": "max_hp", "value": 25},
		{"item_id": "olympian_favor", "display_name": "Favor of Athena", "description": "Receive a random blessing from the Goddess of Wisdom.", "cost": 160, "kind": "boon", "god_id": "athena"}
	])
	await _shot("08_shop", 60)
	_ui.show_bark("charon", "", "shop_purchase")
	await _wait(0.2)
	_ui.close_all_modals()

	var fake_history: Array = [
		{"victory": true, "duration_sec": 1412.0, "chamber_reached": 9, "total_kills": 214, "boons": ["a", "b", "c", "d", "e", "f"]},
		{"victory": false, "duration_sec": 655.0, "chamber_reached": 6, "total_kills": 88, "boons": ["a", "b", "c"]},
		{"victory": false, "duration_sec": 301.0, "chamber_reached": 3, "total_kills": 37, "boons": ["a"]}
	]
	var saved_history: Variant = SaveManager.data.get("run_history", [])
	SaveManager.data["run_history"] = fake_history
	_ui.show_mirror_modal()
	await _shot("09_mirror", 60)
	_ui.close_all_modals()
	SaveManager.data["run_history"] = saved_history

	_ui.show_pause_modal()
	await _shot("10_pause", 50)
	_ui.close_all_modals()

	var summary: Dictionary = RunManager.build_run_summary(true, "")
	summary["duration_sec"] = 1288.4
	summary["total_kills"] = 187
	summary["total_damage"] = 48210
	summary["crits_landed"] = 64
	summary["wall_slams"] = 21
	summary["deflects"] = 17
	summary["rooms_cleared"] = 9
	summary["chamber_reached"] = 9
	summary["darkness_earned"] = 140
	_ui.show_run_summary(true, summary)
	await _shot("11_victory", 90)
	_ui.close_all_modals()
	var dsum: Dictionary = RunManager.build_run_summary(false, "Nyxara, the Obsidian Fury")
	_ui.show_run_summary(false, dsum)
	await _shot("12_defeat", 90)
	_ui.close_all_modals()

	_ui.show_title()
	_ui.show_settings_modal()
	await _shot("13_settings", 40)
	_ui.close_all_modals()

	# Input path checks: open boon modal and pick card 2 via synthetic key.
	var picked: Array[String] = []
	_ui.boon_chosen.connect(func(b: Resource, _r: String) -> void: picked.append(String(b.get("boon_id"))))
	_ui.show_boon_modal("ares", [boons[2], boons[3], boons[6]])
	await _wait(0.6)
	# The modal's input lock is wall-clock based while _wait() is game-time based; on fast GPU
	# runs game time can outpace the wall clock, so also wait (bounded) for real readiness.
	var guard: int = 0
	while not _ui.boon_modal.accepts_input() and guard < 240:
		await _frames(1)
		guard += 1
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = KEY_2
	ev.physical_keycode = KEY_2
	ev.pressed = true
	root.push_input(ev)
	await _wait(0.7)
	if picked.size() != 1 or picked[0] != String(boons[3].get("boon_id")):
		push_error("UI_SMOKE: keyboard quick-pick failed: %s" % str(picked))
		_failures += 1
	if get_tree().paused:
		push_error("UI_SMOKE: tree still paused after modal closed")
		_failures += 1

	if _failures > 0:
		quit(1)
		return
	print("UI_SMOKE_OK states=13")
	_ui.queue_free()
	await _frames(2)
	quit(0)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _shot(shot_name: String, frames: int) -> void:
	await _wait(float(frames) / 60.0)
	await _frames(2)
	if _out_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img: Image = get_tree().root.get_texture().get_image()
	var path: String = _out_dir.path_join(shot_name + ".png")
	var err: Error = img.save_png(path)
	print("UI_CAPTURE %s -> %s (%s)" % [shot_name, path, error_string(err)])


func _make_world_backdrop() -> Control:
	## Stand-in Tartarus floor so the HUD/modal stills read in context.
	var c: Control = Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var s: Vector2 = c.size
		UnderworldTheme.draw_quad_gradient(c, Rect2(Vector2.ZERO, s), Color(0.07, 0.11, 0.09, 1.0), Color(0.04, 0.06, 0.06, 1.0))
		for y: int in range(-2, 14):
			for x: int in range(-2, 16):
				var cx: float = float(x) * 160.0 + (80.0 if y % 2 == 0 else 0.0)
				var cy: float = float(y) * 80.0
				var tile: PackedVector2Array = UnderworldTheme.diamond_points(Vector2(cx, cy), Vector2(78.0, 39.0))
				var shade: float = 0.06 + 0.03 * float((x * 7 + y * 3) % 4)
				c.draw_colored_polygon(tile, Color(shade * 0.8, shade * 1.4, shade * 1.1, 1.0))
				c.draw_polyline(UnderworldTheme.closed(tile), Color(0.02, 0.03, 0.03, 1.0), 2.0)
		UnderworldTheme.draw_radial_glow(c, Vector2(s.x * 0.6, s.y * 0.55), 420.0, Color(0.2, 0.9, 0.5, 0.35), 10)
	)
	return c


func _fake_boons() -> Array[Resource]:
	var defs: Array[Dictionary] = [
		{"id": "zeus_lightning_strike", "name": "Lightning Strike", "god": "zeus", "slot": "attack", "desc": "Your Attack emits chain lightning that leaps between foes.", "dmg": 0.0, "flat": 12.0, "status": "jolted"},
		{"id": "athena_divine_dash", "name": "Divine Dash", "god": "athena", "slot": "dash", "desc": "Your Dash deals damage and deflects incoming projectiles.", "dmg": 0.0, "flat": 10.0, "deflect": true},
		{"id": "ares_curse_of_agony", "name": "Curse of Agony", "god": "ares", "slot": "attack", "desc": "Your Attack inflicts Doom, which deals heavy damage after a delay.", "dmg": 0.0, "flat": 50.0, "status": "doom"},
		{"id": "artemis_hunter_mark", "name": "Hunter's Mark", "god": "artemis", "slot": "special", "desc": "Your Special marks foes; Critical hits on marked foes deal bonus damage.", "dmg": 0.4, "crit": 0.12, "status": "marked"},
		{"id": "poseidon_tempest_flourish", "name": "Tempest Flourish", "god": "poseidon", "slot": "cast", "desc": "Your Cast erupts in a tidal blast that knocks foes into walls.", "dmg": 0.3, "flat": 0.0, "kb": 2.0},
		{"id": "zeus_thunder_flourish", "name": "Thunder Flourish", "god": "zeus", "slot": "special", "desc": "Your Special calls a bolt of lightning down on struck foes.", "dmg": 0.0, "flat": 30.0, "status": "jolted"},
		{"id": "artemis_pressure_points", "name": "Pressure Points", "god": "artemis", "slot": "passive", "desc": "Any damage you deal has a chance to be Critical.", "crit": 0.04}
	]
	var out: Array[Resource] = []
	for d: Dictionary in defs:
		var b: BoonData = BoonData.new()
		b.boon_id = String(d["id"])
		b.display_name = String(d["name"])
		b.god_id = String(d["god"])
		b.slot = String(d["slot"])
		b.description = String(d["desc"])
		b.base_damage_bonus_pct = float(d.get("dmg", 0.0))
		b.base_flat_effect_value = float(d.get("flat", 0.0))
		b.base_crit_chance = float(d.get("crit", 0.0))
		b.base_knockback_mult = float(d.get("kb", 1.0))
		b.grants_deflect = bool(d.get("deflect", false))
		b.status_effect_id = String(d.get("status", ""))
		out.append(b)
	return out
