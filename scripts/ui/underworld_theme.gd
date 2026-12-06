class_name UnderworldTheme
extends RefCounted

## STYXBORN illustrated underworld UI kit: palette, rarity/god colours, fonts, StyleBoxes,
## Theme factory and inked `_draw()` helpers (bevelled frames, Greek-key trim, diamonds,
## laurels, mythic emblems, fallback portrait busts, gold shimmer).

# --- Core palette (sampled from references/hades plates) -------------------------------
const INK: Color = Color(0.027, 0.022, 0.031, 1.0)
const OBSIDIAN: Color = Color(0.071, 0.062, 0.078, 1.0)
const OBSIDIAN_MID: Color = Color(0.118, 0.105, 0.118, 1.0)
const OBSIDIAN_LIGHT: Color = Color(0.205, 0.188, 0.188, 1.0)
const PLAQUE: Color = Color(0.215, 0.205, 0.195, 1.0)
const GOLD: Color = Color(0.85, 0.68, 0.30, 1.0)
const GOLD_BRIGHT: Color = Color(1.0, 0.88, 0.52, 1.0)
const GOLD_DIM: Color = Color(0.50, 0.38, 0.17, 1.0)
const GOLD_DEEP: Color = Color(0.30, 0.21, 0.08, 1.0)
const CRIMSON: Color = Color(0.80, 0.11, 0.11, 1.0)
const CRIMSON_BRIGHT: Color = Color(0.98, 0.24, 0.20, 1.0)
const BLOOD: Color = Color(0.42, 0.035, 0.045, 1.0)
const AMBER: Color = Color(1.0, 0.64, 0.20, 1.0)
const EMBER: Color = Color(1.0, 0.42, 0.10, 1.0)
const PARCHMENT: Color = Color(0.925, 0.905, 0.865, 1.0)
const PARCHMENT_SHADE: Color = Color(0.78, 0.745, 0.69, 1.0)
const BONE: Color = Color(0.93, 0.90, 0.84, 1.0)
const TEXT_DIM: Color = Color(0.60, 0.565, 0.53, 1.0)
const TEXT_INK: Color = Color(0.11, 0.095, 0.10, 1.0)
const JADE: Color = Color(0.25, 0.92, 0.52, 1.0)
const STYX_GREEN: Color = Color(0.10, 0.42, 0.29, 1.0)
const DARKNESS_VIOLET: Color = Color(0.66, 0.36, 1.0, 1.0)
const HEAL_GREEN: Color = Color(0.45, 1.0, 0.45, 1.0)
const BACKDROP: Color = Color(0.02, 0.015, 0.025, 0.82)
const IVORY: Color = Color(0.961, 0.937, 0.886, 1.0) # #f5efe2 — crisp card body text
const STAT_UP: Color = Color(0.431, 1.0, 0.667, 1.0) # #6effaa — emerald gain
const STAT_GOLD: Color = Color(1.0, 0.878, 0.478, 1.0) # #ffe07a — positive but below current
const STAT_DOWN: Color = Color(1.0, 0.42, 0.37, 1.0) # coral — genuine decrease only
const STAT_LOWER: Color = Color(1.0, 0.612, 0.431, 1.0) # #ff9c6e — weaker than what you carry
## Luminous warm gilded amber-coral (#ffb878) for god epithets / speaker subtitles on obsidian.
const SUBTITLE_GILT: Color = Color(1.0, 0.722, 0.471, 1.0)

# --- Rarity frames -----------------------------------------------------------------------
const RARITY_ORDER: Array[String] = ["Common", "Rare", "Epic", "Heroic", "Legendary", "Duo"]
const RARITY_COLORS: Dictionary = {
	"Common": Color(0.90, 0.87, 0.80, 1.0),
	"Rare": Color(0.30, 0.62, 1.0, 1.0),
	"Epic": Color(0.74, 0.36, 1.0, 1.0),
	"Heroic": Color(1.0, 0.30, 0.44, 1.0),
	"Legendary": Color(1.0, 0.62, 0.12, 1.0),
	"Duo": Color(0.78, 1.0, 0.28, 1.0)
}
## High-luminance rarity text tints for reading on obsidian cards (frames keep RARITY_COLORS).
const RARITY_TEXT_COLORS: Dictionary = {
	"Common": Color(0.941, 0.886, 0.776, 1.0), # #f0e2c6
	"Rare": Color(0.604, 0.847, 1.0, 1.0), # #9ad8ff
	"Epic": Color(0.949, 0.847, 1.0, 1.0), # #f2d8ff — luminous lavender-white on the plum plate
	"Heroic": Color(1.0, 0.824, 0.863, 1.0), # #ffd2dc — lifted for obsidian rarity pills
	"Legendary": Color(1.0, 0.80, 0.44, 1.0),
	"Duo": Color(0.541, 1.0, 0.941, 1.0) # #8afff0
}
## Warm ivory (#f6f0e2) for boon names in dense build lists (Run Summary).
const NAME_IVORY: Color = Color(0.965, 0.941, 0.886, 1.0)
const RARITY_MULT: Dictionary = {
	"Common": 1.0, "Rare": 1.3, "Epic": 1.6, "Heroic": 1.9, "Legendary": 2.2, "Duo": 1.5
}

# --- Speakers / gods ----------------------------------------------------------------------
const GOD_COLORS: Dictionary = {
	"zeus": Color(1.0, 0.88, 0.28, 1.0),
	"athena": Color(0.62, 0.80, 1.0, 1.0),
	"ares": Color(0.96, 0.20, 0.18, 1.0),
	"artemis": Color(0.42, 0.96, 0.46, 1.0),
	"poseidon": Color(0.18, 0.82, 0.96, 1.0),
	"duo": Color(0.78, 1.0, 0.28, 1.0),
	"charon": Color(0.62, 0.42, 1.0, 1.0),
	"nyxara": Color(0.90, 0.30, 0.86, 1.0),
	"kaelen": Color(0.98, 0.38, 0.20, 1.0)
}
const GOD_NAMES: Dictionary = {
	"zeus": "Zeus", "athena": "Athena", "ares": "Ares", "artemis": "Artemis",
	"poseidon": "Poseidon", "duo": "Duo Blessing", "charon": "Charon",
	"nyxara": "Nyxara", "kaelen": "Kaelen"
}
const GOD_TITLES: Dictionary = {
	"zeus": "King of Olympus", "athena": "Goddess of Wisdom", "ares": "God of War",
	"artemis": "Goddess of the Hunt", "poseidon": "God of the Seas",
	"duo": "Twin Olympian Accord", "charon": "Stygian Boatman",
	"nyxara": "The Obsidian Fury", "kaelen": "The Styxborn"
}
const SLOT_LABELS: Dictionary = {
	"attack": "ATTACK", "special": "SPECIAL", "dash": "DASH", "cast": "CAST",
	"call": "CALL", "passive": "PASSIVE", "duo": "DUO"
}

const FONT_DIR: String = "res://resources/themes/fonts/"
const THEME_PATH: String = "res://resources/themes/underworld_theme.tres"

static var _display_font: Font = null
static var _title_font: Font = null
static var _body_font: Font = null
static var _body_medium_font: Font = null
static var _theme: Theme = null
static var _diamond_tex: Texture2D = null
static var _diamond_tex_hot: Texture2D = null


# === Lookups ==============================================================================
static func god_color(god_id: String) -> Color:
	var key: String = god_id.to_lower()
	if GOD_COLORS.has(key):
		return GOD_COLORS[key] as Color
	return GOLD


static func god_name(god_id: String) -> String:
	var key: String = god_id.to_lower()
	if GOD_NAMES.has(key):
		return String(GOD_NAMES[key])
	return god_id.capitalize()


static func god_title(god_id: String) -> String:
	var key: String = god_id.to_lower()
	if GOD_TITLES.has(key):
		return String(GOD_TITLES[key])
	return ""


static func rarity_color(rarity: String) -> Color:
	if RARITY_COLORS.has(rarity):
		return RARITY_COLORS[rarity] as Color
	return RARITY_COLORS["Common"] as Color


static func rarity_text_color(rarity: String) -> Color:
	if RARITY_TEXT_COLORS.has(rarity):
		return RARITY_TEXT_COLORS[rarity] as Color
	return RARITY_TEXT_COLORS["Common"] as Color


## Boon card TITLE tints, driven strictly by rarity (matches the Victory ledger): luminous enough to
## stay high-contrast on the dark (and selected) card slab — Duo is a bright pale mint-ivory, never a
## dark green that recedes into the obsidian.
const RARITY_TITLE_COLORS: Dictionary = {
	"Common": Color(1.0, 0.957, 0.863, 1.0), # #fff4dc warm ivory
	"Rare": Color(0.588, 0.863, 1.0, 1.0), # #96dcff sky-blue
	"Epic": Color(0.918, 0.749, 1.0, 1.0), # #eabfff lavender
	"Heroic": Color(1.0, 0.620, 0.714, 1.0), # #ff9eb6 rose-crimson
	"Legendary": Color(1.0, 0.80, 0.44, 1.0), # #ffcc70 amber-gold
	"Duo": Color(0.824, 1.0, 0.902, 1.0) # #d2ffe6 pale mint-ivory
}
## Unified Olympian modal header: god name in gleaming antique gold-ivory, epithet in parchment-gold.
const HEADER_NAME_GOLD: Color = Color(1.0, 0.902, 0.639, 1.0) # #ffe6a3
const HEADER_EPITHET_GOLD: Color = Color(0.886, 0.784, 0.588, 1.0) # #e2c896


static func rarity_title_color(rarity: String) -> Color:
	if RARITY_TITLE_COLORS.has(rarity):
		return RARITY_TITLE_COLORS[rarity] as Color
	return RARITY_TITLE_COLORS["Common"] as Color


## Deep crisp plum plate (#241236) behind EPIC pills so the lavender-white text punches like
## HEROIC / DUO; other rarities keep the near-opaque ink plate.
const EPIC_PILL_PLATE: Color = Color(0.141, 0.071, 0.212, 0.96)


static func rarity_pill_plate(rarity: String) -> Color:
	if rarity == "Epic":
		return EPIC_PILL_PLATE
	return with_alpha(INK, 0.9)


static func rarity_pill_rim(rarity: String) -> Color:
	## Pill border: EPIC lifts to the bright lavender-white text tint, others a soft rarity rim.
	if rarity == "Epic":
		return with_alpha(rarity_text_color(rarity), 0.9)
	return with_alpha(rarity_color(rarity), 0.55)


static func format_thousands(value: int) -> String:
	## 12880 -> "12,880" (sign-aware).
	var digits: String = str(absi(value))
	var out: String = ""
	var n: int = digits.length()
	for i: int in range(n):
		if i > 0 and (n - i) % 3 == 0:
			out += ","
		out += digits[i]
	return ("-" if value < 0 else "") + out


