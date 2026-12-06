extends UnderworldModal

## Charon's Crossing: Stygian boatman portrait, 3 wares with Obol pricing & live affordability.
## Item dict: {item_id, display_name, description, cost, kind, value, icon_id?, god_id?}.
## Built-in effects: kind "heal" (RunManager.heal_player(value)), "max_hp" (add_max_hp(value)).
## Every purchase emits `item_purchased(item)` so gameplay can apply other kinds.

signal item_purchased(item: Dictionary)
signal shop_closed()

const CARD_Y: float = 300.0
const CARD_X0: float = 610.0
const CARD_GAP: float = 30.0

var _items: Array[Dictionary] = []
var _cards: Array[ShopCard] = []
var _leave_btn: UnderworldButton = null
var _portrait: Texture2D = null
var _obol_pulse: float = 0.0
var _card_root: Control = null


func _build() -> void:
	backdrop_color = Color(0.02, 0.012, 0.03, 0.84)
	_card_root = Control.new()
	_card_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(_card_root, Vector2.ZERO, STAGE_SIZE)
	_leave_btn = UnderworldButton.new()
	_leave_btn.text = "LEAVE"
	place(_leave_btn, Vector2(CARD_X0 + (ShopCard.CARD_SIZE.x * 3.0 + CARD_GAP * 2.0) * 0.5 - 150.0, 924.0), Vector2(300.0, 62.0))
	_leave_btn.pressed.connect(close)
	EventBus.currencies_changed.connect(_on_currencies)


func open_shop(items: Array) -> void:
	_items.clear()
	for it: Variant in items:
		if it is Dictionary:
			_items.append((it as Dictionary).duplicate())
		elif it is Resource:
			# Allow selling boons directly.
			var res: Resource = it as Resource
			_items.append({
				"item_id": BoonPresenter.str_field(res, "boon_id", "boon"),
				"display_name": BoonPresenter.display_name(res),
				"description": BoonPresenter.str_field(res, "description"),
				"cost": 150, "kind": "boon", "god_id": BoonPresenter.god_id(res), "boon": res
			})
	_items = _items.slice(0, 3)
	_portrait = AssetRegistry.get_texture("portraits/charon.png")
	for c: ShopCard in _cards:
		c.queue_free()
	_cards.clear()
	var n: int = _items.size()
	var total_w: float = float(n) * ShopCard.CARD_SIZE.x + float(maxi(n - 1, 0)) * CARD_GAP
	var x0: float = CARD_X0 + (ShopCard.CARD_SIZE.x * 3.0 + CARD_GAP * 2.0 - total_w) * 0.5
	for i: int in range(n):
		var card: ShopCard = ShopCard.new()
		_card_root.add_child(card)
		card.setup(i, _items[i])
		card.set_base_position(Vector2(x0 + float(i) * (ShopCard.CARD_SIZE.x + CARD_GAP), CARD_Y))
		card.chosen.connect(_on_card_chosen)
		_cards.append(card)
	var chain: Array[Control] = []
	for c2: ShopCard in _cards:
		chain.append(c2)
	for i2: int in range(chain.size()):
		var prev: Control = chain[(i2 - 1 + chain.size()) % chain.size()]
		var next: Control = chain[(i2 + 1) % chain.size()]
		chain[i2].focus_neighbor_left = chain[i2].get_path_to(prev)
		chain[i2].focus_neighbor_right = chain[i2].get_path_to(next)
		chain[i2].focus_neighbor_bottom = chain[i2].get_path_to(_leave_btn)
		chain[i2].focus_neighbor_top = chain[i2].get_path_to(_leave_btn)
	if not chain.is_empty():
		_leave_btn.focus_neighbor_top = _leave_btn.get_path_to(chain[0])
		_leave_btn.focus_neighbor_bottom = _leave_btn.get_path_to(chain[0])
	open_modal()
	_show_charon_line("shop_greet")


func _focus_default() -> void:
	if not is_inside_tree():
		return
	for c: ShopCard in _cards:
		if not c.sold:
			c.grab_focus()
			return
	_leave_btn.grab_focus()


