extends UnderworldModal

## Dramatic Olympian Boon selection & Pom of Power upgrade modal.
## Left: god portrait (painted asset or inked fallback bust). Right: crest header + stacked cards.

signal boon_chosen(boon: Resource, rarity: String)
signal pom_chosen(boon_id: String)

const CARD_X: float = 780.0
const CARD_TOP: float = 266.0
const CARD_GAP: float = 22.0
## Portraits whose first opaque row is a wide flat cut (e.g. a plume cropped by the painter) get a
## feathered dissolve over this many screen px so the crop never reads as a hard edge.
const PORTRAIT_FEATHER_PX: float = 150.0
const PORTRAIT_FLAT_MIN_SPAN: float = 0.2
## Translucent obsidian-navy veil: the paused live chamber (pillars, Boon orb glow) breathes
## through at ~0.72 coverage in the centre, deepening radially to ~0.86 in the corners.
const SCRIM_COLOR: Color = Color(0.022, 0.026, 0.055, 0.72)
## Extra vignette alpha at the screen corners: 1 - (1 - 0.72) * (1 - 0.5) = 0.86 total.
const SCRIM_CORNER_ALPHA: float = 0.5
const SCRIM_INNER: float = 0.5 # vignette starts at this fraction of the half-diagonal ellipse
const SCRIM_SEGS: int = 40

static var _flat_top_cache: Dictionary = {}
static var _scrim_dirs: PackedVector2Array = PackedVector2Array()
static var _scrim_indices: PackedInt32Array = PackedInt32Array()

var mode: String = "offer"
var god_id: String = "zeus"
var _offers: Array[Dictionary] = []
var _cards: Array[BoonCard] = []
var _portrait: Texture2D = null
var _crest: Texture2D = null
var _accent: Color = UnderworldTheme.GOLD
var _resolving: bool = false
var _card_root: Control = null
var _intro: float = 0.0
var _portrait_cut_v: float = -1.0


func _build() -> void:
	cancel_closes = false
	input_lock_sec = 0.35
	_card_root = Control.new()
	_card_root.name = "Cards"
	_card_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(_card_root, Vector2.ZERO, STAGE_SIZE)


func open_offer(offer_god_id: String, choices: Array) -> void:
	mode = "offer"
	god_id = offer_god_id.to_lower() if not offer_god_id.is_empty() else "zeus"
	var offers: Array[Dictionary] = []
	for c: Variant in choices:
		var n: Dictionary = BoonPresenter.normalize_offer(c)
		if n.get("boon") != null:
			offers.append(n)
	if not offers.is_empty() and (god_id == "duo" or god_id.is_empty()):
		god_id = _presiding_god(offers)
	_open_with(offers)


func _presiding_god(offers: Array[Dictionary]) -> String:
	## A Duo-only offer still needs a real Olympian bust: prefer any single-god boon in the
	## offer, else the first Duo partner god.
	for o: Dictionary in offers:
		var gid: String = BoonPresenter.god_id(o.get("boon") as Resource)
		if gid != "duo" and UnderworldTheme.GOD_COLORS.has(gid):
			return gid
	for o2: Dictionary in offers:
		var partner: String = BoonPresenter.str_field(o2.get("boon") as Resource, "duo_god_a").to_lower()
		if not partner.is_empty():
			return partner
	return "zeus"


func open_pom(upgradable: Array) -> void:
	mode = "pom"
	god_id = "pom"
	var offers: Array[Dictionary] = []
	for c: Variant in upgradable:
		var n: Dictionary = BoonPresenter.normalize_offer(c)
		if n.get("boon") != null:
			offers.append(n)
	_open_with(offers)


