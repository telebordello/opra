extends StoryMissionBase

## la_mosca — obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("La Mosca e' tornata. Dice che nessuno al paese puo' piu' nascondersi.", 5.0)
	set_waypoint(Vector3(18.0, 0.0, -30.0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Cinque dei suoi sono gia' qui. Fatti strada e mandale un messaggio.", 4.0)
	_spawn_attackers(5)


func _spawn_attackers(count: int) -> void:
	if _player == null:
		return
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(count):
		world.call("_spawn_enemy", true)
