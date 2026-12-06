class_name BoonRow
extends Control

## Compact build-inspector row: rarity diamond icon, god-tinted name, rarity/slot/level tags,
## wrapped description. Used by Pause (build inspector) and Run Summary.

const ROW_HEIGHT: float = 108.0
const COMPACT_HEIGHT: float = 60.0
const TAG_FS: int = 18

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
	if BoonPresenter.is_duo(entry.get("boon") as Resource):
		_rarity = "Duo"
	_level = int(entry.get("level", 1))
	_accent = BoonPresenter.accent(_boon)
	_icon = BoonPresenter.icon_texture(_boon)
	_show_desc = show_description
	if not show_description and custom_minimum_size.y > COMPACT_HEIGHT + 0.5:
		custom_minimum_size.y = COMPACT_HEIGHT
	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.text = BoonPresenter.display_name(_boon)
	# Compact (Run Summary) rows: pure warm ivory names so every row reads with zero strain;
	# the full inspector keeps a god-tinted ivory.
	var name_col: Color = UnderworldTheme.NAME_IVORY if not show_description else _accent.lerp(UnderworldTheme.IVORY, 0.3).lightened(0.12)
	_name.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.display_font(), 26, name_col, 5)
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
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
		_desc.label_settings = UnderworldTheme.make_label_settings(UnderworldTheme.body_medium_font(), 21, UnderworldTheme.IVORY.darkened(0.04))
		add_child(_desc)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if _name == null:
		return
	var tag_w: float = _tag_width() + 24.0
	if _desc == null:
		# Compact (Run Summary): name vertically centred beside the icon.
		_name.position = Vector2(84.0, 0.0)
		_name.size = Vector2(maxf(60.0, size.x - 84.0 - tag_w), size.y)
	else:
		_name.position = Vector2(92.0, 8.0)
		_name.size = Vector2(maxf(60.0, size.x - 92.0 - tag_w), 36.0)
	if _desc != null:
		_desc.position = Vector2(92.0, 44.0)
		_desc.size = Vector2(maxf(60.0, size.x - 104.0), 56.0)
	queue_redraw()


func _tag_text() -> String:
	if _rarity == "Duo":
		# Never "DUO · DUO": the Duo rarity *is* the slot.
		return "DUO · LV.%d" % _level
	return "%s · %s · LV.%d" % [_rarity.to_upper(), UnderworldTheme.slot_label(BoonPresenter.slot(_boon)), _level]


func _tag_width() -> float:
	return UnderworldTheme.display_font().get_string_size(_tag_text(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS).x


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	var compact: bool = _desc == null
	UnderworldTheme.draw_quad_hgradient(self, Rect2(r.position + Vector2(40.0, 3.0), Vector2(r.size.x - 40.0, r.size.y - 6.0)), UnderworldTheme.with_alpha(_accent, 0.2), UnderworldTheme.with_alpha(_accent, 0.03))
	if compact:
		# Subtle obsidian lift behind the text so names never sit on a muddy accent wash.
		UnderworldTheme.draw_quad_hgradient(self, Rect2(Vector2(84.0, 6.0), Vector2(r.size.x - 84.0, r.size.y - 12.0)), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.35), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.12))
	draw_line(Vector2(80.0, r.size.y - 1.5), Vector2(r.size.x, r.size.y - 1.5), UnderworldTheme.with_alpha(UnderworldTheme.GOLD_DEEP, 0.9), 1.0)
	var half: float = minf(34.0, r.size.y * 0.44) if compact else 34.0
	var c: Vector2 = Vector2(42.0, r.size.y * 0.5 if compact else minf(r.size.y * 0.5, 50.0))
	var rc: Color = UnderworldTheme.rarity_color(_rarity)
	UnderworldTheme.draw_bevel_diamond(self, c, half, _accent.darkened(0.55), rc, 0.0)
	var icon_half: float = half * 0.65
	if _icon != null:
		UnderworldTheme.draw_texture_fit(self, _icon, Rect2(c - Vector2(icon_half, icon_half), Vector2(icon_half, icon_half) * 2.0), false)
	else:
		UnderworldTheme.draw_emblem(self, UnderworldTheme.emblem_for_slot(BoonPresenter.slot(_boon), BoonPresenter.god_id(_boon)), c, half * 0.44, _accent.lightened(0.15), true)
	var f: Font = UnderworldTheme.display_font()
	var tag: String = _tag_text()
	var tw: float = f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS).x
	var tx: float = r.size.x - tw - 10.0
	var ty: float = r.size.y * 0.5 + 7.0 if compact else 32.0
	# Deep rarity pill (near-opaque ink, or crisp plum #241236 for EPIC) so the lifted tints
	# (EPIC #f2d8ff, HEROIC #ffd2dc) pop at >= 9:1 over any god wash.
	var plate: Rect2 = Rect2(tx - 10.0, ty - float(TAG_FS) - 1.0, tw + 16.0, float(TAG_FS) + 9.0)
	var plate_pts: PackedVector2Array = UnderworldTheme.chamfer_points(plate, 5.0)
	draw_colored_polygon(plate_pts, UnderworldTheme.rarity_pill_plate(_rarity))
	draw_polyline(UnderworldTheme.closed(plate_pts), UnderworldTheme.rarity_pill_rim(_rarity), 1.2 if _rarity == "Epic" else 1.0, true)
	draw_string_outline(f, Vector2(tx, ty), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS, 5, UnderworldTheme.INK)
	draw_string(f, Vector2(tx, ty), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS, UnderworldTheme.rarity_text_color(_rarity))
