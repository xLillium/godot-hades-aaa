class_name BoonRow
extends Control

## Compact build-inspector row: rarity diamond icon, god-tinted name, rarity/slot/level tags,
## wrapped description. Used by Pause (build inspector) and Run Summary.

const ROW_HEIGHT: float = 108.0

var _boon: Resource = null
var _rarity: String = "Common"
var _level: int = 1
var _accent: Color = UnderworldTheme.GOLD
var _icon: Texture2D = null
var _name: Label = null
var _desc: Label = null
var _show_desc: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(400.0, ROW_HEIGHT)


func setup(entry: Dictionary, show_description: bool = true) -> void:
	_boon = entry.get("boon") as Resource
	_rarity = String(entry.get("rarity", "Common"))
	_level = int(entry.get("level", 1))
	_accent = BoonPresenter.accent(_boon)
	_icon = BoonPresenter.icon_texture(_boon)
	_show_desc = show_description
	if not show_description:
		custom_minimum_size.y = 74.0
	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.text = BoonPresenter.display_name(_boon)
	_name.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.display_font(), 26, _accent.lightened(0.1), 4)
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_name)
	if show_description:
		_desc = Label.new()
		_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_desc.text = BoonPresenter.str_field(_boon, "description", "").replace("\n", " ")
		_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_desc.max_lines_visible = 2
		_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_desc.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.body_medium_font(), 20, UnderworldTheme.BONE.darkened(0.1))
		add_child(_desc)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if _name == null:
		return
	var tag_w: float = 230.0
	_name.position = Vector2(92.0, 8.0)
	_name.size = Vector2(maxf(60.0, size.x - 92.0 - tag_w), 36.0)
	if _desc != null:
		_desc.position = Vector2(92.0, 44.0)
		_desc.size = Vector2(maxf(60.0, size.x - 104.0), 56.0)
	queue_redraw()


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(r.position + Vector2(40.0, 4.0), Vector2(r.size.x - 40.0, r.size.y - 8.0)), UnderworldTheme.with_alpha(_accent, 0.12), UnderworldTheme.with_alpha(_accent, 0.0))
	draw_line(Vector2(80.0, r.size.y - 2.0), Vector2(r.size.x, r.size.y - 2.0), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, 0.9), 1.0)
	var c: Vector2 = Vector2(42.0, minf(r.size.y * 0.5, 50.0))
	var rc: Color = UnderworldTheme.rarity_color(_rarity)
	UnderworldTheme.draw_bevel_diamond(self, c, 34.0, _accent.darkened(0.55), rc, 0.0)
	if _icon != null:
		UnderworldTheme.draw_texture_fit(self, _icon, Rect2(c - Vector2(22.0, 22.0), Vector2(44.0, 44.0)), false)
	else:
		UnderworldTheme.draw_emblem(self, UnderworldTheme.emblem_for_slot(BoonPresenter.slot(_boon), BoonPresenter.god_id(_boon)), c, 15.0, _accent.lightened(0.15), true)
	var f: Font = UnderworldTheme.display_font()
	var tag: String = "%s · %s · LV.%d" % [_rarity.to_upper(), UnderworldTheme.slot_label(BoonPresenter.slot(_boon)), _level]
	var tw: float = f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
	var tx: float = r.size.x - tw - 8.0
	draw_string_outline(f, Vector2(tx, 32.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, 4, UnderworldTheme.INK)
	draw_string(f, Vector2(tx, 32.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, rc)
