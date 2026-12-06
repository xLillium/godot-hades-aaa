extends Control

## Illustrated dialogue overlay (full portrait + tilted gold speaker plaque + crimson laurel +
## cracked parchment box, typewriter reveal, instant advance/skip) and a compact non-blocking
## "bark" strip for in-combat banter that never slows a run down.

signal conversation_started(speaker_id: String, blocking: bool)
signal conversation_finished(speaker_id: String)

const STAGE: Vector2 = Vector2(1920.0, 1080.0)
const BOX: Rect2 = Rect2(700.0, 676.0, 940.0, 300.0)
const PLAQUE: Rect2 = Rect2(744.0, 626.0, 384.0, 106.0)
const PORTRAIT: Rect2 = Rect2(150.0, 300.0, 640.0, 800.0)
const CHARS_PER_SEC: float = 78.0
const BARK_DURATION: float = 3.4
## Warm luminous gold-coral (#ffad70) speaker epithet: >= 5:1 on the obsidian plaque.
const SPEAKER_SUBTITLE_COLOR: Color = Color(1.0, 0.678, 0.439, 1.0)

var is_active: bool = false
var blocking: bool = true

var _speaker_id: String = ""
var _origin_speaker: String = ""
var _speaker_name: String = ""
var _subtitle: String = ""
var _portrait_id: String = ""
var _accent: Color = UnderworldTheme.GOLD
var _portrait: Texture2D = null
var _lines: Array = []
var _line_idx: int = 0
var _reveal: float = 0.0
var _line_len: int = 0
var _t: float = 0.0
var _appear: float = 0.0
var _input_ready_msec: int = 0
var _continue_t: float = -1.0 # seconds since the current line finished revealing (-1 = typing)
var _stage: Control = null
var _text: Label = null

# Bark state
var _bark_active: bool = false
var _bark_time: float = 0.0
var _bark_speaker: String = ""
var _bark_name: String = ""
var _bark_text: String = ""
var _bark_accent: Color = UnderworldTheme.GOLD
var _bark_portrait: Texture2D = null
var _bark_left: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UnderworldTheme.get_theme()
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_stage.offset_left = -STAGE.x * 0.5
	_stage.offset_right = STAGE.x * 0.5
	_stage.offset_top = -STAGE.y
	_stage.offset_bottom = 0.0
	add_child(_stage)
	_text = Label.new()
	_text.name = "LineText"
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.position = Vector2(BOX.position.x + 64.0, BOX.position.y + 92.0)
	# Right margin leaves the bottom-right corner clear for the pulsing [E] continue gem.
	_text.size = Vector2(BOX.size.x - 150.0, BOX.size.y - 122.0)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_text.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.body_font(), 38, UnderworldTheme.TEXT_INK)
	_text.label_settings.line_spacing = 4.0
	_stage.add_child(_text)
	visible = false


## Full conversation. `lines` entries: String, or {"speaker_id": String, "text": String}.
func show_dialogue(speaker_id: String, speaker_name: String, subtitle: String, portrait_id: String, accent_color: Color, lines: Array, pause_game: bool = true) -> void:
	_lines = lines.duplicate()
	if _lines.is_empty():
		_lines = ["..."]
	_origin_speaker = speaker_id
	blocking = pause_game
	_set_speaker(speaker_id, speaker_name, subtitle, portrait_id, accent_color)
	_line_idx = 0
	is_active = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP if blocking else Control.MOUSE_FILTER_IGNORE
	_appear = 0.0
	_input_ready_msec = Time.get_ticks_msec() + 180
	_start_line()
	EventBus.sfx_requested.emit("dialogue_open", Vector2.ZERO, 0.02)
	conversation_started.emit(speaker_id, blocking)


func show_bark(speaker_id: String, text: String = "", context: String = "", at_left: bool = false) -> void:
	## Compact, non-blocking banter strip (top-right). Pulls a line from DialogueBank when text is empty.
	var line: String = text
	if line.is_empty() and not context.is_empty():
		line = DialogueBank.pick_bark(speaker_id, context)
	if line.is_empty():
		return
	var sp: Dictionary = DialogueBank.get_speaker(speaker_id)
	_bark_speaker = speaker_id.to_lower()
	_bark_name = String(sp.get("name", speaker_id.capitalize()))
	_bark_accent = sp.get("accent", UnderworldTheme.GOLD) as Color
	_bark_portrait = UnderworldTheme.portrait_texture(String(sp.get("portrait_id", _bark_speaker)))
	_bark_text = line
	_bark_left = at_left
	_bark_time = 0.0
	_bark_active = true
	visible = true


