extends Node

## Centralized asset registry and boot shader pre-warmer (prevents first-hit GPU stutters).

var _texture_cache: Dictionary = {}
var _shader_cache: Dictionary = {}
var prewarm_completed: bool = false


func _ready() -> void:
	_preload_shaders()


func _preload_shaders() -> void:
	var dir: DirAccess = DirAccess.open("res://shaders")
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".gdshader"):
			var key: String = file_name.get_basename()
			var sh: Shader = load("res://shaders/" + file_name) as Shader
			if sh != null:
				_shader_cache[key] = sh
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


func prewarm_on_node(host: Node2D) -> void:
	if prewarm_completed or host == null:
		return
	_preload_shaders()
	var holder: Node2D = Node2D.new()
	holder.name = "ShaderPrewarmHolder"
	holder.position = Vector2(-9000.0, -9000.0)
	holder.modulate = Color(1.0, 1.0, 1.0, 0.01)
	host.add_child(holder)
	var px_img: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	px_img.fill(Color.WHITE)
	var px_tex: ImageTexture = ImageTexture.create_from_image(px_img)
	var idx: int = 0
	for shader_name: Variant in _shader_cache.keys():
		var sp: Sprite2D = Sprite2D.new()
		sp.texture = px_tex
		sp.material = make_shader_material(String(shader_name))
		sp.position = Vector2(float(idx) * 10.0, 0.0)
		holder.add_child(sp)
		idx += 1
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	if is_instance_valid(holder):
		holder.queue_free()
	prewarm_completed = true
