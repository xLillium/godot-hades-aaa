extends UnderworldModal

## Pause: Resume / Settings / Return to the House / Quit + Current Build Inspector.

signal resume_requested()
signal settings_requested()
signal hub_requested()

const MENU_PANEL: Rect2 = Rect2(120.0, 150.0, 560.0, 780.0)
const BUILD_PANEL: Rect2 = Rect2(740.0, 110.0, 1060.0, 860.0)

var _resume_btn: UnderworldButton = null
var _settings_btn: UnderworldButton = null
var _hub_btn: UnderworldButton = null
var _quit_btn: UnderworldButton = null
var _confirm_hub: bool = false
var _list: VBoxContainer = null
var _scroll: ScrollContainer = null
var _empty_label: Label = null
var _stats: Array[Dictionary] = []


func _build() -> void:
	backdrop_color = Color(0.02, 0.015, 0.025, 0.78)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	place(box, MENU_PANEL.position + Vector2(70.0, 250.0), Vector2(MENU_PANEL.size.x - 140.0, 400.0))
	_resume_btn = _btn(box, "RESUME")
	_settings_btn = _btn(box, "SETTINGS")
	_hub_btn = _btn(box, "RETURN TO THE HOUSE")
	_quit_btn = _btn(box, "QUIT GAME")
	_resume_btn.pressed.connect(_on_resume)
	_settings_btn.pressed.connect(func() -> void: settings_requested.emit())
	_hub_btn.pressed.connect(_on_hub)
	_quit_btn.pressed.connect(func() -> void: get_tree().quit())
	_hub_btn.focus_exited.connect(_reset_hub_confirm)
	_resume_btn.focus_neighbor_top = _resume_btn.get_path_to(_quit_btn)
	_quit_btn.focus_neighbor_bottom = _quit_btn.get_path_to(_resume_btn)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	place(_scroll, BUILD_PANEL.position + Vector2(40.0, 250.0), Vector2(BUILD_PANEL.size.x - 80.0, BUILD_PANEL.size.y - 290.0))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_empty_label = make_label("No blessings yet. The gods are watching...", UnderworldTheme.body_medium_font(), 26, UnderworldTheme.TEXT_DIM, 0, HORIZONTAL_ALIGNMENT_CENTER)
	place(_empty_label, BUILD_PANEL.position + Vector2(40.0, 420.0), Vector2(BUILD_PANEL.size.x - 80.0, 50.0))


func _btn(parent: Control, text: String) -> UnderworldButton:
	var b: UnderworldButton = UnderworldButton.new()
	b.text = text
	b.custom_minimum_size = Vector2(420.0, 64.0)
	parent.add_child(b)
	return b


func open_pause() -> void:
	_confirm_hub = false
	_hub_btn.text = "RETURN TO THE HOUSE"
	_hub_btn.disabled = not RunManager.in_run
	_refresh_build()
	open_modal()


func _focus_default() -> void:
	if is_inside_tree():
		_resume_btn.grab_focus()


func _refresh_build() -> void:
	for c: Node in _list.get_children():
		c.queue_free()
	var count: int = 0
	for entry: Dictionary in RunManager.active_boons:
		if entry.get("boon") is Resource:
			var row: BoonRow = BoonRow.new()
			row.custom_minimum_size = Vector2(BUILD_PANEL.size.x - 100.0, BoonRow.ROW_HEIGHT)
			_list.add_child(row)
			row.setup(entry, true)
			count += 1
	_empty_label.visible = count == 0
	var elapsed: float = 0.0
	if RunManager.in_run:
		elapsed = float(Time.get_ticks_msec() - RunManager.run_start_msec) / 1000.0
	_stats = [
		{"label": "Chamber", "value": UnderworldTheme.to_roman(RunManager.chamber_index + 1)},
		{"label": "Time", "value": UnderworldTheme.format_time(elapsed)},
		{"label": "Health", "value": "%d / %d" % [RunManager.current_hp, RunManager.max_hp]},
		{"label": "Obols", "value": str(RunManager.obols)},
		{"label": "Slain", "value": str(RunManager.total_kills)},
		{"label": "Blessings", "value": str(count)}
	]


func _on_resume() -> void:
	resume_requested.emit()
	close()


func _on_cancel() -> void:
	_on_resume()


func _on_hub() -> void:
	if not _confirm_hub:
		_confirm_hub = true
		_hub_btn.text = "ABANDON RUN?  CONFIRM"
		return
	_confirm_hub = false
	hub_requested.emit()


func _reset_hub_confirm() -> void:
	if _confirm_hub:
		_confirm_hub = false
		_hub_btn.text = "RETURN TO THE HOUSE"


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if accepts_input():
			_on_resume()
		return
	super._unhandled_input(event)


func _draw() -> void:
	super._draw()
	var off: Vector2 = stage.position
	var mp: Rect2 = Rect2(off + MENU_PANEL.position, MENU_PANEL.size)
	UnderworldTheme.draw_ornate_frame(self, mp, UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.96), UnderworldTheme.GOLD, 24.0, 3.0, true)
	UnderworldTheme.draw_greek_key(self, Rect2(mp.position + Vector2(36.0, 24.0), Vector2(mp.size.x - 72.0, 14.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.8), 1.5)
	var emblem_c: Vector2 = Vector2(mp.get_center().x, mp.position.y + 116.0)
	UnderworldTheme.draw_bevel_diamond(self, emblem_c, 46.0, UnderworldTheme.OBSIDIAN_MID, UnderworldTheme.CRIMSON_BRIGHT, 0.3)
	UnderworldTheme.draw_emblem(self, "kaelen", emblem_c, 26.0, UnderworldTheme.CRIMSON_BRIGHT, true)
	UnderworldTheme.draw_text_centered(self, UnderworldTheme.title_font(), Vector2(mp.get_center().x, mp.position.y + 204.0), "PAUSED", 58, UnderworldTheme.GOLD_BRIGHT, 8)
	UnderworldTheme.draw_filigree_rule(self, Vector2(mp.get_center().x, mp.position.y + 244.0), 200.0, UnderworldTheme.GOLD)
	var hint: String = "Esc / Start — Resume"
	UnderworldTheme.draw_text_centered(self, UnderworldTheme.body_medium_font(), Vector2(mp.get_center().x, mp.end.y - 56.0), hint, 22, UnderworldTheme.TEXT_DIM, 0)
	# Build inspector.
	var bp: Rect2 = Rect2(off + BUILD_PANEL.position, BUILD_PANEL.size)
	UnderworldTheme.draw_ornate_frame(self, bp, UnderworldTheme.with_alpha(Color(0.055, 0.048, 0.06, 1.0), 0.96), UnderworldTheme.GOLD_DIM, 24.0, 2.5, true)
	var df: Font = UnderworldTheme.display_font()
	draw_string_outline(df, bp.position + Vector2(44.0, 74.0), "CURRENT BUILD", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40, 6, UnderworldTheme.INK)
	draw_string(df, bp.position + Vector2(44.0, 74.0), "CURRENT BUILD", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 40, UnderworldTheme.GOLD_BRIGHT)
	UnderworldTheme.draw_greek_key(self, Rect2(bp.position + Vector2(44.0, 96.0), Vector2(bp.size.x - 88.0, 12.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.7), 1.3)
	# Stats strip.
	var n: int = _stats.size()
	if n > 0:
		var cell_w: float = (bp.size.x - 88.0) / float(n)
		for i: int in range(n):
			var cell_c: Vector2 = bp.position + Vector2(44.0 + cell_w * (float(i) + 0.5), 160.0)
			UnderworldTheme.draw_text_centered(self, df, cell_c + Vector2(0.0, -24.0), String(_stats[i]["label"]).to_upper(), 17, UnderworldTheme.GOLD, 0)
			UnderworldTheme.draw_text_centered(self, UnderworldTheme.body_font(), cell_c + Vector2(0.0, 12.0), String(_stats[i]["value"]), 32, UnderworldTheme.BONE, 5)
			if i > 0:
				var lx: float = bp.position.x + 44.0 + cell_w * float(i)
				draw_line(Vector2(lx, cell_c.y - 40.0), Vector2(lx, cell_c.y + 30.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, 0.9), 1.5)
	UnderworldTheme.draw_filigree_rule(self, Vector2(bp.get_center().x, bp.position.y + 220.0), bp.size.x * 0.42, UnderworldTheme.GOLD_DIM)
