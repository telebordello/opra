extends Node3D

@export var speed: float = 150.0


func start(from: Vector3, to: Vector3) -> void:
	global_position = from
	var duration := maxf(from.distance_to(to) / speed, 0.01)
	var tween := create_tween()
	tween.tween_property(self, "global_position", to, duration)
	tween.tween_callback(queue_free)
