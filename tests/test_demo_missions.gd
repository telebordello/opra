extends Node

# Test delle tre missioni demo del capitolo I: catalogo pulito, catena
# 1→2→3, eventi chiave e completamento.
# Uso: godot --headless --path . res://tests/test_demo_missions.tscn

const PLAYER_SCENE := "res://scenes/characters/player.tscn"
const CASE_FILE := "res://story/investigation/sandrine_case.json"
const M1 := "buonanotte_biscottino"
const M2 := "non_ti_ho_detto_niente"
const M3 := "porco_di_sandrine"

var _failed := 0
var _passed := 0
var _mm = null
var _player: Player = null


func _ready() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	# I test girano nella user dir reale: niente scritture sullo slot attivo
	# del giocatore, e le istruzioni del tutorial già mostrate vengono rimesse
	# com'erano prima (i test non devono consumare hint del giocatore).
	if StoryManager.save_manager != null:
		StoryManager.save_manager.clear_active_slot()
	var hints_before: Dictionary = Tutorial.hints_shown.duplicate(true)
	_mm = StoryManager.mission_manager
	_test_catalog()
	await _spawn_player()
	await _reset_world()
	await _test_mission_one()
	await _test_mission_two()
	await _test_mission_three()
	await _test_debug_chain()
	Tutorial.hints_shown = hints_before
	Tutorial.call("_save")
	print("Passed %d failed %d" % [_passed, _failed])
	print("Results: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("OK: ", label)
	else:
		_failed += 1
		push_error("FAIL: " + label)


func _state(id: String) -> String:
	return str((_mm.get("mission_states") as Dictionary).get(id, "?"))


func _progress(id: String, objective_id: String) -> int:
	var all_progress: Dictionary = _mm.get("objective_progress")
	var mission_progress: Dictionary = all_progress.get(id, {})
	return int(mission_progress.get(objective_id, 0))


func _test_catalog() -> void:
	var report: Array = _mm.call("validate_catalog_report")
	for line in report:
		print("CATALOG PROBLEM: ", line)
	_check(report.is_empty(), "catalogo missioni senza problemi")
	var missions: Dictionary = _mm.get("missions")
	# Ogni script dichiarato deve compilare e istanziarsi davvero.
	var broken: Array[String] = []
	for mission_key: Variant in missions.keys():
		var mission_data: Dictionary = missions[mission_key] as Dictionary
		var script_path := str(mission_data.get("script", ""))
		if script_path.is_empty():
			continue
		var script_res = load(script_path)
		if script_res == null or not (script_res.new() is StoryMissionScript):
			broken.append(str(mission_key))
	_check(broken.is_empty(), "tutti gli script di missione compilano e istanziano" + ("" if broken.is_empty() else " (rotti: " + ", ".join(broken) + ")"))
	_check(missions.has(M1) and missions.has(M2) and missions.has(M3), "tre missioni demo nel catalogo")
	_mm.call("restore_progress", {})
	_check(_state(M1) == "available", "missione 1 disponibile all'avvio")
	_check(_state(M2) == "locked", "missione 2 bloccata all'avvio")
	_check(_state(M3) == "locked", "missione 3 bloccata all'avvio")
	_check(str((missions[M2] as Dictionary).get("title", "")) == "Non ti ho detto niente", "titolo missione 2")


func _spawn_player() -> void:
	var packed := load(PLAYER_SCENE) as PackedScene
	_check(packed != null, "scena player caricabile")
	if packed == null:
		return
	_player = packed.instantiate() as Player
	add_child(_player)
	_player.global_position = Vector3(0.0, 0.5, 0.0)
	for i in 10:
		await get_tree().physics_frame
	_check(get_tree().get_first_node_in_group("player") == _player, "player reale nel gruppo player")


func _reset_world() -> void:
	_mm.call("restore_progress", {})
	Inventory.reset_to_defaults()
	StoryManager.story_flags.clear()
	var box := get_tree().get_first_node_in_group("dialogue_box") as DialogueBox
	if box != null:
		box.hide_box()
	await get_tree().process_frame


func _cleanup_mission_nodes() -> void:
	for child in get_children():
		if child is CoppolaPickup or child is BiscottinoApparition or child is GarageDoor or child is ComputerTerminal or child is SandrineInvestigationUI:
			child.queue_free()
	var box := get_tree().get_first_node_in_group("dialogue_box") as DialogueBox
	if box != null and DialogueBox.is_open:
		box.call("_close")
	await get_tree().process_frame


func _test_mission_one() -> void:
	_check(_mm.call("start_story_mission", M1), "missione 1 avviata")
	_check(_state(M1) == "active", "missione 1 attiva")
	var wp: Vector3 = _player.map_waypoint
	_player.global_position = Vector3(wp.x, 1.0, wp.z)
	for i in 3:
		await get_tree().physics_frame
	_check(_progress(M1, "reach_infanzia") == 1, "waypoint infanzia registrato")
	_check(await _close_next_dialogue(), "dialogo di Biscottino mostrato e chiuso")
	var pickup: CoppolaPickup = await _await_pickup(5.0)
	_check(pickup != null, "coppola comparsa a terra")
	if pickup != null:
		pickup.call("interact")
	_check(_progress(M1, "take_coppola") == 1, "evento coppola_taken")
	_check(_state(M1) == "completed", "missione 1 completata raccogliendo la coppola")
	_check(Inventory.has("coppola_biscottino"), "coppola in inventario")
	_check(bool(StoryManager.story_flags.get("biscottino_met", false)), "flag biscottino_met")
	await _cleanup_mission_nodes()


func _test_mission_two() -> void:
	_check(_state(M2) == "available", "missione 2 sbloccata dopo la 1")
	_check(_mm.call("start_story_mission", M2), "missione 2 avviata")
	var wp: Vector3 = _player.map_waypoint
	_player.global_position = Vector3(wp.x, 1.0, wp.z)
	for i in 3:
		await get_tree().physics_frame
	_check(_progress(M2, "reach_lupo") == 1, "waypoint Lupo registrato")
	for i in 3:
		_check(await _close_next_dialogue(), "dialogo incontro %d chiuso" % (i + 1))
	for i in 4:
		_mm.call("report_event", "kill", 1)
	_check(_progress(M2, "defeat_maonzesi") == 4, "4 Maonzesi sconfitti")
	for i in 3:
		_check(await _close_next_dialogue(), "dialogo post-rissa %d chiuso" % (i + 1))
	_mm.call("report_event", "vehicle_entered", 1)
	_check(_progress(M2, "take_ride") == 1, "auto di Totò presa")
	_mm.call("report_event", "radio_news_heard", 1)
	_check(_progress(M2, "hear_news") == 1, "notizia radio ascoltata")
	_mm.call("report_event", "car_parked", 1)
	_check(_state(M2) == "completed", "missione 2 completata dopo la radio e l'uscita dall'auto")
	_check(bool(StoryManager.story_flags.get("toto_car_taken", false)), "flag toto_car_taken")
	await _cleanup_mission_nodes()


func _test_mission_three() -> void:
	_check(_state(M3) == "available", "missione 3 sbloccata dopo la 2")
	_check(_mm.call("start_story_mission", M3), "missione 3 avviata")
	var wp: Vector3 = _player.map_waypoint
	_player.global_position = Vector3(wp.x, 1.0, wp.z)
	for i in 3:
		await get_tree().physics_frame
	_check(_progress(M3, "reach_garage") == 1, "waypoint garage registrato")
	var door: GarageDoor = _find_door()
	_check(door != null, "serranda del garage presente")
	if door != null:
		door.call("interact")
	_check(_progress(M3, "open_garage") == 1, "evento garage_opened")
	var terminal: ComputerTerminal = _find_terminal()
	_check(terminal != null, "computer del garage presente")
	if terminal == null:
		return
	terminal.call("interact")
	await get_tree().process_frame
	_check(_progress(M3, "use_computer") == 1, "evento computer_used")
	var ui: SandrineInvestigationUI = _find_ui()
	_check(ui != null, "interfaccia investigazione aperta")
	if ui == null:
		return
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CASE_FILE))
	var matching := SandrineInvestigationUI.matching_indices(parsed.get("profiles", []), parsed.get("clues", []))
	_check(matching.size() == 2, "due profili compatibili con Sandrine")
	for i: int in matching:
		ui.call("_toggle", i)
	ui.call("_verify")
	await _wait_seconds(1.6)
	_check(_progress(M3, "find_sandrine") == 1, "evento sandrine_identified")
	_check(_state(M3) == "completed", "missione 3 completata")
	_check(bool(StoryManager.story_flags.get("sandrine_profiles_found", false)), "flag sandrine_profiles_found")
	await _cleanup_mission_nodes()


