extends Control

## Minimal, razor-sharp combat HUD (event-driven, never polls gameplay):
## bottom-left ornate HP bar with delayed crimson/amber drain, Death Defiance tokens, Dash pips,
## Bloodstone counter, segmented fiery Call meter; left-edge staggered diamond Boon stack;
## top-centre Boss bar with Phase II notch; chamber banner toasts; bottom-right Obols/Darkness;
## low-HP crimson ink vignette and a world-projected interact prompt.

const VIGNETTE_SCRIPT: Script = preload("res://scripts/ui/hud/low_hp_vignette.gd")
const CORE_SLOTS: Array[String] = ["attack", "special", "cast", "dash", "call"]
const HP_BAR: Rect2 = Rect2(46.0, 0.0, 330.0, 32.0) # y resolved from bottom
const MAX_PASSIVES_SHOWN: int = 5

# Player state
var hp: int = 100
var max_hp: int = 100
var _hp_ratio: float = 1.0
var _drain_ratio: float = 1.0
var _drain_hold: float = 0.0
var _heal_flash: float = 0.0
var _hit_shake: float = 0.0
var dd_left: int = 1
var dd_max: int = 1
var dash_charges: int = 1
var dash_max: int = 1
var dash_recharge: float = 1.0
var stones: int = 1
var stones_max: int = 1
var wrath: float = 0.0
var wrath_max: float = 100.0
var wrath_segments: int = 4
var _wrath_display: float = 0.0
var obols: int = 0
var darkness: int = 0
var _obol_pulse: float = 0.0
var _dark_pulse: float = 0.0
var boons: Array[Dictionary] = []
var _boon_pulse: Dictionary = {}
var _icon_cache: Dictionary = {}
var _badges: Array[Dictionary] = []
var _fade: float = 1.0
var _fade_target: float = 1.0

# Boss state
var boss_active: bool = false
var boss_name: String = ""
var boss_hp: int = 1
var boss_max: int = 1
var boss_phase: int = 1
var _boss_ratio: float = 1.0
var _boss_drain: float = 1.0
var _boss_hold: float = 0.0
var _boss_alpha: float = 0.0
var _boss_flash: float = 0.0

# Toasts / prompt
var _banner_title: String = ""
var _banner_sub: String = ""
var _banner_time: float = -1.0
var _banner_dur: float = 2.6
var _banner_color: Color = UnderworldTheme.GOLD
var _prompt_visible: bool = false
var _prompt_text: String = ""
var _prompt_world: Vector2 = Vector2.ZERO
var _prompt_alpha: float = 0.0

var _t: float = 0.0
var _vignette: Control = null
var _dfont: Font = null
var _bfont: Font = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dfont = UnderworldTheme.display_font()
	_bfont = UnderworldTheme.body_font()
	_vignette = Control.new()
	_vignette.name = "LowHpVignette"
	_vignette.set_script(VIGNETTE_SCRIPT)
	add_child(_vignette)
	_vignette.show_behind_parent = true
	EventBus.player_health_changed.connect(_on_health)
	EventBus.player_dash_changed.connect(_on_dash)
	EventBus.player_bloodstones_changed.connect(_on_stones)
	EventBus.player_wrath_changed.connect(_on_wrath)
	EventBus.player_death_defiance_changed.connect(_on_dd)
	EventBus.player_death_defiance_triggered.connect(_on_dd_triggered)
	EventBus.currencies_changed.connect(_on_currencies)
	EventBus.boons_changed.connect(_on_boons)
	EventBus.boss_encounter_started.connect(_on_boss_started)
	EventBus.boss_health_changed.connect(_on_boss_health)
	EventBus.boss_phase_changed.connect(_on_boss_phase)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.chamber_entered.connect(_on_chamber_entered)
	EventBus.chamber_cleared.connect(_on_chamber_cleared)
	EventBus.wave_started.connect(_on_wave_started)
	EventBus.interact_prompt_changed.connect(_on_prompt)


## Pull a full snapshot from the autoloads (used when entering gameplay).
func sync_from_run() -> void:
	max_hp = maxi(1, RunManager.max_hp)
	hp = clampi(RunManager.current_hp, 0, max_hp)
	_hp_ratio = float(hp) / float(max_hp)
	_drain_ratio = _hp_ratio
	dd_left = RunManager.death_defiances_left
	dd_max = RunManager.death_defiances_max
	stones_max = maxi(1, RunManager.max_bloodstones)
	stones = stones_max
	dash_max = maxi(1, SaveManager.get_dash_charge_count())
	dash_charges = dash_max
	dash_recharge = 1.0
	obols = RunManager.obols
	darkness = SaveManager.get_darkness() + RunManager.darkness_earned
	_on_boons(RunManager.active_boons)
	boss_active = false
	_boss_alpha = 0.0
	_prompt_visible = false
	_update_vignette()


