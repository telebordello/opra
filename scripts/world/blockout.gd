class_name Blockout
extends RefCounted

# Unica implementazione dei mattoncini da costruzione usati ovunque
# (Sanatorio, emettitori ambientali, interni veicolo, flipper):
# materiale piatto nearest, box/cilindro con collider opzionale, mesh nude.


static func mat(color: Color, rough: float = 0.95, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


static func box(parent: Node, pos: Vector3, size: Vector3, material: Material, collide: bool = true, box_name: String = "Box", rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = box_name
	mi.mesh = box_mesh(size)
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	if collide:
		collider_box(parent, pos, size, rot)
	return mi


static func cyl(parent: Node, pos: Vector3, r_top: float, r_bot: float, height: float, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = cylinder_mesh(r_bot, height, r_top)
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func collider_box(parent: Node, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


static func box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func sphere_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 10
	return mesh


static func cylinder_mesh(radius: float, height: float, top_radius: float = -1.0) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = top_radius if top_radius > 0.0 else radius
	mesh.height = height
	mesh.radial_segments = 12
	return mesh


static func matte(color: Color, roughness: float = 0.9) -> StandardMaterial3D:
	return mat(color, roughness, 0.0)


static func metal(color: Color, roughness: float = 0.45) -> StandardMaterial3D:
	return mat(color, roughness, 0.75)


static func emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := mat(color, 0.5, 0.0)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m