static func portrait_texture(speaker_id: String) -> Texture2D:
	## Painted bust lookup. Accepts "athena", "portrait_athena" or a full res:// path and
	## tries both on-disk naming schemes (portraits/portrait_<id>.png and portraits/<id>.png).
	var id: String = speaker_id.strip_edges()
	if id.is_empty():
		return null
	if id.begins_with("res://"):
		return AssetRegistry.get_texture(id)
	id = id.to_lower().get_file().trim_suffix(".png").trim_prefix("portrait_")
	for candidate: String in ["portraits/portrait_%s.png" % id, "portraits/%s.png" % id]:
		var tex: Texture2D = AssetRegistry.get_texture(candidate)
		if tex != null:
			return tex
	return null


static func rarity_mult(rarity: String) -> float:
	if RARITY_MULT.has(rarity):
		return float(RARITY_MULT[rarity])
	return 1.0


static func slot_label(slot: String) -> String:
	if SLOT_LABELS.has(slot):
		return String(SLOT_LABELS[slot])
	return slot.to_upper()


static func to_roman(value: int) -> String:
	var n: int = clampi(value, 1, 3999)
	var nums: Array[int] = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1]
	var syms: Array[String] = ["M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"]
	var out: String = ""
	for i: int in range(nums.size()):
		while n >= nums[i]:
			out += syms[i]
			n -= nums[i]
	return out


static func format_time(seconds: float) -> String:
	var total: int = int(maxf(0.0, seconds))
	return "%d:%02d" % [floori(float(total) / 60.0), total % 60]


# === Fonts ================================================================================
static func _load_font_file(file_name: String) -> FontFile:
	var path: String = FONT_DIR + file_name
	if ResourceLoader.exists(path):
		return load(path) as FontFile
	return null


static func _system_fallback(names: PackedStringArray, weight: int) -> Font:
	var sf: SystemFont = SystemFont.new()
	sf.font_names = names
	sf.font_weight = weight
	return sf


static func display_font() -> Font:
	if _display_font != null:
		return _display_font
	var base: FontFile = _load_font_file("Cinzel-Variable.ttf")
	if base != null:
		var fv: FontVariation = FontVariation.new()
		fv.base_font = base
		var tag: int = TextServerManager.get_primary_interface().name_to_tag("wght")
		fv.variation_opentype = {tag: 760}
		fv.spacing_glyph = 1
		_display_font = fv
	else:
		_display_font = _system_fallback(PackedStringArray(["Cinzel", "Trajan Pro", "Constantia", "Palatino Linotype", "Georgia"]), 700)
	return _display_font


static func title_font() -> Font:
	if _title_font != null:
		return _title_font
	var base: FontFile = _load_font_file("CinzelDecorative-Bold.ttf")
	if base != null:
		_title_font = base
	else:
		_title_font = display_font()
	return _title_font


static func body_font() -> Font:
	if _body_font != null:
		return _body_font
	var base: FontFile = _load_font_file("AlegreyaSans-Bold.ttf")
	if base != null:
		_body_font = base
	else:
		_body_font = _system_fallback(PackedStringArray(["Alegreya Sans", "Segoe UI", "Calibri", "Arial"]), 700)
	return _body_font


static func body_medium_font() -> Font:
	if _body_medium_font != null:
		return _body_medium_font
	var base: FontFile = _load_font_file("AlegreyaSans-Medium.ttf")
	if base != null:
		_body_medium_font = base
	else:
		_body_medium_font = _system_fallback(PackedStringArray(["Alegreya Sans", "Segoe UI", "Calibri", "Arial"]), 500)
	return _body_medium_font


# === StyleBoxes / Theme ===================================================================
static func make_box(bg: Color, border: Color, border_w: int = 2, corner: int = 2, pad_x: float = 16.0, pad_y: float = 10.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(corner)
	sb.corner_detail = 3
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.anti_aliasing = true
	return sb


static func make_glow_box(bg: Color, border: Color, glow: Color, border_w: int = 2, glow_size: int = 10) -> StyleBoxFlat:
	var sb: StyleBoxFlat = make_box(bg, border, border_w, 2, 28.0, 12.0)
	sb.shadow_color = glow
	sb.shadow_size = glow_size
	return sb


static func make_label_settings(font: Font, size_px: int, color: Color, outline_px: int = 0, outline_color: Color = INK, shadow: bool = false) -> LabelSettings:
	var ls: LabelSettings = LabelSettings.new()
	ls.font = font
	ls.font_size = size_px
	ls.font_color = color
	ls.outline_size = outline_px
	ls.outline_color = outline_color
	if shadow:
		ls.shadow_size = 6
		ls.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
		ls.shadow_offset = Vector2(0.0, 3.0)
	return ls


static func diamond_texture(hot: bool) -> Texture2D:
	if hot and _diamond_tex_hot != null:
		return _diamond_tex_hot
	if not hot and _diamond_tex != null:
		return _diamond_tex
	var px: int = 28
	var img: Image = Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var half: float = float(px) * 0.5
	for y: int in range(px):
		for x: int in range(px):
			var d: float = absf(float(x) + 0.5 - half) + absf(float(y) + 0.5 - half)
			if d <= half - 1.0:
				var c: Color = INK
				if d <= half - 4.0:
					c = GOLD_BRIGHT if hot else GOLD
				if d <= half - 9.0:
					c = CRIMSON_BRIGHT if hot else BLOOD
				img.set_pixel(x, y, c)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	if hot:
		_diamond_tex_hot = tex
	else:
		_diamond_tex = tex
	return tex


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	if ResourceLoader.exists(THEME_PATH):
		var loaded: Theme = load(THEME_PATH) as Theme
		if loaded != null:
			_theme = loaded
			return _theme
	_theme = build_theme()
	return _theme


static func build_theme() -> Theme:
	var t: Theme = Theme.new()
	t.default_font = body_font()
	t.default_font_size = 24

	# Buttons — obsidian slabs with gold trim, crimson-gold hover glow.
	var normal: StyleBoxFlat = make_box(Color(0.055, 0.047, 0.06, 0.94), GOLD_DIM, 2, 2, 34.0, 12.0)
	var hover: StyleBoxFlat = make_glow_box(Color(0.17, 0.06, 0.055, 0.97), GOLD, Color(0.95, 0.35, 0.12, 0.28), 2, 12)
	var pressed: StyleBoxFlat = make_glow_box(Color(0.36, 0.05, 0.05, 1.0), GOLD_BRIGHT, Color(1.0, 0.5, 0.15, 0.4), 3, 14)
	var focus: StyleBoxFlat = make_box(Color(0.0, 0.0, 0.0, 0.0), GOLD_BRIGHT, 3, 2, 34.0, 12.0)
	focus.draw_center = false
	focus.shadow_color = Color(1.0, 0.72, 0.25, 0.30)
	focus.shadow_size = 12
	var disabled: StyleBoxFlat = make_box(Color(0.05, 0.045, 0.05, 0.75), Color(0.25, 0.22, 0.2, 1.0), 2, 2, 34.0, 12.0)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_font("font", "Button", display_font())
	t.set_font_size("font_size", "Button", 28)
	t.set_color("font_color", "Button", BONE)
	t.set_color("font_hover_color", "Button", GOLD_BRIGHT)
	t.set_color("font_focus_color", "Button", GOLD_BRIGHT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.39, 0.36, 1.0))
	t.set_color("font_outline_color", "Button", INK)
	t.set_constant("outline_size", "Button", 4)
	t.set_constant("h_separation", "Button", 12)

	# Labels
	t.set_font("font", "Label", body_font())
	t.set_font_size("font_size", "Label", 24)
	t.set_color("font_color", "Label", BONE)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 0)
	t.set_constant("line_spacing", "Label", 2)

	# Panels
	t.set_stylebox("panel", "PanelContainer", make_box(Color(0.06, 0.05, 0.065, 0.94), GOLD_DIM, 2, 2, 18.0, 14.0))
	t.set_stylebox("panel", "Panel", make_box(Color(0.06, 0.05, 0.065, 0.94), GOLD_DIM, 2, 2, 18.0, 14.0))

	# Sliders — crimson filled channel with diamond grabbers.
	var slider: StyleBoxFlat = make_box(Color(0.04, 0.035, 0.04, 1.0), GOLD_DIM, 2, 1, 0.0, 6.0)
	var grab_area: StyleBoxFlat = make_box(Color(0.62, 0.09, 0.07, 1.0), Color(0.95, 0.45, 0.2, 1.0), 1, 1, 0.0, 6.0)
	var grab_hot: StyleBoxFlat = make_box(Color(0.86, 0.18, 0.1, 1.0), GOLD_BRIGHT, 1, 1, 0.0, 6.0)
	t.set_stylebox("slider", "HSlider", slider)
	t.set_stylebox("grabber_area", "HSlider", grab_area)
	t.set_stylebox("grabber_area_highlight", "HSlider", grab_hot)
	t.set_icon("grabber", "HSlider", diamond_texture(false))
	t.set_icon("grabber_highlight", "HSlider", diamond_texture(true))
	t.set_stylebox("focus", "HSlider", make_box(Color(0.0, 0.0, 0.0, 0.0), GOLD_BRIGHT, 2, 2, 0.0, 0.0))

	# Scrollbars
	var scroll_bg: StyleBoxFlat = make_box(Color(0.03, 0.025, 0.03, 0.8), Color(0.2, 0.17, 0.12, 1.0), 1, 2, 4.0, 4.0)
	var scroll_grab: StyleBoxFlat = make_box(GOLD_DIM, GOLD, 1, 2, 4.0, 4.0)
	var scroll_grab_hot: StyleBoxFlat = make_box(GOLD, GOLD_BRIGHT, 1, 2, 4.0, 4.0)
	t.set_stylebox("scroll", "VScrollBar", scroll_bg)
	t.set_stylebox("grabber", "VScrollBar", scroll_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", scroll_grab_hot)
	t.set_stylebox("grabber_pressed", "VScrollBar", scroll_grab_hot)

	# Tooltips
	t.set_stylebox("panel", "TooltipPanel", make_box(Color(0.06, 0.05, 0.065, 0.97), GOLD, 2, 2, 12.0, 8.0))
	t.set_font("font", "TooltipLabel", body_font())
	t.set_color("font_color", "TooltipLabel", BONE)
	return t


# === Geometry helpers =====================================================================
static func chamfer_points(r: Rect2, c: float) -> PackedVector2Array:
	var k: float = minf(c, minf(r.size.x, r.size.y) * 0.45)
	var pts: PackedVector2Array = PackedVector2Array()
	pts.append(Vector2(r.position.x + k, r.position.y))
	pts.append(Vector2(r.end.x - k, r.position.y))
	pts.append(Vector2(r.end.x, r.position.y + k))
	pts.append(Vector2(r.end.x, r.end.y - k))
	pts.append(Vector2(r.end.x - k, r.end.y))
	pts.append(Vector2(r.position.x + k, r.end.y))
	pts.append(Vector2(r.position.x, r.end.y - k))
	pts.append(Vector2(r.position.x, r.position.y + k))
	return pts


static func closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = pts.duplicate()
	if pts.size() > 0:
		out.append(pts[0])
	return out


static func ellipse_points(center: Vector2, radii: Vector2, segments: int, rot: float = 0.0) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = maxi(segments, 6)
	for i: int in range(n):
		var a: float = TAU * float(i) / float(n)
		var p: Vector2 = Vector2(cos(a) * radii.x, sin(a) * radii.y).rotated(rot)
		pts.append(center + p)
	return pts


static func diamond_points(center: Vector2, half: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -half.y), center + Vector2(half.x, 0.0),
		center + Vector2(0.0, half.y), center + Vector2(-half.x, 0.0)
	])


