extends Control

## Monumental obsidian & gold title: painted Tartarus gate key art shown full-bleed at vivid
## exposure (only a soft outer-edge vignette + a feathered obsidian cartouche behind the menu),
## rising embers, sculpted gilded STYXBORN wordmark with warm aura, snappy (<0.35s) entrance.
## Falls back to the inked procedural gate if the key art is missing.

signal play_requested()
signal settings_requested()
signal quit_requested()

const STAGE: Vector2 = Vector2(1920.0, 1080.0)
const BACKDROP_PATH: String = "tiles/title_backdrop_tartarus.png"
## Key art is shown slightly over-exposed so the Cerberus braziers, Styx bridge and gate glow.
const KEY_ART_MODULATE: Color = Color(1.08, 1.05, 1.02, 1.0)
## Entrance: whole intro (wordmark settle + menu fade) completes in INTRO_SEC.
const INTRO_SEC: float = 0.32
## Luminous warm ember-gold (#ffba78) subtitle for >= 5:1 contrast on the obsidian ribbon.
const SUBTITLE_EMBER_GOLD: Color = Color(1.0, 0.729, 0.471, 1.0)

var _t: float = 0.0
var _intro: float = 0.0
var _stage: Control = null
var _menu: VBoxContainer = null
var _play_btn: UnderworldButton = null
var _settings_btn: UnderworldButton = null
var _quit_btn: UnderworldButton = null
var _title_font: Font = null
var _dfont: Font = null
var _bfont: Font = null
var _backdrop: TextureRect = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UnderworldTheme.get_theme()
	_title_font = UnderworldTheme.title_font()
	_dfont = UnderworldTheme.display_font()
	_bfont = UnderworldTheme.body_font()
	var key_art: Texture2D = AssetRegistry.get_texture(BACKDROP_PATH)
	if key_art != null:
		_backdrop = TextureRect.new()
		_backdrop.name = "KeyArt"
		_backdrop.texture = key_art
		_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_backdrop.modulate = KEY_ART_MODULATE
		# Drawn behind this Control's own _draw() so scrims + wordmark layer on top of it.
		_backdrop.show_behind_parent = true
		add_child(_backdrop)
		_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.set_anchors_preset(Control.PRESET_CENTER)
	_stage.offset_left = -STAGE.x * 0.5
	_stage.offset_top = -STAGE.y * 0.5
	_stage.offset_right = STAGE.x * 0.5
	_stage.offset_bottom = STAGE.y * 0.5
	add_child(_stage)
	_menu = VBoxContainer.new()
	_menu.name = "Menu"
	_menu.add_theme_constant_override("separation", 18)
	_stage.add_child(_menu)
	_menu.position = Vector2(STAGE.x * 0.5 - 250.0, 640.0)
	_menu.size = Vector2(500.0, 260.0)
	_play_btn = _make_button("ENTER THE ABYSS")
	_settings_btn = _make_button("SETTINGS")
	_quit_btn = _make_button("QUIT")
	_play_btn.pressed.connect(_on_play)
	_settings_btn.pressed.connect(_on_settings)
	_quit_btn.pressed.connect(_on_quit)
	_play_btn.focus_neighbor_top = _play_btn.get_path_to(_quit_btn)
	_quit_btn.focus_neighbor_bottom = _quit_btn.get_path_to(_play_btn)
	for b: UnderworldButton in [_play_btn, _settings_btn, _quit_btn]:
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)
	visibility_changed.connect(_on_visibility_changed)


func _make_button(text: String) -> UnderworldButton:
	var b: UnderworldButton = UnderworldButton.new()
	b.text = text
	b.custom_minimum_size = Vector2(500.0, 66.0)
	b.add_theme_font_size_override("font_size", 30)
	_menu.add_child(b)
	return b


func open_title() -> void:
	visible = true
	_intro = 0.0
	focus_default()


func focus_default() -> void:
	if is_inside_tree() and visible and _play_btn != null:
		_play_btn.grab_focus.call_deferred()


func _on_visibility_changed() -> void:
	if visible:
		focus_default()


func _on_play() -> void:
	play_requested.emit()
	EventBus.title_play_requested.emit()


func _on_settings() -> void:
	settings_requested.emit()


