extends StoryMissionBase

# 7. Buongiorno, Zio â€” raggiungi il punto del vecchio debito.


func _begin(_ctx: Dictionary) -> void:
	caption("Riporta in vita lo zio", 4.0)
	set_waypoint(pick_mission_spot(0))
