extends Node3D

## Personaggio low-poly costruito a codice per la missione pinball.
## Ha gambe e braccia snodate, camminata procedurale, idle e gesti semplici.
## Non usa file di animazione esterni: riusa la logica "a scatole" dello stile
## dei PNG del gioco (PlayerSkins/StoryNpc) ma con materiali illuminati.

signal path_finished

const NAME_COLOR := Color("#D4B84A")

var figure_name := ""
var body_color := Color(0.08, 0.08, 0.10)
var accent_color := Color("#B03A3A")
var skin_color := Color(0.78, 0.60, 0.50)
var hat_kind := "cap"
var label_text := ""

var _torso: Node3D
var _head: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _label: Label3D

var _walking := false
var _path: Array[Vector3] = []
var _path_index := 0
var _walk_speed := 0.5
var _walk_phase := 0.0
var _idle_phase := 0.0
var _look_target := Vector3.ZERO
var _has_look := false
var _gesture := ""
var _gesture_t := 0.0
var _gesture_duration := 0.0
var _base_torso_y := 1.10


func setup(p_name: String, p_body: Color, p_accent: Color, p_skin: Color, p_hat: String) -> void:
	figure_name = p_name
	body_color = p_body
	accent_color = p_accent
	skin_color = p_skin
	hat_kind = p_hat
	label_text = p_name
	_build()


func _build() -> void:
	var coat := body_color
	var coat_dark := body_color.darkened(0.28)
	var trouser := body_color.darkened(0.45)

	# Bacino e torso
	_part(self, _box(Vector3(0.34, 0.18, 0.22)), coat_dark, Vector3(0.0, 0.83, 0.0))
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, _base_torso_y, 0.0)
	add_child(_torso)
	_part(_torso, _box(Vector3(0.38, 0.52, 0.24)), coat, Vector3(0.0, 0.0, 0.0))
	# Bavero / sciarpa
	_part(_torso, _box(Vector3(0.30, 0.06, 0.26)), accent_color, Vector3(0.0, 0.20, -0.01))
	_part(_torso, _box(Vector3(0.16, 0.22, 0.02)), coat_dark, Vector3(0.0, -0.10, -0.13))

	# Gambe snodate
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.10, 0.83, 0.0)
	add_child(_leg_l)
	_part(_leg_l, _box(Vector3(0.14, 0.68, 0.16)), trouser, Vector3(0.0, -0.34, 0.0))
	_part(_leg_l, _box(Vector3(0.16, 0.08, 0.24)), coat_dark, Vector3(0.0, -0.70, -0.04))
	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.10, 0.83, 0.0)
	add_child(_leg_r)
	_part(_leg_r, _box(Vector3(0.14, 0.68, 0.16)), trouser, Vector3(0.0, -0.34, 0.0))
	_part(_leg_r, _box(Vector3(0.16, 0.08, 0.24)), coat_dark, Vector3(0.0, -0.70, -0.04))

	# Braccia snodate
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.25, 1.32, 0.0)
	add_child(_arm_l)
	_part(_arm_l, _box(Vector3(0.10, 0.46, 0.10)), coat, Vector3(0.0, -0.23, 0.0))
	_part(_arm_l, _box(Vector3(0.11, 0.11, 0.11)), skin_color, Vector3(0.0, -0.49, 0.0))
	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.25, 1.32, 0.0)
	add_child(_arm_r)
	_part(_arm_r, _box(Vector3(0.10, 0.46, 0.10)), coat, Vector3(0.0, -0.23, 0.0))
	_part(_arm_r, _box(Vector3(0.11, 0.11, 0.11)), skin_color, Vector3(0.0, -0.49, 0.0))

	# Testa e cappello
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.55, 0.0)
	add_child(_head)
	_part(_head, _box(Vector3(0.12, 0.08, 0.12)), skin_color, Vector3(0.0, -0.14, 0.0))
	_part(_head, _box(Vector3(0.22, 0.23, 0.21)), skin_color, Vector3(0.0, 0.0, 0.0))
	# Occhi e naso sul fronte -Z
	_part(_head, _box(Vector3(0.025, 0.028, 0.02)), Color(0.03, 0.03, 0.04), Vector3(-0.05, 0.03, -0.108))
	_part(_head, _box(Vector3(0.025, 0.028, 0.02)), Color(0.03, 0.03, 0.04), Vector3(0.05, 0.03, -0.108))
	_part(_head, _box(Vector3(0.035, 0.035, 0.03)), skin_color.darkened(0.12), Vector3(0.0, -0.01, -0.115))
	if figure_name.contains("Tot"):
		_part(_head, _box(Vector3(0.13, 0.025, 0.02)), Color(0.10, 0.08, 0.07), Vector3(0.0, -0.065, -0.112))
	elif figure_name.contains("Peppe"):
		_part(_head, _box(Vector3(0.12, 0.022, 0.02)), Color(0.12, 0.09, 0.07), Vector3(0.0, -0.06, -0.112))
	_build_hat()

	_label = Label3D.new()
	_label.text = label_text
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 30
	_label.pixel_size = 0.0038
	_label.outline_size = 10
	_label.modulate = NAME_COLOR
	_label.position = Vector3(0.0, 1.86, 0.0)
	add_child(_label)

	set_process(true)


