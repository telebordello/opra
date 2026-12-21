class_name StoryDirector
extends Node

## Progressione narrativa essenziale, SENZA cutscene.
## Legge i dati da story/ e si limita a: promemoria/chiamata del telefono,
## segnaposto, sblocco delle missioni successive. La storia verra' riscritta
## quando verra' definito il nuovo flusso.

signal state_changed

var world: Node3D
var player: Player

var _call_answered := false
var _waypoint_active := false
var _call_mission_id := ""
var _offered_call_id := ""
var _reminder_mission_id := ""
var _waypoint_mission_id := ""


func setup(w: Node3D, p: Player) -> void:
	world = w
	player = p
	add_to_group("story_mission_director")
	if is_instance_valid(player) and is_instance_valid(player.phone_ui):
		if not player.phone_ui.story_reminder_selected.is_connected(_on_phone_story_mission_requested):
			player.phone_ui.story_reminder_selected.connect(_on_phone_story_mission_requested)
	if is_instance_valid(player) and not player.waypoint_reached.is_connected(_on_waypoint_reached):
		player.waypoint_reached.connect(_on_waypoint_reached)
	var manager := StoryManager.mission_manager
	if manager != null and not manager.mission_state_changed.is_connected(_on_mission_state_changed):
		manager.mission_state_changed.connect(_on_mission_state_changed)


# Prima missione del primo capitolo, letta dal catalogo (non scritta a mano).
func _first_mission_id() -> String:
	var catalog := StoryManager.mission_manager.debug_catalog()
	if catalog.is_empty():
		return "buonanotte_biscottino"
	var entries: Array = catalog[0].get("missions", [])
	if entries.is_empty():
		return "buonanotte_biscottino"
	return str(entries[0].get("id", "buonanotte_biscottino"))


func start_initial_story() -> void:
	if not is_instance_valid(player):
		return
	var manager := StoryManager.mission_manager
	var first := _first_mission_id()
	var state := str(manager.mission_states.get(first, "locked"))
	if state == "locked":
		manager.unlock_mission(first)
		state = str(manager.mission_states.get(first, "locked"))
	# La prima missione call-based non parte da sola: il director offre la
	# chiamata in arrivo, così la storia si apre col telefono che squilla.
	if state == "available" and _mission_block(first, "call").is_empty():
		manager.activate_mission(first)
	if is_instance_valid(player.phone_ui):
		player.phone_ui.clear_story_reminder()
	_refresh_guidance()


# Unico punto che decide cosa proporre al giocatore quando non ci sono
# missioni attive: prima la chiamata disponibile, poi il promemoria della
# prossima missione della catena.
func _refresh_guidance() -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.phone_ui):
		return
	var manager := StoryManager.mission_manager
	if manager == null:
		return
	if not manager.active_missions.is_empty():
		return

	var call_id := _find_call_mission(manager)
	if not call_id.is_empty():
		_call_mission_id = call_id
		_reminder_mission_id = ""
		player.phone_ui.clear_story_reminder()
		_offre_call_disponibile()
		state_changed.emit()
		return

	_call_mission_id = ""
	_offered_call_id = ""
	var next_id := _next_available_mission()
	if next_id.is_empty():
		_reminder_mission_id = ""
		player.phone_ui.clear_story_reminder()
		return
	if next_id == _reminder_mission_id:
		return
	_reminder_mission_id = next_id
	var data: Dictionary = manager.missions.get(next_id, {}) as Dictionary
	var title := str(data.get("title", next_id))
	player.phone_ui.clear_story_mission_offer()
	player.phone_ui.prepare_story_reminder("MISSIONE: " + title.to_upper())
	_notify("NUOVA MISSIONE: " + title.to_upper() + " — apri il telefono (P)", "story_reminder", false)
	state_changed.emit()


func _next_available_mission() -> String:
	for entry: Variant in StoryManager.mission_manager.get_story_catalog():
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		if str(item.get("state", "")) != "available":
			continue
		var id := str(item.get("id", ""))
		if _mission_block(id, "call").is_empty():
			return id
	return ""


func _find_call_mission(manager: StoryMissionManager) -> String:
	for entry: Variant in manager.get_story_catalog():
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry
		var id := str(item.get("id", ""))
		if str(item.get("state", "")) != "available":
			continue
		if not _mission_block(id, "call").is_empty():
			return id
	return ""


func _on_mission_state_changed(_mission_id: String, _state: String) -> void:
	_refresh_guidance()


func _on_phone_story_mission_requested() -> void:
	if not is_instance_valid(player):
		return
	var manager := StoryManager.mission_manager
	var target := _reminder_mission_id
	if target.is_empty() or str(manager.mission_states.get(target, "locked")) != "available":
		target = _next_available_mission()
	if target.is_empty():
		return
	# Se la prossima missione arriva da una chiamata, il tasto apre la chiamata.
	var call := _mission_block(target, "call")
	if not call.is_empty():
		_call_mission_id = target
		_offre_call_disponibile()
		return
	manager.activate_mission(target)
	_reminder_mission_id = ""
	if is_instance_valid(player.phone_ui):
		player.phone_ui.clear_story_reminder()
	_refresh_guidance()


