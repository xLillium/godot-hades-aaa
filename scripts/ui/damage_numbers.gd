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
## * Active repulsion: every frame, any two live popups closer than REPEL_MIN_Y vertically AND
##   REPEL_MIN_X horizontally (or whose glyph rects touch) are fanned apart — the younger one
##   slides away (upward first, never above the safe band) — so "148" + "148", "BACKSTAB!" + "137"
##   or "WALL SLAM!" + "75" can never overlap, even when the safe-band clamp squeezed a lane.
## * Big hits (CRIT!/DOOM!/WALL SLAM!/BACKSTAB!) spawn BIG_LIFT px higher and BIG_SIDE_X px
##   outward (away from Kaelen) so they frame the impact in open space instead of sitting on an
##   enemy head, a melee clash or a bright explosion core.
## * Legibility: plain hits are crisp warm white-ivory (#fff6e0) at NORMAL_FS with a heavy #08060c
##   ink outline plus a soft offset drop shadow, so they never melt into dark basalt tiles.
## * Head anchoring: a hit on any enemy / boss re-anchors strictly above that target's head
##   (rig height + HEAD_CLEAR px), and only upward lanes are used, never over its face.
## * Hero keep-out: a hard HERO_CLEAR px text-free disc around Kaelen's head (player + HERO_HEAD),
##   tested against the popup's whole rise path. A popup that would spawn or drift inside it is
##   pushed out to HERO_PUSH_TO px along the hero -> target vector (up-right when the target is on
##   top of him / for his own hit + heal numbers), at spawn and every frame while it lives, so no
##   number ever covers his head, laurel, torso or sword hand.
## * Fold tiny ticks: a non-crit tick under FOLD_MAX_AMOUNT landing within FOLD_RADIUS px of a
##   live CRIT! / BACKSTAB! popup is folded into that popup's total, so ONE number reads per target.
##   Minor ticks (< MINOR_TICK_MAX, the stray "4" / "8") fold into the nearest live damage popup
##   within MINOR_FOLD_RADIUS px, or are dropped if a bigger number is already on screen.
## * Cap: at most MAX_VISIBLE popups live at once; a further hit merges into the nearest live popup
##   of its family (a CRIT!/BACKSTAB! upgrades it) and the older ones fade 2x faster.
## * Lifetime hygiene: everything is cleared on boss phase changes and chamber entry (and by
##   UiRoot whenever a modal or conversation opens), so stale numbers never linger.
## * Layering: this node lives inside UiRoot (CanvasLayer 20), strictly above every world pillar
##   and sprite, so a popup can never be clipped by scenery.

