extends StoryMissionBase

# 5. Le ragazze vogliono solo divertirsi â€” raggiungi il lotto del Bar Baglio.


func _begin(_ctx: Dictionary) -> void:
	caption("Raggiungi il punto indicato", 4.0)
	set_waypoint(pick_mission_spot(0))