## Fades the whole HUD (used while full-screen modals / dialogue are up).
func set_dimmed(dimmed: bool) -> void:
	_fade_target = 0.0 if dimmed else 1.0


func show_banner(title: String, subtitle: String, color: Color = UnderworldTheme.GOLD, duration: float = 2.6) -> void:
	_banner_title = title
	_banner_sub = subtitle
	_banner_color = color
	_banner_dur = duration
	_banner_time = 0.0


# --- Signal handlers -----------------------------------------------------------------------
func _on_health(current_hp: int, max_hp_value: int, _delayed_hp: float) -> void:
	var prev_hp: int = hp
	max_hp = maxi(1, max_hp_value)
	hp = clampi(current_hp, 0, max_hp)
	_hp_ratio = float(hp) / float(max_hp)
	if hp < prev_hp:
		_drain_hold = 0.42
		_hit_shake = minf(1.0, 0.35 + float(prev_hp - hp) / float(max_hp) * 4.0)
		if _vignette != null and _vignette.has_method("flash_hit"):
			_vignette.call("flash_hit", clampf(float(prev_hp - hp) / float(max_hp) * 5.0, 0.25, 1.0))
	elif hp > prev_hp:
		_heal_flash = 1.0
		_drain_ratio = maxf(_drain_ratio, _hp_ratio)
	_update_vignette()


func _update_vignette() -> void:
	if _vignette != null and _vignette.has_method("set_low_hp"):
		_vignette.call("set_low_hp", _hp_ratio)


func _on_dash(charges: int, max_charges: int, recharge_ratio: float) -> void:
	dash_charges = charges
	dash_max = maxi(1, max_charges)
	dash_recharge = clampf(recharge_ratio, 0.0, 1.0)


func _on_stones(available: int, max_stones: int) -> void:
	stones = available
	stones_max = maxi(1, max_stones)


func _on_wrath(wrath_value: float, max_wrath: float, segments: int) -> void:
	wrath = wrath_value
	wrath_max = maxf(1.0, max_wrath)
	wrath_segments = clampi(segments, 1, 8)


func _on_dd(remaining: int, max_defiances: int) -> void:
	dd_left = remaining
	dd_max = max_defiances


func _on_dd_triggered(_world_pos: Vector2) -> void:
	show_banner("DEATH DEFIED", "The Styx refuses you.", UnderworldTheme.CRIMSON_BRIGHT, 1.8)
	_heal_flash = 1.0


func _on_currencies(obol_count: int, darkness_count: int) -> void:
	if obol_count != obols:
		_obol_pulse = 1.0
	if darkness_count != darkness:
		_dark_pulse = 1.0
	obols = obol_count
	darkness = darkness_count


func _on_boons(active_boons: Array) -> void:
	var prev_ids: Dictionary = {}
	for e: Dictionary in boons:
		prev_ids[_entry_key(e)] = int(e.get("level", 1))
	boons.clear()
	for entry: Variant in active_boons:
		if entry is Dictionary:
			var d: Dictionary = entry as Dictionary
			if d.get("boon") is Resource:
				boons.append(d)
				var key: String = _entry_key(d)
				if not prev_ids.has(key) or int(prev_ids[key]) != int(d.get("level", 1)):
					_boon_pulse[key] = 1.0


func _entry_key(e: Dictionary) -> String:
	return BoonPresenter.str_field(e.get("boon") as Resource, "boon_id", str(e.get("boon")))


func _on_boss_started(name_text: String, subtitle: String, max_hp_value: int) -> void:
	boss_active = true
	boss_name = name_text if subtitle.is_empty() else "%s, %s" % [name_text, subtitle]
	boss_max = maxi(1, max_hp_value)
	boss_hp = boss_max
	boss_phase = 1
	_boss_ratio = 1.0
	_boss_drain = 1.0


func _on_boss_health(current_hp: int, max_hp_value: int, phase: int) -> void:
	if not boss_active:
		boss_active = true
	var prev: int = boss_hp
	boss_max = maxi(1, max_hp_value)
	boss_hp = clampi(current_hp, 0, boss_max)
	boss_phase = phase
	_boss_ratio = float(boss_hp) / float(boss_max)
	if boss_hp < prev:
		_boss_hold = 0.35
		_boss_flash = 1.0


func _on_boss_phase(new_phase: int, _name_text: String) -> void:
	boss_phase = new_phase
	_boss_flash = 1.0
	show_banner("PHASE %s" % UnderworldTheme.to_roman(new_phase), "The Fury unleashes her obsidian wrath.", UnderworldTheme.CRIMSON_BRIGHT, 2.0)


func _on_boss_defeated(_name_text: String) -> void:
	boss_hp = 0
	_boss_ratio = 0.0
	boss_active = false
	show_banner("FURY VANQUISHED", "The obsidian falls silent.", UnderworldTheme.GOLD_BRIGHT, 2.8)


