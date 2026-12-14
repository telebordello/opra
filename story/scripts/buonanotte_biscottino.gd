extends StoryMissionBase

# 2. Buonanotte, Biscottino — raggiungi il punto del sogno.


func _begin(_ctx: Dictionary) -> void:
	caption("Peppe si sogna il paese vuoto", 4.0)
	set_waypoint(Vector3(0.0, 0.0, 10.0))
