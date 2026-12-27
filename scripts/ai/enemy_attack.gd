extends BTAction
## Esegue l'attacco del nemico (bolt per lo spitter, pugno per gli altri).

func _tick(_delta: float) -> Status:
	var e := agent as Enemy
	if e == null:
		return FAILURE
	e._bt_attack()
	return SUCCESS