func clear_bark() -> void:
	_bark_active = false
	if not is_active:
		visible = false


func finish_current_line() -> void:
	## Instantly completes the typewriter reveal of the current line (whole words, no
	## mid-word cut). Does not advance; a second call / input moves to the next line.
	if not is_active or _text == null:
		return
	_reveal = float(_line_len)
	_text.visible_characters = -1
	_appear = 1.0
	queue_redraw()


func is_line_complete() -> bool:
	return is_active and _line_complete()


func involves_speaker(speaker_id: String) -> bool:
	## True when the active conversation opens with, or any line is spoken by, `speaker_id`.
	var want: String = speaker_id.to_lower()
	if not is_active:
		return false
	if _origin_speaker.to_lower() == want or _speaker_id == want:
		return true
	for entry: Variant in _lines:
		if entry is Dictionary and String((entry as Dictionary).get("speaker_id", "")).to_lower() == want:
			return true
	return false


func skip_all() -> void:
	if is_active:
		_finish()


func _set_speaker(speaker_id: String, speaker_name: String, subtitle: String, portrait_id: String, accent_color: Color) -> void:
	_speaker_id = speaker_id.to_lower()
	var sp: Dictionary = DialogueBank.get_speaker(_speaker_id)
	_speaker_name = speaker_name if not speaker_name.is_empty() else String(sp.get("name", speaker_id.capitalize()))
	_subtitle = subtitle if not subtitle.is_empty() else String(sp.get("subtitle", ""))
	_portrait_id = portrait_id if not portrait_id.is_empty() else String(sp.get("portrait_id", _speaker_id))
	_accent = accent_color if accent_color.a > 0.01 else sp.get("accent", UnderworldTheme.GOLD) as Color
	_portrait = UnderworldTheme.portrait_texture(_portrait_id)


func _start_line() -> void:
	var entry: Variant = _lines[_line_idx]
	var text: String = ""
	if entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		text = String(d.get("text", ""))
		var sid: String = String(d.get("speaker_id", _speaker_id))
		if sid.to_lower() != _speaker_id:
			var sp: Dictionary = DialogueBank.get_speaker(sid)
			_set_speaker(sid, String(sp.get("name", "")), String(sp.get("subtitle", "")), String(sp.get("portrait_id", sid)), sp.get("accent", UnderworldTheme.GOLD) as Color)
			_appear = 0.35
	else:
		text = String(entry)
	_text.text = text
	_line_len = text.length()
	_reveal = 0.0
	_continue_t = -1.0
	_text.visible_characters = 0


func _word_safe_count(n: int) -> int:
	## Reveal whole words only so a paused frame / capture never shows "remembers e".
	var txt: String = _text.text
	if n >= txt.length():
		return -1
	if n <= 0:
		return 0
	var i: int = n
	while i > 0 and txt[i - 1] != " " and txt[i - 1] != "
":
		i -= 1
	return i if i > 0 else 0


func _line_complete() -> bool:
	return _reveal >= float(_line_len)


func _advance() -> void:
	if Time.get_ticks_msec() < _input_ready_msec:
		return
	if not _line_complete():
		finish_current_line()
		return
	_line_idx += 1
	if _line_idx >= _lines.size():
		_finish()
	else:
		EventBus.sfx_requested.emit("dialogue_advance", Vector2.ZERO, 0.05)
		_start_line()