func _on_chamber_entered(_chamber_id: String, chamber_number: int, display_name: String) -> void:
	show_banner(display_name.to_upper(), "Chamber %s" % UnderworldTheme.to_roman(maxi(chamber_number, 1)), UnderworldTheme.GOLD, 2.6)


func _on_chamber_cleared(_chamber_id: String, reward_type: String) -> void:
	var sub: String = "Reward: %s" % reward_type.capitalize() if not reward_type.is_empty() else "The way forward opens."
	show_banner("CHAMBER CLEARED", sub, UnderworldTheme.JADE, 2.0)


func _on_wave_started(_chamber_id: String, wave_index: int, total_waves: int) -> void:
	if total_waves > 1 and wave_index > 0:
		show_banner("WAVE %d / %d" % [wave_index + 1, total_waves], "More shades rise.", UnderworldTheme.CRIMSON_BRIGHT, 1.4)


func _on_prompt(visible_flag: bool, prompt_text: String, world_pos: Vector2) -> void:
	_prompt_visible = visible_flag
	if visible_flag:
		_prompt_text = prompt_text
		_prompt_world = world_pos


# --- Animation ----------------------------------------------------------------------------
func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_drain_hold -= delta
	if _drain_hold <= 0.0:
		_drain_ratio = move_toward(_drain_ratio, _hp_ratio, delta * 0.55)
	if _drain_ratio < _hp_ratio:
		_drain_ratio = _hp_ratio
	_heal_flash = move_toward(_heal_flash, 0.0, delta * 2.0)
	_hit_shake = move_toward(_hit_shake, 0.0, delta * 4.0)
	_wrath_display = move_toward(_wrath_display, wrath / wrath_max, delta * 1.5)
	_obol_pulse = move_toward(_obol_pulse, 0.0, delta * 3.0)
	_dark_pulse = move_toward(_dark_pulse, 0.0, delta * 3.0)
	for k: Variant in _boon_pulse.keys():
		var v: float = move_toward(float(_boon_pulse[k]), 0.0, delta * 1.6)
		if v <= 0.0:
			_boon_pulse.erase(k)
		else:
			_boon_pulse[k] = v
	_boss_alpha = move_toward(_boss_alpha, 1.0 if boss_active else 0.0, delta * (3.0 if boss_active else 1.2))
	_boss_hold -= delta
	if _boss_hold <= 0.0:
		_boss_drain = move_toward(_boss_drain, _boss_ratio, delta * 0.5)
	if _boss_drain < _boss_ratio:
		_boss_drain = _boss_ratio
	_boss_flash = move_toward(_boss_flash, 0.0, delta * 5.0)
	if _banner_time >= 0.0:
		_banner_time += delta
		if _banner_time > _banner_dur:
			_banner_time = -1.0
	_prompt_alpha = move_toward(_prompt_alpha, 1.0 if _prompt_visible else 0.0, delta * 8.0)
	_fade = move_toward(_fade, _fade_target, delta * 6.0)
	modulate.a = _fade
	queue_redraw()


func _draw() -> void:
	var h: float = size.y
	_draw_boon_stack(h)
	_draw_player_cluster(h)
	_draw_currencies()
	if _boss_alpha > 0.01:
		_draw_boss_bar()
	if _banner_time >= 0.0:
		_draw_banner()
	if _prompt_alpha > 0.01:
		_draw_prompt()


func _txt(font: Font, pos: Vector2, text: String, fs: int, color: Color, outline: int = 5) -> void:
	if outline > 0:
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, outline, UnderworldTheme.with_alpha(UnderworldTheme.INK, color.a))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, color)


