extends StoryMissionBase

## sottosopra Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Il locale aspetta una soglia nuova. Il marmo giusto e' dall'altra parte.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Quattro uomini la stanno caricando. La soglia ti serve intera.", 4.0)
	spawn_attackers(4)


