extends StoryMissionBase

# 6. Camora no, Giuvà — vinci la gara d'appalto sfidando i rivali.


func _begin(_ctx: Dictionary) -> void:
	caption("Vinci la gara d'appalto del comune", 4.0)
	set_waypoint(Vector3(12.0, 0.0, 30.0))