const POOL_SIZE: int = 64
const LIFETIME: float = 0.52
const NORMAL_LIFETIME: float = 0.36
const COALESCE_WINDOW: float = 0.09
const COALESCE_RADIUS: float = 70.0
const MIN_TOP_Y: float = 185.0
const TALL_TARGET_H: float = 170.0
const TALL_SIDE_X: float = 54.0
const TALL_MATCH_X: float = 110.0
const LANE_MIN_SEP: float = 56.0
const LANE_PAD: float = 6.0
const LANE_STEP_Y: float = 60.0
const RISE_PX: float = 66.0
const RISE_SEC: float = 0.42
const REPEL_MIN_Y: float = 44.0
const REPEL_MIN_X: float = 84.0
const REPEL_SPEED: float = 1100.0 # px/sec the younger popup slides while fanning out
const BIG_LIFT: float = 44.0
const BIG_SIDE_X: float = 34.0
const NORMAL_FS: int = 46
const NORMAL_IVORY: Color = Color(1.0, 0.965, 0.878, 1.0) # #fff6e0
const SHADOW_OFFSET: Vector2 = Vector2(2.5, 4.0)
const SHADOW_ALPHA: float = 0.55
const BIG_KINDS: Array[String] = ["crit", "doom", "wall_slam", "backstab"]
const OUTLINE_PX: int = 16 # ~8px crisp black ink each side of the number glyphs
const TAG_OUTLINE_PX: int = 14 # ~7px each side of the CRIT! / BACKSTAB! tag glyphs
const TAG_FS: int = 29
const PEAK_SCALE := 1.28
const INK_BLACK: Color = Color(0.031, 0.024, 0.047, 1.0) # #08060c
## Head anchor: popups sit this far above the struck target's sprite top.
const HEAD_CLEAR: float = 18.0
const HEAD_MATCH_X: float = 110.0
## Hero keep-out: hard text-free radius around Kaelen's head (player + HERO_HEAD); intruders are
## pushed out to HERO_PUSH_TO (margin so they never sit on the edge).
const HERO_CLEAR: float = 130.0
const HERO_PUSH_TO: float = 135.0
const HERO_HEAD: Vector2 = Vector2(0.0, -68.0)
## Below this hero -> target distance the target counts as "on top of" Kaelen: push up-right.
const HERO_HINT_MIN: float = 40.0
const HERO_PUSH_SPEED: float = 3200.0 # px/sec a live popup is slid out of the keep-out
const HERO_UP_RIGHT: Vector2 = Vector2(0.6, -0.8)
## Kinds anchored on Kaelen himself (always pushed up-right, never toward an enemy).
const HERO_KINDS: Array[String] = ["player_hit", "heal"]
## Small non-crit ticks fold into a nearby live CRIT!/BACKSTAB! instead of stacking.
const FOLD_MAX_AMOUNT: int = 50
const FOLD_RADIUS: float = 110.0
const FOLD_KINDS: Array[String] = ["crit", "backstab"]
## Minor ticks (the stray "4" / "8") fold into any nearby live damage popup or are dropped.
const MINOR_TICK_MAX: int = 20
const MINOR_FOLD_RADIUS: float = 240.0
const DAMAGE_KINDS: Array[String] = ["normal", "finisher", "crit", "backstab", "wall_slam", "doom"]
## Hard cap on simultaneously visible popups; older ones fade FAST_FADE x faster once it is hit.
const MAX_VISIBLE: int = 4
const FAST_FADE: float = 2.0

