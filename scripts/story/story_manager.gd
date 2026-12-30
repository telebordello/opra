extends Node

## Punto d'accesso unico per missioni, eventi, dialoghi e salvataggi narrativi.
signal story_event_reported(event_id: String, amount: int)
signal story_progress_changed

const SAVE_VERSION: int = 5

# Missione zero del tutorial: ID canonico nei capitoli JSON.
const STORY_MISSION_PULIZIARI: String = "puliziari"


var mission_manager: StoryMissionManager
var dialogue_manager: StoryDialogueManager
var event_manager: StoryEventManager
var save_manager: StorySaveManager
var story_flags: Dictionary = {}
var pending_dialogue_missions: Dictionary = {}
var _loading_progress: bool = false
var pending_game_state: Dictionary = {}
var pending_intro: bool = false
var _progress_batch_depth: int = 0
var _dialogue_locked: bool = false
var _dialogue_lock_before: bool = false

# --- Deleghe per il menu terminale (da "opra test") ---------------------------
# Il terminale legge StoryManager.missions / active_missions /
# completed_missions e chiama current_story_mission(), debug_catalog() e
# launch_debug(): nel sorgente stavano sul manager, qui sono deleghe dirette
# a mission_manager (nessuna logica duplicata).

var missions: Dictionary:
	get:
		if mission_manager != null:
			return mission_manager.missions
		return {}

var active_missions: Array[String]:
	get:
		if mission_manager != null:
			return mission_manager.active_missions
		var empty_active: Array[String] = []
		return empty_active

var completed_missions: Array[String]:
	get:
		if mission_manager != null:
			return mission_manager.completed_missions
		var empty_completed: Array[String] = []
		return empty_completed


func current_story_mission() -> String:
	if mission_manager != null:
		return mission_manager.current_story_mission()
	return ""


func debug_catalog() -> Array[Dictionary]:
	if mission_manager != null:
		return mission_manager.debug_catalog()
	return []


func launch_debug(mission_id: String) -> bool:
	if mission_manager != null:
		return mission_manager.launch_debug(mission_id)
	return false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mission_manager = StoryMissionManager.new()
	dialogue_manager = StoryDialogueManager.new()
	event_manager = StoryEventManager.new()
	save_manager = StorySaveManager.new()
	for manager: Node in [mission_manager, dialogue_manager, event_manager, save_manager]:
		add_child(manager)

	mission_manager.setup(self)
	event_manager.event_reported.connect(_on_event_reported)
	mission_manager.mission_state_changed.connect(_on_mission_state_changed)
	mission_manager.mission_completed.connect(_on_story_mission_completed)
	mission_manager.mission_progress_changed.connect(_on_story_mission_progress_changed)
	dialogue_manager.line_presented.connect(_on_dialogue_line_presented)
	dialogue_manager.choices_presented.connect(_on_dialogue_choices_presented)
	dialogue_manager.dialogue_finished.connect(_on_dialogue_finished)

	load_progress()


func has_saved_progress() -> bool:
	if save_manager == null:
		return false
	if save_manager.slot_exists(save_manager.get_active_slot()):
		return true
	# Se manca active_save.cfg, gli slot esistenti restano comunque recuperabili.
	if not save_manager.list_slots().is_empty():
		return true
	return false


func start_new_game() -> void:
	# Nessuno slot attivo: il reset non deve sovrascrivere il salvataggio precedente.
	# Lo slot nuovo viene creato (e reso attivo) da create_save_slot().
	save_manager.clear_active_slot()
	reset_progress()
	# Il prologo precede l'attivazione di Puliziari; poi il framework usa il normale ciclo della missione.
	pending_intro = true
	save_progress()


# Consuma il flag una volta sola: la scena principale lo legge appena parte.
func take_pending_intro() -> bool:
	var value := pending_intro
	pending_intro = false
	return value


# Game Over: si riparte dall'ultimo salvataggio dello slot attivo (non si cancella nulla).
func restart_from_save() -> bool:
	# Un Game Over non deve mai trasformarsi silenziosamente in una nuova partita.
	if not has_saved_progress():
		push_warning("StoryManager: nessun salvataggio recuperabile per il riavvio.")
		return false
	return load_progress()


func report_event(event_id: String, amount: int = 1) -> void:
	if event_id.is_empty() or amount <= 0:
		return
	_progress_batch_depth += 1
	event_manager.report_event(event_id, amount)
	mission_manager.report_event(event_id, amount)
	_progress_batch_depth -= 1
	if _progress_batch_depth == 0 and not _loading_progress:
		save_progress()