func _open_with(offers: Array[Dictionary]) -> void:
	_offers = offers.slice(0, 4)
	# Never show the same passive crest twice in one offer (gauntlet / owl / scales).
	BoonPresenter.assign_passive_icons(_offers)
	_resolving = false
	_intro = 0.0
	_accent = UnderworldTheme.CRIMSON_BRIGHT if mode == "pom" else UnderworldTheme.god_color(god_id)
	_portrait = null if mode == "pom" else UnderworldTheme.portrait_texture(god_id)
	_portrait_cut_v = _flat_top_v(_portrait)
	_crest = null if mode == "pom" else UnderworldTheme.crest_texture(god_id)
	for c: BoonCard in _cards:
		c.queue_free()
	_cards.clear()
	var count: int = _offers.size()
	var card_h: float = BoonCard.CARD_SIZE.y
	var total_h: float = float(count) * card_h + float(maxi(count - 1, 0)) * CARD_GAP
	var top: float = CARD_TOP + maxf(0.0, (3.0 * card_h + 2.0 * CARD_GAP - total_h) * 0.5)
	if count == 4:
		top = CARD_TOP - 40.0
	for i: int in range(count):
		var card: BoonCard = BoonCard.new()
		card.name = "BoonCard%d" % i
		_card_root.add_child(card)
		card.size = BoonCard.CARD_SIZE
		card.base_x = CARD_X
		card.position = Vector2(CARD_X + 260.0, top + float(i) * (card_h + (CARD_GAP if count < 4 else 10.0)))
		card.setup(i, _offers[i], mode)
		card.modulate.a = 0.0
		card.chosen.connect(_on_card_chosen)
		_cards.append(card)
	for i: int in range(count):
		var prev: BoonCard = _cards[(i - 1 + count) % count]
		var next: BoonCard = _cards[(i + 1) % count]
		_cards[i].focus_neighbor_top = _cards[i].get_path_to(prev)
		_cards[i].focus_neighbor_bottom = _cards[i].get_path_to(next)
		_cards[i].focus_neighbor_left = _cards[i].get_path_to(_cards[i])
		_cards[i].focus_neighbor_right = _cards[i].get_path_to(_cards[i])
		_cards[i].focus_previous = _cards[i].get_path_to(prev)
		_cards[i].focus_next = _cards[i].get_path_to(next)
		var tw: Tween = create_tween()
		tw.tween_interval(0.06 + 0.07 * float(i))
		tw.set_parallel(true)
		tw.tween_property(_cards[i], "modulate:a", 1.0, 0.2)
	open_modal()
	if count == 0:
		# Nothing to offer: close gracefully on next frame.
		_close_empty.call_deferred()


func _close_empty() -> void:
	close(true)


func _focus_default() -> void:
	if not _cards.is_empty() and is_inside_tree():
		_cards[0].grab_focus()


func _tick(delta: float) -> void:
	_intro = minf(1.0, _intro + delta * 3.2)
	# Cards slide in from the right; BoonCard keeps base_x as rest position.
	for c: BoonCard in _cards:
		if c.modulate.a > 0.0 and not _resolving:
			c.base_x = lerpf(c.base_x, CARD_X, minf(1.0, delta * 14.0))
	if _intro < 1.0:
		for c2: BoonCard in _cards:
			if c2.modulate.a < 0.05:
				c2.base_x = CARD_X + 260.0


