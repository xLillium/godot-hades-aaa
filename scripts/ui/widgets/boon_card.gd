class_name BoonCard
extends Control

## One ornate Boon choice card: rarity-framed diamond icon, rarity-tinted title, slot/rarity tags,
## description and live "Current -> New" stat comparison. Focusable for pad/keyboard.
## Standard god boons show their distinct HD slot icon (broadsword / crescents / winged sandal /
## bloodstone / sunburst crown / laurel gauntlet) seated in a god-accent crest; Duos keep the
## Duo crest. Offers that replace an equipped core-slot boon carry a full-width, never-truncated
## "Replaces <name>" line just above the stat comparison; the header corner holds only SLOT + RARITY.

signal chosen(index: int)

const CARD_SIZE: Vector2 = Vector2(1090.0, 206.0)
## Warm ivory (#fbf6eb) card copy.
const DESC_COLOR: Color = Color(0.984, 0.965, 0.922, 1.0)
const DESC_SIZE: int = 29
## Fallback size when the copy cannot be balanced over two lines at DESC_SIZE.
const DESC_SIZE_MIN: int = 27
## Description box width (card-local): +24px wider than R3 so two-line copy breaks naturally.
const DESC_W: float = CARD_SIZE.x - 224.0
## Fixed stat-comparison columns (card-local x) so "Label: from -> to" lines up on every card.
const STAT_X: float = 208.0
const STAT_FROM_X: float = 208.0 + 236.0
const STAT_FROM_W: float = 86.0
const POM_PREFIX_W: float = 168.0
## Warm gold-amber (#ffc46e) "Replaces <name>" line, seated just above the stat comparison row.
const REPLACE_COLOR: Color = Color(1.0, 0.769, 0.431, 1.0)
const REPLACE_FS: int = 21
## Card-local baselines used when a Replaces line is shown (stat row drops 5px to make room);
## the Replaces line rides higher under one-line copy, lower under two-line copy.
const REPLACE_BASELINE_Y: float = 139.0
const REPLACE_BASELINE_Y_2L: float = 147.0
const REPLACE_STAT_Y: float = 177.0
const CORE_SLOTS: Array[String] = ["attack", "special", "dash", "cast", "call"]
## DUO BOON pill: deep obsidian fill, prismatic cyan-gold rim, crisp bright text.
const DUO_FILL: Color = Color(0.043, 0.055, 0.086, 1.0) # #0b0e16
const DUO_RIM: Color = Color(0.431, 1.0, 0.918, 1.0) # #6effea
## Focused cards slide the slab FOCUS_SLIDE px left; the text column counter-slides so every title,
## description and stat row stays on one razor-straight vertical reading line across all cards.
const FOCUS_SLIDE: float = 18.0
const TEXT_X: float = 208.0

var index: int = 0
var boon: Resource = null
var rarity: String = "Common"
var level: int = 1
var mode: String = "offer" # offer | pom
var current_entry: Dictionary = {}
var base_x: float = 0.0

var _hot: float = 0.0
var _phase: float = 0.0
var _flash: float = 0.0
var _icon: Texture2D = null
var _slot_icon: bool = false
var _duo: bool = false
var _exchange_name: String = ""
var _accent: Color = UnderworldTheme.GOLD
var _rarity_col: Color = UnderworldTheme.BONE
var _lines: Array[Dictionary] = []
var _name_label: Label = null
var _desc_label: Label = null
var _t: float = 0.0


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE


func _ready() -> void:
	_name_label = Label.new()
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.position = Vector2(TEXT_X, 20.0)
	_name_label.size = Vector2(560.0, 50.0)
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_name_label)
	_desc_label = Label.new()
	_desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_label.position = Vector2(TEXT_X, 64.0)
	_desc_label.size = Vector2(DESC_W, 90.0)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.max_lines_visible = 2
	_desc_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_desc_label.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.body_medium_font(), DESC_SIZE, DESC_COLOR, 4, UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.9))
	_desc_label.label_settings.line_spacing = 1.0
	add_child(_desc_label)
	mouse_entered.connect(_on_mouse_entered)
	focus_entered.connect(_on_focus_entered)


