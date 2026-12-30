extends SceneTree

# godot --headless --script res://tests/test_san_cataldo_materials.gd
func _initialize() -> void:
	var city := GameMap.new()
	city.city_root = Node3D.new()
	city.add_child(city.city_root)
	var surfaces := 0
	var sectors := 0
	var props := 0
	var missing := 0
	var finish := preload("res://san_cataldo/hd/finish.gd")
	var textures := 0
	var sky := preload("res://san_cataldo/hd/qwantani_noon_puresky_4k.hdr")
	if sky.get_size() != Vector2(4096,2048):
		missing += 1
	var triangles := 0
	for mask in ["terrain","density"]:
		var field := city._finish.get_shader_parameter(mask) as Texture2D
		if field == null or field.get_size() != Vector2(2048,2048):
			missing += 1
	for family in finish.PACKS:
		for channel in finish.MAPS:
			var tex := city._finish.get_shader_parameter(family + "_" + channel) as Texture2D
			if tex == null or tex.get_size() != Vector2(2048,2048):
				missing += 1
			textures += 1
	for kind in ["timber","leaf","concrete"]:
		var detail := finish.object_surface(kind,StandardMaterial3D.new())
		for key in ["grain","bump","rough"]:
			var tex := detail.get_shader_parameter(key) as Texture2D
			if tex == null or tex.get_size() != Vector2(2048,2048):
				missing += 1
			textures += 1
	for tile in city.TILES:
		var key: String = tile[0]
		var scene := load("res://san_cataldo/%s.glb" % key) as PackedScene
		if scene == null:
			missing += 1
			continue
		city._attach(key,scene)
		var section: Node = city._tiles[key]
		var before := surfaces
		var vertices := 0
		var keep_alive: Array[Material] = []
		for mesh: MeshInstance3D in section.find_children("*","MeshInstance3D",true,false):
			vertices += mesh.mesh.get_faces().size()
			for i in mesh.mesh.get_surface_count():
				var source := mesh.get_active_material(i)
				keep_alive.append(source)
				var mat := source as ShaderMaterial
				if key == "Centro":
					props += 1
					if mat != null:
						if mat.get_shader_parameter("grain") == null:missing += 1
					elif not source is StandardMaterial3D or source.normal_texture == null:
						missing += 1
					continue
				if mat == null or mat.get_shader_parameter("survey") == null or mat.get_shader_parameter("terrain") == null or mat.get_shader_parameter("density") == null:
					missing += 1
				surfaces += 1
		if key == "Centro" and props == 0 or key != "Centro" and before == surfaces:
			missing += 1
		var collision := load("res://san_cataldo/physics/%s.res" % key) as ConcavePolygonShape3D
		if collision == null or vertices == 0 or collision.get_faces().size() != vertices:
			push_error("Collisioni non allineate in " + key)
			missing += 1
		if key != "Centro":
			triangles += int(vertices / 3.0)
		sectors += 1
		city._tiles.erase(key)
		section.free()
	city.free()
	print("Triangles %d, sky %s" % [triangles,sky.get_size()])
	print("2K maps %d, prop surfaces %d" % [textures,props])
	print("Sectors %d, surfaces %d, missing %d" % [sectors,surfaces,missing])
	quit(0 if missing == 0 and sectors > 0 else 1)
