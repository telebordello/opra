class_name Door
extends Interactable

# Porta (o sportello) apribile che "adotta" una mesh del kit importato.
# La mesh resta un modello separato: viene solo riparentata a un perno (hinge)
# per poterla ruotare. La collisione e' una scatola che si disattiva da aperta.

const OPEN_ANGLE := 85.0
const OPEN_SECONDS := 0.45

var is_open := false
var _hinge: Node3D
var _collider_shape: CollisionShape3D
var _tween: Tween


# box_earea: AABB della mesh nello spazio locale dell'area ( gia' scalata ).
func setup(mesh: MeshInstance3D, box_in_area: AABB) -> void:
	var area := get_parent() as Node3D
	if area == null or mesh.mesh == null:
		return
	position = box_in_area.get_center()   # per il rilevamento di prossimita'

	# Il perno sta su un bordo della porta, in base al lato piu' largo.
	var wide_x := box_in_area.size.x >= box_in_area.size.z
	var hinge_pos := Vector3(box_in_area.position.x, box_in_area.position.y, box_in_area.get_center().z)
	if not wide_x:
		hinge_pos = Vector3(box_in_area.get_center().x, box_in_area.position.y, box_in_area.position.z)
	_hinge = Node3D.new()
	_hinge.name = "DoorHinge"
	_hinge.position = hinge_pos
	area.add_child(_hinge)

	# Riparenta senza spostare la mesh nel mondo.
	var world_transform := mesh.global_transform
	mesh.reparent(_hinge)
	mesh.global_transform = world_transform

	var local_box: AABB = _hinge.global_transform.affine_inverse() * (world_transform * mesh.mesh.get_aabb())
	var body := StaticBody3D.new()
	body.name = "DoorCollision"
	body.position = local_box.get_center()
	_hinge.add_child(body)
	var shape := CollisionShape3D.new()
	var shape_box := BoxShape3D.new()
	shape_box.size = local_box.size * 0.98
	shape.shape = shape_box
	body.add_child(shape)
	_collider_shape = shape


func prompt_text() -> String:
	return "F · CHIUDI" if is_open else "F · APRI"


func interact() -> void:
	is_open = not is_open
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	var angle := deg_to_rad(OPEN_ANGLE) if is_open else 0.0
	_tween.tween_property(_hinge, "rotation:y", angle, OPEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _collider_shape != null:
		_collider_shape.disabled = is_open
