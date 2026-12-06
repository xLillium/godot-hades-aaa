extends UnderworldModal

## Mirror of Night: obsidian oval mirror with Kaelen's reflection, all 5 SaveManager
## MIRROR_DEFINITIONS talents (Darkness purchase, atomic save), and a Run History panel.

signal upgrade_purchased(upgrade_id: String, new_rank: int)
signal mirror_closed()

const ROWS_X: float = 640.0
const ROWS_Y: float = 214.0
const ROW_GAP: float = 14.0
const HISTORY: Rect2 = Rect2(1360.0, 150.0, 500.0, 800.0)

var _rows: Array[MirrorRow] = []
var _close_btn: UnderworldButton = null
var _dark_pulse: float = 0.0
var _history: Array = []


func _build() -> void:
	backdrop_color = Color(0.015, 0.01, 0.03, 0.88)
	var ids: Array = SaveManager.MIRROR_DEFINITIONS.keys()
	for i: int in range(ids.size()):
		var row: MirrorRow = MirrorRow.new()
		row.name = "MirrorRow_%s" % String(ids[i])
		place(row, Vector2(ROWS_X, ROWS_Y + float(i) * (MirrorRow.ROW_SIZE.y + ROW_GAP)), MirrorRow.ROW_SIZE)
		row.setup(String(ids[i]))
		row.chosen.connect(_on_row_chosen)
		_rows.append(row)
	_close_btn = UnderworldButton.new()
	_close_btn.text = "CLOSE"
	var after_rows: float = ROWS_Y + float(_rows.size()) * (MirrorRow.ROW_SIZE.y + ROW_GAP) + 10.0
	place(_close_btn, Vector2(ROWS_X + MirrorRow.ROW_SIZE.x * 0.5 - 150.0, minf(after_rows, 960.0)), Vector2(300.0, 60.0))
	_close_btn.pressed.connect(close)
	var chain: Array[Control] = []
	for r: MirrorRow in _rows:
		chain.append(r)
	chain.append(_close_btn)
	for k: int in range(chain.size()):
		chain[k].focus_neighbor_top = chain[k].get_path_to(chain[(k - 1 + chain.size()) % chain.size()])
		chain[k].focus_neighbor_bottom = chain[k].get_path_to(chain[(k + 1) % chain.size()])
		chain[k].focus_neighbor_left = chain[k].get_path_to(chain[k])
		chain[k].focus_neighbor_right = chain[k].get_path_to(chain[k])


func open_mirror() -> void:
	for r: MirrorRow in _rows:
		r.refresh()
	_history = SaveManager.data.get("run_history", []) as Array
	open_modal()


func _focus_default() -> void:
	if not _rows.is_empty() and is_inside_tree():
		_rows[0].grab_focus()


func _on_row_chosen(upgrade_id: String) -> void:
	if not accepts_input():
		return
	var row: MirrorRow = null
	for r: MirrorRow in _rows:
		if r.upgrade_id == upgrade_id:
			row = r
	if row == null:
		return
	if SaveManager.purchase_mirror(upgrade_id):
		row.flash()
		_dark_pulse = 1.0
		EventBus.sfx_requested.emit("mirror_upgrade", Vector2.ZERO, 0.02)
		var total: int = SaveManager.get_darkness()
		var obol_now: int = RunManager.obols
		EventBus.currencies_changed.emit(obol_now, total + RunManager.darkness_earned)
		upgrade_purchased.emit(upgrade_id, SaveManager.get_mirror_rank(upgrade_id))
	else:
		row.deny()
		EventBus.sfx_requested.emit("ui_denied", Vector2.ZERO, 0.02)
	for r2: MirrorRow in _rows:
		r2.refresh()


func _finish_close() -> void:
	super._finish_close()
	mirror_closed.emit()


func _tick(delta: float) -> void:
	_dark_pulse = move_toward(_dark_pulse, 0.0, delta * 3.0)