func _test_debug_chain() -> void:
	await _reset_world()
	_check(_mm.call("launch_debug", M1), "debug: catena avviata dalla missione 1")
	_check(_state(M1) == "active", "debug: missione 1 attiva")
	_mm.call("report_event", "waypoint_reached:buonanotte_biscottino", 1)
	_mm.call("report_event", "biscottino_faded", 1)
	_mm.call("report_event", "coppola_taken", 1)
	_check(_state(M1) == "completed", "debug: missione 1 completata")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_state(M2) == "active", "debug: catena → missione 2 attiva")
	_check(_mm.call("complete_story_mission", M2, false, true), "debug: missione 2 chiusa forzatamente")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_state(M3) == "active", "debug: catena → missione 3 attiva")
	_check(_mm.call("complete_story_mission", M3, false, true), "debug: catena conclusa")
	await _cleanup_mission_nodes()


func _find_terminal() -> ComputerTerminal:
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is ComputerTerminal:
			return node
	return null


func _find_door() -> GarageDoor:
	for node in get_tree().get_nodes_in_group("interactable"):
		if node is GarageDoor:
			return node
	return null


func _find_ui() -> SandrineInvestigationUI:
	for child in get_children():
		if child is SandrineInvestigationUI:
			return child
	return null


func _close_next_dialogue(max_seconds: float = 6.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(max_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		var box := get_tree().get_first_node_in_group("dialogue_box") as DialogueBox
		if box != null and DialogueBox.is_open:
			box.call("_close")
			await get_tree().process_frame
			return true
		await get_tree().process_frame
	return false


func _await_pickup(max_seconds: float) -> CoppolaPickup:
	var deadline := Time.get_ticks_msec() + int(max_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		for child in get_children():
			if child is CoppolaPickup:
				return child
		await get_tree().process_frame
	return null


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
