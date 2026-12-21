extends StoryMissionBase

## lisola_che_non_ce Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Santaera parla di un'isola che nessuno ha mai visto. Le voci qui sono piu' affidabili delle mappe.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Tre scout stanno mescolando le carte. Chiedi a loro.", 4.0)
	spawn_attackers(3)