func _on_quit() -> void:
	quit_requested.emit()
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_accept") or event.is_action_pressed("move_down") or event.is_action_pressed("move_up")):
		get_viewport().set_input_as_handled()
		_play_btn.grab_focus()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_intro = minf(1.0, _intro + delta / INTRO_SEC)
	# Buttons are visible (and focusable) from frame one; they just finish fading by INTRO_SEC.
	_menu.modulate.a = clampf(0.35 + _intro * 0.65, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var off: Vector2 = _stage.position
	if _backdrop != null:
		_draw_key_art_scrim(w, h)
	else:
		_draw_procedural_backdrop(w, h, off)
	UnderworldTheme.draw_ember_particles(self, Rect2(0.0, h * 0.2, w, h * 0.8), _t, 70, Color(1.0, 0.55, 0.2, 0.9), 5)
	_draw_wordmark(off)
	# Footer.
	var foot: String = "An original underworld action roguelike  ·  v0.1"
	draw_string(_bfont, Vector2(w - 40.0 - _bfont.get_string_size(foot, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x, h - 32.0), foot, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, UnderworldTheme.with_alpha(UnderworldTheme.BONE, 0.85))
	var hint: String = "Mouse  ·  Keyboard  ·  Gamepad"
	draw_string(_bfont, Vector2(40.0, h - 32.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, UnderworldTheme.with_alpha(UnderworldTheme.BONE, 0.85))
	# Menu backing: tight, feathered obsidian cartouche hugging only the 3 buttons.
	var plinth: Rect2 = Rect2(off + Vector2(STAGE.x * 0.5 - 300.0, 618.0), Vector2(600.0, 300.0))
	var ma: float = _menu.modulate.a
	if ma > 0.01:
		var feather: Rect2 = plinth.grow(70.0)
		var ink: Color = Color(0.02, 0.016, 0.024, 1.0)
		var core_a: float = 0.62 * ma
		UnderworldTheme.draw_quad_hgradient(self, Rect2(feather.position.x, plinth.position.y, plinth.position.x - feather.position.x, plinth.size.y), UnderworldTheme.with_alpha(ink, 0.0), UnderworldTheme.with_alpha(ink, core_a))
		UnderworldTheme.draw_quad_hgradient(self, Rect2(plinth.end.x, plinth.position.y, feather.end.x - plinth.end.x, plinth.size.y), UnderworldTheme.with_alpha(ink, core_a), UnderworldTheme.with_alpha(ink, 0.0))
		UnderworldTheme.draw_quad_gradient(self, Rect2(plinth.position.x, feather.position.y, plinth.size.x, plinth.position.y - feather.position.y), UnderworldTheme.with_alpha(ink, 0.0), UnderworldTheme.with_alpha(ink, core_a))
		UnderworldTheme.draw_quad_gradient(self, Rect2(plinth.position.x, plinth.end.y, plinth.size.x, feather.end.y - plinth.end.y), UnderworldTheme.with_alpha(ink, core_a), UnderworldTheme.with_alpha(ink, 0.0))
		UnderworldTheme.draw_ornate_frame(self, plinth, UnderworldTheme.with_alpha(Color(0.035, 0.028, 0.036, 1.0), 0.8 * ma), UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.9 * ma), 22.0, 2.0, false)
		UnderworldTheme.draw_corner_filigree(self, plinth.grow(-14.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.85 * ma), 34.0)
		UnderworldTheme.draw_greek_key(self, Rect2(plinth.position + Vector2(40.0, plinth.size.y - 26.0), Vector2(plinth.size.x - 80.0, 12.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.7 * ma), 1.4)


func _draw_key_art_scrim(w: float, h: float) -> void:
	## No centre/top scrim: the painted gate, twin flaming Cerberus statues and emerald/crimson
	## Styx bridge stay at full exposure. Only a gentle outer-edge vignette (alpha <= 0.35) and a
	## very short fade-in from black remain.
	var intro_a: float = 1.0 - pow(1.0 - minf(1.0, _intro * 2.0), 2.0)
	if intro_a < 1.0:
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.0, 0.0, 0.0, 1.0 - intro_a))
	var edge: Color = Color(0.0, 0.0, 0.0, 0.35)
	var clear: Color = Color(0.0, 0.0, 0.0, 0.0)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(0.0, 0.0, w * 0.07, h), edge, clear)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(w * 0.93, 0.0, w * 0.07, h), clear, edge)
	UnderworldTheme.draw_quad_gradient(self, Rect2(0.0, 0.0, w, h * 0.06), Color(0.0, 0.0, 0.0, 0.28), clear)
	# Footer strip only as tall as the hint text so it stays legible.
	UnderworldTheme.draw_quad_gradient(self, Rect2(0.0, h - 74.0, w, 74.0), clear, edge)