func _txt_w(font: Font, text: String, fs: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x


# --- Player cluster -----------------------------------------------------------------------
func _draw_player_cluster(h: float) -> void:
	var shake: Vector2 = Vector2(sin(_t * 70.0), cos(_t * 53.0)) * 5.0 * _hit_shake
	var bar: Rect2 = Rect2(Vector2(HP_BAR.position.x, h - 84.0) + shake, HP_BAR.size)
	var low: bool = _hp_ratio <= 0.3
	# Ornate frame: ink slab, gold double rule, scrolled end-caps.
	var frame: Rect2 = bar.grow(5.0)
	draw_rect(Rect2(frame.position + Vector2(0.0, 5.0), frame.size), Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(frame.grow(3.0), UnderworldTheme.INK)
	draw_rect(frame, UnderworldTheme.GOLD_DIM)
	draw_rect(frame.grow(-2.0), UnderworldTheme.INK)
	draw_rect(bar, Color(0.09, 0.02, 0.025, 1.0))
	# Delayed drain (amber -> crimson) then the live fill.
	var inner: Rect2 = bar.grow(-3.0)
	if _drain_ratio > _hp_ratio + 0.001:
		var dr: Rect2 = Rect2(Vector2(inner.position.x + inner.size.x * _hp_ratio, inner.position.y), Vector2(inner.size.x * (_drain_ratio - _hp_ratio), inner.size.y))
		UnderworldTheme.draw_quad_gradient(self, dr, UnderworldTheme.AMBER, UnderworldTheme.EMBER.darkened(0.2))
	if _hp_ratio > 0.0:
		var fr: Rect2 = Rect2(inner.position, Vector2(inner.size.x * _hp_ratio, inner.size.y))
		var top: Color = UnderworldTheme.CRIMSON_BRIGHT.lerp(Color(1.0, 0.95, 0.85, 1.0), _heal_flash * 0.6)
		var bottom: Color = UnderworldTheme.CRIMSON.darkened(0.35)
		if low:
			top = top.lerp(Color(1.0, 0.35, 0.3, 1.0), 0.35 + 0.35 * sin(_t * 8.0))
		UnderworldTheme.draw_quad_gradient(self, fr, top, bottom)
		draw_rect(Rect2(fr.position, Vector2(fr.size.x, 3.0)), UnderworldTheme.with_alpha(Color.WHITE, 0.28))
		draw_line(Vector2(fr.end.x, fr.position.y), Vector2(fr.end.x, fr.end.y), UnderworldTheme.with_alpha(Color.WHITE, 0.55), 2.0)
	# Tick marks every 25 HP.
	if max_hp > 0:
		var tick_step: float = 25.0 / float(max_hp)
		var tx: float = tick_step
		while tx < 0.999:
			var x: float = inner.position.x + inner.size.x * tx
			draw_line(Vector2(x, inner.position.y), Vector2(x, inner.position.y + 6.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.8), 2.0)
			tx += tick_step
	_draw_bar_caps(frame, UnderworldTheme.GOLD)
	# Kaelen crest medallion at the bar's head (matches the portrait token in the plates).
	var med: Vector2 = Vector2(frame.position.x + 52.0, frame.position.y - 2.0)
	draw_circle(med, 15.0, UnderworldTheme.INK)
	draw_circle(med, 12.5, UnderworldTheme.GOLD_DIM)
	UnderworldTheme.draw_emblem(self, "kaelen", med, 9.0, UnderworldTheme.CRIMSON_BRIGHT, false)
	# HP numbers.
	var hp_col: Color = UnderworldTheme.CRIMSON_BRIGHT if low else UnderworldTheme.BONE
	var tx0: float = frame.end.x + 22.0
	var ty: float = bar.position.y + 28.0
	var cur: String = str(hp)
	_txt(_bfont, Vector2(tx0, ty), cur, 36, hp_col, 6)
	var cw: float = _txt_w(_bfont, cur, 36)
	_txt(_bfont, Vector2(tx0 + cw + 8.0, ty), "/", 30, UnderworldTheme.CRIMSON_BRIGHT if low else UnderworldTheme.TEXT_DIM, 5)
	_txt(_bfont, Vector2(tx0 + cw + 26.0, ty), str(max_hp), 36, hp_col, 6)
	var after_hp: float = tx0 + cw + 26.0 + _txt_w(_bfont, str(max_hp), 36)
	# Bloodstones.
	var bs_c: Vector2 = Vector2(after_hp + 44.0, bar.position.y + 16.0)
	UnderworldTheme.draw_diamond(self, bs_c, Vector2(16.0, 21.0), UnderworldTheme.OBSIDIAN, UnderworldTheme.GOLD_DIM, 2.0)
	var stone_col: Color = UnderworldTheme.CRIMSON_BRIGHT if stones > 0 else UnderworldTheme.OBSIDIAN_LIGHT
	UnderworldTheme.draw_emblem(self, "bloodstone", bs_c, 13.0, stone_col, false)
	if stones > 0:
		UnderworldTheme.draw_radial_glow(self, bs_c, 26.0, UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, 0.5 + 0.2 * sin(_t * 4.0)), 5)
	_txt(_bfont, Vector2(bs_c.x + 28.0, ty), "%d / %d" % [stones, stones_max], 30, UnderworldTheme.BONE, 5)
	# Death Defiance tokens (above bar, left).
	for i: int in range(dd_max):
		var c: Vector2 = Vector2(frame.position.x + 92.0 + float(i) * 30.0, frame.position.y - 20.0)
		if i < dd_left:
			UnderworldTheme.draw_emblem(self, "death_defiance", c, 11.0, UnderworldTheme.CRIMSON_BRIGHT.lerp(UnderworldTheme.AMBER, 0.3), true)
		else:
			draw_circle(c, 11.0, UnderworldTheme.INK)
			draw_arc(c, 9.0, 0.0, TAU, 18, UnderworldTheme.OBSIDIAN_LIGHT, 2.0, true)
	# Dash pips (above bar, right).
	for j: int in range(dash_max):
		var pc: Vector2 = Vector2(frame.end.x - 14.0 - float(dash_max - 1 - j) * 26.0, frame.position.y - 20.0)
		var filled: bool = j < dash_charges
		UnderworldTheme.draw_diamond(self, pc, Vector2(9.0, 11.0), UnderworldTheme.OBSIDIAN, UnderworldTheme.GOLD_DIM, 1.5)
		if filled:
			UnderworldTheme.draw_diamond(self, pc, Vector2(6.0, 8.0), UnderworldTheme.BONE, UnderworldTheme.INK, 0.0)
		elif j == dash_charges:
			var hh: float = 8.0 * dash_recharge
			if hh > 1.0:
				UnderworldTheme.draw_diamond(self, pc, Vector2(6.0 * dash_recharge, hh), UnderworldTheme.with_alpha(UnderworldTheme.BONE, 0.55), UnderworldTheme.INK, 0.0)
	# Segmented Call meter under the bar.
	_draw_call_meter(Rect2(Vector2(frame.position.x + 3.0, frame.end.y + 10.0), Vector2(frame.size.x - 6.0, 16.0)))


func _draw_bar_caps(frame: Rect2, color: Color) -> void:
	for side: float in [0.0, 1.0]:
		var x: float = frame.position.x - 3.0 if side < 0.5 else frame.end.x + 3.0
		var d: float = -1.0 if side < 0.5 else 1.0
		var mid: float = frame.get_center().y
		var cap: PackedVector2Array = PackedVector2Array([Vector2(x, frame.position.y - 6.0), Vector2(x + d * 12.0, mid), Vector2(x, frame.end.y + 6.0)])
		draw_colored_polygon(cap, UnderworldTheme.INK)
		var cap2: PackedVector2Array = PackedVector2Array([Vector2(x, frame.position.y - 2.0), Vector2(x + d * 8.0, mid), Vector2(x, frame.end.y + 2.0)])
		draw_colored_polygon(cap2, color)
	# Little curl flourish above the left cap.
	draw_arc(Vector2(frame.position.x + 16.0, frame.position.y - 4.0), 8.0, PI, TAU, 10, color, 2.0, true)


func _draw_call_meter(r: Rect2) -> void:
	draw_rect(r.grow(3.0), UnderworldTheme.INK)
	draw_rect(r.grow(1.0), UnderworldTheme.GOLD_DEEP)
	draw_rect(r, Color(0.05, 0.03, 0.03, 1.0))
	var segs: int = maxi(1, wrath_segments)
	var gap: float = 4.0
	var seg_w: float = (r.size.x - gap * float(segs - 1)) / float(segs)
	var fill_total: float = clampf(_wrath_display, 0.0, 1.0) * float(segs)
	for i: int in range(segs):
		var sr: Rect2 = Rect2(Vector2(r.position.x + float(i) * (seg_w + gap), r.position.y), Vector2(seg_w, r.size.y))
		var f: float = clampf(fill_total - float(i), 0.0, 1.0)
		if f > 0.0:
			var fr: Rect2 = Rect2(sr.position, Vector2(sr.size.x * f, sr.size.y))
			var full: bool = f >= 1.0
			var top: Color = UnderworldTheme.GOLD_BRIGHT if full else UnderworldTheme.AMBER
			var bottom: Color = UnderworldTheme.EMBER.darkened(0.15)
			UnderworldTheme.draw_quad_gradient(self, fr, top, bottom)
			if full:
				# Licking flame crests on charged segments.
				for k: int in range(4):
					var fx: float = fr.position.x + (float(k) + 0.5) * fr.size.x / 4.0
					var fh: float = 7.0 + 4.0 * sin(_t * 9.0 + float(k) * 1.7 + float(i))
					draw_colored_polygon(PackedVector2Array([Vector2(fx - 5.0, fr.position.y + 2.0), Vector2(fx + 1.0, fr.position.y - fh), Vector2(fx + 5.0, fr.position.y + 2.0)]), UnderworldTheme.with_alpha(UnderworldTheme.AMBER, 0.85))
		if i > 0:
			draw_line(Vector2(sr.position.x - gap * 0.5, r.position.y - 1.0), Vector2(sr.position.x - gap * 0.5, r.end.y + 1.0), UnderworldTheme.INK, gap)
	if _wrath_display >= 0.999:
		var glow_a: float = 0.35 + 0.25 * sin(_t * 5.0)
		draw_rect(r.grow(5.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, glow_a), false, 2.0)


# --- Boon stack -----------------------------------------------------------------------------
func _icon_for(boon: Resource) -> Texture2D:
	var key: String = BoonPresenter.str_field(boon, "boon_id", str(boon))
	if _icon_cache.has(key):
		return _icon_cache[key] as Texture2D
	var tex: Texture2D = BoonPresenter.icon_texture(boon)
	_icon_cache[key] = tex
	return tex


func _draw_boon_stack(h: float) -> void:
	var step: float = 92.0
	var half: float = 38.0
	var col_a_x: float = 56.0
	var col_b_x: float = 126.0
	var y0: float = clampf(h * 0.5 - step * 2.4, 150.0, 400.0)
	_badges.clear()
	var by_slot: Dictionary = {}
	var passives: Array[Dictionary] = []
	for e: Dictionary in boons:
		var s: String = BoonPresenter.slot(e.get("boon") as Resource)
		if s in CORE_SLOTS:
			by_slot[s] = e
		else:
			passives.append(e)
	# Spine line linking the column.
	draw_line(Vector2(col_a_x, y0 - half - 10.0), Vector2(col_a_x, y0 + step * 4.0 + half + 10.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, 0.8), 2.0)
	for i: int in range(CORE_SLOTS.size()):
		var slot_id: String = CORE_SLOTS[i]
		var c: Vector2 = Vector2(col_a_x, y0 + float(i) * step)
		if by_slot.has(slot_id):
			_draw_boon_diamond(c, half, by_slot[slot_id] as Dictionary)
		else:
			UnderworldTheme.draw_diamond(self, c, Vector2(half, half), UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.82), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, 0.95), 2.0)
			UnderworldTheme.draw_emblem(self, slot_id, c, half * 0.42, UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN_LIGHT.lightened(0.15), 0.9), false)
	var shown: int = mini(passives.size(), MAX_PASSIVES_SHOWN)
	for k: int in range(shown):
		var c2: Vector2 = Vector2(col_b_x, y0 + step * 0.5 + float(k) * step)
		_draw_boon_diamond(c2, half, passives[k])
	var extra: int = passives.size() - shown
	if extra > 0:
		var c3: Vector2 = Vector2(col_b_x, y0 + step * 0.5 + float(shown) * step)
		UnderworldTheme.draw_diamond(self, c3, Vector2(half * 0.75, half * 0.75), UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.9), UnderworldTheme.GOLD_DIM, 2.0)
		UnderworldTheme.draw_text_centered(self, _bfont, c3, "+%d" % extra, 28, UnderworldTheme.BONE, 5)
	# Level badges last so the next diamond never covers them.
	for b: Dictionary in _badges:
		var br: Rect2 = b["rect"] as Rect2
		draw_rect(br.grow(2.0), UnderworldTheme.INK)
		draw_rect(br, UnderworldTheme.OBSIDIAN_MID)
		draw_rect(br, UnderworldTheme.GOLD_DIM, false, 1.0)
		UnderworldTheme.draw_text_centered(self, _dfont, br.get_center(), String(b["text"]), 17, UnderworldTheme.BONE, 0)


