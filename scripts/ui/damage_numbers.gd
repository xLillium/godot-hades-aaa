extends Control

## Bold inked floating combat numbers, drawn in a single canvas item from a fixed pool.
## Kinds: normal, crit, backstab, wall_slam, doom, deflect, heal, (player_hit).
##
## Zero-stacking rules:
## * Coalesce: a same-kind, untagged tick (normal / player_hit / heal) landing within
##   COALESCE_WINDOW sec and COALESCE_RADIUS px of a live popup is merged into it as one bigger,
##   re-popped total instead of spawning a second number.
## * Lanes: every other popup gets a lane offset from its anchor such that its rect never
##   overlaps any live popup for the rest of both lifetimes (>= LANE_MIN_SEP px between centres).
##   All popups share one deterministic rise curve and never drift sideways, so a lane that is
##   clear at spawn stays clear (see _lane_clear()).
## * Safe band: no popup ever rises above MIN_TOP_Y (boss HP bar + Phase banner live above it).
## * Tall targets (boss / rig height >= TALL_TARGET_H): popups re-anchor just above the head with
##   an alternating +/-TALL_SIDE_X sideways offset and only use upward lanes, so a crit frames the
##   impact instead of covering the face or torso.

const POOL_SIZE: int = 64
const LIFETIME: float = 0.95
const COALESCE_WINDOW: float = 0.09
const COALESCE_RADIUS: float = 70.0
const MIN_TOP_Y: float = 175.0
const TALL_TARGET_H: float = 170.0
const TALL_SIDE_X: float = 54.0
const TALL_MATCH_X: float = 110.0
const LANE_MIN_SEP: float = 56.0
const LANE_PAD: float = 6.0
const LANE_STEP_Y: float = 60.0
const RISE_PX: float = 66.0
const RISE_SEC: float = 0.42
const OUTLINE_PX: int = 7 # ~3px crisp black ink each side of the glyph
const TAG_FS: int = 24
const INK_BLACK: Color = Color(0.0, 0.0, 0.0, 1.0)

const KIND_STYLE: Dictionary = {
	"normal": {"color": Color(1.0, 0.97, 0.9, 1.0), "size": 40, "tag": ""},
	"crit": {"color": Color(1.0, 0.82, 0.2, 1.0), "size": 56, "tag": "CRIT!"},
	"backstab": {"color": Color(0.957, 0.816, 1.0, 1.0), "size": 50, "tag": "BACKSTAB!"}, # #f4d0ff
	"wall_slam": {"color": Color(1.0, 0.58, 0.2, 1.0), "size": 52, "tag": "WALL SLAM!"},
	"doom": {"color": Color(1.0, 0.32, 0.42, 1.0), "size": 54, "tag": "DOOM!"},
	"deflect": {"color": Color(0.5, 0.92, 1.0, 1.0), "size": 40, "tag": "DEFLECTED!"},
	"heal": {"color": Color(0.5, 1.0, 0.5, 1.0), "size": 42, "tag": "HEAL"},
	"player_hit": {"color": Color(1.0, 0.36, 0.3, 1.0), "size": 40, "tag": ""}
}

const KIND_ALIASES: Dictionary = {
	"critical": "crit", "deflected": "deflect", "wallslam": "wall_slam", "slam": "wall_slam",
	"doomed": "doom", "healing": "heal", "hit": "normal", "damage": "normal", "player": "player_hit"
}

## Kinds whose rapid ticks merge into one running total.
const COALESCE_KINDS: Array[String] = ["normal", "player_hit", "heal"]

