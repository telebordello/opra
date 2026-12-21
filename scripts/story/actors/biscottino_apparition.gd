class_name BiscottinoApparition
extends Node3D

## Figura bianca e splendente con la coppola: appare, parla e si dissolve
## lasciando cadere il copricapo. Costruita da primitive (PlayerSkins) per
## restare coerente col low-poly PSX del progetto. Lo shader lowpoly ha già
## `flash` (bagliore) e `dissolve` (sparizione), quindi nessun nuovo shader.

var _materials: Array[ShaderMaterial] = []
var _hat_materials: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _coppola: Node3D
var _base_scale := Vector3.ONE


func _ready() -> void:
	_base_scale = Vector3.ONE * _scale_matched_to_player()
	scale = _base_scale
	_build()


func _scale_matched_to_player() -> float:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return 0.45
	return clampf(0.8 * p.scale.y / 1.7, 0.25, 3.0)


func face_player(p: Node3D) -> void:
	if p == null:
		return
	var target := Vector3(p.global_position.x, global_position.y, p.global_position.z)
	if target.distance_to(global_position) > 0.05:
		look_at(target, Vector3.UP)


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, collect: bool = true) -> MeshInstance3D:
	var mi := PlayerSkins.part(parent, mesh, Color(0.94, 0.94, 0.90), pos)
	var mat := mi.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("flash", 0.55)
		if collect:
			_materials.append(mat)
		else:
			_hat_materials.append(mat)
	return mi


func _build() -> void:
	for x: float in [-0.09, 0.09]:
		_part(self, PlayerSkins.box(Vector3(0.15, 0.75, 0.17)), Vector3(x, 0.38, 0.0))
	_part(self, PlayerSkins.box(Vector3(0.36, 0.55, 0.22)), Vector3(0.0, 1.05, 0.0))
	for x: float in [-0.25, 0.25]:
		_part(self, PlayerSkins.box(Vector3(0.1, 0.5, 0.1)), Vector3(x, 1.05, 0.0))
	_part(self, PlayerSkins.ball(0.15), Vector3(0.0, 1.5, 0.0))

	_coppola = Node3D.new()
	_coppola.position = Vector3(0.0, 1.62, 0.0)
	add_child(_coppola)
	_part(_coppola, PlayerSkins.cylinder(0.14, 0.16, 0.09), Vector3(0.0, 0.03, 0.0), false)
	_part(_coppola, PlayerSkins.cylinder(0.23, 0.23, 0.02), Vector3(0.0, -0.02, 0.02), false)

	_light = OmniLight3D.new()
	_light.light_color = Color(0.92, 0.95, 1.0)
	_light.light_energy = 0.0
	_light.omni_range = 4.0
	_light.position = Vector3(0.0, 1.2, 0.0)
	add_child(_light)


func appear() -> void:
	scale = _base_scale * 0.01
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "scale", _base_scale, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _light != null:
		tw.tween_property(_light, "light_energy", 1.8, 0.9)
	await tw.finished


# Dissolvenza + caduta della coppola. Restituisce il punto a terra del copricapo
# (la missione ci piazza sopra il pickup raccoglibile).
func vanish() -> Vector3:
	var rest := global_position + Vector3(-0.45, 0.05, 0.55)
	if is_instance_valid(_coppola):
		rest = Vector3(
			_coppola.global_position.x - 0.45,
			global_position.y + 0.05,
			_coppola.global_position.z + 0.55
		)
		var hat_tw := create_tween()
		hat_tw.set_parallel(true)
		hat_tw.tween_property(_coppola, "global_position", rest + Vector3(0.0, 0.25, 0.0), 0.9) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		hat_tw.tween_property(_coppola, "rotation", Vector3(0.35, PI, 0.2), 0.9)

	var tw := create_tween()
	tw.set_parallel(true)
	for mat: ShaderMaterial in _materials:
		tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("dissolve", v), 0.0, 1.0, 1.4)
	if _light != null:
		tw.tween_property(_light, "light_energy", 0.0, 1.2)
	await tw.finished
	queue_free()
	return rest