func _draw_boon_diamond(c: Vector2, half: float, entry: Dictionary) -> void:
	var boon: Resource = entry.get("boon") as Resource
	var rarity: String = String(entry.get("rarity", "Common"))
	var lvl: int = int(entry.get("level", 1))
	var accent: Color = BoonPresenter.accent(boon)
	var key: String = _entry_key(entry)
	var pulse: float = float(_boon_pulse.get(key, 0.0))
	var hh: float = half * (1.0 + 0.18 * pulse)
	UnderworldTheme.draw_bevel_diamond(self, c, hh, accent.darkened(0.55), UnderworldTheme.rarity_color(rarity), 0.15 + 0.6 * pulse)
	var tex: Texture2D = _icon_for(boon)
	if tex != null:
		UnderworldTheme.draw_texture_fit(self, tex, Rect2(c - Vector2(hh, hh) * 0.66, Vector2(hh, hh) * 1.32), false)
	else:
		UnderworldTheme.draw_emblem(self, UnderworldTheme.emblem_for_slot(BoonPresenter.slot(boon), BoonPresenter.god_id(boon)), c, hh * 0.46, accent.lightened(0.15), true)
	if lvl > 1:
		var badge_text: String = "Lv.%d" % lvl
		var bw: float = _txt_w(_dfont, badge_text, 17) + 14.0
		_badges.append({"rect": Rect2(Vector2(c.x - bw * 0.5, c.y + hh - 14.0), Vector2(bw, 24.0)), "text": badge_text})


