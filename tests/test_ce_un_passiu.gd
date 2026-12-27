extends Node

# Test missione ce_un_passiu (secondarie): catalogo pulito, flusso reale
# waypoint -> agguato a ondate -> completamento una sola volta con ricompense,
# e impossibilita' di chiuderla senza gli eventi kill.
# Uso: godot --headless --path . res://tests/test_ce_un_passiu.tscn
# (scena: gli autoload StoryManager/Party sono registrati)

const MISSION_ID := "ce_un_passiu"
const TOTAL_KILLS := 7
const PLAYER_SCENE := "res://scenes/characters/player.tscn"

var _failed := 0
var _passed := 0
var _mm = null
var _player: Player = null
var _completed_count := 0


func _ready() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	_mm = StoryManager.mission_manager
	_test_catalog_clean()
	await _test_mission_flow()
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


func _state() -> String:
	return str((_mm.get("mission_states") as Dictionary).get(MISSION_ID, "?"))


func _progress(objective_id: String) -> int:
	var all_progress: Dictionary = _mm.get("objective_progress")
	var mission_progress: Dictionary = all_progress.get(MISSION_ID, {})
	return int(mission_progress.get(objective_id, 0))


func _on_mission_completed(mission_id: String) -> void:
	if mission_id == MISSION_ID:
		_completed_count += 1


func _test_catalog_clean() -> void:
	var report: Array = _mm.call("validate_catalog_report")
	var mine: Array = []
	for line in report:
		if str(line).contains(MISSION_ID):
			mine.append(str(line))
	for line in mine:
		print("CATALOG PROBLEM: ", line)
	_check(mine.is_empty(), "report catalogo pulito per ce_un_passiu")
	var data: Dictionary = (_mm.get("missions") as Dictionary).get(MISSION_ID, {})
	_check(str(data.get("chapter_id", "")) == "secondarie", "missione nel capitolo secondarie")
	var kill_target := 0
	for objective_value in data.get("objectives", []):
		if str((objective_value as Dictionary).get("event", "")) == "kill":
			kill_target = int((objective_value as Dictionary).get("target", 0))
	_check(kill_target == TOTAL_KILLS, "obiettivo kill con target 7 (tutti gli assalitori)")


func _test_mission_flow() -> void:
	_mm.call("restore_progress", {})
	Inventory.reset_to_defaults()
	StoryManager.story_flags.erase("ce_un_passiu_done")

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

	var money0: float = _player.money
	# Prerequisito dichiarato nel JSON: brucia_bagascia_brucia completata.
	_mm.call("restore_progress", {"completed_missions": ["brucia_bagascia_brucia"]})
	_check(_state() == "available", "ce_un_passiu sbloccata dal prerequisito")
	_mm.connect("mission_completed", _on_mission_completed)
	_check(_mm.call("start_story_mission", MISSION_ID) == true, "missione avviata")
	_check(_state() == "active", "missione attiva")
	_check(Party.members.is_empty(), "la missione non forza membri del Party")
	_check(_mm.call("complete_story_mission", MISSION_ID) == false, "non completabile senza eventi")

	# Waypoint: il player reale arriva al segnaposto impostato dallo script.
	var wp: Vector3 = _player.map_waypoint
	_player.global_position = Vector3(wp.x, 1.0, wp.z)
	for i in 3:
		await get_tree().physics_frame
	_check(_progress("reach_pian_del_lago") == 1, "evento waypoint registrato dal player")
	_check(_state() == "active", "waypoint da solo non completa")
	_check(_mm.call("complete_story_mission", MISSION_ID) == false, "completamento forzato rifiutato")

	for i in range(TOTAL_KILLS - 1):
		_mm.call("report_event", "kill", 1)
	_check(_state() == "active", "6 kill: ancora attiva (ne manca una)")
	_mm.call("report_event", "kill", 1)
	_check(_state() == "completed", "7 kill: completata")
	_check(_completed_count == 1, "segnale di completamento una sola volta")
	_check(is_equal_approx(_player.money, money0 + 200.0), "ricompensa money +200 erogata una volta")
	_check(bool(StoryManager.story_flags.get("ce_un_passiu_done", false)), "flag ce_un_passiu_done erogato")

	_mm.call("report_event", "kill", 1)
	_check(_mm.call("complete_story_mission", MISSION_ID) == false, "secondo completamento rifiutato")
	_check(is_equal_approx(_player.money, money0 + 200.0), "nessuna ricompensa duplicata")
	_check(_completed_count == 1, "nessun secondo segnale di completamento")

	_mm.disconnect("mission_completed", _on_mission_completed)
	_player.queue_free()
	for i in 3:
		await get_tree().process_frame
	_mm.call("restore_progress", {})