func _on_card_chosen(card_index: int) -> void:
	if _resolving or not accepts_input() or card_index < 0 or card_index >= _offers.size():
		return
	_resolving = true
	var offer: Dictionary = _offers[card_index]
	var picked: BoonCard = _cards[card_index]
	picked.flash_selected()
	EventBus.sfx_requested.emit("boon_pickup" if mode == "offer" else "pom_upgrade", Vector2.ZERO, 0.03)
	for c: BoonCard in _cards:
		if c != picked:
			var tw: Tween = create_tween()
			tw.tween_property(c, "modulate:a", 0.0, 0.18)
	var t: SceneTreeTimer = get_tree().create_timer(0.34, true, false, true)
	await t.timeout
	if not is_inside_tree():
		return
	var boon_res: Resource = offer.get("boon") as Resource
	close(true)
	if mode == "offer":
		boon_chosen.emit(boon_res, String(offer.get("rarity", "Common")))
		EventBus.boon_selected.emit(boon_res, String(offer.get("rarity", "Common")))
	else:
		var bid: String = BoonPresenter.str_field(boon_res, "boon_id")
		RunManager.upgrade_boon_pom(bid)
		pom_chosen.emit(bid)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	super._unhandled_input(event)
	if _cards.is_empty() or _resolving:
		return
	var focused: int = _focused_index()
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and k.keycode >= KEY_1 and k.keycode <= KEY_4:
			var idx: int = int(k.keycode - KEY_1)
			if idx < _cards.size():
				get_viewport().set_input_as_handled()
				_cards[idx].grab_focus()
				_on_card_chosen(idx)
				return
	# WASD / stick (move_*) when not already covered by ui_* focus navigation.
	if event.is_action_pressed("move_up") and not event.is_action("ui_up"):
		get_viewport().set_input_as_handled()
		_cards[(maxi(focused, 0) - 1 + _cards.size()) % _cards.size()].grab_focus()
	elif event.is_action_pressed("move_down") and not event.is_action("ui_down"):
		get_viewport().set_input_as_handled()
		_cards[(focused + 1) % _cards.size()].grab_focus()
	elif (event is InputEventKey or event is InputEventJoypadButton) and (event.is_action_pressed("interact") or event.is_action_pressed("attack")) and not event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()
		_on_card_chosen(maxi(focused, 0))
	elif focused < 0 and (event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		_cards[0].grab_focus()


func _focused_index() -> int:
	for i: int in range(_cards.size()):
		if _cards[i].has_focus():
			return i
	return -1


func _draw_backdrop() -> void:
	## Soft translucent veil + one vertex-coloured radial vignette mesh (single draw), replacing
	## the near-opaque inked scrim so the dimmed live chamber shows behind the god and the cards.
	var full: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(full, SCRIM_COLOR)
	_ensure_scrim_mesh()
	var c: Vector2 = full.get_center()
	# Elliptical rings sized to the screen aspect; the outer ring passes exactly through the corners.
	var outer: Vector2 = size * 0.5 * sqrt(2.0)
	var radii: Array[float] = [SCRIM_INNER, 0.78, 1.0]
	var alphas: Array[float] = [0.0, SCRIM_CORNER_ALPHA * 0.45, SCRIM_CORNER_ALPHA]
	var pts: PackedVector2Array = PackedVector2Array()
	var cols: PackedColorArray = PackedColorArray()
	pts.resize(radii.size() * SCRIM_SEGS)
	cols.resize(radii.size() * SCRIM_SEGS)
	for k: int in range(radii.size()):
		var col: Color = Color(SCRIM_COLOR.r, SCRIM_COLOR.g, SCRIM_COLOR.b, alphas[k])
		for j: int in range(SCRIM_SEGS):
			var idx: int = k * SCRIM_SEGS + j
			pts[idx] = c + _scrim_dirs[j] * outer * radii[k]
			cols[idx] = col
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _scrim_indices, pts, cols)


static func _ensure_scrim_mesh() -> void:
	if not _scrim_dirs.is_empty():
		return
	for j: int in range(SCRIM_SEGS):
		_scrim_dirs.append(Vector2.from_angle(TAU * float(j) / float(SCRIM_SEGS)))
	for k: int in range(2):
		for j: int in range(SCRIM_SEGS):
			var j2: int = (j + 1) % SCRIM_SEGS
			var a: int = k * SCRIM_SEGS + j
			var b: int = k * SCRIM_SEGS + j2
			var d: int = (k + 1) * SCRIM_SEGS + j
			var e: int = (k + 1) * SCRIM_SEGS + j2
			_scrim_indices.append_array(PackedInt32Array([a, d, b, b, d, e]))