var _base: PackedVector2Array = PackedVector2Array() # lane-resolved spawn position (screen)
var _anchor: PackedVector2Array = PackedVector2Array() # raw hit position (for coalescing)
var _age: PackedFloat32Array = PackedFloat32Array()
var _bump: PackedFloat32Array = PackedFloat32Array()
var _size: PackedInt32Array = PackedInt32Array()
var _amount: PackedInt32Array = PackedInt32Array()
var _kind: PackedStringArray = PackedStringArray()
var _text: PackedStringArray = PackedStringArray()
var _tag: PackedStringArray = PackedStringArray()
var _color: PackedColorArray = PackedColorArray()
var _half_w: PackedFloat32Array = PackedFloat32Array()
var _up: PackedFloat32Array = PackedFloat32Array()
var _cursor: int = 0
var _alive: int = 0
var _font: Font = null
var _tag_font: Font = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _lanes: Array[Vector2] = []
var _tall_flip: float = 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UnderworldTheme.body_font()
	_tag_font = UnderworldTheme.display_font()
	_base.resize(POOL_SIZE)
	_anchor.resize(POOL_SIZE)
	_age.resize(POOL_SIZE)
	_bump.resize(POOL_SIZE)
	_size.resize(POOL_SIZE)
	_amount.resize(POOL_SIZE)
	_kind.resize(POOL_SIZE)
	_text.resize(POOL_SIZE)
	_tag.resize(POOL_SIZE)
	_color.resize(POOL_SIZE)
	_half_w.resize(POOL_SIZE)
	_up.resize(POOL_SIZE)
	for i: int in range(POOL_SIZE):
		_age[i] = LIFETIME + 1.0
	_rng.randomize()
	_build_lanes()
	EventBus.damage_number_requested.connect(_on_damage_number)


func _build_lanes() -> void:
	## Candidate lane offsets (px from the anchor), nearest first: straight up/down columns,
	## then side columns, so related popups stay grouped around the hit.
	_lanes.clear()
	var side: float = 118.0
	for ring: int in range(0, 5):
		var dy: float = LANE_STEP_Y * float(ring)
		if ring == 0:
			_lanes.append(Vector2.ZERO)
			_lanes.append(Vector2(-side, 0.0))
			_lanes.append(Vector2(side, 0.0))
			continue
		_lanes.append(Vector2(0.0, -dy))
		_lanes.append(Vector2(-side, -dy))
		_lanes.append(Vector2(side, -dy))
		_lanes.append(Vector2(0.0, dy))
		_lanes.append(Vector2(-side, dy))
		_lanes.append(Vector2(side, dy))
		_lanes.append(Vector2(-side * 2.0, -dy * 0.5))
		_lanes.append(Vector2(side * 2.0, -dy * 0.5))


func _on_damage_number(world_pos: Vector2, amount: int, kind: String, tint: Color) -> void:
	spawn_world(world_pos, amount, kind, tint)


