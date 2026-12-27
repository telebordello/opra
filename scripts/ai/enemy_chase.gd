extends BTAction
## Inseguimento per archetipo: imposta direzione/velocita' per questo tick.
## (_physics_process applica il movimento dal comando salvato.)

func _tick(_delta: float) -> Status:
	var e := agent as Enemy
	if e == null:
		return FAILURE
	e._bt_chase()
	return SUCCESS
