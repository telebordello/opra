extends StoryMissionBase

## santaera Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Santaera dice di conoscere una via che sulle mappe non c'e'.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Se vuoi vederla, devi prima seguilo. Poi sali in macchina.", 4.0)


