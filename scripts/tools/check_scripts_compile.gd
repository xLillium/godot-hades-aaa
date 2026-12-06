extends SceneTree

## Loads every .gd script in the project with autoloads & class_name registered and fails non-zero on any compile error.

func _initialize() -> void:
	var files: Array[String] = []
	_collect_gd("res://", files)
	files.sort()
	var broken: int = 0
	for path: String in files:
		if path == "res://scripts/tools/check_scripts_compile.gd":
			continue
		var res: Resource = load(path)
		if res == null:
			push_error("BROKEN_SCRIPT: %s" % path)
			broken += 1
	print("COMPILE_CHECK_SCANNED: %d scripts, %d broken" % [files.size(), broken])
	quit(1 if broken > 0 else 0)


func _collect_gd(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name.begins_with(".") or name == "build" or name == "cook" or name == "references":
			name = dir.get_next()
			continue
		var full: String = dir_path.path_join(name)
		if dir.current_is_dir():
			_collect_gd(full, out)
		elif name.ends_with(".gd"):
			out.append(full)
		name = dir.get_next()
	dir.list_dir_end()
