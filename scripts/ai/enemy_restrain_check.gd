extends BTCondition
## SUCCESS se il nemico e' fermo da pain/stagger (task per scripts/characters/enemy.gd).

func _tick(_delta: float) -> Status:
	var e := agent as Enemy
	if e == null:
		return FAILURE
	return SUCCESS if (e.pain_time > 0.0 or e.stagger_time > 0.0) else FAILURE
