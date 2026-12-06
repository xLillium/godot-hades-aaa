class_name FxMaterials
extends RefCounted

## Shared VFX texture generators, material factories and one-call helpers for the STYXBORN
## custom CanvasItem shaders (hit flash, death banish, enemy telegraphs, silhouettes).

static var _white_tex: ImageTexture = null
static var _dot_tex: ImageTexture = null
static var _streak_tex: ImageTexture = null
static var _shard_tex: ImageTexture = null
static var _ghost_tex: ImageTexture = null
static var _explosion_tex: Texture2D = null
static var _slash_tex: Texture2D = null
static var _radiance_tex: Texture2D = null
static var _slash_points: PackedVector2Array = PackedVector2Array()
static var _additive: CanvasItemMaterial = null
static var _spark_ramp: Gradient = null
static var _spark_curve: Curve = null
static var _bolt_curve: Curve = null
static var _impact_star_tex: ImageTexture = null
static var _smoke_tex: ImageTexture = null
static var _pool_tex: ImageTexture = null
static var _smoke_ramp: Gradient = null
static var _smoke_curve: Curve = null
static var _banish_pool: Array[ShaderMaterial] = []
static var _banish_cursor: int = 0
const BANISH_POOL_SIZE: int = 16


## Builds every shared texture / curve / gradient and the pooled banish materials up front, so gameplay
## never allocates them. VfxManager calls this once from _ready().
static func prewarm() -> void:
	white_texture()
	soft_dot_texture()
	streak_texture()
	shard_texture()
	ghost_texture()
	explosion_texture()
	slash_texture()
	radiance_texture()
	slash_arc_points()
	additive_material()
	spark_ramp()
	spark_curve()
	bolt_width_curve()
	impact_star_texture()
	smoke_puff_texture()
	light_pool_texture()
	smoke_ramp()
	smoke_curve()
	if _banish_pool.is_empty():
		for i: int in range(BANISH_POOL_SIZE):
			var m: ShaderMaterial = AssetRegistry.make_shader_material("banish_dissolve")
			if m != null:
				_banish_pool.append(m)


static func white_texture() -> ImageTexture:
	if _white_tex == null:
		var img: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


