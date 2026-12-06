class_name UnderworldModal
extends Control

## Shared base for full-screen underworld modals: inked backdrop, centred 1920x1080 stage,
## fade/scale entrance, input lock-out (prevents attack-spam picks), cancel handling.

signal opened()
signal closed()

const STAGE_SIZE: Vector2 = Vector2(1920.0, 1080.0)

@export var backdrop_color: Color = UnderworldTheme.BACKDROP
@export var cancel_closes: bool = true
@export var input_lock_sec: float = 0.3
@export var blocks_gameplay: bool = true

var stage: Control = null
var is_open: bool = false
var _input_ready_msec: int = 0
var _anim_t: float = 0.0
var _tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UnderworldTheme.get_theme()
	stage = Control.new()
	stage.name = "Stage"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.set_anchors_preset(Control.PRESET_CENTER)
	stage.offset_left = -STAGE_SIZE.x * 0.5
	stage.offset_top = -STAGE_SIZE.y * 0.5
	stage.offset_right = STAGE_SIZE.x * 0.5
	stage.offset_bottom = STAGE_SIZE.y * 0.5
	stage.pivot_offset = STAGE_SIZE * 0.5
	add_child(stage)
	_build()
	visible = false


## Override: construct child controls under `stage`.
func _build() -> void:
	pass


## Override: give initial focus once opened.
func _focus_default() -> void:
	pass


## Override: called when cancel (Esc / B / ui_cancel) is pressed while accepting input.
func _on_cancel() -> void:
	if cancel_closes:
		close()


func open_modal() -> void:
	is_open = true
	visible = true
	_input_ready_msec = Time.get_ticks_msec() + int(input_lock_sec * 1000.0)
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	stage.scale = Vector2(1.035, 1.035)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(stage, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	EventBus.sfx_requested.emit("ui_open", Vector2.ZERO, 0.03)
	_focus_default.call_deferred()
	opened.emit()


func close(silent: bool = false) -> void:
	if not is_open:
		return
	is_open = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not silent:
		EventBus.sfx_requested.emit("ui_close", Vector2.ZERO, 0.03)
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish_close)


func close_immediate() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var was_open: bool = is_open
	is_open = false
	visible = false
	modulate.a = 1.0
	if was_open:
		closed.emit()


func _finish_close() -> void:
	visible = false
	modulate.a = 1.0
	closed.emit()


func accepts_input() -> bool:
	return is_open and Time.get_ticks_msec() >= _input_ready_msec


func _process(delta: float) -> void:
	if visible:
		_anim_t += delta
		queue_redraw()
		_tick(delta)


## Override for per-frame animation.
func _tick(_delta: float) -> void:
	pass


func _draw() -> void:
	_draw_backdrop()


## Override to restyle the full-screen scrim (e.g. a translucent veil over the live chamber).
func _draw_backdrop() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), backdrop_color)
	# Inked vignette edges so the world dims toward the frame like the reference plates.
	var edge: float = minf(size.x, size.y) * 0.22
	var ink: Color = UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.75)
	var clear: Color = UnderworldTheme.with_alpha(UnderworldTheme.INK, 0.0)
	UnderworldTheme.draw_quad_gradient(self, Rect2(0.0, 0.0, size.x, edge), ink, clear)
	UnderworldTheme.draw_quad_gradient(self, Rect2(0.0, size.y - edge, size.x, edge), clear, ink)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(0.0, 0.0, edge, size.y), ink, clear)
	UnderworldTheme.draw_quad_hgradient(self, Rect2(size.x - edge, 0.0, edge, size.y), clear, ink)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if accepts_input():
			_on_cancel()


## Helper: label factory with consistent typography.
func make_label(text: String, font: Font, size_px: int, color: Color, outline_px: int = 0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.label_settings = UnderworldTheme.make_label_settings(font, size_px, color, outline_px)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func place(c: Control, pos: Vector2, size_px: Vector2, parent: Control = null) -> Control:
	var host: Control = parent if parent != null else stage
	host.add_child(c)
	c.position = pos
	c.size = size_px
	return c
