extends StoryMissionBase

## abbrivarura_du_puzziddu Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Da quella parte arriva un puzzo che non promette niente di buono.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Tre di loro stanno nascondendo qualcosa. Fermali.", 4.0)
	spawn_attackers(3)