func _on_mission_state_changed(_mission_id: String, state: String) -> void:
	story_progress_changed.emit()
	# Il completamento genera subito un evento di progressione: verra' salvato
	# dal batch di report_event, evitando due scritture consecutive.
	if state != "completed" and not _loading_progress and _progress_batch_depth == 0:
		save_progress()


func _on_story_mission_completed(_mission_id: String) -> void:
	# HUD e diari si aggiornano tramite story_progress_changed.
	story_progress_changed.emit()


func _on_story_mission_progress_changed(_mission_id: String, _objective_id: String, _progress: int, _target: int) -> void:
	if not _loading_progress and _progress_batch_depth == 0:
		save_progress()


func _on_event_reported(event_id: String, amount: int) -> void:
	story_event_reported.emit(event_id, amount)
	mission_manager.refresh_unlocks()
	story_progress_changed.emit()
	if not _loading_progress and _progress_batch_depth == 0:
		save_progress()


func begin_mission_sequence(mission_id: String) -> void:
	if not mission_manager.missions.has(mission_id):
		return
	var data: Dictionary = mission_manager.missions[mission_id]

	var dialogue_value: Variant = data.get("dialogue", {})
	var dialogue: Dictionary = dialogue_value if dialogue_value is Dictionary else {}
	var dialogue_file_value: Variant = data.get("dialogue_file", null)
	var dialogue_file: String = str(dialogue_file_value) if dialogue_file_value != null else ""
	var has_dialogue: bool = not dialogue.is_empty() or not dialogue_file.is_empty()
	if str(data.get("dialogue_trigger", "start")) == "manual":
		has_dialogue = false

	if has_dialogue:
		start_mission_dialogue(mission_id)


func start_mission_dialogue(mission_id: String) -> bool:
	if not mission_manager.missions.has(mission_id):
		return false
	var data: Dictionary = mission_manager.missions[mission_id]
	var dialogue_value: Variant = data.get("dialogue", {})
	var dialogue: Dictionary = dialogue_value.duplicate(true) if dialogue_value is Dictionary else {}
	var dialogue_file_value: Variant = data.get("dialogue_file", null)
	var dialogue_file: String = str(dialogue_file_value) if dialogue_file_value != null else ""

	if dialogue.is_empty() and not dialogue_file.is_empty():
		var path: String = dialogue_file if dialogue_file.begins_with("res://") else "res://story/dialogues/" + dialogue_file
		if not FileAccess.file_exists(path):
			push_warning("StoryManager: dialogo non trovato: " + path)
			return false
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			push_warning("StoryManager: impossibile aprire il dialogo: " + path)
			return false
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if not (parsed is Dictionary):
			push_warning("StoryManager: JSON dialogo non valido: " + path)
			return false
		dialogue = parsed

	_lock_for_dialogue()
	if not dialogue_manager.start_dialogue(mission_id, dialogue):
		_release_dialogue_lock()
		return false
	return true


# Un dialogo di missione impegna il giocatore come una vera conversazione:
# movimento e interazioni restano bloccati finché il dialogo non finisce.
func _lock_for_dialogue() -> void:
	if _dialogue_locked:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null:
		return
	_dialogue_locked = true
	_dialogue_lock_before = p.story_movement_locked
	p.story_movement_locked = true


func _release_dialogue_lock() -> void:
	if not _dialogue_locked:
		return
	_dialogue_locked = false
	var p := get_tree().get_first_node_in_group("player") as Player
	if p != null:
		p.story_movement_locked = _dialogue_lock_before


# --- Presentazione dialoghi JSON sul DialogueBox unico ---------------------
# Il manager guida battute e scelte; qui vive solo il ponte verso lo schermo
# e l'avanzamento con F (riga in scrittura -> la completa, poi avanza).

func _on_dialogue_line_presented(_mission_id: String, line: Dictionary, _line_index: int) -> void:
	var box := DialogueBox.get_box(self)
	box.present(str(line.get("speaker", "")), str(line.get("text", "")))


func _on_dialogue_choices_presented(_mission_id: String, choices: Array) -> void:
	var opts: Array = []
	for c in choices:
		if c is Dictionary:
			var choice: Dictionary = c
			opts.append(str(choice.get("text", choice.get("label", "..."))))
		else:
			opts.append(str(c))
	DialogueBox.get_box(self).set_choices(opts, func(choice_index: int) -> void: dialogue_manager.choose(choice_index))


func _on_dialogue_finished(_mission_id: String) -> void:
	_hide_dialogue_box()
	_release_dialogue_lock()


func _hide_dialogue_box() -> void:
	var box := get_tree().get_first_node_in_group("dialogue_box") as DialogueBox
	if box != null:
		box.hide_box()