## Soft radial dot used by embers, ash and mist.
static func soft_dot_texture() -> ImageTexture:
	if _dot_tex == null:
		var size: int = 48
		var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c: float = float(size) * 0.5
		for y: int in range(size):
			for x: int in range(size):
				var d: float = Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c).length() / c
				var a: float = clampf(1.0 - d, 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_dot_tex = ImageTexture.create_from_image(img)
	return _dot_tex


## Thin tapered streak used by sparks; its Y axis is the length (aligned to velocity by the emitter).
static func streak_texture() -> ImageTexture:
	if _streak_tex == null:
		var w: int = 6
		var h: int = 28
		var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y: int in range(h):
			for x: int in range(w):
				var fy: float = float(y) / float(h - 1)
				var fx: float = absf((float(x) + 0.5) / float(w) - 0.5) * 2.0
				var taper: float = clampf(1.0 - fy, 0.0, 1.0)
				var a: float = clampf(1.0 - fx / maxf(0.12 + taper * 0.88, 0.01), 0.0, 1.0)
				a *= clampf((1.0 - fy) * 3.0 + 0.2, 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_streak_tex = ImageTexture.create_from_image(img)
	return _streak_tex


## Sleek painted impact shard for normal blending: +Y is the direction of travel (the emitter aligns it to
## velocity), so a thin tail trails a pointed head. Ivory spine, amber flank, inked rim.
static func shard_texture() -> ImageTexture:
	if _shard_tex == null:
		var w: int = 10
		var h: int = 56
		var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y: int in range(h):
			var fy: float = (float(y) + 0.5) / float(h)
			var half: float = minf(lerpf(0.12, 1.0, fy / 0.78), (1.0 - fy) / 0.22)
			var body: float = clampf(fy * 1.8 + 0.1, 0.0, 1.0)
			for x: int in range(w):
				var fx: float = absf((float(x) + 0.5) / float(w) - 0.5) * 2.0
				var across: float = fx / maxf(half, 0.01)
				var col: Color = Color(1.0, 0.98, 0.9).lerp(Color(1.0, 0.7, 0.22), smoothstep(0.2, 0.55, across))
				col = col.lerp(Color(0.36, 0.1, 0.05), smoothstep(0.62, 0.88, across))
				col.a = clampf((half - fx) / 0.22, 0.0, 1.0) * body
				img.set_pixel(x, y, col)
		_shard_tex = ImageTexture.create_from_image(img)
	return _shard_tex


## Flat capsule silhouette used as the dash-ghost afterimage (tinted by the hit_flash shader).
static func ghost_texture() -> ImageTexture:
	if _ghost_tex == null:
		var w: int = 64
		var h: int = 112
		var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		for y: int in range(h):
			for x: int in range(w):
				var px: float = float(x) + 0.5 - 32.0
				var py: float = float(y) + 0.5
				var body: float = (px * px) / (20.0 * 20.0) + ((py - 66.0) * (py - 66.0)) / (40.0 * 40.0)
				var head: float = (px * px) / (13.0 * 13.0) + ((py - 22.0) * (py - 22.0)) / (15.0 * 15.0)
				if body < 1.0 or head < 1.0:
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
		_ghost_tex = ImageTexture.create_from_image(img)
	return _ghost_tex


## Hand-painted Hades-style explosion (white-hot core -> gold billows -> scarlet spikes -> ink smoke).
## Loaded once in prewarm(); falls back to the soft dot if the asset is missing.
static func explosion_texture() -> Texture2D:
	if _explosion_tex == null:
		_explosion_tex = AssetRegistry.get_texture("sprites/vfx_explosion_painterly.png")
		if _explosion_tex == null:
			_explosion_tex = soft_dot_texture()
	return _explosion_tex


## Broad calligraphic crescent smear (white-hot leading tip dead centre at +X, molten gold-amber body,
## crimson tail wisps, fully transparent open interior so the hero and the struck enemy stay visible).
## Loaded once in prewarm(). Falls back to a direct image load (before the editor has imported it), then
## to the older painterly smear, then to the soft dot.
static func slash_texture() -> Texture2D:
	if _slash_tex == null:
		_slash_tex = AssetRegistry.get_texture("sprites/vfx_slash_sleek.png")
		if _slash_tex == null:
			var img: Image = Image.load_from_file("res://assets/sprites/vfx_slash_sleek.png")
			if img != null and not img.is_empty():
				_slash_tex = ImageTexture.create_from_image(img)
		if _slash_tex == null:
			_slash_tex = AssetRegistry.get_texture("sprites/vfx_slash_painterly.png")
		if _slash_tex == null:
			_slash_tex = soft_dot_texture()
	return _slash_tex


## Blazing golden-white sunburst (Elysium / radiance blast), deliberately distinct from the fiery
## explosion sprite. Loaded once in prewarm(); falls back to the soft dot if missing.
static func radiance_texture() -> Texture2D:
	if _radiance_tex == null:
		_radiance_tex = AssetRegistry.get_texture("sprites/vfx_radiance_burst.png")
		if _radiance_tex == null:
			_radiance_tex = soft_dot_texture()
	return _radiance_tex


## Eight spark origins along the blazing outer rim of the crescent for a 270 px smear facing +X
## (rim radius ~0.42 * size around the sprite centre). Rotate / scale the emitter node to fit any slash;
## built once so slashes never allocate.
static func slash_arc_points() -> PackedVector2Array:
	if _slash_points.is_empty():
		var radius: float = 113.0
		for i: int in range(8):
			var a: float = deg_to_rad(-60.0 + 120.0 * float(i) / 7.0)
			_slash_points.append(Vector2(cos(a), sin(a)) * radius)
	return _slash_points


## Painted impact star for normal blending: a long needle along +X (the blow), a shorter cross needle and a
## small ivory heart cooling through gold to burnt-orange points, so it reads on bright floors without bloom.
static func impact_star_texture() -> ImageTexture:
	if _impact_star_tex == null:
		var size: int = 64
		var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c: float = float(size) * 0.5
		for y: int in range(size):
			for x: int in range(size):
				var p: Vector2 = Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c) / c
				var diag: Vector2 = p.rotated(PI * 0.25)
				var a: float = clampf(1.0 - p.length() / 0.34, 0.0, 1.0) * 1.6
				a = maxf(a, _needle(p.x, p.y, 1.0, 0.13))
				a = maxf(a, _needle(p.y, p.x, 0.68, 0.1))
				a = maxf(a, _needle(diag.x, diag.y, 0.52, 0.07))
				a = maxf(a, _needle(diag.y, diag.x, 0.52, 0.07))
				var col: Color = Color(1.0, 0.98, 0.9).lerp(Color(1.0, 0.76, 0.26), smoothstep(0.12, 0.38, p.length()))
				col = col.lerp(Color(0.9, 0.34, 0.08), smoothstep(0.4, 0.85, p.length()))
				col.a = clampf(a * 1.8, 0.0, 1.0)
				img.set_pixel(x, y, col)
		_impact_star_tex = ImageTexture.create_from_image(img)
	return _impact_star_tex


## Coverage of one tapered star point reaching `length` along its axis with half-width `width` at the root.
static func _needle(along: float, across: float, length: float, width: float) -> float:
	var taper: float = clampf(1.0 - absf(along) / length, 0.0, 1.0)
	if taper <= 0.0:
		return 0.0
	return clampf(1.0 - absf(across) / (width * taper), 0.0, 1.0)


## Lumpy ink-smoke puff (five fused lobes, firm edge, darker inked rim); tinted by the emitter.
static func smoke_puff_texture() -> ImageTexture:
	if _smoke_tex == null:
		var size: int = 64
		var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
		var lobes: PackedVector3Array = PackedVector3Array([
			Vector3(32.0, 34.0, 19.0), Vector3(20.0, 28.0, 13.0), Vector3(43.0, 27.0, 14.0),
			Vector3(42.0, 43.0, 12.0), Vector3(22.0, 43.0, 11.0),
		])
		for y: int in range(size):
			for x: int in range(size):
				var at: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
				var sd: float = 64.0
				for lobe: Vector3 in lobes:
					sd = minf(sd, at.distance_to(Vector2(lobe.x, lobe.y)) - lobe.z)
				var shade: float = lerpf(1.0, 0.22, smoothstep(-7.0, -3.5, sd))
				img.set_pixel(x, y, Color(shade, shade, shade, clampf(0.5 - sd / 3.0, 0.0, 1.0)))
		_smoke_tex = ImageTexture.create_from_image(img)
	return _smoke_tex


## Broad floor bounce-light falloff: holds its warmth further out than the soft dot, zero at the rim.
static func light_pool_texture() -> ImageTexture:
	if _pool_tex == null:
		var size: int = 96
		var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c: float = float(size) * 0.5
		for y: int in range(size):
			for x: int in range(size):
				var d: float = Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c).length() / c
				var a: float = pow(clampf(1.0 - d * d, 0.0, 1.0), 1.5)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		_pool_tex = ImageTexture.create_from_image(img)
	return _pool_tex


