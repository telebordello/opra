class_name VehicleInterior
extends RefCounted

# ABITACOLO UNIVERSALE.
# Idea: il modello 3D del veicolo e' la fonte della verita'. Quando si entra,
# si isolano le sue superfici che sono vetro (trasparenza o nome/materiale) e
# quelle che sono cruscotto/plancia; tutto il resto della scocca viene nascosto
# solo mentre si guida, cosi' la camera non finisce dentro la carrozzeria.
# Se il modello non ha vetri (es. SUV low-poly opaco), si genera un telaio
# minimo con finestrini, dimensionato sulla scatola reale del mezzo.

const GLASS_HINTS := ["glass", "window", "windshield", "windscreen", "vetro", "finestr", "parabrezza", "lunotto", "glaz", "transparent"]
const INTERIOR_HINTS := ["dash", "interior", "steer", "volante", "plancia", "cluster", "cockpit", "cruscotto"]

# Stato ripristinato all'uscita: [{"mesh": MeshInstance3D, "surface": int, "material": Material}]
static var _hidden: Array[Dictionary] = []


# --- isolamento delle superfici del modello --------------------------------

static func _classify(material: Material, mesh_name: String) -> int:
	var text := mesh_name.to_lower()
	var alpha := 1.0
	var trans := BaseMaterial3D.TRANSPARENCY_DISABLED
	var has_texture := false
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		text += " " + base.resource_name.to_lower()
		alpha = base.albedo_color.a
		trans = base.transparency
		has_texture = base.albedo_texture != null
	# I nomi espliciti (glass/window/vetro...) sono sempre affidabili.
	for hint in GLASS_HINTS:
		if text.contains(hint):
			return 1   # vetro
	# Vetro = trasparenza con albedo alpha, NON decal alpha-cutout con texture
	# (targhe, scritte "TAXI", frecce, fanali: sono tutti alpha-scissor textured).
	var decal := trans == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or trans == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	if not decal and (trans == BaseMaterial3D.TRANSPARENCY_ALPHA or alpha < 0.95):
		return 1
	if not has_texture and (trans != BaseMaterial3D.TRANSPARENCY_DISABLED):
		return 1
	for hint in INTERIOR_HINTS:
		if text.contains(hint):
			return 2   # cruscotto
	return 0           # scocca


# Conta i vetri senza toccare il modello: usato in fase di costruzione.
static func count_glass(model: Node3D) -> int:
	var count := 0
	if not is_instance_valid(model):
		return 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			if _classify(mi.get_active_material(s), mi.name) == 1:
				count += 1
	return count


static func isolate_model(model: Node3D) -> int:
	restore_model()
	if not is_instance_valid(model):
		return 0
	var glass_count := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var surfaces := mi.mesh.get_surface_count()
		for s in range(surfaces):
			var mat := mi.get_active_material(s)
			if _classify(mat, mi.name) != 0:
				continue
			_hidden.append({
				"mesh": mi,
				"surface": s,
				"material": mi.get_surface_override_material(s)
			})
			mi.set_surface_override_material(s, _invisible_material())
		# Le ruote non fanno parte dell'abitacolo: via anche i loro override.
		var lower := mi.name.to_lower()
		if lower.contains("wheel") or lower.contains("ruota"):
			for s in range(surfaces):
				var key := {"mesh": mi, "surface": s, "material": mi.get_surface_override_material(s)}
				if not _has_hidden(mi, s):
					_hidden.append(key)
				mi.set_surface_override_material(s, _invisible_material())
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			if _classify(mi.get_active_material(s), mi.name) == 1:
				glass_count += 1
	return glass_count


static func _has_hidden(mi: MeshInstance3D, surface: int) -> bool:
	for entry in _hidden:
		if entry["mesh"] == mi and int(entry["surface"]) == surface:
			return true
	return false


static func restore_model() -> void:
	for entry in _hidden:
		var mi := entry["mesh"] as MeshInstance3D
		if is_instance_valid(mi):
			mi.set_surface_override_material(int(entry["surface"]), entry["material"])
	_hidden.clear()


static var _invisible_mat: StandardMaterial3D

