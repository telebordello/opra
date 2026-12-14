class_name StoryMissionManager
extends Node

signal mission_unlocked(mission_id: String)
signal mission_started(mission_id: String)
signal mission_completed(mission_id: String)
signal mission_state_changed(mission_id: String, state: String)
signal mission_progress_changed(mission_id: String, objective_id: String, progress: int, target: int)

const CHAPTER_DIR: String = "res://story/chapters"

var missions: Dictionary = {}
var chapter_order: Array[String] = []
var chapters: Dictionary = {}
var active_missions: Array[String] = []
var completed_missions: Array[String] = []
var mission_states: Dictionary = {}
var objective_progress: Dictionary = {}
var _story_manager: Node = null
var _mission_scripts: Dictionary = {}

func setup(story_manager: Node) -> void:
	_story_manager = story_manager
	load_chapters()


func _canonical_mission_id(saved_id: String) -> String:
	if missions.has(saved_id):
		return saved_id
	for mission_key: Variant in missions.keys():
		var mission_id := str(mission_key)
		var mission_data_value: Variant = missions.get(mission_id, {})
		if not (mission_data_value is Dictionary):
			continue
		var previous_ids_value: Variant = (mission_data_value as Dictionary).get("previous_ids", [])
		if previous_ids_value is Array and (previous_ids_value as Array).has(saved_id):
			return mission_id
	return ""


func load_chapters() -> void:
	missions.clear()
	chapter_order.clear()
	chapters.clear()
	mission_states.clear()
	objective_progress.clear()

	var directory: DirAccess = DirAccess.open(CHAPTER_DIR)
	if directory == null:
		push_error("StoryMissionManager: directory capitoli non trovata: " + CHAPTER_DIR)
		return

	var file_names: Array[String] = []
	directory.list_dir_begin()
	var file_name: String = directory.get_next()
	while not file_name.is_empty():
		if not directory.current_is_dir() and file_name.ends_with(".json"):
			file_names.append(file_name)
		file_name = directory.get_next()
	directory.list_dir_end()
	file_names.sort()

	for chapter_file_name: String in file_names:
		var path: String = CHAPTER_DIR.path_join(chapter_file_name)
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			push_warning("StoryMissionManager: impossibile leggere " + path)
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if not (parsed is Dictionary):
			push_warning("StoryMissionManager: JSON capitolo non valido: " + path)
			continue

		var chapter_data: Dictionary = parsed
		var chapter_id: String = str(chapter_data.get("id", chapter_file_name.get_basename()))
		if chapter_id.is_empty():
			continue
		chapter_order.append(chapter_id)
		chapters[chapter_id] = chapter_data.duplicate(true)

		var missions_value: Variant = chapter_data.get("missions", [])
		if not (missions_value is Array):
			continue
		var chapter_missions: Array = missions_value
		for mission_value: Variant in chapter_missions:
			if not (mission_value is Dictionary):
				continue
			var mission_data: Dictionary = (mission_value as Dictionary).duplicate(true)
			var mission_file_value: Variant = mission_data.get("file", null)
			if mission_file_value != null:
				var mission_file_path: String = str(mission_file_value)
				if not mission_file_path.begins_with("res://"):
					mission_file_path = "res://story/" + mission_file_path
				var mission_file: FileAccess = FileAccess.open(mission_file_path, FileAccess.READ)
				if mission_file == null:
					push_warning("StoryMissionManager: file missione non trovato: " + mission_file_path)
					continue
				var mission_parsed: Variant = JSON.parse_string(mission_file.get_as_text())
				mission_file.close()
				if not (mission_parsed is Dictionary):
					push_warning("StoryMissionManager: JSON missione non valido: " + mission_file_path)
					continue
				mission_data = (mission_parsed as Dictionary).duplicate(true)
				if not mission_data.has("order"):
					mission_data["order"] = int(mission_value.get("order", 0))
			var mission_id: String = str(mission_data.get("id", mission_value.get("id", "")))
			if mission_id.is_empty():
				continue
			if missions.has(mission_id):
				push_warning("StoryMissionManager: ID missione duplicato: " + mission_id)
				continue
			var entry: Dictionary = mission_data.duplicate(true)
			entry["chapter_id"] = chapter_id
			missions[mission_id] = entry
			mission_states[mission_id] = "locked"
			objective_progress[mission_id] = {}

	_validate_catalog()
	refresh_unlocks()