static func transform_points(src: Array[Vector2], center: Vector2, scale_v: Vector2, rot: float = 0.0) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in src:
		out.append(center + (p * scale_v).rotated(rot))
	return out


static func with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


# === Draw primitives ======================================================================
static func draw_quad_gradient(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	var pts: PackedVector2Array = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	ci.draw_primitive(pts, PackedColorArray([top, top, bottom, bottom]), PackedVector2Array())


static func draw_quad_hgradient(ci: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	var pts: PackedVector2Array = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	ci.draw_primitive(pts, PackedColorArray([left, right, right, left]), PackedVector2Array())


static func draw_radial_glow(ci: CanvasItem, center: Vector2, radius: float, color: Color, rings: int = 10) -> void:
	## Smooth radial bloom. Keeps the alpha profile of the old stacked-circle glow (`rings`
	## still controls how dense the core is) but renders it as one vertex-coloured annulus mesh,
	## so there are no stepped concentric bands.
	if radius <= 1.0 or color.a <= 0.001:
		return
	var n: int = maxi(rings, 2)
	_ensure_glow_mesh()
	var steps: int = GLOW_RADIAL_STEPS
	var segs: int = GLOW_SEGMENTS
	var gap: float = 0.92 / float(n)
	var pts: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	pts.resize((steps + 1) * segs)
	cols.resize((steps + 1) * segs)
	for k: int in range(steps + 1):
		var s: float = float(k) / float(steps)
		# Composite coverage of n soft-edged discs at normalised radius s.
		var keep: float = 1.0
		for i: int in range(n):
			var t: float = float(i) / float(n)
			var rr: float = 1.0 - t * 0.92
			var cov: float = clampf((rr - s) / gap + 0.5, 0.0, 1.0)
			keep *= 1.0 - color.a * (0.06 + 0.10 * t) * cov
		var a: float = (1.0 - keep) * (1.0 - smoothstep(0.82, 1.0, s))
		var c: Color = Color(color.r, color.g, color.b, a)
		var rad: float = radius * s
		for j: int in range(segs):
			var idx: int = k * segs + j
			pts[idx] = center + _glow_dirs[j] * rad
			cols[idx] = c
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _glow_indices, pts, cols)


const GLOW_RADIAL_STEPS: int = 22
const GLOW_SEGMENTS: int = 48
static var _glow_dirs: PackedVector2Array = PackedVector2Array()
static var _glow_indices: PackedInt32Array = PackedInt32Array()


static func _ensure_glow_mesh() -> void:
	if not _glow_dirs.is_empty():
		return
	for j: int in range(GLOW_SEGMENTS):
		_glow_dirs.append(Vector2.from_angle(TAU * float(j) / float(GLOW_SEGMENTS)))
	for k: int in range(GLOW_RADIAL_STEPS):
		for j: int in range(GLOW_SEGMENTS):
			var j2: int = (j + 1) % GLOW_SEGMENTS
			var a: int = k * GLOW_SEGMENTS + j
			var b: int = k * GLOW_SEGMENTS + j2
			var c: int = (k + 1) * GLOW_SEGMENTS + j
			var d: int = (k + 1) * GLOW_SEGMENTS + j2
			_glow_indices.append_array(PackedInt32Array([a, c, b, b, c, d]))


static func draw_corner_filigree(ci: CanvasItem, r: Rect2, color: Color, arm: float = 46.0) -> void:
	## Ornate gold corner brackets: inked L-arm, double scroll curl and leaf tip on each corner.
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var dirs: Array[Vector2] = [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]
	for i: int in range(4):
		var c: Vector2 = corners[i]
		var d: Vector2 = dirs[i]
		var hx: Vector2 = Vector2(d.x, 0.0)
		var vy: Vector2 = Vector2(0.0, d.y)
		var l_pts: PackedVector2Array = PackedVector2Array([c + hx * arm, c, c + vy * arm])
		ci.draw_polyline(l_pts, INK, 7.0, true)
		ci.draw_polyline(l_pts, color, 3.0, true)
		var inner: PackedVector2Array = PackedVector2Array([c + d * 9.0 + hx * arm * 0.62, c + d * 9.0, c + d * 9.0 + vy * arm * 0.62])
		ci.draw_polyline(inner, with_alpha(color.darkened(0.2), color.a * 0.9), 1.5, true)
		# Scroll curls riding each arm.
		for axis: Vector2 in [hx, vy]:
			var curl_c: Vector2 = c + axis * (arm + 8.0) + (d - axis) * 6.0
			var base_ang: float = (d - axis).angle()
			ci.draw_arc(curl_c, 7.0, base_ang + PI * 0.2, base_ang + PI * 1.7, 12, INK, 5.0, true)
			ci.draw_arc(curl_c, 7.0, base_ang + PI * 0.2, base_ang + PI * 1.7, 12, color, 2.2, true)
		draw_diamond(ci, c + d * 15.0, Vector2(6.0, 6.0), color.lightened(0.15), INK, 1.5)
		draw_leaf(ci, c + d * 20.0, d.normalized(), 22.0, 6.0, with_alpha(color, color.a * 0.85))


static func draw_diamond(ci: CanvasItem, center: Vector2, half: Vector2, fill: Color, border: Color, border_w: float = 3.0) -> void:
	if half.x < 1.0 or half.y < 1.0:
		return
	var pts: PackedVector2Array = diamond_points(center, half)
	# 4-point fill as a batched primitive (no per-diamond polygon draw call).
	ci.draw_primitive(pts, PackedColorArray([fill, fill, fill, fill]), PackedVector2Array())
	if border_w > 0.0:
		ci.draw_polyline(closed(diamond_points(center, half + Vector2(border_w, border_w) * 0.7)), INK, border_w + 3.0, true)
		ci.draw_polyline(closed(pts), border, border_w, true)


static func draw_bevel_diamond(ci: CanvasItem, center: Vector2, half: float, fill: Color, frame: Color, glow: float = 0.0) -> void:
	## Hades-style boon diamond: ink rim, double rarity frame, inner bevel shading.
	if half < 4.0:
		return
	if glow > 0.0:
		draw_radial_glow(ci, center, half * 1.6, with_alpha(frame, glow), 8)
	draw_diamond(ci, center, Vector2(half + 6.0, half + 6.0), INK, INK, 0.0)
	draw_diamond(ci, center, Vector2(half + 2.0, half + 2.0), frame.darkened(0.45), frame, 2.5)
	draw_diamond(ci, center, Vector2(half - 5.0, half - 5.0), fill, frame.lightened(0.15), 2.0)
	# Bevel: lit upper-left facets, shadowed lower-right.
	var h: float = half - 5.0
	var top: Vector2 = center + Vector2(0.0, -h)
	var left: Vector2 = center + Vector2(-h, 0.0)
	var right: Vector2 = center + Vector2(h, 0.0)
	var bottom: Vector2 = center + Vector2(0.0, h)
	ci.draw_primitive(PackedVector2Array([top, center, left]), PackedColorArray([with_alpha(Color.WHITE, 0.16), with_alpha(Color.WHITE, 0.0), with_alpha(Color.WHITE, 0.06)]), PackedVector2Array())
	ci.draw_primitive(PackedVector2Array([bottom, center, right]), PackedColorArray([with_alpha(INK, 0.45), with_alpha(INK, 0.0), with_alpha(INK, 0.25)]), PackedVector2Array())


static func draw_ornate_frame(ci: CanvasItem, r: Rect2, fill: Color, trim: Color, chamfer: float = 14.0, trim_w: float = 3.0, shadow: bool = true) -> void:
	if r.size.x < chamfer * 2.0 + 4.0 or r.size.y < chamfer * 2.0 + 4.0:
		return
	if shadow:
		ci.draw_colored_polygon(chamfer_points(Rect2(r.position + Vector2(0.0, 8.0), r.size).grow(6.0), chamfer + 4.0), Color(0.0, 0.0, 0.0, 0.45))
	ci.draw_colored_polygon(chamfer_points(r, chamfer), fill)
	var inner: Rect2 = r.grow(-chamfer * 0.6)
	draw_quad_gradient(ci, inner, with_alpha(Color.WHITE, 0.045), with_alpha(INK, 0.30))
	ci.draw_polyline(closed(chamfer_points(r, chamfer)), INK, trim_w + 4.0, true)
	ci.draw_polyline(closed(chamfer_points(r, chamfer)), trim, trim_w, true)
	ci.draw_polyline(closed(chamfer_points(r.grow(-7.0), maxf(chamfer - 4.0, 2.0))), with_alpha(trim.darkened(0.35), 0.75), 1.0, true)
	# Corner studs on each chamfer.
	var k: float = minf(chamfer, minf(r.size.x, r.size.y) * 0.45) * 0.5
	var studs: Array[Vector2] = [
		r.position + Vector2(k, k), Vector2(r.end.x - k, r.position.y + k),
		r.end - Vector2(k, k), Vector2(r.position.x + k, r.end.y - k)
	]
	for s: Vector2 in studs:
		draw_diamond(ci, s, Vector2(4.5, 4.5), trim.lightened(0.2), INK, 0.0)


static func draw_greek_key(ci: CanvasItem, r: Rect2, color: Color, line_w: float = 2.0) -> void:
	## Continuous meander band filling `r` horizontally (unit = band height).
	## Perf: every rule + meander segment goes into ONE draw_multiline command (1 draw call),
	## instead of one antialiased polyline per meander (~40-90 draw calls per band).
	var h: float = r.size.y
	if h < 6.0 or r.size.x < h:
		return
	var inset: float = h * 0.18
	var u: float = h - inset * 2.0
	var y0: float = r.position.y + inset
	var count: int = int(floor(r.size.x / (u * 1.25)))
	var step: float = r.size.x / float(maxi(count, 1))
	var segs: PackedVector2Array = PackedVector2Array()
	segs.resize(4 + count * 14)
	segs[0] = Vector2(r.position.x, r.position.y)
	segs[1] = Vector2(r.end.x, r.position.y)
	segs[2] = Vector2(r.position.x, r.end.y)
	segs[3] = Vector2(r.end.x, r.end.y)
	var w: int = 4
	for i: int in range(count):
		var x: float = r.position.x + float(i) * step + (step - u) * 0.5
		var pts: Array[Vector2] = [
			Vector2(x, y0 + u), Vector2(x, y0), Vector2(x + u, y0), Vector2(x + u, y0 + u * 0.78),
			Vector2(x + u * 0.28, y0 + u * 0.78), Vector2(x + u * 0.28, y0 + u * 0.3),
			Vector2(x + u * 0.68, y0 + u * 0.3), Vector2(x + u * 0.68, y0 + u * 0.55)
		]
		for k: int in range(7):
			segs[w] = pts[k]
			segs[w + 1] = pts[k + 1]
			w += 2
	ci.draw_multiline(segs, color, line_w, true)


static func draw_filigree_rule(ci: CanvasItem, center: Vector2, half_w: float, color: Color) -> void:
	## Ornamental horizontal rule: tapered gold line, centre diamond, curled terminals.
	if half_w < 10.0:
		return
	var l: Vector2 = center - Vector2(half_w, 0.0)
	var rr: Vector2 = center + Vector2(half_w, 0.0)
	ci.draw_primitive(PackedVector2Array([l, center + Vector2(0.0, -2.0), center + Vector2(0.0, 2.0)]), PackedColorArray([with_alpha(color, 0.0), color, color]), PackedVector2Array())
	ci.draw_primitive(PackedVector2Array([rr, center + Vector2(0.0, 2.0), center + Vector2(0.0, -2.0)]), PackedColorArray([with_alpha(color, 0.0), color, color]), PackedVector2Array())
	draw_diamond(ci, center, Vector2(9.0, 9.0), color, INK, 2.0)
	draw_diamond(ci, center, Vector2(3.5, 3.5), INK, INK, 0.0)
	for side: float in [-1.0, 1.0]:
		var p: Vector2 = center + Vector2(side * 26.0, 0.0)
		ci.draw_arc(p + Vector2(side * 8.0, -6.0), 6.0, 0.0, TAU * 0.75, 12, color, 1.6, true)
		draw_diamond(ci, center + Vector2(side * half_w * 0.55, 0.0), Vector2(4.0, 4.0), color, INK, 0.0)


static func draw_leaf(ci: CanvasItem, base: Vector2, dir: Vector2, length: float, width: float, color: Color) -> void:
	if length < 3.0 or width < 1.0 or dir.length_squared() < 0.0001:
		return
	var d: Vector2 = dir.normalized()
	var p: Vector2 = Vector2(-d.y, d.x)
	var pts: PackedVector2Array = PackedVector2Array([
		base, base + d * length * 0.3 + p * width * 0.85, base + d * length * 0.65 + p * width * 0.7,
		base + d * length, base + d * length * 0.65 - p * width * 0.45, base + d * length * 0.3 - p * width * 0.5
	])
	ci.draw_colored_polygon(pts, color)
	ci.draw_polyline(closed(pts), INK, 1.5, true)


static func draw_laurel(ci: CanvasItem, base: Vector2, length: float, angle: float, leaf_count: int, col_a: Color, col_b: Color, mirror: bool = false) -> void:
	## Curved laurel/flame branch rising from `base` at `angle`, leaves alternate sides.
	var dir: Vector2 = Vector2.from_angle(angle)
	var side: float = -1.0 if mirror else 1.0
	var perp: Vector2 = Vector2(-dir.y, dir.x) * side
	var stem: PackedVector2Array = PackedVector2Array()
	var n: int = maxi(leaf_count, 2)
	for i: int in range(n + 1):
		var t: float = float(i) / float(n)
		stem.append(base + dir * length * t + perp * sin(t * PI) * length * 0.12)
	ci.draw_polyline(stem, INK, 4.0, true)
	ci.draw_polyline(stem, col_a.darkened(0.3), 2.0, true)
	for i: int in range(1, n + 1):
		var t: float = float(i) / float(n)
		var at: Vector2 = stem[i]
		var leaf_dir: Vector2 = (dir + perp * (0.9 if i % 2 == 0 else -0.9)).normalized()
		var leaf_len: float = length * (0.30 - t * 0.12)
		draw_leaf(ci, at, leaf_dir, leaf_len, leaf_len * 0.32, col_a.lerp(col_b, t))
	draw_leaf(ci, stem[n], dir, length * 0.2, length * 0.07, col_b)


static func draw_shimmer(ci: CanvasItem, r: Rect2, phase: float, color: Color, band: float = 90.0) -> void:
	## Diagonal gold glint sweeping across `r`; phase 0..1.
	if r.size.x < 8.0 or r.size.y < 4.0:
		return
	var span: float = r.size.x + band * 2.0 + r.size.y * 0.5
	var cx: float = r.position.x - band - r.size.y * 0.25 + span * fposmod(phase, 1.0)
	var slant: float = r.size.y * 0.35
	var x0: float = clampf(cx - band * 0.5, r.position.x, r.end.x)
	var x1: float = clampf(cx, r.position.x, r.end.x)
	var x2: float = clampf(cx + band * 0.5, r.position.x, r.end.x)
	var xs0: float = clampf(cx - band * 0.5 - slant, r.position.x, r.end.x)
	var xs1: float = clampf(cx - slant, r.position.x, r.end.x)
	var xs2: float = clampf(cx + band * 0.5 - slant, r.position.x, r.end.x)
	# Fade the glint as it enters/leaves the rect so clamping never shows a hard edge.
	var inside: float = clampf(minf(cx - r.position.x, r.end.x - cx) / maxf(band, 1.0), 0.0, 1.0)
	if inside <= 0.01:
		return
	color = with_alpha(color, color.a * inside)
	var clear: Color = with_alpha(color, 0.0)
	if x1 - x0 > 0.5 and xs1 - xs0 > 0.5:
		ci.draw_primitive(PackedVector2Array([Vector2(x0, r.position.y), Vector2(x1, r.position.y), Vector2(xs1, r.end.y), Vector2(xs0, r.end.y)]), PackedColorArray([clear, color, color, clear]), PackedVector2Array())
	if x2 - x1 > 0.5 and xs2 - xs1 > 0.5:
		ci.draw_primitive(PackedVector2Array([Vector2(x1, r.position.y), Vector2(x2, r.position.y), Vector2(xs2, r.end.y), Vector2(xs1, r.end.y)]), PackedColorArray([color, clear, clear, color]), PackedVector2Array())


static func draw_parchment_frame(ci: CanvasItem, r: Rect2, accent: Color, seed_val: int = 7, flourish: bool = true, crack_margin: float = 0.0) -> void:
	## Cracked parchment dialogue/summary box with double gold rim, ember foot band and flourish.
	## `crack_margin` > 0 confines every weathering crack / edge tear to that outer band, so no
	## line ever crosses the text area (callers draw their text after this frame).
	if r.size.x < 60.0 or r.size.y < 40.0:
		return
	ci.draw_rect(Rect2(r.position + Vector2(10.0, 14.0), r.size), Color(0.0, 0.0, 0.0, 0.55))
	ci.draw_rect(r.grow(7.0), INK)
	ci.draw_rect(r.grow(4.0), GOLD)
	ci.draw_rect(r.grow(1.5), GOLD_DEEP)
	draw_quad_gradient(ci, r, PARCHMENT.lightened(0.04), PARCHMENT.darkened(0.06))
	# Painterly corner shading.
	draw_quad_hgradient(ci, Rect2(r.position, Vector2(r.size.x * 0.12, r.size.y)), with_alpha(PARCHMENT_SHADE, 0.55), with_alpha(PARCHMENT_SHADE, 0.0))
	draw_quad_gradient(ci, Rect2(Vector2(r.position.x, r.end.y - r.size.y * 0.18), Vector2(r.size.x, r.size.y * 0.18)), with_alpha(PARCHMENT_SHADE, 0.0), with_alpha(PARCHMENT_SHADE, 0.6))
	# Hairline cracks.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	if crack_margin > 0.0:
		_draw_edge_tears(ci, r, rng, crack_margin)
	for i: int in range(5 if crack_margin <= 0.0 else 0):
		var start: Vector2 = r.position + Vector2(rng.randf_range(0.05, 0.95) * r.size.x, (0.0 if i % 2 == 0 else 1.0) * r.size.y)
		var crack: PackedVector2Array = PackedVector2Array([start])
		var p: Vector2 = start
		var dir_y: float = 1.0 if i % 2 == 0 else -1.0
		for _s: int in range(5):
			p += Vector2(rng.randf_range(-38.0, 38.0), dir_y * rng.randf_range(10.0, 26.0))
			p.x = clampf(p.x, r.position.x + 4.0, r.end.x - 4.0)
			p.y = clampf(p.y, r.position.y + 2.0, r.end.y - 2.0)
			crack.append(p)
		ci.draw_polyline(crack, with_alpha(PARCHMENT_SHADE.darkened(0.15), 0.8), 1.4, true)
	# Inner thin gold rule.
	ci.draw_rect(r.grow(-10.0), with_alpha(GOLD_DIM, 0.55), false, 1.5)
	# Ember foot band (ref plates: crimson/orange strip under the box).
	var foot: Rect2 = Rect2(Vector2(r.position.x - 4.0, r.end.y + 7.0), Vector2(r.size.x + 8.0, 7.0))
	draw_quad_hgradient(ci, foot, BLOOD, EMBER.lerp(accent, 0.25))
	ci.draw_rect(foot.grow(1.0), INK, false, 2.0)
	if not flourish:
		return
	# Top-right gold flourish scroll.
	var tr: Vector2 = Vector2(r.end.x, r.position.y)
	for k: int in range(3):
		var rad: float = 14.0 + float(k) * 7.0
		ci.draw_arc(tr + Vector2(-34.0 - float(k) * 10.0, -8.0), rad, PI * 1.05, PI * 1.95, 14, INK, 5.0, true)
		ci.draw_arc(tr + Vector2(-34.0 - float(k) * 10.0, -8.0), rad, PI * 1.05, PI * 1.95, 14, GOLD_BRIGHT if k == 0 else GOLD, 2.5, true)
	draw_leaf(ci, tr + Vector2(-8.0, -6.0), Vector2(-1.0, -0.6), 40.0, 9.0, GOLD)
	draw_leaf(ci, tr + Vector2(-8.0, -6.0), Vector2(-1.0, 0.35), 32.0, 7.0, GOLD_DIM)


static func _draw_edge_tears(ci: CanvasItem, r: Rect2, rng: RandomNumberGenerator, margin: float) -> void:
	## Weathered hairline tears that start on an edge and wander ALONG it, never deeper than
	## `margin` px into the sheet (2 per long edge, 1 per short edge).
	var col: Color = with_alpha(PARCHMENT_SHADE.darkened(0.15), 0.8)
	var edges: Array[int] = [0, 0, 1, 1, 2, 3]
	for e: int in edges:
		var horizontal: bool = e < 2
		var t0: float = rng.randf_range(0.08, 0.92)
		var depth: float = 2.0
		var along: float = (r.size.x if horizontal else r.size.y) * t0
		var pts: PackedVector2Array = PackedVector2Array()
		var dir: float = -1.0 if rng.randf() < 0.5 else 1.0
		for _s: int in range(6):
			var p: Vector2
			match e:
				0:
					p = Vector2(r.position.x + along, r.position.y + depth)
				1:
					p = Vector2(r.position.x + along, r.end.y - depth)
				2:
					p = Vector2(r.position.x + depth, r.position.y + along)
				_:
					p = Vector2(r.end.x - depth, r.position.y + along)
			pts.append(p)
			along = clampf(along + dir * rng.randf_range(12.0, 30.0), 4.0, (r.size.x if horizontal else r.size.y) - 4.0)
			depth = clampf(depth + rng.randf_range(-5.0, 8.0), 2.0, margin - 2.0)
		ci.draw_polyline(pts, col, 1.4, true)


static func draw_ember_particles(ci: CanvasItem, r: Rect2, t: float, count: int, color: Color, seed_val: int = 3) -> void:
	## Deterministic rising embers. Perf: all halos + cores are emitted as ONE vertex-coloured
	## triangle array (1 draw call) instead of 2 draw_circle polygons per ember (~140 calls).
	if count <= 0 or color.a <= 0.001:
		return
	_ensure_ember_mesh(count)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var per: int = (EMBER_SEGMENTS + 1) * 2
	var pts: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	pts.resize(per * count)
	cols.resize(per * count)
	var core_col: Color = color.lightened(0.35)
	for i: int in range(count):
		var sx: float = rng.randf()
		var speed: float = rng.randf_range(0.04, 0.14)
		var sway: float = rng.randf_range(8.0, 34.0)
		var size_px: float = rng.randf_range(1.2, 3.8)
		var off: float = rng.randf()
		var life: float = fposmod(off + t * speed, 1.0)
		var p: Vector2 = Vector2(r.position.x + sx * r.size.x + sin(t * 1.3 + off * 12.0) * sway, r.end.y - life * r.size.y)
		var a: float = sin(life * PI) * color.a
		var halo: Color = Color(color.r, color.g, color.b, a * 0.18)
		var core: Color = Color(core_col.r, core_col.g, core_col.b, a)
		var base: int = i * per
		# Halo fan (centre + ring), then core fan.
		pts[base] = p
		cols[base] = halo
		var hr: float = size_px * 2.4
		for j: int in range(EMBER_SEGMENTS):
			pts[base + 1 + j] = p + _ember_dirs[j] * hr
			cols[base + 1 + j] = halo
		var cb: int = base + EMBER_SEGMENTS + 1
		pts[cb] = p
		cols[cb] = core
		for j2: int in range(EMBER_SEGMENTS):
			pts[cb + 1 + j2] = p + _ember_dirs[j2] * size_px
			cols[cb + 1 + j2] = core
	var idx: PackedInt32Array = _ember_indices.slice(0, count * EMBER_SEGMENTS * 6)
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)


