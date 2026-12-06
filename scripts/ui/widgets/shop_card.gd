class_name ShopCard
extends Control

## Charon's Crossing ware: tall obsidian card, emblem diamond, name, description,
## obol price plate with live affordability, SOLD stamp, deny-shake feedback.

signal chosen(index: int)

const CARD_SIZE: Vector2 = Vector2(400.0, 540.0)

var index: int = 0
var item: Dictionary = {}
var sold: bool = false
var affordable: bool = true
var cost: int = 0

var _hot: float = 0.0
var _shake: float = 0.0
var _flash: float = 0.0
var _t: float = 0.0
var _accent: Color = UnderworldTheme.DARKNESS_VIOLET
var _icon: Texture2D = null
var _emblem: String = "obol"
var _name: Label = null
var _desc: Label = null
var _base_pos: Vector2 = Vector2.ZERO


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE


func _ready() -> void:
	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.position = Vector2(24.0, 262.0)
	_name.size = Vector2(CARD_SIZE.x - 48.0, 76.0)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.max_lines_visible = 2
	add_child(_name)
	_desc = Label.new()
	_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc.position = Vector2(34.0, 344.0)
	_desc.size = Vector2(CARD_SIZE.x - 68.0, 96.0)
	_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.max_lines_visible = 3
	_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_desc.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.body_medium_font(), 22, UnderworldTheme.BONE.darkened(0.05))
	add_child(_desc)
	mouse_entered.connect(grab_focus)
	focus_entered.connect(func() -> void: EventBus.sfx_requested.emit("ui_hover", Vector2.ZERO, 0.06))


func setup(card_index: int, data: Dictionary) -> void:
	index = card_index
	item = data
	cost = int(data.get("cost", data.get("price", 0)))
	sold = bool(data.get("sold", false))
	var kind: String = String(data.get("kind", data.get("type", ""))).to_lower()
	var god: String = String(data.get("god_id", "")).to_lower()
	_emblem = _emblem_for(kind, god)
	_accent = UnderworldTheme.god_color(god) if not god.is_empty() else _accent_for(kind)
	var icon_id: String = String(data.get("icon_id", data.get("item_id", "")))
	_icon = AssetRegistry.get_texture("icons/%s.png" % icon_id) if not icon_id.is_empty() else null
	_name.text = String(data.get("display_name", data.get("name", "Mysterious Ware")))
	_name.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.display_font(), 28, _accent.lightened(0.25), 5)
	_desc.text = String(data.get("description", "")).replace("\n", " ")
	refresh_affordability()


func refresh_affordability() -> void:
	affordable = RunManager.obols >= cost
	queue_redraw()


func mark_sold() -> void:
	sold = true
	item["sold"] = true
	_flash = 1.0


func deny() -> void:
	_shake = 1.0


func _emblem_for(kind: String, god: String) -> String:
	if not god.is_empty():
		return god
	match kind:
		"heal", "food", "restore":
			return "heal"
		"max_hp", "vitality":
			return "death_defiance"
		"boon", "blessing":
			return "zeus"
		"pom", "upgrade":
			return "special"
		"bloodstone", "cast":
			return "bloodstone"
		"darkness":
			return "darkness"
		"dash":
			return "dash"
	return "obol"


func _accent_for(kind: String) -> Color:
	match kind:
		"heal", "food", "restore":
			return UnderworldTheme.HEAL_GREEN
		"max_hp", "vitality":
			return UnderworldTheme.CRIMSON_BRIGHT
		"pom", "upgrade":
			return UnderworldTheme.CRIMSON_BRIGHT
		"darkness":
			return UnderworldTheme.DARKNESS_VIOLET
		"boon", "blessing":
			return UnderworldTheme.GOLD_BRIGHT
	return UnderworldTheme.DARKNESS_VIOLET


func _process(delta: float) -> void:
	_t += delta
	_hot = move_toward(_hot, 1.0 if has_focus() else 0.0, delta * 8.0)
	_shake = move_toward(_shake, 0.0, delta * 3.5)
	_flash = move_toward(_flash, 0.0, delta * 2.0)
	if _base_pos == Vector2.ZERO:
		_base_pos = position
	var e: float = 1.0 - pow(1.0 - _hot, 3.0)
	position = _base_pos + Vector2(sin(_t * 60.0) * 10.0 * _shake, -14.0 * e)
	modulate = Color(0.55, 0.52, 0.55, 1.0) if sold else Color.WHITE
	queue_redraw()


