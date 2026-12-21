extends Node3D

# Scena di calibrazione metrica (Step 1 del piano PSX Horror):
# 1 Godot unit = 1 metro. Manichino 1,80 m davanti a una porta 0,90×2,10,
# tavolo/sedia/letto/auto/lampione e oggetti (pistola, shotgun, bottiglia,
# sigaretta, accendino) alle misure di WorldScale. Aprire in editor per
# confrontare le proporzioni a occhio (camera a 1,65 m, altezza occhi).

func _mat(color: Color, rough: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material, name: String = "Box") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(parent: Node, pos: Vector3, r_top: float, r_bot: float, height: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _label(parent: Node, text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = 0.0035
	l.font_size = 64
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color("#E8DCC5")
	l.outline_size = 10
	l.outline_modulate = Color(0.05, 0.04, 0.05, 0.95)
	l.no_depth_test = true
	parent.add_child(l)


func _ready() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.11, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.48, 0.42)
	env.ambient_light_energy = 0.7
	env_node.environment = env
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.82, 0.62)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)

	var concrete := _mat(Color(0.32, 0.30, 0.28))
	var plaster := _mat(Color(0.48, 0.42, 0.36))
	var wood := _mat(Color(0.42, 0.30, 0.18), 0.8)
	var dark_metal := _mat(Color(0.16, 0.16, 0.18), 0.5, 0.7)

	# Pavimento 24x16 m con griglia principale da 2 m (strisce sottili).
	_box(self, Vector3(0.0, -0.05, 0.0), Vector3(24.0, 0.1, 16.0), concrete, "Floor")
	var grid_mat := _mat(Color(0.45, 0.43, 0.40))
	for i in range(-5, 6):
		_box(self, Vector3(float(i) * 2.0, 0.006, 0.0), Vector3(0.03, 0.012, 16.0), grid_mat, "Grid")
	for i in range(-3, 4):
		_box(self, Vector3(0.0, 0.006, float(i) * 2.0), Vector3(24.0, 0.012, 0.03), grid_mat, "Grid")

	# Parete di fondo con porta 0,90 x 2,10 (centro x=1,95).
	_box(self, Vector3(-0.45, WorldScale.CEILING_HEIGHT * 0.5, -3.0), Vector3(3.1, WorldScale.CEILING_HEIGHT, 0.18), plaster, "WallL")
	_box(self, Vector3(4.2, WorldScale.CEILING_HEIGHT * 0.5, -3.0), Vector3(3.6, WorldScale.CEILING_HEIGHT, 0.18), plaster, "WallR")
	_box(self, Vector3(1.95, WorldScale.DOOR_HEIGHT + 0.3, -3.0), Vector3(WorldScale.DOOR_WIDTH, WorldScale.CEILING_HEIGHT - WorldScale.DOOR_HEIGHT, 0.18), plaster, "Lintel")
	_label(self, "PORTA 0,90 x 2,10", Vector3(1.95, 2.45, -2.6))

	# Manichino 1,80 m davanti alla porta, con collider capsule da specifica.
	var man := Node3D.new()
	man.name = "Mannequin"
	man.position = Vector3(1.95, 0.0, -1.6)
	add_child(man)
	var body_mat := _mat(Color("#E8DCC5"), 0.7)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.17
	cap.height = WorldScale.PLAYER_HEIGHT
	cap.radial_segments = 14
	body.mesh = cap
	body.material_override = body_mat
	body.position = Vector3(0.0, WorldScale.CAPSULE_CENTER_Y, 0.0)
	man.add_child(body)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.11
	head_mesh.height = 0.22
	head.mesh = head_mesh
	head.material_override = body_mat
	head.position = Vector3(0.0, 1.68, 0.0)
	man.add_child(head)
	_box(man, Vector3(0.0, 1.45, 0.0), Vector3(WorldScale.PLAYER_SHOULDER_WIDTH, 0.09, 0.16), body_mat, "Shoulders")
	var cs := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = WorldScale.PLAYER_RADIUS
	shape.height = WorldScale.CAPSULE_HEIGHT
	cs.shape = shape
	cs.position = Vector3(0.0, WorldScale.CAPSULE_CENTER_Y, 0.0)
	man.add_child(cs)
	_label(self, "1,80 m", Vector3(1.95, 2.05, -1.6))

	# Tavolo 1,20 x 0,75 (h) x 0,75 + sedia (seduta 0,45) + oggetti scala.
	var table := Node3D.new()
	table.position = Vector3(-1.8, 0.0, 0.6)
	add_child(table)
	_box(table, Vector3(0.0, WorldScale.TABLE_HEIGHT - 0.025, 0.0), Vector3(1.2, 0.05, 0.75), wood, "TableTop")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(table, Vector3(sx * 0.55, 0.36, sz * 0.32), Vector3(0.05, 0.72, 0.05), wood, "TableLeg")
	_box(table, Vector3(0.0, WorldScale.CHAIR_SEAT_HEIGHT, 0.62), Vector3(0.45, 0.04, 0.45), wood, "ChairSeat")
	_box(table, Vector3(0.0, 0.67, 0.82), Vector3(0.45, 0.45, 0.04), wood, "ChairBack")
	_label(self, "TAVOLO h 0,75", Vector3(-1.8, 1.05, 0.6))
	# Pistola (0,21 m) e shotgun (0,95 m) sul tavolo, sagome scala.
	var pistol := Node3D.new()
	pistol.position = Vector3(-0.3, WorldScale.TABLE_HEIGHT + 0.02, -0.1)
	pistol.rotation_degrees.y = 25.0
	table.add_child(pistol)
	_box(pistol, Vector3(0.05, 0.035, 0.0), Vector3(WorldScale.PISTOL_LENGTH - 0.05, 0.035, 0.03), dark_metal, "PistolSlide")
	_box(pistol, Vector3(-0.02, 0.0, 0.0), Vector3(0.035, 0.09, 0.028), dark_metal, "PistolGrip")
	var shotgun := Node3D.new()
	shotgun.position = Vector3(0.18, WorldScale.TABLE_HEIGHT + 0.03, 0.18)
	shotgun.rotation_degrees.y = -18.0
	table.add_child(shotgun)
	_cyl(shotgun, Vector3(0.1, 0.02, 0.0), 0.013, 0.013, WorldScale.SHOTGUN_LENGTH - 0.25, dark_metal, Vector3(0.0, 0.0, 90.0))
	_box(shotgun, Vector3(-0.32, 0.015, 0.0), Vector3(0.3, 0.05, 0.045), wood, "ShotgunStock")
	_label(self, "ARMI 0,21 / 0,95 m", Vector3(-1.8, 1.28, 0.6))
	# Bottiglia (0,25), sigaretta (0,08), accendino (0,07).
	var bottle_mat := _mat(Color(0.16, 0.38, 0.20, 0.75), 0.25)
	bottle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cyl(table, Vector3(0.42, WorldScale.TABLE_HEIGHT + WorldScale.BEER_HEIGHT * 0.5, -0.22), 0.032, 0.038, WorldScale.BEER_HEIGHT, bottle_mat)
	_cyl(table, Vector3(0.42, WorldScale.TABLE_HEIGHT + WorldScale.BEER_HEIGHT + 0.035, -0.22), 0.011, 0.02, 0.07, bottle_mat)
	_cyl(table, Vector3(-0.05, WorldScale.TABLE_HEIGHT + 0.006, 0.26), 0.004, 0.004, WorldScale.CIGARETTE_LENGTH, _mat(Color(0.92, 0.90, 0.86)), Vector3(0.0, 0.0, 90.0))
	_box(table, Vector3(0.12, WorldScale.TABLE_HEIGHT + 0.013, 0.24), Vector3(0.026, 0.07, 0.013), _mat(Color(0.85, 0.45, 0.15), 0.5), "Lighter")

	# Letto 0,90 x 2,00.
	var bed := Node3D.new()
	bed.position = Vector3(-3.4, 0.0, -1.6)
	add_child(bed)
	_box(bed, Vector3(0.0, 0.22, 0.0), Vector3(WorldScale.BED_LENGTH, 0.28, 0.9), wood, "BedFrame")
	_box(bed, Vector3(0.0, 0.42, 0.0), Vector3(1.95, 0.16, 0.85), _mat(Color(0.62, 0.58, 0.50)), "Mattress")
	_box(bed, Vector3(-0.75, 0.53, 0.0), Vector3(0.4, 0.1, 0.6), _mat(Color(0.78, 0.74, 0.68)), "Pillow")
	_label(self, "LETTO 0,90 x 2,00", Vector3(-3.4, 0.95, -1.6))

	# Automobile 4,30 x 1,80 x 1,45 (sagoma).
	var car := Node3D.new()
	car.position = Vector3(4.6, 0.0, 2.2)
	car.rotation_degrees.y = 18.0
	add_child(car)
	var paint := _mat(Color(0.30, 0.10, 0.10), 0.35, 0.6)
	_box(car, Vector3(0.0, 0.62, 0.0), Vector3(4.3, 0.62, 1.8), paint, "CarBody")
	_box(car, Vector3(-0.2, 1.15, 0.0), Vector3(2.2, 0.58, 1.65), _mat(Color(0.08, 0.09, 0.11), 0.25, 0.4), "CarCabin")
	for wx in [-1.45, 1.45]:
		for wz in [-0.85, 0.85]:
			_cyl(car, Vector3(wx, 0.33, wz), 0.33, 0.33, 0.22, _mat(Color(0.05, 0.05, 0.05), 0.9), Vector3(90.0, 0.0, 0.0))
	_label(self, "AUTO 4,30 m", Vector3(4.6, 1.85, 2.2))

	# Lampione 4,00 m.
	_cyl(self, Vector3(-4.6, WorldScale.STREETLAMP_HEIGHT * 0.5, 2.8), 0.05, 0.08, WorldScale.STREETLAMP_HEIGHT, dark_metal)
	_box(self, Vector3(-4.25, 3.95, 2.8), Vector3(0.7, 0.06, 0.06), dark_metal, "LampArm")
	var lamp_head := _mat(Color(1.0, 0.72, 0.35))
	lamp_head.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_box(self, Vector3(-3.95, 3.9, 2.8), Vector3(0.28, 0.08, 0.14), lamp_head, "LampHead")
	_label(self, "LAMPIONE 4,00 m", Vector3(-4.6, 4.25, 2.8))

	var cam := Camera3D.new()
	cam.fov = 65.0
	add_child(cam)
	cam.global_position = Vector3(0.4, WorldScale.PLAYER_EYE_HEIGHT, 6.2)
	cam.look_at(Vector3(0.9, 1.05, -1.5), Vector3.UP)
	cam.current = true
