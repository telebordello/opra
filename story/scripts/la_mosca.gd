extends StoryMissionBase

## la_mosca Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("La Mosca e' tornata. Dice che nessuno al paese puo' piu' nascondersi.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Cinque dei suoi sono gia' qui. Fatti strada e mandale un messaggio.", 4.0)
	spawn_attackers(5)


