extends SceneTree

# Audit read-only di asset di terze parti (pack in assets/third_party/):
# per ogni scena/GLB passato come argomento stampa conteggio mesh, AABB
# complessiva (verifica scala in metri), nomi ossa Skeleton3D e animazioni.
# Uso:
#   godot --headless --path . --script res://tests/audit_third_party.gd -- res://.../x.glb [...]

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("audit: pass at least one res:// path after --")
		quit(1)
		return
	for path in args:
		await _audit_path(path)
	print("AUDIT DONE failed=", _failed)
	quit(1 if _failed > 0 else 0)


func _audit_path(path: String) -> void:
	print("\nAUDIT ", path)
	var res: Resource = load(path)
	if res == null:
		push_error("load failed: " + path)
		_failed += 1
		return
	if not (res is PackedScene):
		print("  resource type=", res.get_class(), " (not a PackedScene, skipped)")
		return
	var inst: Node = (res as PackedScene).instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	var meshes := inst.find_children("*", "MeshInstance3D", true, false)
	var merged := AABB()
	var have := false
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		if have:
			merged = merged.merge(box)
		else:
			merged = box
			have = true
	print("  meshes=", meshes.size(), " overall_size=", (merged.size if have else Vector3.ZERO))
	var shown := 0
	for n in meshes:
		var mi2 := n as MeshInstance3D
		if mi2 != null and mi2.mesh != null and shown < 6:
			print("    mesh ", mi2.name, " local_size=", mi2.mesh.get_aabb().size)
			shown += 1
	for sk in inst.find_children("*", "Skeleton3D", true, false):
		var skel := sk as Skeleton3D
		var names: Array = []
		for i in range(mini(skel.get_bone_count(), 40)):
			names.append(skel.get_bone_name(i))
		print("  skeleton ", skel.name, " bones=", skel.get_bone_count(), ": ", ", ".join(names))
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		var player := ap as AnimationPlayer
		print("  animations(", player.name, "): ", ", ".join(player.get_animation_list()))
	root.remove_child(inst)
	inst.free()
