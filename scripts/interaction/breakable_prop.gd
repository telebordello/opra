class_name BreakableProp
extends StaticBody3D

# Oggetto distruttibile della mappa test: incassa danno, si deforma a ogni
# colpo e alla rottura rilascia ferro vecchio nell'inventario vero (una
# sola volta: i colpi successivi non danno ricompense duplicate).

const KIND_INFO_TEXT := "info"

@export var max_health := 30
@export var scrap_amount := 2
@export var prop_size := Vector3(0.7, 0.7, 0.7)
@export var prop_color := Color(0.45, 0.32, 0.18)

var _health := 0
var _broken := false
var _mesh: MeshInstance3D
var _shape: CollisionShape3D
var _mat: StandardMaterial3D


func _ready() -> void:
	_health = max_health
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = prop_size
	_shape.shape = box
	_shape.position = Vector3(0.0, prop_size.y * 0.5, 0.0)
	add_child(_shape)
	_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = prop_size
	_mesh.mesh = bm
	_mesh.position = Vector3(0.0, prop_size.y * 0.5, 0.0)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = prop_color
	_mat.roughness = 0.9
	_mesh.material_override = _mat
	add_child(_mesh)


func is_broken() -> bool:
	return _broken


func take_damage(amount: int, _source_kind: StringName = &"") -> void:
	if _broken or amount <= 0:
		return
	_health -= amount
	var k := clampf(float(_health) / float(maxi(max_health, 1)), 0.0, 1.0)
	_mat.albedo_color = prop_color.darkened(1.0 - k)
	var tw := create_tween()
	tw.tween_property(_mesh, "scale", Vector3(1.08, 0.9, 1.08), 0.06)
	tw.tween_property(_mesh, "scale", Vector3.ONE, 0.12)
	if _health <= 0:
		_break()


func _break() -> void:
	_broken = true
	_shape.set_deferred("disabled", true)
	Inventory.add("ferro_vecchio", scrap_amount)
	UIFeedback.notify("+%d FERRO VECCHIO" % scrap_amount, {"kind": KIND_INFO_TEXT, "id": "scrap_drop"})
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_mesh, "scale", Vector3(1.25, 0.12, 1.25), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_mesh, "position:y", prop_size.y * 0.06, 0.35)
