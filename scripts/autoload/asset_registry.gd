extends Node

## Centralized asset registry and boot shader pre-warmer (prevents first-hit GPU stutters).

const SPRITE_MANIFEST_PATH := "res://assets/sprites/sheets/manifest.json"
## Every folder that ships .gdshader sources used at runtime.
const SHADER_DIRS: Array[String] = ["res://shaders", "res://scripts/world", "res://scripts/entities"]

var _texture_cache: Dictionary = {}
var _shader_cache: Dictionary = {}
var _prewarm_shaders: Dictionary = {}
var _sprite_manifest: Dictionary = {}
var _manifest_loaded: bool = false
var _prewarmed_shader_count: int = 0
var _sheet_cells: Dictionary = {}
var _actor_art_loaded: bool = false
var prewarm_completed: bool = false

## Master paintings every actor rig may request at spawn.
const ACTOR_ART_DIR := "res://assets/sprites"
const ACTOR_ART_PREFIXES: Array[String] = ["hero_", "boss_", "enemy_"]
const ACTOR_INK_SHADER := "res://scripts/entities/actor_ink.gdshader"


func _ready() -> void:
	_preload_shaders()


func _preload_shaders() -> void:
	for dir_path: String in SHADER_DIRS:
		_collect_shaders(dir_path)


