extends UnderworldModal

## Victory / Defeat run summary: monumental verdict banner, parchment ledger of run stats
## (count-up animation), obsidian build panel listing equipped Boons, next-step buttons.

signal descend_again_requested()
signal return_to_hub_requested()

const LEDGER: Rect2 = Rect2(130.0, 290.0, 760.0, 560.0)
const BUILD: Rect2 = Rect2(960.0, 272.0, 830.0, 624.0)
const BUILD_LIST_TOP: float = 112.0
const BUILD_LIST_BOTTOM_PAD: float = 30.0
const ROW_SEP: int = 4
const ROW_MIN_H: float = 52.0
const ROW_MAX_H: float = 62.0
## ARSENAL & ASPECT footer bar at the foot of the FINAL BUILD panel (shown when the blessings
## still fit above it at >= ROW_MIN_H rows; a huge build gets the full list height instead).
const FOOTER_H: float = 96.0
const FOOTER_PAD: float = 24.0
const FOOTER_GAP: float = 14.0
## Weathering cracks stay inside this outer parchment band: never across ledger text.
const LEDGER_CRACK_MARGIN: float = 26.0

var victory: bool = false
var summary: Dictionary = {}
var _stats: Array[Dictionary] = []
var _count: float = 0.0
var _again_btn: UnderworldButton = null
var _hub_btn: UnderworldButton = null
var _scroll: ScrollContainer = null
var _list: VBoxContainer = null
var _show_footer: bool = true


func _build() -> void:
	cancel_closes = false
	input_lock_sec = 0.6
	backdrop_color = Color(0.02, 0.012, 0.02, 0.9)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	place(_scroll, BUILD.position + Vector2(30.0, BUILD_LIST_TOP), Vector2(BUILD.size.x - 60.0, BUILD.size.y - BUILD_LIST_TOP - BUILD_LIST_BOTTOM_PAD))
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", ROW_SEP)
	_scroll.add_child(_list)
	_again_btn = UnderworldButton.new()
	_again_btn.text = "DESCEND AGAIN"
	place(_again_btn, Vector2(STAGE_SIZE.x * 0.5 - 470.0, 930.0), Vector2(440.0, 66.0))
	_hub_btn = UnderworldButton.new()
	_hub_btn.text = "RETURN TO THE HOUSE"
	place(_hub_btn, Vector2(STAGE_SIZE.x * 0.5 + 30.0, 930.0), Vector2(440.0, 66.0))
	_again_btn.pressed.connect(_on_again)
	_hub_btn.pressed.connect(_on_hub)
	_again_btn.focus_neighbor_right = _again_btn.get_path_to(_hub_btn)
	_again_btn.focus_neighbor_left = _again_btn.get_path_to(_hub_btn)
	_hub_btn.focus_neighbor_left = _hub_btn.get_path_to(_again_btn)
	_hub_btn.focus_neighbor_right = _hub_btn.get_path_to(_again_btn)
	_again_btn.focus_neighbor_top = _again_btn.get_path_to(_again_btn)
	_again_btn.focus_neighbor_bottom = _again_btn.get_path_to(_again_btn)
	_hub_btn.focus_neighbor_top = _hub_btn.get_path_to(_hub_btn)
	_hub_btn.focus_neighbor_bottom = _hub_btn.get_path_to(_hub_btn)


