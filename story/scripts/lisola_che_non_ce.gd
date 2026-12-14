extends StoryMissionBase

## lisola_che_non_ce — obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Santaera parla di un'isola che nessuno ha mai visto. Le voci qui sono piu' affidabili delle mappe.", 5.0)
	set_waypoint(Vector3(-30.0, 0.0, -12.0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Tre scout stanno mescolando le carte. Chiedi a loro.", 4.0)
	_spawn_attackers(3)


func _spawn_attackers(count: int) -> void:
	if _player == null:
		return
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(count):
		world.call("_spawn_enemy", true)
