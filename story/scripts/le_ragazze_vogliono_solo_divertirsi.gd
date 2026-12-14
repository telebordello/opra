extends StoryMissionBase

# 5. Le ragazze vogliono solo divertirsi — raggiungi il lotto del Bar Baglio.


func _begin(_ctx: Dictionary) -> void:
	caption("Costruisci il Bar Baglio", 4.0)
	set_waypoint(Vector3(-10.0, 0.0, 22.0))