# --- Currencies -----------------------------------------------------------------------------
func _draw_currencies() -> void:
	var w: float = size.x
	var h: float = size.y
	var coin_c: Vector2 = Vector2(w - 58.0, h - 46.0)
	var cr: float = 18.0 * (1.0 + 0.25 * _obol_pulse)
	UnderworldTheme.draw_emblem(self, "obol", coin_c, cr, UnderworldTheme.GOLD, true)
	var ot: String = str(obols)
	var ofs: int = 40
	_txt(_bfont, Vector2(coin_c.x - 30.0 - _txt_w(_bfont, ot, ofs), coin_c.y + 14.0), ot, ofs, UnderworldTheme.BONE.lerp(UnderworldTheme.GOLD_BRIGHT, _obol_pulse), 6)
	var gem_c: Vector2 = Vector2(w - 58.0, h - 122.0)
	UnderworldTheme.draw_emblem(self, "darkness", gem_c, 20.0 * (1.0 + 0.25 * _dark_pulse), UnderworldTheme.DARKNESS_VIOLET, true)
	var dt: String = str(darkness)
	_txt(_bfont, Vector2(gem_c.x - 30.0 - _txt_w(_bfont, dt, 34), gem_c.y + 12.0), dt, 34, UnderworldTheme.BONE.lerp(UnderworldTheme.DARKNESS_VIOLET.lightened(0.4), _dark_pulse), 6)