func _finish() -> void:
	is_active = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.text = ""
	if not _bark_active:
		visible = false
	var sid: String = _origin_speaker
	conversation_finished.emit(sid)
	EventBus.dialogue_finished.emit(sid)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if is_active:
		_appear = minf(1.0, _appear + delta * 5.0)
		if _line_complete():
			_continue_t = maxf(_continue_t, 0.0) + delta
		if not _line_complete():
			_reveal = minf(float(_line_len), _reveal + delta * CHARS_PER_SEC)
			_text.visible_characters = _word_safe_count(int(_reveal))
			if _line_complete():
				_text.visible_characters = -1
		elif not blocking:
			# Non-blocking conversations auto-advance after a short read time.
			_reveal += delta * CHARS_PER_SEC
			if _reveal > float(_line_len) + CHARS_PER_SEC * 1.6:
				_input_ready_msec = 0
				_advance()
	if _bark_active:
		_bark_time += delta
		if _bark_time >= BARK_DURATION:
			_bark_active = false
			if not is_active:
				visible = false
	_text.modulate.a = _appear if is_active else 0.0
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	if not blocking:
		# Non-blocking conversations auto-advance, but once a line has fully revealed the [E]
		# continue gem is live too: interact / accept skips the remaining read time.
		if _line_complete() and not event.is_echo() and (event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")):
			get_viewport().set_input_as_handled()
			_input_ready_msec = 0
			_advance()
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		skip_all()
		return
	var go: bool = false
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		go = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif not event.is_echo() and (event.is_action_pressed("ui_accept") or event.is_action_pressed("interact") or event.is_action_pressed("attack") or event.is_action_pressed("dash")):
		go = true
	if go:
		get_viewport().set_input_as_handled()
		_advance()


func _gui_input(event: InputEvent) -> void:
	if not is_active or not blocking:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_advance()


func _draw() -> void:
	var off: Vector2 = _stage.position
	if is_active:
		_draw_conversation(off)
	if _bark_active:
		_draw_bark()


func _draw_conversation(off: Vector2) -> void:
	var e: float = 1.0 - pow(1.0 - _appear, 3.0)
	# Soft floor shadow so text reads over any chamber.
	UnderworldTheme.draw_quad_gradient(self, Rect2(0.0, size.y - 520.0, size.x, 520.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.62 * e))
	# Portrait (slides up from below).
	var slide: float = (1.0 - e) * 90.0
	var pr: Rect2 = Rect2(off + PORTRAIT.position + Vector2(-slide * 0.6, slide), PORTRAIT.size)
	if _portrait != null:
		UnderworldTheme.draw_texture_fit(self, _portrait, pr, true, Color(1.0, 1.0, 1.0, e))
	else:
		UnderworldTheme.draw_portrait_bust(self, _speaker_id, pr, _accent, _t, true)
	# Parchment box.
	var box: Rect2 = Rect2(off + BOX.position + Vector2(0.0, slide * 0.4), BOX.size)
	UnderworldTheme.draw_parchment_frame(self, box, _accent, hash(_speaker_id) & 1023)
	# Ornate gold corner filigree (sits over the double gold rim) + crimson laurel accent at the foot.
	UnderworldTheme.draw_corner_filigree(self, box.grow(-16.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD, e), 40.0)
	var foot_c: Vector2 = Vector2(box.get_center().x, box.end.y + 10.0)
	UnderworldTheme.draw_laurel(self, foot_c + Vector2(-16.0, 0.0), 120.0 * e, PI - 0.08, 6, UnderworldTheme.BLOOD.lightened(0.25), UnderworldTheme.CRIMSON_BRIGHT, true)
	UnderworldTheme.draw_laurel(self, foot_c + Vector2(16.0, 0.0), 120.0 * e, 0.08, 6, UnderworldTheme.BLOOD.lightened(0.25), UnderworldTheme.CRIMSON_BRIGHT, false)
	UnderworldTheme.draw_diamond(self, foot_c, Vector2(9.0, 11.0), UnderworldTheme.CRIMSON, UnderworldTheme.GOLD_BRIGHT, 2.0)
	# Ink speed-lines along the top rim (reference detail).
	for k: int in range(4):
		var lx: float = box.position.x + 470.0 + float(k) * 110.0
		draw_line(Vector2(lx, box.position.y - 14.0 - float(k % 2) * 6.0), Vector2(lx + 150.0, box.position.y - 14.0 - float(k % 2) * 6.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.8), 3.0, true)
	# Crimson laurel rising behind the plaque.
	var lb: Vector2 = off + Vector2(PLAQUE.position.x + 4.0, PLAQUE.end.y - 6.0) + Vector2(0.0, slide * 0.4)
	UnderworldTheme.draw_laurel(self, lb + Vector2(-4.0, 0.0), 230.0 * (0.6 + 0.4 * e), -PI * 0.5 - 0.7, 7, UnderworldTheme.BLOOD.lightened(0.2), UnderworldTheme.EMBER, false)
	UnderworldTheme.draw_laurel(self, lb + Vector2(12.0, 0.0), 190.0 * (0.6 + 0.4 * e), -PI * 0.5 - 0.25, 6, UnderworldTheme.CRIMSON, UnderworldTheme.AMBER, true)
	UnderworldTheme.draw_laurel(self, lb + Vector2(30.0, 4.0), 150.0 * (0.6 + 0.4 * e), -PI * 0.5 + 0.12, 5, UnderworldTheme.CRIMSON_BRIGHT, UnderworldTheme.GOLD_BRIGHT, false)
	# Tilted speaker plaque.
	var pc: Vector2 = off + PLAQUE.get_center() + Vector2(0.0, slide * 0.4)
	draw_set_transform(pc, deg_to_rad(-1.2), Vector2.ONE)
	var pl: Rect2 = Rect2(-PLAQUE.size * 0.5, PLAQUE.size)
	draw_rect(Rect2(pl.position + Vector2(8.0, 10.0), pl.size), Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(pl.grow(6.0), UnderworldTheme.INK)
	draw_rect(pl.grow(3.0), UnderworldTheme.GOLD)
	UnderworldTheme.draw_quad_gradient(self, pl, UnderworldTheme.PLAQUE.lightened(0.06), UnderworldTheme.PLAQUE.darkened(0.3))
	draw_rect(pl.grow(-6.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.6), false, 1.5)
	# Gold rail extending right (plaque sits on the box's top rail in the plates).
	draw_rect(Rect2(Vector2(pl.end.x + 3.0, pl.position.y + 18.0), Vector2(BOX.end.x - PLAQUE.end.x - 40.0, 8.0)), UnderworldTheme.INK)
	draw_rect(Rect2(Vector2(pl.end.x + 3.0, pl.position.y + 20.0), Vector2(BOX.end.x - PLAQUE.end.x - 40.0, 4.0)), UnderworldTheme.GOLD_DIM)
	var nf: Font = UnderworldTheme.display_font()
	var name_size: int = 46
	while name_size > 26 and nf.get_string_size(_speaker_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, name_size).x > pl.size.x - 40.0:
		name_size -= 2
	UnderworldTheme.draw_text_centered(self, nf, Vector2(0.0, -16.0), _speaker_name.to_upper(), name_size, UnderworldTheme.BONE, 6, UnderworldTheme.INK)
	if not _subtitle.is_empty():
		var sf: Font = UnderworldTheme.display_font()
		var sub_size: int = 24
		while sub_size > 14 and sf.get_string_size(_subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sub_size).x > pl.size.x - 30.0:
			sub_size -= 1
		UnderworldTheme.draw_text_centered(self, sf, Vector2(0.0, 30.0), _subtitle, sub_size, SPEAKER_SUBTITLE_COLOR, 4, UnderworldTheme.INK)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Continue indicator (Hades-style): pulsing gold diamond gem carrying a subtle [E] glyph,
	# seated in the parchment's bottom-right corner once the line has fully revealed.
	if _line_complete():
		_draw_continue_gem(Vector2(box.end.x - 80.0, box.end.y - 58.0))


func _draw_continue_gem(c: Vector2) -> void:
	var pop: float = clampf(maxf(_continue_t, 0.0) / 0.18, 0.0, 1.0)
	var ease_in: float = 1.0 - pow(1.0 - pop, 3.0)
	var pulse: float = 0.5 + 0.5 * sin(_t * 4.2)
	var bob: float = sin(_t * 4.2 - 0.6) * 2.5
	var p: Vector2 = c + Vector2(0.0, bob + (1.0 - ease_in) * 10.0)
	var hh: float = (19.0 + 1.5 * pulse) * (0.6 + 0.4 * ease_in)
	var a: float = ease_in
	# Warm breathing halo + drop shadow on the parchment.
	UnderworldTheme.draw_radial_glow(self, p, hh * 2.3, UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, (0.22 + 0.22 * pulse) * a), 8)
	UnderworldTheme.draw_diamond(self, p + Vector2(2.0, 4.0), Vector2(hh + 4.0, hh + 4.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.35 * a), UnderworldTheme.INK, 0.0)
	# Gilded diamond: ink rim, bright gold frame, deep obsidian-gold face with a lit facet.
	UnderworldTheme.draw_diamond(self, p, Vector2(hh + 3.0, hh + 3.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, a), UnderworldTheme.INK, 0.0)
	UnderworldTheme.draw_diamond(self, p, Vector2(hh, hh), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP.lerp(UnderworldTheme.OBSIDIAN, 0.35), a), UnderworldTheme.with_alpha(UnderworldTheme.GOLD.lerp(UnderworldTheme.GOLD_BRIGHT, pulse), a), 2.5)
	draw_primitive(PackedVector2Array([p + Vector2(0.0, -hh + 3.0), p, p + Vector2(-hh + 3.0, 0.0)]), PackedColorArray([UnderworldTheme.with_alpha(Color.WHITE, 0.22 * a), UnderworldTheme.with_alpha(Color.WHITE, 0.0), UnderworldTheme.with_alpha(Color.WHITE, 0.08 * a)]), PackedVector2Array())
	UnderworldTheme.draw_text_centered(self, UnderworldTheme.display_font(), p + Vector2(0.0, 1.0), "E", 19, UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT.lerp(Color.WHITE, 0.3 + 0.3 * pulse), a), 3, UnderworldTheme.with_alpha(UnderworldTheme.INK, a))
	# More lines queued: a small gold chevron-pip beneath; last line: a tiny crimson seal.
	var more: bool = _line_idx < _lines.size() - 1
	var pip_c: Vector2 = p + Vector2(0.0, hh + 11.0)
	if more:
		UnderworldTheme.draw_diamond(self, pip_c, Vector2(4.5, 5.5), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, a), UnderworldTheme.INK, 1.0)
	else:
		UnderworldTheme.draw_diamond(self, pip_c, Vector2(4.5, 5.5), UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, a), UnderworldTheme.INK, 1.0)


