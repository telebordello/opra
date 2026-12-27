extends StoryMissionBase

# 4. Brucia, bagascia, brucia Ã¢â‚¬â€ sequenza completa:
# notifica da [SCONOSCIUTO] -> The Woods -> bagno -> rogo e benzina ->
# fiammifero -> panico -> fuga armata fino al veicolo. La missione si chiude
# con l'evento vehicle_entered (obiettivo "Distruggi Serradifalco").

var _stage: int = 0


func _begin(_ctx: Dictionary) -> void:
	_stage = 1
	caption("Notifica da [SCONOSCIUTO]: The Woods, trenta ottobre. Accetta e parti.", 5.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(world_position: Vector3) -> void:
	# La base segnala l'arrivo e svuota il flag pending; poi la tappa imposta
	# il segnaposto successivo.
	super._on_waypoint(world_position)
	match _stage:
		1:
			_stage = 2
			caption("Fra la folla qualcuno ti dice: 'Vuoi vedere qualcosa di speciale?' Seguilo.", 5.0)
			set_waypoint(pick_mission_spot(1))
		2:
			_stage = 3
			caption("Nel bagno: un rogo e una scia di benzina che esce chissa' dove. Ti danno un fiammifero.", 5.0)
			set_waypoint(pick_mission_spot(2))
		3:
			_stage = 4
			caption("Butti il fiammifero nella scia. Scoppia il panico!", 4.0)
			if _player != null:
				_player.take_damage(10)
			spawn_attackers(3)
			set_waypoint(pick_mission_spot(3))
		4:
			_stage = 5
			caption("Uno cerca di accoltellarti: tira fuori la pistola e fatti strada fino al veicolo.", 5.0)
			# Arrivato al Pandino il segnaposto sparisce: resta l'obiettivo
			# finale (salire sul veicolo, evento vehicle_entered).
			clear_waypoint()
		_:
			pass


func serialize() -> Dictionary:
	var data := super.serialize()
	data["stage"] = _stage
	return data


func restore(data: Dictionary) -> void:
	super.restore(data)
	_stage = int(data.get("stage", 0))