func _draw_procedural_backdrop(w: float, h: float, off: Vector2) -> void:
	var cx: float = w * 0.5
	# Sky-to-Styx gradient.
	UnderworldTheme.draw_quad_gradient(self, Rect2(0.0, 0.0, w, h * 0.55), Color(0.02, 0.018, 0.03, 1.0), Color(0.06, 0.03, 0.045, 1.0))
	UnderworldTheme.draw_quad_gradient(self, Rect2(0.0, h * 0.55, w, h * 0.45), Color(0.06, 0.03, 0.045, 1.0), Color(0.22, 0.02, 0.03, 1.0))
	# Distant emerald abyss haze on the flanks (Tartarus palette).
	UnderworldTheme.draw_radial_glow(self, Vector2(cx - 760.0, h * 0.62), 520.0, UnderworldTheme.with_alpha(UnderworldTheme.STYX_GREEN, 0.55), 10)
	UnderworldTheme.draw_radial_glow(self, Vector2(cx + 760.0, h * 0.62), 520.0, UnderworldTheme.with_alpha(UnderworldTheme.STYX_GREEN, 0.55), 10)
	# Crimson Styx bloom beneath the gate.
	var pulse: float = 0.85 + 0.15 * sin(_t * 1.3)
	UnderworldTheme.draw_radial_glow(self, Vector2(cx, h + 40.0), 820.0 * pulse, UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, 0.9), 16)
	_draw_gate(off)


func _draw_gate(off: Vector2) -> void:
	var ink: Color = Color(0.03, 0.025, 0.035, 1.0)
	var stone: Color = Color(0.085, 0.075, 0.09, 1.0)
	var cx: float = off.x + STAGE.x * 0.5
	var base_y: float = off.y + STAGE.y
	for side: float in [-1.0, 1.0]:
		var px: float = cx + side * 520.0
		var pillar: Rect2 = Rect2(Vector2(px - 85.0, off.y + 200.0), Vector2(170.0, STAGE.y - 200.0))
		draw_rect(pillar.grow(5.0), ink)
		UnderworldTheme.draw_quad_hgradient(self, pillar, stone.lightened(0.05 if side > 0.0 else 0.0), stone.darkened(0.3))
		# Rim light from the Styx glow.
		draw_rect(Rect2(Vector2(px + side * -85.0 - (0.0 if side < 0.0 else 4.0), pillar.position.y), Vector2(4.0, pillar.size.y)), UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, 0.35))
		# Fluting.
		for k: int in range(4):
			var fx: float = pillar.position.x + 30.0 + float(k) * 36.0
			draw_line(Vector2(fx, pillar.position.y + 120.0), Vector2(fx, pillar.end.y - 120.0), UnderworldTheme.with_alpha(ink, 0.8), 3.0)
		# Capital + Greek-key band.
		var cap: Rect2 = Rect2(Vector2(px - 110.0, off.y + 186.0), Vector2(220.0, 56.0))
		draw_rect(cap.grow(4.0), ink)
		draw_rect(cap, stone.lightened(0.04))
		UnderworldTheme.draw_greek_key(self, cap.grow(-8.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.75), 2.0)
		var plinth: Rect2 = Rect2(Vector2(px - 115.0, base_y - 120.0), Vector2(230.0, 120.0))
		draw_rect(plinth.grow(4.0), ink)
		draw_rect(plinth, stone)
		UnderworldTheme.draw_greek_key(self, Rect2(plinth.position + Vector2(10.0, 16.0), Vector2(plinth.size.x - 20.0, 30.0)), UnderworldTheme.with_alpha(UnderworldTheme.STYX_GREEN.lightened(0.3), 0.6), 2.0)
		# Emerald brazier flame on each plinth.
		var bc: Vector2 = Vector2(px, base_y - 150.0)
		UnderworldTheme.draw_radial_glow(self, bc, 140.0, UnderworldTheme.with_alpha(UnderworldTheme.JADE, 0.7), 8)
		var flick: float = 1.0 + 0.08 * sin(_t * 11.0 + side)
		UnderworldTheme.draw_emblem(self, "flame", bc + Vector2(0.0, -18.0), 34.0 * flick, UnderworldTheme.JADE, true)
		draw_rect(Rect2(bc + Vector2(-36.0, 6.0), Vector2(72.0, 20.0)), ink)
	# Lintel + pediment.
	var lintel: Rect2 = Rect2(Vector2(cx - 650.0, off.y + 120.0), Vector2(1300.0, 70.0))
	draw_rect(lintel.grow(5.0), ink)
	UnderworldTheme.draw_quad_gradient(self, lintel, stone.lightened(0.06), stone.darkened(0.2))
	UnderworldTheme.draw_greek_key(self, lintel.grow(-12.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.6), 2.2)
	var ped: PackedVector2Array = PackedVector2Array([Vector2(cx - 690.0, off.y + 120.0), Vector2(cx, off.y - 10.0), Vector2(cx + 690.0, off.y + 120.0)])
	draw_colored_polygon(ped, stone.darkened(0.25))
	draw_polyline(UnderworldTheme.closed(ped), ink, 8.0, true)
	draw_polyline(PackedVector2Array([Vector2(cx - 620.0, off.y + 112.0), Vector2(cx, off.y + 6.0), Vector2(cx + 620.0, off.y + 112.0)]), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.6), 2.0, true)
	# Steps into the Styx.
	for s: int in range(3):
		var st: Rect2 = Rect2(Vector2(cx - 520.0 - float(s) * 60.0, base_y - 40.0 + float(s) * 16.0), Vector2(1040.0 + float(s) * 120.0, 18.0))
		draw_rect(st, UnderworldTheme.with_alpha(ink, 0.9))
		draw_line(st.position, Vector2(st.end.x, st.position.y), UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, 0.4), 2.0)