func _draw_bark() -> void:
	var life: float = _bark_time / BARK_DURATION
	var a: float = clampf(minf(_bark_time * 6.0, (1.0 - life) * 6.0), 0.0, 1.0)
	if a <= 0.0:
		return
	var f: Font = UnderworldTheme.body_font()
	var fs: int = 26
	while fs > 17 and f.get_string_size(_bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x > 600.0:
		fs -= 1
	var tw: float = f.get_string_size(_bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	var nw: float = UnderworldTheme.display_font().get_string_size(_bark_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22).x
	var strip_w: float = maxf(280.0, maxf(tw, nw) + 96.0)
	var strip: Rect2 = Rect2(Vector2(size.x - 40.0 - strip_w, 150.0), Vector2(strip_w, 96.0))
	if _bark_left:
		strip.position = Vector2(_stage.position.x + 120.0, size.y - 250.0)
	strip.position.x += (1.0 - a) * (-60.0 if _bark_left else 60.0)
	var col_a: float = a
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var bg: Color = UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.92 * col_a)
	UnderworldTheme.draw_ornate_frame(self, strip, bg, UnderworldTheme.with_alpha(UnderworldTheme.GOLD, col_a), 12.0, 2.0, false)
	UnderworldTheme.draw_quad_hgradient(self, strip.grow(-6.0), UnderworldTheme.with_alpha(_bark_accent, 0.22 * col_a), UnderworldTheme.with_alpha(_bark_accent, 0.0))
	var pc: Vector2 = Vector2(strip.position.x - 14.0, strip.get_center().y)
	UnderworldTheme.draw_bevel_diamond(self, pc, 56.0, UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN_MID, col_a), UnderworldTheme.with_alpha(_bark_accent, col_a), 0.3 * col_a)
	if _bark_portrait != null:
		UnderworldTheme.draw_texture_fit(self, _bark_portrait, Rect2(pc - Vector2(40.0, 40.0), Vector2(80.0, 80.0)), false, Color(1.0, 1.0, 1.0, col_a))
	else:
		UnderworldTheme.draw_emblem(self, _bark_speaker, pc, 28.0, UnderworldTheme.with_alpha(_bark_accent, col_a), true)
	var nf: Font = UnderworldTheme.display_font()
	draw_string_outline(nf, strip.position + Vector2(60.0, 34.0), _bark_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, 4, UnderworldTheme.with_alpha(UnderworldTheme.INK, col_a))
	draw_string(nf, strip.position + Vector2(60.0, 34.0), _bark_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, UnderworldTheme.with_alpha(_bark_accent.lightened(0.2), col_a))
	draw_string_outline(f, strip.position + Vector2(60.0, 72.0), _bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 5, UnderworldTheme.with_alpha(UnderworldTheme.INK, col_a))
	draw_string(f, strip.position + Vector2(60.0, 72.0), _bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, UnderworldTheme.with_alpha(UnderworldTheme.BONE, col_a))
