extends BTAction
## Ferno il nemico: azzera il comando di movimento per questo tick.

func _tick(_delta: float) -> Status:
	var e := agent as Enemy
	if e == null:
		return FAILURE
	e._bt_stand_still()
	return SUCCESS