func set_base_position(p: Vector2) -> void:
	_base_pos = p
	position = p


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	var e: float = 1.0 - pow(1.0 - _hot, 3.0)
	if e > 0.01:
		UnderworldTheme.draw_radial_glow(self, Vector2(r.size.x * 0.5, 150.0), 260.0, UnderworldTheme.with_alpha(_accent, 0.5 * e), 8)
	var trim: Color = UnderworldTheme.GOLD_DIM.lerp(UnderworldTheme.GOLD_BRIGHT, e)
	UnderworldTheme.draw_ornate_frame(self, r, Color(0.06, 0.05, 0.068, 0.97).lerp(Color(0.12, 0.08, 0.1, 0.97), e), trim, 22.0, 2.5 + e, true)
	UnderworldTheme.draw_quad_gradient(self, Rect2(10.0, 10.0, r.size.x - 20.0, 240.0), UnderworldTheme.with_alpha(_accent, 0.18 + 0.1 * e), UnderworldTheme.with_alpha(_accent, 0.0))
	UnderworldTheme.draw_greek_key(self, Rect2(30.0, 24.0, r.size.x - 60.0, 12.0), UnderworldTheme.with_alpha(trim, 0.6), 1.3)
	var ic: Vector2 = Vector2(r.size.x * 0.5, 150.0)
	UnderworldTheme.draw_bevel_diamond(self, ic, 86.0 + 4.0 * e, UnderworldTheme.OBSIDIAN_MID.lerp(_accent.darkened(0.7), 0.5), _accent, 0.2 + 0.3 * e)
	if _icon != null:
		UnderworldTheme.draw_texture_fit(self, _icon, Rect2(ic - Vector2(62.0, 62.0), Vector2(124.0, 124.0)), false)
	else:
		UnderworldTheme.draw_emblem(self, _emblem, ic, 46.0, _accent, true)
	UnderworldTheme.draw_filigree_rule(self, Vector2(r.size.x * 0.5, 448.0), r.size.x * 0.36, UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DIM, 0.9))
	# Price plate.
	var plate: Rect2 = Rect2(Vector2(r.size.x * 0.5 - 110.0, 466.0), Vector2(220.0, 50.0))
	draw_colored_polygon(UnderworldTheme.chamfer_points(plate, 12.0), UnderworldTheme.INK)
	draw_polyline(UnderworldTheme.closed(UnderworldTheme.chamfer_points(plate, 12.0)), UnderworldTheme.GOLD if affordable else UnderworldTheme.CRIMSON, 2.0, true)
	var bf: Font = UnderworldTheme.body_font()
	if sold:
		UnderworldTheme.draw_text_centered(self, UnderworldTheme.display_font(), plate.get_center(), "SOLD", 28, UnderworldTheme.TEXT_DIM, 4)
	else:
		var price: String = str(cost)
		var pw: float = bf.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34).x
		var total: float = pw + 44.0
		var px: float = plate.get_center().x - total * 0.5
		UnderworldTheme.draw_emblem(self, "obol", Vector2(px + 16.0, plate.get_center().y), 15.0, UnderworldTheme.GOLD, true)
		draw_string_outline(bf, Vector2(px + 42.0, plate.get_center().y + 12.0), price, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34, 5, UnderworldTheme.INK)
		draw_string(bf, Vector2(px + 42.0, plate.get_center().y + 12.0), price, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34, UnderworldTheme.GOLD_BRIGHT if affordable else UnderworldTheme.CRIMSON_BRIGHT)
		if not affordable:
			UnderworldTheme.draw_text_centered(self, UnderworldTheme.display_font(), Vector2(r.size.x * 0.5, r.size.y + 22.0), "NOT ENOUGH OBOLS", 18, UnderworldTheme.CRIMSON_BRIGHT, 4)
	if sold:
		draw_set_transform(r.get_center() + Vector2(0.0, -20.0), deg_to_rad(-14.0), Vector2.ONE)
		var stamp: Rect2 = Rect2(Vector2(-150.0, -40.0), Vector2(300.0, 80.0))
		draw_rect(stamp, UnderworldTheme.with_alpha(UnderworldTheme.BLOOD, 0.75))
		draw_rect(stamp, UnderworldTheme.CRIMSON_BRIGHT, false, 4.0)
		UnderworldTheme.draw_text_centered(self, UnderworldTheme.title_font(), Vector2.ZERO, "SOLD", 52, UnderworldTheme.BONE, 6)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _flash > 0.01:
		draw_colored_polygon(UnderworldTheme.chamfer_points(r, 22.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, 0.4 * _flash))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			chosen.emit(index)
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		accept_event()
		chosen.emit(index)
