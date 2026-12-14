extends StoryMissionBase

# 4. Brucia, bagascia, brucia — sequenza completa:
# notifica da [SCONOSCIUTO] -> The Woods -> bagno -> rogo e benzina ->
# fiammifero -> panico -> fuga armata fino al Pandino. La missione si chiude
# con l'evento vehicle_entered (obiettivo "Distruggi Serradifalco").

var _stage: int = 0


func _begin(_ctx: Dictionary) -> void:
	_stage = 1
	caption("Notifica da [SCONOSCIUTO]: The Woods, trenta ottobre. Accetta e parti.", 5.0)
	set_waypoint(Vector3(-18.0, 0.0, 18.0))


func _on_waypoint(_world_position: Vector3) -> void:
	match _stage:
		1:
			_stage = 2
			caption("Fra la folla qualcuno ti dice: 'Vuoi vedere qualcosa di speciale?' Seguilo.", 5.0)
			set_waypoint(Vector3(-20.0, 0.0, 20.0))
		2:
			_stage = 3
			caption("Nel bagno: un rogo e una scia di benzina che esce chissa' dove. Ti danno un fiammifero.", 5.0)
			set_waypoint(Vector3(-16.0, 0.0, 16.0))
		3:
			_stage = 4
			caption("Butti il fiammifero nella scia. Scoppia il panico!", 4.0)
			if _player != null:
				_player.take_damage(10)
			_spawn_attackers()
			set_waypoint(Vector3(4.0, 0.0, 34.0))
		4:
			caption("Uno cerca di accoltellarti: tira fuori la pistola e fatti strada fino al Pandino.", 5.0)
			set_waypoint(Vector3(4.0, 0.0, 34.0))
		_:
			pass


func _spawn_attackers() -> void:
	if _player == null:
		return
	var tree: SceneTree = _player.get_tree()
	var world: Node = tree.get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(3):
		world.call("_spawn_enemy", true)


func serialize() -> Dictionary:
	var data := super.serialize()
	data["stage"] = _stage
	return data


func restore(data: Dictionary) -> void:
	super.restore(data)
	_stage = int(data.get("stage", 0))
