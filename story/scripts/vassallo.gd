extends StoryMissionBase

## vassallo Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Vassallo vuole parlare, ma i suoi non sono d'accordo.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Quattro uomini gli bloccano la strada. Sgombrala.", 4.0)
	spawn_attackers(4)


