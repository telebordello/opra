extends StoryMissionBase

## barbaglio — obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Vai al bar Baglio: tuo cugino ti aspetta, ma non e' solo.", 5.0)
	set_waypoint(Vector3(-24.0, 0.0, 24.0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Il cugino ti fa segno. Allontana chi gli sta intorno e parlategli.", 4.0)
	_spawn_attackers(3)


func _spawn_attackers(count: int) -> void:
	if _player == null:
		return
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(count):
		world.call("_spawn_enemy", true)