func _unhandled_input(event: InputEvent) -> void:
	if dialogue_manager == null or dialogue_manager.current_mission_id.is_empty():
		return
	if not event.is_action_pressed("interact"):
		return
	var box := get_tree().get_first_node_in_group("dialogue_box") as DialogueBox
	if box != null and box.typing:
		box.complete_typing()
		return
	if not dialogue_manager.waiting_for_choice:
		dialogue_manager.advance()


func set_story_flag(flag_id: String, value: bool = true) -> void:
	if flag_id.is_empty():
		return
	story_flags[flag_id] = value
	mission_manager.refresh_unlocks()
	story_progress_changed.emit()
	save_progress()


# Ultimo salvataggio su disco, usato solo per evitare di azzerare i progressi.
func _stored_payload() -> Dictionary:
	if save_manager == null:
		return {}
	var active: int = save_manager.get_active_slot()
	return save_manager.load_slot(active) if active >= 0 else {}


func _build_save_data() -> Dictionary:
	# Nel menu non esiste ancora il nodo World: conserva lo stato differito
	# caricato da un vecchio salvataggio finché non viene creata la nuova scena.
	var game_state: Dictionary = pending_game_state.duplicate(true)
	var world := get_tree().get_first_node_in_group("game_world")
	if is_instance_valid(world) and world.has_method("capture_save_state"):
		game_state = world.capture_save_state()
	elif game_state.is_empty():
		# Fuori dalla scena di gioco (Game Over, menu) non c'e' uno stato da catturare:
		# conserva quello gia' salvato, altrimenti posizione/inventario andrebbero persi.
		game_state = _stored_game_state()
	var missions := mission_manager.to_dict()
	var stored_missions: Variant = _stored_payload().get("missions", {})
	if stored_missions is Dictionary:
		# Unione non distruttiva: un salvataggio non deve MAI perdere una missione
		# completata solo perche' in memoria la lista e' piu' corta.
		for key in ["completed_missions", "active_missions"]:
			var current_value: Variant = missions.get(key, [])
			var stored_value: Variant = stored_missions.get(key, [])
			var merged: Array = (current_value as Array).duplicate() if current_value is Array else []
			if stored_value is Array:
				for item in (stored_value as Array):
					var saved_id := str(item)
					var canonical := mission_manager._canonical_mission_id(saved_id)
					var mission_id := canonical if not canonical.is_empty() else saved_id
					# Salta gli id legacy ormai migrati: non devono rispuntare nei salvataggi.
					if not canonical.is_empty() and canonical != saved_id:
						continue
					if not merged.has(mission_id):
						merged.append(mission_id)
			missions[key] = merged
		var completed_now: Array = missions.get("completed_missions", [])
		var active_now: Array = missions.get("active_missions", [])
		var still_active: Array = []
		for item in active_now:
			if not completed_now.has(item):
				still_active.append(item)
		missions["active_missions"] = still_active
	return {
		"version": SAVE_VERSION,
		"missions": missions,
		"events": event_manager.to_dict(),
		"flags": story_flags.duplicate(true),
		"game_state": game_state
	}


func _stored_game_state() -> Dictionary:
	if save_manager == null:
		return {}
	var active_slot: int = save_manager.get_active_slot()
	if active_slot < 0:
		return {}
	var stored: Dictionary = save_manager.load_slot(active_slot)
	var value: Variant = stored.get("game_state", {})
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


func take_pending_game_state() -> Dictionary:
	var result := pending_game_state.duplicate(true)
	pending_game_state.clear()
	return result


func save_progress() -> bool:
	# Mappa test (debug): sessione volatile, mai scrivere negli slot normali.
	var cur := get_tree().current_scene
	if cur != null and cur.scene_file_path == GamePaths.SCENE_TEST_MAP:
		return false
	if save_manager == null or mission_manager == null or event_manager == null:
		return false
	var active_slot: int = save_manager.get_active_slot()
	if active_slot >= 0:
		# Non ripiegare sul file legacy: uno slot mancante/corrotto non deve
		# sovrascrivere o mescolare i dati di un'altra partita.
		if not save_manager.slot_exists(active_slot):
			push_warning("StoryManager: slot attivo non disponibile; salvataggio annullato.")
			return false
		return save_manager.save_slot(active_slot, _build_save_data())
	# Nessuno slot attivo (menu prima della creazione): niente salvataggio globale
	# legacy, gli slot sono l'unico formato.
	return false


func create_save_slot(slot_name: String) -> int:
	if save_manager == null:
		return -1
	var used: Array[bool] = []
	used.resize(StorySaveManager.MAX_SLOTS)
	for entry: Dictionary in save_manager.list_slots():
		var id: int = int(entry.get("id", -1))
		if id >= 0 and id < used.size():
			used[id] = true
	for slot_id in range(used.size()):
		if not used[slot_id] and save_manager.create_slot(slot_id, slot_name, _build_save_data()):
			return slot_id
	return -1