func open_summary(is_victory: bool, run_summary: Dictionary) -> void:
	victory = is_victory
	summary = run_summary.duplicate(true)
	_count = 0.0
	var dur: float = float(summary.get("duration_sec", 0.0))
	_stats = [
		{"label": "Time", "value": dur, "fmt": "time"},
		{"label": "Chamber Reached", "value": float(summary.get("chamber_reached", 1)), "fmt": "roman"},
		{"label": "Rooms Cleared", "value": float(summary.get("rooms_cleared", 0)), "fmt": "int"},
		{"label": "Foes Slain", "value": float(summary.get("total_kills", 0)), "fmt": "int"},
		{"label": "Damage Dealt", "value": float(summary.get("total_damage", 0)), "fmt": "int"},
		{"label": "Critical Hits", "value": float(summary.get("crits_landed", 0)), "fmt": "int"},
		{"label": "Wall Slams", "value": float(summary.get("wall_slams", 0)), "fmt": "int"},
		{"label": "Deflects", "value": float(summary.get("deflects", 0)), "fmt": "int"},
		{"label": "Obols Kept", "value": float(summary.get("obols_left", 0)), "fmt": "int"},
		{"label": "Darkness Earned", "value": float(summary.get("darkness_earned", 0)), "fmt": "int"}
	]
	_rebuild_build_list()
	_hub_btn.accent = UnderworldTheme.GOLD_BRIGHT
	_again_btn.accent = UnderworldTheme.CRIMSON_BRIGHT if not victory else UnderworldTheme.GOLD_BRIGHT
	open_modal()
	EventBus.sfx_requested.emit("run_victory" if victory else "run_defeat", Vector2.ZERO, 0.0)


func _rebuild_build_list() -> void:
	for c: Node in _list.get_children():
		c.queue_free()
	var added: int = 0
	var boon_count: int = 0
	for e0: Dictionary in RunManager.active_boons:
		if e0.get("boon") is Resource:
			boon_count += 1
	# Reserve the ARSENAL & ASPECT footer whenever the build still fits above it; otherwise give
	# the list the full panel height (auto-fit rows, then scroll).
	var full_avail: float = BUILD.size.y - BUILD_LIST_TOP - BUILD_LIST_BOTTOM_PAD
	var footer_avail: float = BUILD.size.y - BUILD_LIST_TOP - FOOTER_PAD - FOOTER_H - FOOTER_GAP
	var seps: float = float(ROW_SEP * maxi(boon_count - 1, 0))
	_show_footer = float(boon_count) * ROW_MIN_H + seps <= footer_avail
	var avail: float = footer_avail if _show_footer else full_avail
	_scroll.size = Vector2(BUILD.size.x - 60.0, avail)
	var row_h: float = ROW_MAX_H
	if boon_count > 0:
		row_h = clampf(floorf((avail - seps) / float(boon_count)), ROW_MIN_H, ROW_MAX_H)
	for entry: Dictionary in RunManager.active_boons:
		if entry.get("boon") is Resource:
			var row: BoonRow = BoonRow.new()
			row.custom_minimum_size = Vector2(BUILD.size.x - 84.0, row_h)
			_list.add_child(row)
			row.setup(entry, false)
			added += 1
	if added == 0:
		var names: Array = summary.get("boons", []) as Array
		for n: Variant in names:
			var l: Label = make_label(String(n), UnderworldTheme.body_font(), 26, UnderworldTheme.BONE, 4)
			l.custom_minimum_size = Vector2(BUILD.size.x - 90.0, 44.0)
			_list.add_child(l)
			added += 1
	if added == 0:
		var none: Label = make_label("No blessings carried — a true test of mettle.", UnderworldTheme.body_medium_font(), 24, UnderworldTheme.TEXT_DIM, 0, HORIZONTAL_ALIGNMENT_CENTER)
		none.custom_minimum_size = Vector2(BUILD.size.x - 90.0, 120.0)
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_list.add_child(none)


func _focus_default() -> void:
	if is_inside_tree():
		_again_btn.grab_focus()


func _on_again() -> void:
	if not accepts_input():
		return
	descend_again_requested.emit()
	EventBus.start_new_run_requested.emit()
	close()


func _on_hub() -> void:
	if not accepts_input():
		return
	return_to_hub_requested.emit()
	EventBus.return_to_hub_requested.emit()
	close()


func _tick(delta: float) -> void:
	_count = minf(1.0, _count + delta * 0.9)


func _fmt(stat: Dictionary, k: float) -> String:
	var v: float = float(stat.get("value", 0.0)) * k
	match String(stat.get("fmt", "int")):
		"time":
			return UnderworldTheme.format_time(v)
		"roman":
			return UnderworldTheme.to_roman(maxi(1, roundi(v)))
	return UnderworldTheme.format_thousands(roundi(v))