func _draw() -> void:
	super._draw()
	var off: Vector2 = stage.position
	var e: float = 1.0 - pow(1.0 - _intro, 3.0)
	# God-coloured radial bloom behind the portrait.
	UnderworldTheme.draw_radial_glow(self, off + Vector2(380.0, 560.0), 620.0, UnderworldTheme.with_alpha(_accent, 0.55), 14)
	# Light shaft (Boon orb beam motif).
	var beam_x: float = off.x + 380.0
	UnderworldTheme.draw_quad_hgradient(self, Rect2(beam_x - 120.0, off.y - 20.0, 120.0, 1120.0), UnderworldTheme.with_alpha(_accent, 0.0), UnderworldTheme.with_alpha(_accent, 0.12))
	UnderworldTheme.draw_quad_hgradient(self, Rect2(beam_x, off.y - 20.0, 120.0, 1120.0), UnderworldTheme.with_alpha(_accent, 0.12), UnderworldTheme.with_alpha(_accent, 0.0))
	UnderworldTheme.draw_ember_particles(self, Rect2(off + Vector2(60.0, 120.0), Vector2(660.0, 960.0)), _anim_t, 26, UnderworldTheme.with_alpha(_accent.lerp(UnderworldTheme.GOLD_BRIGHT, 0.4), 0.85), 11)
	# Portrait.
	var pr: Rect2 = Rect2(off + Vector2(40.0 - 120.0 * (1.0 - e), 150.0), Vector2(700.0, 930.0))
	if mode == "pom":
		_draw_pom(off + Vector2(380.0 - 120.0 * (1.0 - e), 560.0), 190.0)
	elif _portrait != null:
		# Aspect-fit + bottom-aligned inside a 930px-tall box that starts 150px below the stage
		# top: the bust is never scaled past the box, so the helmet plume (and the transparent
		# headroom painted above it) is always fully on screen, never flat-cropped.
		# Soft god-coloured halo hugging the painted bust (head/shoulders), then the bust itself.
		var halo_c: Vector2 = pr.position + Vector2(pr.size.x * 0.5, pr.size.y * 0.42)
		var breathe: float = 0.92 + 0.08 * sin(_anim_t * 1.6)
		UnderworldTheme.draw_radial_glow(self, halo_c, 430.0 * breathe, UnderworldTheme.with_alpha(_accent.lerp(UnderworldTheme.GOLD_BRIGHT, 0.25), 0.7 * e), 10)
		UnderworldTheme.draw_radial_glow(self, halo_c + Vector2(0.0, -120.0), 240.0, UnderworldTheme.with_alpha(_accent.lightened(0.3), 0.45 * e), 8)
		_draw_portrait(_portrait, pr, e)
	else:
		UnderworldTheme.draw_portrait_bust(self, god_id, pr, _accent, _anim_t, true)
	_draw_header(off, e)
	_draw_footer(off)


static func _flat_top_v(tex: Texture2D) -> float:
	## Normalised v of the portrait's first opaque row when it is a wide flat crop, else -1.
	## Computed once per texture (cached), never per frame.
	if tex == null:
		return -1.0
	var key: String = tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_instance_id())
	if _flat_top_cache.has(key):
		return float(_flat_top_cache[key])
	var v: float = -1.0
	var img: Image = tex.get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img = img.duplicate() as Image
			img.decompress()
		var used: Rect2i = img.get_used_rect()
		if used.size.y > 0 and used.position.y > 0:
			var opaque: int = 0
			for x: int in range(used.position.x, used.end.x, 2):
				if img.get_pixel(x, used.position.y).a > 0.5:
					opaque += 2
			if float(opaque) / float(img.get_width()) >= PORTRAIT_FLAT_MIN_SPAN:
				v = float(used.position.y) / float(img.get_height())
	_flat_top_cache[key] = v
	return v


func _draw_portrait(tex: Texture2D, r: Rect2, e: float) -> void:
	## Aspect-fit, bottom-aligned bust. A flat-cropped top edge dissolves over PORTRAIT_FEATHER_PX
	## (eased 0 -> 0.45 -> 1 alpha) into the god bloom, so the plume never reads as clipped.
	var ts: Vector2 = tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var sc: float = minf(r.size.x / ts.x, r.size.y / ts.y)
	var dst: Rect2 = Rect2(Vector2(r.position.x + (r.size.x - ts.x * sc) * 0.5, r.end.y - ts.y * sc), ts * sc)
	var full: Color = Color(1.0, 1.0, 1.0, e)
	if _portrait_cut_v < 0.0:
		draw_texture_rect(tex, dst, false, full)
		return
	var v0: float = _portrait_cut_v
	var v2: float = minf(1.0, v0 + PORTRAIT_FEATHER_PX / dst.size.y)
	var v1: float = lerpf(v0, v2, 0.4)
	var stops: PackedFloat32Array = PackedFloat32Array([v0, v1, v2, 1.0])
	var alphas: PackedFloat32Array = PackedFloat32Array([0.0, 0.45, 1.0, 1.0])
	for k: int in range(3):
		var ya: float = dst.position.y + dst.size.y * stops[k]
		var yb: float = dst.position.y + dst.size.y * stops[k + 1]
		if yb - ya < 0.5:
			continue
		var ca: Color = Color(1.0, 1.0, 1.0, alphas[k] * e)
		var cb: Color = Color(1.0, 1.0, 1.0, alphas[k + 1] * e)
		var pts: PackedVector2Array = PackedVector2Array([Vector2(dst.position.x, ya), Vector2(dst.end.x, ya), Vector2(dst.end.x, yb), Vector2(dst.position.x, yb)])
		var uvs: PackedVector2Array = PackedVector2Array([Vector2(0.0, stops[k]), Vector2(1.0, stops[k]), Vector2(1.0, stops[k + 1]), Vector2(0.0, stops[k + 1])])
		draw_polygon(pts, PackedColorArray([ca, ca, cb, cb]), uvs, tex)