static func smoke_ramp() -> Gradient:
	if _smoke_ramp == null:
		_smoke_ramp = Gradient.new()
		_smoke_ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		_smoke_ramp.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.75), Color(1.0, 1.0, 1.0, 0.0)])
	return _smoke_ramp


static func smoke_curve() -> Curve:
	if _smoke_curve == null:
		_smoke_curve = Curve.new()
		_smoke_curve.max_value = 1.5
		_smoke_curve.add_point(Vector2(0.0, 0.55))
		_smoke_curve.add_point(Vector2(1.0, 1.35))
	return _smoke_curve


static func additive_material() -> CanvasItemMaterial:
	if _additive == null:
		_additive = CanvasItemMaterial.new()
		_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive


static func spark_ramp() -> Gradient:
	if _spark_ramp == null:
		_spark_ramp = Gradient.new()
		_spark_ramp.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		_spark_ramp.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.85), Color(1.0, 1.0, 1.0, 0.0)])
	return _spark_ramp


static func spark_curve() -> Curve:
	if _spark_curve == null:
		_spark_curve = Curve.new()
		_spark_curve.add_point(Vector2(0.0, 1.0))
		_spark_curve.add_point(Vector2(1.0, 0.15))
	return _spark_curve


## Calligraphic lightning taper: slim at the source, full a third of the way, then down to a needle tip
## (values are multiples of the ribbon's base width).
static func bolt_width_curve() -> Curve:
	if _bolt_curve == null:
		_bolt_curve = Curve.new()
		_bolt_curve.add_point(Vector2(0.0, 0.4))
		_bolt_curve.add_point(Vector2(0.3, 1.0))
		_bolt_curve.add_point(Vector2(0.72, 0.6))
		_bolt_curve.add_point(Vector2(1.0, 0.0))
	return _bolt_curve