func _validate_catalog() -> void:
	for mission_key: Variant in missions.keys():
		var mission_id := str(mission_key)
		var data_value: Variant = missions.get(mission_id, {})
		if not (data_value is Dictionary):
			continue
		var data: Dictionary = data_value
		var objectives_value: Variant = data.get("objectives", [])
		var objective_ids: Dictionary = {}
		if objectives_value is Array:
			for objective_value: Variant in objectives_value:
				if not (objective_value is Dictionary):
					push_warning("StoryMissionManager: obiettivo non valido in %s." % mission_id)
					continue
				var objective: Dictionary = objective_value
				var objective_id := str(objective.get("id", objective.get("event", "")))
				var event_id := str(objective.get("event", ""))
				if objective_id.is_empty() or event_id.is_empty():
					push_warning("StoryMissionManager: obiettivo senza id/evento in %s." % mission_id)
				elif objective_ids.has(objective_id):
					push_warning("StoryMissionManager: ID obiettivo duplicato %s in %s." % [objective_id, mission_id])
				objective_ids[objective_id] = true
				if int(objective.get("target", 1)) <= 0:
					push_warning("StoryMissionManager: target non positivo per %s/%s." % [mission_id, objective_id])
		var objective_mode := str(data.get("objective_mode", "all"))
		if objective_mode != "all" and objective_mode != "any":
			push_warning("StoryMissionManager: objective_mode non valido in %s." % mission_id)
		var completion_mode := str(data.get("completion_mode", "objectives"))
		if completion_mode != "objectives" and completion_mode != "manual" and completion_mode != "director":
			push_warning("StoryMissionManager: completion_mode non valido in %s." % mission_id)
		_validate_condition_references(data.get("prerequisites", null), mission_id)


func _validate_condition_references(condition: Variant, owner_id: String) -> void:
	if not (condition is Dictionary):
		return
	var data: Dictionary = condition
	if data.has("mission_completed"):
		var required_id := str(data.get("mission_completed", ""))
		if not missions.has(required_id):
			push_warning("StoryMissionManager: %s richiede la missione inesistente %s." % [owner_id, required_id])
	for key in ["all", "any"]:
		var children: Variant = data.get(key, [])
		if children is Array:
			for child: Variant in children:
				_validate_condition_references(child, owner_id)


# Uno script per missione, caricato dal campo "script" del JSON.
func _script_for(mission_id: String) -> StoryMissionScript:
	if _mission_scripts.has(mission_id):
		return _mission_scripts[mission_id]
	var data: Dictionary = missions.get(mission_id, {}) as Dictionary
	var script_path := str(data.get("script", ""))
	if script_path.is_empty() or not ResourceLoader.exists(script_path):
		return null
	var script_instance = load(script_path).new()
	if not (script_instance is StoryMissionScript):
		return null
	script_instance.setup(mission_id)
	_mission_scripts[mission_id] = script_instance
	return script_instance


func _context() -> Dictionary:
	var tree := get_tree()
	var player: Node = null
	if tree != null:
		var players: Array[Node] = tree.get_nodes_in_group("player")
		if not players.is_empty():
			player = players[0]
	return {"player": player, "manager": self, "story": _story_manager}


# Lancio da "Stigli Debug": qualsiasi missione, anche gia' completata.
func launch_debug(mission_id: String) -> bool:
	if not missions.has(mission_id):
		return false
	var state := str(mission_states.get(mission_id, "locked"))
	if state == "locked":
		unlock_mission(mission_id)
		state = str(mission_states.get(mission_id, "locked"))
	if state == "active" or state == "completed":
		var script_instance := _script_for(mission_id)
		if script_instance != null:
			script_instance.on_interrupt(_context())
		active_missions.erase(mission_id)
		completed_missions.erase(mission_id)
		mission_states[mission_id] = "available"
	return activate_mission(mission_id)