# Offre la chiamata della prima missione disponibile con un blocco "call"
# (es. Totò Matricer). Il tasto del telefono risponde e avvia la missione.
func _offre_call_disponibile() -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.phone_ui):
		return
	var manager := StoryManager.mission_manager
	var call_id := _call_mission_id
	if call_id.is_empty() or str(manager.mission_states.get(call_id, "locked")) != "available":
		call_id = _find_call_mission(manager)
	if call_id.is_empty():
		return
	_call_mission_id = call_id
	var call := _mission_block(call_id, "call")
	var caption := str(call.get("caption", "CHIAMATA IN ARRIVO · TOTÒ MATRICER"))
	var caller := str(call.get("caller", "TOTÒ MATRICER"))
	var answer := str(call.get("answer_button", "RISPONDI"))
	if _offered_call_id == call_id:
		return
	_offered_call_id = call_id
	player.phone_ui.show_incoming_call(caller, caption, answer)
	Tutorial.hint_once("incoming_call", "Il telefono squilla: premi P per aprire e RISPONDI alla chiamata.", 6.0)
	if player.phone_ui.mission_offer_button != null:
		if not player.phone_ui.mission_offer_button.pressed.is_connected(_on_call_answered):
			player.phone_ui.mission_offer_button.pressed.connect(_on_call_answered)
	_notify(caption + " — apri il telefono (P)", "story_call", true)


func _on_call_answered() -> void:
	var manager := StoryManager.mission_manager
	var call_id := _offered_call_id if not _offered_call_id.is_empty() else _call_mission_id
	_call_answered = true
	if is_instance_valid(player) and player.phone_ui != null:
		player.phone_ui.clear_story_mission_offer()
	AudioDirector.play(_call_sfx(call_id), 0.0, 1.0, 3)
	_offered_call_id = ""
	if call_id.is_empty():
		return
	if str(manager.mission_states.get(call_id, "locked")) == "available":
		manager.activate_mission(call_id)
	_place_waypoint(call_id)
	state_changed.emit()


func _place_waypoint(mission_id: String) -> void:
	if not is_instance_valid(player):
		return
	var wp := _mission_block(mission_id, "waypoint")
	# Missioni il cui script gestisce il proprio segnaposto (set_waypoint):
	# il director non deve sovrascriverlo con un punto casuale.
	var mission_data: Dictionary = StoryManager.mission_manager.missions.get(mission_id, {}) as Dictionary
	if wp.is_empty() and StoryManager.mission_manager._has_waypoint_producer(mission_data):
		return
	var point := StoryWaypointPlanner.random_map_point(get_tree(), RandomNumberGenerator.new(), 6.0)
	if str(wp.get("mode", "")) == "random_map_point":
		point = StoryWaypointPlanner.random_map_point(get_tree(), RandomNumberGenerator.new(), float(wp.get("margin", 6.0)))
	elif wp.has("position"):
		var pos_value: Variant = wp.get("position")
		if pos_value is Array and (pos_value as Array).size() >= 3:
			point = Vector3(float(pos_value[0]), float(pos_value[1]), float(pos_value[2]))
	player.set_waypoint(StoryWaypointPlanner.snap_to_playable_floor(get_tree(), point))
	_waypoint_mission_id = mission_id
	_waypoint_active = true
	state_changed.emit()


func _on_waypoint_reached(_position: Vector3) -> void:
	if not _waypoint_active:
		return
	_waypoint_active = false
	var manager := StoryManager.mission_manager
	var mission_id := _waypoint_mission_id
	_waypoint_mission_id = ""
	if mission_id.is_empty():
		return
	var wp := _mission_block(mission_id, "waypoint")
	var event_id := str(wp.get("event_on_arrive", "waypoint_reached:" + mission_id))
	StoryManager.report_event(event_id)
	if str(manager.mission_states.get(mission_id, "locked")) == "locked":
		manager.unlock_mission(mission_id)
	_offre_call_disponibile()
	_refresh_guidance()
	state_changed.emit()


func _notify(text: String, id: String, blood: bool) -> void:
	if not is_inside_tree():
		return
	if blood:
		UIFeedback.notify_story(text, id)
	else:
		UIFeedback.notify(text, {"kind": "info", "duration": 3.2, "id": id})


# Suono della chiamata in arrivo, scelto dal blocco "call" della missione.
func _call_sfx(mission_id: String) -> String:
	match str(_mission_block(mission_id, "call").get("sfx", "")):
		"SFX_PHONE_TAP":
			return GamePaths.SFX_PHONE_TAP
		"SFX_PHONE_OPEN":
			return GamePaths.SFX_PHONE_OPEN
		_:
			# La suoneria dedicata di Totò può mancare: meglio un suono reale del silenzio.
			return GamePaths.SFX_PHONE_CALL_TOTO if ResourceLoader.exists(GamePaths.SFX_PHONE_CALL_TOTO) else GamePaths.SFX_PHONE_OPEN


func handle_player_death() -> bool:
	# Nessuna sequenza speciale: gestisce tutto Game Over.
	return false


func _mission_block(mission_id: String, key: String) -> Dictionary:
	var data: Dictionary = StoryManager.mission_manager.missions.get(mission_id, {}) as Dictionary
	var value: Variant = data.get(key, {})
	return value as Dictionary if value is Dictionary else {}


func capture_save_state() -> Dictionary:
	return {
		"call_answered": _call_answered,
		"waypoint_active": _waypoint_active,
		"waypoint_mission_id": _waypoint_mission_id
	}


func restore_save_state(data: Dictionary) -> void:
	_call_answered = bool(data.get("call_answered", false))
	_waypoint_active = bool(data.get("waypoint_active", false))
	_waypoint_mission_id = str(data.get("waypoint_mission_id", ""))
	# Le offerte non vengono salvate: se non c'e' una missione attiva, il
	# director ripropone chiamata o promemoria in base allo stato corrente.
	_offered_call_id = ""
	_reminder_mission_id = ""
	_refresh_guidance()
	state_changed.emit()
