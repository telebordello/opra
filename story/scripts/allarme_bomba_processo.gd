extends StoryMissionBase

## allarme_bomba_processo Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Allarme bomba al processo: la zona e' gia' circondata.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("C'e' qualcuno che non vuole che tu entri. Apriti la strada.", 4.0)
	spawn_attackers(4)


