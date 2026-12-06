extends Control

## Screen-edge Low-HP "crimson ink" vignette. Uses shaders/low_hp_vignette.gdshader when
## present (via AssetRegistry), else an inked, pulsing radial fallback drawn in `_draw()`.

const SHADER_THRESHOLD: float = 0.4

## danger_ratio in [0,1]: how loudly the crimson ink vignette shouts. HP <= 30% drives it into
## the 0.75..1.0 band (pulsing), 30–45% ramps it in softly, above that it is off.
var danger_ratio: float = 0.0
var intensity: float = 0.0
var hit_flash: float = 0.0
var _target: float = 0.0
var _t: float = 0.0
var _shader_rect: ColorRect = null
var _mat: ShaderMaterial = null
var _grad_tex: GradientTexture2D = null
var _drawn: bool = false
# Reused per-frame mesh buffers (edge teeth + corner claws batched into one triangle array).
var _pts: PackedVector2Array = PackedVector2Array()
var _cols: PackedColorArray = PackedColorArray()
var _idx: PackedInt32Array = PackedInt32Array()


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
	## ratio = current/max HP.
	_target = danger_for_ratio(ratio)


static func danger_for_ratio(ratio: float) -> float:
	if ratio <= 0.0:
		return 1.0
	if ratio <= 0.30:
		return lerpf(0.75, 1.0, clampf((0.30 - ratio) / 0.30, 0.0, 1.0))
	if ratio < 0.45:
		return 0.75 * clampf((0.45 - ratio) / 0.15, 0.0, 1.0)
	return 0.0


func flash_hit(amount: float) -> void:
	hit_flash = clampf(maxf(hit_flash, amount), 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	intensity = move_toward(intensity, _target, delta * 2.4)
	hit_flash = move_toward(hit_flash, 0.0, delta * 3.0)
	danger_ratio = _shown()
	if _shader_rect != null:
		_shader_rect.visible = danger_ratio > 0.01
		if _shader_rect.visible:
			# The shader's severity is 1 - hp_ratio / threshold, so feed it a virtual hp_ratio
			# whose severity equals our intensity (it has no `intensity` uniform; it adds its own
			# heartbeat on top).
			_mat.set_shader_parameter("threshold", SHADER_THRESHOLD)
			_mat.set_shader_parameter("hp_ratio", (1.0 - clampf(intensity, 0.0, 1.0)) * SHADER_THRESHOLD)
			_mat.set_shader_parameter("damage_pulse", hit_flash)
			_mat.set_shader_parameter("max_alpha", lerpf(0.72, 0.86, intensity))
	if danger_ratio > 0.01 or _drawn:
		_drawn = danger_ratio > 0.01
		queue_redraw()


func _shown() -> float:
	# Strong heartbeat pulse that stays inside 0.75..1.0 when intensity is maxed in the danger band.
	var pulse: float = 0.86 + 0.14 * sin(_t * (3.0 + 3.0 * intensity))
	return clampf(intensity * pulse + hit_flash * 0.6, 0.0, 1.0)


func _draw() -> void:
	var shown: float = danger_ratio
	if shown <= 0.01:
		return
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	if _grad_tex != null:
		draw_texture_rect(_grad_tex, r.grow(size.x * 0.06), false, Color(1.0, 1.0, 1.0, shown))
	# Jagged scarlet ink teeth along every screen edge (ref plates 01/08) and inked crimson
	# brush-strokes clawing in from the corners — all emitted as ONE triangle array (1 draw call
	# instead of 8 concave edge polygons + 12 claw polygons).
	_pts.clear()
	_cols.clear()
	_idx.clear()
	_append_jagged_edges(shown)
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
			# Convex tapered stroke: fan-triangulate from its first base corner.
			var v0: int = _pts.size()
			_pts.append_array(PackedVector2Array([c + p_perp * w, c + dir * reach * 0.6 + p_perp * w * 0.4, c + dir * reach, c + dir * reach * 0.6 - p_perp * w * 0.3, c - p_perp * w]))
			for _n: int in range(5):
				_cols.append(ink)
			_idx.append_array(PackedInt32Array([v0, v0 + 1, v0 + 2, v0, v0 + 2, v0 + 3, v0, v0 + 3, v0 + 4]))
	if not _idx.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _idx, _pts, _cols)
	# Bottom-left blood pool behind the HP cluster (as in reference plate 01), band-free.
	UnderworldTheme.draw_radial_glow(self, Vector2(220.0, size.y - 40.0), 280.0, Color(0.75, 0.02, 0.04, 0.55 * shown), 8)


func _append_jagged_edges(shown: float) -> void:
	## Each edge band is a strip between the screen edge and its tooth line, so it triangulates
	## exactly as quads (edge_k, edge_k+1, tooth_k+1, tooth_k): outer ink band, then deep core.
	var ink: Color = Color(0.62, 0.02, 0.05, 0.55 * shown)
	var deep: Color = Color(0.22, 0.0, 0.02, 0.7 * shown)
	var edges: Array[Array] = [
		[Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, 1.0)],
		[Vector2(0.0, size.y), Vector2(size.x, size.y), Vector2(0.0, -1.0)],
		[Vector2.ZERO, Vector2(0.0, size.y), Vector2(1.0, 0.0)],
		[Vector2(size.x, 0.0), Vector2(size.x, size.y), Vector2(-1.0, 0.0)]
	]
	for layer: int in range(2):
		var col: Color = ink if layer == 0 else deep
		var depth: float = 1.0 if layer == 0 else 0.45
		for ei: int in range(edges.size()):
			var a: Vector2 = edges[ei][0] as Vector2
			var b: Vector2 = edges[ei][1] as Vector2
			var inward: Vector2 = edges[ei][2] as Vector2
			var length: float = a.distance_to(b)
			var teeth: int = maxi(8, int(length / 70.0))
			var v0: int = _pts.size()
			for k: int in range(teeth + 1):
				var t: float = float(k) / float(teeth)
				var p: Vector2 = a.lerp(b, t)
				# Deterministic jitter per tooth, gently breathing.
				var h: float = fposmod(sin(float(k * 37 + ei * 101) * 12.9898) * 43758.5453, 1.0)
				var mid: float = 1.0 - absf(t - 0.5) * 1.2
				var reach: float = (26.0 + 58.0 * h) * (0.55 + 0.45 * shown) * (0.6 + 0.4 * mid) + sin(_t * 2.6 + float(k)) * 4.0
				_pts.append(p)
				_pts.append(p + inward * reach * depth)
				_cols.append(col)
				_cols.append(col)
			for k2: int in range(teeth):
				var e0: int = v0 + k2 * 2
				_idx.append_array(PackedInt32Array([e0, e0 + 2, e0 + 3, e0, e0 + 3, e0 + 1]))