func setup(card_index: int, offer: Dictionary, card_mode: String) -> void:
	index = card_index
	mode = card_mode
	boon = offer.get("boon") as Resource
	rarity = String(offer.get("rarity", "Common"))
	level = int(offer.get("level", 1))
	_accent = BoonPresenter.accent(boon)
	_duo = BoonPresenter.is_duo(boon)
	if _duo:
		rarity = "Duo"
	_rarity_col = UnderworldTheme.rarity_color(rarity)
	if _duo:
		# Softened emerald-slate Duo palette (no neon-green wash next to a gold portrait).
		_accent = UnderworldTheme.DUO_SOFT_ACCENT
		_rarity_col = UnderworldTheme.DUO_SOFT_RIM
	_icon = null
	_slot_icon = false
	if BoonPresenter.is_duo(boon):
		_icon = BoonPresenter.icon_texture(boon)
		if _icon == null:
			_icon = UnderworldTheme.crest_texture("duo")
	else:
		# Distinct silhouette per slot so no two god boons share the same crest on screen; passives
		# use one of three crests (gauntlet / owl / scales), de-duplicated per offer by BoonModal.
		var slot_id: String = BoonPresenter.slot(boon)
		if slot_id == "passive":
			slot_id = String(offer.get("passive_icon", BoonPresenter.passive_icon_id(boon)))
		_icon = UnderworldTheme.slot_icon_texture(slot_id)
		_slot_icon = _icon != null
		if _icon == null:
			_icon = BoonPresenter.icon_texture(boon)
	current_entry = {}
	_exchange_name = ""
	if mode == "offer":
		var s: String = BoonPresenter.slot(boon)
		if s in CORE_SLOTS:
			current_entry = RunManager.get_slot_boon(s)
		var cur_boon: Resource = current_entry.get("boon") as Resource if not current_entry.is_empty() else null
		if cur_boon != null and cur_boon != boon and BoonPresenter.str_field(cur_boon, "boon_id", "a") != BoonPresenter.str_field(boon, "boon_id", "b"):
			_exchange_name = BoonPresenter.display_name(cur_boon)
		_lines = BoonPresenter.comparison_lines(cur_boon, String(current_entry.get("rarity", "Common")), int(current_entry.get("level", 1)), boon, rarity, 1)
	else:
		_lines = BoonPresenter.comparison_lines(boon, rarity, level, boon, rarity, level + 1)
	if _name_label != null:
		_apply_labels()
	queue_redraw()


func _apply_labels() -> void:
	_name_label.text = BoonPresenter.display_name(boon)
	# Title tint strictly from rarity (Common ivory / Rare sky / Epic lavender / Heroic rose / Duo
	# pale mint-ivory), identical whether focused or not.
	_name_label.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.display_font(), 34, UnderworldTheme.rarity_title_color(rarity), 5, UnderworldTheme.INK)
	var desc: String = BoonPresenter.str_field(boon, "description", "A blessing whispered from Olympus.").replace("\n", " ").strip_edges()
	# Largest size whose copy balances cleanly over <= 2 lines (no orphan, no ellipsis).
	var fs: int = DESC_SIZE
	var wrapped: String = _balanced_wrap(desc, fs)
	while fs > DESC_SIZE_MIN and wrapped.is_empty():
		fs -= 1
		wrapped = _balanced_wrap(desc, fs)
	_desc_label.label_settings.font_size = fs
	_desc_label.text = wrapped if not wrapped.is_empty() else desc


func _balanced_wrap(text: String, fs: int = DESC_SIZE) -> String:
	## Two-line copy is split at the word boundary that best balances both lines, so a card never
	## ends on a lone orphan word ("lasts."). Single-line copy is returned untouched. Returns ""
	## when the copy cannot fit in two lines at `fs`.
	var f: Font = UnderworldTheme.body_medium_font()
	var limit: float = DESC_W - 10.0
	if f == null or f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x <= limit:
		return text
	var words: PackedStringArray = text.split(" ", false)
	if words.size() < 4:
		return text
	var best: int = -1
	var best_w: float = INF
	for i: int in range(2, words.size() - 1):
		var a: String = " ".join(words.slice(0, i))
		var b: String = " ".join(words.slice(i))
		var wa: float = f.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
		var wb: float = f.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
		if wa > limit or wb > limit:
			continue
		var worst: float = maxf(wa, wb)
		if worst < best_w:
			best_w = worst
			best = i
	if best < 0:
		return ""
	return " ".join(words.slice(0, best)) + "\n" + " ".join(words.slice(best))