const KIND_STYLE: Dictionary = {
	"normal": {"color": NORMAL_IVORY, "size": NORMAL_FS, "tag": ""},
	"finisher": {"color": Color("#ffc058"), "size": roundi(NORMAL_FS * 1.22), "tag": ""},
	"crit": {"color": Color("#ffd24a"), "size": 60, "tag": "CRIT!"},
	"backstab": {"color": Color("#71efaf"), "size": 54, "tag": "BACKSTAB!"},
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
var _life := PackedFloat32Array()
var _text_width := PackedFloat32Array()
var _tag_width := PackedFloat32Array()
var _bump: PackedFloat32Array = PackedFloat32Array()
var _size: PackedInt32Array = PackedInt32Array()
var _amount: PackedInt32Array = PackedInt32Array()
var _kind: PackedStringArray = PackedStringArray()
var _text: PackedStringArray = PackedStringArray()
var _tag: PackedStringArray = PackedStringArray()
var _color: PackedColorArray = PackedColorArray()
var _half_w: PackedFloat32Array = PackedFloat32Array()
var _up: PackedFloat32Array = PackedFloat32Array()
var _push: PackedVector2Array = PackedVector2Array() # active-repulsion displacement
var _speed: PackedFloat32Array = PackedFloat32Array() # ageing multiplier (FAST_FADE once capped)
var _live: PackedInt32Array = PackedInt32Array()
var _cursor: int = 0
var _alive: int = 0
var _font: Font = null
var _tag_font: Font = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _lanes: Array[Vector2] = []
var _tall_flip: float = 1.0
var _hero_screen: Vector2 = Vector2.INF


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UnderworldTheme.body_font()
	_tag_font = UnderworldTheme.display_font()
	_base.resize(POOL_SIZE)
	_anchor.resize(POOL_SIZE)
	_age.resize(POOL_SIZE)
	_life.resize(POOL_SIZE)
	_life.fill(LIFETIME)
	_text_width.resize(POOL_SIZE)
	_tag_width.resize(POOL_SIZE)
	_bump.resize(POOL_SIZE)
	_size.resize(POOL_SIZE)
	_amount.resize(POOL_SIZE)
	_kind.resize(POOL_SIZE)
	_text.resize(POOL_SIZE)
	_tag.resize(POOL_SIZE)
	_color.resize(POOL_SIZE)
	_half_w.resize(POOL_SIZE)
	_up.resize(POOL_SIZE)
	_push.resize(POOL_SIZE)
	_speed.resize(POOL_SIZE)
	for i: int in range(POOL_SIZE):
		_age[i] = LIFETIME + 1.0
		_speed[i] = 1.0
	_rng.randomize()
	_build_lanes()
	EventBus.damage_number_requested.connect(_on_damage_number)
	EventBus.boss_phase_changed.connect(_on_boss_phase_changed)
	EventBus.chamber_entered.connect(_on_chamber_entered)


func _on_boss_phase_changed(_new_phase: int, _boss_name: String) -> void:
	clear_all()


func _on_chamber_entered(_chamber_id: String, _chamber_number: int, _display_name: String) -> void:
	clear_all()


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
	var k: String = _normalize_kind(kind)
	var head: Vector3 = Vector3.INF
	if k != "player_hit" and k != "heal":
		head = _target_head(world_pos)
	var anchored: bool = head.is_finite()
	var tall: bool = anchored and head.z >= TALL_TARGET_H
	var screen: Vector2 = _to_screen(Vector2(head.x, head.y) if anchored else world_pos)
	spawn_screen(screen, amount, k, tint, tall, anchored)


func _to_screen(world_pos: Vector2) -> Vector2:
	var screen: Vector2 = get_viewport().get_canvas_transform() * world_pos
	return get_global_transform_with_canvas().affine_inverse() * screen


func _update_hero_screen() -> void:
	_hero_screen = Vector2.INF
	if not is_inside_tree():
		return
	var hero: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	if hero != null and hero.is_visible_in_tree():
		_hero_screen = _to_screen(hero.global_position)


func _target_head(world_pos: Vector2) -> Vector3:
	## (x, y) = world point HEAD_CLEAR px above the head of the enemy / boss this hit belongs to,
	## z = that target's rig height; Vector3.INF when no target matches.
	if not is_inside_tree():
		return Vector3.INF
	var best: Vector3 = Vector3.INF
	var best_dx: float = INF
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
			var d: Vector2 = world_pos - body.global_position
			var match_x: float = maxf(HEAD_MATCH_X, TALL_MATCH_X)
			if absf(d.x) <= match_x and d.y <= 30.0 and d.y >= -h - 60.0 and absf(d.x) < best_dx:
				best_dx = absf(d.x)
				var top: Vector2 = body.global_position + Vector2(0.0, -h - HEAD_CLEAR)
				best = Vector3(top.x, top.y, h)
	return best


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


func spawn_screen(screen_pos: Vector2, amount: int, kind: String, tint: Color = Color(0.0, 0.0, 0.0, 0.0), tall: bool = false, head_anchored: bool = false) -> void:
	var k: String = _normalize_kind(kind)
	var style: Dictionary = KIND_STYLE[k] as Dictionary
	var col: Color = style["color"] as Color
	# Only chromatic tints (e.g. gold "absorbed" hits) override the bright ivory; plain white /
	# grey tints keep the crisp #fff6e0 so normal hits never read as dim grey on basalt.
	if tint.a > 0.01 and k == "normal" and tint.s > 0.18:
		col = tint
	_update_hero_screen()
	# 0) Fold tiny non-crit ticks into a live CRIT!/BACKSTAB! on the same target (one number).
	if k == "normal" and amount > 0 and amount < FOLD_MAX_AMOUNT:
		var f: int = _find_fold_target(screen_pos)
		if f >= 0:
			_amount[f] += amount
			_text[f] = str(_amount[f])
			_bump[f] = maxf(_bump[f], 0.6)
			_measure(f)
			_queue()
			return
	# 1) Coalesce rapid same-kind ticks into one punchier running total.
	if k in COALESCE_KINDS and amount > 0:
		var j: int = _find_coalesce(screen_pos, k)
		if j >= 0:
			_amount[j] += amount
			_text[j] = ("+%d" if k == "heal" else "%d") % _amount[j]
			_size[j] = mini(_size[j] + 4, int(style["size"]) + (6 if k == "normal" else 16))
			_bump[j] = 1.0
			_measure(j)
			_queue()
			return
	# 2) Minor ticks: fold into the nearest live damage popup, else drop if a bigger one is up.
	if k == "normal" and amount > 0 and amount < MINOR_TICK_MAX:
		var m: int = _find_nearest_live(screen_pos, MINOR_FOLD_RADIUS, DAMAGE_KINDS)
		if m >= 0 and _amount[m] > 0:
			_merge_into(m, amount, k)
			return
		if _max_live_amount() > amount:
			return
	# Fade the previous plain number when a fresh strike lands on the same head.
	if k in DAMAGE_KINDS:
		for old: int in range(POOL_SIZE):
			if _age[old] < _life[old] and _kind[old] == "normal" and _anchor[old].distance_to(screen_pos) < REPEL_MIN_Y:
				_age[old] = maxf(_age[old], _life[old] - 0.085)
	# 3) Cap: never more than MAX_VISIBLE live popups — merge into the nearest of the same family.
	if _live_count() >= MAX_VISIBLE:
		_fast_fade_all()
		var fam: Array[String] = _family(k)
		var c: int = _find_nearest_live(screen_pos, INF, fam)
		if c >= 0 and (_amount[c] > 0 or amount <= 0):
			_merge_into(c, amount, k)
			return
		_retire_oldest()
	var i: int = _cursor
	_cursor = (_cursor + 1) % POOL_SIZE
	_age[i] = LIFETIME + 1.0 # free this slot before the lane scan
	_life[i] = NORMAL_LIFETIME if k == "normal" else LIFETIME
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
	_push[i] = Vector2.ZERO
	_speed[i] = 1.0
	_anchor[i] = screen_pos
	_measure(i)
	# 4) Resolve a lane that stays clear of every live popup for both lifetimes. Candidates are
	#    tested AFTER the safe-band / screen clamp, so a clamp can never squeeze two into one spot.
	var anchor: Vector2 = screen_pos + Vector2(_rng.randf_range(-6.0, 6.0), 0.0 if head_anchored else -18.0)
	if k in BIG_KINDS:
		anchor.y -= BIG_LIFT
		if _hero_screen.is_finite():
			# Fan big hits outward, away from the hero / melee clash, into open space.
			anchor.x += BIG_SIDE_X * (1.0 if anchor.x >= _hero_screen.x else -1.0)
	var side: float = 0.0
	if tall:
		_tall_flip = -_tall_flip
		side = _tall_flip
		anchor.x += side * TALL_SIDE_X
	var placed: Vector2 = _clamp_spawn(anchor, i, tall, side)
	var best_hits: int = 1 << 30
	for off: Vector2 in _lanes:
		if (tall or head_anchored) and off.y > 0.0:
			continue # never drop back onto the struck target's face / torso
		var cand: Vector2 = _hero_clear(_clamp_spawn(anchor + off, i, tall, side), i, _hero_hint(i, anchor))
		var hits: int = _lane_conflicts(cand, i)
		if hits == 0:
			placed = cand
			best_hits = 0
			break
		if hits < best_hits:
			best_hits = hits
			placed = cand
	_base[i] = _hero_clear(placed, i, _hero_hint(i, anchor))
	_age[i] = 0.0
	_queue()


func _find_fold_target(p: Vector2) -> int:
	var best: int = -1
	var best_d: float = FOLD_RADIUS * FOLD_RADIUS
	for j: int in range(POOL_SIZE):
		if _age[j] > _life[j] * 0.8 or not (_kind[j] in FOLD_KINDS):
			continue
		var d: float = minf(_anchor[j].distance_squared_to(p), (_base[j] + _push[j]).distance_squared_to(p))
		if d <= best_d:
			best_d = d
			best = j
	return best


func _find_nearest_live(p: Vector2, radius: float, kinds: Array[String]) -> int:
	## Nearest live popup of `kinds` (by raw anchor or current position) within `radius` px.
	var best: int = -1
	var best_d: float = radius * radius if radius < INF else INF
	for j: int in range(POOL_SIZE):
		if _age[j] > _life[j] * 0.85 or not (_kind[j] in kinds):
			continue
		var d: float = minf(_anchor[j].distance_squared_to(p), _pos(j).distance_squared_to(p))
		if d <= best_d:
			best_d = d
			best = j
	return best


func _max_live_amount() -> int:
	var best: int = 0
	for j: int in range(POOL_SIZE):
		if _age[j] <= _life[j] and _kind[j] in DAMAGE_KINDS:
			best = maxi(best, _amount[j])
	return best


func _live_count() -> int:
	var n: int = 0
	for j: int in range(POOL_SIZE):
		if _age[j] <= _life[j]:
			n += 1
	return n


func _family(k: String) -> Array[String]:
	if k in DAMAGE_KINDS:
		return DAMAGE_KINDS
	var out: Array[String] = [k]
	return out


func _fast_fade_all() -> void:
	for j: int in range(POOL_SIZE):
		if _age[j] <= _life[j]:
			_speed[j] = FAST_FADE


func _retire_oldest() -> void:
	## Frees a visible slot for a hit with no same-family popup to merge into: the oldest live
	## popup jumps to its final fade frames.
	var oldest: int = -1
	for j: int in range(POOL_SIZE):
		if _age[j] <= _life[j] and (oldest < 0 or _age[j] > _age[oldest]):
			oldest = j
	if oldest >= 0:
		_age[oldest] = maxf(_age[oldest], _life[oldest] - 0.06)


func _merge_into(j: int, amount: int, k: String) -> void:
	## Folds a hit into live popup `j` as one running total; a big hit (CRIT!/BACKSTAB!/...) landing
	## on a plain popup upgrades it so the tag still reads.
	if (k in BIG_KINDS and not (_kind[j] in BIG_KINDS)) or (k == "finisher" and _kind[j] == "normal"):
		_life[j] = LIFETIME
		var style: Dictionary = KIND_STYLE[k] as Dictionary
		_kind[j] = k
		_tag[j] = String(style["tag"])
		_color[j] = style["color"] as Color
		_size[j] = maxi(_size[j], int(style["size"]))
	_amount[j] += maxi(amount, 0)
	if _amount[j] > 0:
		_text[j] = ("+%d" if _kind[j] == "heal" else "%d") % _amount[j]
	_bump[j] = maxf(_bump[j], 0.8)
	_speed[j] = 1.0
	_measure(j)
	_queue()


func _hero_hint(i: int, anchor: Vector2) -> Vector2:
	## Point the keep-out pushes toward: the struck target, or INF (= up-right) for Kaelen's own
	## hit / heal numbers.
	return Vector2.INF if _kind[i] in HERO_KINDS else anchor


func _hero_dist(c: Vector2, sweep: float) -> float:
	## Distance from Kaelen's head to glyph-centre `c` over its remaining rise (c -> c - sweep).
	var h: Vector2 = _hero_screen + HERO_HEAD
	var ny: float = clampf(h.y, c.y - maxf(sweep, 0.0), c.y)
	return Vector2(c.x, ny).distance_to(h)


func _hero_dir(c: Vector2, away_hint: Vector2) -> Vector2:
	## Outward push direction: hero -> target, or up-right (mirrored to the popup's side) when the
	## target sits on top of Kaelen / the popup belongs to Kaelen himself.
	var h: Vector2 = _hero_screen + HERO_HEAD
	if away_hint.is_finite():
		var hint: Vector2 = away_hint - h
		if hint.length() >= HERO_HINT_MIN:
			return hint.normalized()
	var off: Vector2 = c - h
	var sx: float = signf(off.x) if absf(off.x) > 4.0 else 1.0
	return Vector2(HERO_UP_RIGHT.x * sx, HERO_UP_RIGHT.y)


func _clear_step(c: Vector2, dir: Vector2, sweep: float) -> float:
	## Shortest step along `dir` that moves the popup's rise path >= HERO_PUSH_TO from the head.
	var hi: float = 0.0
	while hi < 720.0:
		hi += 32.0
		if _hero_dist(c + dir * hi, sweep) >= HERO_PUSH_TO:
			break
	var lo: float = maxf(hi - 32.0, 0.0)
	for _n: int in range(5):
		var mid: float = (lo + hi) * 0.5
		if _hero_dist(c + dir * mid, sweep) >= HERO_PUSH_TO:
			hi = mid
		else:
			lo = mid
	return hi


func _glyph_centre(i: int, base: Vector2) -> Vector2:
	return base - Vector2(0.0, _up[i] * 0.5)


func _clamp_base(out: Vector2, i: int) -> Vector2:
	var min_y: float = _min_base_y(i)
	var r: Vector2 = out
	r.x = clampf(r.x, _half_w[i] + 8.0, maxf(_half_w[i] + 8.0, size.x - _half_w[i] - 8.0))
	r.y = clampf(r.y, min_y, maxf(min_y, size.y - 12.0))
	return r


func _hero_clear(base: Vector2, i: int, away_hint: Vector2) -> Vector2:
	## `base` moved so popup `i` clears the hero keep-out at spawn AND along its whole rise. If the
	## screen / safe-band clamp drags the preferred push back inside, fallback directions are tried.
	var clamped: Vector2 = _clamp_base(base, i)
	if not _hero_screen.is_finite() or _hero_dist(_glyph_centre(i, clamped), RISE_PX) >= HERO_CLEAR:
		return clamped
	var c: Vector2 = _glyph_centre(i, base)
	var h: Vector2 = _hero_screen + HERO_HEAD
	var radial: Vector2 = (c - h).normalized() if c.distance_squared_to(h) > 16.0 else HERO_UP_RIGHT
	var dirs: Array[Vector2] = [_hero_dir(c, away_hint), radial, HERO_UP_RIGHT, Vector2(-HERO_UP_RIGHT.x, HERO_UP_RIGHT.y), Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN]
	var first: Vector2 = Vector2.INF
	for d: Vector2 in dirs:
		var dn: Vector2 = d.normalized()
		var out: Vector2 = _clamp_base(base + dn * _clear_step(c, dn, RISE_PX), i)
		if not first.is_finite():
			first = out
		if _hero_dist(_glyph_centre(i, out), RISE_PX) >= HERO_CLEAR:
			return out
	return first


func _min_base_y(i: int) -> float:
	## Lowest allowed base y so the fully risen popup (tag included) stays under MIN_TOP_Y.
	return MIN_TOP_Y + _up[i] + RISE_PX


func _clamp_spawn(p: Vector2, i: int, tall: bool, side: float) -> Vector2:
	var min_y: float = _min_base_y(i)
	var out: Vector2 = p
	if tall and out.y < min_y - 30.0:
		# Pushed far down by the safe band: slide further sideways so it still clears the body.
		out.x += side * 80.0
	out.x = clampf(out.x, _half_w[i] + 8.0, maxf(_half_w[i] + 8.0, size.x - _half_w[i] - 8.0))
	out.y = clampf(out.y, min_y, maxf(min_y, size.y - 12.0))
	return out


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
	_text_width[i] = _font.get_string_size(_text[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	_tag_width[i] = _tag_font.get_string_size(_tag[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS).x
	var w := maxf(_text_width[i], _tag_width[i])
	# Reserve the widest overshoot, including the outline, before choosing a lane.
	_half_w[i] = (w * 0.5 + float(OUTLINE_PX) * 0.5 + SHADOW_OFFSET.x) * PEAK_SCALE
	var up: float = _font.get_ascent(fs) if not _text[i].is_empty() else 0.0
	if not _tag[i].is_empty():
		up = _tag_font.get_ascent(TAG_FS) + (float(fs) * 0.85 if not _text[i].is_empty() else 0.0)
	_up[i] = (up + TAG_OUTLINE_PX * 0.5) * PEAK_SCALE


func _lane_conflicts(b: Vector2, me: int) -> int:
	## Counts live popups whose rect could ever overlap a new popup placed at base `b`.
	## Positions over time: p(t) = base - rise(age). For an older popup j (age a), the relative
	## offset new-j sweeps [b - bj, b - bj + rise(a)] as both settle, so:
	##   new below j: (b.y - bj.y) >= sep_below  keeps it clear forever;
	##   new above j: (b.y - bj.y) + rise(a) <= -sep_above  keeps it clear forever.
	var hits: int = 0
	var down: float = 6.0
	for j: int in range(POOL_SIZE):
		if j == me or _age[j] > _life[j]:
			continue
		var bj: Vector2 = _base[j] + _push[j]
		if absf(b.x - bj.x) >= maxf(REPEL_MIN_X, _half_w[me] + _half_w[j] + LANE_PAD):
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
		if _age[i] <= _life[i]:
			_age[i] += delta * _speed[i]
			_bump[i] = move_toward(_bump[i], 0.0, delta * 9.0)
			any += 1
	_alive = any
	_keep_off_hero(delta)
	if any > 1:
		_repel(delta)
	queue_redraw()


func _keep_off_hero(delta: float) -> void:
	## Every frame: slide any live popup that drifted into Kaelen's keep-out back out of it.
	_update_hero_screen()
	if not _hero_screen.is_finite():
		return
	var max_step: float = HERO_PUSH_SPEED * delta
	var h: Vector2 = _hero_screen + HERO_HEAD
	for i: int in range(POOL_SIZE):
		if _age[i] > _life[i]:
			continue
		var c: Vector2 = _glyph_centre(i, _pos(i))
		var sweep: float = RISE_PX - _rise(_age[i])
		if _hero_dist(c, sweep) >= HERO_CLEAR:
			continue
		# Live popups slide radially outward (Kaelen walked into them): never across his body.
		var dir: Vector2 = (c - h).normalized() if c.distance_squared_to(h) > 16.0 else _hero_dir(c, _hero_hint(i, _anchor[i]))
		var mv: Vector2 = dir * _clear_step(c, dir, sweep)
		_push[i] += mv.limit_length(max_step)
		var by: float = _base[i].y + _push[i].y
		var min_y: float = _min_base_y(i)
		if by < min_y:
			_push[i].y += min_y - by
		var bx: float = _base[i].x + _push[i].x
		var lo: float = _half_w[i] + 8.0
		_push[i].x += clampf(bx, lo, maxf(lo, size.x - _half_w[i] - 8.0)) - bx


func _pos(i: int) -> Vector2:
	return _base[i] + _push[i] - Vector2(0.0, _rise(_age[i]))


func _repel(delta: float) -> void:
	## Active 2D collision repulsion between live popups (see header). O(n^2) over live ones only.
	_live.clear()
	for i: int in range(POOL_SIZE):
		if _age[i] <= _life[i]:
			_live.append(i)
	var n: int = _live.size()
	var max_step: float = REPEL_SPEED * delta
	for ia: int in range(n):
		for ib: int in range(ia + 1, n):
			var i: int = _live[ia]
			var j: int = _live[ib]
			# `i` = the younger popup (it yields; the settled one stays put).
			if _age[i] > _age[j]:
				var tmp: int = i
				i = j
				j = tmp
			var p_i: Vector2 = _pos(i)
			var p_j: Vector2 = _pos(j)
			var dx: float = p_i.x - p_j.x
			var dy: float = p_i.y - p_j.y
			var need_x: float = maxf(REPEL_MIN_X, _half_w[i] + _half_w[j] + LANE_PAD)
			if absf(dx) >= need_x:
				continue
			# Vertical clearance accounts for the glyph block (number + tag) above each baseline.
			var need_below: float = maxf(REPEL_MIN_Y, _up[i] + 6.0 + LANE_PAD) # i sits under j
			var need_above: float = maxf(REPEL_MIN_Y, _up[j] + 6.0 + LANE_PAD) # i sits over j
			if (dy >= 0.0 and dy >= need_below) or (dy < 0.0 and -dy >= need_above):
				continue
			var min_y: float = _min_base_y(i)
			var cur_base_y: float = _base[i].y + _push[i].y
			# Candidate moves (shortest wins, upward/outward preferred): over j, under j, sideways.
			var up_amt: float = need_above + dy # dy < 0 -> already above, just widen the gap
			var down_amt: float = need_below - dy if dy >= 0.0 else INF
			var can_up: bool = cur_base_y - up_amt >= min_y
			var can_down: bool = down_amt < INF and cur_base_y + down_amt <= size.y - 12.0
			var side_amt: float = need_x - absf(dx)
			var side_dir: float = signf(dx) if absf(dx) > 0.5 else (1.0 if (i & 1) == 0 else -1.0)
			var room_x: bool = (side_dir > 0.0 and p_i.x + side_amt + _half_w[i] < size.x - 8.0) or (side_dir < 0.0 and p_i.x - side_amt - _half_w[i] > 8.0)
			if not room_x:
				side_dir = -side_dir
				side_amt = need_x + absf(dx)
				room_x = (side_dir > 0.0 and p_i.x + side_amt + _half_w[i] < size.x - 8.0) or (side_dir < 0.0 and p_i.x - side_amt - _half_w[i] > 8.0)
			var mv: Vector2 = Vector2.ZERO
			var best: float = INF
			if can_up and up_amt * 0.8 < best:
				best = up_amt * 0.8 # bias upward: numbers drift off faces, toward open air
				mv = Vector2(0.0, -minf(up_amt, max_step))
			if room_x and side_amt * 0.9 < best:
				best = side_amt * 0.9
				mv = Vector2(side_dir * minf(side_amt, max_step), 0.0)
			if can_down and down_amt < best:
				best = down_amt
				mv = Vector2(0.0, minf(down_amt, max_step))
			if best == INF:
				mv = Vector2(side_dir * minf(side_amt, max_step), 0.0)
			_push[i] += mv
			# Never leave the safe band or the screen.
			var by: float = _base[i].y + _push[i].y
			if by < min_y:
				_push[i].y += min_y - by
			var bx: float = _base[i].x + _push[i].x
			var lo: float = _half_w[i] + 8.0
			var hi: float = maxf(lo, size.x - _half_w[i] - 8.0)
			_push[i].x += clampf(bx, lo, hi) - bx


func _draw() -> void:
	# Pass 1: ink outlines, pass 2: fills — grouping glyph draws by atlas so the renderer can
	# batch them; popping popups get a scale transform, settled ones draw untransformed.
	for pass_i: int in range(2):
		for i: int in range(POOL_SIZE):
			var age: float = _age[i]
			if age > _life[i]:
				continue
			_draw_popup(i, age, pass_i == 0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_popup(i: int, age: float, outline_pass: bool) -> void:
	# Punchy pop: overshoot scale then settle (re-pops on coalesce), finish the fade in 120 ms.
	var pop: float = 1.0
	if age < 0.1:
		pop = lerpf(PEAK_SCALE, 1.0, age / 0.1)
	pop = maxf(pop, 1.0 + (PEAK_SCALE - 1.0) * _bump[i])
	var fade: float = smoothstep(0.0, 0.10, _life[i] - age)
	var p: Vector2 = _base[i] + _push[i] - Vector2(0.0, _rise(age))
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
		var w := _text_width[i]
		var base: Vector2 = origin + Vector2(-w * 0.5, 0.0)
		if outline_pass:
			# Soft offset drop shadow under the heavy ink outline lifts the number off the floor.
			draw_string_outline(_font, base + SHADOW_OFFSET, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, OUTLINE_PX, Color(INK_BLACK.r, INK_BLACK.g, INK_BLACK.b, SHADOW_ALPHA * fade))
			draw_string_outline(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, OUTLINE_PX, ink)
		else:
			draw_string(_font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)
	var tag: String = _tag[i]
	if not tag.is_empty():
		var tw := _tag_width[i]
		var ty: float = -float(fs) * 0.85 if not text.is_empty() else 0.0
		var tpos: Vector2 = origin + Vector2(-tw * 0.5, ty)
		if outline_pass:
			draw_string_outline(_tag_font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS, TAG_OUTLINE_PX, ink)
		else:
			draw_string(_tag_font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TAG_FS, col.lightened(0.2))
