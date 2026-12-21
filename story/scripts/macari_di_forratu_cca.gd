extends StoryMissionBase

## macari_di_forratu_cca Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Il Comune vuole un evento culturale. Peppe ha gia' scelto: i Pink Floyd.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Convincere la band e' facile. I quattro del Comune sono un altro paio di maniche.", 4.0)
	spawn_attackers(4)


