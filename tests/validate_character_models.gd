extends SceneTree

# Validazione dei modelli 3D dei personaggi importati.
# Uso (dopo `godot --headless --path . --import`):
#   godot --headless --path . --script res://tests/validate_character_models.gd
#   godot --headless --path . --script res://tests/validate_character_models.gd -- <dir>
# Scansiona <dir> (default res://assets/models/characters/psx) per file .glb/.gltf
# importati come PackedScene, li istanzia e verifica: caricamento, presenza di mesh,
# dimensione plausibile (altezza 0.5..4 m), scheletro/animazioni se presenti.
# Esce con codice 1 se un modello non si carica o non ha mesh.

const DEFAULT_DIR := "res://assets/models/characters/psx"

var _failed := 0
var _checked := 0


func _initialize() -> void:
	var dir := DEFAULT_DIR
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] != "":
		dir = args[0]
	_scan(dir)
	print("Results: %d failed (%d models checked)" % [_failed, _checked])
	quit(1 if _failed > 0 else 0)


func _scan(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		print("SKIP: cartella non trovata: " + dir_path)
		return
	for file_name in dir.get_files():
		var clean := file_name.trim_suffix(".import").trim_suffix(".remap")
		if clean.get_extension().to_lower() in ["glb", "gltf"]:
			_check_model(dir_path.path_join(clean))
	for sub in dir.get_directories():
		_scan(dir_path.path_join(sub))


func _check_model(path: String) -> void:
	if not ResourceLoader.exists(path):
		_failed += 1
		push_error("FAIL (non importato): " + path)
		return
	var packed := load(path) as PackedScene
	if packed == null:
		_failed += 1
		push_error("FAIL (non è una PackedScene): " + path)
		return
	var root := packed.instantiate()
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	var anims := root.find_children("*", "AnimationPlayer", true, false)
	var aabb := AABB()
	var has_aabb := false
	var surfaces := 0
	var textured := 0
	var vertex_colored := 0
	for m: Node in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var box := mi.global_transform * mi.get_aabb()
		if not has_aabb:
			aabb = box
			has_aabb = true
		else:
			aabb = aabb.merge(box)
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				if bm.albedo_texture != null:
					textured += 1
				if bm.vertex_color_use_as_albedo:
					vertex_colored += 1
	var anim_count := 0
	for a: Node in anims:
		anim_count += (a as AnimationPlayer).get_animation_list().size()
	_checked += 1
	if meshes.is_empty():
		_failed += 1
		push_error("FAIL (nessuna mesh): " + path)
	elif has_aabb and (aabb.size.y < 0.5 or aabb.size.y > 4.0):
		# Non è un fallimento: alcuni asset escono in scala diversa e vanno scalati sull'aggancio.
		print("WARN scala inattesa %.2f m: %s" % [aabb.size.y, path])
	print("OK %s | meshes=%d skeleton=%d anims=%d tex=%d/%d vcol=%d size=%s" % [
		path, meshes.size(), skeletons.size(), anim_count, textured, surfaces, vertex_colored,
		("%.2f x %.2f x %.2f" % [aabb.size.x, aabb.size.y, aabb.size.z]) if has_aabb else "n/d"])
	root.free()
