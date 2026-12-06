extends Control

## Screen-edge Low-HP "crimson ink" vignette. Uses shaders/low_hp_vignette.gdshader when
## present (via AssetRegistry), else an inked, pulsing radial fallback drawn in `_draw()`.

var intensity: float = 0.0
var hit_flash: float = 0.0
var _target: float = 0.0
var _t: float = 0.0
var _shader_rect: ColorRect = null
var _mat: ShaderMaterial = null
var _grad_tex: GradientTexture2D = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = AssetRegistry.make_shader_material("low_hp_vignette")
	if _mat != null:
		_shader_rect = ColorRect.new()
		_shader_rect.name = "ShaderVignette"
		_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shader_rect.color = Color(1.0, 1.0, 1.0, 1.0)
		_shader_rect.material = _mat
		add_child(_shader_rect)
		_shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_shader_rect.visible = false
	else:
		var g: Gradient = Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 0.82, 1.0])
		g.colors = PackedColorArray([
			Color(0.5, 0.0, 0.02, 0.0), Color(0.55, 0.0, 0.03, 0.0),
			Color(0.62, 0.02, 0.04, 0.55), Color(0.25, 0.0, 0.02, 0.92)
		])
		_grad_tex = GradientTexture2D.new()
		_grad_tex.gradient = g
		_grad_tex.fill = GradientTexture2D.FILL_RADIAL
		_grad_tex.fill_from = Vector2(0.5, 0.5)
		_grad_tex.fill_to = Vector2(1.0, 0.5)
		_grad_tex.width = 256
		_grad_tex.height = 256


func set_low_hp(ratio: float) -> void:
	## ratio = current/max HP. Vignette ramps in below 35%.
	_target = clampf((0.35 - ratio) / 0.3, 0.0, 1.0) if ratio > 0.0 else 1.0


func flash_hit(amount: float) -> void:
	hit_flash = clampf(maxf(hit_flash, amount), 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	intensity = move_toward(intensity, _target, delta * 1.8)
	hit_flash = move_toward(hit_flash, 0.0, delta * 3.0)
	var pulse: float = 0.82 + 0.18 * sin(_t * (3.0 + 3.0 * intensity))
	var shown: float = clampf(intensity * pulse + hit_flash * 0.6, 0.0, 1.0)
	if _shader_rect != null:
		_shader_rect.visible = shown > 0.01
		if _shader_rect.visible:
			_mat.set_shader_parameter("intensity", shown)
	else:
		queue_redraw()


func _draw() -> void:
	if _grad_tex == null:
		return
	var pulse: float = 0.82 + 0.18 * sin(_t * (3.0 + 3.0 * intensity))
	var shown: float = clampf(intensity * pulse + hit_flash * 0.6, 0.0, 1.0)
	if shown <= 0.01:
		return
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	draw_texture_rect(_grad_tex, r.grow(size.x * 0.06), false, Color(1.0, 1.0, 1.0, shown))
	# Inked crimson brush-strokes clawing in from the corners.
	var ink: Color = Color(0.32, 0.0, 0.03, 0.85 * shown)
	var corners: Array[Vector2] = [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, size.y), Vector2(0.0, size.y)]
	for i: int in range(4):
		var c: Vector2 = corners[i]
		var inward: Vector2 = (size * 0.5 - c).normalized()
		var perp: Vector2 = Vector2(-inward.y, inward.x)
		for k: int in range(3):
			var spread: float = (float(k) - 1.0) * 0.55
			var dir: Vector2 = (inward + perp * spread).normalized()
			var reach: float = (150.0 + 60.0 * float((k + i) % 2)) * (0.6 + 0.4 * shown) + sin(_t * 2.0 + float(k + i)) * 10.0
			var w: float = 26.0 - float(k) * 5.0
			var p_perp: Vector2 = Vector2(-dir.y, dir.x)
			var pts: PackedVector2Array = PackedVector2Array([c + p_perp * w, c + dir * reach * 0.6 + p_perp * w * 0.4, c + dir * reach, c + dir * reach * 0.6 - p_perp * w * 0.3, c - p_perp * w])
			draw_colored_polygon(pts, ink)
	# Bottom-left blood pool behind the HP cluster (as in reference plate 01).
	var pool_c: Vector2 = Vector2(220.0, size.y - 40.0)
	for j: int in range(6):
		var rr: float = 260.0 - float(j) * 34.0
		draw_circle(pool_c, rr, Color(0.75, 0.02, 0.04, 0.07 * shown))