# --- Boss bar -------------------------------------------------------------------------------
func _draw_boss_bar() -> void:
	var a: float = _boss_alpha
	var cx: float = size.x * 0.5
	var bw: float = 680.0
	var bar: Rect2 = Rect2(Vector2(cx - bw * 0.5, 62.0), Vector2(bw, 14.0))
	var phase2: bool = boss_phase >= 2
	var nm: String = boss_name.to_upper()
	var nfs: int = 30
	while nfs > 18 and _txt_w(_dfont, nm, nfs) > bw - 40.0:
		nfs -= 2
	var name_col: Color = UnderworldTheme.BONE.lerp(UnderworldTheme.CRIMSON_BRIGHT.lightened(0.3), 0.35 if phase2 else 0.0)
	UnderworldTheme.draw_text_centered(self, _dfont, Vector2(cx, 38.0), nm, nfs, UnderworldTheme.with_alpha(name_col, a), 6, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))
	var frame: Rect2 = bar.grow(4.0)
	draw_rect(frame.grow(3.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, a))
	draw_rect(frame, UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, a))
	draw_rect(bar, UnderworldTheme.with_alpha(Color(0.08, 0.02, 0.03, 1.0), a))
	if _boss_drain > _boss_ratio + 0.001:
		var dr: Rect2 = Rect2(Vector2(bar.position.x + bar.size.x * _boss_ratio, bar.position.y), Vector2(bar.size.x * (_boss_drain - _boss_ratio), bar.size.y))
		draw_rect(dr, UnderworldTheme.with_alpha(UnderworldTheme.AMBER, a))
	if _boss_ratio > 0.0:
		var fr: Rect2 = Rect2(bar.position, Vector2(bar.size.x * _boss_ratio, bar.size.y))
		var top: Color = (Color(0.95, 0.25, 0.75, 1.0) if phase2 else UnderworldTheme.CRIMSON_BRIGHT).lerp(Color.WHITE, _boss_flash * 0.5)
		UnderworldTheme.draw_quad_gradient(self, fr, UnderworldTheme.with_alpha(top, a), UnderworldTheme.with_alpha(top.darkened(0.45), a))
		draw_rect(Rect2(fr.position, Vector2(fr.size.x, 2.0)), UnderworldTheme.with_alpha(Color.WHITE, 0.3 * a))
	# Phase II notch at 50%.
	var nx: float = bar.position.x + bar.size.x * 0.5
	var notch_col: Color = UnderworldTheme.CRIMSON_BRIGHT if phase2 else UnderworldTheme.GOLD
	draw_line(Vector2(nx, frame.position.y - 2.0), Vector2(nx, frame.end.y + 2.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, a), 5.0)
	draw_line(Vector2(nx, frame.position.y), Vector2(nx, frame.end.y), UnderworldTheme.with_alpha(notch_col, a), 2.0)
	UnderworldTheme.draw_diamond(self, Vector2(nx, frame.end.y + 9.0), Vector2(6.0, 7.0), UnderworldTheme.with_alpha(notch_col, a), UnderworldTheme.with_alpha(UnderworldTheme.INK, a), 1.5)
	_draw_bar_caps(frame, UnderworldTheme.with_alpha(UnderworldTheme.GOLD, a))
	# Phase crest gem at the right end (glows crimson in Phase II).
	var gem: Vector2 = Vector2(frame.end.x + 34.0, frame.get_center().y - 2.0)
	if phase2:
		UnderworldTheme.draw_radial_glow(self, gem, 34.0, UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, 0.7 * a), 6)
	UnderworldTheme.draw_emblem(self, "bloodstone", gem, 15.0, UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT if phase2 else UnderworldTheme.GOLD_DIM, a), true)
	if phase2:
		UnderworldTheme.draw_text_centered(self, _dfont, Vector2(gem.x + 34.0, gem.y), "II", 22, UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, a), 4, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))