func _build_hat() -> void:
	match hat_kind:
		"beanie":
			_part(_head, _cylinder(0.115, 0.13, 0.13), Color(0.92, 0.90, 0.84), Vector3(0.0, 0.17, 0.0))
			_part(_head, _cylinder(0.12, 0.02, 0.14), accent_color, Vector3(0.0, 0.105, 0.0))
		"beret":
			var beret := _part(_head, _cylinder(0.14, 0.055, 0.14), Color(0.16, 0.20, 0.13), Vector3(0.03, 0.16, 0.0))
			beret.rotation.z = -0.18
		_:
			# Coppola piatta
			_part(_head, _cylinder(0.13, 0.055, 0.14), Color(0.06, 0.06, 0.075), Vector3(0.0, 0.15, 0.0))
			_part(_head, _box(Vector3(0.20, 0.02, 0.10)), Color(0.05, 0.05, 0.06), Vector3(0.0, 0.125, -0.12))


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _cylinder(radius: float, height: float, top_radius: float = -1.0) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = top_radius if top_radius > 0.0 else radius
	mesh.height = height
	mesh.radial_segments = 12
	return mesh


func _part(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	node.material_override = mat
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	return node


func walk_path(points: Array[Vector3], speed: float = 0.55) -> void:
	_path.clear()
	for point in points:
		_path.append(point)
	_path_index = 0
	_walk_speed = speed
	_walking = not _path.is_empty()
	if not _walking:
		path_finished.emit()


func walk_to(point: Vector3, speed: float = 0.55) -> void:
	walk_path([point], speed)


func stop() -> void:
	_walking = false
	_walk_phase = 0.0


func face(point: Vector3) -> void:
	_look_target = point
	_has_look = true


func gesture(kind: String, duration: float = 1.2) -> void:
	_gesture = kind
	_gesture_t = 0.0
	_gesture_duration = maxf(0.1, duration)


func is_walking() -> bool:
	return _walking


func _process(delta: float) -> void:
	_idle_phase += delta
	if _walking:
		_advance_walk(delta)
	else:
		_idle_anim(delta)
	_update_gesture(delta)


func _advance_walk(delta: float) -> void:
	if _path_index >= _path.size():
		_finish_path()
		return
	var target := _path[_path_index]
	var to := target - position
	to.y = 0.0
	if to.length() < 0.025:
		_path_index += 1
		if _path_index >= _path.size():
			_finish_path()
			return
		target = _path[_path_index]
		to = target - position
		to.y = 0.0
	var dir := to.normalized()
	position += dir * minf(_walk_speed * delta, to.length())
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, 7.0 * delta))
	_walk_phase += delta * _walk_speed * 15.0
	var swing := sin(_walk_phase) * 0.52
	_leg_l.rotation.x = swing
	_leg_r.rotation.x = -swing
	_arm_l.rotation.x = -swing * 0.62
	_arm_r.rotation.x = swing * 0.62
	_arm_l.rotation.z = 0.0
	_arm_r.rotation.z = 0.0
	_torso.position.y = _base_torso_y + absf(sin(_walk_phase * 2.0)) * 0.012
	_torso.rotation.z = sin(_walk_phase) * 0.018
	_head.rotation.y = sin(_walk_phase * 0.5) * 0.06
	_head.rotation.z = 0.0