const EMBER_SEGMENTS: int = 10
static var _ember_dirs: PackedVector2Array = PackedVector2Array()
static var _ember_indices: PackedInt32Array = PackedInt32Array()
static var _ember_capacity: int = 0


static func _ensure_ember_mesh(count: int) -> void:
	if _ember_dirs.is_empty():
		for j: int in range(EMBER_SEGMENTS):
			_ember_dirs.append(Vector2.from_angle(TAU * float(j) / float(EMBER_SEGMENTS)))
	if count <= _ember_capacity:
		return
	var per: int = (EMBER_SEGMENTS + 1) * 2
	for i: int in range(_ember_capacity, count):
		for fan: int in range(2):
			var c: int = i * per + fan * (EMBER_SEGMENTS + 1)
			for j: int in range(EMBER_SEGMENTS):
				_ember_indices.append_array(PackedInt32Array([c, c + 1 + j, c + 1 + (j + 1) % EMBER_SEGMENTS]))
	_ember_capacity = count


static func crest_texture(god_id: String) -> Texture2D:
	## HD classical god crest (assets/icons/crest_<god>.png); null when missing.
	var key: String = god_id.to_lower().strip_edges()
	if key.is_empty():
		return null
	return AssetRegistry.get_texture("icons/crest_%s.png" % key)


const SLOT_ICON_IDS: Array[String] = ["attack", "special", "dash", "cast", "call", "passive", "passive_owl", "passive_scales"]
## The three distinct passive Boon crests: laurel gauntlet, golden Athenian owl, golden scales.
const PASSIVE_ICON_IDS: Array[String] = ["passive", "passive_owl", "passive_scales"]
## Softened Duo card palette (~35% less saturated than the lime DUO god colour): deep
## emerald-slate obsidian fill, muted emerald-teal accent and a luminous teal-gold rim, so a Duo
## card harmonises beside a gold god portrait instead of glowing neon green.
const DUO_SOFT_ACCENT: Color = Color(0.40, 0.74, 0.62, 1.0)
const DUO_SOFT_RIM: Color = Color(0.64, 0.86, 0.66, 1.0)
const DUO_SLATE: Color = Color(0.045, 0.075, 0.072, 1.0)


static func slot_icon_texture(slot_id: String) -> Texture2D:
	## HD Boon slot icon (assets/icons/slot_<slot>.png: attack broadsword, special crescents,
	## dash winged sandal, cast bloodstone, call sunburst crown, passive laurel gauntlet, plus the
	## passive_owl / passive_scales variants). Unknown slots fall back to the passive gauntlet;
	## null when the art is missing.
	var key: String = slot_id.to_lower().strip_edges()
	if not key in SLOT_ICON_IDS:
		key = "passive"
	return AssetRegistry.get_texture("icons/slot_%s.png" % key)


static func draw_weapon_crest(ci: CanvasItem, c: Vector2, r: float, accent: Color) -> void:
	## Gilded Stygian Blade aspect medallion: ink-rimmed obsidian roundel, double gold ring,
	## upright blade with crossguard + pommel gem, and a pair of small gold laurels at its foot.
	if r < 8.0:
		return
	draw_radial_glow(ci, c, r * 1.9, with_alpha(GOLD_BRIGHT, 0.35), 8)
	ci.draw_circle(c + Vector2(0.0, 3.0), r + 5.0, Color(0.0, 0.0, 0.0, 0.45))
	ci.draw_circle(c, r + 4.0, INK)
	ci.draw_circle(c, r + 1.5, GOLD_BRIGHT)
	ci.draw_circle(c, r - 0.5, GOLD_DEEP)
	ci.draw_circle(c, r - 2.5, OBSIDIAN_MID)
	# Warm inner light so the blade sits on a lit field, not a black hole.
	draw_radial_glow(ci, c + Vector2(0.0, -r * 0.1), r * 0.9, with_alpha(GOLD, 0.32), 6)
	ci.draw_arc(c, r - 5.5, 0.0, TAU, 40, with_alpha(GOLD, 0.85), 1.2, true)
	# Lit upper bevel on the field.
	ci.draw_arc(c, r - 4.0, PI * 1.1, PI * 1.9, 18, with_alpha(Color.WHITE, 0.22), 2.0, true)
	# Laurels cradling the blade.
	draw_laurel(ci, c + Vector2(-4.0, r * 0.6), r * 0.92, PI + 1.0, 4, GOLD, GOLD_BRIGHT, false)
	draw_laurel(ci, c + Vector2(4.0, r * 0.6), r * 0.92, -1.0, 4, GOLD, GOLD_BRIGHT, true)
	# Stygian Blade (point up).
	var blade: Array[Vector2] = [Vector2(0.0, -0.84), Vector2(0.13, -0.60), Vector2(0.10, 0.26), Vector2(-0.10, 0.26), Vector2(-0.13, -0.60)]
	_poly(ci, transform_points(blade, c, Vector2(r, r)), BONE.lerp(Color.WHITE, 0.4), maxf(1.5, r * 0.06))
	ci.draw_line(c + Vector2(0.0, -r * 0.70), c + Vector2(0.0, r * 0.22), with_alpha(GOLD_DIM, 0.9), maxf(1.0, r * 0.035), true)
	var guard: Array[Vector2] = [Vector2(-0.46, 0.24), Vector2(0.46, 0.24), Vector2(0.36, 0.38), Vector2(-0.36, 0.38)]
	_poly(ci, transform_points(guard, c, Vector2(r, r)), GOLD_BRIGHT, maxf(1.5, r * 0.06))
	ci.draw_rect(Rect2(c + Vector2(-r * 0.065, r * 0.38), Vector2(r * 0.13, r * 0.22)), BLOOD.lightened(0.25))
	draw_diamond(ci, c + Vector2(0.0, r * 0.66), Vector2(r * 0.11, r * 0.13), accent, INK, 1.2)


static func draw_texture_fit(ci: CanvasItem, tex: Texture2D, r: Rect2, bottom_align: bool = true, modulate: Color = Color.WHITE) -> void:
	if tex == null:
		return
	var ts: Vector2 = tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var s: float = minf(r.size.x / ts.x, r.size.y / ts.y)
	var size_px: Vector2 = ts * s
	var pos: Vector2 = Vector2(r.position.x + (r.size.x - size_px.x) * 0.5, r.position.y + (r.size.y - size_px.y) * (1.0 if bottom_align else 0.5))
	ci.draw_texture_rect(tex, Rect2(pos, size_px), false, modulate)


static func draw_text_centered(ci: CanvasItem, font: Font, center: Vector2, text: String, size_px: int, color: Color, outline_px: int = 0, outline_color: Color = INK) -> void:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px).x
	var asc: float = font.get_ascent(size_px)
	var desc: float = font.get_descent(size_px)
	var pos: Vector2 = Vector2(center.x - w * 0.5, center.y + (asc - desc) * 0.5)
	if outline_px > 0:
		ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, outline_px, outline_color)
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, color)


