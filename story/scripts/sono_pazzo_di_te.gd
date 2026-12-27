extends StoryMissionBase

## sono_pazzo_di_te Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Il commissariato ha smesso da tempo di proteggere qualcuno. Ora tocca a Peppe cambiare gli equilibri.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Sei uomini tengono il territorio. Non lo lasceranno andare.", 4.0)
	spawn_attackers(6)


