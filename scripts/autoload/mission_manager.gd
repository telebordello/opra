extends Node

## Facciata di compatibilità per il vecchio gameplay.
## Lo stato canonico vive esclusivamente in StoryMissionManager.

signal mission_updated(mission: Mission)
signal mission_completed(mission: Mission)
## Progressione narrativa: notifiche per il diario e per l'HUD.
signal story_mission_advanced(mission_id: String)
signal story_mission_notice(text: String)

var missions: Array[Mission] = []
var _story: StoryMissionManager


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func bind_story_manager(story_manager: StoryMissionManager) -> void:
	if _story == story_manager:
		refresh_missions()
		return
	if _story != null:
		if _story.mission_state_changed.is_connected(_on_story_changed):
			_story.mission_state_changed.disconnect(_on_story_changed)
		if _story.mission_progress_changed.is_connected(_on_story_progress):
			_story.mission_progress_changed.disconnect(_on_story_progress)
		if _story.mission_completed.is_connected(_on_story_completed):
			_story.mission_completed.disconnect(_on_story_completed)
	_story = story_manager
	if _story == null:
		return
	_story.mission_state_changed.connect(_on_story_changed)
	_story.mission_progress_changed.connect(_on_story_progress)
	_story.mission_completed.connect(_on_story_completed)
	refresh_missions()


func _on_story_changed(_mission_id: String, _state: String) -> void:
	refresh_missions()


func _on_story_progress(_mission_id: String, _objective_id: String, _progress: int, _target: int) -> void:
	refresh_missions()


func _on_story_completed(mission_id: String) -> void:
	refresh_missions()
	var completed := _find_projection(mission_id)
	if completed != null:
		mission_completed.emit(completed)


func refresh_missions() -> void:
	missions.clear()
	if _story == null:
		return
	for key: Variant in _story.missions.keys():
		var story_id := str(key)
		var data_value: Variant = _story.missions.get(story_id, {})
		if not (data_value is Dictionary):
			continue
		var data: Dictionary = data_value
		var gameplay_id := str(data.get("gameplay_mission_id", ""))
		if gameplay_id.is_empty():
			continue
		var state := str(_story.mission_states.get(story_id, "locked"))
		if state != "active" and state != "completed":
			continue
		var mission := Mission.new(
			StringName(gameplay_id),
			tr(str(data.get("title", gameplay_id))),
			tr(str(data.get("summary", "")))
		)
		var definitions: Variant = data.get("objectives", [])
		var progress_value: Variant = _story.objective_progress.get(story_id, {})
		var progress: Dictionary = progress_value if progress_value is Dictionary else {}
		if definitions is Array:
			for objective_value: Variant in definitions:
				if not (objective_value is Dictionary):
					continue
				var objective: Dictionary = objective_value
				var objective_id := str(objective.get("id", objective.get("event", "")))
				var event_id := str(objective.get("event", ""))
				var target := maxi(1, int(objective.get("target", 1)))
				mission.add_objective(
					StringName(event_id),
					tr(str(objective.get("description", objective_id))),
					target
				)
				mission.objectives.back().progress = clampi(int(progress.get(objective_id, 0)), 0, target)
		if state == "completed":
			mission.state = Mission.State.COMPLETED
		missions.append(mission)
		mission_updated.emit(mission)


func _find_projection(story_id: String) -> Mission:
	if _story == null:
		return null
	var data_value: Variant = _story.missions.get(story_id, {})
	if not (data_value is Dictionary):
		return null
	var gameplay_id := str((data_value as Dictionary).get("gameplay_mission_id", ""))
	for mission: Mission in missions:
		if String(mission.id) == gameplay_id:
			return mission
	return null


## API legacy: ora inoltra al sistema narrativo, senza mantenere un secondo conteggio.
func report(event_type: StringName, amount: int = 1) -> void:
	if amount > 0 and not String(event_type).is_empty():
		StoryManager.report_event(String(event_type), amount)


func mark_mission_completed(mission_id: StringName) -> bool:
	if _story == null:
		return false
	var requested := String(mission_id)
	for key: Variant in _story.missions.keys():
		var story_id := str(key)
		var data_value: Variant = _story.missions.get(story_id, {})
		if not (data_value is Dictionary):
			continue
		var gameplay_id := str((data_value as Dictionary).get("gameplay_mission_id", story_id))
		if requested != story_id and requested != gameplay_id:
			continue
		_story.refresh_unlocks()
		return _story.complete_mission(story_id)
	return false


func is_mission_completed(mission_id: StringName) -> bool:
	if _story == null:
		return false
	var requested := String(mission_id)
	for key: Variant in _story.missions.keys():
		var story_id := str(key)
		var data_value: Variant = _story.missions.get(story_id, {})
		if not (data_value is Dictionary):
			continue
		var gameplay_id := str((data_value as Dictionary).get("gameplay_mission_id", story_id))
		if requested == story_id or requested == gameplay_id:
			return str(_story.mission_states.get(story_id, "locked")) == "completed"
	return false


