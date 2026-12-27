extends BTCondition
## SUCCESS se il nemico puo' attaccare ora (cooldown, LOS e raggio per archetipo).

func _tick(_delta: float) -> Status:
	var e := agent as Enemy
	if e == null:
		return FAILURE
	return SUCCESS if e._bt_attack_ready() else FAILURE
