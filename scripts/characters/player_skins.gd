class_name PlayerSkins
extends RefCounted

# Modelli low poly del protagonista, costruiti da codice con forme semplici.
# Per aggiungere una skin: scrivi _build_xxx(), aggiungi il nome in SKIN_NAMES e un caso in build().

const SKIN_NAMES := ["SKIN_1", "SKIN_2"]
const SHADER_PATH := "res://assets/shaders/lowpoly.gdshader"

static var _shader: Shader


# Restituisce il modello. I meta "legs" e "arms" contengono i perni da far oscillare camminando.
static func build(skin: int) -> Node3D:
	var root := Node3D.new()
	if skin == 1:
		_build_ghost(root)
	else:
		_build_farmer(root)
	return root


static func material(color: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("albedo_color", color)
	return mat


static func box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	return mesh


static func cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 6
	mesh.rings = 1
	return mesh


static func part(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(color)
	node.position = pos
	node.rotation_degrees = rot_deg
	parent.add_child(node)
	return node


# Occhio luminoso (non risente delle luci)
static func glow(parent: Node3D, pos: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	node.mesh = ball(0.018)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	node.material_override = mat
	node.position = pos
	parent.add_child(node)


# Arto con il perno in alto (cosi' oscilla come un'anca o una spalla)
static func limb(parent: Node3D, pivot_pos: Vector3, size: Vector3, color: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pivot_pos
	parent.add_child(pivot)
	part(pivot, box(size), color, Vector3(0.0, -size.y / 2.0, 0.0))
	return pivot


static func _build_farmer(root: Node3D) -> void:
	var skin := Color(0.78, 0.55, 0.4)
	var shirt := Color(0.82, 0.78, 0.66)
	var vest := Color(0.14, 0.11, 0.09)
	var pants := Color(0.3, 0.22, 0.15)
	var black := Color(0.05, 0.04, 0.04)

	var legs: Array = []
	var arms: Array = []
	for x in [-0.06, 0.06]:
		var leg := limb(root, Vector3(x, 0.3, 0.0), Vector3(0.09, 0.3, 0.09), pants)
		part(leg, box(Vector3(0.1, 0.06, 0.13)), black, Vector3(0.0, -0.29, -0.015))
		legs.append(leg)
	for x in [-0.17, 0.17]:
		var arm := limb(root, Vector3(x, 0.57, 0.0), Vector3(0.07, 0.26, 0.07), shirt)
		part(arm, ball(0.04), skin, Vector3(0.0, -0.27, 0.0))
		arms.append(arm)

	part(root, box(Vector3(0.26, 0.28, 0.14)), shirt, Vector3(0.0, 0.44, 0.0))
	part(root, box(Vector3(0.27, 0.2, 0.15)), vest, Vector3(0.0, 0.4, 0.0))
	part(root, ball(0.1), skin, Vector3(0.0, 0.67, 0.0))
	# Baffoni neri e coppola
	part(root, box(Vector3(0.15, 0.028, 0.02)), black, Vector3(0.0, 0.645, -0.095))
	part(root, cylinder(0.1, 0.11, 0.04), vest, Vector3(0.0, 0.755, 0.0))
	part(root, box(Vector3(0.13, 0.012, 0.07)), vest, Vector3(0.0, 0.735, -0.1), Vector3(-12.0, 0.0, 0.0))

	root.set_meta("legs", legs)
	root.set_meta("arms", arms)


static func _build_ghost(root: Node3D) -> void:
	var robe := Color(0.78, 0.8, 0.84)
	var pale := Color(0.9, 0.9, 0.92)
	var arms: Array = []
	for x in [-0.15, 0.15]:
		arms.append(limb(root, Vector3(x, 0.55, 0.0), Vector3(0.05, 0.24, 0.05), robe))
	part(root, cylinder(0.09, 0.2, 0.6), robe, Vector3(0.0, 0.3, 0.0))
	part(root, ball(0.1), pale, Vector3(0.0, 0.68, 0.0))
	part(root, cylinder(0.0, 0.12, 0.12), robe, Vector3(0.0, 0.79, 0.0))
	glow(root, Vector3(-0.04, 0.68, -0.09), Color(1.0, 0.3, 0.1))
	glow(root, Vector3(0.04, 0.68, -0.09), Color(1.0, 0.3, 0.1))
	root.set_meta("legs", [])
	root.set_meta("arms", arms)