func _collect_shaders(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		var full: String = dir_path.path_join(file_name)
		if dir.current_is_dir():
			if not file_name.begins_with("."):
				_collect_shaders(full)
		else:
			# Exported builds may list remapped sources; load through the original path.
			var source: String = file_name.trim_suffix(".remap")
			if source.ends_with(".gdshader") and not _prewarm_shaders.has(dir_path.path_join(source)):
				var path: String = dir_path.path_join(source)
				var sh: Shader = load(path) as Shader
				if sh != null:
					_prewarm_shaders[path] = sh
					if dir_path == "res://shaders":
						_shader_cache[source.get_basename()] = sh
		file_name = dir.get_next()
	dir.list_dir_end()


func get_shader(shader_name: String) -> Shader:
	if _shader_cache.has(shader_name):
		return _shader_cache[shader_name] as Shader
	var path: String = "res://shaders/%s.gdshader" % shader_name
	if ResourceLoader.exists(path):
		var sh: Shader = load(path) as Shader
		if sh != null:
			_shader_cache[shader_name] = sh
			return sh
	return null


func make_shader_material(shader_name: String) -> ShaderMaterial:
	var sh: Shader = get_shader(shader_name)
	if sh == null:
		return null
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	return mat


func get_texture(rel_path: String) -> Texture2D:
	if _texture_cache.has(rel_path):
		return _texture_cache[rel_path] as Texture2D
	var full_path: String = rel_path if rel_path.begins_with("res://") else "res://assets/" + rel_path
	if ResourceLoader.exists(full_path):
		var tex: Texture2D = load(full_path) as Texture2D
		if tex != null:
			_texture_cache[rel_path] = tex
			return tex
	return null


## Multi-frame strip manifest ({"version", "actors": {id: {cell_w, cell_h, clips}}}).
## Returns an empty Dictionary until the sheets exist on disk.
func load_sprite_manifest() -> Dictionary:
	if _manifest_loaded:
		return _sprite_manifest
	_manifest_loaded = true
	if not FileAccess.file_exists(SPRITE_MANIFEST_PATH):
		return _sprite_manifest
	var text: String = FileAccess.get_file_as_string(SPRITE_MANIFEST_PATH)
	if text.begins_with("﻿"):
		text = text.substr(1)
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("Sprite manifest is not valid JSON: %s" % json.get_error_message())
		return _sprite_manifest
	var parsed: Variant = json.data
	if parsed is Dictionary and (parsed as Dictionary).get("actors") is Dictionary:
		_sprite_manifest = parsed as Dictionary
	return _sprite_manifest


## Loads an imported horizontal strip ("assets/sprites/sheets/x.png" or res:// path).
func get_sheet_texture(rel_path: String) -> Texture2D:
	if rel_path.is_empty():
		return null
	var full_path: String = rel_path if rel_path.begins_with("res://") else "res://" + rel_path.trim_prefix("/")
	return get_texture(full_path)


## Shared AtlasTexture view of one cell of a horizontal strip. Rigs of the same
## archetype reuse the same cells, so spawning a foe allocates no textures.
func get_sheet_cell(rel_path: String, index: int, cell_w: int, cell_h: int) -> AtlasTexture:
	var cache_key: String = "%s#%d@%dx%d" % [rel_path, index, cell_w, cell_h]
	if _sheet_cells.has(cache_key):
		return _sheet_cells[cache_key] as AtlasTexture
	var strip: Texture2D = get_sheet_texture(rel_path)
	if strip == null:
		return null
	var cell := AtlasTexture.new()
	cell.atlas = strip
	cell.region = Rect2(index * cell_w, 0, cell_w, cell_h)
	cell.filter_clip = true
	_sheet_cells[cache_key] = cell
	return cell


## Synchronously loads every manifest strip and actor master painting once, so
## the first spawn of any foe or the boss never decodes PNGs mid-combat.
## Returns the strips (for the GPU warm-up draw).
func preload_actor_art() -> Array[Texture2D]:
	var strips: Array[Texture2D] = []
	var manifest: Dictionary = load_sprite_manifest()
	var actors: Dictionary = manifest.get("actors", {}) as Dictionary
	for actor_id: Variant in actors.keys():
		var entry: Dictionary = actors[actor_id] as Dictionary
		var cell_w: int = int(entry.get("cell_w", 256))
		var cell_h: int = int(entry.get("cell_h", cell_w))
		var clips: Dictionary = entry.get("clips", {}) as Dictionary
		for clip_name: Variant in clips.keys():
			var spec: Dictionary = clips[clip_name] as Dictionary
			var sheet_path: String = String(spec.get("sheet", ""))
			var strip: Texture2D = get_sheet_texture(sheet_path)
			if strip == null:
				continue
			strips.append(strip)
			if cell_w > 0 and cell_h > 0:
				var count: int = mini(int(spec.get("frames", 0)), int(float(strip.get_width()) / float(cell_w)))
				for i: int in count:
					get_sheet_cell(sheet_path, i, cell_w, cell_h)
	if not _actor_art_loaded:
		_actor_art_loaded = true
		var dir: DirAccess = DirAccess.open(ACTOR_ART_DIR)
		if dir != null:
			dir.list_dir_begin()
			var file_name: String = dir.get_next()
			while not file_name.is_empty():
				# Exported builds list "x.png.import"; load through the source name.
				var source: String = file_name.trim_suffix(".import").trim_suffix(".remap")
				if not dir.current_is_dir() and source.ends_with(".png"):
					for prefix: String in ACTOR_ART_PREFIXES:
						if source.begins_with(prefix):
							get_texture("sprites/" + source)
							break
				file_name = dir.get_next()
			dir.list_dir_end()
	return strips


func get_prewarmed_shader_count() -> int:
	return _prewarmed_shader_count


## Draws every runtime shader once (quad and polygon batches) on a canvas layer
## behind the world, so pipelines compile during boot instead of on first hit.
func prewarm_on_node(host: Node) -> void:
	if prewarm_completed or host == null:
		return
	_preload_shaders()
	var strips: Array[Texture2D] = preload_actor_art()
	var layer := CanvasLayer.new()
	layer.name = "ShaderPrewarmLayer"
	layer.layer = -128
	host.add_child(layer)
	var holder: Node2D = Node2D.new()
	holder.name = "ShaderPrewarmHolder"
	holder.position = Vector2(4.0, 4.0)
	holder.scale = Vector2(0.25, 0.25)
	holder.modulate = Color(1.0, 1.0, 1.0, 0.01)
	layer.add_child(holder)
	var px_img: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	px_img.fill(Color.WHITE)
	var px_tex: ImageTexture = ImageTexture.create_from_image(px_img)
	var idx: int = 0
	for path: Variant in _prewarm_shaders.keys():
		var mat := ShaderMaterial.new()
		mat.shader = _prewarm_shaders[path] as Shader
		var sp: Sprite2D = Sprite2D.new()
		sp.texture = px_tex
		sp.material = mat
		sp.position = Vector2(float(idx) * 10.0, 0.0)
		holder.add_child(sp)
		var poly := Polygon2D.new()
		poly.texture = px_tex
		poly.polygon = PackedVector2Array([Vector2(0, 0), Vector2(8, 0), Vector2(8, 8), Vector2(0, 8)])
		poly.uv = poly.polygon
		poly.material = mat
		poly.position = Vector2(float(idx) * 10.0, 12.0)
		holder.add_child(poly)
		idx += 1
	_prewarmed_shader_count = idx
	# Upload every strip through the actor ink pipeline once (tiny, near-invisible).
	var ink_shader: Shader = _prewarm_shaders.get(ACTOR_INK_SHADER, null) as Shader
	if ink_shader != null:
		var ink_mat := ShaderMaterial.new()
		ink_mat.shader = ink_shader
		var sheet_idx: int = 0
		for strip: Texture2D in strips:
			var warm: Sprite2D = Sprite2D.new()
			warm.texture = strip
			warm.material = ink_mat
			warm.scale = Vector2(0.01, 0.01)
			warm.position = Vector2(float(sheet_idx) * 4.0, 28.0)
			holder.add_child(warm)
			sheet_idx += 1
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	if is_instance_valid(layer):
		layer.queue_free()
	prewarm_completed = true