# === Emblems / glyphs =====================================================================
static func draw_emblem(ci: CanvasItem, emblem_id: String, c: Vector2, r: float, color: Color, outline: bool = true) -> void:
	## Inked mythic emblem used for god crests, slot glyphs and currency icons.
	if r < 3.0:
		return
	var ow: float = maxf(2.0, r * 0.09) if outline else 0.0
	match emblem_id:
		"zeus", "lightning":
			var bolt: Array[Vector2] = [Vector2(0.1, -1.0), Vector2(-0.45, 0.12), Vector2(-0.05, 0.12), Vector2(-0.25, 1.0), Vector2(0.45, -0.18), Vector2(0.05, -0.18), Vector2(0.35, -1.0)]
			_poly(ci, transform_points(bolt, c, Vector2(r, r)), color, ow)
		"athena", "shield":
			ci.draw_circle(c, r * 0.95, INK)
			ci.draw_circle(c, r * 0.86, color.darkened(0.25))
			ci.draw_arc(c, r * 0.86, 0.0, TAU, 32, color.lightened(0.3), maxf(1.5, r * 0.07), true)
			ci.draw_circle(c + Vector2(-r * 0.3, -r * 0.12), r * 0.24, INK)
			ci.draw_circle(c + Vector2(r * 0.3, -r * 0.12), r * 0.24, INK)
			ci.draw_circle(c + Vector2(-r * 0.3, -r * 0.12), r * 0.12, color.lightened(0.6))
			ci.draw_circle(c + Vector2(r * 0.3, -r * 0.12), r * 0.12, color.lightened(0.6))
			_poly(ci, transform_points([Vector2(-0.12, 0.08), Vector2(0.12, 0.08), Vector2(0.0, 0.36)], c, Vector2(r, r)), INK, 0.0)
			_poly(ci, transform_points([Vector2(-0.55, -0.55), Vector2(-0.1, -0.38), Vector2(-0.5, -0.3)], c, Vector2(r, r)), INK, 0.0)
			_poly(ci, transform_points([Vector2(0.55, -0.55), Vector2(0.1, -0.38), Vector2(0.5, -0.3)], c, Vector2(r, r)), INK, 0.0)
		"ares", "attack", "sword":
			var blade: Array[Vector2] = [Vector2(0.0, -1.0), Vector2(0.16, -0.75), Vector2(0.13, 0.38), Vector2(-0.13, 0.38), Vector2(-0.16, -0.75)]
			_poly(ci, transform_points(blade, c, Vector2(r, r), 0.0 if emblem_id != "attack" else -0.6), color, ow)
			var guard: Array[Vector2] = [Vector2(-0.5, 0.36), Vector2(0.5, 0.36), Vector2(0.42, 0.5), Vector2(-0.42, 0.5)]
			_poly(ci, transform_points(guard, c, Vector2(r, r), 0.0 if emblem_id != "attack" else -0.6), color.darkened(0.2), ow)
			var grip: Array[Vector2] = [Vector2(-0.07, 0.5), Vector2(0.07, 0.5), Vector2(0.07, 0.85), Vector2(-0.07, 0.85)]
			_poly(ci, transform_points(grip, c, Vector2(r, r), 0.0 if emblem_id != "attack" else -0.6), color.darkened(0.45), ow * 0.6)
			ci.draw_circle(c + (Vector2(0.0, 0.93) * r).rotated(0.0 if emblem_id != "attack" else -0.6), r * 0.11, color)
		"artemis", "moon":
			var cres: PackedVector2Array = PackedVector2Array()
			var steps: int = 16
			for i: int in range(steps + 1):
				var a: float = lerpf(deg_to_rad(62.0), deg_to_rad(298.0), float(i) / float(steps))
				cres.append(c + Vector2(cos(a), sin(a)) * r)
			for i: int in range(steps, -1, -1):
				var a2: float = lerpf(deg_to_rad(62.0), deg_to_rad(298.0), float(i) / float(steps))
				cres.append(c + Vector2(cos(a2) * r * 0.5 + r * 0.1, sin(a2) * r * 0.86))
			ci.draw_colored_polygon(cres, color)
			if outline:
				ci.draw_polyline(closed(cres), INK, ow, true)
			ci.draw_line(c + Vector2(-r * 0.2, r * 0.55), c + Vector2(r * 0.9, -r * 0.55), INK, ow + 2.0, true)
			ci.draw_line(c + Vector2(-r * 0.2, r * 0.55), c + Vector2(r * 0.9, -r * 0.55), color.lightened(0.3), maxf(1.5, ow * 0.6), true)
			_poly(ci, transform_points([Vector2(0.95, -0.6), Vector2(0.66, -0.52), Vector2(0.86, -0.32)], c, Vector2(r, r)), color.lightened(0.3), ow * 0.5)
		"poseidon", "trident":
			ci.draw_line(c + Vector2(0.0, r), c + Vector2(0.0, -r * 0.2), INK, r * 0.2 + 2.0, true)
			ci.draw_line(c + Vector2(0.0, r), c + Vector2(0.0, -r * 0.2), color, r * 0.12, true)
			var fork: PackedVector2Array = PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.85), c + Vector2(-r * 0.55, -r * 0.2), c + Vector2(r * 0.55, -r * 0.2), c + Vector2(r * 0.55, -r * 0.85)])
			ci.draw_polyline(fork, INK, r * 0.2 + 2.0, true)
			ci.draw_polyline(fork, color, r * 0.12, true)
			for x: float in [-0.55, 0.0, 0.55]:
				_poly(ci, transform_points([Vector2(x - 0.14, -0.8), Vector2(x, -1.08), Vector2(x + 0.14, -0.8)], c, Vector2(r, r)), color, ow * 0.6)
			ci.draw_line(c + Vector2(0.0, -r * 0.2), c + Vector2(0.0, -r * 0.85), color, r * 0.12, true)
		"duo":
			ci.draw_circle(c, r * 0.92, INK)
			var left_half: PackedVector2Array = PackedVector2Array()
			for i: int in range(17):
				var a3: float = PI * 0.5 + PI * float(i) / 16.0
				left_half.append(c + Vector2(cos(a3), sin(a3)) * r * 0.8)
			ci.draw_colored_polygon(left_half, color)
			ci.draw_arc(c, r * 0.8, 0.0, TAU, 32, color.lightened(0.4), 2.0, true)
			ci.draw_circle(c + Vector2(r * 0.35, 0.0), r * 0.2, color.lightened(0.4))
		"charon", "obol", "coin":
			ci.draw_circle(c, r, INK)
			ci.draw_circle(c, r * 0.88, GOLD.darkened(0.15) if emblem_id != "charon" else color.darkened(0.2))
			ci.draw_arc(c, r * 0.7, 0.0, TAU, 28, GOLD_BRIGHT if emblem_id != "charon" else color.lightened(0.3), maxf(1.2, r * 0.08), true)
			# Stamped skull-and-oar obol: square bore with four rivets.
			var bore: float = r * 0.24
			ci.draw_rect(Rect2(c - Vector2(bore, bore), Vector2(bore, bore) * 2.0), INK)
			ci.draw_rect(Rect2(c - Vector2(bore, bore), Vector2(bore, bore) * 2.0), GOLD_DEEP, false, maxf(1.0, r * 0.05))
			for q: int in range(4):
				var qa: float = PI * 0.25 + PI * 0.5 * float(q)
				ci.draw_circle(c + Vector2.from_angle(qa) * r * 0.5, maxf(1.0, r * 0.07), INK)
		"nyxara":
			for side: float in [-1.0, 1.0]:
				var wing: Array[Vector2] = [Vector2(0.08, -0.05), Vector2(0.55, -0.85), Vector2(1.0, -0.6), Vector2(0.78, -0.25), Vector2(0.98, 0.05), Vector2(0.62, 0.15), Vector2(0.7, 0.45), Vector2(0.12, 0.25)]
				_poly(ci, transform_points(wing, c, Vector2(r * side, r)), color, ow)
			ci.draw_circle(c, r * 0.26, INK)
			_poly(ci, transform_points([Vector2(-0.16, 0.0), Vector2(0.0, -0.1), Vector2(0.16, 0.0), Vector2(0.0, 0.1)], c, Vector2(r, r)), color.lightened(0.5), 0.0)
		"kaelen", "flame":
			var flame: Array[Vector2] = [Vector2(0.0, 0.9), Vector2(-0.55, 0.45), Vector2(-0.5, -0.1), Vector2(-0.3, 0.1), Vector2(-0.25, -0.55), Vector2(-0.02, -0.2), Vector2(0.08, -1.0), Vector2(0.32, -0.3), Vector2(0.45, -0.5), Vector2(0.58, 0.3), Vector2(0.4, 0.7)]
			_poly(ci, transform_points(flame, c, Vector2(r, r)), color, ow)
			var core: Array[Vector2] = [Vector2(0.0, 0.75), Vector2(-0.25, 0.42), Vector2(-0.05, 0.0), Vector2(0.05, -0.32), Vector2(0.25, 0.2), Vector2(0.2, 0.6)]
			_poly(ci, transform_points(core, c, Vector2(r, r)), GOLD_BRIGHT, 0.0)
		"special", "star":
			var star: PackedVector2Array = PackedVector2Array()
			for i: int in range(8):
				var a4: float = -PI * 0.5 + TAU * float(i) / 8.0
				star.append(c + Vector2(cos(a4), sin(a4)) * (r if i % 2 == 0 else r * 0.32))
			_poly(ci, star, color, ow)
		"cast", "bloodstone", "gem":
			draw_diamond(ci, c, Vector2(r * 0.62, r), color, INK, ow)
			ci.draw_line(c + Vector2(0.0, -r * 0.92), c + Vector2(0.0, r * 0.92), with_alpha(Color.WHITE, 0.35), 1.5, true)
			_poly(ci, transform_points([Vector2(-0.56, 0.0), Vector2(0.0, -0.9), Vector2(0.0, 0.0)], c, Vector2(r, r)), with_alpha(Color.WHITE, 0.22), 0.0)
		"darkness":
			draw_diamond(ci, c, Vector2(r * 0.55, r), DARKNESS_VIOLET.darkened(0.15), INK, ow)
			_poly(ci, transform_points([Vector2(-0.5, 0.0), Vector2(0.0, -0.9), Vector2(0.0, 0.0)], c, Vector2(r, r)), with_alpha(Color(0.92, 0.8, 1.0, 1.0), 0.5), 0.0)
			ci.draw_circle(c, r * 0.14, Color(1.0, 0.92, 1.0, 1.0))
		"dash", "wing":
			for k: int in range(2):
				var off: float = (float(k) - 0.5) * r * 0.72
				var chev: Array[Vector2] = [Vector2(-0.38, -0.8), Vector2(0.06, -0.8), Vector2(0.48, 0.0), Vector2(0.06, 0.8), Vector2(-0.38, 0.8), Vector2(0.04, 0.0)]
				_poly(ci, transform_points(chev, c + Vector2(off, 0.0), Vector2(r * 0.8, r)), color, ow)
		"call", "sun":
			for i: int in range(12):
				var a5: float = TAU * float(i) / 12.0
				var len_r: float = r if i % 2 == 0 else r * 0.75
				ci.draw_line(c + Vector2.from_angle(a5) * r * 0.5, c + Vector2.from_angle(a5) * len_r, INK, maxf(3.0, r * 0.16), true)
				ci.draw_line(c + Vector2.from_angle(a5) * r * 0.5, c + Vector2.from_angle(a5) * len_r, color, maxf(1.5, r * 0.09), true)
			ci.draw_circle(c, r * 0.46, INK)
			ci.draw_circle(c, r * 0.38, color)
			ci.draw_circle(c, r * 0.18, Color.WHITE)
		"passive", "laurel":
			draw_laurel(ci, c + Vector2(-r * 0.15, r * 0.85), r * 1.7, -PI * 0.5 - 0.35, 4, color, color.lightened(0.3), false)
			draw_laurel(ci, c + Vector2(r * 0.15, r * 0.85), r * 1.7, -PI * 0.5 + 0.35, 4, color, color.lightened(0.3), true)
		"death_defiance", "skull":
			ci.draw_circle(c, r, INK)
			ci.draw_circle(c, r * 0.82, color)
			ci.draw_circle(c + Vector2(-r * 0.3, -r * 0.05), r * 0.22, INK)
			ci.draw_circle(c + Vector2(r * 0.3, -r * 0.05), r * 0.22, INK)
			_poly(ci, transform_points([Vector2(-0.1, 0.3), Vector2(0.1, 0.3), Vector2(0.0, 0.12)], c, Vector2(r, r)), INK, 0.0)
		"mirror":
			ci.draw_arc(c, r, 0.0, TAU, 32, INK, r * 0.3, true)
			ci.draw_arc(c, r, 0.0, TAU, 32, color, r * 0.16, true)
			ci.draw_circle(c, r * 0.75, Color(0.1, 0.08, 0.16, 1.0))
			ci.draw_line(c + Vector2(-r * 0.4, -r * 0.2), c + Vector2(-r * 0.05, -r * 0.55), with_alpha(Color.WHITE, 0.5), 2.0, true)
		"heart", "heal":
			var heart: PackedVector2Array = PackedVector2Array()
			for i: int in range(24):
				var t: float = TAU * float(i) / 24.0
				var hx: float = 16.0 * pow(sin(t), 3.0)
				var hy: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
				heart.append(c + Vector2(hx, hy) * (r / 17.0))
			_poly(ci, heart, color, ow)
		_:
			draw_diamond(ci, c, Vector2(r * 0.7, r * 0.7), color, INK, ow)
			ci.draw_circle(c, r * 0.22, INK)