func spawn_world(world_pos: Vector2, amount: int, kind: String, tint: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	var head: Vector2 = _tall_target_head(world_pos)
	var tall: bool = head.is_finite()
	var screen: Vector2 = get_viewport().get_canvas_transform() * (head if tall else world_pos)
	screen = get_global_transform_with_canvas().affine_inverse() * screen
	spawn_screen(screen, amount, kind, tint, tall)


func _tall_target_head(world_pos: Vector2) -> Vector2:
	## World point just above the head of the boss / tall enemy this hit belongs to, or INF.
	if not is_inside_tree():
		return Vector2.INF
	for group: StringName in [&"boss", &"enemies"]:
		for n: Node in get_tree().get_nodes_in_group(group):
			var body: Node2D = n as Node2D
			if body == null:
				continue
			var rig: Variant = body.get("rig")
			if not (rig is Object):
				continue
			var hv: Variant = (rig as Object).get("height")
			if hv == null:
				continue
			var h: float = float(hv)
			if h < TALL_TARGET_H:
				continue
			var d: Vector2 = world_pos - body.global_position
			if absf(d.x) <= TALL_MATCH_X and d.y <= 30.0 and d.y >= -h - 60.0:
				return body.global_position + Vector2(0.0, -h - 14.0)
	return Vector2.INF


static func _rise(age: float) -> float:
	var k: float = clampf(age / RISE_SEC, 0.0, 1.0)
	return RISE_PX * (1.0 - pow(1.0 - k, 3.0))


func _normalize_kind(kind: String) -> String:
	var k: String = kind.to_lower().replace("-", "_").replace(" ", "_")
	if KIND_ALIASES.has(k):
		k = String(KIND_ALIASES[k])
	if not KIND_STYLE.has(k):
		k = "normal"
	return k


func spawn_screen(screen_pos: Vector2, amount: int, kind: String, tint: Color = Color(0.0, 0.0, 0.0, 0.0), tall: bool = false) -> void:
	var k: String = _normalize_kind(kind)
	var style: Dictionary = KIND_STYLE[k] as Dictionary
	var col: Color = style["color"] as Color
	if tint.a > 0.01 and k == "normal":
		col = tint
	# 1) Coalesce rapid same-kind ticks into one punchier running total.
	if k in COALESCE_KINDS and amount > 0:
		var j: int = _find_coalesce(screen_pos, k)
		if j >= 0:
			_amount[j] += amount
			_text[j] = ("+%d" if k == "heal" else "%d") % _amount[j]
			_size[j] = mini(_size[j] + 4, int(style["size"]) + 16)
			_bump[j] = 1.0
			_measure(j)
			_queue()
			return
	var i: int = _cursor
	_cursor = (_cursor + 1) % POOL_SIZE
	_age[i] = LIFETIME + 1.0 # free this slot before the lane scan
	_kind[i] = k
	_amount[i] = amount
	_text[i] = ""
	if k == "heal":
		_text[i] = "+%d" % amount
	elif amount > 0:
		_text[i] = str(amount)
	_tag[i] = String(style["tag"]) if k != "heal" or amount <= 0 else ""
	_size[i] = int(style["size"])
	_color[i] = col
	_bump[i] = 0.0
	_anchor[i] = screen_pos
	_measure(i)
	# 2) Resolve a lane that stays clear of every live popup for both lifetimes.
	var anchor: Vector2 = screen_pos + Vector2(_rng.randf_range(-6.0, 6.0), -18.0)
	var side: float = 0.0
	if tall:
		_tall_flip = -_tall_flip
		side = _tall_flip
		anchor.x += side * TALL_SIDE_X
	var placed: Vector2 = anchor
	var best_hits: int = 1 << 30
	for off: Vector2 in _lanes:
		if tall and off.y > 0.0:
			continue # never drop back onto a tall target's face / torso
		var hits: int = _lane_conflicts(anchor + off, i)
		if hits == 0:
			placed = anchor + off
			best_hits = 0
			break
		if hits < best_hits:
			best_hits = hits
			placed = anchor + off
	# Safe band: the popup's highest point (fully risen tag) never crosses MIN_TOP_Y.
	var min_y: float = MIN_TOP_Y + _up[i] + RISE_PX
	if tall and placed.y < min_y - 30.0:
		# Pushed far down by the safe band: slide further sideways so it still clears the body.
		placed.x += side * 80.0
	placed.x = clampf(placed.x, _half_w[i] + 8.0, maxf(_half_w[i] + 8.0, size.x - _half_w[i] - 8.0))
	placed.y = clampf(placed.y, min_y, maxf(min_y, size.y - 12.0))
	_base[i] = placed
	_age[i] = 0.0
	_queue()


func _queue() -> void:
	_alive = POOL_SIZE
	set_process(true)
	queue_redraw()


func _find_coalesce(p: Vector2, k: String) -> int:
	var best: int = -1
	var best_d: float = COALESCE_RADIUS * COALESCE_RADIUS
	for j: int in range(POOL_SIZE):
		if _age[j] > COALESCE_WINDOW or _kind[j] != k or not _tag[j].is_empty():
			continue
		var d: float = _anchor[j].distance_squared_to(p)
		if d <= best_d:
			best_d = d
			best = j
	return best


func _measure(i: int) -> void:
	var fs: int = _size[i]
	var w: float = 0.0
	if not _text[i].is_empty():
		w = _font.get_string_size(_text[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	if not _tag[i].is_empty():
		w = maxf(w, _tag_font.get_string_size(_tag[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS).x)
	_half_w[i] = w * 0.5 + float(OUTLINE_PX) * 0.5
	var up: float = float(fs) * 0.76 if not _text[i].is_empty() else 0.0
	if not _tag[i].is_empty():
		up = (float(fs) * 0.85 + 22.0) if not _text[i].is_empty() else 22.0
	_up[i] = up + 3.0


func _lane_conflicts(b: Vector2, me: int) -> int:
	## Counts live popups whose rect could ever overlap a new popup placed at base `b`.
	## Positions over time: p(t) = base - rise(age). For an older popup j (age a), the relative
	## offset new-j sweeps [b - bj, b - bj + rise(a)] as both settle, so:
	##   new below j: (b.y - bj.y) >= sep_below  keeps it clear forever;
	##   new above j: (b.y - bj.y) + rise(a) <= -sep_above  keeps it clear forever.
	var hits: int = 0
	var down: float = 6.0
	for j: int in range(POOL_SIZE):
		if j == me or _age[j] > LIFETIME:
			continue
		var bj: Vector2 = _base[j]
		if absf(b.x - bj.x) >= _half_w[me] + _half_w[j] + LANE_PAD:
			continue
		var dy: float = b.y - bj.y
		var sep_below: float = maxf(LANE_MIN_SEP, _up[me] + down + LANE_PAD)
		var sep_above: float = maxf(LANE_MIN_SEP, _up[j] + down + LANE_PAD)
		if dy >= sep_below:
			continue
		if dy + _rise(_age[j]) <= -sep_above:
			continue
		hits += 1
	return hits


func clear_all() -> void:
	for i: int in range(POOL_SIZE):
		_age[i] = LIFETIME + 1.0
	_alive = 0
	queue_redraw()


func _process(delta: float) -> void:
	if _alive <= 0:
		set_process(false)
		return
	var any: int = 0
	for i: int in range(POOL_SIZE):
		if _age[i] <= LIFETIME:
			_age[i] += delta
			_bump[i] = move_toward(_bump[i], 0.0, delta * 9.0)
			any += 1
	_alive = any
	queue_redraw()


func _draw() -> void:
	# Pass 1: ink outlines, pass 2: fills — grouping glyph draws by atlas so the renderer can
	# batch them; popping popups get a scale transform, settled ones draw untransformed.
	for pass_i: int in range(2):
		for i: int in range(POOL_SIZE):
			var age: float = _age[i]
			if age > LIFETIME:
				continue
			_draw_popup(i, age, pass_i == 0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_popup(i: int, age: float, outline_pass: bool) -> void:
	# Punchy pop: overshoot scale then settle (re-pops on coalesce), fade the last 35%.
	var pop: float = 1.0
	if age < 0.1:
		pop = lerpf(1.7, 1.0, age / 0.1)
	pop = maxf(pop, 1.0 + 0.35 * _bump[i])
	var fade: float = clampf((LIFETIME - age) / (LIFETIME * 0.35), 0.0, 1.0)
	var p: Vector2 = _base[i] - Vector2(0.0, _rise(age))
	var origin: Vector2 = p
	if pop > 1.001:
		draw_set_transform(p, 0.0, Vector2(pop, pop))
		origin = Vector2.ZERO
	else:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var fs: int = _size[i]
	var text: String = _text[i]
	var ink: Color = Color(INK_BLACK.r, INK_BLACK.g, INK_BLACK.b, fade)
	var col: Color = _color[i]
	col.a = fade
	if not text.is_empty():
		var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
		var base: Vector2 = origin + Vector2(-w * 0.5, 0.0)
		if outline_pass:
			draw_string_outline(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, OUTLINE_PX, ink)
		else:
			draw_string(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)
	var tag: String = _tag[i]
	if not tag.is_empty():
		var tw: float = _tag_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS).x
		var ty: float = -float(fs) * 0.85 if not text.is_empty() else 0.0
		var tpos: Vector2 = origin + Vector2(-tw * 0.5, ty)
		if outline_pass:
			draw_string_outline(_tag_font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS, OUTLINE_PX - 1, ink)
		else:
			draw_string(_tag_font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS, col.lightened(0.2))