# Catalogo per il menu debug: capitoli -> missioni, nell'ordine del framework.
func debug_catalog() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for chapter_id: String in chapter_order:
		var chapter: Dictionary = chapters.get(chapter_id, {}) as Dictionary
		var entries: Array[Dictionary] = []
		for mission_key: Variant in missions.keys():
			var mission_data: Dictionary = missions.get(mission_key, {}) as Dictionary
			if str(mission_data.get("chapter_id", "")) != chapter_id:
				continue
			if not bool(mission_data.get("debug_launch", false)):
				continue
			entries.append({
				"id": str(mission_key),
				"title": str(mission_data.get("title", str(mission_key))),
				"order": int(mission_data.get("order", 0)),
				"block": int(mission_data.get("block", 0)),
				"type": str(mission_data.get("type", "obiettivo")),
				"state": str(mission_states.get(str(mission_key), "locked"))
			})
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["order"]) < int(b["order"]))
		out.append({
			"id": chapter_id,
			"title": str(chapter.get("title", chapter_id)),
			"unassigned": bool(chapter.get("unassigned", false)),
			"missions": entries
		})
	return out


# Una sola missione attiva alla volta: le missioni non si sovrappongono.
# Se ce n'e' gia' una attiva, la nuova non parte (false) e il giocatore deve
# prima completare quella in corso.
func activate_mission(mission_id: String) -> bool:
	if not missions.has(mission_id):
		return false
	if str(mission_states.get(mission_id, "locked")) != "available":
		return false
	if completed_missions.has(mission_id) or active_missions.has(mission_id):
		return false
	# Blocca l'attivazione se un'altra missione e' gia' attiva: niente sovrapposizioni.
	for other: String in active_missions.duplicate():
		if other != mission_id:
			push_warning("MissionManager: '%s' non puo' partire: '%s' e' gia' attiva." % [mission_id, other])
			return false

	active_missions.append(mission_id)
	mission_states[mission_id] = "active"
	mission_started.emit(mission_id)
	mission_state_changed.emit(mission_id, "active")
	var mission_data: Dictionary = missions.get(mission_id, {}) as Dictionary
	var script_instance := _script_for(mission_id)
	if script_instance != null:
		script_instance.on_start(_context())
	# Le missioni "use_script_flow" (Lo Sbaratto) sono gestite solo dal proprio script.
	if is_instance_valid(_story_manager) and not bool(mission_data.get("use_script_flow", false)):
		_story_manager.call("begin_mission_sequence", mission_id)
	return true

func report_event(event_id: String, amount: int = 1) -> void:
	if event_id.is_empty() or amount <= 0:
		return

	var active_copy: Array[String] = active_missions.duplicate()
	for mission_id: String in active_copy:
		var mission_value: Variant = missions.get(mission_id, {})
		if not (mission_value is Dictionary):
			continue
		var mission_data: Dictionary = mission_value
		# Anche le missioni chiuse dal director (es. Puliziari) devono aggiornare i
		# contatori: sono gli obiettivi che il giocatore vede sulla HUD e nel diario.
		# Solo quelle a completamento "objectives" pero' si chiudono da sole.
		var completion_mode := str(mission_data.get("completion_mode", "objectives"))
		var objectives_value: Variant = mission_data.get("objectives", [])
		if not (objectives_value is Array):
			continue
		var objectives: Array = objectives_value
		if objectives.is_empty():
			continue

		var progress_value: Variant = objective_progress.get(mission_id, {})
		var progress: Dictionary = progress_value if progress_value is Dictionary else {}
		var changed: bool = false
		for objective_value: Variant in objectives:
			if not (objective_value is Dictionary):
				continue
			var objective: Dictionary = objective_value
			if str(objective.get("event", "")) != event_id:
				continue
			var objective_id: String = str(objective.get("id", event_id))
			var target: int = maxi(1, int(objective.get("target", 1)))
			var current: int = int(progress.get(objective_id, 0))
			if current >= target:
				continue
			current = mini(current + amount, target)
			progress[objective_id] = current
			mission_progress_changed.emit(mission_id, objective_id, current, target)
			changed = true

		objective_progress[mission_id] = progress
		# Controlla sempre: un salvataggio puo' avere obiettivi gia' pieni con la
		# missione ancora attiva (interruzione/crash). Senza questo controllo
		# resterebbe bloccata per sempre perche' "changed" e' false.
		if completion_mode == "objectives" and _objectives_complete(mission_data, progress):
			complete_mission(mission_id)

