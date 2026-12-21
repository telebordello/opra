class_name LampFactory
extends RefCounted

# Lampioni statici condivisi (Sanatorio, scena test): palo + testa emissiva
# + SpotLight verso il basso + cono volumetrico fresnel. Il pool dinamico
# della città resta in CityDressing (nodi riposizionati a timer).

const CONE_SHADER := preload("res://rendering/shaders/lamp_cone.gdshader")

static var _cone_mat: ShaderMaterial


static func cone_material() -> ShaderMaterial:
	if _cone_mat == null:
		_cone_mat = ShaderMaterial.new()
		_cone_mat.shader = CONE_SHADER
	return _cone_mat


static func make_lamp(parent: Node, pos: Vector3, energy: float, color: Color, cone_mat: Material = null, with_pole: bool = true) -> SpotLight3D:
	if with_pole:
		var pole_mat := StandardMaterial3D.new()
		pole_mat.albedo_color = Color(0.13, 0.13, 0.14)
		pole_mat.roughness = 0.6
		pole_mat.metallic = 0.5
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.05
		pm.bottom_radius = 0.07
		pm.height = 3.2
		pm.radial_segments = 10
		pole.mesh = pm
		pole.material_override = pole_mat
		pole.position = pos + Vector3(0.0, 1.6, 0.0)
		parent.add_child(pole)
		var head_mat := StandardMaterial3D.new()
		head_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		head_mat.albedo_color = color
		var head := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.34, 0.12, 0.2)
		head.mesh = hm
		head.material_override = head_mat
		head.position = pos + Vector3(0.0, 3.24, 0.0)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(head)
	var spot := SpotLight3D.new()
	spot.light_color = color
	spot.light_energy = energy
	spot.spot_range = 10.0
	spot.spot_angle = 52.0
	spot.spot_attenuation = 1.5   # pozza piu' stretta con falloff rapido (foto riferimento)
	spot.spot_angle_attenuation = 0.7   # penombra morbida ai bordi della pozza
	spot.position = pos + Vector3(0.0, 3.2, 0.0)
	spot.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	parent.add_child(spot)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.55
	cm.height = 1.0
	cm.radial_segments = 12
	cone.mesh = cm
	cone.material_override = cone_mat if cone_mat != null else cone_material()
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.position = pos + Vector3(0.0, 1.7, 0.0)
	cone.scale = Vector3(3.0, 3.0, 3.0)
	parent.add_child(cone)
	return spot
