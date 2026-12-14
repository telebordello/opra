extends StoryMissionBase

## firria_pi_fuja — obiettivi di missione completabili in gioco.
## Il segnaposto e i sottotitoli usano gli hook di StoryMissionBase.

func _begin(_ctx: Dictionary) -> void:
	caption("Hanno bruciato il capanno. Non c'e' piu' niente da salvare: corri al Pandino.", 5.0)
	set_waypoint(Vector3(28.0, 0.0, 30.0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	caption("Sali a bordo e vai via prima che arrivino.", 4.0)


func _spawn_attackers(count: int) -> void:
	if _player == null:
		return
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(count):
		world.call("_spawn_enemy", true)