func _finish_path() -> void:
	_walking = false
	_walk_phase = 0.0
	_torso.rotation.z = 0.0
	path_finished.emit()


func _idle_anim(delta: float) -> void:
	var breath := sin(_idle_phase * 1.6) * 0.006
	_torso.position.y = lerpf(_torso.position.y, _base_torso_y + breath, minf(1.0, 4.0 * delta))
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, minf(1.0, 6.0 * delta))
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, minf(1.0, 6.0 * delta))
	if _gesture == "":
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, sin(_idle_phase * 1.2) * 0.025, minf(1.0, 4.0 * delta))
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -sin(_idle_phase * 1.2) * 0.025, minf(1.0, 4.0 * delta))
		_arm_l.rotation.z = lerpf(_arm_l.rotation.z, 0.0, minf(1.0, 4.0 * delta))
		_arm_r.rotation.z = lerpf(_arm_r.rotation.z, 0.0, minf(1.0, 4.0 * delta))
	_head.rotation.y = lerpf(_head.rotation.y, sin(_idle_phase * 0.45) * 0.05, minf(1.0, 3.0 * delta))
	_head.rotation.z = sin(_idle_phase * 0.7) * 0.008
	if _has_look:
		var to := _look_target - global_position
		to.y = 0.0
		if to.length() > 0.05:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 3.2 * delta))


func _update_gesture(delta: float) -> void:
	if _gesture == "":
		return
	_gesture_t += delta
	var k := clampf(_gesture_t / _gesture_duration, 0.0, 1.0)
	var blend := minf(1.0, 8.0 * delta)
	match _gesture:
		"point":
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.15, blend)
			_arm_r.rotation.z = lerpf(_arm_r.rotation.z, -0.15, blend)
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.10, blend)
			_head.rotation.y = lerpf(_head.rotation.y, -0.18, blend)
		"shake":
			var tremor := sin(_gesture_t * 28.0) * 0.06
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -1.35, blend)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.35, blend)
			_arm_l.rotation.z = lerpf(_arm_l.rotation.z, 0.18 + tremor, blend)
			_arm_r.rotation.z = lerpf(_arm_r.rotation.z, -0.18 - tremor, blend)
			_torso.rotation.z = tremor
			_head.rotation.z = tremor * 0.5
		"slam":
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.75, blend)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.75, blend)
			_torso.rotation.z = sin(_gesture_t * 22.0) * 0.03
		"throw":
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.55, blend)
			_arm_r.rotation.z = lerpf(_arm_r.rotation.z, -0.45, blend)
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.2, blend)
		"cross":
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.85, blend)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.85, blend)
			_arm_l.rotation.z = lerpf(_arm_l.rotation.z, -0.55, blend)
			_arm_r.rotation.z = lerpf(_arm_r.rotation.z, 0.55, blend)
		"hold":
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -1.25, blend)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.25, blend)
			_arm_l.rotation.z = lerpf(_arm_l.rotation.z, 0.12, blend)
			_arm_r.rotation.z = lerpf(_arm_r.rotation.z, -0.12, blend)
	if k >= 1.0:
		_gesture = ""
		_torso.rotation.z = 0.0
		_head.rotation.z = 0.0
