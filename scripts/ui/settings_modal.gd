extends UnderworldModal

## Settings: volumes, screen shake, fullscreen. Persists to SaveManager.data["settings"].

const PANEL: Rect2 = Rect2(510.0, 200.0, 900.0, 680.0)
const SLIDERS: Array[Dictionary] = [
	{"key": "master_volume", "label": "Master Volume", "bus": "Master"},
	{"key": "music_volume", "label": "Music Volume", "bus": "Music"},
	{"key": "sfx_volume", "label": "Effects Volume", "bus": "SFX"},
	{"key": "screen_shake", "label": "Screen Shake", "bus": ""}
]

var _sliders: Array[HSlider] = []
var _value_labels: Array[Label] = []
var _fullscreen_btn: UnderworldButton = null
var _back_btn: UnderworldButton = null


func _build() -> void:
	backdrop_color = Color(0.02, 0.015, 0.025, 0.86)
	var y: float = PANEL.position.y + 150.0
	for i: int in range(SLIDERS.size()):
		var def: Dictionary = SLIDERS[i]
		var lbl: Label = make_label(String(def["label"]), UnderworldTheme.display_font(), 26, UnderworldTheme.BONE, 4)
		place(lbl, Vector2(PANEL.position.x + 70.0, y), Vector2(320.0, 40.0))
		var s: HSlider = HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.focus_mode = Control.FOCUS_ALL
		s.custom_minimum_size = Vector2(340.0, 32.0)
		place(s, Vector2(PANEL.position.x + 390.0, y + 4.0), Vector2(340.0, 32.0))
		s.value_changed.connect(_on_slider_changed.bind(i))
		s.mouse_entered.connect(s.grab_focus)
		_sliders.append(s)
		var val: Label = make_label("100%", UnderworldTheme.body_font(), 26, UnderworldTheme.GOLD_BRIGHT, 4, HORIZONTAL_ALIGNMENT_RIGHT)
		place(val, Vector2(PANEL.position.x + 740.0, y), Vector2(90.0, 40.0))
		_value_labels.append(val)
		y += 78.0
	var fl: Label = make_label("Fullscreen", UnderworldTheme.display_font(), 26, UnderworldTheme.BONE, 4)
	place(fl, Vector2(PANEL.position.x + 70.0, y), Vector2(320.0, 40.0))
	_fullscreen_btn = UnderworldButton.new()
	_fullscreen_btn.compact = true
	_fullscreen_btn.toggle_mode = true
	_fullscreen_btn.text = "OFF"
	place(_fullscreen_btn, Vector2(PANEL.position.x + 390.0, y - 6.0), Vector2(200.0, 50.0))
	_fullscreen_btn.toggled.connect(_on_fullscreen_toggled)
	_back_btn = UnderworldButton.new()
	_back_btn.text = "BACK"
	place(_back_btn, Vector2(PANEL.get_center().x - 160.0, PANEL.end.y - 104.0), Vector2(320.0, 62.0))
	_back_btn.pressed.connect(close)
	# Focus chain.
	var chain: Array[Control] = []
	for s2: HSlider in _sliders:
		chain.append(s2)
	chain.append(_fullscreen_btn)
	chain.append(_back_btn)
	for i2: int in range(chain.size()):
		var prev: Control = chain[(i2 - 1 + chain.size()) % chain.size()]
		var next: Control = chain[(i2 + 1) % chain.size()]
		chain[i2].focus_neighbor_top = chain[i2].get_path_to(prev)
		chain[i2].focus_neighbor_bottom = chain[i2].get_path_to(next)


func open_settings() -> void:
	var st: Dictionary = _settings()
	for i: int in range(SLIDERS.size()):
		var key: String = String(SLIDERS[i]["key"])
		_sliders[i].set_value_no_signal(float(st.get(key, 1.0)))
		_value_labels[i].text = "%d%%" % roundi(_sliders[i].value * 100.0)
	var fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	_fullscreen_btn.set_pressed_no_signal(fs)
	_fullscreen_btn.text = "ON" if fs else "OFF"
	open_modal()


func _focus_default() -> void:
	if not _sliders.is_empty() and is_inside_tree():
		_sliders[0].grab_focus()


func _settings() -> Dictionary:
	if not SaveManager.data.has("settings") or not (SaveManager.data["settings"] is Dictionary):
		SaveManager.data["settings"] = {}
	return SaveManager.data["settings"] as Dictionary


func _on_slider_changed(value: float, idx: int) -> void:
	var def: Dictionary = SLIDERS[idx]
	var st: Dictionary = _settings()
	st[String(def["key"])] = value
	_value_labels[idx].text = "%d%%" % roundi(value * 100.0)
	apply_bus_volume(String(def["bus"]), value)
	EventBus.sfx_requested.emit("ui_tick", Vector2.ZERO, 0.0)


static func apply_bus_volume(bus_name: String, linear: float) -> void:
	if bus_name.is_empty():
		return
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.001)


static func apply_saved_settings() -> void:
	if not SaveManager.data.has("settings") or not (SaveManager.data["settings"] is Dictionary):
		return
	var st: Dictionary = SaveManager.data["settings"] as Dictionary
	for def: Dictionary in SLIDERS:
		apply_bus_volume(String(def["bus"]), float(st.get(String(def["key"]), 1.0)))


func _on_fullscreen_toggled(on: bool) -> void:
	_fullscreen_btn.text = "ON" if on else "OFF"
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func close(silent: bool = false) -> void:
	if is_open:
		SaveManager.save_atomic()
	super.close(silent)


func _draw() -> void:
	super._draw()
	var off: Vector2 = stage.position
	var p: Rect2 = Rect2(off + PANEL.position, PANEL.size)
	UnderworldTheme.draw_ornate_frame(self, p, UnderworldTheme.with_alpha(UnderworldTheme.OBSIDIAN, 0.97), UnderworldTheme.GOLD, 24.0, 3.0, true)
	UnderworldTheme.draw_greek_key(self, Rect2(p.position + Vector2(40.0, 22.0), Vector2(p.size.x - 80.0, 14.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.8), 1.5)
	UnderworldTheme.draw_text_centered(self, UnderworldTheme.title_font(), Vector2(p.get_center().x, p.position.y + 82.0), "SETTINGS", 54, UnderworldTheme.GOLD_BRIGHT, 8)
	UnderworldTheme.draw_filigree_rule(self, Vector2(p.get_center().x, p.position.y + 122.0), 300.0, UnderworldTheme.GOLD)
	UnderworldTheme.draw_greek_key(self, Rect2(Vector2(p.position.x + 40.0, p.end.y - 36.0), Vector2(p.size.x - 80.0, 14.0)), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.8), 1.5)
