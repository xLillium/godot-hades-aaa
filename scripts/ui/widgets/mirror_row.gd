class_name MirrorRow
extends Control

## One Mirror of Night talent: emblem diamond, name, description, rank pips, next-rank bonus,
## Darkness cost (live affordability), MAXED state, purchase flash / deny shake.

signal chosen(upgrade_id: String)

const ROW_SIZE: Vector2 = Vector2(680.0, 132.0)
const EMBLEMS: Dictionary = {
	"death_defiance": "death_defiance",
	"greater_reflex": "dash",
	"thick_skin": "heart",
	"shadow_presence": "moon",
	"boiling_blood": "bloodstone"
}

var upgrade_id: String = ""
var _def: Dictionary = {}
var _rank: int = 0
var _max_rank: int = 1
var _cost: int = -1
var _afford: bool = false
var _hot: float = 0.0
var _flash: float = 0.0
var _shake: float = 0.0
var _t: float = 0.0
var _desc: Label = null


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = ROW_SIZE
	size = ROW_SIZE


func _ready() -> void:
	_desc = Label.new()
	_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc.position = Vector2(132.0, 54.0)
	_desc.size = Vector2(ROW_SIZE.x - 322.0, 52.0)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.max_lines_visible = 2
	_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_desc.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.body_medium_font(), 20, UnderworldTheme.BONE.darkened(0.08))
	add_child(_desc)
	mouse_entered.connect(grab_focus)
	focus_entered.connect(func() -> void: EventBus.sfx_requested.emit("ui_hover", Vector2.ZERO, 0.06))


func setup(id: String) -> void:
	upgrade_id = id
	_def = SaveManager.MIRROR_DEFINITIONS.get(id, {}) as Dictionary
	_desc.text = String(_def.get("description", ""))
	refresh()


func refresh() -> void:
	_rank = SaveManager.get_mirror_rank(upgrade_id)
	_max_rank = int(_def.get("max_rank", 1))
	_cost = SaveManager.get_mirror_cost(upgrade_id)
	_afford = SaveManager.can_purchase_mirror(upgrade_id)
	queue_redraw()


func flash() -> void:
	_flash = 1.0


func deny() -> void:
	_shake = 1.0


func _process(delta: float) -> void:
	_t += delta
	_hot = move_toward(_hot, 1.0 if has_focus() else 0.0, delta * 8.0)
	_flash = move_toward(_flash, 0.0, delta * 2.0)
	_shake = move_toward(_shake, 0.0, delta * 3.5)
	queue_redraw()


func _draw() -> void:
	var sx: float = sin(_t * 60.0) * 8.0 * _shake
	draw_set_transform(Vector2(sx, 0.0), 0.0, Vector2.ONE)
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	var e: float = 1.0 - pow(1.0 - _hot, 3.0)
	var violet: Color = UnderworldTheme.DARKNESS_VIOLET
	var trim: Color = UnderworldTheme.GOLD_DEEP.lerp(UnderworldTheme.GOLD_BRIGHT, e)
	UnderworldTheme.draw_ornate_frame(self, r, Color(0.06, 0.045, 0.08, 0.95).lerp(Color(0.13, 0.07, 0.16, 0.97), e), trim, 14.0, 2.0 + e, false)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(6.0, 6.0, r.size.x * 0.5, r.size.y - 12.0), UnderworldTheme.with_alpha(violet, 0.14 + 0.14 * e), UnderworldTheme.with_alpha(violet, 0.0))
	var ic: Vector2 = Vector2(66.0, r.size.y * 0.5)
	UnderworldTheme.draw_bevel_diamond(self, ic, 46.0, Color(0.1, 0.05, 0.14, 1.0), violet.lerp(UnderworldTheme.GOLD_BRIGHT, 0.3 * e), 0.2 + 0.3 * e)
	UnderworldTheme.draw_emblem(self, String(EMBLEMS.get(upgrade_id, "mirror")), ic, 22.0, violet.lightened(0.35), true)
	var df: Font = UnderworldTheme.display_font()
	var nm: String = String(_def.get("name", upgrade_id.capitalize())).to_upper()
	draw_string_outline(df, Vector2(132.0, 42.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 26, 5, UnderworldTheme.INK)
	draw_string(df, Vector2(132.0, 42.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 26, UnderworldTheme.BONE.lerp(UnderworldTheme.GOLD_BRIGHT, e))
	# Rank pips.
	var pip_x: float = 132.0
	for i: int in range(_max_rank):
		var pc: Vector2 = Vector2(pip_x + float(i) * 22.0 + 6.0, r.size.y - 18.0)
		if i < _rank:
			UnderworldTheme.draw_diamond(self, pc, Vector2(7.0, 8.5), violet.lightened(0.3), UnderworldTheme.INK, 1.5)
		else:
			UnderworldTheme.draw_diamond(self, pc, Vector2(7.0, 8.5), UnderworldTheme.OBSIDIAN, UnderworldTheme.GOLD_DEEP, 1.5)
	var bf: Font = UnderworldTheme.body_font()
	var per: String = String(_def.get("per_rank_label", ""))
	var rank_text: String = "Rank %d / %d" % [_rank, _max_rank]
	draw_string(bf, Vector2(pip_x + float(_max_rank) * 22.0 + 14.0, r.size.y - 11.0), rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, UnderworldTheme.TEXT_DIM)
	# Cost block on the right.
	var cx: float = r.size.x - 86.0
	if _cost < 0:
		UnderworldTheme.draw_text_centered(self, df, Vector2(cx, r.size.y * 0.5), "MAXED", 24, UnderworldTheme.GOLD_BRIGHT, 5)
	else:
		UnderworldTheme.draw_text_centered(self, bf, Vector2(cx, 34.0), per, 20, UnderworldTheme.JADE, 4)
		var ct: String = str(_cost)
		var cw: float = bf.get_string_size(ct, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34).x
		var gem: Vector2 = Vector2(cx - (cw + 34.0) * 0.5 + 12.0, 84.0)
		UnderworldTheme.draw_emblem(self, "darkness", gem, 14.0, violet, true)
		draw_string_outline(bf, Vector2(gem.x + 22.0, gem.y + 12.0), ct, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34, 5, UnderworldTheme.INK)
		draw_string(bf, Vector2(gem.x + 22.0, gem.y + 12.0), ct, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 34, UnderworldTheme.BONE if _afford else UnderworldTheme.CRIMSON_BRIGHT)
	draw_line(Vector2(r.size.x - 172.0, 18.0), Vector2(r.size.x - 172.0, r.size.y - 18.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, 0.9), 1.5)
	if _flash > 0.01:
		draw_colored_polygon(UnderworldTheme.chamfer_points(r, 14.0), UnderworldTheme.with_alpha(violet.lightened(0.4), 0.45 * _flash))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			chosen.emit(upgrade_id)
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		accept_event()
		chosen.emit(upgrade_id)