func _objectives_complete(mission_data: Dictionary, progress: Dictionary) -> bool:
	var objectives_value: Variant = mission_data.get("objectives", [])
	if not (objectives_value is Array):
		return false
	var objectives: Array = objectives_value
	if objectives.is_empty():
		return false

	var mode: String = str(mission_data.get("objective_mode", "all"))
	var valid_count: int = 0
	var completed_count: int = 0
	for objective_value: Variant in objectives:
		if not (objective_value is Dictionary):
			continue
		var objective: Dictionary = objective_value
		var objective_id: String = str(objective.get("id", objective.get("event", "")))
		var target: int = maxi(1, int(objective.get("target", 1)))
		valid_count += 1
		if int(progress.get(objective_id, 0)) >= target:
			completed_count += 1
	if valid_count == 0:
		return false
	if mode == "any":
		return completed_count > 0
	return completed_count == valid_count

func unlock_mission(mission_id: String) -> bool:
	if not missions.has(mission_id) or completed_missions.has(mission_id):
		return false
	if str(mission_states.get(mission_id, "locked")) != "locked":
		return false
	mission_states[mission_id] = "available"
	mission_unlocked.emit(mission_id)
	mission_state_changed.emit(mission_id, "available")
	return true

func complete_mission(mission_id: String) -> bool:
	if not missions.has(mission_id) or completed_missions.has(mission_id):
		return false
	var current_state: String = str(mission_states.get(mission_id, "locked"))
	if current_state != "active" and current_state != "available":
		return false
	active_missions.erase(mission_id)
	completed_missions.append(mission_id)
	# Una missione completata da un sistema gameplay esterno deve risultare
	# completa anche nel diario: evita obiettivi narrativi rimasti a 4/5.
	var mission_data_value: Variant = missions.get(mission_id, {})
	if mission_data_value is Dictionary:
		var mission_data: Dictionary = mission_data_value
		var objectives_value: Variant = mission_data.get("objectives", [])
		if objectives_value is Array:
			var completed_progress: Dictionary = objective_progress.get(mission_id, {})
			for objective_value: Variant in objectives_value:
				if not (objective_value is Dictionary):
					continue
				var objective: Dictionary = objective_value
				var objective_id: String = str(objective.get("id", objective.get("event", "")))
				if not objective_id.is_empty():
					completed_progress[objective_id] = maxi(1, int(objective.get("target", 1)))
			objective_progress[mission_id] = completed_progress
	mission_states[mission_id] = "completed"
	var finished_script := _script_for(mission_id)
	if finished_script != null:
		finished_script.on_complete(_context())
	mission_completed.emit(mission_id)
	mission_state_changed.emit(mission_id, "completed")
	if is_instance_valid(_story_manager):
		_story_manager.call("report_event", "mission_completed:" + mission_id)
	refresh_unlocks()
	return true

func refresh_unlocks() -> void:
	var context: Dictionary = _condition_context()
	for mission_key: Variant in missions.keys():
		var mission_id: String = str(mission_key)
		if str(mission_states.get(mission_id, "locked")) != "locked":
			continue
		var mission_value: Variant = missions.get(mission_id, {})
		if not (mission_value is Dictionary):
			continue
		var mission_data: Dictionary = mission_value
		var requirements: Variant = mission_data.get("prerequisites", null)
		var has_requirements: bool = false
		if requirements is Dictionary:
			has_requirements = not (requirements as Dictionary).is_empty()
		var is_start_mission: bool = bool(mission_data.get("available_at_start", false))
		if (is_start_mission or has_requirements) and StoryConditionEvaluator.evaluate(requirements, context):
			mission_states[mission_id] = "available"
			mission_unlocked.emit(mission_id)
			mission_state_changed.emit(mission_id, "available")

func _condition_context() -> Dictionary:
	var event_ids: Array = []
	var flags: Dictionary = {}
	if is_instance_valid(_story_manager):
		var event_manager_value: Variant = _story_manager.get("event_manager")
		if event_manager_value is StoryEventManager:
			event_ids = (event_manager_value as StoryEventManager).get_event_ids()
		var flags_value: Variant = _story_manager.get("story_flags")
		if flags_value is Dictionary:
			flags = flags_value
	return {
		"events": event_ids,
		"completed_missions": completed_missions,
		"active_missions": active_missions,
		"flags": flags
	}

