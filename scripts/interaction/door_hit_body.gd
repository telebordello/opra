class_name DoorHitBody
extends StaticBody3D

# Corpo collisione di una porta: inoltra i colpi alla Door proprietaria
# (meta "owner_door"), che risponde con wobble del perno e cigolio.


func take_damage(amount: int) -> void:
	var door = get_meta("owner_door", null)
	if door != null and is_instance_valid(door) and door.has_method("on_hit"):
		door.call("on_hit", amount)