func _draw_wordmark(off: Vector2) -> void:
	var cx: float = off.x + STAGE.x * 0.5
	var e: float = 1.0 - pow(1.0 - _intro, 3.0)
	var y: float = off.y + 380.0 + (1.0 - e) * 18.0
	var a: float = e
	var title: String = "STYXBORN"
	var fs: int = 168
	var tw: float = _title_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	var pos: Vector2 = Vector2(cx - tw * 0.5, y)
	# Warm golden aura (soft, feathered), crisp dark-ink drop shadow, ink outline, then a gilded
	# bevel: deep-gold base, gold face and a bright highlight lip on the upper edge.
	var mid: Vector2 = Vector2(cx, y - float(fs) * 0.34)
	UnderworldTheme.draw_radial_glow(self, mid + Vector2(-tw * 0.22, 0.0), tw * 0.34, UnderworldTheme.with_alpha(Color(1.0, 0.72, 0.28, 1.0), 0.30 * a), 8)
	UnderworldTheme.draw_radial_glow(self, mid + Vector2(tw * 0.22, 0.0), tw * 0.34, UnderworldTheme.with_alpha(Color(1.0, 0.72, 0.28, 1.0), 0.30 * a), 8)
	draw_string_outline(_title_font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 40, UnderworldTheme.with_alpha(Color(1.0, 0.68, 0.22, 1.0), 0.16 * a))
	draw_string_outline(_title_font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 26, UnderworldTheme.with_alpha(Color(1.0, 0.76, 0.32, 1.0), 0.22 * a))
	draw_string_outline(_title_font, pos + Vector2(6.0, 10.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 16, UnderworldTheme.with_alpha(Color(0.0, 0.0, 0.0, 1.0), 0.78 * a))
	draw_string(_title_font, pos + Vector2(6.0, 10.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, UnderworldTheme.with_alpha(Color(0.0, 0.0, 0.0, 1.0), 0.78 * a))
	draw_string_outline(_title_font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 12, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))
	draw_string(_title_font, pos + Vector2(0.0, 5.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, UnderworldTheme.with_alpha(Color(0.52, 0.32, 0.08, 1.0), a))
	draw_string(_title_font, pos + Vector2(0.0, 2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, UnderworldTheme.with_alpha(Color(0.93, 0.70, 0.27, 1.0), a))
	draw_string(_title_font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, UnderworldTheme.with_alpha(Color(1.0, 0.84, 0.42, 1.0), a))
	draw_string(_title_font, pos + Vector2(0.0, -2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, UnderworldTheme.with_alpha(Color(1.0, 0.97, 0.80, 1.0), 0.42 * a))
	var glint_rect: Rect2 = Rect2(Vector2(pos.x, y - float(fs) * 0.72), Vector2(tw, float(fs) * 0.8))
	UnderworldTheme.draw_shimmer(self, glint_rect, fposmod(_t * 0.22, 1.0) * 1.6 - 0.3, UnderworldTheme.with_alpha(Color(1.0, 0.95, 0.75, 1.0), 0.22 * a), 120.0)
	# Subtitle on a feathered obsidian-crimson ribbon pill; gold hairlines flank it on the LEFT and
	# RIGHT only, so no rule, laurel or spark ever crosses the letters.
	var sub: String = "DESCENT OF TARTARUS"
	var sfs: int = 40
	var sw: float = _dfont.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sfs).x
	var sy: float = y + 78.0
	_draw_subtitle_ribbon(Vector2(cx, sy), sw, a, e)
	UnderworldTheme.draw_text_centered(self, _dfont, Vector2(cx + 3.0, sy + 5.0), sub, sfs, UnderworldTheme.with_alpha(Color(0.0, 0.0, 0.0, 1.0), 0.7 * a), 7, UnderworldTheme.with_alpha(Color(0.0, 0.0, 0.0, 1.0), 0.7 * a))
	UnderworldTheme.draw_text_centered(self, _dfont, Vector2(cx, sy), sub, sfs, UnderworldTheme.with_alpha(SUBTITLE_EMBER_GOLD, a), 8, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))
	UnderworldTheme.draw_filigree_rule(self, Vector2(cx, sy + 56.0), 360.0 * e, UnderworldTheme.with_alpha(UnderworldTheme.GOLD, a))


func _draw_subtitle_ribbon(c: Vector2, text_w: float, a: float, e: float) -> void:
	var half_w: float = text_w * 0.5 + 34.0
	var hh: float = 27.0
	var feather: float = 46.0
	var ink: Color = Color(0.075, 0.018, 0.028, 1.0) # obsidian-crimson
	var core_a: float = 0.84 * a
	var core: Rect2 = Rect2(c.x - half_w, c.y - hh, half_w * 2.0, hh * 2.0)
	draw_rect(core, UnderworldTheme.with_alpha(ink, core_a))
	UnderworldTheme.draw_quad_hgradient(self, Rect2(core.position.x - feather, core.position.y, feather, core.size.y), UnderworldTheme.with_alpha(ink, 0.0), UnderworldTheme.with_alpha(ink, core_a))
	UnderworldTheme.draw_quad_hgradient(self, Rect2(core.end.x, core.position.y, feather, core.size.y), UnderworldTheme.with_alpha(ink, core_a), UnderworldTheme.with_alpha(ink, 0.0))
	# Fine gilt edges top & bottom of the ribbon (above/below the cap height, never through it).
	var edge: Color = UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.55 * a)
	draw_line(Vector2(core.position.x, core.position.y), Vector2(core.end.x, core.position.y), edge, 1.0)
	draw_line(Vector2(core.position.x, core.end.y), Vector2(core.end.x, core.end.y), edge, 1.0)
	# Flanking tapered gold hairlines with diamond terminals, strictly outside the ribbon.
	var gold: Color = UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.95 * a)
	var reach: float = 150.0 * e
	for side: float in [-1.0, 1.0]:
		var inner: Vector2 = Vector2(c.x + side * (half_w + feather + 8.0), c.y)
		var outer: Vector2 = inner + Vector2(side * reach, 0.0)
		draw_primitive(PackedVector2Array([inner + Vector2(0.0, -1.6), inner + Vector2(0.0, 1.6), outer]), PackedColorArray([gold, gold, UnderworldTheme.with_alpha(gold, 0.0)]), PackedVector2Array())
		UnderworldTheme.draw_diamond(self, inner, Vector2(6.0, 6.0), gold, UnderworldTheme.INK, 1.5)