# --- Banner ---------------------------------------------------------------------------------
func _draw_banner() -> void:
	var t: float = _banner_time
	var a: float = clampf(minf(t / 0.25, (_banner_dur - t) / 0.45), 0.0, 1.0)
	if a <= 0.0:
		return
	var cx: float = size.x * 0.5
	var y: float = 172.0 if _boss_alpha > 0.1 else 132.0
	var e: float = 1.0 - pow(1.0 - minf(1.0, t / 0.35), 3.0)
	var tfs: int = 46
	while tfs > 26 and _txt_w(_dfont, _banner_title, tfs) > size.x - 200.0:
		tfs -= 2
	var tw: float = _txt_w(_dfont, _banner_title, tfs)
	var band_w: float = (tw + 320.0) * (0.7 + 0.3 * e)
	var band: Rect2 = Rect2(Vector2(cx - band_w * 0.5, y - 48.0), Vector2(band_w, 120.0))
	# Feathered obsidian scrim: soft radial core + horizontally feathered band, so the title pops
	# over any combat VFX without reading as a hard box.
	UnderworldTheme.draw_radial_glow(self, Vector2(cx, y + 8.0), band_w * 0.42, UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.75 * a), 10)
	var scrim: Color = Color(0.03, 0.024, 0.034, 1.0)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(band.position, Vector2(band.size.x * 0.5, band.size.y)), UnderworldTheme.with_alpha(scrim, 0.0), UnderworldTheme.with_alpha(scrim, 0.86 * a))
	UnderworldTheme.draw_quad_hgradient(self, Rect2(Vector2(cx, band.position.y), Vector2(band.size.x * 0.5, band.size.y)), UnderworldTheme.with_alpha(scrim, 0.86 * a), UnderworldTheme.with_alpha(scrim, 0.0))
	# Delicate gold hairlines top & bottom (tapered to transparent at the ends).
	for hy: float in [band.position.y, band.end.y]:
		var hl: Color = UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.85 * a)
		var hl0: Color = UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.0)
		UnderworldTheme.draw_quad_hgradient(self, Rect2(Vector2(band.position.x, hy - 0.75), Vector2(band.size.x * 0.5, 1.5)), hl0, hl)
		UnderworldTheme.draw_quad_hgradient(self, Rect2(Vector2(cx, hy - 0.75), Vector2(band.size.x * 0.5, 1.5)), hl, hl0)
		UnderworldTheme.draw_diamond(self, Vector2(cx, hy), Vector2(5.0, 5.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, a), UnderworldTheme.with_alpha(UnderworldTheme.INK, a), 1.5)
	# Brightened sculpted Cinzel title: deep gold drop + bright face.
	var title_col: Color = _banner_color.lerp(UnderworldTheme.GOLD_BRIGHT, 0.55) if _banner_color == UnderworldTheme.GOLD else _banner_color.lightened(0.2)
	UnderworldTheme.draw_text_centered(self, _dfont, Vector2(cx, y + 3.0), _banner_title, tfs, UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, a), 8, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))
	UnderworldTheme.draw_text_centered(self, _dfont, Vector2(cx, y), _banner_title, tfs, UnderworldTheme.with_alpha(title_col, a), 7, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))
	UnderworldTheme.draw_filigree_rule(self, Vector2(cx, y + 34.0), (tw * 0.5 + 60.0) * e, UnderworldTheme.with_alpha(_banner_color.lightened(0.1), a))
	if not _banner_sub.is_empty():
		UnderworldTheme.draw_text_centered(self, _bfont, Vector2(cx, y + 60.0), _banner_sub, 24, UnderworldTheme.with_alpha(UnderworldTheme.IVORY, a), 5, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))


# --- Interact prompt ------------------------------------------------------------------------
func _draw_prompt() -> void:
	var a: float = _prompt_alpha
	var screen: Vector2 = get_viewport().get_canvas_transform() * _prompt_world
	screen = get_global_transform_with_canvas().affine_inverse() * screen
	var p: Vector2 = screen + Vector2(0.0, -112.0 - 6.0 * sin(_t * 4.0))
	var text: String = _prompt_text if not _prompt_text.is_empty() else "Interact"
	var tw: float = _txt_w(_bfont, text, 26)
	var plate: Rect2 = Rect2(Vector2(p.x - (tw + 80.0) * 0.5, p.y - 22.0), Vector2(tw + 80.0, 44.0))
	plate.position.x = clampf(plate.position.x, 12.0, size.x - plate.size.x - 12.0)
	plate.position.y = clampf(plate.position.y, 12.0, size.y - plate.size.y - 12.0)
	UnderworldTheme.draw_ornate_frame(self, plate, UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.92 * a), UnderworldTheme.with_alpha(UnderworldTheme.GOLD, a), 10.0, 2.0, false)
	var key_c: Vector2 = Vector2(plate.position.x + 26.0, plate.get_center().y)
	UnderworldTheme.draw_diamond(self, key_c, Vector2(17.0, 17.0), UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON, a), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, a), 2.0)
	UnderworldTheme.draw_text_centered(self, _dfont, key_c, "E", 20, UnderworldTheme.with_alpha(Color.WHITE, a), 0)
	_txt(_bfont, Vector2(key_c.x + 30.0, plate.get_center().y + 9.0), text, 26, UnderworldTheme.with_alpha(UnderworldTheme.BONE, a), 4)
