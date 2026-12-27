extends StoryMissionBase

## firria_pi_fuja Ã¢â‚¬â€ obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Hanno bruciato il capanno. Non c'e' piu' niente da salvare: corri al veicolo.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Sali a bordo e vai via prima che arrivino.", 4.0)


