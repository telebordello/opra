extends StoryMissionBase

# 6. Camora no, GiuvÃ  â€” vinci la gara d'appalto sfidando i rivali.


func _begin(_ctx: Dictionary) -> void:
	caption("Vinci la gara d'appalto del comune", 4.0)
	set_waypoint(pick_mission_spot(0))