func flash_selected() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	_t += delta
	var target: float = 1.0 if has_focus() else 0.0
	_hot = move_toward(_hot, target, delta * 8.0)
	_phase += delta * 0.42
	_flash = move_toward(_flash, 0.0, delta * 2.2)
	var slide: float = FOCUS_SLIDE * _ease(_hot)
	position.x = base_x - slide
	# Counter-slide the text column so titles keep the exact same screen x when focus changes.
	if _name_label != null:
		_name_label.position.x = TEXT_X + slide
		_desc_label.position.x = TEXT_X + slide
	queue_redraw()


func _ease(v: float) -> float:
	return 1.0 - pow(1.0 - v, 3.0)


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	var hot: float = _ease(_hot)
	var col_x: float = TEXT_X + FOCUS_SLIDE * hot
	# Focus glow behind the slab.
	if hot > 0.01:
		UnderworldTheme.draw_radial_glow(self, Vector2(110.0, r.size.y * 0.5), 210.0, UnderworldTheme.with_alpha(_rarity_col, 0.55 * hot), 8)
	var fill: Color = UnderworldTheme.OBSIDIAN.lerp(Color(0.13, 0.085, 0.075, 1.0), hot)
	var trim: Color = UnderworldTheme.GOLD_DIM.lerp(UnderworldTheme.GOLD_BRIGHT, hot)
	var wash_a: float = 0.13 + 0.12 * hot
	if _duo:
		# Deep emerald-slate obsidian slab, teal-gold filigree trim, gentler wash.
		fill = UnderworldTheme.DUO_SLATE.lerp(Color(0.07, 0.11, 0.1, 1.0), hot)
		trim = UnderworldTheme.GOLD_DIM.lerp(UnderworldTheme.DUO_SOFT_RIM, 0.35).lerp(UnderworldTheme.GOLD_BRIGHT, hot)
		wash_a = 0.085 + 0.08 * hot
	UnderworldTheme.draw_ornate_frame(self, r, UnderworldTheme.with_alpha(fill, 0.97), trim, 18.0, 2.5 + hot, true)
	# God-tinted wash from the icon side.
	UnderworldTheme.draw_quad_hgradient(self, Rect2(8.0, 8.0, r.size.x * 0.55, r.size.y - 16.0), UnderworldTheme.with_alpha(_accent, wash_a), UnderworldTheme.with_alpha(_accent, 0.0))
	# Greek-key trim strip along the bottom edge.
	UnderworldTheme.draw_greek_key(self, Rect2(208.0, r.size.y - 20.0, r.size.x - 248.0, 11.0), UnderworldTheme.with_alpha(trim, 0.35 + 0.25 * hot), 1.3)
	# Icon diamond with rarity frame.
	var ic: Vector2 = Vector2(108.0, r.size.y * 0.5)
	var half: float = 72.0 + 4.0 * hot
	UnderworldTheme.draw_bevel_diamond(self, ic, half, Color(0.06, 0.05, 0.07, 1.0).lerp(_accent.darkened(0.7), 0.6), _rarity_col, 0.25 + 0.35 * hot)
	if _icon != null and _slot_icon:
		# God-accent crest: accent halo + inner accent/gold diamond rim, so Athena's olive-gold or
		# Zeus' electric gold still frames the slot silhouette.
		UnderworldTheme.draw_radial_glow(self, ic, half * 0.95, UnderworldTheme.with_alpha(_accent, 0.38 + 0.2 * hot), 8)
		UnderworldTheme.draw_diamond(self, ic, Vector2(half, half) * 0.80, UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.0), _accent.lerp(UnderworldTheme.GOLD_BRIGHT, 0.35), 2.0)
		var slot_r: Rect2 = Rect2(ic - Vector2(half, half) * 0.78, Vector2(half, half) * 1.56)
		UnderworldTheme.draw_texture_fit(self, _icon, slot_r, false)
	elif _icon != null:
		var icon_r: Rect2 = Rect2(ic - Vector2(half, half) * 0.72, Vector2(half, half) * 1.44)
		UnderworldTheme.draw_texture_fit(self, _icon, icon_r, false)
	else:
		UnderworldTheme.draw_emblem(self, UnderworldTheme.emblem_for_slot(BoonPresenter.slot(boon), BoonPresenter.god_id(boon)), ic, half * 0.5, _accent, true)
	# Rarity gems at the diamond's foot.
	var gems: int = maxi(1, UnderworldTheme.RARITY_ORDER.find(rarity) + 1)
	gems = mini(gems, 5)
	for g: int in range(gems):
		var gx: float = ic.x + (float(g) - float(gems - 1) * 0.5) * 15.0
		UnderworldTheme.draw_diamond(self, Vector2(gx, ic.y + half + 12.0), Vector2(5.0, 6.5), _rarity_col, UnderworldTheme.INK, 1.5)
	# Top-right tags (reserved for SLOT + RARITY only): one prismatic DUO BOON badge for Duos,
	# else slot pill + rarity word.
	var body: Font = UnderworldTheme.display_font()
	if rarity == "Duo" or BoonPresenter.is_duo(boon):
		_draw_duo_badge(body, r)
	else:
		var rarity_text: String = rarity.to_upper()
		var rw: float = body.get_string_size(rarity_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22).x
		var rx: float = r.size.x - 36.0 - rw
		draw_string_outline(body, Vector2(rx, 46.0), rarity_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, 5, UnderworldTheme.INK)
		draw_string(body, Vector2(rx, 46.0), rarity_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, UnderworldTheme.rarity_text_color(rarity))
		var slot_text: String = UnderworldTheme.slot_label(BoonPresenter.slot(boon))
		var sw: float = body.get_string_size(slot_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17).x
		var pill: Rect2 = Rect2(rx - sw - 44.0, 25.0, sw + 26.0, 28.0)
		draw_colored_polygon(UnderworldTheme.chamfer_points(pill, 8.0), UnderworldTheme.with_alpha(_accent.darkened(0.55), 0.95))
		draw_polyline(UnderworldTheme.closed(UnderworldTheme.chamfer_points(pill, 8.0)), _accent, 1.5, true)
		draw_string(body, Vector2(pill.position.x + 13.0, pill.position.y + 21.0), slot_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17, UnderworldTheme.IVORY)
	# Stat comparison row (with the full "Replaces <name>" line seated directly above it).
	if not _exchange_name.is_empty():
		var two_line: bool = _desc_label != null and _desc_label.get_line_count() > 1
		_draw_replaces_line(REPLACE_BASELINE_Y_2L if two_line else REPLACE_BASELINE_Y, col_x)
		_draw_stat_row(Vector2(col_x, REPLACE_STAT_Y))
	else:
		_draw_stat_row(Vector2(col_x, r.size.y - 34.0))
	# Shimmer + selection flash.
	if hot > 0.01:
		UnderworldTheme.draw_shimmer(self, r.grow(-10.0), _phase, UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, 0.10 * hot), 140.0)
		var pip_y: float = r.size.y * 0.5
		var bob: float = sin(_t * 6.0) * 4.0
		UnderworldTheme.draw_diamond(self, Vector2(r.size.x + 26.0 + bob, pip_y), Vector2(11.0, 15.0) * hot, UnderworldTheme.GOLD_BRIGHT, UnderworldTheme.INK, 2.0)
	if _flash > 0.01:
		draw_colored_polygon(UnderworldTheme.chamfer_points(r, 18.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, 0.45 * _flash))