func _draw_header(off: Vector2, e: float) -> void:
	var crest_c: Vector2 = off + Vector2(CARD_X + 62.0, 150.0)
	if mode == "pom":
		UnderworldTheme.draw_bevel_diamond(self, crest_c, 58.0, UnderworldTheme.OBSIDIAN, _accent, 0.35)
		_draw_pom(crest_c, 30.0)
	elif _crest != null:
		# Real HD classical god crest (its own gilded diamond frame), haloed in the god's colour.
		UnderworldTheme.draw_radial_glow(self, crest_c, 120.0, UnderworldTheme.with_alpha(_accent.lerp(UnderworldTheme.GOLD_BRIGHT, 0.35), 0.55 * e), 8)
		UnderworldTheme.draw_diamond(self, crest_c + Vector2(4.0, 7.0), Vector2(64.0, 64.0), UnderworldTheme.with_alpha(Color(0.0, 0.0, 0.0, 1.0), 0.5 * e), UnderworldTheme.INK, 0.0)
		var cs: float = 136.0
		draw_texture_rect(_crest, Rect2(crest_c - Vector2(cs, cs) * 0.5, Vector2(cs, cs)), false, Color(1.06, 1.06, 1.06, e))
	else:
		UnderworldTheme.draw_bevel_diamond(self, crest_c, 58.0, UnderworldTheme.OBSIDIAN, _accent, 0.35)
		UnderworldTheme.draw_emblem(self, god_id, crest_c, 32.0, _accent, true)
	var x: float = crest_c.x + 92.0
	var kicker: String = "A GIFT OF POWER" if mode == "pom" else "BLESSINGS OF OLYMPUS"
	var name_text: String = "POM OF POWER" if mode == "pom" else UnderworldTheme.god_name(god_id).to_upper()
	var sub_text: String = "Choose a blessing to empower" if mode == "pom" else UnderworldTheme.god_title(god_id)
	var dfont: Font = UnderworldTheme.display_font()
	var tfont: Font = UnderworldTheme.title_font()
	# Unified Olympian header: gold kicker, gleaming antique gold-ivory god name and soft
	# parchment-gold epithet; the god's own colour lives only in the crest halo behind it.
	var name_col: Color = _accent.lightened(0.15) if mode == "pom" else UnderworldTheme.HEADER_NAME_GOLD
	var sub_col: Color = UnderworldTheme.SUBTITLE_GILT if mode == "pom" else UnderworldTheme.HEADER_EPITHET_GOLD
	draw_string(dfont, Vector2(x, crest_c.y - 52.0), kicker, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, UnderworldTheme.with_alpha(UnderworldTheme.GOLD, e))
	draw_string_outline(tfont, Vector2(x, crest_c.y + 18.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 64, 10, UnderworldTheme.INK)
	draw_string(tfont, Vector2(x, crest_c.y + 18.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 64, name_col)
	var bfont: Font = UnderworldTheme.body_font()
	draw_string_outline(bfont, Vector2(x + 4.0, crest_c.y + 56.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 28, 5, UnderworldTheme.INK)
	draw_string(bfont, Vector2(x + 4.0, crest_c.y + 56.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 28, sub_col)
	var rule_c: Vector2 = off + Vector2(CARD_X + BoonCard.CARD_SIZE.x * 0.5, 240.0)
	UnderworldTheme.draw_filigree_rule(self, rule_c, BoonCard.CARD_SIZE.x * 0.5, UnderworldTheme.GOLD)


func _draw_footer(off: Vector2) -> void:
	var y: float = off.y + 1016.0
	var x: float = off.x + CARD_X + 24.0
	# Feathered obsidian strip so the legend reads over any portrait bloom.
	var strip: Rect2 = Rect2(Vector2(x - 24.0, y - 32.0), Vector2(BoonCard.CARD_SIZE.x + 20.0, 60.0))
	UnderworldTheme.draw_quad_hgradient(self, strip, UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.78), UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.0))
	x = _key_hint(Vector2(x, y), "W/S", "Choose")
	x = _key_hint(Vector2(x + 36.0, y), "E", "Accept")
	x = _key_hint(Vector2(x + 36.0, y), "1-%d" % maxi(_cards.size(), 1), "Quick Pick")
	if mode == "offer":
		var note: String = "Core slot blessings replace the one you carry."
		var f: Font = UnderworldTheme.body_medium_font()
		var nfs: int = 20
		var room: float = off.x + CARD_X + BoonCard.CARD_SIZE.x - (x + 40.0)
		while nfs > 16 and f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1.0, nfs).x > room:
			nfs -= 1
		if f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1.0, nfs).x <= room:
			draw_string_outline(f, Vector2(x + 40.0, y + 8.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1.0, nfs, 4, UnderworldTheme.INK)
			draw_string(f, Vector2(x + 40.0, y + 8.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1.0, nfs, UnderworldTheme.BONE.darkened(0.08))


func _key_hint(pos: Vector2, key: String, action: String) -> float:
	## Gold keycap (bright gold rim + glyph on obsidian) + 22px crisp ivory action label.
	var f: Font = UnderworldTheme.display_font()
	var kfs: int = 22
	var kw: float = maxf(36.0, f.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1.0, kfs).x + 22.0)
	var cap: Rect2 = Rect2(pos + Vector2(0.0, -20.0), Vector2(kw, 38.0))
	var pts: PackedVector2Array = UnderworldTheme.chamfer_points(cap, 7.0)
	draw_colored_polygon(UnderworldTheme.chamfer_points(cap.grow(2.0), 8.0), UnderworldTheme.INK)
	draw_colored_polygon(pts, Color(0.16, 0.12, 0.06, 1.0))
	draw_polyline(UnderworldTheme.closed(pts), UnderworldTheme.GOLD_BRIGHT, 2.0, true)
	UnderworldTheme.draw_text_centered(self, f, cap.get_center(), key, kfs, UnderworldTheme.GOLD_BRIGHT, 3)
	var bf: Font = UnderworldTheme.body_font()
	var ivory: Color = Color(0.984, 0.965, 0.922, 1.0)
	draw_string_outline(bf, Vector2(cap.end.x + 12.0, pos.y + 8.0), action, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, 5, UnderworldTheme.INK)
	draw_string(bf, Vector2(cap.end.x + 12.0, pos.y + 8.0), action, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, ivory)
	return cap.end.x + 12.0 + bf.get_string_size(action, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22).x


func _draw_pom(c: Vector2, r: float) -> void:
	## Inked pomegranate of power.
	UnderworldTheme.draw_radial_glow(self, c, r * 1.8, UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, 0.6), 10)
	var body: PackedVector2Array = UnderworldTheme.ellipse_points(c + Vector2(0.0, r * 0.08), Vector2(r, r * 0.92), 36)
	draw_colored_polygon(body, UnderworldTheme.CRIMSON.darkened(0.1))
	draw_colored_polygon(UnderworldTheme.ellipse_points(c + Vector2(-r * 0.3, -r * 0.22), Vector2(r * 0.32, r * 0.22), 18, -0.5), UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT.lightened(0.35), 0.75))
	draw_polyline(UnderworldTheme.closed(body), UnderworldTheme.INK, maxf(3.0, r * 0.06), true)
	for k: int in range(5):
		var a: float = -PI * 0.5 + (float(k) - 2.0) * 0.32
		var base: Vector2 = c + Vector2(0.0, -r * 0.82)
		var tip: Vector2 = base + Vector2.from_angle(a) * r * 0.42
		var side: Vector2 = Vector2.from_angle(a + PI * 0.5) * r * 0.1
		var crown: PackedVector2Array = PackedVector2Array([base - side, tip, base + side])
		draw_colored_polygon(crown, UnderworldTheme.BLOOD.lightened(0.1))
		draw_polyline(UnderworldTheme.closed(crown), UnderworldTheme.INK, maxf(2.0, r * 0.03), true)
	draw_arc(c + Vector2(r * 0.25, r * 0.2), r * 0.45, 0.2, 1.4, 12, UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.5), maxf(2.0, r * 0.04), true)