func _draw() -> void:
	super._draw()
	var off: Vector2 = stage.position
	var violet: Color = UnderworldTheme.DARKNESS_VIOLET
	_draw_mirror(off + Vector2(320.0, 560.0), Vector2(225.0, 330.0), violet)
	# Header over the talents column.
	var df: Font = UnderworldTheme.display_font()
	var tf: Font = UnderworldTheme.title_font()
	var hx: float = off.x + ROWS_X
	draw_string(df, Vector2(hx, off.y + 96.0), "TALENTS OF THE NIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, UnderworldTheme.GOLD)
	draw_string_outline(tf, Vector2(hx, off.y + 162.0), "MIRROR OF NIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 52, 10, UnderworldTheme.INK)
	draw_string(tf, Vector2(hx, off.y + 162.0), "MIRROR OF NIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 52, violet.lightened(0.4))
	UnderworldTheme.draw_filigree_rule(self, Vector2(hx + MirrorRow.ROW_SIZE.x * 0.5, off.y + 192.0), MirrorRow.ROW_SIZE.x * 0.5, UnderworldTheme.GOLD)
	# Darkness purse.
	var bf: Font = UnderworldTheme.body_font()
	var dt: String = str(SaveManager.get_darkness())
	var gem_c: Vector2 = Vector2(hx + MirrorRow.ROW_SIZE.x - 22.0, off.y + 84.0)
	UnderworldTheme.draw_emblem(self, "darkness", gem_c, 22.0 * (1.0 + 0.25 * _dark_pulse), violet, true)
	var dw: float = bf.get_string_size(dt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40).x
	draw_string_outline(bf, Vector2(gem_c.x - 34.0 - dw, gem_c.y + 14.0), dt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40, 7, UnderworldTheme.INK)
	draw_string(bf, Vector2(gem_c.x - 34.0 - dw, gem_c.y + 14.0), dt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40, UnderworldTheme.BONE.lerp(violet.lightened(0.4), _dark_pulse))
	_draw_history(off)


func _draw_mirror(c: Vector2, radii: Vector2, violet: Color) -> void:
	UnderworldTheme.draw_radial_glow(self, c, radii.y * 1.35, UnderworldTheme.with_alpha(violet, 0.55), 12)
	var outer: PackedVector2Array = UnderworldTheme.ellipse_points(c, radii + Vector2(34.0, 34.0), 64)
	draw_colored_polygon(outer, UnderworldTheme.INK)
	draw_colored_polygon(UnderworldTheme.ellipse_points(c, radii + Vector2(26.0, 26.0), 64), UnderworldTheme.GOLD_DEEP)
	draw_polyline(UnderworldTheme.closed(UnderworldTheme.ellipse_points(c, radii + Vector2(22.0, 22.0), 64)), UnderworldTheme.GOLD, 4.0, true)
	draw_polyline(UnderworldTheme.closed(UnderworldTheme.ellipse_points(c, radii + Vector2(10.0, 10.0), 64)), UnderworldTheme.GOLD_DIM, 2.0, true)
	var glass: PackedVector2Array = UnderworldTheme.ellipse_points(c, radii, 64)
	draw_colored_polygon(glass, Color(0.06, 0.03, 0.1, 1.0))
	# Reflection: Kaelen bust, dimmed through a violet veil.
	UnderworldTheme.draw_portrait_bust(self, "kaelen", Rect2(c - Vector2(radii.x * 0.95, radii.y * 0.72), Vector2(radii.x * 1.9, radii.y * 1.6)), violet, _anim_t, false)
	draw_colored_polygon(glass, UnderworldTheme.with_alpha(Color(0.14, 0.05, 0.22, 1.0), 0.55))
	# Glass sheen.
	var sheen_phase: float = fposmod(_anim_t * 0.12, 1.0)
	var sx: float = c.x - radii.x + radii.x * 2.0 * sheen_phase
	draw_line(Vector2(sx - 40.0, c.y - radii.y * 0.6), Vector2(sx + 40.0, c.y - radii.y * 0.9), UnderworldTheme.with_alpha(Color.WHITE, 0.12), 18.0, true)
	draw_polyline(UnderworldTheme.closed(glass), UnderworldTheme.INK, 4.0, true)
	# Crest ornaments top & bottom.
	UnderworldTheme.draw_bevel_diamond(self, c + Vector2(0.0, -radii.y - 34.0), 30.0, UnderworldTheme.OBSIDIAN, UnderworldTheme.GOLD, 0.3)
	UnderworldTheme.draw_emblem(self, "darkness", c + Vector2(0.0, -radii.y - 34.0), 16.0, violet, true)
	UnderworldTheme.draw_laurel(self, c + Vector2(-8.0, radii.y + 30.0), 150.0, PI + 0.35, 6, UnderworldTheme.GOLD_DIM, UnderworldTheme.GOLD_BRIGHT, true)
	UnderworldTheme.draw_laurel(self, c + Vector2(8.0, radii.y + 30.0), 150.0, -0.35, 6, UnderworldTheme.GOLD_DIM, UnderworldTheme.GOLD_BRIGHT, false)
	UnderworldTheme.draw_ember_particles(self, Rect2(c - radii, radii * 2.0), _anim_t, 16, UnderworldTheme.with_alpha(violet.lightened(0.5), 0.8), 31)


func _draw_history(off: Vector2) -> void:
	var p: Rect2 = Rect2(off + HISTORY.position, HISTORY.size)
	UnderworldTheme.draw_ornate_frame(self, p, UnderworldTheme.with_alpha(Color(0.05, 0.04, 0.06, 1.0), 0.95), UnderworldTheme.GOLD_DIM, 20.0, 2.5, true)
	var df: Font = UnderworldTheme.display_font()
	var bf: Font = UnderworldTheme.body_font()
	UnderworldTheme.draw_text_centered(self, df, Vector2(p.get_center().x, p.position.y + 52.0), "RUN HISTORY", 34, UnderworldTheme.GOLD_BRIGHT, 6)
	UnderworldTheme.draw_greek_key(self, Rect2(p.position + Vector2(36.0, 80.0), Vector2(p.size.x - 72.0, 12.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.7), 1.3)
	var runs: int = int(SaveManager.data.get("total_runs", 0))
	var escapes: int = int(SaveManager.data.get("total_escapes", 0))
	var best: float = float(SaveManager.data.get("best_clear_seconds", -1.0))
	var stats: Array[String] = ["%d" % runs, "%d" % escapes, UnderworldTheme.format_time(best) if best >= 0.0 else "—"]
	var labels: Array[String] = ["ATTEMPTS", "ESCAPES", "BEST CLEAR"]
	var cw: float = (p.size.x - 60.0) / 3.0
	for i: int in range(3):
		var cc: Vector2 = Vector2(p.position.x + 30.0 + cw * (float(i) + 0.5), p.position.y + 138.0)
		UnderworldTheme.draw_text_centered(self, bf, cc, stats[i], 38, UnderworldTheme.BONE, 6)
		UnderworldTheme.draw_text_centered(self, df, cc + Vector2(0.0, 36.0), labels[i], 15, UnderworldTheme.GOLD, 0)
	UnderworldTheme.draw_filigree_rule(self, Vector2(p.get_center().x, p.position.y + 206.0), p.size.x * 0.4, UnderworldTheme.GOLD_DIM)
	var y: float = p.position.y + 236.0
	if _history.is_empty():
		UnderworldTheme.draw_text_centered(self, UnderworldTheme.body_medium_font(), Vector2(p.get_center().x, y + 120.0), "No descents recorded yet.", 24, UnderworldTheme.TEXT_DIM, 0)
		return
	var shown: int = mini(_history.size(), 8)
	for k: int in range(shown):
		var entry: Variant = _history[k]
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry as Dictionary
		var won: bool = bool(d.get("victory", false))
		var row: Rect2 = Rect2(Vector2(p.position.x + 26.0, y), Vector2(p.size.x - 52.0, 62.0))
		UnderworldTheme.draw_quad_hgradient(self, row, UnderworldTheme.with_alpha(UnderworldTheme.GOLD if won else UnderworldTheme.CRIMSON, 0.16), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.0))
		var badge_c: Vector2 = Vector2(row.position.x + 28.0, row.get_center().y)
		UnderworldTheme.draw_diamond(self, badge_c, Vector2(20.0, 22.0), UnderworldTheme.GOLD.darkened(0.2) if won else UnderworldTheme.BLOOD, UnderworldTheme.GOLD_BRIGHT if won else UnderworldTheme.CRIMSON_BRIGHT, 2.0)
		UnderworldTheme.draw_text_centered(self, df, badge_c, "V" if won else "D", 18, UnderworldTheme.BONE, 3)
		var title: String = "Escaped" if won else "Fell in Chamber %s" % UnderworldTheme.to_roman(maxi(1, int(d.get("chamber_reached", 1))))
		draw_string(bf, Vector2(row.position.x + 62.0, row.position.y + 27.0), title, HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 170.0, 23, UnderworldTheme.BONE)
		var detail: String = "%d slain  ·  %d boons" % [int(d.get("total_kills", 0)), (d.get("boons", []) as Array).size()]
		draw_string(bf, Vector2(row.position.x + 62.0, row.position.y + 52.0), detail, HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 170.0, 18, UnderworldTheme.TEXT_DIM)
		var tt: String = UnderworldTheme.format_time(float(d.get("duration_sec", 0.0)))
		var tw: float = bf.get_string_size(tt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 26).x
		draw_string(bf, Vector2(row.end.x - tw - 8.0, row.position.y + 38.0), tt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 26, UnderworldTheme.GOLD_BRIGHT if won else UnderworldTheme.BONE)
		y += 68.0
