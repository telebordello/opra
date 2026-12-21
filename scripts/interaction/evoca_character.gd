class_name EvocaCharacter
extends Interactable

## Personaggio evocato con cui si puo' parlare (il "zio" di EvocaFX).
## I pivots arrivano da EvocaFX: idle controlla il corpo, head la testa,
## right/left le braccia. Tutto quello che serve e' muoverli un po' parlando.

var _idle: Node3D
var _head: Node3D
var _right: Node3D
var _left: Node3D
var _talk_left := 0.0


func setup(idle_pivot: Node3D, head_pivot: Node3D, right_pivot: Node3D, left_pivot: Node3D) -> void:
	_idle = idle_pivot
	_head = head_pivot
	_right = right_pivot
	_left = left_pivot
	interact_range = 3.5


func prompt_text() -> String:
	return "F · PARLA"


func interact() -> void:
	_talk_left = 3.0
	var box := DialogueBox.get_box(self)
	if box != null:
		box.show_caption("Lo zio", "E vui chi nn'aviati a fare?", 3.0)


func _process(delta: float) -> void:
	if _talk_left <= 0.0:
		return
	_talk_left = maxf(0.0, _talk_left - delta)
	var t := Time.get_ticks_msec() * 0.001
	if is_instance_valid(_head):
		_head.rotation.z = sin(t * 7.0) * 0.14
		_head.rotation.x = sin(t * 5.0) * 0.07
	if is_instance_valid(_right):
		_right.rotation.z = -1.35 + sin(t * 6.0) * 0.35
	if is_instance_valid(_left):
		_left.rotation.z = 1.35 - sin(t * 6.0) * 0.35
	if _talk_left <= 0.0:
		if is_instance_valid(_head):
			_head.rotation = Vector3.ZERO
		if is_instance_valid(_right):
			_right.rotation.z = -1.35
		if is_instance_valid(_left):
			_left.rotation.z = 1.35
