extends StoryMissionBase

# Habemus Papam â€” evento narrativo del Capitolo II.


func _begin(_ctx: Dictionary) -> void:
	caption("Trolling", 4.0)
	set_waypoint(pick_mission_spot(0))
