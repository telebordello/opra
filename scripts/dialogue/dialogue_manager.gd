class_name StoryDialogueManager
extends Node

## Gestisce un solo dialogo attivo. Gli indici next_line nei JSON sono zero-based.
signal dialogue_started(mission_id: String, dialogue: Dictionary)
signal line_presented(mission_id: String, line: Dictionary, line_index: int)
signal choices_presented(mission_id: String, choices: Array)
signal dialogue_finished(mission_id: String)

var current_mission_id: String = ""
var current_dialogue: Dictionary = {}
var current_lines: Array = []
var line_index: int = -1
var waiting_for_choice: bool = false


func start_dialogue(mission_id: String, dialogue: Dictionary) -> bool:
	if mission_id.is_empty() or dialogue.is_empty() or not current_mission_id.is_empty():
		return false
	var lines_value: Variant = dialogue.get("lines", [])
	if not (lines_value is Array) or (lines_value as Array).is_empty():
		push_warning("StoryDialogueManager: dialogo senza array 'lines' valido per " + mission_id)
		return false

	current_mission_id = mission_id
	current_dialogue = dialogue.duplicate(true)
	current_lines = (current_dialogue.get("lines", []) as Array).duplicate(true)
	line_index = -1
	waiting_for_choice = false
	dialogue_started.emit(mission_id, current_dialogue)
	_present_line(0)
	return true


func advance() -> void:
	if current_mission_id.is_empty() or waiting_for_choice:
		return
	var next_index: int = line_index + 1
	if line_index >= 0 and line_index < current_lines.size():
		var previous_value: Variant = current_lines[line_index]
		if previous_value is Dictionary and (previous_value as Dictionary).has("next_line"):
			next_index = int((previous_value as Dictionary).get("next_line", next_index))
	_present_line(next_index)


func choose(choice_index: int) -> void:
	if not waiting_for_choice or line_index < 0 or line_index >= current_lines.size():
		return
	var line_value: Variant = current_lines[line_index]
	if not (line_value is Dictionary):
		return
	var choices_value: Variant = (line_value as Dictionary).get("choices", [])
	if not (choices_value is Array):
		return
	var choices: Array = choices_value
	if choice_index < 0 or choice_index >= choices.size():
		return
	var selected_value: Variant = choices[choice_index]
	if not (selected_value is Dictionary):
		return
	var selected: Dictionary = selected_value
	var next_index: int = int(selected.get("next_line", line_index + 1))
	waiting_for_choice = false
	_present_line(next_index)


func _present_line(target_index: int) -> void:
	waiting_for_choice = false
	if target_index < 0 or target_index >= current_lines.size():
		_finish()
		return

	line_index = target_index
	var line_value: Variant = current_lines[line_index]
	if not (line_value is Dictionary):
		push_warning("StoryDialogueManager: battuta non valida all'indice %d." % line_index)
		_present_line(line_index + 1)
		return

	var line: Dictionary = line_value
	line_presented.emit(current_mission_id, line, line_index)
	var choices_value: Variant = line.get("choices", [])
	if choices_value is Array and not (choices_value as Array).is_empty():
		waiting_for_choice = true
		choices_presented.emit(current_mission_id, choices_value as Array)


func _finish() -> void:
	var finished_id: String = current_mission_id
	current_mission_id = ""
	current_dialogue.clear()
	current_lines.clear()
	line_index = -1
	waiting_for_choice = false
	dialogue_finished.emit(finished_id)


func cancel_dialogue() -> void:
	current_mission_id = ""
	current_dialogue.clear()
	current_lines.clear()
	line_index = -1
	waiting_for_choice = false
