class_name Door
extends Interactable

# Porta (o sportello) apribile che "adotta" una mesh del kit importato.
# La mesh resta un modello separato: viene solo riparentata a un perno (hinge)
# per poterla ruotare. La collisione e' una scatola che si disattiva da aperta.

const OPEN_ANGLE := 85.0
const OPEN_SECONDS := 0.45
const DOOR_HIT_BODY := preload("res://scripts/interaction/door_hit_body.gd")

var is_open := false
var _hinge: Node3D
var _collider_shape: CollisionShape3D
var _tween: Tween
var _wobble_tw: Tween
var _creak_player: AudioStreamPlayer3D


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
	body.set_script(DOOR_HIT_BODY)
	body.set_meta("owner_door", self)
	body.set_meta(HitSurface.META_KEY, "metallo")
	body.add_to_group("door_hit_body")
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


# Colpo sulla porta (Fase 9): wobble del perno + cigolio, stato invariato.
func on_hit(amount: int) -> void:
	if _hinge == null:
		return
	_play_creak()
	if _wobble_tw != null and _wobble_tw.is_valid():
		_wobble_tw.kill()
	var k := clampf(float(amount) / 10.0, 0.4, 1.6)
	_wobble_tw = create_tween()
	_wobble_tw.tween_property(_hinge, "rotation:z", 0.03 * k, 0.05)
	_wobble_tw.tween_property(_hinge, "rotation:z", -0.015 * k, 0.08)
	_wobble_tw.tween_property(_hinge, "rotation:z", 0.0, 0.1)


func _play_creak() -> void:
	if _creak_player == null:
		_creak_player = AudioStreamPlayer3D.new()
		_creak_player.bus = GameSettings.BUS_SFX
		_creak_player.volume_db = -14.0
		_creak_player.max_distance = 12.0
		add_child(_creak_player)
	_creak_player.stream = AmbienceSynth.make_one_shot(&"creak")
	_creak_player.play()


func interact() -> void:
	WeaponManager.show_survivor_context("", "door_push")
	_play_creak()
	is_open = not is_open
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	var angle := deg_to_rad(OPEN_ANGLE) if is_open else 0.0
	_tween.tween_property(_hinge, "rotation:y", angle, OPEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _collider_shape != null:
		_collider_shape.disabled = is_open
