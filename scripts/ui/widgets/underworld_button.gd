class_name UnderworldButton
extends Button

## Obsidian & gold menu button: diamond focus pips, shimmer sweep, hover = focus,
## UI sfx through EventBus. Works identically for mouse, keyboard and gamepad.

@export var accent: Color = UnderworldTheme.GOLD_BRIGHT
@export var compact: bool = false

var _hot: float = 0.0
var _phase: float = 0.0


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	alignment = HORIZONTAL_ALIGNMENT_CENTER


func _ready() -> void:
	if compact:
		add_theme_font_size_override("font_size", 22)
		custom_minimum_size.y = maxf(custom_minimum_size.y, 48.0)
	else:
		custom_minimum_size.y = maxf(custom_minimum_size.y, 62.0)
	mouse_entered.connect(_on_mouse_entered)
	focus_entered.connect(_on_focus_entered)
	pressed.connect(_on_pressed)


func _process(delta: float) -> void:
	var target: float = 1.0 if (has_focus() or is_hovered()) and not disabled else 0.0
	var prev: float = _hot
	_hot = move_toward(_hot, target, delta * 7.0)
	if _hot > 0.0:
		_phase += delta * 0.55
		queue_redraw()
	elif prev > 0.0:
		queue_redraw()


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	if r.size.x < 20.0 or r.size.y < 10.0:
		return
	var mid_y: float = r.size.y * 0.5
	var trim: Color = UnderworldTheme.GOLD_DIM.lerp(accent, _hot)
	# Notched end caps (always) — keep the slab from reading as a plain box.
	for side: float in [0.0, 1.0]:
		var x: float = r.size.x * side
		var dir: float = 1.0 if side < 0.5 else -1.0
		draw_colored_polygon(PackedVector2Array([Vector2(x, mid_y - 9.0), Vector2(x + dir * 9.0, mid_y), Vector2(x, mid_y + 9.0)]), trim)
	if _hot <= 0.01:
		return
	UnderworldTheme.draw_shimmer(self, r.grow(-3.0), _phase, UnderworldTheme.with_alpha(UnderworldTheme.GOLD_BRIGHT, 0.16 * _hot), 70.0)
	var a: float = _hot
	var pip_half: Vector2 = Vector2(8.0, 8.0) * (0.6 + 0.4 * a)
	var bob: float = sin(_phase * TAU * 1.6) * 3.0 * a
	UnderworldTheme.draw_diamond(self, Vector2(-22.0 - bob, mid_y), pip_half, UnderworldTheme.with_alpha(accent, a), UnderworldTheme.INK, 2.0)
	UnderworldTheme.draw_diamond(self, Vector2(r.size.x + 22.0 + bob, mid_y), pip_half, UnderworldTheme.with_alpha(accent, a), UnderworldTheme.INK, 2.0)
	draw_line(Vector2(r.size.x * 0.2, r.size.y - 5.0), Vector2(r.size.x * 0.8, r.size.y - 5.0), UnderworldTheme.with_alpha(UnderworldTheme.CRIMSON_BRIGHT, 0.7 * a), 2.0, true)


func _on_mouse_entered() -> void:
	if not disabled and focus_mode != Control.FOCUS_NONE:
		grab_focus()


func _on_focus_entered() -> void:
	EventBus.sfx_requested.emit("ui_hover", Vector2.ZERO, 0.06)


func _on_pressed() -> void:
	EventBus.sfx_requested.emit("ui_confirm", Vector2.ZERO, 0.04)