func save_to_slot(slot_id: int) -> bool:
	return save_manager != null and save_manager.save_slot(slot_id, _build_save_data())


func load_from_slot(slot_id: int) -> bool:
	if save_manager == null:
		return false
	var data: Dictionary = save_manager.load_slot(slot_id)
	if data.is_empty():
		return false
	_apply_save_data(data)
	save_manager.set_active_slot(slot_id)
	return true


func delete_save_slot(slot_id: int) -> bool:
	return save_manager != null and save_manager.delete_slot(slot_id)


func get_save_slots() -> Array[Dictionary]:
	return save_manager.list_slots() if save_manager != null else []


func load_progress() -> bool:
	pending_intro = false
	var active_slot: int = save_manager.get_active_slot()
	var data: Dictionary = {}
	var loaded_slot: int = -1

	# Prima prova lo slot attivo. Se il file di configurazione e' mancante o
	# punta a uno slot ormai vuoto, recupera il salvataggio valido piu' recente.
	if active_slot >= 0:
		data = save_manager.load_slot(active_slot)
		if not data.is_empty():
			loaded_slot = active_slot

	if data.is_empty():
		var fallback_slot: int = save_manager.get_latest_slot_id(active_slot)
		if fallback_slot >= 0:
			data = save_manager.load_slot(fallback_slot)
			if not data.is_empty():
				loaded_slot = fallback_slot
				push_warning("StoryManager: recuperato lo slot %d come ultimo salvataggio valido." % fallback_slot)

	if data.is_empty():
		return false

	_apply_save_data(data)
	if loaded_slot >= 0:
		save_manager.set_active_slot(loaded_slot)

	return true


# Ultima rete di sicurezza: un salvataggio corrotto (posizioni impazzite, NaN,
# campi mancanti) non deve mai propagarsi al mondo ne' essere riscritto tale quale.
func _sanitize_game_state(value: Variant) -> Dictionary:
	var out: Dictionary = (value as Dictionary).duplicate(true) if value is Dictionary else {}
	var player_value: Variant = out.get("player", {})
	if player_value is Dictionary:
		var pd: Dictionary = player_value
		if not _valid_vector(pd.get("position", []), 5000.0, 200.0):
			var spawn := GameMap.SPAWN_LOCAL
			pd["position"] = [spawn.x, spawn.y, spawn.z]
		if not _valid_vector(pd.get("velocity", []), 500.0, 500.0):
			pd["velocity"] = [0.0, 0.0, 0.0]
		out["player"] = pd
	return out


func _valid_vector(value: Variant, limit_xz: float, limit_y: float) -> bool:
	if not (value is Array) or (value as Array).size() < 3:
		return false
	for i in range(3):
		var n := float((value as Array)[i])
		if absf(n) > 1.0e8 or absf(n) > (limit_y if i == 1 else limit_xz):
			return false
	return true


func _apply_save_data(data: Dictionary) -> void:
	_loading_progress = true
	pending_intro = false
	var version: int = int(data.get("version", 1))
	if version > SAVE_VERSION:
		push_warning("StoryManager: salvataggio versione %d piu' nuova del gioco (%d): provo a leggerlo comunque." % [version, SAVE_VERSION])
	pending_game_state = _sanitize_game_state(data.get("game_state", {}))
	var missions_value: Variant = data.get("missions", null)
	if missions_value is Dictionary:
		mission_manager.restore_progress(missions_value)


	var events_value: Variant = data.get("events", {})
	if events_value is Dictionary:
		event_manager.restore(events_value)
	var flags_value: Variant = data.get("flags", {})
	story_flags = flags_value.duplicate(true) if flags_value is Dictionary else {}
	mission_manager.refresh_unlocks()
	_loading_progress = false
	story_progress_changed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_progress()


func delete_all_progress() -> bool:
	# Elimina il salvataggio narrativo e ripristina i gestori in memoria.
	if save_manager == null:
		return false
	_loading_progress = true
	reset_progress()
	_loading_progress = false
	save_manager.delete_all_slots()
	if PlayerStats != null and PlayerStats.has_method("delete_all_data"):
		PlayerStats.delete_all_data()
	story_progress_changed.emit()
	return save_manager.list_slots().is_empty()


func reset_progress() -> void:
	_loading_progress = true
	mission_manager.restore_progress({})
	event_manager.restore({})
	dialogue_manager.cancel_dialogue()
	_release_dialogue_lock()
	_hide_dialogue_box()
	story_flags.clear()
	pending_dialogue_missions.clear()
	pending_game_state.clear()
	pending_intro = false
	_loading_progress = false
	story_progress_changed.emit()