static func make_hit_flash_material() -> ShaderMaterial:
	return AssetRegistry.make_shader_material("hit_flash")


## White-flash any CanvasItem (Sprite2D, AnimatedSprite2D, ...) for `duration` seconds.
## Creates a per-sprite hit_flash material on demand and leaves it installed.
static func flash(item: CanvasItem, duration: float = 0.09, color: Color = Color.WHITE, hdr: float = 1.35) -> void:
	if item == null or not is_instance_valid(item):
		return
	var mat: ShaderMaterial = item.material as ShaderMaterial
	if mat == null or mat.shader == null or mat.shader.resource_path != "res://shaders/hit_flash.gdshader":
		mat = make_hit_flash_material()
		if mat == null:
			return
		item.material = mat
	mat.set_shader_parameter("flash_color", color)
	mat.set_shader_parameter("hdr_boost", hdr)
	mat.set_shader_parameter("flash_amount", 1.0)
	var tw: Tween = item.create_tween()
	tw.tween_property(mat, "shader_parameter/flash_amount", 0.0, maxf(duration, 0.02)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Death banish: burns the sprite away from the feet up. Frees `item` when finished if requested.
static func banish(item: CanvasItem, duration: float = 0.55, edge: Color = Color(0.35, 1.0, 0.7), free_when_done: bool = true) -> void:
	if item == null or not is_instance_valid(item):
		return
	if _banish_pool.is_empty():
		prewarm()
	var mat: ShaderMaterial = null
	if not _banish_pool.is_empty():
		mat = _banish_pool[_banish_cursor % _banish_pool.size()]
		_banish_cursor += 1
	else:
		mat = AssetRegistry.make_shader_material("banish_dissolve")
	if mat == null:
		return
	mat.set_shader_parameter("edge_color", edge)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("seed", float(item.get_instance_id() % 61))
	item.material = mat
	var tw: Tween = item.create_tween()
	tw.tween_property(mat, "shader_parameter/progress", 1.0, maxf(duration, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if free_when_done:
		tw.tween_callback(item.queue_free)


## Convenience: build a ready-to-add enemy telegraph quad (shape 0 circle, 1 cone, 2 lane).
## Drive it by tweening shader parameter "progress" 0 -> 1 over the wind-up.
static func make_telegraph(shape: int, size_px: Vector2, color: Color = Color(1.0, 0.16, 0.06)) -> Sprite2D:
	var sp: Sprite2D = Sprite2D.new()
	sp.texture = white_texture()
	sp.scale = Vector2(size_px.x / 8.0, size_px.y / 8.0)
	var mat: ShaderMaterial = AssetRegistry.make_shader_material("telegraph_ring")
	if mat != null:
		mat.set_shader_parameter("shape", shape)
		mat.set_shader_parameter("color", color)
		mat.set_shader_parameter("progress", 0.0)
		sp.material = mat
	return sp