static func _poly(ci: CanvasItem, pts: PackedVector2Array, color: Color, outline_w: float) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(pts, color)
	if outline_w > 0.0:
		ci.draw_polyline(closed(pts), INK, outline_w, true)


static func emblem_for_slot(slot: String, god_id: String) -> String:
	match slot:
		"attack", "special", "dash", "cast", "call":
			return slot
		"duo":
			return "duo"
	return god_id if not god_id.is_empty() else "passive"


# === Fallback inked silhouette bust =======================================================
static func _hp(head_c: Vector2, head_r: Vector2, fx: float, pts: Array[Vector2]) -> PackedVector2Array:
	## Head-relative points (x mirrored by facing) -> absolute polygon.
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		out.append(head_c + Vector2(p.x * head_r.x * fx, p.y * head_r.y))
	return out


static func draw_portrait_bust(ci: CanvasItem, speaker_id: String, r: Rect2, accent: Color, t: float = 0.0, facing_right: bool = true) -> void:
	## Stylised rim-lit ink silhouette used until painted portraits land in assets/portraits/.
	## Every speaker keeps a distinct, readable headgear/prop silhouette.
	if r.size.x < 40.0 or r.size.y < 60.0:
		return
	var id: String = speaker_id.to_lower()
	var w: float = r.size.x
	var h: float = r.size.y
	var k: float = w / 640.0
	var fx: float = 1.0 if facing_right else -1.0
	var cx: float = r.position.x + w * 0.5
	var head_c: Vector2 = Vector2(cx + w * 0.03 * fx, r.position.y + h * 0.34)
	var head_r: Vector2 = Vector2(w * 0.125, h * 0.1)
	var glow: float = 0.8 + 0.2 * sin(t * 3.0)
	var fill: Color = Color(0.075, 0.062, 0.085, 1.0).lerp(accent.darkened(0.85), 0.25)
	var fill_head: Color = fill.lightened(0.06)
	var rim: Color = accent.lightened(0.25)
	var rim_off: Vector2 = Vector2(6.0 * fx, -4.0) * k
	# Halo: radial bloom, giant faded emblem, ink brush arcs.
	draw_radial_glow(ci, head_c + Vector2(0.0, h * 0.08), w * 0.6, with_alpha(accent, 0.95), 14)
	draw_emblem(ci, id, head_c + Vector2(-w * 0.04 * fx, h * 0.02), w * 0.38, with_alpha(accent.darkened(0.2), 0.22), false)
	ci.draw_arc(head_c + Vector2(0.0, h * 0.05), w * 0.43, PI * 1.05, PI * 1.95, 40, with_alpha(INK, 0.55), 18.0 * k, true)
	ci.draw_arc(head_c + Vector2(0.0, h * 0.05), w * 0.46, PI * 1.1, PI * 1.6, 30, with_alpha(accent, 0.45), 4.0 * k, true)
	var back: Array[PackedVector2Array] = []
	var body: Array[PackedVector2Array] = []
	var head: Array[PackedVector2Array] = []
	# Props behind the figure.
	match id:
		"nyxara":
			for side: float in [-1.0, 1.0]:
				var wing: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.3, -0.62), Vector2(0.72, -1.02), Vector2(1.28, -1.12), Vector2(1.02, -0.86), Vector2(1.34, -0.66), Vector2(1.0, -0.5), Vector2(1.28, -0.28), Vector2(0.95, -0.16), Vector2(1.14, 0.1), Vector2(0.8, 0.1), Vector2(0.86, 0.4), Vector2(0.3, 0.3)]
				back.append(transform_points(wing, head_c + Vector2(0.0, h * 0.22), Vector2(w * 0.4 * side, h * 0.42)))
		"ares":
			ci.draw_line(Vector2(cx - w * 0.44 * fx, r.end.y), Vector2(cx + w * 0.34 * fx, r.position.y + h * 0.03), INK, 14.0 * k, true)
			ci.draw_line(Vector2(cx - w * 0.44 * fx, r.end.y), Vector2(cx + w * 0.34 * fx, r.position.y + h * 0.03), accent.darkened(0.5), 6.0 * k, true)
			back.append(transform_points([Vector2(0.0, -1.0), Vector2(0.4, 0.0), Vector2(0.0, 0.55), Vector2(-0.4, 0.0)], Vector2(cx + w * 0.34 * fx, r.position.y + h * 0.05), Vector2(w * 0.06, h * 0.085), 0.72 * fx))
		"artemis":
			ci.draw_arc(Vector2(cx - w * 0.2 * fx, r.position.y + h * 0.44), h * 0.38, -PI * 0.45 + (0.0 if facing_right else PI), PI * 0.45 + (0.0 if facing_right else PI), 28, INK, 12.0 * k, true)
			ci.draw_arc(Vector2(cx - w * 0.2 * fx, r.position.y + h * 0.44), h * 0.38, -PI * 0.45 + (0.0 if facing_right else PI), PI * 0.45 + (0.0 if facing_right else PI), 28, accent.darkened(0.1), 5.0 * k, true)
		"poseidon":
			draw_emblem(ci, "trident", Vector2(cx - w * 0.36 * fx, r.position.y + h * 0.28), w * 0.2, accent.darkened(0.15), true)
		"charon":
			ci.draw_line(Vector2(cx + w * 0.3 * fx, r.position.y + h * 0.05), Vector2(cx + w * 0.05 * fx, r.end.y), INK, 16.0 * k, true)
			ci.draw_line(Vector2(cx + w * 0.3 * fx, r.position.y + h * 0.05), Vector2(cx + w * 0.05 * fx, r.end.y), Color(0.32, 0.22, 0.16, 1.0), 8.0 * k, true)
	# Torso + neck.
	body.append(PackedVector2Array([
		Vector2(cx - w * 0.07, head_c.y + head_r.y * 0.85), Vector2(cx + w * 0.07, head_c.y + head_r.y * 0.85),
		Vector2(cx + w * 0.12, head_c.y + head_r.y * 1.55), Vector2(cx + w * 0.36, head_c.y + h * 0.2),
		Vector2(cx + w * 0.47, r.end.y), Vector2(cx - w * 0.47, r.end.y),
		Vector2(cx - w * 0.36, head_c.y + h * 0.2), Vector2(cx - w * 0.12, head_c.y + head_r.y * 1.55)
	]))
	# Head.
	head.append(ellipse_points(head_c, head_r, 30))
	match id:
		"zeus":
			head.append(_hp(head_c, head_r, fx, [Vector2(-0.95, 0.15), Vector2(0.95, 0.15), Vector2(0.75, 1.0), Vector2(0.3, 1.75), Vector2(0.0, 1.95), Vector2(-0.3, 1.75), Vector2(-0.75, 1.0)]))
			head.append(_hp(head_c, head_r, fx, [Vector2(-1.1, 0.05), Vector2(-1.15, -0.6), Vector2(-0.6, -1.15), Vector2(0.2, -1.25), Vector2(0.9, -0.95), Vector2(1.12, -0.3), Vector2(1.02, 0.0), Vector2(0.45, -0.72), Vector2(-0.5, -0.68)]))
		"athena":
			head.append(_hp(head_c, head_r, fx, [Vector2(-1.1, 0.15), Vector2(-1.12, -0.7), Vector2(-0.5, -1.2), Vector2(0.5, -1.2), Vector2(1.12, -0.7), Vector2(1.1, 0.15), Vector2(0.55, -0.25), Vector2(-0.55, -0.25)]))
			head.append(_hp(head_c, head_r, fx, [Vector2(0.35, -1.1), Vector2(0.2, -2.0), Vector2(-0.3, -2.9), Vector2(-1.2, -3.1), Vector2(-2.0, -2.5), Vector2(-1.75, -2.25), Vector2(-1.1, -2.55), Vector2(-0.55, -2.2), Vector2(-0.35, -1.2)]))
			body.append(ellipse_points(Vector2(cx - w * 0.27 * fx, r.end.y - h * 0.16), Vector2(w * 0.2, w * 0.2), 36))
		"ares":
			head.append(_hp(head_c, head_r, fx, [Vector2(-1.15, 0.45), Vector2(-1.15, -0.75), Vector2(-0.5, -1.3), Vector2(0.5, -1.3), Vector2(1.15, -0.75), Vector2(1.15, 0.45), Vector2(0.55, 0.3), Vector2(0.5, -0.25), Vector2(-0.5, -0.25), Vector2(-0.55, 0.3)]))
			head.append(_hp(head_c, head_r, fx, [Vector2(0.3, -1.2), Vector2(0.1, -2.1), Vector2(-0.7, -2.7), Vector2(-1.7, -2.6), Vector2(-1.1, -2.2), Vector2(-0.55, -1.6), Vector2(-0.4, -1.15)]))
		"artemis":
			head.append(_hp(head_c, head_r, fx, [Vector2(-1.1, 0.0), Vector2(-1.1, -0.7), Vector2(-0.5, -1.15), Vector2(0.45, -1.15), Vector2(1.08, -0.6), Vector2(1.0, -0.05), Vector2(0.5, -0.5), Vector2(-0.4, -0.45)]))
			head.append(_hp(head_c, head_r, fx, [Vector2(-0.9, -0.6), Vector2(-1.6, 0.3), Vector2(-1.75, 1.6), Vector2(-1.2, 2.4), Vector2(-0.95, 1.2), Vector2(-0.8, 0.2)]))
		"poseidon":
			head.append(_hp(head_c, head_r, fx, [Vector2(-0.95, 0.15), Vector2(0.95, 0.15), Vector2(0.8, 1.1), Vector2(0.4, 1.6), Vector2(-0.4, 1.6), Vector2(-0.8, 1.1)]))
			head.append(_hp(head_c, head_r, fx, [Vector2(-1.05, -0.35), Vector2(-0.9, -1.7), Vector2(-0.6, -1.0), Vector2(-0.3, -2.0), Vector2(0.0, -1.05), Vector2(0.3, -2.0), Vector2(0.6, -1.0), Vector2(0.9, -1.7), Vector2(1.05, -0.35)]))
		"charon":
			head.append(_hp(head_c, head_r, fx, [Vector2(0.0, -2.2), Vector2(0.9, -1.6), Vector2(1.55, -0.2), Vector2(1.9, 1.6), Vector2(2.5, 3.6), Vector2(-2.5, 3.6), Vector2(-1.9, 1.6), Vector2(-1.55, -0.2), Vector2(-0.9, -1.6)]))
		"nyxara":
			head.append(_hp(head_c, head_r, fx, [Vector2(-0.45, -0.85), Vector2(-1.5, -2.5), Vector2(-0.95, -0.7)]))
			head.append(_hp(head_c, head_r, fx, [Vector2(0.45, -0.85), Vector2(1.5, -2.5), Vector2(0.95, -0.7)]))
			head.append(_hp(head_c, head_r, fx, [Vector2(-1.1, 0.0), Vector2(-1.1, -0.7), Vector2(-0.5, -1.15), Vector2(0.5, -1.15), Vector2(1.1, -0.7), Vector2(1.1, 0.0), Vector2(0.5, -0.45), Vector2(-0.5, -0.45)]))
		"kaelen":
			head.append(_hp(head_c, head_r, fx, [Vector2(-1.12, 0.1), Vector2(-1.4, -0.55), Vector2(-0.95, -0.85), Vector2(-1.05, -1.5), Vector2(-0.45, -1.15), Vector2(-0.2, -1.85), Vector2(0.2, -1.2), Vector2(0.75, -1.75), Vector2(0.8, -1.0), Vector2(1.45, -1.2), Vector2(1.12, -0.35), Vector2(1.05, 0.1), Vector2(0.5, -0.5), Vector2(-0.5, -0.5)]))
	# Pass 1: soft outer glow rim, Pass 2: crisp rim, Pass 3: ink fill.
	var layers: Array = [back, body, head]
	for li: int in range(layers.size()):
		var polys: Array = layers[li] as Array
		var col_fill: Color = fill_head if li == 2 else fill
		for poly_v: Variant in polys:
			var poly: PackedVector2Array = poly_v as PackedVector2Array
			var glow_poly: PackedVector2Array = PackedVector2Array()
			var rim_poly: PackedVector2Array = PackedVector2Array()
			for p: Vector2 in poly:
				glow_poly.append(p + rim_off * 2.2)
				rim_poly.append(p + rim_off)
			ci.draw_colored_polygon(glow_poly, with_alpha(accent, 0.28))
			ci.draw_colored_polygon(rim_poly, rim)
			ci.draw_colored_polygon(poly, col_fill)
			ci.draw_polyline(closed(poly), INK, 3.5 * k, true)
	# Garment folds / sash (subtle accent strokes).
	var sash_a: Vector2 = Vector2(cx - w * 0.3 * fx, head_c.y + h * 0.22)
	var sash_b: Vector2 = Vector2(cx + w * 0.22 * fx, r.end.y)
	ci.draw_line(sash_a, sash_b, with_alpha(accent.darkened(0.2), 0.55), 26.0 * k, true)
	ci.draw_line(sash_a + Vector2(10.0 * fx, 0.0) * k, sash_b + Vector2(10.0 * fx, 0.0) * k, with_alpha(accent.lightened(0.3), 0.35), 3.0 * k, true)
	for fold: int in range(3):
		var fx0: float = cx + (-0.2 + 0.18 * float(fold)) * w * fx
		ci.draw_line(Vector2(fx0, r.end.y - h * 0.32), Vector2(fx0 - 0.05 * w * fx, r.end.y), with_alpha(accent, 0.16), 2.0 * k, true)
	# Jaw / cheek highlight on the lit side.
	var jaw: PackedVector2Array = PackedVector2Array()
	for i: int in range(9):
		var a: float = -0.25 + 1.3 * float(i) / 8.0
		jaw.append(head_c + Vector2(cos(a) * head_r.x * 0.96 * fx, sin(a) * head_r.y * 0.96))
	ci.draw_polyline(jaw, with_alpha(rim, 0.85), 2.5 * k, true)
	# Glowing eyes.
	var eye_y: float = head_c.y - head_r.y * 0.02
	if id == "charon":
		eye_y = head_c.y + head_r.y * 0.1
	for ex: float in [-0.36, 0.36]:
		var ep: Vector2 = Vector2(head_c.x + (head_r.x * ex + head_r.x * 0.1) * fx, eye_y)
		ci.draw_line(ep - Vector2(head_r.x * 0.17, 1.0), ep + Vector2(head_r.x * 0.17, -2.0), with_alpha(accent, 0.35 * glow), 9.0 * k, true)
		ci.draw_line(ep - Vector2(head_r.x * 0.15, 1.0), ep + Vector2(head_r.x * 0.15, -2.0), with_alpha(accent.lightened(0.6), glow), 3.5 * k, true)
	# Gold / signature details on top of the silhouette.
	match id:
		"zeus":
			_laurel_crown(ci, head_c, head_r, GOLD, GOLD_BRIGHT)
			draw_emblem(ci, "zeus", Vector2(cx + w * 0.3 * fx, head_c.y + h * 0.33), w * 0.09, accent, true)
		"athena":
			var shield_c: Vector2 = Vector2(cx - w * 0.27 * fx, r.end.y - h * 0.16)
			ci.draw_arc(shield_c, w * 0.185, 0.0, TAU, 48, GOLD_DIM, 6.0 * k, true)
			ci.draw_arc(shield_c, w * 0.13, 0.0, TAU, 40, with_alpha(GOLD, 0.6), 2.5 * k, true)
			draw_emblem(ci, "athena", shield_c, w * 0.085, accent, true)
			ci.draw_polyline(_hp(head_c, head_r, fx, [Vector2(-1.1, -0.2), Vector2(-0.5, -0.35), Vector2(0.5, -0.35), Vector2(1.1, -0.2)]), GOLD, 3.0 * k, true)
		"ares":
			ci.draw_polyline(_hp(head_c, head_r, fx, [Vector2(-0.5, -0.25), Vector2(0.5, -0.25), Vector2(0.55, 0.3)]), with_alpha(accent, 0.9), 3.0 * k, true)
		"artemis":
			draw_emblem(ci, "moon", head_c + Vector2(0.0, -head_r.y * 1.05), head_r.x * 0.4, Color(0.9, 0.96, 1.0, 1.0), true)
		"poseidon":
			for c2: int in range(5):
				var px: float = (float(c2) - 2.0) * 0.45
				ci.draw_circle(head_c + Vector2(px * head_r.x * fx, -head_r.y * 0.95), 3.5 * k, GOLD_BRIGHT)
		"charon":
			ci.draw_colored_polygon(ellipse_points(head_c + Vector2(0.0, head_r.y * 0.2), head_r * Vector2(0.78, 0.9), 24), INK)
			for ex2: float in [-0.32, 0.32]:
				var e2: Vector2 = head_c + Vector2(head_r.x * ex2, head_r.y * 0.1)
				ci.draw_circle(e2, head_r.x * 0.3, with_alpha(accent, 0.3 * glow))
				ci.draw_circle(e2, head_r.x * 0.13, with_alpha(accent.lightened(0.5), glow))
		"nyxara":
			var snakes: Array[float] = [-0.95, -0.45, 0.45, 0.95]
			for sx: float in snakes:
				var s0: Vector2 = head_c + Vector2(sx * head_r.x, -head_r.y * 0.35)
				var s_pts: PackedVector2Array = PackedVector2Array()
				for i2: int in range(8):
					var tt: float = float(i2) / 7.0
					s_pts.append(s0 + Vector2(sx * head_r.x * 0.9 * tt + sin(tt * 6.0 + t * 4.0) * 7.0 * k, head_r.y * 1.7 * tt))
				ci.draw_polyline(s_pts, INK, 8.0 * k, true)
				ci.draw_polyline(s_pts, accent.darkened(0.25), 4.0 * k, true)
		"kaelen":
			_laurel_crown(ci, head_c, head_r, CRIMSON, AMBER)
			var pc: Vector2 = Vector2(cx + w * 0.29 * fx, head_c.y + h * 0.2)
			ci.draw_circle(pc, w * 0.1, INK)
			ci.draw_circle(pc, w * 0.088, BONE.darkened(0.1))
			ci.draw_circle(pc + Vector2(-w * 0.028, -w * 0.008), w * 0.022, INK)
			ci.draw_circle(pc + Vector2(w * 0.028, -w * 0.008), w * 0.022, INK)
			ci.draw_arc(pc, w * 0.088, -PI * 0.6, PI * 0.1, 12, with_alpha(accent, 0.8), 3.0 * k, true)


static func _laurel_crown(ci: CanvasItem, head_c: Vector2, head_r: Vector2, col_a: Color, col_b: Color) -> void:
	for i: int in range(7):
		var a: float = PI * 1.1 + PI * 0.8 * float(i) / 6.0
		var base: Vector2 = head_c + Vector2(cos(a) * head_r.x * 1.02, sin(a) * head_r.y * 0.95)
		var dir: Vector2 = Vector2.from_angle(a + (0.9 if i < 3 else -0.9 if i > 3 else 0.0))
		draw_leaf(ci, base, dir, head_r.x * 0.55, head_r.x * 0.16, col_a.lerp(col_b, float(i) / 6.0))
