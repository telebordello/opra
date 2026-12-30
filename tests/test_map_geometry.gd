extends SceneTree
func _initialize():
	var bad := 0
	var total := 0
	var vertices := 0
	for tile in preload("res://san_cataldo/sectors.gd").TILES:
		var file: String = tile[0]
		var scene := load("res://san_cataldo/%s.glb" % file) as PackedScene
		var shape := load("res://san_cataldo/physics/%s.res" % file) as ConcavePolygonShape3D
		if scene == null or shape == null:
			bad += 1
			continue
		var root_node := scene.instantiate()
		var points := PackedVector3Array()
		for mi: MeshInstance3D in root_node.find_children("*","MeshInstance3D",true,false):
			var xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null:
				if cur is Node3D:
					xf = cur.transform * xf
				cur = cur.get_parent()
			xf.origin -= Vector3(0,GameMap.BASE_Y,0)
			xf = xf.scaled(Vector3.ONE*GameMap.CITY_SCALE)
			points.append_array(xf * mi.mesh.get_faces())
		if points != shape.get_faces():
			print("MISMATCH ",file)
			bad += 1
		total += 1
		vertices += points.size()
		root_node.free()
	print("Collision verification ",total," sectors, ",vertices," vertex entries, ",bad," mismatches")
	quit(0 if bad == 0 else 1)
