extends RefCounted

# Gli isolati sono definiti in unità di gioco. Le mesh rimangono nello stesso
# spazio locale del kit, così luci, asfalto e collisioni usano il percorso comune.
static func build(root: Node3D, scale_factor: float, ground: float) -> void:
	var unit := 1.0 / scale_factor
	var road := Blockout.mat(Color("454149"))
	var paving := Blockout.mat(Color("887970"))
	var iron := Blockout.mat(Color("36363b"))
	var paint := Blockout.mat(Color("d4b37b"))
	var walls: Array[ShaderMaterial] = []
	for tint in ["ad795f", "b79e7c", "787979", "895948", "978476"]:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://rendering/shaders/city_facade.gdshader")
		mat.set_shader_parameter("tint", Color(tint))
		walls.append(mat)
	var roadway := Node3D.new()
	roadway.name = "Road_0"
	root.add_child(roadway)
	var surface := Blockout.box(roadway, Vector3(0, ground - 0.05, 0) * unit, Vector3(152, 0.1, 134) * unit, road, false)
	surface.material_override = null
	surface.set_surface_override_material(0, road)
	var rng := RandomNumberGenerator.new()
	rng.seed = 701
	for i in range(-3, 3):
		for j in range(-3, 3):
			var center := Vector3((i + 0.5) * 25, ground, (j + 0.5) * 21)
			var key := "%d_%d" % [i + 3, j + 3]
			Blockout.box(root, center * unit, Vector3(20, 0.04, 16) * unit, paving, false, "Sidewalk_" + key)
			Blockout.box(root, (center + Vector3(-9.5, 1.15, -7.5)) * unit, Vector3(0.14, 2.3, 0.14) * unit, iron, false, "Lamp_" + key)
			for k in range(-2, 3):
				Blockout.box(root, (center + Vector3(k * 4, 0.004, -10.5)) * unit, Vector3(1.6, 0.006, 0.07) * unit, paint, false, "Marking_%s_%d" % [key, k+2])
			# Slargo centrale e due piazze laterali.
			if (i in [-1, 0] and j in [-1, 0]) or (i == j and i in [-2, 1]):
				continue
			for side in [-1, 1]:
				var h := rng.randi_range(2, 6) * 1.2
				var pos := center + Vector3(side * 4.5, h * 0.5, 0)
				var wall := walls[rng.randi_range(0, walls.size() - 1)]
				var building := Blockout.box(root, pos * unit, Vector3(8, h, 13) * unit, wall, false, "Building_%s_%d" % [key, side])
				Blockout.box(building, Vector3.UP * h * 0.5 * unit, Vector3(8.15, 0.14, 13.15) * unit, iron, false, "Cornice")