func _draw() -> void:
	super._draw()
	var off: Vector2 = stage.position
	var accent: Color = UnderworldTheme.GOLD_BRIGHT if victory else UnderworldTheme.CRIMSON_BRIGHT
	# Smooth (band-free) warm bloom + feathered obsidian scrim behind the verdict.
	UnderworldTheme.draw_radial_glow(self, off + Vector2(960.0, 130.0), 720.0, UnderworldTheme.with_alpha(accent.lerp(UnderworldTheme.GOLD, 0.3), 0.32), 12)
	var scrim: Rect2 = Rect2(off + Vector2(360.0, 40.0), Vector2(1200.0, 200.0))
	UnderworldTheme.draw_quad_hgradient(self, Rect2(scrim.position, Vector2(scrim.size.x * 0.5, scrim.size.y)), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.0), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.5))
	UnderworldTheme.draw_quad_hgradient(self, Rect2(scrim.position + Vector2(scrim.size.x * 0.5, 0.0), Vector2(scrim.size.x * 0.5, scrim.size.y)), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.5), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.0))
	_draw_heraldic_flourish(off + Vector2(960.0, 34.0), accent)
	UnderworldTheme.draw_ember_particles(self, Rect2(off, STAGE_SIZE), _anim_t, 40, UnderworldTheme.with_alpha(accent, 0.75), 41)
	# Verdict banner.
	var tf: Font = UnderworldTheme.title_font()
	var verdict: String = "VICTORY" if victory else "SLAIN"
	var e: float = 1.0 - pow(1.0 - minf(1.0, _anim_t * 2.0), 3.0)
	var vs: int = int(lerpf(140.0, 112.0, e))
	UnderworldTheme.draw_text_centered(self, tf, off + Vector2(960.0, 120.0), verdict, vs, accent, 16)
	var sub: String = "The Obsidian Fury has fallen. The stair rises before you." if victory else _death_line()
	UnderworldTheme.draw_text_centered(self, UnderworldTheme.body_font(), off + Vector2(960.0, 202.0), sub, 30, UnderworldTheme.BONE, 6)
	UnderworldTheme.draw_laurel(self, off + Vector2(700.0, 150.0), 150.0, PI + 0.3, 6, UnderworldTheme.BLOOD.lightened(0.2) if not victory else UnderworldTheme.GOLD_DIM, accent, true)
	UnderworldTheme.draw_laurel(self, off + Vector2(1220.0, 150.0), 150.0, -0.3, 6, UnderworldTheme.BLOOD.lightened(0.2) if not victory else UnderworldTheme.GOLD_DIM, accent, false)
	UnderworldTheme.draw_filigree_rule(self, off + Vector2(960.0, 244.0), 460.0, UnderworldTheme.GOLD)
	_draw_ledger(off)
	_draw_build_panel(off)


func _draw_heraldic_flourish(c: Vector2, accent: Color) -> void:
	## Fine gold crest above the verdict: centre gem, sweeping hairlines and curled terminals.
	var gold: Color = UnderworldTheme.GOLD
	UnderworldTheme.draw_diamond(self, c, Vector2(10.0, 13.0), accent, UnderworldTheme.INK, 2.0)
	for side: float in [-1.0, 1.0]:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(13):
			var t: float = float(i) / 12.0
			pts.append(c + Vector2(side * (18.0 + 260.0 * t), 6.0 * sin(t * PI) - 4.0 * t))
		draw_polyline(pts, UnderworldTheme.INK, 4.0, true)
		draw_polyline(pts, UnderworldTheme.with_alpha(gold, 0.9), 1.8, true)
		var tip: Vector2 = pts[pts.size() - 1]
		draw_arc(tip + Vector2(side * 6.0, 4.0), 7.0, 0.0, TAU * 0.8, 14, UnderworldTheme.with_alpha(gold, 0.9), 1.6, true)
		UnderworldTheme.draw_diamond(self, c + Vector2(side * 140.0, 4.0), Vector2(4.0, 4.0), gold, UnderworldTheme.INK, 0.0)