## Metodi mantenuti per compatibilità con script e vecchi salvataggi.
func reset_missions() -> void:
	refresh_missions()


func to_dict() -> Dictionary:
	return {}


func restore_progress(_data: Dictionary) -> void:
	refresh_missions()


# --- Progressione narrativa ordinata ----------------------------------------
# Il catalogo canonicale resta in StoryMissionManager. Qui esponiamo una vista
# ordinata per capitolo/order e le azioni che il diario e i debug usano per
# avanzare: senza questo, le missioni "manual" non avevano alcuna via di
# completamento e la catena si fermava a Porco di Sandrine.

func get_story_catalog() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _story == null:
		return out
	for key: Variant in _story.missions.keys():
		var id := str(key)
		var value: Variant = _story.missions.get(id, {})
		if not (value is Dictionary):
			continue
		var data: Dictionary = value
		var chapter := str(data.get("chapter_id", ""))
		var chapter_order := 0
		var chapter_value: Variant = _story.chapters.get(chapter, {}) if _story.chapters.has(chapter) else {}
		if chapter_value is Dictionary:
			chapter_order = int((chapter_value as Dictionary).get("order", 0))
		out.append({
			"id": id,
			"title": tr(str(data.get("title", id))),
			"note": tr(str(data.get("note", ""))),
			"chapter": chapter,
			"chapter_order": chapter_order,
			"order": int(data.get("order", 0)),
			"state": str(_story.mission_states.get(id, "locked")),
			"completion_mode": str(data.get("completion_mode", "objectives")),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca := int(a.get("chapter_order", 0))
		var cb := int(b.get("chapter_order", 0))
		if ca != cb:
			return ca < cb
		return int(a.get("order", 0)) < int(b.get("order", 0))
	)
	return out


# Missione narrativa corrente: la prima attiva, altrimenti la prima sbloccata.
func current_story_mission() -> String:
	if _story == null:
		return ""
	for id: String in _story.active_missions:
		return id
	for entry: Dictionary in get_story_catalog():
		if str(entry.get("state", "")) == "available":
			return str(entry.get("id", ""))
	return ""


func start_story_mission(id: String) -> bool:
	if _story == null or not _story.missions.has(id):
		return false
	var state := str(_story.mission_states.get(id, "locked"))
	if state == "locked" and not _story.unlock_mission(id):
		return false
	state = str(_story.mission_states.get(id, "locked"))
	if state == "available":
		return _story.activate_mission(id)
	return state == "active"


func complete_story_mission(id: String, announce: bool = true) -> bool:
	if _story == null or not _story.missions.has(id):
		return false
	if not _story.complete_mission(id):
		return false
	_grant_rewards(id)
	if announce:
		var value: Variant = _story.missions.get(id, {})
		var data: Dictionary = value if value is Dictionary else {}
		story_mission_notice.emit("MISSIONE COMPLETATA: " + tr(str(data.get("title", id))).to_upper())
	return true


# Eroga i rewards dichiarati nei JSON (finora mai letti da nessun codice).
func _grant_rewards(id: String) -> void:
	var value: Variant = _story.missions.get(id, {})
	if not (value is Dictionary):
		return
	var rewards_value: Variant = (value as Dictionary).get("rewards", [])
	if not (rewards_value is Array):
		return
	for reward_value: Variant in rewards_value:
		if not (reward_value is Dictionary):
			continue
		var reward: Dictionary = reward_value
		var amount := absf(float(reward.get("amount", 0)))
		if amount <= 0.0:
			continue
		match str(reward.get("type", "")):
			"money":
				for node in get_tree().get_nodes_in_group("player"):
					if node is Player:
						(node as Player).money += amount
						break
				PlayerStats.add(&"money_earned", amount)
			"flag":
				StoryManager.set_story_flag(str(reward.get("id", "")), true)
			"item":
				Inventory.add(str(reward.get("id", "")), int(amount))


# Chiude la missione corrente e avvia la prima successiva secondo l'ordine
# dichiarato nei capitoli. Rende la progressione verificabile e ordinata.
func advance_story(from_id: String = "") -> String:
	if _story == null:
		return ""
	var id := from_id if not from_id.is_empty() else current_story_mission()
	if id.is_empty():
		return ""
	complete_story_mission(id, false)
	_story.refresh_unlocks()
	var catalog := get_story_catalog()
	var reached := false
	for entry: Dictionary in catalog:
		var next_id := str(entry.get("id", ""))
		if not reached:
			reached = next_id == id
			continue
		if next_id == id:
			continue
		if str(entry.get("state", "")) == "available":
			start_story_mission(next_id)
			var value: Variant = _story.missions.get(next_id, {})
			var data: Dictionary = value if value is Dictionary else {}
			story_mission_notice.emit("NUOVA MISSIONE: " + tr(str(data.get("title", next_id))).to_upper())
			story_mission_advanced.emit(next_id)
			return next_id
	return ""
