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


func setup(w: Node3D, p: Player) -> void:
	world = w
	player = p
	add_to_group("story_mission_director")
	if is_instance_valid(player) and is_instance_valid(player.phone_ui):
		if not player.phone_ui.story_reminder_selected.is_connected(_on_phone_story_mission_requested):
			player.phone_ui.story_reminder_selected.connect(_on_phone_story_mission_requested)
	if is_instance_valid(player) and not player.waypoint_reached.is_connected(_on_waypoint_reached):
		player.waypoint_reached.connect(_on_waypoint_reached)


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
	var first := _first_mission_id()
	var manager := StoryManager.mission_manager
	var state := str(manager.mission_states.get(first, "locked"))
	if state == "locked":
		manager.unlock_mission(first)
	if is_instance_valid(player) and player.phone_ui != null and state != "active" and state != "completed":
		var data: Dictionary = manager.missions.get(first, {})
		player.phone_ui.prepare_story_reminder("MISSIONE: " + str(data.get("title", first)).to_upper())


func _on_phone_story_mission_requested() -> void:
	if not is_instance_valid(player):
		return
	var manager := StoryManager.mission_manager
	var first := _first_mission_id()
	if manager.mission_states.get(first, "locked") == "locked":
		manager.unlock_mission(first)
	manager.activate_mission(first)
	if is_instance_valid(player.phone_ui):
		player.phone_ui.clear_story_reminder()
	_offre_call_disponibile()


# Offre la chiamata della prima missione disponibile con un blocco "call"
# (es. Totò Matricer). Si chiama sia quando il giocatore seleziona il
# promemoria, sia quando una nuova missione viene sbloccata (cosi' la
# chiamata non resta appesa dopo che il prerequisito si e' soddisfatto).
func _offre_call_disponibile() -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.phone_ui):
		return
	var manager := StoryManager.mission_manager
	var call_id := ""
	for id: String in manager.missions.keys():
		var data: Dictionary = manager.missions.get(id, {}) as Dictionary
		if data.get("call") == null:
			continue
		var mission_state: String = str(manager.mission_states.get(id, "locked"))
		if mission_state == "available" or mission_state == "active":
			call_id = id
			break
	if call_id.is_empty():
		return
	var call := _mission_block(call_id, "call")
	var caption := str(call.get("caption", "CHIAMATA IN ARRIVO · TOTÒ MATRICER"))
	var caller := str(call.get("caller", "TOTÒ MATRICER"))
	var answer := str(call.get("answer_button", "RISPONDI"))
	player.phone_ui.offer_story_mission(caption, caller)
	if player.phone_ui.mission_offer_button != null:
		player.phone_ui.mission_offer_button.text = "▸  " + answer
		if not player.phone_ui.mission_offer_button.pressed.is_connected(_on_call_answered):
			player.phone_ui.mission_offer_button.pressed.connect(_on_call_answered)


func _on_call_answered() -> void:
	_call_answered = true
	if is_instance_valid(player) and player.phone_ui != null:
		player.phone_ui.clear_story_mission_offer()
	AudioDirector.play(GamePaths.SFX_PHONE_CALL_TOTO, 0.0, 1.0, 3)
	_place_waypoint()
	state_changed.emit()


func _place_waypoint() -> void:
	if not is_instance_valid(player):
		return
	var point := StoryWaypointPlanner.random_map_point(get_tree(), RandomNumberGenerator.new(), 6.0)
	player.set_waypoint(point)
	_waypoint_active = true
	state_changed.emit()


func _on_waypoint_reached(_position: Vector3) -> void:
	if not _waypoint_active:
		return
	_waypoint_active = false
	var manager := StoryManager.mission_manager
	# Completa l'obiettivo di Buonanotte Biscottino (raggiungi il punto del sogno).
	# Senza questo report la missione non si chiude mai e Puliziari (Totò Matricer)
	# resta bloccato per sempre perche' il suo prerequisito e' mission_completed:buonanotte_biscottino.
	StoryManager.report_event("waypoint_reached:buonanotte_biscottino")
	if manager.mission_states.get("buonanotte_biscottino", "locked") == "locked":
		manager.unlock_mission("buonanotte_biscottino")
	# Dopo il completamento di biscottino, Puliziari viene sbloccato da
	# refresh_unlocks(): offri subito la sua chiamata (Totò Matricer).
	_offre_call_disponibile()
	state_changed.emit()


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
		"waypoint_active": _waypoint_active
	}


func restore_save_state(data: Dictionary) -> void:
	_call_answered = bool(data.get("call_answered", false))
	_waypoint_active = bool(data.get("waypoint_active", false))
	state_changed.emit()