func _death_line() -> String:
	var cause: String = String(summary.get("cause_of_death", ""))
	if cause.is_empty():
		return "The Styx drags you home. The House awaits your return."
	return "Felled by %s. The Styx drags you home." % cause


func _draw_ledger(off: Vector2) -> void:
	var p: Rect2 = Rect2(off + LEDGER.position, LEDGER.size)
	# No top-right flourish scroll here: it peeked out behind the ledger corner as a stray wing.
	# Parchment + weathering first (cracks confined to the outer 26px band); all text after.
	UnderworldTheme.draw_parchment_frame(self, p, UnderworldTheme.GOLD if victory else UnderworldTheme.CRIMSON, 13, false, LEDGER_CRACK_MARGIN)
	var df: Font = UnderworldTheme.display_font()
	# Header crest: gilded Stygian Blade aspect medallion seated on the top rim, flanked by the
	# weapon-aspect and run-attempt cartouches, so the ledger reads as finished as the build panel.
	_draw_ledger_crest(p, df)
	var bf: Font = UnderworldTheme.body_font()
	UnderworldTheme.draw_text_centered(self, df, Vector2(p.get_center().x, p.position.y + 56.0), "LEDGER OF THE DESCENT", 30, UnderworldTheme.TEXT_INK, 0)
	UnderworldTheme.draw_greek_key(self, Rect2(p.position + Vector2(40.0, 80.0), Vector2(p.size.x - 80.0, 12.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, 0.8), 1.4)
	var col_w: float = (p.size.x - 80.0) * 0.5
	var k: float = 1.0 - pow(1.0 - _count, 3.0)
	for i: int in range(_stats.size()):
		var col: int = i % 2
		var row: int = floori(float(i) / 2.0)
		var cell: Vector2 = p.position + Vector2(40.0 + float(col) * col_w, 112.0 + float(row) * 86.0)
		var st: Dictionary = _stats[i]
		draw_string(df, cell + Vector2(14.0, 22.0), String(st["label"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, UnderworldTheme.GOLD_DEEP)
		draw_string(bf, cell + Vector2(14.0, 66.0), _fmt(st, k), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 42, UnderworldTheme.TEXT_INK)
		draw_line(cell + Vector2(14.0, 78.0), cell + Vector2(col_w - 20.0, 78.0), UnderworldTheme.with_alpha(UnderworldTheme.PARCHMENT_SHADE.darkened(0.2), 0.8), 1.0)


func _attempt_number() -> int:
	if summary.has("run_number"):
		return maxi(1, int(summary.get("run_number", 1)))
	# SaveManager.record_run() runs before run_ended fires, so total_runs already counts this one.
	return maxi(1, int(SaveManager.data.get("total_runs", 1)))


func _draw_ledger_crest(p: Rect2, df: Font) -> void:
	var cx: float = p.get_center().x
	var rim_y: float = p.position.y - 8.0
	var accent: Color = UnderworldTheme.GOLD_BRIGHT if victory else UnderworldTheme.CRIMSON_BRIGHT
	var labels: Array[String] = ["STYGIAN BLADE", "ATTEMPT %s" % UnderworldTheme.to_roman(_attempt_number())]
	var fs: int = 15
	for k: int in range(2):
		var side: float = -1.0 if k == 0 else 1.0
		var text: String = labels[k]
		var tw: float = df.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
		var w: float = tw + 44.0
		var x0: float = cx - 54.0 - w if side < 0.0 else cx + 54.0
		var plate: Rect2 = Rect2(Vector2(x0, rim_y - 13.0), Vector2(w, 26.0))
		# Ribbon tails reaching back toward the medallion, then the chamfered cartouche.
		var tail_x: float = plate.end.x if side < 0.0 else plate.position.x
		draw_line(Vector2(tail_x, rim_y), Vector2(cx + side * 34.0, rim_y), UnderworldTheme.INK, 6.0)
		draw_line(Vector2(tail_x, rim_y), Vector2(cx + side * 34.0, rim_y), UnderworldTheme.GOLD, 2.0)
		var pts: PackedVector2Array = UnderworldTheme.chamfer_points(plate, 9.0)
		draw_colored_polygon(UnderworldTheme.chamfer_points(plate.grow(3.0), 11.0), UnderworldTheme.INK)
		draw_colored_polygon(pts, UnderworldTheme.OBSIDIAN)
		UnderworldTheme.draw_quad_gradient(self, Rect2(plate.position + Vector2(6.0, 2.0), Vector2(plate.size.x - 12.0, plate.size.y * 0.45)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.14), UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.0))
		draw_polyline(UnderworldTheme.closed(pts), UnderworldTheme.GOLD, 1.6, true)
		# Outer terminal gem.
		var gem_x: float = plate.position.x + 11.0 if side < 0.0 else plate.end.x - 11.0
		UnderworldTheme.draw_diamond(self, Vector2(gem_x, rim_y), Vector2(3.5, 4.5), accent, UnderworldTheme.INK, 0.0)
		var tx: float = plate.position.x + (w - tw) * 0.5 + (4.0 if side < 0.0 else -4.0)
		draw_string_outline(df, Vector2(tx, rim_y + 5.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, 3, UnderworldTheme.INK)
		draw_string(df, Vector2(tx, rim_y + 5.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, UnderworldTheme.GOLD_BRIGHT)
	UnderworldTheme.draw_weapon_crest(self, Vector2(cx, rim_y), 31.0, accent)


func _draw_build_panel(off: Vector2) -> void:
	var p: Rect2 = Rect2(off + BUILD.position, BUILD.size)
	UnderworldTheme.draw_ornate_frame(self, p, UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.97), UnderworldTheme.GOLD, 22.0, 3.0, true)
	var df: Font = UnderworldTheme.display_font()
	draw_string_outline(df, p.position + Vector2(40.0, 66.0), "FINAL BUILD", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 38, 6, UnderworldTheme.INK)
	draw_string(df, p.position + Vector2(40.0, 66.0), "FINAL BUILD", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 38, UnderworldTheme.GOLD_BRIGHT)
	var count: int = RunManager.active_boons.size()
	var tag: String = "%d BLESSINGS" % count
	var tw: float = df.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
	draw_string_outline(df, Vector2(p.end.x - 40.0 - tw, p.position.y + 62.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, 4, UnderworldTheme.INK)
	draw_string(df, Vector2(p.end.x - 40.0 - tw, p.position.y + 62.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, UnderworldTheme.NAME_IVORY)
	UnderworldTheme.draw_greek_key(self, Rect2(p.position + Vector2(40.0, 88.0), Vector2(p.size.x - 80.0, 12.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.75), 1.3)
	if _show_footer:
		_draw_arsenal_footer(p, count)


func _draw_arsenal_footer(p: Rect2, blessing_count: int) -> void:
	## Sculpted ARSENAL & ASPECT bar: gilt divider rule, bevelled obsidian slab, weapon crest and
	## three gold-label / ivory-value columns (weapon aspect, mirror, blessings).
	var df: Font = UnderworldTheme.display_font()
	var bf: Font = UnderworldTheme.body_font()
	var bar: Rect2 = Rect2(Vector2(p.position.x + 30.0, p.end.y - FOOTER_PAD - FOOTER_H), Vector2(p.size.x - 60.0, FOOTER_H))
	# Gold divider rule with a centre gem, tapering to transparent at both ends.
	var rule_y: float = bar.position.y - FOOTER_GAP * 0.5
	var cx: float = bar.get_center().x
	var g0: Color = UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.0)
	var g1: Color = UnderworldTheme.with_alpha(UnderworldTheme.GOLD, 0.85)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(Vector2(bar.position.x, rule_y - 0.75), Vector2(bar.size.x * 0.5, 1.5)), g0, g1)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(Vector2(cx, rule_y - 0.75), Vector2(bar.size.x * 0.5, 1.5)), g1, g0)
	# Bevelled slab.
	var pts: PackedVector2Array = UnderworldTheme.chamfer_points(bar, 12.0)
	draw_colored_polygon(UnderworldTheme.chamfer_points(bar.grow(3.0), 14.0), UnderworldTheme.INK)
	var top_col: Color = Color(0.11, 0.085, 0.07, 1.0)
	draw_colored_polygon(pts, UnderworldTheme.OBSIDIAN.darkened(0.35))
	UnderworldTheme.draw_quad_gradient(self, Rect2(bar.position + Vector2(8.0, 3.0), Vector2(bar.size.x - 16.0, bar.size.y * 0.55)), UnderworldTheme.with_alpha(top_col, 0.95), UnderworldTheme.with_alpha(top_col, 0.0))
	draw_polyline(UnderworldTheme.closed(pts), UnderworldTheme.GOLD_DIM, 1.6, true)
	draw_line(bar.position + Vector2(14.0, 4.0), Vector2(bar.end.x - 14.0, bar.position.y + 4.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, 0.35), 1.0)
	# Header ribbon label seated on the slab's top edge (doubles as the divider's centre jewel).
	var head: String = "ARSENAL & ASPECT"
	var hfs: int = 16
	var hw: float = df.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1.0, hfs).x
	var hp: Rect2 = Rect2(Vector2(cx - hw * 0.5 - 18.0, bar.position.y - 12.0), Vector2(hw + 36.0, 24.0))
	var hpts: PackedVector2Array = UnderworldTheme.chamfer_points(hp, 8.0)
	draw_colored_polygon(UnderworldTheme.chamfer_points(hp.grow(2.0), 9.0), UnderworldTheme.INK)
	draw_colored_polygon(hpts, UnderworldTheme.OBSIDIAN)
	draw_polyline(UnderworldTheme.closed(hpts), UnderworldTheme.GOLD, 1.4, true)
	UnderworldTheme.draw_text_centered(self, df, hp.get_center() + Vector2(0.0, 1.0), head, hfs, UnderworldTheme.GOLD_BRIGHT, 3)
	# Weapon crest medallion on the left.
	var crest_c: Vector2 = Vector2(bar.position.x + 50.0, bar.get_center().y + 4.0)
	UnderworldTheme.draw_weapon_crest(self, crest_c, 24.0, UnderworldTheme.GOLD_BRIGHT)
	# Three columns: WEAPON (wide), MIRROR, BLESSINGS, separated by thin gilt hairlines.
	var mirror_text: String = "Nyx's Shadow Active" if SaveManager.get_mirror_rank("shadow_presence") > 0 else "Unawakened"
	var cols: Array[Dictionary] = [
		{"label": "WEAPON", "value": "Stygian Blade (Aspect of Kaelen)", "w": 0.47},
		{"label": "MIRROR", "value": mirror_text, "w": 0.31},
		{"label": "BLESSINGS", "value": "%d Equipped" % blessing_count, "w": 0.22},
	]
	var x: float = crest_c.x + 46.0
	var total_w: float = bar.end.x - 18.0 - x
	var label_y: float = bar.position.y + 42.0
	var value_y: float = bar.position.y + 74.0
	for i: int in range(cols.size()):
		var c: Dictionary = cols[i]
		var cw: float = total_w * float(c["w"])
		if i > 0:
			draw_line(Vector2(x - 12.0, bar.position.y + 22.0), Vector2(x - 12.0, bar.end.y - 14.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.6), 1.0)
		var label: String = String(c["label"])
		draw_string_outline(df, Vector2(x, label_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, 3, UnderworldTheme.INK)
		draw_string(df, Vector2(x, label_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, UnderworldTheme.GOLD)
		var value: String = String(c["value"])
		var vfs: int = 22
		while vfs > 15 and bf.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, vfs).x > cw - 22.0:
			vfs -= 1
		draw_string_outline(bf, Vector2(x, value_y), value, HORIZONTAL_ALIGNMENT_LEFT, cw - 22.0, vfs, 4, UnderworldTheme.INK)
		draw_string(bf, Vector2(x, value_y), value, HORIZONTAL_ALIGNMENT_LEFT, cw - 22.0, vfs, UnderworldTheme.NAME_IVORY)
		x += cw
