extends StoryMissionBase

## sottosopra — obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Il bar di fronte al tribunale aspetta una soglia nuova. Il marmo giusto e' dalla parte sbagliata della citta'.", 5.0)
	set_waypoint(Vector3(8.0, 0.0, -24.0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Quattro uomini la stanno caricando. La soglia ti serve intera.", 4.0)
	_spawn_attackers(4)


func _spawn_attackers(count: int) -> void:
	if _player == null:
		return
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(count):
		world.call("_spawn_enemy", true)