func get_missions_for_chapter(chapter_id: String) -> Array:
	var result: Array = []
	for mission_key: Variant in missions.keys():
		var mission_value: Variant = missions.get(mission_key, {})
		if not (mission_value is Dictionary):
			continue
		var mission_data: Dictionary = mission_value
		if str(mission_data.get("chapter_id", "")) == chapter_id:
			result.append(mission_data)
	result.sort_custom(_sort_missions)
	return result

func _sort_missions(first_value: Variant, second_value: Variant) -> bool:
	if not (first_value is Dictionary) or not (second_value is Dictionary):
		return false
	var first: Dictionary = first_value
	var second: Dictionary = second_value
	return int(first.get("order", 0)) < int(second.get("order", 0))

func to_dict() -> Dictionary:
	var scripts_state: Dictionary = {}
	for mission_id: String in _mission_scripts.keys():
		var script_instance: StoryMissionScript = _mission_scripts[mission_id]
		scripts_state[mission_id] = script_instance.serialize()
	return {
		"active_missions": active_missions.duplicate(),
		"completed_missions": completed_missions.duplicate(),
		"objective_progress": objective_progress.duplicate(true),
		"script_states": scripts_state
	}


func restore_progress(data: Dictionary) -> void:
	active_missions.clear()
	completed_missions.clear()

	var completed_value: Variant = data.get("completed_missions", [])
	if completed_value is Array:
		for item: Variant in completed_value:
			var saved_id := str(item)
			var canonical := _canonical_mission_id(saved_id)
			# Se la missione non e' piu' nei capitoli correnti, NON buttarla via:
			# verrebbe persa per sempre al primo salvataggio successivo.
			var mission_id := canonical if not canonical.is_empty() else saved_id
			if not mission_id.is_empty() and not completed_missions.has(mission_id):
				completed_missions.append(mission_id)

	var active_value: Variant = data.get("active_missions", [])
	if active_value is Array:
		for item: Variant in active_value:
			var saved_id := str(item)
			var canonical := _canonical_mission_id(saved_id)
			var mission_id := canonical if not canonical.is_empty() else saved_id
			if not mission_id.is_empty() and not completed_missions.has(mission_id) and not active_missions.has(mission_id):
				active_missions.append(mission_id)

	var progress_value: Variant = data.get("objective_progress", {})
	var restored_progress: Dictionary = progress_value.duplicate(true) if progress_value is Dictionary else {}
	objective_progress.clear()
	mission_states.clear()
	for mission_key: Variant in missions.keys():
		var mission_id: String = str(mission_key)
		var mission_value: Variant = missions.get(mission_id, {})
		var mission_data: Dictionary = mission_value if mission_value is Dictionary else {}
		var saved_value: Variant = restored_progress.get(mission_id, {})
		if not (saved_value is Dictionary) or (saved_value as Dictionary).is_empty():
			var previous_ids_value: Variant = mission_data.get("previous_ids", [])
			if previous_ids_value is Array:
				for previous_id_value: Variant in previous_ids_value:
					if restored_progress.has(str(previous_id_value)):
						saved_value = restored_progress[str(previous_id_value)]
						break
		var saved: Dictionary = saved_value if saved_value is Dictionary else {}
		var clean_progress: Dictionary = {}
		var objectives_value: Variant = mission_data.get("objectives", [])
		if objectives_value is Array:
			for objective_value: Variant in objectives_value:
				if not (objective_value is Dictionary):
					continue
				var objective: Dictionary = objective_value
				var objective_id: String = str(objective.get("id", objective.get("event", "")))
				if objective_id.is_empty():
					continue
				var target: int = maxi(1, int(objective.get("target", 1)))
				clean_progress[objective_id] = clampi(int(saved.get(objective_id, 0)), 0, target)
		objective_progress[mission_id] = clean_progress
		if completed_missions.has(mission_id):
			mission_states[mission_id] = "completed"
		elif active_missions.has(mission_id):
			mission_states[mission_id] = "active"
		else:
			mission_states[mission_id] = "locked"

	var scripts_value: Variant = data.get("script_states", {})
	if scripts_value is Dictionary:
		for mission_id: String in (scripts_value as Dictionary).keys():
			if not missions.has(mission_id):
				continue
			var script_instance := _script_for(mission_id)
			if script_instance != null:
				script_instance.restore((scripts_value as Dictionary).get(mission_id, {}))
	refresh_unlocks()
