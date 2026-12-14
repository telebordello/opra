class_name Mission
extends RefCounted

# Una missione: titolo, descrizione e una lista di obiettivi da completare.

enum State { ACTIVE, COMPLETED }


# Un singolo prerequisito, es. "ammazza 3 nemici" (type = "kill", target = 3)
class Objective:
	var type: StringName
	var text: String
	var target: int
	var progress: int = 0

	func _init(p_type: StringName, p_text: String, p_target: int) -> void:
		type = p_type
		text = p_text
		target = p_target

	func is_done() -> bool:
		return progress >= target


var id: StringName
var title: String
var description: String
var state: State = State.ACTIVE
var objectives: Array[Objective] = []


func _init(p_id: StringName, p_title: String, p_description: String) -> void:
	id = p_id
	title = p_title
	description = p_description


func add_objective(type: StringName, text: String, target: int) -> void:
	objectives.append(Objective.new(type, text, target))


# Aggiunge progresso agli obiettivi di quel tipo. Restituisce true se qualcosa e' cambiato.
func report(type: StringName, amount: int = 1) -> bool:
	if state != State.ACTIVE:
		return false
	var changed := false
	for objective in objectives:
		if objective.type == type and not objective.is_done():
			objective.progress = mini(objective.progress + amount, objective.target)
			changed = true
	return changed


func is_complete() -> bool:
	for objective in objectives:
		if not objective.is_done():
			return false
	return true
