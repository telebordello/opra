extends StoryMissionBase

## 3. Porco Di, Sandrine (demo narrativa).
## Catena: raggiungi il garage -> apri la serranda -> usa il computer ->
## individua i profili compatibili con Sandrine.
## Obiettivi JSON: waypoint_reached:porco_di_sandrine, garage_opened,
## computer_used, sandrine_identified.

const SPOT_FRACTION := 0.82
const CASE_FILE := "res://story/investigation/sandrine_case.json"

var _stage := 0
var _door: GarageDoor
var _terminal: ComputerTerminal


func _begin(_ctx: Dictionary) -> void:
	if _stage > 0:
		return
	set_waypoint(pick_floor_spot(SPOT_FRACTION))
	caption("Il garage. Se c'è un posto dove capire chi è Sandrine, è il tuo computer.", 5.0)
	Tutorial.hint_once("garage", "Segui il faro: al garage apri la serranda con F e accendi il computer.", 6.0)


func _on_waypoint(world_position: Vector3) -> void:
	super._on_waypoint(world_position)
	if _stage != 0:
		return
	_stage = 1
	_build_garage(world_position)


func _build_garage(at: Vector3) -> void:
	var world := mission_world()
	if world == null:
		return
	if not is_instance_valid(_door):
		_door = GarageDoor.new()
		world.add_child(_door)
		_door.global_position = at + Vector3(0.0, 0.05, -0.9)
	if not is_instance_valid(_terminal):
		_terminal = ComputerTerminal.new()
		_terminal.case_file = CASE_FILE
		world.add_child(_terminal)
		_terminal.global_position = at + Vector3(0.9, 0.05, 0.6)
		_terminal.investigation_solved.connect(_on_investigation_solved)
		caption("Serranda chiusa, computer spento. F per interagire.", 5.0)


func _on_investigation_solved() -> void:
	_stage = 2
	# L'evento è già riportato dal terminale: la missione si chiude da sola.


func serialize() -> Dictionary:
	var data := super.serialize()
	data["stage"] = _stage
	return data


func restore(data: Dictionary) -> void:
	super.restore(data)
	_stage = int(data.get("stage", 0))


func _on_restored(data: Dictionary) -> void:
	_stage = int(data.get("stage", _stage))
	if _stage <= 1:
		_stage = 0
		set_waypoint(pick_floor_spot(SPOT_FRACTION))
	else:
		_build_garage(pick_floor_spot(SPOT_FRACTION))
