extends StoryMissionBase

# 7. Buongiorno, Zio — raggiungi il punto del vecchio debito.


func _begin(_ctx: Dictionary) -> void:
	caption("Riporta in vita lo zio", 4.0)
	set_waypoint(Vector3(-6.0, 0.0, 38.0))