static func _invisible_material() -> Material:
	if _invisible_mat == null:
		_invisible_mat = StandardMaterial3D.new()
		_invisible_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_invisible_mat.albedo_color = Color(0, 0, 0, 0)
		_invisible_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_invisible_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _invisible_mat


# --- costruzione dell'abitacolo --------------------------------------------

static func build(body: Node3D, seat: Vector3, eye: Vector3, box_size: Vector3, model: Node3D = null) -> Node3D:
	var root := Node3D.new()
	root.name = "Interior"
	body.add_child(root)

	var has_model_glass := count_glass(model) > 0
	var w: float = maxf(box_size.x, 0.4)
	var l: float = maxf(box_size.z, 0.8)
	var eye_y: float = seat.y + eye.y
	var dash_y: float = eye_y - minf(0.21, box_size.y * 0.28)
	var dash_z: float = seat.z - l * 0.30
	var roof_y: float = eye_y + minf(0.20, box_size.y * 0.26)
	var mid_y: float = (dash_y + roof_y) * 0.5

	var body_color := _dominant_color(model)
	var dark := _material(body_color.darkened(0.5))
	var trim := _material(body_color.darkened(0.18))
	var glow := _material(GameStyle.OCRA, true)
	var glass := _glass_material(body_color)

	# SOLO il cruscotto: una striscia bassa e inclinata in fondo allo schermo,
	# non un blocco che sembra una scatola davanti alla faccia.
	var dash := _box(root, "Dashboard", Vector3(w * 1.02, 0.075, l * 0.13), Vector3(seat.x, dash_y, dash_z), dark)
	dash.rotation.x = -0.26
	_box(root, "DashTrim", Vector3(w * 1.02, 0.012, 0.02), Vector3(seat.x, dash_y + 0.045, dash_z + l * 0.062), trim)
	# Strumentazione: tre piccoli quadranti, come un vecchio cruscotto.
	_box(root, "Cluster", Vector3(w * 0.20, 0.032, 0.015), Vector3(seat.x, dash_y + 0.055, dash_z + l * 0.068), glow)
	for i in range(3):
		var dx := (float(i) - 1.0) * w * 0.055
		_box(root, "Gauge%d" % i, Vector3(0.014, 0.014, 0.008), Vector3(seat.x + dx, dash_y + 0.058, dash_z + l * 0.078), dark)

	# SOLO i finestrini laterali: due cornici sottili ai lati estremi dello sguardo.
	# Nessun parabrezza/roll-bar centrale: la vista davanti resta libera.
	for side in [-1.0, 1.0]:
		var x: float = seat.x + side * w * 0.48
		var tag := "L" if side < 0.0 else "R"
		_box(root, "SideTop_" + tag, Vector3(0.022, 0.022, l * 0.50), Vector3(x, roof_y, seat.z), dark)
		_box(root, "SideBottom_" + tag, Vector3(0.022, 0.022, l * 0.50), Vector3(x, dash_y, seat.z), dark)
		_box(root, "SideFront_" + tag, Vector3(0.022, roof_y - dash_y, 0.022), Vector3(x, mid_y, seat.z - l * 0.25), dark)
		_box(root, "SideRear_" + tag, Vector3(0.022, roof_y - dash_y, 0.022), Vector3(x, mid_y, seat.z + l * 0.25), dark)
		if not has_model_glass:
			_plane(root, "SideGlass_" + tag, Vector2(l * 0.48, roof_y - dash_y), Vector3(x, mid_y, seat.z), Vector3(0.0, side * PI * 0.5, 0.0), glass)

	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.visible = false
	return root


static func _dominant_color(model: Node3D) -> Color:
	if is_instance_valid(model):
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s) as BaseMaterial3D
				if mat != null and mat.albedo_color.a > 0.95:
					return mat.albedo_color
	return GameStyle.NERO.lightened(0.12)


static func _material(color: Color, emissive := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.9
	mat.metallic = 0.0
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.5
	return mat


static func _glass_material(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint.lerp(GameStyle.BIANCO, 0.6).r, tint.lerp(GameStyle.BIANCO, 0.6).g, tint.lerp(GameStyle.BIANCO, 0.6).b, 0.05)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _plane(parent: Node3D, node_name: String, size: Vector2, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var plane := PlaneMesh.new()
	plane.size = size
	mi.mesh = plane
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi
