extends StoryMissionBase

## abbrivarura_du_puzziddu — obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Da quella parte arriva un puzzo che non promette niente di buono.", 5.0)
	set_waypoint(Vector3(-30.0, 0.0, 8.0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Tre di loro stanno nascondendo qualcosa. Fermali.", 4.0)
	_spawn_attackers(3)


func _spawn_attackers(count: int) -> void:
	if _player == null:
		return
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(count):
		world.call("_spawn_enemy", true)
