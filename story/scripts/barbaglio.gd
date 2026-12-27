extends StoryMissionBase

## barbaglio Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Raggiungi tuo cugino: ti aspetta, ma non e' solo.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Il cugino ti fa segno. Allontana chi gli sta intorno e parlategli.", 4.0)
	spawn_attackers(3)