func _draw_replaces_line(baseline: float, x0: float = TEXT_X) -> void:
	## Crisp warm gold-amber "Replaces <Full Boon Name>" with a small swap glyph, spanning the full
	## text column so the name is never ellipsized (it only shrinks in the pathological case).
	var f: Font = UnderworldTheme.body_font()
	var text: String = "Replaces %s" % _exchange_name
	var text_x: float = x0 + 30.0
	var room: float = size.x - 40.0 - text_x
	var fs: int = REPLACE_FS
	var tw: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	while fs > 14 and tw > room:
		fs -= 1
		tw = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	# Twin swap chevrons (exchange arrows), inked so they read on any god wash.
	var gc: Vector2 = Vector2(x0 + 11.0, baseline - float(fs) * 0.36)
	var top_arrow: PackedVector2Array = PackedVector2Array([gc + Vector2(-7.0, -6.0), gc + Vector2(4.0, -6.0), gc + Vector2(4.0, -9.5), gc + Vector2(9.5, -4.0), gc + Vector2(4.0, 1.5), gc + Vector2(4.0, -2.0), gc + Vector2(-7.0, -2.0)])
	var bot_arrow: PackedVector2Array = PackedVector2Array([gc + Vector2(7.0, 2.0), gc + Vector2(-4.0, 2.0), gc + Vector2(-4.0, -1.5), gc + Vector2(-9.5, 4.0), gc + Vector2(-4.0, 9.5), gc + Vector2(-4.0, 6.0), gc + Vector2(7.0, 6.0)])
	draw_polyline(UnderworldTheme.closed(top_arrow), UnderworldTheme.INK, 3.0, true)
	draw_polyline(UnderworldTheme.closed(bot_arrow), UnderworldTheme.INK, 3.0, true)
	draw_colored_polygon(top_arrow, REPLACE_COLOR)
	draw_colored_polygon(bot_arrow, REPLACE_COLOR)
	draw_string_outline(f, Vector2(text_x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 4, UnderworldTheme.INK)
	draw_string(f, Vector2(text_x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, REPLACE_COLOR)


func _draw_duo_badge(font: Font, r: Rect2) -> float:
	## Single "DUO BOON" pill (never "DUO DUO"): deep obsidian fill, prismatic cyan->gold rim and
	## bright ivory text, so it pops on any god-tinted (e.g. emerald) card wash.
	var text: String = "DUO BOON"
	var fs: int = 20
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	var badge: Rect2 = Rect2(r.size.x - 36.0 - (tw + 38.0), 22.0, tw + 38.0, 34.0)
	var pts: PackedVector2Array = UnderworldTheme.chamfer_points(badge, 9.0)
	draw_colored_polygon(UnderworldTheme.chamfer_points(badge.grow(3.0), 11.0), UnderworldTheme.INK)
	draw_colored_polygon(pts, DUO_FILL)
	# Prismatic rim: cyan on the left fading to gold on the right, gently breathing.
	var shift: float = 0.5 + 0.5 * sin(_t * 1.4)
	var gold: Color = Color(1.0, 0.878, 0.478, 1.0)
	var rim: PackedVector2Array = UnderworldTheme.closed(pts)
	var rim_cols: PackedColorArray = PackedColorArray()
	for p: Vector2 in rim:
		var k: float = clampf((p.x - badge.position.x) / badge.size.x, 0.0, 1.0)
		rim_cols.append(DUO_RIM.lerp(gold, clampf(k + (shift - 0.5) * 0.3, 0.0, 1.0)))
	draw_polyline_colors(rim, rim_cols, 2.2, true)
	UnderworldTheme.draw_text_centered(self, font, badge.get_center() + Vector2(0.0, 1.0), text, fs, Color(0.97, 1.0, 0.98, 1.0), 3, UnderworldTheme.INK)
	return badge.position.x


func _draw_stat_row(origin: Vector2) -> void:
	## Fixed-column layout so the comparison reads in one straight line down all three cards:
	## [pom prefix] | Label: | from (right-aligned) | arrow | to.
	var f: Font = UnderworldTheme.body_font()
	var x: float = origin.x
	var y: float = origin.y
	var fs: int = 25
	var col_shift: float = 0.0
	if mode == "pom":
		var lv_text: String = "Lv.%d" % level
		var px: float = _seg(f, x, y, lv_text, fs, UnderworldTheme.BONE.darkened(0.1))
		px = _arrow(px + 10.0, y - 8.0)
		_seg(f, px + 8.0, y, "Lv.%d" % (level + 1), fs, UnderworldTheme.STAT_UP)
		col_shift = POM_PREFIX_W
		x += col_shift
	if _lines.is_empty():
		if mode == "offer":
			_seg(f, x, y, "A unique blessing — no direct stat to compare.", fs - 1, UnderworldTheme.with_alpha(DESC_COLOR, 0.86))
		return
	var shown: int = 0
	var block_x: float = x
	for line: Dictionary in _lines:
		if shown >= 2:
			break
		var label_text: String = String(line.get("label", "")) + ":"
		if bool(line.get("toggle", false)):
			# Boolean grant: one crisp unclipped "Deflect: Enabled" — no blank from/arrow columns.
			var lbl_end: float = _seg(f, block_x, y, label_text, fs, UnderworldTheme.GOLD_BRIGHT, true)
			x = _seg(f, lbl_end + 12.0, y, String(line.get("to", "Enabled")), fs, UnderworldTheme.STAT_UP, true)
			x += 40.0
			block_x = x
			shown += 1
			continue
		var label_end: float = _seg(f, block_x, y, label_text, fs, UnderworldTheme.GOLD_BRIGHT)
		# Fixed column only for the first block (aligns across cards); later blocks pack tightly.
		var col_x: float = block_x + (STAT_FROM_X - STAT_X) if shown == 0 else label_end + 12.0
		var from_x: float = maxf(label_end + 12.0, col_x)
		var from_text: String = String(line.get("from", BoonPresenter.zero_baseline(String(line.get("to", "")))))
		var from_w: float = f.get_string_size(from_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
		var from_right: float = from_x + maxf(STAT_FROM_W, from_w)
		_seg(f, from_right - from_w, y, from_text, fs, UnderworldTheme.with_alpha(DESC_COLOR, 0.72))
		x = _arrow(from_right + 12.0, y - 8.0)
		var tone: String = BoonPresenter.stat_tone(line)
		var to_col: Color = UnderworldTheme.STAT_UP
		if tone == "lower":
			to_col = UnderworldTheme.STAT_LOWER
		elif tone == "decrease":
			to_col = UnderworldTheme.STAT_DOWN
		x = _seg(f, x + 10.0, y, String(line.get("to", "")), fs, to_col)
		if tone == "lower":
			# Positive value, but below what you carry: warm coral-amber value + small down chevron.
			x = _down_chevron(x + 6.0, y - 9.0)
		x += 40.0
		block_x = x
		shown += 1


func _down_chevron(x: float, y: float) -> float:
	var pts: PackedVector2Array = PackedVector2Array([Vector2(x, y - 4.0), Vector2(x + 12.0, y - 4.0), Vector2(x + 6.0, y + 5.0)])
	draw_colored_polygon(pts, UnderworldTheme.STAT_LOWER)
	draw_polyline(UnderworldTheme.closed(pts), UnderworldTheme.INK, 1.2, true)
	return x + 12.0


func _arrow(x: float, y: float) -> float:
	var pts: PackedVector2Array = PackedVector2Array([Vector2(x, y - 3.0), Vector2(x + 14.0, y - 3.0), Vector2(x + 14.0, y - 9.0), Vector2(x + 26.0, y), Vector2(x + 14.0, y + 9.0), Vector2(x + 14.0, y + 3.0), Vector2(x, y + 3.0)])
	draw_colored_polygon(pts, UnderworldTheme.GOLD)
	draw_polyline(UnderworldTheme.closed(pts), UnderworldTheme.INK, 1.5, true)
	return x + 26.0


func _seg(f: Font, x: float, y: float, text: String, fs: int, color: Color, must_show: bool = false) -> float:
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	if x + w > size.x - 24.0:
		if not must_show:
			return x
		# Never silently drop a required value: shrink it to fit the remaining card width.
		var room: float = size.x - 24.0 - x
		if room < 24.0:
			return x
		fs = maxi(14, int(floor(float(fs) * room / maxf(w, 1.0))))
		w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	draw_string_outline(f, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 4, UnderworldTheme.INK)
	draw_string(f, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, color)
	return x + w


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			chosen.emit(index)
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		accept_event()
		chosen.emit(index)


func _on_mouse_entered() -> void:
	grab_focus()


func _on_focus_entered() -> void:
	EventBus.sfx_requested.emit("ui_hover", Vector2.ZERO, 0.06)
