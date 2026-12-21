extends SceneTree

# Compila ogni .gdshader del progetto in headless (pattern godot-shaders):
# load() è lazy, get_shader_uniform_list() forza la compilazione e fa
# stampare eventuali SHADER ERROR nel log. Uso:
#   godot --headless --path . --script res://tests/compile_shaders.gd

func _initialize() -> void:
	var paths := _find("res://", "gdshader")
	for path in paths:
		print("compiling ", path)
		var shader := load(path) as Shader
		if shader == null:
			push_error("cannot load shader: " + path)
			continue
		shader.get_shader_uniform_list()
	print("Compiled %d shaders" % paths.size())
	quit(0)


func _find(dir: String, ext: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == ext:
			found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			found.append_array(_find(dir.path_join(sub), ext))
	return found
