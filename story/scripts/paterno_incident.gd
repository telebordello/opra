extends StoryMissionBase

## paterno_incident Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Formaggio si e' bevuto il caffe' della gotica. Ora tutti hanno una versione diversa.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Tre testimoni vogliono parlarne a modo loro.", 4.0)
	spawn_attackers(3)