func _on_card_chosen(idx: int) -> void:
	if not accepts_input() or idx < 0 or idx >= _cards.size():
		return
	var card: ShopCard = _cards[idx]
	if card.sold:
		card.deny()
		return
	if not RunManager.spend_obols(card.cost):
		card.deny()
		EventBus.sfx_requested.emit("ui_denied", Vector2.ZERO, 0.02)
		return
	card.mark_sold()
	_items[idx]["sold"] = true
	var it: Dictionary = _items[idx]
	var kind: String = String(it.get("kind", "")).to_lower()
	var value: int = int(it.get("value", 0))
	match kind:
		"heal", "food", "restore":
			RunManager.heal_player(value if value > 0 else 30)
		"max_hp", "vitality":
			RunManager.add_max_hp(value if value > 0 else 25)
	EventBus.sfx_requested.emit("shop_purchase", Vector2.ZERO, 0.02)
	_show_charon_line("shop_purchase")
	item_purchased.emit(it)
	for c: ShopCard in _cards:
		c.refresh_affordability()


func _show_charon_line(context: String) -> void:
	var root: Node = get_parent()
	if root != null and root.has_method("show_bark"):
		root.call("show_bark", "charon", "", context, true)


func _on_currencies(_obols: int, _darkness: int) -> void:
	_obol_pulse = 1.0
	for c: ShopCard in _cards:
		c.refresh_affordability()


func _finish_close() -> void:
	super._finish_close()
	shop_closed.emit()


func _tick(delta: float) -> void:
	_obol_pulse = move_toward(_obol_pulse, 0.0, delta * 3.0)


func _draw() -> void:
	super._draw()
	var off: Vector2 = stage.position
	var violet: Color = UnderworldTheme.god_color("charon")
	UnderworldTheme.draw_radial_glow(self, off + Vector2(300.0, 600.0), 560.0, UnderworldTheme.with_alpha(violet, 0.5), 12)
	# Styx water line under the boatman.
	UnderworldTheme.draw_quad_gradient(self, Rect2(off + Vector2(0.0, 900.0), Vector2(620.0, 180.0)), UnderworldTheme.with_alpha(Color(0.2, 0.05, 0.25, 1.0), 0.0), UnderworldTheme.with_alpha(Color(0.25, 0.04, 0.3, 1.0), 0.8))
	var pr: Rect2 = Rect2(off + Vector2(20.0, 220.0), Vector2(560.0, 860.0))
	if _portrait != null:
		UnderworldTheme.draw_texture_fit(self, _portrait, pr, true)
	else:
		UnderworldTheme.draw_portrait_bust(self, "charon", pr, violet, _anim_t, true)
		# Oar.
		draw_line(off + Vector2(470.0, 300.0), off + Vector2(250.0, 1080.0), UnderworldTheme.INK, 16.0, true)
		draw_line(off + Vector2(470.0, 300.0), off + Vector2(250.0, 1080.0), Color(0.3, 0.2, 0.14, 1.0), 9.0, true)
	UnderworldTheme.draw_ember_particles(self, Rect2(off + Vector2(0.0, 300.0), Vector2(620.0, 780.0)), _anim_t, 18, UnderworldTheme.with_alpha(violet.lightened(0.3), 0.8), 21)
	# Header.
	var hx: float = off.x + CARD_X0
	var df: Font = UnderworldTheme.display_font()
	draw_string(df, Vector2(hx, off.y + 108.0), "WARES OF THE STYX", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, UnderworldTheme.GOLD)
	var tf: Font = UnderworldTheme.title_font()
	draw_string_outline(tf, Vector2(hx, off.y + 176.0), "CHARON'S CROSSING", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 62, 10, UnderworldTheme.INK)
	draw_string(tf, Vector2(hx, off.y + 176.0), "CHARON'S CROSSING", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 62, violet.lightened(0.35))
	var span: float = ShopCard.CARD_SIZE.x * 3.0 + CARD_GAP * 2.0
	UnderworldTheme.draw_filigree_rule(self, Vector2(hx + span * 0.5, off.y + 226.0), span * 0.5, UnderworldTheme.GOLD)
	# Obol purse (top-right).
	var purse_c: Vector2 = off + Vector2(CARD_X0 + span - 30.0, 140.0)
	var pr2: float = 26.0 * (1.0 + 0.2 * _obol_pulse)
	UnderworldTheme.draw_emblem(self, "obol", purse_c, pr2, UnderworldTheme.GOLD, true)
	var bf: Font = UnderworldTheme.body_font()
	var ot: String = str(RunManager.obols)
	var ow: float = bf.get_string_size(ot, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 48).x
	draw_string_outline(bf, Vector2(purse_c.x - 40.0 - ow, purse_c.y + 17.0), ot, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 48, 7, UnderworldTheme.INK)
	draw_string(bf, Vector2(purse_c.x - 40.0 - ow, purse_c.y + 17.0), ot, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 48, UnderworldTheme.GOLD_BRIGHT)
